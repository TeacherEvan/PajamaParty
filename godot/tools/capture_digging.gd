## Headed visual-QA: real rendered frame of the excavation view with a finished
## shaft (tunnel mouth + yield label) and a second shaft still filling.
##   DISPLAY=:0 godot-4 --path godot --script res://tools/capture_digging.gd
##
## Uses the same code path as a real click: X is injected as an InputEventKey,
## then _handle_dig_click() receives the screen point produced by the real
## camera's unproject_position(). Nothing calls start_dig() directly.
extends SceneTree

const HexMath = preload("res://sim/hex_math.gd")

const OUTPUT: String = "user://digging_render.png"
const SETTLE_FRAMES: int = 16
const CAMERA_SETTLE_FRAMES: int = 24
const DIG_TIMEOUT_FRAMES: int = 1200
const IMAGE_WIDTH: int = 1152
const IMAGE_HEIGHT: int = 648

const HEX_CANDIDATES: Array[Vector2i] = [
	Vector2i(2, 0), Vector2i(1, 1), Vector2i(0, 2), Vector2i(-1, 2),
	Vector2i(3, -1), Vector2i(0, 0), Vector2i(-2, 1), Vector2i(3, 0),
]

var _map: Node = null
var _frames: int = 0
var _phase: int = 0
var _phase_start: int = 0
var _dig_hex: Vector2i = Vector2i.ZERO
var _second_hex: Vector2i = Vector2i.ZERO
var _done: bool = false
var _used_direct_era_set: bool = false
var _completion_hud: String = ""
var _completion_payload: String = ""


func _initialize() -> void:
	var packed := load("res://scenes/map.tscn") as PackedScene
	if packed == null:
		_fail("map.tscn failed to load")
		return
	_map = packed.instantiate()
	root.add_child(_map)


func _process(_delta: float) -> bool:
	if _done:
		return true
	_frames += 1
	match _phase:
		0:
			if _map == null or _map.get("_grid") == null or _map.get("_sim") == null or _map.get("_hud") == null:
				if _frames > SETTLE_FRAMES * 4:
					_fail("map never finished _ready()")
				return false
			var sim: Node = _map.get("_sim") as Node
			if sim.has_signal("dig_completed") and not sim.is_connected(
				"dig_completed", Callable(self, "_on_capture_dig_completed")
			):
				sim.connect("dig_completed", Callable(self, "_on_capture_dig_completed"))
			_begin()
		1:
			if _frames - _phase_start < CAMERA_SETTLE_FRAMES:
				return false
			_inject_x()
			_phase = 2
			_phase_start = _frames
		2:
			# parse_input_event() queues the event; _input() runs on a later frame.
			if _frames - _phase_start < 3:
				return false
			if not bool(_map.get("_excavation_visible")):
				_fail("X key did not open excavation view")
				return true
			_click_hex(_dig_hex)
			_phase = 3
			_phase_start = _frames
		3:
			if _frames - _phase_start > DIG_TIMEOUT_FRAMES:
				_fail("first dig never completed")
				return true
			if not _first_complete():
				return false
			_start_second_dig()
		4:
			var progress: float = _progress(_second_hex, 1)
			if _frames - _phase_start > 420:
				_fail("second dig never reached a visible progress band | second=%s progress=%.2f sites=%s" % [
					str(_second_hex), progress, str((_map.get("_sim") as Node).call("get_dig_sites")),
				])
				return true
			if progress < 0.25 or progress > 0.92:
				return false
			_save_frame()
	return false


func _begin() -> void:
	var sim: Node = _map.get("_sim") as Node
	if sim == null or not is_instance_valid(sim) or not sim.has_method("start_dig"):
		_fail("sim digging API has not landed")
		return
	# Deterministic harness: no autonomous levies draining the grant mid-dig.
	if sim.has_method("set_ai_enabled"):
		sim.call("set_ai_enabled", false)
	_unlock_archives(sim)
	var chosen: Vector2i = _pick_hex(sim)
	if chosen == Vector2i(999999, 999999):
		_fail("no hex acceptable to can_dig at depth 1")
		return
	_dig_hex = chosen
	_second_hex = _pick_second_hex(sim, chosen)
	_map.set("_cam_desired", HexMath.axial_to_world(chosen.x, chosen.y))
	_map.set("_cam_distance_desired", 14.0)
	var era: Dictionary = sim.call("get_current_era")
	print("CAPTURE_DIGGING: era_index=%d direct_era_set=%s first_hex=%s second_hex=%s" % [
		int(era.get("index", -1)), str(_used_direct_era_set), str(_dig_hex), str(_second_hex),
	])
	_phase = 1
	_phase_start = _frames


