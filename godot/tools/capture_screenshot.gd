## Headed visual-QA helper: render the playable map and save one real frame.
## Run from the workspace root:
##   DISPLAY=:0 godot-4 --path godot --script res://tools/capture_screenshot.gd
extends SceneTree

const OUTPUT: String = "user://game_render.png"
const SETTLE_FRAMES: int = 40

var _frames: int = 0
var _saved: bool = false
var _scene: Node = null


func _initialize() -> void:
	var packed := load("res://scenes/map.tscn") as PackedScene
	if packed == null:
		push_error("capture_screenshot: map.tscn failed to load")
		quit()
		return
	_scene = packed.instantiate()
	root.add_child(_scene)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 2 and _scene != null:
		# The unattended cursor sits at (0,0), which the game reads as
		# "pan up-left". Freeze that input so proof frames are reproducible.
		_scene.set("_codex_visible", true)
	if _frames < SETTLE_FRAMES or _saved:
		return false
	_saved = true
	var texture: ViewportTexture = root.get_texture()
	if texture == null:
		push_error("capture_screenshot: no viewport texture")
		quit()
		return true
	var image: Image = texture.get_image()
	var err: int = image.save_png(OUTPUT)
	if err != OK:
		push_error("capture_screenshot: save_png failed (%d)" % err)
	else:
		print("capture_screenshot: saved %s (%dx%d)" % [OUTPUT, image.get_width(), image.get_height()])
	quit()
	return true
