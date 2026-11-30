extends RefCounted
## Runtime glTF provider for Blender kit assets.
##
## The faction kits in <workspace>/blender/exports/gltf/<kit> live OUTSIDE res://
## and have no .import files, so load()/preload() cannot see them. Import each file
## once with GLTFDocument, keep the generated scene as a template, and hand out
## cheap duplicate() copies. Every failure degrades to null so callers can fall
## back to their procedural meshes instead of crashing the map.

const KIT_SUBPATH: String = "blender/exports/gltf/kit"

## Faction id -> Blender short token (see blender/pipeline/naming_conventions.md).
## Callers may pass either form; token_for_faction() normalises it.
const FACTION_TOKENS: Dictionary = {
	"paperwork_hegemony": "hegemony",
	"cargo_cult_confederacy": "cargo_cult",
	"synergy_syndicate": "synergy",
	"aesthetic_imperium": "aesthetic",
	"revisionist_collective": "revisionist",
}

## Each faction's exports live in their own directory so the kits can coexist.
## The two world-system kits are addressed by plain token; token_for_faction()
## passes unknown tokens through unchanged, so "wildlife" and "animation" work
## without touching the Hegemony / Cargo Cult mappings above.
const KIT_SUBPATHS: Dictionary = {
	"hegemony": KIT_SUBPATH,
	"cargo_cult": "blender/exports/gltf/cc_kit",
	"synergy": "blender/exports/gltf/synergy_kit",
	"aesthetic": "blender/exports/gltf/aesthetic_kit",
	"revisionist": "blender/exports/gltf/revisionist_kit",
	"wildlife": "blender/exports/gltf/wildlife_kit",
	"animation": "blender/exports/gltf/animation_kit",
	"underground": "blender/exports/gltf/underground_kit",
	## Faction rank ornaments for building upgrades (UPG_<faction>_rank_NN.glb).
	"upgrade": "blender/exports/gltf/upgrade_kit",
	## Contract v4: one distinct UPG_ROLE_<role>_01.glb per unit-role track.
	"unit_role": "blender/exports/gltf/unit_role_kit",
}

## Exported builds carry a copy under res://art/gltf/ (rebuilt by
## godot/tools/sync_bundle.sh, included by export_presets.cfg). Dev runs keep
## reading the live Blender exports; only a missing workspace dir falls back.
const BUNDLED_KIT_ROOT: String = "res://art/gltf/"
const BUNDLED_KIT_DIRS: Dictionary = {
	"hegemony": "kit",
	"cargo_cult": "cc_kit",
	"synergy": "synergy_kit",
	"aesthetic": "aesthetic_kit",
	"revisionist": "revisionist_kit",
	"wildlife": "wildlife_kit",
	"animation": "animation_kit",
	"underground": "underground_kit",
	"upgrade": "upgrade_kit",
	"unit_role": "unit_role_kit",
}

static var _kit_roots: Dictionary = {} ## token -> absolute kit dir
## (resolved path + "|" + token) -> generated Node3D template, or null for a
## known-missing file. Importing a GLB is the only disk read; every caller gets
## a cheap duplicate() of the cached template. With the radius-16 continent the
## tile caps alone ask for ~800 models, so this cache is load-bearing.
static var _model_cache: Dictionary = {}
static var _cache_hits: int = 0
static var _cache_misses: int = 0
static var _warned: Dictionary = {} ## reason|path -> true


## Path to a faction's kit directory. Dev runs use the live Blender export;
## exported builds fall back to the bundled res://gltf/<kit>/ copy. An
## empty token means the original Hegemony kit, preserving older callers.
static func kit_root(token: String = "") -> String:
	var key: String = token_for_faction(token) if not token.is_empty() else "hegemony"
	if not _kit_roots.has(key):
		# Dev runs: kits live at <workspace>/blender/exports/gltf/<kit>/ (outside
		# res://) and are preferred so fresh Blender exports are seen immediately.
		# Exported builds: only res://art/gltf/<kit>/ exists (sync_bundle.sh).
		var bundled: String = BUNDLED_KIT_ROOT + str(BUNDLED_KIT_DIRS.get(key, "kit"))
		var project_dir: String = ProjectSettings.globalize_path("res://").rstrip("/\\")
		var subpath: String = str(KIT_SUBPATHS.get(key, KIT_SUBPATH))
		var authored: String = project_dir.get_base_dir().path_join(subpath)
		if OS.has_feature("editor") and DirAccess.dir_exists_absolute(authored):
			_kit_roots[key] = authored
		elif DirAccess.open(bundled) != null:
			_kit_roots[key] = bundled
		else:
			_kit_roots[key] = authored
	return str(_kit_roots[key])


