## enemy_ai.gd — deterministic, real-time hostile actors.
##
## There is no turn structure here. At 10 Hz the AI performs one autonomous
## action every 30 ticks (3 seconds): queue a real Pending Review attack against
## a tracked player unit (decoy-aware), levy a small resource cost, or place an
## audit hold on a unit. Two actors correspond to the presentation layer's
## hostile structures; three roaming auditors seed pressure away from the start.
##
## An injected RNG callable (normally Economy.next_random) makes every run
## reproducible. With no player units, attacks are skipped and a non-combat
## action is chosen instead — never a crash and never an inert AI.
##
## Usage:
##   var ai := EnemyAI.new()
##   add_child(ai)
##   ai.set_economy(economy)
##   ai.set_combat(combat)
##   ai.set_rng_callable(Callable(economy, "next_random"))
##   ai.set_decoy_callable(Callable(director, "get_decoy_targets"))
##   ai.enemy_action.connect(_on_enemy_action)
##   ai.configure(faction)

extends Node

signal enemy_action(action: Dictionary)

const ACTION_INTERVAL_TICKS: int = 30
const HOLD_DURATION_SECONDS: float = 6.0
const LEVY_AMOUNT: float = 2.0

const AUDIT_TARGET_HEX: Vector2i = Vector2i(5, -2)
const RIVAL_MINISTRY_HEX: Vector2i = Vector2i(-5, 3)

var faction_id: String = ""

var _economy: Node = null
var _combat: Node = null
var _rng: Callable = Callable()
var _decoys: Callable = Callable()
var _enabled: bool = true
var _actors: Array[Dictionary] = []
var _holds: Array[Dictionary] = []
var _tick: int = 0
var _last_action_tick: int = 0
var _action_count: int = 0
var _last_action: Dictionary = {}
var _rng_state: int = 1337


func configure(faction: Dictionary) -> void:
	var boxed: Dictionary = {}
	if typeof(faction) == TYPE_DICTIONARY:
		boxed = faction as Dictionary
	faction_id = str(boxed.get("id", ""))
	_tick = 0
	_last_action_tick = 0
	_action_count = 0
	_last_action.clear()
	_holds.clear()
	_actors = _seed_actors()


func set_economy(economy: Node) -> void:
	_economy = economy


func set_combat(combat: Node) -> void:
	_combat = combat


func set_rng_callable(callable_value: Callable) -> void:
	_rng = callable_value


func set_decoy_callable(callable_value: Callable) -> void:
	_decoys = callable_value


func set_enabled(enabled: bool) -> void:
	_enabled = enabled


func is_enabled() -> bool:
	return _enabled


## -------------------------------------------------------------------------
## Host-facing reads
## -------------------------------------------------------------------------

func get_enemy_state() -> Dictionary:
	return {
		"enabled": _enabled,
		"tick": _tick,
		"actors": _actor_snapshot(),
		"active_holds": _hold_snapshot(),
		"action_count": _action_count,
		"last_action": _last_action.duplicate(true),
		"next_action_tick": _last_action_tick + ACTION_INTERVAL_TICKS,
	}


## One call per simulation tick. Emits at most one action per interval.
func on_tick(tick_number: int) -> void:
	_tick = maxi(tick_number, 0)
	if not _enabled:
		return
	_expire_holds()
	if _tick - _last_action_tick < ACTION_INTERVAL_TICKS:
		return
	_last_action_tick = _tick

	var units: Array[Dictionary] = _tracked_units()
	var choices: int = 3 if units.is_empty() else 4
	var roll: int = _next_random() % choices
	var action: Dictionary = {}
	if units.is_empty():
		# Still act, just not with an attack. No player targets means no crash.
		action = _levy() if roll % 2 == 0 else _audit_hold("")
	else:
		match roll:
			0, 1:
				action = _attack(units)
			2:
				action = _levy()
			_:
				action = _audit_hold(_unit_id(units[_next_random() % units.size()]))
	if action.is_empty():
		return
	action["tick"] = _tick
	action["index"] = _action_count
	_action_count += 1
	_last_action = action.duplicate(true)
	enemy_action.emit(action.duplicate(true))


## -------------------------------------------------------------------------
## Actions
## -------------------------------------------------------------------------

func _attack(units: Array[Dictionary]) -> Dictionary:
	if units.is_empty() or _combat == null:
		return {}
	var actor: Dictionary = _actors[_next_random() % _actors.size()] as Dictionary
	var target: Dictionary = units[_next_random() % units.size()] as Dictionary
	var alternatives: Array[Dictionary] = _decoy_targets()
	for candidate in units:
		if _unit_id(candidate) != _unit_id(target):
			alternatives.append(candidate)
	var pending_id: int = int(_combat.call("queue_attack", actor.duplicate(true), target.duplicate(true), alternatives))
	var detail: Dictionary = {
		"pending_id": pending_id,
		"damage": _stat(actor, "attack"),
		"from": str(actor.get("hex", Vector2i.ZERO)),
		"decoys_considered": alternatives.size(),
	}
	return {
		"kind": "attack", "actor": str(actor.get("id", "auditor")),
		"target": _unit_id(target), "detail": detail,
	}


