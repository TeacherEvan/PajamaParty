extends Control
## Compact side-panel dashboard for the world systems (seasons / research /
## missions / wildlife / elements). Consumes only the public GameDirector API.
##
## Every director call is guarded with has_method() and every result is
## type-checked, so a director that has not implemented the expansion yet (or
## no director at all) renders an honest "offline" state instead of crashing.
##
## Phase 2 additions: Faction Select tab, Era & Agenda tab with draw mechanics,
## MetaProgress integration for Career Points and persistent Agenda Deck.

const CodexThemeScript = preload("res://theme/codex_theme.gd")

const OFFLINE := "offline"
const OFFLINE_NOTE := "offline — no director on file. Awaiting paperwork."
const MAX_MISSION_ACCEPTS := 3
const MAX_AGENDA_CARDS := 10
const AGENDA_DRAW_COUNT := 3

## World signals the panel subscribes to. The first four are the original set;
## the expansion set is guarded the same way so an older director simply never
## emits them and the panel still renders honestly.
const WORLD_SIGNALS: Array[String] = [
	"season_changed", "technology_researched", "mission_completed", "wildlife_spawned",
]
const EXPANSION_SIGNALS: Array[String] = ["era_changed", "agenda_played", "enemy_action"]

signal faction_selected(faction_id: String)

@onready var _tab_bar: TabContainer = $Panel/Scroll/Content/TabBar
@onready var _title: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Title
@onready var _season_name: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Season/Name
@onready var _season_meta: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Season/Meta
@onready var _season_bar: ProgressBar = $Panel/Scroll/Content/TabBar/DashboardTab/Season/Bar
@onready var _season_offline: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Season/Offline
@onready var _tech_count: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Tech/Count
@onready var _tech_available: VBoxContainer = $Panel/Scroll/Content/TabBar/DashboardTab/Tech/Available
@onready var _tech_offline: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Tech/Offline
@onready var _mission_active: VBoxContainer = $Panel/Scroll/Content/TabBar/DashboardTab/Missions/Active
@onready var _mission_available: VBoxContainer = $Panel/Scroll/Content/TabBar/DashboardTab/Missions/Available
@onready var _mission_offline: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Missions/Offline
@onready var _wildlife_count: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Wildlife/Count
@onready var _wildlife_top: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Wildlife/Top
@onready var _wildlife_offline: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Wildlife/Offline
@onready var _element_name: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Elements/Name
@onready var _element_matchups: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Elements/Matchups
@onready var _element_offline: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Elements/Offline
@onready var _era_name: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Era/Name
@onready var _era_progress: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Era/Progress
@onready var _era_advance: Button = $Panel/Scroll/Content/TabBar/DashboardTab/Era/Advance
@onready var _era_offline: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Era/Offline
@onready var _agenda_count: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Agenda/Count
@onready var _agenda_cards: VBoxContainer = $Panel/Scroll/Content/TabBar/DashboardTab/Agenda/Cards
@onready var _agenda_effects: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Agenda/Effects
@onready var _agenda_offline: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Agenda/Offline
@onready var _enemy_state: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Enemy/State
@onready var _enemy_ai: Button = $Panel/Scroll/Content/TabBar/DashboardTab/Enemy/AIToggle
@onready var _enemy_offline: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Enemy/Offline
@onready var _resources: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Resources
@onready var _status: Label = $Panel/Scroll/Content/TabBar/DashboardTab/Status
@onready var _refresh_timer: Timer = $RefreshTimer

# Era & Agenda tab nodes
@onready var _era_current_name: Label = $Panel/Scroll/Content/TabBar/EraAgendaTab/EraCurrent/EraCurrentName
@onready var _era_current_desc: Label = $Panel/Scroll/Content/TabBar/EraAgendaTab/EraCurrent/EraCurrentDesc
@onready var _era_current_req: Label = $Panel/Scroll/Content/TabBar/EraAgendaTab/EraCurrent/EraCurrentRequirement
@onready var _era_roster_list: VBoxContainer = $Panel/Scroll/Content/TabBar/EraAgendaTab/EraRoster/EraRosterList
@onready var _agenda_draw_state: Label = $Panel/Scroll/Content/TabBar/EraAgendaTab/AgendaSection/AgendaDrawState
@onready var _agenda_draw_options: VBoxContainer = $Panel/Scroll/Content/TabBar/EraAgendaTab/AgendaSection/AgendaDrawOptions
@onready var _agenda_chosen: Label = $Panel/Scroll/Content/TabBar/EraAgendaTab/AgendaSection/AgendaChosen
@onready var _career_points_label: Label = $Panel/Scroll/Content/TabBar/EraAgendaTab/MetaProgressSection/CareerPointsLabel
@onready var _agenda_deck_label: Label = $Panel/Scroll/Content/TabBar/EraAgendaTab/MetaProgressSection/AgendaDeckLabel
@onready var _resources2: Label = $Panel/Scroll/Content/TabBar/EraAgendaTab/Resources2
@onready var _status2: Label = $Panel/Scroll/Content/TabBar/EraAgendaTab/Status2

# Faction Select tab nodes
@onready var _faction_list: VBoxContainer = $Panel/Scroll/Content/TabBar/FactionSelectTab/FactionList
@onready var _faction_offline: Label = $Panel/Scroll/Content/TabBar/FactionSelectTab/FactionOffline

var _director: Node = null
var _tick_tracked: int = 0
var _season_id_tracked: String = ""
var _ai_enabled: bool = false
var _agenda_result: Dictionary = {}

