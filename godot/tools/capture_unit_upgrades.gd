## Headed visual-QA proof for contract v4 unit-role upgrades.
##   DISPLAY=:0 godot-4 --path godot --script res://tools/capture_unit_upgrades.gd
##
## One real rendered frame: a plain R0 baseline beside ten R5 units, one per
## role track. The R5 units stack the exported UPG_ROLE_<role>_01.glb ornaments
## through UnitUpgradeVisual, so each track has a distinct 3D silhouette. The
## caption reports a live sim run (real UnitUpgradeSystem + Economy) proving
## the ranks are spend-backed, not merely drawn.
## A SceneTree QA script returns false from _process() until done; returning
## true early would end the main loop after one blank frame.
extends SceneTree

const VisualScript = preload("res://entities/unit_upgrade_visual.gd")
const UnitUpgradeScript = preload("res://sim/unit_upgrade_system.gd")
const Economy = preload("res://sim/economy.gd")

const FACTION_ID: String = "paperwork_hegemony"
const ROLE_ORDER: Array[String] = [
	"workers", "civilians", "miners", "foragers", "priests",
	"soldiers", "mercenaries", "vehicles", "aircraft", "boats",
]
const ROLE_NAMES: Dictionary = {
	"workers": "CLERKS",
	"civilians": "ATTENDEES",
	"miners": "FILING CREWS",
	"foragers": "SCAVENGERS",
	"priests": "AUDITORS",
	"soldiers": "INFANTRY",
	"mercenaries": "ENFORCERS",
	"vehicles": "TRANSPORTS",
	"aircraft": "PAMPHLETS",
	"boats": "BARGS",
}
const GRANT: Dictionary = {
	"paperwork": 100000.0, "stamps": 100000.0, "approvals": 100000.0,
	"patience": 100000.0, "xp": 100000.0, "career_points": 100000.0,
	"reality_integrity": 100000.0,
}
const SETTLE_FRAMES: int = 24

var _frames: int = 0
var _settle_at: int = -1
var _stage: Node3D = null
var _sim_nodes: Array[Node] = []
var _proof: String = "pending"
var _saved: bool = false
var _done: bool = false
var _signals: int = 0


func _process(_delta: float) -> bool:
	if _done:
		return true
	_frames += 1
	if _frames < 2:
		return false
	if _stage == null:
		# Drive the real sim before drawing so the caption reports an actual
		# spend/signal count, not a hard-coded string.
		_proof = _run_live_proof()
		_stage = _build_stage()
		root.add_child(_stage)
		_settle_at = _frames + SETTLE_FRAMES
		return false
	if _frames < _settle_at:
		return false
	if not _saved:
		_saved = _save_frame()
	for node in _sim_nodes:
		if node != null and is_instance_valid(node):
			node.queue_free()
	_stage.free()
	_stage = null
	print("UNIT_UPGRADES: %s frame=%s" % [_proof, "saved" if _saved else "FAILED"])
	_done = true
	quit()
	return true


func _save_frame() -> bool:
	var texture: ViewportTexture = root.get_texture()
	if texture == null:
		printerr("UNIT_UPGRADES: no viewport texture")
		return false
	var image: Image = texture.get_image()
	if image == null:
		printerr("UNIT_UPGRADES: no image")
		return false
	var err: int = image.save_png("user://unit_upgrades.png")
	if err != OK:
		printerr("UNIT_UPGRADES: save_png failed (%d)" % err)
		return false
	print("saved user://unit_upgrades.png (%dx%d)" % [image.get_width(), image.get_height()])
	return true


## ---------------------------------------------------------------------------
## Rendered proof stage: one baseline plus ten distinct rank-5 silhouettes.
## ---------------------------------------------------------------------------

func _build_stage() -> Node3D:
	var stage := Node3D.new()
	stage.name = "UnitUpgradeProof"
	_setup_3d(stage)

	var title := Label3D.new()
	title.text = "UNIT ROLE RECLASSIFICATION — CONTRACT V4"
	title.font_size = 48
	title.pixel_size = 0.0082
	title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	title.outline_size = 8
	title.modulate = Color(0.97, 0.94, 0.82)
	title.position = Vector3(0.0, 3.55, 0.0)
	stage.add_child(title)

	var caption := Label3D.new()
	caption.text = "LIVE SIM: %s" % _proof
	caption.font_size = 34
	caption.pixel_size = 0.0058
	caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	caption.outline_size = 6
	caption.modulate = Color(0.70, 0.92, 0.76)
	caption.position = Vector3(0.0, 3.05, 0.0)
	stage.add_child(caption)

	var hint := Label3D.new()
	hint.text = "R0 BASE  ->  R5: ROLE ORNAMENT STACK (ONE DISTINCT TRACK PER UNIT)"
	hint.font_size = 28
	hint.pixel_size = 0.0048
	hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	hint.modulate = Color(0.78, 0.80, 0.86)
	hint.position = Vector3(0.0, 2.68, 0.0)
	stage.add_child(hint)

	var baseline_x: float = -8.4
	var role_x0: float = -6.75
	var step: float = 1.5

	baseline(stage, baseline_x)

	for i in ROLE_ORDER.size():
		var role: String = ROLE_ORDER[i]
		var x: float = role_x0 + step * float(i)
		_build_cell(stage, role, x)

	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 3.5, 11.6)
	camera.look_at(Vector3(0.0, 1.25, 0.0), Vector3.UP)
	camera.fov = 52.0
	stage.add_child(camera)
	return stage


