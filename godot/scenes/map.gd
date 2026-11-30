extends Node3D
## PLAYABLE real-time vertical slice.
##
## A Godot 4.2 RTS view of the Paperwork Hegemony's hex continent: RTS camera,
## data-driven units that actually walk A* paths in _process(delta), a minimap,
## a status HUD, and Tab-to-toggle Codex. No turn-based logic exists here.

const GameDirector = preload("res://sim/game_director.gd")
const GLBAssets = preload("res://render/glb_assets.gd")
const BuildingVisual = preload("res://entities/building_visual.gd")
## Contract v4: per-unit rank ornaments (distinct silhouette per role track).
const UnitUpgradeVisual = preload("res://entities/unit_upgrade_visual.gd")
const CodexThemeScript = preload("res://theme/codex_theme.gd")
## Preloaded hex types: class_name lookups depend on a global cache that Godot
## 4.7 and 4.3 rewrite incompatibly. These resolve on both versions.
const HexGrid = preload("res://sim/hex_grid.gd")
const HexMath = preload("res://sim/hex_math.gd")
const HexTile = preload("res://render/hex_tile.gd")
const UndergroundView = preload("res://render/underground_view.gd")

const FACTION_ID: String = "paperwork_hegemony"
## Blender short token for FACTION_ID (see blender/pipeline/naming_conventions.md).
const ART_FACTION_TOKEN: String = "hegemony"
## Runtime swap target (key `2`). The Hegemony remains the default startup.
const ALT_FACTION_ID: String = "cargo_cult_confederacy"
const ALT_ART_FACTION_TOKEN: String = "cargo_cult"
## Additional factions (dashboard-selectable, procedural art fallbacks).
const SYNERGY_FACTION_ID: String = "synergy_syndicate"
const SYNERGY_ART_FACTION_TOKEN: String = "synergy"
const AESTHETIC_FACTION_ID: String = "aesthetic_imperium"
const AESTHETIC_ART_FACTION_TOKEN: String = "aesthetic"
const REVISIONIST_FACTION_ID: String = "revisionist_collective"
const REVISIONIST_ART_FACTION_TOKEN: String = "revisionist"
## Every authored unit/building spawns from data — no hand-picked subset.
const SPAWN_IDS: Array[String] = [
	"clerk_militia", "field_notary", "stamp_golem", "retroactive_auditor",
	"meeting_minotaur", "permit_drone", "fax_knight", "compliance_hound",
	"temp_worker", "undersecretary_of_eternal_deferral",
]
const BUILDING_IDS: Array[String] = [
	"ministry_of_red_tape", "registry_of_existence", "stamp_mill",
	"eternal_meeting_room", "approval_tower", "archive_of_denials",
	"committee_chamber", "compliance_obelisk", "policy_foundry", "formsprint",
]
const CARGO_SPAWN_IDS: Array[String] = [
	"mime_clerk", "replica_guard", "empty_form_bearer", "fax_acolyte",
	"clipboard_warden", "wooden_tank", "shadow_painter", "parachuting_ritualist",
	"replica_catapult", "high_replica",
]
const CARGO_BUILDING_IDS: Array[String] = [
	"replica_paper_mill", "discarded_form_scavenger", "chute_of_faith",
	"fake_registry", "clipboard_shrine", "fax_oracle_tower",
	"replica_committee", "fake_ministry", "replica_stamp_mill", "airstrip_of_intent",
]
## Boss per faction (GLB filenames in kit root).
const BOSS_IDS: Dictionary = {
	"paperwork_hegemony": "great_filing_cabinet",
	"cargo_cult_confederacy": "replica_cabinet",
	"synergy_syndicate": "synergy_nexus",
	"aesthetic_imperium": "aesthetic_arbiter",
	"revisionist_collective": "revisionist_archivist",
}
## Props per faction (5 each, GLB filenames in kit root).
const PROP_IDS: Dictionary = {
	"paperwork_hegemony": [
		"clipboard", "document_chute", "fax_machine",
		"rubber_chicken", "stamp",
	],
	"cargo_cult_confederacy": [
		"clipboard", "document_chute", "fax_machine",
		"rubber_chicken", "stamp",
	],
	"synergy_syndicate": [
		"clipboard", "document_chute", "fax_machine",
		"rubber_chicken", "stamp",
	],
	"aesthetic_imperium": [
		"clipboard", "document_chute", "fax_machine",
		"rubber_chicken", "stamp",
	],
	"revisionist_collective": [
		"clipboard", "document_chute", "fax_machine",
		"rubber_chicken", "stamp",
	],
}
## Ten distinct plots around the starting cluster, clear of the Audit Target
## and the Rival Ministry candidates.
const BUILDING_HEXES: Array[Vector2i] = [
	Vector2i(0, -4), Vector2i(4, -2), Vector2i(-2, -3), Vector2i(2, -4),
	Vector2i(-4, -1), Vector2i(1, -5), Vector2i(-1, -5), Vector2i(5, -4),
	Vector2i(-3, 2), Vector2i(3, 2),
]
const AUDIT_TARGET_HEX: Vector2i = Vector2i(5, -2)
## Hostile structure far from the starting cluster. Candidates are tried in
## order so a seeded map that omits one still gets a Rival Ministry.
const RIVAL_MINISTRY_ID: String = "rival_ministry"
const RIVAL_MINISTRY_NAME: String = "Rival Ministry"
const RIVAL_MINISTRY_LABEL: String = "RIVAL MINISTRY (select + C to copy)"
const RIVAL_MINISTRY_STATS := {
	"hp": 240, "attack": 14, "defense": 18, "move": 0,
}
const RIVAL_MINISTRY_HEX_CANDIDATES: Array[Vector2i] = [
	Vector2i(-5, 3), Vector2i(-4, 4), Vector2i(0, 5), Vector2i(-5, 0),
]
## Playtest grant sized to place ALL ten authored buildings of ALL FIVE dossiers:
## Hegemony 770 paperwork / 143 stamps / 13 approvals, Cargo Cult 885 / 50 / 130,
## Synergy 915 / 23 / 145, Aesthetic 870 / 30 with 12 career_points,
## Revisionist 830 / 17 with 6 career_points. patience=100 and
## reality_integrity=100 already cover their costs via _fresh_resources().
const STARTING_RESOURCES := {
	"paperwork": 950.0, "stamps": 220.0, "approvals": 150.0,
	"career_points": 40.0,
}
## How often replica visuals are polled from the sim (seconds).
const REPLICA_POLL_INTERVAL: float = 0.2
## Replicas share their source structure's hex, so a normal layer-4 ray hits
## the source first. Giving facsimiles their own layer lets _handle_select do a
## replica-first ray and makes real gameplay clicks pick the copy.
const REPLICA_COLLISION_LAYER: int = 8
## Excavation view is toggled with X; Z cycles depth 1/2. Dig sites are polled
## on the same 0.2 s cadence as replicas so neither layer stresses the sim.
const DIG_POLL_INTERVAL: float = REPLICA_POLL_INTERVAL

## unit_model() height-scales its GLBs to 1.0 BU: its width argument is ignored.
## These map-local factors widen/raise those figures so they read as credible
## operatives beside footprint-scaled kit buildings. The shared loader is
## deliberately untouched (another stream owns it).
const UNIT_ART_WIDTH_FACTOR: float = 2.7
## Verified in a rendered closeup: 1.35 made units taller than most buildings
## and read as poles. 0.95 keeps them a tone below footprint-1 kiosks.
const UNIT_ART_HEIGHT_FACTOR: float = 0.95
## Buildings stay readable: ~0.74 BU for a footprint-1 kiosk, ~0.95 BU for a
## footprint-2 ministry. A widened unit is ~0.6 BU, so neither dwarfs the other.
const BUILDING_ART_BASE_WIDTH: float = 0.53
const BUILDING_ART_FOOTPRINT_WIDTH: float = 0.21

## ONE MASSIVE continent, no map switching. HexGrid.spiral(radius=16) is
## 817 tiles; the sim's wildlife planner uses a matching radius (Worker B).
const MASSIVE_RADIUS: int = 16

## Framing for the larger continent. The old radius-6 values (26 BU home,
## 52 BU max) only showed the starting cluster; these keep the whole hex
## continent viewable while zoom still reaches unit-level detail.
const CAMERA_HOME_DISTANCE: float = 46.0
const CAMERA_MIN_DISTANCE: float = 12.0
const CAMERA_MAX_DISTANCE: float = 120.0
const CAMERA_PAN_SPEED: float = 22.0
const CAMERA_WHEEL_STEP: float = 4.0
const CAMERA_FAR: float = 600.0

@export var map_seed: int = 1337

@onready var _camera: Camera3D = $Camera
@onready var _sun: DirectionalLight3D = $Sun
@onready var _grid: HexGrid = $HexGrid
@onready var _units_root: Node3D = $Units
@onready var _buildings_root: Node3D = $Buildings
@onready var _path_root: Node3D = $PathMarkers
@onready var _ui: CanvasLayer = $UI
@onready var _hud: Control = $UI/HUDRoot/HUD
@onready var _minimap: Control = $UI/HUDRoot/Minimap
@onready var _hint: Label = $UI/HUDRoot/Hint


## A single data-driven unit. Stats, name, role and lore all come from the
## faction JSON definition handed to configure(); only visuals are local.
class UnitActor:
	extends Node3D

	var unit_id: String = ""
	var display_name: String = ""
	var role: String = ""
	var lore: String = ""
	var stats: Dictionary = {}
	var coord: Vector2i = Vector2i.ZERO
	var path: Array[Vector2i] = []
	var path_index: int = 0
	var speed: float = 2.0
	var body: StaticBody3D = null
	var shape_mesh: MeshInstance3D = null
	var ring: MeshInstance3D = null
	## Measured from the scaled kit model so collider/nametag/ring follow any
	## future art proportion change made in this file.
	var visual_top: float = 0.6
	var visual_width: float = 0.6
	## Owns the stacked role ornaments; created once with the unit's art.
	var upgrade_visual: Node3D = null


	func configure(def: Dictionary, at: Vector3, grid_coord: Vector2i, tint: Color, art_token: String) -> void:
		unit_id = str(def.get("id", "unit"))
		display_name = str(def.get("name", unit_id))
		role = str(def.get("role", "unknown"))
		lore = str(def.get("lore", ""))
		var raw_stats: Variant = def.get("stats", {})
		if typeof(raw_stats) == TYPE_DICTIONARY:
			stats = raw_stats as Dictionary
		coord = grid_coord
		speed = maxf(0.8, float(stats.get("move", 2)) * 1.35)
		name = "UNIT_" + unit_id
		position = at
		_build_visuals(tint, art_token)
		_build_collider()


	func _build_visuals(tint: Color, art_token: String) -> void:
		var top_y: float = 0.6
		var half_width: float = 0.32
		# unit_model() height-scales to 1.0 BU and ignores its width argument,
		# so widen/raise the returned model here. scaled_model() aligned its
		# base to y=0; folding the vertical factor into position.y keeps it there.
		var model: Node3D = GLBAssets.unit_model(art_token, unit_id, 0.30)
		if model != null:
			model.name = "UnitArt"
			var base_scale: float = model.scale.x
			model.scale = Vector3(
				base_scale * UNIT_ART_WIDTH_FACTOR,
				base_scale * UNIT_ART_HEIGHT_FACTOR,
				base_scale * UNIT_ART_WIDTH_FACTOR
			)
			model.position.y *= UNIT_ART_HEIGHT_FACTOR
			add_child(model)
			var box: AABB = GLBAssets.local_aabb(model)
			top_y = maxf(0.6, box.position.y + box.size.y)
			half_width = maxf(0.28, maxf(box.size.x, box.size.z) * 0.5)
		else:
			# Missing kit GLB (e.g. unfinished Cargo Cult art): deterministic
			# procedural stand-in at the same proportions.
			var cylinder_height: float = 0.6 * UNIT_ART_HEIGHT_FACTOR
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 0.24
			cylinder.bottom_radius = 0.32
			cylinder.height = cylinder_height
			cylinder.radial_segments = 8
			cylinder.cap_top = true
			cylinder.cap_bottom = true
			shape_mesh = MeshInstance3D.new()
			shape_mesh.name = "BodyMesh"
			shape_mesh.mesh = cylinder
			shape_mesh.position = Vector3(0.0, cylinder_height * 0.5, 0.0)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = tint
			mat.roughness = 0.65
			shape_mesh.material_override = mat
			add_child(shape_mesh)
		visual_top = top_y
		visual_width = half_width * 2.0

		# Contract v4: the rank visual is a long-lived child, rebuilt only when
		# the unit's role track level actually changes (never every frame).
		upgrade_visual = Node3D.new()
		upgrade_visual.name = "UpgradeVisual"
		upgrade_visual.set_script(UnitUpgradeVisual)
		add_child(upgrade_visual)

		var nametag := Label3D.new()
		nametag.name = "NameTag"
		nametag.text = display_name
		nametag.font_size = 28
		nametag.pixel_size = 0.0045
		nametag.position = Vector3(0.0, top_y + 0.2, 0.0)
		add_child(nametag)

		var torus := TorusMesh.new()
		torus.inner_radius = maxf(0.40, half_width + 0.10)
		torus.outer_radius = torus.inner_radius + 0.12
		torus.rings = 8
		torus.ring_segments = 24
		ring = MeshInstance3D.new()
		ring.name = "SelectionRing"
		ring.mesh = torus
		ring.position = Vector3(0.0, 0.05, 0.0)
		ring.visible = false
		var ring_mat := StandardMaterial3D.new()
		ring_mat.albedo_color = Color(1.0, 0.92, 0.35)
		ring.material_override = ring_mat
		add_child(ring)


	## Reflect the sim's current rank by rebuilding the stacked role ornaments.
	func set_upgrade_rank(role: String, level: int) -> void:
		if upgrade_visual == null or not is_instance_valid(upgrade_visual):
			return
		if not upgrade_visual.has_method("set_rank"):
			return
		upgrade_visual.call("set_rank", role, level, visual_top)


	func _build_collider() -> void:
		body = StaticBody3D.new()
		body.name = "UnitBody"
		body.collision_layer = 2
		body.collision_mask = 0
		body.set_meta("unit_node", self)
		var shape := CylinderShape3D.new()
		shape.radius = clampf(visual_width * 0.48, 0.36, 0.62)
		shape.height = maxf(0.85, visual_top * 1.02)
		var colshape := CollisionShape3D.new()
		colshape.name = "UnitShape"
		colshape.shape = shape
		colshape.position = Vector3(0.0, shape.height * 0.5, 0.0)
		body.add_child(colshape)
		add_child(body)


var _db: Node = null
var _faction: Dictionary = {}
var _faction_id: String = FACTION_ID
var _art_token: String = ART_FACTION_TOKEN
var _units: Array[UnitActor] = []
var _selected: UnitActor = null
var _codex: Control = null
var _codex_visible: bool = false

var _sim: Node = null
var _target_node: Node3D = null
var _rival_ministry: Node3D = null
var _rival_hex: Vector2i = Vector2i.ZERO
var _selected_enemy: Node3D = null
var _selected_replica: Node3D = null
var _replica_root: Node3D = null
var _replica_nodes: Dictionary = {} ## numeric replica id -> Node3D
var _replica_poll_accum: float = 0.0
var _copy_status: String = "No facsimiles on file."
var _resource_snapshot: Dictionary = {}
var _last_order: String = "No orders filed."
## Track pending wildlife hunts: target_hex -> {creature_id, drops, name, pending_id}
var _pending_wildlife_hunts: Dictionary = {}

var _camera_target: Vector3 = Vector3.ZERO
var _cam_desired: Vector3 = Vector3.ZERO
var _cam_distance: float = CAMERA_HOME_DISTANCE
var _cam_distance_desired: float = CAMERA_HOME_DISTANCE
var _cam_min_distance: float = CAMERA_MIN_DISTANCE
var _cam_max_distance: float = CAMERA_MAX_DISTANCE
## Bias the look-at point toward the camera so the continent sits above the
## bottom HUD panel instead of being clipped by it.
const CAMERA_Z_BIAS: float = 4.0
var _drag_active: bool = false
var _bounds: Rect2 = Rect2()