# Faction selection state
var _faction_db: Node = null
var _all_factions: Array[Dictionary] = []
var _selected_faction_id: String = ""

# Agenda draw state
var _pending_draw: Array[Dictionary] = []
var _drawn_this_era: bool = false
var _chosen_cards_this_match: Array[String] = []

# Buttons are rebuilt on every refresh; keep the list so signals can be
# disconnected before a node is freed (no double-fire from stale callbacks).
var _tech_buttons: Array[Button] = []
var _mission_buttons: Array[Button] = []
var _agenda_buttons: Array[Button] = []
var _era_roster_buttons: Array[Button] = []
var _faction_buttons: Array[Button] = []
var _draw_buttons: Array[Button] = []


func _ready() -> void:
	CodexThemeScript.apply(self)
	# These buttons are authored in the scene (never rebuilt on refresh),
	# so wire them once here. The card buttons are dynamic and wired in _add_button.
	_era_advance.pressed.connect(_on_advance_pressed)
	_enemy_ai.pressed.connect(_on_ai_toggle_pressed)
	_refresh_timer.timeout.connect(refresh)
	_tab_bar.tab_changed.connect(_on_tab_changed)
	refresh()


func _exit_tree() -> void:
	_disconnect_director()


## -------------------------------------------------------------------------
## Public API (frozen cross-scope contract)
## -------------------------------------------------------------------------

## The host scene places this panel in a short top-right slot. Without this the
## VBox's combined minimum size makes the root grow past the viewport and clip
## its last buttons; returning zero lets the Panel/Scroll honour the host rect.
func _get_minimum_size() -> Vector2:
	return Vector2.ZERO


func setup(director: Node) -> void:
	_disconnect_director()
	if director == null or not is_instance_valid(director):
		_director = null
		refresh()
		return
	_director = director
	# Drop any faction selected under the previous director so the live faction
	# is the only one marked ACTIVE/disabled after a rebind (e.g. key 2 swap).
	_selected_faction_id = _get_current_faction_id()
	_tick_tracked = 0
	_season_id_tracked = ""
	_ai_enabled = false
	_agenda_result = {}
	_pending_draw.clear()
	_drawn_this_era = false
	_chosen_cards_this_match.clear()

	# Resolve FactionDatabase autoload
	_faction_db = get_node_or_null("/root/FactionDatabase")
	_load_all_factions()

	# Late subscribers still catch the next tick / season transition.
	if _director.has_signal("sim_tick"):
		_director.connect("sim_tick", Callable(self, "_on_sim_tick"))
	for sig in WORLD_SIGNALS + EXPANSION_SIGNALS:
		if _director.has_signal(sig):
			_director.connect(sig, _world_signal_callable(sig))
	refresh()


func refresh() -> void:
	if not is_node_ready():
		return
	# The RefreshTimer rebuilds dynamic buttons ~2.5 times/s. Remember which
	# button (identified by its bound id and parent container) had keyboard
	# focus so the replacement can be re-focused after the rebuild.
	var viewport: Viewport = get_viewport()
	var focus_owner: Control = (viewport.gui_get_focus_owner() as Control) if viewport != null else null
	var focus_id: String = ""
	var focus_path: String = ""
	if focus_owner is Button and is_instance_valid(focus_owner):
		focus_id = _button_bound_id(focus_owner as Button)
		if not focus_id.is_empty() and focus_owner.get_parent() != null:
			focus_path = str(focus_owner.get_parent().get_path())

	var online: bool = _has_director()
	_status.text = ("LIVE — figures update on their own. No signature required." if online else OFFLINE_NOTE)
	_status2.text = _status.text

	_refresh_season(online)
	_refresh_tech(online)
	_refresh_missions(online)
	_refresh_wildlife(online)
	_refresh_elements(online)
	_refresh_era(online)
	_refresh_agenda(online)
	_refresh_enemy(online)
	_refresh_era_agenda_tab(online)
	_refresh_faction_select_tab(online)
	_refresh_meta_progress()
	_restore_button_focus(focus_id, focus_path)

	if online and _director.has_method("get_resources"):
		var res_text: String = "Resources: " + _format_resources(_call_dict("get_resources"))
		_resources.text = res_text
		_resources2.text = res_text
	else:
		_resources.text = "Resources: " + OFFLINE
		_resources2.text = _resources.text


## -------------------------------------------------------------------------
## Tab handling
## -------------------------------------------------------------------------

func _on_tab_changed(tab_index: int) -> void:
	# Force a refresh when switching tabs so the newly visible tab is current.
	call_deferred("refresh")


## -------------------------------------------------------------------------
## Faction Select Tab
## -------------------------------------------------------------------------

func _load_all_factions() -> void:
	_all_factions.clear()
	if _faction_db == null or not is_instance_valid(_faction_db):
		return
	var value: Variant = _faction_db.call("get_all_factions")
	if typeof(value) != TYPE_ARRAY:
		return
	for item in (value as Array):
		if typeof(item) == TYPE_DICTIONARY:
			_all_factions.append(item as Dictionary)


