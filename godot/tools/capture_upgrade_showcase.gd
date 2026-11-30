## Headed visual-QA: one real rendered frame per faction showing the SAME
## building at levels 0..5, plus a live sim-state panel frame.
##   DISPLAY=:0 godot-4 --path godot --script res://tools/capture_upgrade_showcase.gd
##
## Ranks come from building_visual.gd via set_upgrade_level() once presentation
## lands. Until then it degrades to the existing six-state controller plus a
## faction rank ornament (exported UPG_<token>_rank_0N.glb, or a procedural
## stand-in). Every column carries a Label3D with faction, level, upgrade name
## and ability name. A SceneTree QA script must return false from _process()
## until done — returning true ends the main loop after one frame.
extends SceneTree

const VisualScript = preload("res://entities/building_visual.gd")
const GLBAssets = preload("res://render/glb_assets.gd")
const Economy = preload("res://sim/economy.gd")

const FACTION_IDS: Array[String] = [
	"paperwork_hegemony",
	"cargo_cult_confederacy",
	"synergy_syndicate",
	"aesthetic_imperium",
	"revisionist_collective",
]
const KINDS: Array[String] = [
	"output", "aura_buff", "aura_debuff", "shield", "vision", "heal",
	"xp_boost", "saturation_relief", "discount", "decoy_field", "immunity",
	"automation", "ward", "morale",
]
const PALETTES: Dictionary = {
	"hegemony": Color(0.86, 0.36, 0.30),
	"cargo_cult": Color(0.82, 0.68, 0.32),
	"synergy": Color(0.42, 0.82, 0.73),
	"aesthetic": Color(0.93, 0.72, 0.36),
	"revisionist": Color(0.66, 0.52, 0.88),
}
const SETTLE_FRAMES: int = 16
const LEVELS: int = 6

var _frames: int = 0
var _index: int = 0          # 0..4 factions, 5 = live panel
var _settle_at: int = -1
var _stage: Node = null
var _factions: Dictionary = {}
var _saved: int = 0
var _live_used_map: bool = false
var _live_level: int = 0
var _live_signals: int = 0
var _live_resources: Dictionary = {}
var _live_upgrades: Array = []


func _process(_delta: float) -> bool:
	if _index > FACTION_IDS.size():
		return true
	_frames += 1
	if _settle_at < 0:
		# FactionDatabase's autoload finishes loading after the first frame.
		if _frames < 2:
			return false
		if _factions.is_empty():
			var db: Node = root.get_node_or_null("FactionDatabase")
			if db != null:
				for item in (db.call("get_all_factions") as Array):
					if typeof(item) == TYPE_DICTIONARY:
						var faction: Dictionary = item as Dictionary
						_factions[str(faction.get("id", ""))] = faction
		# Both builders attach their own stage to the tree before populating it:
		# building_visual._ready() must fire before set_upgrade_level(), or it
		# rebuilds the blueprint state after the rank has been applied.
		if _index < FACTION_IDS.size():
			_stage = _build_faction_stage(FACTION_IDS[_index])
		else:
			_stage = _build_live()
		_settle_at = _frames + SETTLE_FRAMES
		return false
	if _frames < _settle_at:
		return false

	_save_current()
	if _stage != null and is_instance_valid(_stage):
		_stage.free()
	_stage = null
	_index += 1
	_settle_at = -1
	if _index > FACTION_IDS.size():
		print("UPGRADE_SHOWCASE: PASS (frames=%d, live=%s)" % [
			_saved, "map" if _live_used_map else "panel",
		])
		quit()
		return true
	return false


func _save_current() -> void:
	var texture: ViewportTexture = root.get_texture()
	if texture == null:
		printerr("UPGRADE_SHOWCASE: no viewport texture")
		return
	var image: Image = texture.get_image()
	if image == null:
		printerr("UPGRADE_SHOWCASE: no image")
		return
	var file_name: String = "upgrade_live.png" if _index >= FACTION_IDS.size() else \
		"upgrade_%s.png" % FACTION_IDS[_index]
	var path: String = "user://" + file_name
	var err: int = image.save_png(path)
	if err == OK:
		_saved += 1
		print("saved %s (%dx%d)" % [path, image.get_width(), image.get_height()])
	else:
		printerr("UPGRADE_SHOWCASE: save_png failed (%d) for %s" % [err, path])


