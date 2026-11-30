extends MarginContainer
## Codex UI controller — Phase 1 data browser. No gameplay simulation.
## Builds entries from FactionDatabase, renders BBCode detail panes, filters
## on text search, and draws a weighted random event from the selected faction.

const CodexThemeScript = preload("res://theme/codex_theme.gd")

const LORE_LABELS := {
	"origin": "Origin",
	"deity_or_principle": "Deity / Guiding Principle",
	"military_doctrine": "Military Doctrine",
	"economy": "Economy",
	"relationship_to_time": "Relationship to Time",
	"signature_absurdity": "Signature Absurdity",
}

const STAT_LABELS = ["hp", "attack", "defense", "move", "upkeep", "headcount"]

## BBCode color tags mapped to theme tokens (no hardcoded hex).
var BBCODE_COLORS: Dictionary = {
	"heading": CodexThemeScript.get_token("stamp_red").to_html(false),      # #AE2E22
	"subheading": CodexThemeScript.get_token("border").to_html(false),      # #7A6852
	"muted": CodexThemeScript.get_token("ink_muted").to_html(false),        # #564E4A
	"ink": CodexThemeScript.get_token("ink").to_html(false),                # #262220
	"accent_gold": CodexThemeScript.get_token("aesthetic_gold").to_html(false), # #E8C43A
	"accent_teal": CodexThemeScript.get_token("synergy_teal").to_html(false),   # #3FC4B0
	"accent_ochre": CodexThemeScript.get_token("hegemony_ochre").to_html(false), # #C48A2C
}

@onready var _search: LineEdit = $HSplitContainer/Left/Search
@onready var _entries_list: ItemList = $HSplitContainer/Left/Entries
@onready var _detail: RichTextLabel = $HSplitContainer/Right/DetailBox/Detail
@onready var _random_button: Button = $HSplitContainer/Right/DetailBox/RandomEventButton
@onready var _event_output: Label = $HSplitContainer/Right/DetailBox/EventOutput

var _db: Node = null
var _entries: Array[Dictionary] = []
var _filtered: Array[Dictionary] = []
var _current_faction_id: String = ""


func _ready() -> void:
	randomize()
	_db = get_node_or_null("/root/FactionDatabase")
	CodexThemeScript.apply(self)

	# All signal wiring lives in code so the .tscn stays declarative.
	_search.text_changed.connect(_on_search_text_changed)
	_entries_list.item_selected.connect(_on_entry_selected)
	_random_button.pressed.connect(_on_random_event_pressed)

	_build_entries()
	_populate_list("")
	if _filtered.is_empty():
		_detail.text = "[b][color=#a5241c]No codex data found.[/color][/b]\n\n" + _missing_data_hint()
		_event_output.text = "Place faction JSON in <workspace>/data/factions/ and restart."
		return
	_entries_list.select(0)
	_render_detail(0)


func _missing_data_hint() -> String:
	if _db == null:
		return "FactionDatabase autoload is missing from project.godot."
	return str(_db.call("get_load_report"))


## -------------------------------------------------------------------------
## Entry list
## -------------------------------------------------------------------------

func _build_entries() -> void:
	_entries.clear()
	if _db == null:
		return

	for f in _db.call("get_all_factions"):
		if typeof(f) != TYPE_DICTIONARY:
			continue
		var faction: Dictionary = f
		var id: String = str(faction.get("id", ""))
		_entries.append({
			"key": id,
			"label": "%s — %s" % [str(faction.get("name", "?")), str(faction.get("epithet", ""))],
			"kind": "faction",
			"faction_id": id,
			"data": faction,
		})

	for r in _db.call("get_all_references"):
		if typeof(r) != TYPE_DICTIONARY:
			continue
		var reference: Dictionary = r
		var id: String = str(reference.get("id", ""))
		_entries.append({
			"key": id,
			"label": "[Reference] %s" % str(reference.get("name", id)),
			"kind": "reference",
			"faction_id": "",
			"data": reference,
		})

	_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("label", "")) < str(b.get("label", ""))
	)


func _populate_list(filter: String) -> void:
	_entries_list.clear()
	_filtered.clear()
	var needle: String = filter.strip_edges().to_lower()
	for entry in _entries:
		if needle.is_empty() or _matches(entry, needle):
			_filtered.append(entry)
			_entries_list.add_item(str(entry.get("label", "?")))


func _matches(entry: Dictionary, needle: String) -> bool:
	var haystack: String = "%s %s" % [
		str(entry.get("label", "")), JSON.stringify(entry.get("data", {})),
	]
	return haystack.to_lower().contains(needle)


