extends PanelContainer
## Bottom status panel. Reads faction identity from FactionDatabase (handed in
## by map.gd) and shows the currently selected unit's data-driven stats.
##
## Visual polish: spring-animated ledger digits, staggered toast entrance,
## spring-driven BuildingInspector panel.

const CodexThemeScript = preload("res://theme/codex_theme.gd")

const MAX_VISIBLE_TOASTS: int = 4
const MAX_QUEUED_TOASTS: int = 4

@onready var _faction_name: Label = $HBox/FactionInfo/FactionName
@onready var _faction_motto: Label = $HBox/FactionInfo/FactionMotto
@onready var _faction_flavor: Label = $HBox/FactionInfo/Flavor
@onready var _unit_name: Label = $HBox/UnitInfo/UnitName
@onready var _unit_role: Label = $HBox/UnitInfo/UnitRole
@onready var _unit_stats: Label = $HBox/UnitInfo/UnitStats
@onready var _unit_lore: Label = $HBox/UnitInfo/UnitLore

## Live, read-only presentation. These nodes are built in code so the map
## scene tree (and every QA node path) stays exactly as authored.
var _ledger_labels: Dictionary = {}
var _ledger_values: Dictionary = {}   # current displayed values for spring
var _ledger_targets: Dictionary = {}  # target values for spring
var _toast_box: VBoxContainer = null
## Read-only building inspector. Built in code and added deferred like the
## ledger/toasts so the authored HUDRoot children are never disturbed.
var _building_panel: PanelContainer = null
var _building_labels: Dictionary = {}
var _building_panel_visible: bool = false
var _building_panel_target_visible: bool = false
var _building_panel_scale: float = 0.0
var _building_panel_scale_vel: float = 0.0
## Compact unit-reclassification inspector (contract v4). Built in code like
## the BuildingInspector so authored HUDRoot children stay untouched.
var _unit_upgrade_panel: PanelContainer = null
var _unit_upgrade_line: Label = null
var _unit_upgrade_panel_visible: bool = false
var _unit_upgrade_panel_target_visible: bool = false
var _unit_upgrade_panel_scale: float = 0.0
var _unit_upgrade_panel_scale_vel: float = 0.0

## Toast animation state
var _toast_queue: Array[Dictionary] = []
var _toast_spawn_timer: float = 0.0


func _ready() -> void:
	# The in-game HUD is the last surface still wearing the engine default.
	# Share the codex/dashboard folder stock, then add a reading hierarchy so
	# the two dense columns stay legible at a glance.
	CodexThemeScript.apply(self)
	for label in [_faction_name, _unit_name]:
		label.add_theme_font_size_override("font_size", 16)
	for label in [_faction_motto, _faction_flavor, _unit_role, _unit_stats, _unit_lore]:
		label.add_theme_font_size_override("font_size", 13)
	_unit_name.add_theme_color_override("font_color", CodexThemeScript.get_token("stamp_red"))
	# Wrap inside the allocated column instead of being clipped by the
	# dashboard that sits to the right of this panel.
	for label in [_faction_name, _faction_motto, _faction_flavor, _unit_role, _unit_stats]:
		label.autowrap_mode = 3
	_build_live_overlays()

	# Initialize ledger spring state
	for key in ["paperwork", "stamps", "approvals", "patience", "reality_integrity", "pending"]:
		_ledger_values[key] = 0.0
		_ledger_targets[key] = 0.0


func _process(delta: float) -> void:
	# Spring-animate ledger digits toward target values
	_animate_ledger(delta)

	# Spring-animate BuildingInspector panel entrance/exit
	_animate_building_panel(delta)

	# Spring-animate the unit reclassification line alongside it
	_animate_unit_upgrade_panel(delta)

	# Staggered toast spawning
	_process_toast_queue(delta)


