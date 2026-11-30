## Headless QA gate: real-time digging, strata gates and authored yields.
##   godot-4 --headless --path godot --script res://tools/check_digging.gd
##
## Drives GameDirector and its MiningSystem directly with the SimClock stopped,
## so tick counts and resource deltas are exact and deterministic.
extends SceneTree

const GameDirector = preload("res://sim/game_director.gd")

var _director: Node = null
var _mining: Node = null
var _stage: int = 0
var _failures: Array[String] = []
var _faction: Dictionary = {}
var _dig_hex: Vector2i = Vector2i(2, 0)
var _fresh_hex: Vector2i = Vector2i(4, 0)
var _started: Dictionary = {}
var _completed_sites: Array[Dictionary] = []
var _started_events: int = 0
var _completed_events: int = 0
var _tick_events: int = 0
var _strata_events: int = 0
var _ticks_to_complete: int = 0
var _before_dig: Dictionary = {}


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
		if not _failures.is_empty():
			_report()
			return true
		_director = GameDirector.new()
		root.add_child(_director)
		_director.connect("dig_started", Callable(self, "_on_dig_started"))
		_director.connect("dig_completed", Callable(self, "_on_dig_completed"))
		_director.connect("strata_reached", Callable(self, "_on_strata_reached"))
		_director.call("setup", _faction)
		_director.clock.call("stop")
		_mining = _director.get("mining_system") as Node
		if _mining == null:
			_fail("GameDirector has no mining_system child")
			_report()
			return true
		_mining.connect("dig_tick", Callable(self, "_on_dig_tick"))
		_stage = 1
		return false

	if _stage == 1:
		_check_layer_gates()
		_start_first_dig()
		_stage = 2
		return false

	if _stage == 2:
		_run_dig()
		_stage = 3
		return false

	_check_deeper_strata()
	_report()
	return true


## -------------------------------------------------------------------------
## Check stages
## -------------------------------------------------------------------------

func _check_layer_gates() -> void:
	var layers: Array[Dictionary] = _director.call("get_underground_layers") as Array[Dictionary]
	if layers.size() != 2:
		_fail("expected 2 layers, got %d" % layers.size())
		return
	var seen: Dictionary = {}
	for layer in layers:
		seen[int(_num(layer.get("depth", 0)))] = layer
	if not seen.has(1) or not seen.has(2):
		_fail("layers do not contain depths 1 and 2")
		return
	if str((seen[1] as Dictionary).get("id", "")) != "the_archives":
		_fail("depth 1 layer id is %s" % str((seen[1] as Dictionary).get("id", "")))
	if str((seen[2] as Dictionary).get("id", "")) != "deep_filing":
		_fail("depth 2 layer id is %s" % str((seen[2] as Dictionary).get("id", "")))
	var index: float = _era_index()
	if index >= 2.0:
		_fail("initial era index is %.1f, expected 0" % index)
	if bool((seen[1] as Dictionary).get("unlocked", true)):
		_fail("The Archives unlocked at era index %.1f" % index)
	if bool((seen[2] as Dictionary).get("unlocked", true)):
		_fail("The Deep Filing unlocked at era index %.1f" % index)
	var locked: Dictionary = _director.call("can_dig", _dig_hex, 1) as Dictionary
	if bool(locked.get("ok", false)):
		_fail("depth 1 diggable before era 2")
	elif str(locked.get("reason", "")) != "era_locked":
		_fail("locked depth 1 reason is %s" % str(locked.get("reason", "")))
	_advance_to(2)
	if _era_index() < 2.0:
		_fail("failed to advance to era index 2 (%.1f)" % _era_index())
		return
	var layers_after: Array[Dictionary] = _director.call("get_underground_layers") as Array[Dictionary]
	if layers_after.size() == 2 and not bool(layers_after[0].get("unlocked", false)):
		_fail("The Archives still locked after era advance")
	var gate: Dictionary = _director.call("can_dig", _dig_hex, 1) as Dictionary
	if not bool(gate.get("ok", false)):
		_fail("depth 1 rejected at era 2: %s" % str(gate.get("reason", "")))


