## agenda_system.gd — ten authored agenda cards, played one at a time.
##
## Every card is parsed by EffectSchema (the only prose interpreter). The
## structured hooks are applied to sim-visible state with the Economy resource
## API; timed buffs / debuffs are stored with absolute expiry ticks and exposed
## through get_active_effects(). Win conditions are recorded as
## "victory pending review" — they never stop the real-time simulation.
##
## Unknown or unrecognised prose is permissive: a deterministic tier-derived
## paperwork / approvals nudge keeps every card mechanically measurable.
##
## Usage:
##   var agenda := AgendaSystem.new()
##   add_child(agenda)
##   agenda.set_economy(economy)
##   agenda.agenda_played.connect(_on_played)
##   agenda.agenda_expired.connect(_on_expired)
##   agenda.configure(faction)
##   var result: Dictionary = agenda.play_card("emergency_meeting")

extends Node

signal agenda_played(card: Dictionary, result: Dictionary)
signal agenda_expired(effect: Dictionary)

const TICKS_PER_SECOND: int = 10
const DEFAULT_DURATION_SECONDS: float = 10.0
const FALLBACK_DURATION_SECONDS: float = 5.0

const EffectSchema = preload("res://sim/effect_schema.gd")

var faction_id: String = ""

var _economy: Node = null
var _cards: Array[Dictionary] = []
var _played: Dictionary = {}
var _effects: Array[Dictionary] = []
var _effect_seq: int = 1
var _tick: int = 0


func configure(faction: Dictionary) -> void:
	var boxed: Dictionary = {}
	if typeof(faction) == TYPE_DICTIONARY:
		boxed = faction as Dictionary
	faction_id = str(boxed.get("id", ""))
	_cards.clear()
	_played.clear()
	_effects.clear()
	_effect_seq = 1
	_tick = 0
	for item in _as_array(boxed.get("agenda_cards", [])):
		if typeof(item) == TYPE_DICTIONARY:
			var card: Dictionary = (item as Dictionary).duplicate(true)
			card["tier"] = maxi(1, int(card.get("tier", 1)))
			card["shipment_delay_seconds"] = maxf(0.0, float(card.get("shipment_delay_seconds", 0.0)))
			_cards.append(card)


func set_economy(economy: Node) -> void:
	_economy = economy


## -------------------------------------------------------------------------
## Host-facing API
## -------------------------------------------------------------------------

func get_cards() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for card in _cards:
		var copy: Dictionary = (card as Dictionary).duplicate(true)
		var id: String = str(copy.get("id", ""))
		copy["played"] = _played.has(id)
		copy["available"] = not _played.has(id)
		out.append(copy)
	return out


func get_active_effects() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for effect in _effects:
		out.append((effect as Dictionary).duplicate(true))
	return out


