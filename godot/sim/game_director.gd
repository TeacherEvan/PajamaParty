## game_director.gd — glue between the playable map scene and the sim core.
##
## Keeps the map controller free of simulation bookkeeping. The host scene only
## needs setup(faction), place_building(), queue_attack(), stamp() and a per-
## frame call to nothing at all: the SimClock is a child Node that ticks itself.
##
## Usage:
##   const GameDirector = preload("res://sim/game_director.gd")
##   var sim := GameDirector.new()
##   add_child(sim)
##   sim.setup(faction)
##   sim.resources_changed.connect(_on_resources)
##   sim.place_building("stamp_mill", Vector2i(4, -2))
##   var pending: int = sim.queue_attack(attacker.to_dict(), target.to_dict())
##   sim.stamp()   # release the oldest pending attack at full damage

extends Node

signal resources_changed(resources: Dictionary)
signal building_locked(building_id: String, seconds: float)
## Contract v3: re-emitted verbatim from Economy so map/HUD can update the
## building's rank on the same frame the upgrade is bought.
signal building_upgraded(hex: Vector2i, upgrade: Dictionary, level: int)
## Contract v4: unit-role reclassification. Relay of UnitUpgradeSystem so the
## map/HUD can refresh the selected unit's rank on the purchase frame.
signal unit_upgraded(unit_id: String, upgrade: Dictionary, level: int)
signal attack_queued(from_hex, to_hex)
signal attack_released(from_hex, to_hex, damage: float)
signal pending_changed(count: int)
signal sim_tick(tick_number: int)
## Cargo Cult MIMICRY. Worker D listens to these to draw replicas / rulings.
signal replicas_changed(replicas: Array[Dictionary])
signal replica_spawned(replica: Dictionary)
signal copy_filed(copy_id: int, source_id: String)
signal blank_ruling(ruling: Dictionary)
## World systems. Worker C/D listen to these for season tinting, tech unlocks,
## mission cards and wildlife markers.
signal season_changed(season: Dictionary)
signal technology_researched(tech: Dictionary)
signal mission_completed(mission: Dictionary)
signal wildlife_spawned(creature: Dictionary)
signal wildlife_moved(creature: Dictionary)
## Era gates / agenda deck / autonomous enemy. UI builds against these exact
## names; child signals are re-emitted verbatim through the _on_* relays below.
signal era_changed(era: Dictionary)
signal agenda_played(card: Dictionary, result: Dictionary)
signal agenda_expired(effect: Dictionary)
signal enemy_action(action: Dictionary)
## Underground digging — real-time sites, strata gates and completed digs.
## Child signals are re-emitted verbatim through the _on_* relays below.
signal dig_started(site: Dictionary)
signal dig_completed(site: Dictionary)
signal strata_reached(layer: Dictionary)

const SimClock = preload("res://sim/sim_clock.gd")
const Economy = preload("res://sim/economy.gd")
const Combat = preload("res://sim/combat.gd")
const Mimicry = preload("res://sim/mimicry.gd")
const WorldSystems = preload("res://sim/world_systems.gd")
const EraSystem = preload("res://sim/era_system.gd")
const AgendaSystem = preload("res://sim/agenda_system.gd")
const EnemyAI = preload("res://sim/enemy_ai.gd")
const MiningSystem = preload("res://sim/mining_system.gd")
const UnitUpgradeSystem = preload("res://sim/unit_upgrade_system.gd")

var clock: Node = null
var economy: Node = null
var combat: Node = null
var mimicry: Node = null
var world_systems: Node = null
var era_system: Node = null
var agenda_system: Node = null
var enemy_ai: Node = null
var mining_system: Node = null
## Contract v4 unit-role track. Public so the map can call it directly via
## `_sim.get("unit_upgrades")` without reaching through the Economy child.
var unit_upgrades: Node = null
## False when any v4 role file failed to index; map/HUD gate the Y hint on it.
var unit_roles_ready: bool = false
var _faction_id: String = ""
var _pending_ids: Array[int] = []
## Setup-time spawns happen before a host can connect. Replay them on the first
## tick only when nobody was connected at the end of setup().
var _deferred_wildlife: Array[Dictionary] = []


