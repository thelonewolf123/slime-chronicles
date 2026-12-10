class_name KnowledgeSystem
extends SimSystem

## M6 knowledge (docs/specs/m6-engineering.md). Concepts are ideas Wren half
## remembers; designs are held by citizens (`knows` on the citizen record) or
## written records. Pipeline: remembered → pitched to a specialist → accepted →
## experiment (a prototype built through construction) → testing (a measured
## metric) → known. Designs spread through lessons and records and are lost
## when nobody present holds them.
##
## State lives in flags["knowledge"] = {started, concepts{id: state},
## records{design: tick}} (string keys survive a save; stores re-key records to
## ints) and the int-keyed store "lessons".

const DT := 90
const HOUR := 450
const PITCH_ACCEPT := 0.6
const REFUSAL_TRUST := 3.0
const ACCEPT_TRUST := 2.0
const GRANT_TRUST := 5.0
const APPROACH_AXIS := {"puzzle": "curiosity", "craft": "pride", "harvest": "diligence"}
const SCRIBE_MIN := 3.0
const STUDENT_PROFICIENCY := 0.5
const MASTER := 1.0
const LESSON_BASE_HOURS := 4.0
const RECORD_HOURS := 3.0
const LESSON_REACH := 3.0
const LESSON_PRIORITY := 2.5
const WILT_HEALTH := 60.0
const WILT_MOIST := 20.0
const FALL_GOOD_MIN := 0.005          ## 0.5% fall
const FALL_GOOD_MAX := 0.04           ## 4% fall
const FALL_BAD_MAX := 0.08
const JOINERY_MIN := 0.3
const SUCCESS_Q := 0.7
const PARTIAL_Q := 0.5
const TEST_ROUNDS := 3
const FIELD_REACH := 3.0


func _init() -> void:
	id = "knowledge"
	cadence = DT
	JobSystem.register_step("lesson", Callable(self, "_step_lesson"))
	JobSystem.register_step("attend", Callable(self, "_step_attend"))


func register_commands(registry: CommandRegistry) -> void:
	registry.register("pitch_concept", _validate_pitch, _apply_pitch)
	registry.register("teach", _validate_teach, _apply_teach)
	registry.register("record_design", _validate_record, _apply_record)
	registry.register("grant_design", _validate_grant, _apply_grant)


# --- state -------------------------------------------------------------------

static func store(world: SimWorld) -> Dictionary:
	if not world.flags.has("knowledge"):
		world.flags["knowledge"] = {}
	var k: Dictionary = world.flags["knowledge"]
	for key in ["concepts", "records"]:
		if not k.has(key):
			k[key] = {}
	return k


## Read-only view of the knowledge flags (never creates them).
static func peek(world: SimWorld) -> Dictionary:
	return world.flags.get("knowledge", {})


## The concept's state record, created as latent on first use.
static func concept(world: SimWorld, concept_id: String) -> Dictionary:
	var concepts: Dictionary = store(world)["concepts"]
	if not concepts.has(concept_id):
		concepts[concept_id] = {
			"state": "latent", "specialist": 0, "findings": [], "attempts": 0,
			"site": 0, "test": {}, "history": [], "refused": {},
		}
	return concepts[concept_id]


static func state_of(world: SimWorld, concept_id: String) -> String:
	var concepts: Dictionary = peek(world).get("concepts", {})
	return str((concepts.get(concept_id, {}) as Dictionary).get("state", "latent"))


## Give the start concepts' designs to their holders (founding, or the first
## tick of a save made before M6).
static func ensure_started(world: SimWorld) -> void:
	var k := store(world)
	if bool(k.get("started", false)):
		return
	if world.store("citizens").is_empty():
		return
	k["started"] = true
	for concept_id in _sorted(Defs.concepts.keys()):
		var def: Dictionary = Defs.concepts[concept_id]
		if str(def.get("trigger", "")) != "start":
			continue
		var c := concept(world, concept_id)
		c["state"] = "known"
		c["known_tick"] = world.clock.tick
		for key in def.get("start_holders", []):
			var citizen_id := CitizenSystem.by_key(world, str(key))
			if citizen_id == 0:
				continue
			for design in def.get("grants", []):
				_learn(world, citizen_id, str(design), MASTER)
			if int(c.get("specialist", 0)) == 0:
				c["specialist"] = citizen_id


## Proficiency 0..1 of a citizen in a design (0 when unknown).
static func proficiency(world: SimWorld, citizen_id: int, design: String) -> float:
	var citizens := world.store("citizens")
	if not citizens.has(citizen_id):
		return 0.0
	var knows: Dictionary = (citizens[citizen_id] as Dictionary).get("knows", {})
	return float(knows.get(design, 0.0))


## Present citizens who know the design, ascending id.
static func holders(world: SimWorld, design: String) -> Array[int]:
	var out: Array[int] = []
	for citizen_id in CitizenSystem.present(world):
		if proficiency(world, citizen_id, design) > 0.0:
			out.append(citizen_id)
	if out.is_empty() and not bool(peek(world).get("started", false)):
		# Before the first knowledge tick, start holders count already.
		var concept_id := str(Defs.design(design).get("known", ""))
		var def: Dictionary = Defs.concepts.get(concept_id, {})
		if str(def.get("trigger", "")) == "start":
			for key in def.get("start_holders", []):
				var citizen_id := CitizenSystem.by_key(world, str(key))
				if citizen_id != 0 and citizen_id in CitizenSystem.present(world):
					out.append(citizen_id)
	return out