func _refresh_faction_select_tab(online: bool) -> void:
	_clear_buttons(_faction_list, _faction_buttons)
	if not online or _faction_db == null or not is_instance_valid(_faction_db):
		_faction_offline.text = "offline — FactionDatabase not on file"
		_faction_offline.visible = true
		return
	_faction_offline.visible = false

	if _all_factions.is_empty():
		_load_all_factions()

	for faction in _all_factions:
		var id: String = str(faction.get("id", "")).strip_edges()
		if id.is_empty():
			continue
		var name: String = str(faction.get("name", id))
		var epithet: String = str(faction.get("epithet", ""))
		var traits_count: int = _as_array(faction.get("traits", [])).size()
		var buildings_count: int = _as_array(faction.get("buildings", [])).size()
		var units_count: int = _as_array(faction.get("units", [])).size()
		var agenda_count: int = _as_array(faction.get("agenda_cards", [])).size()
		# Eras are a global reference set, not a faction field.
		var eras_count: int = 0
		if _director != null and _director.has_method("get_eras"):
			eras_count = _as_array(_director.call("get_eras")).size()

		var label_text: String = "%s\n  %s\n  Traits: %d | Buildings: %d | Units: %d | Agenda: %d | Eras: %d" % [
			name, epithet, traits_count, buildings_count, units_count, agenda_count, eras_count
		]

		var is_current: bool = (id == _selected_faction_id) or (id == _get_current_faction_id())
		if is_current:
			label_text = "► " + label_text + " (ACTIVE)"

		var button: Button = _add_button(_faction_list, label_text, Callable(self, "_on_faction_pressed"), id)
		_faction_buttons.append(button)
		if is_current:
			button.disabled = true


func _on_faction_pressed(id: String, button: Button) -> void:
	if not is_instance_valid(button) or button.disabled:
		return
	_selected_faction_id = id
	button.disabled = true
	faction_selected.emit(id)
	call_deferred("refresh")


func _get_current_faction_id() -> String:
	if _director == null or not _director.has_method("get_faction_id"):
		return ""
	var value: Variant = _director.call("get_faction_id")
	if typeof(value) == TYPE_STRING:
		return value as String
	return ""


## -------------------------------------------------------------------------
## Sections (Dashboard Tab)
## -------------------------------------------------------------------------

func _refresh_season(online: bool) -> void:
	if not online or not _director.has_method("get_season"):
		_set_offline(_season_offline, [_season_name, _season_meta, _season_bar], "offline — season unknown")
		return
	var season: Dictionary = _call_dict("get_season")
	if season.is_empty():
		_set_offline(_season_offline, [_season_name, _season_meta, _season_bar], "offline — season unknown")
		return
	_season_offline.visible = false
	_season_name.visible = true
	_season_meta.visible = true
	_season_bar.visible = true

	var name_text: String = str(season.get("name", "Unnamed Quarter"))
	var element_id: String = str(season.get("element", ""))
	var index: int = _int_or(season.get("index", 0), 0)
	var duration: int = maxi(1, _int_or(season.get("duration_ticks", 1), 1))
	_season_name.text = name_text

	var tick_in: int = -1
	for key in ["current_tick", "tick_in_season", "ticks_elapsed", "elapsed_ticks", "elapsed", "tick"]:
		if season.has(key):
			tick_in = _int_or(season[key], -1)
			break
	if tick_in < 0 and _director.has_method("get_tick_number"):
		tick_in = _int_or(_director.call("get_tick_number"), -1)
	if tick_in < 0:
		tick_in = _tick_tracked
	tick_in = maxi(0, tick_in)
	var within: int = mini(duration, tick_in % duration)
	_season_bar.min_value = 0.0
	_season_bar.max_value = float(duration)
	_season_bar.value = float(within)
	_season_bar.show_percentage = false
	_season_meta.text = "Quarter #%d | %s | %d / %d ticks" % [index, (element_id if not element_id.is_empty() else "?"), within, duration]

	var season_id: String = str(season.get("id", ""))
	if not _season_id_tracked.is_empty() and season_id != _season_id_tracked:
		_tick_tracked = 0
	_season_id_tracked = season_id


func _refresh_tech(online: bool) -> void:
	_clear_buttons(_tech_available, _tech_buttons)
	if not online or not _director.has_method("get_technologies") or not _director.has_method("researched_technologies"):
		_set_offline(_tech_offline, [_tech_count, _tech_available], "offline — research ledger missing")
		return

	var techs: Array[Dictionary] = _call_array("get_technologies")
	var researched: Dictionary = {}
	for id in _call_string_array("researched_technologies"):
		researched[id] = true
	_tech_count.text = "Researched: %d / %d" % [researched.size(), techs.size()]
	_tech_offline.visible = false
	_tech_count.visible = true
	_tech_available.visible = true

	var can_research: bool = _director.has_method("research_technology")
	var any_available: bool = false
	for tech in techs:
		var id: String = str(tech.get("id", "")).strip_edges()
		if id.is_empty() or researched.has(id):
			continue
		var requires: Array = _as_array(tech.get("requires", []))
		var ready: bool = true
		for raw in requires:
			if not researched.has(str(raw).strip_edges()):
				ready = false
				break
		if not ready:
			continue
		any_available = true
		var cost: Dictionary = _as_dict(tech.get("cost", {}))
		var label_text: String = "%s  [%s]" % [str(tech.get("name", id)), _format_resources(cost)]
		if can_research:
			var button: Button = _add_button(_tech_available, label_text, Callable(self, "_on_tech_pressed"), id)
			_tech_buttons.append(button)
		else:
			var slip: Label = Label.new()
			slip.text = label_text
			slip.autowrap_mode = 3
			_tech_available.add_child(slip)
	if not any_available:
		var none: Label = Label.new()
		none.text = "No research available. File a form and wait."
		none.autowrap_mode = 3
		_tech_available.add_child(none)


