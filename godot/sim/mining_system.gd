## mining_system.gd — real-time subterranean digging beneath the hex continent.
##
## Digging is a clock-driven action, never a turn: a site advances one tick at
## 10 Hz until its authored dig_seconds elapse, then pays its yield through
## Economy. Two strata exist: depth 1 (The Archives) and depth 2 (The Deep
## Filing). The upper layer is era-gated; the lower layer additionally requires
## a completed dig on the *same* surface hex, because digging a surface hex
## opens the layer below it.
##
## Reference content comes from FactionDatabase.get_reference("underground")
## with a hardcoded six-entry fallback so a bare harness still digs.
##
## Usage:
##   var mining := MiningSystem.new()
##   add_child(mining)
##   mining.set_economy(economy)
##   mining.set_rng_callable(Callable(economy, "next_random"))
##   mining.set_era_callable(Callable(director, "get_current_era"))
##   mining.dig_completed.connect(_on_dig_completed)
##   mining.configure(faction)
##   mining.start_dig(Vector2i(2, 0), 1)
##   # driven from GameDirector._on_tick(): mining.on_tick(tick_number)

extends Node

signal dig_started(site: Dictionary)
signal dig_tick(site: Dictionary)
signal dig_completed(site: Dictionary)
signal strata_reached(layer: Dictionary)

const TICKS_PER_SECOND: int = 10

## Only these seven keys may be applied to Economy.
const RESOURCE_KEYS: Array[String] = [
	"paperwork", "stamps", "approvals", "patience", "xp",
	"career_points", "reality_integrity",
]

const RESOURCE_IDS_BY_DEPTH: Dictionary = {
	1: ["paper_fibre_seam", "ink_vein"],
	2: ["stamp_resin_pocket", "forgotten_cache"],
}

## Layer shells: id + depth + gate. The remaining fields are filled from the
## authored layer entries when available.
const LAYER_IDS_BY_DEPTH: Dictionary = {1: "the_archives", 2: "deep_filing"}

const FALLBACK_ENTRIES: Array[Dictionary] = [
	{
		"id": "the_archives", "name": "The Archives", "depth": 1,
		"era_required": 2, "dig_seconds": 4.0, "tone": "deadpan",
		"yield": {"paperwork": 30, "stamps": 2},
		"unlocks": ["Deeper shafts", "Forgotten caches", "Complaint tunnels"],
		"lore": "Where paperwork goes when even the Archive of Denials refuses responsibility.",
	},
	{
		"id": "deep_filing", "name": "The Deep Filing", "depth": 2,
		"era_required": 3, "dig_seconds": 7.0, "tone": "surreal",
		"yield": {"approvals": 5, "reality_integrity": -2, "career_points": 3},
		"unlocks": ["Ancient vaults", "Surreal zones", "The bottom of the org chart"],
		"lore": "Below the Archives the floor stops pretending to be a floor.",
	},
	{
		"id": "paper_fibre_seam", "name": "Paper Fibre Seam", "depth": 1,
		"dig_seconds": 2.0, "tone": "deadpan", "yield": {"paperwork": 45},
		"unlocks": ["Formsprint feedstock"],
		"lore": "A seam of compressed memoranda so dense it has its own grain.",
	},
	{
		"id": "ink_vein", "name": "Ink Vein", "depth": 1,
		"dig_seconds": 3.0, "tone": "slapstick", "yield": {"stamps": 6},
		"unlocks": ["Permanent stain"],
		"lore": "The ink vein bursts whenever anyone says the word 'final'.",
	},
	{
		"id": "stamp_resin_pocket", "name": "Stamp Resin Pocket", "depth": 2,
		"dig_seconds": 5.0, "tone": "slapstick",
		"yield": {"stamps": 14, "patience": -3},
		"unlocks": ["Ceremonial stamp replicas"],
		"lore": "Resin that hardens into an official seal at a middle manager's touch.",
	},
	{
		"id": "forgotten_cache", "name": "Forgotten Cache", "depth": 2,
		"dig_seconds": 6.0, "tone": "surreal",
		"yield": {"career_points": 8, "xp": 20},
		"unlocks": ["A promotion nobody remembers authorising"],
		"lore": "Reviews of everyone who left before their promotion paperwork cleared.",
	},
]

