## Headless QA gate for the Cargo Cult mimicry contract.
##   godot-4 --headless --path godot --script res://tools/check_mimicry.gd
extends SceneTree

const GameDirector = preload("res://sim/game_director.gd")

var _director: Node = null
var _frames: int = 0
var _done: bool = false


func _initialize() -> void:
	_director = GameDirector.new()
	root.add_child(_director)
	var project_dir: String = ProjectSettings.globalize_path("res://").rstrip("/\\")
	var data_path: String = project_dir.get_base_dir().path_join(
		"data/factions/cargo_cult_confederacy.json"
	)
	var file: FileAccess = FileAccess.open(data_path, FileAccess.READ)
	var faction: Dictionary = {}
	if file != null:
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if typeof(parsed) == TYPE_DICTIONARY:
			faction = parsed as Dictionary
	if faction.is_empty():
		printerr("CHECK_MIMICRY: FAIL could not load faction JSON at %s" % data_path)
		_done = true
		quit()
		return
	_director.call("setup", faction)
	var target: Dictionary = {
		"id": "rival_ministry", "name": "Rival Ministry", "role": "building",
		"is_building": true,
		"stats": {"hp": 180, "attack": 20, "defense": 18, "move": 0, "upkeep": 7},
		"hex": Vector2i(-5, 3),
	}
	var pending: int = int(_director.call("copy_target", target))
	if pending <= 0:
		printerr("CHECK_MIMICRY: FAIL copy_target -> %d" % pending)
		_done = true
		quit()


func _process(_delta: float) -> bool:
	if _done:
		return true
	_frames += 1
	var replicas: Array[Dictionary] = _director.call("get_replicas")
	if replicas.is_empty():
		if _frames > 600:
			printerr("CHECK_MIMICRY: FAIL rehearsal never completed")
			_done = true
			quit()
		return false

	_done = true
	var fails: int = 0
	var replica: Dictionary = replicas[0]
	var stats: Dictionary = replica.get("stats", {})
	# 180*0.7 = 126 (epsilon fix); 20*0.7 = 14; upkeep stays verbatim at 7.
	if int(stats.get("hp", 0)) != 126:
		printerr("FAIL hp floor: %s" % str(stats.get("hp")))
		fails += 1
	if int(stats.get("attack", 0)) != 14:
		printerr("FAIL attack floor: %s" % str(stats.get("attack")))
		fails += 1
	if int(stats.get("upkeep", 0)) != 7:
		printerr("FAIL upkeep preserved: %s" % str(stats.get("upkeep")))
		fails += 1
	if not bool(replica.get("is_decoy", false)):
		printerr("FAIL building replica is not a decoy")
		fails += 1
	var candidates: Array[Dictionary] = []
	candidates.append({"id": "real", "role": "building", "stats": {}, "is_decoy": false})
	candidates.append(replica)
	var picked: Dictionary = _director.call("pick_target", candidates)
	if str(picked.get("id", "")) != str(replica.get("id", "")):
		printerr("FAIL decoy targeting: %s" % str(picked.get("id")))
		fails += 1
	if fails == 0:
		print("CHECK_MIMICRY: PASS")
	else:
		printerr("CHECK_MIMICRY: %d FAILURES" % fails)
	quit()
	return true
