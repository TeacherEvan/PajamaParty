extends Control
## Top-right tactical minimap. Pure _draw(): biome-coloured tiles, unit dots,
## selected-unit ring and the camera's ground-plane footprint.
## Visual polish: theme-integrated colors, spring-animated camera footprint.

## Preloaded instead of class_name so version-swapped global caches can't break it.
const HexGrid = preload("res://sim/hex_grid.gd")
const CodexThemeScript = preload("res://theme/codex_theme.gd")
const FOOTPRINT_EPSILON: float = 0.05

var _grid: HexGrid = null
var _units_root: Node3D = null
var _camera: Camera3D = null
var _selected: Node = null

var _scale: float = 1.0
var _offset: Vector2 = Vector2.ZERO

# Spring state for camera footprint
var _footprint_vertices: PackedVector2Array = PackedVector2Array()
var _footprint_target: PackedVector2Array = PackedVector2Array()
var _footprint_velocities: Array[Vector2] = []

# Redraw scheduling state
var _dirty: bool = false
var _redraw_accum: float = 0.0
var _units_signature_cache: PackedVector3Array = PackedVector3Array()


func _ready() -> void:
	set_process(true)


func setup(grid: HexGrid, units_root: Node3D, camera: Camera3D) -> void:
	_grid = grid
	_units_root = units_root
	_camera = camera
	queue_redraw()


## Request a redraw only when visible state actually changed.
## map.gd calls this every frame, so it only marks dirty; _process() samples
## transform, footprint and unit positions once on its throttled tick.
func invalidate() -> void:
	_dirty = true


func _process(delta: float) -> void:
	# Throttle redraws to ~30 Hz; skip entirely when nothing changed.
	_redraw_accum += delta
	var sample: bool = _redraw_accum >= 1.0 / 30.0
	if sample:
		_redraw_accum = 0.0
		# Sample once per tick instead of once per invalidate() plus once per
		# frame: the four camera raycasts and the unit scan are the costly part.
		_compute_transform()
		var target_poly: PackedVector2Array = _compute_footprint_target()
		if not _footprint_close(target_poly, _footprint_target):
			_init_footprint_springs(target_poly)
			_dirty = true
		var units_now: PackedVector3Array = _collect_unit_positions()
		if not _units_close(units_now, _units_signature_cache):
			_units_signature_cache = units_now
			_dirty = true

	# Springs still advance every real frame; a new target is installed before
	# the step so reduced-motion snapping sees it on the same tick.
	_animate_footprint_springs(delta)

	if sample and (_dirty or not _footprint_close(_footprint_vertices, _footprint_target)):
		_dirty = false
		queue_redraw()


## Ground-plane camera footprint in map space, closed back to its first vertex.
func _compute_footprint_target() -> PackedVector2Array:
	var out := PackedVector2Array()
	var corners: PackedVector3Array = _camera_corners_world()
	if corners.size() != 4:
		return out
	for corner in corners:
		out.append(_to_map(corner))
	out.append(out[0])
	return out


## Cheap per-frame signature for unit dots: their world positions.
func _collect_unit_positions() -> PackedVector3Array:
	var out := PackedVector3Array()
	if _units_root == null or not is_instance_valid(_units_root):
		return out
	for child in _units_root.get_children():
		if not (child is Node3D):
			continue
		var unit: Node3D = child as Node3D
		out.append(unit.global_position)
	return out


func set_selected(unit: Node) -> void:
	_selected = unit
	queue_redraw()


func _draw() -> void:
	# Theme-integrated background and border
	var bg_color: Color = CodexThemeScript.get_token("bg_manila_deep")
	bg_color.a = 0.94
	var border_color: Color = CodexThemeScript.get_token("border")
	border_color.a = 0.7
	draw_rect(Rect2(Vector2.ZERO, size), bg_color, true)
	draw_rect(Rect2(Vector2.ZERO, size), border_color, false, 1.5)

	if not _compute_transform():
		return

	if _grid != null and is_instance_valid(_grid):
		for tile in _grid.get_all_tiles():
			if not is_instance_valid(tile):
				continue
			var p: Vector2 = _to_map(tile.global_position)
			draw_circle(p, maxf(_scale * 0.52, 1.5), tile.ground_color)

	if _units_root != null and is_instance_valid(_units_root):
		for child in _units_root.get_children():
			if not (child is Node3D):
				continue
			var unit: Node3D = child as Node3D
			var p: Vector2 = _to_map(unit.global_position)
			var role: String = str(unit.get("role"))
			draw_circle(p, 3.0, _role_color(role))
			if unit == _selected:
				draw_arc(p, 5.5, 0.0, TAU, 20, CodexThemeScript.get_token("aesthetic_gold"), 1.5)

	# Camera footprint (spring state is advanced in _process(); draw cached vertices)
	if not _footprint_vertices.is_empty():
		draw_polyline(_footprint_vertices, CodexThemeScript.get_token("stamp_red_pale"), 2.0, true)


