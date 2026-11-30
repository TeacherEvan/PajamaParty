## building_visual.gd — state-driven construction / upgrade / machinery visuals.
##
## A Node3D state controller, not a scene. The renderer can add it as a child of
## any building model and drive it with two calls:
##
##   var visual: Node3D = preload("res://entities/building_visual.gd").new()
##   parent.add_child(visual)
##   visual.setup("paper_mill", "hegemony")
##   visual.set_state("constructing", 0.42)
##
## Every visual is rebuilt from the PP_ANIMATION_KIT GLBs on a state change:
## scaffolds, snap-on upgrade tiers, a base with separately moving GEAR_/PRESS_/
## CONVEYOR_ parts, and loading emblems. All animation is procedural in
## _process(delta) — no AnimationPlayer timelines, no wall-clock reads.
##
## Visual polish: spring-driven machinery, staggered rank ornament entrance.

extends Node3D

const GLBAssets = preload("res://render/glb_assets.gd")
const CodexThemeScript = preload("res://theme/codex_theme.gd")

const VALID_STATES: Array[String] = [
	"blueprint", "constructing", "active", "upgraded_02", "upgraded_03", "stalled",
]
const ANIM_SUBPATH: String = "blender/exports/gltf/animation_kit"
const ANIM_TOKEN: String = "animation"

const CONSTRUCT_FILES: Dictionary = {
	"paper_mill": "CONSTRUCT_paper_mill_01.glb",
	"committee": "CONSTRUCT_committee_01.glb",
	"ministry_seat": "CONSTRUCT_ministry_seat_01.glb",
}

const PRODUCTION_HINTS: Array[String] = [
	"paper_mill", "registry", "stamp_mill", "mine", "mill", "factory", "plant",
	"works", "production", "quarry", "depot", "foundry",
]

static var _fallback_templates: Dictionary = {} ## absolute path -> Node3D (or null)

var building_id: String = ""
var art_token: String = ""
var role: String = "paper_mill"
var state: String = "blueprint"
var progress: float = 0.0

var _visual_root: Node3D = null
var _status_label: Label3D = null

# Machinery animation state (spring-driven)
var _animated: bool = false
var _anim_time: float = 0.0
var _gears: Array[Node3D] = []
var _gear_phases: Array[float] = []  # Spring phase for each gear
var _press: Node3D = null
var _press_base_y: float = 0.0
var _press_spring_y: float = 0.0
var _press_spring_vel: float = 0.0
var _sheets: Array[Node3D] = []
var _sheet_span: float = 0.72
var _emblem: Node3D = null
var _emblem_base_rotation: float = 0.0
var _core_root: Node3D = null

# Rank ornament animation state
var _rank_ornaments: Array[Node3D] = []
var _rank_ornament_springs: Array[Dictionary] = []  # {node, scale, vel, target, delay}

## Live-map upgrade presentation (contract v3). Independent of the six-state
## showcase below: the live map drives it with set_upgrade_level(0..5), which
## stacks the faction base GLB + a faction-tinted rank ornament + a RANK badge.
const UPGRADE_TOKEN: String = "upgrade"
var upgrade_level: int = 0
var _rank_label: Label3D = null
var _base_top: float = 1.0


func _ready() -> void:
	_ensure_children()
	_rebuild()


func setup(p_building_id: String, p_art_token: String = "") -> void:
	building_id = str(p_building_id).strip_edges()
	art_token = str(p_art_token).strip_edges()
	role = _role_for(building_id, art_token)
	state = "blueprint"
	progress = 0.0
	_anim_time = 0.0
	_gear_phases.clear()
	_press_spring_y = 0.0
	_press_spring_vel = 0.0
	_ensure_children()
	_rebuild()