static func recorded(world: SimWorld, design: String) -> bool:
	return (peek(world).get("records", {}) as Dictionary).has(design)


static func literate(world: SimWorld, citizen_id: int) -> bool:
	return JobSystem.skill_level(world, citizen_id, "scholarship") >= SCRIBE_MIN


static func literate_present(world: SimWorld) -> Array[int]:
	var out: Array[int] = []
	for citizen_id in CitizenSystem.present(world):
		if literate(world, citizen_id):
			out.append(citizen_id)
	return out


## "" when the design can be staked now, otherwise the reason it cannot.
static func can_stake(world: SimWorld, design_id: String) -> String:
	var design := Defs.design(design_id)
	var known := str(design.get("known", "start"))
	if known == "start":
		return ""
	var experiment := str(design.get("experiment", ""))
	if experiment != "":
		var c: Dictionary = (peek(world).get("concepts", {}) as Dictionary).get(experiment, {})
		if str(c.get("state", "latent")) != "accepted":
			return "no %s experiment is ready (pitch the idea to a specialist first)" % _concept_name(experiment)
		if int(c.get("site", 0)) != 0:
			return "an experiment is already staked"
		return ""
	if not holders(world, design_id).is_empty():
		return ""
	if recorded(world, design_id) and not literate_present(world).is_empty():
		return ""
	return "nobody here knows how to build a %s" % str(design.get("name", design_id)).to_lower()


## Designs the player can stake now (entries for the build tool).
static func stakeable_designs(world: SimWorld) -> Array[String]:
	var out: Array[String] = []
	for key in _sorted(Defs.designs.keys()):
		var design: Dictionary = Defs.designs[key]
		if str(design.get("known", "start")) == "start":
			continue
		if can_stake(world, str(key)) == "":
			out.append(str(key))
	return out


# --- line designs (channels) -------------------------------------------------

## "" when a line from..to is a valid placement for the design.
static func validate_line(world: SimWorld, design_id: String, from: Vector3, to: Vector3) -> String:
	var design := Defs.design(design_id)
	var line: Dictionary = design.get("line", {})
	var length := Vector2(to.x - from.x, to.z - from.z).length()
	if length < float(line.get("min", 1.0)) - 0.01:
		return "too short (%.0f m, at least %.0f m)" % [length, float(line.get("min", 1.0))]
	if length > float(line.get("max", 99.0)) + 0.01:
		return "too long (%.0f m, at most %.0f m)" % [length, float(line.get("max", 99.0))]
	if bool(design.get("intake", false)):
		var river: Dictionary = world.flags.get("river", {})
		if river.is_empty() or float(river.get("flow", 0.0)) <= 0.0:
			return "the brook is not running"
		if _flat(from, Items.vec(river.get("pos", []))) > IrrigationSystem.INTAKE_REACH:
			return "start the line at the brook intake"
	elif IrrigationSystem.network_at(world, from) == 0:
		return "start the channel from a flowing channel"
	if str(design.get("experiment", "")) != "" and IrrigationSystem.nearest_field(world, to, FIELD_REACH) == 0:
		return "end the line beside a field"
	var nav := SimNav.shared()
	var steps := maxi(1, int(ceil(length)))
	for i in range(steps + 1):
		var p := from.lerp(to, float(i) / float(steps))
		if FarmSystem.field_at(world, p) != 0:
			return "the line crosses a field"
		if not nav.is_walkable(p):
			return "the line crosses water or rock"
	return ""


## Fall per metre from..to (positive = downhill), or NAN without height data.
static func fall_of(from: Vector3, to: Vector3) -> float:
	var length := maxf(0.1, Vector2(to.x - from.x, to.z - from.z).length())
	return (WeatherSystem.ground_height(from) - WeatherSystem.ground_height(to)) / length


static func gradient_factor(fall: float) -> float:
	if is_nan(fall) or fall <= 0.0:
		return 0.0
	if fall < FALL_GOOD_MIN:
		return fall / FALL_GOOD_MIN
	if fall <= FALL_GOOD_MAX:
		return 1.0
	return clampf(1.0 - (fall - FALL_GOOD_MAX) / (FALL_BAD_MAX - FALL_GOOD_MAX), 0.0, 1.0)


# --- tick --------------------------------------------------------------------

func tick(world: SimWorld) -> void:
	ensure_started(world)
	var k := store(world)
	_check_triggers(world)
	_check_specialists(world)
	for concept_id in _sorted((k["concepts"] as Dictionary).keys()):
		var c: Dictionary = k["concepts"][concept_id]
		match str(c.get("state", "")):
			"experiment":
				_watch_experiment(world, concept_id, c)
			"testing":
				if world.clock.tick % HOUR == 0:
					_sample_test(world, concept_id, c)
	_check_loss(world)
	_check_proposals(world)
	_check_lessons(world)