## Build the live ledger, toast stack, and building inspector panel.
func _build_live_overlays() -> void:
	var host: Node = get_parent()
	if host == null:
		return

	# Live Ledger (top-left area)
	var panel := PanelContainer.new()
	panel.name = "LiveLedger"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -274.0
	panel.offset_right = 274.0
	panel.offset_top = 6.0
	panel.offset_bottom = 40.0
	var row := HBoxContainer.new()
	row.name = "Row"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	for key in ["paperwork", "stamps", "approvals", "patience", "reality_integrity", "pending"]:
		var label := Label.new()
		label.name = key.capitalize()
		label.text = "%s 0" % key.to_upper().substr(0, 4)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", 12)
		# Tabular nums already applied by CodexThemeScript.apply()
		row.add_child(label)
		_ledger_labels[key] = label
	CodexThemeScript.apply(panel)
	host.add_child.call_deferred(panel)

	# Toast Stack (above ledger)
	_toast_box = VBoxContainer.new()
	_toast_box.name = "ToastStack"
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_box.anchor_left = 0.5
	_toast_box.anchor_right = 0.5
	_toast_box.offset_left = -230.0
	_toast_box.offset_right = 230.0
	_toast_box.offset_top = 46.0
	_toast_box.offset_bottom = 150.0
	host.add_child.call_deferred(_toast_box)

	# Building Inspector (below ledger, hidden by default)
	_building_panel = PanelContainer.new()
	_building_panel.name = "BuildingInspector"
	_building_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_building_panel.anchor_left = 0.5
	_building_panel.anchor_right = 0.5
	_building_panel.offset_left = -300.0
	_building_panel.offset_right = 300.0
	_building_panel.offset_top = 156.0
	_building_panel.offset_bottom = 256.0
	_building_panel.visible = false
	_building_panel.scale = Vector2.ZERO  # Start at 0 for spring entrance
	var column := VBoxContainer.new()
	column.name = "Rows"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_building_panel.add_child(column)
	for key in ["name", "level", "next", "cost", "ability", "description"]:
		var label := Label.new()
		label.name = key.capitalize()
		label.text = ""
		label.autowrap_mode = 3
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", 12 if key != "name" else 14)
		column.add_child(label)
		_building_labels[key] = label
	CodexThemeScript.apply(_building_panel)
	host.add_child.call_deferred(_building_panel)

	# Unit Reclassification (contract v4): one compact line under the building
	# inspector. No extra children in the authored scene tree.
	_unit_upgrade_panel = PanelContainer.new()
	_unit_upgrade_panel.name = "UnitReclassification"
	_unit_upgrade_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_unit_upgrade_panel.anchor_left = 0.5
	_unit_upgrade_panel.anchor_right = 0.5
	_unit_upgrade_panel.offset_left = -300.0
	_unit_upgrade_panel.offset_right = 300.0
	_unit_upgrade_panel.offset_top = 262.0
	_unit_upgrade_panel.offset_bottom = 302.0
	_unit_upgrade_panel.visible = false
	_unit_upgrade_panel.scale = Vector2.ZERO
	_unit_upgrade_line = Label.new()
	_unit_upgrade_line.name = "Line"
	_unit_upgrade_line.text = ""
	_unit_upgrade_line.autowrap_mode = 3
	_unit_upgrade_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_unit_upgrade_line.add_theme_font_size_override("font_size", 12)
	_unit_upgrade_panel.add_child(_unit_upgrade_line)
	CodexThemeScript.apply(_unit_upgrade_panel)
	host.add_child.call_deferred(_unit_upgrade_panel)


## Spring-animate ledger digits toward target values.
func _animate_ledger(delta: float) -> void:
	var reduced_motion: bool = CodexThemeScript.use_reduced_motion()
	for key in _ledger_values.keys():
		var target: float = _ledger_targets.get(key, 0.0)
		var current: float = _ledger_values[key]
		if reduced_motion:
			# Accessibility: snap straight to the target, no spring motion.
			if abs(current - target) <= 0.5:
				continue
			_ledger_values[key] = target
			var snap_label: Label = _ledger_labels.get(key, null) as Label
			if snap_label != null and is_instance_valid(snap_label):
				snap_label.text = "%s %d" % [str(_short_name(key)), roundi(target)]
			continue
		if abs(current - target) > 0.5:
			# Spring with stiffness=180, damping=24 (critically damped-ish, snappy)
			var result := CodexThemeScript.spring_step(current, target, 0.0, 180.0, 24.0, delta)
			_ledger_values[key] = result.x
			var label: Label = _ledger_labels.get(key, null) as Label
			if label != null and is_instance_valid(label):
				label.text = "%s %d" % [str(_short_name(key)), roundi(_ledger_values[key])]


