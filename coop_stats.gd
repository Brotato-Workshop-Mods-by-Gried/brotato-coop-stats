extends Reference

# Computes every row of the TEAM page from the live run.
#
# Rule: only real game data. Values come from the game's own functions,
# constants and resources (CoopService, RunData, Utils, ItemService, the
# curse / evolution scene behaviors, the DLC data). Where the game only has
# the formula inline (main.gd, entity_service.gd, entity_spawner.gd), the
# formula is mirrored here with the same inputs; the source is named above
# each function. Checked against game 1.2.0.5 / 1.2.0.6.
#
# compute() returns:
#   { header = String, sections = [section, ...] }
#   section = { title, bar (optional), rows = [row, ...] }
#   row     = { label, note, value, value_parts, color, icon, icon2,
#               icon_modulate, icon_outline, tip }
#   tip     = { formula, numbers, players = [{player, text, value, color}],
#               lines = [bbcode], table = {headers, rows}, same_for_all }
# Texts may contain BBCode ([color]); the view renders them.

# "×" may render very small in the game font (Anybody); switch to "x" if so.
const CS_MULT := "×"

const CS_DLC_CURSE := "abyssal_terrors"
const CS_DLC_EVOLUTION := "primal_dread"
# Per-system switches in Item Sets (game 1.2.0.5+), see _system_active().
const CS_SYSTEM_CURSE := "curse"
const CS_SYSTEM_EVOLUTION := "evolution"

const CS_MAIN_SCRIPT := "res://main.gd"
const CS_CURSE_SCENE := "res://effect_behaviors/scenes/curse_scene_effect_behavior.tscn"
const CS_EVOLUTION_SCENE := "res://effect_behaviors/scenes/evolution_scene_effect_behavior.tscn"
const CS_CURSE_ENEMY_SCRIPT := "res://effect_behaviors/enemies/curse_enemy_effect_behavior.gd"
const CS_MECA_ENEMY_SCRIPT := "res://effect_behaviors/enemies/meca_enemy_effect_behavior.gd"
const CS_MUTANT_ENEMY_SCRIPT := "res://effect_behaviors/enemies/mutant_enemy_effect_behavior.gd"

# Enemy groups for the consumable table. The first one is the "standard enemy"
# the rows use. Stats are read from the enemies' own *_stats.tres; a group whose
# file is missing is skipped. `always` = always drops a consumable (elites,
# bosses, loot aliens: base_drop_chance / item_drop_chance 1.0).
const CS_ENEMY_GROUPS := [
	{ label = "Standard (Baby Alien, …)", stats = "res://entities/units/enemies/crash_zone/basic/baby_alien/baby_alien_stats.tres" },
	{ label = "Bruiser, …", stats = "res://entities/units/enemies/crash_zone/basic/bruiser/bruiser_stats.tres" },
	{ label = "Spitters", stats = "res://entities/units/enemies/crash_zone/basic/spitter/spitter_stats.tres" },
	{ label = "Blobfish, …", stats = "res://entities/units/enemies/abyss/basic/blobfish/blobfish_stats.tres" },
	{ label = "Elites, bosses, loot aliens", always = true },
]

# Row icons (game files). Missing files (e.g. a DLC's) just show no icon.
const CS_ICON_BABY_ALIEN := "res://entities/units/enemies/crash_zone/basic/baby_alien/baby_alien.png"
const CS_ICON_MAX_HP := "res://items/stats/max_hp.png"
const CS_ICON_DAMAGE := "res://items/stats/percent_damage.png"
const CS_ICON_SPEED := "res://items/stats/speed.png"
const CS_ICON_LUCK := "res://items/stats/luck.png"
const CS_ICON_EVOLUTION := "res://items/stats/evolution.png"
const CS_ICON_TREE := "res://entities/units/neutral/tree.png"
const CS_ICON_MAP := "res://dlcs/dlc_1/items/treasure_map/treasure_map_icon.png"
const CS_ICON_MATERIAL_BAG := "res://items/materials/material_bag_icon.png"
const CS_ICON_MATERIAL := "res://items/materials/material_0000.png"
const CS_ICON_FRUIT := "res://items/consumables/fruit/fruit.png"
const CS_ICON_CRATE := "res://items/consumables/item_box/item_box.png"
const CS_ICON_CURSE := "res://dlcs/dlc_1/items/fish_hook/fish_hook_icon.png"
const CS_ICON_MECA_FRUIT := "res://items/consumables/meca_fruit/meca_fruit.png"
const CS_ICON_MUTANT_FRUIT := "res://items/consumables/mutant_fruit/mutant_fruit.png"
const CS_ICON_FLASK := "res://items/consumables/mutation_fruit/mutation_fruit.png"
const CS_ICON_MECA_PARTS := "res://items/consumables/meca_parts/meca_parts.png"
# Materials on the ground are a grey sprite tinted by gold.tscn's modulate.
const CS_MATERIAL_MODULATE := Color(0.46, 1, 0.46)

const CS_WHITE := Color(1, 1, 1)
const CS_GRAY := Color(0.65, 0.65, 0.65)

var _n := 1                 # players
var _wave := 1              # the wave the values apply to
var _in_wave := false
var _endless := 0.0         # RunData.get_endless_factor(_wave)
var _main = null            # main.gd scene while a wave runs, else null
var _green := Color(0, 1, 0)
var _red := Color(1, 0, 0)
var _curse_color := Color("ca61ff")
var _meca_color := Color("5b6ee1")
var _mutant_color := Color("6abe30")
var _icons := {}

# Shared between sections (cursed + evolved needs both chances).
var _curse_chance := 0.0
var _evolved_chance := 0.0


func compute() -> Dictionary:
	_n = RunData.get_player_count()
	_in_wave = RunData.wave_in_progress
	# RunData.current_wave is raised when leaving the shop: between waves
	# (level-up, shop) the next wave is current_wave + 1. On the end-of-run
	# screen there is no next wave: show the wave the run ended in.
	if _in_wave or _on_end_run():
		_wave = RunData.current_wave
	else:
		_wave = RunData.current_wave + 1
	_endless = RunData.get_endless_factor(_wave)
	_main = _find_main()
	_read_colors()

	var sections := []
	sections.append(_section_enemies())
	sections.append(_section_materials())
	sections.append(_section_consumables())

	var has_curse := _system_active(CS_SYSTEM_CURSE)
	var has_evolution := _system_active(CS_SYSTEM_EVOLUTION)
	var curse_section = null
	var evolution_section = null
	if has_curse:
		curse_section = _section_curse()
	if has_evolution:
		evolution_section = _section_evolution()   # also sets _evolved_chance
	if curse_section != null:
		sections.append(curse_section)
	if has_curse and has_evolution:
		sections.append(_section_cursed_and_evolved())
	if evolution_section != null:
		sections.append(evolution_section)

	return {
		header = "%d players · wave %d · danger %d" % [_n, _wave, RunData.current_difficulty],
		sections = sections,
	}


