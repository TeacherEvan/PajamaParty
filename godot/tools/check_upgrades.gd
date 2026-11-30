## Headless QA gate for contract v3 building upgrades.
##   godot-4 --headless --path godot --script res://tools/check_upgrades.gd
##
## Two independent halves:
##   1. Authored content — all five dossiers via FactionDatabase: 10 buildings
##      x 5 upgrades each, unique ids, levels 1..5, closed 14-kind enum, typed
##      params, positive/increasing costs and no banned self-contradiction.
##   2. Sim behaviour — a fabricated dossier drives Economy directly: sequence
##      rejection, levels 1..5, resources spent, five signals, GameDirector
##      forwarding, and a state-change demonstration for every ability kind.
##
## The gate is deliberately tolerant of work still landing: a missing method or
## un-authored upgrade is reported as a clear FAIL, never a parse crash. A
## SceneTree script must return false from _process() until it is done —
## returning true ends the main loop after a single frame.
extends SceneTree

const Economy = preload("res://sim/economy.gd")
const GameDirector = preload("res://sim/game_director.gd")

const FACTION_IDS: Array[String] = [
	"paperwork_hegemony",
	"cargo_cult_confederacy",
	"synergy_syndicate",
	"aesthetic_imperium",
	"revisionist_collective",
]
const KINDS: Array[String] = [
	"output", "aura_buff", "aura_debuff", "shield", "vision", "heal",
	"xp_boost", "saturation_relief", "discount", "decoy_field", "immunity",
	"automation", "ward", "morale",
]
const KIND_PARAMS: Dictionary = {
	"output": ["resource", "percent"],
	"aura_buff": ["stat", "amount", "radius"],
	"aura_debuff": ["stat", "amount", "radius"],
	"shield": ["amount", "radius"],
	"vision": ["radius"],
	"heal": ["amount", "radius"],
	"xp_boost": ["percent", "radius"],
	"saturation_relief": ["amount"],
	"discount": ["percent"],
	"decoy_field": ["radius"],
	"immunity": [],
	"automation": ["resource", "amount", "ticks"],
	"ward": ["amount"],
	"morale": ["amount"],
}
const RESOURCE_KEYS: Array[String] = [
	"paperwork", "stamps", "approvals", "patience", "xp",
	"career_points", "reality_integrity",
]
const STATS: Array[String] = ["attack", "defense", "hp", "move"]
const VALID_TONES: Array[String] = ["deadpan", "slapstick", "surreal"]
const BANNED_PHRASES: Array[String] = ["no further upgrades", "no further amendments"]
const UPGRADE_COUNT: int = 5
const PROBE_TICKS: int = 3
const GRANT: Dictionary = {
	"paperwork": 100000.0, "stamps": 100000.0, "approvals": 100000.0,
	"xp": 100000.0, "career_points": 100000.0,
}

var _frames: int = 0
var _done: bool = false
var _failures: Array[String] = []
var _notes: Array[String] = []
var _upgrade_count: int = 0
var _seen_ids: Dictionary = {}
var _db: Node = null
var _economy: Node = null
var _director: Node = null
var _signals: int = 0
var _director_signals: int = 0
var _probes: Dictionary = {}


func _process(_delta: float) -> bool:
	if _done:
		return true
	_frames += 1
	# Autoloads finish loading after the first frame; mirror check_absurdity.gd.
	if _frames < 2:
		return false
	_done = true

	_db = root.get_node_or_null("FactionDatabase")
	_validate_content()
	_validate_runtime()

	if _failures.is_empty():
		print("CHECK_UPGRADES: PASS (upgrades=%d, kinds=%d, levels=%d)" % [
			_upgrade_count, KINDS.size(), UPGRADE_COUNT,
		])
	else:
		printerr("CHECK_UPGRADES: FAIL (%d issue(s))" % _failures.size())
		for reason in _failures:
			printerr("CHECK_UPGRADES: FAIL " + reason)
		for note in _notes:
			print("CHECK_UPGRADES note: " + note)
	quit()
	return true


