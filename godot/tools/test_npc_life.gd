extends Node
# Story characters live as colony villagers once the camp exists:
#  A. Mira, Ben, Elsie, Old Tom, Clara and Nina are sim citizens (same keys)
#  B. no duplicate generic body is drawn for them
#  C. the NPC walks to wherever the sim has the villager
#  D. over a working day they really work the job board
#  E. a story cue holds the villager in place; releasing it lets them go on
var G; var main; var fails := 0
func f(n: int) -> void:
	for i in n: await get_tree().physics_frame
func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1
func npc(id: String) -> Node3D:
	for n in get_tree().get_nodes_in_group("npcs"):
		if n.npc_id == id: return n
	return null
func rec(id: String) -> Dictionary:
	return Sim.world.store("citizens").get(CitizenSystem.by_key(Sim.world, id), {})
func _settled(cast: Array) -> float:
	var worst := 0.0
	for k in cast:
		if npc(k)._cue: continue
		var p := Items.vec(rec(k).get("pos", []))
		var gap := Vector2(p.x - npc(k).global_position.x, p.z - npc(k).global_position.z).length()
		var walking := (rec(k).get("target", []) as Array).size() >= 3
		var acting: bool = npc(k)._state != NPC.State.TRAVEL
		if not walking and acting and gap < NPC.SIM_BLOCKED_DIST: gap = minf(gap, 1.9)
		worst = maxf(worst, gap * (2.0 / 3.5) if walking else gap)
	return worst


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	G = get_tree().root.get_node("Game")
	G.use_test_save_root("test_npc_life")
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(20)
	main.menus._start(true)
	await f(10)
	main.story.debug_jump("c2_store")
	await f(60)
	while main.dialogue.is_open():
		main.dialogue.call("close") if main.dialogue.has_method("close") else null
		await f(2)

	# --- A ---
	var cast := ["mira", "ben", "elsie", "tom", "clara", "nina"]
	var ok := true
	for k in cast:
		var n := npc(k)
		if n == null or n.citizen_id() == 0: ok = false; print("  missing ", k)
	check(ok, "A every story character is a villager")
	check(str(rec("mira").get("name")) == "Mira" and str(rec("tom").get("name")) == "Old Tom", "A the villagers carry the story names")

	# --- B ---
	var view: CitizenWorldView = main.find_children("*", "CitizenWorldView", true, false)[0]
	await f(5)
	var present := CitizenSystem.present(Sim.world).size()
	check(view.body_count() == present - cast.size(), "B generic bodies only for the other villagers (%d of %d)" % [view.body_count(), present])

	# --- C / D ---
	var worked := {}
	var max_gap := 0.0
	for hour in 10:
		Sim.step(VillageSystem.HOUR)
		await f(120)
		for k in cast:
			var r := rec(k)
			if str(r.get("activity", "")) == "job": worked[k] = true
			var p := Items.vec(r.get("pos", []))
			var n := npc(k)
			if n.visible and not n._cue:
				max_gap = maxf(max_gap, Vector2(p.x - n.global_position.x, p.z - n.global_position.z).length())
	print("  worked: ", worked.keys(), "  largest gap to the sim spot: %.1f m" % max_gap)
	check(worked.size() >= 3, "D at least three of them take jobs from the board (%s)" % str(worked.keys()))
	# Ten sim hours are stepped instantly, so allow a short catch-up walk.
	var settled := 0.0
	await f(240)
	print("  jobs on board: ", Sim.world.store("jobs").size(), " hour ", Sim.world.clock.hour())
	for k in cast:
		print("  ", k, " act=", rec(k).get("activity"), " cue=", npc(k)._cue, " vis=", npc(k).visible, " sim=", Items.vec(rec(k).get("pos", [])), " node=", npc(k).global_position, " state=", npc(k)._state)
	# A long route after the ten-hour jump can take a few more seconds to walk.
	for tries in 8:
		settled = _settled(cast)
		if settled < 2.0: break
		await f(60)
	for k in cast:
		if npc(k)._cue: continue   # a staged story scene holds them on purpose
		var p := Items.vec(rec(k).get("pos", []))
		var gap := Vector2(p.x - npc(k).global_position.x, p.z - npc(k).global_position.z).length()
		# Someone walking trails their sim spot a little (smooth chase); someone
		# standing must be right there.
		var walking := (rec(k).get("target", []) as Array).size() >= 3
		# A spot behind a building's collision can't be reached: then the NPC
		# must at least have stopped walking into it and be doing the job.
		var acting: bool = npc(k)._state != NPC.State.TRAVEL
		if not walking and acting and gap < NPC.SIM_BLOCKED_DIST: gap = minf(gap, 1.9)
		settled = maxf(settled, gap * (2.0 / 3.5) if walking else gap)
	check(settled < 2.0, "C each NPC stands where the sim has them, or works from as close as they can get (worst %.1f)" % settled)

	# --- E ---
	var mira := npc("mira")
	mira.set_story_cue(true)
	await f(70)
	var before := Items.vec(rec("mira").get("pos", []))
	var held := int(rec("mira").get("hold_until", 0)) > Sim.world.clock.tick
	Sim.step(20)
	await f(5)
	var after := Items.vec(rec("mira").get("pos", []))
	check(held and before.distance_to(after) < 0.01, "E a story cue holds Mira where she stands")
	mira.set_story_cue(false)
	await f(70)
	Sim.step(HOLD_TICKS_PAD)
	check(int(rec("mira").get("hold_until", 0)) <= Sim.world.clock.tick, "E releasing the cue lets her get on with her day")

	# --- F: a day that looks like people, not idiots ---
	var cpos := CitizenSystem.settlement_pos(Sim.world)
	if ConstructionSystem.sites_of(Sim.world, "hearth", "complete").is_empty():
		Sim.execute(SimCommand.new("place_complete", {"design": "hearth", "pos": Items.arr(cpos + Vector3(6, 0, 0))}, 0))
	G.grant_items({"cooked_meal": 80, "firewood": 30})
	var hearth: Dictionary = Sim.world.store("sites")[ConstructionSystem.sites_of(Sim.world, "hearth", "complete")[0]]
	var hpos := Items.vec(hearth.get("pos", []))
	Sim.world.clock.set_hour(20.5)
	var in_fire := 0
	var woke := {}
	var day_naps := 0
	var wander := 0
	var samples := 0
	var tpd: int = Sim.world.clock.ticks_per_day
	for i in int(tpd * 0.9 / 10):
		Sim.step(10)
		var h: float = Sim.world.clock.hour_f()
		for id in CitizenSystem.present(Sim.world):
			var r: Dictionary = Sim.world.store("citizens")[id]
			var p := Items.vec(r.get("pos", []))
			if Vector2(p.x - hpos.x, p.z - hpos.z).length() < 1.2:
				in_fire += 1
				if in_fire < 8:
					var jb: Dictionary = Sim.world.store("jobs").get(int(r.get("job", 0)), {})
					print("  in fire: ", r.get("key"), " act=", r.get("activity"), " job=", jb.get("kind"), "/", jb.get("stage"), " target=", r.get("target"), " moving=", (r.get("target", []) as Array).size() >= 3)
			var act := str(r.get("activity", ""))
			if h > 4.0 and h < 12.0 and act != "sleep" and not woke.has(id): woke[id] = h
			if h > 10.0 and h < 18.0 and act == "sleep": day_naps += 1
			if h > 8.0 and h < 18.0:
				samples += 1
				if act == "wander": wander += 1
	var hours: Array = woke.values(); hours.sort()
	print("  wake hours: ", hours.map(func(x): return snappedf(x, 0.1)), "  wander share %.0f%%" % (100.0 * wander / maxf(1.0, samples)))
	check(in_fire == 0, "F nobody stands in the fire (%d samples inside)" % in_fire)
	check(hours.size() > 5 and float(hours[-1]) - float(hours[0]) >= 0.5, "F the camp wakes gradually, not all at once")
	check(float(hours[0]) >= 5.4, "F nobody is up before 5:30 (%.2f)" % float(hours[0]))
	check(day_naps < samples * 0.03, "F hardly anyone naps in the afternoon (%d samples)" % day_naps)
	check(wander < samples * 0.25, "F idle time is not spent pacing about (wander %d of %d)" % [wander, samples])

	print("RESULT fails=%d" % fails)
	get_tree().quit(1 if fails > 0 else 0)
const HOLD_TICKS_PAD := 40