static func file_path(filename: String, token: String = "") -> String:
	return kit_root(token).path_join(filename)


## Accept a canonical faction id or an already-short Blender token.
static func token_for_faction(faction_id_or_token: String) -> String:
	return str(FACTION_TOKENS.get(faction_id_or_token, faction_id_or_token))


## Kit filenames. Both factions follow the same strict naming table, so a
## caller only needs the token and the authored id.
static func unit_filename(faction: String, unit_id: String) -> String:
	return "UNIT_%s_%s_01.glb" % [token_for_faction(faction), unit_id]


static func building_filename(faction: String, building_id: String) -> String:
	return "BLD_%s_%s_01.glb" % [token_for_faction(faction), building_id]


## Convenience wrappers. scaled_model() still accepts a raw filename, so the
## original Hegemony callers keep working unchanged; these add token-based
## requests for the Cargo Cult kit. Both return null when the GLB is absent,
## letting callers fall back to their procedural meshes.
## Units are scaled by height (1.0 BU) to avoid "tall thin pole" appearance
## when scaling by width alone.
static func unit_model(faction: String, unit_id: String, target_width: float) -> Node3D:
	return scaled_model(unit_filename(faction, unit_id), target_width, token_for_faction(faction), 1.0)


static func building_model(faction: String, building_id: String, target_width: float) -> Node3D:
	return scaled_model(building_filename(faction, building_id), target_width, token_for_faction(faction))


## A fresh Node3D copy of the named kit GLB, or null when unavailable.
## The returned node is unscaled and sits at its authored origin.
## The key includes the token as well as the resolved path: the same filename
## can exist in more than one kit directory.
static func load_model(filename: String, token: String = "") -> Node3D:
	var path: String = file_path(filename, token)
	var cache_key: String = path + "|" + token
	if _model_cache.has(cache_key):
		_cache_hits += 1
		var cached: Variant = _model_cache.get(cache_key, null)
		if cached == null:
			return null
		return _copy_template(cached)

	_cache_misses += 1
	var template: Node3D = null
	if FileAccess.file_exists(path):
		template = _import(path)
	else:
		# Standard export stores only the .import + generated .scn, not the raw
		# GLB. Resolve through ResourceLoader so the imported scene is used.
		template = _import_bundled(path)
		if template == null:
			_warn_once("missing kit GLB", path)
	# Caching null too: a repeatedly missing asset must not stat the disk again
	# for every one of the 817 tiles / every faction swap.
	_model_cache[cache_key] = template
	if template == null:
		return null
	return _copy_template(template)


## Node.duplicate(true) in Godot 4 means "duplicate signals" (signal_flags = 1),
## not a deep resource copy, so this is cheap even for ImporterMeshInstance3D.
static func _copy_template(template: Variant) -> Node3D:
	if not (template is Node):
		return null
	var copy: Node = (template as Node).duplicate(true)
	if copy is Node3D:
		return copy as Node3D
	copy.free()
	return null


## Read-only counters for the temporary cache harness (and for QA output).
static func cache_stats() -> Dictionary:
	return {
		"hits": _cache_hits,
		"misses": _cache_misses,
		"templates": _model_cache.size(),
	}


static func reset_cache_stats() -> void:
	_cache_hits = 0
	_cache_misses = 0


## Like load_model(), but uniformly scaled so its widest horizontal extent is
## `target_width` BU and its base rests on y = 0. If `target_height` > 0,
## scale by the model's height (Y extent) instead of width.
static func scaled_model(filename: String, target_width: float, token: String = "", target_height: float = 0.0) -> Node3D:
	var model: Node3D = load_model(filename, token)
	if model == null:
		return null
	var box: AABB = local_aabb(model)
	if target_height > 0.0:
		var height: float = box.size.y
		if height <= 0.001:
			return model
		var factor: float = target_height / height
		model.scale = Vector3.ONE * factor
		model.position.y = -box.position.y * factor
		return model
	var width: float = maxf(box.size.x, box.size.z)
	if width <= 0.001:
		return model
	var factor: float = target_width / width
	model.scale = Vector3.ONE * factor
	model.position.y = -box.position.y * factor
	return model