func setup(faction: Dictionary) -> void:
	# A runtime faction swap calls setup() again. Retire the old sim first,
	# otherwise two clocks would tick the economy and combat in parallel.
	_clear_sim_children()
	_faction_id = str(faction.get("id", ""))

	clock = SimClock.new()
	clock.name = "SimClock"
	add_child(clock)

	economy = Economy.new()
	economy.name = "Economy"
	add_child(economy)

	combat = Combat.new()
	combat.name = "Combat"
	add_child(combat)

	mimicry = Mimicry.new()
	mimicry.name = "Mimicry"
	add_child(mimicry)

	world_systems = WorldSystems.new()
	world_systems.name = "WorldSystems"
	add_child(world_systems)

	era_system = EraSystem.new()
	era_system.name = "EraSystem"
	add_child(era_system)

	agenda_system = AgendaSystem.new()
	agenda_system.name = "AgendaSystem"
	add_child(agenda_system)

	enemy_ai = EnemyAI.new()
	enemy_ai.name = "EnemyAI"
	add_child(enemy_ai)

	mining_system = MiningSystem.new()
	mining_system.name = "MiningSystem"
	add_child(mining_system)

	economy.call("configure", faction)
	combat.call("configure", faction)
	mimicry.call("configure", faction)
	mimicry.call("set_economy", economy)
	mimicry.call("set_rng_callable", Callable(economy, "next_random"))

	# Relay world signals BEFORE configure(): wildlife spawn records are emitted
	# during setup, so the relay must already be in place.
	world_systems.connect("season_changed", Callable(self, "_on_season_changed"))
	world_systems.connect("technology_researched", Callable(self, "_on_technology_researched"))
	world_systems.connect("mission_completed", Callable(self, "_on_mission_completed"))
	world_systems.connect("wildlife_spawned", Callable(self, "_on_wildlife_spawned"))
	world_systems.connect("wildlife_moved", Callable(self, "_on_wildlife_moved"))
	world_systems.call("set_economy", economy)
	world_systems.call("set_rng_callable", Callable(economy, "next_random"))
	world_systems.call("configure", faction)

	# New subsystems: inject dependencies and connect relays BEFORE configure(),
	# because EraSystem.configure() seeds buildings and emits resource signals.
	era_system.connect("era_changed", Callable(self, "_on_era_changed"))
	agenda_system.connect("agenda_played", Callable(self, "_on_agenda_played"))
	agenda_system.connect("agenda_expired", Callable(self, "_on_agenda_expired"))
	enemy_ai.connect("enemy_action", Callable(self, "_on_enemy_action"))
	era_system.call("set_economy", economy)
	agenda_system.call("set_economy", economy)
	enemy_ai.call("set_economy", economy)
	enemy_ai.call("set_combat", combat)
	enemy_ai.call("set_rng_callable", Callable(economy, "next_random"))
	enemy_ai.call("set_decoy_callable", Callable(self, "get_decoy_targets"))
	era_system.call("configure", faction)
	agenda_system.call("configure", faction)
	enemy_ai.call("configure", faction)

	# Mining is driven from _on_tick(), never from clock.tick directly: a
	# second connection would advance every site twice per tick.
	mining_system.connect("dig_started", Callable(self, "_on_dig_started"))
	mining_system.connect("dig_completed", Callable(self, "_on_dig_completed"))
	mining_system.connect("strata_reached", Callable(self, "_on_strata_reached"))
	mining_system.call("set_economy", economy)
	mining_system.call("set_rng_callable", Callable(economy, "next_random"))
	mining_system.call("set_era_callable", Callable(self, "get_current_era"))
	mining_system.call("configure", faction)

	# Contract v4 unit roles: faction-agnostic, so it loads its own JSON index
	# and only needs the Economy reference for spending / tracked unit records.
	unit_upgrades = UnitUpgradeSystem.new()
	unit_upgrades.name = "UnitUpgradeSystem"
	add_child(unit_upgrades)
	unit_upgrades.connect("unit_upgraded", Callable(self, "_on_unit_upgraded"))
	unit_roles_ready = bool(unit_upgrades.call("configure"))
	if not unit_roles_ready:
		push_error("GameDirector: UnitUpgradeSystem role index incomplete; Y disabled")
	unit_upgrades.call("set_economy", economy)

	clock.connect("tick", Callable(self, "_on_tick"))
	clock.connect("tick", Callable(mimicry, "on_tick"))
	# Agenda and AI are driven from _on_tick() together with economy/combat.
	# Connecting them to clock.tick as well would apply every effect twice.
	economy.connect("resources_changed", Callable(self, "_on_resources"))
	economy.connect("building_locked", Callable(self, "_on_building_locked"))
	economy.connect("building_upgraded", Callable(self, "_on_building_upgraded"))
	combat.connect("attack_queued", Callable(self, "_on_attack_queued"))
	combat.connect("attack_released", Callable(self, "_on_attack_released"))
	mimicry.connect("replicas_changed", Callable(self, "_on_replicas_changed"))
	mimicry.connect("replica_spawned", Callable(self, "_on_replica_spawned"))
	mimicry.connect("copy_filed", Callable(self, "_on_copy_filed"))
	mimicry.connect("blank_ruling", Callable(self, "_on_blank_ruling"))
	clock.call("start")

	_deferred_wildlife.clear()
	if wildlife_spawned.get_connections().is_empty():
		_deferred_wildlife = get_wildlife()


