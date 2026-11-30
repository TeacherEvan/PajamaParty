## era_system.gd — four data-authored eras of administrative maturity.
##
## Eras come from FactionDatabase.get_reference("eras") with a hardcoded
## four-entry fallback so a bare harness still has a progression ladder. The
## gate uses the two conditions the sim can actually verify — a placed generic
## requirement building and a set of resource thresholds — and stays permissive
## for anything else (the same rule as world_systems.gd::_unlock_satisfied).
##
## PLAYABILITY: the four requirement buildings (paper_mill, meeting_room,
## archive_shaft, ministry_seat) are generic shells that the map never spawns.
## configure() therefore seeds one of each at fixed unused hexes well outside
## the starting cluster and the two hostile structures. The seed grants exactly
## their build cost plus the first era's small requirement, then spends the cost
## through Economy.place_building(), so the net resource gift is only the first
## era's threshold (25 paperwork, 1 approval). Later eras are earned normally.
##
## Usage:
##   var eras := EraSystem.new()
##   add_child(eras)
##   eras.set_economy(economy)
##   eras.era_changed.connect(_on_era_changed)
##   eras.configure(faction)

extends Node

signal era_changed(era: Dictionary)

const TICKS_PER_SECOND: int = 10

## Seed plots: far from the radius-2 starting cluster, (5,-2) Audit Target and
## (-5,3) Rival Ministry. They are colinear at q=8 so no two are adjacent and
## they cannot inflate Bureaucratic Saturation.
const SEED_HEXES: Array[Vector2i] = [
	Vector2i(8, 0), Vector2i(8, 1), Vector2i(8, 2), Vector2i(8, 3),
]

const FALLBACK_ERAS: Array[Dictionary] = [
	{
		"id": "internship", "name": "Internship", "index": 0,
		"description": "Borrowed chairs and decorative stamps.",
		"unlocks": ["Form 0: Authorization of Self"],
		"requirement": {"building": "paper_mill", "resources": {"paperwork": 25, "approvals": 1}},
		"era_event": {"title": "First Day", "description": "Confirm receipt before it is sent."},
		"tone": "deadpan", "lore": "Nothing is built on this foundation.",
	},
	{
		"id": "middle_management", "name": "Middle Management", "index": 1,
		"description": "A title with exactly enough authority to schedule a meeting.",
		"unlocks": ["Quarterly Sync Room"],
		"requirement": {"building": "meeting_room", "resources": {"paperwork": 120, "stamps": 20, "approvals": 10}},
		"era_event": {"title": "Promotion", "description": "Effective last quarter."},
		"tone": "slapstick", "lore": "Authority is a hot potato.",
	},
	{
		"id": "bureaucratic_maturity", "name": "Bureaucratic Maturity", "index": 2,
		"description": "The org chart contains loops.",
		"unlocks": ["Self-Auditing Archive Wing"],
		"requirement": {"building": "archive_shaft", "resources": {"paperwork": 400, "stamps": 75, "approvals": 50}},
		"era_event": {"title": "The Audit That Audited Itself", "description": "Findings are pending findings."},
		"tone": "surreal", "lore": "The institution needs witnesses, not employees.",
	},
	{
		"id": "eternal_review", "name": "Eternal Review", "index": 3,
		"description": "Time itself requires approval.",
		"unlocks": ["Chamber of Perpetual Pending"],
		"requirement": {"building": "ministry_seat", "resources": {"paperwork": 1000, "stamps": 200, "approvals": 150}},
		"era_event": {"title": "The Clock Resigns", "description": "Seconds issued on request."},
		"tone": "surreal", "lore": "Eternal Review is a held breath.",
	},
]

var faction_id: String = ""

var _economy: Node = null
var _eras: Array[Dictionary] = []
var _index: int = 0
var _seeded: Array[String] = []


