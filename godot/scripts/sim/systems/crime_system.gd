class_name CrimeSystem
extends SimSystem
## Hurting and killing villagers, and what the village makes of it
## (docs/NPC_AI.md §5.4–5.5). Deterministic and saved.
##
## Citizen record: "health" (0..100), "injured", "down_until" (essential
## characters are knocked down, never killed), "susp" (suspicion of Ethan,
## 0..100), "grief_until", "died_tick", "killer" (-1 Ethan, 0 the wild),
## "body_found", "buried", "with_ethan" (last tick out in his party).
## Village (flags.village): "state" calm|uneasy|suspicious|hostile|exiled,
## "crimes", "funerals", "graves", "atone_food", "atoned_today".

const DT := 10
const HOUR := 450
const STATES := ["calm", "uneasy", "suspicious", "hostile", "exiled"]
const THRESHOLDS := [0.0, 15.0, 35.0, 60.0, 85.0]   ## village suspicion where each state starts
const DOWN_HOURS := 1.0
const SEARCH_AFTER_HOURS := 6.0
const EVIDENCE_HOURS := 3.0          ## out with Ethan this recently = he was the last one seen with them
const GRIEF_DAYS := 2.0
const FUNERAL_HOUR := 18
const FUNERAL_LEN_HOURS := 1.0
const GRAVE_RADIUS := 14.0
const DECAY_PER_HOUR := 0.5
const ATONE_DAILY_CAP := 10.0
const EXILE_FOOD := 20               ## food stored while exiled buys a hearing


func _init() -> void:
	id = "crime"
	cadence = DT
	JobSystem.register_step("report", Callable(self, "_step_report"))
	JobSystem.register_step("search", Callable(self, "_step_search"))


func register_commands(registry: CommandRegistry) -> void:
	registry.register("npc_hit", Callable(self, "_validate_hit"), Callable(self, "_apply_hit"))
	registry.register("npc_hurt", Callable(self, "_validate_hurt"), Callable(self, "_apply_hurt"))
	registry.register("npc_saved", Callable(self, "_validate_present"), Callable(self, "_apply_saved"))
	registry.register("found_body", Callable(self, "_validate_found"), Callable(self, "_apply_found"))
	registry.register("village_confess", Callable(self, "_validate_confess"), Callable(self, "_apply_confess"))
	registry.register("village_atone", Callable(self, "_validate_atone"), Callable(self, "_apply_atone"))


# --- queries -------------------------------------------------------------------

static func village(world: SimWorld) -> Dictionary:
	return VillageSystem.state(world)


static func state(world: SimWorld) -> String:
	return str(village(world).get("state", "calm"))


static func state_at_least(world: SimWorld, s: String) -> bool:
	return STATES.find(state(world)) >= STATES.find(s)


static func is_child(world: SimWorld, cid: int) -> bool:
	var key := str((world.store("citizens").get(cid, {}) as Dictionary).get("key", ""))
	return int((Defs.citizens.get(key, {}) as Dictionary).get("age", 30)) < CitizenSystem.ADULT_AGE


static func is_essential(world: SimWorld, cid: int) -> bool:
	var key := str((world.store("citizens").get(cid, {}) as Dictionary).get("key", ""))
	return bool((Defs.citizens.get(key, {}) as Dictionary).get("essential", false))


static func is_down(world: SimWorld, cid: int) -> bool:
	var r: Dictionary = world.store("citizens").get(cid, {})
	return str(r.get("activity", "")) == "down" and world.clock.tick < int(r.get("down_until", 0))


## Mean suspicion of the adults still in the village.
static func suspicion(world: SimWorld) -> float:
	var total := 0.0
	var n := 0
	for cid in CitizenSystem.present(world):
		if is_child(world, cid):
			continue
		total += float((world.store("citizens")[cid] as Dictionary).get("susp", 0.0))
		n += 1
	return total / float(n) if n > 0 else 0.0


static func state_for(value: float) -> String:
	var s := "calm"
	for i in STATES.size():
		if value >= THRESHOLDS[i]:
			s = STATES[i]
	return s


