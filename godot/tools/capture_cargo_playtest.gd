## Headed visual-QA helper: swap to Cargo Cult, file a facsimile of the Rival
## Ministry, let the rehearsal finish, then save a real rendered frame.
##   DISPLAY=:0 godot-4 --path godot --script res://tools/capture_cargo_playtest.gd
extends SceneTree

const OUTPUT: String = "user://cargo_playtest.png"

var _frames: int = 0
var _scene: Node = null
var _swapped: bool = false
var _filed: bool = false
var _saved: bool = false


func _initialize() -> void:
	var packed := load("res://scenes/map.tscn") as PackedScene
	if packed == null:
		quit()
		return
	_scene = packed.instantiate()
	root.add_child(_scene)


func _press(keycode: int) -> void:
	var down := InputEventKey.new()
	down.keycode = keycode
	down.pressed = true
	Input.parse_input_event(down)
	var up := InputEventKey.new()
	up.keycode = keycode
	up.pressed = false
	Input.parse_input_event(up)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 2:
		# Freeze edge-scroll during the unattended capture: the real cursor sits
		# at (0,0), which the game correctly interprets as "pan up-left".
		_scene.set("_codex_visible", true)
	if _frames == 29:
		_scene.set("_codex_visible", false)
	elif _frames == 30 and not _swapped:
		_swapped = true
		_press(KEY_2)
	elif _frames == 31:
		_scene.set("_codex_visible", true)
	elif _frames == 89:
		_scene.set("_codex_visible", false)
	elif _frames == 90 and not _filed:
		_filed = true
		var rival: Node = _scene.find_child("RivalMinistry", true, false)
		if rival != null:
			_scene.set("_selected_enemy", rival)
		_press(KEY_C)
	elif _frames == 91:
		_scene.set("_codex_visible", true)
	elif _frames >= 220 and not _saved:
		_saved = true
		var texture: ViewportTexture = root.get_texture()
		if texture != null:
			var err: int = texture.get_image().save_png(OUTPUT)
			print("capture_cargo: saved %s (%d)" % [OUTPUT, err])
		var sim: Node = _scene.get_node_or_null("GameDirector")
		if sim != null:
			print("capture_cargo replicas: ", sim.call("get_replicas"))
			print("capture_cargo queue: ", sim.call("get_copy_queue"))
			var decoys: Array[Dictionary] = sim.call("get_decoy_targets")
			print("capture_cargo decoys: ", decoys.size())
			var options: Array[Dictionary] = []
			options.append({"id": "audit_target", "role": "support", "stats": {"hp": 100}, "hex": Vector2i(5, -2), "is_decoy": false})
			for decoy in decoys:
				options.append(decoy)
			var attack_id: int = int(sim.call("queue_attack",
				{"id": "tester", "role": "infantry", "stats": {"attack": 10}, "hex": Vector2i(0, 0)},
				{"id": "audit_target", "role": "support", "stats": {"hp": 100}, "hex": Vector2i(5, -2)},
				options
			))
			var combat: Node = sim.get_node_or_null("Combat")
			if combat != null:
				var attacks: Array[Dictionary] = combat.call("get_pending_summaries")
				for attack in attacks:
					if int(attack.get("id", -1)) == attack_id:
						print("capture_cargo attack target_is_decoy: ", bool(attack.get("target_is_decoy", false)))
		quit()
		return true
	return false
