extends PanelContainer

# One row of the TEAM page: [icon] label / note ........ value
#
# Shows its tooltip (built by coop_stats_view.gd, shown by
# coop_stats_tooltip.gd) when
# - a gamepad player moves onto it with the d-pad / left stick (the game's
#   FocusEmulator moves focus between focusable controls, like the stats on
#   the Primary page), or
# - the mouse hovers it.
# While focused it gets the player-colored frame the game's stats get
# (stat_container.gd › _apply_focus_theme).

var cs_view = null        # coop_stats_view.gd (labels, fonts)
var cs_tooltip = null     # coop_stats_tooltip.gd of this page
var cs_player_index := 0  # the carousel's player (owner of the page)
var cs_row := {}          # row data from coop_stats.gd

var _icon_slot: Control = null
var _icon_a: TextureRect = null
var _icon_b: TextureRect = null
var _label: Label = null
var _note: Label = null
var _value_box: HBoxContainer = null
var _base_style: StyleBoxFlat = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS   # the wheel still scrolls the page
	focus_mode = Control.FOCUS_ALL             # reachable with the d-pad / stick
	_base_style = StyleBoxFlat.new()
	_base_style.bg_color = Color(0, 0, 0, 0)
	_base_style.draw_center = false
	_base_style.set_corner_radius_all(4)
	_base_style.content_margin_left = 4
	_base_style.content_margin_right = 4
	_base_style.content_margin_top = 2
	_base_style.content_margin_bottom = 2
	add_stylebox_override("panel", _base_style)
	var _e1 = connect("focus_entered", self, "_on_focus_entered")
	var _e2 = connect("focus_exited", self, "_on_focus_exited")
	var _e3 = connect("mouse_entered", self, "_on_mouse_entered")
	var _e4 = connect("mouse_exited", self, "_on_mouse_exited")


func setup(view, tooltip, player_index: int) -> void:
	cs_view = view
	cs_tooltip = tooltip
	cs_player_index = player_index

	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_constant_override("separation", view.CS_ROW_SEPARATION)
	add_child(line)

	_icon_slot = Control.new()
	_icon_slot.rect_min_size = Vector2(view.CS_ICON_SIZE, view.CS_ICON_SIZE)
	_icon_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_icon_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_a = _texture_rect()
	_icon_b = _texture_rect()
	_icon_slot.add_child(_icon_a)
	_icon_slot.add_child(_icon_b)
	line.add_child(_icon_slot)

	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_box.add_constant_override("separation", 0)
	_label = view.wrapping_label("", view.CS_ROW_FONT_SIZE, Color(1, 1, 1))
	_note = view.wrapping_label("", view.CS_NOTE_FONT_SIZE, view.CS_GRAY)
	text_box.add_child(_label)
	text_box.add_child(_note)
	line.add_child(text_box)

	_value_box = HBoxContainer.new()
	_value_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_value_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_value_box.alignment = BoxContainer.ALIGN_END
	_value_box.add_constant_override("separation", 0)
	line.add_child(_value_box)


# Fills / updates the row in place (the page refreshes without rebuilding, so
# a focused row keeps its focus).
func set_row(row: Dictionary) -> void:
	cs_row = row
	var size: int = cs_view.CS_ICON_SIZE
	var small: int = cs_view.CS_ICON2_SIZE
	var modulate_color: Color = row.icon_modulate
	var outline: Color = row.get("icon_outline", Color(0, 0, 0, 0))
	if row.icon2 != null:
		_place_icon(_icon_a, row.icon, small, Vector2.ZERO, modulate_color, outline)
		_place_icon(_icon_b, row.icon2, small, Vector2(size - small, size - small), modulate_color, outline)
	else:
		_place_icon(_icon_a, row.icon, size, Vector2.ZERO, modulate_color, outline)
		_icon_b.texture = null
		_icon_b.material = null

	_label.text = row.label
	_note.text = row.note
	_note.visible = row.note != ""

	for child in _value_box.get_children():
		_value_box.remove_child(child)
		child.queue_free()
	if row.value_parts.empty():
		_value_box.add_child(cs_view.label(row.value, cs_view.CS_ROW_FONT_SIZE, row.color))
	else:
		for part in row.value_parts:
			_value_box.add_child(cs_view.label(part[0], cs_view.CS_ROW_FONT_SIZE, part[1]))

	if cs_tooltip != null:
		cs_tooltip.row_changed(self)


func set_label_color(color: Color) -> void:
	_label.add_color_override("font_color", color)


# BBCode of the value, for the tooltip title line.
func value_bbcode() -> String:
	if cs_row.value_parts.empty():
		return cs_view.color_text(cs_row.value, cs_row.color)
	var text := ""
	for part in cs_row.value_parts:
		text += cs_view.color_text(part[0], part[1])
	return text


# --- Focus / hover ---------------------------------------------------------------

func _on_focus_entered() -> void:
	var player_index: int = FocusEmulatorSignal.get_player_index(self)
	# Co-op screens move a player's focus with the game's FocusEmulator; the
	# co-op pause menu may use Godot's own focus (player index -1 here).
	var via_emulator: bool = RunData.is_coop_run and player_index >= 0
	if player_index < 0:
		player_index = cs_player_index
	if cs_tooltip != null and cs_tooltip.row_focus_entered(self, player_index, via_emulator):
		return   # redirected to the first row
	var style: StyleBoxFlat = _base_style.duplicate()
	style.draw_center = true
	style.bg_color = Color(0.2, 0.2, 0.2, 0.6)
	style.set_border_width_all(2)
	if RunData.is_coop_run:
		CoopService.change_stylebox_for_player(style, player_index)
	add_stylebox_override("panel", style)
	if cs_tooltip != null:
		cs_tooltip.show_for(self, player_index)


func _on_focus_exited() -> void:
	add_stylebox_override("panel", _base_style)
	if cs_tooltip != null:
		cs_tooltip.row_focus_exited(self)


func _on_mouse_entered() -> void:
	if cs_tooltip != null:
		cs_tooltip.show_for(self, cs_player_index)


func _on_mouse_exited() -> void:
	if cs_tooltip != null:
		cs_tooltip.hide_for(self)


# --- Helpers -----------------------------------------------------------------------

func _texture_rect() -> TextureRect:
	var rect := TextureRect.new()
	rect.expand = true
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _place_icon(rect: TextureRect, texture, size: int, position: Vector2, modulate_color: Color, outline: Color) -> void:
	rect.texture = texture
	rect.rect_position = position
	rect.rect_min_size = Vector2(size, size)
	rect.rect_size = Vector2(size, size)
	rect.modulate = modulate_color
	rect.material = cs_view.outline_material(texture, outline, size)
