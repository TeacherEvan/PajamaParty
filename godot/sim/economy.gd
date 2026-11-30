## economy.gd — deterministic real-time paperwork economy.
##
## Every tick this applies typed `produces` maps plus any extra per-tick
## deltas recovered from prose effects by EffectSchema (the sole prose reader).
## Patience is a global morale pool: at zero a Mandatory Meeting locks one
## random placed building for 30 seconds. Dense neighbouring production raises
## Bureaucratic Saturation, which erodes reality_integrity and therefore
## increases surreal-event pressure for the EventDirector.
##
## Usage:
##   const Economy = preload("res://sim/economy.gd")
##   var economy: Node = Economy.new()
##   add_child(economy)
##   economy.configure(FactionDatabase.get_faction("paperwork_hegemony"))
##   economy.resources_changed.connect(_on_resources)
##   economy.building_locked.connect(_on_lock)
##   clock.tick.connect(func(_n): economy.on_tick())

extends Node

signal resources_changed(resources: Dictionary)
signal building_locked(building_id: String, seconds: float)
## Contract v3: a placed building gained a sequential upgrade. GameDirector
## re-emits this verbatim so the map can update its rank immediately.
signal building_upgraded(hex: Vector2i, upgrade: Dictionary, level: int)

const EffectSchema = preload("res://sim/effect_schema.gd")
## Contract v4: one pure ledger dispatcher shared with UnitUpgradeSystem.
const UnitUpgradeEffects = preload("res://sim/unit_upgrade_effects.gd")

## Must match SimClock.TICK_RATE_HZ (10). Kept local to avoid a load-order
## dependency between simulation scripts.
const TICKS_PER_SECOND: int = 10
const MANDATORY_MEETING_SECONDS: float = 30.0
const LOCK_TICKS: int = 300

const PATIENCE_MAX: float = 100.0
const PATIENCE_AFTER_MEETING: float = 20.0
const REALITY_MAX: float = 100.0
const SATURATION_MAX: float = 100.0
const SATURATION_PER_ADJACENCY: float = 0.05
const SATURATION_DECAY: float = 0.02
const SATURATION_INTEGRITY_RATE: float = 0.01
## Sentinel for a unit/building with no usable hex; outside every area radius.
const UNKNOWN_HEX: Vector2i = Vector2i(-9999999, -9999999)

const RESOURCE_KEYS := [
	"paperwork", "stamps", "approvals", "patience", "xp",
	"career_points", "reality_integrity",
]

var faction_id: String = ""

var _faction: Dictionary = {}
var _building_entries: Dictionary = {}
var _trait_deltas: Dictionary = {}
var _enemy_costs: Dictionary = {}
var _resources: Dictionary = {}
var _placed: Array[Dictionary] = []
var _placed_by_hex: Dictionary = {}
var _chutes: Dictionary = {}
var _upkeep: float = 0.0
## Gap 2/3: lightweight per-unit records (hex, role, stats, per-tick deltas).
## The sim never touches scene nodes; presentation reads these through getters.
var _units: Array[Dictionary] = []
var _saturation: float = 0.0
var _tick: int = 0
var _rng_state: int = 1

## Contract v3 — deterministic building upgrades.
## Authored upgrades per building id, sorted by level; cached parse results so
## on_tick() never re-parses ~250 upgrade strings.
var _upgrades_by_id: Dictionary = {}
var _upgrade_cache: Dictionary = {}
## Derived from applied upgrades only; rebuilt on placement/upgrade/configure.
var _active_abilities: Array[Dictionary] = []
var _discount_percent: float = 0.0
var _enemy_debuffs: Array[Dictionary] = []
var _vision_sources: Array[Dictionary] = []
var _relief_this_tick: float = 0.0


## Fresh match: load authored entries and reset all state.
func configure(faction: Dictionary) -> void:
	_faction = faction.duplicate(true)
	faction_id = str(_faction.get("id", ""))
	_resources = _fresh_resources()
	_tick = 0
	_saturation = 0.0
	_upkeep = 0.0
	_units.clear()
	_placed.clear()
	_placed_by_hex.clear()
	_chutes.clear()
	_building_entries.clear()
	_trait_deltas.clear()
	_enemy_costs.clear()
	_upgrades_by_id.clear()
	_upgrade_cache.clear()
	_active_abilities.clear()
	_enemy_debuffs.clear()
	_vision_sources.clear()
	_discount_percent = 0.0
	_relief_this_tick = 0.0

	# Gap 1: the ten shared shells are authored in data/reference/generic_buildings.json,
	# not inside any faction, so faction-only indexing made them unplaceable.
	# Index generic shells first; the faction loop below wins on id collision.
	# Resolve the autoload by node path rather than a global identifier so this
	# script also compiles when loaded outside the project's autoload context.
	var generic: Dictionary = {}
	if is_inside_tree():
		# Relative to the root node: works for the autoload and in isolated
		# sim harnesses, unlike an absolute path from a node outside the tree.
		var tree: SceneTree = get_tree()
		if tree != null:
			var db: Node = tree.root.get_node_or_null(NodePath("FactionDatabase"))
			if db != null:
				var reference_v: Variant = db.call("get_reference", "generic_buildings")
				if typeof(reference_v) == TYPE_DICTIONARY:
					generic = reference_v as Dictionary
	for item in _as_array(generic.get("entries", [])):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var shell: Dictionary = item as Dictionary
		var shell_id: String = str(shell.get("id", "")).strip_edges()
		if not shell_id.is_empty():
			_building_entries[shell_id] = shell

	for item in _as_array(_faction.get("buildings", [])):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = item as Dictionary
		var id: String = str(entry.get("id", "")).strip_edges()
		if not id.is_empty():
			_building_entries[id] = entry

	# Contract v3: index and pre-parse every authored upgrade once per match.
	_index_upgrades()
	_rebuild_upgrade_state()

	for item in _as_array(_faction.get("traits", [])):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var parsed: Dictionary = EffectSchema.parse((item as Dictionary).get("effect", ""))
		# Trait prose may be per minute ("consumes 1 approvals per minute").
		var scale: float = EffectSchema.rate_scale(str(parsed.get("period", "")))
		var scaled: Dictionary = {}
		for key in (parsed.get("resources", {}) as Dictionary).keys():
			scaled[key] = float((parsed["resources"] as Dictionary)[key]) * scale
		_merge_deltas(_trait_deltas, scaled)
		_merge_deltas(_enemy_costs, parsed.get("enemy_resources", {}))

	_seed_rng(faction_id)
	_emit_resources()