func _refresh_missions(online: bool) -> void:
	_clear_buttons(_mission_available, _mission_buttons)
	_clear_container(_mission_active)
	if not online or not _director.has_method("get_missions") or not _director.has_method("active_missions"):
		_set_offline(_mission_offline, [_mission_active, _mission_available], "offline — assignments not issued")
		return

	var active: Array[Dictionary] = _call_array("active_missions")
	_mission_offline.visible = false
	_mission_active.visible = true
	_mission_available.visible = true
	if active.is_empty():
		var empty_active: Label = Label.new()
		empty_active.text = "Active: none. As expected."
		empty_active.autowrap_mode = 3
		_mission_active.add_child(empty_active)
	for mission in active:
		var row: VBoxContainer = VBoxContainer.new()
		row.add_theme_constant_override("separation", 1)
		var target: int = maxi(1, _int_or(mission.get("target_count", 1), 1))
		var progress: int = clampi(_int_or(mission.get("progress", 0), 0), 0, target)
		var line: Label = Label.new()
		line.text = "%s  %d / %d" % [str(mission.get("name", str(mission.get("id", "Assignment")))), progress, target]
		line.autowrap_mode = 3
		row.add_child(line)
		var bar: ProgressBar = ProgressBar.new()
		bar.min_value = 0.0
		bar.max_value = float(target)
		bar.value = float(progress)
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 14)
		row.add_child(bar)
		_mission_active.add_child(row)

	var accepts: int = 0
	var can_accept: bool = _director.has_method("accept_mission")
	for mission in _call_array("get_missions"):
		if accepts >= MAX_MISSION_ACCEPTS:
			break
		if str(mission.get("status", "")) != "available":
			continue
		var id: String = str(mission.get("id", "")).strip_edges()
		if id.is_empty():
			continue
		if can_accept:
			var button: Button = _add_button(_mission_available, "ACCEPT — " + str(mission.get("name", id)), Callable(self, "_on_mission_pressed"), id)
			_mission_buttons.append(button)
		else:
			var slip: Label = Label.new()
			slip.text = "Available: " + str(mission.get("name", id))
			_mission_available.add_child(slip)
		accepts += 1
	if accepts == 0:
		var none: Label = Label.new()
		none.text = "No assignments open."
		none.autowrap_mode = 3
		_mission_available.add_child(none)


func _refresh_wildlife(online: bool) -> void:
	if not online or not _director.has_method("get_wildlife"):
		_set_offline(_wildlife_offline, [_wildlife_count, _wildlife_top], "offline — fauna register sealed")
		return
	var creatures: Array[Dictionary] = _call_array("get_wildlife")
	_wildlife_offline.visible = false
	_wildlife_count.visible = true
	_wildlife_top.visible = true
	_wildlife_count.text = "Sightings on file: %d" % creatures.size()
	var top: Dictionary = {}
	for creature in creatures:
		if _int_or(creature.get("threat", 0), 0) > _int_or(top.get("threat", 0), 0):
			top = creature
	if top.is_empty():
		_wildlife_top.text = "Most concerning: nothing. This is unusual."
		return
	var behavior: String = str(top.get("behavior", "")).strip_edges()
	if behavior.length() > 58:
		behavior = behavior.substr(0, 55) + "..."
	_wildlife_top.text = "Most concerning: %s (threat %d). %s" % [
		str(top.get("name", str(top.get("source_id", "Unfiled creature")))),
		_int_or(top.get("threat", 0), 0), behavior,
	]


func _refresh_elements(online: bool) -> void:
	if not online or not _director.has_method("get_elements"):
		_set_offline(_element_offline, [_element_name, _element_matchups], "offline — element chart absent")
		return
	var elements: Dictionary = _call_dict("get_elements")
	if elements.is_empty():
		_set_offline(_element_offline, [_element_name, _element_matchups], "offline — element chart empty")
		return
	_element_offline.visible = false
	_element_name.visible = true
	_element_matchups.visible = true

	var season: Dictionary = _call_dict("get_season")
	var element_id: String = str(season.get("element", "")).strip_edges()
	var current: Dictionary = {}
	if not element_id.is_empty() and elements.has(element_id):
		current = _as_dict(elements[element_id])
	if current.is_empty() and _director.has_method("element_for_biome"):
		var first_biome: String = ""
		if elements.keys().size() > 0:
			var sample: Dictionary = _as_dict(elements[elements.keys()[0]])
			var biome_ids: Array = _as_array(sample.get("biome_ids", []))
			if not biome_ids.is_empty():
				first_biome = str(biome_ids[0])
		if not first_biome.is_empty():
			current = _call_dict_arg("element_for_biome", first_biome)

	if current.is_empty():
		_element_name.text = "Element: unspecified by the current quarter"
		_element_matchups.text = "Strengths and weaknesses pending review."
		return
	_element_name.text = "Element: " + str(current.get("name", element_id))
	_element_matchups.text = "Strong vs %s | Weak vs %s" % [
		_element_name_for(str(current.get("strength", "")), elements),
		_element_name_for(str(current.get("weakness", "")), elements),
	]


