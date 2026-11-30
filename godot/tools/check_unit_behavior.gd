## Headless behavioural gate for contract v4 unit upgrades (P0 regression).
##   godot-4 --headless --path godot --script res://tools/check_unit_behavior.gd
##
## The original check_unit_upgrades.gd asserts documented fields immediately
## after purchase. This gate is deliberately different: it buys the ranks, runs
## at least two real Economy.on_tick() calls, and asserts that every one of the
## ten ability kinds STILL changes the authoritative unit record afterwards,
## that upkeep is recomputed, that HP regenerates, and that an upgraded attack
## reaches Combat through GameDirector's stat resolution.
##
## A SceneTree QA script must return false from _process() until it is done —
## returning true ends the main loop after a single frame.
extends SceneTree

const Economy = preload("res://sim/economy.gd")
const UnitUpgradeSystem = preload("res://sim/unit_upgrade_system.gd")
const Combat = preload("res://sim/combat.gd")
const GameDirector = preload("res://sim/game_director.gd")

const ROLES: Array[String] = [
	"workers", "civilians", "miners", "foragers", "priests",
	"soldiers", "mercenaries", "vehicles", "aircraft", "boats",
]
const FACTION: Dictionary = {
	"id": "paperwork_hegemony", "name": "Gate Faction",
	"traits": [], "buildings": [], "units": [], "heroes": [],
	"agenda": [], "events": [],
}
const BASE_STATS: Dictionary = {
	"hp": 50.0, "max_hp": 100.0, "attack": 5.0, "defense": 5.0,
	"move": 2.0, "upkeep": 10.0, "xp": 0.0,
}
const EPSILON: float = 0.001
const TICKS: int = 3

var _frames: int = 0
var _done: bool = false
var _failures: Array[String] = []
var _economy: Node = null
var _system: Node = null
var _combat: Node = null
var _applied: Dictionary = {}
var _tracked: Dictionary = {}
var _notes: Array[String] = []


func _process(_delta: float) -> bool:
	if _done:
		return true
	_frames += 1
	if _frames < 2:
		return false
	_done = true

	_run()

	if _failures.is_empty():
		print("CHECK_UNIT_BEHAVIOR: PASS (ticks=%d, units=%d)" % [TICKS, _tracked.size()])
	else:
		printerr("CHECK_UNIT_BEHAVIOR: FAIL (%d issue(s))" % _failures.size())
		for reason in _failures:
			printerr("CHECK_UNIT_BEHAVIOR: FAIL " + reason)
	quit()
	return true


func _fail(reason: String) -> void:
	_failures.append(reason)


func _num(value: Variant) -> float:
	if typeof(value) == TYPE_FLOAT:
		return value as float
	if typeof(value) == TYPE_INT:
		return float(value as int)
	return 0.0


func _dict(value: Variant) -> Dictionary:
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}


func _array(value: Variant) -> Array:
	if typeof(value) == TYPE_ARRAY:
		return value as Array
	return []


func _unit_view(unit_id: String) -> Dictionary:
	var value: Variant = _tracked.get(unit_id, null)
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}