## -------------------------------------------------------------------------
## Placement and logistics
## -------------------------------------------------------------------------

## Charge the authored build cost and occupy the hex. Fails on unknown id,
## occupied hex, or insufficient resources.
func place_building(building_id: String, hex: Vector2i) -> bool:
	if not _building_entries.has(building_id):
		return false
	var hex_key: String = _hex_key(hex)
	if _placed_by_hex.has(hex_key):
		return false
	var entry: Dictionary = _building_entries[building_id] as Dictionary
	if not spend(_as_dict(entry.get("cost", {}))):
		return false

	# Cargo Cult: a targeting decoy is a data flag, not armour. EffectSchema is
	# the only prose reader; economy just stores its verdict on the sim record.
	var prose: Dictionary = EffectSchema.parse(entry.get("effects", []))
	var flags: Array = prose.get("flags", [])
	var record: Dictionary = {
		"id": building_id,
		"hex": hex,
		"entry": entry.duplicate(true),
		"locked": false,
		"lock_ticks_left": 0,
		"is_decoy": flags.has("decoy"),
		"level": 0,
		"upgrades": [],
		"base_effects": prose,
		"immune": false,
		"output_multipliers": {},
	}
	_placed.append(record)
	_placed_by_hex[hex_key] = record
	_rebuild_upgrade_state()
	return true


## A Document Chute joins two adjacent hexes. Order is irrelevant; duplicate
## edges are rejected. Chutes may be laid before their buildings exist.
func connect_chutes(from: Vector2i, to: Vector2i) -> bool:
	if _hex_distance(from, to) != 1:
		return false
	var edge_key: String = _edge_key(from, to)
	if _chutes.has(edge_key):
		return false
	_chutes[edge_key] = {"from": from, "to": to}
	return true


## Optional upkeep hook for an army. Upkeep is paid from approvals each tick.
## Gap 2/3: also keep a snapshot (including the 2-int "hex" array the map
## sends) so area effects and conversions can find affected units. The old
## aggregate upkeep behaviour is unchanged for existing callers.
func register_unit(unit: Dictionary) -> void:
	var stats: Dictionary = _as_dict(unit.get("stats", {})).duplicate(true)
	# Seed an implicit HP cap from the authored starting HP so heal effects have
	# a bound even when no author supplied max_hp. Never replace an authored cap.
	var hp_v: Variant = stats.get("hp", null)
	var cap_v: Variant = stats.get("max_hp", null)
	var hp_is_numeric: bool = typeof(hp_v) == TYPE_FLOAT or typeof(hp_v) == TYPE_INT
	var cap_is_numeric: bool = typeof(cap_v) == TYPE_FLOAT or typeof(cap_v) == TYPE_INT
	if hp_is_numeric and not cap_is_numeric:
		stats["max_hp"] = float(hp_v)
	_upkeep += _num(stats.get("upkeep", unit.get("upkeep", 0)))
	_units.append({
		"id": str(unit.get("id", "")),
		"role": str(unit.get("role", "unknown")),
		"stats": stats,
		"hex": _unit_hex(unit),
		"deltas": {},
		"converted": false,
		# Contract v3 ability state; all refreshed from applied upgrades per tick.
		"buffs": {},
		"shield": 0.0,
		"shielded": false,
		"heal_rate": 0.0,
		"healed": false,
		"xp_boost": 0.0,
		"decoy_field": false,
		# Contract v4: the registration snapshot is the immutable base every
		# rank is replayed against; the ledger is the authoritative effect state.
		"base_stats": stats.duplicate(true),
		"unit_upgrade_effects": UnitUpgradeEffects.empty(),
		"unit_upgrade_level": 0,
		"unit_upgrades": [],
		"gather_multipliers": {},
		"build_speed_percent": 0.0,
		"repair_rate": 0.0,
		"vision_radius": 0.0,
		"transport_capacity": 0.0,
		"morale": 0.0,
		"unlocked_abilities": [],
	})


## Keep a registered unit's position current. The map calls this whenever a
## unit finishes a step of its A* path, so area-limited effects and conversions
## follow the unit instead of permanently using its spawn hex.
func update_unit_hex(id: String, hex: Vector2i) -> void:
	for unit in _units:
		if str(unit.get("id", "")) == id:
			unit["hex"] = hex
			return


func unregister_unit(unit: Dictionary) -> void:
	var stats: Dictionary = _as_dict(unit.get("stats", {}))
	_upkeep -= _num(stats.get("upkeep", unit.get("upkeep", 0)))
	_upkeep = maxf(_upkeep, 0.0)

	# Remove one tracked record; tolerate callers that omit id or hex.
	var wanted_id: String = str(unit.get("id", ""))
	var wanted_hex: Vector2i = _unit_hex(unit)
	var index: int = -1
	for i in _units.size():
		var candidate: Dictionary = _units[i]
		if not wanted_id.is_empty() and str(candidate.get("id", "")) != wanted_id:
			continue
		if _hex_of(candidate) == wanted_hex:
			index = i
			break
	if index < 0 and not wanted_id.is_empty():
		for i in _units.size():
			if str(_units[i].get("id", "")) == wanted_id:
				index = i
				break
	if index >= 0:
		_units.remove_at(index)


## Contract v4: upkeep is derived from the authoritative unit records, never a
## cached sum from registration time. An upkeep_relief rank therefore changes
## the approvals drain on the very next tick.
func _recompute_upkeep() -> void:
	var total: float = 0.0
	for unit in _units:
		total += _num(_as_dict(unit.get("stats", {})).get("upkeep", 0.0))
	_upkeep = maxf(0.0, total)