func _refresh_era(online: bool) -> void:
	if not online or not _director.has_method("get_current_era"):
		_set_offline(_era_offline, [_era_name, _era_progress, _era_advance], "offline — era ledger missing")
		return
	var era: Dictionary = _call_dict("get_current_era")
	if era.is_empty():
		_set_offline(_era_offline, [_era_name, _era_progress, _era_advance], "offline — era ledger empty")
		return
	_era_offline.visible = false
	_era_name.visible = true
	_era_progress.visible = true
	_era_advance.visible = true

	var index: int = _int_or(era.get("index", 0), 0)
	_era_name.text = "Era: %s (#%d)" % [str(era.get("name", "Unnamed Era")), index]

	var requirement: String = _requirement_text(era.get("unlocks", ""))
	if requirement.is_empty():
		requirement = "advancement protocol pending"
	var eras: Array[Dictionary] = _call_array("get_eras")
	var unlocked: int = 0
	var has_later: bool = false
	for record in eras:
		if bool(record.get("unlocked", false)):
			unlocked += 1
		if _int_or(record.get("index", 0), 0) > index:
			has_later = true
	var progress: String = "Progress: %d / %d eras unlocked" % [unlocked, eras.size()]
	if not bool(era.get("unlocked", true)):
		progress += " | currently LOCKED"
	if unlocked == 0 and eras.is_empty():
		progress = "Progress: roster unavailable"
	_era_progress.text = progress + " | Requirement: " + requirement

	_era_advance.disabled = not has_later
	_era_advance.text = "Advance Era" if has_later else "Advance Era (final)"


func _refresh_agenda(online: bool) -> void:
	_clear_buttons(_agenda_cards, _agenda_buttons)
	if not online or not _director.has_method("get_agenda_cards"):
		_set_offline(_agenda_offline, [_agenda_count, _agenda_cards, _agenda_effects], "offline — agenda sealed")
		return
	var cards: Array[Dictionary] = _call_array("get_agenda_cards")
	_agenda_offline.visible = false
	_agenda_count.visible = true
	_agenda_cards.visible = true
	_agenda_effects.visible = true
	_agenda_count.text = "Cards on file: %d" % cards.size()

	var can_play: bool = _director.has_method("play_agenda_card")
	var shown: int = 0
	for card in cards:
		if shown >= MAX_AGENDA_CARDS:
			break
		var id: String = str(card.get("id", "")).strip_edges()
		if id.is_empty():
			continue
		var effect: String = str(card.get("effect", "")).strip_edges()
		if effect.length() > 24:
			effect = effect.substr(0, 21) + "..."
		var label_text: String = "%s [T%s] %s" % [
			str(card.get("name", id)), str(card.get("tier", "?")), effect,
		]
		var filed: bool = bool(card.get("played", false)) or not bool(card.get("available", true))
		if filed:
			var slip: Label = Label.new()
			slip.text = "FILED — " + label_text
			slip.autowrap_mode = 3
			_agenda_cards.add_child(slip)
		elif can_play:
			var button: Button = _add_button(_agenda_cards, label_text, Callable(self, "_on_agenda_pressed"), id)
			_agenda_buttons.append(button)
		else:
			var slip: Label = Label.new()
			slip.text = label_text
			slip.autowrap_mode = 3
			_agenda_cards.add_child(slip)
		shown += 1
	if _agenda_cards.get_child_count() == 0:
		var none: Label = Label.new()
		none.text = "No cards on file."
		none.autowrap_mode = 3
		_agenda_cards.add_child(none)

	var effects_text: String = "Active effects: none"
	if _director.has_method("get_active_agenda_effects"):
		var active: Array[Dictionary] = _call_array("get_active_agenda_effects")
		if not active.is_empty():
			var parts := PackedStringArray()
			for effect in active:
				parts.append(str(effect.get("name", effect.get("id", effect.get("effect", "?")))))
			effects_text = "Active effects: " + ", ".join(parts)
	var result_text: String = _summarize_result(_agenda_result)
	if not result_text.is_empty():
		effects_text += "\nLast filing: " + result_text
	_agenda_effects.text = effects_text


func _refresh_enemy(online: bool) -> void:
	if not online or not _director.has_method("get_enemy_state"):
		_set_offline(_enemy_offline, [_enemy_state, _enemy_ai], "offline — opposition not on file")
		return
	var state: Dictionary = _call_dict("get_enemy_state")
	if state.is_empty():
		_set_offline(_enemy_offline, [_enemy_state, _enemy_ai], "offline — opposition not on file")
		return
	_enemy_offline.visible = false
	_enemy_state.visible = true
	_enemy_ai.visible = true

	var actors: Variant = state.get("actors", state.get("actor_count", 0))
	var count_text: String = ""
	if typeof(actors) == TYPE_ARRAY:
		count_text = str((actors as Array).size())
	else:
		count_text = str(actors)
	var last_action: String = str(state.get("last_action", state.get("action", "none logged"))).strip_edges()
	if last_action.length() > 42:
		last_action = last_action.substr(0, 39) + "..."
	_enemy_state.text = "Enemy actors: %s | Last: %s" % [count_text, (last_action if not last_action.is_empty() else "none logged")]

	if state.has("ai_enabled"):
		_ai_enabled = bool(state["ai_enabled"])
	_enemy_ai.text = "AI oversight: ON — click to suspend" if _ai_enabled else "AI oversight: OFF — click to enable"
	_enemy_ai.disabled = not _director.has_method("set_ai_enabled")


## -------------------------------------------------------------------------
## Era & Agenda Tab
## -------------------------------------------------------------------------

