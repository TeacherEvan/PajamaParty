extends Node3D
## Reusable subterranean cross-section visual for the real-time digging system.
##
## Deliberately independent of map.gd: everything is driven through the public
## setup()/reveal()/set_progress()/mark_complete()/set_visible_layer()/clear()
## API, so it can be instanced in a bare QA harness and rendered standalone.
##
## Two thin hex slabs are stacked below the surface (depth 1 at y=-1.6, depth 2
## at y=-3.2). Geometry is shared: one CylinderMesh for all faces, one torus for
## every tunnel mouth, one disc mesh for every progress fill. Only the small
## floating yield labels are per-dig. A radius-4 spiral is 61 cells per depth,
## so the complete view is ~122 cell containers even before any dig starts.

const HexMath = preload("res://sim/hex_math.gd")
const GLBAssets = preload("res://render/glb_assets.gd")

const CELL_RADIUS: int = 4
const DEPTH_Y: Dictionary = {1: -1.6, 2: -3.2}
## A small lateral shift keeps the deeper slab readable behind the upper one
## instead of hiding directly underneath it.
const DEPTH_Z_OFFSET: Dictionary = {1: 0.0, 2: 1.35}
const DEFAULT_DEPTHS: Array[int] = [1, 2]

## Dim base, active base, and revealed tints per layer. The active layer reads
## brighter than the inactive one so a cross-section still shows both depths.
const BASE_COLOR: Dictionary = {
	1: Color(0.13, 0.27, 0.31),
	2: Color(0.25, 0.14, 0.33),
}
const REVEALED_COLOR: Dictionary = {
	1: Color(0.27, 0.66, 0.63),
	2: Color(0.62, 0.38, 0.78),
}

var _grid: Node = null
var _layer_info: Dictionary = {}
var _cells: Dictionary = {} ## depth -> Dictionary(coord -> Node3D container)
var _progress_nodes: Dictionary = {} ## "q,r|d" -> MeshInstance3D
var _complete_nodes: Dictionary = {} ## "q,r|d" -> Node3D
var _active_depth: int = 1

var _cell_mesh: CylinderMesh = null
var _disc_mesh: CylinderMesh = null
var _ring_mesh: TorusMesh = null
var _shaft_mesh: CylinderMesh = null
var _base_mats: Dictionary = {}
var _dim_mats: Dictionary = {}
var _revealed_mats: Dictionary = {}
var _progress_mat: StandardMaterial3D = null
var _complete_mat: StandardMaterial3D = null
var _core_mat: StandardMaterial3D = null


