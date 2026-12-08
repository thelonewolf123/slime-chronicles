extends Node

## Headless checks for the fixed-tick simulation core (Sim, SimWorld, SimClock, SimRng).

var failures: int = 0


class NoiseSystem extends SimSystem:
	func tick(world: SimWorld) -> void:
		var r: float = world.rng("noise").randf()
		var s: Dictionary = world.store("noise")
		s[world.clock.tick % 16] = {"v": r, "roll": SimRng.roll(world.world_seed, 1, 7, world.clock.tick)}
		if world.clock.tick % 37 == 0:
			world.emit("noise_spike", {"v": r})


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("T PASS %s" % name)
	else:
		failures += 1
		print("T FAIL %s: %s" % [name, detail])


func run_hash(seed_value: int, ticks: int) -> String:
	Sim.clear_systems()
	Sim.register_system(NoiseSystem.new())
	Sim.new_world(seed_value)
	Sim.step(ticks)
	return Sim.world.state_hash()


func check_determinism() -> void:
	var a: String = run_hash(42, 10000)
	var b: String = run_hash(42, 10000)
	check("determinism_same_seed", a == b, "hashes differ: %s vs %s" % [a, b])
	var c: String = run_hash(43, 10000)
	check("determinism_diff_seed", a != c, "seed 42 and 43 produced the same hash %s" % a)


func check_save_continuity() -> void:
	var reference: String = run_hash(42, 10000)
	Sim.clear_systems()
	Sim.register_system(NoiseSystem.new())
	Sim.new_world(42)
	Sim.step(5000)
	var data: Dictionary = JSON.parse_string(JSON.stringify(Sim.save_data()))
	Sim.load_world(data)
	Sim.step(5000)
	var after: String = Sim.world.state_hash()
	check("save_midrun_continuity", after == reference, "reference=%s after_load=%s" % [reference, after])


func check_events() -> void:
	var counts: Dictionary = {"spikes": 0}
	var handler := func(event: Dictionary) -> void:
		if str(event.get("type", "")) == "noise_spike":
			counts.spikes += 1
	Sim.sim_event.connect(handler)
	run_hash(1, 370)
	Sim.sim_event.disconnect(handler)
	check("events_emitted", int(counts.spikes) == 10, "expected 10 noise_spike events, got %d" % int(counts.spikes))


func check_commands() -> void:
	Sim.clear_systems()
	Sim.registry.register(
		"set_flag",
		func(_w: SimWorld, c: SimCommand) -> String:
			return "" if str(c.args.get("name", "")) != "" else "name required",
		func(w: SimWorld, c: SimCommand) -> void:
			w.flags[str(c.args.name)] = true
	)
	Sim.new_world(5)
	var counts: Dictionary = {"rejected": 0}
	var handler := func(_cmd: SimCommand, _reason: String) -> void:
		counts.rejected += 1
	Sim.command_rejected.connect(handler)
	Sim.submit(SimCommand.new("set_flag", {"name": "dam_broken"}))
	Sim.submit(SimCommand.new("set_flag", {}))
	Sim.submit(SimCommand.new("no_such_command"))
	Sim.step(1)
	Sim.command_rejected.disconnect(handler)
	var flag_set: bool = Sim.world.flags.get("dam_broken") == true
	var rejected: int = int(counts.rejected)
	check("commands_validated", flag_set and rejected == 2, "dam_broken=%s rejected=%d (expected true, 2)" % [str(flag_set), rejected])


func check_clock_hours() -> void:
	Sim.clear_systems()
	Sim.new_world(1)
	Sim.world.clock.set_hour(9.0)
	Sim.step(450)
	check("clock_hours", Sim.world.clock.hour() == 10, "expected hour 10, got %d" % Sim.world.clock.hour())


func check_rng_roundtrip() -> void:
	var a := SimRng.new(99)
	a.randf()
	a.randf()
	var b := SimRng.from_dict(JSON.parse_string(JSON.stringify(a.to_dict())))
	var next_a: float = a.randf()
	var next_b: float = b.randf()
	check("rng_state_roundtrip", next_a == next_b, "restored stream diverged: %f vs %f" % [next_a, next_b])


func _ready() -> void:
	check_determinism()
	check_save_continuity()
	check_events()
	check_commands()
	check_clock_hours()
	check_rng_roundtrip()
	print("T done failures=%d" % failures)
	get_tree().quit(1 if failures > 0 else 0)
