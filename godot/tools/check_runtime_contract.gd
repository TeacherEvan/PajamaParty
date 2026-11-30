## Permanent regression gate for the three P1 runtime defects found in the r3
## audit: stale GameDirector pending queue, unwired wildlife HexGrid, and the
## missing wildlife_moved relay. Drives the REAL map scene so the grid-injection
## path is exercised exactly as it is in play.
##   godot-4 --headless --path godot --script res://tools/check_runtime_contract.gd
extends SceneTree

const MAP_SCENE := preload("res://scenes/map.tscn")

const WILDLIFE_TICKS: int = 130

var _scene: Node = null
var _sim: Node = null
var _frames: int = 0
var _stage: int = 0
var _fail: Array[String] = []
var _moved_events: int = 0


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fail.append(msg)


func _on_wildlife_moved(_creature: Dictionary) -> void:
	_moved_events += 1


func _initialize() -> void:
	_scene = (MAP_SCENE as PackedScene).instantiate()
	root.add_child(_scene)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 8:
		return false

	if _stage == 0:
		_sim = _scene.get("_sim") as Node
		_check(_sim != null, "map has no GameDirector sim")
		if _sim == null:
			return _finish()
		_check(_sim.has_signal("wildlife_moved"),
			"GameDirector does not declare wildlife_moved")
		_sim.connect("wildlife_moved", Callable(self, "_on_wildlife_moved"))
		var ws: Node = _sim.get_node_or_null("WorldSystems") as Node
		_check(ws != null, "GameDirector has no WorldSystems child")
		if ws != null:
			_check(ws.get("_hex_grid") != null,
				"WorldSystems never received the HexGrid (wildlife is frozen)")
		_stage = 1
		return false

	if _stage == 1:
		# Advance past WorldSystems' 100-tick movement interval.
		for tick in range(1, WILDLIFE_TICKS + 1):
			_sim.call("_on_tick", tick)
		_check(_moved_events > 0,
			"no wildlife_moved emitted after %d ticks" % WILDLIFE_TICKS)
		_stage = 2
		return false

	_check_pending_queue()
	return _finish()


func _check_pending_queue() -> void:
	var attacker: Dictionary = {
		"id": "audit_attacker", "role": "clerk", "hex": [0, 0],
		"stats": {"hp": 10.0, "attack": 5.0, "defense": 1.0, "move": 1.0, "upkeep": 0.0},
	}
	var target: Dictionary = {
		"id": "audit_target", "role": "clerk", "hex": [1, 0],
		"stats": {"hp": 10.0, "attack": 5.0, "defense": 1.0, "move": 1.0, "upkeep": 0.0},
	}
	# queue_attack's alternatives parameter is Array[Dictionary]; a plain Array
	# is rejected at runtime even through call().
	var no_alternatives: Array[Dictionary] = []
	var first_id: int = int(_sim.call("queue_attack", attacker, target, no_alternatives))
	_check(first_id >= 0, "queue_attack rejected the first filing")
	# One 10 Hz tick auto-releases and removes it from Combat._pending.
	_sim.call("_on_tick", WILDLIFE_TICKS + 10)
	var combat: Node = _sim.get("combat") as Node
	if combat != null:
		_check(int(combat.call("get_pending_count")) == 0,
			"combat did not auto-release the first filing")
	var stale_ids: Array = _sim.get("_pending_ids") as Array
	_check(not stale_ids.has(first_id),
		"stale pending id survived the reconcile in _on_tick()")

	# A fresh live filing must be stampable even though an older id went stale.
	var second_id: int = int(_sim.call("queue_attack", attacker, target, no_alternatives))
	_check(second_id >= 0, "queue_attack rejected the second filing")
	var verdict: Dictionary = _sim.call("stamp") as Dictionary
	_check(not verdict.is_empty(), "stamp() failed on a live filing after a stale id")


func _finish() -> bool:
	if _fail.is_empty():
		print("CHECK_RUNTIME_CONTRACT: PASS (wildlife_events=%d, pending=ok)" % _moved_events)
	else:
		for reason in _fail:
			printerr("CHECK_RUNTIME_CONTRACT: FAIL %s" % reason)
	quit()
	return true
