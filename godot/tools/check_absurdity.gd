## Headless QA gate: the Absurdity Annex must load into the database, appear
## in the codex list, and be drawable by the codex Random Event button.
##   godot-4 --headless --path godot --script res://tools/check_absurdity.gd
extends SceneTree

const ANNEX_TITLES := [
	"The Meeting That Outlived Everyone In It",
	"Mandatory Happiness Disclosure",
	"The Interns Have Unionized the Concept of Tuesday",
	"The KPI That Measures Other KPIs",
	"The Org Chart Applies for a Management Position",
	"Fun Is Now Mandatory (Attendance Enforced)",
	"Expense Report for the Apocalypse",
	"The Enemy Has Been Rebranded as a Strategic Partner",
	"The Tutorial Will Not Let You Leave",
	"The Hero Is a Middle Manager With a Sword",
	"Our Unique Resource Is Coal With a Thesaurus",
	"The Boss Is Also Your Performance Reviewer",
]

var _frames: int = 0
var _done: bool = false
var _codex: Node = null
var _output: Label = null


func _initialize() -> void:
	# The FactionDatabase autoload finishes loading after the first frame, so
	# all assertions run from _process, exactly like check_mimicry.gd.
	pass


func _process(_delta: float) -> bool:
	if _done:
		return true
	_frames += 1
	if _frames < 2:
		return false

	_done = true
	var fails: int = 0
	var db: Node = root.get_node_or_null("FactionDatabase")
	if db == null:
		printerr("CHECK_ABSURDITY: FAIL no FactionDatabase autoload")
		quit()
		return true

	var annex: Dictionary = db.call("get_reference", "absurdity_annex") as Dictionary
	if annex.is_empty():
		printerr("CHECK_ABSURDITY: FAIL annex not registered")
		quit()
		return true
	var entries: Array = annex.get("entries", [])
	if entries.size() != 12:
		printerr("CHECK_ABSURDITY: FAIL expected 12 entries, got %d" % entries.size())
		fails += 1

	var packed: PackedScene = load("res://ui/codex.tscn") as PackedScene
	if packed == null:
		printerr("CHECK_ABSURDITY: FAIL could not load codex.tscn")
		quit()
		return true
	_codex = packed.instantiate()
	root.add_child(_codex)
	_output = _codex.get_node_or_null(
		"HSplitContainer/Right/DetailBox/EventOutput"
	) as Label
	if _output == null:
		printerr("CHECK_ABSURDITY: FAIL no event output label")
		fails += 1
	else:
		var drawn_annex: bool = false
		var sample: String = ""
		for i in range(80):
			_codex.call("_on_random_event_pressed")
			var text: String = _output.text
			for title in ANNEX_TITLES:
				if text.find(str(title)) >= 0:
					drawn_annex = true
					sample = str(title)
					break
			if drawn_annex:
				break
		if not drawn_annex:
			printerr("CHECK_ABSURDITY: FAIL annex never drawn in 80 pulls")
			fails += 1
		else:
			print("CHECK_ABSURDITY: drew '%s'" % sample)

	if fails == 0:
		print("CHECK_ABSURDITY: PASS")
	else:
		printerr("CHECK_ABSURDITY: %d FAILURES" % fails)
	quit()
	return true