func _clear_sim_children() -> void:
	for child in [clock, economy, combat, mimicry, world_systems, era_system, agenda_system, enemy_ai, mining_system, unit_upgrades]:
		if child == null or not is_instance_valid(child):
			continue
		if child == unit_upgrades and unit_upgrades.has_method("clear"):
			unit_upgrades.call("clear")
		if child.get_parent() == self:
			remove_child(child)
		child.free()
	clock = null
	economy = null
	combat = null
	mimicry = null
	world_systems = null
	era_system = null
	agenda_system = null
	enemy_ai = null
	mining_system = null
	unit_upgrades = null
	_pending_ids.clear()
	_deferred_wildlife.clear()


## Ids still live in Combat's pending queue. Combat auto-releases records inside
## on_tick() (AUTO_RESOLVE_TICKS = 1), so the local id list must be reconciled
## against this authoritative view before stamp()/defer() consume it.
func _live_pending_ids() -> Dictionary:
	var live: Dictionary = {}
	if combat == null:
		return live
	var summaries: Variant = combat.call("get_pending_summaries")
	if typeof(summaries) != TYPE_ARRAY:
		return live
	for entry in (summaries as Array):
		if typeof(entry) == TYPE_DICTIONARY:
			live[int((entry as Dictionary).get("id", -1))] = true
	return live


func _on_tick(tick_number: int) -> void:
	economy.call("on_tick")
	combat.call("on_tick")
	var live_ids: Dictionary = _live_pending_ids()
	var kept_ids: Array[int] = []
	for pending_id: int in _pending_ids:
		if live_ids.has(pending_id):
			kept_ids.append(pending_id)
	_pending_ids = kept_ids
	if world_systems != null:
		world_systems.call("on_tick", tick_number)
	if agenda_system != null:
		agenda_system.call("on_tick", tick_number)
	if enemy_ai != null:
		enemy_ai.call("on_tick", tick_number)
	if mining_system != null:
		mining_system.call("on_tick", tick_number)
	# Late subscribers (map.gd connects after setup()) still see the setup spawns.
	if not _deferred_wildlife.is_empty():
		for creature in _deferred_wildlife:
			wildlife_spawned.emit(creature)
		_deferred_wildlife.clear()
	pending_changed.emit(int(combat.call("get_pending_count")))
	sim_tick.emit(tick_number)


func _on_resources(resources: Dictionary) -> void:
	resources_changed.emit(resources)


func _on_building_locked(building_id: String, seconds: float) -> void:
	building_locked.emit(building_id, seconds)


func _on_building_upgraded(hex: Vector2i, upgrade: Dictionary, level: int) -> void:
	building_upgraded.emit(hex, upgrade, level)


