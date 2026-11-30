## Runtime gate for the r2 visual/accessibility contract. Proves, on a real
## map.tscn instance, that authored GLB surface materials survive setup(),
## that the fog wash is off, and that the accessibility helpers are backed by
## project settings rather than OS feature tags Godot never sets.
##   godot-4 --headless --path godot --script res://tools/check_visual_contract.gd
extends SceneTree

const MAP_SCENE := preload("res://scenes/map.tscn")
const CodexThemeScript = preload("res://theme/codex_theme.gd")
const Economy = preload("res://sim/economy.gd")
const HexTile = preload("res://render/hex_tile.gd")

const TILE_SAMPLE_LIMIT: int = 40

var _frames: int = 0
var _scene: Node = null
var _fail: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fail.append(msg)


func _initialize() -> void:
	# Accessibility helpers must follow project settings, not OS.has_feature().
	ProjectSettings.set_setting("application/config/reduced_motion", false)
	ProjectSettings.set_setting("application/config/high_contrast", false)
	_check(not CodexThemeScript.use_reduced_motion(), "reduced_motion true when setting is false")
	_check(not CodexThemeScript.use_high_contrast(), "high_contrast true when setting is false")
	ProjectSettings.set_setting("application/config/reduced_motion", true)
	ProjectSettings.set_setting("application/config/high_contrast", true)
	_check(CodexThemeScript.use_reduced_motion(), "reduced_motion false when setting is true")
	_check(CodexThemeScript.use_high_contrast(), "high_contrast false when setting is true")
	# Restore defaults for the scene under test.
	ProjectSettings.set_setting("application/config/reduced_motion", false)
	ProjectSettings.set_setting("application/config/high_contrast", false)

	_scene = (MAP_SCENE as PackedScene).instantiate()
	root.add_child(_scene)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 5:
		return false
	if _frames == 5 and _scene != null:
		# Reproducible frame: suppress unattended-cursor edge panning.
		_scene.set("_codex_visible", true)
	if _frames < 8:
		return false

	_verify_fog()
	_verify_heal_cap()
	_verify_importer_mesh_path()
	var sampled: int = _verify_tile_materials()
	_check(sampled >= TILE_SAMPLE_LIMIT,
		"only %d authored tile caps sampled (need %d)" % [sampled, TILE_SAMPLE_LIMIT])

	if _fail.is_empty():
		print("CHECK_VISUAL_CONTRACT: PASS (tiles=%d, fog=off, a11y=4, heal_bounded)" % sampled)
	else:
		printerr("CHECK_VISUAL_CONTRACT: FAIL (%d)" % _fail.size())
		for f in _fail:
			printerr("  ! " + f)
	quit()
	return true


func _verify_fog() -> void:
	var found: int = 0
	for node in root.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = (node as WorldEnvironment).environment
		if env == null:
			continue
		found += 1
		_check(not env.fog_enabled, "fog_enabled is true on %s" % node.name)
	_check(found > 0, "no WorldEnvironment found")


## Sample real tile caps. Authored GLB surfaces carry MAT_* resource names and
## non-white albedo; a white StandardMaterial3D override is the r2 regression.
## Regression probe for the r2 heal bug: an authored max_hp must bound per-tick
## regeneration. The r1 gate only checked that state changed, not that it stayed
## bounded, so HP grew without limit.
func _verify_heal_cap() -> void:
	var faction: Dictionary = {
		"id": "audit_faction",
		"buildings": [{
			"id": "audit_heal_bld",
			"cost": {},
			"produces": {},
			"effects": [],
			"upgrades": [{
				"id": "audit_heal_up_01", "level": 1, "name": "Audit Patch",
				"cost": {"paperwork": 1.0},
				"ability": {
					"kind": "heal", "name": "Audit Patch",
					"params": {"amount": 5.0, "radius": 4}
				},
			}],
		}],
	}
	var econ: Node = Economy.new()
	root.add_child(econ)
	econ.call("configure", faction)
	econ.call("grant", {"paperwork": 100.0})
	_check(bool(econ.call("place_building", "audit_heal_bld", Vector2i.ZERO)),
		"could not place heal probe building")
	# Authored-shape unit: real content never carries max_hp, so the sim must
	# seed the cap from the initial hp. A fabricated cap would hide the bug.
	econ.call("register_unit", {
		"id": "audit_unit", "role": "clerk",
		"hex": [0, 0],
		"stats": {"hp": 20.0, "upkeep": 0.0},
	})
	var internal_units: Array = econ.get("_units") as Array
	for record_v in internal_units:
		var record: Dictionary = record_v as Dictionary
		if str(record.get("id", "")) == "audit_unit":
			(record.get("stats", {}) as Dictionary)["hp"] = 10.0
	_check(bool(econ.call("upgrade_building", Vector2i.ZERO, "audit_heal_up_01")),
		"heal probe upgrade rejected")
	for _tick in range(20):
		econ.call("on_tick")
	var units: Array[Dictionary] = econ.call("get_tracked_units") as Array[Dictionary]
	var hp: float = 0.0
	for unit in units:
		if str(unit.get("id", "")) == "audit_unit":
			hp = float((unit.get("stats", {}) as Dictionary).get("hp", 0.0))
	_check(hp > 10.0, "heal probe did not regenerate HP at all")
	_check(hp <= 20.0, "heal exceeded authored max_hp: hp=%.1f" % hp)
	econ.queue_free()


