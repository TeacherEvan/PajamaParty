## Headless QA gate for contract v4 unit-role upgrades.
##   godot-4 --headless --path godot --script res://tools/check_unit_upgrades.gd
##
## Two independent halves:
##   1. Authored content — all ten role files (50 upgrades) read as raw JSON:
##      closed id/level/kind/param/cost/tone rules, global id/name/lore
##      uniqueness, and no banned prose.
##   2. Sim behaviour — the real UnitUpgradeSystem plus a real Economy: ten
##      tracked units driven through ranks 1..5, 50 signals, real spends, and
##      the documented runtime field for every one of the 50 upgrades
##      (covering all ten ability kinds).
##
## The gate is deliberately tolerant of the system still landing: a missing
## method is reported as a clear FAIL, never a parse crash. A SceneTree script
## must return false from _process() until it is done — returning true ends the
## main loop after a single frame.
extends SceneTree

const Economy = preload("res://sim/economy.gd")

const ROLES: Array[String] = [
	"workers", "civilians", "miners", "foragers", "priests",
	"soldiers", "mercenaries", "vehicles", "aircraft", "boats",
]
const KINDS: Array[String] = [
	"stat_boost", "gather_boost", "build_speed", "repair", "heal",
	"vision", "transport", "upkeep_relief", "morale", "ability_unlock",
]
const KIND_PARAMS: Dictionary = {
	"stat_boost": ["stat", "amount"],
	"gather_boost": ["resource", "percent"],
	"build_speed": ["percent"],
	"repair": ["amount"],
	"heal": ["amount", "radius"],
	"vision": ["radius"],
	"transport": ["capacity"],
	"upkeep_relief": ["amount"],
	"morale": ["amount"],
	"ability_unlock": ["name"],
}
const RESOURCE_KEYS: Array[String] = [
	"paperwork", "stamps", "approvals", "patience", "xp",
	"career_points", "reality_integrity",
]
const UNIT_STATS: Array[String] = ["hp", "attack", "defense", "move"]
const VALID_TONES: Array[String] = ["deadpan", "slapstick", "surreal"]
const ROLE_KEYS: Array[String] = [
	"schema_version", "id", "role", "name", "archetype", "research", "upgrades",
]
const RESEARCH_KEYS: Array[String] = ["sources", "popular_features"]
const SOURCE_KEYS: Array[String] = ["title", "url", "finding"]
const UPGRADE_KEYS: Array[String] = [
	"id", "level", "name", "ability", "cost", "tone", "lore",
]
const ABILITY_KEYS: Array[String] = ["kind", "name", "description", "params"]
const NO_KEYS: Array[String] = []
const OPTIONAL_UPGRADE_KEYS: Array[String] = ["effects"]
const BANNED_PHRASES: Array[String] = [
	"no further upgrades", "no further amendments", "crusade", "jihad",
	"holy war", "genocide", "ethnic", "religious", "christian", "muslim",
	"jewish", "islam", "hindu", "buddhist", "tribal", "tribe", "clan",
]
const UPGRADE_COUNT: int = 5
const ROLE_COUNT: int = 10
const FACTION_ID: String = "paperwork_hegemony"
const EPSILON: float = 0.001
const GRANT: Dictionary = {
	"paperwork": 100000.0, "stamps": 100000.0, "approvals": 100000.0,
	"patience": 100000.0, "xp": 100000.0, "career_points": 100000.0,
	"reality_integrity": 100000.0,
}
const BASE_STATS: Dictionary = {
	"hp": 100.0, "max_hp": 100.0, "attack": 5.0, "defense": 5.0,
	"move": 2.0, "upkeep": 10.0, "xp": 0.0,
}

var _frames: int = 0
var _done: bool = false
var _failures: Array[String] = []
var _notes: Array[String] = []
var _role_data: Dictionary = {}
var _upgrade_count: int = 0
var _seen_ids: Dictionary = {}
var _seen_names: Dictionary = {}
var _seen_lores: Dictionary = {}
var _seen_kinds: Dictionary = {}
var _economy: Node = null
var _system: Object = null
var _signals: int = 0
var _signal_levels: Dictionary = {}
var _unit_roles: Dictionary = {}
var _base_stats: Dictionary = {}
var _applied: Dictionary = {}


