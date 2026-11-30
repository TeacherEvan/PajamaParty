extends Node
## AgendaSystem — persistent agenda deck management across matches (autoload).
##
## Manages the AoE3-style Home City deck: 20 cards built from Career Points,
## drawn per era during matches with shipment delays. In-match effects are
## applied by res://sim/agenda_system.gd; this layer handles persistence,
## deck building, draw pools, and cross-match rewards.
##
## Each faction has 10 authored cards (data/factions/*/agenda_cards).
## Players unlock cards with Career Points and build a 20-card deck.
## At era advance, draw 3 from deck → pick 1 to keep for the match.
##
## Usage:
##   var meta_agenda := AgendaSystem
##   meta_agenda.get_draw_pool("paperwork_hegemony", 1) → Array[card]
##   meta_agenda.draw_cards("paperwork_hegemony", 3) → Array[card]
##   meta_agenda.play_card("paperwork_hegemony", "emergency_meeting") → {ok, rewards}
##   meta_agenda.get_deck("paperwork_hegemony") → Array[card]
##   meta_agenda.add_to_deck("paperwork_hegemony", "emergency_meeting") → bool

signal deck_changed(faction_id: String)
signal card_unlocked(faction_id: String, card_id: String)
signal card_played(faction_id: String, card_id: String, rewards: Dictionary)
signal career_points_changed(amount: int)

const META_PROGRESS_PATH: NodePath = NodePath("/root/MetaProgress")
const FACTION_DB_PATH: NodePath = NodePath("/root/FactionDatabase")
const MAX_DECK_SIZE: int = 20
const DRAW_COUNT: int = 3

## Card unlock costs (career_points) by tier
const TIER_COST: Dictionary = {
	1: 10,
	2: 25,
	3: 50,
	4: 100,
}

var _meta_progress: Node = null
var _faction_db: Node = null

## Persistent state (saved via MetaProgress)
## _decks[faction_id] = Array[card_id] (max 20, order = deck order)
var _decks: Dictionary = {}
## _unlocked[faction_id] = Array[card_id] (cards available to add to deck)
var _unlocked: Dictionary = {}
## _played_this_match[faction_id] = Array[card_id] (cards drawn/played in current match)
var _played_this_match: Dictionary = {}
## _pending_draw[faction_id] = Array[card] (cards drawn this era, awaiting pick)
var _pending_draw: Dictionary = {}
## _current_match_faction = faction_id of active match (for draw context)
var _current_match_faction: String = ""


func _ready() -> void:
	_meta_progress = get_node_or_null(META_PROGRESS_PATH)
	_faction_db = get_node_or_null(FACTION_DB_PATH)
	_load_persisted()
	_ensure_default_unlocks()


func _load_persisted() -> void:
	_decks.clear()
	_unlocked.clear()
	_played_this_match.clear()
	_pending_draw.clear()

	if _meta_progress == null or not _meta_progress.has_method("get_agenda_deck_data"):
		return

	var data: Variant = _meta_progress.call("get_agenda_deck_data")
	if typeof(data) != TYPE_DICTIONARY:
		return

	var d: Dictionary = data as Dictionary
	if d.has("decks") and typeof(d["decks"]) == TYPE_DICTIONARY:
		for key in (d["decks"] as Dictionary).keys():
			var val: Variant = (d["decks"] as Dictionary)[key]
			if typeof(val) == TYPE_ARRAY:
				_decks[key] = _as_string_array(val)
	if d.has("unlocked") and typeof(d["unlocked"]) == TYPE_DICTIONARY:
		for key in (d["unlocked"] as Dictionary).keys():
			var val: Variant = (d["unlocked"] as Dictionary)[key]
			if typeof(val) == TYPE_ARRAY:
				_unlocked[key] = _as_string_array(val)
	if d.has("played_this_match") and typeof(d["played_this_match"]) == TYPE_DICTIONARY:
		for key in (d["played_this_match"] as Dictionary).keys():
			var val: Variant = (d["played_this_match"] as Dictionary)[key]
			if typeof(val) == TYPE_ARRAY:
				_played_this_match[key] = _as_string_array(val)