func _check_triggers(world: SimWorld) -> void:
	for concept_id in _sorted(Defs.concepts.keys()):
		var def: Dictionary = Defs.concepts[concept_id]
		if str(def.get("trigger", "")) != "drought_wilt":
			continue
		if state_of(world, concept_id) != "latent":
			continue
		if world.clock.season() != "dry":
			continue
		var river: Dictionary = world.flags.get("river", {})
		if float(river.get("flow", 0.0)) <= 0.0:
			continue
		var wilted := _wilting_tile(world)
		if wilted.is_empty():
			continue
		var c := concept(world, concept_id)
		c["state"] = "remembered"
		_history(world, c, {"event": "remembered", "field": int(wilted.get("field", 0))})
		world.emit("concept_remembered", {"concept": concept_id, "field": int(wilted.get("field", 0))})


static func _wilting_tile(world: SimWorld) -> Dictionary:
	var fields := world.store("fields")
	for key in _sorted(fields.keys()):
		var tiles: Array = (fields[key] as Dictionary).get("tiles", [])
		for i in tiles.size():
			var t: Dictionary = tiles[i]
			if not str(t.get("state", "")) in ["sown", "growing", "ripe"]:
				continue
			if float(t.get("health", 100.0)) < WILT_HEALTH and float(t.get("moist", 100.0)) < WILT_MOIST:
				return {"field": int(key), "tile": i}
	return {}


## A specialist who leaves takes the unproven work with them.
func _check_specialists(world: SimWorld) -> void:
	var concepts: Dictionary = store(world)["concepts"]
	var present := CitizenSystem.present(world)
	for concept_id in _sorted(concepts.keys()):
		var c: Dictionary = concepts[concept_id]
		if not str(c.get("state", "")) in ["accepted", "experiment", "testing"]:
			continue
		if int(c.get("specialist", 0)) in present:
			continue
		c["state"] = "remembered"
		c["specialist"] = 0
		_history(world, c, {"event": "specialist_gone"})
		world.emit("concept_abandoned", {"concept": concept_id})


func _watch_experiment(world: SimWorld, concept_id: String, c: Dictionary) -> void:
	var sites := world.store("sites")
	var site_id := int(c.get("site", 0))
	if not sites.has(site_id):
		# Cancelled by the player before it was finished.
		c["state"] = "accepted"
		c["site"] = 0
		_history(world, c, {"event": "experiment_cancelled"})
		return
	var site: Dictionary = sites[site_id]
	if str(site.get("state", "")) == "complete":
		_evaluate(world, concept_id, c, site_id, site)


## Score the finished prototype (spec §3.5).
func _evaluate(world: SimWorld, concept_id: String, c: Dictionary, site_id: int, site: Dictionary) -> void:
	var def: Dictionary = Defs.concepts[concept_id]
	var experiment: Dictionary = def.get("experiment", {})
	var ends := IrrigationSystem.ends(site)
	var fall := fall_of(ends[0], ends[1])
	var grad := gradient_factor(fall)
	var specialist := int(c.get("specialist", 0))
	var spec_skill: Dictionary = def.get("specialist", {})
	var skill := clampf(JobSystem.skill_level(world, specialist, str(spec_skill.get("skill", ""))) / 10.0, 0.0, 1.0)
	var joinery := _joinery(world, c, specialist)
	var findings: Array = c.get("findings", [])
	var fidelity := float(def.get("fidelity", 0.5))
	var noise := world.rng("knowledge").randf_range(-0.05, 0.05)
	var quality := 0.3 * skill + 0.2 * fidelity + 0.2 * joinery + 0.3 * grad + 0.1 * float(findings.size()) + noise
	quality = snappedf(quality, 0.001)
	var mode := ""
	if grad < 0.5:
		mode = "too_shallow" if (is_nan(fall) or fall < FALL_GOOD_MIN) else "too_steep"
	elif joinery < JOINERY_MIN:
		mode = "gate_leaks"
	elif quality < PARTIAL_Q:
		mode = "poor_layout"
	var entry := {
		"event": "experiment", "attempt": int(c.get("attempts", 0)) + 1, "site": site_id,
		"fall": snappedf(fall, 0.0001) if not is_nan(fall) else 0.0, "gradient": snappedf(grad, 0.001),
		"skill": snappedf(skill, 0.001), "joinery": snappedf(joinery, 0.001), "quality": quality,
	}
	c["attempts"] = int(c.get("attempts", 0)) + 1
	var citizens := world.store("citizens")
	var spec_record: Dictionary = citizens.get(specialist, {})
	if mode != "":
		var modes: Dictionary = experiment.get("failure_modes", {})
		var failure: Dictionary = modes.get(mode, {})
		var finding := str(failure.get("finding", ""))
		if finding != "" and not finding in findings:
			findings.append(finding)
		c["findings"] = findings
		entry["result"] = "fail"
		entry["mode"] = mode
		entry["finding"] = finding
		entry["text"] = str(failure.get("text", ""))
		_history(world, c, entry)
		_salvage(world, site_id, site)
		c["state"] = "accepted"
		c["site"] = 0
		if not spec_record.is_empty():
			CitizenSystem._note(spec_record, world.clock.tick, "experiment_failed",
				"The test channel failed: %s" % str(failure.get("text", mode)))
		world.emit("experiment_failed", {"concept": concept_id, "mode": mode, "finding": finding, "site": site_id})
		return
	var result := "success" if quality >= SUCCESS_Q else "partial"
	entry["result"] = result
	_history(world, c, entry)
	site["works"] = true
	site["quality"] = 1.0 if result == "success" else 0.5
	var until := world.clock.tick + int(float(experiment.get("test_days", 3)) * float(world.clock.ticks_per_day))
	c["state"] = "testing"
	c["test"] = {
		"start": world.clock.tick, "until": until, "rounds": 1, "samples": [],
		"baseline": _fed_baseline(world, ends[1]),
	}
	world.emit("experiment_worked", {"concept": concept_id, "result": result, "site": site_id})