func _process(_delta: float) -> bool:
	if _done:
		return true
	_frames += 1
	# Autoloads finish loading after the first frame; mirror check_upgrades.gd.
	if _frames < 2:
		return false
	_done = true

	_validate_content()
	_validate_runtime()

	if _failures.is_empty():
		print("CHECK_UNIT_UPGRADES: PASS (roles=%d, upgrades=%d, kinds=%d, signals=%d)" % [
			ROLE_COUNT, _upgrade_count, _seen_kinds.size(), _signals,
		])
	else:
		printerr("CHECK_UNIT_UPGRADES: FAIL (%d issue(s))" % _failures.size())
		for reason in _failures:
			printerr("CHECK_UNIT_UPGRADES: FAIL " + reason)
		for note in _notes:
			print("CHECK_UNIT_UPGRADES note: " + note)
	quit()
	return true


## ---------------------------------------------------------------------------
## Half 1 — authored content
## ---------------------------------------------------------------------------

func _validate_content() -> void:
	for role in ROLES:
		var data: Dictionary = _read_json("data/unit_roles/%s.json" % role)
		if data.is_empty():
			_fail("role '%s': role file missing or unreadable" % role)
			continue
		_role_data[role] = data
		_validate_role(role, data)
	if _role_data.size() != ROLE_COUNT:
		_fail("expected %d role files, read %d" % [ROLE_COUNT, _role_data.size()])
	if _upgrade_count != ROLE_COUNT * UPGRADE_COUNT:
		_fail("expected %d authored upgrades, validated %d" % [
			ROLE_COUNT * UPGRADE_COUNT, _upgrade_count,
		])
	if _seen_kinds.size() != KINDS.size():
		_fail("expected %d ability kinds across the role files, saw %d" % [
			KINDS.size(), _seen_kinds.size(),
		])


func _validate_role(role: String, data: Dictionary) -> void:
	var where: String = "role %s" % role
	if not _exact_keys(data, ROLE_KEYS, NO_KEYS, where):
		return
	var version: Variant = data.get("schema_version", null)
	if not _integral(version) or int(_num(version)) != 3:
		_fail("%s: schema_version must be the integer 3, got %s" % [where, str(version)])

	var ident: String = str(data.get("id", ""))
	var expected_id: String = "unit_role_%s" % role
	_check_snake(ident, "%s.id" % where)
	if ident != expected_id:
		_fail("%s.id: '%s' must be '%s'" % [where, ident, expected_id])
	_claim(ident, where, _seen_ids, "id")
	if str(data.get("role", "")) != role:
		_fail("%s.role: expected '%s', got '%s'" % [where, role, str(data.get("role", ""))])

	for key in ["name", "archetype"]:
		var value: String = str(data.get(key, ""))
		if value.strip_edges().is_empty():
			_fail("%s.%s: must be a non-empty string" % [where, key])
		_check_banned(value, "%s.%s" % [where, key])

	var research_v: Variant = data.get("research", null)
	if typeof(research_v) != TYPE_DICTIONARY:
		_fail("%s.research: must be an object" % where)
		return
	var research: Dictionary = research_v as Dictionary
	_exact_keys(research, RESEARCH_KEYS, NO_KEYS, "%s.research" % where)

	var sources_v: Variant = research.get("sources", null)
	if typeof(sources_v) != TYPE_ARRAY or (sources_v as Array).is_empty():
		_fail("%s.research.sources: must be a non-empty array" % where)
	else:
		for i in (sources_v as Array).size():
			var s_ctx: String = "%s.research.sources[%d]" % [where, i]
			var source_v: Variant = (sources_v as Array)[i]
			if typeof(source_v) != TYPE_DICTIONARY:
				_fail("%s: source is not an object" % s_ctx)
				continue
			var source: Dictionary = source_v as Dictionary
			_exact_keys(source, SOURCE_KEYS, NO_KEYS, s_ctx)
			for key in SOURCE_KEYS:
				if str(source.get(key, "")).strip_edges().is_empty():
					_fail("%s.%s: must be a non-empty string" % [s_ctx, key])
			var url: String = str(source.get("url", ""))
			if not url.begins_with("http://") and not url.begins_with("https://"):
				_fail("%s.url: must be an http(s) URL, got '%s'" % [s_ctx, url])
			_check_banned(str(source.get("finding", "")), "%s.finding" % s_ctx)

	var features_v: Variant = research.get("popular_features", null)
	if typeof(features_v) != TYPE_ARRAY or (features_v as Array).size() < 3:
		_fail("%s.research.popular_features: expected at least 3 features" % where)
	else:
		var seen_features: Dictionary = {}
		for i in (features_v as Array).size():
			var feature: String = str((features_v as Array)[i])
			if feature.strip_edges().is_empty():
				_fail("%s.research.popular_features[%d]: empty feature" % [where, i])
			if seen_features.has(feature):
				_fail("%s.research.popular_features: duplicate '%s'" % [where, feature])
			seen_features[feature] = true
			_check_banned(feature, "%s.research.popular_features[%d]" % [where, i])

	var upgrades_v: Variant = data.get("upgrades", null)
	if typeof(upgrades_v) != TYPE_ARRAY or (upgrades_v as Array).size() != UPGRADE_COUNT:
		_fail("%s.upgrades: expected exactly %d upgrades" % [where, UPGRADE_COUNT])
		return
	var levels: Dictionary = {}
	var totals: Dictionary = {}
	var tones: Dictionary = {}
	for i in UPGRADE_COUNT:
		_validate_upgrade(role, (upgrades_v as Array)[i], i, levels, totals, tones)
	for level in range(1, UPGRADE_COUNT + 1):
		if not levels.has(level):
			_fail("%s: missing upgrade level %d" % [where, level])
	for level in range(2, UPGRADE_COUNT + 1):
		if totals.has(level) and totals.has(level - 1):
			if float(totals[level]) <= float(totals[level - 1]):
				_fail("%s: total cost does not rise at level %d (%s -> %s)" % [
					where, level, str(totals[level - 1]), str(totals[level]),
				])
	if tones.size() < 2:
		_fail("%s: tone must cover at least 2 of deadpan/slapstick/surreal" % where)


