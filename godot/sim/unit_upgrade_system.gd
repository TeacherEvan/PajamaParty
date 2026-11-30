## unit_upgrade_system.gd — contract v4 unit-role reclassification track.
##
## Every authored unit is deterministically assigned to one of ten role tracks
## from its id codepoints (satire: the bureaucracy reclassifies you before it
## promotes you). Each role has five sequential, retroactive ranks. The system
## owns no scene nodes: it indexes data/unit_roles/*.json, spends through the
## injected Economy and applies every rank directly to that Economy's tracked
## unit record so already-placed units gain the ability on the same frame.

extends Node

## Re-emitted verbatim by GameDirector so map/HUD can refresh on the same
## frame the rank is bought.
signal unit_upgraded(unit_id: String, upgrade: Dictionary, level: int)

const ROLE_ORDER: Array[String] = [
	"workers", "civilians", "miners", "foragers", "priests",
	"soldiers", "mercenaries", "vehicles", "aircraft", "boats",
]

const ROLES_REL: String = "data/unit_roles"
const UPGRADES_PER_ROLE: int = 5

var _roles: Dictionary = {}
var _upgrades: Dictionary = {}
var _states: Dictionary = {}
var _economy: Node = null


## Editor runs prefer the live authored workspace copy (mirrors
## FactionDatabase._content_path()); exported builds use bundled res:// data.
func _content_path() -> String:
	var project_root: String = ProjectSettings.globalize_path("res://").rstrip("/\\")
	var workspace_root: String = project_root.get_base_dir()
	var authored: String = workspace_root.path_join(ROLES_REL)
	if OS.has_feature("editor") and DirAccess.dir_exists_absolute(authored):
		return authored
	var bundled: String = "res://" + ROLES_REL
	if DirAccess.open(bundled) != null:
		return bundled
	return authored


## Load and index every role file. Returns true only when all ten tracks carry
## exactly five upgrades. Safe to call again: configure() resets local state.
func configure() -> bool:
	clear()
	var root: String = _content_path()
	var dir: DirAccess = DirAccess.open(root)
	if dir == null:
		return false
	var names := PackedStringArray()
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if file_name.ends_with(".json") and not file_name.begins_with("."):
			names.append(file_name)
		file_name = dir.get_next()
	dir.list_dir_end()
	names.sort()

	for json_file in names:
		var path: String = root.path_join(json_file)
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		if file == null:
			continue
		var text: String = file.get_as_text()
		file.close()
		var parsed: Variant = JSON.parse_string(text)
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		var role_data: Dictionary = parsed as Dictionary
		var role_id: String = str(role_data.get("role", ""))
		if not ROLE_ORDER.has(role_id):
			continue
		var raw_upgrades: Variant = role_data.get("upgrades", null)
		if typeof(raw_upgrades) != TYPE_ARRAY:
			continue
		var authored: Array[Dictionary] = []
		for item in (raw_upgrades as Array):
			if typeof(item) == TYPE_DICTIONARY:
				authored.append(item as Dictionary)
		authored.sort_custom(Callable(self, "_sort_by_level"))
		_roles[role_id] = role_data
		_upgrades[role_id] = authored

	for role_id in ROLE_ORDER:
		if not _roles.has(role_id) or not _upgrades.has(role_id):
			return false
		if (_upgrades[role_id] as Array[Dictionary]).size() != UPGRADES_PER_ROLE:
			return false
	return true


func _sort_by_level(a: Dictionary, b: Dictionary) -> bool:
	return int(a.get("level", 0)) < int(b.get("level", 0))


## Fast reset used by GameDirector._clear_sim_children() on a faction swap.
func clear() -> void:
	_roles.clear()
	_upgrades.clear()
	_states.clear()
	# Economy is a dependency, not match state: keep it so configure() and
	# set_economy() may be called in either order by a host or a test gate.


func set_economy(economy: Node) -> void:
	_economy = economy


## -------------------------------------------------------------------------
## Read API
## -------------------------------------------------------------------------

func get_roles() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for role_id in ROLE_ORDER:
		var value: Variant = _roles.get(role_id, null)
		if typeof(value) == TYPE_DICTIONARY:
			out.append((value as Dictionary).duplicate(true))
	return out


func get_upgrades(role_id: String) -> Array[Dictionary]:
	var value: Variant = _upgrades.get(role_id, null)
	if typeof(value) != TYPE_ARRAY:
		return []
	var out: Array[Dictionary] = []
	for item in (value as Array):
		if typeof(item) == TYPE_DICTIONARY:
			out.append((item as Dictionary).duplicate(true))
	return out