func _refresh_era_agenda_tab(online: bool) -> void:
	_clear_buttons(_era_roster_list, _era_roster_buttons)
	_clear_buttons(_agenda_draw_options, _draw_buttons)

	if not online or not _director.has_method("get_current_era") or not _director.has_method("get_eras"):
		_era_current_name.text = "Current Era: offline"
		_era_current_desc.text = "No era system on file."
		_era_current_req.text = "Requirement: unavailable"
		_agenda_draw_state.text = "Agenda draw unavailable — era system offline."
		return

	var current_era: Dictionary = _call_dict("get_current_era")
	var eras: Array[Dictionary] = _call_array("get_eras")

	if current_era.is_empty():
		_era_current_name.text = "Current Era: unknown"
		_era_current_desc.text = "No current era data."
		_era_current_req.text = "Requirement: pending"
	else:
		var name: String = str(current_era.get("name", "Unnamed Era"))
		var index: int = _int_or(current_era.get("index", 0), 0)
		var desc: String = str(current_era.get("description", ""))
		var unlocks: Variant = current_era.get("unlocks", "")
		var req_text: String = _requirement_text(unlocks)
		if req_text.is_empty():
			req_text = "advancement protocol pending"
		_era_current_name.text = "Current Era: %s (#%d)" % [name, index]
		_era_current_desc.text = desc if not desc.is_empty() else "No description filed."
		_era_current_req.text = "Requirement: " + req_text

	# Era roster
	for era in eras:
		var era_index: int = _int_or(era.get("index", 0), 0)
		var era_name: String = str(era.get("name", "Unnamed"))
		var unlocked: bool = bool(era.get("unlocked", false))
		var is_current: bool = (era_index == _int_or(current_era.get("index", -1), -1))

		var status_text: String = ""
		if is_current:
			status_text = " ◄ CURRENT"
		elif unlocked:
			status_text = " ✓ UNLOCKED"
		else:
			status_text = " 🔒 LOCKED"

		var label_text: String = "%s #%d%s" % [era_name, era_index, status_text]

		# Add button for locked eras that can be advanced to (only the immediate next)
		var can_advance_to: bool = false
		if not unlocked and not is_current:
			var can_advance_result: Dictionary = {}
			if _director.has_method("get_era_system"):
				var era_sys: Variant = _director.call("get_era_system")
				if typeof(era_sys) == TYPE_OBJECT and is_instance_valid(era_sys):
					can_advance_result = _call_dict_on_object(era_sys, "can_advance")
			if can_advance_result.get("ok", false):
				can_advance_to = true

		if can_advance_to:
			var button: Button = _add_button(_era_roster_list, label_text + " (ADVANCE)", Callable(self, "_on_era_roster_pressed"), str(era_index))
			_era_roster_buttons.append(button)
		else:
			var slip: Label = Label.new()
			slip.text = label_text
			slip.autowrap_mode = 3
			_era_roster_list.add_child(slip)

	# Agenda draw section
	if _drawn_this_era and _pending_draw.is_empty():
		_agenda_draw_state.text = "Draw complete. Advance next era to draw again."
	elif _pending_draw.is_empty():
		var next_era_idx: int = _int_or(current_era.get("index", -1), -1) + 1
		if next_era_idx < eras.size():
			_agenda_draw_state.text = "Advance to Era #%d (%s) to draw %d agenda cards." % [
				next_era_idx, str(eras[next_era_idx].get("name", "Unknown")), AGENDA_DRAW_COUNT
			]
		else:
			_agenda_draw_state.text = "Final era reached. No further draws available."
	else:
		_agenda_draw_state.text = "Draw %d cards for Era %s — pick 1 to keep:" % [
			AGENDA_DRAW_COUNT, str(current_era.get("name", "Current"))
		]
		for i in range(_pending_draw.size()):
			var card: Dictionary = _pending_draw[i]
			var id: String = str(card.get("id", ""))
			var name: String = str(card.get("name", id))
			var tier: int = _int_or(card.get("tier", 1), 1)
			var effect: String = str(card.get("effect", "")).strip_edges()
			if effect.length() > 40:
				effect = effect.substr(0, 37) + "..."
			var label_text: String = "%s [T%d] %s" % [name, tier, effect]
			var button: Button = _add_button(_agenda_draw_options, label_text, Callable(self, "_on_draw_card_pressed"), str(i))
			_draw_buttons.append(button)

	# Chosen cards this match
	if _chosen_cards_this_match.is_empty():
		_agenda_chosen.text = "Chosen this match: none"
	else:
		var names := PackedStringArray()
		for card_id in _chosen_cards_this_match:
			var card: Dictionary = _find_card_by_id(card_id)
			names.append(str(card.get("name", card_id)))
		_agenda_chosen.text = "Chosen this match: " + ", ".join(names)


func _on_era_roster_pressed(era_index_str: String, button: Button) -> void:
	if not is_instance_valid(button) or button.disabled or not _has_director():
		return
	button.disabled = true
	if _director.has_method("advance_era"):
		var result: Dictionary = _call_dict("advance_era")
		if bool(result.get("ok", false)):
			_drawn_this_era = false
			_trigger_agenda_draw()
	call_deferred("refresh")