func _run() -> void:
	_economy = Economy.new()
	root.add_child(_economy)
	_economy.call("configure", FACTION.duplicate(true))
	_economy.call("grant", {
		"paperwork": 100000.0, "stamps": 100000.0, "approvals": 100000.0,
		"xp": 100000.0, "career_points": 100000.0, "reality_integrity": 100000.0,
	})

	_system = UnitUpgradeSystem.new()
	root.add_child(_system)
	if not bool(_system.call("configure")):
		_fail("UnitUpgradeSystem.configure() returned false")
	_system.call("set_economy", _economy)

	_combat = Combat.new()
	root.add_child(_combat)

	for role in ROLES:
		var unit_id: String = "unitprobe_%s" % role
		# The bureaucracy reclassifies by id bytes; ask the system which track
		# this id actually landed on instead of assuming the name matches.
		var role_id: String = str(_system.call("get_role_id_for_unit", unit_id))
		_economy.call("register_unit", {
			"id": unit_id, "role": role_id, "stats": BASE_STATS.duplicate(true),
			"hex": [0, 0],
		})
		_applied[unit_id] = []
		var upgrades: Array = _array(_system.call("get_upgrades", role_id))
		for i in upgrades.size():
			var upgrade: Dictionary = upgrades[i] as Dictionary
			_economy.call("add_patience", 100.0)
			if not bool(_system.call("upgrade_unit", unit_id)):
				_fail("%s: rank %d purchase failed" % [unit_id, i + 1])
				continue
			var ability: Dictionary = _dict(upgrade.get("ability", {}))
			(_applied[unit_id] as Array).append({
				"kind": str(ability.get("kind", "")),
				"params": _dict(ability.get("params", {})),
			})

	# The defining assertion: effects must survive N real ticks.
	for _i in TICKS:
		_economy.call("on_tick")
		_combat.call("on_tick")

	var snapshots: Array = _array(_economy.call("get_tracked_units"))
	for source in snapshots:
		var snapshot: Dictionary = source as Dictionary
		_tracked[str(snapshot.get("id", ""))] = snapshot

	var upkeep_seen: float = 0.0
	for unit_id in _applied.keys():
		var snapshot: Dictionary = _unit_view(str(unit_id))
		if snapshot.is_empty():
			_fail("%s: absent from get_tracked_units() after ticks" % unit_id)
			continue
		_check_survived(str(unit_id), snapshot)
		upkeep_seen += _num(_dict(snapshot.get("stats", {})).get("upkeep", 0.0))

	_check_upkeep(upkeep_seen)
	_check_regen()
	_check_combat()

	_combat.free()
	_system.free()
	_economy.free()


## Mirrors the documented field of every one of the ten kinds, but on the
## post-tick authoritative snapshot instead of the immediate purchase record.
func _check_survived(unit_id: String, snapshot: Dictionary) -> void:
	var effects: Dictionary = _dict(snapshot.get("unit_upgrade_effects", {}))
	var stats: Dictionary = _dict(snapshot.get("stats", {}))
	var buffs: Dictionary = _dict(snapshot.get("buffs", {}))
	var view: Dictionary = {}
	for source in [snapshot, effects, stats, buffs]:
		for key in (source as Dictionary).keys():
			view[key] = (source as Dictionary)[key]

	for spec_v in (_applied[unit_id] as Array):
		var spec: Dictionary = spec_v as Dictionary
		var kind: String = str(spec.get("kind", ""))
		var params: Dictionary = _dict(spec.get("params", {}))
		var ok: bool = false
		match kind:
			"stat_boost":
				var stat: String = str(params.get("stat", ""))
				var amount: float = _num(params.get("amount", 0.0))
				ok = _num(buffs.get(stat, 0.0)) >= amount - EPSILON
				if stat == "hp":
					ok = ok or _num(stats.get("max_hp", 0.0)) >= \
						_num(BASE_STATS.get("max_hp", 0.0)) + amount - EPSILON
			"gather_boost":
				var resource: String = str(params.get("resource", ""))
				var percent: float = _num(params.get("percent", 0.0))
				ok = _num(_dict(view.get("gather_multipliers", {})).get(resource, 0.0)) \
					>= 1.0 + percent / 100.0 - EPSILON
			"build_speed":
				ok = _num(view.get("build_speed_percent", 0.0)) \
					>= _num(params.get("percent", 0.0)) - EPSILON
			"repair":
				ok = _num(view.get("repair_rate", 0.0)) \
					>= _num(params.get("amount", 0.0)) - EPSILON
			"heal":
				ok = _num(view.get("heal_rate", 0.0)) \
					>= _num(params.get("amount", 0.0)) - EPSILON
			"vision":
				ok = _num(view.get("vision_radius", 0.0)) \
					>= _num(params.get("radius", 0.0)) - EPSILON
			"transport":
				ok = _num(view.get("transport_capacity", 0.0)) \
					>= _num(params.get("capacity", 0.0)) - EPSILON
			"upkeep_relief":
				ok = _num(view.get("upkeep_relief", 0.0)) \
					>= _num(params.get("amount", 0.0)) - EPSILON
			"morale":
				ok = _num(view.get("morale", 0.0)) \
					>= _num(params.get("amount", 0.0)) - EPSILON
			"ability_unlock":
				var expected: String = str(params.get("name", "")).strip_edges()
				var unlocked: Array = _array(view.get("unlocked_abilities", []))
				ok = unlocked.has(expected)
		if not ok:
			_fail("%s: %s effect absent after %d ticks (params=%s)" % [
				unit_id, kind, TICKS, str(params),
			])