## World-system visuals owned by the map (Worker C scope).
var _wildlife_root: Node3D = null
var _wildlife_nodes: Dictionary = {} ## creature id -> Node3D
var _selected_wildlife: Node3D = null

## Building upgrade presentation (Worker H scope). Buildings have no collider,
## so selection resolves from the tile's hex_coord through this lookup.
var _building_nodes: Dictionary = {} ## hex -> building root Node3D
var _selected_building: Node3D = null

## Hero, boss, and prop visuals (Worker J2 scope).
var _heroes_root: Node3D = null
var _hero_nodes: Dictionary = {} ## hero id -> Node3D
var _boss_root: Node3D = null
var _boss_node: Node3D = null
var _props_root: Node3D = null
var _prop_nodes: Dictionary = {} ## prop id -> Node3D

var _sun_base_color: Color = Color.WHITE
var _season_overlay: ColorRect = null
var _season_tween: Tween = null
## Runtime atmosphere: a dark backdrop, colour ambient and gentle depth fog.
## Held as a field so the season tween can repaint the fog alongside the sun.
var _environment: Environment = null
var _dashboard: Control = null

## Real-time excavation view. The underground visual is a plain Node3D with no
## dependency on this file; surface dimming is fully reversible and never
## alters a tile's authored palette/geometry.
var _underground: Node3D = null
var _excavation_visible: bool = false
var _dig_depth: int = 1
var _dig_poll_accum: float = 0.0
## Stable dig proxies keyed by "q,r|depth" (replica-style reconciliation).
var _dig_nodes: Dictionary = {} ## key -> {"hex": Vector2i, "depth": int, "cell": Node3D}
var _dig_overlay: ColorRect = null
var _surface_nodes: Array[Node] = []
var _surface_visibility: Array[bool] = []
var _last_yield: String = ""


func _ready() -> void:
	_db = get_node_or_null("/root/FactionDatabase")
	_faction_id = FACTION_ID
	_art_token = ART_FACTION_TOKEN
	_faction = _load_faction(_faction_id)
	if _camera != null and is_instance_valid(_camera):
		_camera.far = CAMERA_FAR
	if _sun != null and is_instance_valid(_sun):
		_sun_base_color = _sun.light_color
	_setup_atmosphere()
	_create_sim()

	# Replicas live in their own root so faction swaps can clear buildings and
	# units without disturbing the mimicry visuals between polls.
	_replica_root = Node3D.new()
	_replica_root.name = "Replicas"
	add_child(_replica_root)

	# Wildlife gets its own root: a faction swap rebuilds it from the fresh sim
	# without touching unit, building, replica or path visuals.
	_wildlife_root = Node3D.new()
	_wildlife_root.name = "Wildlife"
	add_child(_wildlife_root)

	# Heroes, boss, and props get their own roots for clean faction swaps.
	_heroes_root = Node3D.new()
	_heroes_root.name = "Heroes"
	add_child(_heroes_root)
	_boss_root = Node3D.new()
	_boss_root.name = "Boss"
	add_child(_boss_root)
	_props_root = Node3D.new()
	_props_root.name = "Props"
	add_child(_props_root)

	var biomes: Dictionary = {}
	if _db != null:
		var raw_biomes: Variant = _db.call("get_reference", "biomes")
		if typeof(raw_biomes) == TYPE_DICTIONARY:
			biomes = raw_biomes as Dictionary

	# HexGrid exposes a mutable radius; it stays at DEFAULT_RADIUS otherwise.
	# Set it here rather than editing hex_grid.gd (owned by another worker).
	_grid.radius = MASSIVE_RADIUS
	_grid.build(map_seed, biomes)
	print("MAP: radius=%d tiles=%d" % [MASSIVE_RADIUS, _grid.get_tile_count()])
	_bounds = _grid.get_xz_bounds().grow(3.0)
	_spawn_units()
	_refresh_all_unit_ranks()
	_spawn_buildings()
	# Hero/boss/prop helpers are owned by another stream. Dynamic calls keep
	# this file parseable if that stream has only landed the spawn skeleton.
	call("_spawn_heroes")
	call("_spawn_boss")
	call("_spawn_props")
	_spawn_wildlife()
	_setup_excavation_view()

	var center: Vector2 = _bounds.get_center()
	_camera_target = Vector3(center.x, 0.0, center.y + CAMERA_Z_BIAS)
	_cam_desired = _camera_target
	_apply_camera(1.0)

	_hud.call("setup", _faction)
	_minimap.call("setup", _grid, _units_root, _camera)
	_instance_dashboard()
	_refresh_hint()
	if _faction.is_empty():
		_hud.call("set_status", "FactionDatabase returned no data. Continent drawn from fallback palettes.")
	else:
		_hud.call("set_status", "%d clerks deployed. Press 2 to swap faction, C to file a facsimile." % _units.size())


## The continent used to float in the engine's flat grey clear colour. A
## procedural sky, colour ambient and shallow depth fog give it a horizon and
## make the authored season palettes visible in the world, not just the HUD.
## Built at runtime so the scene file and every QA harness stay untouched.
## Visual polish: PhysicalSkyMaterial, ACES tonemap, shadow tuning, WorldEnvironment node.
func _setup_atmosphere() -> void:
	# WorldEnvironment node (preferred over camera environment for consistency)
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	add_child(world_env)

	var env := Environment.new()
	# The pitched-down RTS camera only saw the procedural sky's grey ground
	# hemisphere, so keep the validated dark backdrop with colour ambient.
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.018, 0.026, 0.042, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.64)
	env.ambient_light_energy = 0.45

	# Fog — depth mode with season-tunable color.
	# A/B render proof: enabling fog washed the validated dark navy backdrop to
	# grey; with fog disabled the dark backdrop returns, everything else unchanged.
	env.fog_enabled = false
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 45.0
	env.fog_depth_end = 140.0
	env.fog_light_color = Color(0.42, 0.38, 0.32, 1.0)
	env.fog_sky_affect = 0.15
	env.fog_sun_scatter = 0.25

	# Tonemapping/Exposure — constant names vary by version; skip for compatibility
	# env.tone_mapper = Environment.TONE_MAP_FILMIC
	# env.exposure = 1.0
	# env.white = 1.0

	# Attach to WorldEnvironment (works in Compatibility and Forward+)
	world_env.environment = env
	_environment = env
	# Also set on camera for compatibility
	if _camera != null and is_instance_valid(_camera):
		_camera.environment = env

	# A vast, faint floor well below the playable strata gives the void a
	# receding surface for fog to read against, without touching gameplay.
	var floor := MeshInstance3D.new()
	floor.name = "AtmosphereFloor"
	var plane := PlaneMesh.new()
	plane.size = Vector2(320.0, 320.0)
	floor.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.055, 0.062, 0.075, 1.0)
	floor_mat.roughness = 1.0
	floor.material_override = floor_mat
	floor.position = Vector3(0.0, -8.0, 0.0)
	add_child(floor)

	# One shadowed light only; extra shadow passes over 817 tiles are not worth
	# it in Compatibility. Bias tuned for flat hex caps to avoid acne.
	# Visual polish: shadow_normal_bias reduced, contact hardening via size.
	if _sun != null and is_instance_valid(_sun):
		_sun.shadow_enabled = true
		_sun.light_size = 0.05          # Contact hardening (PCF equivalent)
		_sun.shadow_bias = 0.02
		_sun.shadow_normal_bias = 0.1   # Reduced from 1.2 to avoid peter-panning
		_sun.directional_shadow_max_distance = 95.0


## Fresh GameDirector on every (re)setup. A brand-new node avoids stacking a
## second SimClock/Economy/Combat on faction swaps; setup() also resets the
## sim-owned mimicry state per the contract.
func _create_sim() -> void:
	if _faction.is_empty():
		return
	_sim = GameDirector.new()
	_sim.name = "GameDirector"
	add_child(_sim)
	_sim.call("setup", _faction)
	# WorldSystems silently skips all wildlife movement until it holds a HexGrid.
	# Inject the host grid here; _create_sim() is also the faction-swap path, so
	# fresh sims get the same reference without touching the grid's build cycle.
	if _grid != null and is_instance_valid(_grid):
		var ws: Node = _sim.get_node_or_null("WorldSystems")
		if ws != null and is_instance_valid(ws) and ws.has_method("set_hex_grid"):
			ws.call("set_hex_grid", _grid)
	_sim.call("grant", STARTING_RESOURCES)
	_sim.connect("resources_changed", Callable(self, "_on_resources_changed"))
	_sim.connect("sim_tick", Callable(self, "_on_sim_tick"))
	_sim.connect("pending_changed", Callable(self, "_on_pending_changed"))
	_sim.connect("attack_released", Callable(self, "_on_attack_released"))
	if _sim.has_signal("season_changed"):
		_sim.connect("season_changed", Callable(self, "_on_season_changed"))
	# Digging signals are owned by the mining worker and may not have landed in
	# the sim yet. Guard by name so this file parses and runs either way.
	for signal_name in ["dig_started", "dig_completed", "strata_reached"]:
		if _sim.has_signal(signal_name):
			_sim.connect(signal_name, Callable(self, "_on_" + signal_name))
	# Wildlife movement signal from WorldSystems
	if _sim.has_signal("wildlife_moved"):
		_sim.connect("wildlife_moved", Callable(self, "_on_wildlife_moved"))
	# Read-only HUD notifications. Guarded because the sim owns these signals;
	# none of these handlers mutate state.
	for toast_signal in ["era_changed", "agenda_played", "mission_completed",
			"technology_researched", "enemy_action", "building_locked"]:
		if _sim.has_signal(toast_signal):
			_sim.connect(toast_signal, Callable(self, "_on_toast_" + toast_signal))
	# Live rank changes: the director re-emits the economy's upgrade signal, so
	# every upgrade path (including one driven by a faction swap) updates art.
	if _sim.has_signal("building_upgraded"):
		_sim.connect("building_upgraded", Callable(self, "_on_building_upgraded"))
	# Contract v4: unit reclassification is a director relay, so every path
	# (Y key, dashboard or a test harness) refreshes the live inspector/art.
	if _sim.has_signal("unit_upgraded"):
		_sim.connect("unit_upgraded", Callable(self, "_on_unit_upgraded"))
	# The starting season is authored at setup time, before any signal can be
	# received; apply the palette once so the sun/overlay are never stale.
	var initial: Variant = _sim.call("get_season")
	if typeof(initial) == TYPE_DICTIONARY:
		_apply_season(initial as Dictionary, true)
	_rebind_dig_layers()


func _destroy_sim() -> void:
	if _sim != null and is_instance_valid(_sim):
		_sim.free()
	_sim = null
	_resource_snapshot = {}
	_copy_status = "No facsimiles on file."
	# A faction swap rebuilds the sim: retire the old shafts and put the surface
	# back exactly as it was before excavation view was opened.
	_excavation_visible = false
	_apply_surface_dim(false)
	_dig_nodes.clear()
	_last_yield = ""
	if _underground != null and is_instance_valid(_underground):
		_underground.visible = false
		_underground.call("clear")


func _refresh_hint() -> void:
	_hint.text = (
		"WASD / screen edges: pan   |   middle-drag: pan   |   wheel: zoom\n"
		+ "LMB: select   |   RMB: move / attack   |   SPACE: stamp   |   C: facsimile\n"
		+ "U: upgrade selected building   |   Y: reclassify selected unit   |   2: swap faction\n"
		+ "X: excavation view (LMB digs)   |   Z: depth %d (%s)\n"
		+ "Tab: Codex   |   Esc: close"
	) % [_dig_depth, _dig_layer_name(_dig_depth)]


## Key `2`: toggle between current faction and Cargo Cult (backward compat).
## Dashboard buttons call this with a specific faction_id for 5-faction swap.
func _swap_faction(faction_id: String = "") -> void:
	if faction_id.is_empty():
		# Backward compat: key `2` toggles current <-> Cargo Cult
		var next_id: String = ALT_FACTION_ID if _faction_id == FACTION_ID else FACTION_ID
		_set_faction(next_id)
	else:
		# Dashboard-driven: swap to any of the 5 factions
		_set_faction(faction_id)


## Dashboard faction buttons and key `2` share this one reset path. All visual
## and sim-owned nodes are rebuilt so the map always matches the chosen dossier.
func _set_faction(next_id: String) -> void:
	if next_id.is_empty() or next_id == _faction_id:
		return
	_faction_id = next_id
	_art_token = _art_token_for(next_id)
	_faction = _load_faction(next_id)

	_destroy_sim()
	_create_sim()

	_clear_visual_nodes()
	_spawn_units()
	_refresh_all_unit_ranks()
	_spawn_buildings()
	# Hero/boss/prop helpers are owned by another stream. Dynamic calls keep
	# this file parseable if that stream has only landed the spawn skeleton.
	call("_spawn_heroes")
	call("_spawn_boss")
	call("_spawn_props")
	_spawn_wildlife()

	# The dashboard holds the old sim reference; rebind it to the fresh one.
	_bind_dashboard()
	_hud.call("setup", _faction)
	_minimap.call("set_selected", null)
	_refresh_hint()
	if _faction.is_empty():
		_hud.call("set_status", "Faction file is blank. Requisitions unresolved; press 2 to try the other dossier.")
	else:
		var title: String = str(_faction.get("name", "Unidentified Bureaucracy"))
		_hud.call("set_status", "%s now on file. %d operatives deployed. Press C to file a facsimile, 2 to swap back." % [title, _units.size()])


## All five factions have GLB kits (Hegemony + Cargo Cult authored, three
## procedural stand-ins). The GLB loader returns null for an unknown token,
## which is exactly its designed fallback.
func _art_token_for(faction_id: String) -> String:
	if faction_id == FACTION_ID:
		return ART_FACTION_TOKEN
	if faction_id == ALT_FACTION_ID:
		return ALT_ART_FACTION_TOKEN
	if faction_id == SYNERGY_FACTION_ID:
		return SYNERGY_ART_FACTION_TOKEN
	if faction_id == AESTHETIC_FACTION_ID:
		return AESTHETIC_ART_FACTION_TOKEN
	if faction_id == REVISIONIST_FACTION_ID:
		return REVISIONIST_ART_FACTION_TOKEN
	return ""


func _on_faction_selected(faction_id: String) -> void:
	_set_faction(faction_id)


func _clear_visual_nodes() -> void:
	_selected = null
	_selected_enemy = null
	_selected_building = null
	_clear_replica_selection()
	_selected_wildlife = null
	_target_node = null
	_rival_ministry = null
	for actor in _units:
		if actor != null and is_instance_valid(actor):
			actor.free()
	_units.clear()
	for root in [_units_root, _buildings_root, _path_root, _replica_root, _wildlife_root, _heroes_root, _boss_root, _props_root]:
		var parent: Node = root as Node
		if parent == null or not is_instance_valid(parent):
			continue
		for child in parent.get_children():
			parent.remove_child(child)
			child.free()
	_building_nodes.clear()
	_wildlife_nodes.clear()
	_hero_nodes.clear()
	_boss_node = null
	_prop_nodes.clear()
	_replica_nodes.clear()
	_replica_poll_accum = 0.0
	_pending_wildlife_hunts.clear()
	# Excavation state follows the sim, so a faction swap cannot keep old shafts.
	_dig_nodes.clear()
	_dig_poll_accum = 0.0
	_last_yield = ""
	_excavation_visible = false
	_apply_surface_dim(false)
	if _underground != null and is_instance_valid(_underground):
		_underground.visible = false
		_underground.call("clear")