## Visible upkeep drain for QA gates and HUD. Always matches the replayed units.
func get_upkeep() -> float:
	return _upkeep


## -------------------------------------------------------------------------
## Tick
## -------------------------------------------------------------------------

func on_tick() -> void:
	_tick += 1
	_unlock_buildings()

	# Gap 2: per-unit deltas and ability-driven stats are a fresh snapshot every
	# tick, not a lifetime sum.
	for unit in _units:
		var previous: Variant = unit.get("deltas", null)
		if typeof(previous) == TYPE_DICTIONARY:
			(previous as Dictionary).clear()
		unit["buffs"] = {}
		unit["shielded"] = false
		unit["healed"] = false
		unit["heal_rate"] = 0.0
		unit["xp_boost"] = 0.0
		unit["decoy_field"] = false
	_relief_this_tick = 0.0

	# Contract v4: replay every purchased rank AFTER the per-tick reset. The
	# ledger is authoritative, so buffs/heal_rate and all six durable scalars
	# survive every 10 Hz cycle. Building auras run later this tick and add
	# their contributions on top of the replayed values.
	for unit in _units:
		UnitUpgradeEffects.replay(unit)
	_recompute_upkeep()

	var deltas: Dictionary = {}
	for key in RESOURCE_KEYS:
		deltas[key] = 0.0

	for i in _placed.size():
		var record: Dictionary = _placed[i]
		if bool(record.get("locked", false)):
			continue  # A building in a Mandatory Meeting produces nothing.
		var entry: Dictionary = record["entry"] as Dictionary
		var produced: Dictionary = _as_dict(entry.get("produces", {}))
		var source_hex: Vector2i = _hex_of(record)
		var output_multipliers: Dictionary = _as_dict(record.get("output_multipliers", {}))

		# Typed production is authoritative and is never double-counted. An
		# `output` ability multiplies only THIS building's authored resource.
		var typed: Dictionary = EffectSchema.parse(produced).get("resources", {})
		for key in typed.keys():
			var name: String = str(key)
			var factor: float = float(output_multipliers.get(name, 1.0))
			_merge_deltas(deltas, {name: float(typed[key]) * factor})

		# Base prose and the CACHED parsed prose of applied upgrades travel the
		# same delta / decay / area / conversion pipeline. No upgrade string is
		# re-parsed here, and economy never keyword-matches authored text.
		_apply_effect_source(
			source_hex, _as_dict(record.get("base_effects", {})), produced, deltas
		)
		for ability_entry in _active_abilities:
			if int(ability_entry.get("placed_index", -1)) != i:
				continue
			var parsed_v: Variant = ability_entry.get("parsed", {})
			if typeof(parsed_v) == TYPE_DICTIONARY and not (parsed_v as Dictionary).is_empty():
				_apply_effect_source(source_hex, parsed_v as Dictionary, produced, deltas)

		# All 14 ability kinds dispatch deterministically from cached state.
		for ability_entry in _active_abilities:
			if int(ability_entry.get("placed_index", -1)) != i:
				continue
			_apply_ability(ability_entry, deltas)

	# Contract v4 consumers. These read the replayed ledger every tick, which
	# is what turns a purchased rank into a durable simulation change:
	#   heal        -> regenerates the unit's HP toward its (boosted) cap
	#   gather      -> scales that unit's per-tick resource deltas
	for unit in _units:
		var heal_rate: float = maxf(0.0, _num(unit.get("heal_rate", 0.0)))
		if heal_rate > 0.0:
			var stats_v: Variant = unit.get("stats", null)
			if typeof(stats_v) == TYPE_DICTIONARY:
				var stats: Dictionary = stats_v as Dictionary
				var cap: float = maxf(_num(stats.get("max_hp", 0.0)), _num(stats.get("hp", 0.0)))
				stats["hp"] = minf(cap, _num(stats.get("hp", 0.0)) + heal_rate)
		var gather: Dictionary = _as_dict(unit.get("gather_multipliers", {}))
		var unit_deltas_v: Variant = unit.get("deltas", null)
		if not gather.is_empty() and typeof(unit_deltas_v) == TYPE_DICTIONARY:
			var unit_deltas: Dictionary = unit_deltas_v as Dictionary
			for key in unit_deltas.keys():
				var resource: String = str(key)
				if gather.has(resource):
					unit_deltas[resource] = _num(unit_deltas[resource]) * _num(gather[resource])

	# xp_boost scales the per-unit xp deltas routed by area prose this tick.
	for unit in _units:
		var boost: float = float(unit.get("xp_boost", 0.0))
		if boost <= 0.0:
			continue
		var unit_deltas_v: Variant = unit.get("deltas", null)
		if typeof(unit_deltas_v) != TYPE_DICTIONARY:
			continue
		var unit_deltas: Dictionary = unit_deltas_v as Dictionary
		if unit_deltas.has("xp"):
			unit_deltas["xp"] = float(unit_deltas["xp"]) * (1.0 + boost / 100.0)

	# Faction traits apply once globally, not once per building.
	_merge_deltas(deltas, _trait_deltas)

	if _upkeep > 0.0:
		deltas["approvals"] = float(deltas.get("approvals", 0.0)) - _upkeep

	# saturation_relief is subtracted BEFORE density/integrity is recomputed.
	if _relief_this_tick > 0.0:
		_saturation = clampf(_saturation - _relief_this_tick, 0.0, SATURATION_MAX)
	var density: int = _count_adjacent_pairs()
	_saturation = clampf(
		_saturation + float(density) * SATURATION_PER_ADJACENCY - SATURATION_DECAY,
		0.0, SATURATION_MAX
	)
	deltas["reality_integrity"] = float(deltas.get("reality_integrity", 0.0)) - (
		_saturation * SATURATION_INTEGRITY_RATE
	)

	for key in deltas.keys():
		var name: String = str(key)
		if RESOURCE_KEYS.has(name):
			_resources[name] = float(_resources.get(name, 0.0)) + float(deltas[key])

	if float(_resources.get("patience", 0.0)) <= 0.0:
		_convene_mandatory_meeting()

	_clamp_resources()
	_emit_resources()