## Cards may only be played once per setup. result.effects is the list of
## structured hooks created for this play (never empty on success).
func play_card(id: String) -> Dictionary:
	var card: Dictionary = _find_card(id)
	var result: Dictionary = {"ok": false, "card": {}, "effects": [], "message": "unknown_card"}
	if card.is_empty():
		agenda_played.emit({}, result)
		return result
	if _played.has(id):
		result["message"] = "already_played"
		result["card"] = card.duplicate(true)
		agenda_played.emit(card, result)
		return result

	_played[id] = true
	var effect_text: String = str(card.get("effect", ""))
	var parsed: Dictionary = EffectSchema.parse(effect_text)
	var tier: int = int(card.get("tier", 1))
	_tick = _current_tick()

	var resources: Dictionary = _as_dict(parsed.get("resources", {}))
	var enemy_resources: Dictionary = _as_dict(parsed.get("enemy_resources", {}))
	var unit_buffs: Dictionary = _as_dict(parsed.get("unit_buffs", {}))
	var enemy_debuffs: Dictionary = _as_dict(parsed.get("enemy_debuffs", {}))
	var enemy_drain: Dictionary = _as_dict(parsed.get("enemy_drain", {}))
	var win_condition: Dictionary = _as_dict(parsed.get("win_condition", {}))
	var period: String = str(parsed.get("period", "")).strip_edges().to_lower()
	var periods: Dictionary = _as_dict(parsed.get("periods", {}))
	var duration: float = maxf(float(parsed.get("duration_seconds", 0.0)), 0.0)
	var timed: bool = not (unit_buffs.is_empty() and enemy_debuffs.is_empty() and
		win_condition.is_empty() and period.is_empty() and periods.is_empty())
	if timed and duration <= 0.0:
		duration = DEFAULT_DURATION_SECONDS

	# A card with nothing structured still acts: a small deterministic nudge
	# derived from its tier. It is never a no-op.
	var fallback: bool = (
		resources.is_empty() and enemy_resources.is_empty() and unit_buffs.is_empty() and
		enemy_debuffs.is_empty() and enemy_drain.is_empty() and win_condition.is_empty()
	)
	if fallback:
		resources["paperwork"] = float(resources.get("paperwork", 0.0)) + float(tier)
		resources["approvals"] = float(resources.get("approvals", 0.0)) + 1.0
		duration = maxf(duration, FALLBACK_DURATION_SECONDS)

	# One-off deltas are applied at play time; per-tick deltas are applied by
	# on_tick for the lifetime of the effect. This keeps "gain 3 approvals" from
	# turning into 30 approvals over three seconds.
	var immediate: Dictionary = {}
	var effective_periods: Dictionary = {}
	for key in resources.keys():
		var name: String = str(key)
		var amount: float = _num(resources[name])
		var resource_period: String = str(periods.get(name, "")).strip_edges().to_lower()
		if periods.is_empty():
			# Legacy structured input with only a global period.
			resource_period = period
		effective_periods[name] = resource_period
		if resource_period.is_empty():
			# One-off: "lose 6 patience and 1 reality_integrity" happens now.
			_apply_resource(name, amount)
			immediate[name] = amount
		else:
			# Cadenced: only the per-tick slice is stored for on_tick().
			immediate[name] = amount * EffectSchema.rate_scale(resource_period)

	var drained: Dictionary = {}
	for key in enemy_drain.keys():
		var name: String = str(key)
		var fraction: float = clampf(_num(enemy_drain[key]), 0.0, 1.0)
		var stored: float = 0.0
		if _economy != null:
			var values: Variant = _economy.call("get_resources")
			if typeof(values) == TYPE_DICTIONARY:
				stored = _num((values as Dictionary).get(name, 0.0))
		drained[name] = stored * fraction

	var record: Dictionary = {
		"id": _effect_seq,
		"card_id": id,
		"name": str(card.get("name", id)),
		"kinds": [],
		"resources": immediate.duplicate(true),
		"period": period,
		"periods": effective_periods.duplicate(true),
		"duration_seconds": duration,
		"applied_tick": _tick,
		"expires_tick": 0,
		"expired": duration <= 0.0,
		"unit_buffs": unit_buffs.duplicate(true),
		"enemy_debuffs": enemy_debuffs.duplicate(true),
		"enemy_drain": enemy_drain.duplicate(true),
		"drained": drained,
		"enemy_resources": enemy_resources.duplicate(true),
		"win_condition": win_condition.duplicate(true),
		"outcome": "",
		"ticks_applied": 0,
		"fallback": fallback,
	}
	if not unit_buffs.is_empty():
		(record["kinds"] as Array).append("unit_buff")
	if not enemy_debuffs.is_empty():
		(record["kinds"] as Array).append("enemy_debuff")
	if not enemy_drain.is_empty():
		(record["kinds"] as Array).append("enemy_drain")
	if not win_condition.is_empty():
		(record["kinds"] as Array).append("win_condition")
	if fallback:
		(record["kinds"] as Array).append("fallback")
	if (record["kinds"] as Array).is_empty():
		(record["kinds"] as Array).append("resources")
	if duration > 0.0:
		record["expires_tick"] = _tick + maxi(1, int(ceil(duration * float(TICKS_PER_SECOND))))
	_effect_seq += 1
	_effects.append(record)

	var effects: Array[Dictionary] = [record.duplicate(true)]
	result = {
		"ok": true,
		"card": card.duplicate(true),
		"effects": effects,
		"message": "played",
		"duration_seconds": duration,
	}
	agenda_played.emit(card, result)
	return result


## One call per simulation tick. Expires timed effects and continues applying
## cadenced resource deltas; never advances the match or stops a clock.
func on_tick(tick_number: int) -> void:
	_tick = maxi(tick_number, 0)
	for effect in _effects:
		var record: Dictionary = effect as Dictionary
		if bool(record.get("expired", false)):
			continue
		var expires: int = int(record.get("expires_tick", 0))
		if expires > 0 and _tick >= expires:
			if not (record["win_condition"] as Dictionary).is_empty():
				record["outcome"] = "victory_pending_review"
			record["expired"] = true
			agenda_expired.emit(record.duplicate(true))
			continue
		var period: String = str(record.get("period", ""))
		var per_resource_periods: Dictionary = _as_dict(record.get("periods", {}))
		if period.is_empty() and per_resource_periods.is_empty():
			continue
		var per_tick: Dictionary = _as_dict(record.get("resources", {}))
		if per_tick.is_empty():
			continue
		var applied: bool = false
		for key in per_tick.keys():
			var name: String = str(key)
			var resource_period: String = str(per_resource_periods.get(name, ""))
			if per_resource_periods.is_empty():
				resource_period = period
			if resource_period.is_empty():
				continue
			_apply_resource(name, _num(per_tick[name]) * EffectSchema.rate_scale(resource_period))
			applied = true
		if applied:
			record["ticks_applied"] = int(record.get("ticks_applied", 0)) + 1


## -------------------------------------------------------------------------
## Internals
## -------------------------------------------------------------------------

func _find_card(id: String) -> Dictionary:
	for card in _cards:
		if str((card as Dictionary).get("id", "")) == id:
			return card as Dictionary
	return {}


func _apply_resource(key: String, amount: float) -> void:
	if _economy == null:
		return
	if absf(amount) <= 0.0000001:
		return
	_economy.call("add_resource", key, amount)


func _current_tick() -> int:
	if _economy != null:
		var value: Variant = _economy.call("get_tick_number")
		if typeof(value) == TYPE_INT:
			return maxi(0, value as int)
		if typeof(value) == TYPE_FLOAT:
			return maxi(0, int(value as float))
	return _tick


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
