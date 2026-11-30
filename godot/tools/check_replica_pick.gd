## Headless QA gate for clickable, copyable Cargo Cult replicas.
##   godot-4 --headless --path godot --script res://tools/check_replica_pick.gd
##
## Swaps to Cargo Cult, files+stamps a facsimile so a replica exists, then
## exercises the real raycast/selection/copy path on its StaticBody3D.
extends SceneTree

const SETTLE_FRAMES: int = 12
const REPLICA_WAIT_FRAMES: int = 400
const CAMERA_SETTLE_FRAMES: int = 18

var _map: Node = null
var _frames: int = 0
var _phase: int = 0
var _phase_start: int = 0
var _replica: Node3D = null
var _body: StaticBody3D = null
var _done: bool = false


func _initialize() -> void:
	var packed := load("res://scenes/map.tscn") as PackedScene
	if packed == null:
		_fail("map.tscn failed to load")
		return
	_map = packed.instantiate()
	root.add_child(_map)
	# Do not swap here: @onready nodes only resolve after the map's _ready(),
	# which can land a frame later than this _initialize() in a SceneTree tool.


func _process(_delta: float) -> bool:
	if _done:
		return true
	_frames += 1
	match _phase:
		0:
			if _map.get("_grid") == null or _map.get("_hud") == null or _map.get("_sim") == null:
				if _frames > SETTLE_FRAMES * 4:
					_fail("map never finished _ready()")
				return false
			_map.call("_swap_faction")
			print("CHECK_REPLICA_PICK: faction=%s" % str(_map.get("_faction_id")))
			_phase = 1
			_phase_start = _frames
		1:
			if _frames - _phase_start < SETTLE_FRAMES:
				return false
			var source: Node3D = _map.get_node_or_null("Buildings/AuditTarget") as Node3D
			if source == null or not is_instance_valid(source):
				_fail("no AuditTarget to copy")
				return true
			_map.set("_selected_enemy", source)
			_map.call("_file_facsimile")
			_map.call("_stamp_pending")
			_phase = 2
			_phase_start = _frames
		2:
			var visuals: Dictionary = _map.get("_replica_nodes") as Dictionary
			if visuals.is_empty():
				if _frames - _phase_start > REPLICA_WAIT_FRAMES:
					_fail("no replica visual after stamping a facsimile")
				return false
			for value in visuals.values():
				var candidate: Node3D = value as Node3D
				if candidate != null and is_instance_valid(candidate):
					_replica = candidate
					break
			if _replica == null:
				_fail("every replica visual is invalid")
				return true
			_body = _replica.get_node_or_null("ReplicaBody") as StaticBody3D
			if _body == null or not is_instance_valid(_body):
				_fail("replica has no StaticBody3D")
				return true
			# Move the camera over the replica so the projected click is real.
			_map.set("_cam_desired", _replica.global_position)
			_map.set("_cam_distance_desired", 14.0)
			_phase = 3
			_phase_start = _frames
		3:
			if _frames - _phase_start < CAMERA_SETTLE_FRAMES:
				return false
			_exercise_pick_and_copy()
	return false