func _validate_upgrade(role: String, upgrade_v: Variant, index: int,
		levels: Dictionary, totals: Dictionary, tones: Dictionary) -> void:
	var where: String = "%s upgrade[%d]" % [role, index + 1]
	if typeof(upgrade_v) != TYPE_DICTIONARY:
		_fail("%s: upgrade is not an object" % where)
		return
	var upgrade: Dictionary = upgrade_v as Dictionary
	_exact_keys(upgrade, UPGRADE_KEYS, OPTIONAL_UPGRADE_KEYS, where)

	# Godot's JSON parser returns floats for JSON numbers; integral floats are
	# the same authored integers as Python's json.load ints.
	var level_v: Variant = upgrade.get("level", null)
	if not _integral(level_v) or int(_num(level_v)) < 1 or int(_num(level_v)) > UPGRADE_COUNT:
		_fail("%s.level: must be an integer 1..%d, got %s" % [
			where, UPGRADE_COUNT, str(level_v),
		])
		return
	var level: int = int(_num(level_v))
	levels[level] = true

	var id: String = str(upgrade.get("id", ""))
	var expected_id: String = "unitrole_%s_upgrade_0%d" % [role, level]
	_check_snake(id, "%s.id" % where)
	if id != expected_id:
		_fail("%s.id: '%s' must be '%s'" % [where, id, expected_id])
	_claim(id, where, _seen_ids, "id")

	for key in ["name", "lore"]:
		var value: String = str(upgrade.get(key, ""))
		if value.strip_edges().is_empty():
			_fail("%s.%s: must be a non-empty string" % [where, key])
		else:
			_check_banned(value, "%s.%s" % [where, key])
			if key == "name":
				_claim(value, where, _seen_names, "upgrade name")
			else:
				_claim(value, where, _seen_lores, "upgrade lore")

	var tone: String = str(upgrade.get("tone", ""))
	if not VALID_TONES.has(tone):
		_fail("%s.tone: invalid tone '%s'" % [where, tone])
	else:
		tones[tone] = true

	var cost_v: Variant = upgrade.get("cost", null)
	if typeof(cost_v) != TYPE_DICTIONARY:
		_fail("%s.cost: must be an object" % where)
		return
	var total: float = 0.0
	for key_v in (cost_v as Dictionary).keys():
		var key: String = str(key_v)
		if not RESOURCE_KEYS.has(key):
			_fail("%s.cost: unknown resource key '%s'" % [where, key])
			continue
		var amount_v: Variant = (cost_v as Dictionary)[key_v]
		if typeof(amount_v) != TYPE_INT and typeof(amount_v) != TYPE_FLOAT:
			_fail("%s.cost.%s: amount is not a number" % [where, key])
			continue
		if float(amount_v) < 1.0:
			_fail("%s.cost.%s: amount must be >= 1, got %s" % [
				where, key, str(amount_v),
			])
		total += float(amount_v)
	totals[level] = total

	if upgrade.has("effects"):
		var effects_v: Variant = upgrade.get("effects")
		if typeof(effects_v) != TYPE_ARRAY:
			_fail("%s.effects: must be an array" % where)
		else:
			for e_index in (effects_v as Array).size():
				var text: String = str((effects_v as Array)[e_index])
				if text.strip_edges().is_empty():
					_fail("%s.effects[%d]: empty effect string" % [where, e_index])
				_check_banned(text, "%s.effects[%d]" % [where, e_index])

	_validate_ability(role, where, upgrade.get("ability", null))
	_upgrade_count += 1


