## effect_schema.gd — the ONLY place authored "effects" prose is interpreted.
##
## The content contract (data/SCHEMA.md v2) stores building effects as prose
## strings, while event-choice effects are typed resource maps. Both shapes,
## plus already-normalised schema dictionaries, are accepted here. No other
## simulation file should keyword-match or regex authored text.
##
## Usage:
##   const EffectSchema = preload("res://sim/effect_schema.gd")
##   var delta: Dictionary = EffectSchema.parse(entry.get("effects", []))
##
## Returned shape (always all keys present):
##   {
##     "resources":       {resource_key: float},   # friendly, per-tick deltas
##     "enemy_resources": {resource_key: float},   # costs charged to opponents
##     "flags":           Array[String],           # "hostile", "aura", "unparsed", ...
##     "aura":            Dictionary or null,      # {"text", "chance", ...}
##     "area":            int,                     # radius from "within N hexes"
##     "period":          String,                  # "tick" | "second" | "minute" | ""
##     "decay":           Dictionary,              # {resource: {"rate", "period"}} from "% of stored ..."
##     "conversion":      Dictionary,              # {"role", "chance"} from "N% chance/tick to become ..."
##     "mimicry":         Dictionary,              # {"fidelity_multiplier", "area", "text"} from
##                                                # "Increases mimicry fidelity of nearby units"
##     "blank_ruling":    Dictionary,              # {"chance", "text"} from
##                                                # "Can produce a blank ruling of great authority"
##     "duration_seconds": float,                  # "for 6 seconds" / "for two eras"
##     "enemy_debuffs":   Dictionary,              # {token: magnitude} (movement_paused, ...)
##     "unit_buffs":      Dictionary,              # {stat: signed amount} (+2 attack, +10 hp, ...)
##     "enemy_drain":     Dictionary,              # {resource: fraction} ("loses 15% of stored stamps")
##     "win_condition":   Dictionary,              # {"text","seconds","pending_review","accepted"}
##     "ability":         Dictionary,              # contract v3 typed ability: kind/name/description/params
##     "upgrade":         Dictionary,              # contract v3 authored upgrade identity, survives round trips
##   }
##
## Contract v3: a building upgrade is a dictionary carrying a typed `ability`
## object plus prose `effects`. parse() normalises the ability verbatim (no
## keyword matching) and routes the prose through this same interpreter, so a
## parsed upgrade survives another parse() unchanged.
##
## The Cargo Cult additions are deliberately structured here rather than matched
## in economy/mimicry/combat: this file remains the only prose interpreter.

extends RefCounted

const RESOURCE_KEYS := [
	"paperwork", "stamps", "approvals", "patience", "xp",
	"career_points", "reality_integrity",
]

## Authored Cargo Cult prose carries no numeric radius or fidelity percentage
## ("Increases mimicry fidelity of nearby units"), so the defaults live here
## next to the parser. "Moderate" surreal pressure: a 2-hex aura, +15% fidelity,
## and a 15% chance that a Fax Oracle ruling is blank.
const NEARBY_AREA_RADIUS: int = 2
const MIMICRY_FIDELITY_MULTIPLIER: float = 1.15
const BLANK_RULING_CHANCE: float = 0.15

## Agenda-card hooks. All of these are normalised here — AgendaSystem consumes
## the structured result and never keyword-matches authored prose itself.
const DEFAULT_AGENDA_DURATION_SECONDS: float = 10.0
const SECONDS_PER_TURN: float = 10.0
const SECONDS_PER_ERA: float = 30.0
const WORD_NUMBERS := {
	"one": 1, "two": 2, "three": 3, "four": 4, "five": 5,
	"six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
}
## [needle, normalised token, default magnitude]. A zero magnitude is filled
## from a nearby authored number where one exists (e.g. "+1 paperwork cost").
const DEBUFF_PATTERNS: Array = [
	["hexes pauses", "movement_paused", 0.0],
	["movement pauses", "movement_paused", 0.0],
	["pauses movement", "movement_paused", 0.0],
	["movement is paused", "movement_paused", 0.0],
	["slowing enemy advances", "movement_slowed", 0.0],
	["slows enemy advances", "movement_slowed", 0.0],
	["cost +1 paperwork", "extra_cost", 0.0],
	["pending review", "pending_review", 0.0],
	["documents become invalid", "documents_invalid", 0.0],
	["become inadmissible", "documents_invalid", 0.0],
	["lose visibility", "visibility_lost", 0.0],
	["loses visibility", "visibility_lost", 0.0],
	["healing and ability cooldowns are suspended", "healing_suspended", 0.0],
	["cooldowns are suspended", "cooldowns_suspended", 0.0],
	["ability cooldowns", "cooldowns_suspended", 0.0],
	["camouflage fails", "camouflage_fails", 0.0],
	["timed abilities delay", "timed_abilities_delayed", 0.0],
	["invalidate any era_advance", "era_advance_invalidated", 0.0],
	["decay pauses", "decay_paused", 0.0],
	["no further upgrades", "upgrades_locked", 0.0],
	["no further amendments", "upgrades_locked", 0.0],
	["hold a meeting before moving", "meeting_required", 0.0],
	["becomes a manager", "manager_promotion", 0.0],
]
const WIN_MARKERS: Array[String] = ["win condition", "match ends with victory"]