## Deterministic mandatory reclassification: sum the unit id's unicode
## codepoints with a plain int accumulation and index ROLE_ORDER. This makes
## all ten authored tracks reachable across the fifty units.
func get_role_id_for_unit(unit_id: String) -> String:
	var total: int = 0
	# `to_utf8_buffer()` exists on both 4.3 and 4.7; authored ids are ASCII
	# snake_case, so each byte equals its codepoint and the mapping is stable.
	for byte_value in unit_id.to_utf8_buffer():
		total += int(byte_value)
	return ROLE_ORDER[total % ROLE_ORDER.size()]


func _state_for(unit_id: String) -> Dictionary:
	var value: Variant = _states.get(unit_id, null)
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	var state: Dictionary = {
		"level": 0,
		"upgrades": [],
		"effects": {},
	}
	_states[unit_id] = state
	return state


func get_level(unit_id: String) -> int:
	var state: Dictionary = _state_for(unit_id)
	var level: int = maxi(0, int(state.get("level", 0)))
	if level > 0:
		return level
	var record: Dictionary = _find_unit_record(unit_id)
	if record.is_empty():
		return 0
	return maxi(0, int(record.get("unit_upgrade_level", 0)))


## Next sequential upgrade for the unit's reclassified track, or {} at rank 5.
func get_next_upgrade(unit_id: String) -> Dictionary:
	var role_id: String = get_role_id_for_unit(unit_id)
	var next_level: int = get_level(unit_id) + 1
	for upgrade in get_upgrades(role_id):
		if int(upgrade.get("level", 0)) == next_level:
			return upgrade
	return {}


## The cost upgrade_unit() will actually spend, including the Economy's
## existing building-discount plumbing (same paperwork factor as contract v3).
func get_effective_cost(unit_id: String) -> Dictionary:
	var next_up: Dictionary = get_next_upgrade(unit_id)
	if next_up.is_empty():
		return {}
	var cost: Dictionary = _as_dict(next_up.get("cost", {})).duplicate(true)
	var discount: float = 0.0
	if _economy != null and is_instance_valid(_economy):
		var value: Variant = _economy.get("_discount_percent")
		discount = _num(value)
	if discount > 0.0:
		var factor: float = clampf(1.0 - discount / 100.0, 0.0, 1.0)
		if cost.has("paperwork"):
			cost["paperwork"] = maxf(0.0, _num(cost["paperwork"]) * factor)
	return cost


func can_upgrade(unit_id: String) -> bool:
	if _economy == null or not is_instance_valid(_economy):
		return false
	if get_next_upgrade(unit_id).is_empty():
		return false
	var cost: Dictionary = get_effective_cost(unit_id)
	var resources_v: Variant = _economy.call("get_resources")
	if typeof(resources_v) != TYPE_DICTIONARY:
		return false
	var resources: Dictionary = resources_v as Dictionary
	for key in cost.keys():
		var amount: float = _num(cost[key])
		if amount <= 0.0:
			continue
		if float(resources.get(str(key), 0.0)) + 0.000001 < amount:
			return false
	return true


## -------------------------------------------------------------------------
## Writer — retroactive application to an already-placed unit
## -------------------------------------------------------------------------

func upgrade_unit(unit_id: String) -> bool:
	if not can_upgrade(unit_id):
		return false
	var upgrade: Dictionary = get_next_upgrade(unit_id)
	if upgrade.is_empty():
		return false
	var cost: Dictionary = get_effective_cost(unit_id)
	if cost.is_empty():
		return false
	if not bool(_economy.call("spend", cost.duplicate(true))):
		return false

	var level: int = get_level(unit_id) + 1
	var state: Dictionary = _state_for(unit_id)
	state["level"] = level
	var applied_v: Variant = state.get("upgrades", null)
	var applied: Array = []
	if typeof(applied_v) == TYPE_ARRAY:
		applied = applied_v as Array
	applied.append(str(upgrade.get("id", "")))
	state["upgrades"] = applied

	var record: Dictionary = _find_unit_record(unit_id)
	if not record.is_empty():
		record["unit_upgrade_level"] = level
		record["unit_upgrades"] = applied.duplicate()
		_apply_ability(record, _as_dict(upgrade.get("ability", {})))
		state["effects"] = _as_dict(record.get("unit_upgrade_effects", {})).duplicate(true)
	else:
		# No tracked record yet (pre-placement purchase): keep a readable local
		# effect snapshot so a later gate/HUD read still sees what was filed.
		var effects: Dictionary = _as_dict(state.get("effects", {})).duplicate(true)
		_apply_ability(effects, _as_dict(upgrade.get("ability", {})))
		state["effects"] = effects

	unit_upgraded.emit(unit_id, upgrade.duplicate(true), level)
	return true


