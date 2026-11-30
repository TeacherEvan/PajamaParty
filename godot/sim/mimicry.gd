## mimicry.gd — Cargo Cult Confederacy MIMICRY (the facsimile engine).
##
## Real-time, never turn-based. Filing a copy starts a 15-tick rehearsal; the
## replica spawns when the rehearsal completes or when it is stamped early.
## Replicas are hollow by design: 70% of source stats (floor, min 1), 40% of
## source production, a borrowed name and role, and the source hex. Victory is
## meant to come from confusion (targeting decoys), never from raw stats.
##
## This node never touches the scene tree. Presentation reads snapshots through
## get_copy_queue()/get_replicas() and listens to the signals below. All prose
## interpretation lives in effect_schema.gd; this file only consumes its
## structured verdicts.
##
## Usage:
##   const Mimicry = preload("res://sim/mimicry.gd")
##   var mimicry: Node = Mimicry.new()
##   add_child(mimicry)
##   mimicry.configure(faction)
##   clock.tick.connect(mimicry.on_tick)
##   var id: int = mimicry.copy_target(enemy_unit.to_dict())
##   var result: Dictionary = mimicry.stamp_copy(id)

extends Node

signal replicas_changed(replicas: Array[Dictionary])
signal replica_spawned(replica: Dictionary)
signal copy_filed(copy_id: int, source_id: String)
signal blank_ruling(ruling: Dictionary)

const EffectSchema = preload("res://sim/effect_schema.gd")

## 15 ticks at 10 Hz = ~1.5 s of counterplay, per the design plan.
const REHEARSAL_TICKS: int = 15
const STAT_RATIO: float = 0.7
const PRODUCTION_RATIO: float = 0.4
const MIN_STAT: int = 1
## "Periodically receive a random agenda card from the Fax Oracle" has no
## authored cadence; 200 ticks = 20 s of real time.
const FAX_RULING_PERIOD_TICKS: int = 200
const MAX_RULINGS: int = 20
const UNKNOWN_HEX: Vector2i = Vector2i(-9999999, -9999999)

var faction_id: String = ""

var _faction: Dictionary = {}
var _active: bool = false
var _tick: int = 0
var _queue: Array[Dictionary] = []
var _replicas: Array[Dictionary] = []
var _rulings: Array[Dictionary] = []
var _next_copy_id: int = 1
var _next_replica_id: int = 1
var _next_ruling_id: int = 1

## Structured EffectSchema verdicts, resolved once per configure().
var _mimicry_hook: Dictionary = {}
var _blank_ruling_hook: Dictionary = {}
var _shrine_ids: Array[String] = []
## Shrine hex positions derived from a single placed-buildings read per tick.
## Reused by every replica (and any replica created this tick) so fidelity
## recomputation never deep-copies the placed array per replica.
var _shrine_hexes: Array[Vector2i] = []
var _fax_building_ids: Array[String] = []
var _fax_trait_source: bool = false
var _ruling_source_id: String = ""
var _shrine_area: int = EffectSchema.NEARBY_AREA_RADIUS
var _fidelity_multiplier: float = EffectSchema.MIMICRY_FIDELITY_MULTIPLIER

## Injected by GameDirector: the economy's match-seeded LCG and placed-building
## snapshots. Both are data access only — no node tree traversal.
var _economy: Node = null
var _rng_callable: Callable = Callable()
var _own_rng_state: int = 1