func _levy() -> Dictionary:
	var actor: Dictionary = _actors[_next_random() % _actors.size()] as Dictionary
	var amount: float = LEVY_AMOUNT + float(_next_random() % 3)
	if _economy != null:
		_economy.call("delta_resource", "paperwork", -amount)
	return {
		"kind": "levy", "actor": str(actor.get("id", "auditor")),
		"target": "treasury",
		"detail": {"resource": "paperwork", "amount": amount},
	}


func _audit_hold(target_id: String) -> Dictionary:
	var actor: Dictionary = _actors[_next_random() % _actors.size()] as Dictionary
	var hold: Dictionary = {
		"id": "hold_%d" % (_action_count + 1),
		"actor": str(actor.get("id", "auditor")),
		"target": target_id if not target_id.is_empty() else "frontline",
		"expires_tick": _tick + int(HOLD_DURATION_SECONDS * 10.0),
		"note": "Pending Review — movement held for an audit",
	}
	_holds.append(hold)
	return {
		"kind": "audit_hold", "actor": str(hold.get("actor", "auditor")),
		"target": str(hold.get("target", "frontline")),
		"detail": {"hold_id": str(hold.get("id", "")), "seconds": HOLD_DURATION_SECONDS},
	}


## -------------------------------------------------------------------------
## Internals
## -------------------------------------------------------------------------

func _seed_actors() -> Array[Dictionary]:
	var actors: Array[Dictionary] = []
	actors.append({
		"id": "audit_target", "name": "Audit Target", "role": "building",
		"is_building": true, "is_enemy": true, "hex": AUDIT_TARGET_HEX,
		"stats": {"hp": 180.0, "attack": 12.0, "defense": 14.0, "move": 0.0, "upkeep": 2.0},
	})
	actors.append({
		"id": "rival_ministry", "name": "Rival Ministry", "role": "building",
		"is_building": true, "is_enemy": true, "hex": RIVAL_MINISTRY_HEX,
		"stats": {"hp": 240.0, "attack": 14.0, "defense": 18.0, "move": 0.0, "upkeep": 7.0},
	})
	var roam_hexes: Array[Vector2i] = [Vector2i(6, -3), Vector2i(-6, 4), Vector2i(7, -1)]
	for i in roam_hexes.size():
		actors.append({
			"id": "auditor_%02d" % (i + 1), "name": "Roaming Auditor %d" % (i + 1),
			"role": "auditor", "is_enemy": true, "hex": roam_hexes[i],
			"stats": {"hp": 48.0, "attack": 6.0 + float(i), "defense": 4.0, "move": 1.0, "upkeep": 1.0},
		})
	return actors


func _actor_snapshot() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for actor in _actors:
		out.append((actor as Dictionary).duplicate(true))
	return out


func _hold_snapshot() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for hold in _holds:
		out.append((hold as Dictionary).duplicate(true))
	return out


func _expire_holds() -> void:
	var kept: Array[Dictionary] = []
	for hold in _holds:
		if int((hold as Dictionary).get("expires_tick", 0)) > _tick:
			kept.append(hold as Dictionary)
	_holds = kept


func _tracked_units() -> Array[Dictionary]:
	if _economy == null:
		return []
	var value: Variant = _economy.call("get_tracked_units")
	if typeof(value) != TYPE_ARRAY:
		return []
	var out: Array[Dictionary] = []
	for item in (value as Array):
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out


func _decoy_targets() -> Array[Dictionary]:
	if _decoys.is_valid():
		var value: Variant = _decoys.call()
		if typeof(value) == TYPE_ARRAY:
			var out: Array[Dictionary] = []
			for item in (value as Array):
				if typeof(item) == TYPE_DICTIONARY:
					out.append(item as Dictionary)
			return out
	return []


func _unit_id(unit: Dictionary) -> String:
	return str(unit.get("id", "unknown"))


func _stat(actor: Dictionary, key: String) -> float:
	var stats_v: Variant = actor.get("stats", {})
	if typeof(stats_v) != TYPE_DICTIONARY:
		return 0.0
	return float((stats_v as Dictionary).get(key, 0.0))


func _next_random() -> int:
	if _rng.is_valid():
		var value: Variant = _rng.call()
		if typeof(value) == TYPE_INT:
			return absi(value as int)
		if typeof(value) == TYPE_FLOAT:
			return absi(int(value as float))
	_rng_state = (_rng_state * 1103515245 + 12345) % 2147483648
	return absi(_rng_state)