## Words that mark a nearby amount as a cost to an opponent, not a player gain.
const HOSTILE_CONTEXT_WORDS := [
	"enemy", "enemies", "opponent", "rival", "incoming",
	"attacker", "hostile", "cost", "costs", "charged",
]

## Verbs that make a nearby number an outflow for the friendly faction.
## "consumes 1 approvals" must become -1, not +1.
const NEGATIVE_VERBS := [
	"consumes", "consume", "requires", "drains", "pays", "spends", "loses", "lose",
]

## Keyword -> classification flag. Detection is intentionally coarse: flags are
## advisory to consumers, while numeric deltas come only from the regex table.
const KEYWORD_FLAGS := {
	"enemy": "hostile",
	"enemies": "hostile",
	"opponent": "hostile",
	"rival": "hostile",
	"incoming": "hostile",
	"attacker": "hostile",
	"hostile": "hostile",
	"cost": "cost",
	"costs": "cost",
	"aura": "aura",
	"chance": "chance",
	"within": "area",
	"hex": "area",
	"patience": "morale",
	"reality_integrity": "surreal",
	"saturation": "saturation",
	"meeting": "meeting",
	"audit": "audit",
	"stamp": "stamp",
	"pending": "pending",
	"mimicry": "mimicry",
	"blank ruling": "blank_ruling",
	"outdated": "decay",
	"expire": "decay",
	"tick": "per_tick",
	"minute": "per_minute",
	"second": "per_second",
}

static var _resource_re: RegEx = null
static var _chance_re: RegEx = null
static var _area_re: RegEx = null
static var _decay_re: RegEx = null
static var _conversion_re: RegEx = null
static var _duration_re: RegEx = null
static var _buff_re: RegEx = null
static var _drain_re: RegEx = null


## Public entry point. Accepts prose strings, arrays of prose, typed resource
## maps, or already-normalised schema dictionaries. Never throws on bad data.
static func parse(raw: Variant) -> Dictionary:
	var result: Dictionary = _blank()
	if raw == null:
		return result

	var kind: int = typeof(raw)
	if kind == TYPE_DICTIONARY:
		_parse_dictionary(raw as Dictionary, result)
	elif kind == TYPE_ARRAY:
		for item in (raw as Array):
			_merge(result, parse(item))
	elif kind == TYPE_STRING:
		_parse_string(raw as String, result)
	else:
		_flag(result, "unparsed")
	return result


## -------------------------------------------------------------------------
## Shape helpers
## -------------------------------------------------------------------------

static func _blank() -> Dictionary:
	var flags: Array[String] = []
	return {
		"resources": {},
		"enemy_resources": {},
		"flags": flags,
		"aura": null,
		"area": 0,
		"period": "",
		"periods": {}, ## per-resource cadence; "" means one-off
		"decay": {},
		"conversion": {},
		"mimicry": {},
		"blank_ruling": {},
		"duration_seconds": 0.0,
		"enemy_debuffs": {},
		"unit_buffs": {},
		"enemy_drain": {},
		"win_condition": {},
		"ability": {},
		"upgrade": {},
	}


static func _flag(result: Dictionary, flag: String) -> void:
	var flags: Array[String] = result["flags"]
	if not flags.has(flag):
		flags.append(flag)


static func _aura_dict(result: Dictionary) -> Dictionary:
	if typeof(result["aura"]) == TYPE_DICTIONARY:
		return result["aura"] as Dictionary
	var created: Dictionary = {}
	result["aura"] = created
	return created


static func _decay_dict(result: Dictionary) -> Dictionary:
	if typeof(result["decay"]) == TYPE_DICTIONARY:
		return result["decay"] as Dictionary
	var created: Dictionary = {}
	result["decay"] = created
	return created


static func _periods_dict(result: Dictionary) -> Dictionary:
	if typeof(result.get("periods", null)) == TYPE_DICTIONARY:
		return result["periods"] as Dictionary
	var created: Dictionary = {}
	result["periods"] = created
	return created


static func _conversion_dict(result: Dictionary) -> Dictionary:
	if typeof(result["conversion"]) == TYPE_DICTIONARY:
		return result["conversion"] as Dictionary
	var created: Dictionary = {}
	result["conversion"] = created
	return created