# --------------------------------------------------------------------------
# Frame loop — everything below is real time, driven by delta.
# --------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not _codex_visible:
		_update_camera_input(delta)
	_apply_camera(delta)
	_update_units(delta)
	_replica_poll_accum += delta
	if _replica_poll_accum >= REPLICA_POLL_INTERVAL:
		_replica_poll_accum = 0.0
		_sync_replicas()
	_dig_poll_accum += delta
	if _dig_poll_accum >= DIG_POLL_INTERVAL:
		_dig_poll_accum = 0.0
		if _excavation_visible:
			_sync_digs()
	if _minimap != null and is_instance_valid(_minimap):
		_minimap.call("invalidate")


func _update_camera_input(delta: float) -> void:
	var pan := Vector2.ZERO
	if Input.is_key_pressed(KEY_W):
		pan.y -= 1.0
	if Input.is_key_pressed(KEY_S):
		pan.y += 1.0
	if Input.is_key_pressed(KEY_A):
		pan.x -= 1.0
	if Input.is_key_pressed(KEY_D):
		pan.x += 1.0

	var viewport: Viewport = get_viewport()
	if viewport != null:
		var mouse: Vector2 = viewport.get_mouse_position()
		var screen: Vector2 = Vector2(viewport.size)
		var margin: float = 18.0
		if mouse.x < margin:
			pan.x -= 1.0
		if mouse.x > screen.x - margin:
			pan.x += 1.0
		if mouse.y < margin:
			pan.y -= 1.0
		if mouse.y > screen.y - margin:
			pan.y += 1.0

	if pan.length_squared() > 0.0:
		var speed: float = CAMERA_PAN_SPEED * (_cam_distance / CAMERA_HOME_DISTANCE)
		# Clamp delta so a tab-focus stall cannot teleport the camera.
		var step: float = minf(delta, 0.05)
		_cam_desired += Vector3(pan.x, 0.0, pan.y).normalized() * speed * step
	_cam_desired = _clamp_camera(_cam_desired)


func _apply_camera(delta: float) -> void:
	if _camera == null or not is_instance_valid(_camera):
		return
	_cam_desired = _clamp_camera(_cam_desired)
	var blend: float = 1.0 - exp(-10.0 * maxf(delta, 0.0001))
	_camera_target = _camera_target.lerp(_cam_desired, blend)
	_cam_distance = lerpf(_cam_distance, _cam_distance_desired, blend)
	var pitch: float = deg_to_rad(52.0)
	var offset := Vector3(0.0, sin(pitch), cos(pitch)) * _cam_distance
	_camera.global_position = _camera_target + offset
	_camera.look_at(_camera_target, Vector3.UP)


func _clamp_camera(point: Vector3) -> Vector3:
	var margin: float = 2.0
	point.x = clampf(point.x, _bounds.position.x - margin, _bounds.end.x + margin)
	point.z = clampf(point.z, _bounds.position.y - margin, _bounds.end.y + margin)
	point.y = 0.0
	return point


func _update_units(delta: float) -> void:
	var unit_hexes: Array[Vector2i] = []
	for actor in _units:
		if actor == null or not is_instance_valid(actor):
			continue
		unit_hexes.append(actor.coord)
		if actor.path_index >= actor.path.size():
			continue
		var next_coord: Vector2i = actor.path[actor.path_index]
		var target: Vector3 = HexMath.axial_to_world(next_coord.x, next_coord.y)
		target.y = 0.0
		var to_target: Vector3 = target - actor.position
		var remaining: float = to_target.length()
		var step: float = actor.speed * delta
		if remaining <= step or remaining < 0.001:
			actor.position = target
			actor.coord = next_coord
			actor.path_index += 1
			if _sim != null:
				_sim.call("update_unit_hex", actor.unit_id, next_coord)
		else:
			actor.position += (to_target / remaining) * step
	# Update WorldSystems with current unit positions for wildlife AI
	if _sim != null and is_instance_valid(_sim):
		var ws: Node = _sim.get_node_or_null("WorldSystems")
		if ws != null and is_instance_valid(ws):
			ws.call("update_nearby_units", unit_hexes)


# --------------------------------------------------------------------------
# Input
# --------------------------------------------------------------------------

## Use _input (not _unhandled_input) so Tab/Esc always reach us even when the
## Codex overlay has a focused LineEdit. Gameplay input is gated on _codex_visible.
func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if key.pressed and not key.echo:
			if key.keycode == KEY_TAB:
				_toggle_codex()
				get_viewport().set_input_as_handled()
				return
			if key.keycode == KEY_ESCAPE and _codex_visible:
				_toggle_codex()
				get_viewport().set_input_as_handled()
				return
			if key.keycode == KEY_SPACE and not _codex_visible:
				_stamp_pending()
				get_viewport().set_input_as_handled()
				return
			if key.keycode == KEY_2 and not _codex_visible:
				_swap_faction()
				get_viewport().set_input_as_handled()
				return
			if key.keycode == KEY_C and not _codex_visible:
				_file_facsimile()
				get_viewport().set_input_as_handled()
				return
			if key.keycode == KEY_X and not _codex_visible:
				_toggle_excavation()
				get_viewport().set_input_as_handled()
				return
			if key.keycode == KEY_Z and not _codex_visible:
				_cycle_dig_depth()
				get_viewport().set_input_as_handled()
				return
			if key.keycode == KEY_U and not _codex_visible:
				_upgrade_selected()
				get_viewport().set_input_as_handled()
				return
			if key.keycode == KEY_Y and not _codex_visible:
				_upgrade_selected_unit()
				get_viewport().set_input_as_handled()
				return
	if _codex_visible:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					if _excavation_visible:
						# In excavation view a click on a hex starts a dig; this
						# does not touch unit/enemy/replica selection paths.
						_handle_dig_click(mb.position)
					else:
						_handle_select(mb.position)
			MOUSE_BUTTON_RIGHT:
				if mb.pressed:
					_handle_move_order(mb.position)
			MOUSE_BUTTON_MIDDLE:
				_drag_active = mb.pressed
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					_cam_distance_desired = clampf(
						_cam_distance_desired - CAMERA_WHEEL_STEP, _cam_min_distance, _cam_max_distance
					)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_cam_distance_desired = clampf(
						_cam_distance_desired + CAMERA_WHEEL_STEP, _cam_min_distance, _cam_max_distance
					)
	elif event is InputEventMouseMotion:
		if _drag_active:
			var motion: InputEventMouseMotion = event as InputEventMouseMotion
			var factor: float = _cam_distance * 0.0016
			_cam_desired -= Vector3(motion.relative.x * factor, 0.0, motion.relative.y * factor)


func _raycast(screen_pos: Vector2, mask: int = 7) -> Dictionary:
	if _camera == null or not is_instance_valid(_camera):
		return {}
	var world: World3D = get_world_3d()
	if world == null:
		return {}
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	if space == null:
		return {}
	var origin: Vector3 = _camera.project_ray_origin(screen_pos)
	var direction: Vector3 = _camera.project_ray_normal(screen_pos)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 500.0)
	# 1 = tiles, 2 = units, 4 = enemy structures, 8 = replica facsimiles.
	query.collision_mask = mask
	query.collide_with_bodies = true
	query.collide_with_areas = false
	return space.intersect_ray(query)


func _handle_select(screen_pos: Vector2) -> void:
	var actor: UnitActor = null
	var enemy: Node3D = null
	var building: Node3D = null
	# Replica-first ray: facsimiles sit on the same hex as the structure they
	# imitate, so a combined ray would always hit the source body instead.
	var replica_hit: Dictionary = _raycast(screen_pos, REPLICA_COLLISION_LAYER)
	if not replica_hit.is_empty():
		var replica_collider: Object = replica_hit.get("collider", null) as Object
		if replica_collider != null and replica_collider.has_meta("is_replica"):
			var replica_node: Variant = replica_collider.get_meta("replica_node", null)
			if replica_node is Node3D:
				_select_replica(replica_node as Node3D)
				return
	var hit: Dictionary = _raycast(screen_pos)
	if not hit.is_empty():
		var collider: Object = hit.get("collider", null) as Object
		# Wildlife bodies share collision layer 2 with units, but their meta wins
		# so an animal is never silently treated as a clerk standing on its hex.
		if collider != null and collider.has_meta("is_wildlife"):
			var creature: Variant = collider.get_meta("wildlife_node", null)
			if creature is Node3D:
				_select_wildlife(creature as Node3D)
				return
		if collider != null and (
			collider.has_meta("is_enemy_target") or collider.has_meta("is_audit_target")
		):
			enemy = collider as Node3D
		elif collider != null and collider.has_meta("unit_node"):
			var candidate: Variant = collider.get_meta("unit_node")
			if candidate != null:
				actor = candidate as UnitActor
		if actor == null and enemy == null and collider != null and collider.has_meta("hex_coord"):
			var coord: Vector2i = collider.get_meta("hex_coord")
			actor = _unit_at(coord)
			# A tile with a building and no unit on it selects that building.
			if actor == null:
				building = _building_nodes.get(coord, null) as Node3D

	if enemy != null and is_instance_valid(enemy):
		_select(null)
		_selected_enemy = enemy
		_show_enemy(enemy)
		return
	if building != null and is_instance_valid(building):
		_select_building(building)
		return
	_select(actor)


func _show_enemy(enemy: Node3D) -> void:
	_clear_wildlife_highlight()
	var raw_stats: Variant = enemy.get_meta("enemy_stats", {})
	var stats: Dictionary = {}
	if typeof(raw_stats) == TYPE_DICTIONARY:
		stats = raw_stats as Dictionary
	var enemy_name: String = str(enemy.get_meta("enemy_name", "Enemy structure"))
	_hud.call("show_unit", {
		"id": str(enemy.get_meta("enemy_id", "enemy")),
		"name": enemy_name,
		"role": str(enemy.get_meta("enemy_role", "structure")),
		"stats": stats,
		"lore": str(enemy.get_meta("enemy_lore", "")),
	})
	_hud.call("set_status", "%s selected. Press C to file a facsimile." % enemy_name)


## Select a replica visual through the same HUD/copy path as a rival structure.
## `_select(null)` clears the unit, Rival Ministry and prior replica first.
func _select_replica(node: Node3D) -> void:
	_select(null)
	if node == null or not is_instance_valid(node):
		return
	_selected_replica = node
	var ring: MeshInstance3D = node.get_node_or_null("SelectionRing") as MeshInstance3D
	if ring != null:
		ring.visible = true
	_show_enemy(node)


func _clear_replica_selection() -> void:
	if _selected_replica != null and is_instance_valid(_selected_replica):
		var ring: MeshInstance3D = _selected_replica.get_node_or_null("SelectionRing") as MeshInstance3D
		if ring != null:
			ring.visible = false
	_selected_replica = null


func _select(actor: UnitActor) -> void:
	_selected_enemy = null
	_selected_building = null
	_clear_wildlife_highlight()
	_clear_replica_selection()
	if _selected != null and is_instance_valid(_selected) and _selected.ring != null:
		_selected.ring.visible = false
	_selected = actor
	if actor != null and is_instance_valid(actor):
		if actor.ring != null:
			actor.ring.visible = true
		_hud.call("show_unit", {
			"id": actor.unit_id,
			"name": actor.display_name,
			"role": actor.role,
			"stats": actor.stats,
			"lore": actor.lore,
		})
		_hud.call("set_status", "%s selected. Awaiting a properly stamped destination." % actor.display_name)
		_apply_unit_rank_label(actor)
		_refresh_unit_upgrade_hud()
	else:
		_hud.call("show_unit", {})
		_hud.call("show_unit_upgrade", {})
		_hud.call("set_status", "Selection cleared. The backlog remains.")
	if _minimap != null and is_instance_valid(_minimap):
		_minimap.call("set_selected", actor)


func _select_wildlife(node: Node3D) -> void:
	# Reuse the ordinary deselect path, then override the HUD with the creature
	# dossier. Rings on units/enemies and the minimap stay consistent.
	_select(null)
	if node == null or not is_instance_valid(node):
		return
	_selected_wildlife = node
	var ring: MeshInstance3D = node.get_node_or_null("SelectionRing") as MeshInstance3D
	if ring != null:
		ring.visible = true
	var threat: int = int(node.get_meta("wildlife_threat", 0))
	var name_text: String = str(node.get_meta("wildlife_name", "Wildlife"))
	var lore_text: String = str(node.get_meta("wildlife_behavior", ""))
	var drops: Dictionary = {}
	var raw_drops: Variant = node.get_meta("wildlife_drops", {})
	if typeof(raw_drops) == TYPE_DICTIONARY:
		drops = raw_drops as Dictionary
	if not drops.is_empty():
		var notes: Array[String] = []
		for key in drops.keys():
			notes.append("%s +%s" % [str(key), str(drops[key])])
		lore_text += (" | " if not lore_text.is_empty() else "") + "Drops: " + ", ".join(notes)
	_hud.call("show_unit", {
		"id": str(node.get_meta("wildlife_id", "wildlife")),
		"name": name_text,
		"role": "wildlife — threat %d" % threat,
		"stats": {
			"hp": threat * 10, "attack": threat * 2,
			"defense": 0, "move": 1,
		},
		"lore": lore_text,
	})
	_hud.call("set_status", "%s observed. Threat %d. Do not file a complaint." % [name_text, threat])


# --------------------------------------------------------------------------
# Building selection + upgrades (Worker H scope, contract v3)
# --------------------------------------------------------------------------

func _select_building(node: Node3D) -> void:
	# Clear unit / enemy / wildlife / replica first so the HUD never shows two
	# dossiers at once, then take over the inspector panel.
	_select(null)
	if node == null or not is_instance_valid(node):
		return
	_selected_building = node
	_refresh_building_hud()
	var label: String = str(node.get_meta("building_name", "Building"))
	_hud.call("set_status", "%s selected. Press U to requisition the next upgrade." % label)


func _refresh_building_hud() -> void:
	if _selected_building == null or not is_instance_valid(_selected_building):
		return
	var coord: Vector2i = _selected_building.get_meta("hex_coord", Vector2i.ZERO)
	var info: Dictionary = {
		"id": str(_selected_building.get_meta("building_id", "")),
		"name": str(_selected_building.get_meta("building_name", "Building")),
		"level": 0,
	}
	if _sim != null and is_instance_valid(_sim):
		if _sim.has_method("get_upgrade_level"):
			info["level"] = int(_sim.call("get_upgrade_level", coord))
		if _sim.has_method("get_next_upgrade"):
			var next_up: Variant = _sim.call("get_next_upgrade", coord)
			if typeof(next_up) == TYPE_DICTIONARY:
				var shown: Dictionary = (next_up as Dictionary).duplicate(true)
				# Discounts from earlier ranks change the real price. Show the
				# amount upgrade_building will actually spend, not the raw cost.
				if _sim.has_method("get_effective_upgrade_cost"):
					var priced: Variant = _sim.call("get_effective_upgrade_cost", coord)
					if typeof(priced) == TYPE_DICTIONARY and not (priced as Dictionary).is_empty():
						shown["cost"] = priced as Dictionary
				info["next_upgrade"] = shown
	_hud.call("show_building", info)