## Dead villagers whose bodies still lie where they fell.
static func bodies(world: SimWorld) -> Array[int]:
	var out: Array[int] = []
	var citizens := world.store("citizens")
	for key in citizens:
		var r: Dictionary = citizens[key]
		if str(r.get("status", "")) == "dead" and not bool(r.get("buried", false)):
			out.append(int(key))
	out.sort()
	return out


static func add_susp(world: SimWorld, cid: int, delta: float) -> void:
	var r: Dictionary = world.store("citizens").get(cid, {})
	if r.is_empty():
		return
	r["susp"] = snappedf(clampf(float(r.get("susp", 0.0)) + delta, 0.0, 100.0), 0.01)


# --- hits ----------------------------------------------------------------------

func _validate_hit(world: SimWorld, cmd: SimCommand) -> String:
	var cid := int(cmd.args.get("citizen", 0))
	var r: Dictionary = world.store("citizens").get(cid, {})
	if r.is_empty() or str(r.get("status", "")) != "present":
		return "nobody there"
	if is_child(world, cid):
		return "never"   # children are never harmed
	if is_down(world, cid):
		return "already down"
	return ""


## Ethan hit a villager (actor -1). witnesses: who saw it (the presentation
## layer's perception decides that; the sim records it).
func _apply_hit(world: SimWorld, cmd: SimCommand) -> void:
	var cid := int(cmd.args.get("citizen", 0))
	var r: Dictionary = world.store("citizens")[cid]
	var damage := float(cmd.args.get("damage", 10.0))
	var witnesses: Array = cmd.args.get("witnesses", [])
	var recent := world.clock.tick - int(r.get("last_hit", -99999)) < HOUR
	r["last_hit"] = world.clock.tick
	SocialSystem.remember(world, cid, "hit_me", -1, -10.0 if recent else -5.0)
	add_susp(world, cid, 4.0 if recent else 1.0)
	for w in witnesses:
		var wid := int(w)
		if wid == cid or not world.store("citizens").has(wid):
			continue
		var fond := SocialSystem.opinion(world, wid, cid) >= 10.0
		SocialSystem.remember(world, wid, "hit_friend", -1, -4.0 if fond else -2.0, "seen", cid)
		add_susp(world, wid, 2.0)
	VillageSystem.add_trust(world, -1.0, "You hurt %s" % str(r.get("name", "")), "crime")
	_damage(world, cid, damage, -1, witnesses)


func _validate_hurt(world: SimWorld, cmd: SimCommand) -> String:
	if cmd.actor != 0:
		return "npc_hurt is a system command"
	var cid := int(cmd.args.get("citizen", 0))
	var r: Dictionary = world.store("citizens").get(cid, {})
	if r.is_empty() or str(r.get("status", "")) != "present" or is_down(world, cid):
		return "nobody there"
	return ""


## The wild hurt a villager (a beast).
func _apply_hurt(world: SimWorld, cmd: SimCommand) -> void:
	var cid := int(cmd.args.get("citizen", 0))
	var r: Dictionary = world.store("citizens")[cid]
	r["hurt_by_beast"] = world.clock.tick
	_damage(world, cid, float(cmd.args.get("damage", 10.0)), 0, cmd.args.get("witnesses", []))


static func _damage(world: SimWorld, cid: int, damage: float, by: int, witnesses: Array) -> void:
	var r: Dictionary = world.store("citizens")[cid]
	var health := float(r.get("health", 100.0)) - damage
	world.emit("citizen_hurt", {"id": cid, "damage": damage, "by": by})
	if health > 0.0:
		r["health"] = snappedf(health, 0.01)
		if health < DangerSystem.INJURED_BELOW:
			r["injured"] = true
		return
	if is_essential(world, cid) or is_child(world, cid):
		knock_down(world, cid)
		return
	kill(world, cid, by, witnesses)