func _on_unit_upgraded(unit_id: String, upgrade: Dictionary, level: int) -> void:
	unit_upgraded.emit(unit_id, upgrade, level)


func _on_attack_queued(from_hex, to_hex) -> void:
	attack_queued.emit(from_hex, to_hex)


func _on_attack_released(from_hex, to_hex, damage: float) -> void:
	attack_released.emit(from_hex, to_hex, damage)


func _on_replicas_changed(replicas: Array[Dictionary]) -> void:
	replicas_changed.emit(replicas)


func _on_replica_spawned(replica: Dictionary) -> void:
	replica_spawned.emit(replica)
	# Mimicry owns the replica signal; advance "replicas completed" objectives
	# here so Worker C/D never have to duplicate the wiring in the view layer.
	note_progress("replica", 1)


func _on_copy_filed(copy_id: int, source_id: String) -> void:
	copy_filed.emit(copy_id, source_id)


func _on_blank_ruling(ruling: Dictionary) -> void:
	blank_ruling.emit(ruling)


func _on_season_changed(season: Dictionary) -> void:
	season_changed.emit(season)


func _on_technology_researched(tech: Dictionary) -> void:
	technology_researched.emit(tech)


func _on_mission_completed(mission: Dictionary) -> void:
	mission_completed.emit(mission)


func _on_wildlife_spawned(creature: Dictionary) -> void:
	wildlife_spawned.emit(creature)


func _on_wildlife_moved(creature: Dictionary) -> void:
	wildlife_moved.emit(creature)


func _on_era_changed(era: Dictionary) -> void:
	era_changed.emit(era)


func _on_agenda_played(card: Dictionary, result: Dictionary) -> void:
	agenda_played.emit(card, result)


func _on_agenda_expired(effect: Dictionary) -> void:
	agenda_expired.emit(effect)


func _on_enemy_action(action: Dictionary) -> void:
	enemy_action.emit(action)


func _on_dig_started(site: Dictionary) -> void:
	dig_started.emit(site)


func _on_dig_completed(site: Dictionary) -> void:
	dig_completed.emit(site)


func _on_strata_reached(layer: Dictionary) -> void:
	strata_reached.emit(layer)


## -------------------------------------------------------------------------
## Host-facing API
## -------------------------------------------------------------------------

func place_building(building_id: String, hex: Vector2i) -> bool:
	if economy == null:
		return false
	return bool(economy.call("place_building", building_id, hex))


func connect_chutes(from_hex: Vector2i, to_hex: Vector2i) -> bool:
	if economy == null:
		return false
	return bool(economy.call("connect_chutes", from_hex, to_hex))


func register_unit(unit_data: Dictionary) -> void:
	if economy != null:
		economy.call("register_unit", unit_data)


func unregister_unit(unit_data: Dictionary) -> void:
	if economy != null:
		economy.call("unregister_unit", unit_data)


func update_unit_hex(id: String, hex: Vector2i) -> void:
	if economy != null:
		economy.call("update_unit_hex", id, hex)


## Pure resolution helper. Given the authoritative tracked-unit snapshots,
## replace a caller-supplied stats dictionary with the replayed one. The caller
## dict survives unchanged for identity/role data; unknown ids keep their stats.
static func resolve_attacker(attacker: Dictionary, tracked: Array[Dictionary]) -> Dictionary:
	var unit_id: String = str(attacker.get("id", "")).strip_edges()
	if unit_id.is_empty():
		return attacker.duplicate(true)
	for unit in tracked:
		if str(unit.get("id", "")) != unit_id:
			continue
		var resolved: Dictionary = attacker.duplicate(true)
		var raw_stats: Variant = unit.get("stats", null)
		if typeof(raw_stats) == TYPE_DICTIONARY:
			resolved["stats"] = (raw_stats as Dictionary).duplicate(true)
		return resolved
	return attacker.duplicate(true)


func _tracked_units() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if economy == null or not is_instance_valid(economy):
		return out
	var value: Variant = economy.call("get_tracked_units")
	if typeof(value) != TYPE_ARRAY:
		return out
	for item in (value as Array):
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out