func _save_persisted() -> void:
	if _meta_progress == null or not _meta_progress.has_method("set_agenda_deck_data"):
		return
	var data: Dictionary = {
		"decks": _decks,
		"unlocked": _unlocked,
		"played_this_match": _played_this_match,
	}
	_meta_progress.call("set_agenda_deck_data", data)


func _ensure_default_unlocks() -> void:
	# Tier 1 cards are unlocked by default for all factions
	if _faction_db == null:
		return
	var factions: Array[Dictionary] = _faction_db.call("get_all_factions")
	for faction in factions:
		var fid: String = str(faction.get("id", "")).strip_edges()
		if fid.is_empty():
			continue
		if not _unlocked.has(fid):
			_unlocked[fid] = []
		var cards: Array[Dictionary] = _as_array(faction.get("agenda_cards", []))
		for card in cards:
			if int(card.get("tier", 1)) == 1:
				var cid: String = str(card.get("id", "")).strip_edges()
				if not cid.is_empty() and not _unlocked[fid].has(cid):
					_unlocked[fid].append(cid)
		# Default deck: first 10 tier-1 cards (or fewer)
		if not _decks.has(fid):
			_decks[fid] = _unlocked[fid].duplicate()
			_decks[fid].resize(mini(MAX_DECK_SIZE, _decks[fid].size()))
	_save_persisted()


## -------------------------------------------------------------------------
## Public API — Deck Management
## -------------------------------------------------------------------------