static func knock_down(world: SimWorld, cid: int) -> void:
	var r: Dictionary = world.store("citizens")[cid]
	r["health"] = 15.0
	r["injured"] = true
	r["down_until"] = world.clock.tick + int(DOWN_HOURS * HOUR)
	_drop_everything(world, cid, r)
	r["activity"] = "down"
	world.emit("citizen_activity", {"id": cid, "activity": "down"})
	world.emit("citizen_down", {"id": cid})


static func _drop_everything(world: SimWorld, cid: int, r: Dictionary) -> void:
	var job_id := int(r.get("job", 0))
	if job_id != 0:
		JobSystem.release(world, job_id, "hurt")
	r["job"] = 0
	r["target"] = []
	r["path"] = []
	r["partner"] = 0
	if VillageSystem.in_party(world, cid):
		VillageSystem.leave_party(world, cid, "hurt")


# --- death -----------------------------------------------------------------------

static func kill(world: SimWorld, cid: int, by: int, witnesses: Array) -> void:
	var r: Dictionary = world.store("citizens")[cid]
	_drop_everything(world, cid, r)
	r["health"] = 0.0
	r["status"] = "dead"
	r["activity"] = "dead"
	r["died_tick"] = world.clock.tick
	r["killer"] = by
	r["buried"] = false
	var seen: Array[int] = []
	for w in witnesses:
		var wid := int(w)
		if wid != cid and str((world.store("citizens").get(wid, {}) as Dictionary).get("status", "")) == "present":
			seen.append(wid)
	r["body_found"] = not seen.is_empty()
	var v := village(world)
	if by == -1:
		var recent_party := world.clock.tick - int(r.get("with_ethan", -99999)) < int(EVIDENCE_HOURS * HOUR)
		var crimes: Array = v.get("crimes", [])
		crimes.append({"victim": cid, "tick": world.clock.tick, "witnessed": not seen.is_empty(),
			"evidence": recent_party, "confessed": false, "reported": false})
		v["crimes"] = crimes
	world.emit("citizen_died", {"id": cid, "by": by, "witnessed": not seen.is_empty()})
	CitizenSystem._note(r, world.clock.tick, "died", "%s died." % str(r.get("name", "")))
	for wid in seen:
		if by == -1:
			SocialSystem.remember(world, wid, "saw_kill", -1, -60.0, "seen", cid)
			add_susp(world, wid, 70.0)
			_post_report(world, wid, cid)
		on_learned_death(world, wid, cid, by == -1)
	if not seen.is_empty():
		_schedule_funeral(world, cid)


## A witness runs home to tell the others.
static func _post_report(world: SimWorld, witness: int, victim: int) -> void:
	for job_id in JobSystem.jobs_of(world, "report"):
		if int((world.store("jobs")[job_id] as Dictionary).get("reserved_for", 0)) == witness:
			return
	var r: Dictionary = world.store("citizens")[witness]
	var job_id := int(r.get("job", 0))
	if job_id != 0:
		JobSystem.release(world, job_id, "witness")
	var report := JobSystem.create_job(world, "report", {
		"pos": CitizenSystem.settlement_pos(world), "target": victim, "stage": "to_site",
		"priority": 6.0, "reserved_for": witness, "timeout": HOUR * 6,
	})
	if JobSystem.claim(world, report, witness):
		r["job"] = report
		r["target"] = []
		r["path"] = []
		r["activity"] = "job"


## Someone learns a villager is dead (saw it, was told, found the body).
static func on_learned_death(world: SimWorld, cid: int, victim: int, by_ethan: bool) -> void:
	var r: Dictionary = world.store("citizens").get(cid, {})
	if r.is_empty() or cid == victim:
		return
	# A camp this small: everyone grieves, unless they truly disliked them.
	if SocialSystem.opinion(world, cid, victim) > -20.0:
		if world.clock.tick >= int(r.get("grief_until", 0)):
			SocialSystem.remember(world, cid, "grief", victim, -1.0, "seen", victim)
		r["grief_until"] = world.clock.tick + int(GRIEF_DAYS * world.clock.ticks_per_day)
	if by_ethan and SocialSystem.has_memory(world, cid, "heard_kill", victim):
		add_susp(world, cid, 45.0)