func _upgrade_selected() -> void:
	if _selected_building == null or not is_instance_valid(_selected_building):
		_hud.call("set_status", "No building selected. Click a structure with LMB first.")
		return
	if _sim == null or not is_instance_valid(_sim):
		_hud.call("set_status", "No requisition desk on file. Please complete Form 0.")
		return
	if not _sim.has_method("get_next_upgrade") or not _sim.has_method("upgrade_building"):
		_hud.call("set_status", "Upgrades are not on file for this bureau. Form 0 pending.")
		return

	var coord: Vector2i = _selected_building.get_meta("hex_coord", Vector2i.ZERO)
	var raw_next: Variant = _sim.call("get_next_upgrade", coord)
	if typeof(raw_next) != TYPE_DICTIONARY:
		_hud.call("set_status", "Upgrade registry returned no verdict. Filing suppressed.")
		return
	var upgrade: Dictionary = raw_next as Dictionary
	if upgrade.is_empty():
		_hud.call("set_status", "Maximum rank filed. This building is already unimprovable.")
		return
	var upgrade_id: String = str(upgrade.get("id", ""))
	if _sim.has_method("can_upgrade") and not bool(_sim.call("can_upgrade", coord, upgrade_id)):
		_hud.call("set_status", "Upgrade denied: sequence or resources insufficient.")
		return
	if not bool(_sim.call("upgrade_building", coord, upgrade_id)):
		_hud.call("set_status", "Upgrade denied. The paperwork was not stamped.")
		return

	# Present the new rank immediately — no 10 Hz tick delay for the player.
	var new_level: int = 0
	if _sim.has_method("get_upgrade_level"):
		new_level = int(_sim.call("get_upgrade_level", coord))
	var visual: Node = _selected_building.get_node_or_null("BuildingVisual")
	if visual != null and visual.has_method("set_upgrade_level"):
		visual.call("set_upgrade_level", new_level)
	var upgrade_name: String = str(upgrade.get("name", upgrade_id))
	_hud.call("set_status", "UPGRADE APPROVED: %s — rank %d/5." % [upgrade_name, new_level])
	_hud.call("push_toast", "UPGRADE APPROVED: %s" % upgrade_name)
	_refresh_building_hud()


func _on_building_upgraded(hex: Variant, _upgrade: Variant, level: Variant) -> void:
	# Any upgrade path (direct input, director-driven, or post-swap) updates the
	# live visual; the signal is connected for every freshly created sim.
	var coord: Vector2i = _as_vec2i(hex)
	var node: Node3D = _building_nodes.get(coord, null) as Node3D
	if node == null or not is_instance_valid(node):
		return
	var new_level: int = int(level)
	var visual: Node = node.get_node_or_null("BuildingVisual")
	if visual != null and visual.has_method("set_upgrade_level"):
		visual.call("set_upgrade_level", new_level)
	if node == _selected_building:
		_refresh_building_hud()
	_hud.call("set_status", "RANK FILED: %s now rank %d/5." % [
		str(node.get_meta("building_name", "building")), new_level,
	])


# --------------------------------------------------------------------------
# Unit reclassification (contract v4). Mirrors the building upgrade path but
# reads/writes the director's UnitUpgradeSystem child instead of Economy.
# --------------------------------------------------------------------------

## Key `Y`: reclassify the selected unit to its next deterministic rank.
func _upgrade_selected_unit() -> void:
	if _selected == null or not is_instance_valid(_selected):
		_hud.call("set_status", "No unit selected. Click an operative with LMB first.")
		return
	if _sim == null or not is_instance_valid(_sim):
		_hud.call("set_status", "No reclassification desk on file. Please complete Form 0.")
		return
	var upgrades: Node = _sim.get("unit_upgrades") as Node
	if upgrades == null or not is_instance_valid(upgrades) or not upgrades.has_method("upgrade_unit"):
		_hud.call("set_status", "Unit reclassification is not on file. Form 0 pending.")
		return
	var unit_id: String = _selected.unit_id
	if not bool(upgrades.call("can_upgrade", unit_id)):
		_hud.call("set_status", "Reclassification denied: rank cap or insufficient resources.")
		return
	var next_v: Variant = upgrades.call("get_next_upgrade", unit_id)
	if typeof(next_v) != TYPE_DICTIONARY:
		return
	var next_up: Dictionary = next_v as Dictionary
	if not bool(upgrades.call("upgrade_unit", unit_id)):
		_hud.call("set_status", "Reclassification denied. The paperwork was not stamped.")
		return
	var level: int = int(upgrades.call("get_level", unit_id))
	var track: String = str(upgrades.call("get_role_id_for_unit", unit_id))
	var up_name: String = str(next_up.get("name", next_up.get("id", "reclassification")))
	_hud.call("set_status", "RECLASSIFIED: %s — track %s rank %d/5." % [up_name, track, level])
	_hud.call("push_toast", "RECLASSIFIED: %s" % up_name)
	_apply_unit_rank_label(_selected)
	_refresh_unit_upgrade_hud()


## Read-only inspector feed for the HUD's compact reclassification line.
func _refresh_unit_upgrade_hud() -> void:
	if _hud == null or not is_instance_valid(_hud):
		return
	var info: Dictionary = {}
	if _selected != null and is_instance_valid(_selected) and _sim != null and is_instance_valid(_sim):
		var upgrades: Node = _sim.get("unit_upgrades") as Node
		if upgrades != null and is_instance_valid(upgrades) and upgrades.has_method("get_next_upgrade"):
			var unit_id: String = _selected.unit_id
			var next_v: Variant = upgrades.call("get_next_upgrade", unit_id)
			if typeof(next_v) == TYPE_DICTIONARY:
				var shown: Dictionary = (next_v as Dictionary).duplicate(true)
				# Show the effective price, not the authored one: discounts must
				# match the amount upgrade_unit() actually spends.
				var cost_v: Variant = upgrades.call("get_effective_cost", unit_id)
				if typeof(cost_v) == TYPE_DICTIONARY and not (cost_v as Dictionary).is_empty():
					shown["cost"] = cost_v as Dictionary
				info = {
					"unit_name": _selected.display_name,
					"role_track": str(upgrades.call("get_role_id_for_unit", unit_id)),
					"level": int(upgrades.call("get_level", unit_id)),
					"next_upgrade": shown,
				}
	_hud.call("show_unit_upgrade", info)


## Any upgrade path (Y, dashboard or test harness) refreshes the live nametag.
func _on_unit_upgraded(unit_id: String, _upgrade: Dictionary, _level: int) -> void:
	for actor in _units:
		if actor == null or not is_instance_valid(actor):
			continue
		if actor.unit_id != unit_id:
			continue
		_apply_unit_rank_label(actor)
		if actor == _selected:
			_refresh_unit_upgrade_hud()
		break


## Rank label is appended to the existing authored nametag, never replaced.
func _apply_unit_rank_label(actor: UnitActor) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	var tag: Label3D = actor.get_node_or_null("NameTag") as Label3D
	if tag == null or not is_instance_valid(tag):
		return
	var rank: int = 0
	var track: String = ""
	if _sim != null and is_instance_valid(_sim):
		var upgrades: Node = _sim.get("unit_upgrades") as Node
		if upgrades != null and is_instance_valid(upgrades):
			if upgrades.has_method("get_level"):
				rank = int(upgrades.call("get_level", actor.unit_id))
			if upgrades.has_method("get_role_id_for_unit"):
				track = str(upgrades.call("get_role_id_for_unit", actor.unit_id))
	tag.text = actor.display_name + ("  [R%d]" % rank if rank > 0 else "")
	# Distinct 3D ornament per earned rank, not just a text badge.
	actor.set_upgrade_rank(track, rank)


## Re-apply persisted ranks after (re)spawning actors — e.g. a faction swap.
func _refresh_all_unit_ranks() -> void:
	if _sim == null or not is_instance_valid(_sim):
		return
	var upgrades: Node = _sim.get("unit_upgrades") as Node
	if upgrades == null or not is_instance_valid(upgrades) or not upgrades.has_method("get_level"):
		return
	for actor in _units:
		if actor != null and is_instance_valid(actor):
			_apply_unit_rank_label(actor)


func _clear_wildlife_highlight() -> void:
	if _selected_wildlife != null and is_instance_valid(_selected_wildlife):
		var ring: MeshInstance3D = _selected_wildlife.get_node_or_null("SelectionRing") as MeshInstance3D
		if ring != null:
			ring.visible = false
	_selected_wildlife = null


func _handle_move_order(screen_pos: Vector2) -> void:
	if _selected == null or not is_instance_valid(_selected):
		_hud.call("set_status", "No unit selected. Orders cannot be issued to a vacuum.")
		return

	var goal: Vector2i = Vector2i(999999, 999999)
	var hit: Dictionary = _raycast(screen_pos)
	var hit_target: bool = false
	var hit_wildlife: bool = false
	var wildlife_node: Node3D = null
	if not hit.is_empty():
		var collider: Object = hit.get("collider", null) as Object
		if collider != null and collider.has_meta("is_audit_target"):
			hit_target = true
			goal = AUDIT_TARGET_HEX
		elif collider != null and collider.has_meta("is_wildlife"):
			hit_wildlife = true
			wildlife_node = collider.get_meta("wildlife_node")
		elif collider != null and collider.has_meta("hex_coord"):
			goal = collider.get_meta("hex_coord")
		else:
			var point: Vector3 = hit.get("position", Vector3.ZERO)
			goal = HexMath.world_to_axial(point)

	if hit_wildlife and wildlife_node != null and is_instance_valid(wildlife_node):
		_file_wildlife_attack(wildlife_node)
		return

	if hit_target or goal == AUDIT_TARGET_HEX:
		_file_attack()
		return

	if not _grid.has_tile(goal):
		_hud.call("set_status", "Destination is off the continent. Please remain on the continent.")
		return

	var start: Vector2i = HexMath.world_to_axial(_selected.position)
	if not _grid.has_tile(start):
		start = _selected.coord
	var path: Array[Vector2i] = _grid.find_path(start, goal)
	if path.is_empty():
		_hud.call("set_status", "No route found. Every corridor is under review.")
		return

	_selected.path = path
	_selected.path_index = 0 if path.size() <= 1 else 1
	_draw_path(path)
	_hud.call("set_status", "Move order accepted: %d hex(es). ETA pending approval." % maxi(0, path.size() - 1))


## Approve the oldest filed attack. Stamped attacks deal full damage; anything
## left unstamped self-resolves at half damage after one 10 Hz tick.
func _stamp_pending() -> void:
	if _sim == null:
		return
	var result: Dictionary = _sim.call("stamp") as Dictionary
	if result.is_empty():
		_hud.call("set_status", "Nothing is pending. This is suspiciously efficient.")
		return
	if bool(result.get("deferred", false)):
		_last_order = "Stamp approved but deferred to a future quarter."
	else:
		_last_order = "STAMPED. Full damage authorised: %s" % str(result.get("damage", "?"))
	_hud.call("set_status", _last_order)


func _on_resources_changed(resources: Dictionary) -> void:
	_resource_snapshot = resources.duplicate(true)
	if _hud != null and is_instance_valid(_hud):
		_hud.call("set_resources", _resource_snapshot,
			int(_sim.call("get_pending_count")) if _sim != null else 0)


func _on_pending_changed(count: int) -> void:
	if _hud != null and is_instance_valid(_hud):
		_hud.call("set_resources", _resource_snapshot, count)
	if count > 0:
		_hud.call("set_status", "%d attack(s) in Pending Review. Press SPACE to stamp." % count)


func _on_sim_tick(tick_number: int) -> void:
	if tick_number % 10 != 0 or _resource_snapshot.is_empty():
		return
	var values: Dictionary = _resource_snapshot
	_hud.call("set_status", (
		"Paperwork %d | Stamps %d | Approvals %d | Patience %d | Reality %d | Pending %d"
	) % [
		int(values.get("paperwork", 0.0)), int(values.get("stamps", 0.0)),
		int(values.get("approvals", 0.0)), int(values.get("patience", 0.0)),
		int(values.get("reality_integrity", 0.0)),
		int(_sim.call("get_pending_count")) if _sim != null else 0,
	])


## ---- Read-only HUD notifications ---------------------------------------
func _toast(message: String) -> void:
	if _hud != null and is_instance_valid(_hud):
		_hud.call("push_toast", message)


func _on_toast_era_changed(info: Dictionary) -> void:
	_toast("ERA FILED: %s" % str(info.get("name", info.get("id", "unknown"))))


func _on_toast_agenda_played(_card: Dictionary, result: Dictionary) -> void:
	var message: String = str(result.get("message", "")).strip_edges()
	_toast("AGENDA: %s" % (message if not message.is_empty() else "motion carried"))


func _on_toast_mission_completed(info: Dictionary) -> void:
	_toast("ASSIGNMENT CLOSED: %s" % str(info.get("name", info.get("id", "unknown"))))


func _on_toast_technology_researched(info: Dictionary) -> void:
	_toast("TECHNOLOGY APPROVED: %s" % str(info.get("name", info.get("id", "unknown"))))


func _on_toast_enemy_action(info: Dictionary) -> void:
	_toast("OPPOSITION: %s" % str(info.get("kind", "activity")).replace("_", " ").to_upper())


func _on_toast_building_locked(building_id: String, seconds: float) -> void:
	_toast("REQUISITION DELAYED: %s (%ds)" % [building_id, int(seconds)])


func _on_attack_released(_from, _to, damage: float) -> void:
	# Check if this attack resolved a wildlife hunt
	var to_hex: Vector2i = Vector2i.ZERO
	if _to is Vector2i:
		to_hex = _to as Vector2i
	elif typeof(_to) == TYPE_ARRAY:
		var arr: Array = _to as Array
		if arr.size() >= 2:
			to_hex = Vector2i(int(arr[0]), int(arr[1]))
	elif typeof(_to) == TYPE_DICTIONARY:
		var d: Dictionary = _to as Dictionary
		if d.has("x") and d.has("y"):
			to_hex = Vector2i(int(d["x"]), int(d["y"]))

	var hunt: Dictionary = _pending_wildlife_hunts.get(to_hex, {})
	if not hunt.is_empty():
		# Grant drops via Economy
		var drops: Dictionary = hunt.get("drops", {})
		if not drops.is_empty() and _sim != null and _sim.has_method("grant"):
			_sim.call("grant", drops)
			var notes: Array[String] = []
			for key in drops.keys():
				notes.append("%s +%s" % [str(key), str(drops[key])])
			_last_order = "Hunt successful! %s yielded: %s" % [hunt.get("name", "Wildlife"), ", ".join(notes)]
		else:
			_last_order = "Hunt successful! %s yielded nothing of value." % hunt.get("name", "Wildlife")
		# Remove the creature visual
		var creature_id: String = hunt.get("creature_id", "")
		if not creature_id.is_empty() and _wildlife_nodes.has(creature_id):
			var node: Node3D = _wildlife_nodes[creature_id] as Node3D
			if node != null and is_instance_valid(node):
				node.free()
			_wildlife_nodes.erase(creature_id)
		_pending_wildlife_hunts.erase(to_hex)
		_hud.call("set_status", _last_order)
		return

	_last_order = "Damage released: %s. The target has been notified in triplicate." % str(int(damage))
	_hud.call("set_status", _last_order)
	if _target_node != null and is_instance_valid(_target_node):
		_target_node.scale = Vector3.ONE * 1.12
		var tween := create_tween()
		tween.tween_property(_target_node, "scale", Vector3.ONE, 0.25)


## WorldSystems emits this when a creature moves to a new hex.
func _on_wildlife_moved(creature: Dictionary) -> void:
	if _wildlife_root == null or not is_instance_valid(_wildlife_root):
		return
	var id: String = str(creature.get("id", ""))
	if id.is_empty():
		return
	var node: Node3D = _wildlife_nodes.get(id, null) as Node3D
	if node == null or not is_instance_valid(node):
		return
	var old_hex: Vector2i = Vector2i.ZERO
	var raw_hex: Variant = node.get_meta("wildlife_hex", null)
	if raw_hex is Vector2i:
		old_hex = raw_hex as Vector2i
	elif typeof(raw_hex) == TYPE_ARRAY:
		var arr: Array = raw_hex as Array
		if arr.size() >= 2:
			old_hex = Vector2i(int(arr[0]), int(arr[1]))

	var new_pos: Vector3 = _wildlife_world_position(creature)
	node.position = new_pos
	# Update stored hex for hunt tracking
	var new_hex: Vector2i = _as_vec2i(creature.get("hex", Vector2i.ZERO))
	node.set_meta("wildlife_hex", new_hex)
	# Update the creature's stored biome for visual reference
	node.set_meta("wildlife_biome", str(creature.get("biome_id", "")))

	# Update pending hunt tracking if this creature was being hunted
	if _pending_wildlife_hunts.has(old_hex):
		var hunt: Dictionary = _pending_wildlife_hunts[old_hex]
		if str(hunt.get("creature_id", "")) == id:
			_pending_wildlife_hunts.erase(old_hex)
			_pending_wildlife_hunts[new_hex] = hunt


