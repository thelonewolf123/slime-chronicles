extends Node

## Headless checks for the M2 citizen presentation (CitizenWorldView): a view
## in the tree must never change the simulation, and it must create one body
## per present citizen.

var failures: int = 0


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("T PASS %s" % name)
	else:
		failures += 1
		print("T FAIL %s: %s" % [name, detail])


func setup_world(seed_value: int) -> void:
	SimSetup.install()
	Sim.new_world(seed_value)
	SimSetup.prepare_world()
	Sim.execute(SimCommand.new("found_settlement", {"pos": [0.0, 0.0, 0.0]}, 0))


func _ready() -> void:
	# World A: simulation only.
	setup_world(21)
	Sim.step(2 * Sim.world.clock.ticks_per_day)
	var hash_a := Sim.world.state_hash()

	# World B: same seed and steps, with a live view syncing between chunks.
	setup_world(21)
	var view := CitizenWorldView.new()
	view.name = "Citizens"
	add_child(view)

	var remaining := 2 * Sim.world.clock.ticks_per_day
	while remaining > 0:
		var chunk := mini(450, remaining)
		Sim.step(chunk)
		remaining -= chunk
		await get_tree().process_frame
		await get_tree().process_frame

	var hash_b := Sim.world.state_hash()
	check("views_do_not_change_sim", hash_a == hash_b, "%s != %s" % [hash_a, hash_b])

	var present := CitizenSystem.present(Sim.world).size()
	check(
		"bodies_created",
		view.body_count() == present and view.body_count() >= 1,
		"bodies=%d present=%d" % [view.body_count(), present]
	)

	print("T done failures=%d" % failures)
	get_tree().quit(1 if failures > 0 else 0)