func _start_first_dig() -> void:
	_before_dig = _director.call("get_resources") as Dictionary
	_started = _director.call("start_dig", _dig_hex, 1) as Dictionary
	if not bool(_started.get("ok", false)):
		_fail("start_dig(depth 1) rejected: %s" % str(_started.get("reason", "")))
		return
	var duration: float = _num(_started.get("duration", 0.0))
	if duration < 2.0 or duration > 4.0:
		_fail("depth 1 duration %.2fs outside 2-4s" % duration)
	var site: Dictionary = _as_dict(_started.get("site", {}))
	var entry_id: String = str(site.get("entry_id", ""))
	if entry_id != "paper_fibre_seam" and entry_id != "ink_vein":
		_fail("unexpected depth 1 entry %s" % entry_id)
	if _started_events != 1:
		_fail("dig_started emitted %d times, expected 1" % _started_events)
	var busy: Dictionary = _director.call("can_dig", _fresh_hex, 1) as Dictionary
	# A different hex is fine; the same hex must be busy.
	if not bool(busy.get("ok", false)):
		_fail("different hex rejected while another dig active: %s" % str(busy.get("reason", "")))
	var same: Dictionary = _director.call("can_dig", _dig_hex, 1) as Dictionary
	if bool(same.get("ok", false)) or str(same.get("reason", "")) != "dig_in_progress":
		_fail("same hex/depth did not report dig_in_progress: %s" % str(same.get("reason", "")))


func _run_dig() -> void:
	if not bool(_started.get("ok", false)):
		return
	var duration_ticks: int = int(_as_dict(_started.get("site", {})).get("duration_ticks", 0))
	for tick in range(1, duration_ticks + 5):
		_mining.call("on_tick", tick)
		_ticks_to_complete = tick
		if float(_director.call("get_dig_progress", _dig_hex, 1)) >= 1.0:
			break
	var progress: float = _director.call("get_dig_progress", _dig_hex, 1)
	if progress < 0.999999:
		_fail("progress after %d ticks is %.4f, expected 1.0" % [_ticks_to_complete, progress])
	if _ticks_to_complete != duration_ticks:
		_fail("completed in %d ticks, authored %d" % [_ticks_to_complete, duration_ticks])
	if _completed_events != 1:
		_fail("dig_completed emitted %d times, expected exactly 1" % _completed_events)
	if _tick_events < 1:
		_fail("no dig_tick emitted during a real-time dig")
	if _strata_events < 1:
		_fail("no strata_reached emitted on dig completion")
	if _completed_sites.size() != 1:
		_fail("dig_completed payload missing")
		return
	var site: Dictionary = _completed_sites[0]
	var before: Dictionary = _before_dig.duplicate(true)
	var after: Dictionary = _director.call("get_resources") as Dictionary
	var expected: Dictionary = _as_dict(site.get("yield", {}))
	for key in expected.keys():
		var name: String = str(key)
		var delta: float = _num(expected[key])
		var actual: float = _num(after.get(name, 0.0)) - _num(before.get(name, 0.0))
		if absf(actual - delta) > 0.001:
			_fail("yield %s: expected %.2f, got %.2f" % [name, delta, actual])
	var excavated: Array[Dictionary] = _director.call("get_excavated") as Array[Dictionary]
	if excavated.size() != 1:
		_fail("get_excavated returned %d sites, expected 1" % excavated.size())
	elif str((excavated[0] as Dictionary).get("entry_id", "")) != str(site.get("entry_id", "")):
		_fail("excavated site id mismatch")
	var again: Dictionary = _director.call("can_dig", _dig_hex, 1) as Dictionary
	if bool(again.get("ok", false)) or str(again.get("reason", "")) != "already_dug":
		_fail("completed hex accepted another dig: %s" % str(again.get("reason", "")))