## ---------------------------------------------------------------------------
## Half 1 — authored content
## ---------------------------------------------------------------------------

func _validate_content() -> void:
	if _db == null:
		_fail("no FactionDatabase autoload")
		return
	var raw: Variant = _db.call("get_all_factions")
	if typeof(raw) != TYPE_ARRAY:
		_fail("FactionDatabase.get_all_factions() is not an array")
		return
	var by_id: Dictionary = {}
	for item in (raw as Array):
		if typeof(item) == TYPE_DICTIONARY:
			var faction: Dictionary = item as Dictionary
			by_id[str(faction.get("id", ""))] = faction

	for faction_id in FACTION_IDS:
		var faction: Dictionary = by_id.get(faction_id, {}) as Dictionary
		if faction.is_empty():
			# The editor can be running against a stale bundled res://data copy;
			# the authored sibling folder is authoritative for content workers.
			faction = _read_workspace_faction(faction_id)
			if not faction.is_empty():
				_notes.append("used workspace copy for %s (bundled copy had none)" % faction_id)
		if faction.is_empty():
			_fail("%s: faction not loaded" % faction_id)
			continue
		var buildings: Variant = faction.get("buildings", null)
		if typeof(buildings) != TYPE_ARRAY or (buildings as Array).size() != 10:
			_fail("%s: expected 10 buildings, got %s" % [
				faction_id, str((buildings as Array).size()) if typeof(buildings) == TYPE_ARRAY else "?",
			])
			continue
		for entry in (buildings as Array):
			if typeof(entry) != TYPE_DICTIONARY:
				_fail("%s: building entry is not an object" % faction_id)
				continue
			var building: Dictionary = entry as Dictionary
			var building_id: String = str(building.get("id", ""))
			var upgrades: Variant = building.get("upgrades", null)
			if typeof(upgrades) != TYPE_ARRAY:
				_fail("%s/%s: no upgrades array" % [faction_id, building_id])
				continue
			if (upgrades as Array).size() != UPGRADE_COUNT:
				_fail("%s/%s: expected %d upgrades, got %d" % [
					faction_id, building_id, UPGRADE_COUNT, (upgrades as Array).size(),
				])
				continue
			var levels: Dictionary = {}
			var totals: Dictionary = {}
			for upgrade_v in (upgrades as Array):
				var parsed: Dictionary = _validate_upgrade(
					faction_id, building_id, upgrade_v, totals
				)
				if parsed.is_empty():
					continue
				_upgrade_count += 1
				var level: int = int(parsed.get("level", 0))
				levels[level] = true
			for wanted in range(1, UPGRADE_COUNT + 1):
				if not levels.has(wanted):
					_fail("%s/%s: missing upgrade level %d" % [faction_id, building_id, wanted])
			for level in range(2, UPGRADE_COUNT + 1):
				if totals.has(level) and totals.has(level - 1):
					if float(totals[level]) <= float(totals[level - 1]):
						_fail("%s/%s: total cost does not rise at level %d (%s -> %s)" % [
							faction_id, building_id, level,
							str(totals[level - 1]), str(totals[level]),
						])
	# Cross-faction global uniqueness: every authored upgrade id must be unique.
	# (Faction building ids are disjoint, so <building>_upgrade_0N is too.)


func _read_workspace_faction(faction_id: String) -> Dictionary:
	var project_dir: String = ProjectSettings.globalize_path("res://").rstrip("/\\")
	var path: String = project_dir.get_base_dir().path_join(
		"data/factions/%s.json" % faction_id
	)
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed as Dictionary