# --- Enemies ------------------------------------------------------------------

func _section_enemies() -> Dictionary:
	var rows := []
	rows.append(_row_enemy_count())
	rows.append(_row_enemy_scaling(true))
	rows.append(_row_enemy_scaling(false))
	rows.append(_row_trees())
	rows.append(_row_map_size())
	return { title = "ENEMIES", rows = rows }


# entity_spawner.gd › on_group_spawn_timing_reached
func _row_enemy_count() -> Dictionary:
	var per_player: float = CoopService.additional_enemies_per_coop_player
	var coop: float = (_n - 1) * per_player
	var sum: int = RunData.sum_all_player_effects(Keys.number_of_enemies_hash)
	var total: float = (1.0 + coop) * (1.0 + sum / 100.0)

	var row := _row("Enemy count", CS_MULT + _f2(total), _col_mult(total, false), CS_ICON_BABY_ALIEN)
	row.tip.formula = "(1 + %s × (players − 1)) × (1 + Σ %%Enemies)" % _num(per_player)
	row.tip.numbers = "(1 + %s × %d) × (1 + %s) = %s" % [_num(per_player), _n - 1, _num(sum / 100.0), _f2(total)]
	for i in _n:
		var v: int = _effect(Keys.number_of_enemies_hash, i)
		row.tip.players.append(_player(i, "%Enemies", _signed(v) + "%", _col_sign(v, false)))
	row.tip.lines.append("At least 1 enemy per spawn group. Loot alien groups don't change.")
	return row


# entity_service.gd › get_final_enemy_health / get_final_enemy_damage
func _row_enemy_scaling(health: bool) -> Dictionary:
	var stat_key: int = Keys.enemy_health_hash if health else Keys.enemy_damage_hash
	var danger_key: int = Keys.danger_enemy_health_hash if health else Keys.danger_enemy_damage_hash
	var per_player: float = CoopService.additional_enemy_health_per_coop_player if health else CoopService.additional_enemy_damage_per_coop_player
	var access_key: String = "health" if health else "damage"
	var stat_name: String = "%Enemy HP" if health else "%Enemy damage"

	var sum: float = Utils.sum_all_player_stats(stat_key)
	var effects: float = max(0.01, 1.0 + sum / 100.0)
	var danger: float = max(0.01, 1.0 + _effect(danger_key, 0) / 100.0)
	var coop: float = max(0.01, 1.0 + (_n - 1) * per_player)
	var access: float = float(RunData.current_run_accessibility_settings.get(access_key, 1.0))

	var curse_avg: float = Utils.average_all_player_stats(Keys.stat_curse_hash)
	var curse_factor := 0.0
	# Game 1.2.0.5+: the curse factor only counts with Curse on for the run.
	if curse_avg > 0 and _system_active(CS_SYSTEM_CURSE):
		curse_factor = sqrt(curse_avg) / (10.0 if health else 25.0)
	var endless: float
	if health:
		endless = max(0.01, 1.0 + (_endless * 2.25) * (1.0 + curse_factor))
	else:
		endless = max(0.01, 1.0 + (_endless * (1.0 + curse_factor)))

	var total: float = danger * access * coop * effects * endless
	var label: String = "Enemy HP" if health else "Enemy damage"
	var icon: String = CS_ICON_MAX_HP if health else CS_ICON_DAMAGE
	var row := _row(label, CS_MULT + _f2(total), _col_mult(total, false), icon)
	row.tip.formula = "(1 + Σ %s) × (1 + %s × (players − 1)) × danger × accessibility × endless" % [stat_name, _num(per_player)]
	row.tip.numbers = "(1 + %s) × (1 + %s × %d) × %s × %s × %s = %s" % [
		_num(sum / 100.0), _num(per_player), _n - 1, _f2(danger), _f2(access), _f2(endless), _f2(total)]
	for i in _n:
		var v: float = Utils.get_stat(stat_key, i)
		row.tip.players.append(_player(i, stat_name, _signed(v) + "%", _col_sign(v, false)))
	if _endless > 0 and not _system_active(CS_SYSTEM_CURSE):
		row.tip.lines.append("Endless: 1 + %s%s = %s" % [_f2(_endless), " × 2.25" if health else "", _f2(endless)])
	elif _endless > 0:
		if health:
			row.tip.lines.append("Endless: 1 + %s × 2.25 × (1 + √curse ÷ 10) = %s" % [_f2(_endless), _f2(endless)])
		else:
			row.tip.lines.append("Endless: 1 + %s × (1 + √curse ÷ 25) = %s" % [_f2(_endless), _f2(endless)])
	return row


# entity_spawner.gd › on_group_spawn_timing_reached (NEUTRAL units)
func _row_trees() -> Dictionary:
	var sum: int = RunData.sum_all_player_effects(Keys.trees_hash)
	var row := _row("Trees", _signed(sum), _col_sign(sum, true), CS_ICON_TREE)
	row.tip.formula = "+ Σ trees per tree spawn group"
	row.tip.numbers = "%s trees per group" % _signed(sum)
	for i in _n:
		var v: int = _effect(Keys.trees_hash, i)
		row.tip.players.append(_player(i, "Trees", _signed(v), _col_sign(v, true)))
	return row


# main.gd › _ready (map_size_coef, MIN_MAP_SIZE)
func _row_map_size() -> Dictionary:
	var sum: int = RunData.sum_all_player_effects(Keys.map_size_hash)
	var coef: float = 1 + (sum / 100.0)
	var min_size: int = int(_main_const("MIN_MAP_SIZE", 12))
	var row := _row("Map size", CS_MULT + _f2(coef), CS_WHITE, CS_ICON_MAP)
	row.tip.formula = "(1 + Σ %%Map size), at least %d tiles per side" % min_size
	var zone = ZoneService.get_zone_data(RunData.current_zone)
	if zone != null:
		var w: int = int(max(min_size, zone.width * coef))
		var h: int = int(max(min_size, zone.height * coef))
		row.tip.numbers = "(1 + %s) = %s → %d × %d tiles (base %d × %d)" % [_num(sum / 100.0), _f2(coef), w, h, zone.width, zone.height]
	else:
		row.tip.numbers = "(1 + %s) = %s" % [_num(sum / 100.0), _f2(coef)]
	for i in _n:
		var v: int = _effect(Keys.map_size_hash, i)
		row.tip.players.append(_player(i, "%Map size", _signed(v) + "%", CS_WHITE))
	return row


