## world_systems.gd — seasons, research, missions, wildlife and elements.
##
## A fifth sim child alongside Economy / Combat / Mimicry. Like those nodes it
## never touches the scene tree: the map and dashboard read snapshots and listen
## to signals. Everything is driven by the 10 Hz SimClock and is deterministic
## for a given faction id (or an injected map seed), so replays match.
##
## Authored reference sets live in data/reference/*.json and are reached through
## FactionDatabase.get_reference(id). They may not exist yet; every loader falls
## back to small built-in sets so the sim still runs with an empty database.
## Fallback content is original bureaucratic satire only — no real peoples,
## religions or ethnic groups.
##
## Usage:
##   const WorldSystems = preload("res://sim/world_systems.gd")
##   var systems: Node = WorldSystems.new()
##   add_child(systems)
##   systems.set_economy(economy)
##   systems.call("configure", faction)
##   clock.tick.connect(systems.on_tick)

extends Node

signal season_changed(season: Dictionary)
signal technology_researched(tech: Dictionary)
signal mission_completed(mission: Dictionary)
signal wildlife_spawned(creature: Dictionary)
signal wildlife_moved(creature: Dictionary)

## Preloaded (not global class_name) to avoid stale-cache lookups on version swaps.
const HexMathUtil = preload("res://sim/hex_math.gd")

const SEASON_COUNT: int = 4
const DEFAULT_SEASON_DURATION_TICKS: int = 600
const STRONG_MULTIPLIER: float = 1.25
const STRONG_MULTIPLIER_MIN: float = 1.01
const STRONG_MULTIPLIER_MAX: float = 3.0
const WEAK_MULTIPLIER: float = 0.8
const NEUTRAL_MULTIPLIER: float = 1.0

## Modest population: the MASSIVE map must not turn into a wildlife sim.
const WILDLIFE_TARGET: int = 15
const WILDLIFE_MIN: int = 12
const WILDLIFE_MAX: int = 20
const DEFAULT_MAP_SEED: int = 1337
const DEFAULT_MAP_RADIUS: int = 6

const PROGRESS_KINDS: Array[String] = [
	"kill", "building", "stamp", "replica", "explore", "season", "technology",
]

## Worker A's missions.json authors plural objective kinds. Accept both spellings
## everywhere so a mission and a caller can use either form interchangeably.
const PROGRESS_ALIASES: Dictionary = {
	"stamps_filed": "stamp",
	"buildings_placed": "building",
	"hexes_explored": "explore",
	"kills": "kill",
	"replicas_completed": "replica",
	"seasons_survived": "season",
	"technologies_researched": "technology",
}

## Matches HexGrid.FALLBACK_BIOMES so sim-side biome lookups agree with the map.
const FALLBACK_BIOME_IDS: Array[String] = [
	"filing_wastes", "ink_marshes", "rubber_jungle", "meeting_marsh", "watercooler_oasis",
]

const FALLBACK_SEASONS: Array[Dictionary] = [
	{
		"id": "quarter_of_filings", "name": "Quarter of Filings",
		"duration_ticks": 600, "modifiers": {"paperwork": 0.2},
		"element": "paper",
		"visual_palette": {"ground": "#C9BFA6", "accent": "#8A7350", "hazard": "#4A3B2A"},
		"description": "Every form is filed twice, just in case the first filing was premature.",
	},
	{
		"id": "quarter_of_ink", "name": "Quarter of Ink",
		"duration_ticks": 600, "modifiers": {"stamps": 0.1},
		"element": "ink",
		"visual_palette": {"ground": "#3B2C5A", "accent": "#6D4AA7", "hazard": "#1B1530"},
		"description": "The ink supply is abundant; the forms that need it are not.",
	},
	{
		"id": "quarter_of_reviews", "name": "Quarter of Reviews",
		"duration_ticks": 600, "modifiers": {"approvals": 0.1},
		"element": "stamp",
		"visual_palette": {"ground": "#6B7A85", "accent": "#9FB0B8", "hazard": "#3D4951"},
		"description": "All decisions are under review; the reviewers are under review.",
	},
	{
		"id": "quarter_of_revisions", "name": "Quarter of Revisions",
		"duration_ticks": 600, "modifiers": {"patience": 0.1},
		"element": "glass",
		"visual_palette": {"ground": "#D9E4DA", "accent": "#5AB4AC", "hazard": "#A8C4B8"},
		"description": "Last quarter's conclusions are retroactively reclassified as drafts.",
	},
]