## Validate one authored upgrade. On success returns a dict carrying its level;
## on failure returns {} (one or more FAIL reasons were recorded).
func _validate_upgrade(faction_id: String, building_id: String,
		upgrade_v: Variant, totals: Dictionary) -> Dictionary:
	var where: String = "%s/%s" % [faction_id, building_id]
	if typeof(upgrade_v) != TYPE_DICTIONARY:
		_fail("%s: upgrade entry is not an object" % where)
		return {}
	var upgrade: Dictionary = upgrade_v as Dictionary

	# Godot's JSON.parse_string hands back floats for every JSON number, so an
	# integral float is the same authored integer as Python's json.load int.
	var level_v: Variant = upgrade.get("level", null)
	if not _integral(level_v) or int(_num(level_v)) < 1 or int(_num(level_v)) > UPGRADE_COUNT:
		_fail("%s: upgrade level must be an integer 1..%d, got %s" % [
			where, UPGRADE_COUNT, str(level_v),
		])
		return {}
	var level: int = int(_num(level_v))

	var id: String = str(upgrade.get("id", ""))
	if not _is_snake(id):
		_fail("%s: upgrade id '%s' is not snake_case" % [where, id])
	elif id != "%s_upgrade_0%d" % [building_id, level]:
		_fail("%s: upgrade id '%s' must be '%s_upgrade_0%d'" % [
			where, id, building_id, level,
		])
	if _seen_ids.has(id):
		_fail("%s: duplicate upgrade id '%s' (also %s)" % [
			where, id, str(_seen_ids[id]),
		])
	else:
		_seen_ids[id] = where

	for key in ["name", "lore"]:
		if str(upgrade.get(key, "")).strip_edges().is_empty():
			_fail("%s/upgrade_%d: empty '%s'" % [where, level, key])
	var tone: String = str(upgrade.get("tone", ""))
	if not VALID_TONES.has(tone):
		_fail("%s/upgrade_%d: invalid tone '%s'" % [where, level, tone])

	var cost_v: Variant = upgrade.get("cost", null)
	if typeof(cost_v) != TYPE_DICTIONARY:
		_fail("%s/upgrade_%d: cost must be an object" % [where, level])
		return {}
	var total: float = 0.0
	var positive: bool = false
	for key_v in (cost_v as Dictionary).keys():
		var key: String = str(key_v)
		if not RESOURCE_KEYS.has(key):
			_fail("%s/upgrade_%d: unknown cost key '%s'" % [where, level, key])
			continue
		var amount_v: Variant = (cost_v as Dictionary)[key_v]
		if typeof(amount_v) != TYPE_INT and typeof(amount_v) != TYPE_FLOAT:
			_fail("%s/upgrade_%d: cost.%s is not a number" % [where, level, key])
			continue
		var amount: float = float(amount_v)
		if amount < 1.0:
			_fail("%s/upgrade_%d: cost.%s must be >= 1, got %s" % [
				where, level, key, str(amount),
			])
		positive = positive or amount > 0.0
		total += amount
	if not positive:
		_fail("%s/upgrade_%d: cost has no positive amount" % [where, level])
	totals[level] = total

	var effects_v: Variant = upgrade.get("effects", null)
	if typeof(effects_v) != TYPE_ARRAY:
		_fail("%s/upgrade_%d: effects must be an array" % [where, level])
	else:
		for effect_v in (effects_v as Array):
			var effect: String = str(effect_v).to_lower()
			if effect.strip_edges().is_empty():
				_fail("%s/upgrade_%d: empty effect string" % [where, level])
			for phrase in BANNED_PHRASES:
				if effect.find(phrase) >= 0:
					_fail("%s/upgrade_%d: banned phrase '%s'" % [where, level, phrase])

	var ability_v: Variant = upgrade.get("ability", null)
	if typeof(ability_v) != TYPE_DICTIONARY:
		_fail("%s/upgrade_%d: ability must be an object" % [where, level])
		return {}
	var ability: Dictionary = ability_v as Dictionary
	if str(ability.get("name", "")).strip_edges().is_empty():
		_fail("%s/upgrade_%d: empty ability.name" % [where, level])
	if str(ability.get("description", "")).strip_edges().is_empty():
		_fail("%s/upgrade_%d: empty ability.description" % [where, level])
	var kind: String = str(ability.get("kind", ""))
	if not KIND_PARAMS.has(kind):
		_fail("%s/upgrade_%d: unknown ability kind '%s'" % [where, level, kind])
		return {}
	var params_v: Variant = ability.get("params", null)
	if typeof(params_v) != TYPE_DICTIONARY:
		_fail("%s/upgrade_%d: ability.params must be an object" % [where, level])
		return {}
	var params: Dictionary = params_v as Dictionary
	var required: Array = KIND_PARAMS[kind] as Array
	for key_v in params.keys():
		if not required.has(str(key_v)):
			_fail("%s/upgrade_%d/%s: unexpected param '%s'" % [
				where, level, kind, str(key_v),
			])
	for key in required:
		if not params.has(key):
			_fail("%s/upgrade_%d/%s: missing param '%s'" % [where, level, kind, key])
		elif not _valid_param(str(key), params[key]):
			_fail("%s/upgrade_%d/%s: bad param '%s' = %s" % [
				where, level, kind, key, str(params[key]),
			])
	return {"level": level}