static func _mimicry_dict(result: Dictionary) -> Dictionary:
	if typeof(result["mimicry"]) == TYPE_DICTIONARY:
		return result["mimicry"] as Dictionary
	var created: Dictionary = {}
	result["mimicry"] = created
	return created


static func _blank_ruling_dict(result: Dictionary) -> Dictionary:
	if typeof(result["blank_ruling"]) == TYPE_DICTIONARY:
		return result["blank_ruling"] as Dictionary
	var created: Dictionary = {}
	result["blank_ruling"] = created
	return created


static func _debuff_dict(result: Dictionary) -> Dictionary:
	if typeof(result["enemy_debuffs"]) == TYPE_DICTIONARY:
		return result["enemy_debuffs"] as Dictionary
	var created: Dictionary = {}
	result["enemy_debuffs"] = created
	return created


static func _buff_dict(result: Dictionary) -> Dictionary:
	if typeof(result["unit_buffs"]) == TYPE_DICTIONARY:
		return result["unit_buffs"] as Dictionary
	var created: Dictionary = {}
	result["unit_buffs"] = created
	return created


static func _drain_dict(result: Dictionary) -> Dictionary:
	if typeof(result["enemy_drain"]) == TYPE_DICTIONARY:
		return result["enemy_drain"] as Dictionary
	var created: Dictionary = {}
	result["enemy_drain"] = created
	return created


static func _win_dict(result: Dictionary) -> Dictionary:
	if typeof(result["win_condition"]) == TYPE_DICTIONARY:
		return result["win_condition"] as Dictionary
	var created: Dictionary = {}
	result["win_condition"] = created
	return created