const FALLBACK_ELEMENTS: Array[Dictionary] = [
	{
		"id": "paper", "name": "Paper", "biome_ids": ["filing_wastes"],
		"strength": "ink", "weakness": "stamp", "damage_multiplier": 1.25,
		"description": "Absorbs ink until a stamp renders it illegible.",
	},
	{
		"id": "ink", "name": "Ink", "biome_ids": ["ink_marshes"],
		"strength": "stamp", "weakness": "rubber", "damage_multiplier": 1.25,
		"description": "Permanently records a defeat in triplicate.",
	},
	{
		"id": "stamp", "name": "Stamp Wax", "biome_ids": ["meeting_marsh"],
		"strength": "rubber", "weakness": "paper", "damage_multiplier": 1.25,
		"description": "Approves things with finality no appeal can match.",
	},
	{
		"id": "rubber", "name": "Rubber", "biome_ids": ["rubber_jungle"],
		"strength": "glass", "weakness": "ink", "damage_multiplier": 1.25,
		"description": "Bounces unwelcome rulings back to their author.",
	},
	{
		"id": "glass", "name": "Glass", "biome_ids": ["watercooler_oasis"],
		"strength": "paper", "weakness": "stamp", "damage_multiplier": 1.25,
		"description": "Transparent enough that nobody notices the crack.",
	},
]

const FALLBACK_WILDLIFE: Array[Dictionary] = [
	{"id": "ledger_moth", "name": "Ledger Moth", "habitat_biomes": ["filing_wastes"], "threat": 1, "drops": {"paperwork": 2}, "behavior": "eats only unstamped margins", "tone": "deadpan", "description": "Its wings are printed in duplicate."},
	{"id": "ink_snail", "name": "Ink Snail", "habitat_biomes": ["ink_marshes"], "threat": 2, "drops": {"stamps": 1}, "behavior": "leaves a signed trail", "tone": "deadpan", "description": "Slow, but always first to file a complaint."},
	{"id": "form_crow", "name": "Form Crow", "habitat_biomes": ["filing_wastes", "meeting_marsh"], "threat": 3, "drops": {"approvals": 1}, "behavior": "steals unsigned paperwork", "tone": "slapstick", "description": "Mistakes every shiny seal for a snack."},
	{"id": "chute_rat", "name": "Chute Rat", "habitat_biomes": ["meeting_marsh"], "threat": 2, "drops": {"paperwork": 3}, "behavior": "shortcuts through document chutes", "tone": "slapstick", "description": "Always delivers a message one office late."},
	{"id": "seal_worm", "name": "Seal Worm", "habitat_biomes": ["ink_marshes", "watercooler_oasis"], "threat": 4, "drops": {"stamps": 2}, "behavior": "burrows into wax reserves", "tone": "surreal", "description": "Considers itself the final authority on approvals."},
	{"id": "memo_mite", "name": "Memo Mite", "habitat_biomes": ["filing_wastes"], "threat": 1, "drops": {"patience": 2}, "behavior": "replicates overnight", "tone": "slapstick", "description": "One becomes forty by morning."},
	{"id": "rubber_beetle", "name": "Rubber Beetle", "habitat_biomes": ["rubber_jungle"], "threat": 3, "drops": {"reality_integrity": 1}, "behavior": "bounces off every ruling", "tone": "surreal", "description": "Cannot be stamped, only appealed."},
	{"id": "quota_hare", "name": "Quota Hare", "habitat_biomes": ["rubber_jungle", "watercooler_oasis"], "threat": 2, "drops": {"xp": 2}, "behavior": "meets its target before anyone else", "tone": "deadpan", "description": "Breeds strictly within approved capacity."},
	{"id": "oasis_gull", "name": "Oasis Gull", "habitat_biomes": ["watercooler_oasis"], "threat": 2, "drops": {"career_points": 1}, "behavior": "nests beside the cooler", "tone": "slapstick", "description": "Has never once filed a requisition."},
	{"id": "audit_hound", "name": "Audit Hound", "habitat_biomes": ["meeting_marsh", "filing_wastes"], "threat": 5, "drops": {"xp": 3}, "behavior": "circles until something is signed", "tone": "surreal", "description": "Its bark is a request for documentation."},
]

var faction_id: String = ""

var _faction: Dictionary = {}
var _tick: int = 0
var _seasons: Array[Dictionary] = []
var _season_index: int = 0
var _season_start_tick: int = 0

var _technologies: Array[Dictionary] = []
var _researched: Dictionary = {}

var _missions: Array[Dictionary] = []
var _mission_by_id: Dictionary = {}

var _elements: Dictionary = {}
var _element_ids: Array[String] = []

var _wildlife: Array[Dictionary] = []

## Injected by GameDirector. Data access only, exactly like Mimicry.
var _economy: Node = null
var _rng_callable: Callable = Callable()
var _rng_state: int = 1

var _map_seed: int = DEFAULT_MAP_SEED
var _map_radius: int = DEFAULT_MAP_RADIUS
var _biome_ids: Array[String] = []

## Wildlife movement state
var _hex_grid: Node = null
var _nearby_unit_hexes: Array[Vector2i] = []
var _movement_interval: int = 100  # ticks between movement attempts (10s at 10Hz)
var _creature_paths: Dictionary = {}  # creature_id -> {path: Array[Vector2i], path_index: int, target_hex: Vector2i}
var _creature_patrol_points: Dictionary = {}  # creature_id -> Array[Vector2i]
var _creature_patrol_index: Dictionary = {}  # creature_id -> int
var _last_movement_tick: int = 0


