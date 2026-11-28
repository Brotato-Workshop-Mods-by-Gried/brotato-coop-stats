extends Reference

# Draws the TEAM page (data from coop_stats.gd › compute()) into the
# VBoxContainer Tab Manager hands to the page, and builds the tooltips.
# Tab Manager owns the carousel page, its title and arrows; this only fills
# the container.
#
# Page layout (all inside one "CSRoot" MarginContainer):
#   header · sections (title, optional bar, rows) · CSTooltip node
# The right margin keeps the values clear of the page's scroll bar.
#
# Refresh updates the rows in place while the set of rows stays the same, so
# a row a gamepad player has focused keeps its focus (the game's FocusEmulator
# would otherwise point at a freed control). Only when rows appear / disappear
# the page is rebuilt, and the focus moves to the row at the same position.

const CS_ROW_SCRIPT := "res://mods-unpacked/GriEd-CoopStats/coop_stats_row.gd"
const CS_TOOLTIP_SCRIPT := "res://mods-unpacked/GriEd-CoopStats/coop_stats_tooltip.gd"
const CS_FONT := "res://resources/fonts/actual/base/font_22.tres"

const CS_ROW_FONT_SIZE := 22
const CS_NOTE_FONT_SIZE := 14
const CS_TITLE_FONT_SIZE := 16
const CS_HEADER_FONT_SIZE := 16
const CS_TIP_FONT_SIZE := 16
const CS_TIP_SMALL_FONT_SIZE := 14

const CS_ICON_SIZE := 30
const CS_ICON2_SIZE := 20      # two small icons in one slot (evolution fruits)
const CS_ROW_SEPARATION := 8
const CS_BAR_HEIGHT := 12
# Space kept free for the page's vertical scroll bar (its width is read from
# the ScrollContainer when known; this is the minimum) plus a small gap.
# Enemy icons of cursed / evolved rows get the outline those enemies get in a
# wave: the game's outline shader (entity.gd › _set_outlines), with the width
# scaled so it is this many screen px at icon size (in-game: 3 px at scale 1).
const CS_OUTLINE_SHADER := "res://resources/shaders/outline.gdshader"
const CS_ICON_OUTLINE_PX := 1.5   # Baby Alien: ~5 of its 100 px, it has 4-14 px free border
const CS_SCROLLBAR_MIN_WIDTH := 12
const CS_SCROLLBAR_GAP := 8

const CS_TIP_WIDTH := 440      # max; narrower panels get a narrower tooltip
const CS_TIP_VALUE_WIDTH := 150

const CS_GRAY := Color(0.65, 0.65, 0.65)
const CS_LINE_COLOR := Color(1, 1, 1, 0.15)
const CS_TIP_BG := Color(0.06, 0.055, 0.05, 0.96)
const CS_TIP_BORDER := Color(0.35, 0.33, 0.3)

# Per player: tooltip hidden with (Y) / (Triangle). Kept while the game runs.
var tooltip_hidden := [false, false, false, false]

var _row_script = null
var _tooltip_script = null
var _outline_shader = null
var _base_font: Font = null
var _fonts := {}


func _init() -> void:
	_row_script = load(CS_ROW_SCRIPT)
	_tooltip_script = load(CS_TOOLTIP_SCRIPT)
	if ResourceLoader.exists(CS_OUTLINE_SHADER):
		_outline_shader = load(CS_OUTLINE_SHADER)
	if ResourceLoader.exists(CS_FONT):
		_base_font = load(CS_FONT)


func fill(container: VBoxContainer, data: Dictionary, player_index: int) -> void:
	var layout := _layout_key(data)
	var root = container.get_node_or_null("CSRoot")
	if root != null and root.get_meta("cs_layout") == layout:
		_update(root, data)
		return

	# Rows appeared / disappeared: rebuild, keep the focused row's position.
	var focused_index := -1
	if root != null:
		focused_index = _focused_row_index(root, player_index)
	for child in container.get_children():
		# Hidden now, freed at the end of the frame: the FocusEmulator may still
		# reference a row until the deferred refocus below.
		child.name = "CSOld"
		child.hide()
		child.queue_free()

	root = _build(container, data, player_index, layout)
	var page_tooltip = root.get_node("CSTooltip")
	page_tooltip.attach(root)
	page_tooltip.page_visibility_changed(root)   # built while already visible
	var rows: Array = root.get_meta("cs_row_nodes")
	if focused_index >= 0 and not rows.empty():
		Utils.focus_player_control(rows[min(focused_index, rows.size() - 1)], player_index)


# --- Build / update ------------------------------------------------------------------

