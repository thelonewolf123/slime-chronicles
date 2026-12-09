extends Node
# Aqua Bolt regressions (2026-12-09 player report):
#  A. Free aim with the default downward-looking camera: the bolt must fly in a
#     straight, level line (it used to dive into the ground ~2 m ahead).
#  B. Wolves shot from beyond their 18 m sight range must keep hunting and die;
#     they used to give up, walk home and heal to full mid-fight.
var G; var main; var kills := 0; var fails := 0
func f(n: int) -> void:
	for i in n: await get_tree().physics_frame
func tap(a: String) -> void:
	Input.action_press(a); await f(2); Input.action_release(a); await f(2)
func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1
func newest_bolt() -> Node3D:
	for c in get_tree().current_scene.get_children():
		if c is Area3D and c.get("direction") != null and c.get("owner_node") == main.player:
			return c
	return null
## A spot in open ground with a clear, roughly level 36 m line towards -Z
## (the meadow is dotted with trees and rocks).
func clear_spot(centre: Vector3) -> Vector3:
	await f(1)
	var space = main.get_world_3d().direct_space_state
	for r in range(0, 200, 8):
		for k in 12:
			var a := k * TAU / 12.0
			var x := centre.x + cos(a) * r; var z := centre.z + sin(a) * r
			var p := Vector3(x, main.world.height_at(x, z), z)
			var ok := true
			for dz in [0.0, 4.0, 8.0]:
				for dx in [-1.0, 0.0, 1.0, 3.0, 6.0, 7.0]:
					var a0 := p + Vector3(dx, 0.6, -dz)
					var a1 := p + Vector3(dx, 0.6, -36.0)
					var q := PhysicsRayQueryParameters3D.create(a0, a1, 1)
					if not space.intersect_ray(q).is_empty(): ok = false
			var far_h: float = main.world.height_at(x, z - 30.0)
			if ok and absf(far_h - p.y) < 1.5:
				return p
	return centre

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	G = get_tree().root.get_node("Game"); var E = get_tree().root.get_node("Events")
	G.use_test_save_root("test_aquabolt")
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(20)
	main.menus._start(true)
	E.enemy_killed.connect(func(_k, _p): kills += 1)
	for i in 600:
		if main.dialogue.is_open(): break
		await f(1)
	while main.dialogue.is_open(): await tap("advance"); await f(4)
	main.story.set_process(false); main.story.set_physics_process(false)
	G.state.mana_max = 400; G.state.hp_max = 4000; G.state.hp = 4000; G.unlock_skill("water_bolt"); G.state.skills.erase("tendril_lash")  # the legacy ranged attack only fires without the lash

	# --- A: straight, level flight -------------------------------------------
	var base: Vector3 = await clear_spot(main.world.place_position("meadow"))
	main.player.teleport(base + Vector3(0, 1, 0))
	await f(30)
	main.rig.lock_target = null
	main.rig.pitch = -0.35            # the default third-person view, looking down
	main.rig.yaw = 0.0
	await f(5)
	await tap("attack")
	var bolt := newest_bolt()
	check(bolt != null, "A bolt spawned")
	if bolt != null:
		var p0 := bolt.global_position
		var d0: Vector3 = bolt.direction
		var max_off := 0.0
		var travelled := 0.0
		for i in 40:
			await f(1)
			if not is_instance_valid(bolt): break
			var v := bolt.global_position - p0
			travelled = v.length()
			max_off = maxf(max_off, (v - d0 * v.dot(d0)).length())
		check(absf(d0.y) < 0.05, "A level flight (dir.y=%.3f)" % d0.y)
		check(max_off < 0.01, "A straight line (max deviation %.4f m)" % max_off)
		check(travelled > 8.0, "A bolt carries (travelled %.1f m before impact/expiry)" % travelled)

	# --- B: wolves shot from 30 m die ------------------------------------------
	var wolves := []
	for i in 3:
		var e = Enemy.new(); e.configure("thornhound")
		var hx := base.x + i * 3.0; var hz := base.z - 30.0
		e.home = Vector3(hx, main.world.height_at(hx, hz), hz)
		main.add_child(e); e.global_position = e.home + Vector3(0, 0.5, 0); wolves.append(e)
	main.player.teleport(base + Vector3(0, main.world.height_at(base.x, base.z) - base.y + 1, 0))
	await f(20)
	kills = 0
	var healed := false
	for t in 1200:
		G.state.mana = G.state.mana_max
		var alive = wolves.filter(func(w): return is_instance_valid(w) and w.hp > 0)
		if alive.is_empty(): break
		for w in alive:
			if w.hp > 0 and w.hp < w.max_hp and w.get("_state") == 10 and w.hp >= w.max_hp - 0.01:
				healed = true
		var tgt = alive[0]
		var to: Vector3 = tgt.global_position - main.player.global_position
		main.rig.yaw = atan2(-to.x, -to.z)
		main.rig.pitch = atan2(to.y + 0.6, Vector2(to.x, to.z).length()) - 0.02
		main.player.get_node("Body").rotation.y = main.rig.yaw
		await tap("attack")
	check(kills == 3, "B all three wolves killed from range (kills=%d)" % kills)

	# --- C: a wounded wolf that breaks off must not heal while you are near ----
	var w = Enemy.new(); w.configure("thornhound")
	var wx := base.x + 4.0; var wz := base.z - 30.0
	w.home = Vector3(wx, main.world.height_at(wx, wz), wz)
	main.add_child(w)
	w.global_position = Vector3(wx, main.world.height_at(wx, wz + 12.0) + 0.5, wz + 12.0)
	await f(10)
	w.take_hit(40.0, "water", main.player.global_position)
	var hp_after: float = w.hp
	w._set_state(Enemy.State.RETURN)
	await f(120)
	check(is_instance_valid(w) and w.hp <= hp_after + 0.01, "C no regen on the way home (%.2f -> %.2f of %.0f, state %d)" % [hp_after, w.hp if is_instance_valid(w) else -1.0, w.max_hp, w._state])
	await tap("attack")
	print("RESULT fails=%d" % fails)
	get_tree().quit(1 if fails > 0 else 0)
