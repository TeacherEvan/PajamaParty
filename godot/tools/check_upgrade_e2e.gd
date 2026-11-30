## Runtime gate: real map.tscn + real U key events, end to end. Proves the
## player path (selection, spend, discounted price, HUD, rank visual, max rank).
## Headless Godot dispatches injected keys on the following frame, so every
## press and its assertions are deliberately split across two frames.
extends SceneTree

const MAP_SCENE := preload("res://scenes/map.tscn")

var _scene: Node = null
var _sim: Node = null
var _target: Node3D = null
var _coord: Vector2i = Vector2i.ZERO
var _frames: int = 0
var _step: int = 0
var _signals: int = 0
var _fail: Array[String] = []
var _pending_level: int = 0
var _pending_cost: Dictionary = {}
var _pending_before: Dictionary = {}

func _initialize() -> void:
	var packed := MAP_SCENE as PackedScene
	_scene = packed.instantiate()
	root.add_child(_scene)

func _press(code: int) -> void:
	var down := InputEventKey.new()
	down.keycode = code
	down.pressed = true
	Input.parse_input_event(down)
	var up := InputEventKey.new()
	up.keycode = code
	up.pressed = false
	Input.parse_input_event(up)

func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fail.append(msg)

func _on_upgraded(_hex: Vector2i, _u: Dictionary, _level: int) -> void:
	_signals += 1

func _finish() -> void:
	if _fail.is_empty():
		print("CHECK_UPGRADE_E2E: PASS signals=%d" % _signals)
	else:
		print("CHECK_UPGRADE_E2E: FAIL (%d)" % _fail.size())
		for f in _fail:
			print("  ! " + f)

func _hud_row(key: String) -> String:
	var panel: Node = _scene.find_child("BuildingInspector", true, false)
	if panel == null:
		return ""
	var row: Node = (panel as Node).find_child(key, true, false)
	if row is Label:
		return (row as Label).text
	return ""


func _press_phase(level: int) -> bool:
	var next_up: Dictionary = _sim.call("get_next_upgrade", _coord) as Dictionary
	_check(not next_up.is_empty(), "no upgrade to buy for rank %d" % level)
	if next_up.is_empty():
		return false
	_check(bool(_sim.call("can_upgrade", _coord, str(next_up.get("id", "")))),
		"can_upgrade false for rank %d" % level)
	_pending_level = level
	var priced: Variant = _sim.call("get_effective_upgrade_cost", _coord)
	_check(typeof(priced) == TYPE_DICTIONARY and not (priced as Dictionary).is_empty(),
		"no effective cost for rank %d" % level)
	_pending_cost = priced as Dictionary
	_pending_before = _sim.call("get_resources") as Dictionary
	var parts: Array[String] = []
	for k in _pending_cost.keys():
		parts.append("%s %s" % [str(k), str(_pending_cost[k])])
	var advertised: String = "COST: " + ", ".join(parts)
	_check(_hud_row("Cost") == advertised,
		"HUD cost '%s' != charged '%s'" % [_hud_row("Cost"), advertised])
	_press(KEY_U)
	return true

func _verify_phase() -> void:
	var lvl: int = int(_sim.call("get_upgrade_level", _coord))
	_check(lvl == _pending_level, "level %d != expected %d" % [lvl, _pending_level])
	var after: Dictionary = _sim.call("get_resources") as Dictionary
	for k in _pending_cost.keys():
		var spent: float = float(_pending_before.get(k, 0.0)) - float(after.get(k, 0.0))
		_check(absf(spent - float(_pending_cost[k])) < 0.001,
			"rank %d cost %s: spent %.3f expected %.3f" % [
				_pending_level, str(k), spent, float(_pending_cost[k])])
	var vis: Node = null
	if _target != null:
		vis = _target.get_node_or_null("BuildingVisual")
	var rl: Node = null
	if vis != null:
		rl = vis.get_node_or_null("RankLabel")
	if rl is Label3D:
		var txt: String = (rl as Label3D).text
		_check(txt == "RANK %d/5" % _pending_level,
			"rank label '%s' at level %d" % [txt, _pending_level])
	else:
		_check(false, "no RankLabel on BuildingVisual")

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 5:
		return false
	if _step == 0:
		_sim = _scene.get_node_or_null("GameDirector")
		if _sim == null:
			_check(false, "no GameDirector")
			_finish()
			return true
		_sim.call("grant", {
			"paperwork": 100000.0, "stamps": 100000.0, "approvals": 100000.0,
			"patience": 100000.0, "career_points": 100000.0, "reality_integrity": 100000.0,
			"xp": 100000.0,
		})
		# Freeze the 10 Hz clock so tick income is not mistaken for upgrade spend.
		var clock: Node = _sim.get_node_or_null("SimClock")
		if clock != null:
			clock.call("stop")
		else:
			_check(false, "no SimClock child")
		var nodes: Dictionary = _scene.get("_building_nodes") as Dictionary
		_check(nodes.size() > 0, "no building nodes")
		if nodes.is_empty():
			_finish()
			return true
		_coord = nodes.keys()[0] as Vector2i
		_target = nodes[_coord] as Node3D
		_check(_target != null, "target is null")
		_sim.connect("building_upgraded", Callable(self, "_on_upgraded"))
		_scene.call("_select_building", _target)
		_step = 1
		return false
	if _step == 1:
		_check(_scene.get("_selected_building") == _target, "selection not held")
		_check(int(_sim.call("get_upgrade_level", _coord)) == 0, "initial level != 0")
		_step = 2
		return false
	if _step >= 2 and _step <= 11:
		if _step % 2 == 0:
			if not _press_phase(_step / 2):
				_finish()
				return true
		else:
			_verify_phase()
		_step += 1
		return false
	if _step == 12:
		_check(_signals == 5, "building_upgraded signals=%d expected 5" % _signals)
		var next2: Dictionary = _sim.call("get_next_upgrade", _coord) as Dictionary
		_check(next2.is_empty(), "upgrade offered past rank 5")
		_press(KEY_U)
		_step = 13
		return false
	if _step == 13:
		_check(int(_sim.call("get_upgrade_level", _coord)) == 5,
			"6th U press changed level")
		_check(_signals == 5, "6th U press emitted a signal")
		var panel: Node = _scene.find_child("BuildingInspector", true, false)
		if panel is PanelContainer and (panel as PanelContainer).visible:
			var lrow: Node = (panel as PanelContainer).find_child("Level", true, false)
			if lrow is Label:
				_check((lrow as Label).text == "RANK 5/5",
					"HUD rank '%s'" % (lrow as Label).text)
			else:
				_check(false, "HUD has no Level row")
		else:
			_check(false, "HUD BuildingInspector not visible")
		_finish()
		return true
	return false