## Fresh match (also used on a runtime faction swap). Reference sets are read
## again so a worker authoring new JSON while the editor is open is picked up.
func configure(faction: Dictionary) -> void:
	_faction = faction.duplicate(true)
	faction_id = str(_faction.get("id", "")).strip_edges()

	_tick = 0
	_seasons.clear()
	_season_index = 0
	_season_start_tick = 0
	_technologies.clear()
	_researched.clear()
	_missions.clear()
	_mission_by_id.clear()
	_elements.clear()
	_element_ids.clear()
	_wildlife.clear()
	_element_ids = []
	_biome_ids = []

	_seed_rng(faction_id)
	_map_seed = _int_or(faction.get("map_seed", DEFAULT_MAP_SEED), DEFAULT_MAP_SEED)
	_map_radius = clampi(_int_or(faction.get("map_radius", DEFAULT_MAP_RADIUS), DEFAULT_MAP_RADIUS), 1, 64)

	_load_seasons()
	_load_technologies()
	_load_missions()
	_load_elements()
	_load_biome_ids()
	_spawn_wildlife()


## -------------------------------------------------------------------------
## Dependency injection (GameDirector calls these during setup()).
## -------------------------------------------------------------------------

func set_economy(economy: Node) -> void:
	_economy = economy


## Share the Economy's match LCG so wildlife placement is replay-safe.
func set_rng_callable(rng: Callable) -> void:
	if rng.is_valid():
		_rng_callable = rng


## Optional hooks for the map host; defaults match the current continent.
func set_map_seed(value: int) -> void:
	_map_seed = value
	_spawn_wildlife()


func set_map_radius(value: int) -> void:
	_map_radius = clampi(value, 1, 64)
	_spawn_wildlife()


## Inject HexGrid instance for pathfinding (called by GameDirector during setup).
func set_hex_grid(grid: Node) -> void:
	_hex_grid = grid


## Update nearby unit positions for flee behavior (called by map each tick or on unit move).
func update_nearby_units(unit_hexes: Array[Vector2i]) -> void:
	_nearby_unit_hexes = unit_hexes.duplicate()


## -------------------------------------------------------------------------
## Tick / seasons
## -------------------------------------------------------------------------

## SimClock emits tick(number). The absolute number drives the season formula
## (tick / duration_ticks) % 4; each season may author its own duration, so the
## index wraps after that many ticks instead of a hard-coded global period.
func on_tick(tick_number: int) -> void:
	var absolute: int = maxi(0, tick_number)
	# Tolerate duplicate/stalled relay calls; never move the clock backwards.
	if absolute <= _tick:
		absolute = _tick + 1
	_tick = absolute
	_update_season_for_tick()
	_process_wildlife_movement()


func _update_season_for_tick() -> void:
	if _seasons.is_empty():
		return
	# A large tick jump can cross several seasons. Cap the loop so a corrupt
	# clock cannot lock the sim, but still emit once per genuine transition.
	var guard: int = 0
	while guard < 10000:
		guard += 1
		var season: Dictionary = _seasons[_season_index]
		var duration: int = maxi(1, _int_or(season.get("duration_ticks", DEFAULT_SEASON_DURATION_TICKS), DEFAULT_SEASON_DURATION_TICKS))
		var elapsed: int = _tick - _season_start_tick
		if elapsed < duration:
			break
		_season_start_tick += duration
		_season_index = (_season_index + 1) % _seasons.size()
		_emit_season_changed(get_season())


func get_season() -> Dictionary:
	if _seasons.is_empty():
		return {}
	var season: Dictionary = (_seasons[_season_index] as Dictionary).duplicate(true)
	season["index"] = _season_index
	season["id"] = str(season.get("id", ""))
	season["name"] = str(season.get("name", ""))
	season["modifiers"] = _as_dict(season.get("modifiers", {})).duplicate(true)
	season["element"] = str(season.get("element", ""))
	season["visual_palette"] = _as_dict(season.get("visual_palette", {})).duplicate(true)
	return season


## Force the next season. This is a real transition, so it emits as well.
func advance_season() -> Dictionary:
	if _seasons.is_empty():
		return {}
	_season_index = (_season_index + 1) % _seasons.size()
	_season_start_tick = _tick
	var season: Dictionary = get_season()
	_emit_season_changed(season)
	return season


## Every season transition advances "seasons survived" objectives, whether it
## came from the clock or from an explicit advance_season() call.
func _emit_season_changed(season: Dictionary) -> void:
	season_changed.emit(season)
	note_progress("season", 1)


func get_tick_number() -> int:
	return _tick


## -------------------------------------------------------------------------
## Technologies
## -------------------------------------------------------------------------

func get_technologies() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for record in _technologies:
		out.append(_technology_snapshot(record))
	return out


func researched_technologies() -> Array[String]:
	var out: Array[String] = []
	for id in _researched.keys():
		out.append(str(id))
	out.sort()
	return out