static func _merge(target: Dictionary, part: Dictionary) -> void:
	var dst: Dictionary = target["resources"]
	var src: Dictionary = part.get("resources", {})
	for key in src.keys():
		dst[key] = float(dst.get(key, 0.0)) + float(src[key])

	var enemy_dst: Dictionary = target["enemy_resources"]
	var enemy_src: Dictionary = part.get("enemy_resources", {})
	for key in enemy_src.keys():
		enemy_dst[key] = float(enemy_dst.get(key, 0.0)) + float(enemy_src[key])

	# Per-resource cadence survives merging: the first authored period wins.
	var periods_dst: Dictionary = _periods_dict(target)
	var periods_src: Variant = part.get("periods", {})
	if typeof(periods_src) == TYPE_DICTIONARY:
		for key in (periods_src as Dictionary).keys():
			var name: String = str(key)
			if str(periods_dst.get(name, "")).is_empty():
				periods_dst[name] = str((periods_src as Dictionary)[key]).to_lower()

	for flag in part.get("flags", []):
		_flag(target, str(flag))

	if target["aura"] == null and part.get("aura") != null:
		target["aura"] = part["aura"]

	# Gap 4: decay rates for the same resource stack; the first non-empty
	# period wins so a building cannot silently change its cadence.
	var decay_src: Variant = part.get("decay", {})
	if typeof(decay_src) == TYPE_DICTIONARY:
		var decay_dst: Dictionary = _decay_dict(target)
		for key in (decay_src as Dictionary).keys():
			var spec_v: Variant = (decay_src as Dictionary)[key]
			if typeof(spec_v) != TYPE_DICTIONARY:
				continue
			var name: String = str(key)
			var dst_spec_v: Variant = decay_dst.get(name, null)
			if typeof(dst_spec_v) != TYPE_DICTIONARY:
				dst_spec_v = {}
				decay_dst[name] = dst_spec_v
			var dst_spec: Dictionary = dst_spec_v as Dictionary
			var src_spec: Dictionary = spec_v as Dictionary
			dst_spec["rate"] = float(dst_spec.get("rate", 0.0)) + float(src_spec.get("rate", 0.0))
			if str(dst_spec.get("period", "")).is_empty():
				dst_spec["period"] = str(src_spec.get("period", ""))

	# Gap 3: keep the first explicit role conversion from an effects array.
	var conversion_dst_v: Variant = target.get("conversion", null)
	if typeof(conversion_dst_v) != TYPE_DICTIONARY:
		conversion_dst_v = {}
		target["conversion"] = conversion_dst_v
	var conversion_src: Variant = part.get("conversion", {})
	if typeof(conversion_src) == TYPE_DICTIONARY:
		var conversion_dst: Dictionary = conversion_dst_v as Dictionary
		if conversion_dst.is_empty() and not (conversion_src as Dictionary).is_empty():
			conversion_dst["role"] = str((conversion_src as Dictionary).get("role", ""))
			conversion_dst["chance"] = float((conversion_src as Dictionary).get("chance", 0.0))

	# Cargo Cult: keep the first structured hook. Multiple prose strings in one
	# effects array must not stack multipliers or overwrite the authored radius.
	var mimicry_src: Variant = part.get("mimicry", {})
	if typeof(mimicry_src) == TYPE_DICTIONARY and not (mimicry_src as Dictionary).is_empty():
		if typeof(target["mimicry"]) != TYPE_DICTIONARY:
			target["mimicry"] = {}
		var mimicry_dst: Dictionary = target["mimicry"] as Dictionary
		if mimicry_dst.is_empty():
			for key in (mimicry_src as Dictionary).keys():
				mimicry_dst[key] = (mimicry_src as Dictionary)[key]
	var ruling_src: Variant = part.get("blank_ruling", {})
	if typeof(ruling_src) == TYPE_DICTIONARY and not (ruling_src as Dictionary).is_empty():
		if typeof(target["blank_ruling"]) != TYPE_DICTIONARY:
			target["blank_ruling"] = {}
		var ruling_dst: Dictionary = target["blank_ruling"] as Dictionary
		if ruling_dst.is_empty():
			for key in (ruling_src as Dictionary).keys():
				ruling_dst[key] = (ruling_src as Dictionary)[key]

	# Agenda hooks: durations take the longest, numeric magnitudes stack and
	# textual verdicts keep the first authored wording.
	_merge_duration(target, float(part.get("duration_seconds", 0.0)))
	_accumulate_numbers(_debuff_dict(target), part.get("enemy_debuffs", {}))
	_accumulate_numbers(_buff_dict(target), part.get("unit_buffs", {}))
	_accumulate_numbers(_drain_dict(target), part.get("enemy_drain", {}))
	var win_src: Variant = part.get("win_condition", {})
	if typeof(win_src) == TYPE_DICTIONARY and not (win_src as Dictionary).is_empty():
		var win_dst: Dictionary = _win_dict(target)
		if win_dst.is_empty():
			for key in (win_src as Dictionary).keys():
				win_dst[key] = (win_src as Dictionary)[key]

	# Contract v3: typed ability objects and upgrade identity pass through the
	# normaliser like mimicry/agenda hooks. The first authored ability wins;
	# nothing here interprets its prose description.
	var ability_src: Variant = part.get("ability", null)
	if typeof(ability_src) == TYPE_DICTIONARY and (ability_src as Dictionary).has("kind"):
		var ability_dst: Variant = target.get("ability", null)
		if typeof(ability_dst) != TYPE_DICTIONARY or (ability_dst as Dictionary).is_empty():
			target["ability"] = (ability_src as Dictionary).duplicate(true)
	var upgrade_src: Variant = part.get("upgrade", null)
	if typeof(upgrade_src) == TYPE_DICTIONARY and not (upgrade_src as Dictionary).is_empty():
		var upgrade_dst: Variant = target.get("upgrade", null)
		if typeof(upgrade_dst) != TYPE_DICTIONARY or (upgrade_dst as Dictionary).is_empty():
			target["upgrade"] = (upgrade_src as Dictionary).duplicate(true)

	if int(part.get("area", 0)) > int(target["area"]):
		target["area"] = part["area"]
	if str(target["period"]).is_empty():
		target["period"] = str(part.get("period", ""))


## Longest stated duration wins when several prose strings are merged.
static func _merge_duration(target: Dictionary, seconds: float) -> void:
	if seconds > float(target.get("duration_seconds", 0.0)):
		target["duration_seconds"] = seconds


static func _accumulate_numbers(target: Dictionary, source: Variant) -> void:
	if typeof(source) != TYPE_DICTIONARY:
		return
	for key in (source as Dictionary).keys():
		var name: String = str(key)
		target[name] = float(target.get(name, 0.0)) + _num((source as Dictionary)[key])


static func _num(value: Variant) -> float:
	if typeof(value) == TYPE_BOOL:
		return 1.0 if (value as bool) else 0.0
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return float(value)
	return str(value).to_float()


## -------------------------------------------------------------------------
## Typed dictionaries
## -------------------------------------------------------------------------