## Exported/bundled GLBs can contain ImporterMeshInstance3D, whose mesh exposes
## get/set_surface_material (NOT ArrayMesh's surface_get_material). Exercise that
## exact API path with a synthetic authored surface so the white-override
## regression cannot return in a PCK where the dev gate never sees this class.
func _verify_importer_mesh_path() -> void:
	var authored: StandardMaterial3D = StandardMaterial3D.new()
	authored.resource_name = "MAT_audit_importer"
	authored.albedo_color = Color(0.2, 0.6, 0.3, 1.0)
	authored.roughness = 0.0 # sentinel: the PBR pass must tune this to 0.88
	var vertices := PackedVector3Array()
	vertices.append(Vector3(0.0, 0.0, 0.0))
	vertices.append(Vector3(1.0, 0.0, 0.0))
	vertices.append(Vector3(0.0, 0.0, 1.0))
	# ImporterMesh.add_surface needs the full Mesh.ARRAY_* slot list; vertex at
	# slot 0 and indices at slot 12 (Mesh.ARRAY_INDEX).
	var arrays: Array = []
	for _slot in range(13):
		arrays.append(PackedByteArray())
	arrays[0] = vertices
	arrays[12] = PackedInt32Array([0, 1, 2])
	var importer_mesh := ImporterMesh.new()
	importer_mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, authored, "MAT_audit_importer", 0)
	var importer := ImporterMeshInstance3D.new()
	importer.mesh = importer_mesh
	var host := Node3D.new()
	host.add_child(importer)
	var tile: Node3D = HexTile.new()
	tile.call("_apply_pbr_to_imported", host)
	var mat: Material = importer_mesh.get_surface_material(0)
	_check(mat is StandardMaterial3D, "ImporterMesh lost its StandardMaterial3D surface")
	if mat is StandardMaterial3D:
		var tuned: StandardMaterial3D = mat as StandardMaterial3D
		_check(tuned.albedo_color != Color.WHITE,
			"ImporterMesh surface turned white")
		_check(str(tuned.resource_name).begins_with("MAT_"),
			"ImporterMesh lost authored material name '%s'" % str(tuned.resource_name))
		_check(is_equal_approx(tuned.roughness, 0.88),
			"ImporterMesh surface roughness not tuned: %.3f" % tuned.roughness)
		_check(is_equal_approx(tuned.metallic, 0.0),
			"ImporterMesh surface metallic not tuned: %.3f" % tuned.metallic)
		_check(tuned.ao_light_affected,
			"ImporterMesh surface AO light affected disabled")
	# ImporterMeshInstance3D has no material_override property, so the only
	# valid place for the tuned material is the ImporterMesh surface itself.
	_check(importer_mesh.get_surface_count() == 1,
		"ImporterMesh surface count changed unexpectedly")
	host.free()


func _verify_tile_materials() -> int:
	var sampled: int = 0
	for node in root.find_children("*", "", true, false):
		if sampled >= TILE_SAMPLE_LIMIT:
			break
		var art_v: Variant = node.get("_biome_art")
		if not (art_v is Node3D):
			continue
		var art: Node3D = art_v as Node3D
		if sampled == 0:
			_check(node.get("_world_systems") != null,
				"tile is not wired to WorldSystems (seasonal tint dead)")
		for mesh_node in art.find_children("*", "MeshInstance3D", true, false):
			var mesh: MeshInstance3D = mesh_node as MeshInstance3D
			_check(mesh.material_override == null,
				"%s has a material_override (authored surfaces discarded)" % mesh.name)
			var surface_count: int = mesh.mesh.get_surface_count() if mesh.mesh != null else 0
			_check(surface_count > 0, "%s has no surfaces" % mesh.name)
			if surface_count <= 0:
				continue
			var mat: Material = mesh.mesh.surface_get_material(0)
			_check(mat is StandardMaterial3D, "%s surface 0 is not StandardMaterial3D" % mesh.name)
			if mat is StandardMaterial3D:
				var albedo: Color = (mat as StandardMaterial3D).albedo_color
				_check(albedo != Color.WHITE, "%s surface 0 albedo is white" % mesh.name)
				_check(str(mat.resource_name).begins_with("MAT_"),
					"%s lost authored material name '%s'" % [mesh.name, mat.resource_name])
			sampled += 1
			break
	return sampled