func _check_upkeep(expected_total: float) -> void:
	if not _economy.has_method("get_upkeep"):
		_fail("Economy has no get_upkeep(); upkeep cache cannot be verified")
		return
	var actual: float = _num(_economy.call("get_upkeep"))
	if absf(actual - expected_total) > 0.01:
		_fail("_upkeep %.3f != sum of tracked unit upkeep %.3f" % [
			actual, expected_total,
		])


func _check_regen() -> void:
	for unit_id in _applied.keys():
		var has_heal: bool = false
		for spec_v in (_applied[unit_id] as Array):
			if str((spec_v as Dictionary).get("kind", "")) == "heal":
				has_heal = true
		if not has_heal:
			continue
		var snapshot: Dictionary = _unit_view(str(unit_id))
		if snapshot.is_empty():
			continue
		var hp: float = _num(_dict(snapshot.get("stats", {})).get("hp", 0.0))
		if hp <= _num(BASE_STATS.get("hp", 0.0)) + EPSILON:
			_fail("%s: heal rank did not regenerate HP after %d ticks (hp=%.3f)" % [
				unit_id, TICKS, hp,
			])


func _check_combat() -> void:
	var director: Node = GameDirector.new()
	if not director.has_method("resolve_attacker"):
		_fail("GameDirector has no resolve_attacker(); upgrades cannot reach Combat")
		director.free()
		return
	var plain_id: String = ""
	var upgraded_id: String = ""
	for unit_id in _applied.keys():
		var has_attack: bool = false
		for spec_v in (_applied[unit_id] as Array):
			var spec: Dictionary = spec_v as Dictionary
			if str(spec.get("kind", "")) == "stat_boost" and \
					str(_dict(spec.get("params", {})).get("stat", "")) == "attack":
				has_attack = true
		if has_attack and upgraded_id.is_empty():
			upgraded_id = str(unit_id)
		elif not has_attack and plain_id.is_empty():
			plain_id = str(unit_id)
	if plain_id.is_empty() or upgraded_id.is_empty():
		_fail("no unit pair found for the attack-resolution check")
		director.free()
		return
	var plain: Dictionary = _unit_view(plain_id).duplicate(true)
	var upgraded: Dictionary = _unit_view(upgraded_id).duplicate(true)
	var plain_view: Array[Dictionary] = []
	plain_view.append(plain)
	var upgraded_view: Array[Dictionary] = []
	upgraded_view.append(upgraded)
	# Both units share authored attack; only one bought stat_boost attack ranks.
	var plain_attacker: Dictionary = director.call(
		"resolve_attacker", {"id": plain_id, "role": "plain"}, plain_view
	) as Dictionary
	var upgraded_attacker: Dictionary = director.call(
		"resolve_attacker", {"id": upgraded_id, "role": "upgraded"}, upgraded_view
	) as Dictionary
	director.free()
	var plain_damage: float = _damage_of(plain_attacker)
	var upgraded_damage: float = _damage_of(upgraded_attacker)
	_notes.append("damage: plain=%.3f upgraded=%.3f" % [plain_damage, upgraded_damage])
	if upgraded_damage <= plain_damage + EPSILON:
		_fail("upgraded attack did not increase Combat damage (plain=%.3f, upgraded=%.3f)" % [
			plain_damage, upgraded_damage,
		])


func _damage_of(attacker: Dictionary) -> float:
	var stats: Dictionary = _dict(attacker.get("stats", {}))
	if stats.has("attack"):
		return maxf(0.0, _num(stats.get("attack", 0.0)))
	return maxf(0.0, _num(attacker.get("attack", 0.0)))