## Reject unknown ids, duplicates, unmet prerequisites and unaffordable costs.
## The cost is charged through the injected Economy's spend(), never locally.
func research_technology(id: String) -> bool:
	var record: Dictionary = _find_by_id(_technologies, id)
	if record.is_empty():
		return false
	if bool(record.get("researched", false)):
		return false
	for raw in _as_array(record.get("requires", [])):
		var required: String = str(raw).strip_edges()
		if required.is_empty():
			continue
		if not _researched.has(required):
			return false
	if _economy == null or not is_instance_valid(_economy):
		return false
	var cost: Dictionary = _as_dict(record.get("cost", {}))
	if not bool(_economy.call("spend", cost)):
		return false

	record["researched"] = true
	_researched[id] = true
	var tech: Dictionary = _technology_snapshot(record)
	technology_researched.emit(tech)
	note_progress("technology", 1)
	return true


func _technology_snapshot(record: Dictionary) -> Dictionary:
	var snapshot: Dictionary = record.duplicate(true)
	snapshot["researched"] = bool(record.get("researched", false))
	return snapshot


## -------------------------------------------------------------------------
## Missions
## -------------------------------------------------------------------------

func get_missions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for record in _missions:
		out.append(_mission_snapshot(record))
	return out


func active_missions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for record in _missions:
		if str(record.get("status", "")) == "active":
			out.append(_mission_snapshot(record))
	return out


## Progress is never auto-accepted: only an already active mission advances.
func accept_mission(id: String) -> bool:
	var record: Dictionary = _find_by_id(_missions, id)
	if record.is_empty():
		return false
	if str(record.get("status", "")) != "available":
		return false
	if not _unlock_satisfied(record):
		return false
	record["status"] = "active"
	return true


## One note per matching active mission. Unknown kinds are ignored so a typo in
## a caller cannot complete unrelated objectives.
func note_progress(kind: String, amount: int = 1) -> void:
	var canonical: String = _canonical_kind(kind)
	if canonical.is_empty():
		return
	var delta: int = maxi(0, amount)
	if delta <= 0 or _missions.is_empty():
		return
	for record in _missions:
		if str(record.get("status", "")) != "active":
			continue
		if _mission_kind(record) != canonical:
			continue
		var target: int = maxi(1, _int_or(record.get("target_count", 1), 1))
		var progress: int = maxi(0, _int_or(record.get("progress", 0), 0)) + delta
		record["progress"] = mini(target, progress)
		if int(record["progress"]) >= target:
			_complete_mission(record)


func _complete_mission(record: Dictionary) -> void:
	record["status"] = "complete"
	if _economy != null and is_instance_valid(_economy):
		var reward_v: Variant = record.get("reward", {})
		if typeof(reward_v) == TYPE_DICTIONARY:
			_economy.call("grant", (reward_v as Dictionary).duplicate(true))
		elif typeof(reward_v) == TYPE_ARRAY:
			for item in (reward_v as Array):
				if typeof(item) == TYPE_DICTIONARY:
					_economy.call("grant", item as Dictionary)
	mission_completed.emit(_mission_snapshot(record))


func _mission_snapshot(record: Dictionary) -> Dictionary:
	var snapshot: Dictionary = record.duplicate(true)
	snapshot["status"] = str(record.get("status", "available"))
	snapshot["progress"] = maxi(0, _int_or(record.get("progress", 0), 0))
	snapshot["target_count"] = maxi(1, _int_or(record.get("target_count", 1), 1))
	return snapshot


## Authored `kind` wins. Otherwise infer from objective / id / name prose so a
## content file that only carries an objective string still works.
func _mission_kind(record: Dictionary) -> String:
	var explicit: String = _canonical_kind(str(record.get("kind", "")))
	if not explicit.is_empty():
		return explicit
	# Worker A authors the counter in `objective` (e.g. "stamps_filed").
	var objective: String = _canonical_kind(str(record.get("objective", "")))
	if not objective.is_empty():
		return objective
	var text: String = ("%s %s %s" % [
		str(record.get("objective", "")), str(record.get("id", "")), str(record.get("name", "")),
	]).to_lower()
	var keywords := {
		"technology": ["research", "technolog", "discover", "unlock the"],
		"replica": ["replica", "facsimile", "copy", "mimic"],
		"building": ["build", "construct", "erect", "place a"],
		"stamp": ["stamp", "approv", "file", "review"],
		"explore": ["explor", "scout", "survey", "reveal", "map the"],
		"season": ["season", "quarter", "cycle"],
		"kill": ["kill", "defeat", "destroy", "eliminate", "hunt", "suppress"],
	}
	for kind in PROGRESS_KINDS:
		for word in (keywords.get(kind, []) as Array):
			if text.contains(str(word)):
				return kind
	return ""


## Be permissive for conditions we cannot understand, strict for the two we can
## verify from sim state: a technology id or a mission id.
func _unlock_satisfied(record: Dictionary) -> bool:
	var condition: Variant = record.get("unlock_condition", null)
	if condition == null:
		return true
	if typeof(condition) == TYPE_STRING:
		var token: String = (condition as String).strip_edges()
		if token.is_empty():
			return true
		return _unlock_token_satisfied(token)
	if typeof(condition) == TYPE_DICTIONARY:
		var map: Dictionary = condition as Dictionary
		for key in ["technology", "tech", "research"]:
			var token: String = str(map.get(key, "")).strip_edges()
			if not token.is_empty() and not _unlock_token_satisfied(token):
				return false
		for key in ["mission", "prerequisite"]:
			var token: String = str(map.get(key, "")).strip_edges()
			if not token.is_empty() and not _unlock_token_satisfied(token):
				return false
	return true