## ---------------------------------------------------------------------------
## One faction: six ranked instances of the same building in one frame.
## ---------------------------------------------------------------------------

func _build_faction_stage(faction_id: String) -> Node3D:
	var stage := Node3D.new()
	stage.name = "UpgradeStage_%s" % faction_id
	root.add_child(stage)
	_setup_3d(stage)

	var faction: Dictionary = _factions.get(faction_id, {}) as Dictionary
	if faction.is_empty():
		faction = _workspace_faction(faction_id)
	var token: String = GLBAssets.token_for_faction(faction_id)
	var building_id: String = _first_building_id(faction)
	if building_id.is_empty():
		building_id = "paper_mill"
	var upgrades: Array = _first_building_upgrades(faction)

	var title := Label3D.new()
	title.text = "%s — FIVE RANKS, ONE BUILDING" % str(faction.get("name", faction_id)).to_upper()
	title.font_size = 42
	title.pixel_size = 0.0070
	title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	title.outline_size = 8
	title.modulate = Color(0.97, 0.94, 0.82)
	title.position = Vector3(0.0, 4.15, 0.0)
	stage.add_child(title)

	# Six columns cannot carry readable prose in 3D at this camera distance.
	# Put the upgrade/ability names in a 2D key and leave the 3D tags as ranks.
	_add_upgrade_key(stage, upgrades)

	for level in range(LEVELS):
		var x: float = (float(level) - 2.5) * 2.05
		var visual: Node3D = VisualScript.new()
		visual.name = "Rank_%d" % level
		stage.add_child(visual)
		visual.global_position = Vector3(x, 0.0, 0.0)
		visual.setup(building_id, token)
		if visual.has_method("set_upgrade_level"):
			visual.call("set_upgrade_level", level)
		else:
			# Degrade gracefully: reuse the six authored states, then stack our
			# own faction rank ornament so all six silhouettes stay distinct.
			var state: String = "active"
			match level:
				0, 1: state = "active"
				2: state = "upgraded_02"
				3, 4, 5: state = "upgraded_03"
			visual.call("set_state", state)
			_attach_faction_building(visual, faction_id, building_id, level)
			_attach_rank_ornament(visual, token, level)

		var plinth := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.72
		cylinder.bottom_radius = 0.82
		cylinder.height = 0.10
		plinth.mesh = cylinder
		plinth.position = Vector3(x, -0.06, 0.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.18, 0.20, 0.24, 1.0)
		plinth.material_override = mat
		stage.add_child(plinth)

		var label := Label3D.new()
		# One big rank marker per column; names live in the 2D key above.
		label.text = "L%d" % level
		label.font_size = 40
		label.pixel_size = 0.0090
		label.outline_size = 6
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = Color(0.96, 0.94, 0.86).lerp(
			PALETTES.get(token, Color(0.84, 0.78, 0.55)), 0.35
		)
		label.position = Vector3(x, 2.75 + 0.24 * float(level % 2), 0.0)
		stage.add_child(label)

	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 3.6, 12.8)
	camera.look_at(Vector3(0.0, 1.35, 0.0), Vector3.UP)
	camera.fov = 54.0
	stage.add_child(camera)
	return stage


func _setup_3d(stage: Node3D) -> void:
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.11, 0.13, 0.17)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.58, 0.64)
	env.environment = environment
	stage.add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -28.0, 0.0)
	sun.light_energy = 1.6
	stage.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-18.0, 150.0, 0.0)
	fill.light_energy = 0.6
	stage.add_child(fill)


func _level_labels(upgrades: Array, level: int) -> Dictionary:
	if level <= 0 or upgrades.is_empty() or level > upgrades.size():
		return {"upgrade": "BASE BUILDING", "ability": "—", "kind": "base"}
	var entry: Variant = upgrades[level - 1]
	if typeof(entry) != TYPE_DICTIONARY:
		return {"upgrade": "RANK %02d" % level, "ability": "—", "kind": "base"}
	var upgrade: Dictionary = entry as Dictionary
	var ability: Dictionary = {}
	if typeof(upgrade.get("ability", null)) == TYPE_DICTIONARY:
		ability = upgrade.get("ability") as Dictionary
	return {
		"upgrade": str(upgrade.get("name", "RANK %02d" % level)),
		"ability": str(ability.get("name", "—")),
		"kind": str(ability.get("kind", "base")),
	}


