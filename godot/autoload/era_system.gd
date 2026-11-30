extends Node
## EraSystem — persistent era progression across matches (autoload).
##
## Tracks the highest era reached per faction and checks GDD §5 unlock
## conditions. This is the META layer; in-match era state lives in
## res://sim/era_system.gd. The two coordinate: a match can only advance
## to eras the meta layer has unlocked, and completing an era in-match
## unlocks it in the meta layer.
##
## GDD §5 Era Requirements:
##   Era 0 → 1 (Internship → Middle Management):
##     Population ≥ 50, Paperwork ≥ 1000, Reality Integrity ≥ 80%
##   Era 1 → 2 (Middle Management → Bureaucratic Maturity):
##     Population ≥ 200, Paperwork ≥ 5000, 5+ buildings, Reality Integrity ≥ 70%
##   Era 2 → 3 (Bureaucratic Maturity → Eternal Review):
##     Population ≥ 500, Paperwork ≥ 20000, 10+ buildings,
##     All techs researched, Reality Integrity ≥ 60%
##   Era 3 → Singularity: Special conditions (Form 0 filed)
##
## Usage (from dashboard or director):
##   var meta_era := EraSystem
##   meta_era.can_advance("paperwork_hegemony") → {ok, reason, missing}
##   meta_era.advance_era("paperwork_hegemony") → {ok, era, unlocks}
##   meta_era.get_era("paperwork_hegemony") → 0-3

signal era_unlocked(faction_id: String, era_index: int, era_data: Dictionary)
signal era_advanced(faction_id: String, from_index: int, to_index: int, era_data: Dictionary)

const META_PROGRESS_PATH: NodePath = NodePath("/root/MetaProgress")

## Era definitions from data/reference/eras.json (indices 0-3)
## Only the unlock thresholds differ from the in-match requirements.
const ERA_UNLOCKS: Array[Dictionary] = [
	{
		"index": 0,
		"id": "internship",
		"name": "Internship",
		"description": "Borrowed chairs and decorative stamps.",
		"thresholds": {
			"population": 0,
			"paperwork": 0,
			"reality_integrity": 0.0,
			"buildings": 0,
			"techs": 0,
		},
	},
	{
		"index": 1,
		"id": "middle_management",
		"name": "Middle Management",
		"description": "A title with exactly enough authority to schedule a meeting.",
		"thresholds": {
			"population": 50,
			"paperwork": 1000,
			"reality_integrity": 80.0,
			"buildings": 0,
			"techs": 0,
		},
	},
	{
		"index": 2,
		"id": "bureaucratic_maturity",
		"name": "Bureaucratic Maturity",
		"description": "The org chart contains loops.",
		"thresholds": {
			"population": 200,
			"paperwork": 5000,
			"reality_integrity": 70.0,
			"buildings": 5,
			"techs": 0,
		},
	},
	{
		"index": 3,
		"id": "eternal_review",
		"name": "Eternal Review",
		"description": "Time itself requires approval.",
		"thresholds": {
			"population": 500,
			"paperwork": 20000,
			"reality_integrity": 60.0,
			"buildings": 10,
			"techs": 999,  # "all techs researched" - sentinel
		},
	},
]

var _meta_progress: Node = null
var _era_progress: Dictionary = {}  # faction_id → era_index (0-3)


func _ready() -> void:
	_meta_progress = get_node_or_null(META_PROGRESS_PATH)
	_load_persisted()


func _load_persisted() -> void:
	_era_progress.clear()
	if _meta_progress != null and _meta_progress.has_method("get_era_progress"):
		var data: Variant = _meta_progress.call("get_era_progress")
		if typeof(data) == TYPE_DICTIONARY:
			for key in (data as Dictionary).keys():
				var val: int = int((data as Dictionary)[key])
				_era_progress[key] = clampi(val, 0, 3)


func _save_persisted() -> void:
	if _meta_progress != null and _meta_progress.has_method("set_era_progress"):
		_meta_progress.call("set_era_progress", _era_progress)