func baseline(stage: Node3D, x: float) -> void:
	_plinth(stage, x, Color(0.20, 0.22, 0.27))
	var unit: Node3D = _base_unit(stage, Vector3(x, 0.0, 0.0))
	unit.scale = Vector3.ONE * 1.35
	var label := Label3D.new()
	label.text = "R0 BASE"
	label.font_size = 32
	label.pixel_size = 0.0055
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size = 6
	label.modulate = Color(0.82, 0.84, 0.90)
	label.position = Vector3(x, 2.15, 0.0)
	stage.add_child(label)


func _build_cell(stage: Node3D, role: String, x: float) -> void:
	_plinth(stage, x, Color(0.17, 0.19, 0.25))

	var visual: Node3D = VisualScript.new()
	visual.name = "R5_%s" % role
	_base_unit(visual, Vector3.ZERO)
	visual.global_position = Vector3(x, 0.0, 0.0)
	visual.scale = Vector3.ONE * 1.35
	stage.add_child(visual)
	visual.call("set_rank", role, 5, 0.68)

	var label := Label3D.new()
	label.text = str(ROLE_NAMES.get(role, role.to_upper()))
	label.font_size = 32
	label.pixel_size = 0.0055
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size = 6
	label.modulate = Color(0.92, 0.86, 0.62)
	label.position = Vector3(x, 2.15, 0.0)
	stage.add_child(label)


func _plinth(stage: Node3D, x: float, color: Color) -> void:
	var plinth := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.58
	cylinder.bottom_radius = 0.64
	cylinder.height = 0.10
	plinth.mesh = cylinder
	plinth.position = Vector3(x, -0.06, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	plinth.material_override = mat
	stage.add_child(plinth)


## Plain, deterministic stand-in so the comparison reads even without a kit.
func _base_unit(parent: Node3D, at: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = at
	var body := CylinderMesh.new()
	body.top_radius = 0.20
	body.bottom_radius = 0.28
	body.height = 0.58
	body.radial_segments = 10
	var mesh := MeshInstance3D.new()
	mesh.mesh = body
	mesh.position = Vector3(0.0, 0.29, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.34, 0.40, 0.55)
	mat.roughness = 0.6
	mesh.material_override = mat
	root.add_child(mesh)
	parent.add_child(root)
	return root


func _setup_3d(stage: Node3D) -> void:
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.11, 0.13, 0.17)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.58, 0.60, 0.66)
	env.environment = environment
	stage.add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -28.0, 0.0)
	sun.light_energy = 1.7
	stage.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-18.0, 150.0, 0.0)
	fill.light_energy = 0.7
	stage.add_child(fill)


## ---------------------------------------------------------------------------
## Live sim proof — the same real API the headless gate drives.
## ---------------------------------------------------------------------------

func _run_live_proof() -> String:
	var system: Node = UnitUpgradeScript.new()
	root.add_child(system)
	_sim_nodes.append(system)
	if not system.has_signal("unit_upgraded"):
		return "FAIL:no signal"
	system.connect("unit_upgraded", Callable(self, "_on_unit_upgraded"))

	var economy: Node = Economy.new()
	root.add_child(economy)
	_sim_nodes.append(economy)
	var faction: Dictionary = _read_json("data/factions/%s.json" % FACTION_ID)
	if faction.is_empty():
		return "FAIL:no faction"
	economy.call("configure", faction)
	economy.call("grant", GRANT)

	for i in ROLE_ORDER.size():
		economy.call("register_unit", {
			"id": "unitproof_%d" % i,
			"role": ROLE_ORDER[i],
			"hex": [i + 2, 2],
			"stats": {"hp": 100.0, "max_hp": 100.0, "upkeep": 5.0},
		})

	system.call("configure")
	system.call("set_economy", economy)
	var roles: Array = system.call("get_roles") as Array
	if roles.size() != ROLE_ORDER.size():
		return "FAIL:roles=%d" % roles.size()

	var levels: int = 0
	for i in ROLE_ORDER.size():
		var unit_id: String = "unitproof_%d" % i
		for _rank in range(5):
			# Real-time patience regen is not ticking in this QA frame.
			economy.call("add_patience", 100.0)
			if not bool(system.call("upgrade_unit", unit_id)):
				return "FAIL:upgrade %s" % unit_id
			levels += 1
	return "roles=%d signals=%d ranks=%d" % [roles.size(), _signals, levels]


func _on_unit_upgraded(_unit_id: String, _upgrade: Dictionary, _level: int) -> void:
	_signals += 1


func _read_json(relative: String) -> Dictionary:
	var project_dir: String = ProjectSettings.globalize_path("res://").rstrip("/\\")
	var path: String = project_dir.get_base_dir().path_join(relative)
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed as Dictionary
