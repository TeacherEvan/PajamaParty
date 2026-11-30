extends Node
## FactionDatabase — Phase 1 autoload.
##
## CONTENT PATHS (important)
## -------------------------
## Authored JSON lives OUTSIDE the Godot project, at <workspace>/data/. At
## runtime `res://` points at <workspace>/godot/, so a plain "res://data/..."
## path cannot reach the content. _content_path() globalizes "res://", walks
## up exactly one directory, and path_joins the requested relative path.
## Godot 4's FileAccess.open() / DirAccess.open() accept absolute filesystem
## paths, so the resulting string works directly in the editor.
##
## EXPORT NOTE: a packaged build has no sibling data/ directory. The project
## carries a bundled copy at res://data/ (rebuilt by godot/tools/sync_bundle.sh
## and included by export_presets.cfg). _content_path() prefers the live
## workspace copy so edits are picked up in the editor, then falls back to the
## bundled copy in an exported build. Keep both copies in sync.
##
## Comments about schema come from data/SCHEMA.md (content contract v2).

signal load_finished(faction_count: int, reference_count: int)

const SCHEMA_VERSION: int = 2

const FACTION_DIR_REL: String = "data/factions"
const REFERENCE_DIR_REL: String = "data/reference"

const EXPECTED_COUNTS := {
	"traits": 5,
	"buildings": 10,
	"units": 10,
	"heroes": 2,
	"agenda_cards": 10,
	"events": 20,
}

const REQUIRED_FACTION_KEYS = [
	"schema_version", "id", "name", "epithet", "motto", "capital",
	"signature_mechanic", "sigils", "tone_tags", "lore", "resources",
	"traits", "buildings", "units", "heroes", "agenda_cards", "events",
]

const REQUIRED_LORE_KEYS = [
	"origin", "deity_or_principle", "military_doctrine", "economy",
	"relationship_to_time", "signature_absurdity",
]

const EVENT_CHOICE_COUNT: int = 3

const VALID_RESOURCE_KEYS = [
	"paperwork", "stamps", "approvals", "patience", "xp",
	"career_points", "reality_integrity",
]

const VALID_TONES = ["deadpan", "slapstick", "surreal"]

var _factions: Dictionary = {}
var _references: Dictionary = {}
var _reference_aliases: Dictionary = {}
var _faction_order: PackedStringArray = PackedStringArray()
var _reference_order: PackedStringArray = PackedStringArray()
var _issues: PackedStringArray = PackedStringArray()


func _ready() -> void:
	load_all()


## Path to an authored content file. Dev runs use the live workspace copy;
## exported builds fall back to the bundled res://data/ copy. Both work with
## FileAccess.open(), which accepts absolute and res:// paths alike.
func _content_path(relative: String) -> String:
	# Mirror glb_assets.gd::kit_root(): in the editor the live authored workspace
	# copy wins so a stale bundled copy cannot shadow fresh edits. Exported
	# builds skip this branch and use bundled res://data/... as before.
	var project_root: String = ProjectSettings.globalize_path("res://").rstrip("/\\")
	var workspace_root: String = project_root.get_base_dir()
	var authored: String = workspace_root.path_join(relative)
	if OS.has_feature("editor") and DirAccess.dir_exists_absolute(authored):
		return authored
	var bundled: String = "res://" + relative
	if DirAccess.open(bundled) != null:
		return bundled
	return authored


func load_all() -> void:
	_factions.clear()
	_references.clear()
	_reference_aliases.clear()
	_faction_order = PackedStringArray()
	_reference_order = PackedStringArray()
	_issues = PackedStringArray()

	_load_directory(FACTION_DIR_REL, true)
	_load_directory(REFERENCE_DIR_REL, false)

	_faction_order.sort()
	_reference_order.sort()
	_print_load_report()
	load_finished.emit(_factions.size(), _references.size())


func _load_directory(relative_dir: String, is_faction: bool) -> void:
	var absolute_dir: String = _content_path(relative_dir)
	var dir: DirAccess = DirAccess.open(absolute_dir)
	if dir == null:
		_issue("Directory not found: %s (open error %d)" % [absolute_dir, DirAccess.get_open_error()])
		return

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
		var parsed: Variant = _read_json(absolute_dir.path_join(json_file))
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		var object: Dictionary = parsed
		if is_faction:
			_register_faction(object, json_file)
		else:
			_register_reference(object, json_file)


func _read_json(path: String) -> Variant:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		_issue("Cannot open %s (open error %d)" % [path, FileAccess.get_open_error()])
		return null
	var text: String = file.get_as_text()
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null:
		_issue("Invalid or empty JSON: %s" % path)
		return null
	return parsed


func _register_faction(object: Dictionary, file_name: String) -> void:
	_validate_faction(object, file_name)
	var id: String = str(object.get("id", "")).strip_edges()
	if id.is_empty():
		id = file_name.trim_suffix(".json")
		object["id"] = id
	if _factions.has(id):
		_issue("Duplicate faction id '%s' in %s" % [id, file_name])
		return
	_factions[id] = object
	_faction_order.append(id)