func set_state(p_state: String, p_progress: float = 0.0) -> void:
	var next_state: String = str(p_state).strip_edges().to_lower()
	if not VALID_STATES.has(next_state):
		next_state = "blueprint"

	# A progress-only tick does not need a full GLB rebuild.
	if is_inside_tree() and next_state == state and next_state == "constructing":
		progress = clampf(p_progress, 0.0, 1.0)
		_apply_core_progress()
		_update_label()
		return

	state = next_state
	progress = clampf(p_progress, 0.0, 1.0)
	_anim_time = 0.0
	_animated = false
	_gears.clear()
	_gear_phases.clear()
	_sheets.clear()
	_press = null
	_press_spring_y = 0.0
	_press_spring_vel = 0.0
	_emblem = null
	_core_root = null
	_ensure_children()
	_rebuild()


## Live-map rank setter (contract v3). 0 = plain faction base, 5 = maxed.
## Deliberately separate from set_state(): the six-state QA showcase keeps its
## blueprint/constructing/active/upgraded_02/upgraded_03/stalled behaviour, while
## the live map calls this to stack the faction BLD base, the rank ornament and
## the RANK n/5 badge in place. Missing GLBs degrade to procedural meshes.
func set_upgrade_level(level: int) -> void:
	upgrade_level = clampi(level, 0, 5)
	_ensure_children()
	_rebuild_upgrade()


## Height of the built base, used by the live map to place its NameTag.
func visual_top() -> float:
	return _base_top


func _process(delta: float) -> void:
	# Animate machinery with spring physics
	if _animated and delta > 0.0:
		_anim_time += delta
		_animate_machinery(delta)

	# Animate rank ornament entrance springs
	if _rank_ornament_springs.size() > 0 and delta > 0.0:
		_animate_rank_ornaments(delta)


# ---------------------------------------------------------------------------
# Machinery animation (spring-driven)
# ---------------------------------------------------------------------------

func _animate_machinery(delta: float) -> void:
	# GEAR_* parts counter-rotate with spring phase (smooth acceleration)
	for i in _gears.size():
		var gear: Node3D = _gears[i]
		if gear == null or not is_instance_valid(gear):
			continue
		var direction: float = 1.0 if i % 2 == 0 else -1.0
		var phase: float = _gear_phases[i]
		var target_phase: float = phase + direction * 1.7 * delta
		# Spring the phase for smooth engagement/disengagement feel
		var result := CodexThemeScript.spring_step(phase, target_phase, 0.0, 120.0, 18.0, delta)
		_gear_phases[i] = result.x
		gear.rotation.y = result.x

	# PRESS_* bobs on a spring (deterministic sine driven by accumulated delta)
	if _press != null and is_instance_valid(_press):
		var target_y := _press_base_y + sin(_anim_time * 3.6) * 0.07
		var result := CodexThemeScript.spring_step(_press_spring_y, target_y, _press_spring_vel, 80.0, 12.0, delta)
		_press_spring_y = result.x
		_press_spring_vel = result.y
		_press.position.y = _press_spring_y

	# CONVEYOR_* paper sheets slide along their local X with wraparound
	for sheet in _sheets:
		if sheet == null or not is_instance_valid(sheet):
			continue
		sheet.position.x += 0.38 * delta
		if sheet.position.x > _sheet_span * 0.5:
			sheet.position.x -= _sheet_span

	# The construction emblem spins above the growing core
	if _emblem != null and is_instance_valid(_emblem):
		_emblem.rotation.y = _emblem_base_rotation + _anim_time * 2.2


# Animate rank ornament entrance (staggered spring scale-in)
func _animate_rank_ornaments(delta: float) -> void:
	var all_done: bool = true
	for spring_data in _rank_ornament_springs:
		var node: Node3D = spring_data.node
		if node == null or not is_instance_valid(node):
			continue
		var delay: float = spring_data.delay
		if delay > 0.0:
			spring_data.delay = max(0.0, delay - delta)
			all_done = false
			continue
		var current_scale: float = spring_data.scale
		var target_scale: float = spring_data.target
		var vel: float = spring_data.vel
		if abs(current_scale - target_scale) > 0.01:
			var result := CodexThemeScript.spring_step(current_scale, target_scale, vel, 180.0, 22.0, delta)
			spring_data.scale = result.x
			spring_data.vel = result.y
			node.scale = Vector3.ONE * spring_data.scale
			all_done = false
		else:
			spring_data.scale = target_scale
			spring_data.vel = 0.0
			node.scale = Vector3.ONE * target_scale
	if all_done:
		_rank_ornament_springs.clear()