func queue_attack(attacker: Dictionary, target: Dictionary, alternatives: Array[Dictionary] = []) -> int:
	if combat == null:
		return -1
	# Combat must never trust a caller's stale stats copy: resolve the attacker
	# from the authoritative Economy snapshot so v4 ranks change real damage.
	attacker = resolve_attacker(attacker, _tracked_units())
	var pending_id: int = int(combat.call("queue_attack", attacker, target, alternatives))
	if pending_id >= 0:
		_pending_ids.append(pending_id)
		pending_changed.emit(int(combat.call("get_pending_count")))
	return pending_id


func stamp() -> Dictionary:
	if combat == null or _pending_ids.is_empty():
		return {}
	var result: Dictionary = {}
	# Skip any id whose record was auto-released between queue and stamp; only a
	# non-empty verdict from Combat counts as a real approval.
	while not _pending_ids.is_empty():
		var pending_id: int = _pending_ids.pop_front()
		result = combat.call("stamp", pending_id) as Dictionary
		if not result.is_empty():
			break
		result = {}
	pending_changed.emit(int(combat.call("get_pending_count")))
	return result


func defer() -> bool:
	if combat == null or _pending_ids.is_empty():
		return false
	var live_ids: Dictionary = _live_pending_ids()
	for pending_id: int in _pending_ids:
		if not live_ids.has(pending_id):
			continue
		return bool(combat.call("defer", pending_id))
	return false


func grant(resources: Dictionary) -> void:
	if economy != null:
		economy.call("grant", resources)


func get_resources() -> Dictionary:
	if economy == null:
		return {}
	return economy.call("get_resources") as Dictionary


func get_enemy_costs() -> Dictionary:
	if economy == null:
		return {}
	return economy.call("get_enemy_costs") as Dictionary


func get_pending_count() -> int:
	if combat == null:
		return 0
	return int(combat.call("get_pending_count"))


func get_saturation() -> float:
	if economy == null:
		return 0.0
	return float(economy.call("get_saturation"))


func get_reality_integrity() -> float:
	if economy == null:
		return 0.0
	return float(economy.call("get_reality_integrity"))


## -------------------------------------------------------------------------
## Contract v3 — building upgrades. All names forwarded verbatim so map/HUD
## can talk to the director without reaching into the Economy child.
## -------------------------------------------------------------------------

func get_building_upgrades(building_id: String) -> Array[Dictionary]:
	if economy == null:
		return []
	var value: Variant = economy.call("get_building_upgrades", building_id)
	if typeof(value) != TYPE_ARRAY:
		return []
	var out: Array[Dictionary] = []
	for item in (value as Array):
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out


func get_next_upgrade(hex: Vector2i) -> Dictionary:
	if economy == null:
		return {}
	var value: Variant = economy.call("get_next_upgrade", hex)
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}


func get_effective_upgrade_cost(hex: Vector2i) -> Dictionary:
	if economy == null:
		return {}
	var value: Variant = economy.call("get_effective_upgrade_cost", hex)
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}


func get_upgrade_level(hex: Vector2i) -> int:
	if economy == null:
		return 0
	return int(economy.call("get_upgrade_level", hex))


func can_upgrade(hex: Vector2i, upgrade_id: String) -> bool:
	if economy == null:
		return false
	return bool(economy.call("can_upgrade", hex, upgrade_id))


func upgrade_building(hex: Vector2i, upgrade_id: String) -> bool:
	if economy == null:
		return false
	return bool(economy.call("upgrade_building", hex, upgrade_id))


func get_enemy_debuffs() -> Array[Dictionary]:
	if economy == null:
		return []
	var value: Variant = economy.call("get_enemy_debuffs")
	if typeof(value) != TYPE_ARRAY:
		return []
	var out: Array[Dictionary] = []
	for item in (value as Array):
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out


func get_vision_sources() -> Array[Dictionary]:
	if economy == null:
		return []
	var value: Variant = economy.call("get_vision_sources")
	if typeof(value) != TYPE_ARRAY:
		return []
	var out: Array[Dictionary] = []
	for item in (value as Array):
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out