## Prefer the live Economy._units array (mutations persist); fall back to the
## read-only snapshot API so a stripped-down economy cannot crash the writer.
func _find_unit_record(unit_id: String) -> Dictionary:
	if _economy == null or not is_instance_valid(_economy):
		return {}
	var live_v: Variant = _economy.get("_units")
	if typeof(live_v) == TYPE_ARRAY:
		for item in (live_v as Array):
			if typeof(item) == TYPE_DICTIONARY and str((item as Dictionary).get("id", "")) == unit_id:
				return item as Dictionary
	var snapshots_v: Variant = _economy.call("get_tracked_units")
	if typeof(snapshots_v) == TYPE_ARRAY:
		for item in (snapshots_v as Array):
			if typeof(item) == TYPE_DICTIONARY and str((item as Dictionary).get("id", "")) == unit_id:
				return item as Dictionary
	return {}


## Exact contract-v4 kind table. Every field is also mirrored into the readable
## `unit_upgrade_effects` dictionary carried on the unit record.
func _apply_ability(target: Dictionary, ability: Dictionary) -> void:
	var kind: String = str(ability.get("kind", ""))
	var params: Dictionary = _as_dict(ability.get("params", {}))
	var effects: Dictionary = _as_dict(target.get("unit_upgrade_effects", {})).duplicate(true)
	if typeof(effects.get("applied_abilities", null)) != TYPE_ARRAY:
		effects["applied_abilities"] = []
	var applied_abilities: Array = effects["applied_abilities"] as Array
	applied_abilities.append(kind)

	var buffs: Dictionary = _as_dict(target.get("buffs", {})).duplicate(true)
	var stats: Dictionary = _as_dict(target.get("stats", {})).duplicate(true)
	var gather: Dictionary = _as_dict(target.get("gather_multipliers", {})).duplicate(true)
	# Hoist branch locals so the dispatcher has no cross-branch scope ambiguity.
	var amount: float = _num(params.get("amount", 0.0))
	var percent: float = _num(params.get("percent", 0.0))
	var radius: float = _num(params.get("radius", 0.0))
	var capacity: float = _num(params.get("capacity", 0.0))
	var stat: String = str(params.get("stat", ""))
	var resource: String = str(params.get("resource", ""))
	var total: float = 0.0

	match kind:
		"stat_boost":
			buffs[stat] = _num(buffs.get(stat, 0.0)) + amount
			if stat == "hp":
				stats["max_hp"] = _num(stats.get("max_hp", stats.get("hp", 0.0))) + amount
			effects["buffs"] = buffs.duplicate(true)
			target["stats"] = stats
		"gather_boost":
			gather[resource] = _num(gather.get(resource, 1.0)) * (1.0 + percent / 100.0)
			effects["gather_multipliers"] = gather.duplicate(true)
			target["gather_multipliers"] = gather
		"build_speed":
			total = _num(target.get("build_speed_percent", 0.0)) + percent
			target["build_speed_percent"] = total
			effects["build_speed_percent"] = total
		"repair":
			total = _num(target.get("repair_rate", 0.0)) + amount
			target["repair_rate"] = total
			effects["repair_rate"] = total
		"heal":
			total = _num(target.get("heal_rate", 0.0)) + amount
			target["heal_rate"] = total
			effects["heal_rate"] = total
			var cap: float = _num(stats.get("max_hp", stats.get("hp", 0.0)))
			if stats.has("hp"):
				stats["hp"] = minf(_num(stats.get("hp", 0.0)), cap)
				target["stats"] = stats
		"vision":
			total = maxf(_num(target.get("vision_radius", 0.0)), radius)
			target["vision_radius"] = total
			effects["vision_radius"] = total
		"transport":
			total = _num(target.get("transport_capacity", 0.0)) + capacity
			target["transport_capacity"] = total
			effects["transport_capacity"] = total
		"upkeep_relief":
			stats["upkeep"] = maxf(0.0, _num(stats.get("upkeep", 0.0)) - amount)
			target["stats"] = stats
			effects["upkeep_relief"] = _num(effects.get("upkeep_relief", 0.0)) + amount
		"morale":
			total = _num(target.get("morale", 0.0)) + amount
			target["morale"] = total
			effects["morale"] = total
		"ability_unlock":
			var unlocked: Array = []
			var raw_unlocked: Variant = target.get("unlocked_abilities", null)
			if typeof(raw_unlocked) == TYPE_ARRAY:
				unlocked = raw_unlocked as Array
			unlocked.append(str(params.get("name", "")).strip_edges())
			target["unlocked_abilities"] = unlocked
			effects["unlocked_abilities"] = unlocked.duplicate()
		_:
			pass

	# `buffs` is maintained by Economy on tick; keep the applied ranks readable
	# on the record as well, even between aura rebuilds.
	target["buffs"] = buffs
	effects["applied_abilities"] = applied_abilities
	target["unit_upgrade_effects"] = effects


func _as_dict(value: Variant) -> Dictionary:
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}


func _num(value: Variant) -> float:
	if typeof(value) == TYPE_FLOAT:
		return value as float
	if typeof(value) == TYPE_INT:
		return float(value as int)
	return 0.0