func _build(container: VBoxContainer, data: Dictionary, player_index: int, layout: String) -> Control:
	var root := MarginContainer.new()
	root.name = "CSRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_constant_override("margin_right", _scrollbar_space(container))
	root.add_constant_override("margin_left", 0)
	root.add_constant_override("margin_top", 0)
	root.add_constant_override("margin_bottom", 0)
	container.add_child(root)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_constant_override("separation", 4)
	root.add_child(box)

	var tooltip = _tooltip_script.new()
	tooltip.cs_view = self
	tooltip.page_player_index = player_index
	root.add_child(tooltip)   # a Node, ignored by the container layout
	var _e = root.connect("visibility_changed", tooltip, "page_visibility_changed", [root])

	var header := wrapping_label(data.header, CS_HEADER_FONT_SIZE, CS_GRAY)
	box.add_child(header)

	var items := []       # per section: { bar = {...} or null, rows = [row nodes] }
	var row_nodes := []   # all focusable rows, in page order
	for section in data.sections:
		box.add_child(_spacer(6))
		box.add_child(_section_title(section.title))
		var item := { bar = null, rows = [] }
		if section.has("bar"):
			item.bar = _add_bar(box, section.bar, tooltip, player_index)
			row_nodes.append(item.bar.row)
		for row in section.rows:
			var node = _new_row(tooltip, player_index)
			box.add_child(node)
			node.set_row(row)
			item.rows.append(node)
			row_nodes.append(node)
		items.append(item)

	tooltip.rows = row_nodes
	_link_rows(row_nodes)

	root.set_meta("cs_layout", layout)
	root.set_meta("cs_header", header)
	root.set_meta("cs_items", items)
	root.set_meta("cs_row_nodes", row_nodes)
	return root


func _update(root: Control, data: Dictionary) -> void:
	var header: Label = root.get_meta("cs_header")
	header.text = data.header
	var items: Array = root.get_meta("cs_items")
	for s in data.sections.size():
		var section: Dictionary = data.sections[s]
		var item: Dictionary = items[s]
		if section.has("bar") and item.bar != null:
			_update_bar(item.bar, section.bar)
		for r in section.rows.size():
			item.rows[r].set_row(section.rows[r])


# Same sections and row labels = same nodes can be reused.
func _layout_key(data: Dictionary) -> String:
	var parts := []
	for section in data.sections:
		parts.append(section.title)
		if section.has("bar"):
			parts.append("bar:" + section.bar.kind)
		for row in section.rows:
			parts.append(row.label)
	return PoolStringArray(parts).join("|")


func _focused_row_index(root: Control, player_index: int) -> int:
	var emulator = Utils.get_focus_emulator(player_index)
	if emulator == null:
		return -1
	var focused = emulator.focused_control
	if focused == null or not is_instance_valid(focused):
		return -1
	var rows: Array = root.get_meta("cs_row_nodes")
	return rows.find(focused)


func _scrollbar_space(container: Control) -> int:
	var width := CS_SCROLLBAR_MIN_WIDTH
	var scroll = container.get_parent()
	if scroll is ScrollContainer:
		var bar: VScrollBar = scroll.get_v_scrollbar()
		if bar != null:
			width = int(max(width, bar.get_combined_minimum_size().x))
	return width + CS_SCROLLBAR_GAP


# Explicit up / down links between the rows (all children of the same box):
# holding the d-pad walks row by row instead of the game's geometric search,
# which skipped rows, jumped to the tab buttons or to the items on the left
# while the page scrolled. Leaving the list is left to the screen: up from the
# first row (tab buttons, GO button), down from the last row (e.g. Restart /
# New Run on the end-of-run screen).
func _link_rows(rows: Array) -> void:
	for i in rows.size():
		var row: Control = rows[i]
		if i > 0:
			row.focus_neighbour_top = row.get_path_to(rows[i - 1])
		if i < rows.size() - 1:
			row.focus_neighbour_bottom = row.get_path_to(rows[i + 1])


func _new_row(tooltip, player_index: int):
	var node = _row_script.new()
	node.setup(self, tooltip, player_index)
	return node


func _section_title(text: String) -> Control:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_constant_override("separation", 2)
	box.add_child(wrapping_label(text, CS_TITLE_FONT_SIZE, Utils.SECONDARY_FONT_COLOR))
	box.add_child(_line())
	return box


# --- Bars (Team Curse / Team Evolution) --------------------------------------------------

func _add_bar(box: VBoxContainer, bar: Dictionary, tooltip, player_index: int) -> Dictionary:
	var row = _new_row(tooltip, player_index)
	box.add_child(row)

	var drawn = CSBar.new()
	drawn.rect_min_size = Vector2(0, CS_BAR_HEIGHT)
	drawn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drawn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(drawn)

	var notes := HBoxContainer.new()
	notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Both wrap, so the notes never make the page wider than the panel.
	var left := wrapping_label("", CS_NOTE_FONT_SIZE, CS_GRAY)
	var right := wrapping_label("", CS_NOTE_FONT_SIZE, CS_GRAY)
	right.align = Label.ALIGN_RIGHT
	notes.add_constant_override("separation", 8)
	notes.add_child(left)
	notes.add_child(right)
	box.add_child(notes)

	var refs := { row = row, bar = drawn, left = left, right = right }
	_update_bar(refs, bar)
	return refs


