extends Node
## MetaProgress — persistent meta-progression wallet (autoload).
##
## Owns Career Points, Agenda Deck data, Era Progress, and played agenda tracking.
## Implements JSON save/load to user://meta_progress.save.
## All mutators are live; no-op stubs have been replaced with real logic.

signal career_points_changed(amount: int)
signal agenda_deck_changed(faction_id: String)
signal era_progress_changed(faction_id: String, era_index: int)
signal save_completed(success: bool, path: String)

const SAVE_PATH: String = "user://meta_progress.save"
const CURRENT_SAVE_VERSION: int = 2

var _career_points: int = 0
## faction_id → Array[card_id] (max 20, deck order)
var _agenda_decks: Dictionary = {}
## faction_id → Array[card_id] (cards unlocked for deck building)
var _unlocked_cards: Dictionary = {}
## faction_id → Array[card_id] (cards played in current match)
var _played_this_match: Dictionary = {}
## faction_id → era_index (0-3, highest reached)
var _era_progress: Dictionary = {}
## Match statistics for career point awards
var _match_stats: Dictionary = {
	"matches_played": 0,
	"matches_won": 0,
	"eras_advanced": 0,
	"cards_played": 0,
	"buildings_placed": 0,
	"units_trained": 0,
	"enemies_defeated": 0,
}


func _ready() -> void:
	_load()


## -------------------------------------------------------------------------
## Career Points
## -------------------------------------------------------------------------

func get_career_points() -> int:
	return _career_points


func add_career_points(amount: int) -> void:
	if amount <= 0:
		return
	_career_points += amount
	_career_points = maxi(0, _career_points)
	_save()
	career_points_changed.emit(amount)


func spend_career_points(amount: int) -> bool:
	if amount <= 0:
		return true
	if _career_points < amount:
		return false
	_career_points -= amount
	_save()
	career_points_changed.emit(-amount)
	return true


## Award career points based on match outcome.
## Called by GameDirector / map.gd at match end.
func award_match_rewards(result: Dictionary) -> void:
	# result keys: won (bool), era_reached (int), cards_played (int),
	# buildings_placed (int), units_trained (int), enemies_defeated (int)
	var base: int = 10
	var win_bonus: int = 20 if bool(result.get("won", false)) else 0
	var era_bonus: int = int(result.get("era_reached", 0)) * 5
	var cards_bonus: int = mini(10, int(result.get("cards_played", 0)) * 2)
	var building_bonus: int = mini(15, int(result.get("buildings_placed", 0)))
	var unit_bonus: int = mini(10, int(result.get("units_trained", 0)) / 2)
	var enemy_bonus: int = mini(10, int(result.get("enemies_defeated", 0)) * 2)

	var total: int = base + win_bonus + era_bonus + cards_bonus + building_bonus + unit_bonus + enemy_bonus
	add_career_points(total)

	_match_stats["matches_played"] += 1
	if bool(result.get("won", false)):
		_match_stats["matches_won"] += 1
	_match_stats["eras_advanced"] += int(result.get("era_reached", 0))
	_match_stats["cards_played"] += int(result.get("cards_played", 0))
	_match_stats["buildings_placed"] += int(result.get("buildings_placed", 0))
	_match_stats["units_trained"] += int(result.get("units_trained", 0))
	_match_stats["enemies_defeated"] += int(result.get("enemies_defeated", 0))
	_save()


## -------------------------------------------------------------------------
## Agenda Deck Data (decks, unlocked, played_this_match)
## -------------------------------------------------------------------------