# ---------------------------------------------------------------------------
# State builders
# ---------------------------------------------------------------------------

func _rebuild() -> void:
	_clear_visuals()
	match state:
		"blueprint":
			_build_blueprint()
		"constructing":
			_build_constructing()
		"active":
			_build_active(0, false)
		"upgraded_02":
			_build_active(2, false)
		"upgraded_03":
			_build_active(3, false)
		"stalled":
			_build_active(0, true)
	_update_label()


# ---------------------------------------------------------------------------
# Live upgrade ranks (0..5) — additive, does not touch the six-state showcase
# ---------------------------------------------------------------------------

func _rebuild_upgrade() -> void:
	_clear_visuals()
	_animated = false
	_gears.clear()
	_gear_phases.clear()
	_sheets.clear()
	_press = null
	_press_spring_y = 0.0
	_press_spring_vel = 0.0
	_emblem = null
	_core_root = null
	_rank_ornament_springs.clear()

	# The state label belongs to the showcase; the live map uses the rank badge.
	if _status_label != null and is_instance_valid(_status_label):
		_status_label.visible = false

	var width: float = 0.90
	var base: Node3D = null
	# Prefer this faction's own authored BLD GLB; fall back to the existing
	# CONSTRUCT role GLB (and its procedural material) when the kit is missing.
	if not art_token.is_empty():
		base = GLBAssets.building_model(_rank_token(), building_id, width)
	if base != null:
		base.name = "BuiltStructure"
		_visual_root.add_child(base)
	else:
		base = _add_wrapped(CONSTRUCT_FILES.get(role, "CONSTRUCT_paper_mill_01.glb"),
			width, "BuiltStructure", _visual_root, Vector3.ZERO)
		_apply_material(base, _material(Color(0.77, 0.70, 0.54, 1.0), false, false))

	_base_top = maxf(0.55, GLBAssets.model_top(base) if base != null else 0.55)

	if upgrade_level > 0:
		_add_rank_ornaments_staggered(upgrade_level)
	_ensure_rank_label()
	_update_rank_label()


func _add_rank_ornaments_staggered(max_level: int) -> void:
	# Add all rank ornaments 1..max_level with staggered spring entrance
	for level in range(1, max_level + 1):
		var filename: String = "UPG_%s_rank_%02d.glb" % [_rank_token(), level]
		var ornament: Node3D = null
		var glb_api: Object = GLBAssets
		if glb_api != null and glb_api.has_method("scaled_model"):
			ornament = GLBAssets.scaled_model(filename, 0.46, UPGRADE_TOKEN)
		if ornament == null:
			ornament = _build_procedural_crown(level)
		ornament.name = "RankOrnament_%02d" % level
		ornament.position = Vector3(0.0, _base_top + 0.02 + 0.18 * float(level - 1), 0.0)
		_visual_root.add_child(ornament)
		var tint: Color = _rank_tint()
		_apply_material(ornament, _material(tint, false, true))

		# Start at scale 0, spring to 1 with stagger delay
		ornament.scale = Vector3.ZERO
		_rank_ornament_springs.append({
			"node": ornament,
			"scale": 0.0,
			"vel": 0.0,
			"target": 1.0,
			"delay": 0.06 * float(level - 1)  # 60ms stagger per rank
		})