# --- Materials ----------------------------------------------------------------

func _section_materials() -> Dictionary:
	var rows := []
	rows.append(_row_material_value())
	rows.append(_row_material_drops())
	rows.append(_row_extra_fruit())
	return { title = "MATERIALS", rows = rows }


# main.gd › get_gold_value (enemy kills), coop_service.gd › get_coop_materials_factor
func _row_material_value() -> Dictionary:
	var coop: float = CoopService.get_coop_materials_factor()
	# The game averages with integer division (int / int).
	var gold_drops: int = RunData.sum_all_player_effects(Keys.gold_drops_hash) / _n
	var enemy_gold_drops: int = RunData.sum_all_player_effects(Keys.enemy_gold_drops_hash) / _n
	var avg: int = gold_drops + enemy_gold_drops
	var min_factor: float = float(_main_const("MIN_GOLD_CHANCE", 0.5))
	var value: float = (1.0 + coop) * (1.0 + avg / 100.0)
	var total: float = max(value, min_factor)

	var row := _row("Material value", CS_MULT + _f2(total), _col_mult(total, true), CS_ICON_MATERIAL_BAG)
	row.tip.formula = "(1 + co-op bonus) × (1 + average %%Materials), at least %d%%" % int(round(min_factor * 100))
	row.tip.numbers = "(1 + %s) × (1 + %s) = %s" % [_f2(coop), _num(avg / 100.0), _f2(total)]
	for i in _n:
		var v: int = _effect(Keys.gold_drops_hash, i) + _effect(Keys.enemy_gold_drops_hash, i)
		row.tip.players.append(_player(i, "%Materials", _signed(v) + "%", _col_sign(v, true)))
	row.tip.lines.append("Co-op bonus: (players ÷ (1 + %s × (players − 1)) − 1) × %s" % [
		_num(CoopService.additional_enemies_per_coop_player), _num(CoopService.ADDITIONAL_MATERIALS_FACTOR)])
	row.tip.lines.append("Each material picked up goes to the players in turn (round-robin).")
	if _system_active(CS_SYSTEM_CURSE) or _system_active(CS_SYSTEM_EVOLUTION):
		row.tip.lines.append("Cursed / evolved enemies add their own bonus on top.")
	return row


# main.gd › spawn_loot
func _row_material_drops() -> Dictionary:
	var chance: float = 1.0 if _wave < 5 else max(0.5, 1.0 - _wave * 0.015)
	var horde := false
	if _main != null and _in_wave and "_is_horde_wave" in _main:
		horde = bool(_main.get("_is_horde_wave"))
	if horde:
		chance *= 0.65

	var row := _row("Material drops", _pct(chance), _green, CS_ICON_MATERIAL)
	row.icon_modulate = CS_MATERIAL_MODULATE
	row.tip.formula = "100% until wave 4, then max(50%, 1 − 1.5% × wave); horde waves × 0.65"
	if _wave < 5:
		row.tip.numbers = "wave %d → 100%%" % _wave
	else:
		row.tip.numbers = "max(50%%, 1 − 1.5%% × %d)%s = %s" % [_wave, " × 0.65" if horde else "", _pct(chance)]
	row.tip.lines.append("Bosses and enemies that always drop loot: 100%. Luck doesn't change it.")
	row.tip.same_for_all = true
	return row


# item_service.gd › get_consumable_to_drop (fruit when no other consumable dropped)
func _row_extra_fruit() -> Dictionary:
	var sum: int = RunData.sum_all_player_effects(Keys.enemy_fruit_drops_hash)
	var chance: float = clamp(sum / 100.0, 0.0, 1.0)
	var row := _row("Extra fruit / kill", _pct(chance), _green if chance > 0 else CS_WHITE, CS_ICON_FRUIT)
	row.tip.formula = "Σ %Fruit drops, only when the kill drops no other consumable"
	var standard := _drop_chances(_group_stats(CS_ENEMY_GROUPS[0]), false)
	row.tip.numbers = "standard enemy: (1 − %s) × %s = %s" % [_pct(standard.consumable), _pct(chance), _pct((1.0 - standard.consumable) * chance)]
	for i in _n:
		var v: int = _effect(Keys.enemy_fruit_drops_hash, i)
		row.tip.players.append(_player(i, "%Fruit drops", _signed(v) + "%", _col_sign(v, true)))
	return row


# --- Consumables (standard enemy) ------------------------------------------------

func _section_consumables() -> Dictionary:
	var stats = _group_stats(CS_ENEMY_GROUPS[0])
	var std := _drop_chances(stats, false)
	var luck := _luck_sum()
	var crates := _crates_this_wave()
	var crate_bonus: float = RunData.sum_all_player_effects(Keys.crate_chance_hash) / 100.0
	var rows := []

	# Consumable / kill
	var row := _row("Consumable / kill", _pct(std.consumable), _green, CS_ICON_LUCK)
	row.tip.formula = "min(1, enemy chance × (1 + Σ Luck))" + (" ÷ (1 + endless)" if _is_endless_wave() else "")
	row.tip.numbers = "%s × (1 + %s)%s = %s" % [
		_pct(std.base), _f2(luck), (" ÷ %s" % _f2(1.0 + _endless)) if _is_endless_wave() else "", _pct(std.consumable)]
	_add_luck_players(row)
	row.tip.table = _drop_table()
	rows.append(row)

	# Crate share
	row = _row("Crate share", _pct(min(1.0, std.share)), _green, CS_ICON_CRATE)
	if _in_wave:
		row.note = "of those consumables · %d crate%s this wave" % [crates, "" if crates == 1 else "s"]
	else:
		row.note = "of those consumables"
	row.tip.formula = "enemy chance × (1 + Σ Luck) ÷ (1 + crates this wave) × (1 + Σ %Crate chance)"
	row.tip.numbers = "%s × (1 + %s) ÷ (1 + %d) × (1 + %s) = %s" % [
		_pct(std.item), _f2(luck), crates, _num(crate_bonus), _pct(std.share)]
	_add_luck_players(row)
	for i in _n:
		var v: int = _effect(Keys.crate_chance_hash, i)
		if v != 0:
			row.tip.players.append(_player(i, "%Crate chance", _signed(v) + "%", _col_sign(v, true)))
	row.tip.lines.append("Otherwise the consumable is a fruit.")
	rows.append(row)

	# Crate / kill
	row = _row("Crate / kill", _pct(std.crate), _green, CS_ICON_CRATE)
	row.tip.formula = "consumable / kill × crate share"
	row.tip.numbers = "%s × %s = %s" % [_pct(std.consumable), _pct(min(1.0, std.share)), _pct(std.crate)]
	row.tip.lines.append("Falls with each crate dropped this wave.")
	row.tip.table = _drop_table()
	rows.append(row)

	return { title = "CONSUMABLES · STANDARD ENEMY ONLY", rows = rows }


