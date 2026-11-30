extends Control
## Full-rect construction / loading overlay. Pure presentation: it never calls
## into the sim and is safe to instantiate and call before it enters the tree.
## All messages are original bureaucratic-satire fiction.

const CodexThemeScript = preload("res://theme/codex_theme.gd")

const MESSAGES: Array[String] = [
	"Sorting the forms by emotional weight...",
	"Asking the meeting for permission to continue...",
	"Locating Tuesday...",
	"Filing this loading screen in triplicate...",
	"Waiting for a signature from a committee that has adjourned...",
	"Confirming that the confirmation was confirmed...",
]

const DEFAULT_STATUS: String = "STATUS: Sorting the forms by emotional weight..."
const DEFAULT_TIP: String = "TIP: A stamped form is a form that has been stamped."

var _message_index: int = 0
var _pulse_tween: Tween = null
var _wired: bool = false


func _ready() -> void:
	CodexThemeScript.apply(self)
	_wire()


func setup() -> void:
	CodexThemeScript.apply(self)
	visible = true
	_message_index = 0
	set_status(DEFAULT_STATUS)
	set_tip(DEFAULT_TIP)
	set_progress(0.0)
	_wire()
	var timer: Timer = _timer_node()
	# Godot refuses Timer.start() before the Timer is in the SceneTree. setup()
	# is explicitly allowed pre-tree; _ready()/_wire() starts it when we land.
	if timer != null and is_inside_tree():
		timer.start()


## Progress in 0..1. Anything else is clamped; nothing else is assumed.
func set_progress(value: float) -> void:
	var bar: ProgressBar = _bar_node()
	if bar == null:
		return
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.step = 0.01
	bar.value = clampf(value, 0.0, 1.0)


func set_status(text: String) -> void:
	var label: Label = _status_node()
	if label != null:
		label.text = text


func set_tip(text: String) -> void:
	var label: Label = _tip_node()
	if label != null:
		label.text = text


func finish() -> void:
	visible = false
	var timer: Timer = _timer_node()
	if timer != null:
		timer.stop()
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	_pulse_tween = null
	# Allow a later setup() to re-wire the timer and restart the pulse.
	_wired = false
	set_progress(1.0)


## -------------------------------------------------------------------------
## Presentation wiring
## -------------------------------------------------------------------------

func _wire() -> void:
	if _wired or not is_inside_tree():
		return
	_wired = true
	var timer: Timer = _timer_node()
	if timer != null and not timer.timeout.is_connected(_on_message_timer):
		timer.timeout.connect(_on_message_timer)
	# The connection test was always false after connecting; start the timer
	# unless it is already running (setup() may have started it pre-tree).
	if timer != null and not timer.is_running():
		timer.start()
	_start_pulse()


func _start_pulse() -> void:
	if CodexThemeScript.use_reduced_motion():
		return
	var bar: ProgressBar = _bar_node()
	if bar == null or not is_inside_tree():
		return
	if _pulse_tween != null and _pulse_tween.is_valid():
		return
	_pulse_tween = create_tween()
	_pulse_tween.set_loops()
	_pulse_tween.tween_property(bar, "self_modulate", Color(1.0, 1.0, 1.0, 0.78), 1.1).set_ease(Tween.EASE_IN_OUT)
	_pulse_tween.tween_property(bar, "self_modulate", Color(1.0, 1.0, 1.0, 1.0), 1.1).set_ease(Tween.EASE_IN_OUT)


func _on_message_timer() -> void:
	if MESSAGES.is_empty():
		return
	_message_index = (_message_index + 1) % MESSAGES.size()
	set_status("STATUS: " + MESSAGES[_message_index])


## -------------------------------------------------------------------------
## Node lookups (no @onready: setup() may run before the node is in the tree)
## -------------------------------------------------------------------------

func _bar_node() -> ProgressBar:
	return get_node_or_null("Panel/Content/Bar") as ProgressBar


func _status_node() -> Label:
	return get_node_or_null("Panel/Content/Status") as Label


func _tip_node() -> Label:
	return get_node_or_null("Panel/Content/Tip") as Label


func _timer_node() -> Timer:
	return get_node_or_null("MessageTimer") as Timer
