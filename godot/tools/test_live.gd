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
	shot("continued.png")

	print("T done failures=%d" % failures)
	get_tree().quit(1 if failures > 0 else 0)