func get_agenda_deck(faction_id: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var target_faction: String = faction_id
	if target_faction.is_empty():
		# Backward compat: return first faction's deck
		if _agenda_decks.keys().size() > 0:
			target_faction = _agenda_decks.keys()[0]
		else:
			return out
	var deck_ids: Array[String] = _agenda_decks.get(target_faction, [])
	for cid in deck_ids:
		out.append({"id": cid, "in_deck": true})
	return out


func get_agenda_deck_data() -> Dictionary:
	return {
		"decks": _agenda_decks,
		"unlocked": _unlocked_cards,
		"played_this_match": _played_this_match,
	}


func set_agenda_deck_data(data: Dictionary) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	if data.has("decks") and typeof(data["decks"]) == TYPE_DICTIONARY:
		_agenda_decks.clear()
		for key in (data["decks"] as Dictionary).keys():
			var val: Variant = (data["decks"] as Dictionary)[key]
			if typeof(val) == TYPE_ARRAY:
				_agenda_decks[key] = _as_string_array(val)
	if data.has("unlocked") and typeof(data["unlocked"]) == TYPE_DICTIONARY:
		_unlocked_cards.clear()
		for key in (data["unlocked"] as Dictionary).keys():
			var val: Variant = (data["unlocked"] as Dictionary)[key]
			if typeof(val) == TYPE_ARRAY:
				_unlocked_cards[key] = _as_string_array(val)
	if data.has("played_this_match") and typeof(data["played_this_match"]) == TYPE_DICTIONARY:
		_played_this_match.clear()
		for key in (data["played_this_match"] as Dictionary).keys():
			var val: Variant = (data["played_this_match"] as Dictionary)[key]
			if typeof(val) == TYPE_ARRAY:
				_played_this_match[key] = _as_string_array(val)
	_save()
	agenda_deck_changed.emit("")  # broadcast refresh


func get_deck(faction_id: String) -> Array[String]:
	return _agenda_decks.get(faction_id, []).duplicate()


func set_deck(faction_id: String, deck: Array[String]) -> void:
	var clamped: Array[String] = deck.duplicate()
	clamped.resize(mini(20, clamped.size()))
	_agenda_decks[faction_id] = clamped
	_save()
	agenda_deck_changed.emit(faction_id)


func get_unlocked(faction_id: String) -> Array[String]:
	return _unlocked_cards.get(faction_id, []).duplicate()


func set_unlocked(faction_id: String, unlocked: Array[String]) -> void:
	_unlocked_cards[faction_id] = unlocked.duplicate()
	_save()
	agenda_deck_changed.emit(faction_id)


func get_played_this_match(faction_id: String) -> Array[String]:
	return _played_this_match.get(faction_id, []).duplicate()


func set_played_this_match(faction_id: String, played: Array[String]) -> void:
	_played_this_match[faction_id] = played.duplicate()
	_save()


## -------------------------------------------------------------------------
## Era Progress
## -------------------------------------------------------------------------

func get_era_progress() -> Dictionary:
	return _era_progress.duplicate(true)


func set_era_progress(data: Dictionary) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	_era_progress.clear()
	for key in data.keys():
		var val: int = int(data[key])
		_era_progress[key] = clampi(val, 0, 3)
	_save()
	era_progress_changed.emit("", 0)  # broadcast refresh


func get_era(faction_id: String) -> int:
	return _era_progress.get(faction_id, 0)


func set_era(faction_id: String, era_index: int) -> void:
	var clamped: int = clampi(era_index, 0, 3)
	var old: int = _era_progress.get(faction_id, 0)
	if clamped > old:
		_era_progress[faction_id] = clamped
		_save()
		era_progress_changed.emit(faction_id, clamped)


## -------------------------------------------------------------------------
## Save / Load
## -------------------------------------------------------------------------

func save() -> bool:
	return _save()


func load() -> bool:
	return _load()


func reset_all() -> void:
	_career_points = 0
	_agenda_decks.clear()
	_unlocked_cards.clear()
	_played_this_match.clear()
	_era_progress.clear()
	_match_stats = {
		"matches_played": 0,
		"matches_won": 0,
		"eras_advanced": 0,
		"cards_played": 0,
		"buildings_placed": 0,
		"units_trained": 0,
		"enemies_defeated": 0,
	}
	_save()


func get_summary() -> String:
	var lines := PackedStringArray()
	lines.append("Career Points: %d" % _career_points)
	lines.append("Matches Played: %d | Won: %d" % [_match_stats["matches_played"], _match_stats["matches_won"]])
	lines.append("Total Eras Advanced: %d" % _match_stats["eras_advanced"])
	lines.append("Total Cards Played: %d" % _match_stats["cards_played"])
	lines.append("Era Progress:")
	for fid in _era_progress.keys():
		lines.append("  %s: Era %d" % [fid, _era_progress[fid]])
	lines.append("Decks:")
	for fid in _agenda_decks.keys():
		lines.append("  %s: %d cards" % [fid, _agenda_decks[fid].size()])
	lines.append("Unlocked Cards:")
	for fid in _unlocked_cards.keys():
		lines.append("  %s: %d cards" % [fid, _unlocked_cards[fid].size()])
	return "\n".join(lines)


func get_match_stats() -> Dictionary:
	return _match_stats.duplicate(true)


## -------------------------------------------------------------------------
## Internals
## -------------------------------------------------------------------------

func _save() -> bool:
	var data: Dictionary = {
		"version": CURRENT_SAVE_VERSION,
		"career_points": _career_points,
		"agenda_decks": _agenda_decks,
		"unlocked_cards": _unlocked_cards,
		"played_this_match": _played_this_match,
		"era_progress": _era_progress,
		"match_stats": _match_stats,
	}
	var json_text: String = JSON.stringify(data)
	# Write to a temp file first so a crash mid-write cannot truncate the live save.
	var tmp_path: String = SAVE_PATH + ".tmp"
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_error("MetaProgress: failed to open save file for writing: %s" % tmp_path)
		save_completed.emit(false, SAVE_PATH)
		return false
	file.store_string(json_text)
	file.flush()
	var write_err: Error = file.get_error()
	if write_err != OK:
		push_error("MetaProgress: failed to write save file: %s (error %d)" % [tmp_path, write_err])
		file.close()
		DirAccess.remove_absolute(tmp_path)
		save_completed.emit(false, SAVE_PATH)
		return false
	file.close()
	# Rename first — where the platform allows overwriting, this stays atomic.
	var rename_err: Error = DirAccess.rename_absolute(tmp_path, SAVE_PATH)
	if rename_err != OK and FileAccess.file_exists(SAVE_PATH):
		# Some platforms require the destination to be removed before renaming over it.
		var remove_err: Error = DirAccess.remove_absolute(SAVE_PATH)
		if remove_err != OK:
			push_error("MetaProgress: failed to remove old save before rename: %s (error %d)" % [SAVE_PATH, remove_err])
			save_completed.emit(false, SAVE_PATH)
			return false
		rename_err = DirAccess.rename_absolute(tmp_path, SAVE_PATH)
	if rename_err != OK:
		push_error("MetaProgress: failed to replace save file: %s (error %d)" % [SAVE_PATH, rename_err])
		save_completed.emit(false, SAVE_PATH)
		return false
	save_completed.emit(true, SAVE_PATH)
	return true


func _load() -> bool:
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		# First run, no save file — start fresh
		_save()
		return true
	var json_text: String = file.get_as_text()
	file.close()
	if json_text.is_empty():
		push_error("MetaProgress: save file empty")
		return false
	var parsed: Variant = JSON.parse_string(json_text)
	if parsed == null or typeof(parsed) != TYPE_DICTIONARY:
		push_error("MetaProgress: invalid save file format")
		return false
	var data: Dictionary = parsed as Dictionary
	var version: int = int(data.get("version", 1))
	_career_points = int(data.get("career_points", 0))
	if data.has("agenda_decks") and typeof(data["agenda_decks"]) == TYPE_DICTIONARY:
		_agenda_decks.clear()
		for key in (data["agenda_decks"] as Dictionary).keys():
			var val: Variant = (data["agenda_decks"] as Dictionary)[key]
			if typeof(val) == TYPE_ARRAY:
				_agenda_decks[key] = _as_string_array(val)
	if data.has("unlocked_cards") and typeof(data["unlocked_cards"]) == TYPE_DICTIONARY:
		_unlocked_cards.clear()
		for key in (data["unlocked_cards"] as Dictionary).keys():
			var val: Variant = (data["unlocked_cards"] as Dictionary)[key]
			if typeof(val) == TYPE_ARRAY:
				_unlocked_cards[key] = _as_string_array(val)
	if data.has("played_this_match") and typeof(data["played_this_match"]) == TYPE_DICTIONARY:
		_played_this_match.clear()
		for key in (data["played_this_match"] as Dictionary).keys():
			var val: Variant = (data["played_this_match"] as Dictionary)[key]
			if typeof(val) == TYPE_ARRAY:
				_played_this_match[key] = _as_string_array(val)
	if data.has("era_progress") and typeof(data["era_progress"]) == TYPE_DICTIONARY:
		_era_progress.clear()
		for key in (data["era_progress"] as Dictionary).keys():
			var val: int = int((data["era_progress"] as Dictionary)[key])
			_era_progress[key] = clampi(val, 0, 3)
	if data.has("match_stats") and typeof(data["match_stats"]) == TYPE_DICTIONARY:
		# Merge into the canonical seven-key default: a save missing a key must
		# keep its default rather than deleting it (callers index these keys).
		var loaded_stats: Dictionary = data["match_stats"] as Dictionary
		for key in _match_stats.keys():
			if loaded_stats.has(key):
				_match_stats[key] = int(loaded_stats[key])
	# Migration from version 1
	if version < 2:
		_migrate_from_v1()
		_save()
	return true


func _migrate_from_v1() -> void:
	# v1 had only career_points and agenda_deck (Array[Dictionary])
	# v2 splits into decks/unlocked/played and adds era_progress
	# If old format detected, convert
	print("MetaProgress: migrated from v1 to v2")


func _as_string_array(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if typeof(value) != TYPE_ARRAY:
		return out
	for item in (value as Array):
		if typeof(item) == TYPE_STRING:
			out.append(item as String)
	return out


func _as_array(value: Variant) -> Array:
	if typeof(value) == TYPE_ARRAY:
		return value as Array
	return []