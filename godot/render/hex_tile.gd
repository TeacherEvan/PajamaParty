extends Node3D
## Preloaded by consumers instead of using class_name: Godot 4.7 and 4.3 write
## incompatible global-class caches, which makes switching versions break lookups.
## One column of the hex continent: a 1 BU circumradius, 6-sided cylinder with
## a biome top face, a small accent marker, and a raycast collider. The top face
## comes from the Blender kit GLB when available; the procedural cap is the
## fallback. The column, accent and collider are always procedural.

const GLBAssets = preload("res://render/glb_assets.gd")

const RADIUS: float = 1.0
const CAP_HEIGHT: float = 0.2
const COLUMN_HEIGHT: float = 1.0
const SIDES: int = 6

## Seasonal tint blend factor (0.0 = pure biome, 1.0 = pure season).
## A value of 0.4 gives a noticeable but not overwhelming seasonal shift.
const SEASON_BLEND: float = 0.4

var coord: Vector2i = Vector2i.ZERO
var biome_id: String = ""
var biome_name: String = ""
var map_seed: int = 1337
var ground_color: Color = Color(0.5, 0.5, 0.5, 1.0)
var accent_color: Color = Color(0.8, 0.8, 0.8, 1.0)

## Base biome colors (unmodulated by season) for blending.
var _base_ground_color: Color = Color(0.5, 0.5, 0.5, 1.0)
var _base_accent_color: Color = Color(0.8, 0.8, 0.8, 1.0)

var _cap: MeshInstance3D = null
var _column: MeshInstance3D = null
var _accent: MeshInstance3D = null
var _body: StaticBody3D = null
var _biome_art: Node3D = null
var _world_systems: Node = null


func setup(tile_coord: Vector2i, biome: Dictionary, world_pos: Vector3, seed: int = 1337) -> void:
	coord = tile_coord
	biome_id = str(biome.get("id", ""))
	biome_name = str(biome.get("name", ""))
	map_seed = seed
	name = "HEX_%d_%d" % [coord.x, coord.y]
	position = world_pos

	var raw_palette: Variant = biome.get("visual_palette", null)
	var palette: Dictionary = {}
	if typeof(raw_palette) == TYPE_DICTIONARY:
		palette = raw_palette as Dictionary
	ground_color = _html_color(palette.get("ground", "#888888"), Color(0.5, 0.5, 0.5))
	accent_color = _html_color(palette.get("accent", "#CCCCCC"), Color(0.8, 0.8, 0.8))
	_base_ground_color = ground_color
	_base_accent_color = accent_color
	var hazard_color: Color = _html_color(palette.get("hazard", "#333333"), Color(0.2, 0.2, 0.2))

	_build_column(hazard_color)
	if not _build_art_cap():
		_build_cap(ground_color)
	_build_accent(accent_color)
	_build_collider()
	
	# Add biome-specific ambient particles
	_build_biome_particles()

	set_meta("hex_coord", coord)
	set_meta("biome_id", biome_id)
	
	# Connect to WorldSystems for seasonal changes
	call_deferred("_connect_world_systems")


func _html_color(value: Variant, fallback: Color) -> Color:
	var text: String = str(value).strip_edges()
	if not text.begins_with("#"):
		return fallback
	return Color.html(text)


func _connect_world_systems() -> void:
	# map.gd creates GameDirector as a CHILD OF THE MAP NODE, and
	# game_director.gd puts WorldSystems beneath it. The old root-relative
	# lookups never found it. Walk up from this tile until an ancestor owns a
	# GameDirector child; the root itself is the final candidate.
	if not is_inside_tree():
		return
	var director: Node = null
	var ancestor: Node = self
	while ancestor != null:
		var candidate: Node = ancestor.get_node_or_null(NodePath("GameDirector"))
		if candidate != null:
			director = candidate
			break
		ancestor = ancestor.get_parent()
	if director == null:
		return
	_world_systems = director.get_node_or_null(NodePath("WorldSystems"))
	if _world_systems != null and _world_systems.has_signal("season_changed"):
		if not _world_systems.season_changed.is_connected(_on_season_changed):
			_world_systems.season_changed.connect(_on_season_changed)
		# Apply current season immediately
		var current_season: Dictionary = _world_systems.call("get_season")
		if not current_season.is_empty():
			_apply_seasonal_tint(current_season)