# main.gd › spawn_consumables + item_service.gd › get_consumable_to_drop.
# Returns { base, item, consumable, share, crate } as fractions.
func _drop_chances(stats, always: bool) -> Dictionary:
	var base := 1.0
	var item := 1.0
	if stats != null:
		base = float(stats.get("base_drop_chance"))
		item = float(stats.get("item_drop_chance"))
		always = always or bool(stats.get("always_drop_consumables"))
	var luck := _luck_sum()
	var crates := _crates_this_wave()

	var consumable: float = min(1.0, base * (1.0 + luck))
	if _is_endless_wave():
		consumable /= (1.0 + _endless)

	var share: float = (item * (1.0 + luck)) / (1.0 + crates)
	share += share * (RunData.sum_all_player_effects(Keys.crate_chance_hash) / 100.0)
	if always and item >= 1.0 and _wave <= RunData.nb_of_waves:
		share = 1.0
	if always:
		consumable = 1.0

	return {
		base = base, item = item, consumable = consumable, share = share,
		crate = consumable * min(1.0, share),
	}


func _drop_table() -> Dictionary:
	var rows := []
	for group in CS_ENEMY_GROUPS:
		var always: bool = group.get("always", false)
		var stats = _group_stats(group)
		if stats == null and not always:
			continue
		var d := _drop_chances(stats, always)
		rows.append([group.label, _pct(d.consumable), _pct(min(1.0, d.share)), _pct(d.crate)])
	rows.append(["Eggs, plants, lungs", "–", "–", "–"])
	return { headers = ["OTHER ENEMIES", "CONSUMABLE", "CRATE SHARE", "CRATE"], rows = rows }


func _add_luck_players(row: Dictionary) -> void:
	for i in _n:
		var v: float = Utils.get_stat(Keys.stat_luck_hash, i)
		row.tip.players.append(_player(i, "Luck %d" % int(v), _signed_f2(v / 100.0), _col_sign(v, true)))


# --- Curse (Abyssal Terrors) -----------------------------------------------------

# curse_scene_effect_behavior.gd (+ .tscn values), curse_enemy_effect_behavior.gd
func _section_curse() -> Dictionary:
	var behavior = _instance(CS_CURSE_SCENE)
	var hp_boost := 150
	var damage_boost := 25
	var speed_boost := 15
	var max_hp_curse := 300
	if behavior != null:
		hp_boost = int(behavior.hp_boost)
		damage_boost = int(behavior.damage_boost)
		speed_boost = int(behavior.speed_boost)
		max_hp_curse = int(_script_const(behavior.get_script(), "MAX_CURSE_HP_BOOST", 300))
		behavior.free()
	var gold: float = float(_script_const(load(CS_CURSE_ENEMY_SCRIPT), "CURSED_ENEMIES_BONUS_GOLD", 0.33))

	var curses := []
	var chances := []
	var sum := 0
	var chance_sum := 0.0
	for i in _n:
		var c: int = int(max(0, Utils.get_max_capped_stat(Keys.stat_curse_hash, i)))
		var ch: float = min(1.0, (Utils.get_curse_factor(c) / 100.0 / 2.0) * (1.0 + (_endless / 2.0)))
		curses.append(c)
		chances.append(ch)
		sum += c
		chance_sum += ch
	_curse_chance = chance_sum / _n
	var avg: float = Utils.average_all_player_stats(Keys.stat_curse_hash)

	var rows := []

	var row := _row("Cursed enemies", _pct(_curse_chance), _red if _curse_chance > 0 else CS_WHITE, CS_ICON_BABY_ALIEN)
	row.icon_outline = Utils.CURSE_COLOR   # the outline cursed enemies get
	row.tip.formula = "average of each player's chance: min(1, curseFactor(curse) ÷ 200" + (" × (1 + endless ÷ 2))" if _endless > 0 else ")")
	var parts := []
	for player_chance in chances:
		parts.append(_pct(player_chance))
	row.tip.numbers = "(%s) ÷ %d = %s" % [PoolStringArray(parts).join(" + "), _n, _pct(_curse_chance)]
	for i in _n:
		row.tip.players.append(_player(i, "Curse %d" % curses[i], _pct(chances[i]), _red if chances[i] > 0 else CS_WHITE))
	row.tip.lines.append("curseFactor(c) = 100 × (1 − 1 ÷ (1 + c ÷ 50))")
	row.tip.lines.append("Bosses and loot aliens are never cursed.")
	rows.append(row)

	var hp: int = hp_boost + int(min(sum, max_hp_curse)) * 2
	row = _row("Cursed HP", "+%d%%" % hp, _red, CS_ICON_MAX_HP)
	row.tip.formula = "+%d%% + 2%% × min(Σ curse, %d)" % [hp_boost, max_hp_curse]
	row.tip.numbers = "+%d%% + 2%% × %d = +%d%%" % [hp_boost, int(min(sum, max_hp_curse)), hp]
	for i in _n:
		row.tip.players.append(_player(i, "Curse", str(curses[i]), _curse_color))
	rows.append(row)

	row = _row("Cursed damage", "+%d%%" % damage_boost, _red, CS_ICON_DAMAGE)
	row.tip.formula = "fixed +%d%%" % damage_boost
	row.tip.same_for_all = true
	rows.append(row)

	row = _row("Cursed speed", "+%d%%" % speed_boost, _red, CS_ICON_SPEED)
	row.tip.formula = "fixed +%d%%" % speed_boost
	row.tip.same_for_all = true
	rows.append(row)

	row = _row("Cursed materials", "+%d%%" % int(round(gold * 100)), _green, CS_ICON_MATERIAL_BAG)
	row.tip.formula = "fixed +%d%% material value" % int(round(gold * 100))
	row.tip.same_for_all = true
	rows.append(row)

	if _endless > 0 and avg > 0:
		var hp_f: float = 1.0 + sqrt(avg) / 10.0
		var dmg_f: float = 1.0 + sqrt(avg) / 25.0
		row = _row("Curse in endless", "HP %s%s · dmg %s%s" % [CS_MULT, _f2(hp_f), CS_MULT, _f2(dmg_f)], _red, CS_ICON_CURSE)
		row.tip.formula = "on the endless part of Enemy HP / damage: HP × (1 + √avg ÷ 10), damage × (1 + √avg ÷ 25)"
		row.tip.numbers = "average curse %s → HP %s%s, damage %s%s" % [_num(avg), CS_MULT, _f2(hp_f), CS_MULT, _f2(dmg_f)]
		for i in _n:
			row.tip.players.append(_player(i, "Curse", _num(Utils.get_stat(Keys.stat_curse_hash, i)), _curse_color))
		rows.append(row)

	var bar_tip := _tip()
	bar_tip.formula = "Σ of all players' curse; the cursed HP boost stops growing at %d" % max_hp_curse
	bar_tip.numbers = "Σ %d · average %s (used in endless)" % [sum, _num(avg)]
	for i in _n:
		bar_tip.players.append(_player(i, "Curse", str(curses[i]), _curse_color))

	return {
		title = "CURSE · ABYSSAL TERRORS",
		bar = {
			kind = "curse", label = "Team Curse", value = sum, max = max_hp_curse,
			icon = _icon(CS_ICON_CURSE), color = _curse_color,
			note_left = "Σ of all players · average %s" % _num(avg),
			note_right = "HP boost maxes at %d" % max_hp_curse,
			tip = bar_tip,
		},
		rows = rows,
	}


