## Headless QA gate: era gates, ten agenda cards and autonomous enemy AI.
##   godot-4 --headless --path godot --script res://tools/check_era_agenda_ai.gd
##
## Drives the sim children directly so the gate is fast and deterministic; the
## SimClock is stopped immediately after setup to keep counts exact.
extends SceneTree

const GameDirector = preload("res://sim/game_director.gd")

var _director: Node = null
var _stage: int = 0
var _failures: Array[String] = []
var _era_events: int = 0
var _played_events: int = 0
var _enemy_events: int = 0
var _card_ids: Array[String] = []
var _faction: Dictionary = {}


func _initialize() -> void:
	var project_dir: String = ProjectSettings.globalize_path("res://").rstrip("/\\")
	var data_path: String = project_dir.get_base_dir().path_join(
		"data/factions/paperwork_hegemony.json"
	)
	var file: FileAccess = FileAccess.open(data_path, FileAccess.READ)
	if file == null:
		_fail("cannot open %s" % data_path)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("faction JSON is not an object")
		return
	_faction = parsed as Dictionary


func _process(_delta: float) -> bool:
	if _stage == 0:
		# Nodes receive their SceneTree only after _initialize(); set up here so
		# FactionDatabase (and Economy's generic-building index) are reachable.
		_director = GameDirector.new()
		root.add_child(_director)
		_director.connect("era_changed", Callable(self, "_on_era_changed"))
		_director.connect("agenda_played", Callable(self, "_on_agenda_played"))
		_director.connect("enemy_action", Callable(self, "_on_enemy_action"))
		_director.call("setup", _faction)
		_director.clock.call("stop")
		for item in _faction.get("agenda_cards", []):
			if typeof(item) == TYPE_DICTIONARY:
				_card_ids.append(str((item as Dictionary).get("id", "")))
		# One tracked player unit makes enemy attacks possible; robustness with
		# no units is exercised at the end of _check_ai().
		_director.call("register_unit", {
			"id": "clerk_01", "role": "clerk", "hex": Vector2i(1, 1),
			"stats": {"hp": 60, "attack": 7, "defense": 3, "move": 1, "upkeep": 1},
		})
		_stage = 1
		return false
	if _stage == 1:
		if _director == null:
			for reason in _failures:
				printerr("CHECK_ERA_AGENDA_AI: FAIL %s" % reason)
			quit()
			return true
		_check_eras()
		_check_agenda()
		_stage = 2
		return false
	_check_ai()
	if _failures.is_empty():
		print("CHECK_ERA_AGENDA_AI: PASS (eras=%d, cards=%d, effects=%d, enemy_actions=%d, era_events=%d, agenda_events=%d)" % [
			(_director.call("get_eras") as Array).size(),
			(_director.call("get_agenda_cards") as Array).size(),
			(_director.call("get_active_agenda_effects") as Array).size(),
			_enemy_events, _era_events, _played_events,
		])
	else:
		for reason in _failures:
			printerr("CHECK_ERA_AGENDA_AI: FAIL %s" % reason)
	quit()
	return true


func _check_eras() -> void:
	var eras: Array[Dictionary] = _director.call("get_eras") as Array[Dictionary]
	if eras.size() != 4:
		_fail("expected 4 eras, got %d" % eras.size())
	var current: Dictionary = _director.call("get_current_era") as Dictionary
	if str(current.get("id", "")) != "internship":
		_fail("initial era is %s, expected internship" % str(current.get("id", "")))
	var era_system: Node = _director.get("era_system") as Node
	if era_system == null:
		_fail("era_system missing")
		return
	var gate: Dictionary = era_system.call("can_advance") as Dictionary
	if not bool(gate.get("ok", false)):
		_fail("can_advance after seed: %s / %s" % [
			str(gate.get("reason", "")), str(gate.get("missing_resources", {})),
		])
	var seeded: Array = era_system.call("get_seeded_buildings") as Array
	if seeded.size() < 4:
		_fail("expected 4 seeded requirement buildings, got %d" % seeded.size())
	var advanced: Dictionary = _director.call("advance_era") as Dictionary
	if not bool(advanced.get("ok", false)):
		_fail("advance_era rejected: %s" % str(advanced.get("reason", "")))
	current = _director.call("get_current_era") as Dictionary
	if str(current.get("id", "")) != "middle_management":
		_fail("era after advance is %s" % str(current.get("id", "")))
	if _era_events < 1:
		_fail("era_changed was not emitted")