# --- reports and searches ----------------------------------------------------------

func _step_report(world: SimWorld, job_id: int, job: Dictionary, _cid: int, record: Dictionary) -> void:
	var home := CitizenSystem.settlement_pos(world)
	var here := Items.vec(record.get("pos", []))
	if Vector2(home.x - here.x, home.z - here.z).length() > 4.0:
		job["stage"] = "to_site"
		JobSystem._walk_to(world, record, home)
		return
	var victim := int(job.get("target", 0))
	var teller := int(job.get("claimant", 0))
	for cid in CitizenSystem.present(world):
		if cid == teller:
			continue
		if SocialSystem.remember(world, cid, "heard_kill", -1, -40.0, "told", victim):
			on_learned_death(world, cid, victim, true)
	for c in village(world).get("crimes", []):
		if int(c.get("victim", 0)) == victim:
			c["reported"] = true
	VillageSystem.add_trust(world, -30.0, "%s told the village what you did" % str(record.get("name", "")), "crime")
	world.emit("crime_reported", {"by": teller, "victim": victim})
	JobSystem.complete(world, job_id)


func _step_search(world: SimWorld, job_id: int, job: Dictionary, cid: int, record: Dictionary) -> void:
	var victim := int(job.get("target", 0))
	var body: Dictionary = world.store("citizens").get(victim, {})
	if body.is_empty() or bool(body.get("body_found", false)):
		JobSystem.complete(world, job_id)
		return
	var at := Items.vec(body.get("pos", []))
	var here := Items.vec(record.get("pos", []))
	if Vector2(at.x - here.x, at.z - here.z).length() > 3.0:
		job["stage"] = "to_site"
		JobSystem._walk_to(world, record, at)
		return
	discover(world, victim, cid)
	JobSystem.complete(world, job_id)


func _validate_found(world: SimWorld, cmd: SimCommand) -> String:
	var victim: Dictionary = world.store("citizens").get(int(cmd.args.get("victim", 0)), {})
	if victim.is_empty() or str(victim.get("status", "")) != "dead" or bool(victim.get("body_found", false)):
		return "nothing to find"
	return ""


## A villager walking by sees the body (presentation perception).
func _apply_found(world: SimWorld, cmd: SimCommand) -> void:
	discover(world, int(cmd.args.get("victim", 0)), int(cmd.args.get("citizen", 0)))


static func discover(world: SimWorld, victim: int, finder: int) -> void:
	var body: Dictionary = world.store("citizens")[victim]
	body["body_found"] = true
	var evidence := false
	for c in village(world).get("crimes", []):
		if int(c.get("victim", 0)) == victim:
			evidence = bool(c.get("evidence", false))
	for cid in CitizenSystem.present(world):
		var source := "found" if cid == finder else "told"
		var kind := "found_body" if cid == finder else "heard_body"
		SocialSystem.remember(world, cid, kind, victim, -1.0, source, victim)
		on_learned_death(world, cid, victim, false)
		if int(body.get("killer", 0)) == -1:
			add_susp(world, cid, 25.0 if evidence else 6.0)
	world.emit("body_found", {"victim": victim, "by": finder})
	_schedule_funeral(world, victim)


# --- funerals --------------------------------------------------------------------

static func _schedule_funeral(world: SimWorld, victim: int) -> void:
	var v := village(world)
	var funerals: Array = v.get("funerals", [])
	for f in funerals:
		if int(f.get("victim", 0)) == victim:
			return
	var tpd := world.clock.ticks_per_day
	var total := world.clock.total_hours()
	var at_hour: float = floor(total / 24.0) * 24.0 + FUNERAL_HOUR
	if at_hour - total < 6.0:
		at_hour += 24.0
	var start := world.clock.tick + int(ceil((at_hour - total) / 24.0 * tpd))
	var angle := float(SimRng.hash_string("grave|%d" % victim) % 628) / 100.0
	var centre := CitizenSystem.settlement_pos(world)
	var grave := Vector3(centre.x + cos(angle) * GRAVE_RADIUS, centre.y, centre.z + sin(angle) * GRAVE_RADIUS)
	funerals.append({"victim": victim, "start": start, "end": start + int(FUNERAL_LEN_HOURS * HOUR),
		"pos": Items.arr(grave), "attended": false, "done": false})
	v["funerals"] = funerals
	world.emit("funeral_planned", {"victim": victim, "start": start})