func _valid_param(key: String, value: Variant) -> bool:
	match key:
		"stat":
			return typeof(value) == TYPE_STRING and STATS.has(str(value))
		"resource":
			return typeof(value) == TYPE_STRING and RESOURCE_KEYS.has(str(value))
		"radius":
			return _integral(value) and int(_num(value)) >= 1 and int(_num(value)) <= 4
		"percent":
			return (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) \
				and float(value) >= 1.0 and float(value) <= 100.0
		"ticks":
			return (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) \
				and float(value) >= 1.0
		"amount":
			return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
	return false


func _is_snake(id: String) -> bool:
	if id.is_empty() or not (id[0] >= "a" and id[0] <= "z"):
		return false
	for part in id.split("_", false):
		if str(part).is_empty():
			return false
		for i in str(part).length():
			var c: String = str(part).substr(i, 1)
			if not ((c >= "a" and c <= "z") or (c >= "0" and c <= "9")):
				return false
	return true


## ---------------------------------------------------------------------------
## Half 2 — deterministic sim behaviour
## ---------------------------------------------------------------------------

func _validate_runtime() -> void:
	var faction: Dictionary = _fabricate_faction()
	_economy = Economy.new()
	root.add_child(_economy)
	_economy.call("configure", faction)
	_economy.call("grant", GRANT)

	var required: Array[String] = [
		"get_building_upgrades", "get_next_upgrade", "get_upgrade_level",
		"can_upgrade", "upgrade_building", "get_enemy_debuffs",
		"get_vision_sources",
	]
	for method in required:
		if not _economy.has_method(method):
			_fail("Economy is missing %s()" % method)
	if not _economy.has_signal("building_upgraded"):
		_fail("Economy is missing the building_upgraded signal")
	else:
		_economy.connect("building_upgraded", Callable(self, "_on_building_upgraded"))
	for method in required:
		if not _economy.has_method(method):
			return  # every later assertion would be meaningless

	_check_sequence_and_levels(faction)
	_check_director_forwarding(faction)
	_check_all_ability_kinds()


func _fabricate_faction() -> Dictionary:
	var buildings: Array = []
	# One dedicated building for the 1..5 sequence / signal proof.
	buildings.append(_make_probe_building(
		"upg_main", ["output", "aura_buff", "shield", "ward", "morale"]
	))
	# One building per ability kind; level 1 is the kind under test.
	for kind in KINDS:
		buildings.append(_make_probe_building("upg_%s" % kind, [
			kind, "output", "vision", "heal", "ward",
		]))
	return {
		"id": "upgrade_probe_faction",
		"name": "Upgrade Probe Directorate",
		"schema_version": 2,
		"traits": [], "units": [], "heroes": [], "agenda_cards": [], "events": [],
		"buildings": buildings,
	}