## -------------------------------------------------------------------------
## Cargo Cult MIMICRY — exact forwarding contract used by the map worker.
## -------------------------------------------------------------------------

## File a facsimile order. Returns a positive pending id, or -1 when mimicry is
## inactive (Paperwork Hegemony) or the target dictionary is unusable.
func copy_target(target: Dictionary) -> int:
	if mimicry == null:
		return -1
	return int(mimicry.call("copy_target", target))


func get_copy_queue() -> Array[Dictionary]:
	if mimicry == null:
		return []
	return mimicry.call("get_copy_queue") as Array[Dictionary]


func get_replicas() -> Array[Dictionary]:
	if mimicry == null:
		return []
	return mimicry.call("get_replicas") as Array[Dictionary]


## Stamp early instead of waiting for the 15-tick rehearsal to finish.
func stamp_copy(copy_id: int) -> Dictionary:
	if mimicry == null:
		return {"ok": false, "replica": {}}
	var result: Variant = mimicry.call("stamp_copy", copy_id)
	if typeof(result) != TYPE_DICTIONARY:
		return {"ok": false, "replica": {}}
	return result as Dictionary


## Every sim-owned decoy the presentation layer can offer to enemy targeting:
## both facsimile replicas and placed buildings whose prose set the decoy flag.
func get_decoy_targets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if mimicry != null:
		var replicas_v: Variant = mimicry.call("get_replicas")
		if typeof(replicas_v) == TYPE_ARRAY:
			for item in (replicas_v as Array):
				if typeof(item) == TYPE_DICTIONARY:
					var replica: Dictionary = item as Dictionary
					if bool(replica.get("is_decoy", false)):
						out.append(replica)
	if economy != null:
		var placed_v: Variant = economy.call("get_placed_buildings")
		if typeof(placed_v) == TYPE_ARRAY:
			for item in (placed_v as Array):
				if typeof(item) != TYPE_DICTIONARY:
					continue
				var record: Dictionary = item as Dictionary
				if not bool(record.get("is_decoy", false)):
					continue
				var entry_v: Variant = record.get("entry", {})
				var entry: Dictionary = {}
				if typeof(entry_v) == TYPE_DICTIONARY:
					entry = entry_v as Dictionary
				out.append({
					"id": str(record.get("id", "decoy")),
					"name": str(entry.get("name", "Decoy")),
					"role": "building",
					"stats": {},
					"hex": record.get("hex", Vector2i.ZERO),
					"is_decoy": true,
				})
	# Contract v3: a decoy_field upgrade marks tracked friendly units inside its
	# radius as decoys for the same targeting feed.
	if economy != null:
		var units_v: Variant = economy.call("get_tracked_units")
		if typeof(units_v) == TYPE_ARRAY:
			for item in (units_v as Array):
				if typeof(item) != TYPE_DICTIONARY:
					continue
				var unit: Dictionary = item as Dictionary
				if not bool(unit.get("is_decoy", false)):
					continue
				out.append({
					"id": str(unit.get("id", "decoy_unit")),
					"name": str(unit.get("role", "unit")),
					"role": "unit",
					"stats": _as_dict(unit.get("stats", {})),
					"hex": unit.get("hex", Vector2i.ZERO),
					"is_decoy": true,
				})
	return out


func _as_dict(value: Variant) -> Dictionary:
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}


## Enemy targeting: a sim-owned decoy flag wins; ties break on id.
func pick_target(candidates: Array[Dictionary]) -> Dictionary:
	if combat == null:
		return {}
	var result: Variant = combat.call("pick_target", candidates)
	if typeof(result) != TYPE_DICTIONARY:
		return {}
	return result as Dictionary


## Optional host hooks for the Fax Oracle ruling feed / tests.
func issue_fax_ruling() -> Dictionary:
	if mimicry == null:
		return {}
	var result: Variant = mimicry.call("issue_fax_ruling")
	if typeof(result) != TYPE_DICTIONARY:
		return {}
	return result as Dictionary