func _init() -> void:
	_cell_mesh = CylinderMesh.new()
	_cell_mesh.top_radius = 0.93
	_cell_mesh.bottom_radius = 0.93
	_cell_mesh.height = 0.10
	_cell_mesh.radial_segments = 6
	_cell_mesh.rings = 1
	_cell_mesh.cap_top = true
	_cell_mesh.cap_bottom = true

	_disc_mesh = CylinderMesh.new()
	_disc_mesh.top_radius = 1.0
	_disc_mesh.bottom_radius = 1.0
	_disc_mesh.height = 0.06
	_disc_mesh.radial_segments = 24
	_disc_mesh.rings = 1
	_disc_mesh.cap_top = true
	_disc_mesh.cap_bottom = true

	_ring_mesh = TorusMesh.new()
	_ring_mesh.inner_radius = 0.66
	_ring_mesh.outer_radius = 0.86
	_ring_mesh.rings = 6
	_ring_mesh.ring_segments = 24

	_shaft_mesh = CylinderMesh.new()
	_shaft_mesh.top_radius = 0.09
	_shaft_mesh.bottom_radius = 0.09
	_shaft_mesh.height = 2.0
	_shaft_mesh.radial_segments = 8
	_shaft_mesh.cap_top = true
	_shaft_mesh.cap_bottom = true

	_progress_mat = StandardMaterial3D.new()
	_progress_mat.albedo_color = Color(0.24, 0.94, 0.92)
	_progress_mat.emission_enabled = true
	_progress_mat.emission = Color(0.10, 0.72, 0.70)
	_progress_mat.emission_energy = 0.75
	_progress_mat.roughness = 0.35

	_complete_mat = StandardMaterial3D.new()
	_complete_mat.albedo_color = Color(1.0, 0.82, 0.30)
	_complete_mat.emission_enabled = true
	_complete_mat.emission = Color(1.0, 0.66, 0.14)
	_complete_mat.emission_energy = 1.1
	_complete_mat.roughness = 0.28

	# Dark throat inside the glowing rim: reads as an opening, not a badge.
	_core_mat = StandardMaterial3D.new()
	_core_mat.albedo_color = Color(0.16, 0.07, 0.03)
	_core_mat.emission_enabled = true
	_core_mat.emission = Color(0.38, 0.14, 0.02)
	_core_mat.emission_energy = 0.25
	_core_mat.roughness = 1.0

	for depth in DEFAULT_DEPTHS:
		var tint: Color = BASE_COLOR.get(depth, Color(0.2, 0.2, 0.2))
		var revealed: Color = REVEALED_COLOR.get(depth, Color(0.5, 0.5, 0.5))

		var base := StandardMaterial3D.new()
		base.albedo_color = tint
		base.emission_enabled = true
		base.emission = tint
		base.emission_energy = 0.10
		base.roughness = 0.9
		_base_mats[depth] = base

		var dim := StandardMaterial3D.new()
		dim.albedo_color = tint.darkened(0.55)
		dim.roughness = 0.95
		_dim_mats[depth] = dim

		var lit := StandardMaterial3D.new()
		lit.albedo_color = revealed
		lit.emission_enabled = true
		lit.emission = revealed
		lit.emission_energy = 0.45
		lit.roughness = 0.55
		_revealed_mats[depth] = lit


## layers is the sim's Array[Dictionary] (depth, name, era_required, unlocked).
## grid is optional: when it answers has_tile(), cells are limited to the
## authored continent. Missing layer entries fall back to depths 1 and 2.
func setup(layers: Array, grid: Node = null) -> void:
	clear()
	_grid = grid
	for item in layers:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = item as Dictionary
		var depth: int = int(entry.get("depth", 0))
		if depth <= 0:
			continue
		_layer_info[depth] = {
			"depth": depth,
			"name": str(entry.get("name", "Layer %d" % depth)),
			"era_required": int(entry.get("era_required", 0)),
			"unlocked": bool(entry.get("unlocked", false)),
		}
	if _layer_info.is_empty():
		for depth in DEFAULT_DEPTHS:
			_layer_info[depth] = {
				"depth": depth,
				"name": "The Archives" if depth == 1 else "The Deep Filing",
				"era_required": 2 if depth == 1 else 3,
				"unlocked": false,
			}

	for depth in DEFAULT_DEPTHS:
		if not _cells.has(depth):
			_cells[depth] = {}
		var coords: Array[Vector2i] = HexMath.spiral(Vector2i.ZERO, CELL_RADIUS)
		for coord in coords:
			if _grid != null and _grid.has_method("has_tile"):
				if not bool(_grid.call("has_tile", coord)):
					continue
			_ensure_cell(coord, depth)
	_add_decor()
	set_visible_layer(_active_depth)


## A handful of Blender-authored props make the slabs read as places rather
## than a flat grid. Kept sparse so the dig feedback stays visually dominant.
func _add_decor() -> void:
	var specs: Array = [
		[Vector2i(-1, 0), 1, "PROP_archives_shelf_01.glb", 0.95],
		[Vector2i(1, -1), 1, "PROP_filing_cabinet_01.glb", 0.90],
		[Vector2i(-2, 2), 1, "PROP_floating_file_01.glb", 0.85],
		[Vector2i(0, 1), 2, "PROP_floating_file_01.glb", 0.95],
		[Vector2i(-1, -1), 2, "PROP_archives_shelf_01.glb", 0.90],
		[Vector2i(2, -2), 2, "PROP_filing_cabinet_01.glb", 0.85],
	]
	for spec in specs:
		var coord: Vector2i = spec[0]
		var depth: int = int(spec[1])
		if not _cells.has(depth):
			continue
		var cell: Node3D = _ensure_cell(coord, depth)
		var model: Node3D = GLBAssets.scaled_model(str(spec[2]), float(spec[3]), "underground")
		if model == null:
			continue
		model.name = "Decor"
		model.position = Vector3(0.0, 0.12, 0.0)
		cell.add_child(model)