# --- Cursed + evolved -------------------------------------------------------------

# Both scene behaviors react to enemy_respawned; the curse one runs first
# (effect_behavior_service.tscn order) and sets can_be_boosted = false, so an
# evolved cursed enemy only keeps the curse boost. main.gd › get_gold_value sums
# get_gold_value_modifier() of every behavior on the enemy.
func _section_cursed_and_evolved() -> Dictionary:
	var curse_gold: float = float(_script_const(load(CS_CURSE_ENEMY_SCRIPT), "CURSED_ENEMIES_BONUS_GOLD", 0.33))
	var evo_gold: float = float(_script_const(load(CS_MECA_ENEMY_SCRIPT), "MECA_ENEMIES_BONUS_GOLD", 0.33))
	var chance: float = _curse_chance * _evolved_chance
	var rows := []

	var row := _row("Spawn chance", _pct(chance), _red if chance > 0 else CS_WHITE, CS_ICON_BABY_ALIEN)
	row.icon_outline = Utils.CURSE_COLOR   # the outline cursed enemies get
	row.tip.formula = "cursed chance × evolved chance (two independent rolls at spawn)"
	row.tip.numbers = "%s × %s = %s of all enemies" % [_c(_pct(_curse_chance), _curse_color), _pct(_evolved_chance), _c(_pct(chance), _red)]
	row.tip.lines.append("The curse rolls first and blocks the evolution boost: these enemies get the curse boost only.")
	row.tip.lines.append("They still become %s / %s: evolved look, drop %s or the %s, no evolution fruit." % [
		_c("meca", _meca_color), _c("mutant", _mutant_color), _c("meca parts", _meca_color), _c("flask", _mutant_color)])
	row.tip.lines.append("Bosses and loot aliens are never cursed.")
	rows.append(row)

	var total: int = int(round((curse_gold + evo_gold) * 100))
	row = _row("Materials", "+%d%%" % total, _green, CS_ICON_MATERIAL_BAG)
	row.tip.formula = "cursed + evolved material bonus"
	row.tip.numbers = "%s cursed + %d%% evolved = %s" % [
		_c("+%d%%" % int(round(curse_gold * 100)), _curse_color), int(round(evo_gold * 100)), _c("+%d%%" % total, _green)]
	row.tip.same_for_all = true
	rows.append(row)

	return { title = "CURSED + EVOLVED · BOTH DLCS", rows = rows }


# --- Evolution (Primal Dread) -----------------------------------------------------