## File a facsimile (key `C`). An LMB-selected enemy structure wins; otherwise
## a selected unit files the legacy Audit Target copy. The target is a plain
## dictionary — Worker C's sim owns fidelity and delay rules.
func _file_facsimile() -> void:
	if _sim == null or not _sim.has_method("copy_target"):
		_hud.call("set_status", "No facsimile desk is on file. Please complete Form 0.")
		return

	var target: Dictionary = {}
	var source_label: String = ""
	if _selected_replica != null and is_instance_valid(_selected_replica):
		# A clicked replica is the target: copying a facsimile is the whole
		# point of the Cargo Cult doctrine (and proves the visual is useful).
		target = _enemy_target_dict(_selected_replica)
		source_label = str(target.get("name", "replica"))
	elif _selected_enemy != null and is_instance_valid(_selected_enemy):
		target = _enemy_target_dict(_selected_enemy)
		source_label = str(target.get("name", "enemy structure"))
	elif _selected != null and is_instance_valid(_selected):
		# Preserved legacy path: a selected unit copies the Audit Target.
		target = {
			"id": "audit_target",
			"role": "building",
			"stats": {"hp": 100, "attack": 8, "defense": 5, "move": 0},
			"hex": [AUDIT_TARGET_HEX.x, AUDIT_TARGET_HEX.y],
			"name": "Audit Target",
		}
		source_label = "the Audit Target"
	else:
		_hud.call("set_status", "No enemy or unit selected. A facsimile cannot be filed by a vacuum.")
		return

	var pending_id: int = int(_sim.call("copy_target", target))
	if pending_id < 0:
		_hud.call("set_status", "Facsimile desk is inactive for this faction. Please file a requisition.")
		return
	var queue_size: int = 0
	var rehearsal_ticks: int = 15
	if _sim.has_method("get_copy_queue"):
		var raw_queue: Variant = _sim.call("get_copy_queue")
		if typeof(raw_queue) == TYPE_ARRAY:
			queue_size = (raw_queue as Array).size()
			for order in (raw_queue as Array):
				if typeof(order) != TYPE_DICTIONARY:
					continue
				var entry: Dictionary = order as Dictionary
				if int(entry.get("id", -1)) != pending_id:
					continue
				var ticks: int = int(entry.get("due_tick", 0)) - int(entry.get("created_tick", 0))
				if ticks > 0:
					rehearsal_ticks = ticks
				break
	_copy_status = (
		"Facsimile #%d of %s filed. Rehearsal: %d ticks; %d pending in the copying desk."
		% [pending_id, source_label, rehearsal_ticks, queue_size]
	)
	_last_order = _copy_status
	_hud.call("set_status", _copy_status)


func _enemy_target_dict(enemy: Node3D) -> Dictionary:
	var raw_stats: Variant = enemy.get_meta("enemy_stats", {})
	var stats: Dictionary = {}
	if typeof(raw_stats) == TYPE_DICTIONARY:
		stats = (raw_stats as Dictionary).duplicate(true)
	var hex_value: Array = [0, 0]
	var raw_hex: Variant = enemy.get_meta("enemy_hex", hex_value)
	if typeof(raw_hex) == TYPE_VECTOR2I:
		var coord: Vector2i = raw_hex as Vector2i
		hex_value = [coord.x, coord.y]
	elif typeof(raw_hex) == TYPE_ARRAY and (raw_hex as Array).size() >= 2:
		hex_value = [int((raw_hex as Array)[0]), int((raw_hex as Array)[1])]
	return {
		"id": str(enemy.get_meta("enemy_id", "enemy")),
		"name": str(enemy.get_meta("enemy_name", "Enemy")),
		"role": str(enemy.get_meta("enemy_role", "building")),
		# Structures keep the legacy default; a replica of a unit copies as a
		# unit so mimicry does not misclassify it as a building.
		"is_building": bool(enemy.get_meta("enemy_is_building", true)),
		"stats": stats,
		"hex": hex_value,
	}


## Read replica state from the sim and reconcile it with cheap visual proxies.
## Throttled to REPLICA_POLL_INTERVAL so the map never touches sim state more
## than a few times a second.
func _sync_replicas() -> void:
	if _sim == null or not _sim.has_method("get_replicas"):
		return
	if _replica_root == null or not is_instance_valid(_replica_root):
		return
	var raw: Variant = _sim.call("get_replicas")
	if typeof(raw) != TYPE_ARRAY:
		return

	var seen: Dictionary = {}
	for entry in (raw as Array):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var replica: Dictionary = entry as Dictionary
		# Sim ids are strings ("replica_1"); int("replica_1") is 0, which used
		# to collapse every replica onto one visual. numeric_id is authoritative.
		var key: int = _replica_key(replica)
		if key < 0:
			continue
		seen[key] = true
		var node: Node3D = _replica_nodes.get(key, null) as Node3D
		if node == null or not is_instance_valid(node):
			node = _make_replica(replica)
			_replica_root.add_child(node)
			_replica_nodes[key] = node
		else:
			_update_replica(node, replica)

	for key in _replica_nodes.keys():
		if seen.has(key):
			continue
		var stale: Node3D = _replica_nodes[key] as Node3D
		if stale == _selected_replica:
			_clear_replica_selection()
			_hud.call("set_status", "That facsimile has left the file. Selection cleared.")
		if stale != null and is_instance_valid(stale):
			stale.free()
		_replica_nodes.erase(key)


## Stable visual key. Prefer the sim's numeric_id; older snapshots only carry
## the string id, so parse its numeric suffix as a fallback.
func _replica_key(replica: Dictionary) -> int:
	var numeric: Variant = replica.get("numeric_id", -1)
	if typeof(numeric) == TYPE_INT or typeof(numeric) == TYPE_FLOAT:
		return int(numeric)
	var id_text: String = str(replica.get("id", ""))
	if id_text.begins_with("replica_"):
		var suffix: String = id_text.substr(8)
		if suffix.is_valid_int():
			return suffix.to_int()
	return -1


func _replica_hex(replica: Dictionary) -> Vector2i:
	var hex_value: Variant = replica.get("hex", null)
	if typeof(hex_value) == TYPE_VECTOR2I:
		return hex_value as Vector2i
	if typeof(hex_value) == TYPE_ARRAY and (hex_value as Array).size() >= 2:
		return Vector2i(int((hex_value as Array)[0]), int((hex_value as Array)[1]))
	return Vector2i.ZERO


func _replica_world_position(replica: Dictionary) -> Vector3:
	var coord: Vector2i = _replica_hex(replica)
	return HexMath.axial_to_world(coord.x, coord.y)


func _make_replica(replica: Dictionary) -> Node3D:
	var root := Node3D.new()
	var key: int = _replica_key(replica)
	var id_text: String = str(replica.get("id", "replica_%d" % key))
	root.name = "REPLICA_%s" % id_text
	root.position = _replica_world_position(replica)

	# Procedural stand-in: the replica kit GLBs are not guaranteed to exist yet,
	# so a tinted box is the deterministic wave-1 visual.
	var cube := BoxMesh.new()
	cube.size = Vector3(0.54, 0.86, 0.54)
	var box := MeshInstance3D.new()
	box.name = "ReplicaBodyVisual"
	box.mesh = cube
	box.position = Vector3(0.0, 0.43, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.32, 0.82)
	mat.roughness = 0.7
	box.material_override = mat
	root.add_child(box)

	var label := Label3D.new()
	label.name = "NameTag"
	label.text = "REPLICA\n" + _replica_label(replica)
	label.font_size = 20
	label.pixel_size = 0.0038
	label.position = Vector3(0.0, 1.18, 0.0)
	root.add_child(label)

	var decoy := MeshInstance3D.new()
	decoy.name = "DecoyMarker"
	var sphere := SphereMesh.new()
	sphere.radius = 0.14
	sphere.height = 0.28
	decoy.mesh = sphere
	decoy.position = Vector3(0.0, 1.02, 0.0)
	var decoy_mat := StandardMaterial3D.new()
	decoy_mat.albedo_color = Color(1.0, 0.78, 0.22)
	decoy.material_override = decoy_mat
	decoy.visible = bool(replica.get("is_decoy", false))
	root.add_child(decoy)

	var torus := TorusMesh.new()
	torus.inner_radius = 0.40
	torus.outer_radius = 0.56
	torus.rings = 8
	torus.ring_segments = 20
	var ring := MeshInstance3D.new()
	ring.name = "SelectionRing"
	ring.mesh = torus
	ring.position = Vector3(0.0, 0.05, 0.0)
	ring.visible = false
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(1.0, 0.92, 0.35)
	ring.material_override = ring_mat
	root.add_child(ring)

	# Facsimiles get their own layer so _handle_select can ray for them first;
	# layer 4 would be occluded by the source structure on the same hex.
	var body := StaticBody3D.new()
	body.name = "ReplicaBody"
	body.collision_layer = REPLICA_COLLISION_LAYER
	body.collision_mask = 0
	_apply_replica_metas(root, body, replica)
	var shape := CylinderShape3D.new()
	shape.radius = 0.46
	shape.height = 0.95
	var colshape := CollisionShape3D.new()
	colshape.name = "ReplicaShape"
	colshape.shape = shape
	colshape.position = Vector3(0.0, shape.height * 0.5, 0.0)
	body.add_child(colshape)
	root.add_child(body)
	return root


## Root metas make snapshots inspectable; body metas are what _raycast reads.
func _apply_replica_metas(root: Node3D, body: StaticBody3D, replica: Dictionary) -> void:
	var key: int = _replica_key(replica)
	var id_text: String = str(replica.get("id", "replica_%d" % key))
	var label_text: String = _replica_label(replica)
	var role: String = str(replica.get("role", "building"))
	var lore: String = str(replica.get("lore", "A borrowed silhouette filed in triplicate."))
	var raw_stats: Variant = replica.get("stats", {})
	var stats: Dictionary = {}
	if typeof(raw_stats) == TYPE_DICTIONARY:
		stats = (raw_stats as Dictionary).duplicate(true)
	var hex_coord: Vector2i = _replica_hex(replica)
	for target in [root, body]:
		target.set_meta("replica_id", id_text)
		target.set_meta("replica_key", key)
		target.set_meta("is_replica", true)
		target.set_meta("replica_node", root)
		target.set_meta("is_enemy_target", true)
		target.set_meta("enemy_id", id_text)
		target.set_meta("enemy_name", label_text)
		target.set_meta("enemy_role", role)
		target.set_meta("enemy_stats", stats.duplicate(true))
		target.set_meta("enemy_hex", hex_coord)
		target.set_meta("enemy_lore", lore)
		target.set_meta("enemy_is_building", role == "building")
		target.set_meta("replica_source_id", str(replica.get("source_id", "")))


func _update_replica(node: Node3D, replica: Dictionary) -> void:
	node.position = _replica_world_position(replica)
	var label: Label3D = node.get_node_or_null("NameTag") as Label3D
	if label != null:
		label.text = "REPLICA\n" + _replica_label(replica)
	var decoy: MeshInstance3D = node.get_node_or_null("DecoyMarker") as MeshInstance3D
	if decoy != null:
		decoy.visible = bool(replica.get("is_decoy", false))
	var body: StaticBody3D = node.get_node_or_null("ReplicaBody") as StaticBody3D
	if body != null and is_instance_valid(body):
		# Stats/hex can shift with shrine fidelity between polls; keep the
		# copy target metas identical to the latest sim snapshot.
		_apply_replica_metas(node, body, replica)


func _replica_label(replica: Dictionary) -> String:
	var borrowed: String = str(replica.get("name", "Replica"))
	if not borrowed.ends_with("(replica)"):
		borrowed += " (replica)"
	return borrowed


# --------------------------------------------------------------------------
# Excavation / real-time digging (key X to open, Z to change depth)
# --------------------------------------------------------------------------

## Create the underground visual and a dedicated screen tint. The tint is a
## separate ColorRect rather than SeasonTint so seasonal tweens never fight it.
func _setup_excavation_view() -> void:
	_underground = UndergroundView.new()
	_underground.name = "UndergroundView"
	add_child(_underground)
	_rebind_dig_layers()
	_underground.visible = false
	var host: Control = get_node_or_null("UI/HUDRoot") as Control
	if host == null or not is_instance_valid(host):
		return
	var rect := ColorRect.new()
	rect.name = "ExcavationTint"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = Color(0.02, 0.05, 0.10, 0.56)
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.visible = false
	host.add_child(rect)
	host.move_child(rect, 0)
	_dig_overlay = rect


## (Re)load the sim's layer definitions after setup or a faction swap.
func _rebind_dig_layers() -> void:
	if _underground == null or not is_instance_valid(_underground):
		return
	var layers_v: Variant = []
	if _sim != null and _sim.has_method("get_underground_layers"):
		layers_v = _sim.call("get_underground_layers")
	if typeof(layers_v) != TYPE_ARRAY:
		layers_v = []
	_underground.call("setup", layers_v, _grid)
	_underground.call("set_visible_layer", _dig_depth)
	_underground.visible = _excavation_visible


func _toggle_excavation() -> void:
	if _underground == null or not is_instance_valid(_underground):
		_hud.call("set_status", "Excavation view is unavailable.")
		return
	_excavation_visible = not _excavation_visible
	_apply_surface_dim(_excavation_visible)
	_underground.visible = _excavation_visible
	_underground.call("set_visible_layer", _dig_depth)
	if _excavation_visible:
		_sync_digs()
		var desk: String = "" if (_sim != null and _sim.has_method("start_dig")) else " (digging desk offline)"
		_hud.call("set_status", (
			"EXCAVATION VIEW · depth %d: %s. LMB a hex to dig.%s"
		) % [_dig_depth, _dig_layer_name(_dig_depth), desk])
	else:
		_hud.call("set_status", "Surface view restored. The backlog awaits.")
	_notify_audio_context()
	_refresh_hint()


func _notify_audio_context() -> void:
	var audio: Node = get_node_or_null("/root/AudioDirector")
	if audio != null and audio.has_method("set_underground"):
		audio.call("set_underground", _excavation_visible, _dig_depth)


## Hide only the surface tile MESHES so the stacked slabs below are visible as
## a cutaway; colliders stay live so LMB raycasts still resolve to a hex. Every
## visibility flag is restored verbatim when the view closes.
func _apply_surface_dim(on: bool) -> void:
	if on:
		if not _surface_nodes.is_empty():
			return
		var tiles: Array = []
		if _grid != null and _grid.has_method("get_all_tiles"):
			tiles = _grid.call("get_all_tiles") as Array
		for tile in tiles:
			if tile == null or not is_instance_valid(tile):
				continue
			for child in (tile as Node).get_children():
				# The GLB cap is a Node3D wrapper around ImporterMeshInstance3D
				# nodes, so match every visual child and keep only the collider.
				if child is StaticBody3D:
					continue
				if child is Node3D:
					_surface_nodes.append(child)
					_surface_visibility.append((child as Node3D).visible)
					(child as Node3D).visible = false
	else:
		for i in _surface_nodes.size():
			var node: Node = _surface_nodes[i]
			if node != null and is_instance_valid(node) and node is Node3D:
				(node as Node3D).visible = _surface_visibility[i]
		_surface_nodes.clear()
		_surface_visibility.clear()
	if _dig_overlay != null and is_instance_valid(_dig_overlay):
		_dig_overlay.visible = on


func _cycle_dig_depth() -> void:
	_dig_depth = 2 if _dig_depth == 1 else 1
	if _underground != null and is_instance_valid(_underground):
		_underground.call("set_visible_layer", _dig_depth)
	_refresh_hint()
	_hud.call("set_status", "Excavation depth %d: %s. LMB a hex to dig." % [
		_dig_depth, _dig_layer_name(_dig_depth),
	])
	_notify_audio_context()