## Contract v3: carry typed ability metadata and upgrade identity through a
## parse() round trip. Authoring is never re-interpreted: `ability` is copied
## verbatim (with a normalised params dictionary) and the readable fields of an
## authored upgrade are retained so a second parse() sees the same record.
static func _carry_upgrade_keys(source: Dictionary, result: Dictionary) -> void:
	var ability_v: Variant = source.get("ability", null)
	if typeof(ability_v) != TYPE_DICTIONARY:
		# A previously normalised result keeps its ability inside "upgrade".
		var nested_source: Variant = source.get("upgrade", null)
		if typeof(nested_source) == TYPE_DICTIONARY:
			var nested_ability: Variant = (nested_source as Dictionary).get("ability", null)
			if typeof(nested_ability) == TYPE_DICTIONARY:
				ability_v = nested_ability
	if typeof(ability_v) == TYPE_DICTIONARY:
		var ability: Dictionary = (ability_v as Dictionary).duplicate(true)
		if typeof(ability.get("params", null)) != TYPE_DICTIONARY:
			ability["params"] = {}
		result["ability"] = ability

	var upgrade_v: Variant = source.get("upgrade", null)
	if typeof(upgrade_v) == TYPE_DICTIONARY:
		result["upgrade"] = (upgrade_v as Dictionary).duplicate(true)
	elif source.has("ability"):
		var meta: Dictionary = {}
		for key in ["id", "name", "level", "cost", "tone", "lore"]:
			if source.has(key):
				meta[key] = source[key]
		meta["ability"] = (result.get("ability", {}) as Dictionary).duplicate(true)
		result["upgrade"] = meta


static func _parse_dictionary(source: Dictionary, result: Dictionary) -> void:
	_carry_upgrade_keys(source, result)

	# An authored upgrade has prose in "effects" but no normalised "resources"
	# key. Route its prose through this sole interpreter, never through the
	# consumer, so upgrade deltas use exactly the base-effect pipeline.
	if not source.has("resources") and (
		source.has("effects") or source.has("ability") or source.has("upgrade")
	):
		var effects_v: Variant = source.get("effects", [])
		if effects_v == null:
			effects_v = []
		_merge(result, parse(effects_v))
		return

	if source.has("resources"):
		# Already-normalised schema dictionary: normalise, do not re-interpret.
		var raw_resources: Variant = source.get("resources", {})
		if typeof(raw_resources) == TYPE_DICTIONARY:
			var resources: Dictionary = raw_resources as Dictionary
			for key in resources.keys():
				var name: String = str(key)
				if RESOURCE_KEYS.has(name):
					result["resources"][name] = _num(resources[key])
				else:
					_flag(result, "unparsed")
		else:
			_flag(result, "unparsed")

		var raw_flags: Variant = source.get("flags", [])
		if typeof(raw_flags) == TYPE_ARRAY:
			for flag in (raw_flags as Array):
				_flag(result, str(flag))
		if source.has("aura"):
			result["aura"] = source["aura"]
		result["area"] = int(source.get("area", 0))
		result["period"] = str(source.get("period", ""))
		var raw_periods: Variant = source.get("periods", {})
		if typeof(raw_periods) == TYPE_DICTIONARY:
			for key in (raw_periods as Dictionary).keys():
				_periods_dict(result)[str(key)] = str((raw_periods as Dictionary)[key]).to_lower()
		var raw_enemy: Variant = source.get("enemy_resources", {})
		if typeof(raw_enemy) == TYPE_DICTIONARY:
			result["enemy_resources"] = (raw_enemy as Dictionary).duplicate(true)
		# Normalised dicts may already carry decay / conversion from a prior pass.
		var raw_decay: Variant = source.get("decay", {})
		if typeof(raw_decay) == TYPE_DICTIONARY:
			result["decay"] = (raw_decay as Dictionary).duplicate(true)
		var raw_conversion: Variant = source.get("conversion", {})
		if typeof(raw_conversion) == TYPE_DICTIONARY:
			result["conversion"] = (raw_conversion as Dictionary).duplicate(true)
		var raw_mimicry: Variant = source.get("mimicry", {})
		if typeof(raw_mimicry) == TYPE_DICTIONARY:
			result["mimicry"] = (raw_mimicry as Dictionary).duplicate(true)
		var raw_ruling: Variant = source.get("blank_ruling", {})
		if typeof(raw_ruling) == TYPE_DICTIONARY:
			result["blank_ruling"] = (raw_ruling as Dictionary).duplicate(true)
		# Agenda hooks may arrive pre-normalised from a prior parse pass.
		_merge_duration(result, float(source.get("duration_seconds", 0.0)))
		for key in ["enemy_debuffs", "unit_buffs", "enemy_drain"]:
			var raw_hook: Variant = source.get(key, {})
			if typeof(raw_hook) == TYPE_DICTIONARY:
				_accumulate_numbers(result[key], raw_hook)
		var raw_win: Variant = source.get("win_condition", {})
		if typeof(raw_win) == TYPE_DICTIONARY and not (raw_win as Dictionary).is_empty():
			result["win_condition"] = (raw_win as Dictionary).duplicate(true)
		return

	# Otherwise treat it as a plain resource map, e.g. an event choice effect.
	for key in source.keys():
		var name: String = str(key)
		if RESOURCE_KEYS.has(name):
			result["resources"][name] = _num(source[key])
		else:
			_flag(result, "unparsed")