func get_deck(faction_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var deck_ids: Array[String] = _decks.get(faction_id, [])
	for cid in deck_ids:
		var card: Dictionary = _get_card_data(faction_id, cid)
		if not card.is_empty():
			out.append(card.duplicate(true))
	return out


func get_unlocked(faction_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var unlocked_ids: Array[String] = _unlocked.get(faction_id, [])
	for cid in unlocked_ids:
		var card: Dictionary = _get_card_data(faction_id, cid)
		if not card.is_empty():
			var copy: Dictionary = card.duplicate(true)
			copy["in_deck"] = _decks.get(faction_id, []).has(cid)
			out.append(copy)
	return out


func get_all_faction_cards(faction_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _faction_db == null:
		return out
	var faction: Dictionary = _faction_db.call("get_faction", faction_id)
	if faction.is_empty():
		return out
	var cards: Array[Dictionary] = _as_array(faction.get("agenda_cards", []))
	for card in cards:
		var copy: Dictionary = card.duplicate(true)
		copy["unlocked"] = _unlocked.get(faction_id, []).has(str(card.get("id", "")))
		copy["in_deck"] = _decks.get(faction_id, []).has(str(card.get("id", "")))
		out.append(copy)
	return out


func can_add_to_deck(faction_id: String, card_id: String) -> Dictionary:
	var result: Dictionary = {"ok": false, "reason": "", "cost": 0}
	var deck: Array[String] = _decks.get(faction_id, [])
	if deck.size() >= MAX_DECK_SIZE:
		result["reason"] = "deck_full"
		return result
	if deck.has(card_id):
		result["reason"] = "already_in_deck"
		return result
	if not _unlocked.get(faction_id, []).has(card_id):
		result["reason"] = "not_unlocked"
		return result
	var card: Dictionary = _get_card_data(faction_id, card_id)
	if card.is_empty():
		result["reason"] = "invalid_card"
		return result
	var tier: int = int(card.get("tier", 1))
	var cost: int = TIER_COST.get(tier, 10)
	result["cost"] = cost
	if _meta_progress != null and _meta_progress.has_method("get_career_points"):
		var cp: int = _meta_progress.call("get_career_points")
		if cp < cost:
			result["reason"] = "insufficient_career_points"
			return result
	result["ok"] = true
	result["reason"] = "can_add"
	return result


func add_to_deck(faction_id: String, card_id: String) -> Dictionary:
	var check: Dictionary = can_add_to_deck(faction_id, card_id)
	if not bool(check.get("ok", false)):
		return check
	var cost: int = int(check.get("cost", 0))
	if cost > 0 and _meta_progress != null and _meta_progress.has_method("spend_career_points"):
		if not _meta_progress.call("spend_career_points", cost):
			return {"ok": false, "reason": "spend_failed", "cost": cost}
	var deck: Array[String] = _decks.get(faction_id, [])
	deck.append(card_id)
	_decks[faction_id] = deck
	_save_persisted()
	deck_changed.emit(faction_id)
	return {"ok": true, "cost": cost, "deck_size": deck.size()}


func remove_from_deck(faction_id: String, card_id: String) -> bool:
	var deck: Array[String] = _decks.get(faction_id, [])
	if card_id in deck:
		deck.erase(card_id)
		_decks[faction_id] = deck
		_save_persisted()
		deck_changed.emit(faction_id)
		return true
	return false


func unlock_card(faction_id: String, card_id: String) -> Dictionary:
	var result: Dictionary = {"ok": false, "reason": "", "cost": 0}
	if _unlocked.get(faction_id, []).has(card_id):
		result["reason"] = "already_unlocked"
		return result
	var card: Dictionary = _get_card_data(faction_id, card_id)
	if card.is_empty():
		result["reason"] = "invalid_card"
		return result
	var tier: int = int(card.get("tier", 1))
	var cost: int = TIER_COST.get(tier, 10)
	result["cost"] = cost
	if _meta_progress != null and _meta_progress.has_method("get_career_points"):
		var cp: int = _meta_progress.call("get_career_points")
		if cp < cost:
			result["reason"] = "insufficient_career_points"
			return result
	if cost > 0 and _meta_progress != null and _meta_progress.has_method("spend_career_points"):
		if not _meta_progress.call("spend_career_points", cost):
			return {"ok": false, "reason": "spend_failed", "cost": cost}
	var unlocked: Array[String] = _unlocked.get(faction_id, [])
	unlocked.append(card_id)
	_unlocked[faction_id] = unlocked
	_save_persisted()
	card_unlocked.emit(faction_id, card_id)
	return {"ok": true, "cost": cost}


## -------------------------------------------------------------------------
## Public API — Match Draw System
## -------------------------------------------------------------------------

## Start a new match for a faction. Clears played_this_match and pending_draw.
func start_match(faction_id: String) -> void:
	_current_match_faction = faction_id
	if not _played_this_match.has(faction_id):
		_played_this_match[faction_id] = []
	else:
		_played_this_match[faction_id].clear()
	if not _pending_draw.has(faction_id):
		_pending_draw[faction_id] = []
	else:
		_pending_draw[faction_id].clear()
	_save_persisted()


## End the current match. Clears match-specific state.
func end_match() -> void:
	_current_match_faction = ""
	_save_persisted()


## Get the draw pool for a faction at a given era.
## Returns cards in the deck that are not yet played this match,
## filtered by tier ≤ era+1 (higher tier cards unlock at higher eras).
func get_draw_pool(faction_id: String, era_index: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var deck_ids: Array[String] = _decks.get(faction_id, [])
	var played: Array[String] = _played_this_match.get(faction_id, [])
	var max_tier: int = era_index + 1  # Era 0 → tier 1, Era 1 → tier 2, etc.

	for cid in deck_ids:
		if played.has(cid):
			continue
		var card: Dictionary = _get_card_data(faction_id, cid)
		if card.is_empty():
			continue
		var tier: int = int(card.get("tier", 1))
		if tier <= max_tier:
			var copy: Dictionary = card.duplicate(true)
			copy["in_deck"] = true
			copy["playable"] = true
			out.append(copy)
	return out


## Draw N cards from the pool for the current era.
## Returns Array[card] (the drawn cards, now in pending_draw).
func draw_cards(faction_id: String, era_index: int, count: int = DRAW_COUNT) -> Array[Dictionary]:
	var pool: Array[Dictionary] = get_draw_pool(faction_id, era_index)
	if pool.is_empty():
		return []

	pool.shuffle()
	var drawn: Array[Dictionary] = []
	for i in range(mini(count, pool.size())):
		var card: Dictionary = pool[i]
		var cid: String = str(card.get("id", ""))
		drawn.append(card.duplicate(true))
		# Reserve the drawn ids so a second draw before picking cannot repeat
		# them. pick_drawn_card() unmarks every id that is not actually played.
		_played_this_match[faction_id].append(cid)

	_pending_draw[faction_id] = drawn
	_save_persisted()
	return drawn


## Get the currently pending drawn cards (awaiting pick).
func get_pending_draw(faction_id: String) -> Array[Dictionary]:
	return _pending_draw.get(faction_id, []).duplicate(true)


## Pick one card from the pending draw to keep for this match.
## The chosen card is marked as played; others are discarded (return to deck).
## Returns {ok, card, rewards} where rewards are persistent meta rewards.
func pick_drawn_card(faction_id: String, chosen_index: int) -> Dictionary:
	var pending: Array[Dictionary] = _pending_draw.get(faction_id, [])
	var result: Dictionary = {"ok": false, "card": {}, "rewards": {}, "message": ""}

	if chosen_index < 0 or chosen_index >= pending.size():
		result["message"] = "invalid_index"
		return result

	var chosen: Dictionary = pending[chosen_index]
	var cid: String = str(chosen.get("id", ""))

	# Only the chosen card is consumed. draw_cards() pre-marked every drawn id
	# as played to reserve them; erase the ones we are discarding so they
	# return to the deck and can be drawn again in a later era.
	var played: Array[String] = _played_this_match.get(faction_id, [])
	for pending_card in pending:
		var pending_id: String = str(pending_card.get("id", ""))
		if pending_id != cid:
			played.erase(pending_id)
	_played_this_match[faction_id] = played

	# Apply persistent rewards (career_points, etc.)
	var rewards: Dictionary = _apply_persistent_rewards(faction_id, chosen)
	result["rewards"] = rewards

	# Clear the pending draw; discarded cards are back in the draw pool.
	_pending_draw[faction_id].clear()
	_save_persisted()

	result["ok"] = true
	result["card"] = chosen.duplicate(true)
	result["message"] = "picked"
	card_played.emit(faction_id, cid, rewards)
	return result


## Play a card directly (bypassing draw) — used by sim layer for in-match play.
## Applies persistent rewards and marks as played this match.
func play_card(faction_id: String, card_id: String) -> Dictionary:
	var card: Dictionary = _get_card_data(faction_id, card_id)
	var result: Dictionary = {"ok": false, "card": {}, "rewards": {}, "message": "invalid_card"}

	if card.is_empty():
		return result

	var played: Array[String] = _played_this_match.get(faction_id, [])
	if played.has(card_id):
		result["message"] = "already_played_this_match"
		result["card"] = card.duplicate(true)
		return result

	played.append(card_id)
	_played_this_match[faction_id] = played

	var rewards: Dictionary = _apply_persistent_rewards(faction_id, card)
	result["rewards"] = rewards

	_save_persisted()
	result["ok"] = true
	result["card"] = card.duplicate(true)
	result["message"] = "played"
	card_played.emit(faction_id, card_id, rewards)
	return result


## Get cards played this match.
func get_played_this_match(faction_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var played: Array[String] = _played_this_match.get(faction_id, [])
	for cid in played:
		var card: Dictionary = _get_card_data(faction_id, cid)
		if not card.is_empty():
			out.append(card.duplicate(true))
	return out


## -------------------------------------------------------------------------
## Public API — Career Points (delegated to MetaProgress)
## -------------------------------------------------------------------------

func get_career_points() -> int:
	if _meta_progress != null and _meta_progress.has_method("get_career_points"):
		return _meta_progress.call("get_career_points")
	return 0


func add_career_points(amount: int) -> void:
	if _meta_progress != null and _meta_progress.has_method("add_career_points"):
		_meta_progress.call("add_career_points", amount)
	career_points_changed.emit(amount)


func spend_career_points(amount: int) -> bool:
	if _meta_progress != null and _meta_progress.has_method("spend_career_points"):
		return _meta_progress.call("spend_career_points", amount)
	return false


## -------------------------------------------------------------------------
## Card Effect Implementation (Persistent Rewards)
## -------------------------------------------------------------------------

## Each card's JSON has an "effect" prose string. The sim layer parses this
## via EffectSchema for in-match effects. Here we extract PERSISTENT rewards:
## - career_points grants
## - permanent unlocks (handled by unlock_card)
## - deck modifications
##
## Returns a dictionary of rewards granted: {career_points: X, unlocked: [ids], ...}
func _apply_persistent_rewards(faction_id: String, card: Dictionary) -> Dictionary:
	var rewards: Dictionary = {
		"career_points": 0,
		"unlocked_cards": [],
		"deck_changes": [],
		"message": "",
	}

	var effect_text: String = str(card.get("effect", "")).to_lower()
	var tier: int = int(card.get("tier", 1))
	var cid: String = str(card.get("id", ""))

	# Parse common persistent reward patterns from effect text
	# Pattern: "gain X career_points" or "gain X career points"
	var cp_match: RegEx = RegEx.new()
	cp_match.compile("gain\\s+(?<amount>\\d+)\\s*career[_-]?points?")
	var cp_result = cp_match.search(effect_text)
	if cp_result != null:
		var amount: int = int(cp_result.get_string("amount"))
		rewards["career_points"] = amount
		if amount > 0:
			add_career_points(amount)

	# Pattern: "lose X career_points"
	cp_match.compile("lose\\s+(?<amount>\\d+)\\s*career[_-]?points?")
	cp_result = cp_match.search(effect_text)
	if cp_result != null:
		var amount: int = int(cp_result.get_string("amount"))
		rewards["career_points"] = rewards.get("career_points", 0) - amount
		if amount > 0:
			spend_career_points(amount)

	# Pattern: "unlock" or "gain access to" → unlock a specific card
	# This is card-specific; we handle known cards below.

	# Card-specific persistent rewards (from JSON lore/effect analysis)
	var card_rewards: Dictionary = _get_card_persistent_rewards(faction_id, cid)
	for key in card_rewards.keys():
		if key == "career_points":
			rewards["career_points"] = rewards.get("career_points", 0) + int(card_rewards[key])
			if int(card_rewards[key]) > 0:
				add_career_points(int(card_rewards[key]))
			elif int(card_rewards[key]) < 0:
				spend_career_points(abs(int(card_rewards[key])))
		elif key == "unlock_card":
			var unlock_id: String = str(card_rewards[key])
			var unlock_result: Dictionary = unlock_card(faction_id, unlock_id)
			if bool(unlock_result.get("ok", false)):
				rewards["unlocked_cards"].append(unlock_id)
		elif key == "add_to_deck":
			var deck_id: String = str(card_rewards[key])
			var add_result: Dictionary = add_to_deck(faction_id, deck_id)
			if bool(add_result.get("ok", false)):
				rewards["deck_changes"].append(deck_id)

	# Tier-based fallback: playing a card always grants some career_points
	if rewards["career_points"] == 0:
		var base_cp: int = maxi(1, tier)
		rewards["career_points"] = base_cp
		add_career_points(base_cp)

	rewards["message"] = _format_rewards_message(rewards)
	return rewards


## Card-specific persistent rewards mapping.
## Derived from each card's effect/lore for meta progression.
func _get_card_persistent_rewards(faction_id: String, card_id: String) -> Dictionary:
	# Paperwork Hegemony
	if faction_id == "paperwork_hegemony":
		match card_id:
			"emergency_meeting":
				return {"career_points": 1}
			"triplicate_mandate":
				return {"career_points": 1}
			"promotion_without_portfolio":
				return {"career_points": 2}
			"retroactive_audit":
				return {"career_points": 3, "unlock_card": "blue_ink_decree"}
			"mandatory_overtime":
				return {"career_points": 2}
			"blue_ink_decree":
				return {"career_points": 3}
			"retroactive_budget_cut":
				return {"career_points": 3, "unlock_card": "camera_permit_blitz"}
			"camera_permit_blitz":
				return {"career_points": 4}
			"suspended_tuesday":
				return {"career_points": 5, "unlock_card": "form_zero"}
			"form_zero":
				return {"career_points": 10}

	# Cargo Cult Confederacy
	elif faction_id == "cargo_cult_confederacy":
		match card_id:
			"emergency_replica":
				return {"career_points": 1}
			"form_that_was_lost":
				return {"career_points": 2}
			"fax_from_the_oracle":
				return {"career_points": 2}
			"mandatory_rehearsal":
				return {"career_points": 2}
			"ministry_cosplay_drill":
				return {"career_points": 3}
			"shadow_painting_detail":
				return {"career_points": 2}
			"double_file":
				return {"career_points": 3}
			"the_cargo_arrives":
				return {"career_points": 5, "unlock_card": "instant_experience"}
			"instant_experience":
				return {"career_points": 4}
			"ritual_overtime":
				return {"career_points": 4}

	# Synergy Syndicate
	elif faction_id == "synergy_syndicate":
		match card_id:
			"mandatory_alignment":
				return {"career_points": 2}
			"strategic_reorganisation":
				return {"career_points": 2}
			"quarterly_offsite":
				return {"career_points": 2}
			"rightsizing_the_ranks":
				return {"career_points": 3}
			"cross_functional_push":
				return {"career_points": 3, "unlock_card": "paradigm_shift"}
			"circle_back":
				return {"career_points": 2}
			"synergy_bonus":
				return {"career_points": 3}
			"ideation_sprint":
				return {"career_points": 4}
			"paradigm_shift":
				return {"career_points": 5, "unlock_card": "leverage_core_competencies"}
			"leverage_core_competencies":
				return {"career_points": 5}

	# Aesthetic Imperium
	elif faction_id == "aesthetic_imperium":
		match card_id:
			"rebrand_the_army":
				return {"career_points": 1}
			"circulate_the_mood_board":
				return {"career_points": 2}
			"commission_a_font_review":
				return {"career_points": 2}
			"approve_the_brief":
				return {"career_points": 3}
			"negative_space_initiative":
				return {"career_points": 3}
			"issue_a_public_apology":
				return {"career_points": 3}
			"focus_group_on_victory":
				return {"career_points": 4}
			"repaint_the_landscape":
				return {"career_points": 5}
			"typography_duel":
				return {"career_points": 5, "unlock_card": "finalise_the_final_draft"}
			"finalise_the_final_draft":
				return {"career_points": 5}

	# Revisionist Collective
	elif faction_id == "revisionist_collective":
		match card_id:
			"push_the_patch_notes":
				return {"career_points": 1}
			"recall_yesterday_victory":
				return {"career_points": 3}
			"issue_edition_9002":
				return {"career_points": 2}
			"footnote_the_whole_army":
				return {"career_points": 2}
			"move_capital_retroactively":
				return {"career_points": 4}
			"retire_tuesday":
				return {"career_points": 3, "unlock_card": "publish_final_draft_of_war"}
			"correct_a_typo_in_the_battle":
				return {"career_points": 3}
			"commission_an_official_account":
				return {"career_points": 5}
			"reindex_the_archive":
				return {"career_points": 4}
			"publish_final_draft_of_war":
				return {"career_points": 10}

	return {}


func _format_rewards_message(rewards: Dictionary) -> String:
	var parts := PackedStringArray()
	if rewards.has("career_points") and int(rewards["career_points"]) != 0:
		parts.append("%d career points" % int(rewards["career_points"]))
	if rewards.has("unlocked_cards") and (rewards["unlocked_cards"] as Array).size() > 0:
		parts.append("unlocked: %s" % ", ".join(rewards["unlocked_cards"] as Array))
	if rewards.has("deck_changes") and (rewards["deck_changes"] as Array).size() > 0:
		parts.append("added to deck: %s" % ", ".join(rewards["deck_changes"] as Array))
	if parts.is_empty():
		return "Filed."
	return "Rewards: " + ", ".join(parts)


## -------------------------------------------------------------------------
## Internals
## -------------------------------------------------------------------------

func _get_card_data(faction_id: String, card_id: String) -> Dictionary:
	if _faction_db == null:
		return {}
	var faction: Dictionary = _faction_db.call("get_faction", faction_id)
	if faction.is_empty():
		return {}
	var cards: Array[Dictionary] = _as_array(faction.get("agenda_cards", []))
	for card in cards:
		if str(card.get("id", "")) == card_id:
			return card as Dictionary
	return {}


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