func _build_procedural_crown(level: int) -> Node3D:
	var holder := Node3D.new()
	holder.name = "ProceduralRankCrown"
	var height: float = 0.12 + 0.035 * float(level)
	var stem_mesh := CylinderMesh.new()
	stem_mesh.top_radius = 0.09 + 0.008 * float(level)
	stem_mesh.bottom_radius = 0.13 + 0.010 * float(level)
	stem_mesh.height = height
	stem_mesh.radial_segments = 10
	var stem := MeshInstance3D.new()
	stem.name = "CrownStem"
	stem.mesh = stem_mesh
	stem.position.y = height * 0.5
	holder.add_child(stem)

	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.15 + 0.012 * float(level)
	ring_mesh.outer_radius = ring_mesh.inner_radius + 0.045
	ring_mesh.ring_segments = 16
	var ring := MeshInstance3D.new()
	ring.name = "CrownRing"
	ring.mesh = ring_mesh
	ring.rotation.x = deg_to_rad(90.0)
	ring.position.y = height + 0.03
	holder.add_child(ring)

	# One spire per earned rank makes the silhouette escalate 1..5.
	for i in level:
		var spike_mesh := CylinderMesh.new()
		spike_mesh.top_radius = 0.0
		spike_mesh.bottom_radius = 0.026
		spike_mesh.height = 0.07 + 0.018 * float(level)
		var spike := MeshInstance3D.new()
		spike.name = "CrownSpire_%02d" % (i + 1)
		spike.mesh = spike_mesh
		var angle: float = TAU * float(i) / float(maxi(1, level))
		spike.position = Vector3(
			cos(angle) * (ring_mesh.inner_radius + 0.01),
			height + 0.09,
			sin(angle) * (ring_mesh.inner_radius + 0.01)
		)
		holder.add_child(spike)
	return holder


func _rank_token() -> String:
	var token: String = art_token.strip_edges()
	if token.is_empty():
		return "hegemony"
	var glb_api: Object = GLBAssets
	if glb_api != null and glb_api.has_method("token_for_faction"):
		return str(GLBAssets.token_for_faction(token))
	return token


func _rank_tint() -> Color:
	# Faction identity: hegemony ochre, cargo_cult violet, synergy teal,
	# aesthetic gold, revisionist red.
	match _rank_token():
		"hegemony":
			return CodexThemeScript.get_token("hegemony_ochre")
		"cargo_cult":
			return CodexThemeScript.get_token("cargo_violet")
		"synergy":
			return CodexThemeScript.get_token("synergy_teal")
		"aesthetic":
			return CodexThemeScript.get_token("aesthetic_gold")
		"revisionist":
			return CodexThemeScript.get_token("revisionist_red")
		_:
			return Color(0.80, 0.72, 0.48, 1.0)


func _ensure_rank_label() -> void:
	if _rank_label != null and is_instance_valid(_rank_label):
		return
	_rank_label = Label3D.new()
	_rank_label.name = "RankLabel"
	_rank_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_rank_label.font_size = 22
	_rank_label.pixel_size = 0.004
	_rank_label.outline_size = 6
	var tint: Color = _rank_tint()
	# Lerp toward white for readability on dark backdrop (one-time, not per-frame)
	_rank_label.modulate = tint.lerp(Color.WHITE, 0.45)
	add_child(_rank_label)


func _update_rank_label() -> void:
	if _rank_label == null or not is_instance_valid(_rank_label):
		return
	if upgrade_level <= 0:
		_rank_label.visible = false
		return
	_rank_label.visible = true
	_rank_label.text = "RANK %d/5" % upgrade_level
	_rank_label.position = Vector3(0.0, _base_top + 0.42 + 0.05 * float(upgrade_level), 0.0)


func _clear_visuals() -> void:
	if _visual_root == null or not is_instance_valid(_visual_root):
		return
	for child in _visual_root.get_children():
		_visual_root.remove_child(child)
		child.free()


func _build_blueprint() -> void:
	var faded: Material = _material(Color(0.58, 0.66, 0.72, 0.11), true, false)
	var scaffold: Node3D = _add_wrapped(CONSTRUCT_FILES.get(role, "CONSTRUCT_paper_mill_01.glb"),
		0.95, "Scaffold", _visual_root, Vector3.ZERO)
	_apply_material(scaffold, faded)