## Fresh match (also used by the runtime faction swap). Resets every piece of
## mimicry state; Hegemony has no authored hooks, so it stays completely inert.
func configure(faction: Dictionary) -> void:
	_faction = faction.duplicate(true)
	faction_id = str(_faction.get("id", "")).strip_edges()

	_queue.clear()
	_replicas.clear()
	_rulings.clear()
	_tick = 0
	_next_copy_id = 1
	_next_replica_id = 1
	_next_ruling_id = 1
	_mimicry_hook.clear()
	_blank_ruling_hook.clear()
	_shrine_ids.clear()
	_shrine_hexes.clear()
	_fax_building_ids.clear()
	_fax_trait_source = false
	_ruling_source_id = ""
	_shrine_area = EffectSchema.NEARBY_AREA_RADIUS
	_fidelity_multiplier = EffectSchema.MIMICRY_FIDELITY_MULTIPLIER
	_seed_own_rng(faction_id)

	# Traits and buildings are the sim-relevant authored sources. Hero/ability
	# prose is flavour for this slice and deliberately does not activate hooks.
	# Buildings are parsed first so the Fax Oracle Tower's authored
	# "blank ruling" string wins over the vaguer fax_divination trait prose.
	for section in ["buildings", "traits"]:
		for item in _as_array(_faction.get(section, [])):
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = item as Dictionary
			var raw_effects: Variant = entry.get("effects", null)
			if raw_effects == null:
				raw_effects = entry.get("effect", "")
			var parsed: Dictionary = EffectSchema.parse(raw_effects)
			var mimicry_v: Variant = parsed.get("mimicry", {})
			if _mimicry_hook.is_empty() and typeof(mimicry_v) == TYPE_DICTIONARY:
				if not (mimicry_v as Dictionary).is_empty():
					_mimicry_hook = (mimicry_v as Dictionary).duplicate(true)
					var area_v: Variant = _mimicry_hook.get("area", _shrine_area)
					_shrine_area = maxi(0, int(area_v))
					var multiplier_v: Variant = _mimicry_hook.get("fidelity_multiplier", _fidelity_multiplier)
					_fidelity_multiplier = maxf(1.0, float(multiplier_v))
					if section == "buildings":
						_append_unique_string(_shrine_ids, str(entry.get("id", "")))
			var ruling_v: Variant = parsed.get("blank_ruling", {})
			if not (typeof(ruling_v) == TYPE_DICTIONARY and not (ruling_v as Dictionary).is_empty()):
				continue
			if section == "buildings":
				_append_unique_string(_fax_building_ids, str(entry.get("id", "")))
				if _blank_ruling_hook.is_empty():
					_blank_ruling_hook = (ruling_v as Dictionary).duplicate(true)
					_ruling_source_id = str(entry.get("id", ""))
			else:
				_fax_trait_source = true
				if _blank_ruling_hook.is_empty():
					_blank_ruling_hook = (ruling_v as Dictionary).duplicate(true)
					_ruling_source_id = str(entry.get("id", ""))

	_active = not _mimicry_hook.is_empty() or not _blank_ruling_hook.is_empty()
	replicas_changed.emit(get_replicas())


## Data-only dependency injection. Called by GameDirector during setup().
func set_economy(economy: Node) -> void:
	_economy = economy


## Route Fax Oracle ruling rolls through the match LCG already used by Economy.
func set_rng_callable(rng: Callable) -> void:
	if rng.is_valid():
		_rng_callable = rng


## -------------------------------------------------------------------------
## Contract API
## -------------------------------------------------------------------------

## File a facsimile order. Returns a positive pending id, or -1 when mimicry is
## inactive (e.g. Paperwork Hegemony) or the target is unusable.
func copy_target(target: Dictionary) -> int:
	if not _active or target.is_empty():
		return -1
	var source_id: String = str(target.get("id", "")).strip_edges()
	var source_name: String = str(target.get("name", "")).strip_edges()
	if source_id.is_empty() and source_name.is_empty():
		return -1

	var copy_id: int = _next_copy_id
	_next_copy_id += 1
	var order: Dictionary = {
		"id": copy_id,
		"source_id": source_id,
		"source_name": source_name,
		"target": target.duplicate(true),
		"created_tick": _tick,
		"due_tick": _tick + REHEARSAL_TICKS,
		"stamped": false,
		"is_decoy": _source_is_decoy(target),
	}
	_queue.append(order)
	copy_filed.emit(copy_id, source_id)
	return copy_id


func get_copy_queue() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for order in _queue:
		out.append({
			"id": int(order.get("id", 0)),
			"source_id": str(order.get("source_id", "")),
			"source_name": str(order.get("source_name", "")),
			"created_tick": int(order.get("created_tick", 0)),
			"due_tick": int(order.get("due_tick", 0)),
			"ticks_left": maxi(0, int(order.get("due_tick", 0)) - _tick),
			"stamped": bool(order.get("stamped", false)),
			"is_decoy": bool(order.get("is_decoy", false)),
		})
	return out


## Every replica carries at least: id, source_id, name, role, stats, hex,
## is_decoy. Extra keys (produces, fidelity, base_stats) are additive.
func get_replicas() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for replica in _replicas:
		out.append((replica as Dictionary).duplicate(true))
	return out