static func _joinery(world: SimWorld, c: Dictionary, specialist: int) -> float:
	var findings: Array = c.get("findings", [])
	if "better_joinery" in findings:
		var best := 0.0
		for citizen_id in CitizenSystem.present(world):
			best = maxf(best, JobSystem.skill_level(world, citizen_id, "carpentry"))
		return clampf(best / 10.0, 0.0, 1.0)
	var carpentry := JobSystem.skill_level(world, specialist, "carpentry")
	var masonry := JobSystem.skill_level(world, specialist, "masonry")
	return clampf(maxf(carpentry, masonry * 0.5) / 10.0, 0.0, 1.0)


## A failed prototype is torn out: half its materials are left as salvage.
static func _salvage(world: SimWorld, site_id: int, site: Dictionary) -> void:
	var design := Defs.design(str(site.get("design", "")))
	var totals: Dictionary = {}
	for stage in design.get("stages", []):
		var materials: Dictionary = (stage as Dictionary).get("materials", {})
		for key in materials:
			totals[str(key)] = int(totals.get(str(key), 0)) + int(materials[key])
	var pos := Items.vec(site.get("pos", []))
	var offset := 0.0
	for key in _sorted(totals.keys()):
		var count := int(totals[key]) / 2
		if count > 0:
			Items.spawn(world, str(key), count, pos + Vector3(offset, 0.0, 1.2))
			offset += 0.8
	var container := int(site.get("delivered", 0))
	if container != 0 and world.store("containers").has(container):
		for item_id in Items.stacks_in(world, container):
			Items.move_to_ground(world, item_id, pos)
		world.store("containers").erase(container)
	world.store("sites").erase(site_id)
	world.emit("site_cancelled", {"site": site_id, "pos": Items.arr(pos)})


static func _fed_baseline(world: SimWorld, end: Vector3) -> float:
	var field_id := IrrigationSystem.nearest_field(world, end, FIELD_REACH)
	if field_id == 0:
		return 0.0
	return _mean_moisture((world.store("fields")[field_id] as Dictionary).get("tiles", []))


static func _mean_moisture(tiles: Array) -> float:
	if tiles.is_empty():
		return 0.0
	var sum := 0.0
	for t in tiles:
		sum += float((t as Dictionary).get("moist", 0.0))
	return sum / float(tiles.size())


## Hourly test sample: fed minus unfed moisture; decide when the period ends.
func _sample_test(world: SimWorld, concept_id: String, c: Dictionary) -> void:
	var test: Dictionary = c.get("test", {})
	var fed: Array = []
	var unfed: Array = []
	var fields := world.store("fields")
	for key in _sorted(fields.keys()):
		var field: Dictionary = fields[key]
		if float(field.get("irrigated", 0.0)) > 0.0:
			fed.append_array(field.get("tiles", []))
		else:
			unfed.append_array(field.get("tiles", []))
	var control := _mean_moisture(unfed) if not unfed.is_empty() else float(test.get("baseline", 0.0))
	var gain := _mean_moisture(fed) - control if not fed.is_empty() else 0.0
	var samples: Array = test.get("samples", [])
	samples.append(snappedf(gain, 0.01))
	test["samples"] = samples
	if world.clock.tick < int(test.get("until", 0)):
		return
	var def: Dictionary = Defs.concepts[concept_id]
	var experiment: Dictionary = def.get("experiment", {})
	var mean := 0.0
	for s in samples:
		mean += float(s)
	mean /= maxf(1.0, float(samples.size()))
	test["gain"] = snappedf(mean, 0.01)
	if mean >= float(experiment.get("pass_gain", 15.0)):
		_history(world, c, {"event": "test_passed", "gain": test["gain"]})
		_grant(world, concept_id, c)
		return
	var rounds := int(test.get("rounds", 1))
	if rounds < TEST_ROUNDS:
		# Rain can hide the difference; keep measuring.
		test["rounds"] = rounds + 1
		test["until"] = world.clock.tick + int(float(experiment.get("test_days", 3)) * float(world.clock.ticks_per_day))
		_history(world, c, {"event": "test_inconclusive", "gain": test["gain"]})
		return
	_history(world, c, {"event": "test_failed", "gain": test["gain"]})
	var sites := world.store("sites")
	if sites.has(int(c.get("site", 0))):
		(sites[int(c.get("site", 0))] as Dictionary)["works"] = false
	c["state"] = "accepted"
	c["site"] = 0
	world.emit("experiment_failed", {"concept": concept_id, "mode": "no_gain", "finding": "", "site": 0})