## Top of a scaled_model() node, in parent-local coordinates. local_aabb()
## already folds in the root node's own transform, so no extra scaling here.
static func model_top(model: Node3D) -> float:
	var box: AABB = local_aabb(model)
	return box.position.y + box.size.y


## AABB of every mesh below `root`, expressed in the root's parent space (the
## root's own transform is folded in exactly once).
##
## GLTFDocument.generate_scene() produces ImporterMeshInstance3D nodes, NOT
## MeshInstance3D nodes. ImporterMesh has no get_aabb(), so use its baked Mesh.
static func local_aabb(root: Node3D) -> AABB:
	var total: AABB = AABB()
	var found: bool = false
	var stack: Array[Dictionary] = [{"node": root, "xform": Transform3D.IDENTITY}]
	while not stack.is_empty():
		var item: Dictionary = stack.pop_back()
		var current: Node = item["node"] as Node
		var parent_xform: Transform3D = item["xform"] as Transform3D
		var local_xform: Transform3D = parent_xform
		if current is Node3D:
			local_xform = parent_xform * (current as Node3D).transform

		var mesh_aabb: AABB = AABB()
		var has_mesh: bool = false
		if current is MeshInstance3D:
			var mesh_instance: MeshInstance3D = current as MeshInstance3D
			if mesh_instance.mesh != null:
				mesh_aabb = mesh_instance.mesh.get_aabb()
				has_mesh = true
		elif current is ImporterMeshInstance3D:
			var importer: ImporterMeshInstance3D = current as ImporterMeshInstance3D
			if importer.mesh != null:
				var baked: Mesh = (importer.mesh as ImporterMesh).get_mesh()
				if baked != null:
					mesh_aabb = baked.get_aabb()
					has_mesh = true

		if has_mesh:
			for corner in _corners(mesh_aabb):
				var point: Vector3 = local_xform * corner
				if not found:
					total = AABB(point, Vector3.ZERO)
					found = true
				else:
					total = total.expand(point)
		for child in current.get_children():
			stack.append({"node": child, "xform": local_xform})
	return total


static func _corners(box: AABB) -> Array[Vector3]:
	var p: Vector3 = box.position
	var s: Vector3 = box.size
	var out: Array[Vector3] = [
		p,
		p + Vector3(s.x, 0.0, 0.0),
		p + Vector3(0.0, s.y, 0.0),
		p + Vector3(s.x, s.y, 0.0),
		p + Vector3(0.0, 0.0, s.z),
		p + Vector3(s.x, 0.0, s.z),
		p + Vector3(0.0, s.y, s.z),
		p + Vector3(s.x, s.y, s.z),
	]
	return out


static func _import(path: String) -> Node3D:
	# Read bytes ourselves so the same code path works for a workspace file and
	# for a GLB bundled inside the exported PCK (no real filesystem path there).
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		_warn_once("open failed (%d)" % FileAccess.get_open_error(), path)
		return null
	var bytes: PackedByteArray = file.get_buffer(file.get_length())
	file.close()
	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	var err: int = gltf.append_from_buffer(bytes, path.get_base_dir(), state)
	if err != OK:
		_warn_once("import failed (%d)" % err, path)
		return null
	var scene: Node3D = gltf.generate_scene(state)
	if scene == null:
		_warn_once("generate_scene returned null", path)
		return null
	return scene


## Exported builds keep only `*.glb.import` plus the generated `.scn` inside the
## PCK; the source GLB bytes are excluded as an importable resource. Loading the
## source path still resolves through the `.import` metadata and hands back the
## generated scene, whose meshes are ImporterMeshInstance3D nodes.
static func _import_bundled(path: String) -> Node3D:
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var scene: Node = packed.instantiate()
	if scene is Node3D:
		return scene as Node3D
	if scene != null:
		scene.free()
	return null


static func _warn_once(reason: String, path: String) -> void:
	var key: String = reason + "|" + path
	if _warned.has(key):
		return
	_warned[key] = true
	push_warning("GLBAssets: %s: %s" % [reason, path])