var _economy: Node = null
var _rng_callable: Callable = Callable()
var _era_callable: Callable = Callable()
var _own_rng_state: int = 1
var _faction_id: String = ""
var _enabled: bool = true
var _entries: Array[Dictionary] = []
var _layers: Array[Dictionary] = []
## Active digs only. Finished records are moved to _excavated so the 10 Hz
## tick never walks historical sites.
var _sites: Array[Dictionary] = []
var _excavated: Array[Dictionary] = []
var _ticks_done: Dictionary = {}


## -------------------------------------------------------------------------
## Setup / dependency injection
## -------------------------------------------------------------------------

func configure(faction: Dictionary) -> void:
	var boxed: Dictionary = {}
	if typeof(faction) == TYPE_DICTIONARY:
		boxed = faction as Dictionary
	_faction_id = str(boxed.get("id", ""))
	_sites.clear()
	_excavated.clear()
	_ticks_done.clear()
	_seed_own_rng(_faction_id)

	_entries.clear()
	var reference: Dictionary = _db_reference("underground")
	for item in _as_array(reference.get("entries", [])):
		if typeof(item) == TYPE_DICTIONARY:
			_entries.append((item as Dictionary).duplicate(true))
	if _entries.is_empty():
		for item in FALLBACK_ENTRIES:
			_entries.append(item.duplicate(true))
	_build_layers()


func set_economy(economy: Node) -> void:
	_economy = economy


func set_rng_callable(rng: Callable) -> void:
	if rng.is_valid():
		_rng_callable = rng


## Optional: the host GameDirector exposes get_current_era(). Without it the
## sim assumes index 0, which keeps an isolated harness safe and deterministic.
func set_era_callable(era_getter: Callable) -> void:
	if era_getter.is_valid():
		_era_callable = era_getter


func set_enabled(enabled: bool) -> void:
	_enabled = bool(enabled)


## -------------------------------------------------------------------------
## Contract API
## -------------------------------------------------------------------------

## Snapshots of the two strata, including their current era gate state.
func get_layers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var index: float = _era_index()
	for layer in _layers:
		var entry: Dictionary = (layer as Dictionary).duplicate(true)
		entry["unlocked"] = index + 0.000001 >= _num(entry.get("era_required", 0.0))
		out.append(entry)
	return out


## Active and completed dig sites. progress/ticks_left are always recalculated
## from the authoritative tick counter, so snapshots never go stale. Completed
## records live in _excavated but are included here to preserve this snapshot.
func get_sites() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for site in _sites:
		out.append(_snapshot(site))
	for site in _excavated:
		out.append(_snapshot(site))
	return out


func get_excavated() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for site in _excavated:
		out.append(_snapshot(site))
	return out


func can_dig(hex: Vector2i, depth: int) -> Dictionary:
	var result: Dictionary = {
		"ok": false, "reason": "", "hex": hex, "depth": depth,
		"layer": {}, "required_era": 0, "site": {},
	}
	if not _enabled:
		result["reason"] = "mining_disabled"
		return result
	if depth != 1 and depth != 2:
		result["reason"] = "invalid_depth"
		return result
	var layer: Dictionary = _layer_for(depth)
	if layer.is_empty():
		result["reason"] = "no_layer"
		return result
	result["layer"] = layer.duplicate(true)
	result["required_era"] = int(_num(layer.get("era_required", 0.0)))
	if _era_index() + 0.000001 < _num(layer.get("era_required", 0.0)):
		result["reason"] = "era_locked"
		return result
	# Digging a surface hex opens the layer below it: depth 2 needs a completed
	# depth-1 dig on that exact hex, not merely the era gate.
	if depth == 2 and not _has_completed(hex, 1):
		result["reason"] = "surface_not_opened"
		return result
	var existing: Dictionary = _find_site(hex, depth)
	if not existing.is_empty():
		if bool(existing.get("complete", false)):
			result["reason"] = "already_dug"
		else:
			result["reason"] = "dig_in_progress"
		result["site"] = _snapshot(existing)
		return result
	if _has_active(hex):
		result["reason"] = "busy_hex"
		return result
	result["ok"] = true
	result["reason"] = "ok"
	return result