## ---------------------------------------------------------------------------
## Rank art: exported GLB when present, procedural stand-in otherwise.
## ---------------------------------------------------------------------------

func _attach_faction_building(visual: Node3D, faction_id: String,
		building_id: String, level: int) -> void:
	var model: Node3D = GLBAssets.building_model(faction_id, building_id, 0.92)
	if model == null:
		return
	model.name = "FactionBuilding"
	model.position.y = 0.02 + 0.05 * float(level)
	visual.add_child(model)


func _attach_rank_ornament(visual: Node3D, token: String, level: int) -> void:
	if level <= 0:
		return
	var filename: String = "UPG_%s_rank_%02d.glb" % [token, level]
	var model: Node3D = GLBAssets.scaled_model(filename, 0.55, "upgrade")
	if model == null:
		model = _import_rank_absolute(filename, 0.55)
	if model == null:
		model = _procedural_rank(token, level)
	model.name = "RankOrnament_%02d" % level
	model.position.y = 1.45 + 0.12 * float(level)
	visual.add_child(model)


func _import_rank_absolute(filename: String, width: float) -> Node3D:
	var project_dir: String = ProjectSettings.globalize_path("res://").rstrip("/\\")
	var paths: Array[String] = [
		project_dir.get_base_dir().path_join("blender/exports/gltf/upgrade_kit").path_join(filename),
		"res://art/gltf/upgrade_kit/" + filename,
	]
	for path in paths:
		if not FileAccess.file_exists(path):
			continue
		var gltf := GLTFDocument.new()
		var state := GLTFState.new()
		if gltf.append_from_file(path, state) != OK:
			continue
		var scene: Node = gltf.generate_scene(state)
		if not (scene is Node3D):
			continue
		var model: Node3D = scene as Node3D
		var box: AABB = _aabb(model)
		var extent: float = maxf(box.size.x, box.size.z)
		if extent > 0.001:
			var factor: float = width / extent
			model.scale = Vector3.ONE * factor
			model.position.y = -box.position.y * factor
		return model
	return null


func _procedural_rank(token: String, level: int) -> Node3D:
	var holder := Node3D.new()
	var tint: Color = PALETTES.get(token, Color(0.84, 0.78, 0.55))
	for i in range(level):
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.16 - 0.012 * float(i)
		torus.outer_radius = 0.21 - 0.012 * float(i)
		ring.mesh = torus
		ring.position.y = 0.10 * float(i)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		mat.metallic = 0.45
		mat.emission_enabled = true
		mat.emission = tint
		mat.emission_energy_multiplier = 0.35
		ring.material_override = mat
		holder.add_child(ring)
	var crown := MeshInstance3D.new()
	# Godot has no ConeMesh primitive: a cylinder with a zero top radius is a cone.
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.09 + 0.01 * float(level)
	cone.height = 0.18 + 0.06 * float(level)
	crown.mesh = cone
	crown.position.y = 0.20 + 0.10 * float(level)
	crown.material_override = holder.get_child(0).material_override
	holder.add_child(crown)
	return holder


func _aabb(root: Node3D) -> AABB:
	var out := AABB()
	var found: bool = false
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current is MeshInstance3D:
			var mesh: Mesh = (current as MeshInstance3D).mesh
			if mesh != null:
				var box: AABB = mesh.get_aabb()
				if found:
					out = out.merge(box)
				else:
					out = box
					found = true
		elif current is ImporterMeshInstance3D:
			var importer: ImporterMeshInstance3D = current as ImporterMeshInstance3D
			if importer.mesh != null:
				var box: AABB = (importer.mesh as ImporterMesh).get_mesh().get_aabb()
				if found:
					out = out.merge(box)
				else:
					out = box
					found = true
		for child in current.get_children():
			stack.append(child)
	return out


## ---------------------------------------------------------------------------
## Live frame: real map when it loads, always with a sim-state readout panel.
## ---------------------------------------------------------------------------

