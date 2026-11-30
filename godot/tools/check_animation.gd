## Headless QA gate: every construction / upgrade / active-mine / loading GLB
## must parse as a real scene with a non-degenerate bounding box.
##   godot-4 --headless --path godot --script res://tools/check_animation.gd
extends SceneTree

const EXPECTED := [
	"CONSTRUCT_paper_mill_01", "CONSTRUCT_committee_01", "CONSTRUCT_ministry_seat_01",
	"UPGRADE_paper_mill_02", "UPGRADE_paper_mill_03",
	"UPGRADE_committee_02", "UPGRADE_committee_03",
	"UPGRADE_ministry_seat_02", "UPGRADE_ministry_seat_03",
	"MINE_base_01", "GEAR_mine_01", "PRESS_mine_01", "CONVEYOR_mine_01",
	"LOAD_stamp_01", "LOAD_form_01", "LOAD_calendar_01",
]


func _initialize() -> void:
	var project_dir: String = ProjectSettings.globalize_path("res://").rstrip("/\\")
	var kit_dir: String = project_dir.get_base_dir().path_join(
		"blender/exports/gltf/animation_kit"
	)
	var failures: int = 0
	for stem in EXPECTED:
		var path: String = kit_dir.path_join(str(stem) + ".glb")
		if not FileAccess.file_exists(path):
			printerr("FAIL missing %s" % path)
			failures += 1
			continue
		var gltf := GLTFDocument.new()
		var state := GLTFState.new()
		var err: int = gltf.append_from_file(path, state)
		if err != OK:
			printerr("FAIL parse %s -> %d" % [stem, err])
			failures += 1
			continue
		var scene: Node = gltf.generate_scene(state)
		if scene == null:
			printerr("FAIL scene %s" % stem)
			failures += 1
			continue
		var box: AABB = _bounds(scene)
		if box.size.x <= 0.001 or box.size.z <= 0.001:
			printerr("FAIL degenerate %s" % stem)
			failures += 1
			continue
		scene.free()
	if failures == 0:
		print("CHECK_ANIMATION: PASS (%d assets)" % EXPECTED.size())
	else:
		printerr("CHECK_ANIMATION: %d FAILURES" % failures)
	quit()


func _bounds(node: Node) -> AABB:
	var out := AABB()
	var first: bool = true
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current is MeshInstance3D:
			var mesh: Mesh = (current as MeshInstance3D).mesh
			if mesh != null:
				var box: AABB = mesh.get_aabb()
				box.position += (current as MeshInstance3D).position
				if first:
					out = box
					first = false
				else:
					out = out.merge(box)
		elif current is ImporterMeshInstance3D:
			var importer: ImporterMeshInstance3D = current as ImporterMeshInstance3D
			var source: ImporterMesh = importer.mesh
			if source != null:
				var box: AABB = source.get_mesh().get_aabb()
				box.position += importer.position
				if first:
					out = box
					first = false
				else:
					out = out.merge(box)
		for child in current.get_children():
			stack.append(child)
	return out