func _trigger_agenda_draw() -> void:
	_pending_draw.clear()
	if not _has_director() or not _director.has_method("get_agenda_cards"):
		return
	var all_cards: Array[Dictionary] = _call_array("get_agenda_cards")
	var available: Array[Dictionary] = []
	for card in all_cards:
		var id: String = str(card.get("id", ""))
		if id.is_empty():
			continue
		var played: bool = bool(card.get("played", false))
		var chosen: bool = _chosen_cards_this_match.has(id)
		if not played and not chosen:
			available.append(card)

	# Shuffle and pick 3 (or fewer if not enough)
	available.shuffle()
	var draw_count: int = mini(AGENDA_DRAW_COUNT, available.size())
	for i in range(draw_count):
		_pending_draw.append(available[i])
	_drawn_this_era = true


func _on_draw_card_pressed(index_str: String, button: Button) -> void:
	if not is_instance_valid(button) or button.disabled or _pending_draw.is_empty():
		return
	var index: int = _int_or(index_str, -1)
	if index < 0 or index >= _pending_draw.size():
		return
	var chosen_card: Dictionary = _pending_draw[index]
	var card_id: String = str(chosen_card.get("id", ""))
	if card_id.is_empty():
		return

	_chosen_cards_this_match.append(card_id)
	_pending_draw.clear()
	_drawn_this_era = true

	# Play the card immediately via the agenda system
	if _has_director() and _director.has_method("play_agenda_card"):
		_agenda_result = _call_dict_arg("play_agenda_card", card_id)

	call_deferred("refresh")


func _find_card_by_id(card_id: String) -> Dictionary:
	if not _has_director() or not _director.has_method("get_agenda_cards"):
		return {}
	var all_cards: Array[Dictionary] = _call_array("get_agenda_cards")
	for card in all_cards:
		if str(card.get("id", "")) == card_id:
			return card
	return {}


## -------------------------------------------------------------------------
## MetaProgress integration
## -------------------------------------------------------------------------

func _refresh_meta_progress() -> void:
	var cp: int = 0
	var deck_size: int = 0
	var meta_progress: Node = get_node_or_null("/root/MetaProgress")
	if meta_progress != null and is_instance_valid(meta_progress):
		if meta_progress.has_method("get_career_points"):
			cp = meta_progress.call("get_career_points")
		if meta_progress.has_method("get_agenda_deck"):
			deck_size = meta_progress.call("get_agenda_deck").size()
	_career_points_label.text = "Career Points: %d" % cp
	_agenda_deck_label.text = "Agenda Deck: %d cards" % deck_size


## -------------------------------------------------------------------------
## Signal handlers
## -------------------------------------------------------------------------

func _on_sim_tick(tick_number: int) -> void:
	_tick_tracked = maxi(0, tick_number)


func _on_world_signal(signal_name: String) -> void:
	# The name is bound per connection (signal payloads are Dictionaries, so
	# sniffing arguments for a String never worked). Only an era change grants
	# a fresh draw; other world signals must not wipe the pending draw.
	if signal_name == "era_changed":
		_drawn_this_era = false
		_pending_draw.clear()
	call_deferred("refresh")


func _on_tech_pressed(id: String, button: Button) -> void:
	if not is_instance_valid(button) or button.disabled or not _has_director():
		return
	button.disabled = true
	if _director.has_method("research_technology"):
		_director.call("research_technology", id)
	call_deferred("refresh")


func _on_mission_pressed(id: String, button: Button) -> void:
	if not is_instance_valid(button) or button.disabled or not _has_director():
		return
	button.disabled = true
	if _director.has_method("accept_mission"):
		_director.call("accept_mission", id)
	call_deferred("refresh")


func _on_advance_pressed() -> void:
	if not _has_director():
		return
	if _director.has_method("advance_era"):
		var result: Dictionary = _call_dict("advance_era")
		if bool(result.get("ok", false)):
			_drawn_this_era = false
			_trigger_agenda_draw()
	call_deferred("refresh")


func _on_ai_toggle_pressed() -> void:
	if not _has_director():
		return
	_ai_enabled = not _ai_enabled
	if _director.has_method("set_ai_enabled"):
		_director.call("set_ai_enabled", _ai_enabled)
	call_deferred("refresh")


func _on_agenda_pressed(id: String, button: Button) -> void:
	if not is_instance_valid(button) or button.disabled or not _has_director():
		return
	button.disabled = true
	_agenda_result = _call_dict_arg("play_agenda_card", id)
	call_deferred("refresh")


## -------------------------------------------------------------------------
## Defensive helpers
## -------------------------------------------------------------------------

func _has_director() -> bool:
	return _director != null and is_instance_valid(_director)


## Binds the signal name and strips the emitted payload arguments, so the
## handler receives just the bound name as its first (and only) argument.
## `bind()` appends arguments; `unbind(n)` drops the first n payload args first.
func _world_signal_callable(signal_name: String) -> Callable:
	var payload_args: int = 2 if signal_name == "agenda_played" else 1
	return Callable(self, "_on_world_signal").bind(signal_name).unbind(payload_args)


func _disconnect_director() -> void:
	if not _has_director():
		return
	if _director.has_signal("sim_tick") and _director.is_connected("sim_tick", Callable(self, "_on_sim_tick")):
		_director.disconnect("sim_tick", Callable(self, "_on_sim_tick"))
	for sig in WORLD_SIGNALS + EXPANSION_SIGNALS:
		var callback: Callable = _world_signal_callable(sig)
		if _director.has_signal(sig) and _director.is_connected(sig, callback):
			_director.disconnect(sig, callback)


func _call_dict(method: String) -> Dictionary:
	if not _has_director() or not _director.has_method(method):
		return {}
	var value: Variant = _director.call(method)
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	return value as Dictionary