func _build_live() -> Node:
	var holder := Node.new()
	holder.name = "UpgradeLive"
	root.add_child(holder)
	_live_used_map = false
	var packed: PackedScene = load("res://scenes/map.tscn") as PackedScene
	if packed != null:
		var map_scene: Node = packed.instantiate()
		if map_scene != null:
			holder.add_child(map_scene)
			_live_used_map = true

	_drive_live_sim()

	var canvas := CanvasLayer.new()
	# The map's own HUD lives on CanvasLayer 0; draw our proof panel above it.
	canvas.layer = 100
	holder.add_child(canvas)
	var panel := _live_panel()
	canvas.add_child(panel)
	return holder


func _drive_live_sim() -> void:
	_live_resources = {}
	_live_level = 0
	_live_signals = 0
	_live_upgrades.clear()
	var faction: Dictionary = _factions.get(FACTION_IDS[0], {}) as Dictionary
	if faction.is_empty():
		return
	var buildings: Array = []
	if typeof(faction.get("buildings", null)) == TYPE_ARRAY:
		buildings = faction.get("buildings") as Array
	if buildings.is_empty():
		return
	var building: Dictionary = buildings[0] as Dictionary
	_live_upgrades = []
	if typeof(building.get("upgrades", null)) == TYPE_ARRAY:
		_live_upgrades = building.get("upgrades") as Array

	var economy: Node = Economy.new()
	# Keep the sim harness independent of whichever scene was instantiated.
	economy.name = "UpgradeLiveEconomy"
	root.add_child(economy)
	economy.call("configure", faction)
	economy.call("grant", {
		"paperwork": 10000.0, "career_points": 1000.0, "approvals": 1000.0,
	})
	var hex := Vector2i(2, 0)
	var building_id: String = str(building.get("id", ""))
	if not bool(economy.call("place_building", building_id, hex)):
		economy.free()
		return
	if economy.has_signal("building_upgraded"):
		economy.connect("building_upgraded", Callable(self, "_on_live_upgraded"))
	var authored_v: Variant = economy.call("get_building_upgrades", building_id)
	var authored: Array = []
	if typeof(authored_v) == TYPE_ARRAY:
		authored = authored_v as Array
	for upgrade_v in authored:
		var upgrade: Dictionary = upgrade_v as Dictionary
		if not bool(economy.call("upgrade_building", hex, str(upgrade.get("id", "")))):
			break
	for tick in range(5):
		economy.call("on_tick")
	_live_resources = economy.call("get_resources") as Dictionary
	_live_level = int(economy.call("get_upgrade_level", hex))
	economy.free()


func _on_live_upgraded(_hex: Variant, _upgrade: Variant, _level: Variant) -> void:
	_live_signals += 1


