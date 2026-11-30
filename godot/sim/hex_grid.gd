extends Node3D
## Deterministic radius-6 hex continent. Owns every HexTile, biome lookup,
## passability and A* routing. map.gd drives it; minimap.gd reads from it.
##
## Preload constants (not class_name) keep the three hex types resolvable when
## the global-class cache is rewritten by a different Godot 4 minor version.

const HexMath = preload("res://sim/hex_math.gd")
const HexTile = preload("res://render/hex_tile.gd")

const DEFAULT_RADIUS: int = 6
const UNREACHABLE: int = 1_000_000

## Fallback palettes so a map still renders if reference data is unavailable.
const FALLBACK_BIOMES: Array[Dictionary] = [
	{"id": "filing_wastes", "name": "Filing Wastes", "visual_palette": {"ground": "#C9BFA6", "accent": "#8A7350", "hazard": "#4A3B2A"}},
	{"id": "ink_marshes", "name": "Ink Marshes", "visual_palette": {"ground": "#3B2C5A", "accent": "#6D4AA7", "hazard": "#1B1530"}},
	{"id": "rubber_jungle", "name": "Rubber Jungle", "visual_palette": {"ground": "#2F6B4F", "accent": "#4FA374", "hazard": "#1C3D2E"}},
	{"id": "meeting_marsh", "name": "Meeting Marsh", "visual_palette": {"ground": "#6B7A85", "accent": "#9FB0B8", "hazard": "#3D4951"}},
	{"id": "watercooler_oasis", "name": "Watercooler Oasis", "visual_palette": {"ground": "#D9E4DA", "accent": "#5AB4AC", "hazard": "#A8C4B8"}},
]

# Guarantee every biome appears even with an unlucky seed.
const BIOME_GUARANTEES: Array[Vector2i] = [
	Vector2i(0, 0), Vector2i(2, 0), Vector2i(-2, 1), Vector2i(0, -2), Vector2i(1, 2),
]

var radius: int = DEFAULT_RADIUS
var map_seed: int = 1337

var _tiles: Dictionary = {} # Vector2i -> HexTile
var _biomes: Array[Dictionary] = []
var _xz_bounds: Rect2 = Rect2()


# --------------------------------------------------------------------------
# Public API
# --------------------------------------------------------------------------

func build(seed_value: int, biomes_reference: Dictionary) -> void:
	clear()
	map_seed = seed_value
	_biomes = _extract_biomes(biomes_reference)

	var coords: Array[Vector2i] = HexMath.spiral(Vector2i.ZERO, radius)
	var min_x: float = INF
	var max_x: float = -INF
	var min_z: float = INF
	var max_z: float = -INF
	var guarantee_count: int = mini(BIOME_GUARANTEES.size(), _biomes.size())

	for coord in coords:
		var index: int = _biome_index_for(coord, guarantee_count)
		var biome: Dictionary = _biomes[index]
		var world_pos: Vector3 = HexMath.axial_to_world(coord.x, coord.y)
		var tile := HexTile.new()
		add_child(tile)
		tile.setup(coord, biome, world_pos, map_seed)
		_tiles[coord] = tile
		min_x = minf(min_x, world_pos.x)
		max_x = maxf(max_x, world_pos.x)
		min_z = minf(min_z, world_pos.z)
		max_z = maxf(max_z, world_pos.z)

	_xz_bounds = Rect2(min_x, min_z, max_x - min_x, max_z - min_z)


func clear() -> void:
	for child in get_children():
		child.queue_free()
	_tiles.clear()
	_xz_bounds = Rect2()


func has_tile(coord: Vector2i) -> bool:
	return _tiles.has(coord)


func get_tile(coord: Vector2i) -> HexTile:
	var tile: Variant = _tiles.get(coord, null)
	if tile is HexTile:
		return tile as HexTile
	return null


func get_all_tiles() -> Array[HexTile]:
	var out: Array[HexTile] = []
	for tile in _tiles.values():
		if tile is HexTile:
			out.append(tile as HexTile)
	return out


func get_tile_count() -> int:
	return _tiles.size()


func get_biome_at(coord: Vector2i) -> Dictionary:
	var tile: HexTile = get_tile(coord)
	if tile == null:
		return {}
	return {
		"id": tile.biome_id,
		"name": tile.biome_name,
	}


func get_tile_at_world(world_pos: Vector3) -> HexTile:
	return get_tile(HexMath.world_to_axial(world_pos))


## XZ rectangle covering all tile centres (metres/BU), before adding margins.
func get_xz_bounds() -> Rect2:
	return _xz_bounds


func get_biomes() -> Array[Dictionary]:
	return _biomes.duplicate()


func is_passable(coord: Vector2i) -> bool:
	return _tiles.has(coord)


## A* over hex neighbours. Returns [] when no route exists. The array starts
## with `start` (inclusive) and ends with `goal` (inclusive).
func find_path(start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if not is_passable(start) or not is_passable(goal):
		return path
	if start == goal:
		path.append(goal)
		return path

	var open: Array[Vector2i] = [start]
	var came_from: Dictionary = {}
	var g_score: Dictionary = {start: 0}
	var f_score: Dictionary = {start: HexMath.distance(start, goal)}

	while not open.is_empty():
		var current: Vector2i = open[0]
		var best_index: int = 0
		for i in range(1, open.size()):
			var candidate: Vector2i = open[i]
			if int(f_score.get(candidate, UNREACHABLE)) < int(f_score.get(current, UNREACHABLE)):
				current = candidate
				best_index = i
		open.remove_at(best_index)

		if current == goal:
			var step: Vector2i = goal
			while came_from.has(step):
				path.append(step)
				step = came_from[step]
			path.append(start)
			path.reverse()
			return path

		for neighbour in HexMath.neighbors(current):
			if not is_passable(neighbour):
				continue
			var tentative: int = int(g_score.get(current, UNREACHABLE)) + 1
			if tentative >= int(g_score.get(neighbour, UNREACHABLE)):
				continue
			came_from[neighbour] = current
			g_score[neighbour] = tentative
			f_score[neighbour] = tentative + HexMath.distance(neighbour, goal)
			if not open.has(neighbour):
				open.append(neighbour)

	return path


# --------------------------------------------------------------------------
# Internals
# --------------------------------------------------------------------------

func _extract_biomes(reference: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var entries: Variant = reference.get("entries", [])
	if typeof(entries) == TYPE_ARRAY:
		for entry in (entries as Array):
			if typeof(entry) == TYPE_DICTIONARY:
				out.append(entry as Dictionary)
	if out.is_empty():
		for fallback in FALLBACK_BIOMES:
			out.append(fallback.duplicate(true))
	return out


func _biome_index_for(coord: Vector2i, guarantee_count: int) -> int:
	var count: int = _biomes.size()
	if count <= 0:
		return 0
	for i in guarantee_count:
		if coord == BIOME_GUARANTEES[i]:
			return i
	var mixed: int = (coord.x * 73856093) ^ (coord.y * 19349663) ^ (map_seed * 83492791)
	return posmod(mixed, count)