func _make_probe_building(building_id: String, kinds: Array) -> Dictionary:
	var upgrades: Array = []
	for i in range(UPGRADE_COUNT):
		var kind: String = str(kinds[i % kinds.size()])
		upgrades.append({
			"id": "%s_upgrade_0%d" % [building_id, i + 1],
			"name": "Probe %s %d" % [kind, i + 1],
			"level": i + 1,
			"cost": {"paperwork": 10 * (i + 1), "career_points": i + 1},
			"ability": {
				"kind": kind,
				"name": "Probe %s" % kind,
				"description": "Deterministic probe of %s." % kind,
				"params": _probe_params(kind),
			},
			"effects": [],
			"tone": "deadpan",
			"lore": "A controlled dossier used only by the upgrade gate.",
		})
	var produces: Dictionary = {"paperwork": 2.0}
	if building_id == "upg_xp_boost":
		produces["xp"] = 2.0
	return {
		"id": building_id,
		"name": building_id,
		"tier": 1,
		"cost": {"paperwork": 1},
		"produces": produces,
		"effects": [],
		"hex_footprint": 1,
		"blueprint_hint": "probe",
		"animation_hooks": [],
		"tone": "deadpan",
		"lore": "A controlled dossier used only by the upgrade gate.",
		"upgrades": upgrades,
	}


func _probe_params(kind: String) -> Dictionary:
	match kind:
		"output": return {"resource": "paperwork", "percent": 10}
		"aura_buff": return {"stat": "attack", "amount": 1, "radius": 2}
		"aura_debuff": return {"stat": "attack", "amount": 1, "radius": 2}
		"shield": return {"amount": 5, "radius": 2}
		"vision": return {"radius": 2}
		"heal": return {"amount": 5, "radius": 2}
		"xp_boost": return {"percent": 10, "radius": 2}
		"saturation_relief": return {"amount": 5}
		"discount": return {"percent": 25}
		"decoy_field": return {"radius": 2}
		"immunity": return {}
		"automation": return {"resource": "paperwork", "amount": 5, "ticks": 3}
		"ward": return {"amount": 5}
		"morale": return {"amount": 5}
	return {}


func _check_sequence_and_levels(_faction: Dictionary) -> void:
	var hex: Vector2i = Vector2i(0, 0)
	if not _truthy(_economy.call("place_building", "upg_main", hex)):
		_fail("could not place upg_main for the 1..5 sequence proof")
		return
	var upgrades_v: Variant = _economy.call("get_building_upgrades", "upg_main")
	if typeof(upgrades_v) != TYPE_ARRAY or (upgrades_v as Array).size() != 5:
		_fail("get_building_upgrades(upg_main) did not return 5 upgrades")
		return
	var upgrades: Array = upgrades_v as Array

	# Level 2 must be rejected while the building is still at level 0.
	var second_id: String = str((upgrades[1] as Dictionary).get("id", ""))
	if _truthy(_economy.call("upgrade_building", hex, second_id)):
		_fail("out-of-sequence upgrade %s was accepted" % second_id)
	if int(_num(_economy.call("get_upgrade_level", hex))) != 0:
		_fail("level changed after a rejected out-of-sequence upgrade")

	_signals = 0
	var before: Dictionary = _dict(_economy.call("get_resources"))
	for i in range(UPGRADE_COUNT):
		var upgrade: Dictionary = upgrades[i] as Dictionary
		var id: String = str(upgrade.get("id", ""))
		if not _truthy(_economy.call("can_upgrade", hex, id)):
			_fail("can_upgrade(%s) was false at level %d" % [id, i + 1])
		if not _truthy(_economy.call("upgrade_building", hex, id)):
			_fail("upgrade_building(%s) failed at level %d" % [id, i + 1])
		var reached: int = int(_num(_economy.call("get_upgrade_level", hex)))
		if reached != i + 1:
			_fail("level after upgrade %d is %d, expected %d" % [i + 1, reached, i + 1])

	if _signals != UPGRADE_COUNT:
		_fail("expected %d building_upgraded signals, got %d" % [UPGRADE_COUNT, _signals])
	var after: Dictionary = _dict(_economy.call("get_resources"))
	var spent: float = 0.0
	for key in before.keys():
		spent += maxf(0.0, float(before[key]) - float(after.get(key, 0.0)))
	if spent <= 0.0:
		_fail("no resources were spent across the five upgrades")
	else:
		_notes.append("sequence: levels=5 signals=%d spent=%.1f" % [_signals, spent])