## Stamp early instead of waiting out the rehearsal.
func stamp_copy(copy_id: int) -> Dictionary:
	if not _active:
		return {"ok": false, "replica": {}}
	for order in _queue:
		if int(order.get("id", -1)) != copy_id:
			continue
		order["stamped"] = true
		# stamp_copy may run between clock ticks; refresh the shrine snapshot
		# once here so _make_replica sees current placements.
		_refresh_shrine_hexes()
		return _complete_order(order, _shrine_hexes)
	return {"ok": false, "replica": {}}


## -------------------------------------------------------------------------
## Tick
## -------------------------------------------------------------------------

## SimClock emits tick(number), so the signature must match Economy/Combat.
## The number is unused: rehearsals are counted with the node's own tick so a
## directly-driven harness stays deterministic.
func on_tick(_tick_number: int) -> void:
	_tick += 1
	if not _active:
		return

	# Exactly one placed-buildings read per tick. Derive the shrine hex list
	# once and reuse it for due orders and every existing replica; replicas are
	# append-only, so no per-replica economy scan/allocation is required.
	_refresh_shrine_hexes()

	var changed: bool = false
	var snapshot: Array[Dictionary] = _queue.duplicate()
	for order in snapshot:
		if _tick >= int(order.get("due_tick", 0)):
			_complete_order(order, _shrine_hexes)
			changed = true

	# Shrine fidelity is recomputed from immutable base stats every tick. It is
	# never compounded, so moving a shrine cannot permanently inflate a replica.
	for replica in _replicas:
		var base: Dictionary = _as_dict(replica.get("base_stats", {}))
		var fidelity: float = _fidelity_at(_hex_of(replica), _shrine_hexes)
		var stats: Dictionary = _scaled_stats(base, STAT_RATIO * fidelity, true)
		if stats != _as_dict(replica.get("stats", {})):
			replica["stats"] = stats
			replica["fidelity"] = STAT_RATIO * fidelity
			changed = true

	if _tick % FAX_RULING_PERIOD_TICKS == 0 and _has_fax_source():
		issue_fax_ruling()

	if changed:
		_emit_replicas()


## -------------------------------------------------------------------------
## Fax Oracle
## -------------------------------------------------------------------------

## Deterministic blank ruling. The authored chance and phrasing come from
## EffectSchema; the roll comes from the match LCG injected by GameDirector.
func issue_fax_ruling() -> Dictionary:
	if _blank_ruling_hook.is_empty():
		return {}
	var chance: float = clampf(
		float(_blank_ruling_hook.get("chance", EffectSchema.BLANK_RULING_CHANCE)), 0.0, 1.0
	)
	var roll: int = _next_random()
	var is_blank: bool = float(roll % 10000) / 10000.0 < chance
	var ruling: Dictionary = {
		"id": "ruling_%d" % _next_ruling_id,
		"source_id": _ruling_source_id,
		"is_blank": is_blank,
		"slots_used": 1,
		"text": str(_blank_ruling_hook.get("text", "")),
		"roll": roll,
		"tick": _tick,
	}
	_next_ruling_id += 1
	_rulings.append(ruling)
	if _rulings.size() > MAX_RULINGS:
		_rulings.remove_at(0)
	blank_ruling.emit(ruling.duplicate(true))
	return ruling.duplicate(true)


func get_last_ruling() -> Dictionary:
	if _rulings.is_empty():
		return {}
	return (_rulings[_rulings.size() - 1] as Dictionary).duplicate(true)


func get_rulings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ruling in _rulings:
		out.append((ruling as Dictionary).duplicate(true))
	return out


func get_fax_chance() -> float:
	if _blank_ruling_hook.is_empty():
		return 0.0
	return clampf(float(_blank_ruling_hook.get("chance", EffectSchema.BLANK_RULING_CHANCE)), 0.0, 1.0)


## -------------------------------------------------------------------------
## Internals
## -------------------------------------------------------------------------

func _complete_order(order: Dictionary, shrine_hexes: Array[Vector2i]) -> Dictionary:
	var replica: Dictionary = _make_replica(order, shrine_hexes)
	_replicas.append(replica)
	# A replica is a real economic liability: charge its authored upkeep even
	# though its combat stats are discounted. Register by sim id, never by node.
	if _economy != null and is_instance_valid(_economy):
		_economy.call("register_unit", {
			"id": str(replica.get("id", "")),
			"role": str(replica.get("role", "unknown")),
			"stats": _as_dict(replica.get("stats", {})),
			"hex": replica.get("hex", Vector2i.ZERO),
		})
	var index: int = _queue.find(order)
	if index >= 0:
		_queue.remove_at(index)
	replica_spawned.emit(replica.duplicate(true))
	_emit_replicas()
	return {"ok": true, "replica": replica.duplicate(true)}