## -------------------------------------------------------------------------
## Resource API
## -------------------------------------------------------------------------

func get_resources() -> Dictionary:
	return (_resources as Dictionary).duplicate(true)


## Extra cost charged to opponents for every action (Red Tape Doctrine).
## Kept positive as a magnitude; the host scene decides whose pool to debit.
func get_enemy_costs() -> Dictionary:
	return (_enemy_costs as Dictionary).duplicate(true)


## Gap 2: per-unit, per-tick deltas from area-limited prose effects, keyed by
## unit id. The presentation layer reads this; the sim never touches its nodes.
func get_unit_deltas() -> Dictionary:
	var out: Dictionary = {}
	for unit in _units:
		var id: String = str(unit.get("id", ""))
		if id.is_empty():
			continue
		out[id] = _as_dict(unit.get("deltas", {})).duplicate(true)
	return out


## Gap 2/3: read-only snapshots of tracked units, including their hex, current
## role/stats and conversion flag. Contract v3: applied aura_buff stats are
## merged into `stats`, and shield/heal/xp/decoy flags are exposed alongside.
## Safe for the map to poll each frame.
func get_tracked_units() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for unit in _units:
		var stats: Dictionary = _as_dict(unit.get("stats", {})).duplicate(true)
		var buffs: Dictionary = _as_dict(unit.get("buffs", {}))
		for key in buffs.keys():
			var stat: String = str(key)
			stats[stat] = float(stats.get(stat, 0.0)) + float(buffs[key])
		out.append({
			"id": str(unit.get("id", "")),
			"role": str(unit.get("role", "")),
			"stats": stats,
			"buffs": buffs.duplicate(true),
			"hex": _hex_of(unit),
			"deltas": _as_dict(unit.get("deltas", {})).duplicate(true),
			"converted": bool(unit.get("converted", false)),
			"shield": float(unit.get("shield", 0.0)),
			"shielded": bool(unit.get("shielded", false)),
			"heal_rate": float(unit.get("heal_rate", 0.0)),
			"healed": bool(unit.get("healed", false)),
			"xp_boost": float(unit.get("xp_boost", 0.0)),
			"is_decoy": bool(unit.get("is_decoy", false)) or bool(unit.get("decoy_field", false)),
			# Contract v4: the replayed ledger and every derived scalar are part
			# of the authoritative snapshot read by Combat, HUD and QA gates.
			"unit_upgrade_level": int(unit.get("unit_upgrade_level", 0)),
			"unit_upgrades": _as_array(unit.get("unit_upgrades", [])).duplicate(),
			"unit_upgrade_effects": _as_dict(unit.get("unit_upgrade_effects", {})).duplicate(true),
			"gather_multipliers": _as_dict(unit.get("gather_multipliers", {})).duplicate(true),
			"build_speed_percent": _num(unit.get("build_speed_percent", 0.0)),
			"repair_rate": _num(unit.get("repair_rate", 0.0)),
			"vision_radius": _num(unit.get("vision_radius", 0.0)),
			"transport_capacity": _num(unit.get("transport_capacity", 0.0)),
			"morale": _num(unit.get("morale", 0.0)),
			"unlocked_abilities": _as_array(unit.get("unlocked_abilities", [])).duplicate(),
		})
	return out


## Seed a starting pool (the map uses this to afford its two starter shells).
func grant(resources: Dictionary) -> void:
	for key in resources.keys():
		var name: String = str(key)
		if RESOURCE_KEYS.has(name):
			_resources[name] = float(_resources.get(name, 0.0)) + float(resources[key])
	_clamp_resources()
	_emit_resources()


func get_saturation() -> float:
	return _saturation


func get_reality_integrity() -> float:
	return clampf(float(_resources.get("reality_integrity", REALITY_MAX)), 0.0, REALITY_MAX)


## 0 = calm, 1 = maximum surreal-event pressure. EventDirector can read this.
func get_surreal_pressure() -> float:
	return clampf(1.0 - get_reality_integrity() / REALITY_MAX, 0.0, 1.0)


func get_tick_number() -> int:
	return _tick


func spend(cost: Dictionary) -> bool:
	for key in cost.keys():
		var name: String = str(key)
		if not RESOURCE_KEYS.has(name):
			continue
		if _num(cost[key]) > 0.0 and float(_resources.get(name, 0.0)) + 0.000001 < _num(cost[key]):
			return false
	for key in cost.keys():
		var cost_key: String = str(key)
		if not RESOURCE_KEYS.has(cost_key):
			continue
		_resources[cost_key] = float(_resources.get(cost_key, 0.0)) - _num(cost[key])
	_clamp_resources()
	_emit_resources()
	return true


func add_resource(key: String, amount: float) -> void:
	if not RESOURCE_KEYS.has(key):
		return
	_resources[key] = float(_resources.get(key, 0.0)) + amount
	_clamp_resources()
	_emit_resources()


func delta_resource(key: String, amount: float) -> void:
	add_resource(key, amount)


func add_patience(amount: float) -> void:
	add_resource("patience", amount)


func drain_patience(amount: float) -> void:
	add_resource("patience", -absf(amount))


func set_reality_integrity(value: float) -> void:
	if not RESOURCE_KEYS.has("reality_integrity"):
		return
	_resources["reality_integrity"] = clampf(value, 0.0, REALITY_MAX)
	_emit_resources()


func add_saturation(amount: float) -> void:
	_saturation = clampf(_saturation + amount, 0.0, SATURATION_MAX)


func is_hex_locked(hex: Vector2i) -> bool:
	var record: Variant = _placed_by_hex.get(_hex_key(hex), null)
	if record == null:
		return false
	return bool((record as Dictionary).get("locked", false))


func get_placed_buildings() -> Array[Dictionary]:
	return _placed.duplicate()


func get_chute_count() -> int:
	return _chutes.size()


