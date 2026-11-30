## sim_clock.gd — fixed-step deterministic simulation clock.
##
## Real time flows continuously; rendering is decoupled from simulation. One
## tick is 100 ms (10 Hz). The accumulator absorbs variable frame delta and
## emits whole ticks only, so every consumer sees the same integer sequence.
## A per-frame step cap prevents a "spiral of death" after a long stall.
##
## Usage:
##   const SimClock = preload("res://sim/sim_clock.gd")
##   var clock: Node = SimClock.new()
##   add_child(clock)
##   clock.tick.connect(_on_tick)
##   clock.start()

extends Node

signal tick(tick_number: int)

const TICK_RATE_HZ: float = 10.0
const TICK_DELTA: float = 0.1
const MAX_STEPS_PER_FRAME: int = 10

var is_running: bool = false

var _accumulator: float = 0.0
var _tick_number: int = 0
var _speed: float = 1.0


func _ready() -> void:
	# Defining _physics_process is enough in Godot 4, but requesting it
	# explicitly makes the intent robust across node setups.
	set_physics_process(true)


## Begin (or resume) ticking. Does not reset the tick counter.
func start() -> void:
	is_running = true
	_accumulator = 0.0


## Pause ticking. This is an RTS order pause, never a turn structure.
func stop() -> void:
	is_running = false
	_accumulator = 0.0


## 1.0 = real time, 0.0 = frozen while still "running", 2.0 = double speed.
func set_speed(multiplier: float) -> void:
	_speed = maxf(multiplier, 0.0)


func get_speed() -> float:
	return _speed


func get_tick_number() -> int:
	return _tick_number


func reset() -> void:
	_tick_number = 0
	_accumulator = 0.0


func _physics_process(delta: float) -> void:
	if not is_running or _speed <= 0.0:
		return

	_accumulator += delta * _speed
	var steps: int = 0
	while _accumulator >= TICK_DELTA and steps < MAX_STEPS_PER_FRAME:
		_accumulator -= TICK_DELTA
		_tick_number += 1
		steps += 1
		tick.emit(_tick_number)

	# Discard unsimulatable backlog instead of fast-forwarding forever.
	if _accumulator > TICK_DELTA * float(MAX_STEPS_PER_FRAME):
		_accumulator = TICK_DELTA