func _validate_ability(_role: String, where: String, ability_v: Variant) -> void:
	if typeof(ability_v) != TYPE_DICTIONARY:
		_fail("%s.ability: must be an object" % where)
		return
	var ability: Dictionary = ability_v as Dictionary
	_exact_keys(ability, ABILITY_KEYS, NO_KEYS, "%s.ability" % where)
	for key in ["name", "description"]:
		if str(ability.get(key, "")).strip_edges().is_empty():
			_fail("%s.ability.%s: must be a non-empty string" % [where, key])
		_check_banned(str(ability.get(key, "")), "%s.ability.%s" % [where, key])

	var kind: String = str(ability.get("kind", ""))
	if not KIND_PARAMS.has(kind):
		_fail("%s.ability.kind: unknown v4 kind '%s'" % [where, kind])
		return
	_seen_kinds[kind] = true

	var params_v: Variant = ability.get("params", null)
	if typeof(params_v) != TYPE_DICTIONARY:
		_fail("%s.ability.params: must be an object" % [where])
		return
	var params: Dictionary = params_v as Dictionary
	var required: Array = KIND_PARAMS[kind] as Array
	for key_v in params.keys():
		if not required.has(str(key_v)):
			_fail("%s.ability.params/%s: unexpected param '%s'" % [
				where, kind, str(key_v),
			])
	for key in required:
		if not params.has(key):
			_fail("%s.ability.params/%s: missing param '%s'" % [where, kind, key])
		elif not _valid_param(str(key), params[key]):
			_fail("%s.ability.params/%s: bad param '%s' = %s" % [
				where, kind, key, str(params[key]),
			])


func _valid_param(key: String, value: Variant) -> bool:
	match key:
		"stat":
			return typeof(value) == TYPE_STRING and UNIT_STATS.has(str(value))
		"resource":
			return typeof(value) == TYPE_STRING and RESOURCE_KEYS.has(str(value))
		"name":
			return typeof(value) == TYPE_STRING and not str(value).strip_edges().is_empty()
		"percent", "amount", "capacity", "radius":
			if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
				return false
			return _num(value) > 0.0 or (key == "radius" and _num(value) >= 0.0)
	return false


## ---------------------------------------------------------------------------
## Half 2 — deterministic sim behaviour
## ---------------------------------------------------------------------------