func _check_agenda() -> void:
	var cards: Array[Dictionary] = _director.call("get_agenda_cards") as Array[Dictionary]
	if cards.size() != 10:
		_fail("expected 10 agenda cards, got %d" % cards.size())
	if _card_ids.size() != 10:
		_fail("faction authored %d card ids" % _card_ids.size())
	# Play every card: none may be inert, none may be rejected.
	var first_result: Dictionary = {}
	for id in _card_ids:
		var result: Dictionary = _director.call("play_agenda_card", id) as Dictionary
		if first_result.is_empty():
			first_result = result
		if not bool(result.get("ok", false)):
			_fail("card %s rejected: %s" % [id, str(result.get("message", ""))])
		if (result.get("effects", []) as Array).is_empty():
			_fail("card %s produced no effects" % id)
	if not bool(first_result.get("ok", false)):
		_fail("first card rejected: %s" % str(first_result.get("message", "")))
	var effects: Array[Dictionary] = _director.call("get_active_agenda_effects") as Array[Dictionary]
	if effects.is_empty():
		_fail("active effects empty after playing a card")
	if _played_events < 10:
		_fail("expected >= 10 agenda_played events, got %d" % _played_events)

	# Expire timed effects with a deterministic jump, then confirm the flags.
	var agenda_system: Node = _director.get("agenda_system") as Node
	agenda_system.call("on_tick", 100000)
	var after: Array[Dictionary] = _director.call("get_active_agenda_effects") as Array[Dictionary]
	var expired: int = 0
	for effect in after:
		if bool((effect as Dictionary).get("expired", false)):
			expired += 1
	if expired < 1:
		_fail("no timed effects expired after 100000 ticks")


func _check_ai() -> void:
	var state: Dictionary = _director.call("get_enemy_state") as Dictionary
	if state.is_empty():
		_fail("enemy state empty")
		return
	if not bool(state.get("enabled", false)):
		_fail("AI is not enabled by default")
	if (state.get("actors", []) as Array).size() < 2:
		_fail("expected at least two hostile actors")

	var ai: Node = _director.get("enemy_ai") as Node
	var before: int = _enemy_events
	for tick in range(1, 91):
		ai.call("on_tick", tick)
	if _enemy_events <= before:
		_fail("no enemy_action after 90 ticks (%d)" % _enemy_events)
	state = _director.call("get_enemy_state") as Dictionary
	if int(state.get("action_count", 0)) < 1:
		_fail("enemy state reports zero actions")

	_director.call("set_ai_enabled", false)
	var stopped_at: int = _enemy_events
	for tick in range(91, 181):
		ai.call("on_tick", tick)
	if _enemy_events != stopped_at:
		_fail("AI emitted %d actions after disable" % (_enemy_events - stopped_at))
	var disabled: Dictionary = _director.call("get_enemy_state") as Dictionary
	if bool(disabled.get("enabled", true)):
		_fail("set_ai_enabled(false) did not stick")

	# Robust with no player units: re-enable, unregister, tick again.
	_director.call("unregister_unit", {
		"id": "clerk_01", "hex": Vector2i(1, 1),
		"stats": {"hp": 60, "attack": 7, "defense": 3, "move": 1, "upkeep": 1},
	})
	_director.call("set_ai_enabled", true)
	for tick in range(181, 301):
		ai.call("on_tick", tick)


func _fail(reason: String) -> void:
	_failures.append(reason)
	printerr("CHECK_ERA_AGENDA_AI: ASSERT %s" % reason)


func _on_era_changed(_era: Dictionary) -> void:
	_era_events += 1


func _on_agenda_played(_card: Dictionary, _result: Dictionary) -> void:
	_played_events += 1


func _on_enemy_action(_action: Dictionary) -> void:
	_enemy_events += 1