func _exercise_pick_and_copy() -> void:
	var sim: Node = _map.get("_sim") as Node
	if sim == null or not is_instance_valid(sim):
		_fail("no sim")
		return
	var camera: Camera3D = _map.get_node_or_null("Camera") as Camera3D
	if camera == null or not is_instance_valid(camera):
		_fail("no camera")
		return
	if _body.collision_layer != 8:
		_fail("replica collider must be on dedicated layer 8, got %d" % _body.collision_layer)
		return

	# Real gameplay path: every collider stays enabled. The replica-first ray
	# must resolve to the facsimile even though the source shares its hex.
	var screen: Vector2 = camera.unproject_position(
		_replica.global_position + Vector3(0.0, 0.55, 0.0)
	)
	var hit: Dictionary = _map.call("_raycast", screen, 8)
	var collider: Object = hit.get("collider", null) as Object
	var ray_hit_replica: bool = collider == _body
	_map.call("_handle_select", screen)

	var selected: Node3D = _map.get("_selected_replica") as Node3D
	if selected != _replica:
		_fail("_handle_select did not select the replica (ray_hit=%s, collider=%s)" % [
			str(ray_hit_replica),
			str(collider.name if collider is Node else collider),
		])
		return
	if not ray_hit_replica:
		_fail("raycast at selected screen point did not resolve to ReplicaBody")
		return
	var ring: MeshInstance3D = _replica.get_node_or_null("SelectionRing") as MeshInstance3D
	if ring == null or not is_instance_valid(ring) or not ring.visible:
		_fail("replica selection ring did not light up")
		return

	# Identity: the visual map must use numeric_id, never int("replica_N") == 0.
	var sim_replicas: Array = sim.call("get_replicas") as Array
	if sim_replicas.is_empty():
		_fail("sim replica snapshot empty")
		return
	var numeric: int = int((sim_replicas[0] as Dictionary).get("numeric_id", -1))
	var visuals: Dictionary = _map.get("_replica_nodes") as Dictionary
	if numeric < 1 or not visuals.has(numeric) or visuals.has(0):
		_fail("replica key is not numeric_id (numeric=%d, keys=%s)" % [
			numeric, str(visuals.keys()),
		])
		return

	# The copy desk must now file a facsimile OF THIS REPLICA, not the source.
	var before: int = (sim.call("get_copy_queue") as Array).size()
	_map.call("_file_facsimile")
	var queue: Array = sim.call("get_copy_queue") as Array
	var after: int = queue.size()
	if after <= before:
		_fail("copy queue did not grow (%d -> %d)" % [before, after])
		return
	var last: Dictionary = queue[after - 1] as Dictionary
	var copied_source: String = str(last.get("source_id", ""))
	var replica_id: String = str(_body.get_meta("replica_id", ""))
	if copied_source != replica_id or replica_id.is_empty():
		_fail("facsimile target was %s, expected replica %s" % [copied_source, replica_id])
		return

	# Snapshot evidence before the swap invalidates the replica node.
	var metas: Array[String] = []
	for key in ["is_enemy_target", "is_replica", "replica_node", "replica_id",
			"enemy_id", "enemy_name", "enemy_role", "enemy_stats", "enemy_hex", "enemy_lore"]:
		metas.append("%s=%s" % [key, str(_body.get_meta(key, "<missing>"))])
	var evidence_layer: int = _body.collision_layer
	var evidence_name: String = _body.name
	var evidence_ring: bool = ring.visible
	var copy_status: String = str(_map.get("_copy_status"))

	# Selection must clear on ordinary deselection and on a faction swap.
	_map.call("_select", null)
	if _map.get("_selected_replica") != null or ring.visible:
		_fail("deselect did not clear the replica selection/ring")
		return
	_map.call("_select_replica", _replica)
	if _map.get("_selected_replica") != _replica:
		_fail("replica could not be reselected")
		return
	_map.call("_swap_faction")
	if _map.get("_selected_replica") != null:
		_fail("faction swap did not clear the replica selection")
		return

	print("CHECK_REPLICA_PICK: PASS | replica=%s key=%d layer=%d collider=%s ring=%s" % [
		replica_id, numeric, evidence_layer, evidence_name, str(evidence_ring),
	])
	print("CHECK_REPLICA_PICK: evidence metas=%s" % ", ".join(metas))
	print("CHECK_REPLICA_PICK: evidence ray_hit=%s queue=%d->%d copied_source=%s status=%s" % [
		str(ray_hit_replica), before, after, copied_source, copy_status,
	])
	_done = true
	quit()


func _fail(reason: String) -> void:
	printerr("CHECK_REPLICA_PICK: FAIL %s" % reason)
	_done = true
	quit(1)