## -------------------------------------------------------------------------
## Contract v3 — building upgrades (all deterministic, no engine RNG)
## -------------------------------------------------------------------------

## Authored upgrades for a building role, ordered by level. Snapshots only.
func get_building_upgrades(building_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var source_v: Variant = _upgrades_by_id.get(building_id, null)
	if typeof(source_v) != TYPE_ARRAY:
		return out
	for item in (source_v as Array):
		if typeof(item) == TYPE_DICTIONARY:
			out.append((item as Dictionary).duplicate(true))
	return out


func _record_at(hex: Vector2i) -> Dictionary:
	var record_v: Variant = _placed_by_hex.get(_hex_key(hex), null)
	if typeof(record_v) == TYPE_DICTIONARY:
		return record_v as Dictionary
	return {}


## 0 = base building, 5 = fully upgraded.
## The price the player actually pays for the next upgrade, including any
## `discount` ability already filed by earlier ranks. The HUD shows this so the
## advertised cost never differs from the amount `upgrade_building` spends.
func get_effective_upgrade_cost(hex: Vector2i) -> Dictionary:
	var next_up: Dictionary = get_next_upgrade(hex)
	if next_up.is_empty():
		return {}
	return _effective_upgrade_cost(_as_dict(next_up.get("cost", {})))


func get_upgrade_level(hex: Vector2i) -> int:
	var record: Dictionary = _record_at(hex)
	if record.is_empty():
		return 0
	return maxi(0, int(record.get("level", 0)))


## The next strictly sequential upgrade, or {} when maxed / unknown.
func get_next_upgrade(hex: Vector2i) -> Dictionary:
	var record: Dictionary = _record_at(hex)
	if record.is_empty():
		return {}
	var next_level: int = get_upgrade_level(hex) + 1
	for upgrade in get_building_upgrades(str(record.get("id", ""))):
		if int(upgrade.get("level", 0)) == next_level:
			return upgrade
	return {}


## A `discount` ability reduces only the paperwork cost of LATER upgrades.
func _effective_upgrade_cost(cost: Dictionary) -> Dictionary:
	var out: Dictionary = cost.duplicate(true)
	if _discount_percent > 0.0:
		var factor: float = clampf(1.0 - _discount_percent / 100.0, 0.0, 1.0)
		if out.has("paperwork"):
			out["paperwork"] = maxf(0.0, _num(out["paperwork"]) * factor)
	return out


## Sequence + spendable cost + affordability (including discount).
func can_upgrade(hex: Vector2i, upgrade_id: String) -> bool:
	var record: Dictionary = _record_at(hex)
	if record.is_empty():
		return false
	var cached_v: Variant = _upgrade_cache.get(upgrade_id, null)
	if typeof(cached_v) != TYPE_DICTIONARY:
		return false
	var raw_v: Variant = (cached_v as Dictionary).get("raw", {})
	if typeof(raw_v) != TYPE_DICTIONARY:
		return false
	var upgrade: Dictionary = raw_v as Dictionary
	if upgrade.is_empty() or str(upgrade.get("id", "")) != upgrade_id:
		return false
	if int(upgrade.get("level", 0)) != get_upgrade_level(hex) + 1:
		return false
	var cost: Dictionary = _effective_upgrade_cost(_as_dict(upgrade.get("cost", {})))
	for key in cost.keys():
		var name: String = str(key)
		if not RESOURCE_KEYS.has(name):
			continue
		if _num(cost[key]) > 0.0 and float(_resources.get(name, 0.0)) + 0.000001 < _num(cost[key]):
			return false
	return true


## Spend via the existing resource plumbing, append the id, bump the level,
## refresh derived state and emit building_upgraded for the live rank change.
func upgrade_building(hex: Vector2i, upgrade_id: String) -> bool:
	if not can_upgrade(hex, upgrade_id):
		return false
	var cached: Dictionary = _upgrade_cache[upgrade_id] as Dictionary
	var upgrade: Dictionary = cached.get("raw", {}) as Dictionary
	var level: int = get_upgrade_level(hex) + 1
	if not spend(_effective_upgrade_cost(_as_dict(upgrade.get("cost", {})))):
		return false
	var record: Dictionary = _record_at(hex)
	var applied_v: Variant = record.get("upgrades", null)
	if typeof(applied_v) != TYPE_ARRAY:
		applied_v = []
		record["upgrades"] = applied_v
	(applied_v as Array).append(upgrade_id)
	record["level"] = level
	_rebuild_upgrade_state()
	building_upgraded.emit(hex, upgrade.duplicate(true), level)
	return true


## Negative enemy stat verdicts from applied `aura_debuff` upgrades.
func get_enemy_debuffs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in _enemy_debuffs:
		out.append(item.duplicate(true))
	return out


## Reveal sources from applied `vision` upgrades (buildings) plus every unit
## whose v4 vision rank grants a radius. Units are replayed before this is read.
func get_vision_sources() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in _vision_sources:
		out.append(item.duplicate(true))
	for unit in _units:
		var radius: int = int(_num(unit.get("vision_radius", 0.0)))
		if radius <= 0:
			continue
		out.append({
			"id": str(unit.get("id", "")),
			"building_id": "",
			"hex": _hex_of(unit),
			"radius": radius,
			"name": "unit vision",
		})
	return out


## -------------------------------------------------------------------------
## Contract v3 — upgrade indexing, cached parse and ability dispatch
## -------------------------------------------------------------------------

## Parse every authored upgrade once per match. EffectSchema remains the only
## prose interpreter; the typed ability object is normalised (not re-read) by
## parse() and cached verbatim for the whole tick loop.
func _index_upgrades() -> void:
	for building_id in _building_entries.keys():
		var entry: Dictionary = _building_entries[building_id] as Dictionary
		var raw_upgrades: Variant = entry.get("upgrades", [])
		if typeof(raw_upgrades) != TYPE_ARRAY:
			continue
		var authored: Array[Dictionary] = []
		for item in (raw_upgrades as Array):
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var upgrade: Dictionary = (item as Dictionary).duplicate(true)
			var uid: String = str(upgrade.get("id", "")).strip_edges()
			if uid.is_empty():
				continue
			authored.append(upgrade)
		# Contract v3 authors `level`. A dossier may instead ship `tier` or rely
		# on authored order; normalise once here so the public API is stable.
		for u_i in authored.size():
			var authored_upgrade: Dictionary = authored[u_i]
			var normalised_level: int = int(authored_upgrade.get("level", 0))
			if normalised_level <= 0:
				normalised_level = int(authored_upgrade.get("tier", 0))
			if normalised_level <= 0:
				normalised_level = u_i + 1
			authored_upgrade["level"] = normalised_level
		authored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a.get("level", 0)) < int(b.get("level", 0))
		)
		if authored.is_empty():
			continue
		_upgrades_by_id[building_id] = authored
		for upgrade in authored:
			var parsed: Dictionary = EffectSchema.parse(upgrade)
			_upgrade_cache[str(upgrade.get("id", ""))] = {
				"raw": upgrade,
				"parsed": parsed,
				"ability": _as_dict(parsed.get("ability", {})),
			}