func _build_constructing() -> void:
	var faded: Material = _material(Color(0.62, 0.70, 0.76, 0.24), true, false)
	var solid: Material = _material(Color(0.82, 0.76, 0.60, 0.88), true, false)
	var scaffold: Node3D = _add_wrapped(CONSTRUCT_FILES.get(role, "CONSTRUCT_paper_mill_01.glb"),
		0.95, "Scaffold", _visual_root, Vector3.ZERO)
	_apply_material(scaffold, faded)

	# The core is a second copy inside a container so scaling Y never lifts
	# its base off the ground.
	_core_root = Node3D.new()
	_core_root.name = "ConstructingCore"
	_visual_root.add_child(_core_root)
	var core: Node3D = _add_wrapped(CONSTRUCT_FILES.get(role, "CONSTRUCT_paper_mill_01.glb"),
		0.86, "Core", _core_root, Vector3.ZERO)
	_apply_material(core, solid)
	_apply_core_progress()

	_emblem = _add_wrapped("LOAD_stamp_01.glb", 0.20, "LOAD_stamp_01",
		_visual_root, Vector3(0.0, 1.52, 0.0))
	_emblem_base_rotation = 0.0
	_animated = true


func _apply_core_progress() -> void:
	if _core_root == null or not is_instance_valid(_core_root):
		return
	_core_root.scale.y = maxf(0.04, progress)


func _build_active(tier: int, stalled: bool) -> void:
	# A solid, fully "filed" version of the scaffold reads as the built mass.
	var built: Material = _material(Color(0.77, 0.70, 0.54, 1.0), false, false)
	var structure: Node3D = _add_wrapped(CONSTRUCT_FILES.get(role, "CONSTRUCT_paper_mill_01.glb"),
		0.95, "BuiltStructure", _visual_root, Vector3.ZERO)
	_apply_material(structure, built)

	if _wants_machinery():
		_build_machinery()

	if tier >= 2:
		var addon_02: Node3D = _add_wrapped("UPGRADE_%s_02.glb" % role, 0.95,
			"UpgradeTier02", _visual_root, Vector3.ZERO)
		if addon_02 != null:
			_apply_material(addon_02, _material(Color(0.80, 0.74, 0.53, 1.0), false, false))
	if tier >= 3:
		var addon_03: Node3D = _add_wrapped("UPGRADE_%s_03.glb" % role, 0.95,
			"UpgradeTier03", _visual_root, Vector3.ZERO)
		if addon_03 != null:
			_apply_material(addon_03, _material(Color(0.84, 0.78, 0.56, 1.0), false, false))
		_add_glow_ring()

	if stalled:
		# Mandatory Meeting lock: everything dull, machinery frozen, form tilted.
		var dull: Material = _material(Color(0.38, 0.37, 0.35, 1.0), false, false)
		_apply_material(_visual_root, dull)
		_emblem = _add_wrapped("LOAD_form_01.glb", 0.24, "LOAD_form_01",
			_visual_root, Vector3(0.46, 1.38, 0.0))
		if _emblem != null:
			_emblem.rotation.z = 0.38
		_animated = false
	else:
		_animated = true


