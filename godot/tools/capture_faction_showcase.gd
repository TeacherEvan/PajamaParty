## Headed visual-QA helper: render one real frame per faction art kit.
## Swaps the live map through all five dossiers in order and saves a rendered
## PNG for each, proving the units/buildings are actually spawned on screen.
##   DISPLAY=:0 godot-4 --path godot --script res://tools/capture_faction_showcase.gd
extends SceneTree

const FACTION_IDS: Array[String] = [
	"paperwork_hegemony",
	"cargo_cult_confederacy",
	"synergy_syndicate",
	"aesthetic_imperium",
	"revisionist_collective",
]
const FREEZE_FRAME: int = 2
const SETTLE_FRAMES: int = 10
const IMAGE_WIDTH: int = 1152
const IMAGE_HEIGHT: int = 648

var _frames: int = 0
var _scene: Node = null
## Number of swaps already issued (0..FACTION_IDS.size()).
var _issued: int = 0
## Frame the most recent swap was issued on, or -1 while waiting to save.
var _swap_frame: int = -1


func _initialize() -> void:
	var packed := load("res://scenes/map.tscn") as PackedScene
	if packed == null:
		printerr("FACTION_SHOWCASE: map.tscn failed to load")
		quit(1)
		return
	_scene = packed.instantiate()
	if _scene == null:
		printerr("FACTION_SHOWCASE: map.tscn instantiate returned null")
		quit(1)
		return
	root.add_child(_scene)


func _process(_delta: float) -> bool:
	if not is_instance_valid(_scene):
		printerr("FACTION_SHOWCASE: map scene disappeared")
		quit(1)
		return true

	_frames += 1
	if _frames == FREEZE_FRAME:
		# The real cursor sits at (0,0), which the game correctly interprets as
		# "pan up-left". Holding the Codex flag freezes edge-pan so every frame
		# is framed identically. Direct _swap_faction() calls are not gated by
		# this flag (only key input is), so the swaps still go through.
		_scene.set("_codex_visible", true)

	if _swap_frame < 0 and _issued < FACTION_IDS.size():
		_begin_swap()
	elif _swap_frame >= 0 and _frames >= _swap_frame + SETTLE_FRAMES:
		_save_frame(FACTION_IDS[_issued - 1])
		_swap_frame = -1
		if _issued >= FACTION_IDS.size():
			quit()
			return true
	return false


func _begin_swap() -> void:
	var id: String = FACTION_IDS[_issued]
	if _scene.has_method("_swap_faction"):
		_scene.call("_swap_faction", id)
	else:
		printerr("FACTION_SHOWCASE: _swap_faction missing on map scene")
	_issued += 1
	_swap_frame = _frames


## Save the rendered frame and print the single evidence line for one faction.
func _save_frame(id: String) -> void:
	var token: String = ""
	var units: int = -1
	var buildings: int = -1
	var err: int = -1

	var token_v: Variant = _scene.get("_art_token")
	if token_v is String:
		token = token_v as String
	elif token_v != null:
		token = str(token_v)

	var units_v: Variant = _scene.get("_units")
	if units_v is Array:
		units = (units_v as Array).size()

	var buildings_v: Variant = _scene.get("_buildings_root")
	if buildings_v is Node:
		buildings = (buildings_v as Node).get_child_count()

	var texture: ViewportTexture = root.get_texture()
	if texture != null:
		var image: Image = texture.get_image()
		if image != null:
			if image.get_width() != IMAGE_WIDTH or image.get_height() != IMAGE_HEIGHT:
				image.resize(IMAGE_WIDTH, IMAGE_HEIGHT, Image.INTERPOLATE_BILINEAR)
			err = image.save_png("user://faction_%s.png" % id)

	print("FACTION_SHOWCASE id=%s token=%s units=%d buildings=%d saved=%d" % [
		id, token, units, buildings, err,
	])