func get_last_ruling() -> Dictionary:
	if mimicry == null:
		return {}
	var result: Variant = mimicry.call("get_last_ruling")
	if typeof(result) != TYPE_DICTIONARY:
		return {}
	return result as Dictionary


## -------------------------------------------------------------------------
## World systems — frozen API for the dashboard (Worker D) and map (Worker C).
## Reads are snapshots; all mutation goes through research/accept/progress or
## the season advance hook. Never reaches into the presentation layer.
## -------------------------------------------------------------------------

func get_season() -> Dictionary:
	if world_systems == null:
		return {}
	var result: Variant = world_systems.call("get_season")
	if typeof(result) != TYPE_DICTIONARY:
		return {}
	return result as Dictionary


func advance_season() -> Dictionary:
	if world_systems == null:
		return {}
	var result: Variant = world_systems.call("advance_season")
	if typeof(result) != TYPE_DICTIONARY:
		return {}
	return result as Dictionary


func get_technologies() -> Array[Dictionary]:
	if world_systems == null:
		return []
	var result: Variant = world_systems.call("get_technologies")
	if typeof(result) != TYPE_ARRAY:
		return []
	var out: Array[Dictionary] = []
	for item in (result as Array):
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out


func researched_technologies() -> Array[String]:
	if world_systems == null:
		return []
	var result: Variant = world_systems.call("researched_technologies")
	if typeof(result) != TYPE_ARRAY:
		return []
	var out: Array[String] = []
	for item in (result as Array):
		if typeof(item) == TYPE_STRING:
			out.append(item as String)
	return out


func research_technology(id: String) -> bool:
	if world_systems == null:
		return false
	return bool(world_systems.call("research_technology", id))


func get_missions() -> Array[Dictionary]:
	if world_systems == null:
		return []
	var result: Variant = world_systems.call("get_missions")
	if typeof(result) != TYPE_ARRAY:
		return []
	var out: Array[Dictionary] = []
	for item in (result as Array):
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out


func active_missions() -> Array[Dictionary]:
	if world_systems == null:
		return []
	var result: Variant = world_systems.call("active_missions")
	if typeof(result) != TYPE_ARRAY:
		return []
	var out: Array[Dictionary] = []
	for item in (result as Array):
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out


func accept_mission(id: String) -> bool:
	if world_systems == null:
		return false
	return bool(world_systems.call("accept_mission", id))


func get_wildlife() -> Array[Dictionary]:
	if world_systems == null:
		return []
	var result: Variant = world_systems.call("get_wildlife")
	if typeof(result) != TYPE_ARRAY:
		return []
	var out: Array[Dictionary] = []
	for item in (result as Array):
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out


func get_elements() -> Dictionary:
	if world_systems == null:
		return {}
	var result: Variant = world_systems.call("get_elements")
	if typeof(result) != TYPE_DICTIONARY:
		return {}
	return result as Dictionary


func element_for_biome(biome_id: String) -> Dictionary:
	if world_systems == null:
		return {}
	var result: Variant = world_systems.call("element_for_biome", biome_id)
	if typeof(result) != TYPE_DICTIONARY:
		return {}
	return result as Dictionary


func damage_multiplier(attacker_element: String, defender_element: String) -> float:
	if world_systems == null:
		return 1.0
	return float(world_systems.call("damage_multiplier", attacker_element, defender_element))


func note_progress(kind: String, amount: int = 1) -> void:
	if world_systems == null:
		return
	world_systems.call("note_progress", kind, amount)


## -------------------------------------------------------------------------
## Eras / agenda / enemy AI — frozen host contract. Every read is null-guarded
## and type-checked so a partially set-up director cannot crash the dashboard.
## -------------------------------------------------------------------------

func get_eras() -> Array[Dictionary]:
	if era_system == null:
		return []
	var value: Variant = era_system.call("get_eras")
	if typeof(value) != TYPE_ARRAY:
		return []
	var out: Array[Dictionary] = []
	for item in (value as Array):
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out


func get_current_era() -> Dictionary:
	if era_system == null:
		return {}
	var value: Variant = era_system.call("get_current_era")
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	return value as Dictionary


