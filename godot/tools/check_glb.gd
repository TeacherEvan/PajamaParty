## Headed QA helper: verify both faction kits resolve through the runtime loader.
##   godot-4 --headless --path godot --script res://tools/check_glb.gd
extends SceneTree

const GLBAssets = preload("res://render/glb_assets.gd")


func _initialize() -> void:
	var checks: Array[Dictionary] = [
		{"label": "hegemony tile", "fn": "HEX_filing_wastes_01.glb", "token": "", "width": 1.0},
		{"label": "cargo tile", "fn": "HEX_cc_filing_wastes_01.glb", "token": "cargo_cult", "width": 1.0},
		{"label": "cargo unit", "fn": "UNIT_cargo_cult_wooden_tank_01.glb", "token": "cargo_cult", "width": 0.30},
		{"label": "cargo building", "fn": "BLD_cargo_cult_fake_ministry_01.glb", "token": "cargo_cult", "width": 0.99},
	]
	var failures: int = 0
	for check in checks:
		var model: Node3D = GLBAssets.scaled_model(
			str(check["fn"]), float(check["width"]), str(check["token"])
		)
		if model == null:
			print("FAIL  ", check["label"], " -> null")
			failures += 1
			continue
		var box: AABB = GLBAssets.local_aabb(model)
		if box.size.x <= 0.001 or box.size.z <= 0.001:
			print("FAIL  ", check["label"], " -> zero AABB")
			failures += 1
			continue
		print("OK    ", check["label"], " width=", maxf(box.size.x, box.size.z))
	if failures == 0:
		print("CHECK_GLB: PASS")
	else:
		printerr("CHECK_GLB: %d FAILURES" % failures)
	quit()