func _grant(world: SimWorld, concept_id: String, c: Dictionary) -> void:
	var def: Dictionary = Defs.concepts[concept_id]
	var specialist := int(c.get("specialist", 0))
	for design in def.get("grants", []):
		_learn(world, specialist, str(design), MASTER)
		world.emit("design_granted", {"concept": concept_id, "design": str(design), "citizen": specialist})
	c["state"] = "known"
	c["known_tick"] = world.clock.tick
	var citizens := world.store("citizens")
	if citizens.has(specialist):
		var record: Dictionary = citizens[specialist]
		record["trust"] = snappedf(clampf(float(record.get("trust", 50.0)) + GRANT_TRUST, 0.0, 100.0), 0.01)
		VillageSystem.add_trust(world, GRANT_TRUST, "Your idea worked: %s" % _concept_name(concept_id).to_lower())
		CitizenSystem._note(record, world.clock.tick, "design_granted",
			"Worked out the %s. It is ours now." % _concept_name(concept_id).to_lower())


static func _learn(world: SimWorld, citizen_id: int, design: String, level: float) -> void:
	var citizens := world.store("citizens")
	if not citizens.has(citizen_id):
		return
	var record: Dictionary = citizens[citizen_id]
	var knows: Dictionary = record.get("knows", {})
	knows[design] = maxf(float(knows.get(design, 0.0)), level)
	record["knows"] = knows
	record["knows_since_" + design] = int(record.get("knows_since_" + design, world.clock.tick))


## A known concept whose designs nobody present holds (and nobody wrote down) is
## lost; Wren still remembers the idea, so it can be pitched again.
func _check_loss(world: SimWorld) -> void:
	var concepts: Dictionary = store(world)["concepts"]
	for concept_id in _sorted(concepts.keys()):
		var c: Dictionary = concepts[concept_id]
		if str(c.get("state", "")) != "known":
			continue
		var def: Dictionary = Defs.concepts.get(concept_id, {})
		var grants: Array = def.get("grants", [])
		if grants.is_empty():
			continue
		var kept := false
		for design in grants:
			if not holders(world, str(design)).is_empty() or recorded(world, str(design)):
				kept = true
		if kept:
			continue
		c["state"] = "remembered"
		c["specialist"] = 0
		_history(world, c, {"event": "lost"})
		for design in grants:
			world.emit("design_lost", {"concept": concept_id, "design": str(design)})


func _check_proposals(world: SimWorld) -> void:
	for concept_id in _sorted(Defs.concepts.keys()):
		var def: Dictionary = Defs.concepts[concept_id]
		if str(def.get("trigger", "")) != "proposal" or state_of(world, concept_id) != "latent":
			continue
		var proposal: Dictionary = def.get("proposal", {})
		var from_design := str(proposal.get("from_design", ""))
		var wait := int(float(proposal.get("after_days", 2.0)) * float(world.clock.ticks_per_day))
		for citizen_id in holders(world, from_design):
			if proficiency(world, citizen_id, from_design) < MASTER:
				continue
			var record: Dictionary = world.store("citizens")[citizen_id]
			var temperament: Dictionary = record.get("temperament", {})
			if float(temperament.get("curiosity", 0.0)) < float(proposal.get("min_curiosity", 1.0)):
				continue
			var since := int(record.get("knows_since_" + from_design, world.clock.tick))
			if world.clock.tick - since < wait:
				continue
			var c := concept(world, concept_id)
			c["state"] = "proposed"
			c["specialist"] = citizen_id
			_history(world, c, {"event": "proposed", "citizen": citizen_id})
			CitizenSystem._note(record, world.clock.tick, "proposal",
				"Had an idea: %s" % str(def.get("summary", "")))
			world.emit("concept_proposed", {"concept": concept_id, "citizen": citizen_id})
			break


# --- pitching ----------------------------------------------------------------

## The pitch score of an approach for a citizen (spec §3.2).
static func pitch_score(world: SimWorld, concept_id: String, citizen_id: int, approach: String) -> float:
	var def: Dictionary = Defs.concepts.get(concept_id, {})
	var spec: Dictionary = def.get("specialist", {})
	var record: Dictionary = world.store("citizens").get(citizen_id, {})
	var temperament: Dictionary = record.get("temperament", {})
	var skill := JobSystem.skill_level(world, citizen_id, str(spec.get("skill", "")))
	var axis := str(APPROACH_AXIS.get(approach, ""))
	return snappedf(0.35 * minf(skill / 8.0, 1.0) + 0.35 * float(temperament.get(axis, 0.0))
		+ 0.30 * float(record.get("trust", 50.0)) / 100.0, 0.001)


## Citizens who could take the concept on (present and skilled enough).
static func candidates(world: SimWorld, concept_id: String) -> Array[int]:
	var def: Dictionary = Defs.concepts.get(concept_id, {})
	var spec: Dictionary = def.get("specialist", {})
	var out: Array[int] = []
	for citizen_id in CitizenSystem.present(world):
		if JobSystem.skill_level(world, citizen_id, str(spec.get("skill", ""))) >= float(spec.get("min", 0.0)):
			out.append(citizen_id)
	return out