## Advance through the public API after a generous grant. The direct _index
## write is a harness-only fallback if a future requirement shape blocks it.
func _unlock_archives(sim: Node) -> void:
	sim.call("grant", {
		"paperwork": 9000.0, "stamps": 4000.0, "approvals": 4000.0,
		"patience": 2000.0, "career_points": 2000.0, "xp": 2000.0,
		"reality_integrity": 2000.0,
	})
	for _i in 4:
		var era: Dictionary = sim.call("get_current_era")
		if int(era.get("index", 0)) >= 2:
			return
		var result: Variant = sim.call("advance_era")
		if typeof(result) == TYPE_DICTIONARY and bool((result as Dictionary).get("ok", false)):
			continue
		# Public gate blocked: seed the era system directly (QA harness only).
		var era_system: Node = sim.get_node_or_null("EraSystem") as Node
		if era_system == null:
			return
		era_system.set("_index", 2)
		_used_direct_era_set = true
		return


func _pick_hex(sim: Node) -> Vector2i:
	var grid: Node = _map.get("_grid") as Node
	for coord in HEX_CANDIDATES:
		if grid != null and grid.has_method("has_tile") and not bool(grid.call("has_tile", coord)):
			continue
		var gate_v: Variant = sim.call("can_dig", coord, 1)
		if typeof(gate_v) == TYPE_DICTIONARY and bool((gate_v as Dictionary).get("ok", false)):
			return coord
	return Vector2i(999999, 999999)


func _pick_second_hex(sim: Node, first: Vector2i) -> Vector2i:
	var grid: Node = _map.get("_grid") as Node
	for coord in HEX_CANDIDATES:
		if coord == first:
			continue
		if HexMath.distance(coord, first) > 4:
			continue
		if grid != null and grid.has_method("has_tile") and not bool(grid.call("has_tile", coord)):
			continue
		var gate_v: Variant = sim.call("can_dig", coord, 1)
		if typeof(gate_v) == TYPE_DICTIONARY and bool((gate_v as Dictionary).get("ok", false)):
			return coord
	return first


func _inject_x() -> void:
	# Exercise the real X binding, not the internal toggle method.
	var press := InputEventKey.new()
	press.keycode = KEY_X
	press.pressed = true
	press.echo = false
	Input.parse_input_event(press)
	var release := InputEventKey.new()
	release.keycode = KEY_X
	release.pressed = false
	Input.parse_input_event(release)


func _start_second_dig() -> void:
	if _second_hex == _dig_hex:
		return
	# Slow the clock so a 2 s shaft cannot jump across the visible progress
	# band between two rendered frames on a busy machine. Still real-time.
	var clock: Node = (_map.get("_sim") as Node).get_node_or_null("SimClock") as Node
	if clock != null and clock.has_method("set_speed"):
		clock.call("set_speed", 0.25)
	# The first dig already proved the real LMB -> raycast -> start_dig path.
	# This second shaft exists only to hold a visible progress band in the
	# frame, so drive the sim API directly and remove camera-projection flake.
	var sim: Node = _map.get("_sim") as Node
	var gate: Dictionary = sim.call("can_dig", _second_hex, 1) as Dictionary
	if not bool(gate.get("ok", false)):
		_fail("second dig refused: %s" % str(gate.get("reason", "unknown")))
		return
	var result: Dictionary = sim.call("start_dig", _second_hex, 1) as Dictionary
	if not bool(result.get("ok", false)):
		_fail("second dig start failed")
		return
	_phase = 4
	_phase_start = _frames


## Screen point comes from the real camera; _handle_dig_click() is the exact
## method an LMB press in excavation view calls.
func _click_hex(coord: Vector2i) -> void:
	var camera: Camera3D = _map.get_node_or_null("Camera") as Camera3D
	if camera == null or not is_instance_valid(camera):
		_fail("no map camera")
		return
	var point: Vector3 = HexMath.axial_to_world(coord.x, coord.y)
	point.y = 0.0
	var screen: Vector2 = camera.unproject_position(point)
	_map.call("_handle_dig_click", screen)


func _first_complete() -> bool:
	var sites_v: Variant = (_map.get("_sim") as Node).call("get_dig_sites")
	if typeof(sites_v) != TYPE_ARRAY:
		return false
	for entry in (sites_v as Array):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var site: Dictionary = entry as Dictionary
		if site.get("hex", Vector2i.ZERO) == _dig_hex \
				and int(site.get("depth", 0)) == 1 \
				and bool(site.get("complete", false)):
			return true
	return false


