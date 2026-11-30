## combat.gd — Pending Review combat for the paper economy.
##
## A Paperwork Hegemony attack does nothing on the click: it enters a pending
## queue. Stamping the pending id releases full damage immediately; if left
## unstamped, auto-resolution happens after one tick at half damage. The
## Undersecretary's Defer hook pushes a pending attack ten ticks into the future.
## Counters come from the authored `counters` / `countered_by` role arrays.
##
## There are no turns: queue, stamp and defer are all real-time actions.
##
## Usage:
##   const Combat = preload("res://sim/combat.gd")
##   var combat: Node = Combat.new()
##   add_child(combat)
##   combat.configure(faction)
##   var id: int = combat.queue_attack(attacker_entry, target_entry)
##   var result: Dictionary = combat.stamp(id)

extends Node

signal attack_queued(from, to)
signal attack_released(from, to, damage)

const AUTO_RESOLVE_TICKS: int = 1
const DEFER_TICKS: int = 10
const AUTO_RELEASE_DAMAGE: float = 0.5
const STAMPED_DAMAGE: float = 1.0
const COUNTER_BONUS: float = 1.5
const COUNTER_PENALTY: float = 0.67

var faction_id: String = ""

var _faction: Dictionary = {}
var _role_counters: Dictionary = {}
var _role_countered_by: Dictionary = {}
var _pending: Array[Dictionary] = []
var _next_id: int = 1
var _tick: int = 0


## Build the role -> counter-role tables from the faction's authored units.
func configure(faction: Dictionary) -> void:
	_faction = faction.duplicate(true)
	faction_id = str(_faction.get("id", ""))
	_role_counters.clear()
	_role_countered_by.clear()
	_pending.clear()
	_next_id = 1
	_tick = 0

	for item in _as_array(_faction.get("units", [])):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = item as Dictionary
		var role: String = str(entry.get("role", "")).strip_edges()
		if role.is_empty():
			continue
		if not _role_counters.has(role):
			_role_counters[role] = []
		if not _role_countered_by.has(role):
			_role_countered_by[role] = []
		for raw in _as_array(entry.get("counters", [])):
			_append_unique(_role_counters[role] as Array, str(raw))
		for raw in _as_array(entry.get("countered_by", [])):
			_append_unique(_role_countered_by[role] as Array, str(raw))


## -------------------------------------------------------------------------
## Pending Review queue
## -------------------------------------------------------------------------

## File an attack. Returns the pending id used by stamp() and defer().
## `alternatives` is the optional set of other in-range targets an automated
## enemy is weighing up. pick_target() prefers an `is_decoy` replica among them
## deterministically, so facsimiles actually misdirect targeting.
func queue_attack(attacker: Dictionary, target: Dictionary, alternatives: Array[Dictionary] = []) -> int:
	var pending_id: int = _next_id
	_next_id += 1

	if not alternatives.is_empty():
		var candidates: Array[Dictionary] = [target]
		for candidate in alternatives:
			if typeof(candidate) == TYPE_DICTIONARY:
				candidates.append(candidate)
		target = pick_target(candidates)

	var attacker_role: String = _role_of(attacker)
	var defender_role: String = _role_of(target)
	var damage: float = _damage_of(attacker) * counters_multiplier(attacker_role, defender_role)

	var record: Dictionary = {
		"id": pending_id,
		"attacker": attacker.duplicate(true),
		"target": target.duplicate(true),
		"from": _hex_of(attacker),
		"to": _hex_of(target),
		"attacker_role": attacker_role,
		"defender_role": defender_role,
		"target_is_decoy": bool(target.get("is_decoy", false)),
		"damage": damage,
		"created_tick": _tick,
		"due_tick": _tick + AUTO_RESOLVE_TICKS,
		"deferred": false,
		"defer_until_tick": -1,
		"stamp_requested": false,
		"released": false,
	}
	_pending.append(record)
	attack_queued.emit(record["from"], record["to"])
	return pending_id


## Approve a pending attack. Full damage unless it is currently deferred, in
## which case approval is banked and released when the deferral expires.
func stamp(pending_id: int) -> Dictionary:
	var record: Dictionary = _find(pending_id)
	if record.is_empty() or bool(record.get("released", false)):
		return {}

	if bool(record.get("deferred", false)) and _tick < int(record.get("defer_until_tick", -1)):
		record["stamp_requested"] = true
		return {
			"id": pending_id,
			"stamped": true,
			"deferred": true,
			"release_tick": int(record.get("defer_until_tick", -1)),
			"damage": float(record.get("damage", 0.0)),
		}
	return _release(record, STAMPED_DAMAGE, true)


## One call per simulation tick. Unstamped attacks self-resolve at half damage
## after one tick; deferred attacks wait until their deferral expires.
func on_tick() -> void:
	_tick += 1
	var snapshot: Array[Dictionary] = _pending.duplicate()
	for record in snapshot:
		if bool(record.get("released", false)):
			continue
		var deferred: bool = bool(record.get("deferred", false))
		var defer_until: int = int(record.get("defer_until_tick", -1))
		if deferred and _tick < defer_until:
			continue
		if not deferred and _tick < int(record.get("due_tick", 0)):
			continue

		var factor: float = AUTO_RELEASE_DAMAGE
		if deferred and bool(record.get("stamp_requested", false)):
			factor = STAMPED_DAMAGE
		_release(record, factor, false)