func _validate_pitch(world: SimWorld, cmd: SimCommand) -> String:
	var concept_id := str(cmd.args.get("concept", ""))
	if not Defs.concepts.has(concept_id):
		return "unknown concept: %s" % concept_id
	if state_of(world, concept_id) != "remembered":
		return "%s is not waiting for a specialist" % _concept_name(concept_id)
	# Big ideas from another world need the village to trust Ethan first.
	var needs_tier := str((Defs.concepts[concept_id] as Dictionary).get("village_trust", ""))
	if needs_tier != "" and not VillageSystem.at_least(world, needs_tier):
		return "the village does not trust you enough for this yet (needs %s)" % str(VillageSystem.tier_def(needs_tier)["name"])
	var citizen_id := int(cmd.args.get("citizen", 0))
	if not citizen_id in CitizenSystem.present(world):
		return "no such citizen here"
	if CrimeSystem.state_at_least(world, "suspicious") or SocialSystem.opinion_of_ethan(world, citizen_id) < -30.0:
		return "they won't hear your ideas while they suspect you"
	if not citizen_id in candidates(world, concept_id):
		var spec: Dictionary = (Defs.concepts[concept_id] as Dictionary).get("specialist", {})
		return "they lack the %s for it" % str(spec.get("skill", "skill"))
	if not APPROACH_AXIS.has(str(cmd.args.get("approach", ""))):
		return "unknown approach"
	var refused: Dictionary = concept(world, concept_id).get("refused", {})
	var key := str(citizen_id)
	if refused.has(key) and world.clock.tick - int(refused[key]) < world.clock.ticks_per_day:
		return "they will not hear it again today"
	return ""


func _apply_pitch(world: SimWorld, cmd: SimCommand) -> void:
	var concept_id := str(cmd.args.get("concept", ""))
	var citizen_id := int(cmd.args.get("citizen", 0))
	var approach := str(cmd.args.get("approach", ""))
	var c := concept(world, concept_id)
	var score := pitch_score(world, concept_id, citizen_id, approach)
	var record: Dictionary = world.store("citizens")[citizen_id]
	var accepted := score >= PITCH_ACCEPT
	_history(world, c, {"event": "pitch", "citizen": citizen_id, "approach": approach,
		"score": score, "accepted": accepted})
	if not accepted:
		var refused: Dictionary = c.get("refused", {})
		refused[str(citizen_id)] = world.clock.tick
		c["refused"] = refused
		record["trust"] = snappedf(clampf(float(record.get("trust", 50.0)) - REFUSAL_TRUST, 0.0, 100.0), 0.01)
		VillageSystem.add_trust(world, -1.0, "They turned down your idea about %s" % _concept_name(concept_id).to_lower())
		CitizenSystem._note(record, world.clock.tick, "pitch_refused",
			"The little slime talked at me about %s. I wasn't convinced." % _concept_name(concept_id).to_lower())
		world.emit("concept_refused", {"concept": concept_id, "citizen": citizen_id, "score": score})
		return
	record["trust"] = snappedf(clampf(float(record.get("trust", 50.0)) + ACCEPT_TRUST, 0.0, 100.0), 0.01)
	c["specialist"] = citizen_id
	VillageSystem.add_trust(world, ACCEPT_TRUST, "They agreed to try your idea about %s" % _concept_name(concept_id).to_lower())
	CitizenSystem._note(record, world.clock.tick, "pitch_accepted",
		"Agreed to work out the little slime's idea: %s." % _concept_name(concept_id).to_lower())
	var def: Dictionary = Defs.concepts[concept_id]
	if (def.get("experiment", {}) as Dictionary).is_empty():
		# Nothing to prove (a design that was simply lost): they work it out.
		world.emit("concept_accepted", {"concept": concept_id, "citizen": citizen_id})
		_grant(world, concept_id, c)
		return
	c["state"] = "accepted"
	world.emit("concept_accepted", {"concept": concept_id, "citizen": citizen_id})


## Construction tells the concept that its prototype was staked.
static func experiment_staked(world: SimWorld, design_id: String, site_id: int) -> void:
	var concept_id := str(Defs.design(design_id).get("experiment", ""))
	if concept_id == "":
		return
	var c := concept(world, concept_id)
	c["state"] = "experiment"
	c["site"] = site_id
	_history(world, c, {"event": "staked", "site": site_id})


# --- lessons and records -----------------------------------------------------

func _validate_teach(world: SimWorld, cmd: SimCommand) -> String:
	var design := str(cmd.args.get("design", ""))
	if Defs.design(design).is_empty() or str(Defs.design(design).get("known", "start")) == "start":
		return "nothing to teach about %s" % design
	var teacher := int(cmd.args.get("teacher", 0))
	var student := int(cmd.args.get("student", 0))
	var present := CitizenSystem.present(world)
	if not teacher in present or not student in present:
		return "teacher and student must both be here"
	if teacher == student:
		return "they cannot teach themselves"
	if proficiency(world, student, design) > 0.0:
		return "they already know it"
	if proficiency(world, teacher, design) <= 0.0 and not (recorded(world, design) and literate(world, teacher)):
		return "the teacher does not know it"
	if _lesson_for(world, student, design) != 0:
		return "a lesson is already planned"
	return ""


func _apply_teach(world: SimWorld, cmd: SimCommand) -> void:
	var design := str(cmd.args.get("design", ""))
	var teacher := int(cmd.args.get("teacher", 0))
	var student := int(cmd.args.get("student", 0))
	var teaching := JobSystem.skill_level(world, teacher, "teaching")
	var record: Dictionary = world.store("citizens")[student]
	var curiosity := float((record.get("temperament", {}) as Dictionary).get("curiosity", 0.5))
	var hours := LESSON_BASE_HOURS * maxf(0.4, 1.2 - teaching / 20.0) * (1.2 - 0.4 * curiosity)
	_start_lesson(world, "teach", design, teacher, student, hours)