func _unlock_token_satisfied(token: String) -> bool:
	if _researched.has(token):
		return true
	var prerequisite: Dictionary = _find_by_id(_missions, token)
	if not prerequisite.is_empty():
		return str(prerequisite.get("status", "")) == "complete"
	# Unknown condition (prose, biome id, etc.) is not something this sim gates.
	return true


## -------------------------------------------------------------------------
## Wildlife
## -------------------------------------------------------------------------

func get_wildlife() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for creature in _wildlife:
		out.append((creature as Dictionary).duplicate(true))
	return out


## Spawn records are derived from habitat biomes + the run seed. Coordinates
## come from the same axial spiral and biome hash the map uses, so a creature
## lands in a hex that matches one of its authored habitats whenever possible.
func _spawn_wildlife() -> void:
	_wildlife.clear()
	var entries: Array[Dictionary] = _entries_from("wildlife", FALLBACK_WILDLIFE)
	if entries.is_empty() or _biome_ids.is_empty():
		return

	var coords: Array[Vector2i] = HexMathUtil.spiral(Vector2i.ZERO, _map_radius)
	if coords.is_empty():
		return
	var coord_biomes: Dictionary = {}
	for coord in coords:
		coord_biomes[coord] = _biome_id_at(coord)

	var target: int = clampi(WILDLIFE_TARGET, WILDLIFE_MIN, WILDLIFE_MAX)
	target = mini(target, entries.size() * 2)
	var used: Dictionary = {}
	for i in target:
		var entry: Dictionary = entries[i % entries.size()]
		var habitats: Array = _as_array(entry.get("habitat_biomes", []))
		var matches: Array[Vector2i] = []
		for coord in coords:
			var biome_id: String = str(coord_biomes.get(coord, ""))
			if habitats.is_empty() or habitats.has(biome_id):
				matches.append(coord)
		if matches.is_empty():
			matches = coords.duplicate()
		var hex: Vector2i = _pick_unused_hex(matches, used)
		used[hex] = true

		var creature: Dictionary = {
			"id": "wildlife_%d" % (i + 1),
			"source_id": str(entry.get("id", "")),
			"name": str(entry.get("name", "Wildlife")),
			"hex": hex,
			"threat": maxi(0, _int_or(entry.get("threat", 0), 0)),
			"drops": _as_dict(entry.get("drops", {})).duplicate(true),
			"behavior": str(entry.get("behavior", "")),
			"tone": str(entry.get("tone", "")),
			"biome_id": str(coord_biomes.get(hex, "")),
		}
		_wildlife.append(creature)
		wildlife_spawned.emit(creature.duplicate(true))


func _pick_unused_hex(candidates: Array[Vector2i], used: Dictionary) -> Vector2i:
	if candidates.is_empty():
		return Vector2i.ZERO
	var start: int = _next_random() % candidates.size()
	for offset in candidates.size():
		var candidate: Vector2i = candidates[(start + offset) % candidates.size()]
		if not used.has(candidate):
			return candidate
	return candidates[start]


## Must match HexGrid.BIOME_GUARANTEES exactly — the rendered grid forces these
## coords to a fixed biome before hashing, so the habitat check would otherwise
## disagree with the continent a creature actually appears on.
const BIOME_GUARANTEES: Array[Vector2i] = [
	Vector2i(0, 0), Vector2i(2, 0), Vector2i(-2, 1), Vector2i(0, -2), Vector2i(1, 2),
]


## Same hash as HexGrid._biome_index_for (including the map seed and the
## guarantee overrides) so the sim's habitat check agrees with the rendered map.
func _biome_id_at(coord: Vector2i) -> String:
	if _biome_ids.is_empty():
		return ""
	var guarantees: int = mini(BIOME_GUARANTEES.size(), _biome_ids.size())
	for i in guarantees:
		if coord == BIOME_GUARANTEES[i]:
			return _biome_ids[i]
	var mixed: int = (coord.x * 73856093) ^ (coord.y * 19349663) ^ (_map_seed * 83492791)
	var index: int = posmod(mixed, _biome_ids.size())
	return _biome_ids[index]


## -------------------------------------------------------------------------
## Wildlife movement
## -------------------------------------------------------------------------