## The Undersecretary of Eternal Deferral: move a negative effect 10 ticks out.
func defer(pending_id: int) -> bool:
	var record: Dictionary = _find(pending_id)
	if record.is_empty() or bool(record.get("released", false)):
		return false
	record["deferred"] = true
	record["defer_until_tick"] = _tick + DEFER_TICKS
	return true


## -------------------------------------------------------------------------
## Counters and inspection
## -------------------------------------------------------------------------

func counters_multiplier(attacker_role: String, defender_role: String) -> float:
	if attacker_role.is_empty() or defender_role.is_empty():
		return 1.0
	var multiplier: float = 1.0
	var counters: Array = _role_counters.get(attacker_role, [])
	var countered_by: Array = _role_countered_by.get(attacker_role, [])
	if counters.has(defender_role):
		multiplier *= COUNTER_BONUS
	if countered_by.has(defender_role):
		multiplier *= COUNTER_PENALTY
	return multiplier


## Cargo Cult: pick which candidate an enemy aims at. A sim-owned `is_decoy`
## flag (set by EffectSchema's "confuses ... targeting" verdict on replicas and
## placed buildings) wins; ties break on id so the choice is deterministic and
## replay-safe. No scene nodes are touched.
func pick_target(candidates: Array[Dictionary]) -> Dictionary:
	var best: Dictionary = {}
	var best_is_decoy: bool = false
	for candidate in candidates:
		if typeof(candidate) != TYPE_DICTIONARY:
			continue
		var is_decoy: bool = bool(candidate.get("is_decoy", false))
		if best.is_empty() or (is_decoy and not best_is_decoy):
			best = candidate
			best_is_decoy = is_decoy
			continue
		if is_decoy == best_is_decoy and str(candidate.get("id", "")) < str(best.get("id", "")):
			best = candidate
			best_is_decoy = is_decoy
	return best.duplicate(true)


func get_tick_number() -> int:
	return _tick


func get_pending_count() -> int:
	return _pending.size()


func get_pending_summaries() -> Array[Dictionary]:
	var summaries: Array[Dictionary] = []
	for record in _pending:
		summaries.append({
			"id": int(record.get("id", 0)),
			"from": record.get("from", Vector2i.ZERO),
			"to": record.get("to", Vector2i.ZERO),
			"damage": float(record.get("damage", 0.0)),
			"due_tick": int(record.get("due_tick", 0)),
			"target_is_decoy": bool(record.get("target_is_decoy", false)),
			"deferred": bool(record.get("deferred", false)),
			"released": bool(record.get("released", false)),
		})
	return summaries


## -------------------------------------------------------------------------
## Internals
## -------------------------------------------------------------------------

func _release(record: Dictionary, factor: float, stamped: bool) -> Dictionary:
	var damage: float = float(record.get("damage", 0.0)) * factor
	record["released"] = true
	attack_released.emit(record.get("from"), record.get("to"), damage)
	var index: int = _pending.find(record)
	if index >= 0:
		_pending.remove_at(index)
	return {
		"id": int(record.get("id", 0)),
		"from": record.get("from", Vector2i.ZERO),
		"to": record.get("to", Vector2i.ZERO),
		"damage": damage,
		"stamped": stamped,
	}


func _find(pending_id: int) -> Dictionary:
	for record in _pending:
		if int(record.get("id", -1)) == pending_id:
			return record
	return {}


func _append_unique(target: Array, value: String) -> void:
	if not value.is_empty() and not target.has(value):
		target.append(value)


func _role_of(entry: Dictionary) -> String:
	return str(entry.get("role", "")).strip_edges().to_lower()


func _damage_of(entry: Dictionary) -> float:
	var raw_stats: Variant = entry.get("stats", null)
	var stats: Dictionary = {}
	if typeof(raw_stats) == TYPE_DICTIONARY:
		stats = raw_stats as Dictionary
	if stats.has("attack"):
		return maxf(_num(stats["attack"]), 0.0)
	return maxf(_num(entry.get("attack", 0)), 0.0)


func _hex_of(entry: Dictionary) -> Vector2i:
	var value: Variant = entry.get("hex", null)
	if value is Vector2i:
		return value as Vector2i
	if typeof(value) == TYPE_ARRAY:
		var arr: Array = value as Array
		if arr.size() >= 2:
			return Vector2i(int(arr[0]), int(arr[1]))
	if typeof(value) == TYPE_DICTIONARY:
		var d: Dictionary = value as Dictionary
		if d.has("q") and d.has("r"):
			return Vector2i(int(d["q"]), int(d["r"]))
		if d.has("x") and d.has("y"):
			return Vector2i(int(d["x"]), int(d["y"]))
	if entry.has("q") and entry.has("r"):
		return Vector2i(int(entry["q"]), int(entry["r"]))
	return Vector2i.ZERO


func _as_array(value: Variant) -> Array:
	if typeof(value) == TYPE_ARRAY:
		return value as Array
	return []


func _num(value: Variant) -> float:
	if typeof(value) == TYPE_BOOL:
		return 1.0 if (value as bool) else 0.0
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return float(value)
	return str(value).to_float()