func configure(faction: Dictionary) -> void:
	var boxed: Dictionary = {}
	if typeof(faction) == TYPE_DICTIONARY:
		boxed = faction as Dictionary
	faction_id = str(boxed.get("id", ""))
	_index = 0
	_seeded.clear()

	# FactionDatabase is an autoload; resolve by node path so isolated harnesses
	# compile exactly as they do for Economy and WorldSystems.
	var reference: Dictionary = {}
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null and tree.root != null:
			var db: Node = tree.root.get_node_or_null(NodePath("FactionDatabase"))
			if db != null:
				var value: Variant = db.call("get_reference", "eras")
				if typeof(value) == TYPE_DICTIONARY:
					reference = value as Dictionary
	_eras.clear()
	for item in _as_array(reference.get("entries", [])):
		if typeof(item) == TYPE_DICTIONARY:
			_eras.append((item as Dictionary).duplicate(true))
	if _eras.is_empty():
		for item in FALLBACK_ERAS:
			_eras.append(item.duplicate(true))
	_eras.sort_custom(_by_index)
	seed_requirement_buildings()


func set_economy(economy: Node) -> void:
	_economy = economy


## Place one shell per distinct requirement building. The onboarding grant is
## exactly coverable: cost totals 270 paperwork / 25 approvals / 40 stamps, and
## era 0 needs another 25 paperwork / 1 approval, so the player starts with the
## first promotion affordable but nothing for later eras.
func seed_requirement_buildings() -> void:
	_seeded.clear()
	if _economy == null:
		return
	var costs: Dictionary = {}
	var required: Dictionary = {}
	for era in _eras:
		var requirement: Dictionary = _as_dict((era as Dictionary).get("requirement", {}))
		var building_id: String = str(requirement.get("building", "")).strip_edges()
		if not building_id.is_empty() and not costs.has(building_id):
			costs[building_id] = {}
		# Onboarding grant covers the FIRST promotion (era index+1), so the
		# gates are immediately reachable from a fresh match. Later eras are
		# earned from normal production.
		if int((era as Dictionary).get("index", 0)) == _index + 1:
			_merge_numbers(required, _as_dict(requirement.get("resources", {})))

	# Index the authored generic cost without invoking EffectSchema: costs are
	# typed maps, and Economy already indexes the same reference file.
	var db_costs: Dictionary = {}
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null and tree.root != null:
			var db: Node = tree.root.get_node_or_null(NodePath("FactionDatabase"))
			if db != null:
				var value: Variant = db.call("get_reference", "generic_buildings")
				if typeof(value) == TYPE_DICTIONARY:
					for item in _as_array((value as Dictionary).get("entries", [])):
						if typeof(item) == TYPE_DICTIONARY:
							var entry: Dictionary = item as Dictionary
							db_costs[str(entry.get("id", ""))] = _as_dict(entry.get("cost", {}))
	var needed: Dictionary = {}
	for building_id in costs.keys():
		_merge_numbers(needed, _as_dict(db_costs.get(building_id, {})))
	_merge_numbers(needed, required)

	# Grant and immediately spend: no net resources beyond the first era gate.
	if not needed.is_empty():
		_economy.call("grant", needed)
	var hex_index: int = 0
	for building_id in costs.keys():
		if hex_index >= SEED_HEXES.size():
			break
		if bool(_economy.call("place_building", building_id, SEED_HEXES[hex_index])):
			_seeded.append("%s@%s" % [building_id, str(SEED_HEXES[hex_index])])
		hex_index += 1


## -------------------------------------------------------------------------
## Host-facing reads
## -------------------------------------------------------------------------

func get_eras() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in _eras.size():
		var entry: Dictionary = (_eras[i] as Dictionary).duplicate(true)
		entry["current"] = i == _index
		entry["unlocked"] = i <= _index
		out.append(entry)
	return out


func get_current_era() -> Dictionary:
	if _index < 0 or _index >= _eras.size():
		return {}
	var entry: Dictionary = (_eras[_index] as Dictionary).duplicate(true)
	entry["current"] = true
	entry["unlocked"] = true
	return entry


func get_seeded_buildings() -> Array[String]:
	return _seeded.duplicate()


