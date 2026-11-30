## Headed visual-QA helper: render the codex with the Absurdity Annex selected
## and save one real frame.
##   DISPLAY=:0 godot-4 --path godot --script res://tools/capture_absurdity.gd
extends SceneTree

const OUTPUT: String = "user://absurdity_render.png"
const SETTLE_FRAMES: int = 40

var _frames: int = 0
var _saved: bool = false
var _codex: Node = null
var _selected: bool = false
var _found: bool = false


func _initialize() -> void:
	var packed := load("res://ui/codex.tscn") as PackedScene
	if packed == null:
		push_error("capture_absurdity: codex.tscn failed to load")
		quit()
		return
	_codex = packed.instantiate()
	root.add_child(_codex)


func _process(_delta: float) -> bool:
	_frames += 1
	# Wait for the codex autoload wiring and list population before selecting.
	if not _selected and _frames >= 3:
		_selected = true
		var list: ItemList = _codex.get_node_or_null(
			"HSplitContainer/Left/Entries"
		) as ItemList
		if list != null:
			for i in list.item_count:
				if list.get_item_text(i).find("Absurdity") >= 0:
					list.select(i)
					_codex.call("_on_entry_selected", i)
					_found = true
					break
		if not _found:
			push_error("capture_absurdity: Annex entry not found in codex list")

	if _frames < SETTLE_FRAMES or _saved:
		return false
	_saved = true
	var texture: ViewportTexture = root.get_texture()
	if texture == null:
		push_error("capture_absurdity: no viewport texture")
		quit()
		return true
	var image: Image = texture.get_image()
	var err: int = image.save_png(OUTPUT)
	if err != OK:
		push_error("capture_absurdity: save_png failed (%d)" % err)
	else:
		print("capture_absurdity: saved %s (%dx%d) annex=%s" % [
			OUTPUT, image.get_width(), image.get_height(), str(_found),
		])
	quit()
	return true