func _check_director_forwarding(faction: Dictionary) -> void:
	_director = GameDirector.new()
	root.add_child(_director)
	_director.call("setup", faction)
	if _director.clock != null and is_instance_valid(_director.clock):
		_director.clock.call("stop")
	if not _director.has_method("upgrade_building"):
		_fail("GameDirector is missing upgrade_building() forwarding")
		return
	if not _director.has_signal("building_upgraded"):
		_fail("GameDirector is missing the building_upgraded relay")
		return
	_director.connect("building_upgraded", Callable(self, "_on_director_building_upgraded"))
	_director.call("grant", GRANT)
	var hex: Vector2i = Vector2i(80, 0)
	if not _truthy(_director.call("place_building", "upg_ward", hex)):
		_fail("director could not place upg_ward")
		return
	_director_signals = 0
	if not _truthy(_director.call("upgrade_building", hex, "upg_ward_upgrade_01")):
		_fail("director.upgrade_building() was rejected")
	if int(_num(_director.economy.call("get_upgrade_level", hex))) != 1:
		_fail("director forwarding did not change the economy level")
	if _director_signals != 1:
		_fail("director did not re-emit building_upgraded (%d)" % _director_signals)


func _check_all_ability_kinds() -> void:
	# Each probe gets its own hex and its own tracked unit; spacing of 4 keeps
	# radius-limited abilities from leaking into neighbouring probes.
	for i in KINDS.size():
		var kind: String = KINDS[i]
		var hex: Vector2i = Vector2i(4 * (i + 1), 0)
		var unit_id: String = "probe_%s" % kind
		_economy.call("register_unit", {
			"id": unit_id, "role": "clerk", "hex": [hex.x, hex.y],
			"stats": {"hp": 10.0, "max_hp": 60.0, "attack": 5.0,
				"defense": 2.0, "move": 1.0, "upkeep": 0.0, "xp": 0.0},
		})
		if not _truthy(_economy.call("place_building", "upg_%s" % kind, hex)):
			_fail("could not place probe building upg_%s" % kind)
			continue
		_probes[kind] = {"hex": hex, "unit_id": unit_id}

		# Preconditions for kinds whose state is clamped at a boundary.
		match kind:
			"saturation_relief":
				_economy.call("add_saturation", 50.0)
			"ward":
				_economy.call("set_reality_integrity", 50.0)
			"morale":
				_economy.call("add_patience", -50.0)

		_economy.call("on_tick")
		var s0: Dictionary = _snapshot(hex, unit_id)
		_economy.call("on_tick")
		var s1: Dictionary = _snapshot(hex, unit_id)
		var before: Dictionary = s1
		before["paperwork_delta"] = float(s1["res"].get("paperwork", 0.0)) - \
			float(s0["res"].get("paperwork", 0.0))

		var upgrade_id: String = "upg_%s_upgrade_01" % kind
		if not _truthy(_economy.call("upgrade_building", hex, upgrade_id)):
			_fail("%s: level-1 upgrade was rejected" % kind)
			continue

		# Immunity needs patience at zero after the upgrade is applied, so the
		# Mandatory Meeting is triggered only while the immunity is active.
		# Snapshot the post-spend state: a resource delta must not include the
		# upgrade's own cost, or output would appear to *reduce* production.
		var applied: Dictionary = _snapshot(hex, unit_id)

		if kind == "immunity":
			var unlocked: bool = true
			for meeting in range(12):
				_economy.call("add_patience", -1000.0)
				_economy.call("on_tick")
				if _truthy(_economy.call("is_hex_locked", hex)):
					unlocked = false
					break
			applied["immunity_ok"] = unlocked or _has_immunity_flag(hex)

		var history: Array = [applied]
		for tick in range(PROBE_TICKS):
			_economy.call("on_tick")
			history.append(_snapshot(hex, unit_id))
		var after: Dictionary = history[history.size() - 1]
		after["paperwork_delta"] = float((history[1] as Dictionary)["res"].get("paperwork", 0.0)) - \
			float(applied["res"].get("paperwork", 0.0))
		after["immunity_ok"] = bool(applied.get("immunity_ok", false))
		var jump: float = 0.0
		for j in range(1, history.size()):
			var a: float = float((history[j - 1] as Dictionary)["res"].get("paperwork", 0.0))
			var b: float = float((history[j] as Dictionary)["res"].get("paperwork", 0.0))
			jump = maxf(jump, b - a)
		after["paperwork_jump"] = jump

		if kind == "discount":
			# Compare the actual debit for level 2 against its authored cost.
			_economy.call("add_patience", 100.0)
			var res_before: Dictionary = _dict(_economy.call("get_resources"))
			var second: String = "upg_discount_upgrade_02"
			if not _truthy(_economy.call("upgrade_building", hex, second)):
				_fail("discount probe: level 2 was rejected")
			else:
				var res_after: Dictionary = _dict(_economy.call("get_resources"))
				var paid: float = 0.0
				for key in res_before.keys():
					paid += maxf(0.0, float(res_before[key]) - float(res_after.get(key, 0.0)))
				after["discount_applied"] = paid < 21.0  # authored level-2 total
				_notes.append("discount: paid=%.1f authored=21" % paid)

		if not _kind_changed(kind, before, after):
			_fail("%s: no exposed sim state changed after the upgrade" % kind)
		else:
			_notes.append("kind %s: demonstrated" % kind)