## Process wildlife movement on a slow interval (every _movement_interval ticks).
## Deterministic per seed via injected RNG. Creatures respect habitat biomes,
## flee from threats (high threat + nearby units), patrol (low threat), or wander.
func _process_wildlife_movement() -> void:
	if _wildlife.is_empty() or _hex_grid == null or not is_instance_valid(_hex_grid):
		return
	# Only process movement every N ticks (default 100 = 10s at 10Hz)
	if _tick - _last_movement_tick < _movement_interval:
		return
	_last_movement_tick = _tick

	for creature in _wildlife:
		var creature_id: String = str(creature.get("id", ""))
		if creature_id.is_empty():
			continue
		var current_hex: Vector2i = _as_vec2i(creature.get("hex", Vector2i.ZERO))
		var threat: int = maxi(0, _int_or(creature.get("threat", 0), 0))
		var behavior: String = str(creature.get("behavior", "")).to_lower()
		var habitat_biomes: Array = _as_array(creature.get("habitat_biomes", []))
		var biome_id: String = str(creature.get("biome_id", ""))

		# Determine behavior type
		var behavior_type: String = _determine_behavior(creature, current_hex, threat, behavior, habitat_biomes)
		var target_hex: Vector2i = _pick_target_hex(creature, creature_id, current_hex, behavior_type, habitat_biomes, biome_id)
		if target_hex == current_hex:
			continue

		# Find path using HexGrid A*
		var path: Array[Vector2i] = _hex_grid.call("find_path", current_hex, target_hex)
		if path.is_empty() or path.size() <= 1:
			continue

		# Move one step along the path (skip current hex at index 0)
		var next_hex: Vector2i = path[1]
		creature["hex"] = next_hex
		creature["biome_id"] = _biome_id_at(next_hex)

		# Store path for potential multi-step movement in future ticks
		_creature_paths[creature_id] = {
			"path": path,
			"path_index": 1,
			"target_hex": target_hex,
		}

		# Emit movement signal
		wildlife_moved.emit(creature.duplicate(true))


## Decide behavior based on threat, nearby units, and authored behavior string.
func _determine_behavior(creature: Dictionary, current_hex: Vector2i, threat: int, behavior: String, habitat_biomes: Array) -> String:
	# High threat creatures flee when player units are nearby
	if threat >= 3 and not _nearby_unit_hexes.is_empty():
		var nearest_dist: int = _find_nearest_unit_distance(current_hex)
		if nearest_dist <= 3:  # Flee radius: 3 hexes
			return "flee"
	# Low threat creatures patrol between preferred hexes
	if threat <= 2:
		return "patrol"
	# Default: wander within habitat
	return "wander"


## Find distance to nearest player unit.
func _find_nearest_unit_distance(from_hex: Vector2i) -> int:
	var min_dist: int = 999
	for unit_hex in _nearby_unit_hexes:
		var dist: int = HexMathUtil.distance(from_hex, unit_hex)
		if dist < min_dist:
			min_dist = dist
	return min_dist


## Pick a target hex based on behavior type.
func _pick_target_hex(creature: Dictionary, creature_id: String, current_hex: Vector2i, behavior_type: String, habitat_biomes: Array, biome_id: String) -> Vector2i:
	match behavior_type:
		"flee":
			return _pick_flee_target(current_hex, habitat_biomes)
		"patrol":
			return _pick_patrol_target(creature, creature_id, current_hex, habitat_biomes, biome_id)
		"wander":
			return _pick_wander_target(current_hex, habitat_biomes, biome_id)
	return current_hex


## Flee: move away from nearest unit, preferring habitat biomes.
func _pick_flee_target(current_hex: Vector2i, habitat_biomes: Array) -> Vector2i:
	if _nearby_unit_hexes.is_empty():
		return current_hex
	var nearest_unit: Vector2i = _nearby_unit_hexes[0]
	var min_dist: int = 999
	for unit_hex in _nearby_unit_hexes:
		var dist: int = HexMathUtil.distance(current_hex, unit_hex)
		if dist < min_dist:
			min_dist = dist
			nearest_unit = unit_hex

	# Get candidate hexes in a ring around current position (radius 2-3)
	var candidates: Array[Vector2i] = []
	for radius in range(2, 4):
		for coord in HexMathUtil.ring(current_hex, radius):
			if not _hex_grid.call("is_passable", coord):
				continue
			var candidate_biome: String = _biome_id_at(coord)
			# Prefer habitat biomes, but allow any passable hex when fleeing
			if habitat_biomes.is_empty() or habitat_biomes.has(candidate_biome):
				candidates.append(coord)
			elif candidates.is_empty():
				candidates.append(coord)  # fallback

	if candidates.is_empty():
		return current_hex

	# Pick candidate that maximizes distance from nearest unit
	var best_hex: Vector2i = current_hex
	var best_dist: int = -1
	for candidate in candidates:
		var dist: int = HexMathUtil.distance(candidate, nearest_unit)
		if dist > best_dist:
			best_dist = dist
			best_hex = candidate
	return best_hex


## Patrol: move between 2-3 preferred hexes in habitat.
func _pick_patrol_target(creature: Dictionary, creature_id: String, current_hex: Vector2i, habitat_biomes: Array, biome_id: String) -> Vector2i:
	# Initialize patrol points for this creature if not done
	if not _creature_patrol_points.has(creature_id):
		_creature_patrol_points[creature_id] = _generate_patrol_points(current_hex, habitat_biomes, biome_id)
		_creature_patrol_index[creature_id] = 0

	var patrol_points: Array[Vector2i] = _creature_patrol_points[creature_id]
	if patrol_points.is_empty():
		return current_hex

	var patrol_idx: int = _creature_patrol_index[creature_id]
	var target_hex: Vector2i = patrol_points[patrol_idx]

	# If we're already at the target, advance to next patrol point
	if target_hex == current_hex:
		patrol_idx = (patrol_idx + 1) % patrol_points.size()
		_creature_patrol_index[creature_id] = patrol_idx
		target_hex = patrol_points[patrol_idx]

	return target_hex