func _build_machinery() -> void:
	var dark: Material = _material(Color(0.42, 0.45, 0.48, 1.0), false, false)
	var brass: Material = _material(Color(0.86, 0.68, 0.26, 1.0), false, false)
	var paper: Material = _material(Color(0.91, 0.85, 0.70, 1.0), false, false)

	var base: Node3D = _add_wrapped("MINE_base_01.glb", 0.62, "MINE_base_01",
		_visual_root, Vector3(0.0, 0.0, 0.0))
	_apply_material(base, dark)

	# Two counter-rotating gears: each container owns one GLB copy.
	var gear_a: Node3D = _add_wrapped("GEAR_mine_01.glb", 0.24, "GEAR_mine_01",
		_visual_root, Vector3(-0.16, 0.18, 0.30))
	_apply_material(gear_a, brass)
	if gear_a != null:
		_gears.append(gear_a)
		_gear_phases.append(0.0)
	var gear_b: Node3D = _add_wrapped("GEAR_mine_01.glb", 0.24, "GEAR_mine_02",
		_visual_root, Vector3(0.16, 0.18, 0.30))
	_apply_material(gear_b, brass)
	if gear_b != null:
		_gears.append(gear_b)
		_gear_phases.append(PI)  # Start 180° out of phase

	_press = _add_wrapped("PRESS_mine_01.glb", 0.20, "PRESS_mine_01",
		_visual_root, Vector3(0.0, 0.52, -0.12))
	_apply_material(_press, dark)
	if _press != null:
		_press_base_y = _press.position.y
		_press_spring_y = _press_base_y
		_press_spring_vel = 0.0

	var conveyor: Node3D = _add_wrapped("CONVEYOR_mine_01.glb", 0.42, "CONVEYOR_frame_01",
		_visual_root, Vector3(0.0, 0.06, -0.34))
	_apply_material(conveyor, dark)

	# The exported conveyor is one joined mesh, so moving sheets are separate,
	# procedurally built, deterministically animated children.
	var sheets: Node3D = Node3D.new()
	sheets.name = "CONVEYOR_sheets"
	sheets.position = Vector3(0.0, 0.20, -0.34)
	_visual_root.add_child(sheets)
	_sheet_span = 0.72
	for i in 3:
		var sheet: MeshInstance3D = MeshInstance3D.new()
		sheet.name = "CONVEYOR_sheet_%02d" % (i + 1)
		var box: BoxMesh = BoxMesh.new()
		box.size = Vector3(0.10, 0.012, 0.15)
		sheet.mesh = box
		sheet.material_override = paper
		sheet.position.x = -0.24 + 0.24 * float(i)
		sheets.add_child(sheet)
		_sheets.append(sheet)


func _add_glow_ring() -> void:
	var ring: MeshInstance3D = MeshInstance3D.new()
	ring.name = "GLOW_ring_tier03"
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.23
	torus.outer_radius = 0.27
	ring.mesh = torus
	ring.position.y = 2.12
	ring.material_override = _material(Color(0.43, 0.95, 0.80, 1.0), true, true)
	_visual_root.add_child(ring)


func _update_label() -> void:
	if _status_label == null or not is_instance_valid(_status_label):
		return
	_status_label.visible = true
	match state:
		"blueprint":
			_status_label.text = "PENDING REVIEW"
		"constructing":
			_status_label.text = "CONSTRUCTING %d%%" % roundi(progress * 100.0)
		"active":
			_status_label.text = "OPERATIONAL"
		"upgraded_02":
			_status_label.text = "UPGRADED · TIER 02"
		"upgraded_03":
			_status_label.text = "UPGRADED · TIER 03"
		"stalled":
			_status_label.text = "STALLED · MANDATORY MEETING"
		_:
			_status_label.text = "PENDING REVIEW"
	_status_label.position.y = 2.55 if state == "upgraded_03" else 1.85


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _ensure_children() -> void:
	if _visual_root == null or not is_instance_valid(_visual_root):
		_visual_root = Node3D.new()
		_visual_root.name = "VisualRoot"
		add_child(_visual_root)
	if _status_label == null or not is_instance_valid(_status_label):
		_status_label = Label3D.new()
		_status_label.name = "StatusLabel"
		_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_status_label.font_size = 40
		_status_label.pixel_size = 0.004
		_status_label.outline_size = 8
		_status_label.modulate = Color(0.96, 0.94, 0.84, 1.0)
		_status_label.position = Vector3(0.0, 1.85, 0.0)
		add_child(_status_label)


func _role_for(id_text: String, token_text: String) -> String:
	var hay: String = (id_text + " " + token_text).to_lower()
	if hay.contains("committee") or hay.contains("council") or hay.contains("meeting"):
		return "committee"
	if hay.contains("ministry") or hay.contains("seat") or hay.contains("throne"):
		return "ministry_seat"
	return "paper_mill"