func _dig_layer_name(depth: int) -> String:
	if _underground != null and is_instance_valid(_underground) and _underground.has_method("layer_name"):
		return str(_underground.call("layer_name", depth))
	return "The Archives" if depth == 1 else "The Deep Filing"


## Same code path a real LMB click uses: raycast layer 1, read hex_coord, gate
## through can_dig(), then call start_dig() via string dispatch.
func _handle_dig_click(screen_pos: Vector2) -> void:
	if _sim == null or not _sim.has_method("start_dig"):
		_hud.call("set_status", "Digging desk is not on file. Please complete Form 0.")
		return
	var hit: Dictionary = _raycast(screen_pos, 1)
	var hex: Vector2i = Vector2i(999999, 999999)
	if not hit.is_empty():
		var collider: Object = hit.get("collider", null) as Object
		if collider != null and collider.has_meta("hex_coord"):
			hex = collider.get_meta("hex_coord")
	if _grid == null or not _grid.has_tile(hex):
		_hud.call("set_status", "That is not part of the continent. Excavation cannot proceed.")
		return
	if _sim.has_method("can_dig"):
		var gate_v: Variant = _sim.call("can_dig", hex, _dig_depth)
		if typeof(gate_v) == TYPE_DICTIONARY:
			var gate: Dictionary = gate_v as Dictionary
			if not bool(gate.get("ok", false)):
				_hud.call("set_status", "Dig refused: %s" % str(gate.get("reason", "blocked")))
				return
	var result_v: Variant = _sim.call("start_dig", hex, _dig_depth)
	if typeof(result_v) != TYPE_DICTIONARY or not bool((result_v as Dictionary).get("ok", false)):
		var reason: String = "blocked"
		if typeof(result_v) == TYPE_DICTIONARY:
			reason = str((result_v as Dictionary).get("reason", "blocked"))
		_hud.call("set_status", "Dig refused: %s" % reason)
		return
	if _underground != null and is_instance_valid(_underground):
		_underground.call("reveal", hex, _dig_depth)
		_underground.call("set_progress", hex, _dig_depth, 0.0)
		_dig_nodes[_dig_key(hex, _dig_depth)] = {
			"hex": hex, "depth": _dig_depth,
			"cell": _underground.call("get_cell", hex, _dig_depth),
		}
	_hud.call("set_status", "Digging %s at depth %d: %s" % [
		str(hex), _dig_depth, _dig_layer_name(_dig_depth),
	])


## Poll the frozen sim API every 0.2 s and reconcile stable visual proxies.
func _sync_digs() -> void:
	if _underground == null or not is_instance_valid(_underground) or _sim == null:
		return
	_underground.call("set_visible_layer", _dig_depth)
	var seen: Dictionary = {}
	if _sim.has_method("get_dig_sites"):
		var sites_v: Variant = _sim.call("get_dig_sites")
		if typeof(sites_v) == TYPE_ARRAY:
			for entry in (sites_v as Array):
				_absorb_dig_entry(entry, seen)
	# Completed shafts may drop off the active-site list; excavated records are
	# authoritative for their tunnel mouths and yield labels.
	if _sim.has_method("get_excavated"):
		var done_v: Variant = _sim.call("get_excavated")
		if typeof(done_v) == TYPE_ARRAY:
			for entry in (done_v as Array):
				_absorb_dig_entry(entry, seen)
	for key in _dig_nodes.keys():
		if seen.has(key):
			continue
		var record: Dictionary = _dig_nodes[key] as Dictionary
		_underground.call("clear_cell_state", record.get("hex", Vector2i.ZERO), int(record.get("depth", 1)))
		_dig_nodes.erase(key)


func _absorb_dig_entry(entry: Variant, seen: Dictionary) -> void:
	if typeof(entry) != TYPE_DICTIONARY:
		return
	var site: Dictionary = entry as Dictionary
	var hex: Vector2i = _dig_hex(site.get("hex", null))
	var depth: int = int(site.get("depth", 1))
	var key: String = _dig_key(hex, depth)
	seen[key] = true
	if bool(site.get("complete", false)):
		_underground.call("mark_complete", hex, depth, site.get("yield", {}))
		_last_yield = _format_yield(site.get("yield", {}))
	else:
		_underground.call("set_progress", hex, depth, float(site.get("progress", 0.0)))
	if not _dig_nodes.has(key):
		_dig_nodes[key] = {
			"hex": hex, "depth": depth,
			"cell": _underground.call("get_cell", hex, depth),
		}


func _dig_key(hex: Vector2i, depth: int) -> String:
	return "%d,%d|%d" % [hex.x, hex.y, depth]


func _dig_hex(value: Variant) -> Vector2i:
	if typeof(value) == TYPE_VECTOR2I:
		return value as Vector2i
	if typeof(value) == TYPE_DICTIONARY:
		value = (value as Dictionary).get("hex", null)
	if typeof(value) == TYPE_ARRAY and (value as Array).size() >= 2:
		return Vector2i(int((value as Array)[0]), int((value as Array)[1]))
	return Vector2i.ZERO


## The mining signals relay one Dictionary payload (site / layer). Matching the
## signature is mandatory: a 0-arg callable makes Godot log a signal-dispatch
## error on every dig, even though the rest of the view still works.
func _on_dig_started(site: Dictionary) -> void:
	var hex: Vector2i = _dig_hex(site.get("hex", null))
	var depth: int = int(site.get("depth", 1))
	var eta: float = float(site.get("duration", site.get("dig_seconds", 0.0)))
	var name_text: String = str(site.get("name", "Shaft"))
	_hud.call("set_status", "%s opened at %s · depth %d (%s). ETA %.1f s." % [
		name_text, str(hex), depth, _dig_layer_name(depth), eta,
	])


func _on_dig_completed(site: Dictionary) -> void:
	var hex: Vector2i = _dig_hex(site.get("hex", null))
	var depth: int = int(site.get("depth", 1))
	var yield_v: Variant = site.get("yield", {})
	# HUD text comes straight from the completed site's yield map, not from a
	# layer name or a later poll. The visual label is updated from it as well.
	_last_yield = _format_yield(yield_v)
	if _underground != null and is_instance_valid(_underground):
		_underground.call("mark_complete", hex, depth, yield_v)
	_sync_digs()
	_hud.call("set_status", "Excavation complete at %s: %s" % [str(hex), _last_yield])


func _on_strata_reached(layer: Dictionary) -> void:
	var layer_name: String = str(layer.get("name", "Unknown stratum"))
	var depth: int = int(layer.get("depth", 0))
	_hud.call("set_status", "Stratum reached: %s (depth %d). The org chart extends downward." % [
		layer_name, depth,
	])


## Human-readable resource deltas, e.g. "STAMPS +6" or "APPROVALS +5 · PATIENCE -3".
func _format_yield(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return str(value)
	var parts: Array[String] = []
	var map: Dictionary = value as Dictionary
	for key in map.keys():
		var amount: Variant = map[key]
		var text: String = str(amount)
		if typeof(amount) == TYPE_INT or typeof(amount) == TYPE_FLOAT:
			var number: float = float(amount)
			var whole: String = str(int(number)) if is_equal_approx(number, floorf(number)) else str(number)
			text = ("+" if number >= 0.0 else "") + whole
		parts.append("%s %s" % [str(key).to_upper(), text])
	return " · ".join(parts) if not parts.is_empty() else "nothing of value"


## File an attack into the Hegemony's Pending Review queue.
func _file_attack() -> void:
	if _sim == null:
		_hud.call("set_status", "No review queue available. Please complete Form 0.")
		return
	if _selected == null or not is_instance_valid(_selected):
		_hud.call("set_status", "No unit selected. An attack cannot be filed by a vacuum.")
		return
	var attacker: Dictionary = {
		"id": _selected.unit_id,
		"role": _selected.role,
		"stats": _selected.stats,
		"hex": [_selected.coord.x, _selected.coord.y],
	}
	var target: Dictionary = {
		"id": "audit_target", "role": "support",
		"stats": {"hp": 100}, "hex": [AUDIT_TARGET_HEX.x, AUDIT_TARGET_HEX.y],
	}
	# Sim-owned decoys are legitimate alternative targets: combat prefers one
	# deterministically, which is how a facsimile proves it is more than a skin.
	var alternatives: Array[Dictionary] = []
	if _sim.has_method("get_decoy_targets"):
		var decoys_v: Variant = _sim.call("get_decoy_targets")
		if typeof(decoys_v) == TYPE_ARRAY:
			for item in (decoys_v as Array):
				if typeof(item) == TYPE_DICTIONARY:
					alternatives.append(item as Dictionary)
	var pending_id: int = int(_sim.call("queue_attack", attacker, target, alternatives))
	_last_order = "Attack filed as #%d. Pending Review." % pending_id
	_hud.call("set_status", _last_order)


## Hunt wildlife: file a special attack that grants drops on resolution.
## Wildlife has no HP pool; the attack is a one-shot hunt action.
func _file_wildlife_attack(wildlife_node: Node3D) -> void:
	if _sim == null:
		_hud.call("set_status", "No review queue available. Please complete Form 0.")
		return
	if _selected == null or not is_instance_valid(_selected):
		_hud.call("set_status", "No unit selected. A hunt cannot be filed by a vacuum.")
		return

	var creature_id: String = str(wildlife_node.get_meta("wildlife_id", ""))
	if creature_id.is_empty():
		_hud.call("set_status", "That creature has no dossier on file.")
		return

	# Find the creature data from WorldSystems
	var raw: Variant = _sim.call("get_wildlife")
	if typeof(raw) != TYPE_ARRAY:
		_hud.call("set_status", "Wildlife records are unavailable.")
		return

	var creature: Dictionary = {}
	for entry in (raw as Array):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		if str(entry.get("id", "")) == creature_id:
			creature = entry as Dictionary
			break

	if creature.is_empty():
		_hud.call("set_status", "Creature %s not found in the registry." % creature_id)
		return

	var creature_name: String = str(creature.get("name", "Wildlife"))
	var threat: int = maxi(0, int(creature.get("threat", 0)))
	var drops: Dictionary = {}
	var raw_drops: Variant = creature.get("drops", {})
	if typeof(raw_drops) == TYPE_DICTIONARY:
		drops = (raw_drops as Dictionary).duplicate(true)

	var attacker: Dictionary = {
		"id": _selected.unit_id,
		"role": _selected.role,
		"stats": _selected.stats,
		"hex": [_selected.coord.x, _selected.coord.y],
	}
	# Wildlife target uses threat as HP proxy; combat will resolve normally.
	var target: Dictionary = {
		"id": creature_id,
		"role": "wildlife",
		"stats": {"hp": threat * 10, "defense": 0},
		"hex": [creature.get("hex", Vector2i.ZERO).x, creature.get("hex", Vector2i.ZERO).y],
		"is_wildlife": true,
		"wildlife_drops": drops,
		"wildlife_name": creature_name,
	}

	var pending_id: int = int(_sim.call("queue_attack", attacker, target, []))
	# Track this wildlife hunt for drop granting on resolution
	var target_hex: Vector2i = Vector2i(int(target["hex"][0]), int(target["hex"][1]))
	_pending_wildlife_hunts[target_hex] = {
		"creature_id": creature_id,
		"drops": drops,
		"name": creature_name,
		"pending_id": pending_id,
	}
	_last_order = "Hunt filed as #%d for %s (threat %d). Pending Review." % [pending_id, creature_name, threat]
	_hud.call("set_status", _last_order)


func _draw_path(path: Array[Vector2i]) -> void:
	for child in _path_root.get_children():
		child.queue_free()
	if path.size() < 2:
		return

	var points := PackedVector3Array()
	for i in range(1, path.size()):
		var coord: Vector2i = path[i]
		var point: Vector3 = HexMath.axial_to_world(coord.x, coord.y)
		point.y = 0.06
		points.append(point)

		var marker := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.16
		cylinder.bottom_radius = 0.16
		cylinder.height = 0.04
		cylinder.radial_segments = 12
		marker.mesh = cylinder
		marker.position = point
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.92, 0.35)
		marker.material_override = mat
		_path_root.add_child(marker)

	if points.size() >= 2:
		var line_mesh := ImmediateMesh.new()
		line_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		for point in points:
			line_mesh.surface_add_vertex(point)
		line_mesh.surface_end()
		var line_node := MeshInstance3D.new()
		line_node.mesh = line_mesh
		var line_mat := StandardMaterial3D.new()
		line_mat.albedo_color = Color(1.0, 0.84, 0.30)
		line_node.material_override = line_mat
		_path_root.add_child(line_node)


func _unit_at(coord: Vector2i) -> UnitActor:
	for actor in _units:
		if actor != null and is_instance_valid(actor) and actor.coord == coord:
			return actor
	return null


## Helper to safely extract Vector2i from variant (matches WorldSystems).
func _as_vec2i(value: Variant) -> Vector2i:
	if value is Vector2i:
		return value
	if typeof(value) == TYPE_DICTIONARY:
		var dict: Dictionary = value as Dictionary
		return Vector2i(_int_or(dict.get("x", 0), 0), _int_or(dict.get("y", 0), 0))
	if typeof(value) == TYPE_ARRAY:
		var arr: Array = value as Array
		if arr.size() >= 2:
			return Vector2i(_int_or(arr[0], 0), _int_or(arr[1], 0))
	return Vector2i.ZERO


func _int_or(value: Variant, default_value: int) -> int:
	if typeof(value) == TYPE_INT:
		return value as int
	if typeof(value) == TYPE_FLOAT:
		return int(value)
	if typeof(value) == TYPE_STRING:
		return int(str(value).to_float())
	return default_value


# --------------------------------------------------------------------------
# Spawning — all names/stats/costs come from the faction JSON.
# --------------------------------------------------------------------------

func _load_faction(faction_id: String = FACTION_ID) -> Dictionary:
	if _db == null:
		return {}
	var raw: Variant = _db.call("get_faction", faction_id)
	if typeof(raw) == TYPE_DICTIONARY:
		var faction: Dictionary = raw as Dictionary
		if not faction.is_empty():
			return faction
	return {}