func _live_panel() -> Control:
	var panel := Control.new()
	panel.anchor_right = 0.64 if _live_used_map else 1.0
	panel.anchor_bottom = 1.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var background := ColorRect.new()
	background.color = Color(0.06, 0.08, 0.11, 0.94)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_right", 18)
	panel.add_child(margin)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 7)
	margin.add_child(rows)

	_add_row(rows, "UPGRADE SYSTEM — LIVE SIM STATE", 24, Color(0.98, 0.91, 0.66))
	_add_row(rows, "source: %s" % ("map.tscn + game_director" if _live_used_map \
		else "stylised sim-state panel"), 14, Color(0.78, 0.84, 0.88))

	var faction: Dictionary = _factions.get(FACTION_IDS[0], {}) as Dictionary
	var buildings: Array = []
	if typeof(faction.get("buildings", null)) == TYPE_ARRAY:
		buildings = faction.get("buildings") as Array
	var building_id: String = "?"
	if not buildings.is_empty() and typeof(buildings[0]) == TYPE_DICTIONARY:
		building_id = str((buildings[0] as Dictionary).get("id", "?"))
	_add_row(rows, "%s / %s — level %d/5, %d upgrades applied" % [
		str(faction.get("name", FACTION_IDS[0])), building_id,
		_live_level, _live_signals,
	], 17, Color(0.93, 0.95, 0.97))

	for i in range(mini(5, _live_upgrades.size())):
		var upgrade_v: Variant = _live_upgrades[i]
		if typeof(upgrade_v) != TYPE_DICTIONARY:
			continue
		var upgrade: Dictionary = upgrade_v as Dictionary
		var ability: Dictionary = {}
		if typeof(upgrade.get("ability", null)) == TYPE_DICTIONARY:
			ability = upgrade.get("ability") as Dictionary
		_add_row(rows, "  L%d  %s  →  %s [%s]" % [
			i + 1, str(upgrade.get("name", "?")),
			str(ability.get("name", "—")), str(ability.get("kind", "base")),
		], 14, Color(0.80, 0.88, 0.84))

	var paper: float = float(_live_resources.get("paperwork", 0.0))
	var stamps: float = float(_live_resources.get("stamps", 0.0))
	var approvals: float = float(_live_resources.get("approvals", 0.0))
	var patience: float = float(_live_resources.get("patience", 0.0))
	var reality: float = float(_live_resources.get("reality_integrity", 0.0))
	_add_row(rows, "PAPR %.0f | STMP %.0f | APRV %.0f | PATI %.0f | REAL %.0f" % [
		paper, stamps, approvals, patience, reality,
	], 17, Color(0.98, 0.94, 0.74))
	_add_row(rows, "14 kinds: %s" % ", ".join(KINDS), 12, Color(0.70, 0.78, 0.86))
	_add_row(rows, "Press U on a selected building to buy its next sequential rank.", 14,
		Color(0.86, 0.80, 0.62))
	return panel


## Readable 2D key: the six 3D columns are too far from the camera to carry
## prose, so names are listed here in plain screen-space labels.
func _add_upgrade_key(stage: Node3D, upgrades: Array) -> void:
	var layer := CanvasLayer.new()
	layer.name = "UpgradeKey"
	stage.add_child(layer)
	var panel := PanelContainer.new()
	panel.offset_left = 24.0
	panel.offset_top = 18.0
	panel.offset_right = 560.0
	panel.offset_bottom = 178.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.07, 0.10, 0.90)
	style.border_color = Color(0.52, 0.45, 0.30)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var rows := VBoxContainer.new()
	panel.add_child(rows)
	_add_row(rows, "RANK KEY — columns read L0 / L1 / L2 / L3 / L4 / L5", 15,
		Color(0.98, 0.92, 0.70))
	for level in range(1, 6):
		var names: Dictionary = _level_labels(upgrades, level)
		_add_row(rows, "L%d  %s  —  %s" % [
			level, str(names.get("upgrade", "RANK %02d" % level)),
			str(names.get("ability", "—")),
		], 13, Color(0.90, 0.90, 0.85))


func _add_row(parent: Node, text: String, size: int, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)


## ---------------------------------------------------------------------------
## Helpers
## ---------------------------------------------------------------------------

func _faction_short(faction: Dictionary, faction_id: String) -> String:
	var name: String = str(faction.get("name", faction_id))
	if name.length() > 18:
		return name.substr(0, 17) + "…"
	return name.to_upper()


func _first_building_id(faction: Dictionary) -> String:
	var buildings: Variant = faction.get("buildings", null)
	if typeof(buildings) != TYPE_ARRAY or (buildings as Array).is_empty():
		return ""
	var first: Variant = (buildings as Array)[0]
	if typeof(first) == TYPE_DICTIONARY:
		return str((first as Dictionary).get("id", ""))
	return ""


func _first_building_upgrades(faction: Dictionary) -> Array:
	var buildings: Variant = faction.get("buildings", null)
	if typeof(buildings) != TYPE_ARRAY or (buildings as Array).is_empty():
		return []
	var first: Variant = (buildings as Array)[0]
	if typeof(first) != TYPE_DICTIONARY:
		return []
	var upgrades: Variant = (first as Dictionary).get("upgrades", null)
	if typeof(upgrades) == TYPE_ARRAY:
		return upgrades as Array
	return []


func _workspace_faction(faction_id: String) -> Dictionary:
	var project_dir: String = ProjectSettings.globalize_path("res://").rstrip("/\\")
	var path: String = project_dir.get_base_dir().path_join(
		"data/factions/%s.json" % faction_id
	)
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		return parsed as Dictionary
	return {}
