extends RefCounted
## Preloaded by consumers instead of using class_name: Godot 4.7 and 4.3 write
## incompatible global-class caches, which makes switching versions break lookups.
## Axial hex mathematics for flat-top hexes with circumradius 1 BU.
##
## Layout (q, r) -> world (x, z), Z-up, Y is height:
##     x = size * 1.5 * q
##     z = size * sqrt(3) * (r + q / 2)
##
## All helpers are static so they can be called from any node without state.

const SQRT3: float = 1.7320508075688772

## Flat-top axial neighbour directions, ordered clockwise from +q.
const DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1),
	Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1),
]


static func axial_to_world(q: int, r: int, size: float = 1.0) -> Vector3:
	return Vector3(
		size * 1.5 * float(q),
		0.0,
		size * SQRT3 * (float(r) + float(q) * 0.5)
	)


static func world_to_axial(world_pos: Vector3, size: float = 1.0) -> Vector2i:
	var qf: float = (2.0 / 3.0 * world_pos.x) / size
	var rf: float = (-1.0 / 3.0 * world_pos.x + SQRT3 / 3.0 * world_pos.z) / size
	return _cube_round(qf, rf)


## Round fractional axial coordinates to the nearest hex (cube rounding).
static func _cube_round(qf: float, rf: float) -> Vector2i:
	var x: float = qf
	var z: float = rf
	var y: float = -x - z
	var rx: int = roundi(x)
	var ry: int = roundi(y)
	var rz: int = roundi(z)
	var x_diff: float = absf(float(rx) - x)
	var y_diff: float = absf(float(ry) - y)
	var z_diff: float = absf(float(rz) - z)
	if x_diff > y_diff and x_diff > z_diff:
		rx = -ry - rz
	elif y_diff > z_diff:
		ry = -rx - rz
	else:
		rz = -rx - ry
	return Vector2i(rx, rz)


static func distance(a: Vector2i, b: Vector2i) -> int:
	var dq: int = a.x - b.x
	var dr: int = a.y - b.y
	return int((absi(dq) + absi(dq + dr) + absi(dr)) / 2)


static func neighbors(coord: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dir in DIRECTIONS:
		out.append(coord + dir)
	return out


## All coords exactly `radius` steps from center (center excluded for radius > 0).
static func ring(center: Vector2i, radius: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if radius <= 0:
		out.append(center)
		return out
	var current: Vector2i = center + DIRECTIONS[4] * radius
	for side in 6:
		for _step in radius:
			out.append(current)
			current = current + DIRECTIONS[side]
	return out


## Center plus every ring from 1 through radius (radius 6 => 127 tiles).
static func spiral(center: Vector2i, radius: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.append(center)
	for k in range(1, radius + 1):
		out.append_array(ring(center, k))
	return out


static func coord_key(coord: Vector2i) -> String:
	return "%d,%d" % [coord.x, coord.y]