## The funeral under way right now, or {}.
static func current_funeral(world: SimWorld) -> Dictionary:
	for f in village(world).get("funerals", []):
		if not bool(f.get("done", false)) and world.clock.tick >= int(f.get("start", 0)) \
				and world.clock.tick < int(f.get("end", 0)):
			return f
	return {}


func _tick_funerals(world: SimWorld) -> void:
	var v := village(world)
	for f in v.get("funerals", []):
		if bool(f.get("done", false)):
			continue
		var victim := int(f.get("victim", 0))
		var body: Dictionary = world.store("citizens").get(victim, {})
		if world.clock.tick >= int(f.get("start", 0)) and not body.is_empty() and not bool(body.get("buried", false)):
			body["buried"] = true
			body["pos"] = f.get("pos", [])
			var graves: Array = v.get("graves", [])
			graves.append({"victim": victim, "name": str(body.get("name", "")), "pos": f.get("pos", [])})
			v["graves"] = graves
			world.emit("funeral_started", {"victim": victim})
		if world.clock.tick >= int(f.get("start", 0)) and world.clock.tick < int(f.get("end", 0)) \
				and not bool(f.get("attended", false)):
			var ethan := SocialSystem.ethan_pos(world)
			var grave := Items.vec(f.get("pos", []))
			if ethan != Vector3.INF and Vector2(ethan.x - grave.x, ethan.z - grave.z).length() < 12.0:
				f["attended"] = true
				for cid in CitizenSystem.present(world):
					SocialSystem.remember(world, cid, "funeral_attended", -1, 5.0, "seen", victim)
					add_susp(world, cid, -10.0)
				world.emit("funeral_attended", {"victim": victim})
		if world.clock.tick >= int(f.get("end", 0)):
			f["done"] = true
			world.emit("funeral_done", {"victim": victim})


# --- tick ------------------------------------------------------------------------

func tick(world: SimWorld) -> void:
	if world.store("citizens").is_empty():
		return
	_tick_down(world)
	_tick_funerals(world)
	_drop_orphan_reports(world)
	if world.clock.tick % HOUR == 0:
		_hourly(world)
	_update_state(world)


func _tick_down(world: SimWorld) -> void:
	var citizens := world.store("citizens")
	for key in citizens:
		var r: Dictionary = citizens[key]
		if str(r.get("activity", "")) == "down" and world.clock.tick >= int(r.get("down_until", 0)):
			r["activity"] = "idle"
			r["health"] = maxf(float(r.get("health", 0.0)), 40.0)
			world.emit("citizen_activity", {"id": int(key), "activity": "idle"})
			world.emit("citizen_up", {"id": int(key)})


## A witness who died before reaching camp carries no news.
func _drop_orphan_reports(world: SimWorld) -> void:
	for job_id in JobSystem.jobs_of(world, "report"):
		var job: Dictionary = world.store("jobs")[job_id]
		var w: Dictionary = world.store("citizens").get(int(job.get("reserved_for", 0)), {})
		if str(w.get("status", "")) != "present":
			world.store("jobs").erase(job_id)
			world.emit("job_dropped", {"id": job_id, "reason": "witness gone"})