func _register_reference(object: Dictionary, file_name: String) -> void:
	_validate_reference(object, file_name)
	var id: String = str(object.get("id", "")).strip_edges()
	if id.is_empty():
		id = file_name.trim_suffix(".json")
		object["id"] = id
	if _references.has(id):
		_issue("Duplicate reference id '%s' in %s" % [id, file_name])
		return
	_references[id] = object
	_reference_order.append(id)
	var reference_name: String = str(object.get("name", "")).strip_edges().to_lower()
	if not reference_name.is_empty():
		_reference_aliases[reference_name] = id


func _validate_faction(f: Dictionary, source: String) -> void:
	for key in REQUIRED_FACTION_KEYS:
		if not f.has(key):
			_issue("[%s] missing required key '%s'" % [source, key])

	if int(f.get("schema_version", -1)) != SCHEMA_VERSION:
		_issue("[%s] schema_version should be %d, got %s" % [
			source, SCHEMA_VERSION, str(f.get("schema_version", "missing")),
		])

	var lore: Variant = f.get("lore", null)
	if typeof(lore) != TYPE_DICTIONARY:
		_issue("[%s] 'lore' must be an object" % source)
	else:
		for key in REQUIRED_LORE_KEYS:
			if str((lore as Dictionary).get(key, "")).strip_edges().is_empty():
				_issue("[%s] lore.%s is empty" % [source, key])

	for key in EXPECTED_COUNTS.keys():
		var expected: int = EXPECTED_COUNTS[key]
		var raw: Variant = f.get(key, null)
		if typeof(raw) != TYPE_ARRAY:
			_issue("[%s] '%s' must be an array" % [source, key])
			continue
		var entries: Array = raw
		if entries.size() != expected:
			_issue("[%s] '%s' has %d entries; expected %d" % [source, key, entries.size(), expected])

	for key in ["traits", "buildings", "units", "heroes", "agenda_cards", "events"]:
		_validate_entries(f, key, source)

	# Tone must be a mix across the faction, not a single value everywhere.
	var tones: Dictionary = {}
	for key in ["traits", "buildings", "units", "heroes", "agenda_cards", "events"]:
		for entry in _as_array(f.get(key, [])):
			if typeof(entry) == TYPE_DICTIONARY:
				var tone: String = str((entry as Dictionary).get("tone", "")).strip_edges()
				if not tone.is_empty():
					tones[tone] = true
	if tones.size() < 2:
		_issue("[%s] tone must be a mix; found %s" % [source, str(tones.keys())])


func _validate_entries(f: Dictionary, key: String, source: String) -> void:
	var entries: Array = _as_array(f.get(key, []))
	var seen: Dictionary = {}
	for i in entries.size():
		var entry: Variant = entries[i]
		if typeof(entry) != TYPE_DICTIONARY:
			_issue("[%s] %s[%d] is not an object" % [source, key, i])
			continue
		var e: Dictionary = entry
		var id: String = str(e.get("id", "")).strip_edges()
		if id.is_empty():
			_issue("[%s] %s[%d] has an empty id" % [source, key, i])
		elif seen.has(id):
			_issue("[%s] %s[%d] duplicates id '%s'" % [source, key, i, id])
		else:
			seen[id] = true

		if str(e.get("lore", "")).strip_edges().is_empty():
			_issue("[%s] %s[%d] ('%s') has empty lore" % [source, key, i, id])

		var tone: String = str(e.get("tone", "")).strip_edges()
		if not tone.is_empty() and not VALID_TONES.has(tone):
			_issue("[%s] %s[%d] has unknown tone '%s'" % [source, key, i, tone])

		_validate_resource_map(e.get("cost", null), "%s/%s[%d].cost" % [source, key, i])
		_validate_resource_map(e.get("produces", null), "%s/%s[%d].produces" % [source, key, i])
		_validate_effects(e.get("effects", null), "%s/%s[%d].effects" % [source, key, i])

		if key == "events":
			_validate_event(e, "%s/%s[%d]" % [source, key, i])


func _validate_resource_map(value: Variant, where: String) -> void:
	if value == null:
		return
	if typeof(value) != TYPE_DICTIONARY:
		_issue("%s must be an object" % where)
		return
	for key in (value as Dictionary).keys():
		if not VALID_RESOURCE_KEYS.has(str(key)):
			_issue("%s has unknown resource key '%s'" % [where, str(key)])


## SCHEMA.md defines building "effects" as an array of prose strings, while
## event-choice "effects" are a resource map. Accept both shapes; rejecting the
## array shape produced 50 false validation warnings on the shipped content.
func _validate_effects(value: Variant, where: String) -> void:
	if value == null:
		return
	if typeof(value) == TYPE_DICTIONARY:
		_validate_resource_map(value, where)
		return
	if typeof(value) == TYPE_ARRAY:
		var entries: Array = value
		for i in entries.size():
			if str(entries[i]).strip_edges().is_empty():
				_issue("%s[%d] is an empty effect string" % [where, i])
		return
	_issue("%s must be an object or an array of strings" % where)