## -------------------------------------------------------------------------
## Prose
## -------------------------------------------------------------------------

static func _ensure_regexes() -> void:
	if _resource_re == null:
		_resource_re = RegEx.new()
		_resource_re.compile("([+-]?)[ ]*([0-9]+(?:\\.[0-9]+)?)[ ]*(paperwork|stamps|approvals|patience|xp|career_points|reality_integrity)(?:[ ]*(?:/[ ]*|per[ ]+)(tick|second|minute))?")
	if _chance_re == null:
		_chance_re = RegEx.new()
		_chance_re.compile("([0-9]+(?:\\.[0-9]+)?)[ ]*%[ ]*chance")
	if _area_re == null:
		_area_re = RegEx.new()
		_area_re.compile("within[ ]+([0-9]+)[ ]+hex")
	if _decay_re == null:
		_decay_re = RegEx.new()
		# Gap 4: "5% of stored paperwork becomes outdated each tick" -> a rate,
		# not a fixed amount. Cadence is found in the trailing clause because
		# authored prose puts words like "becomes outdated" between the two.
		_decay_re.compile("([0-9]+(?:\\.[0-9]+)?)%[ ]+of[ ]+(?:stored[ ]+)?(paperwork|stamps|approvals|patience|xp|career_points|reality_integrity)")
	if _conversion_re == null:
		_conversion_re = RegEx.new()
		# Gap 3: require an explicit chance so unrelated prose such as
		# "permits become valid" is never read as a unit conversion.
		_conversion_re.compile("([0-9]+(?:\\.[0-9]+)?)%[ ]*chance(?:[ ]*/[ ]*tick)?[ ]+to[ ]+become[ ]+([a-z_]+)")
	if _duration_re == null:
		_duration_re = RegEx.new()
		# "for 6 seconds" / "for 20 seconds" — captures digits or number words.
		_duration_re.compile("for[ ]+([0-9]+|one|two|three|four|five|six|seven|eight|nine|ten)[ ]+(seconds?|turns?|eras?)")
	if _buff_re == null:
		_buff_re = RegEx.new()
		# "[+-] N attack|hp|defence|defense|style" — only stat keywords count.
		_buff_re.compile("([+-]?)[ ]*([0-9]+(?:\\.[0-9]+)?)[ ]*(attack|hp|defence|defense|style)")
	if _drain_re == null:
		_drain_re = RegEx.new()
		# "loses 15% of stored stamps and paperwork" — the strength of the drain
		# is the percentage; resource names are located after the match.
		_drain_re.compile("([0-9]+(?:\\.[0-9]+)?)%[ ]+of[ ]+[^.;]{0,48}?(paperwork|stamps|approvals|patience|xp|career_points|reality_integrity)")