func _hourly(world: SimWorld) -> void:
	var citizens := world.store("citizens")
	var v := village(world)
	var last_crime := -99999
	for c in v.get("crimes", []):
		last_crime = maxi(last_crime, int(c.get("tick", 0)))
	var calm_day := world.clock.tick - last_crime > world.clock.ticks_per_day
	for key in citizens:
		var r: Dictionary = citizens[key]
		if float(r.get("susp", 0.0)) > 0.0:
			add_susp(world, int(key), -(DECAY_PER_HOUR * (2.0 if calm_day else 1.0)))
	if world.clock.hour() == VillageSystem.DAWN:
		v["atoned_today"] = 0.0
	# Missing people: someone goes looking for a villager who hasn't come back.
	for victim in bodies(world):
		var body: Dictionary = citizens[victim]
		if bool(body.get("body_found", false)):
			continue
		if world.clock.tick - int(body.get("died_tick", 0)) < int(SEARCH_AFTER_HOURS * HOUR):
			continue
		var searching := false
		for job_id in JobSystem.jobs_of(world, "search"):
			if int((world.store("jobs")[job_id] as Dictionary).get("target", 0)) == victim:
				searching = true
		if not searching:
			JobSystem.create_job(world, "search", {"pos": body.get("pos", []), "target": victim,
				"stage": "to_site", "priority": 2.5, "skill": "hauling", "timeout": HOUR * 8})
			world.emit("search_started", {"victim": victim})


func _update_state(world: SimWorld) -> void:
	var v := village(world)
	var before := str(v.get("state", "calm"))
	var now := state_for(suspicion(world))
	if now != before:
		v["state"] = now
		world.emit("village_state", {"from": before, "to": now})


# --- saving a villager / atonement -----------------------------------------------

func _validate_present(world: SimWorld, cmd: SimCommand) -> String:
	var r: Dictionary = world.store("citizens").get(int(cmd.args.get("citizen", 0)), {})
	return "" if str(r.get("status", "")) == "present" else "nobody there"


## Ethan killed the beast that was mauling them.
func _apply_saved(world: SimWorld, cmd: SimCommand) -> void:
	var cid := int(cmd.args.get("citizen", 0))
	if SocialSystem.remember(world, cid, "saved_me", -1, 25.0):
		add_susp(world, cid, -15.0)
		world.emit("npc_saved", {"id": cid})


func _validate_confess(world: SimWorld, _cmd: SimCommand) -> String:
	for c in village(world).get("crimes", []):
		if not bool(c.get("confessed", false)):
			return ""
	return "nothing to confess"


## Ethan owns up: they know for sure now, but honesty counts.
func _apply_confess(world: SimWorld, _cmd: SimCommand) -> void:
	for c in village(world).get("crimes", []):
		c["confessed"] = true
	for cid in CitizenSystem.present(world):
		SocialSystem.remember(world, cid, "confessed", -1, -10.0)
		add_susp(world, cid, -25.0)
	world.emit("village_confessed", {})


func _validate_atone(_world: SimWorld, _cmd: SimCommand) -> String:
	return ""


## Ethan stored goods for the village. While anyone suspects him, each stack
## eases it a little (capped daily); while exiled, food buys a hearing.
func _apply_atone(world: SimWorld, cmd: SimCommand) -> void:
	atone(world, float(cmd.args.get("stacks", 1)), int(cmd.args.get("food", 0)))


static func atone(world: SimWorld, stacks: float, food: int) -> void:
	var v := village(world)
	if state(world) == "exiled" and food > 0:
		v["atone_food"] = int(v.get("atone_food", 0)) + food
		if int(v["atone_food"]) >= EXILE_FOOD:
			v["atone_food"] = 0
			for cid in CitizenSystem.present(world):
				var r: Dictionary = world.store("citizens")[cid]
				r["susp"] = minf(float(r.get("susp", 0.0)), 30.0)
			world.emit("village_atoned", {"exile": true})
			return
	if suspicion(world) <= 0.0:
		return
	var done := float(v.get("atoned_today", 0.0))
	var room := ATONE_DAILY_CAP - done
	if room <= 0.0:
		return
	var ease := minf(stacks, room)
	v["atoned_today"] = done + ease
	for cid in CitizenSystem.present(world):
		add_susp(world, cid, -ease)