func _compute_transform() -> bool:
	if _grid == null or not is_instance_valid(_grid):
		return false
	var bounds: Rect2 = _grid.get_xz_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return false
	var pad: float = 8.0
	var usable: Vector2 = size - Vector2(pad * 2.0, pad * 2.0)
	if usable.x <= 1.0 or usable.y <= 1.0:
		return false
	_scale = minf(usable.x / bounds.size.x, usable.y / bounds.size.y)
	var drawn_width: float = bounds.size.x * _scale
	var drawn_height: float = bounds.size.y * _scale
	_offset = Vector2(
		(size.x - drawn_width) * 0.5 - bounds.position.x * _scale,
		(size.y - drawn_height) * 0.5 - bounds.position.y * _scale
	)
	return true


func _to_map(world_pos: Vector3) -> Vector2:
	return Vector2(world_pos.x, world_pos.z) * _scale + _offset


## Screen corners cast down onto the y=0 ground plane.
func _camera_corners_world() -> PackedVector3Array:
	var out := PackedVector3Array()
	if _camera == null or not is_instance_valid(_camera):
		return out
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return out
	var vs: Vector2 = Vector2(viewport.size)
	if vs.x <= 0.0 or vs.y <= 0.0:
		return out

	var screens: Array[Vector2] = [
		Vector2(0.0, 0.0), Vector2(vs.x, 0.0),
		Vector2(vs.x, vs.y), Vector2(0.0, vs.y),
	]
	for screen in screens:
		var origin: Vector3 = _camera.project_ray_origin(screen)
		var direction: Vector3 = _camera.project_ray_normal(screen)
		if direction.y >= -0.0001:
			return PackedVector3Array()
		var t: float = -origin.y / direction.y
		out.append(origin + direction * t)
	return out


func _role_color(role: String) -> Color:
	match role:
		"infantry":
			return Color(0.90, 0.82, 0.62)
		"support":
			return Color(0.42, 0.78, 0.72)
		"heavy":
			return Color(0.86, 0.38, 0.34)
		"recon":
			return Color(0.95, 0.70, 0.30)
		"airborne":
			return Color(0.55, 0.74, 0.95)
		"siege":
			return Color(0.72, 0.52, 0.90)
		"leader":
			return Color(1.0, 0.90, 0.40)
		_:
			return Color(0.85, 0.85, 0.85)


## True when two vertex arrays match within FOOTPRINT_EPSILON.
func _footprint_close(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	if a.size() != b.size():
		return false
	var eps_sq: float = FOOTPRINT_EPSILON * FOOTPRINT_EPSILON
	for idx in a.size():
		if a[idx].distance_squared_to(b[idx]) > eps_sq:
			return false
	return true


## True when two unit-position lists match within FOOTPRINT_EPSILON.
func _units_close(a: PackedVector3Array, b: PackedVector3Array) -> bool:
	if a.size() != b.size():
		return false
	var eps_sq: float = FOOTPRINT_EPSILON * FOOTPRINT_EPSILON
	for idx in a.size():
		if a[idx].distance_squared_to(b[idx]) > eps_sq:
			return false
	return true


## Initialize spring state for camera footprint vertices.
func _init_footprint_springs(target: PackedVector2Array) -> void:
	if _footprint_vertices.size() != target.size():
		_footprint_vertices = PackedVector2Array()
		_footprint_target = PackedVector2Array()
		_footprint_velocities = []
		for i in target.size():
			_footprint_vertices.append(target[i])
			_footprint_target.append(target[i])
			_footprint_velocities.append(Vector2.ZERO)
	else:
		_footprint_target = target.duplicate()


## Animate footprint vertices with spring physics using the real frame delta.
## Reduced motion snaps straight to the target instead of running springs.
func _animate_footprint_springs(delta: float) -> void:
	if _footprint_vertices.is_empty() or _footprint_vertices.size() != _footprint_target.size():
		return
	if CodexThemeScript.use_reduced_motion():
		var snapped: bool = false
		for idx in _footprint_vertices.size():
			if _footprint_vertices[idx] != _footprint_target[idx]:
				_footprint_vertices[idx] = _footprint_target[idx]
				snapped = true
			_footprint_velocities[idx] = Vector2.ZERO
		if snapped:
			_dirty = true
		return
	for i in _footprint_vertices.size():
		var current := _footprint_vertices[i]
		var target := _footprint_target[i]
		var vel := _footprint_velocities[i]
		var result := CodexThemeScript.spring_step(current.x, target.x, vel.x, 120.0, 18.0, delta)
		_footprint_vertices[i] = Vector2(result.x, current.y)
		_footprint_velocities[i] = Vector2(result.y, vel.y)
		result = CodexThemeScript.spring_step(current.y, target.y, vel.y, 120.0, 18.0, delta)
		_footprint_vertices[i] = Vector2(_footprint_vertices[i].x, result.x)
		_footprint_velocities[i] = Vector2(_footprint_velocities[i].x, result.y)