func _entries_array(value: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if typeof(value) == TYPE_ARRAY:
		for entry in (value as Array):
			if typeof(entry) == TYPE_DICTIONARY:
				out.append(entry as Dictionary)
	return out


func _spawn_units() -> void:
	var definitions: Array[Dictionary] = _entries_array(_faction.get("units", []))
	if definitions.is_empty():
		return

	var by_id: Dictionary = {}
	for def in definitions:
		by_id[str(def.get("id", ""))] = def

	var spawn_ids: Array[String] = CARGO_SPAWN_IDS if _faction_id == ALT_FACTION_ID else SPAWN_IDS
	var pool: Array[Vector2i] = HexMath.spiral(Vector2i.ZERO, 2)
	var count: int = mini(spawn_ids.size(), pool.size())
	for i in count:
		var id: String = spawn_ids[i % spawn_ids.size()]
		var def: Dictionary = by_id.get(id, {}) as Dictionary
		if def == null or def.is_empty():
			def = definitions[i % definitions.size()]
		var coord: Vector2i = pool[(i + 3) % pool.size()]
		var tile: HexTile = _grid.get_tile(coord)
		if tile == null:
			continue
		var actor := UnitActor.new()
		_units_root.add_child(actor)
		actor.configure(def, tile.global_position, coord, _role_color(str(def.get("role", ""))), _art_token)
		_units.append(actor)
		if _sim != null:
			_sim.call("register_unit", {
				"id": actor.unit_id, "role": actor.role, "stats": actor.stats, "hex": [coord.x, coord.y],
			})


func _spawn_buildings() -> void:
	var definitions: Array[Dictionary] = _entries_array(_faction.get("buildings", []))
	var by_id: Dictionary = {}
	for def in definitions:
		by_id[str(def.get("id", ""))] = def

	if not definitions.is_empty():
		# The two authored factions keep their verified placement lists. The
		# three later factions have their own blueprint IDs, so derive theirs
		# from the dossier's buildings in authored order — otherwise they would
		# spawn only the audit target and rival ministry.
		var building_ids: Array[String] = []
		if _faction_id == ALT_FACTION_ID:
			building_ids = CARGO_BUILDING_IDS
		elif _faction_id == FACTION_ID:
			building_ids = BUILDING_IDS
		else:
			for def in definitions:
				building_ids.append(str(def.get("id", "")))
		for i in building_ids.size():
			var def: Dictionary = by_id.get(building_ids[i], {}) as Dictionary
			if def == null or def.is_empty():
				continue
			var coord: Vector2i = BUILDING_HEXES[i % BUILDING_HEXES.size()]
			var tile: HexTile = _grid.get_tile(coord)
			if tile == null:
				continue
			if _sim != null and not bool(_sim.call("place_building", building_ids[i], coord)):
				_hud.call("set_status", "Construction of %s returned to sender." % building_ids[i])
				continue
			_buildings_root.add_child(_make_building(def, tile.global_position, coord))

	_spawn_audit_target()
	_spawn_rival_ministry()


## Spawn the two faction heroes from data. Heroes are placed near the starting
## cluster on dedicated hexes so they are visible but not in the way.
func _spawn_heroes() -> void:
	if _heroes_root == null or not is_instance_valid(_heroes_root):
		return
	for node in _hero_nodes.values():
		var stale: Node3D = node as Node3D
		if stale != null and is_instance_valid(stale):
			stale.free()
	_hero_nodes.clear()

	var hero_defs: Array[Dictionary] = _entries_array(_faction.get("heroes", []))
	if hero_defs.is_empty():
		return

	# Two fixed positions near the starting cluster for the two heroes.
	var hero_hexes: Array[Vector2i] = [Vector2i(-4, -3), Vector2i(4, -3)]
	for i in hero_defs.size():
		if i >= hero_hexes.size():
			break
		var def: Dictionary = hero_defs[i]
		var hero_id: String = str(def.get("id", "hero"))
		var coord: Vector2i = hero_hexes[i]
		var tile: HexTile = _grid.get_tile(coord)
		if tile == null:
			continue
		var root: Node3D = call("_make_hero", def, tile.global_position) as Node3D
		if root == null or not is_instance_valid(root):
			continue
		root.name = "HERO_" + hero_id
		_heroes_root.add_child(root)
		_hero_nodes[hero_id] = root


## Spawn the faction boss. One per faction, placed at a distinctive location.
func _spawn_boss() -> void:
	if _boss_root == null or not is_instance_valid(_boss_root):
		return
	if _boss_node != null and is_instance_valid(_boss_node):
		_boss_node.free()
	_boss_node = null

	var boss_id: String = BOSS_IDS.get(_faction_id, "")
	if boss_id.is_empty():
		return

	var coord: Vector2i = Vector2i(0, -6) # Far enough to be noticeable
	var tile: HexTile = _grid.get_tile(coord)
	if tile == null:
		return
	var spawned: Variant = call("_make_boss", boss_id, tile.global_position)
	if not (spawned is Node3D):
		return
	_boss_node = spawned as Node3D
	_boss_root.add_child(_boss_node)


## Spawn decorative props for the faction. Five per faction, scattered around
## the starting cluster for visual flavor.
func _spawn_props() -> void:
	if _props_root == null or not is_instance_valid(_props_root):
		return
	for node in _prop_nodes.values():
		var stale: Node3D = node as Node3D
		if stale != null and is_instance_valid(stale):
			stale.free()
	_prop_nodes.clear()

	var prop_ids_raw: Variant = PROP_IDS.get(_faction_id, [])
	var prop_ids: Array[String] = []
	if typeof(prop_ids_raw) == TYPE_ARRAY:
		for p in (prop_ids_raw as Array):
			prop_ids.append(str(p))
	if prop_ids.is_empty():
		return

	# Scatter props around the starting cluster in a small spiral.
	var prop_hexes: Array[Vector2i] = HexMath.spiral(Vector2i.ZERO, 3)
	var count: int = mini(prop_ids.size(), prop_hexes.size())
	for i in count:
		var prop_id: String = prop_ids[i]
		var coord: Vector2i = prop_hexes[i]
		var tile: HexTile = _grid.get_tile(coord)
		if tile == null:
			continue
		var root: Node3D = call("_make_prop", prop_id, tile.global_position) as Node3D
		if root == null or not is_instance_valid(root):
			continue
		root.name = "PROP_" + prop_id
		_props_root.add_child(root)
		_prop_nodes[prop_id] = root


## One visual per creature from the sim's WorldSystems snapshot. Creatures are
## rebuilt on a faction swap because the sim re-plants them with its new seed.
func _spawn_wildlife() -> void:
	if _wildlife_root == null or not is_instance_valid(_wildlife_root):
		return
	for node in _wildlife_nodes.values():
		var stale: Node3D = node as Node3D
		if stale != null and is_instance_valid(stale):
			stale.free()
	_wildlife_nodes.clear()
	_selected_wildlife = null
	if _sim == null or not _sim.has_method("get_wildlife"):
		return
	var raw: Variant = _sim.call("get_wildlife")
	if typeof(raw) != TYPE_ARRAY:
		return

	for entry in (raw as Array):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var creature: Dictionary = entry as Dictionary
		var id: String = str(creature.get("id", "wildlife"))
		var node: Node3D = _make_wildlife(creature)
		node.name = "WILD_" + id
		_wildlife_root.add_child(node)
		_wildlife_nodes[id] = node


func _make_wildlife(creature: Dictionary) -> Node3D:
	var root := Node3D.new()
	var id: String = str(creature.get("id", "wildlife"))
	var source_id: String = str(creature.get("source_id", ""))
	var creature_name: String = str(creature.get("name", id))
	var threat: int = maxi(0, int(creature.get("threat", 0)))
	var behavior: String = str(creature.get("behavior", ""))
	var tone: String = str(creature.get("tone", ""))
	var drops: Dictionary = {}
	var raw_drops: Variant = creature.get("drops", {})
	if typeof(raw_drops) == TYPE_DICTIONARY:
		drops = (raw_drops as Dictionary).duplicate(true)

	root.position = _wildlife_world_position(creature)
	# Authored wildlife ids (source_id) name the GLBs, e.g. WILD_ink_slug_01.
	# The per-spawn id is only a serial ("wildlife_3"), so try it as a fallback.
	# A missing kit degrades to a procedural marker instead of crashing.
	var art_id: String = source_id if not source_id.is_empty() else id
	var width: float = clampf(0.5 + 0.05 * float(threat), 0.5, 1.2)

	# Deterministic variant selection per spawn: use hex coord + map_seed.
	# Two variants exist per creature (_01, _02). Hash picks one reproducibly.
	var hex_value: Variant = creature.get("hex", Vector2i.ZERO)
	var hx: int = 0
	var hy: int = 0
	if typeof(hex_value) == TYPE_VECTOR2I:
		var coord: Vector2i = hex_value as Vector2i
		hx = coord.x
		hy = coord.y
	elif typeof(hex_value) == TYPE_ARRAY and (hex_value as Array).size() >= 2:
		hx = int((hex_value as Array)[0])
		hy = int((hex_value as Array)[1])
	var variant: int = posmod((hx * 73856093) ^ (hy * 19349663) ^ (map_seed * 83492791), 2) + 1

	var model: Node3D = GLBAssets.scaled_model("WILD_%s_%02d.glb" % [art_id, variant], width, "wildlife")
	var top_y: float = 0.6
	# Fallback to _01 if the selected variant is missing, then try id fallback.
	if model == null:
		model = GLBAssets.scaled_model("WILD_%s_01.glb" % art_id, width, "wildlife")
	if model == null and id != art_id:
		model = GLBAssets.scaled_model("WILD_%s_01.glb" % id, width, "wildlife")
	if model != null:
		model.name = "WildlifeArt"
		root.add_child(model)
		top_y = GLBAssets.model_top(model)
	else:
		var body_mesh := SphereMesh.new()
		body_mesh.radius = width * 0.45
		body_mesh.height = width * 0.9
		var marker := MeshInstance3D.new()
		marker.name = "WildlifeFallback"
		marker.mesh = body_mesh
		marker.position = Vector3(0.0, width * 0.45, 0.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = _tone_color(tone, threat)
		mat.roughness = 0.7
		marker.material_override = mat
		root.add_child(marker)

	var label := Label3D.new()
	label.name = "NameTag"
	label.text = "%s  [T%d]" % [creature_name, threat]
	label.font_size = 18
	label.pixel_size = 0.0035
	label.position = Vector3(0.0, top_y + 0.22, 0.0)
	root.add_child(label)

	var torus := TorusMesh.new()
	torus.inner_radius = 0.38
	torus.outer_radius = 0.50
	torus.rings = 8
	torus.ring_segments = 20
	var ring := MeshInstance3D.new()
	ring.name = "SelectionRing"
	ring.mesh = torus
	ring.position = Vector3(0.0, 0.05, 0.0)
	ring.visible = false
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.42, 1.0, 0.72)
	ring.material_override = ring_mat
	root.add_child(ring)

	root.set_meta("is_wildlife", true)
	root.set_meta("wildlife_id", id)
	root.set_meta("wildlife_name", creature_name)
	root.set_meta("wildlife_threat", threat)
	root.set_meta("wildlife_behavior", behavior)
	root.set_meta("wildlife_tone", tone)
	root.set_meta("wildlife_drops", drops)
	root.set_meta("wildlife_hex", _as_vec2i(creature.get("hex", Vector2i.ZERO)))

	var body := StaticBody3D.new()
	body.name = "WildlifeBody"
	body.collision_layer = 2
	body.collision_mask = 0
	body.set_meta("is_wildlife", true)
	body.set_meta("wildlife_id", id)
	body.set_meta("wildlife_name", creature_name)
	body.set_meta("wildlife_threat", threat)
	body.set_meta("wildlife_node", root)
	var shape := CylinderShape3D.new()
	shape.radius = maxf(0.36, width * 0.4)
	shape.height = maxf(0.8, top_y)
	var colshape := CollisionShape3D.new()
	colshape.name = "WildlifeShape"
	colshape.shape = shape
	colshape.position = Vector3(0.0, shape.height * 0.5, 0.0)
	body.add_child(colshape)
	root.add_child(body)
	return root


func _wildlife_world_position(creature: Dictionary) -> Vector3:
	var hex_value: Variant = creature.get("hex", Vector2i.ZERO)
	if typeof(hex_value) == TYPE_VECTOR2I:
		var coord: Vector2i = hex_value as Vector2i
		return HexMath.axial_to_world(coord.x, coord.y)
	if typeof(hex_value) == TYPE_ARRAY and (hex_value as Array).size() >= 2:
		return HexMath.axial_to_world(
			int((hex_value as Array)[0]), int((hex_value as Array)[1])
		)
	return Vector3.ZERO


func _tone_color(tone: String, threat: int) -> Color:
	match tone:
		"slapstick":
			return Color(0.95, 0.72, 0.26)
		"surreal":
			return Color(0.70, 0.42, 0.92)
		_:
			return Color(0.36, 0.68 + 0.02 * float(mini(threat, 8)), 0.54)


## A harmless stationary target so Pending Review can be demonstrated live.
func _spawn_audit_target() -> void:
	var tile: HexTile = _grid.get_tile(AUDIT_TARGET_HEX)
	if tile == null:
		return
	var root := Node3D.new()
	root.name = "AuditTarget"
	root.position = tile.global_position
	root.set_meta("is_audit_target", true)
	root.set_meta("enemy_id", "audit_target")
	root.set_meta("enemy_name", "Audit Target")
	root.set_meta("enemy_role", "building")
	root.set_meta("enemy_stats", {
		"hp": 100, "attack": 8, "defense": 5, "move": 0,
	})
	root.set_meta("enemy_hex", AUDIT_TARGET_HEX)

	var cube := BoxMesh.new()
	cube.size = Vector3(0.7, 0.9, 0.7)
	var box := MeshInstance3D.new()
	box.mesh = cube
	box.position = Vector3(0.0, 0.45, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.35, 0.72, 0.68)
	root.add_child(box)

	var label := Label3D.new()
	label.text = "AUDIT TARGET\n(right-click to file)"
	label.font_size = 20
	label.pixel_size = 0.0035
	label.position = Vector3(0.0, 1.35, 0.0)
	root.add_child(label)

	var body := StaticBody3D.new()
	body.collision_layer = 4
	body.collision_mask = 0
	body.set_meta("is_audit_target", true)
	body.set_meta("enemy_id", "audit_target")
	body.set_meta("enemy_name", "Audit Target")
	body.set_meta("enemy_role", "building")
	body.set_meta("enemy_stats", {
		"hp": 100, "attack": 8, "defense": 5, "move": 0,
	})
	body.set_meta("enemy_hex", AUDIT_TARGET_HEX)
	var shape := CylinderShape3D.new()
	shape.radius = 0.5
	shape.height = 1.0
	var colshape := CollisionShape3D.new()
	colshape.shape = shape
	colshape.position = Vector3(0.0, 0.5, 0.0)
	body.add_child(colshape)
	root.add_child(body)

	_buildings_root.add_child(root)
	_target_node = root


## A hostile, taller red/ochre structure on the far side of the continent.
## It is a real selectable enemy: LMB selects it, C files a facsimile of it.
func _spawn_rival_ministry() -> void:
	var coord: Vector2i = Vector2i.ZERO
	var tile: HexTile = null
	for candidate in RIVAL_MINISTRY_HEX_CANDIDATES:
		var candidate_tile: HexTile = _grid.get_tile(candidate)
		if candidate_tile != null:
			coord = candidate
			tile = candidate_tile
			break
	if tile == null:
		return
	_rival_hex = coord

	var root := Node3D.new()
	root.name = "RivalMinistry"
	root.position = tile.global_position
	root.set_meta("is_enemy_target", true)
	root.set_meta("enemy_id", RIVAL_MINISTRY_ID)
	root.set_meta("enemy_name", RIVAL_MINISTRY_NAME)
	root.set_meta("enemy_role", "building")
	root.set_meta("enemy_stats", RIVAL_MINISTRY_STATS)
	root.set_meta("enemy_hex", coord)
	root.set_meta("enemy_lore", "A ministry of a rival bureaucracy, observed at a safe distance and filed for reproduction.")

	var cube := BoxMesh.new()
	cube.size = Vector3(0.92, 1.55, 0.92)
	var box := MeshInstance3D.new()
	box.name = "HostileStructure"
	box.mesh = cube
	box.position = Vector3(0.0, 0.775, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.66, 0.24, 0.12)
	mat.roughness = 0.78
	box.material_override = mat
	root.add_child(box)

	# Ochre crown makes the silhouette taller and distinct from the Audit Target.
	var crown := BoxMesh.new()
	crown.size = Vector3(0.56, 0.38, 0.56)
	var crown_box := MeshInstance3D.new()
	crown_box.name = "HostileCrown"
	crown_box.mesh = crown
	crown_box.position = Vector3(0.0, 1.74, 0.0)
	var crown_mat := StandardMaterial3D.new()
	crown_mat.albedo_color = Color(0.86, 0.52, 0.18)
	crown_mat.roughness = 0.7
	crown_box.material_override = crown_mat
	root.add_child(crown_box)

	var label := Label3D.new()
	label.name = "NameTag"
	label.text = RIVAL_MINISTRY_LABEL
	label.font_size = 18
	label.pixel_size = 0.0035
	label.position = Vector3(0.0, 2.28, 0.0)
	root.add_child(label)

	var body := StaticBody3D.new()
	body.name = "RivalBody"
	body.collision_layer = 4
	body.collision_mask = 0
	body.set_meta("is_enemy_target", true)
	body.set_meta("enemy_id", RIVAL_MINISTRY_ID)
	body.set_meta("enemy_name", RIVAL_MINISTRY_NAME)
	body.set_meta("enemy_role", "building")
	body.set_meta("enemy_stats", RIVAL_MINISTRY_STATS)
	body.set_meta("enemy_hex", coord)
	body.set_meta("enemy_lore", str(root.get_meta("enemy_lore", "")))
	var shape := CylinderShape3D.new()
	shape.radius = 0.62
	shape.height = 1.95
	var colshape := CollisionShape3D.new()
	colshape.shape = shape
	colshape.position = Vector3(0.0, 0.975, 0.0)
	body.add_child(colshape)
	root.add_child(body)

	_buildings_root.add_child(root)
	_rival_ministry = root


func _make_building(def: Dictionary, at: Vector3, coord: Vector2i = Vector2i.ZERO) -> Node3D:
	var root := Node3D.new()
	var building_id: String = str(def.get("id", "building"))
	var building_name: String = str(def.get("name", "Building"))
	root.name = "BLD_" + building_id
	root.position = at

	# Presentation is owned by BuildingVisual: it prefers this faction's own
	# BLD GLB as the base, stacks the faction-tinted rank ornament and a small
	# RANK n/5 badge, and degrades to procedural meshes when a kit GLB is absent.
	var visual: Node3D = BuildingVisual.new()
	visual.name = "BuildingVisual"
	root.add_child(visual)
	visual.setup(building_id, _art_token)
	var start_level: int = 0
	if _sim != null and is_instance_valid(_sim) and _sim.has_method("get_upgrade_level"):
		start_level = int(_sim.call("get_upgrade_level", coord))
	visual.set_upgrade_level(start_level)
	var top_y: float = float(visual.call("visual_top"))

	var label := Label3D.new()
	label.name = "NameTag"
	label.text = building_name
	label.font_size = 24
	label.pixel_size = 0.004
	label.position = Vector3(0.0, top_y + 0.3, 0.0)
	root.add_child(label)

	root.set_meta("building_id", building_id)
	root.set_meta("building_name", building_name)
	root.set_meta("building_node", root)
	root.set_meta("hex_coord", coord)
	_building_nodes[coord] = root
	return root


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


## Create a hero visual from faction data. Uses the HERO_ GLB if available,
## falls back to a tinted procedural capsule.
func _make_hero(def: Dictionary, at: Vector3) -> Node3D:
	var root := Node3D.new()
	var hero_id: String = str(def.get("id", "hero"))
	root.name = "HERO_" + hero_id
	root.position = at

	var hero_name: String = str(def.get("name", hero_id))
	var tone: String = str(def.get("tone", "deadpan"))

	# Hero GLB filename: HERO_<faction_token>_<hero_id>_01.glb
	var model: Node3D = GLBAssets.scaled_model(
		"HERO_%s_%s_01.glb" % [_art_token, hero_id], 0.9, _art_token
	)
	var top_y: float = 1.2
	if model != null:
		model.name = "HeroArt"
		root.add_child(model)
		top_y = GLBAssets.model_top(model)
	else:
		# Fallback: tall capsule with faction tint
		var capsule := CapsuleMesh.new()
		# Godot 4 CapsuleMesh exposes radius + height (not mid_height/top_radius).
		capsule.radius = 0.28
		capsule.height = 1.36
		var mesh := MeshInstance3D.new()
		mesh.name = "HeroFallback"
		mesh.mesh = capsule
		mesh.position = Vector3(0.0, 0.9, 0.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = _tone_color(tone, 3)
		mat.roughness = 0.6
		mesh.material_override = mat
		root.add_child(mesh)

	var label := Label3D.new()
	label.name = "NameTag"
	label.text = "%s\n%s" % [hero_name, str(def.get("title", ""))]
	label.font_size = 22
	label.pixel_size = 0.0035
	label.position = Vector3(0.0, top_y + 0.25, 0.0)
	root.add_child(label)

	# Selection ring
	var torus := TorusMesh.new()
	torus.inner_radius = 0.55
	torus.outer_radius = 0.70
	torus.rings = 8
	torus.ring_segments = 24
	var ring := MeshInstance3D.new()
	ring.name = "SelectionRing"
	ring.mesh = torus
	ring.position = Vector3(0.0, 0.05, 0.0)
	ring.visible = false
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(1.0, 0.92, 0.35)
	ring.material_override = ring_mat
	root.add_child(ring)

	# Meta for selection/inspection
	root.set_meta("hero_id", hero_id)
	root.set_meta("hero_name", hero_name)
	root.set_meta("hero_title", str(def.get("title", "")))
	root.set_meta("hero_lore", str(def.get("lore", "")))
	root.set_meta("hero_tone", tone)

	# Collider
	var body := StaticBody3D.new()
	body.name = "HeroBody"
	body.collision_layer = 2
	body.collision_mask = 0
	body.set_meta("hero_node", root)
	var shape := CylinderShape3D.new()
	shape.radius = 0.45
	shape.height = maxf(1.2, top_y)
	var colshape := CollisionShape3D.new()
	colshape.name = "HeroShape"
	colshape.shape = shape
	colshape.position = Vector3(0.0, shape.height * 0.5, 0.0)
	body.add_child(colshape)
	root.add_child(body)
	return root


## Create the faction boss visual. Uses the BOSS_ GLB if available,
## falls back to a large procedural monolith.
func _make_boss(boss_id: String, at: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "BOSS_" + boss_id
	root.position = at

	# Boss GLB filename: BOSS_<boss_id>_01.glb (no faction token in filename)
	var model: Node3D = GLBAssets.scaled_model(
		"BOSS_%s_01.glb" % boss_id, 1.8, _art_token
	)
	var top_y: float = 2.2
	if model != null:
		model.name = "BossArt"
		root.add_child(model)
		top_y = GLBAssets.model_top(model)
	else:
		# Fallback: large monolith
		var cube := BoxMesh.new()
		cube.size = Vector3(1.2, 2.2, 1.2)
		var box := MeshInstance3D.new()
		box.name = "BossFallback"
		box.mesh = cube
		box.position = Vector3(0.0, 1.1, 0.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.45, 0.12, 0.12)
		mat.roughness = 0.75
		box.material_override = mat
		root.add_child(box)

	var label := Label3D.new()
	label.name = "NameTag"
	label.text = "BOSS: %s" % boss_id.replace("_", " ").capitalize()
	label.font_size = 28
	label.pixel_size = 0.004
	label.position = Vector3(0.0, top_y + 0.35, 0.0)
	root.add_child(label)

	# Selection ring (larger)
	var torus := TorusMesh.new()
	torus.inner_radius = 1.1
	torus.outer_radius = 1.35
	torus.rings = 10
	torus.ring_segments = 32
	var ring := MeshInstance3D.new()
	ring.name = "SelectionRing"
	ring.mesh = torus
	ring.position = Vector3(0.0, 0.05, 0.0)
	ring.visible = false
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(1.0, 0.4, 0.2)
	ring.material_override = ring_mat
	root.add_child(ring)

	# Meta for selection/inspection (treat as enemy target)
	root.set_meta("is_enemy_target", true)
	root.set_meta("enemy_id", "boss_" + boss_id)
	root.set_meta("enemy_name", "The %s" % boss_id.replace("_", " ").capitalize())
	root.set_meta("enemy_role", "boss")
	root.set_meta("enemy_stats", {"hp": 500, "attack": 25, "defense": 20, "move": 0})
	root.set_meta("enemy_hex", Vector2i(0, -6))
	root.set_meta("enemy_lore", "The apex of the bureaucracy. Defeat it to file Form 0.")

	# Collider
	var body := StaticBody3D.new()
	body.name = "BossBody"
	body.collision_layer = 4
	body.collision_mask = 0
	body.set_meta("is_enemy_target", true)
	body.set_meta("enemy_id", "boss_" + boss_id)
	body.set_meta("enemy_name", "The %s" % boss_id.replace("_", " ").capitalize())
	body.set_meta("enemy_role", "boss")
	body.set_meta("enemy_stats", {"hp": 500, "attack": 25, "defense": 20, "move": 0})
	body.set_meta("enemy_hex", Vector2i(0, -6))
	var shape := CylinderShape3D.new()
	shape.radius = 0.85
	shape.height = maxf(1.8, top_y)
	var colshape := CollisionShape3D.new()
	colshape.name = "BossShape"
	colshape.shape = shape
	colshape.position = Vector3(0.0, shape.height * 0.5, 0.0)
	body.add_child(colshape)
	root.add_child(body)
	return root


## Create a decorative prop visual. Uses the PROP_ GLB if available,
## falls back to a small procedural box.
func _make_prop(prop_id: String, at: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "PROP_" + prop_id
	root.position = at

	# Prop GLB filename: PROP_<prop_id>_01.glb (Hegemony) or PROP_cc_<prop_id>_01.glb (Cargo Cult)
	var prop_filename: String
	if _faction_id == ALT_FACTION_ID:
		prop_filename = "PROP_cc_%s_01.glb" % prop_id
	else:
		prop_filename = "PROP_%s_01.glb" % prop_id

	var model: Node3D = GLBAssets.scaled_model(prop_filename, 0.35, _art_token)
	var top_y: float = 0.35
	if model != null:
		model.name = "PropArt"
		root.add_child(model)
		top_y = GLBAssets.model_top(model)
	else:
		# Fallback: small box
		var cube := BoxMesh.new()
		cube.size = Vector3(0.3, 0.35, 0.3)
		var box := MeshInstance3D.new()
		box.name = "PropFallback"
		box.mesh = cube
		box.position = Vector3(0.0, 0.175, 0.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.5, 0.4, 0.3)
		mat.roughness = 0.8
		box.material_override = mat
		root.add_child(box)

	var label := Label3D.new()
	label.name = "NameTag"
	label.text = prop_id.replace("_", " ").capitalize()
	label.font_size = 14
	label.pixel_size = 0.0025
	label.position = Vector3(0.0, top_y + 0.15, 0.0)
	root.add_child(label)

	root.set_meta("prop_id", prop_id)
	return root


# --------------------------------------------------------------------------
# Season ambience — reversible, deliberately subtle so HUD text stays legible.
# --------------------------------------------------------------------------

func _on_season_changed(season: Dictionary) -> void:
	_apply_season(season, false)


func _apply_season(season: Dictionary, instant: bool) -> void:
	var palette: Dictionary = {}
	var raw_palette: Variant = season.get("visual_palette", null)
	if typeof(raw_palette) == TYPE_DICTIONARY:
		palette = raw_palette as Dictionary
	# Authored seasons carry ground/accent/sky; fallbacks may only have
	# ground/accent/hazard. Missing keys must never black out the continent.
	var sky: Color = _html_color(
		palette.get("sky", palette.get("accent", palette.get("ground", "#FFFFFF"))),
		Color.WHITE
	)
	var accent: Color = _html_color(
		palette.get("accent", palette.get("sky", "#FFFFFF")), Color.WHITE
	)
	var sun_target: Color = _sun_base_color.lerp(sky, 0.25)
	sun_target.a = 1.0
	var overlay_target: Color = Color(accent.r, accent.g, accent.b, 0.05)
	# Pull the season's sky into a muted dusk range so a bright palette cannot
	# wash out the depth fog against the dark backdrop.
	var fog_target: Color = sky.lerp(Color(0.42, 0.38, 0.32, 1.0), 0.45).darkened(0.12)

	# Accessibility: prefers-reduced-motion → instant transition
	var reduced_motion: bool = CodexThemeScript.use_reduced_motion()
	if instant or reduced_motion:
		if _sun != null and is_instance_valid(_sun):
			_sun.light_color = sun_target
		_ensure_season_overlay()
		if _season_overlay != null and is_instance_valid(_season_overlay):
			_season_overlay.color = overlay_target
		if _environment != null:
			_environment.fog_light_color = fog_target
		if _season_tween != null and _season_tween.is_valid():
			_season_tween.kill()
		return

	if _season_tween != null and _season_tween.is_valid():
		_season_tween.kill()
	_season_tween = create_tween().set_parallel(true)
	if _sun != null and is_instance_valid(_sun):
		_season_tween.tween_property(_sun, "light_color", sun_target, 1.2).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SPRING)
	_ensure_season_overlay()
	if _season_overlay != null and is_instance_valid(_season_overlay):
		_season_tween.tween_property(_season_overlay, "color", overlay_target, 1.2).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SPRING)
	if _environment != null:
		_season_tween.tween_property(_environment, "fog_light_color", fog_target, 1.2).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SPRING)


func _ensure_season_overlay() -> void:
	if _season_overlay != null and is_instance_valid(_season_overlay):
		return
	var host: Control = get_node_or_null("UI/HUDRoot") as Control
	if host == null or not is_instance_valid(host):
		return
	var rect := ColorRect.new()
	rect.name = "SeasonTint"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = Color(1.0, 1.0, 1.0, 0.0)
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(rect)
	# First child = drawn beneath Hint / Minimap / HUD, so text is untinted.
	host.move_child(rect, 0)
	_season_overlay = rect


func _html_color(value: Variant, fallback: Color) -> Color:
	var text: String = str(value).strip_edges()
	if not text.begins_with("#") or not _is_hex_color(text.substr(1)):
		return fallback
	return Color.html(text)


func _is_hex_color(hex: String) -> bool:
	if hex.length() != 3 and hex.length() != 4 and hex.length() != 6 and hex.length() != 8:
		return false
	for i in hex.length():
		var c: String = hex[i]
		if not (("0" <= c and c <= "9") or ("a" <= c and c <= "f") or ("A" <= c and c <= "F")):
			return false
	return true


# --------------------------------------------------------------------------
# Dashboard — instanced from code so a missing/partial UI cannot break the map.
# --------------------------------------------------------------------------

func _instance_dashboard() -> void:
	if not FileAccess.file_exists("res://ui/dashboard.tscn"):
		return
	var packed := load("res://ui/dashboard.tscn") as PackedScene
	if packed == null:
		return
	var instance: Node = packed.instantiate()
	if instance == null:
		return
	var host: Node = get_node_or_null("UI/HUDRoot")
	if not (instance is Control) or host == null or not is_instance_valid(host):
		instance.free()
		return
	host.add_child(instance)
	_dashboard = instance as Control
	# The authored panel starts at y=8 and would sit on top of the minimap.
	# Placement belongs to the host scene, so shift only this instance down.
	_dashboard.offset_top = 205.0
	# Use the full height left below the minimap; the panel's ScrollContainer
	# handles the overflow, and the title tells the player to scroll.
	_dashboard.offset_bottom = 640.0
	_bind_dashboard()


func _bind_dashboard() -> void:
	if _dashboard == null or not is_instance_valid(_dashboard):
		return
	if _dashboard.has_method("setup") and _sim != null and is_instance_valid(_sim):
		_dashboard.call("setup", _sim)
	if _dashboard.has_signal("faction_selected") and not _dashboard.is_connected(
		"faction_selected", Callable(self, "_on_faction_selected")
	):
		_dashboard.connect("faction_selected", Callable(self, "_on_faction_selected"))


# --------------------------------------------------------------------------
# Codex overlay — instantiates the untouched Phase 1 scene on demand.
# --------------------------------------------------------------------------

func _toggle_codex() -> void:
	if _codex != null and is_instance_valid(_codex):
		_codex.queue_free()
		_codex = null
		_codex_visible = false
		_drag_active = false
		_hud.call("set_status", "Codex archived. Field operations resume.")
		return

	var packed: PackedScene = load("res://ui/codex.tscn") as PackedScene
	if packed == null:
		_hint.text = "Codex scene unavailable: res://ui/codex.tscn"
		return
	var instance: Node = packed.instantiate()
	if not (instance is Control) or _ui == null or not is_instance_valid(_ui):
		return
	_codex = instance as Control
	_ui.add_child(_codex)
	_codex.visible = true
	_codex_visible = true
	_drag_active = false
	_hud.call("set_status", "Codex opened. All movements are now under review.")