## Rebuild every derived ability state from the upgrades actually applied.
## Called on configure/place/upgrade only — never per tick — so the tick loop
## is deterministic and cheap. Stored dict references track moving units.
func _rebuild_upgrade_state() -> void:
	_active_abilities.clear()
	_enemy_debuffs.clear()
	_vision_sources.clear()
	_discount_percent = 0.0
	for i in _placed.size():
		var record: Dictionary = _placed[i]
		record["immune"] = false
		record["output_multipliers"] = {}
		var applied: Variant = record.get("upgrades", [])
		if typeof(applied) != TYPE_ARRAY:
			continue
		for id_v in (applied as Array):
			var uid: String = str(id_v)
			var cached_v: Variant = _upgrade_cache.get(uid, null)
			if typeof(cached_v) != TYPE_DICTIONARY:
				continue
			var cached: Dictionary = cached_v as Dictionary
			var ability: Dictionary = _as_dict(cached.get("ability", {}))
			if ability.is_empty():
				continue
			var kind: String = str(ability.get("kind", "")).strip_edges().to_lower()
			var params: Dictionary = _as_dict(ability.get("params", {}))
			_active_abilities.append({
				"placed_index": i,
				"record": record,
				"hex": _hex_of(record),
				"building_id": str(record.get("id", "")),
				"upgrade_id": uid,
				"kind": kind,
				"ability": ability,
				"params": params,
				"parsed": cached.get("parsed", {}),
			})
			match kind:
				"output":
					var resource_key: String = str(params.get("resource", "")).strip_edges()
					if RESOURCE_KEYS.has(resource_key):
						var factors_v: Variant = record.get("output_multipliers", {})
						if typeof(factors_v) != TYPE_DICTIONARY:
							factors_v = {}
							record["output_multipliers"] = factors_v
						var factors: Dictionary = factors_v as Dictionary
						var bump: float = 1.0 + _num(params.get("percent", 0.0)) / 100.0
						factors[resource_key] = float(factors.get(resource_key, 1.0)) * bump
				"discount":
					_discount_percent += maxf(0.0, _num(params.get("percent", 0.0)))
				"immunity":
					record["immune"] = true
				"aura_debuff":
					var debuff_stat: String = str(params.get("stat", "")).strip_edges()
					if not debuff_stat.is_empty():
						_enemy_debuffs.append({
							"id": uid,
							"building_id": str(record.get("id", "")),
							"hex": _hex_of(record),
							"radius": maxi(0, int(params.get("radius", 0))),
							"kind": kind,
							"stat": debuff_stat,
							# Authored magnitude is positive; enemy verdicts are negative.
							"amount": -absf(_num(params.get("amount", 0.0))),
							"name": str(ability.get("name", "")),
						})
				"vision":
					_vision_sources.append({
						"id": uid,
						"building_id": str(record.get("id", "")),
						"hex": _hex_of(record),
						"radius": maxi(0, int(params.get("radius", 0))),
						"name": str(ability.get("name", "")),
					})


## One parsed effect source through the base delta pipeline. Used for the
## cached base prose and for each applied upgrade's cached prose alike.
func _apply_effect_source(
	origin: Vector2i, parsed: Dictionary, produced: Dictionary, deltas: Dictionary
) -> void:
	if parsed.is_empty():
		return
	var prose_deltas: Dictionary = {}
	var resources_v: Variant = parsed.get("resources", {})
	if typeof(resources_v) == TYPE_DICTIONARY:
		for key in (resources_v as Dictionary).keys():
			var name: String = str(key)
			if not produced.has(name):
				prose_deltas[name] = float((resources_v as Dictionary)[key])

	# "% of stored" prose is a decay rate against the pool at tick start.
	var decay_v: Variant = parsed.get("decay", {})
	if typeof(decay_v) == TYPE_DICTIONARY:
		for key in (decay_v as Dictionary).keys():
			var decay_key: String = str(key)
			if not RESOURCE_KEYS.has(decay_key):
				continue
			var spec_v: Variant = (decay_v as Dictionary)[key]
			if typeof(spec_v) != TYPE_DICTIONARY:
				continue
			var spec: Dictionary = spec_v as Dictionary
			var rate: float = float(spec.get("rate", 0.0))
			var scale: float = EffectSchema.rate_scale(str(spec.get("period", "")))
			var loss: float = float(_resources.get(decay_key, 0.0)) * rate * scale
			prose_deltas[decay_key] = float(prose_deltas.get(decay_key, 0.0)) - loss

	# Area-limited prose routes to tracked units inside the radius, never the
	# global pool. Conversion stays in EffectSchema and the sim-owned LCG.
	var area: int = maxi(0, int(parsed.get("area", 0)))
	if area > 0:
		for unit in _units:
			if _hex_distance(origin, _hex_of(unit)) > area:
				continue
			var accum_v: Variant = unit.get("deltas", null)
			if typeof(accum_v) != TYPE_DICTIONARY:
				accum_v = {}
				unit["deltas"] = accum_v
			_merge_deltas(accum_v as Dictionary, prose_deltas)
	else:
		_merge_deltas(deltas, prose_deltas)

	_apply_conversions({"hex": origin}, parsed)
	var flags: Array = parsed.get("flags", [])
	if flags.has("saturation"):
		_saturation = clampf(_saturation + 0.5, 0.0, SATURATION_MAX)
	if flags.has("aura"):
		_saturation = clampf(_saturation + 0.1, 0.0, SATURATION_MAX)