func _make_replica(order: Dictionary, shrine_hexes: Array[Vector2i]) -> Dictionary:
	var source: Dictionary = _as_dict(order.get("target", {}))
	var source_id: String = str(order.get("source_id", ""))
	var stats: Dictionary = _as_dict(source.get("stats", {}))
	var building_target: bool = _is_building_target(source)

	# Requirement: floor(source.stat * 0.7) with a floor of 1. Building-like
	# targets carry hp/attack/defense too, so the same path handles both shapes.
	# Keep the authored stats unscaled in base_stats; fidelity is recomputed
	# from them in one pass, so repeated ticks can never double-floor.
	var base: Dictionary = stats.duplicate(true)
	_ensure_core_stats(base)
	var fidelity: float = _fidelity_at(_hex_of(source), shrine_hexes)
	var final_stats: Dictionary = _scaled_stats(base, STAT_RATIO * fidelity, true)

	var produces_v: Variant = source.get("produces", {})
	var produces: Dictionary = {}
	if typeof(produces_v) == TYPE_DICTIONARY:
		for key in (produces_v as Dictionary).keys():
			produces[str(key)] = _num((produces_v as Dictionary)[key]) * PRODUCTION_RATIO

	var name: String = str(source.get("name", source_id)).strip_edges()
	if name.is_empty():
		name = source_id
	var role: String = str(source.get("role", "")).strip_edges()
	if role.is_empty():
		role = "building" if building_target else "unknown"
	var replica_id: String = "replica_%d" % _next_replica_id
	_next_replica_id += 1
	return {
		"id": replica_id,
		"numeric_id": _next_replica_id - 1,
		"source_id": source_id,
		"name": name + " (replica)",
		"role": role,
		"stats": final_stats,
		"base_stats": base.duplicate(true),
		"produces": produces,
		"hex": _hex_of(source),
		"is_decoy": bool(order.get("is_decoy", false)),
		"created_tick": _tick,
		"stamped": bool(order.get("stamped", false)),
		"fidelity": STAT_RATIO * fidelity,
	}


## Non-numeric stats (e.g. boolean ability flags) pass through untouched.
## `preserve_upkeep` keeps upkeep verbatim: replicas borrow stats, not payroll.
## The epsilon counteracts binary float error (180 * 0.7 = 125.9999...).
func _scaled_stats(source: Dictionary, ratio: float, preserve_upkeep: bool = false) -> Dictionary:
	var out: Dictionary = {}
	for key in source.keys():
		var name: String = str(key)
		var value: Variant = source[key]
		var kind: int = typeof(value)
		if preserve_upkeep and name == "upkeep":
			out[name] = value
		elif kind == TYPE_INT or kind == TYPE_FLOAT:
			out[name] = maxi(MIN_STAT, int(floor(float(value) * ratio + 0.000001)))
		else:
			out[name] = value
	return out


## Pure lookup against a precomputed shrine-hex list. No economy access, no
## allocation; safe to call once per replica every tick.
func _fidelity_at(hex: Vector2i, shrine_hexes: Array[Vector2i]) -> float:
	var multiplier: float = 1.0
	for shrine_hex in shrine_hexes:
		if _hex_distance(shrine_hex, hex) <= _shrine_area:
			multiplier = maxf(multiplier, _fidelity_multiplier)
	return multiplier


## Single placed-buildings read for the tick: cache the hex of every placed
## shrine so the per-replica fidelity pass is O(shrines) with no deep copies.
func _refresh_shrine_hexes() -> void:
	_shrine_hexes.clear()
	if _shrine_ids.is_empty() or _economy == null or not is_instance_valid(_economy):
		return
	var placed_v: Variant = _economy.call("get_placed_buildings")
	if typeof(placed_v) != TYPE_ARRAY:
		return
	for item in (placed_v as Array):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var building: Dictionary = item as Dictionary
		if not _shrine_ids.has(str(building.get("id", ""))):
			continue
		_shrine_hexes.append(_hex_of(building))


func _has_fax_source() -> bool:
	if _blank_ruling_hook.is_empty():
		return false
	if _fax_trait_source:
		return true
	if _fax_building_ids.is_empty() or _economy == null or not is_instance_valid(_economy):
		return false
	var placed_v: Variant = _economy.call("get_placed_buildings")
	if typeof(placed_v) != TYPE_ARRAY:
		return false
	for item in (placed_v as Array):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		if _fax_building_ids.has(str((item as Dictionary).get("id", ""))):
			return true
	return false