## Spring-animate BuildingInspector panel scale (entrance/exit).
func _animate_building_panel(delta: float) -> void:
	if _building_panel == null or not is_instance_valid(_building_panel):
		return

	var target_scale: float = 1.0 if _building_panel_target_visible else 0.0
	if CodexThemeScript.use_reduced_motion():
		# Accessibility: jump to the final scale/visibility, skip the spring.
		_building_panel_scale = target_scale
		_building_panel_scale_vel = 0.0
		_building_panel.scale = Vector2(target_scale, target_scale)
		_building_panel.visible = _building_panel_target_visible
		return
	if abs(_building_panel_scale - target_scale) > 0.01:
		var result := CodexThemeScript.spring_step(_building_panel_scale, target_scale, _building_panel_scale_vel, 220.0, 28.0, delta)
		_building_panel_scale = result.x
		_building_panel_scale_vel = result.y
		_building_panel.scale = Vector2(_building_panel_scale, _building_panel_scale)
		_building_panel.visible = _building_panel_scale > 0.01
	else:
		_building_panel_scale = target_scale
		_building_panel_scale_vel = 0.0
		_building_panel.scale = Vector2(target_scale, target_scale)
		_building_panel.visible = _building_panel_target_visible


## Spring-animate the compact reclassification line (same spring/timings as the
## building inspector so the two panels read as one system).
func _animate_unit_upgrade_panel(delta: float) -> void:
	if _unit_upgrade_panel == null or not is_instance_valid(_unit_upgrade_panel):
		return
	var target_scale: float = 1.0 if _unit_upgrade_panel_target_visible else 0.0
	if CodexThemeScript.use_reduced_motion():
		_unit_upgrade_panel_scale = target_scale
		_unit_upgrade_panel_scale_vel = 0.0
		_unit_upgrade_panel.scale = Vector2(target_scale, target_scale)
		_unit_upgrade_panel.visible = _unit_upgrade_panel_target_visible
		return
	if abs(_unit_upgrade_panel_scale - target_scale) > 0.01:
		var result := CodexThemeScript.spring_step(_unit_upgrade_panel_scale, target_scale, _unit_upgrade_panel_scale_vel, 220.0, 28.0, delta)
		_unit_upgrade_panel_scale = result.x
		_unit_upgrade_panel_scale_vel = result.y
		_unit_upgrade_panel.scale = Vector2(_unit_upgrade_panel_scale, _unit_upgrade_panel_scale)
		_unit_upgrade_panel.visible = _unit_upgrade_panel_scale > 0.01
	else:
		_unit_upgrade_panel_scale = target_scale
		_unit_upgrade_panel_scale_vel = 0.0
		_unit_upgrade_panel.scale = Vector2(target_scale, target_scale)
		_unit_upgrade_panel.visible = _unit_upgrade_panel_target_visible


## Process staggered toast queue.
func _process_toast_queue(delta: float) -> void:
	if _toast_box == null or not is_instance_valid(_toast_box):
		return

	# Spawn pending toasts with stagger
	_toast_spawn_timer -= delta
	while _toast_queue.size() > 0 and _toast_spawn_timer <= 0.0:
		var toast_data: Dictionary = _toast_queue.pop_front()
		_spawn_toast(toast_data.message, toast_data.color)
		_toast_spawn_timer = 0.08  # 80ms stagger between toasts

	# Clean up faded toasts (handled by tween in push_toast)


## Throttle-friendly: map.gd calls this on resource/pending signals.
func set_resources(resources: Dictionary, pending: int) -> void:
	var short_names := {
		"paperwork": "PAPR", "stamps": "STMP", "approvals": "APRV",
		"patience": "PATI", "reality_integrity": "REAL",
	}
	for key in short_names.keys():
		var value: float = float(resources.get(key, 0.0))
		_ledger_targets[key] = value
		# Immediate snap for large jumps (>50), spring for small deltas
		if abs(_ledger_values[key] - value) > 50.0:
			_ledger_values[key] = value
			var label: Label = _ledger_labels.get(key, null) as Label
			if label != null and is_instance_valid(label):
				label.text = "%s %d" % [str(short_names[key]), roundi(value)]
	var pending_label: Label = _ledger_labels.get("pending", null) as Label
	if pending_label != null:
		_ledger_targets["pending"] = float(pending)
		if abs(_ledger_values["pending"] - pending) > 10:
			_ledger_values["pending"] = float(pending)
			pending_label.text = "PEND %d" % pending