static func _parse_string(text: String, result: Dictionary) -> void:
	var sentence: String = text.strip_edges()
	if sentence.is_empty():
		return
	var lower: String = sentence.to_lower()
	_ensure_regexes()

	# Coarse classification flags never, by themselves, create resource deltas.
	for keyword in KEYWORD_FLAGS.keys():
		if lower.contains(str(keyword)):
			_flag(result, str(KEYWORD_FLAGS[keyword]))

	var area_match: RegExMatch = _area_re.search(lower)
	if area_match != null:
		var radius: int = int(area_match.get_string(1))
		result["area"] = maxi(int(result["area"]), radius)
		_flag(result, "area")

	var chance_match: RegExMatch = _chance_re.search(lower)
	if chance_match != null:
		var chance_aura: Dictionary = _aura_dict(result)
		chance_aura["chance"] = float(chance_match.get_string(1)) / 100.0
		_flag(result, "chance")
	if lower.contains("aura"):
		var aura_text: Dictionary = _aura_dict(result)
		aura_text["text"] = sentence
		_flag(result, "aura")

	# Cargo Cult: "Increases mimicry fidelity of nearby units" has no number in
	# the authored data. Resolve it here, once, into a structured hook with the
	# neutral radius/multiplier defaults above. Requiring all three words keeps
	# other factions' "nearby construction"/"nearby allies" prose untouched.
	if lower.contains("mimicry") and lower.contains("fidelity") and lower.contains("nearby"):
		var mimicry: Dictionary = _mimicry_dict(result)
		mimicry["fidelity_multiplier"] = MIMICRY_FIDELITY_MULTIPLIER
		mimicry["area"] = NEARBY_AREA_RADIUS
		mimicry["text"] = sentence
		result["area"] = maxi(int(result["area"]), NEARBY_AREA_RADIUS)
		_flag(result, "mimicry")
		_flag(result, "area")

	# Cargo Cult: the Fax Oracle's authored phrasing is "Can produce a blank
	# ruling of great authority"; the fax_divination trait says "small chance it
	# is blank". Neither carries a number, so the chance default lives here.
	if lower.contains("blank ruling") or lower.contains("chance it is blank"):
		var ruling: Dictionary = _blank_ruling_dict(result)
		ruling["chance"] = BLANK_RULING_CHANCE
		ruling["text"] = sentence
		_flag(result, "blank_ruling")

	# Cargo Cult: a targeting decoy is a flag, never armour. "Confuses enemy
	# targeting and capture logic" and "confusing enemy targeting" both land
	# here; combat reads the resulting flag without reading prose itself.
	if lower.contains("confus") and (lower.contains("targeting") or lower.contains("target selection")):
		_flag(result, "decoy")

	# Gap 4: percentage-of-stored resources are decay rates, not per-tick
	# amounts. Normalise to a fraction plus a cadence for Economy to rate-scale.
	var decay_match: RegExMatch = _decay_re.search(lower)
	if decay_match != null:
		var decay_key: String = decay_match.get_string(2).to_lower()
		var tail_start: int = decay_match.get_end()
		var tail: String = lower.substr(tail_start, mini(64, lower.length() - tail_start))
		var period: String = ""
		if tail.contains("each tick"):
			period = "tick"
		elif tail.contains("per minute"):
			period = "minute"
		elif tail.contains("per second"):
			period = "second"
		elif tail.contains("per tick") or tail.contains("/tick"):
			period = "tick"
		var decay: Dictionary = _decay_dict(result)
		var rate_spec_v: Variant = decay.get(decay_key, null)
		if typeof(rate_spec_v) != TYPE_DICTIONARY:
			rate_spec_v = {}
			decay[decay_key] = rate_spec_v
		var rate_spec: Dictionary = rate_spec_v as Dictionary
		rate_spec["rate"] = float(rate_spec.get("rate", 0.0)) + float(decay_match.get_string(1)) / 100.0
		if str(rate_spec.get("period", "")).is_empty():
			rate_spec["period"] = period
		_flag(result, "decay")

	# Gap 3: a chance-to-become clause is a role conversion hook. Normalise the
	# plural role ("Auditors" -> "auditor") so sim code never keyword-matches prose.
	var conversion_match: RegExMatch = _conversion_re.search(lower)
	if conversion_match != null:
		var role: String = conversion_match.get_string(2).strip_edges()
		if role.ends_with("s") and role.length() > 3:
			role = role.substr(0, role.length() - 1)
		var conversion: Dictionary = _conversion_dict(result)
		conversion["role"] = role
		conversion["chance"] = float(conversion_match.get_string(1)) / 100.0
		_flag(result, "conversion")

	# Agenda hooks: durations, stat buffs, enemy debuffs and stored-resource
	# drains. All structured here; consumers read the parsed dictionary only.
	_parse_agenda_hooks(sentence, lower, result)

	var matches: Array = _resource_re.search_all(sentence)
	for found in matches:
		var m: RegExMatch = found as RegExMatch
		var key: String = m.get_string(3).to_lower()
		var amount: float = float(m.get_string(2))
		if m.get_string(1) == "-":
			amount = -amount

		# Look only just before the number: "each pending review generates
		# 1 paperwork" must not be swallowed by a distant "attacker".
		var start_index: int = m.get_start()
		var context_from: int = maxi(0, start_index - 36)
		var context: String = lower.substr(context_from, start_index - context_from)
		if _is_hostile_context(context):
			# Enemy costs are stored as positive magnitudes for the opponent.
			var enemy: Dictionary = result["enemy_resources"]
			enemy[key] = float(enemy.get(key, 0.0)) + absf(amount)
			_flag(result, "hostile")
			continue

		# Authored prose says "consumes 1 approvals" without a minus sign.
		for verb in NEGATIVE_VERBS:
			if context.contains(str(verb)) and amount > 0.0:
				amount = -amount
				break

		result["resources"][key] = float(result["resources"].get(key, 0.0)) + amount
		var period: String = m.get_string(4).to_lower()
		if not period.is_empty():
			result["period"] = period
			# Keep cadence per resource: "gain 8 paperwork/tick; lose 6
			# patience" must not turn the one-off patience loss into a drain.
			_periods_dict(result)[key] = period

	# A string with no recognised number, flag or aura is genuinely unknown.
	if not result["resources"].is_empty():
		return
	if not result["enemy_resources"].is_empty():
		return
	if (result["flags"] as Array).is_empty() and result["aura"] == null:
		_flag(result, "unparsed")


static func _is_hostile_context(context: String) -> bool:
	for word in HOSTILE_CONTEXT_WORDS:
		if context.contains(str(word)):
			return true
	return false