func _source_is_decoy(target: Dictionary) -> bool:
	if bool(target.get("is_decoy", false)):
		return true
	# Building facsimiles are decoys by doctrine ("confusing enemy pathfinding
	# and capture logic"), including the map worker's rival-ministry targets.
	if _is_building_target(target):
		return true
	var effects_v: Variant = target.get("effects", null)
	if typeof(effects_v) == TYPE_STRING:
		effects_v = [effects_v as String]
	var parsed: Dictionary = EffectSchema.parse(effects_v)
	var flags: Array = parsed.get("flags", [])
	return flags.has("decoy")


## Building-like targets are recognised from sim data, never from prose. Units
## have a role and no `produces`; buildings carry production/footprint/tier or
## an explicit type marker. A `role = "building"` target also counts.
func _is_building_target(target: Dictionary) -> bool:
	if bool(target.get("is_building", false)):
		return true
	var kind: String = str(target.get("type", target.get("kind", ""))).strip_edges().to_lower()
	if kind == "building" or kind == "structure":
		return true
	var role: String = str(target.get("role", "")).strip_edges().to_lower()
	if role == "building":
		return true
	# An explicit authored unit role wins over production-like target data.
	if not role.is_empty() or target.has("counters") or target.has("countered_by"):
		return false
	if target.has("building_id") or target.has("hex_footprint") or target.has("tier"):
		return true
	# Worker D's rival ministry is a bare stat/hex dictionary with no role, so
	# any stat-bearing target without unit markers is a building facsimile.
	return typeof(target.get("stats", null)) == TYPE_DICTIONARY or typeof(target.get("produces", null)) == TYPE_DICTIONARY


## Every replica exposes hp/attack/defense, even when a sparse building target
## omits one of them; the minimum keeps the 70% rule's floor meaningful.
func _ensure_core_stats(stats: Dictionary) -> void:
	for key in ["hp", "attack", "defense"]:
		if not stats.has(key):
			stats[key] = MIN_STAT


func _emit_replicas() -> void:
	replicas_changed.emit(get_replicas())


func _next_random() -> int:
	if _rng_callable.is_valid():
		return int(_rng_callable.call())
	# Identical LCG to Economy, used only in isolated harnesses without a
	# GameDirector. Same constants and faction-derived seed => same result.
	_own_rng_state = (_own_rng_state * 1103515245 + 12345) % 2147483648
	return _own_rng_state


func _seed_own_rng(id: String) -> void:
	var seed_value: int = 7
	for i in id.length():
		seed_value = (seed_value * 31 + id.unicode_at(i)) % 2147483648
	_own_rng_state = maxi(seed_value, 1)


func _hex_distance(a: Vector2i, b: Vector2i) -> int:
	var dq: int = a.x - b.x
	var dr: int = a.y - b.y
	return int((abs(dq) + abs(dq + dr) + abs(dr)) / 2)


func _hex_of(record: Dictionary) -> Vector2i:
	var raw: Variant = record.get("hex", null)
	if typeof(raw) == TYPE_VECTOR2I:
		return raw as Vector2i
	if typeof(raw) == TYPE_ARRAY:
		var coords: Array = raw as Array
		if coords.size() >= 2:
			return Vector2i(int(_num(coords[0])), int(_num(coords[1])))
	if typeof(raw) == TYPE_DICTIONARY:
		var d: Dictionary = raw as Dictionary
		if d.has("q") and d.has("r"):
			return Vector2i(int(_num(d["q"])), int(_num(d["r"])))
		if d.has("x") and d.has("y"):
			return Vector2i(int(_num(d["x"])), int(_num(d["y"])))
	if record.has("q") and record.has("r"):
		return Vector2i(int(_num(record["q"])), int(_num(record["r"])))
	return UNKNOWN_HEX


func _append_unique_string(target: Array[String], value: String) -> void:
	if not value.is_empty() and not target.has(value):
		target.append(value)


func _as_array(value: Variant) -> Array:
	if typeof(value) == TYPE_ARRAY:
		return value as Array
	return []


func _as_dict(value: Variant) -> Dictionary:
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}


func _num(value: Variant) -> float:
	var kind: int = typeof(value)
	if kind == TYPE_BOOL:
		return 1.0 if (value as bool) else 0.0
	if kind == TYPE_INT or kind == TYPE_FLOAT:
		return float(value)
	return str(value).to_float()