func layer_name(depth: int) -> String:
	var info: Dictionary = _layer_info.get(depth, {}) as Dictionary
	return str(info.get("name", "The Archives" if depth == 1 else "The Deep Filing"))


func get_cell(hex: Vector2i, depth: int) -> Node3D:
	return _ensure_cell(hex, depth)


## Bring a cell out of the dim background and give it its layer's lit tint.
func reveal(hex: Vector2i, depth: int) -> void:
	var cell: Node3D = _ensure_cell(hex, depth)
	if cell == null:
		return
	cell.set_meta("revealed", true)
	var face: MeshInstance3D = cell.get_node_or_null("Face") as MeshInstance3D
	if face != null:
		face.material_override = _revealed_mats.get(depth, _base_mats.get(depth, null))


## Active digs fill a bright disc from the cell centre outwards.
func set_progress(hex: Vector2i, depth: int, progress: float) -> void:
	reveal(hex, depth)
	var cell: Node3D = _ensure_cell(hex, depth)
	if cell == null:
		return
	var key: String = _key(hex, depth)
	var disc: MeshInstance3D = _progress_nodes.get(key, null) as MeshInstance3D
	if disc == null or not is_instance_valid(disc):
		disc = MeshInstance3D.new()
		disc.name = "ProgressDisc"
		disc.mesh = _disc_mesh
		disc.material_override = _progress_mat
		disc.position = Vector3(0.0, 0.10, 0.0)
		cell.add_child(disc)
		_progress_nodes[key] = disc
	# A completed cell is authoritative: never resurrect a progress disc on it.
	if _complete_nodes.has(key):
		disc.visible = false
		return
	disc.visible = true
	var amount: float = clampf(progress, 0.0, 1.0)
	var radius: float = maxf(0.04, 0.80 * amount)
	disc.scale = Vector3(radius, 1.0, radius)


## Completed digs get a bright tunnel mouth and a small floating yield label.
## Calling this repeatedly is idempotent — the label text is simply refreshed.
func mark_complete(hex: Vector2i, depth: int, yield_value: Variant) -> void:
	reveal(hex, depth)
	var cell: Node3D = _ensure_cell(hex, depth)
	if cell == null:
		return
	var key: String = _key(hex, depth)
	var disc: MeshInstance3D = _progress_nodes.get(key, null) as MeshInstance3D
	if disc != null and is_instance_valid(disc):
		disc.visible = false
	var mouth: Node3D = _complete_nodes.get(key, null) as Node3D
	if mouth == null or not is_instance_valid(mouth):
		mouth = Node3D.new()
		mouth.name = "TunnelMouth"
		mouth.position = Vector3(0.0, 0.13, 0.0)

		var glow := MeshInstance3D.new()
		glow.name = "MouthGlow"
		glow.mesh = _disc_mesh
		glow.material_override = _core_mat
		glow.scale = Vector3(0.62, 1.0, 0.62)
		mouth.add_child(glow)

		var ring := MeshInstance3D.new()
		ring.name = "MouthRing"
		ring.mesh = _ring_mesh
		ring.material_override = _complete_mat
		mouth.add_child(ring)

		# A thin lit shaft ties the underground mouth to the surface hex above.
		var shaft := MeshInstance3D.new()
		shaft.name = "ShaftBeam"
		shaft.mesh = _shaft_mesh
		shaft.material_override = _complete_mat
		shaft.position = Vector3(0.0, 1.0, 0.0)
		mouth.add_child(shaft)

		var label := Label3D.new()
		label.name = "YieldLabel"
		label.font_size = 40
		label.pixel_size = 0.010
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position = Vector3(0.0, 1.55, 0.0)
		label.modulate = Color(1.0, 0.92, 0.55)
		label.outline_size = 8
		label.outline_modulate = Color(0.0, 0.0, 0.0, 0.95)
		mouth.add_child(label)

		cell.add_child(mouth)
		_complete_nodes[key] = mouth
	var label_node: Label3D = mouth.get_node_or_null("YieldLabel") as Label3D
	if label_node != null:
		label_node.text = "%s\n%s" % [layer_name(depth), _yield_text(yield_value)]