# global/team_evolution.gd, evolution_scene_effect_behavior.gd, dlc_2_data.gd
func _section_evolution() -> Dictionary:
	var team = TeamEvolution.new()
	var elite_mult: float = float(_script_const(team.get_script(), "ELITE_CHANCE_MULTIPLIER", 4.0))

	# Same as TeamEvolution._init, but with the wave the values apply to
	# (TeamEvolution uses RunData.current_wave, which is the last wave in the shop).
	var evolutions := []
	var player_chances := []
	var chance := 0.0
	var elite := 0.0
	var signed_sum := 0.0
	for i in _n:
		var evolution: float = _effect(Keys.stat_evolution_hash, i)
		var chance_stat: float = _effect(Keys.enemy_evolution_chance_hash, i)
		var weighted: float = abs(evolution * (1.0 + chance_stat / 100.0))
		var pc: float = Utils.get_evolution_factor(weighted) / 100.0 / 2.0 * (1.0 + _endless / 2.0)
		chance += min(1.0, pc)
		elite += min(1.0, pc * elite_mult)
		evolutions.append(evolution)
		player_chances.append(min(1.0, pc))
		signed_sum += evolution
	chance /= _n
	elite /= _n
	var has_camp: bool = team.has_any_camp()
	_evolved_chance = chance if has_camp else 0.0

	var behavior = _instance(CS_EVOLUTION_SCENE)
	var threshold: int = 30
	if behavior != null:
		threshold = int(_script_const(behavior.get_script(), "THRESHOLD_BOSS_EVOLUTION", 30))

	var rows := []

	# Evolved enemies
	var row := _row("Evolved enemies", _pct(_evolved_chance), CS_WHITE, CS_ICON_EVOLUTION)
	row.tip.formula = "average of each player's chance: min(1, evoFactor(|Evolution| × (1 + %%Evolution chance)) ÷ 200%s)" % (" × (1 + endless ÷ 2)" if _endless > 0 else "")
	var parts := []
	for player_chance in player_chances:
		parts.append(_pct(player_chance))
	row.tip.numbers = "(%s) ÷ %d = %s" % [PoolStringArray(parts).join(" + "), _n, _pct(chance)]
	for i in _n:
		row.tip.players.append(_player(i, "Evolution %s" % _signed(evolutions[i]), _pct(player_chances[i]), _evo_color(evolutions[i], i)))
	row.tip.lines.append("evoFactor(x) = 100 × (1 − 1 ÷ (1 + x ÷ 50))")
	if not has_camp:
		row.tip.lines.append("No player is in a camp yet: no enemy evolves.")
	row.tip.lines.append("Loot aliens never evolve.")
	rows.append(row)

	# Evolved elites (only zones with meca / mutant elites use team.elite_chance)
	if ZoneService.has_evolved_elites(RunData.current_zone):
		var elite_value: float = elite if has_camp else 0.0
		row = _row("Evolved elites", _pct(elite_value), CS_WHITE, "")
		row.tip.formula = "like Evolved enemies, each player's chance × %s (max 100%%), averaged" % _num(elite_mult)
		row.tip.numbers = "%s" % _pct(elite_value)
		for i in _n:
			row.tip.players.append(_player(i, "Evolution %s" % _signed(evolutions[i]), _pct(min(1.0, player_chances[i] * elite_mult)), _evo_color(evolutions[i], i)))
		row.tip.lines.append("Rolled once per elite wave: the elite is replaced by a meca or mutant elite of this zone.")
		rows.append(row)

	# Meca : Mutant
	var total_weight: float = team.meca_weight + team.mutant_weight
	if total_weight > 0:
		var meca_share: int = int(round(team.meca_weight / total_weight * 100.0))
		row = _row("Meca : Mutant", "", CS_WHITE, "")
		row.value_parts = [[str(meca_share), _meca_color], [" : ", CS_WHITE], [str(100 - meca_share), _mutant_color]]
		row.tip.formula = "share of positive (meca) and negative (mutant) Evolution"
		row.tip.numbers = "%s : %s" % [_c(_num(team.meca_weight), _meca_color), _c(_num(team.mutant_weight), _mutant_color)]
		for i in _n:
			row.tip.players.append(_player(i, "Evolution", _signed(evolutions[i]), _evo_color(evolutions[i], i)))
		row.tip.lines.append("Dual-camp characters count fully for both camps.")
		rows.append(row)

	# Boosts
	if behavior != null:
		if team.meca_weight > 0:
			rows.append(_boost_row(behavior, true, team.meca_magnitude))
		if team.mutant_weight > 0:
			rows.append(_boost_row(behavior, false, team.mutant_magnitude))
		behavior.free()

	# Boss evolved
	var always_boss: bool = abs(signed_sum) > threshold
	var boss_chance: float = 1.0 if always_boss else chance
	row = _row("Boss evolved", _pct(boss_chance), CS_WHITE, "")
	row.note = "always when |Σ Evolution| > %d (now %s)" % [threshold, _num(signed_sum)]
	row.tip.formula = "100%% when |Σ Evolution| > %d, otherwise the Evolved enemies chance" % threshold
	row.tip.numbers = "|%s| %s %d → %s" % [_num(signed_sum), ">" if always_boss else "≤", threshold, _pct(boss_chance)]
	for i in _n:
		row.tip.players.append(_player(i, "Evolution", _signed(evolutions[i]), _evo_color(evolutions[i], i)))
	row.tip.lines.append("Σ uses the signed values: opposite camps cancel out.")
	rows.append(row)

	# DLC drops
	var dlc = ItemService.get_dlc_data_by_id(CS_DLC_EVOLUTION)
	if dlc != null:
		rows.append(_row_evolution_fruit(dlc, evolutions))
		rows.append(_row_flask(dlc))
		rows.append(_row_meca_parts(dlc))

	var bar_tip := _tip()
	bar_tip.formula = "Σ of all players' Evolution; mutant fills left, meca fills right"
	bar_tip.numbers = "Σ %s · mutant %s · meca %s" % [_num(signed_sum), _num(team.mutant_weight), _num(team.meca_weight)]
	for i in _n:
		bar_tip.players.append(_player(i, "Evolution", _signed(evolutions[i]), _evo_color(evolutions[i], i)))

	var sum_color := CS_WHITE
	if signed_sum > 0:
		sum_color = _meca_color
	elif signed_sum < 0:
		sum_color = _mutant_color

	return {
		title = "EVOLUTION · PRIMAL DREAD",
		bar = {
			kind = "evolution", label = "Team Evolution", value = signed_sum, max = 100.0,
			meca = team.meca_weight, mutant = team.mutant_weight,
			icon = _icon(CS_ICON_EVOLUTION), color = sum_color,
			meca_color = _meca_color, mutant_color = _mutant_color,
			tip = bar_tip,
		},
		rows = rows,
	}


func _boost_row(behavior, is_meca: bool, magnitude: float) -> Dictionary:
	var args = behavior.call("_get_meca_boost_args" if is_meca else "_get_mutant_boost_args", magnitude)
	var color: Color = _meca_color if is_meca else _mutant_color
	var row := _row("Meca boost" if is_meca else "Mutant boost", "+%d%% HP" % int(args.hp_boost), color, CS_ICON_BABY_ALIEN)
	# The outline evolved enemies get (meca / mutant_enemy_effect_behavior.gd).
	row.icon_outline = Utils.MECA_COLOR if is_meca else Utils.MUTANT_COLOR
	row.note = "dmg +%d%% · speed +%d%%" % [int(args.damage_boost), int(args.speed_boost)]
	if is_meca:
		row.tip.formula = "HP +%d%% + %d%% × min(m, 300); damage %d–%d%%, speed %d–%d%% (√ scaled up to m = 100)" % [
			behavior.hp_boost_meca, behavior.hp_boost_per_evolution_meca,
			behavior.damage_boost_meca_min, behavior.damage_boost_meca_max,
			behavior.speed_boost_meca_min, behavior.speed_boost_meca_max]
	else:
		row.tip.formula = "HP +%d%% + %s%% × min(m, 300); damage %d–%d%% (linear up to m = 150), speed %d–%d%% (√ scaled up to m = 100)" % [
			behavior.hp_boost_mutant, _num(behavior.hp_boost_per_evolution_mutant),
			behavior.damage_boost_mutant_min, behavior.damage_boost_mutant_max,
			behavior.speed_boost_mutant_min, behavior.speed_boost_mutant_max]
	row.tip.numbers = "m = %s → HP +%d%%, damage +%d%%, speed +%d%%" % [
		_num(magnitude), int(args.hp_boost), int(args.damage_boost), int(args.speed_boost)]
	row.tip.lines.append("m = average Evolution of the %s players." % ("meca" if is_meca else "mutant"))
	row.tip.lines.append("Not on cursed enemies (they keep the curse boost).")
	for i in _n:
		var evo: float = _effect(Keys.stat_evolution_hash, i)
		var in_camp: bool = RunData.is_dual_evolution(i) and evo != 0
		if not in_camp:
			in_camp = evo > 0 if is_meca else evo < 0
		if in_camp:
			row.tip.players.append(_player(i, "Evolution", _signed(evo), _evo_color(evo, i)))
	return row