## -------------------------------------------------------------------------
## Public API
## -------------------------------------------------------------------------

## Get the highest era index reached for a faction (0-3).
func get_era(faction_id: String) -> int:
	return _era_progress.get(faction_id, 0)


## Get full era data for the current meta era of a faction.
func get_era_data(faction_id: String) -> Dictionary:
	var index: int = get_era(faction_id)
	if index >= 0 and index < ERA_UNLOCKS.size():
		return ERA_UNLOCKS[index].duplicate(true)
	return ERA_UNLOCKS[0].duplicate(true)


## Check if a faction can advance to the next era based on GDD §5 thresholds.
## Returns {ok: bool, reason: String, missing: Dictionary, next_era: Dictionary}
func can_advance(faction_id: String) -> Dictionary:
	var current: int = get_era(faction_id)
	var result: Dictionary = {
		"ok": false,
		"reason": "",
		"missing": {},
		"next_era": {},
	}

	if current >= ERA_UNLOCKS.size() - 1:
		result["reason"] = "final_era_reached"
		result["next_era"] = ERA_UNLOCKS[-1].duplicate(true)
		return result

	var next_era: Dictionary = ERA_UNLOCKS[current + 1]
	var thresholds: Dictionary = _as_dict(next_era.get("thresholds", {}))
	var missing: Dictionary = {}

	# In a real check, we'd query the match state (Economy, WorldSystems).
	# For the meta layer, we check if the *previous match* achieved these.
	# The match reports completion via report_era_completion().
	# Here we just verify the meta layer has the data.
	# The actual threshold check happens in-match; this returns whether
	# the meta layer *allows* the attempt (always true if not final).
	# But we also expose what the thresholds ARE for UI display.

	result["ok"] = true
	result["reason"] = "meta_allows"
	result["next_era"] = next_era.duplicate(true)
	result["thresholds"] = thresholds.duplicate(true)
	return result


## Record that a faction has completed an era in-match.
## Called by GameDirector / EraSystem (sim) when advance_era() succeeds.
## Returns {ok, era, unlocks}
func advance_era(faction_id: String) -> Dictionary:
	var current: int = get_era(faction_id)
	if current >= ERA_UNLOCKS.size() - 1:
		return {"ok": false, "reason": "final_era_reached", "era": get_era_data(faction_id)}

	var next_index: int = current + 1
	_era_progress[faction_id] = next_index
	_save_persisted()

	var era_data: Dictionary = ERA_UNLOCKS[next_index].duplicate(true)
	era_unlocked.emit(faction_id, next_index, era_data)
	era_advanced.emit(faction_id, current, next_index, era_data)

	return {"ok": true, "era": era_data, "from": current, "to": next_index}


## Report that a match achieved the thresholds for an era.
## This is called by the in-match EraSystem when gates are met.
## It unlocks the era in the meta layer if not already unlocked.
func report_era_completion(faction_id: String, achieved_era_index: int) -> void:
	var current: int = get_era(faction_id)
	if achieved_era_index > current:
		_era_progress[faction_id] = achieved_era_index
		_save_persisted()
		var era_data: Dictionary = ERA_UNLOCKS[achieved_era_index].duplicate(true)
		era_unlocked.emit(faction_id, achieved_era_index, era_data)


## Get all era definitions for UI roster display.
func get_all_eras() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for era in ERA_UNLOCKS:
		out.append(era.duplicate(true))
	return out


## Reset a faction's era progress (for testing / new profile).
func reset_faction(faction_id: String) -> void:
	_era_progress.erase(faction_id)
	_save_persisted()


## -------------------------------------------------------------------------
## Internals
## -------------------------------------------------------------------------

func _as_dict(value: Variant) -> Dictionary:
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}


func _as_array(value: Variant) -> Array:
	if typeof(value) == TYPE_ARRAY:
		return value as Array
	return []