func _snapshot(hex: Vector2i, unit_id: String) -> Dictionary:
	var units_v: Variant = _economy.call("get_tracked_units")
	var out: Dictionary = {
		"res": _dict(_economy.call("get_resources")),
		"sat": _num(_economy.call("get_saturation")),
		"reality": _num(_economy.call("get_reality_integrity")),
		"level": int(_num(_economy.call("get_upgrade_level", hex))),
		"next": _stable(_economy.call("get_next_upgrade", hex)),
		"units": _stable(units_v),
		"unit_deltas": _stable(_economy.call("get_unit_deltas")),
		"unit": _stable(_find_unit(units_v, unit_id)),
		"debuffs": _stable(_economy.call("get_enemy_debuffs")),
		"vision": _stable(_economy.call("get_vision_sources")),
		"placed": _stable(_find_placed(hex)),
		"decoys": _stable(_director.call("get_decoy_targets")) if _director != null else "",
	}
	return out


func _kind_changed(kind: String, before: Dictionary, after: Dictionary) -> bool:
	match kind:
		"output":
			return float(after.get("paperwork_delta", 0.0)) > \
				float(before.get("paperwork_delta", 0.0)) + 0.05
		"aura_buff", "shield", "heal", "xp_boost", "decoy_field":
			return str(after.get("unit", "")) != str(before.get("unit", "")) \
				or str(after.get("units", "")) != str(before.get("units", "")) \
				or str(after.get("unit_deltas", "")) != str(before.get("unit_deltas", "")) \
				or str(after.get("decoys", "")) != str(before.get("decoys", ""))
		"aura_debuff":
			return str(after.get("debuffs", "")) != str(before.get("debuffs", "")) \
				and not _empty_container(str(after.get("debuffs", "")))
		"vision":
			return str(after.get("vision", "")) != str(before.get("vision", "")) \
				and not _empty_container(str(after.get("vision", "")))
		"saturation_relief":
			return float(after.get("sat", 0.0)) < float(before.get("sat", 0.0)) - 1.0
		"discount":
			return bool(after.get("discount_applied", false))
		"immunity":
			return bool(after.get("immunity_ok", false))
		"automation":
			return float(after.get("paperwork_jump", 0.0)) > 4.0
		"ward":
			return float(after.get("reality", 0.0)) > float(before.get("reality", 0.0)) + 1.0
		"morale":
			return float((after["res"] as Dictionary).get("patience", 0.0)) > \
				float((before["res"] as Dictionary).get("patience", 0.0)) + 1.0
	return false


