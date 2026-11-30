extends Node3D
## unit_upgrade_visual.gd — contract v4 rank presentation for unit-role tracks.
##
## A state-driven companion attached to a unit actor. `set_rank(role, level)`
## stacks the exported UPG_ROLE_<role>_01.glb ornament once per earned rank and
## shows a small billboard rank badge. The exported art is optional: each rank
## degrades to a deterministic procedural token so headless gates and dev runs
## with a fresh, unexported kit still render a legible rank.
##
## The ornament is deliberately a *role* silhouette (clipboard, badge, drill,
## basket, minutes stack, shoulder plate, contract, crate, propeller, rudder),
## so a reclassified unit reads differently without changing its base model.

const GLBAssets = preload("res://render/glb_assets.gd")

const UPGRADE_TOKEN: String = "unit_role"
const MAX_RANK: int = 5
const ORNAMENT_WIDTH: float = 0.24

var role_id: String = ""
var rank: int = 0

var _ornaments: Array[Node3D] = []
var _badge: Label3D = null


## Rebuild all rank ornaments. `top_y` is the measured top of the unit's art,
## so nametags and ornaments stack above any future model proportion change.
func set_rank(role: String, level: int, top_y: float = 0.6) -> void:
	role_id = role
	rank = clampi(level, 0, MAX_RANK)
	_clear()
	if rank <= 0:
		return

	for i in range(1, rank + 1):
		var filename: String = "UPG_ROLE_%s_01.glb" % role_id
		var ornament: Node3D = GLBAssets.scaled_model(filename, ORNAMENT_WIDTH, UPGRADE_TOKEN)
		if ornament == null:
			ornament = _procedural_token(i)

		var angle: float = 1.1 * float(i - 1)
		var radius: float = 0.10 + 0.055 * float(i - 1)
		ornament.name = "RoleOrnament_%02d" % i
		ornament.position = Vector3(
			cos(angle) * radius,
			top_y + 0.04 + 0.035 * float(i - 1),
			sin(angle) * radius
		)
		add_child(ornament)
		_ornaments.append(ornament)

	_ensure_badge(top_y)


func _clear() -> void:
	for ornament in _ornaments:
		if ornament != null and is_instance_valid(ornament):
			ornament.queue_free()
	_ornaments.clear()
	if _badge != null and is_instance_valid(_badge):
		_badge.queue_free()
	_badge = null


func _ensure_badge(top_y: float) -> void:
	_badge = Label3D.new()
	_badge.name = "UnitRankBadge"
	_badge.text = "R%d" % rank
	_badge.font_size = 24
	_badge.pixel_size = 0.0035
	_badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_badge.position = Vector3(0.0, top_y + 0.06 + 0.035 * float(rank), 0.0)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.96, 0.84, 0.36)
	_badge.material_override = mat
	add_child(_badge)


## Deterministic stand-in matching the building visual's fallback strategy.
## Colour and height vary by rank so even the placeholder reads as a ladder.
func _procedural_token(level: int) -> Node3D:
	var root := Node3D.new()
	var height: float = 0.10 + 0.025 * float(level)
	var prism := BoxMesh.new()
	prism.size = Vector3(0.13 + 0.012 * float(level), height, 0.05)
	prism.material = _token_material(level)
	var face := MeshInstance3D.new()
	face.name = "TokenFace"
	face.mesh = prism
	face.position = Vector3(0.0, height * 0.5, 0.0)
	root.add_child(face)

	var ring := TorusMesh.new()
	ring.inner_radius = 0.045
	ring.outer_radius = 0.065
	ring.rings = 6
	ring.ring_segments = 12
	var seal := MeshInstance3D.new()
	seal.name = "TokenSeal"
	seal.mesh = ring
	seal.position = Vector3(0.0, height + 0.02, 0.0)
	seal.rotation.x = PI * 0.5
	seal.material_override = _token_material(level)
	root.add_child(seal)
	return root


func _token_material(level: int) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	# Manila -> stamp red -> navy as the ladder climbs.
	mat.albedo_color = [
		Color(0.86, 0.76, 0.54),
		Color(0.80, 0.34, 0.29),
		Color(0.18, 0.24, 0.38),
		Color(0.86, 0.60, 0.30),
		Color(0.72, 0.20, 0.22),
	][clampi(level - 1, 0, 4)]
	mat.roughness = 0.6
	return mat