# dlc_2_data.gd › get_evolution_fruit_to_drop, main.gd › spawn_evolution_fruit
func _row_evolution_fruit(dlc, evolutions: Array) -> Dictionary:
	var base: float = float(dlc.get("evolution_fruit_base_chance")) * _drop_mult()
	var row := _row("Evolution fruit / kill", _pct(base), CS_WHITE, CS_ICON_MUTANT_FRUIT)
	row.icon2 = _icon(CS_ICON_MECA_FRUIT)
	row.note = "non-evolved enemies · killer's camp picks it · no camp or both camps: 50/50"
	row.tip.formula = "%s per kill of a non-evolved enemy; the killer's camp picks the fruit" % _pct(base)
	row.tip.numbers = "drop chance per kill, meca · mutant fruit"
	var lock: float = float(_script_const(ItemService.get_script(), "EVOLUTION_CAMP_LOCK_THRESHOLD", 2.0))
	var meca_fruit = dlc.get("meca_fruit")
	var mutant_fruit = dlc.get("mutant_fruit")
	for i in _n:
		var evo: float = evolutions[i]
		var meca_banned: bool = meca_fruit != null and RunData.is_consumable_banned(meca_fruit, i)
		var mutant_banned: bool = mutant_fruit != null and RunData.is_consumable_banned(mutant_fruit, i)
		var meca := 0.0
		var camp := "no camp"
		if meca_banned and mutant_banned:
			meca = -1.0
			camp = "both fruits banned"
		elif meca_banned:
			meca = 0.0
		elif mutant_banned:
			meca = 1.0
		elif RunData.is_meca_only(i):
			meca = 1.0
			camp = "meca"
		elif RunData.is_mutant_only(i):
			meca = 0.0
			camp = "mutant"
		elif RunData.is_dual_evolution(i):
			meca = 0.5
			camp = "both camps"
		elif evo > lock:
			meca = 1.0
			camp = "meca"
		elif evo < -lock:
			meca = 0.0
			camp = "mutant"
		else:
			meca = 0.5
		var text: String
		if meca < 0:
			text = "0%"
		else:
			text = "%s · %s" % [_c(_pct(base * meca), _meca_color), _c(_pct(base * (1.0 - meca)), _mutant_color)]
		row.tip.players.append(_player(i, "Evolution %s · %s" % [_signed(evo), camp], text, CS_WHITE))
	return row


# dlc_2_data.gd › get_mutation_fruit_to_drop (the "mutation fruit" is the flask)
func _row_flask(dlc) -> Dictionary:
	var base: float = dlc.get_mutation_fruit_base_chance()
	var bonus: float = RunData.sum_all_player_effects(Keys.mutation_fruit_chance_hash) / 100.0
	var pity_scale: float = float(dlc.get("mutation_fruit_pity_scale"))
	var misses: int = RunData.mutation_fruit_misses
	var pity: float = 1.0 + float(misses) / pity_scale
	var dropped: int = RunData.mutation_fruits_dropped_this_wave
	var dim: float = dlc._get_drop_diminishing(dropped)
	var enough: bool = dlc._has_enough_items_for_mutation_fruit()
	var min_items: int = int(dlc.get("mutation_fruit_min_items"))
	var chance: float = 0.0
	if enough:
		chance = min(1.0, base * _drop_mult() * pity * (1.0 + bonus)) / dim

	var row := _row("Mutation flask / mutant kill", _pct(chance), _mutant_color, CS_ICON_FLASK)
	row.note = "needs %d mutable items · rises with each miss" % min_items
	row.tip.formula = "min(1, %s × pity × (1 + Σ %%Flask chance)) ÷ (1 + %s × flasks this wave)" % [
		_pct(base), _num(dlc.get("evolution_drop_diminishing"))]
	row.tip.numbers = "min(1, %s × %s × (1 + %s)) ÷ %s = %s" % [_pct(base), _f2(pity), _num(bonus), _f2(dim), _pct(chance)]
	row.tip.lines.append("pity = 1 + misses ÷ %s (now %d misses, team-wide); %d flask%s this wave." % [
		_num(pity_scale), misses, dropped, "" if dropped == 1 else "s"])
	if not enough:
		row.tip.lines.append("No player has %d items that can mutate: no flask drops." % min_items)
	row.tip.lines.append("Only mutant enemies drop it.")
	for i in _n:
		var v: int = _effect(Keys.mutation_fruit_chance_hash, i)
		if v != 0:
			row.tip.players.append(_player(i, "%Flask chance", _signed(v) + "%", _col_sign(v, true)))
	return row


# dlc_2_data.gd › get_meca_parts_to_drop
func _row_meca_parts(dlc) -> Dictionary:
	var base: float = float(dlc.get("meca_parts_chance"))
	var pity_scale: float = float(dlc.get("mutation_fruit_pity_scale"))
	var misses: int = RunData.meca_parts_drop_misses
	var pity: float = 1.0 + float(misses) / pity_scale
	var dropped: int = RunData.meca_parts_dropped_this_wave
	var dim: float = dlc._get_drop_diminishing(dropped)
	var chance: float = min(1.0, base * _drop_mult() * pity) / dim

	var row := _row("Meca parts / meca kill", _pct(chance), _meca_color, CS_ICON_MECA_PARTS)
	row.note = "rises with each miss · less after each drop"
	row.tip.formula = "min(1, %s × pity) ÷ (1 + %s × parts this wave)" % [_pct(base), _num(dlc.get("evolution_drop_diminishing"))]
	row.tip.numbers = "min(1, %s × %s) ÷ %s = %s" % [_pct(base), _f2(pity), _f2(dim), _pct(chance)]
	row.tip.lines.append("pity = 1 + misses ÷ %s (now %d misses, team-wide); %d dropped this wave." % [_num(pity_scale), misses, dropped])
	row.tip.lines.append("Only meca enemies drop them.")
	row.tip.same_for_all = true
	return row