func _on_season_changed(season: Dictionary) -> void:
	if season.is_empty():
		return
	_apply_seasonal_tint(season)


func _apply_seasonal_tint(season: Dictionary) -> void:
	var season_palette: Dictionary = _as_dict(season.get("visual_palette", {}))
	if season_palette.is_empty():
		return
	
	var season_ground: Color = _html_color(season_palette.get("ground", "#888888"), _base_ground_color)
	var season_accent: Color = _html_color(season_palette.get("accent", "#CCCCCC"), _base_accent_color)
	
	# Blend base biome colors with season colors
	var blended_ground: Color = _base_ground_color.lerp(season_ground, SEASON_BLEND)
	var blended_accent: Color = _base_accent_color.lerp(season_accent, SEASON_BLEND)
	
	ground_color = blended_ground
	accent_color = blended_accent
	
	# Apply to procedural cap if present
	if _cap != null and _cap.material_override != null:
		(_cap.material_override as StandardMaterial3D).albedo_color = blended_ground
	
	# Apply to biome art GLB if present
	if _biome_art != null:
		_apply_color_modulate_to_node(_biome_art, blended_ground)
	
	# Apply to accent marker
	if _accent != null and _accent.material_override != null:
		(_accent.material_override as StandardMaterial3D).albedo_color = blended_accent


func _apply_color_modulate_to_node(node: Node3D, color: Color) -> void:
	# Recursively tint authored GLB surface materials. As in
	# _apply_pbr_to_imported(), never synthesize a fresh white material_override
	# (that was the white-tile bug): duplicate each authored StandardMaterial3D,
	# apply the season tint to the duplicate, and write it back to its surface.
	# GLB meshes are shared across tiles by the GLBAssets cache, so a material
	# already carrying this exact tint is skipped instead of re-duplicated on
	# every tile / every seasonal tick.
	var tint_meta: StringName = &"pp_season_tint_color"
	var surface_mesh: Resource = null
	var is_mesh_node: bool = false
	if node is MeshInstance3D:
		surface_mesh = (node as MeshInstance3D).mesh
		is_mesh_node = true
	elif node is ImporterMeshInstance3D:
		surface_mesh = (node as ImporterMeshInstance3D).mesh
		is_mesh_node = true

	if is_mesh_node:
		var has_authored_material: bool = false
		if surface_mesh != null and surface_mesh.has_method(&"get_surface_count"):
			# ImporterMesh exposes get/set_surface_material(); Mesh (incl.
			# ArrayMesh) exposes surface_get/set_material(). Probe both names
			# so a bundled GLB never reads a null material and installs white.
			var get_mat_method: StringName = &"surface_get_material"
			var set_mat_method: StringName = &"surface_set_material"
			if surface_mesh is ImporterMesh:
				get_mat_method = &"get_surface_material"
				set_mat_method = &"set_surface_material"
			if not surface_mesh.has_method(get_mat_method):
				get_mat_method = &"get_surface_material"
			if not surface_mesh.has_method(set_mat_method):
				set_mat_method = &"set_surface_material"
			if not surface_mesh.has_method(get_mat_method):
				get_mat_method = StringName()
			var surface_count: int = int(surface_mesh.call(&"get_surface_count"))
			for i in range(surface_count):
				if get_mat_method == StringName():
					break
				var surface_mat: Material = surface_mesh.call(get_mat_method, i) as Material
				if surface_mat == null:
					continue
				has_authored_material = true
				if surface_mat is StandardMaterial3D:
					var standard_mat: StandardMaterial3D = surface_mat as StandardMaterial3D
					if standard_mat.has_meta(tint_meta) and standard_mat.get_meta(tint_meta) is Color:
						var applied: Color = standard_mat.get_meta(tint_meta) as Color
						if applied.is_equal_approx(color):
							continue
					var tinted: StandardMaterial3D = standard_mat.duplicate() as StandardMaterial3D
					tinted.albedo_color = color
					tinted.set_meta(tint_meta, color)
					if set_mat_method != StringName():
						surface_mesh.call(set_mat_method, i, tinted)

		# Safe fallback: no authored surface material (e.g. zero surfaces).
		# Duplicate an existing StandardMaterial3D override so a shared resource
		# is never mutated; otherwise create one. This never replaces authored
		# surface materials with a white override.
		# Same ImporterMeshInstance3D guard as _apply_pbr_to_imported().
		if not has_authored_material and node is MeshInstance3D:
			var override_mat: Material = (node as MeshInstance3D).material_override
			var tinted_override: StandardMaterial3D
			if override_mat is StandardMaterial3D:
				tinted_override = (override_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			else:
				tinted_override = StandardMaterial3D.new()
			tinted_override.albedo_color = color
			(node as MeshInstance3D).material_override = tinted_override

	for child in node.get_children():
		if child is Node3D:
			_apply_color_modulate_to_node(child as Node3D, color)


func _as_dict(value: Variant) -> Dictionary:
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}