## Tracked friendly units inside a hex radius of the owning building. Unknown
## hexes are outside every radius, so an unplaced source never affects units.
func _units_in_radius(origin: Vector2i, radius: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var r: int = maxi(0, radius)
	for unit in _units:
		if _hex_distance(origin, _hex_of(unit)) <= r:
			out.append(unit)
	return out


## Deterministic dispatch of the closed 14-kind ability enum (plan §2.1).
func _apply_ability(entry: Dictionary, deltas: Dictionary) -> void:
	var kind: String = str(entry.get("kind", ""))
	var params: Dictionary = _as_dict(entry.get("params", {}))
	var origin: Vector2i = entry.get("hex", UNKNOWN_HEX)
	match kind:
		"output":
			# Applied to typed produces before the delta pipeline; see the
			# per-record output_multipliers built in _rebuild_upgrade_state().
			pass
		"aura_buff":
			var buff_stat: String = str(params.get("stat", "")).strip_edges()
			if not buff_stat.is_empty():
				var buff_amount: float = absf(_num(params.get("amount", 0.0)))
				for unit in _units_in_radius(origin, int(params.get("radius", 0))):
					var buffs_v: Variant = unit.get("buffs", null)
					if typeof(buffs_v) != TYPE_DICTIONARY:
						buffs_v = {}
						unit["buffs"] = buffs_v
					var buffs: Dictionary = buffs_v as Dictionary
					buffs[buff_stat] = float(buffs.get(buff_stat, 0.0)) + buff_amount
		"aura_debuff":
			# Negative enemy verdicts are rebuilt state (get_enemy_debuffs).
			pass
		"shield":
			var shield_amount: float = maxf(0.0, _num(params.get("amount", 0.0)))
			for unit in _units_in_radius(origin, int(params.get("radius", 0))):
				unit["shield"] = float(unit.get("shield", 0.0)) + shield_amount
				unit["shielded"] = true
		"vision":
			# Reveal sources are rebuilt state (get_vision_sources).
			pass
		"heal":
			var heal_amount: float = maxf(0.0, _num(params.get("amount", 0.0)))
			for unit in _units_in_radius(origin, int(params.get("radius", 0))):
				unit["heal_rate"] = float(unit.get("heal_rate", 0.0)) + heal_amount
				unit["healed"] = true
				var stats_v: Variant = unit.get("stats", null)
				if typeof(stats_v) != TYPE_DICTIONARY:
					stats_v = {}
					unit["stats"] = stats_v
				var stats: Dictionary = stats_v as Dictionary
				var current_hp: float = float(stats.get("hp", 0.0)) + heal_amount
				var cap_v: Variant = stats.get("max_hp", null)
				if typeof(cap_v) == TYPE_FLOAT or typeof(cap_v) == TYPE_INT:
					current_hp = minf(current_hp, maxf(0.0, float(cap_v)))
				stats["hp"] = current_hp
		"xp_boost":
			var boost_percent: float = maxf(0.0, _num(params.get("percent", 0.0)))
			for unit in _units_in_radius(origin, int(params.get("radius", 0))):
				unit["xp_boost"] = float(unit.get("xp_boost", 0.0)) + boost_percent
		"saturation_relief":
			_relief_this_tick += maxf(0.0, _num(params.get("amount", 0.0)))
		"discount":
			# Rebuilt into _discount_percent; affects only LATER upgrades.
			pass
		"decoy_field":
			for unit in _units_in_radius(origin, int(params.get("radius", 0))):
				unit["decoy_field"] = true
		"immunity":
			# Rebuilt into record["immune"]; excluded from meeting selection.
			pass
		"automation":
			var ticks: int = maxi(1, int(params.get("ticks", 1)))
			if _tick % ticks == 0:
				var burst_key: String = str(params.get("resource", "")).strip_edges()
				if RESOURCE_KEYS.has(burst_key):
					deltas[burst_key] = float(deltas.get(burst_key, 0.0)) + maxf(
						0.0, _num(params.get("amount", 0.0))
					)
		"ward":
			var ward_amount: float = maxf(0.0, _num(params.get("amount", 0.0)))
			deltas["reality_integrity"] = float(deltas.get("reality_integrity", 0.0)) + ward_amount
		"morale":
			var morale_amount: float = maxf(0.0, _num(params.get("amount", 0.0)))
			deltas["patience"] = float(deltas.get("patience", 0.0)) + morale_amount


## -------------------------------------------------------------------------
## Internals
## -------------------------------------------------------------------------

func _fresh_resources() -> Dictionary:
	var values: Dictionary = {}
	for key in RESOURCE_KEYS:
		values[key] = 0.0
	values["patience"] = PATIENCE_MAX
	values["reality_integrity"] = REALITY_MAX
	return values


func _emit_resources() -> void:
	resources_changed.emit(get_resources())


func _clamp_resources() -> void:
	for key in RESOURCE_KEYS:
		var value: float = float(_resources.get(key, 0.0))
		if key == "patience":
			value = clampf(value, 0.0, PATIENCE_MAX)
		elif key == "reality_integrity":
			value = clampf(value, 0.0, REALITY_MAX)
		else:
			value = maxf(value, 0.0)
		_resources[key] = value


func _merge_deltas(target: Dictionary, extra: Variant) -> void:
	if typeof(extra) != TYPE_DICTIONARY:
		return
	for key in (extra as Dictionary).keys():
		var name: String = str(key)
		if not RESOURCE_KEYS.has(name):
			continue
		target[name] = float(target.get(name, 0.0)) + _num((extra as Dictionary)[key])


func _convene_mandatory_meeting() -> void:
	# Reset first so a locked building cannot trigger a meeting every tick.
	_resources["patience"] = PATIENCE_AFTER_MEETING
	_saturation = clampf(_saturation + 2.0, 0.0, SATURATION_MAX)

	var candidates: Array[int] = []
	for i in _placed.size():
		# `immunity` exempts only the building that owns the upgrade.
		if bool(_placed[i].get("locked", false)) or bool(_placed[i].get("immune", false)):
			continue
		candidates.append(i)
	if candidates.is_empty():
		return

	var index: int = candidates[_next_random() % candidates.size()]
	var record: Dictionary = _placed[index]
	record["locked"] = true
	record["lock_ticks_left"] = LOCK_TICKS
	building_locked.emit(str(record.get("id", "")), MANDATORY_MEETING_SECONDS)


func _unlock_buildings() -> void:
	# Contract v4: repair/build_speed ranks shorten procedural downtime. The
	# sum is clamped so a stack of ranks cannot unlock a meeting in one tick.
	var recovery: int = 0
	for unit in _units:
		recovery += int(_num(unit.get("repair_rate", 0.0))) + \
			int(_num(unit.get("build_speed_percent", 0.0)))
	recovery = mini(recovery, 20)
	for record in _placed:
		if bool(record.get("locked", false)):
			record["lock_ticks_left"] = maxi(
				0, int(record.get("lock_ticks_left", 0)) - 1 - recovery
			)
			if int(record["lock_ticks_left"]) <= 0:
				record["locked"] = false
				record["lock_ticks_left"] = 0


func _count_adjacent_pairs() -> int:
	var pairs: int = 0
	for i in _placed.size():
		var first: Vector2i = _placed[i]["hex"]
		for j in range(i + 1, _placed.size()):
			var second: Vector2i = _placed[j]["hex"]
			if _hex_distance(first, second) == 1:
				pairs += 1
	return pairs


func _hex_distance(a: Vector2i, b: Vector2i) -> int:
	var dq: int = a.x - b.x
	var dr: int = a.y - b.y
	return int((abs(dq) + abs(dq + dr) + abs(dr)) / 2)


func _hex_key(hex: Vector2i) -> String:
	return "%d,%d" % [hex.x, hex.y]


func _edge_key(from: Vector2i, to: Vector2i) -> String:
	var a: String = _hex_key(from)
	var b: String = _hex_key(to)
	if a < b:
		return a + "|" + b
	return b + "|" + a


## Small linear congruential generator: deterministic across runs and replays,
## unlike the engine's global RNG.
func _seed_rng(id: String) -> void:
	var seed_value: int = 7
	for i in id.length():
		seed_value = (seed_value * 31 + id.unicode_at(i)) % 2147483648
	_rng_state = maxi(seed_value, 1)


func _next_random() -> int:
	_rng_state = (_rng_state * 1103515245 + 12345) % 2147483648
	return _rng_state


## Public handle on the existing match-seeded LCG. GameDirector hands this to
## Mimicry so Fax Oracle blank rulings come from the same deterministic stream
## as meetings and conversions instead of the engine's global RNG.
func next_random() -> int:
	return _next_random()


func _as_array(value: Variant) -> Array:
	if typeof(value) == TYPE_ARRAY:
		return value as Array
	return []


func _as_dict(value: Variant) -> Dictionary:
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}