## Generate 2-3 patrol points within habitat biome cluster near spawn.
func _generate_patrol_points(spawn_hex: Vector2i, habitat_biomes: Array, biome_id: String) -> Array[Vector2i]:
	var points: Array[Vector2i] = [spawn_hex]
	var candidates: Array[Vector2i] = []

	# Search in expanding rings for habitat-matching hexes
	for radius in range(1, 5):
		for coord in HexMathUtil.ring(spawn_hex, radius):
			if not _hex_grid.call("is_passable", coord):
				continue
			var candidate_biome: String = _biome_id_at(coord)
			if habitat_biomes.is_empty() or habitat_biomes.has(candidate_biome):
				candidates.append(coord)

	# Pick 1-2 additional points deterministically
	var needed: int = 2 + (_next_random() % 2)  # 2 or 3 total points
	var start_idx: int = _next_random() % maxi(1, candidates.size())
	for i in range(mini(needed - 1, candidates.size())):
		var idx: int = (start_idx + i) % candidates.size()
		points.append(candidates[idx])

	return points


## Wander: pick random adjacent hex within same biome cluster.
func _pick_wander_target(current_hex: Vector2i, habitat_biomes: Array, biome_id: String) -> Vector2i:
	var neighbors: Array[Vector2i] = HexMathUtil.neighbors(current_hex)
	var valid_neighbors: Array[Vector2i] = []

	for neighbor in neighbors:
		if not _hex_grid.call("is_passable", neighbor):
			continue
		var neighbor_biome: String = _biome_id_at(neighbor)
		if habitat_biomes.is_empty() or habitat_biomes.has(neighbor_biome):
			valid_neighbors.append(neighbor)

	if valid_neighbors.is_empty():
		# Fallback: any passable neighbor
		for neighbor in neighbors:
			if _hex_grid.call("is_passable", neighbor):
				valid_neighbors.append(neighbor)

	if valid_neighbors.is_empty():
		return current_hex

	# Deterministic pick
	var pick_idx: int = _next_random() % valid_neighbors.size()
	return valid_neighbors[pick_idx]


## Helper to safely extract Vector2i from variant.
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


## -------------------------------------------------------------------------
## Elements
## -------------------------------------------------------------------------

func get_elements() -> Dictionary:
	var out: Dictionary = {}
	for id in _element_ids:
		out[id] = (_elements[id] as Dictionary).duplicate(true)
	return out


func element_for_biome(biome_id: String) -> Dictionary:
	for id in _element_ids:
		var element: Dictionary = _elements[id] as Dictionary
		if _as_array(element.get("biome_ids", [])).has(biome_id):
			return element.duplicate(true)
	return {}


## Strength/weakness resolve to 1.25 / 0.8 / 1.0. The authored
## damage_multiplier supplies the strong value (clamped to a sane range) so a
## content author can tune the bonus without changing the sim.
func damage_multiplier(attacker_element: String, defender_element: String) -> float:
	if attacker_element.is_empty() or defender_element.is_empty():
		return NEUTRAL_MULTIPLIER
	if attacker_element == defender_element:
		return NEUTRAL_MULTIPLIER
	var attacker: Dictionary = _elements.get(attacker_element, {}) as Dictionary
	var defender: Dictionary = _elements.get(defender_element, {}) as Dictionary
	if attacker.is_empty() or defender.is_empty():
		return NEUTRAL_MULTIPLIER

	var strong: bool = (
		str(attacker.get("strength", "")) == defender_element
		or _has_element_reference(defender.get("weakness", null), attacker_element)
	)
	var weak: bool = (
		str(attacker.get("weakness", "")) == defender_element
		or str(defender.get("strength", "")) == attacker_element
	)
	if strong and not weak:
		var authored: float = float(_num(attacker.get("damage_multiplier", STRONG_MULTIPLIER)))
		return clampf(authored, STRONG_MULTIPLIER_MIN, STRONG_MULTIPLIER_MAX)
	if weak and not strong:
		return WEAK_MULTIPLIER
	return NEUTRAL_MULTIPLIER


## -------------------------------------------------------------------------
## Reference loaders
## -------------------------------------------------------------------------

func _load_seasons() -> void:
	var entries: Array[Dictionary] = _entries_from("seasons", FALLBACK_SEASONS)
	for entry in entries:
		var id: String = str(entry.get("id", "")).strip_edges()
		if id.is_empty():
			continue
		var season: Dictionary = entry.duplicate(true)
		season["duration_ticks"] = maxi(1, _int_or(season.get("duration_ticks", DEFAULT_SEASON_DURATION_TICKS), DEFAULT_SEASON_DURATION_TICKS))
		_seasons.append(season)
		if _seasons.size() >= SEASON_COUNT:
			break
	if _seasons.is_empty():
		for fallback in FALLBACK_SEASONS:
			_seasons.append(fallback.duplicate(true))