func _validate_record(world: SimWorld, cmd: SimCommand) -> String:
	var design := str(cmd.args.get("design", ""))
	if Defs.design(design).is_empty():
		return "unknown design"
	if recorded(world, design):
		return "it is already written down"
	var scribe := int(cmd.args.get("scribe", 0))
	if not scribe in CitizenSystem.present(world):
		return "no such scribe here"
	if not literate(world, scribe):
		return "they cannot write"
	var teachers := holders(world, design)
	teachers.erase(scribe)
	if teachers.is_empty() and proficiency(world, scribe, design) <= 0.0:
		return "nobody here can explain it"
	if _lesson_for(world, scribe, design) != 0:
		return "already being written"
	return ""


func _apply_record(world: SimWorld, cmd: SimCommand) -> void:
	var design := str(cmd.args.get("design", ""))
	var scribe := int(cmd.args.get("scribe", 0))
	var teachers := holders(world, design)
	teachers.erase(scribe)
	var teacher := scribe if teachers.is_empty() else _best_holder(world, design, teachers)
	_start_lesson(world, "record", design, teacher, scribe, RECORD_HOURS)


static func _best_holder(world: SimWorld, design: String, ids: Array[int]) -> int:
	var best := 0
	var best_p := -1.0
	for citizen_id in ids:
		var p := proficiency(world, citizen_id, design)
		if p > best_p:
			best_p = p
			best = citizen_id
	return best


func _start_lesson(world: SimWorld, mode: String, design: String, teacher: int, student: int, hours: float) -> void:
	var lesson_id: int = world.ids.next()
	var spot := _lesson_spot(world, design)
	var lesson := {
		"mode": mode, "design": design, "teacher": teacher, "student": student,
		"hours": snappedf(hours, 0.01), "progress": 0.0, "spot": Items.arr(spot),
		"jobs": [], "started": world.clock.tick,
	}
	var timeout := world.clock.ticks_per_day * 3
	var jobs: Array = []
	if teacher != student:
		jobs.append(JobSystem.create_job(world, "lesson", {
			"pos": spot, "target": lesson_id, "stage": "to_site", "skill": "teaching",
			"priority": LESSON_PRIORITY, "reserved_for": teacher, "timeout": timeout,
			"work_needed": JobSystem.work_seconds(world, hours),
		}))
	jobs.append(JobSystem.create_job(world, "attend", {
		"pos": spot, "target": lesson_id, "stage": "to_site",
		"skill": "scholarship" if mode == "record" else "",
		"priority": LESSON_PRIORITY, "reserved_for": student, "timeout": timeout,
		"work_needed": JobSystem.work_seconds(world, hours),
	}))
	lesson["jobs"] = jobs
	(world.store("lessons") as Dictionary)[lesson_id] = lesson
	world.emit("lesson_planned", {"lesson": lesson_id, "mode": mode, "design": design,
		"teacher": teacher, "student": student})


## Lessons happen at the works when there are any (learning on the channel),
## otherwise at the camp stores.
static func _lesson_spot(world: SimWorld, design: String) -> Vector3:
	var sites := world.store("sites")
	for key in _sorted(sites.keys()):
		var site: Dictionary = sites[key]
		if str(site.get("state", "")) != "complete":
			continue
		var site_design := str(site.get("design", ""))
		if site_design == design or str(Defs.design(site_design).get("known", "")) == str(Defs.design(design).get("known", "-")):
			var ends := IrrigationSystem.ends(site)
			return ends[0].lerp(ends[1], 0.5) + Vector3(0.0, 0.0, 1.5)
	return CitizenSystem.settlement_pos(world) + Vector3(3.0, 0.0, 3.0)


static func _lesson_for(world: SimWorld, student: int, design: String) -> int:
	var lessons: Dictionary = world.store("lessons")
	for key in lessons:
		var lesson: Dictionary = lessons[key]
		if int(lesson.get("student", 0)) == student and str(lesson.get("design", "")) == design:
			return int(key)
	return 0


static func _at_spot(world: SimWorld, citizen_id: int, lesson: Dictionary, kind: String) -> bool:
	var citizens := world.store("citizens")
	if not citizens.has(citizen_id):
		return false
	var record: Dictionary = citizens[citizen_id]
	var job_id := int(record.get("job", 0))
	var jobs := world.store("jobs")
	if job_id == 0 or not jobs.has(job_id):
		return false
	var job: Dictionary = jobs[job_id]
	if str(job.get("kind", "")) != kind or str(job.get("stage", "")) != "at_spot":
		return false
	return _flat(Items.vec(record.get("pos", [])), Items.vec(lesson.get("spot", []))) <= LESSON_REACH