# --- Run state helpers -------------------------------------------------------------

# Curse / Evolution on for THIS run: the switches as they were when the run
# started (saved with the run), not the menu selection (PLAN.md › DLC rule).
func _system_active(system: String) -> bool:
	var run_stats = RunData.get("active_dlc_stats")   # game 1.2.0.5+
	if run_stats is Array:
		return run_stats.has(system)                  # [] = both switches off
	# Game 1.2.0.4: no switch, the DLC decides.
	return _has_dlc(CS_DLC_CURSE if system == CS_SYSTEM_CURSE else CS_DLC_EVOLUTION)


# DLC active for the run. On 1.2.0.5+ only the fallback of _system_active().
func _has_dlc(id: String) -> bool:
	var ids = RunData.get("active_update_data_ids")
	if ids is Array and not ids.empty():
		return id in ids
	return id in ProgressData.active_update_data


func _on_end_run() -> bool:
	var tree = Engine.get_main_loop()
	if not (tree is SceneTree):
		return false
	return tree.current_scene is BaseEndRun   # end_run.gd / coop_end_run.gd


func _find_main():
	var tree = Engine.get_main_loop()
	if not (tree is SceneTree):
		return null
	var scene = tree.current_scene
	if scene != null and "_items_spawned_this_wave" in scene:
		return scene
	return null


func _crates_this_wave() -> int:
	if _main != null and _in_wave:
		return int(_main.get("_items_spawned_this_wave"))
	return 0


func _is_endless_wave() -> bool:
	return _wave > RunData.nb_of_waves


func _luck_sum() -> float:
	var luck := 0.0
	for i in _n:
		luck += Utils.get_stat(Keys.stat_luck_hash, i) / 100.0
	return luck


func _drop_mult() -> float:
	var mult = DebugService.get("evolution_consumables_drop_mult")
	return 1.0 if mult == null else float(mult)


# Player effect with a default, so a key a DLC adds never breaks the page.
func _effect(key: int, player_index: int):
	var effects: Dictionary = RunData.get_player_effects(player_index)
	var v = effects.get(key, 0)
	if v is int or v is float:
		return v
	return 0


func _group_stats(group: Dictionary):
	var path: String = group.get("stats", "")
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path)


func _main_const(name: String, default):
	return _script_const(load(CS_MAIN_SCRIPT) if ResourceLoader.exists(CS_MAIN_SCRIPT) else null, name, default)


func _script_const(script, name: String, default):
	if script == null or not script.has_method("get_script_constant_map"):
		return default
	return script.get_script_constant_map().get(name, default)


func _instance(path: String):
	if not ResourceLoader.exists(path):
		return null
	var scene = load(path)
	if not (scene is PackedScene):
		return null
	return scene.instance()   # not added to the tree: _ready never runs


func _read_colors() -> void:
	_green = _settings_color("color_positive", Color(0, 1, 0))
	_red = _settings_color("color_negative", Color(1, 0, 0))
	_curse_color = Utils.CURSE_COLOR
	var curse_stat = ItemService.get_stat(Keys.stat_curse_hash)
	if curse_stat != null and curse_stat.get("color_override") is Color:
		_curse_color = curse_stat.color_override
	_meca_color = Utils.get_evolution_color(1.0)
	_mutant_color = Utils.get_evolution_color(-1.0)


func _settings_color(key: String, default: Color) -> Color:
	var value = ProgressData.settings.get(key)
	if value is Color:
		return value
	if typeof(value) == TYPE_STRING and value != "":
		return Color(value)
	return default


func _evo_color(evolution: float, player_index: int) -> Color:
	if RunData.is_dual_evolution(player_index) and evolution != 0:
		return CS_WHITE
	if evolution > 0:
		return _meca_color
	if evolution < 0:
		return _mutant_color
	return CS_WHITE


# --- Row / text helpers ---------------------------------------------------------------

func _row(label: String, value: String, color: Color, icon_path: String) -> Dictionary:
	return {
		label = label, note = "", value = value, value_parts = [], color = color,
		icon = _icon(icon_path), icon2 = null, icon_modulate = CS_WHITE,
		icon_outline = Color(0, 0, 0, 0),   # alpha 0 = no outline
		tip = _tip(),
	}


func _tip() -> Dictionary:
	return { formula = "", numbers = "", players = [], lines = [], table = {}, same_for_all = false }


func _player(player_index: int, text: String, value: String, color: Color) -> Dictionary:
	return { player = player_index, text = text, value = value, color = color }


func _icon(path: String):
	if path == "":
		return null
	if _icons.has(path):
		return _icons[path]
	var tex = null
	if ResourceLoader.exists(path):
		tex = load(path)
	_icons[path] = tex
	return tex


# Green = good for the players, red = bad, white = no effect.
func _col_sign(value: float, higher_is_good: bool) -> Color:
	if value == 0:
		return CS_WHITE
	return _green if (value > 0) == higher_is_good else _red


func _col_mult(value: float, higher_is_good: bool) -> Color:
	if abs(value - 1.0) < 0.0005:
		return CS_WHITE
	return _col_sign(value - 1.0, higher_is_good)


func _c(text: String, color: Color) -> String:
	return "[color=#%s]%s[/color]" % [color.to_html(false), text]


func _pct(fraction: float) -> String:
	var v: float = fraction * 100.0
	if v == 0:
		return "0%"
	if v >= 50 or (v >= 1 and abs(v - round(v)) < 0.005):
		return "%d%%" % int(round(v))
	if v >= 1:
		return "%.1f%%" % v
	if v >= 0.1:
		return "%.2f%%" % v
	return "%.3f%%" % v


func _f2(value: float) -> String:
	return "%.2f" % value


func _num(value) -> String:
	var v: float = float(value)
	if abs(v - round(v)) < 0.0005:
		return str(int(round(v)))
	return ("%.2f" % v).rstrip("0").rstrip(".")


func _signed(value) -> String:
	var s := _num(value)
	return ("+" + s) if float(value) > 0 else s


func _signed_f2(value: float) -> String:
	return ("+%.2f" % value) if value > 0 else ("%.2f" % value)