func _update_bar(refs: Dictionary, bar: Dictionary) -> void:
	var value_text: String
	if bar.kind == "evolution":
		value_text = "Σ " + _num_signed(bar.value)
	else:
		value_text = str(int(bar.value))
	refs.row.set_row({
		label = bar.label, note = "", value = value_text, value_parts = [], color = bar.color,
		icon = bar.icon, icon2 = null, icon_modulate = Color(1, 1, 1),
		icon_outline = Color(0, 0, 0, 0), tip = bar.tip,
	})
	if bar.kind == "curse":
		refs.row.set_label_color(bar.color)

	var drawn = refs.bar
	drawn.kind = bar.kind
	drawn.value = float(bar.value)
	drawn.max_value = float(bar.max)
	drawn.color = bar.color
	if bar.kind == "evolution":
		drawn.left_value = float(bar.mutant)
		drawn.right_value = float(bar.meca)
		drawn.left_color = bar.mutant_color
		drawn.right_color = bar.meca_color
	drawn.update()

	var left: Label = refs.left
	var right: Label = refs.right
	if bar.kind == "evolution":
		left.text = "Mutant %s" % _num(bar.mutant)
		left.add_color_override("font_color", bar.mutant_color)
		right.text = "Meca %s" % _num(bar.meca)
		right.add_color_override("font_color", bar.meca_color)
	else:
		left.text = bar.note_left
		right.text = bar.note_right


# Curse: one fill from the left, value / max.
# Evolution: like the game's Evolution row: mutant fills from the centre to the
# left, meca from the centre to the right, white dot in the centre.
class CSBar extends Control:
	var kind := "curse"
	var value := 0.0
	var max_value := 100.0
	var color := Color(1, 1, 1)
	var left_value := 0.0
	var right_value := 0.0
	var left_color := Color(1, 1, 1)
	var right_color := Color(1, 1, 1)

	func _draw() -> void:
		var w: float = rect_size.x
		var h: float = rect_size.y
		if kind == "evolution":
			var dot := 10.0
			var half: float = (w - dot) / 2.0
			draw_rect(Rect2(0, 0, half, h), _dark(left_color))
			draw_rect(Rect2(half + dot, 0, half, h), _dark(right_color))
			var left_w: float = half * clamp(left_value / max_value, 0.0, 1.0)
			var right_w: float = half * clamp(right_value / max_value, 0.0, 1.0)
			draw_rect(Rect2(half - left_w, 0, left_w, h), left_color)
			draw_rect(Rect2(half + dot, 0, right_w, h), right_color)
			draw_circle(Vector2(w / 2.0, h / 2.0), 3.0, Color(1, 1, 1))
		else:
			draw_rect(Rect2(0, 0, w, h), _dark(color))
			draw_rect(Rect2(0, 0, w * clamp(value / max_value, 0.0, 1.0), h), color)

	func _dark(c: Color) -> Color:
		return Color(c.r * 0.25, c.g * 0.25, c.b * 0.25, 1.0)


# --- Tooltip --------------------------------------------------------------------------

func make_tooltip(title: String, value_bbcode: String, tip: Dictionary, width: int) -> Control:
	var value_width: int = int(min(CS_TIP_VALUE_WIDTH, width * 0.4))

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = CS_TIP_BG
	style.border_color = CS_TIP_BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	panel.add_stylebox_override("panel", style)
	var inner: int = width - 28   # minus the content margins

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_constant_override("separation", 4)
	box.rect_min_size.x = inner
	panel.add_child(box)

	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title_label := wrapping_label(title, CS_ROW_FONT_SIZE, Color(1, 1, 1))
	head.add_child(title_label)
	head.add_child(_rich("[right]%s[/right]" % value_bbcode, CS_ROW_FONT_SIZE, value_width))
	box.add_child(head)

	if tip.formula != "":
		box.add_child(_rich(color_text(tip.formula, CS_GRAY), CS_TIP_FONT_SIZE, inner))
	if tip.numbers != "":
		box.add_child(_rich(tip.numbers, CS_TIP_FONT_SIZE, inner))

	if not tip.players.empty():
		box.add_child(_line())
		for p in tip.players:
			var player_color: Color = _player_color(p.player)
			var line := HBoxContainer.new()
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			line.add_child(_rich("%s  %s" % [color_text("P%d" % (p.player + 1), player_color), p.text], CS_TIP_FONT_SIZE, inner - value_width))
			line.add_child(_rich("[right]%s[/right]" % _color_keep(p.value, p.color), CS_TIP_FONT_SIZE, value_width))
			box.add_child(line)

	if not tip.lines.empty():
		box.add_child(_line())
		for text in tip.lines:
			box.add_child(_rich("· " + text, CS_TIP_SMALL_FONT_SIZE, inner))

	if not tip.table.empty():
		box.add_child(_line())
		box.add_child(_table(tip.table))

	if tip.same_for_all:
		box.add_child(_rich(color_text("Same for all players.", CS_GRAY), CS_TIP_SMALL_FONT_SIZE, inner))
	return panel