func _check_deeper_strata() -> void:
	if _era_index() < 3.0:
		var at_two: Dictionary = _director.call("can_dig", _dig_hex, 2) as Dictionary
		if bool(at_two.get("ok", false)) or str(at_two.get("reason", "")) != "era_locked":
			_fail("depth 2 bypassed era 3 before promotion: %s" % str(at_two.get("reason", "")))
	_advance_to(3)
	if _era_index() < 3.0:
		_fail("failed to advance to era index 3 (%.1f)" % _era_index())
		return
	var opened: Dictionary = _director.call("can_dig", _dig_hex, 2) as Dictionary
	if not bool(opened.get("ok", false)):
		_fail("depth 2 on a dug hex rejected at era 3: %s" % str(opened.get("reason", "")))
	var untouched: Dictionary = _director.call("can_dig", _fresh_hex, 2) as Dictionary
	if bool(untouched.get("ok", false)) or str(untouched.get("reason", "")) != "surface_not_opened":
		_fail("fresh hex reachable at depth 2: %s" % str(untouched.get("reason", "")))
	var deep_start: Dictionary = _director.call("start_dig", _dig_hex, 2) as Dictionary
	if not bool(deep_start.get("ok", false)):
		_fail("start_dig(depth 2) rejected: %s" % str(deep_start.get("reason", "")))
	else:
		var deep_ticks: int = int(_as_dict(deep_start.get("site", {})).get("duration_ticks", 0))
		for tick in range(1, deep_ticks + 2):
			_mining.call("on_tick", 100 + tick)
		if (_director.call("get_excavated") as Array).size() != 2:
			_fail("depth 2 dig did not complete")

	_director.call("set_mining_enabled", false)
	var disabled: Dictionary = _director.call("can_dig", _fresh_hex, 1) as Dictionary
	if bool(disabled.get("ok", false)) or str(disabled.get("reason", "")) != "mining_disabled":
		_fail("mining did not disable: %s" % str(disabled.get("reason", "")))
	var refused: Dictionary = _director.call("start_dig", _fresh_hex, 1) as Dictionary
	if bool(refused.get("ok", false)):
		_fail("start_dig accepted a new dig after disable")


## -------------------------------------------------------------------------
## Helpers
## -------------------------------------------------------------------------

## Public API only: grant enough to satisfy each authored requirement, then
## advance. No private state is touched.
func _advance_to(target: int) -> void:
	for _i in range(8):
		if _era_index() >= float(target):
			return
		_director.call("grant", {
			"paperwork": 5000.0, "stamps": 2000.0, "approvals": 2000.0,
			"career_points": 500.0, "patience": 500.0, "reality_integrity": 100.0,
		})
		var advanced: Dictionary = _director.call("advance_era") as Dictionary
		if not bool(advanced.get("ok", false)):
			_fail("advance_era to %d failed: %s / %s" % [
				target, str(advanced.get("reason", "")), str(advanced.get("spent", {})),
			])
			return
	_fail("could not reach era index %d" % target)


func _era_index() -> float:
	var era: Dictionary = _director.call("get_current_era") as Dictionary
	return _num(era.get("index", 0.0))


func _as_dict(value: Variant) -> Dictionary:
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}


func _num(value: Variant) -> float:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return float(value)
	if typeof(value) == TYPE_BOOL:
		return 1.0 if (value as bool) else 0.0
	return str(value).to_float()


func _fail(reason: String) -> void:
	_failures.append(reason)
	printerr("CHECK_DIGGING: ASSERT %s" % reason)


func _report() -> void:
	if _failures.is_empty():
		var entry_id: String = str(_as_dict(_started.get("site", {})).get("entry_id", ""))
		var yield_map: Dictionary = {}
		if not _completed_sites.is_empty():
			yield_map = _as_dict((_completed_sites[0] as Dictionary).get("yield", {}))
		print("CHECK_DIGGING: PASS (layers=2, site=%s, duration=%.1fs, ticks=%d, yield=%s, dig_completed_total=%d, dig_tick_total=%d, strata_total=%d, era_gates=2/3, excavated=%d)" % [
			entry_id, _num(_started.get("duration", 0.0)), _ticks_to_complete,
			str(yield_map), _completed_events, _tick_events, _strata_events,
			(_director.call("get_excavated") as Array).size(),
		])
	else:
		for reason in _failures:
			printerr("CHECK_DIGGING: FAIL %s" % reason)
	quit()


func _on_dig_started(site: Dictionary) -> void:
	_started_events += 1


func _on_dig_tick(_site: Dictionary) -> void:
	_tick_events += 1


func _on_dig_completed(site: Dictionary) -> void:
	_completed_events += 1
	_completed_sites.append(site.duplicate(true))


func _on_strata_reached(_layer: Dictionary) -> void:
	_strata_events += 1