func _wants_machinery() -> bool:
	var hay: String = (building_id + " " + art_token).to_lower()
	for hint in PRODUCTION_HINTS:
		if hay.contains(hint):
			return true
	return false


func _material(color: Color, unshaded: bool, emissive: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.82
	if color.a < 0.999:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if emissive:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.5
	return mat


func _apply_material(node: Node, mat: Material) -> void:
	if node == null or not is_instance_valid(node) or mat == null:
		return
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).material_override = mat
	for child in node.get_children():
		_apply_material(child, mat)


func _add_wrapped(filename: Variant, width: float, node_name: String,
		parent: Node3D, offset: Vector3) -> Node3D:
	var holder := Node3D.new()
	holder.name = node_name
	holder.position = offset
	parent.add_child(holder)
	var model: Node3D = _load_anim_model(str(filename), width)
	if model != null:
		model.name = "mesh"
		holder.add_child(model)
	return holder


func _load_anim_model(filename: String, width: float) -> Node3D:
	var model: Node3D = null
	var api: Object = GLBAssets
	if api != null and api.has_method("scaled_model"):
		model = GLBAssets.scaled_model(filename, width, ANIM_TOKEN)
	if model != null:
		return model
	# Fallback for projects where the animation token is not yet registered in
	# GLBAssets: import directly from the kit directory with the same contract.
	return _load_fallback_scaled(filename, width)


func _load_fallback_scaled(filename: String, width: float) -> Node3D:
	var project_dir: String = ProjectSettings.globalize_path("res://").rstrip("/\\")
	var path: String = project_dir.get_base_dir().path_join(ANIM_SUBPATH).path_join(filename)
	if not FileAccess.file_exists(path):
		return null
	if not _fallback_templates.has(path):
		_fallback_templates[path] = _import_template(path)
	var template: Variant = _fallback_templates.get(path, null)
	if template == null:
		return null
	var copy: Node = (template as Node).duplicate()
	if not (copy is Node3D):
		return null
	var model: Node3D = copy as Node3D
	var box: AABB = _local_aabb(model)
	var extent: float = maxf(box.size.x, box.size.z)
	if extent > 0.001:
		var factor: float = width / extent
		model.scale = Vector3.ONE * factor
		model.position.y = -box.position.y * factor
	return model


func _import_template(path: String) -> Node3D:
	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	if gltf.append_from_file(path, state) != OK:
		return null
	var scene: Node = gltf.generate_scene(state)
	if scene is Node3D:
		return scene as Node3D
	return null


func _local_aabb(root: Node3D) -> AABB:
	var total := AABB()
	var found: bool = false
	var stack: Array[Dictionary] = [{"node": root, "xform": Transform3D.IDENTITY}]
	while not stack.is_empty():
		var item: Dictionary = stack.pop_back()
		var current: Node = item["node"] as Node
		var parent_xform: Transform3D = item["xform"] as Transform3D
		var local_xform: Transform3D = parent_xform
		if current is Node3D:
			local_xform = parent_xform * (current as Node3D).transform
		var mesh_aabb := AABB()
		var has_mesh: bool = false
		if current is MeshInstance3D:
			var mesh: Mesh = (current as MeshInstance3D).mesh
			if mesh != null:
				mesh_aabb = mesh.get_aabb()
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


func _corners(box: AABB) -> Array[Vector3]:
	var p: Vector3 = box.position
	var s: Vector3 = box.size
	return [
		p, p + Vector3(s.x, 0.0, 0.0), p + Vector3(0.0, s.y, 0.0),
		p + Vector3(s.x, s.y, 0.0), p + Vector3(0.0, 0.0, s.z),
		p + Vector3(s.x, 0.0, s.z), p + Vector3(0.0, s.y, s.z),
		p + Vector3(s.x, s.y, s.z),
	]