func _table(table: Dictionary) -> Control:
	var grid := GridContainer.new()
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.columns = table.headers.size()
	grid.add_constant_override("hseparation", 14)
	grid.add_constant_override("vseparation", 2)
	for header in table.headers:
		grid.add_child(label(header, CS_TIP_SMALL_FONT_SIZE, Utils.SECONDARY_FONT_COLOR))
	for row in table.rows:
		for i in row.size():
			var cell := label(row[i], CS_TIP_SMALL_FONT_SIZE, Color(1, 1, 1) if i == 0 else _green())
			if i > 0:
				cell.align = Label.ALIGN_RIGHT
			grid.add_child(cell)
	return grid


func _player_color(player_index: int) -> Color:
	var colors = CoopService.get("player_colors")
	if colors is Array and player_index >= 0 and player_index < colors.size():
		return colors[player_index]
	return Color(1, 1, 1)


func _green() -> Color:
	var value = ProgressData.settings.get("color_positive")
	if typeof(value) == TYPE_STRING and value != "":
		return Color(value)
	if value is Color:
		return value
	return Color(0, 1, 0)


# --- Widgets (also used by coop_stats_row.gd) -------------------------------------------

func label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	# Our texts are not translation keys: without this the game's translation
	# turns e.g. "MATERIALS" into "Materials".
	l.set_message_translation(false)
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_color_override("font_color", color)
	var font := _font(size)
	if font != null:
		l.add_font_override("font", font)
	return l


# Label that wraps inside the panel width. Every text on the page that can be
# long uses it: a plain Label is never narrower than its text and would make
# the page wider than the panel (Tab Manager then adds a horizontal scroll bar).
func wrapping_label(text: String, size: int, color: Color) -> Label:
	var l := label(text, size, color)
	l.autowrap = true
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


# Outline material for an icon (null = none), like entity.gd › _set_outlines.
func outline_material(texture, color: Color, display_size: int):
	if _outline_shader == null or texture == null or color.a <= 0.0:
		return null
	var tex_size: Vector2 = texture.get_size()
	var material := ShaderMaterial.new()
	material.shader = _outline_shader
	material.set_shader_param("texture_size", tex_size)
	material.set_shader_param("width", CS_ICON_OUTLINE_PX * max(tex_size.x, tex_size.y) / float(display_size))
	material.set_shader_param("alpha", 1.0)
	material.set_shader_param("desaturation", 0.0)
	material.set_shader_param("outline_color_0", color)
	return material


func color_text(text: String, color: Color) -> String:
	return "[color=#%s]%s[/color]" % [color.to_html(false), text]


func _rich(bbcode: String, size: int, width: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.set_message_translation(false)
	r.bbcode_enabled = true
	r.fit_content_height = true
	r.scroll_active = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# A fixed width up front, so the text wraps (and the height is right)
	# before the tooltip sizes itself.
	r.rect_min_size.x = width
	r.rect_size.x = width
	var font := _font(size)
	if font != null:
		r.add_font_override("normal_font", font)
		r.add_font_override("bold_font", font)
	r.bbcode_text = bbcode
	return r


func _line() -> Control:
	var rect := ColorRect.new()
	rect.color = CS_LINE_COLOR
	rect.rect_min_size = Vector2(0, 1)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _spacer(height: int) -> Control:
	var c := Control.new()
	c.rect_min_size = Vector2(0, height)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _expand() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _font(size: int) -> Font:
	if _base_font == null:
		return null
	if _fonts.has(size):
		return _fonts[size]
	var font = _base_font
	if _base_font is DynamicFont and _base_font.size != size:
		font = _base_font.duplicate()
		font.size = size
	_fonts[size] = font
	return font


# Values that already carry their own colors (BBCode) are left as they are.
func _color_keep(text: String, color: Color) -> String:
	if text.find("[color") >= 0:
		return text
	return color_text(text, color)


func _num(value) -> String:
	var v: float = float(value)
	if abs(v - round(v)) < 0.0005:
		return str(int(round(v)))
	return "%.1f" % v


func _num_signed(value) -> String:
	var s := _num(value)
	return ("+" + s) if float(value) > 0 else s
