class_name DangerSystem
extends SimSystem
## Beasts, fear and wounds (docs/NPC_AI.md §5.6). Deterministic and saved.
##   - "alarm" {pos}: a scream or call; everyone within ALARM_RADIUS is shaken
##     (safety down, fear up) and the gathering party drops what it is doing.
##   - Fear fades by the hour; safety already recovers in CitizenSystem.
##   - A villager under INJURED_BELOW health is injured: slow, no work, and
##     Granny Wen comes to tend them ("treat" job). Health also mends slowly.

const HOUR := 450
const ALARM_RADIUS := 35.0
const INJURED_BELOW := 60.0
const HEALED_AT := 75.0
const REGEN_PER_HOUR := 1.5
const FEAR_DECAY_PER_HOUR := 15.0
const TREAT_WORK := 6.0               ## ~1 game hour of Wen's care
const TREAT_HEAL := 40.0
const HEALER := "wen"


func _init() -> void:
	id = "danger"
	cadence = HOUR
	JobSystem.register_step("treat", Callable(self, "_step_treat"))


func register_commands(registry: CommandRegistry) -> void:
	registry.register("alarm", Callable(self, "_validate_alarm"), Callable(self, "_apply_alarm"))


func _validate_alarm(_world: SimWorld, cmd: SimCommand) -> String:
	return "" if cmd.args.has("pos") else "pos required"


func _apply_alarm(world: SimWorld, cmd: SimCommand) -> void:
	var at := Items.vec(cmd.args.get("pos", []))
	var shaken: Array[int] = []
	for cid in CitizenSystem.present(world):
		var r: Dictionary = world.store("citizens")[cid]
		var p := Items.vec(r.get("pos", []))
		if Vector2(p.x - at.x, p.z - at.z).length() > ALARM_RADIUS:
			continue
		var needs: Dictionary = r.get("needs", {})
		needs["safety"] = maxf(0.0, float(needs.get("safety", 70.0)) - 40.0)
		r["fear"] = maxf(float(r.get("fear", 0.0)), 60.0)
		if world.clock.tick - int(r.get("alarm_tick", -99999)) > HOUR:
			SocialSystem.remember(world, cid, "alarm", 0, -1.0)
		r["alarm_tick"] = world.clock.tick
		shaken.append(cid)
	world.emit("village_alarm", {"pos": Items.arr(at), "shaken": shaken})


static func is_injured(record: Dictionary) -> bool:
	return bool(record.get("injured", false)) and str(record.get("status", "")) == "present"


func tick(world: SimWorld) -> void:
	var citizens := world.store("citizens")
	var healer := CitizenSystem.by_key(world, HEALER)
	var healer_ok := healer != 0 and str((citizens.get(healer, {}) as Dictionary).get("status", "")) == "present" \
		and not is_injured(citizens[healer]) and not CrimeSystem.is_down(world, healer)
	for key in citizens:
		var cid := int(key)
		var r: Dictionary = citizens[key]
		if str(r.get("status", "")) != "present":
			continue
		if float(r.get("fear", 0.0)) > 0.0:
			r["fear"] = maxf(0.0, float(r.get("fear", 0.0)) - FEAR_DECAY_PER_HOUR)
		if int(r.get("starving", 0)) == 0 and str(r.get("activity", "")) != "down":
			r["health"] = snappedf(minf(100.0, float(r.get("health", 100.0)) + REGEN_PER_HOUR), 0.01)
		if bool(r.get("injured", false)) and float(r.get("health", 100.0)) >= HEALED_AT:
			r["injured"] = false
			world.emit("citizen_healed", {"id": cid})
		if is_injured(r) and healer_ok and cid != healer and not _treated(world, cid):
			JobSystem.create_job(world, "treat", {"pos": r.get("pos", []), "target": cid, "stage": "to_site",
				"priority": 3.0, "skill": "healing", "reserved_for": healer, "work_needed": TREAT_WORK,
				"timeout": HOUR * 4})


func _treated(world: SimWorld, patient: int) -> bool:
	for job_id in JobSystem.jobs_of(world, "treat"):
		if int((world.store("jobs")[job_id] as Dictionary).get("target", 0)) == patient:
			return true
	return false


func _step_treat(world: SimWorld, job_id: int, job: Dictionary, cid: int, record: Dictionary) -> void:
	var patient := int(job.get("target", 0))
	var pr: Dictionary = world.store("citizens").get(patient, {})
	if not is_injured(pr):
		JobSystem.complete(world, job_id)
		return
	var at := Items.vec(pr.get("pos", []))
	var here := Items.vec(record.get("pos", []))
	if Vector2(at.x - here.x, at.z - here.z).length() > 1.8:
		job["stage"] = "to_site"
		JobSystem._walk_to(world, record, at)
		return
	job["stage"] = "work"
	# The patient sits still while being tended.
	pr["hold_until"] = maxi(int(pr.get("hold_until", 0)), world.clock.tick + 30)
	job["work"] = float(job.get("work", 0.0)) + float(JobSystem.DT) * 0.1
	if float(job.get("work", 0.0)) < TREAT_WORK:
		return
	pr["health"] = minf(100.0, float(pr.get("health", 0.0)) + TREAT_HEAL)
	if float(pr["health"]) >= INJURED_BELOW:
		pr["injured"] = false
	SocialSystem.remember(world, patient, "treated", cid, 0.0, "seen", cid)
	SocialSystem.change_opinion(world, patient, cid, 10.0)
	world.emit("citizen_treated", {"id": patient, "by": cid})
	JobSystem.complete(world, job_id)