func _on_search_text_changed(_new_text: String) -> void:
	# Remember the currently shown entry so filtering does not lose context.
	var previous_key: String = ""
	var selected: PackedInt32Array = _entries_list.get_selected_items()
	if not selected.is_empty() and selected[0] < _filtered.size():
		previous_key = str(_filtered[selected[0]].get("key", ""))

	_populate_list(_search.text)

	for i in _filtered.size():
		if str(_filtered[i].get("key", "")) == previous_key and not previous_key.is_empty():
			_entries_list.select(i)
			_render_detail(i)
			return
	if not _filtered.is_empty():
		_entries_list.select(0)
		_render_detail(0)
	else:
		_current_faction_id = ""
		_detail.text = "[i]No entries match the filter.[/i]"


func _on_entry_selected(index: int) -> void:
	_render_detail(index)
	_event_output.text = "Ready. Select a faction, then draw a random event."


## -------------------------------------------------------------------------
## Detail rendering
## -------------------------------------------------------------------------

func _render_detail(index: int) -> void:
	if index < 0 or index >= _filtered.size():
		return
	var entry: Dictionary = _filtered[index]
	var data: Dictionary = entry.get("data", {}) as Dictionary
	_current_faction_id = str(entry.get("faction_id", ""))
	if str(entry.get("kind", "")) == "reference":
		_detail.text = _render_reference(data)
	else:
		_detail.text = _render_faction(data)


