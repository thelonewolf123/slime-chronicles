extends Node

## Fixed-tick driver for the authoritative simulation (autoload "Sim").
## The world advances only in whole ticks; presentation reads it and submits commands.

const TICK_SECONDS := 0.1
const MAX_STEPS_PER_FRAME := 8
const MAX_BACKLOG_SECONDS := 2.0

signal ticked(tick: int)
signal sim_event(event: Dictionary)
signal command_rejected(cmd: SimCommand, reason: String)

var world: SimWorld = null
var registry: CommandRegistry = CommandRegistry.new()
var speed: float = 1.0          ## 0 = paused; 1, 2, 4 = fast-forward
var max_steps_per_frame: int = MAX_STEPS_PER_FRAME  ## raised while resting (TimeControl)
var running: bool = false       ## real-time stepping in _process; tests call step() directly

var _systems: Array[SimSystem] = []
var _queue: Array[SimCommand] = []
var _accum: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


## Add a system; it runs in registration order and registers its commands now.
func register_system(system: SimSystem) -> void:
	_systems.append(system)
	system.register_commands(registry)


## Drop every system and every command handler.
func clear_systems() -> void:
	_systems.clear()
	registry = CommandRegistry.new()


func new_world(seed_value: int) -> void:
	world = SimWorld.new(seed_value)
	_queue.clear()
	_accum = 0.0


func load_world(data: Dictionary) -> void:
	world = SimWorld.from_dict(data)
	_queue.clear()
	_accum = 0.0


## Queue a command; it is applied at the start of the next step.
func submit(cmd: SimCommand) -> void:
	_queue.append(cmd)


## The reason cmd cannot run now, or "" when it can.
func validate(cmd: SimCommand) -> String:
	if world == null:
		return "no world"
	return registry.validate(world, cmd)


## Validate and apply cmd right now, in the current tick, for UI actions that
## need an instant answer. Returns "" on success or the reason it was rejected.
func execute(cmd: SimCommand) -> String:
	if world == null:
		return "no world"
	var reason: String = registry.apply(world, cmd)
	if reason != "":
		command_rejected.emit(cmd, reason)
	return reason


## Advance the world by count whole ticks.
func step(count: int = 1) -> void:
	for _i in range(count):
		if world == null:
			return
		var commands: Array[SimCommand] = _queue.duplicate()
		_queue.clear()
		for cmd in commands:
			var reason: String = registry.apply(world, cmd)
			if reason != "":
				command_rejected.emit(cmd, reason)
		for system in _systems:
			if world.clock.tick % system.cadence == 0:
				system.tick(world)
		world.clock.advance()
		var events: Array[Dictionary] = world.outbox.duplicate()
		world.outbox.clear()
		for event in events:
			sim_event.emit(event)
		ticked.emit(world.clock.tick)


func _process(delta: float) -> void:
	if not running or world == null or speed <= 0.0:
		return
	_accum += delta * speed
	var steps := 0
	while _accum >= TICK_SECONDS and steps < max_steps_per_frame:
		step()
		_accum -= TICK_SECONDS
		steps += 1
	# Catch up over the next frames after a hitch, but never carry more than
	# MAX_BACKLOG_SECONDS: drop older time instead of spiralling.
	_accum = minf(_accum, MAX_BACKLOG_SECONDS)


func save_data() -> Dictionary:
	if world == null:
		return {}
	return world.to_dict()