func start_dig(hex: Vector2i, depth: int) -> Dictionary:
	var gate: Dictionary = can_dig(hex, depth)
	if not bool(gate.get("ok", false)):
		gate["site"] = {}
		gate["duration"] = 0.0
		gate["duration_ticks"] = 0
		return gate
	var entry: Dictionary = _pick_entry(depth)
	if entry.is_empty():
		return {
			"ok": false, "reason": "no_resource_entry", "hex": hex, "depth": depth,
			"site": {}, "duration": 0.0, "duration_ticks": 0,
		}
	var layer: Dictionary = _layer_for(depth)
	var seconds: float = maxf(0.1, _num(entry.get("dig_seconds", 2.0)))
	var ticks: int = maxi(1, int(round(seconds * float(TICKS_PER_SECOND))))
	var site_id: String = _site_id(hex, depth)
	var site: Dictionary = {
		"id": site_id,
		"hex": hex,
		"depth": depth,
		"entry_id": str(entry.get("id", "")),
		"name": str(entry.get("name", "")),
		"layer_id": str(layer.get("id", "")),
		"dig_seconds": seconds,
		"duration": seconds,
		"duration_ticks": ticks,
		"progress": 0.0,
		"ticks_left": ticks,
		"complete": false,
		"yield": _as_dict(entry.get("yield", {})).duplicate(true),
		"applied": {},
	}
	_sites.append(site)
	_ticks_done[site_id] = 0
	var snapshot: Dictionary = _snapshot(site)
	dig_started.emit(snapshot)
	return {
		"ok": true, "reason": "started", "hex": hex, "depth": depth,
		"site": snapshot, "entry_id": str(site["entry_id"]),
		"duration": seconds, "duration_ticks": ticks,
	}


## One tick of wall-clock digging per active site. Never instant. Yield is paid
## exactly once, on the tick that closes the site.
func on_tick(_tick_number: int) -> void:
	# Iterate a shallow array copy: completed records are removed from _sites
	# below, which would otherwise skip the next site in a live iteration.
	for site in _sites.duplicate():
		var record: Dictionary = site as Dictionary
		# Defensive only — completed records are archived on the tick they close.
		if bool(record.get("complete", false)):
			continue
		var site_id: String = str(record.get("id", ""))
		var duration: int = maxi(1, int(record.get("duration_ticks", 1)))
		var done: int = mini(int(_ticks_done.get(site_id, 0)) + 1, duration)
		_ticks_done[site_id] = done
		record["progress"] = float(done) / float(duration)
		record["ticks_left"] = duration - done
		if done >= duration:
			record["complete"] = true
			record["applied"] = _apply_yield(_as_dict(record.get("yield", {})))
			var completed: Dictionary = _snapshot(record)
			dig_completed.emit(completed)
			var layer: Dictionary = _layer_for(int(record.get("depth", 1))).duplicate(true)
			if not layer.is_empty():
				layer["unlocked"] = true
				layer["reached"] = true
				layer["hex"] = record.get("hex", Vector2i.ZERO)
				layer["entry_id"] = str(record.get("entry_id", ""))
				strata_reached.emit(layer)
			# Archive the finished record so future ticks never revisit it.
			var index: int = _sites.find(record)
			if index >= 0:
				_sites.remove_at(index)
			_excavated.append(record)
		else:
			dig_tick.emit(_snapshot(record))


func get_progress(hex: Vector2i, depth: int) -> float:
	var site: Dictionary = _find_site(hex, depth)
	if site.is_empty():
		return 0.0
	if bool(site.get("complete", false)):
		return 1.0
	return clampf(float(_num(site.get("progress", 0.0))), 0.0, 1.0)


## -------------------------------------------------------------------------
## Internals
## -------------------------------------------------------------------------

func _build_layers() -> void:
	_layers.clear()
	for depth in [1, 2]:
		var wanted_id: String = str(LAYER_IDS_BY_DEPTH.get(depth, ""))
		var authored: Dictionary = {}
		for entry in _entries:
			if str(entry.get("id", "")) == wanted_id:
				authored = entry as Dictionary
				break
		if authored.is_empty():
			for entry in _entries:
				if int(_num(entry.get("depth", 0.0))) == depth:
					authored = entry as Dictionary
					break
		var layer: Dictionary = authored.duplicate(true)
		layer["id"] = wanted_id
		layer["depth"] = depth
		var name: String = str(layer.get("name", ""))
		if name.is_empty():
			layer["name"] = "The Archives" if depth == 1 else "The Deep Filing"
		if not layer.has("era_required"):
			layer["era_required"] = 2 if depth == 1 else 3
		layer["unlocked"] = false
		_layers.append(layer)


