## Headed visual-QA: zoom the playable map in to the starting cluster so units,
## buildings and the audit target are actually visible.
##   DISPLAY=:0 godot-4 --path godot --script res://tools/capture_closeup.gd
extends SceneTree

const OUTPUT: String = "user://game_closeup.png"
const SETTLE_FRAMES: int = 55

var _frames: int = 0
var _saved: bool = false
var _map: Node = null


func _initialize() -> void:
	var packed := load("res://scenes/map.tscn") as PackedScene
	if packed == null:
		push_error("closeup: map.tscn failed to load")
		quit()
		return
	_map = packed.instantiate()
	root.add_child(_map)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 12 and _map != null:
		# Settle after _ready() so the grid/camera exist, then zoom onto the
		# starting cluster around hex (0,0) where units and buildings spawn.
		_map.set("_cam_desired", Vector3(0.0, 0.0, 0.0))
		_map.set("_cam_distance_desired", 15.0)
	if _frames < SETTLE_FRAMES or _saved:
		return false
	_saved = true
	var units: Node = _map.get_node_or_null("Units")
	var buildings: Node = _map.get_node_or_null("Buildings")
	var wildlife: Node = _map.get_node_or_null("Wildlife")
	print("CLOSEUP units=%d buildings=%d wildlife=%s" % [
		units.get_child_count() if units != null else -1,
		buildings.get_child_count() if buildings != null else -1,
		wildlife.get_child_count() if wildlife != null else -1,
	])
	var texture: ViewportTexture = root.get_texture()
	if texture == null:
		push_error("closeup: no viewport texture")
		quit()
		return true
	var image: Image = texture.get_image()
	var err: int = image.save_png(OUTPUT)
	if err != OK:
		push_error("closeup: save_png failed (%d)" % err)
	else:
		print("closeup: saved %s (%dx%d)" % [OUTPUT, image.get_width(), image.get_height()])
	quit()
	return true
