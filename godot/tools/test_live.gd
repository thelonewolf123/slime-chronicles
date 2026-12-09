extends Node

## Windowed live test: boots the real game with a real renderer, plays the
## simulation for 600 frames, writes screenshots + a perf report, then checks
## that save/continue rebuilds the sim at (or past) the saved tick and position.
##
## Run: godot res://tools/test_live.tscn --resolution 1280x720 -- <out_dir>
## The first user arg is the output directory (default "user://test_live").

var failures: int = 0
var G
var main
var out_dir: String = "user://test_live"

const PERF_FRAMES := 600


func f(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func pf(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Press an action so the real controller path sees it, let one physics frame
## consume the press, then release and let the release settle.
func tap_action(action: String) -> void:
	Input.action_press(action)
	await pf(2)
	Input.action_release(action)
	await pf(2)


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("T PASS %s" % name)
	else:
		failures += 1
		print("T FAIL %s: %s" % [name, detail])


func shot(name: String) -> void:
	var img: Image = get_viewport().get_texture().get_image()
	var path: String = out_dir.path_join(name)
	var err: Error = img.save_png(path)
	if err != OK:
		print("T WARN screenshot %s failed: %s" % [path, error_string(err)])
	else:
		print("S screenshot ", path)


## Stockpile totals as a stable, int-normalised dict for JSON comparison.
func _stock_totals(world: SimWorld) -> Dictionary:
	var raw := Items.stockpile_totals(world)
	var out: Dictionary = {}
	var keys: Array = raw.keys()
	keys.sort()
	for key in keys:
		out[str(key)] = int(raw[key])
	return out


func boot() -> void:
	if main:
		main.queue_free()
		await f(5)
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(20)


func measure_perf() -> void:
	var start_ms: int = Time.get_ticks_msec()
	var start_tick: int = Sim.world.clock.tick
	var sum_fps: float = 0.0
	var sum_process: float = 0.0
	var max_process: float = 0.0
	var sum_draw: float = 0.0
	for _i in range(PERF_FRAMES):
		await get_tree().process_frame
		var process_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		sum_fps += Engine.get_frames_per_second()
		sum_process += process_ms
		max_process = maxf(max_process, process_ms)
		sum_draw += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var elapsed_s: float = float(Time.get_ticks_msec() - start_ms) / 1000.0
	var ticks_advanced: int = Sim.world.clock.tick - start_tick
	var allowance: float = maxf(15.0, elapsed_s * 10.0 * 0.25)
	check(
		"sim_realtime",
		ticks_advanced > 0 and absf(float(ticks_advanced) - elapsed_s * 10.0) <= allowance,
		"ticks_advanced=%d expected=%.1f elapsed_s=%.3f" % [ticks_advanced, elapsed_s * 10.0, elapsed_s]
	)
	var report := {
		"avg_fps": sum_fps / float(PERF_FRAMES),
		"avg_process_ms": sum_process / float(PERF_FRAMES),
		"max_process_ms": max_process,
		"avg_draw_calls": sum_draw / float(PERF_FRAMES),
		"static_memory_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"node_count": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"frames": PERF_FRAMES,
		"renderer": RenderingServer.get_video_adapter_name(),
	}
	var report_path: String = out_dir.path_join("perf.json")
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report, "  "))
		file.close()
	print("PERF " + JSON.stringify(report))
	shot("play.png")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0 and args[0] != "":
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)

	G = get_tree().root.get_node("Game")
	G.use_test_save_root("test_live")

	await boot()
	await f(60)
	shot("title.png")

	main.menus._start(true)
	await f(30)
	check("sim_world_created", Sim.world != null and Sim.running, "world=%s running=%s" % [str(Sim.world != null), str(Sim.running)])

	await measure_perf()

	# --- M1 items: stake, spawn, pick up, store, and persist through continue ---
	# A new game opens with the intro dialogue, which locks player input; dismiss
	# it through the real advance action so the carry controller receives input.
	var dismiss_tries := 0
	while dismiss_tries < 60 and bool(Game.player.get("input_locked")):
		await tap_action("advance")
		await f(6)
		dismiss_tries += 1
	if dismiss_tries >= 60 and bool(Game.player.get("input_locked")):
		print("T WARN m1 player still input-locked after %d advance taps" % dismiss_tries)

	var p: Vector3 = Game.player.global_position
	var fwd := -Game.player.global_transform.basis.z
	fwd.y = 0
	fwd = fwd.normalized()

	await tap_action("stake")
	check("m1_stockpile_staked", Items.stockpiles(Sim.world).size() >= 1, "stockpiles=%d" % Items.stockpiles(Sim.world).size())

	var stake_ids := Items.stockpiles(Sim.world)
	var centre := Vector3.ZERO
	if not stake_ids.is_empty():
		var stake_record: Dictionary = Sim.world.store("containers")[stake_ids[0]]
		centre = Items.vec(stake_record.get("pos", []))

	Sim.execute(SimCommand.new("spawn_item", {"def": "log", "count": 2, "pos": Items.arr(p + Vector3(0.6, 0, 0))}, 0))
	Sim.execute(SimCommand.new("spawn_item", {"def": "stone", "count": 7, "pos": Items.arr(p + Vector3(-0.6, 0, 0.3))}, 0))
	await f(10)

	var view := main.get_node_or_null("Items") as ItemWorldView
	check(
		"m1_items_visible",
		view != null and view.item_count_nodes() >= 2,
		"view=%s nodes=%d" % [str(view != null), view.item_count_nodes() if view != null else -1]
	)
	shot("items_ground.png")

	await tap_action("pickup")
	await tap_action("pickup")
	check(
		"m1_carrying",
		Items.stacks_in(Sim.world, Items.player_carry(Sim.world)).size() == 2,
		"carried=%d" % Items.stacks_in(Sim.world, Items.player_carry(Sim.world)).size()
	)

	if Game.player.has_method("teleport"):
		Game.player.teleport(centre + Vector3(0, 1, 0))
	else:
		Game.player.global_position = centre + Vector3(0, 1, 0)
	await pf(2)

	var carried := Items.stacks_in(Sim.world, Items.player_carry(Sim.world))
	for item_id in carried:
		var reason: String = Sim.execute(SimCommand.new("drop", {"item": item_id, "pos": Items.arr(centre)}, -1))
		if reason != "":
			print("T WARN m1 drop %d rejected: %s" % [item_id, reason])
	await f(10)
	check(
		"m1_stored",
		Items.stockpile_total(Sim.world, "log") >= 2 and Items.stockpile_total(Sim.world, "stone") >= 7,
		"log=%d stone=%d" % [Items.stockpile_total(Sim.world, "log"), Items.stockpile_total(Sim.world, "stone")]
	)

	await f(30)
	shot("items_stockpile.png")

	# --- M2 citizens: presentation near the settlement, persist through continue ---
	var settlement := CitizenSystem.settlement_pos(Sim.world)
	if Game.player.has_method("teleport"):
		Game.player.teleport(settlement + Vector3(0, 1, -6))
	else:
		Game.player.global_position = settlement + Vector3(0, 1, -6)
	await f(90)
	var cv = main.get_node_or_null("Citizens")
	check(
		"m2_citizens_visible",
		cv != null and cv.body_count() >= 11,
		"view=%s bodies=%d" % [str(cv != null), cv.body_count() if cv != null else -1]
	)
	shot("citizens.png")
	var saved_citizens: int = CitizenSystem.present(Sim.world).size()

	var stock_before := JSON.stringify(_stock_totals(Sim.world))

	var saved_tick: int = Sim.world.clock.tick
	var saved_pos: Vector3 = Game.player.global_position
	Game.save()
	check("slot_written", Saves.has_slot("main"), "no slot at %s" % Saves.slot_path("main"))

	main.queue_free()
	await f(5)
	Game.reset()
	await boot()
	await f(60)
	main.menus._start(false)
	await f(30)
	check(
		"continue_restores_sim",
		Sim.world != null and Sim.world.clock.tick >= saved_tick,
		"world=%s tick=%s saved_tick=%d" % [str(Sim.world != null), str(Sim.world.clock.tick if Sim.world else -1), saved_tick]
	)
	check(
		"continue_restores_position",
		Game.player.global_position.distance_to(saved_pos) < 2.0,
		"saved=%s now=%s dist=%.3f" % [str(saved_pos), str(Game.player.global_position), Game.player.global_position.distance_to(saved_pos)]
	)
	check(
		"m1_items_persist",
		JSON.stringify(_stock_totals(Sim.world)) == stock_before,
		"before=%s after=%s" % [stock_before, JSON.stringify(_stock_totals(Sim.world))]
	)
	check(
		"m2_citizens_persist",
		CitizenSystem.present(Sim.world).size() == saved_citizens,
		"before=%d after=%d" % [saved_citizens, CitizenSystem.present(Sim.world).size()]
	)
	shot("continued.png")

	print("T done failures=%d" % failures)
	get_tree().quit(1 if failures > 0 else 0)