func _load_technologies() -> void:
	var reference: Dictionary = _db_reference("technologies")
	for item in _as_array(reference.get("entries", [])):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = item as Dictionary
		var id: String = str(entry.get("id", "")).strip_edges()
		if id.is_empty() or _find_by_id(_technologies, id) != {}:
			continue
		var record: Dictionary = entry.duplicate(true)
		record["id"] = id
		record["researched"] = false
		_technologies.append(record)


func _load_missions() -> void:
	var reference: Dictionary = _db_reference("missions")
	for item in _as_array(reference.get("entries", [])):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = item as Dictionary
		var id: String = str(entry.get("id", "")).strip_edges()
		if id.is_empty() or _mission_by_id.has(id):
			continue
		var record: Dictionary = entry.duplicate(true)
		record["id"] = id
		record["status"] = "available"
		record["progress"] = 0
		record["target_count"] = maxi(1, _int_or(record.get("target_count", 1), 1))
		_missions.append(record)
		_mission_by_id[id] = record


func _load_elements() -> void:
	var reference: Dictionary = _db_reference("elements")
	var found: Array[Dictionary] = []
	for item in _as_array(reference.get("entries", [])):
		if typeof(item) == TYPE_DICTIONARY:
			found.append(item as Dictionary)
	if found.is_empty():
		for element in FALLBACK_ELEMENTS:
			found.append(element as Dictionary)
	for item in found:
		var id: String = str(item.get("id", "")).strip_edges()
		if id.is_empty():
			continue
		_elements[id] = item.duplicate(true)
	var ids: Array[String] = []
	for key in _elements.keys():
		ids.append(str(key))
	ids.sort()
	_element_ids = ids


func _load_biome_ids() -> void:
	var reference: Dictionary = _db_reference("biomes")
	var ids: Array[String] = []
	for item in _as_array(reference.get("entries", [])):
		if typeof(item) == TYPE_DICTIONARY:
			var id: String = str((item as Dictionary).get("id", "")).strip_edges()
			if not id.is_empty() and not ids.has(id):
				ids.append(id)
	_biome_ids = ids if not ids.is_empty() else FALLBACK_BIOME_IDS.duplicate()


## FactionDatabase is an autoload; resolve it by node path like Economy does so
## isolated harnesses still compile. A missing file returns {} — never an error.
func _db_reference(id: String) -> Dictionary:
	if not is_inside_tree():
		return {}
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return {}
	var db: Node = tree.root.get_node_or_null(NodePath("FactionDatabase"))
	if db == null:
		return {}
	var value: Variant = db.call("get_reference", id)
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	return value as Dictionary


func _entries_from(reference_id: String, fallback: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var reference: Dictionary = _db_reference(reference_id)
	for item in _as_array(reference.get("entries", [])):
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	if out.is_empty():
		for item in fallback:
			out.append(item as Dictionary)
	return out


func _find_by_id(records: Array[Dictionary], id: String) -> Dictionary:
	for record in records:
		if str(record.get("id", "")) == id:
			return record
	return {}


## Authored weakness may be a single id string or an array of ids.
func _has_element_reference(value: Variant, id: String) -> bool:
	if typeof(value) == TYPE_STRING:
		return (value as String).strip_edges() == id
	if typeof(value) == TYPE_ARRAY:
		return (value as Array).has(id)
	return false


## Singular contract kinds and Worker A's plural aliases name the same counter.
func _canonical_kind(kind: String) -> String:
	var value: String = str(kind).strip_edges().to_lower()
	value = str(PROGRESS_ALIASES.get(value, value))
	return value if PROGRESS_KINDS.has(value) else ""


## -------------------------------------------------------------------------
## Determinism / defensive helpers (same LCG constants as Economy + Mimicry).
## -------------------------------------------------------------------------

func _seed_rng(id: String) -> void:
	var seed_value: int = 7
	for i in id.length():
		seed_value = (seed_value * 31 + id.unicode_at(i)) % 2147483648
	_rng_state = maxi(seed_value, 1)


func _next_random() -> int:
	if _rng_callable.is_valid():
		return int(_rng_callable.call())
	_rng_state = (_rng_state * 1103515245 + 12345) % 2147483648
	return _rng_state


func _as_array(value: Variant) -> Array:
	if typeof(value) == TYPE_ARRAY:
		return value as Array
	return []


func _as_dict(value: Variant) -> Dictionary:
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}


func _int_or(value: Variant, default_value: int) -> int:
	if typeof(value) == TYPE_INT:
		return value as int
	if typeof(value) == TYPE_FLOAT:
		return int(value)
	if typeof(value) == TYPE_STRING:
		return int(str(value).to_float())
	return default_value


func _num(value: Variant) -> float:
	var kind: int = typeof(value)
	if kind == TYPE_BOOL:
		return 1.0 if (value as bool) else 0.0
	if kind == TYPE_INT or kind == TYPE_FLOAT:
		return float(value)
	return str(value).to_float()