func push_toast(message: String, color: Variant = null) -> void:
	if _toast_box == null or not is_instance_valid(_toast_box) or message.is_empty():
		return

	# Queue for staggered spawn
	var toast_color: Color = color if color != null else CodexThemeScript.get_token("stamp_red")
	_toast_queue.append({"message": message, "color": toast_color})

	# Bound the pending burst. The visible cap must be enforced at spawn time:
	# counting children here sees an empty box for a same-frame burst.
	while _toast_queue.size() > MAX_QUEUED_TOASTS:
		_toast_queue.pop_front()


func _spawn_toast(message: String, color: Color) -> void:
	if _toast_box == null or not is_instance_valid(_toast_box):
		return
	# Enforce the visible cap where nodes are actually added: keep at most 3
	# children before adding, so the resulting count never exceeds 4.
	while _toast_box.get_child_count() >= MAX_VISIBLE_TOASTS - 1:
		var oldest: Node = _toast_box.get_child(0)
		_toast_box.remove_child(oldest)
		oldest.queue_free()

	var label := Label.new()
	label.text = message
	label.autowrap_mode = 3
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", color)
	_toast_box.add_child(label)

	if CodexThemeScript.use_reduced_motion():
		# Accessibility: final visible state immediately, no slide/fade tween.
		label.modulate = Color(color.r, color.g, color.b, 1.0)
		label.position.y = 0.0
		# Still expire on the same 2.4s hold + 0.9s fade schedule, without motion.
		get_tree().create_timer(3.3).timeout.connect(label.queue_free)
		return

	# Start invisible, spring in
	label.modulate = Color(color.r, color.g, color.b, 0.0)

	# Spring entrance (opacity + slight vertical slide)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "modulate:a", 1.0, 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SPRING)
	tween.tween_property(label, "position:y", -4.0, 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SPRING).from(4.0)

	# Hold then fade out
	tween.tween_interval(2.4)
	tween.tween_property(label, "modulate:a", 0.0, 0.9).set_ease(Tween.EASE_IN)
	tween.tween_callback(label.queue_free)


func setup(faction: Dictionary) -> void:
	var name_text: String = str(faction.get("name", "Unidentified Bureaucracy"))
	var epithet: String = str(faction.get("epithet", ""))
	var motto: String = str(faction.get("motto", "No statement on file."))
	_faction_name.text = name_text + (" — " + epithet if not epithet.is_empty() else "")
	_faction_motto.text = "\"%s\"" % motto
	_faction_flavor.text = "Directive 4: select a unit or building to initiate a review. Review pending."
	show_unit({})
	show_building({})
	show_unit_upgrade({})


func show_unit(info: Dictionary) -> void:
	if info.is_empty():
		_unit_name.text = "No unit selected"
		_unit_role.text = "Role: n/a — requisition form not submitted"
		_unit_stats.text = "HP – | ATK – | DEF – | MOVE –"
		_unit_lore.text = "Nothing is selected. This is legally equivalent to selecting nothing."
		return

	_unit_name.text = str(info.get("name", "Unnamed Employee"))
	_unit_role.text = "Role: %s   |   ID: %s" % [str(info.get("role", "unknown")), str(info.get("id", "?"))]
	var raw_stats: Variant = info.get("stats", null)
	var stats: Dictionary = {}
	if typeof(raw_stats) == TYPE_DICTIONARY:
		stats = raw_stats as Dictionary
	_unit_stats.text = "HP %s | ATK %s | DEF %s | MOVE %s | UPKEEP %s | HEADCOUNT %s" % [
		_format_stat(stats, "hp"), _format_stat(stats, "attack"),
		_format_stat(stats, "defense"), _format_stat(stats, "move"),
		_format_stat(stats, "upkeep"), _format_stat(stats, "headcount"),
	]
	var lore: String = str(info.get("lore", "")).strip_edges()
	if lore.length() > 220:
		lore = lore.substr(0, 217) + "..."
	_unit_lore.text = lore if not lore.is_empty() else "No lore on file. Filed under: nothing."


