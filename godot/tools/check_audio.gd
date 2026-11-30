extends SceneTree
## Runtime gate for the procedural audio layer. Proves that all bundled WAVs
## decode into streams, the AudioDirector binds to the live GameDirector, every
## cue plays without error, and signal-driven cues fire safely.

const CUES := ["stamp", "paper", "approval", "rejected", "dig", "era", "alert"]

var _map: Node = null
var _director: Node = null
var _game: Node = null
var _frames: int = 0
var _done: bool = false


func _initialize() -> void:
	var packed := load("res://scenes/map.tscn") as PackedScene
	if packed == null:
		print("CHECK_AUDIO: FAIL map scene missing")
		_done = true
		return
	_map = packed.instantiate()
	root.add_child(_map)
	_director = root.get_node_or_null("AudioDirector")


func _process(_dt: float) -> bool:
	if _done:
		return true
	_frames += 1
	if _frames < 40:
		return false

	if _director == null:
		_fail("AudioDirector autoload missing")
		return true
	var status: Dictionary = _director.call("get_status")
	var cues: int = int(status.get("cues", 0))
	if cues != CUES.size():
		_fail("expected %d decoded cues, got %d" % [CUES.size(), cues])
		return true
	if not bool(status.get("enabled", false)):
		_fail("audio disabled")
		return true

	_game = _find_director(root)
	if _game == null:
		_fail("GameDirector not found in tree")
		return true
	if not bool(status.get("bound", false)):
		_fail("AudioDirector did not bind to GameDirector")
		return true
	if int(status.get("music", 0)) != 3:
		_fail("expected 3 music beds, got %d" % int(status.get("music", 0)))
		return true
	if str(status.get("track", "")) != "surface":
		_fail("default music track is '%s'" % str(status.get("track", "")))
		return true
	_director.call("set_underground", true, 2)
	if str(_director.call("get_status").get("track", "")) != "deep":
		_fail("underground depth 2 did not switch to deep bed")
		return true
	_director.call("set_underground", true, 1)
	if str(_director.call("get_status").get("track", "")) != "archives":
		_fail("underground depth 1 did not switch to archives bed")
		return true
	_director.call("set_underground", false, 1)
	if str(_director.call("get_status").get("track", "")) != "surface":
		_fail("surface context did not restore the surface bed")
		return true

	# First drive signal→cue wiring with no direct play() calls, so the status
	# proves the autoload really subscribed to the live GameDirector signals.
	_game.emit_signal("dig_started", {"hex": [0, 0], "depth": 1})
	_game.emit_signal("era_changed", {"index": 2})
	_game.emit_signal("copy_filed", 1, "src")
	_game.emit_signal("attack_released", [0, 0], [1, 0], 3.0)
	var wired: Dictionary = _director.call("get_status").get("last", {})
	for expected in ["dig", "era", "approval", "stamp"]:
		if not wired.has(expected):
			_fail("signal did not trigger cue '%s'" % expected)
			return true

	# Every cue must be playable; exercise the real stream + player path.
	for cue in CUES:
		_director.call("play", cue)

	var after: Dictionary = _director.call("get_status")
	var last: Dictionary = after.get("last", {})
	if last.keys().size() < CUES.size():
		_fail("not all cues marked played: %s" % [str(last.keys())])
		return true

	print("CHECK_AUDIO: PASS cues=%d bound=%s played=%d signals=4" % [
		cues, str(bool(after.get("bound", false))), last.keys().size(),
	])
	_done = true
	return true


func _fail(reason: String) -> void:
	print("CHECK_AUDIO: FAIL %s" % reason)
	_done = true


func _find_director(node: Node) -> Node:
	if node == null:
		return null
	if node.name == "GameDirector":
		return node
	for child in node.get_children():
		var found := _find_director(child)
		if found != null:
			return found
	return null