## Normalise agenda-card prose into structured hooks. Kept inside the sole
## prose interpreter: consumers never match keywords or numbers themselves.
static func _parse_agenda_hooks(sentence: String, lower: String, result: Dictionary) -> void:
	var duration_match: RegExMatch = _duration_re.search(lower)
	if duration_match != null:
		var token: String = duration_match.get_string(1).to_lower()
		var amount: float = float(WORD_NUMBERS.get(token, token.to_float()))
		var unit: String = duration_match.get_string(2).to_lower()
		var scale: float = SECONDS_PER_TURN if unit.begins_with("turn") else (
			SECONDS_PER_ERA if unit.begins_with("era") else 1.0
		)
		_merge_duration(result, amount * scale)

	# Friendly stat buffs. Enemy-context numbers are debuffs instead, so "enemy
	# units lose 1 attack" never reads as a player attack increase.
	var buff_matches: Array = _buff_re.search_all(sentence)
	for found in buff_matches:
		var m: RegExMatch = found as RegExMatch
		var raw_stat: String = m.get_string(3).to_lower()
		var stat: String = "defense" if raw_stat == "defence" else raw_stat
		var amount: float = float(m.get_string(2))
		if m.get_string(1) == "-":
			amount = -amount
		var start_index: int = m.get_start()
		var context_from: int = maxi(0, start_index - 44)
		var context: String = lower.substr(context_from, start_index - context_from)
		var is_enemy: bool = context.contains("enemy") or context.contains("rival") or context.contains("hostile")
		if is_enemy:
			if context.contains("lose") or context.contains("loses") or context.contains("reduces"):
				amount = -absf(amount)
			_accumulate_numbers(_debuff_dict(result), {stat: amount})
		else:
			_accumulate_numbers(_buff_dict(result), {stat: amount})

	# Stored-resource drains ("loses 15% of stored stamps and paperwork",
	# "Remove 20% of the target enemy's paperwork"). Only hostile clauses count.
	var is_hostile_sentence: bool = (
		lower.contains("enemy") or lower.contains("rival") or
		lower.contains("hostile") or lower.contains("lose") or lower.contains("loses")
	)
	if is_hostile_sentence:
		var drain_matches: Array = _drain_re.search_all(lower)
		for found in drain_matches:
			var m: RegExMatch = found as RegExMatch
			var rate: float = float(m.get_string(1)) / 100.0
			if rate <= 0.0:
				continue
			var tail: String = lower.substr(m.get_end(), mini(72, lower.length() - m.get_end()))
			var drained: Dictionary = {}
			# The regex-matched resource is part of the drain too; scanning only
			# the trailing clause would miss "20% of the target enemy's paperwork".
			var matched_key: String = m.get_string(2).to_lower()
			if RESOURCE_KEYS.has(matched_key):
				drained[matched_key] = rate
			for key in RESOURCE_KEYS:
				if tail.contains(str(key)):
					drained[key] = rate
			if not drained.is_empty():
				_accumulate_numbers(_drain_dict(result), drained)

	# Named enemy debuffs. A zero default means presence alone activates the
	# verdict with a magnitude of 1.0 (a boolean-style hook).
	for spec in DEBUFF_PATTERNS:
		var needle: String = str((spec as Array)[0])
		if not lower.contains(needle):
			continue
		var token: String = str((spec as Array)[1])
		var magnitude: float = float((spec as Array)[2])
		if magnitude <= 0.0:
			magnitude = 1.0
		# Boolean-style verdicts saturate: two phrasings of one ruling must not
		# stack into a "2x" debuff.
		var debuffs: Dictionary = _debuff_dict(result)
		if debuffs.has(token):
			continue
		if token == "extra_cost":
			var cost_re := RegEx.new()
			cost_re.compile("cost[ ]+([+-]?[0-9]+(?:\\.[0-9]+)?)[ ]*paperwork")
			var found: RegExMatch = cost_re.search(lower)
			if found != null:
				magnitude = absf(float(found.get_string(1)))
		_accumulate_numbers(_debuff_dict(result), {token: magnitude})

	# Win conditions are recorded, never executed: the match keeps running and
	# the result stays "victory pending review".
	for marker in WIN_MARKERS:
		if lower.contains(str(marker)):
			var win: Dictionary = _win_dict(result)
			win["text"] = sentence
			win["seconds"] = float(result.get("duration_seconds", 0.0))
			win["pending_review"] = true
			win["accepted"] = true
			_flag(result, "win_condition")
			break


## Convert a parsed period into a per-tick multiplier at the sim's 10 Hz tick.
## "1 approvals per minute" must not be charged 10 times per second.
static func rate_scale(period: String) -> float:
	match period.to_lower():
		"second":
			return 0.1
		"minute":
			return 1.0 / 600.0
		_:
			return 1.0