func _validate_runtime() -> void:
	var script: GDScript = load("res://sim/unit_upgrade_system.gd") as GDScript
	if script == null:
		_fail("UnitUpgradeSystem script missing at res://sim/unit_upgrade_system.gd")
		return
	var faction: Dictionary = _read_json("data/factions/%s.json" % FACTION_ID)
	if faction.is_empty():
		_fail("could not read faction %s" % FACTION_ID)
		return

	_economy = Economy.new()
	root.add_child(_economy)
	_economy.call("configure", faction)
	_economy.call("grant", GRANT)

	# Register the ten tracked units before configuring the system so any
	# role-index-at-configure-time implementation sees the real unit records.
	for i in ROLES.size():
		var role: String = ROLES[i]
		var unit_id: String = "unitprobe_%s" % role
		var stats: Dictionary = (BASE_STATS as Dictionary).duplicate(true)
		_base_stats[unit_id] = stats.duplicate(true)
		_unit_roles[unit_id] = role
		_applied[unit_id] = []
		_economy.call("register_unit", {
			"id": unit_id, "role": role, "hex": [4 * (i + 1), 0],
			"stats": stats,
		})

	var instance: Object = script.new()
	_system = instance
	if instance is Node:
		root.add_child(instance as Node)
	_configure_system()

	var required: Array[String] = [
		"set_economy", "get_roles", "get_upgrades", "get_role_id_for_unit",
		"get_level", "get_next_upgrade", "get_effective_cost", "can_upgrade",
		"upgrade_unit",
	]
	for method in required:
		if not _system.has_method(method):
			_fail("UnitUpgradeSystem is missing %s()" % method)
	if not _system.has_signal("unit_upgraded"):
		_fail("UnitUpgradeSystem is missing the unit_upgraded signal")
		return
	for method in required:
		if not _system.has_method(method):
			return  # every later assertion would be meaningless
	_system.connect("unit_upgraded", Callable(self, "_on_unit_upgraded"))
	_system.call("set_economy", _economy)

	var roles_v: Variant = _system.call("get_roles")
	var role_ids: Array[String] = _string_ids(roles_v)
	if role_ids.size() < ROLE_COUNT:
		_fail("get_roles() returned %d roles, expected %d" % [
			role_ids.size(), ROLE_COUNT,
		])

	for role in ROLES:
		_drive_unit("unitprobe_%s" % role)

	if _signals != ROLE_COUNT * UPGRADE_COUNT:
		_fail("expected %d unit_upgraded signals, got %d" % [
			ROLE_COUNT * UPGRADE_COUNT, _signals,
		])
	for unit_id in _applied.keys():
		_check_effects(str(unit_id))
	_notes.append("sim: roles=%d signals=%d kinds=%d" % [
		role_ids.size(), _signals, _seen_kinds.size(),
	])


func _configure_system() -> void:
	if _system == null:
		return
	var info: Dictionary = _method_info(_system, "configure")
	if info.is_empty():
		_fail("UnitUpgradeSystem is missing configure()")
		return
	var args: Array = info.get("args", []) as Array
	if args.is_empty():
		_system.call("configure")
		return
	if args.size() == 1:
		var arg_info: Dictionary = args[0] as Dictionary
		if int(arg_info.get("type", TYPE_NIL)) == TYPE_DICTIONARY:
			_system.call("configure", _role_data)
		else:
			var roles_array: Array = []
			for role in ROLES:
				if _role_data.has(role):
					roles_array.append(_role_data[role])
			_system.call("configure", roles_array)
		return
	_system.call("configure")