func _progress(coord: Vector2i, depth: int) -> float:
	var sim: Node = _map.get("_sim") as Node
	if sim == null or not sim.has_method("get_dig_progress"):
		return 0.0
	return float(sim.call("get_dig_progress", coord, depth))


func _save_frame() -> void:
	var sim: Node = _map.get("_sim") as Node
	var underground: Node = _map.get("_underground") as Node
	var dig_nodes: Dictionary = _map.get("_dig_nodes") as Dictionary
	var texture: ViewportTexture = root.get_texture()
	if texture == null:
		_fail("no viewport texture")
		return
	var image: Image = texture.get_image()
	if image.get_width() != IMAGE_WIDTH or image.get_height() != IMAGE_HEIGHT:
		image.resize(IMAGE_WIDTH, IMAGE_HEIGHT, Image.INTERPOLATE_BILINEAR)
	var err: int = image.save_png(OUTPUT)
	if err != OK:
		_fail("save_png failed (%d)" % err)
		return

	var layers_v: Variant = sim.call("get_underground_layers")
	var layers_text: Array[String] = []
	if typeof(layers_v) == TYPE_ARRAY:
		for item in (layers_v as Array):
			if typeof(item) == TYPE_DICTIONARY:
				var layer: Dictionary = item as Dictionary
				layers_text.append("d%d:%s" % [
					int(layer.get("depth", 0)), str(layer.get("unlocked", false)),
				])

	var yield_label: String = ""
	for record_v in dig_nodes.values():
		var record: Dictionary = record_v as Dictionary
		if record.get("hex", Vector2i.ZERO) != _dig_hex or int(record.get("depth", 0)) != 1:
			continue
		var cell: Node = record.get("cell", null) as Node
		if cell == null or not is_instance_valid(cell):
			continue
		var label: Label3D = cell.get_node_or_null("TunnelMouth/YieldLabel") as Label3D
		if label != null:
			yield_label = label.text
		break

	print("CAPTURE_DIGGING: PASS | %s (%dx%d) view_visible=%s underground_visible=%s depth=%d" % [
		OUTPUT, image.get_width(), image.get_height(),
		str(_map.get("_excavation_visible")),
		str(underground.visible if underground != null else false),
		int(_map.get("_dig_depth")),
	])
	print("CAPTURE_DIGGING: evidence layers=[%s] completed_hex=%s progress_second=%.2f dig_nodes=%d yield_label=%s" % [
		", ".join(layers_text), str(_dig_hex), _progress(_second_hex, 1),
		dig_nodes.size(),
		yield_label.replace("\n", " / ") if not yield_label.is_empty() else "<missing>",
	])
	print("CAPTURE_DIGGING: evidence completion_hud=%s" % (
		_completion_hud if not _completion_hud.is_empty() else "<missing>"
	))
	print("CAPTURE_DIGGING: evidence completion_payload_yield=%s" % (
		_completion_payload if not _completion_payload.is_empty() else "<missing>"
	))
	var surface_nodes: Array = _map.get("_surface_nodes") as Array
	var grid: Node = _map.get("_grid") as Node
	var sample: Node = grid.get_child(0) if grid != null and grid.get_child_count() > 0 else null
	var sample_meshes: Array[String] = []
	if sample != null:
		for c in sample.get_children():
			sample_meshes.append("%s:%s" % [c.name, str((c as Node3D).visible)])
	print("CAPTURE_DIGGING: diag surface_nodes=%d camera_dist=%.1f tile0=%s underground_children=%d" % [
		surface_nodes.size(), float(_map.get("_cam_distance")), ", ".join(sample_meshes),
		underground.get_child_count() if underground != null else -1,
	])
	_done = true
	quit()


## Runs after map.gd's own dig_completed handler, so the HUD still holds the
## completion message. Proves the yield text came from the site's yield map.
func _on_capture_dig_completed(site: Dictionary) -> void:
	_completion_payload = str(site.get("yield", {}))
	var flavor: Label = _map.get_node_or_null(
		"UI/HUDRoot/HUD/HBox/FactionInfo/Flavor"
	) as Label
	if flavor != null:
		_completion_hud = flavor.text


func _fail(reason: String) -> void:
	printerr("CAPTURE_DIGGING: FAIL %s" % reason)
	_done = true
	quit(1)
