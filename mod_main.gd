extends Node

# Co-op Stats for Brotato (1.2.0.4, 1.2.0.5 / 1.2.0.6)
# Adds a Co-op Stats page to every player's stats carousel in co-op (through Tab
# Manager, SCOPE_COOP_PAGE): how the team's stats combine into the numbers the
# game actually uses. In the co-op pause menu (tab buttons, no carousel) it is
# a tab button with the Community Support icon. Nothing is shown in solo.
#
# coop_stats.gd       computes every row from the live run (game functions/constants)
# coop_stats_view.gd  draws the rows into Tab Manager's container
# coop_stats_row.gd   one row; shows its tooltip on mouse hover

const LOG_NAME := "CoopStats"
const CS_MOD_ID := "GriEd-CoopStats"
const CS_TAB_MANAGER_PATH := "/root/ModLoader/GriEd-TabManager"

# Hover label of the tab button in the co-op pause menu.
const CS_TAB_LABEL := "Co-op Stats"
# Tab button icon (co-op pause menu): the Community Support item.
const CS_TAB_ICON := "res://items/all/00_base_game/community_support/community_support_icon.png"
# The icon only fills x 6-88 / y 9-88 of its 96x96 image: crop the empty border.
const CS_TAB_ICON_REGION := Rect2(6, 9, 83, 80)
const CS_TAB_TITLE := "Co-op Stats"   # co-op page title
const CS_TAB_ORDER := 900             # high: comes after other mods' pages

const CS_CALC := "res://mods-unpacked/GriEd-CoopStats/coop_stats.gd"
const CS_VIEW := "res://mods-unpacked/GriEd-CoopStats/coop_stats_view.gd"

var mod_dir_path := ""
var _cs_tab_manager = null
var _cs_calc = null
var _cs_view = null
var _cs_run_data_connected := false


func _init() -> void:
	mod_dir_path = get_script().resource_path.get_base_dir()


func _ready() -> void:
	# get_node only works from _ready (ModLoader adds mod_main to the tree after _init).
	_cs_tab_manager = get_node_or_null(CS_TAB_MANAGER_PATH)
	if _cs_tab_manager == null or not _cs_tab_manager.has_method("register_tab"):
		ModLoaderLog.error("Tab Manager not found: the Co-op Stats page can't be added", LOG_NAME)
		return

	_cs_calc = load(CS_CALC).new()
	_cs_view = load(CS_VIEW).new()

	var _ok = _cs_tab_manager.register_tab({
		id = CS_MOD_ID,
		label = CS_TAB_LABEL,
		title = CS_TAB_TITLE,
		icon = CS_TAB_ICON,
		icon_region = CS_TAB_ICON_REGION,
		scope = _cs_tab_manager.SCOPE_COOP_PAGE,
		order = CS_TAB_ORDER,
		build = funcref(self, "_cs_build"),
		refresh = funcref(self, "_cs_build"),   # fill() empties the container first
		is_available = funcref(self, "_cs_is_available"),
	})
	# RunData (an autoload added after ModLoader) may not be in the tree yet.
	call_deferred("_cs_connect_run_data")


func _cs_is_available() -> bool:
	_cs_connect_run_data()
	return RunData.is_coop_run


func _cs_build(container: VBoxContainer, player_index: int) -> void:
	var data: Dictionary = _cs_calc.compute()
	_cs_view.fill(container, data, player_index)


# The page shows team values: any player's stats change changes every page.
func _cs_connect_run_data() -> void:
	if _cs_tab_manager == null or _cs_run_data_connected:
		return
	if not RunData.has_signal("stats_updated"):
		return
	_cs_run_data_connected = true
	var _e = RunData.connect("stats_updated", self, "_cs_on_stats_updated")


func _cs_on_stats_updated(_player_index: int) -> void:
	# Lazy in Tab Manager: only rebuilds pages that are on screen.
	_cs_tab_manager.request_refresh(CS_MOD_ID, -1)