func _drive_unit(unit_id: String) -> void:
	var role_id: String = str(_system.call("get_role_id_for_unit", unit_id))
	if role_id.is_empty():
		_fail("%s: get_role_id_for_unit() returned no role id" % unit_id)
		return
	var upgrades: Array = _upgrade_array(_system.call("get_upgrades", role_id))
	if upgrades.size() != UPGRADE_COUNT:
		_fail("%s: get_upgrades(%s) did not return %d upgrades" % [
			unit_id, role_id, UPGRADE_COUNT,
		])
		return

	var starting_level: int = int(_num(_level_of(unit_id)))
	if starting_level != 0:
		_fail("%s: initial level is %d, expected 0" % [unit_id, starting_level])
	var first_id: String = str((upgrades[0] as Dictionary).get("id", ""))
	var next_id: String = str(_dict(_system.call("get_next_upgrade", unit_id)).get("id", ""))
	if next_id != first_id:
		_fail("%s: get_next_upgrade() returned '%s', expected '%s'" % [
			unit_id, next_id, first_id,
		])
	if not _positive_cost(_system.call("get_effective_cost", unit_id)):
		_fail("%s: get_effective_cost() returned no positive cost" % unit_id)
	if not _truthy(_system.call("can_upgrade", unit_id)):
		_fail("%s: can_upgrade() was false at level 0" % unit_id)

	var before_all: Dictionary = _resources()
	for i in UPGRADE_COUNT:
		# Patience is a capped, regenerating resource in the real-time sim. This
		# gate runs no SimClock ticks, so top the pool up before each rank;
		# otherwise two units on the 50-patience forager track would exhaust it.
		_economy.call("add_patience", 100.0)
		var upgrade: Dictionary = upgrades[i] as Dictionary
		var id: String = str(upgrade.get("id", ""))
		if not _truthy(_system.call("can_upgrade", unit_id)):
			_fail("%s: can_upgrade() was false at level %d" % [unit_id, i])
		var before: Dictionary = _resources()
		var result: Variant = _system.call("upgrade_unit", unit_id)
		# Success is defined by the level advancing; the API may return void,
		# a bool or a result dictionary.
		var reached: int = int(_num(_level_of(unit_id)))
		if reached != i + 1 and not _truthy(result):
			_fail("%s: upgrade_unit(%s) was rejected at level %d (returned %s)" % [
				unit_id, id, i, str(result),
			])
			continue
		if reached != i + 1:
			_fail("%s: level after upgrade %d is %d, expected %d" % [
				unit_id, i + 1, reached, i + 1,
			])
		var after: Dictionary = _resources()
		if _spent(before, after) <= 0.0:
			_fail("%s: no resources spent on upgrade %s" % [unit_id, id])
		var ability: Dictionary = _dict(upgrade.get("ability", {}))
		(_applied[unit_id] as Array).append({
			"kind": str(ability.get("kind", "")),
			"params": _dict(ability.get("params", {})),
		})
		if i < UPGRADE_COUNT - 1:
			var expected_next: String = str((upgrades[i + 1] as Dictionary).get("id", ""))
			var got_next: String = str(
				_dict(_system.call("get_next_upgrade", unit_id)).get("id", "")
			)
			if got_next != expected_next:
				_fail("%s: next upgrade after %s is '%s', expected '%s'" % [
					unit_id, id, got_next, expected_next,
				])
	var after_all: Dictionary = _resources()
	if _spent(before_all, after_all) <= 0.0:
		_fail("%s: no net resource spend across the five ranks" % unit_id)


func _check_effects(unit_id: String) -> void:
	var record: Dictionary = _unit_record(unit_id)
	var effects: Dictionary = _dict(record.get("unit_upgrade_effects", {}))
	var stats: Dictionary = _dict(record.get("stats", {}))
	var buffs: Dictionary = _dict(record.get("buffs", {}))
	var view: Dictionary = {}
	for source in [record, effects, stats, buffs]:
		var source_dict: Dictionary = source as Dictionary
		for key in source_dict.keys():
			view[key] = source_dict[key]
	var base: Dictionary = _dict(_base_stats.get(unit_id, {}))

	for spec_v in (_applied[unit_id] as Array):
		var spec: Dictionary = spec_v as Dictionary
		var kind: String = str(spec.get("kind", ""))
		var params: Dictionary = _dict(spec.get("params", {}))
		var ok: bool = false
		match kind:
			"stat_boost":
				var stat: String = str(params.get("stat", ""))
				var amount: float = _num(params.get("amount", 0.0))
				var buff_value: float = _num(_dict(view.get("buffs", {})).get(stat, 0.0))
				var direct: float = _num(stats.get(stat, 0.0)) - _num(base.get(stat, 0.0))
				ok = buff_value >= amount - EPSILON or direct >= amount - EPSILON
				if stat == "hp":
					var cap: float = _num(stats.get("max_hp", 0.0)) - \
						_num(base.get("max_hp", 0.0))
					ok = ok or cap >= amount - EPSILON
			"gather_boost":
				var resource: String = str(params.get("resource", ""))
				var percent: float = _num(params.get("percent", 0.0))
				var multipliers: float = _num(_dict(view.get("gather_multipliers", {})).get(
					resource, 0.0
				))
				ok = multipliers >= 1.0 + percent / 100.0 - EPSILON
			"build_speed":
				ok = _num(view.get("build_speed_percent", 0.0)) >= \
					_num(params.get("percent", 0.0)) - EPSILON
			"repair":
				ok = _num(view.get("repair_rate", 0.0)) >= \
					_num(params.get("amount", 0.0)) - EPSILON
			"heal":
				ok = _num(view.get("heal_rate", 0.0)) >= \
					_num(params.get("amount", 0.0)) - EPSILON
			"vision":
				ok = _num(view.get("vision_radius", 0.0)) >= \
					_num(params.get("radius", 0.0)) - EPSILON
			"transport":
				ok = _num(view.get("transport_capacity", 0.0)) >= \
					_num(params.get("capacity", 0.0)) - EPSILON
			"upkeep_relief":
				var amount_relief: float = _num(params.get("amount", 0.0))
				var expected_upkeep: float = maxf(
					0.0, _num(base.get("upkeep", 0.0)) - amount_relief
				)
				ok = _num(stats.get("upkeep", 0.0)) <= expected_upkeep + EPSILON
				if not ok:
					ok = _num(view.get("upkeep_relief", 0.0)) >= amount_relief - EPSILON
			"morale":
				ok = _num(view.get("morale", 0.0)) >= \
					_num(params.get("amount", 0.0)) - EPSILON
			"ability_unlock":
				var wanted: String = str(params.get("name", ""))
				var unlocked: Variant = view.get("unlocked_abilities", null)
				if typeof(unlocked) == TYPE_ARRAY:
					for item in (unlocked as Array):
						if str(item) == wanted:
							ok = true
				elif typeof(unlocked) == TYPE_DICTIONARY:
					ok = (unlocked as Dictionary).has(wanted)
		if not ok:
			_fail("%s: %s effect not visible on the unit record" % [unit_id, kind])


