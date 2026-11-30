## unit_upgrade_effects.gd — pure contract-v4 effect ledger for unit ranks.
##
## Single source of truth shared by UnitUpgradeSystem (the writer) and Economy
## (the tick replayer). Both accumulate() and replay() are static and touch only
## the Dictionaries handed to them — no nodes, no scene state, no I/O. That
## makes the ten ability kinds deterministic and independent of call order.
##
## The ledger is authoritative: derived fields are recomputed from it on every
## tick, so a 10 Hz Economy reset can never erase a purchased rank.
extends RefCounted

const KIND_STAT_BOOST := "stat_boost"
const KIND_GATHER_BOOST := "gather_boost"
const KIND_BUILD_SPEED := "build_speed"
const KIND_REPAIR := "repair"
const KIND_HEAL := "heal"
const KIND_VISION := "vision"
const KIND_TRANSPORT := "transport"
const KIND_UPKEEP_RELIEF := "upkeep_relief"
const KIND_MORALE := "morale"
const KIND_ABILITY_UNLOCK := "ability_unlock"


## Complete, typed empty ledger. Never return a shared mutable default.
static func empty() -> Dictionary:
	return {
		"applied_abilities": [],
		"buffs": {},
		"hp_boost": 0.0,
		"gather_multipliers": {},
		"build_speed_percent": 0.0,
		"repair_rate": 0.0,
		"heal_rate": 0.0,
		"vision_radius": 0.0,
		"transport_capacity": 0.0,
		"upkeep_relief": 0.0,
		"morale": 0.0,
		"unlocked_abilities": [],
	}


## Fold one purchased ability into a NEW ledger. The incoming ledger is never
## mutated, so a failed purchase cannot leave a half-written effect behind.
static func accumulate(ledger: Dictionary, ability: Dictionary) -> Dictionary:
	var out: Dictionary = empty()
	for key in ledger.keys():
		out[key] = ledger[key]
	if typeof(out.get("applied_abilities", null)) != TYPE_ARRAY:
		out["applied_abilities"] = []
	if typeof(out.get("buffs", null)) != TYPE_DICTIONARY:
		out["buffs"] = {}
	if typeof(out.get("gather_multipliers", null)) != TYPE_DICTIONARY:
		out["gather_multipliers"] = {}
	if typeof(out.get("unlocked_abilities", null)) != TYPE_ARRAY:
		out["unlocked_abilities"] = []

	var kind: String = str(ability.get("kind", ""))
	var params: Dictionary = _as_dict(ability.get("params", {}))
	var amount: float = maxf(0.0, _num(params.get("amount", 0.0)))
	var percent: float = maxf(0.0, _num(params.get("percent", 0.0)))
	var radius: float = maxf(0.0, _num(params.get("radius", 0.0)))
	var capacity: float = maxf(0.0, _num(params.get("capacity", 0.0)))
	var stat: String = str(params.get("stat", "")).strip_edges()
	var resource: String = str(params.get("resource", "")).strip_edges()

	match kind:
		KIND_STAT_BOOST:
			if not stat.is_empty():
				var buffs: Dictionary = _as_dict(out["buffs"]).duplicate(true)
				buffs[stat] = _num(buffs.get(stat, 0.0)) + amount
				out["buffs"] = buffs
				if stat == "hp":
					out["hp_boost"] = _num(out.get("hp_boost", 0.0)) + amount
		KIND_GATHER_BOOST:
			if not resource.is_empty():
				var gather: Dictionary = _as_dict(out["gather_multipliers"]).duplicate(true)
				gather[resource] = _num(gather.get(resource, 1.0)) * (1.0 + percent / 100.0)
				out["gather_multipliers"] = gather
		KIND_BUILD_SPEED:
			out["build_speed_percent"] = _num(out.get("build_speed_percent", 0.0)) + percent
		KIND_REPAIR:
			out["repair_rate"] = _num(out.get("repair_rate", 0.0)) + amount
		KIND_HEAL:
			out["heal_rate"] = _num(out.get("heal_rate", 0.0)) + amount
		KIND_VISION:
			out["vision_radius"] = maxf(_num(out.get("vision_radius", 0.0)), radius)
		KIND_TRANSPORT:
			out["transport_capacity"] = _num(out.get("transport_capacity", 0.0)) + capacity
		KIND_UPKEEP_RELIEF:
			out["upkeep_relief"] = _num(out.get("upkeep_relief", 0.0)) + amount
		KIND_MORALE:
			out["morale"] = _num(out.get("morale", 0.0)) + amount
		KIND_ABILITY_UNLOCK:
			var name: String = str(params.get("name", "")).strip_edges()
			var unlocked: Array = _as_array(out["unlocked_abilities"]).duplicate()
			if not name.is_empty() and not unlocked.has(name):
				unlocked.append(name)
			out["unlocked_abilities"] = unlocked
		_:
			pass

	(out["applied_abilities"] as Array).append(kind)
	return out


## Replay the ledger onto an authoritative Economy unit record. Idempotent:
## call it once at purchase and again after every 10 Hz reset. Derived fields
## are overwritten from the ledger, never accumulated, so ranks cannot double.
static func replay(unit: Dictionary) -> void:
	var ledger: Dictionary = _as_dict(unit.get("unit_upgrade_effects", {}))
	if ledger.is_empty():
		return

	# Tick-wiped fields: restore from the durable ledger. Building abilities
	# run later in the same tick and add their own contributions on top.
	unit["buffs"] = _as_dict(ledger.get("buffs", {})).duplicate(true)
	unit["heal_rate"] = maxf(0.0, _num(ledger.get("heal_rate", 0.0)))
	unit["gather_multipliers"] = _as_dict(ledger.get("gather_multipliers", {})).duplicate(true)
	unit["build_speed_percent"] = _num(ledger.get("build_speed_percent", 0.0))
	unit["repair_rate"] = _num(ledger.get("repair_rate", 0.0))
	unit["vision_radius"] = _num(ledger.get("vision_radius", 0.0))
	unit["transport_capacity"] = _num(ledger.get("transport_capacity", 0.0))
	unit["morale"] = _num(ledger.get("morale", 0.0))
	unit["unlocked_abilities"] = _as_array(ledger.get("unlocked_abilities", [])).duplicate()

	# Stats are patched in place against the registration snapshot so runtime
	# mutation from v3 building abilities (e.g. accumulated HP) is preserved.
	var base: Dictionary = _as_dict(unit.get("base_stats", {}))
	if base.is_empty():
		return
	var stats_v: Variant = unit.get("stats", null)
	if typeof(stats_v) != TYPE_DICTIONARY:
		return
	var stats: Dictionary = stats_v as Dictionary
	stats["upkeep"] = maxf(0.0, _num(base.get("upkeep", 0.0)) - _num(ledger.get("upkeep_relief", 0.0)))
	var hp_boost: float = _num(ledger.get("hp_boost", 0.0))
	if hp_boost > 0.0:
		stats["max_hp"] = _num(base.get("max_hp", base.get("hp", 0.0))) + hp_boost


static func _as_dict(value: Variant) -> Dictionary:
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}


static func _as_array(value: Variant) -> Array:
	if typeof(value) == TYPE_ARRAY:
		return value as Array
	return []


static func _num(value: Variant) -> float:
	if typeof(value) == TYPE_FLOAT:
		return value as float
	if typeof(value) == TYPE_INT:
		return float(value as int)
	return 0.0