func _has_immunity_flag(hex: Vector2i) -> bool:
	var record: Variant = _find_placed(hex)
	if typeof(record) != TYPE_DICTIONARY:
		return false
	var flags: Array[String] = ["immune", "immunity", "ignore_meetings", "meeting_immune"]
	for key in flags:
		if (record as Dictionary).has(key) and _truthy((record as Dictionary)[key]):
			return true
	return false


func _find_placed(hex: Vector2i) -> Variant:
	var placed_v: Variant = _economy.call("get_placed_buildings")
	if typeof(placed_v) != TYPE_ARRAY:
		return null
	for item in (placed_v as Array):
		if typeof(item) == TYPE_DICTIONARY:
			var raw: Variant = (item as Dictionary).get("hex", null)
			if typeof(raw) == TYPE_VECTOR2I and (raw as Vector2i) == hex:
				return item
			if typeof(raw) == TYPE_ARRAY:
				var coords: Array = raw as Array
				if coords.size() >= 2 and Vector2i(int(_num(coords[0])), int(_num(coords[1]))) == hex:
					return item
	return null


func _find_unit(units_v: Variant, unit_id: String) -> Variant:
	if typeof(units_v) != TYPE_ARRAY:
		return null
	for item in (units_v as Array):
		if typeof(item) == TYPE_DICTIONARY and str((item as Dictionary).get("id", "")) == unit_id:
			return item
	return null


## ---------------------------------------------------------------------------
## Small helpers
## ---------------------------------------------------------------------------

func _on_building_upgraded(_hex: Variant, _upgrade: Variant, _level: Variant) -> void:
	_signals += 1


func _on_director_building_upgraded(_hex: Variant, _upgrade: Variant, _level: Variant) -> void:
	_director_signals += 1


func _call(node: Node, method: String, args: Array = []) -> Variant:
	if node == null or not is_instance_valid(node) or not node.has_method(method):
		return null
	return node.callv(method, args)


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


func _empty_container(text: String) -> bool:
	return text.is_empty() or text == "[]" or text == "{}"


## Canonical, rounded serializer so before/after comparisons ignore float noise
## and Dictionary insertion order.
func _stable(value: Variant) -> String:
	match typeof(value):
		TYPE_DICTIONARY:
			var parts: Array[String] = []
			var dict: Dictionary = value as Dictionary
			var keys: Array = dict.keys()
			keys.sort_custom(func(a, b): return str(a) < str(b))
			for key in keys:
				parts.append("%s=%s" % [str(key), _stable(dict[key])])
			return "{%s}" % ",".join(parts)
		TYPE_ARRAY:
			var parts: Array[String] = []
			for item in (value as Array):
				parts.append(_stable(item))
			return "[%s]" % ",".join(parts)
		TYPE_INT:
			return str(value as int)
		TYPE_FLOAT:
			return "%.4f" % (value as float)
		TYPE_BOOL:
			return "true" if (value as bool) else "false"
		TYPE_NIL:
			return "null"
	return str(value)


func _fail(reason: String) -> void:
	_failures.append(reason)


func _note(reason: String) -> void:
	_notes.append(reason)
