## Headed visual-QA: render every building_visual.gd state in one real frame.
##   DISPLAY=:0 godot-4 --path godot --script res://tools/capture_animation_showcase.gd
extends SceneTree

const OUTPUT: String = "user://animation_showcase.png"
const VisualScript = preload("res://entities/building_visual.gd")

const SHOWCASE: Array[Dictionary] = [
	{"state": "blueprint", "progress": 0.0},
	{"state": "constructing", "progress": 0.42},
	{"state": "active", "progress": 0.0},
	{"state": "upgraded_02", "progress": 0.0},
	{"state": "upgraded_03", "progress": 0.0},
	{"state": "stalled", "progress": 0.0},
]

var _frames: int = 0
var _saved: bool = false
var _visuals: Array = []


func _initialize() -> void:
	var stage := Node3D.new()
	root.add_child(stage)

	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.14, 0.16, 0.19)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.58, 0.62)
	env.environment = environment
	stage.add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -28.0, 0.0)
	sun.light_energy = 1.5
	stage.add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-18.0, 150.0, 0.0)
	fill.light_energy = 0.55
	stage.add_child(fill)

	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 3.5, 10.4)
	camera.look_at(Vector3(0.0, 1.05, 0.0), Vector3.UP)
	camera.fov = 56.0
	stage.add_child(camera)

	for i in SHOWCASE.size():
		var entry: Dictionary = SHOWCASE[i]
		var visual: Node3D = VisualScript.new()
		visual.name = "Showcase_%s" % str(entry["state"])
		stage.add_child(visual)
		visual.setup("paper_mill", "hegemony")
		visual.set_state(str(entry["state"]), float(entry["progress"]))
		visual.global_position = Vector3(-4.5 + 1.8 * float(i), 0.0, 0.0)
		_visuals.append(visual)

	var title := Label3D.new()
	title.text = "CONSTRUCTION / UPGRADE / ACTIVE-MINE STATE SHOWCASE"
	title.font_size = 48
	title.pixel_size = 0.0075
	title.position = Vector3(0.0, 3.35, 0.0)
	title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	stage.add_child(title)

	print("SHOWCASE: instanced %d states" % _visuals.size())


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 45 or _saved:
		return false
	_saved = true
	for visual in _visuals:
		var label: Node = visual.get_node_or_null("StatusLabel")
		if label != null:
			print("STATE %s -> %s" % [visual.state, label.text])
	var texture: ViewportTexture = root.get_texture()
	if texture == null:
		push_error("showcase: no viewport texture")
		quit()
		return true
	var image: Image = texture.get_image()
	var err: int = image.save_png(OUTPUT)
	if err != OK:
		push_error("showcase: save_png failed (%d)" % err)
	else:
		print("showcase: saved %s (%dx%d)" % [OUTPUT, image.get_width(), image.get_height()])
	quit()
	return true