func advance_era() -> Dictionary:
	if era_system == null:
		return {"ok": false, "reason": "no_era_system", "era": {}, "spent": {}}
	var value: Variant = era_system.call("advance_era")
	if typeof(value) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "invalid_result", "era": {}, "spent": {}}
	return value as Dictionary


func get_agenda_cards() -> Array[Dictionary]:
	if agenda_system == null:
		return []
	var value: Variant = agenda_system.call("get_cards")
	if typeof(value) != TYPE_ARRAY:
		return []
	var out: Array[Dictionary] = []
	for item in (value as Array):
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out


func play_agenda_card(id: String) -> Dictionary:
	if agenda_system == null:
		return {"ok": false, "card": {}, "effects": [], "message": "no_agenda_system"}
	var value: Variant = agenda_system.call("play_card", id)
	if typeof(value) != TYPE_DICTIONARY:
		return {"ok": false, "card": {}, "effects": [], "message": "invalid_result"}
	return value as Dictionary


func get_active_agenda_effects() -> Array[Dictionary]:
	if agenda_system == null:
		return []
	var value: Variant = agenda_system.call("get_active_effects")
	if typeof(value) != TYPE_ARRAY:
		return []
	var out: Array[Dictionary] = []
	for item in (value as Array):
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out


func get_enemy_state() -> Dictionary:
	if enemy_ai == null:
		return {}
	var value: Variant = enemy_ai.call("get_enemy_state")
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	return value as Dictionary


func set_ai_enabled(enabled: bool) -> void:
	if enemy_ai != null:
		enemy_ai.call("set_enabled", enabled)


func get_faction_id() -> String:
	return _faction_id


func get_tick_number() -> int:
	if economy == null:
		return 0
	var value: Variant = economy.call("get_tick_number")
	if typeof(value) == TYPE_INT:
		return value as int
	if typeof(value) == TYPE_FLOAT:
		return int(value as float)
	return 0


## -------------------------------------------------------------------------
## Underground digging — frozen host contract for the map worker. Every read
## is a snapshot; all mutation goes through start_dig() / set_mining_enabled().
## -------------------------------------------------------------------------

func get_underground_layers() -> Array[Dictionary]:
	if mining_system == null:
		return []
	var value: Variant = mining_system.call("get_layers")
	if typeof(value) != TYPE_ARRAY:
		return []
	var out: Array[Dictionary] = []
	for item in (value as Array):
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out


func get_dig_sites() -> Array[Dictionary]:
	if mining_system == null:
		return []
	var value: Variant = mining_system.call("get_sites")
	if typeof(value) != TYPE_ARRAY:
		return []
	var out: Array[Dictionary] = []
	for item in (value as Array):
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out


func can_dig(hex: Vector2i, depth: int) -> Dictionary:
	if mining_system == null:
		return {"ok": false, "reason": "no_mining_system", "hex": hex, "depth": depth, "site": {}}
	var value: Variant = mining_system.call("can_dig", hex, depth)
	if typeof(value) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "invalid_result", "hex": hex, "depth": depth, "site": {}}
	return value as Dictionary


func start_dig(hex: Vector2i, depth: int) -> Dictionary:
	if mining_system == null:
		return {"ok": false, "reason": "no_mining_system", "hex": hex, "depth": depth, "site": {}}
	var value: Variant = mining_system.call("start_dig", hex, depth)
	if typeof(value) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "invalid_result", "hex": hex, "depth": depth, "site": {}}
	return value as Dictionary


func get_dig_progress(hex: Vector2i, depth: int) -> float:
	if mining_system == null:
		return 0.0
	return clampf(float(mining_system.call("get_progress", hex, depth)), 0.0, 1.0)


func get_excavated() -> Array[Dictionary]:
	if mining_system == null:
		return []
	var value: Variant = mining_system.call("get_excavated")
	if typeof(value) != TYPE_ARRAY:
		return []
	var out: Array[Dictionary] = []
	for item in (value as Array):
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out


func set_mining_enabled(enabled: bool) -> void:
	if mining_system != null:
		mining_system.call("set_enabled", enabled)