func _render_faction(f: Dictionary) -> String:
	var out := PackedStringArray()

	out.append("[color=#a5241c][b]%s[/b][/color]" % _bb(str(f.get("name", "?"))))
	out.append("[i][color=#4a4034]%s[/color][/i]" % _bb(str(f.get("epithet", ""))))
	out.append("[color=#63523f]\"%s\"[/color]" % _bb(str(f.get("motto", ""))))
	out.append("")
	out.append("[b]Capital:[/b] %s" % _bb(str(f.get("capital", "?"))))
	out.append("[b]Signature mechanic:[/b] %s" % _bb(str(f.get("signature_mechanic", "?"))))
	out.append("[b]Sigils:[/b] %s    [b]Tone tags:[/b] %s" % [
		_bb(str(f.get("sigils", []))), _bb(str(f.get("tone_tags", []))),
	])

	# Lore ------------------------------------------------------------------
	out.append("")
	out.append("[color=#a5241c][b]=== LORE ===[/b][/color]")
	var lore: Dictionary = _as_dict(f.get("lore", {}))
	for key in LORE_LABELS.keys():
		var value: String = str(lore.get(key, "")).strip_edges()
		if not value.is_empty():
			out.append("[b]%s[/b]\n%s" % [LORE_LABELS[key], _bb(value)])
			out.append("")

	# Resources -------------------------------------------------------------
	out.append("[color=#a5241c][b]=== RESOURCES ===[/b][/color]")
	var resources: Dictionary = _as_dict(f.get("resources", {}))
	for key in resources.keys():
		out.append("- [b]%s[/b]: %s" % [_bb(str(key)), _bb(str(resources[key]))])

	# Traits ----------------------------------------------------------------
	out.append("")
	out.append("[color=#a5241c][b]=== TRAITS (%d) ===[/b][/color]" % _array_size(f.get("traits", [])))
	for item in _as_array(f.get("traits", [])):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var t: Dictionary = item
		out.append("[b]%s[/b] — %s" % [_bb(str(t.get("name", "?"))), _bb(str(t.get("effect", "")))])
		out.append("[i]%s[/i]" % _bb(str(t.get("lore", ""))))
		out.append("")

	# Buildings -------------------------------------------------------------
	out.append("[color=#a5241c][b]=== BUILDINGS (%d) ===[/b][/color]" % _array_size(f.get("buildings", [])))
	for item in _as_array(f.get("buildings", [])):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var b: Dictionary = item
		out.append("[b]%s[/b]  [color=#63523f](tier %s, footprint %s, %s)[/color]" % [
			_bb(str(b.get("name", "?"))), str(b.get("tier", "?")),
			str(b.get("hex_footprint", "?")), _bb(str(b.get("tone", ""))),
		])
		out.append("[b]Cost:[/b] %s    [b]Produces:[/b] %s" % [
			_res(_as_dict(b.get("cost", {}))), _res(_as_dict(b.get("produces", {}))),
		])
		var effects: Array = _as_array(b.get("effects", []))
		if not effects.is_empty():
			out.append("[b]Effects:[/b] %s" % _bb(str(effects)))
		if str(b.get("blueprint_hint", "")).strip_edges() != "":
			out.append("[b]Blueprint:[/b] %s" % _bb(str(b.get("blueprint_hint", ""))))
		out.append("[i]%s[/i]" % _bb(str(b.get("lore", ""))))
		out.append("")

	# Units -----------------------------------------------------------------
	out.append("[color=#a5241c][b]=== UNITS (%d) ===[/b][/color]" % _array_size(f.get("units", [])))
	for item in _as_array(f.get("units", [])):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var u: Dictionary = item
		out.append("[b]%s[/b]  [color=#63523f](%s, %s)[/color]" % [
			_bb(str(u.get("name", "?"))), _bb(str(u.get("role", "?"))), _bb(str(u.get("tone", ""))),
		])
		out.append("[b]Cost:[/b] %s    [b]Stats:[/b] %s" % [
			_res(_as_dict(u.get("cost", {}))), _stats(_as_dict(u.get("stats", {}))),
		])
		var ability: Dictionary = _as_dict(u.get("ability", {}))
		out.append("[b]Ability — %s:[/b] %s" % [
			_bb(str(ability.get("name", "?"))), _bb(str(ability.get("description", ""))),
		])
		out.append("[b]Counters:[/b] %s    [b]Countered by:[/b] %s" % [
			_bb(str(u.get("counters", []))), _bb(str(u.get("countered_by", []))),
		])
		out.append("[i]%s[/i]" % _bb(str(u.get("lore", ""))))
		out.append("")

	# Heroes ----------------------------------------------------------------
	out.append("[color=#a5241c][b]=== HEROES (%d) ===[/b][/color]" % _array_size(f.get("heroes", [])))
	for item in _as_array(f.get("heroes", [])):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var h: Dictionary = item
		out.append("[b]%s[/b] — [i]%s[/i]" % [
			_bb(str(h.get("name", "?"))), _bb(str(h.get("title", ""))),
		])
		for branch_item in _as_array(h.get("branches", [])):
			if typeof(branch_item) != TYPE_DICTIONARY:
				continue
			var branch: Dictionary = branch_item
			out.append("  [b]%s[/b]" % _bb(str(branch.get("name", "?"))))
			for ability_item in _as_array(branch.get("abilities", [])):
				if typeof(ability_item) != TYPE_DICTIONARY:
					continue
				var ability: Dictionary = ability_item
				out.append("    - %s: %s" % [
					_bb(str(ability.get("name", "?"))), _bb(str(ability.get("description", ""))),
				])
		for item_entry in _as_array(h.get("items", [])):
			if typeof(item_entry) != TYPE_DICTIONARY:
				continue
			var item_dict: Dictionary = item_entry
			out.append("  [b]Item — %s:[/b] %s" % [
				_bb(str(item_dict.get("name", "?"))), _bb(str(item_dict.get("description", ""))),
			])
		if str(h.get("death_flavor", "")).strip_edges() != "":
			out.append("[b]On reassignment:[/b] %s" % _bb(str(h.get("death_flavor", ""))))
		out.append("[i]%s[/i]" % _bb(str(h.get("lore", ""))))
		out.append("")

	# Agenda cards ----------------------------------------------------------
	out.append("[color=#a5241c][b]=== AGENDA CARDS (%d) ===[/b][/color]" % _array_size(f.get("agenda_cards", [])))
	for item in _as_array(f.get("agenda_cards", [])):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var c: Dictionary = item
		out.append("[b]%s[/b]  [color=#63523f](tier %s, shipment %ss, %s)[/color]" % [
			_bb(str(c.get("name", "?"))), str(c.get("tier", "?")),
			str(c.get("shipment_delay_seconds", "?")), _bb(str(c.get("tone", ""))),
		])
		out.append(_bb(str(c.get("effect", ""))))
		out.append("[i]%s[/i]" % _bb(str(c.get("lore", ""))))
		out.append("")

	# Events ----------------------------------------------------------------
	out.append("[color=#a5241c][b]=== EVENTS (%d) ===[/b][/color]" % _array_size(f.get("events", [])))
	for item in _as_array(f.get("events", [])):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = item
		out.append("[b]%s[/b]  [color=#63523f](%s, weight %s, %s)[/color]" % [
			_bb(str(e.get("title", "?"))), _bb(str(e.get("trigger", "?"))),
			str(e.get("weight", 1)), _bb(str(e.get("tone", ""))),
		])
		out.append(_bb(str(e.get("description", ""))))
		var choices: Array = _as_array(e.get("choices", []))
		for i in choices.size():
			if typeof(choices[i]) != TYPE_DICTIONARY:
				continue
			var choice: Dictionary = choices[i]
			out.append("  %d. [b]%s[/b] -> %s  [color=#63523f]%s[/color]" % [
				i + 1, _bb(str(choice.get("text", "?"))),
				_bb(str(choice.get("outcome", ""))), _res(_as_dict(choice.get("effects", {}))),
			])
		out.append("")

	return "\n".join(out)