## Building inspector (contract v3). Empty dictionary hides the panel; a filled
## one shows rank n/5 plus the next upgrade's name, cost, ability and blurb.
func show_building(info: Dictionary) -> void:
	if _building_panel == null or not is_instance_valid(_building_panel):
		return
	if info.is_empty():
		_building_panel_target_visible = false
		return

	_building_panel_target_visible = true

	var name_text: String = str(info.get("name", "Building"))
	var level: int = maxi(0, int(info.get("level", 0)))
	_set_building_text("name", name_text)
	_set_building_text("level", "RANK %d/5" % level)

	var next_up: Dictionary = {}
	var raw_next: Variant = info.get("next_upgrade", null)
	if typeof(raw_next) == TYPE_DICTIONARY:
		next_up = raw_next as Dictionary
	if next_up.is_empty():
		_set_building_text("next", "NEXT: maximum rank filed")
		_set_building_text("cost", "COST: —")
		_set_building_text("ability", "ABILITY: —")
		_set_building_text("description", "All authorized upgrades are exhausted. Please stop improving things.")
		return

	var ability: Dictionary = {}
	var raw_ability: Variant = next_up.get("ability", null)
	if typeof(raw_ability) == TYPE_DICTIONARY:
		ability = raw_ability as Dictionary
	var ability_name: String = str(ability.get("name", "unnamed directive"))
	var description: String = str(ability.get("description", "")).strip_edges()

	_set_building_text("next", "NEXT: %s" % str(next_up.get("name", str(next_up.get("id", "upgrade")))))
	_set_building_text("cost", "COST: %s" % _format_cost(next_up.get("cost", {})))
	_set_building_text("ability", "ABILITY: %s" % ability_name)
	_set_building_text("description", description if not description.is_empty() else "No description on file.")


func _set_building_text(key: String, text: String) -> void:
	var label: Label = _building_labels.get(key, null) as Label
	if label != null and is_instance_valid(label):
		label.text = text


## Unit reclassification inspector (contract v4). Pure presentation: map.gd
## supplies the role track, rank, next upgrade name and effective cost. An
## empty dictionary hides the line on deselection / faction swap.
func show_unit_upgrade(info: Dictionary) -> void:
	if _unit_upgrade_panel == null or not is_instance_valid(_unit_upgrade_panel):
		return
	if info.is_empty():
		_unit_upgrade_panel_target_visible = false
		return
	_unit_upgrade_panel_target_visible = true
	var track: String = str(info.get("role_track", "unknown")).to_upper()
	var level: int = maxi(0, int(info.get("level", 0)))
	var line: String = "UNIT RECLASSIFICATION | TRACK %s R%d/5" % [track, level]
	var next_up: Dictionary = {}
	var raw_next: Variant = info.get("next_upgrade", null)
	if typeof(raw_next) == TYPE_DICTIONARY:
		next_up = raw_next as Dictionary
	if next_up.is_empty():
		line += " | NEXT: maximum rank filed | COST: —"
	else:
		var ability: Dictionary = {}
		var raw_ability: Variant = next_up.get("ability", null)
		if typeof(raw_ability) == TYPE_DICTIONARY:
			ability = raw_ability as Dictionary
		var ability_name: String = str(ability.get("name", "unnamed directive"))
		var up_name: String = str(next_up.get("name", str(next_up.get("id", "reclassification"))))
		line += " | NEXT: %s (%s) | COST: %s" % [
			up_name, ability_name, _format_cost(next_up.get("cost", {})),
		]
	if _unit_upgrade_line != null and is_instance_valid(_unit_upgrade_line):
		_unit_upgrade_line.text = line


func _format_cost(cost: Variant) -> String:
	if typeof(cost) != TYPE_DICTIONARY:
		return "—"
	var values: Dictionary = cost as Dictionary
	if values.is_empty():
		return "—"
	var parts: Array[String] = []
	for key in values.keys():
		parts.append("%s %s" % [str(key), str(values[key])])
	return ", ".join(parts)


func set_status(message: String) -> void:
	_faction_flavor.text = message


func _format_stat(stats: Dictionary, key: String) -> String:
	var value: Variant = stats.get(key, null)
	if value == null:
		return "–"
	return str(value)


func _short_name(key: String) -> String:
	match key:
		"paperwork": return "PAPR"
		"stamps": return "STMP"
		"approvals": return "APRV"
		"patience": return "PATI"
		"reality_integrity": return "REAL"
		"pending": return "PEND"
		_: return key.to_upper().substr(0, 4)