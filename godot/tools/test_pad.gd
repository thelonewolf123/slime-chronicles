extends Node
# Controller-only play (2026-12-09 player report): every menu must work with a
# gamepad alone (A accept, B back, D-pad move), the knowledge panel must be
# reachable without the N key, and items at Ethan's feet must show which
# button picks them up / drops them.
var G; var main; var hud; var fails := 0
func f(n: int) -> void:
	for i in n: await get_tree().process_frame
func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1
func pad(btn: int) -> void:
	var e := InputEventJoypadButton.new(); e.button_index = btn; e.pressed = true; e.pressure = 1.0
	Input.parse_input_event(e); await f(3)
	var r := InputEventJoypadButton.new(); r.button_index = btn; r.pressed = false
	Input.parse_input_event(r); await f(3)
func focused() -> String:
	var c := get_viewport().gui_get_focus_owner()
	return (c as Button).text if c is Button else str(c)
## The pick-up prompt follows the sim (items appear on its next step), so
## wait up to ~1 s for it instead of a fixed handful of frames.
func hint_shows(text: String) -> void:
	for i in 60:
		if hints().contains(text):
			return
		await f(1)


func hints() -> String:
	var out := []
	for row in hud._actions_box.get_children():
		var bits := []
		for n in row.find_children("*", "Label", true, false): bits.append(n.text)
		out.append(" ".join(bits))
	return " | ".join(out) if hud._actions.visible else ""

func _wipe(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null: return
	for sub in d.get_directories(): _wipe(path + "/" + sub); d.remove(sub)
	for file in d.get_files(): d.remove(file)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	G = get_tree().root.get_node("Game")
	G.use_test_save_root("test_pad")
	_wipe("user://test_saves/test_pad")
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(30)

	# --- A: title screen on the pad ------------------------------------------
	check(main.menus.is_open() and focused() == "New Game", "A title has pad focus on New Game (%s)" % focused())
	await pad(JOY_BUTTON_DPAD_DOWN)
	var second := focused()
	await pad(JOY_BUTTON_DPAD_UP)
	check(second != "New Game" and focused() == "New Game", "A D-pad moves through the title buttons")
	await pad(JOY_BUTTON_A)
	await f(20)
	check(not main.menus.is_open(), "A pad A starts a new game")
	check(Inputs.mode == "gamepad", "A input mode switched to gamepad")
	for i in 900:
		if main.dialogue.is_open(): break
		await f(1)
	var n := 0
	while main.dialogue.is_open() and n < 120:
		await pad(JOY_BUTTON_A); await f(4); n += 1
	check(not main.dialogue.is_open(), "A pad A advances the whole Prologue (%d presses)" % n)
	await f(30)
	while main.dialogue.is_open():
		await pad(JOY_BUTTON_A); await f(4)

	# --- B: pause, knowledge, settings on the pad ----------------------------
	var K = get_tree().get_first_node_in_group("knowledge_panel")
	check(K != null, "B knowledge panel exists")
	await pad(JOY_BUTTON_START)
	check(main.menus._vis(main.menus._pause) and get_tree().paused and focused() == "Resume", "B Start opens pause with focus on Resume")
	await pad(JOY_BUTTON_DPAD_DOWN); await pad(JOY_BUTTON_DPAD_DOWN)
	check(focused() == "Knowledge", "B pause lists Knowledge (%s)" % focused())
	await pad(JOY_BUTTON_A); await f(6)
	check(K.is_open(), "B pad A opens the knowledge panel")
	var kf: Control = get_viewport().gui_get_focus_owner()
	check(kf == null or K._root.is_ancestor_of(kf), "B knowledge panel keeps focus inside it")
	await pad(JOY_BUTTON_B); await f(4)
	check(not K.is_open() and not get_tree().paused, "B pad B closes knowledge and resumes")
	await pad(JOY_BUTTON_START)
	for i in 3: await pad(JOY_BUTTON_DPAD_DOWN)
	check(focused() == "Settings", "B D-pad reaches Settings (%s)" % focused())
	await pad(JOY_BUTTON_A); await f(4)
	check(main.menus._vis(main.menus._settings_panel), "B pad A opens Settings")
	var sf: Control = get_viewport().gui_get_focus_owner()
	check(sf != null and main.menus._settings_panel.is_ancestor_of(sf), "B Settings has pad focus (%s)" % sf)
	if sf is HSlider:
		var before: float = sf.value
		await pad(JOY_BUTTON_DPAD_RIGHT)
		check(sf.value != before, "B D-pad right changes the focused slider")
	await pad(JOY_BUTTON_B); await f(4)
	check(main.menus._vis(main.menus._pause), "B pad B walks back to pause")
	await pad(JOY_BUTTON_B); await f(4)
	check(not main.menus.is_open() and not get_tree().paused, "B pad B resumes play")

	# --- C: pickup / drop button hints ----------------------------------------
	hud = main.hud
	main.player.input_locked = false
	var p: Vector3 = main.player.global_position
	await f(10)
	check(hints() == "", "C no hint with nothing nearby (%s)" % hints())
	var fwd: Vector3 = -main.player.global_transform.basis.z; fwd.y = 0; fwd = fwd.normalized()
	# The same path as absorbing deadwood: firewood drops beside him.
	G.add_resources({"firewood": 4}, main.player.global_position)
	await hint_shows("Pick up Firewood")
	check(hints().contains("D-Pad Down") and hints().contains("Pick up Firewood ×4"), "C firewood at his feet: %s" % hints())
	var until: float = hud._resources_until
	await pad(JOY_BUTTON_DPAD_DOWN); await f(10)
	check(not Items.stacks_in(Sim.world, Items.player_carry(Sim.world)).is_empty(), "C D-pad Down picks it up")
	check(hints().contains("D-Pad Left") and hints().contains("Drop Firewood"), "C carrying shows the drop button: %s" % hints())
	check(hud._resources_until > until, "C picking up pops the stores panel briefly")
	await pad(JOY_BUTTON_DPAD_LEFT); await f(10)
	check(Items.stacks_in(Sim.world, Items.player_carry(Sim.world)).is_empty(), "C D-pad Left drops it")
	await hint_shows("Pick up Firewood")
	check(hints().contains("Pick up Firewood"), "C dropped firewood offers pick-up again: %s" % hints())
	main.player.teleport(p + Vector3(30, 1, 30)); await f(15)
	check(hints() == "", "C hint goes away when he walks off (%s)" % hints())

	# --- D: the stores panel hides itself --------------------------------------
	hud._resources_until = 0.0
	Sim.world.flags["settlement"] = Sim.world.flags.get("settlement", {})
	await f(5)
	check(not hud._resources_panel.visible, "D stores panel hidden during normal play")
	hud.peek_resources(); await f(5)
	check(hud._resources_panel.visible, "D stores panel shows after a change")

	print("RESULT fails=%d" % fails)
	get_tree().quit(1 if fails > 0 else 0)
