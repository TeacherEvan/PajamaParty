## Headless QA gate: every wildlife / season / element GLB must parse as a real
## scene with a non-degenerate bounding box.
##   godot-4 --headless --path godot --script res://tools/check_wildlife.gd
extends SceneTree

const EXPECTED := [
	"WILD_stamp_golem_herd_01", "WILD_fax_swarm_01", "WILD_meeting_minotaur_01",
	"WILD_coffee_machine_beast_01", "WILD_paper_moth_01", "WILD_ink_slug_01",
	"WILD_rubber_chicken_01", "WILD_filing_cabinet_crawler_01",
	"WILD_tuesday_ghost_01", "WILD_approval_hound_01",
	"SEASON_internship_thaw_01", "SEASON_audit_bloom_01",
	"SEASON_filing_drought_01", "SEASON_eternal_review_frost_01",
	"ELEM_paper_01", "ELEM_ink_01", "ELEM_stamp_resin_01",
	"ELEM_fax_01", "ELEM_tuesday_01",
]


func _initialize() -> void:
	var project_dir: String = ProjectSettings.globalize_path("res://").rstrip("/\\")
	var kit_dir: String = project_dir.get_base_dir().path_join(
		"blender/exports/gltf/wildlife_kit"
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
		print("CHECK_WILDLIFE: PASS (%d assets)" % EXPECTED.size())
	else:
		printerr("CHECK_WILDLIFE: %d FAILURES" % failures)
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