func _render_reference(r: Dictionary) -> String:
	var out := PackedStringArray()
	out.append("[color=#a5241c][b]REFERENCE SET: %s[/b][/color]" % _bb(str(r.get("name", "?"))))
	out.append("[color=#63523f]id: %s[/color]" % _bb(str(r.get("id", "?"))))
	out.append("")
	var entries: Array = _as_array(r.get("entries", []))
	for i in entries.size():
		if typeof(entries[i]) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = entries[i]
		out.append("[b]%d. %s[/b]" % [
			i + 1, _bb(str(e.get("name", e.get("title", "Entry %d" % (i + 1))))),
		])
		for key in e.keys():
			out.append("  [b]%s[/b]: %s" % [_bb(str(key)), _bb(str(e[key]))])
		out.append("")
	return "\n".join(out)


## -------------------------------------------------------------------------
## Weighted random event
## -------------------------------------------------------------------------

func _on_random_event_pressed() -> void:
	if _db == null:
		_event_output.text = "No content database is loaded."
		return

	# Escalation-grade incidents from the Absurdity Annex are always in the
	# draw pool, on top of the active faction's own events, so the turned-up
	# content is reachable in-game instead of merely browseable.
	var events: Array = []
	var source_label: String = "the content pool"
	if not _current_faction_id.is_empty() and bool(_db.call("has_faction", _current_faction_id)):
		var faction: Dictionary = _db.call("get_faction", _current_faction_id) as Dictionary
		for item in _as_array(faction.get("events", [])):
			events.append(item)
		source_label = _current_faction_id
	var annex: Dictionary = _db.call("get_reference", "absurdity_annex") as Dictionary
	if not annex.is_empty():
		for item in _as_array(annex.get("entries", [])):
			events.append(item)
		source_label += " + Absurdity Annex"
	if events.is_empty():
		_event_output.text = "This faction has no events to draw."
		return

	var event: Dictionary = _draw_weighted(events)
	var lines := PackedStringArray()
	lines.append("=== RANDOM EVENT ===")
	lines.append("Title: %s" % str(event.get("title", "?")))
	lines.append("Trigger: %s | Tone: %s | Weight: %s" % [
		str(event.get("trigger", "?")), str(event.get("tone", "")), str(event.get("weight", 1)),
	])
	lines.append("")
	lines.append(str(event.get("description", "")))
	lines.append("")
	var choices: Array = _as_array(event.get("choices", []))
	for i in choices.size():
		if typeof(choices[i]) != TYPE_DICTIONARY:
			continue
		var choice: Dictionary = choices[i]
		lines.append("%d) %s" % [i + 1, str(choice.get("text", "?"))])
		lines.append("   Effects: %s" % _res(_as_dict(choice.get("effects", {}))))
		lines.append("   Outcome: %s" % str(choice.get("outcome", "")))
	_event_output.text = "\n".join(lines)
	print("[Codex] Drew event '%s' from '%s'" % [str(event.get("title", "?")), source_label])


func _draw_weighted(events: Array) -> Dictionary:
	var total := 0.0
	for entry in events:
		if typeof(entry) == TYPE_DICTIONARY:
			total += maxf(0.0, float((entry as Dictionary).get("weight", 1)))
	var candidates: Array = []
	for entry in events:
		if typeof(entry) == TYPE_DICTIONARY:
			candidates.append(entry)
	if candidates.is_empty():
		return {}
	if total <= 0.0:
		var fallback: Dictionary = candidates[randi() % candidates.size()]
		return fallback

	var roll: float = randf() * total
	var last: Dictionary = {}
	for entry in candidates:
		var weight: float = maxf(0.0, float((entry as Dictionary).get("weight", 1)))
		roll -= weight
		if roll <= 0.0:
			return entry as Dictionary
		last = entry as Dictionary
	return last


## -------------------------------------------------------------------------
## Small formatting helpers
## -------------------------------------------------------------------------

func _bb(text: String) -> String:
	# Godot 4 BBCode escapes a literal '[' with the [lb] tag; a backslash is
	# not an escape in RichTextLabel and would be displayed to the user.
	return text.replace("[", "[lb]")


func _as_array(value: Variant) -> Array:
	if typeof(value) == TYPE_ARRAY:
		return value as Array
	return []


func _array_size(value: Variant) -> int:
	return _as_array(value).size()


func _as_dict(value: Variant) -> Dictionary:
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}


func _res(map: Dictionary) -> String:
	if map.is_empty():
		return "—"
	var parts := PackedStringArray()
	for key in map.keys():
		parts.append("%s: %s" % [_bb(str(key)), str(map[key])])
	return ", ".join(parts)


func _stats(stats: Dictionary) -> String:
	var parts := PackedStringArray()
	for key in STAT_LABELS:
		if stats.has(key):
			parts.append("%s %s" % [key, str(stats[key])])
	return ", ".join(parts)