## Strict only for the two conditions the sim can verify: the placed building
## and the resource amounts. Unrecognised requirement shapes are permissive.
func can_advance() -> Dictionary:
	var result: Dictionary = {
		"ok": false, "reason": "", "missing_building": "", "missing_resources": {},
	}
	if _eras.is_empty():
		result["reason"] = "no_eras"
		return result
	if _index >= _eras.size() - 1:
		result["reason"] = "final_era"
		return result
	var next_era: Dictionary = _eras[_index + 1] as Dictionary
	var requirement_v: Variant = next_era.get("requirement", null)
	if typeof(requirement_v) != TYPE_DICTIONARY:
		result["ok"] = true
		result["reason"] = "permissive: unknown requirement shape"
		return result
	var requirement: Dictionary = requirement_v as Dictionary
	var building_id: String = str(requirement.get("building", "")).strip_edges()
	var missing: Dictionary = {}
	var resources_v: Variant = requirement.get("resources", null)
	if typeof(resources_v) == TYPE_DICTIONARY:
		var available: Dictionary = {}
		if _economy != null:
			var values: Variant = _economy.call("get_resources")
			if typeof(values) == TYPE_DICTIONARY:
				available = values as Dictionary
		for key in (resources_v as Dictionary).keys():
			var name: String = str(key)
			var shortfall: float = _num((resources_v as Dictionary)[key]) - _num(available.get(name, 0.0))
			if shortfall > 0.000001:
				missing[name] = shortfall
	elif resources_v != null:
		# A non-map requirement is not one of the verifiable conditions; let it pass.
		pass

	if not building_id.is_empty() and not _has_building(building_id):
		result["missing_building"] = building_id
	if not missing.is_empty():
		result["missing_resources"] = missing
	if result["missing_building"] == "" and missing.is_empty():
		result["ok"] = true
		result["reason"] = "requirements_met"
	elif not result["missing_building"].is_empty() and missing.is_empty():
		result["reason"] = "missing_building"
	elif result["missing_building"].is_empty():
		result["reason"] = "missing_resources"
	else:
		result["reason"] = "missing_building_and_resources"
	return result


func advance_era() -> Dictionary:
	var gate: Dictionary = can_advance()
	if not bool(gate.get("ok", false)):
		return {
			"ok": false, "reason": str(gate.get("reason", "blocked")),
			"era": get_current_era(), "spent": {},
		}
	var next_era: Dictionary = _eras[_index + 1] as Dictionary
	var requirement: Dictionary = _as_dict(next_era.get("requirement", {}))
	var cost: Dictionary = _as_dict(requirement.get("resources", {}))
	if not cost.is_empty() and _economy != null:
		# Charge only after every gate passed; no partial spend on a failed advance.
		_economy.call("spend", cost)
	_index += 1
	var advanced: Dictionary = get_current_era()
	advanced["from"] = _index - 1
	advanced["event"] = _as_dict(next_era.get("era_event", {})).duplicate(true)
	era_changed.emit(advanced)
	return {"ok": true, "reason": "advanced", "era": advanced, "spent": cost.duplicate(true)}


## -------------------------------------------------------------------------
## Internals
## -------------------------------------------------------------------------

func _has_building(building_id: String) -> bool:
	if _economy == null:
		return false
	var placed_v: Variant = _economy.call("get_placed_buildings")
	if typeof(placed_v) != TYPE_ARRAY:
		return false
	for item in (placed_v as Array):
		if typeof(item) == TYPE_DICTIONARY and str((item as Dictionary).get("id", "")) == building_id:
			return true
	return false


func _by_index(a: Variant, b: Variant) -> bool:
	return int(_as_dict(a).get("index", 0)) < int(_as_dict(b).get("index", 0))


func _merge_numbers(target: Dictionary, source: Dictionary) -> void:
	for key in source.keys():
		var name: String = str(key)
		target[name] = float(target.get(name, 0.0)) + _num(source[key])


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