## Focus a layer: its faces use the bright base tint, the other layer stays
## visible but dimmed so the two-level cross-section still reads at a glance.
func set_visible_layer(depth: int) -> void:
	_active_depth = depth
	for d in _cells.keys():
		var layer: Dictionary = _cells[d] as Dictionary
		for coord in layer.keys():
			var cell: Node3D = layer[coord] as Node3D
			if cell == null or not is_instance_valid(cell):
				continue
			var revealed: bool = bool(cell.get_meta("revealed", false))
			var face: MeshInstance3D = cell.get_node_or_null("Face") as MeshInstance3D
			if face == null:
				continue
			if revealed:
				face.material_override = _revealed_mats.get(d, null)
			elif int(d) == _active_depth:
				face.material_override = _base_mats.get(d, null)
			else:
				face.material_override = _dim_mats.get(d, null)


## Retire a site's decorations when the sim drops it (e.g. on a faction swap).
## The underlying cell stays revealed — an excavated shaft does not fill in.
func clear_cell_state(hex: Vector2i, depth: int) -> void:
	var key: String = _key(hex, depth)
	var disc: MeshInstance3D = _progress_nodes.get(key, null) as MeshInstance3D
	if disc != null and is_instance_valid(disc):
		disc.queue_free()
	_progress_nodes.erase(key)
	var mouth: Node3D = _complete_nodes.get(key, null) as Node3D
	if mouth != null and is_instance_valid(mouth):
		mouth.queue_free()
	_complete_nodes.erase(key)


func clear() -> void:
	for child in get_children():
		child.queue_free()
	_cells.clear()
	_progress_nodes.clear()
	_complete_nodes.clear()
	_layer_info.clear()
	_grid = null
	_active_depth = 1


# --------------------------------------------------------------------------
# Internals
# --------------------------------------------------------------------------

func _ensure_cell(hex: Vector2i, depth: int) -> Node3D:
	if not _cells.has(depth):
		_cells[depth] = {}
	var layer: Dictionary = _cells[depth] as Dictionary
	var existing: Variant = layer.get(hex, null)
	if existing is Node3D and is_instance_valid(existing):
		return existing as Node3D
	var cell := Node3D.new()
	cell.name = "CELL_d%d_%d_%d" % [depth, hex.x, hex.y]
	var world: Vector3 = HexMath.axial_to_world(hex.x, hex.y)
	world.y = float(DEPTH_Y.get(depth, -1.6))
	world.z += float(DEPTH_Z_OFFSET.get(depth, 0.0))
	cell.position = world
	cell.set_meta("hex_coord", hex)
	cell.set_meta("depth", depth)

	var face := MeshInstance3D.new()
	face.name = "Face"
	face.mesh = _cell_mesh
	face.material_override = _base_mats.get(depth, null)
	cell.add_child(face)
	add_child(cell)
	layer[hex] = cell
	return cell


func _key(hex: Vector2i, depth: int) -> String:
	return "%d,%d|%d" % [hex.x, hex.y, depth]


func _yield_text(value: Variant) -> String:
	if typeof(value) == TYPE_DICTIONARY:
		var parts: Array[String] = []
		for key in (value as Dictionary).keys():
			parts.append("%s %s" % [str(key).substr(0, 3).to_upper(), _signed(value[key])])
		return " + ".join(parts)
	if typeof(value) == TYPE_ARRAY:
		var parts: Array[String] = []
		for item in (value as Array):
			parts.append(str(item))
		return ", ".join(parts)
	return str(value)


func _signed(value: Variant) -> String:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		var number: float = float(value)
		return ("+" if number >= 0.0 else "") + str(int(number) if is_equal_approx(number, floorf(number)) else number)
	return str(value)