func _call_dict_arg(method: String, arg: String) -> Dictionary:
	if not _has_director() or not _director.has_method(method):
		return {}
	var value: Variant = _director.call(method, arg)
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	return value as Dictionary


func _call_dict_on_object(obj: Object, method: String) -> Dictionary:
	if obj == null or not is_instance_valid(obj) or not obj.has_method(method):
		return {}
	var value: Variant = obj.call(method)
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	return value as Dictionary


func _call_array(method: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not _has_director() or not _director.has_method(method):
		return out
	var value: Variant = _director.call(method)
	if typeof(value) != TYPE_ARRAY:
		return out
	for item in (value as Array):
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out


func _call_string_array(method: String) -> Array[String]:
	var out: Array[String] = []
	if not _has_director() or not _director.has_method(method):
		return out
	var value: Variant = _director.call(method)
	if typeof(value) != TYPE_ARRAY:
		return out
	for item in (value as Array):
		if typeof(item) == TYPE_STRING:
			out.append(item as String)
	return out


func _as_array(value: Variant) -> Array:
	if typeof(value) == TYPE_ARRAY:
		return value as Array
	return []


func _as_dict(value: Variant) -> Dictionary:
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}


func _int_or(value: Variant, fallback: int) -> int:
	var kind: int = typeof(value)
	if kind == TYPE_INT:
		return value as int
	if kind == TYPE_FLOAT:
		return int(value)
	if kind == TYPE_STRING:
		return int(str(value).to_float())
	return fallback


func _element_name_for(id: String, elements: Dictionary) -> String:
	if id.is_empty():
		return "—"
	if elements.has(id):
		var record: Dictionary = _as_dict(elements[id])
		return str(record.get("name", id))
	return id


func _requirement_text(value: Variant) -> String:
	var kind: int = typeof(value)
	if kind == TYPE_STRING:
		return str(value).strip_edges()
	if kind == TYPE_DICTIONARY:
		return _format_resources(value as Dictionary)
	if kind == TYPE_ARRAY:
		var parts := PackedStringArray()
		for item in (value as Array):
			var text: String = str(item).strip_edges()
			if not text.is_empty():
				parts.append(text)
		return " | ".join(parts)
	return ""


func _summarize_result(result: Dictionary) -> String:
	if result.is_empty():
		return ""
	for key in ["message", "text", "summary", "result"]:
		if result.has(key):
			var text: String = str(result[key]).strip_edges()
			if not text.is_empty():
				return text
	if result.has("ok") or result.has("success"):
		var ok: bool = bool(result.get("ok", result.get("success", false)))
		return "Filed successfully." if ok else "Filing rejected."
	return _format_resources(result)


func _format_resources(map: Dictionary) -> String:
	if map.is_empty():
		return "—"
	var parts := PackedStringArray()
	for key in map.keys():
		parts.append("%s %s" % [str(key), _format_number(map[key])])
	return " | ".join(parts)


func _format_number(value: Variant) -> String:
	if value is float:
		var number: float = value as float
		if absf(number - roundf(number)) < 0.05:
			return str(roundi(number))
		return "%.1f" % number
	return str(value)


func _set_offline(offline_label: Label, content: Array, text: String) -> void:
	offline_label.text = text
	offline_label.visible = true
	for node in content:
		if node is CanvasItem:
			(node as CanvasItem).visible = false


func _add_button(parent: Node, text: String, callback: Callable, id: String) -> Button:
	var button := Button.new()
	button.text = text
	button.autowrap_mode = 3
	# CodexThemeScript.apply() enforces 44px once at _ready(); dynamic buttons
	# created later by the refresh timer need the same coarse-pointer minimum.
	var min_height: int = 44 if OS.has_feature("touchscreen") else 26
	button.custom_minimum_size = Vector2(0, min_height)
	# Store the focus identity on the button itself. Callable has no portable
	# get_bound_args() on Godot 4.3/4.7, so reading it back from the connection
	# is not an option.
	button.set_meta("pp_focus_id", id)
	button.pressed.connect(callback.bind(id, button))
	parent.add_child(button)
	return button


func _clear_container(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.free()


func _clear_buttons(container: Node, buttons: Array[Button]) -> void:
	for button in buttons:
		if not is_instance_valid(button):
			continue
		for connection in button.pressed.get_connections():
			var callable: Callable = connection.get("callable", Callable())
			if callable.is_valid():
				button.pressed.disconnect(callable)
		if button.get_parent() == container:
			container.remove_child(button)
		button.queue_free()
	buttons.clear()
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


## Returns the focus id recorded by _add_button() (metadata, not bound args).
func _button_bound_id(button: Button) -> String:
	if not is_instance_valid(button) or not button.has_meta("pp_focus_id"):
		return ""
	return str(button.get_meta("pp_focus_id", ""))


## Re-focuses the rebuilt button carrying the same bound id in the same
## container; no-op when the focused control was not one of our dynamic buttons.
func _restore_button_focus(focus_id: String, focus_path: String) -> void:
	if focus_id.is_empty() or focus_path.is_empty():
		return
	var container: Node = get_node_or_null(focus_path)
	if container == null:
		return
	for child in container.get_children():
		if not (child is Button):
			continue
		var button: Button = child as Button
		if not is_instance_valid(button) or button.disabled:
			continue
		if _button_bound_id(button) == focus_id:
			button.grab_focus()
			return