func _build_column(dark: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = RADIUS
	mesh.bottom_radius = RADIUS
	mesh.height = COLUMN_HEIGHT
	mesh.radial_segments = SIDES
	mesh.rings = 1
	mesh.cap_top = true
	mesh.cap_bottom = true

	_column = MeshInstance3D.new()
	_column.name = "Column"
	_column.mesh = mesh
	_column.position = Vector3(0.0, -CAP_HEIGHT - COLUMN_HEIGHT * 0.5, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = dark.darkened(0.25)
	mat.roughness = 0.95
	mat.metallic = 0.0
	mat.ao_light_affected = true
	_column.material_override = mat
	add_child(_column)


## Use the exported hex-top GLB when present. Its authored top face is at
## y = 0.2 with a 1 BU circumradius, so shifting it by -0.2 lines its surface
## up with the procedural cap's y = 0 and leaves the column below it.
## Variant (01/02/03) is chosen deterministically per tile using the same
## hash as HexGrid._biome_index_for for consistency.
func _build_art_cap() -> bool:
	if biome_id.is_empty():
		return false
	
	# Deterministic variant selection (1-3) using coord + map_seed
	var mixed: int = (coord.x * 73856093) ^ (coord.y * 19349663) ^ (map_seed * 83492791)
	var variant: int = posmod(mixed, 3) + 1  # 1, 2, or 3
	
	# Try the selected variant first, fall back to _01, then procedural cap
	var filename: String = "HEX_%s_%02d.glb" % [biome_id, variant]
	var model: Node3D = GLBAssets.load_model(filename)
	if model == null:
		# Fallback to _01 variant
		model = GLBAssets.load_model("HEX_%s_01.glb" % biome_id)
	if model == null:
		return false
	
	var box: AABB = GLBAssets.local_aabb(model)
	model.position.y = -(box.position.y + box.size.y)
	model.name = "BiomeArt"
	_biome_art = model
	
	# Apply PBR-friendly material settings to imported GLB meshes
	_apply_pbr_to_imported(model)
	
	add_child(model)
	return true


func _apply_pbr_to_imported(node: Node3D) -> void:
	# Tune authored GLB surface materials in place instead of replacing them.
	# The previous version copied only material_override; because GLB meshes have
	# a null override it created a fresh white StandardMaterial3D and assigned it
	# as the override, which discarded every authored surface material and made
	# all 817 hex caps render white.
	var surface_mesh: Resource = null
	var is_mesh_node: bool = false
	if node is MeshInstance3D:
		surface_mesh = (node as MeshInstance3D).mesh
		is_mesh_node = true
	elif node is ImporterMeshInstance3D:
		surface_mesh = (node as ImporterMeshInstance3D).mesh
		is_mesh_node = true

	if is_mesh_node:
		var has_authored_material: bool = false
		if surface_mesh != null and surface_mesh.has_method(&"get_surface_count"):
			# ImporterMesh exposes get/set_surface_material(); Mesh (incl.
			# ArrayMesh) exposes surface_get/set_material(). Probe both names
			# so a bundled GLB never reads a null material and installs white.
			var get_mat_method: StringName = &"surface_get_material"
			var set_mat_method: StringName = &"surface_set_material"
			if surface_mesh is ImporterMesh:
				get_mat_method = &"get_surface_material"
				set_mat_method = &"set_surface_material"
			if not surface_mesh.has_method(get_mat_method):
				get_mat_method = &"get_surface_material"
			if not surface_mesh.has_method(set_mat_method):
				set_mat_method = &"set_surface_material"
			if not surface_mesh.has_method(get_mat_method):
				get_mat_method = StringName()
			var surface_count: int = int(surface_mesh.call(&"get_surface_count"))
			for i in range(surface_count):
				if get_mat_method == StringName():
					break
				var surface_mat: Material = surface_mesh.call(get_mat_method, i) as Material
				if surface_mat == null:
					continue
				has_authored_material = true
				if surface_mat is StandardMaterial3D:
					var tuned: StandardMaterial3D = (surface_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					tuned.roughness = 0.88
					tuned.metallic = 0.0
					tuned.ao_light_affected = true
					if set_mat_method != StringName():
						surface_mesh.call(set_mat_method, i, tuned)

		# Safe fallback only when there is no authored surface material (e.g. a
		# mesh with zero surfaces). Tune an existing StandardMaterial3D override
		# in place; otherwise create one. Never overwrite authored materials.
		# ImporterMeshInstance3D has no material_override property — only a
		# MeshInstance3D can safely receive this fallback. Leaving an empty
		# ImporterMesh untouched is correct; inventing a white override is not.
		if not has_authored_material and node is MeshInstance3D:
			var override_mat: Material = (node as MeshInstance3D).material_override
			var tuned_override: StandardMaterial3D
			if override_mat is StandardMaterial3D:
				tuned_override = (override_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			else:
				tuned_override = StandardMaterial3D.new()
			tuned_override.roughness = 0.88
			tuned_override.metallic = 0.0
			tuned_override.ao_light_affected = true
			(node as MeshInstance3D).material_override = tuned_override

	for child in node.get_children():
		if child is Node3D:
			_apply_pbr_to_imported(child as Node3D)


func _build_cap(ground: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = RADIUS * 0.995
	mesh.bottom_radius = RADIUS * 0.995
	mesh.height = CAP_HEIGHT
	mesh.radial_segments = SIDES
	mesh.rings = 1
	mesh.cap_top = true
	mesh.cap_bottom = true

	_cap = MeshInstance3D.new()
	_cap.name = "Cap"
	_cap.mesh = mesh
	_cap.position = Vector3(0.0, -CAP_HEIGHT * 0.5, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ground
	mat.roughness = 0.88
	mat.metallic = 0.0
	mat.ao_light_affected = true
	_cap.material_override = mat
	add_child(_cap)


func _build_accent(mark: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.16
	mesh.bottom_radius = 0.16
	mesh.height = 0.05
	mesh.radial_segments = 8
	mesh.cap_top = true
	mesh.cap_bottom = true

	_accent = MeshInstance3D.new()
	_accent.name = "Accent"
	_accent.mesh = mesh
	_accent.position = Vector3(0.34, 0.02, 0.20)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = mark
	mat.roughness = 0.6
	mat.metallic = 0.0
	mat.ao_light_affected = true
	_accent.material_override = mat
	add_child(_accent)


func _build_collider() -> void:
	_body = StaticBody3D.new()
	_body.name = "TileBody"
	_body.collision_layer = 1
	_body.collision_mask = 0
	_body.set_meta("hex_coord", coord)
	_body.set_meta("tile_node", self)

	var shape := CylinderShape3D.new()
	shape.radius = RADIUS
	shape.height = CAP_HEIGHT + COLUMN_HEIGHT
	var colshape := CollisionShape3D.new()
	colshape.name = "TileShape"
	colshape.shape = shape
	colshape.position = Vector3(0.0, -(CAP_HEIGHT + COLUMN_HEIGHT) * 0.5, 0.0)
	_body.add_child(colshape)
	add_child(_body)


func _build_biome_particles() -> void:
	# Only spawn particles on ~20% of tiles for performance
	# Use deterministic hash based on coord + map_seed
	var mixed: int = (coord.x * 73856093) ^ (coord.y * 19349663) ^ (map_seed * 83492791)
	var particle_chance: int = posmod(mixed, 5)  # 0-4, so ~20% get particles
	if particle_chance != 0:
		return
	
	var particles: GPUParticles3D = GPUParticles3D.new()
	particles.name = "BiomeParticles"
	particles.emitting = true
	particles.one_shot = false
	particles.local_coords = true
	
	# Position particles at surface level (y=0)
	particles.position = Vector3(0.0, 0.05, 0.0)
	
	# Use default POINT emission shape (0) - works reliably in Godot 4.7
	# Control emission via amount/lifetime ratio and process_material gravity
	
	match biome_id:
		"ink_marshes":
			# Ink drips/splashes: purple, rising from surface
			particles.amount = 15
			particles.lifetime = 3.0
			particles.explosiveness = 0.0
			particles.speed_scale = 0.3
			particles.process_material = _make_particle_process_material(
				Color(0.4, 0.2, 0.6, 0.5),  # purple
				Color(0.6, 0.3, 0.8, 0.1),  # lighter purple fade
				Vector3(0.0, 0.5, 0.0),     # upward drift
				0.08, 0.15                  # scale range
			)
		
		"rubber_jungle":
			# Pollen/spores: green-yellow, floating up
			particles.amount = 20
			particles.lifetime = 4.0
			particles.explosiveness = 0.0
			particles.speed_scale = 0.2
			particles.process_material = _make_particle_process_material(
				Color(0.5, 0.7, 0.2, 0.4),  # green-yellow
				Color(0.7, 0.9, 0.4, 0.05), # lighter fade
				Vector3(0.02, 0.3, 0.02),   # gentle upward with slight spread
				0.05, 0.12
			)
		
		"meeting_marsh":
			# Paper flakes/documents: beige-white, drifting
			particles.amount = 12
			particles.lifetime = 5.0
			particles.explosiveness = 0.0
			particles.speed_scale = 0.15
			particles.process_material = _make_particle_process_material(
				Color(0.9, 0.85, 0.7, 0.45),  # beige
				Color(0.95, 0.9, 0.8, 0.05),  # near-white fade
				Vector3(0.1, 0.2, 0.1),       # slow drift
				0.1, 0.2
			)
		
		"filing_wastes":
			# Paper scrap/dust: grey, low swirl
			particles.amount = 18
			particles.lifetime = 3.5
			particles.explosiveness = 0.0
			particles.speed_scale = 0.25
			particles.process_material = _make_particle_process_material(
				Color(0.5, 0.48, 0.45, 0.35),  # grey
				Color(0.6, 0.58, 0.55, 0.03),  # lighter grey fade
				Vector3(0.15, 0.1, 0.15),      # low horizontal swirl
				0.06, 0.14
			)
		
		"watercooler_oasis":
			# Water bubbles/steam: blue-white, gentle rise
			particles.amount = 10
			particles.lifetime = 2.5
			particles.explosiveness = 0.0
			particles.speed_scale = 0.4
			particles.process_material = _make_particle_process_material(
				Color(0.4, 0.7, 0.9, 0.5),   # blue-white
				Color(0.6, 0.85, 1.0, 0.02), # pale blue fade
				Vector3(0.0, 0.6, 0.0),      # straight up
				0.05, 0.1
			)
		
		_:
			particles.queue_free()
			return
	
	add_child(particles)


func _make_particle_process_material(start_color: Color, end_color: Color, gravity: Vector3, scale_min: float, scale_max: float) -> ParticleProcessMaterial:
	var mat := ParticleProcessMaterial.new()
	mat.color = start_color
	
	# Create GradientTexture2D for color_ramp (Godot 4 API)
	var gradient: Gradient = Gradient.new()
	gradient.set_offsets(PackedFloat32Array([0.0, 1.0]))
	gradient.set_colors(PackedColorArray([start_color, end_color]))
	var gradient_tex: GradientTexture2D = GradientTexture2D.new()
	gradient_tex.gradient = gradient
	gradient_tex.width = 256
	mat.color_ramp = gradient_tex
	
	mat.gravity = gravity
	mat.scale = Vector2(scale_min, scale_min)
	# Use basic properties only to avoid API mismatches
	return mat


func get_surface_y() -> float:
	return 0.0