## Teacher's job: walk to the spot, then teach while the student is there.
func _step_lesson(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	var lessons: Dictionary = world.store("lessons")
	var lesson_id := int(job.get("target", 0))
	if not lessons.has(lesson_id):
		JobSystem.complete(world, job_id)
		return
	var lesson: Dictionary = lessons[lesson_id]
	var spot := Items.vec(lesson.get("spot", []))
	if JobSystem._flat_dist(Items.vec(record.get("pos", [])), spot) > LESSON_REACH - 0.5:
		job["stage"] = "to_site"
		JobSystem._walk_to(world, record, spot)
		return
	job["stage"] = "at_spot"
	if not _at_spot(world, int(lesson.get("student", 0)), lesson, "attend"):
		return
	_advance(world, lesson_id, lesson)


## Student's job: walk to the spot and wait there. Records are written by the
## scribe alone when the scribe holds the design (or reads an old record).
func _step_attend(world: SimWorld, job_id: int, job: Dictionary, citizen_id: int, record: Dictionary) -> void:
	var lessons: Dictionary = world.store("lessons")
	var lesson_id := int(job.get("target", 0))
	if not lessons.has(lesson_id):
		JobSystem.complete(world, job_id)
		return
	var lesson: Dictionary = lessons[lesson_id]
	var spot := Items.vec(lesson.get("spot", []))
	if JobSystem._flat_dist(Items.vec(record.get("pos", [])), spot) > LESSON_REACH - 0.5:
		job["stage"] = "to_site"
		JobSystem._walk_to(world, record, spot)
		return
	job["stage"] = "at_spot"
	if int(lesson.get("teacher", 0)) == citizen_id:
		_advance(world, lesson_id, lesson)


func _advance(world: SimWorld, lesson_id: int, lesson: Dictionary) -> void:
	var per_tick := 1.0 / maxf(1.0, float(lesson.get("hours", 1.0)) * float(HOUR))
	lesson["progress"] = minf(1.0, float(lesson.get("progress", 0.0)) + per_tick)
	for job_id in lesson.get("jobs", []):
		var jobs := world.store("jobs")
		if jobs.has(int(job_id)):
			var job: Dictionary = jobs[int(job_id)]
			job["work"] = float(job.get("work_needed", 0.0)) * float(lesson["progress"])
	if float(lesson["progress"]) < 1.0:
		return
	var design := str(lesson.get("design", ""))
	var student := int(lesson.get("student", 0))
	var teacher := int(lesson.get("teacher", 0))
	if str(lesson.get("mode", "")) == "record":
		(store(world)["records"] as Dictionary)[design] = world.clock.tick
		world.emit("design_recorded", {"design": design, "scribe": student, "teacher": teacher})
	else:
		_learn(world, student, design, STUDENT_PROFICIENCY)
		var citizens := world.store("citizens")
		if citizens.has(student):
			CitizenSystem._note(citizens[student], world.clock.tick, "learned",
				"Learned to build a %s." % str(Defs.design(design).get("name", design)).to_lower())
		world.emit("design_taught", {"design": design, "teacher": teacher, "student": student})
	_end_lesson(world, lesson_id, lesson)


func _end_lesson(world: SimWorld, lesson_id: int, lesson: Dictionary) -> void:
	(world.store("lessons") as Dictionary).erase(lesson_id)
	for job_id in lesson.get("jobs", []):
		var jobs := world.store("jobs")
		if not jobs.has(int(job_id)):
			continue
		var job: Dictionary = jobs[int(job_id)]
		if int(job.get("claimant", 0)) != 0:
			JobSystem.complete(world, int(job_id))
		else:
			jobs.erase(int(job_id))


## Drop lessons whose teacher or student has gone.
func _check_lessons(world: SimWorld) -> void:
	var lessons: Dictionary = world.store("lessons")
	var present := CitizenSystem.present(world)
	for key in _sorted(lessons.keys()):
		var lesson: Dictionary = lessons[key]
		if int(lesson.get("teacher", 0)) in present and int(lesson.get("student", 0)) in present:
			continue
		_end_lesson(world, int(key), lesson)
		world.emit("lesson_cancelled", {"lesson": int(key)})


# --- debug -------------------------------------------------------------------

func _validate_grant(world: SimWorld, cmd: SimCommand) -> String:
	if cmd.actor != 0:
		return "grant_design is a debug command"
	if not world.store("citizens").has(int(cmd.args.get("citizen", 0))):
		return "no such citizen"
	if Defs.design(str(cmd.args.get("design", ""))).is_empty():
		return "unknown design"
	return ""


func _apply_grant(world: SimWorld, cmd: SimCommand) -> void:
	var design := str(cmd.args.get("design", ""))
	_learn(world, int(cmd.args.get("citizen", 0)), design, float(cmd.args.get("level", MASTER)))
	var concept_id := str(Defs.design(design).get("known", ""))
	if Defs.concepts.has(concept_id):
		var c := concept(world, concept_id)
		c["state"] = "known"
		c["known_tick"] = world.clock.tick
		if int(c.get("specialist", 0)) == 0:
			c["specialist"] = int(cmd.args.get("citizen", 0))


# --- helpers -----------------------------------------------------------------

static func _history(world: SimWorld, c: Dictionary, entry: Dictionary) -> void:
	var history: Array = c.get("history", [])
	entry["tick"] = world.clock.tick
	history.append(entry)
	while history.size() > 24:
		history.pop_front()
	c["history"] = history


static func _concept_name(concept_id: String) -> String:
	return str((Defs.concepts.get(concept_id, {}) as Dictionary).get("name", concept_id))


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _sorted(keys: Array) -> Array:
	var out := keys.duplicate()
	out.sort()
	return out