func _num(value: Variant) -> float:
	if typeof(value) == TYPE_BOOL:
		return 1.0 if (value as bool) else 0.0
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return float(value)
	return str(value).to_float()


## Gap 2/3: the map registers a 2-int [q, r] array; accept Vector2i as well so
## direct sim callers are not forced into one shape.
func _unit_hex(unit: Dictionary) -> Vector2i:
	var raw: Variant = unit.get("hex", null)
	if typeof(raw) == TYPE_ARRAY:
		var coords: Array = raw as Array
		if coords.size() >= 2:
			return Vector2i(int(_num(coords[0])), int(_num(coords[1])))
	return _hex_of(unit)


## Read a hex out of a tracked record; unknown hexes are outside every area.
func _hex_of(record: Dictionary) -> Vector2i:
	var raw: Variant = record.get("hex", null)
	if typeof(raw) == TYPE_VECTOR2I:
		return raw as Vector2i
	return UNKNOWN_HEX


## Gap 3: resolve the parsed "N% chance/tick to become <role>" aura over tracked
## units inside the building's radius. "Auditors cannot attack, but can audit"
## is expressed as sim-owned stats (attack 0, can_attack false, audit true) and a
## role change; presentation reads them via get_tracked_units(). Uses the same
## deterministic LCG as meetings and converts each unit at most once.
func _apply_conversions(building: Dictionary, prose: Dictionary) -> void:
	var conversion_v: Variant = prose.get("conversion", {})
	if typeof(conversion_v) != TYPE_DICTIONARY:
		return
	var conversion: Dictionary = conversion_v as Dictionary
	if conversion.is_empty():
		return
	var role: String = str(conversion.get("role", "")).strip_edges().to_lower()
	if role.is_empty():
		return
	var chance: float = clampf(float(conversion.get("chance", 0.0)), 0.0, 1.0)
	if chance <= 0.0:
		return
	var area: int = maxi(0, int(prose.get("area", 0)))
	var origin: Vector2i = _hex_of(building)
	for unit in _units:
		if bool(unit.get("converted", false)):
			continue
		if area > 0 and _hex_distance(origin, _hex_of(unit)) > area:
			continue
		if float(_next_random() % 1000) / 1000.0 >= chance:
			continue
		unit["converted"] = true
		unit["role"] = role
		var stats_v: Variant = unit.get("stats", null)
		if typeof(stats_v) != TYPE_DICTIONARY:
			stats_v = {}
			unit["stats"] = stats_v
		var stats: Dictionary = stats_v as Dictionary
		stats["attack"] = 0.0
		stats["can_attack"] = false
		stats["audit"] = true