## ---------------------------------------------------------------------------
## Helpers
## ---------------------------------------------------------------------------

func _read_json(relative_path: String) -> Dictionary:
	var project_dir: String = ProjectSettings.globalize_path("res://").rstrip("/\\")
	var path: String = project_dir.get_base_dir().path_join(relative_path)
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		file = FileAccess.open("res://" + relative_path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed as Dictionary


func _level_of(unit_id: String) -> Variant:
	var role_id: String = str(_unit_roles.get(unit_id, ""))
	var raw: Variant = _system.call("get_level", unit_id)
	if typeof(raw) == TYPE_NIL:
		raw = _system.call("get_level", unit_id, role_id)
	if typeof(raw) == TYPE_NIL:
		raw = _system.call("get_level", role_id, unit_id)
	return raw


func _resources() -> Dictionary:
	if _economy == null or not is_instance_valid(_economy):
		return {}
	return _dict(_economy.call("get_resources"))


func _spent(before: Dictionary, after: Dictionary) -> float:
	var total: float = 0.0
	for key in before.keys():
		total += maxf(0.0, _num(before[key]) - _num(after.get(key, 0.0)))
	return total


func _positive_cost(value: Variant) -> bool:
	if typeof(value) == TYPE_DICTIONARY:
		for key_v in (value as Dictionary).keys():
			var amount: Variant = (value as Dictionary)[key_v]
			if typeof(amount) == TYPE_DICTIONARY:
				amount = (amount as Dictionary).get("amount", 0)
			if (typeof(amount) == TYPE_INT or typeof(amount) == TYPE_FLOAT) \
					and _num(amount) > 0.0:
				return true
	elif typeof(value) == TYPE_ARRAY:
		for item in (value as Array):
			if typeof(item) == TYPE_DICTIONARY:
				if _num((item as Dictionary).get("amount", 0.0)) > 0.0:
					return true
	return false


func _unit_record(unit_id: String) -> Dictionary:
	var out: Dictionary = {}
	if _economy != null and is_instance_valid(_economy):
		var raw_units: Variant = _economy.get("_units")
		if typeof(raw_units) == TYPE_ARRAY:
			for item in (raw_units as Array):
				if typeof(item) == TYPE_DICTIONARY \
						and str((item as Dictionary).get("id", "")) == unit_id:
					for key in (item as Dictionary).keys():
						out[key] = (item as Dictionary)[key]
		var tracked_v: Variant = _economy.call("get_tracked_units")
		if typeof(tracked_v) == TYPE_ARRAY:
			for item in (tracked_v as Array):
				if typeof(item) == TYPE_DICTIONARY \
						and str((item as Dictionary).get("id", "")) == unit_id:
					for key in (item as Dictionary).keys():
						if not out.has(key):
							out[key] = (item as Dictionary)[key]
	return out


func _string_ids(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if typeof(value) == TYPE_DICTIONARY:
		for key in (value as Dictionary).keys():
			var ident: String = str(key)
			if not ident.is_empty():
				out.append(ident)
		return out
	if typeof(value) != TYPE_ARRAY:
		return out
	for item in (value as Array):
		if typeof(item) == TYPE_STRING:
			out.append(str(item))
		elif typeof(item) == TYPE_DICTIONARY:
			var entry: Dictionary = item as Dictionary
			var ident: String = str(entry.get("id", entry.get("role", "")))
			if not ident.is_empty():
				out.append(ident)
	return out


## Accept either an Array or a level-keyed Dictionary from get_upgrades().
func _upgrade_array(value: Variant) -> Array:
	if typeof(value) == TYPE_ARRAY:
		return value as Array
	if typeof(value) != TYPE_DICTIONARY:
		return []
	var by_level: Dictionary = value as Dictionary
	var keys: Array = by_level.keys()
	keys.sort_custom(func(a, b): return str(a) < str(b))
	var out: Array = []
	for key in keys:
		out.append(by_level[key])
	return out


func _method_info(obj: Object, method: String) -> Dictionary:
	if obj == null:
		return {}
	for entry in obj.get_method_list():
		var info: Dictionary = entry as Dictionary
		if str(info.get("name", "")) == method:
			return info
	return {}


func _exact_keys(obj: Dictionary, required: Array[String],
		optional: Array[String], where: String) -> bool:
	var ok: bool = true
	for key in required:
		if not obj.has(key):
			_fail("%s: missing required key '%s'" % [where, key])
			ok = false
	for key_v in obj.keys():
		var key: String = str(key_v)
		if not required.has(key) and not optional.has(key):
			_fail("%s: unexpected key '%s'" % [where, key])
			ok = false
	return ok


func _check_snake(id: String, where: String) -> void:
	if id.is_empty() or not (id[0] >= "a" and id[0] <= "z"):
		_fail("%s: id '%s' is not snake_case" % [where, id])
		return
	for part in id.split("_", false):
		if str(part).is_empty():
			_fail("%s: id '%s' has an empty snake_case part" % [where, id])
			return
		for i in str(part).length():
			var c: String = str(part).substr(i, 1)
			if not ((c >= "a" and c <= "z") or (c >= "0" and c <= "9")):
				_fail("%s: id '%s' is not snake_case" % [where, id])
				return


func _check_banned(text: String, where: String) -> void:
	var lowered: String = text.to_lower()
	for phrase in BANNED_PHRASES:
		if lowered.find(phrase) >= 0:
			_fail("%s: banned phrase '%s'" % [where, phrase])


func _claim(value: String, owner: String, store: Dictionary, label: String) -> void:
	if value.is_empty():
		return
	if store.has(value):
		_fail("duplicate %s '%s' (also in '%s')" % [label, value, str(store[value])])
	else:
		store[value] = owner


func _on_unit_upgraded(unit_id: Variant, _upgrade: Variant, level: Variant) -> void:
	_signals += 1
	var id: String = str(unit_id)
	var before: int = int(_num(_signal_levels.get(id, 0)))
	var reached: int = int(_num(level))
	if reached != before + 1:
		_fail("%s: unit_upgraded level %d, expected %d" % [id, reached, before + 1])
	_signal_levels[id] = reached


func _truthy(value: Variant) -> bool:
	if typeof(value) == TYPE_BOOL:
		return value as bool
	if typeof(value) == TYPE_DICTIONARY:
		return bool((value as Dictionary).get("ok", false))
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return _num(value) > 0.5
	return false


func _integral(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		return is_equal_approx(float(value), floorf(float(value)))
	return false


func _num(value: Variant) -> float:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return float(value)
	if typeof(value) == TYPE_BOOL:
		return 1.0 if (value as bool) else 0.0
	return str(value).to_float()


func _dict(value: Variant) -> Dictionary:
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}


func _fail(reason: String) -> void:
	_failures.append(reason)


func _note(reason: String) -> void:
	_notes.append(reason)