func _layer_for(depth: int) -> Dictionary:
	for layer in _layers:
		if int(_num((layer as Dictionary).get("depth", 0.0))) == depth:
			return layer as Dictionary
	return {}


func _pick_entry(depth: int) -> Dictionary:
	var ids: Array = _as_array(RESOURCE_IDS_BY_DEPTH.get(depth, []))
	var pool: Array[Dictionary] = []
	for id in ids:
		for entry in _entries:
			if str((entry as Dictionary).get("id", "")) == str(id):
				pool.append(entry as Dictionary)
				break
	if pool.is_empty():
		for fallback in FALLBACK_ENTRIES:
			if int(_num(fallback.get("depth", 0.0))) == depth \
					and ids.has(str(fallback.get("id", ""))):
				pool.append(fallback as Dictionary)
	if pool.is_empty():
		return {}
	var roll: int = absi(_next_random())
	return (pool[roll % pool.size()] as Dictionary).duplicate(true)


func _apply_yield(yield_map: Dictionary) -> Dictionary:
	var applied: Dictionary = {}
	if _economy == null:
		return applied
	for key in yield_map.keys():
		var name: String = str(key)
		if not RESOURCE_KEYS.has(name):
			continue
		var amount: float = _num(yield_map[key])
		_economy.call("add_resource", name, amount)
		applied[name] = amount
	return applied


func _snapshot(site: Dictionary) -> Dictionary:
	var copy: Dictionary = site.duplicate(true)
	var duration: int = maxi(1, int(copy.get("duration_ticks", 1)))
	var done: int = int(_ticks_done.get(str(copy.get("id", "")), 0))
	if bool(copy.get("complete", false)):
		done = duration
	copy["progress"] = clampf(float(done) / float(duration), 0.0, 1.0)
	copy["ticks_left"] = duration - done
	return copy


func _site_id(hex: Vector2i, depth: int) -> String:
	return "%d,%d@%d" % [hex.x, hex.y, depth]


func _find_site(hex: Vector2i, depth: int) -> Dictionary:
	var wanted: String = _site_id(hex, depth)
	for site in _sites:
		if str((site as Dictionary).get("id", "")) == wanted:
			return site as Dictionary
	# Finished digs still gate depth 2 and report "already_dug"/progress.
	for site in _excavated:
		if str((site as Dictionary).get("id", "")) == wanted:
			return site as Dictionary
	return {}


func _has_completed(hex: Vector2i, depth: int) -> bool:
	var site: Dictionary = _find_site(hex, depth)
	return not site.is_empty() and bool(site.get("complete", false))


func _has_active(hex: Vector2i) -> bool:
	for site in _sites:
		var record: Dictionary = site as Dictionary
		if (record.get("hex", Vector2i.ZERO) as Vector2i) == hex \
				and not bool(record.get("complete", false)):
			return true
	return false


func _era_index() -> float:
	if _era_callable.is_valid():
		var value: Variant = _era_callable.call()
		if typeof(value) == TYPE_DICTIONARY:
			return _num((value as Dictionary).get("index", 0.0))
	return 0.0


func _next_random() -> int:
	if _rng_callable.is_valid():
		return int(_rng_callable.call())
	_own_rng_state = (_own_rng_state * 1103515245 + 12345) % 2147483648
	return _own_rng_state


func _seed_own_rng(id: String) -> void:
	var seed_value: int = absi(id.hash())
	_own_rng_state = maxi(seed_value, 1)


## FactionDatabase is an autoload; resolve it by node path like Economy and
## WorldSystems do so isolated harnesses still compile. Missing file = {}.
func _db_reference(id: String) -> Dictionary:
	if not is_inside_tree():
		return {}
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return {}
	var db: Node = tree.root.get_node_or_null(NodePath("FactionDatabase"))
	if db == null:
		return {}
	var value: Variant = db.call("get_reference", id)
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	return value as Dictionary


func _as_array(value: Variant) -> Array:
	if typeof(value) == TYPE_ARRAY:
		return value as Array
	return []


func _as_dict(value: Variant) -> Dictionary:
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}


func _num(value: Variant) -> float:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return float(value)
	if typeof(value) == TYPE_BOOL:
		return 1.0 if (value as bool) else 0.0
	return str(value).to_float()