func _validate_event(e: Dictionary, where: String) -> void:
	var choices: Variant = e.get("choices", null)
	if typeof(choices) != TYPE_ARRAY:
		_issue("%s.choices must be an array" % where)
		return
	var arr: Array = choices
	if arr.size() != EVENT_CHOICE_COUNT:
		_issue("%s.choices has %d entries; expected %d" % [where, arr.size(), EVENT_CHOICE_COUNT])
	for i in arr.size():
		if typeof(arr[i]) != TYPE_DICTIONARY:
			_issue("%s.choices[%d] is not an object" % [where, i])
			continue
		_validate_resource_map((arr[i] as Dictionary).get("effects", null), "%s.choices[%d].effects" % [where, i])


func _validate_reference(object: Dictionary, source: String) -> void:
	if str(object.get("id", "")).strip_edges().is_empty():
		_issue("[%s] reference has no id" % source)
	if str(object.get("name", "")).strip_edges().is_empty():
		_issue("[%s] reference has no name" % source)
	if typeof(object.get("entries", null)) != TYPE_ARRAY:
		_issue("[%s] reference has no entries array" % source)


func _as_array(value: Variant) -> Array:
	if typeof(value) == TYPE_ARRAY:
		return value as Array
	return []


func _array_size(value: Variant) -> int:
	return _as_array(value).size()


func _issue(message: String) -> void:
	_issues.append(message)


func _print_load_report() -> void:
	print("[FactionDatabase] === Phase 1 load report ===")
	print("[FactionDatabase] Content root: %s" % _content_path("data"))
	print("[FactionDatabase] Factions: %d | Reference sets: %d" % [_factions.size(), _references.size()])
	for id in _faction_order:
		var f: Dictionary = _factions[id]
		print("[FactionDatabase]   - %s (%s): %d traits, %d buildings, %d units, %d heroes, %d cards, %d events" % [
			id, str(f.get("name", "?")),
			_array_size(f.get("traits", [])), _array_size(f.get("buildings", [])),
			_array_size(f.get("units", [])), _array_size(f.get("heroes", [])),
			_array_size(f.get("agenda_cards", [])), _array_size(f.get("events", [])),
		])
	for id in _reference_order:
		var r: Dictionary = _references[id]
		print("[FactionDatabase]   - ref %s (%s): %d entries" % [
			id, str(r.get("name", "?")), _array_size(r.get("entries", [])),
		])
	if _issues.is_empty():
		print("[FactionDatabase] Validation: OK (0 issues)")
	else:
		print("[FactionDatabase] Validation: %d issue(s)" % _issues.size())
		for issue in _issues:
			push_warning("[FactionDatabase] " + issue)
	print("[FactionDatabase] === end report ===")


## -------------------------------------------------------------------------
## Public API
## -------------------------------------------------------------------------

func get_faction(id: String) -> Dictionary:
	return _factions.get(id, {}) as Dictionary


func get_all_factions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in _faction_order:
		out.append(_factions[id])
	return out


func get_reference(name_or_id: String) -> Dictionary:
	var key: String = name_or_id.strip_edges().to_lower()
	if _reference_aliases.has(key):
		key = str(_reference_aliases[key])
	return _references.get(key, {}) as Dictionary


func get_all_references() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in _reference_order:
		out.append(_references[id])
	return out


func get_faction_ids() -> PackedStringArray:
	return _faction_order.duplicate()


func get_reference_ids() -> PackedStringArray:
	return _reference_order.duplicate()


func has_faction(id: String) -> bool:
	return _factions.has(id)


func get_summary(id: String) -> String:
	var f: Dictionary = get_faction(id)
	if f.is_empty():
		return "Unknown faction: %s" % id
	return "%s — %s\n\"%s\"\nCapital: %s\nSignature mechanic: %s\n%d buildings | %d units | %d heroes | %d cards | %d events" % [
		str(f.get("name", "?")), str(f.get("epithet", "")), str(f.get("motto", "")),
		str(f.get("capital", "?")), str(f.get("signature_mechanic", "?")),
		_array_size(f.get("buildings", [])), _array_size(f.get("units", [])),
		_array_size(f.get("heroes", [])), _array_size(f.get("agenda_cards", [])),
		_array_size(f.get("events", [])),
	]


func get_issues() -> PackedStringArray:
	return _issues.duplicate()


func get_load_report() -> String:
	var lines := PackedStringArray()
	lines.append("Factions: %d | Reference sets: %d" % [_factions.size(), _references.size()])
	lines.append("Validation issues: %d" % _issues.size())
	for issue in _issues:
		lines.append("  ! " + issue)
	return "\n".join(lines)
