class_name CitizenSystem
extends SimSystem

## M2 citizen agents. Owns the settlement flag and the citizen records, and
## advances each present citizen's needs, mood, movement and activity once every
## cadence ticks (DT = 10 ticks). All state lives in the world's plain-data
## stores so the simulation stays saveable and deterministic.

const MEAL_MOOD_BONUS := 5.0
const MEAL_BONUS_HOURS := 6.0
const DT := 10
const FOUND_RADIUS := 6.0
const SETTLEMENT_RADIUS := 25.0
const SLEEP_RADIUS := 9.0
const ARRIVE_DIST := 0.6
const SOCIAL_DIST := 2.0
const STOCKPILE_RADIUS := 4.0


const PARTY_FOLLOW := 2.5   ## how close party members keep to Ethan
const NAP_REST := 35.0     ## below this rest a daytime nap starts to win
const WORK_BASE := 0.35    ## a waiting job's pull before purpose and village need
const ADULT_AGE := 14
const GRIEF_MOOD := 10.0   ## mourning a friend (CrimeSystem.on_learned_death)
const ROUTINE_SCORE := 1.25
## Personal speed while doing these (x walking speed).
const ACTIVITY_SPEED := {"play": 1.8, "tag_along": 1.4, "patrol": 0.85, "shadow": 1.3}

func _init() -> void:
	id = "citizens"
	cadence = DT


## Every present citizen id in ascending order.
static func present(world: SimWorld) -> Array[int]:
	var out: Array[int] = []
	var citizens := world.store("citizens")
	for key in citizens:
		var record: Dictionary = citizens[key]
		if str(record.get("status", "present")) == "present":
			out.append(int(key))
	out.sort()
	return out


## The id of the citizen with def key (e.g. "mira"), or 0 when absent.
static func by_key(world: SimWorld, key: String) -> int:
	var citizens := world.store("citizens")
	for id in citizens:
		var record: Dictionary = citizens[id]
		if str(record.get("key", "")) == key:
			return int(id)
	return 0


## The settlement centre, or the origin before one is founded.
static func settlement_pos(world: SimWorld) -> Vector3:
	var data: Variant = world.flags.get("settlement", {})
	if typeof(data) != TYPE_DICTIONARY:
		return Vector3.ZERO
	return Items.vec((data as Dictionary).get("pos", []))


## Make sure the citizen has its carry and tool containers. Older saves predate
## them, so this also runs lazily from tick(); ids are recorded on the citizen.
static func ensure_containers(world: SimWorld, record: Dictionary, id: int) -> void:
	var containers := world.store("containers")
	var pos := Items.vec(record.get("pos", []))
	var carry := int(record.get("carry", 0))
	if carry == 0 or not containers.has(carry):
		carry = Items.make_container(world, "carry", pos, 0.0, 1, id, "Carry")
		record["carry"] = carry
	var slot := int(record.get("tool_slot", 0))
	if slot == 0 or not containers.has(slot):
		slot = Items.make_container(world, "tool", pos, 0.0, 1, id, "Tool")
		record["tool_slot"] = slot


## Send the citizen to pos along a nav path. The path is stored on the record
## (and saved); movement follows its waypoints, falling back to straight-line
## walking when it is empty.
static func walk_to(world: SimWorld, record: Dictionary, pos: Vector3) -> void:
	var from_pos := Items.vec(record.get("pos", []))
	var target := _qv(ConstructionSystem.clear_spot(world, pos, from_pos, true))
	record["target"] = Items.arr(target)
	var from := Items.vec(record.get("pos", []))
	record["path"] = around_fires(world, from, SimNav.shared().find_path(from, target), target)


func register_commands(registry: CommandRegistry) -> void:
	registry.register("found_settlement", _validate_found_settlement, _apply_found_settlement)
	registry.register("set_need", _validate_set_need, _apply_set_need)
	registry.register("citizen_hold", _validate_hold, _apply_hold)


## Story moments (someone calling Ethan over, a conversation) hold a villager
## in place for a few ticks; the presentation refreshes the hold while it lasts.
func _validate_hold(world: SimWorld, cmd: SimCommand) -> String:
	var citizens := world.store("citizens")
	if not citizens.has(int(cmd.args.get("citizen", 0))):
		return "no such citizen"
	return ""


func _apply_hold(world: SimWorld, cmd: SimCommand) -> void:
	var record: Dictionary = world.store("citizens")[int(cmd.args.get("citizen", 0))]
	record["hold_until"] = world.clock.tick + clampi(int(cmd.args.get("ticks", 30)), 1, 600)


func _validate_found_settlement(world: SimWorld, cmd: SimCommand) -> String:
	if cmd.actor != 0:
		return "found_settlement is a system command"
	if world.flags.has("settlement"):
		return "settlement is already founded"
	return ""


func _apply_found_settlement(world: SimWorld, cmd: SimCommand) -> void:
	var pos := _qv(Items.vec(cmd.args.get("pos", [])))
	var max_stacks := maxi(4, int(PI * 16.0 / 0.81))
	var stockpile := Items.make_container(world, "stockpile", pos, STOCKPILE_RADIUS, max_stacks, -1, "Camp stores")
	if bool(cmd.args.get("food", true)):
		Items.spawn_in(world, stockpile, "berries", 40)
		Items.spawn_in(world, stockpile, "root", 30)
		Items.spawn_in(world, stockpile, "dried_meat", 20)
	# Starting tools (M3 spec §6).
	Items.spawn_in(world, stockpile, "axe_iron", 2)
	Items.spawn_in(world, stockpile, "pick_iron", 1)
	Items.spawn_in(world, stockpile, "saw_iron", 1)
	Items.spawn_in(world, stockpile, "axe_stone", 1)
	# M5: seed for the first fields and hoes to till them.
	Items.spawn_in(world, stockpile, "seed_grain", 40)
	Items.spawn_in(world, stockpile, "hoe_iron", 2)
	world.flags["settlement"] = {
		"pos": Items.arr(pos),
		"radius": SETTLEMENT_RADIUS,
		"stockpile": stockpile,
	}
	_spawn_starting_citizens(world, pos)
	NatureSystem.adopt(world, pos)
	WeatherSystem.locate_water(world, pos)
	IrrigationSystem.locate_river(world, pos)
	KnowledgeSystem.ensure_started(world)
	# M4: the camp sawpit is a complete building placed through construction, so
	# its workshop, site record and events all take the normal path.
	if bool(cmd.args.get("sawpit", true)):
		ConstructionSystem.place_complete(world, "sawpit", pos + WorkshopSystem.SAWPIT_OFFSET, 0.0)
	world.emit("settlement_founded", {"pos": Items.arr(pos), "stockpile": stockpile})


func _spawn_starting_citizens(world: SimWorld, pos: Vector3) -> void:
	var keys: Array[String] = []
	for key in Defs.citizens:
		var definition: Dictionary = Defs.citizens[key]
		if str(definition.get("arrives", "start")) == "start":
			keys.append(str(key))
	keys.sort()
	var citizens := world.store("citizens")
	var rng := world.rng("citizens")
	var n := keys.size()
	for i in n:
		var angle := float(i) * TAU / float(n)
		var at := Vector3(pos.x + cos(angle) * FOUND_RADIUS, pos.y, pos.z + sin(angle) * FOUND_RADIUS)
		var citizen_id: int = world.ids.next()
		var record: Dictionary = _make_record(keys[i], at, rng)
		citizens[citizen_id] = record
		ensure_containers(world, record, citizen_id)


func _make_record(key: String, at: Vector3, rng: SimRng) -> Dictionary:
	var definition: Dictionary = Defs.citizens.get(key, {})
	var needs: Dictionary = {
		"food": _q(clampf(80.0 + rng.randf_range(-2.0, 2.0), 0.0, 100.0)),
		"rest": _q(clampf(80.0 + rng.randf_range(-2.0, 2.0), 0.0, 100.0)),
		"social": _q(clampf(70.0 + rng.randf_range(-2.0, 2.0), 0.0, 100.0)),
		"safety": _q(clampf(70.0 + rng.randf_range(-2.0, 2.0), 0.0, 100.0)),
		"purpose": _q(clampf(60.0 + rng.randf_range(-2.0, 2.0), 0.0, 100.0)),
	}
	var temperament: Dictionary = {}
	var temperament_src: Dictionary = definition.get("temperament", {})
	for axis in Defs.temperament:
		temperament[str(axis)] = _q(float(temperament_src.get(axis, 0.5)))
	var skills: Dictionary = {}
	var skills_src: Dictionary = definition.get("skills", {})
	for skill_id in skills_src:
		skills[str(skill_id)] = _q(float(skills_src[skill_id]))
	return {
		"key": key,
		"name": str(definition.get("name", key)),
		"people": str(definition.get("people", "human")),
		"role": str(definition.get("role", "")),
		"pos": Items.arr(_qv(at)),
		"target": [],
		"path": [],
		"carry": 0,
		"tool_slot": 0,
		"job": 0,
		"activity": "idle",
		"until": 0,
		"partner": 0,
		"needs": needs,
		"mood": 0.0,
		"health": 100.0,
		"temperament": temperament,
		"skills": skills,
		"knows": {},
		"trust": 50.0,
		"loyalty": 50.0,
		"fear": 0.0,
		"opinions": {},
		"status": "present",
		"starving": 0,
		"unhappy": 0,
		"memory": [],
	}


func _validate_set_need(world: SimWorld, cmd: SimCommand) -> String:
	if cmd.actor != 0:
		return "set_need is a debug command"
	var citizen := int(cmd.args.get("citizen", 0))
	if not world.store("citizens").has(citizen):
		return "no such citizen"
	var need := str(cmd.args.get("need", ""))
	if not Defs.needs.has(need):
		return "unknown need: %s" % need
	return ""


func _apply_set_need(world: SimWorld, cmd: SimCommand) -> void:
	var citizen := int(cmd.args.get("citizen", 0))
	var record: Dictionary = world.store("citizens")[citizen]
	var needs: Dictionary = record.get("needs", {})
	needs[str(cmd.args.get("need", ""))] = _q(clampf(float(cmd.args.get("value", 0.0)), 0.0, 100.0))
	record["needs"] = needs


func tick(world: SimWorld) -> void:
	var citizens := world.store("citizens")
	var tpd := float(world.clock.ticks_per_day)
	var tph := tpd / 24.0
	for id in present(world):
		if not citizens.has(id):
			continue
		var record: Dictionary = citizens[id]
		if str(record.get("status", "present")) != "present":
			continue
		ensure_containers(world, record, id)
		_update_needs(record, world, tpd, tph)
		if _update_mood_health(record, world, id, tpd, tph):
			continue
		if str(record.get("activity", "")) == "down":
			continue   # knocked down (CrimeSystem): lies there until they come round
		if world.clock.tick < int(record.get("hold_until", 0)):
			continue   # talking with Ethan: needs tick on, feet and plans wait
		if _to_funeral(record, world, id):
			_move(record, world, id)
			continue
		if VillageSystem.in_party(world, id):
			record["with_ethan"] = world.clock.tick   # evidence if they never come back
			_party_tick(record, world, id, tph)
			continue
		var job_id := int(record.get("job", 0))
		if job_id != 0:
			if _critical_need(record):
				# Hunger and exhaustion outrank work; drop the job and decide again.
				JobSystem.release(world, job_id, "needs")
				record["target"] = []
				record["path"] = []
				_set_activity(world, record, id, "idle")
			else:
				_move(record, world, id)
				continue
		_move(record, world, id)
		_socialise_arrival(record, world, citizens, id)
		_decide(record, world, citizens, id, tph)


# --- needs --------------------------------------------------------------------

func _update_needs(record: Dictionary, world: SimWorld, tpd: float, tph: float) -> void:
	var needs: Dictionary = record.get("needs", {})
	var activity := str(record.get("activity", "idle"))
	var food := float(needs.get("food", 0.0))
	var rest := float(needs.get("rest", 0.0))
	var social := float(needs.get("social", 0.0))
	var safety := float(needs.get("safety", 0.0))
	var purpose := float(needs.get("purpose", 0.0))

	food -= float(Defs.need("food").get("decay_per_day", 0.0)) * float(DT) / tpd
	if activity == "sleep":
		var restore := 100.0 / (8.0 * tph) * float(DT)
		# A real bed recovers rest 25% faster than the camp ring.
		if ConstructionSystem.is_bed_site(world, int(record.get("bed", 0))):
			restore *= 1.25
		rest += restore
	else:
		rest -= float(Defs.need("rest").get("decay_per_day", 0.0)) * float(DT) / tpd
	if activity in ["socialise", "listen", "storytell", "mourn"]:
		social += 100.0 / (2.0 * tph) * float(DT)
	else:
		social -= float(Defs.need("social").get("decay_per_day", 0.0)) * float(DT) / tpd
	if activity in ["work", "job", "cook", "watch", "patrol", "storytell", "whittle"]:
		purpose += 100.0 / (3.0 * tph) * float(DT)
	else:
		purpose -= float(Defs.need("purpose").get("decay_per_day", 0.0)) * float(DT) / tpd
	safety += (70.0 - safety) * 0.005 * float(DT)

	needs["food"] = _q(clampf(food, 0.0, 100.0))
	needs["rest"] = _q(clampf(rest, 0.0, 100.0))
	needs["social"] = _q(clampf(social, 0.0, 100.0))
	needs["safety"] = _q(clampf(safety, 0.0, 100.0))
	needs["purpose"] = _q(clampf(purpose, 0.0, 100.0))
	record["needs"] = needs


## Recomputes mood, tracks starving/unhappy counters and health, and returns
## true when the citizen has just departed.
func _update_mood_health(record: Dictionary, world: SimWorld, id: int, tpd: float, tph: float) -> bool:
	var needs: Dictionary = record.get("needs", {})
	var food := float(needs.get("food", 0.0))
	var rest := float(needs.get("rest", 0.0))
	var social := float(needs.get("social", 0.0))
	var safety := float(needs.get("safety", 0.0))
	var purpose := float(needs.get("purpose", 0.0))
	var critical := float(Defs.need("food").get("critical", 15.0))

	var mood := food * 0.3 + rest * 0.25 + social * 0.15 + safety * 0.15 + purpose * 0.15
	if food < critical:
		mood -= 45.0
	if world.clock.tick < int(record.get("meal_bonus_until", 0)):
		mood += MEAL_MOOD_BONUS
	if world.clock.tick < int(record.get("grief_until", 0)):
		mood -= GRIEF_MOOD
	mood -= float(record.get("fear", 0.0)) * 0.25
	mood = clampf(mood, 0.0, 100.0)
	record["mood"] = _q(mood)

	var starving := int(record.get("starving", 0))
	if food < critical:
		starving += DT
	else:
		starving = 0
	record["starving"] = starving

	var health := float(record.get("health", 100.0))
	if starving > 0:
		health -= 0.5 * float(DT) / tph
	record["health"] = _q(clampf(health, 0.0, 100.0))

	var unhappy := int(record.get("unhappy", 0))
	if mood < 25.0:
		unhappy += DT
	else:
		unhappy = maxi(0, unhappy - DT)
	record["unhappy"] = unhappy

	if unhappy >= 2 * world.clock.ticks_per_day:
		record["status"] = "departed"
		record["target"] = []
		record["partner"] = 0
		_set_activity(world, record, id, "leaving")
		_note(record, world.clock.tick, "departed", "%s left the settlement." % str(record.get("name", "")))
		world.emit("citizen_departed", {"id": id})
		return true
	return false


func _critical_need(record: Dictionary) -> bool:
	var needs: Dictionary = record.get("needs", {})
	var food := float(needs.get("food", 100.0))
	var rest := float(needs.get("rest", 100.0))
	return food < float(Defs.need("food").get("critical", 15.0)) \
		or rest < float(Defs.need("rest").get("critical", 10.0))


# --- movement -----------------------------------------------------------------

func _move(record: Dictionary, world: SimWorld, id: int) -> void:
	var target_arr: Array = record.get("target", [])
	if target_arr.size() < 3:
		return
	var target := Items.vec(target_arr)
	var path: Array = record.get("path", [])

	# Drop waypoints already reached, then steer at the next one. The final
	# waypoint is the target itself, so an exhausted path walks straight in.
	while not path.is_empty():
		var wp: Array = path[0]
		if wp.size() < 2:
			path.pop_front()
			continue
		var here := Items.vec(record.get("pos", []))
		if _flat_dist(here, Vector3(float(wp[0]), here.y, float(wp[1]))) > ARRIVE_DIST:
			break
		path.pop_front()
	var goal := target
	if not path.is_empty():
		var next: Array = path[0]
		goal = Vector3(float(next[0]), target.y, float(next[1]))

	var pos := Items.vec(record.get("pos", []))
	var dx := goal.x - pos.x
	var dz := goal.z - pos.z
	var dist := sqrt(dx * dx + dz * dz)
	if dist <= ARRIVE_DIST:
		record["path"] = path
		if not path.is_empty():
			path.pop_front()
			record["path"] = path
			return
		record["target"] = []
		_arrive(record, world, id)
		return
	var step := _speed(record) * Sim.TICK_SECONDS * float(DT)
	var travel := minf(step, dist)
	var next_pos := Vector3(pos.x + dx / dist * travel, target.y, pos.z + dz / dist * travel)
	record["pos"] = Items.arr(_qv(next_pos))
	record["path"] = path
	if dist - travel <= ARRIVE_DIST:
		if not path.is_empty():
			path.pop_front()
			record["path"] = path
			return
		record["target"] = []
		_arrive(record, world, id)


static func _flat_dist(a: Vector3, b: Vector3) -> float:
	var dx := a.x - b.x
	var dz := a.z - b.z
	return sqrt(dx * dx + dz * dz)


func _arrive(record: Dictionary, world: SimWorld, id: int) -> void:
	if str(record.get("activity", "")) == "eat":
		_eat(record, world, id)


func _speed(record: Dictionary) -> float:
	var people := str(record.get("people", "human"))
	var definition: Dictionary = Defs.peoples.get(people, {})
	var speed := float(definition.get("speed", 1.4)) * float(ACTIVITY_SPEED.get(str(record.get("activity", "")), 1.0))
	if bool(record.get("injured", false)):
		speed *= 0.6
	elif float(record.get("fear", 0.0)) > 40.0:
		speed *= 1.3   # scared people hurry
	return speed


func _eat(record: Dictionary, world: SimWorld, id: int) -> void:
	var stockpile := int(record.get("eat_at", 0))
	if not _stockpile_has_food(world, stockpile):
		stockpile = _food_stockpile(world, record)
	var best := ""
	var best_nutrition := -1.0
	var items := world.store("items")
	for item_id in Items.stacks_in(world, stockpile):
		var item: Dictionary = items[item_id]
		if int(item.get("count", 0)) <= 0:
			continue
		var def_id := str(item.get("def", ""))
		var definition: Dictionary = Defs.item(def_id)
		if str(definition.get("category", "")) != "food":
			continue
		var nutrition := float(definition.get("nutrition", 0.0))
		if nutrition > best_nutrition:
			best_nutrition = nutrition
			best = def_id
	# Eat from the stockpile the citizen walked to, not from anywhere.
	if best == "" or not WorkshopSystem._take_from_container(world, stockpile, best, 1):
		_set_activity(world, record, id, "idle")
		return
	var needs: Dictionary = record.get("needs", {})
	var nutrition := float(Defs.item(best).get("nutrition", 0.0))
	needs["food"] = _q(clampf(float(needs.get("food", 0.0)) + nutrition * 2.0, 0.0, 100.0))
	record["needs"] = needs
	if (Defs.item(best).get("tags", []) as Array).has("meal"):
		record["meal_bonus_until"] = world.clock.tick + int(MEAL_BONUS_HOURS * float(world.clock.ticks_per_day) / 24.0)
	world.emit("citizen_ate", {"id": id, "def": best})


# --- socialising --------------------------------------------------------------

func _socialise_arrival(record: Dictionary, world: SimWorld, citizens: Dictionary, id: int) -> void:
	if str(record.get("activity", "")) != "socialise":
		return
	var partner := int(record.get("partner", 0))
	if partner == 0 or not citizens.has(partner):
		record["partner"] = 0
		return
	var other: Dictionary = citizens[partner]
	if str(other.get("status", "present")) != "present" or str(other.get("activity", "")) != "socialise":
		record["partner"] = 0
		return
	if bool(record.get("met", false)):
		return   # already talking; the session runs until "until"
	var here := Items.vec(record.get("pos", []))
	var there := Items.vec(other.get("pos", []))
	if here.distance_to(there) > SOCIAL_DIST:
		return

	# They meet: one opinion gain and one memory per session, then they talk
	# for half an hour of game time (social restores while socialising).
	var mine: Dictionary = record.get("opinions", {})
	var theirs: Dictionary = other.get("opinions", {})
	mine[str(partner)] = _q(clampf(float(mine.get(str(partner), 0.0)) + 1.0, -100.0, 100.0))
	theirs[str(id)] = _q(clampf(float(theirs.get(str(id), 0.0)) + 1.0, -100.0, 100.0))
	record["opinions"] = mine
	other["opinions"] = theirs
	_note(record, world.clock.tick, "social", "talked with %s" % str(other.get("name", "")))
	_note(other, world.clock.tick, "social", "talked with %s" % str(record.get("name", "")))
	SocialSystem.on_chat(world, id, partner)   # gossip, or an argument
	var tph := float(world.clock.ticks_per_day) / 24.0
	var talk_until := world.clock.tick + int(ceil(0.5 * tph))
	for r: Dictionary in [record, other]:
		r["met"] = true
		r["target"] = []
		r["path"] = []
		r["until"] = talk_until


# --- decisions ----------------------------------------------------------------

func _decide(record: Dictionary, world: SimWorld, citizens: Dictionary, id: int, tph: float) -> void:
	var target_arr: Array = record.get("target", [])
	if target_arr.size() >= 3:
		return
	var needs: Dictionary = record.get("needs", {})
	var food := float(needs.get("food", 0.0))
	var critical := float(Defs.need("food").get("critical", 15.0))
	var urgent := food < critical and str(record.get("activity", "")) != "eat"
	if not urgent and world.clock.tick < int(record.get("until", 0)):
		# Idle chatter gives way when Granny Wen starts a story.
		if str(record.get("activity", "")) in ["socialise", "rest", "idle", "wander"]:
			var call := _routine(record, world, id, world.clock.hour_f())
			if str(call.get("activity", "")) == "listen":
				var partner: Dictionary = citizens.get(int(record.get("partner", 0)), {})
				if not partner.is_empty() and int(partner.get("partner", 0)) == id:
					partner["partner"] = 0
				record["partner"] = 0
				_aim(world, record, call["pos"])
				_set_activity(world, record, id, "listen")
				record["until"] = int(call["until"])
		return

	var rest := float(needs.get("rest", 0.0))
	var social := float(needs.get("social", 0.0))
	var purpose := float(needs.get("purpose", 0.0))
	var temp: Dictionary = record.get("temperament", {})
	var warmth := float(temp.get("warmth", 0.5))
	var diligence := float(temp.get("diligence", 0.5))
	var hour := world.clock.hour_f()
	var stockpile := _food_stockpile(world, record)
	var now := world.clock.tick

	var eat_score := 0.0
	if food < 60.0 and _stockpile_has_food(world, stockpile):
		eat_score = (100.0 - food) / 100.0 * 1.6

	var key := str(record.get("key", ""))
	var night := hour >= 21.0 or hour < 5.5   # early risers are up from 5:30 (_wake_tick)
	if key == "rowan":
		night = hour >= 2.0 and hour < 9.5     # the night watch sleeps late
	var sleep_score := 0.0
	if night:
		sleep_score = 1.5
	else:
		# Daytime naps only when genuinely worn out.
		sleep_score = clampf((NAP_REST - rest) / NAP_REST, 0.0, 1.0) * 1.1

	var social_score := 0.0
	if hour >= 7.0 and hour <= 20.0:
		if not _social_partners(world, citizens, id).is_empty():
			social_score = (100.0 - social) / 100.0 * (0.6 + warmth * 0.6)

	# Work pulls hardest when there is real work waiting and the village is in
	# need (its most urgent need adds weight); children play instead.
	var work_score := 0.0
	var waiting_job := 0
	var adult := int((Defs.citizens.get(str(record.get("key", "")), {}) as Dictionary).get("age", 30)) >= ADULT_AGE
	if hour >= 7.0 and hour <= 19.0 and adult:
		var drive := (100.0 - purpose) / 100.0 * (0.5 + diligence * 0.6)
		waiting_job = JobSystem.best_job(world, id)
		if waiting_job != 0:
			work_score = WORK_BASE + drive * 0.7 + _village_push(world) * (0.5 + diligence * 0.5)
		else:
			work_score = drive * 0.4
	elif hour >= 7.0 and hour <= 19.0:
		# Children don't work, but they do turn up for their own lessons.
		var mine := JobSystem.best_job(world, id)
		if mine != 0 and int((world.store("jobs")[mine] as Dictionary).get("reserved_for", 0)) == id:
			waiting_job = mine
			work_score = WORK_BASE + 0.4

	var wander_score := 0.15
	if bool(record.get("injured", false)):
		work_score = 0.0   # wounds first: rest by the fire until Wen has seen to them
		wander_score = 0.0

	var routine := _routine(record, world, id, hour)
	var routine_score := 0.0
	if not routine.is_empty() and food > 25.0 and (rest > 20.0 or key == "rowan") and not bool(record.get("injured", false)):
		routine_score = ROUTINE_SCORE

	var rng := world.rng("citizens")
	var best := "wander"
	var best_score := -INF
	for option in ["eat", "sleep", "socialise", "work", "routine", "wander"]:
		var score := 0.0
		match option:
			"eat": score = eat_score
			"sleep": score = sleep_score
			"socialise": score = social_score
			"work": score = work_score
			"routine": score = routine_score if not routine.is_empty() else -INF
			"wander": score = wander_score
		score += rng.randf() * 0.05
		if score > best_score:
			best_score = score
			best = option

	match best:
		"eat":
			if not _stockpile_has_food(world, stockpile):
				_wander(record, world, id, tph)
				return
			record["eat_at"] = stockpile
			var eat_centre := _stockpile_pos(world, stockpile)
			var offset := Vector3(sin(float(id)) * 0.6, 0.0, cos(float(id)) * 0.6)
			_aim(world, record, Vector3(eat_centre.x + offset.x, eat_centre.y, eat_centre.z + offset.z))
			_set_activity(world, record, id, "eat")
			record["until"] = now + int(ceil(0.5 * tph))
		"sleep":
			var bed := ConstructionSystem.free_bed(world, id)
			if bed != 0:
				record["target"] = Items.arr(_qv(ConstructionSystem.bed_spot(world, bed, id)))
			else:
				record["bed"] = 0
				var sleep_centre := settlement_pos(world)
				var angle := _spot_angle(str(record.get("key", "")))
				_aim(world, record, Vector3(
					sleep_centre.x + cos(angle) * SLEEP_RADIUS, sleep_centre.y, sleep_centre.z + sin(angle) * SLEEP_RADIUS))
			if bed != 0:
				record["path"] = []
			_set_activity(world, record, id, "sleep")
			if night:
				record["until"] = _wake_tick(world, str(record.get("key", "")))
			else:
				record["until"] = now + int(ceil(2.0 * tph))
		"socialise":
			var partners := _social_partners(world, citizens, id)
			var partner := _best_partner(record, partners)
			if partner == 0:
				_wander(record, world, id, tph)
				return
			var other: Dictionary = citizens[partner]
			var mid := ConstructionSystem.clear_spot(world,
				(Items.vec(record.get("pos", [])) + Items.vec(other.get("pos", []))) * 0.5, Items.vec(record.get("pos", [])))
			var until := now + int(ceil(0.5 * tph))
			record["partner"] = partner
			other["partner"] = id
			record["met"] = false
			other["met"] = false
			_aim(world, record, mid)
			_aim(world, other, mid)
			record["until"] = until
			other["until"] = until
			_set_activity(world, record, id, "socialise")
			_set_activity(world, other, partner, "socialise")
		"routine":
			_aim(world, record, routine["pos"])
			_set_activity(world, record, id, str(routine["activity"]))
			record["until"] = int(routine["until"])
		"work":
			var job_id := waiting_job if waiting_job != 0 else JobSystem.best_job(world, id)
			if job_id != 0 and JobSystem.claim(world, job_id, id):
				record["job"] = job_id
				record["target"] = []
				record["path"] = []
				record["until"] = 0
				_set_activity(world, record, id, "job")
				# The new job needs no tool: hand back the one we were holding
				# if a stockpile is within reach.
				if str((world.store("jobs")[job_id] as Dictionary).get("tool", "")) == "":
					JobSystem.return_unused_tool(world, id)
				return
			JobSystem.return_unused_tool(world, id)
			_relax(record, world, id, tph)
		_:
			JobSystem.return_unused_tool(world, id)
			# Mostly settle somewhere sensible; only now and then stroll.
			if bool(record.get("injured", false)) or float(record.get("fear", 0.0)) > 40.0:
				_relax(record, world, id, tph)   # hurt or frightened: stay by the fire
			elif world.rng("citizens").randf() < 0.3:
				_wander(record, world, id, tph)
			else:
				_relax(record, world, id, tph)


## A funeral under way: everyone downs tools and stands at the graveside.
## True while they're there (or on the way).
func _to_funeral(record: Dictionary, world: SimWorld, id: int) -> bool:
	var funeral := CrimeSystem.current_funeral(world)
	if funeral.is_empty():
		return false
	if str(record.get("activity", "")) == "mourn":
		return true
	var job_id := int(record.get("job", 0))
	if job_id != 0:
		JobSystem.release(world, job_id, "funeral")
		record["job"] = 0
	if VillageSystem.in_party(world, id):
		VillageSystem.leave_party(world, id, "funeral")
	var grave := Items.vec(funeral.get("pos", []))
	var a := _spot_angle(str(record.get("key", "")))
	_aim(world, record, grave + Vector3(cos(a), 0.0, sin(a)) * 2.8)
	_set_activity(world, record, id, "mourn")
	record["until"] = int(funeral.get("end", world.clock.tick))
	return true


## Each villager's own habits (docs/NPC_AI.md §5.7): {activity, pos, until}
## when one is due now, else {}.
func _routine(record: Dictionary, world: SimWorld, id: int, hour: float) -> Dictionary:
	var key := str(record.get("key", ""))
	var now := world.clock.tick
	var tph := float(world.clock.ticks_per_day) / 24.0
	var centre := settlement_pos(world)
	var hearth := Vector3.INF
	var hearths := ConstructionSystem.sites_of(world, "hearth", "complete")
	if not hearths.is_empty():
		hearth = Items.vec((world.store("sites")[hearths[0]] as Dictionary).get("pos", []))
	elif world.flags.has("settlement"):
		hearth = centre   # the camp's first fire burns at its centre
	var a := _spot_angle(key)
	var short := now + int(ceil(0.25 * tph))
	match key:
		"mira":
			if hour >= 18.0 and hour < 19.0:   # walks the camp before dark
				var leg := int(floor(hour * 4.0)) % 4
				var ang := float(leg) * PI * 0.5 + 0.4
				return {"activity": "patrol", "pos": centre + Vector3(cos(ang), 0.0, sin(ang)) * 12.0, "until": short}
		"wen":
			if hour >= 20.0 and hour < 21.0 and hearth != Vector3.INF:   # stories by the fire
				return {"activity": "storytell", "pos": hearth + Vector3(2.4, 0.0, 0.0),
					"until": now + int(ceil((21.0 - hour) * tph))}
		"tom":
			if hour >= 15.0 and hour < 17.0:   # whittling on his log
				return {"activity": "whittle", "pos": centre + Vector3(cos(a), 0.0, sin(a)) * 6.0,
					"until": now + int(ceil((17.0 - hour) * tph))}
		"hana":
			if hearth != Vector3.INF and ((hour >= 11.0 and hour < 12.0) or (hour >= 17.0 and hour < 18.0)):
				return {"activity": "cook", "pos": hearth + Vector3(0.0, 0.0, 1.9), "until": short}
		"rowan":
			var shadow := SocialSystem.ethan_pos(world)
			if hour >= 9.5 and hour < 21.0 and shadow != Vector3.INF and _flat_dist(shadow, centre) < 40.0 \
					and CrimeSystem.state_at_least(world, "suspicious"):
				# The watch keeps a suspect in sight: a few paces behind, never close.
				return {"activity": "shadow", "pos": shadow + Vector3(cos(a), 0.0, sin(a)) * 6.0,
					"until": now + int(ceil(0.08 * tph))}
			if hour >= 21.0 or hour < 2.0:   # the night watch at the camp's edge
				var ang := fposmod(hour, 24.0) * 0.6
				return {"activity": "watch", "pos": centre + Vector3(cos(ang), 0.0, sin(ang)) * 16.0,
					"until": now + int(ceil(0.5 * tph))}
		"nina":
			if hour >= 8.0 and hour < 18.0:
				var ethan := SocialSystem.ethan_pos(world)
				if ethan != Vector3.INF and _flat_dist(ethan, centre) < 30.0 \
						and not CrimeSystem.state_at_least(world, "uneasy"):
					# The curious child trails after the strange slime.
					var back := ethan + Vector3(cos(a), 0.0, sin(a)) * 3.0
					return {"activity": "tag_along", "pos": back, "until": now + int(ceil(0.08 * tph))}
				var rng := world.rng("citizens")
				var ang := rng.randf_range(0.0, TAU)
				return {"activity": "play", "pos": centre + Vector3(cos(ang), 0.0, sin(ang)) * rng.randf_range(3.0, 10.0),
					"until": now + int(ceil(0.3 * tph))}
	# Everyone gathers for Granny Wen's stories.
	if hour >= 20.0 and hour < 21.0 and hearth != Vector3.INF and key != "wen" and key != "rowan":
		var wen: Dictionary = world.store("citizens").get(by_key(world, "wen"), {})
		if str(wen.get("activity", "")) == "storytell":
			return {"activity": "listen", "pos": hearth + Vector3(cos(a), 0.0, sin(a)) * 3.3,
				"until": now + int(ceil((21.0 - hour) * tph))}
	return {}


## A gathering party member: work near Ethan first, otherwise keep up with
## him; head home at dusk or when hunger or exhaustion bite.
func _party_tick(record: Dictionary, world: SimWorld, id: int, tph: float) -> void:
	var needs: Dictionary = record.get("needs", {})
	var job_id := int(record.get("job", 0))
	var why := ""
	if world.clock.hour() >= VillageSystem.PARTY_HOME_HOUR:
		why = "dusk"
	elif _critical_need(record) or float(needs.get("food", 100.0)) < 30.0 or float(needs.get("rest", 100.0)) < 20.0:
		why = "needs"
	if why != "":
		if job_id != 0:
			JobSystem.release(world, job_id, "party")
			record["job"] = 0
		record["target"] = []
		record["path"] = []
		_set_activity(world, record, id, "idle")
		VillageSystem.leave_party(world, id, why)
		return
	if job_id != 0:
		_move(record, world, id)
		return
	var ethan := VillageSystem.party_pos(world)
	var near_job := JobSystem.best_job_near(world, id, ethan, VillageSystem.PARTY_RADIUS)
	if near_job != 0 and JobSystem.claim(world, near_job, id):
		record["job"] = near_job
		record["target"] = []
		record["path"] = []
		_set_activity(world, record, id, "job")
		return
	# Keep up: a couple of metres off his shoulder, each member at their own angle.
	var angle := _spot_angle(str(record.get("key", ""))) + PI
	var spot := ethan + Vector3(cos(angle), 0.0, sin(angle)) * PARTY_FOLLOW
	var pos := Items.vec(record.get("pos", []))
	if _flat_dist(pos, spot) > PARTY_FOLLOW:
		var target_arr: Array = record.get("target", [])
		if target_arr.size() < 3 or _flat_dist(Items.vec(target_arr), spot) > PARTY_FOLLOW:
			walk_to(world, record, spot)
		_set_activity(world, record, id, "follow")
		_move(record, world, id)
	elif str(record.get("activity", "")) != "follow_wait":
		record["target"] = []
		record["path"] = []
		_set_activity(world, record, id, "follow_wait")


## How hard the village's most urgent need pushes people to work (0..0.4).
static func _village_push(world: SimWorld) -> float:
	var v: Dictionary = world.flags.get("village", {})
	var top: Array = v.get("top", [])
	if top.is_empty():
		return 0.0
	var need: Dictionary = (v.get("needs", {}) as Dictionary).get(top[0], {})
	return float(need.get("u", 0.0)) * 0.4


func _wander(record: Dictionary, world: SimWorld, id: int, tph: float) -> void:
	_go_to(record, world, id, 1.0, 15.0, "wander", world.clock.tick + int(ceil(1.0 * tph)))


func _go_to(record: Dictionary, world: SimWorld, id: int, min_dist: float, max_dist: float, activity: String, until: int) -> void:
	var centre := settlement_pos(world)
	var rng := world.rng("citizens")
	var angle := rng.randf_range(0.0, TAU)
	var dist := sqrt(rng.randf()) * (max_dist - min_dist) + min_dist
	_aim(world, record, Vector3(centre.x + cos(angle) * dist, centre.y, centre.z + sin(angle) * dist))
	_set_activity(world, record, id, activity)
	record["until"] = until


## Point the citizen at pos along a nav path, kept out of buildings and fire.
static func _aim(world: SimWorld, record: Dictionary, pos: Vector3) -> void:
	var from_pos := Items.vec(record.get("pos", []))
	var spot := ConstructionSystem.clear_spot(world, pos, from_pos)
	record["target"] = Items.arr(_qv(spot))
	record["path"] = around_fires(world, from_pos, SimNav.shared().find_path(from_pos, spot), spot)


const FIRE_CLEAR := 1.9   ## how wide a berth a walk gives a lit hearth (m)

## The nav grid knows terrain, not buildings: bend a path around any lit
## hearth it would cut through (one detour point beside the fire).
static func around_fires(world: SimWorld, from: Vector3, path: Array, target: Vector3) -> Array:
	var fires: Array[Vector2] = []
	var sites := world.store("sites")
	for key in sites:
		var site: Dictionary = sites[key]
		if str(site.get("state", "")) == "complete" \
				and bool((Defs.design(str(site.get("design", ""))).get("provides", {}) as Dictionary).get("hearth", false)):
			var c := Items.vec(site.get("pos", []))
			fires.append(Vector2(c.x, c.z))
	if fires.is_empty():
		return path
	var pts: Array = path.duplicate()
	if pts.is_empty():
		pts.append([target.x, target.z])
	var out: Array = []
	var prev := Vector2(from.x, from.z)
	for wp in pts:
		var next := Vector2(float(wp[0]), float(wp[1]))
		_detour(prev, next, fires, out, 3)
		out.append(wp)
		prev = next
	return out


## Append detour points so the leg a→b keeps FIRE_CLEAR from every fire;
## each new leg is checked again (depth-limited).
static func _detour(a: Vector2, b: Vector2, fires: Array[Vector2], out: Array, depth: int) -> void:
	if depth <= 0:
		return
	for c in fires:
		if b.distance_to(c) < FIRE_CLEAR * 0.9:
			continue   # the walk ends at the fire's edge on purpose (a cook)
		var seg := b - a
		var t := clampf((c - a).dot(seg) / maxf(seg.length_squared(), 0.0001), 0.0, 1.0)
		var closest := a + seg * t
		if closest.distance_to(c) >= FIRE_CLEAR:
			continue
		var side := closest - c
		if side.length_squared() < 0.0001:
			side = Vector2(-seg.y, seg.x)
		var d := c + side.normalized() * (FIRE_CLEAR + 0.5)
		_detour(a, d, fires, out, depth - 1)
		out.append([snappedf(d.x, 0.01), snappedf(d.y, 0.01)])
		_detour(d, b, fires, out, depth - 1)
		return


## Idle time spent like a person: by the fire if there is one, else near their
## own sleeping spot, for an hour or so (instead of pacing to random points).
func _relax(record: Dictionary, world: SimWorld, id: int, tph: float) -> void:
	var key := str(record.get("key", ""))
	var angle := _spot_angle(key)
	var centre := settlement_pos(world)
	var radius := SLEEP_RADIUS * 0.6
	var hearths := ConstructionSystem.sites_of(world, "hearth", "complete")
	if not hearths.is_empty():
		centre = Items.vec((world.store("sites")[hearths[0]] as Dictionary).get("pos", []))
		radius = 2.6 + float(SimRng.hash_string(key + "|ring") % 10) * 0.1
	var spot := Vector3(centre.x + cos(angle) * radius, centre.y, centre.z + sin(angle) * radius)
	_aim(world, record, spot)
	_set_activity(world, record, id, "rest")
	record["until"] = world.clock.tick + int(ceil(world.rng("citizens").randf_range(0.8, 1.6) * tph))


func _social_partners(world: SimWorld, citizens: Dictionary, id: int) -> Array[int]:
	var out: Array[int] = []
	for other in present(world):
		if other == id:
			continue
		var record: Dictionary = citizens[other]
		if str(record.get("activity", "")) in ["sleep", "down", "mourn", "storytell", "watch"]:
			continue
		# Someone mid-job or out with Ethan can't be pulled into a chat (it
		# left them "socialising" with a job they never went back to).
		if int(record.get("job", 0)) != 0 or VillageSystem.in_party(world, other):
			continue
		out.append(other)
	return out


func _best_partner(record: Dictionary, partners: Array[int]) -> int:
	if partners.is_empty():
		return 0
	var opinions: Dictionary = record.get("opinions", {})
	var best := partners[0]
	var best_opinion := float(opinions.get(str(best), 0.0))
	for partner in partners:
		var opinion := float(opinions.get(str(partner), 0.0))
		if opinion > best_opinion:
			best_opinion = opinion
			best = partner
	return best


# --- helpers ------------------------------------------------------------------

## Round a float to the precision JSON preserves, so a saved world loads back
## bit-for-bit and the simulation continues identically.
static func _q(value: float) -> float:
	return String.num(value, 4).to_float()


static func _qv(value: Vector3) -> Vector3:
	return Vector3(_q(value.x), _q(value.y), _q(value.z))


func _set_activity(world: SimWorld, record: Dictionary, id: int, activity: String) -> void:
	if str(record.get("activity", "")) == activity:
		record["activity"] = activity
		return
	record["activity"] = activity
	world.emit("citizen_activity", {"id": id, "activity": activity})


static func _note(record: Dictionary, tick: int, kind: String, text: String) -> void:
	var memory: Array = record.get("memory", [])
	memory.append({"tick": tick, "kind": kind, "text": text})
	while memory.size() > 8:
		memory.pop_front()
	record["memory"] = memory


func _spot_angle(key: String) -> float:
	var hashed := SimRng.hash_string(key) % 3600
	return float(hashed) / 3600.0 * TAU


## Morning for this citizen: everyone wakes between 5:30 and 7:00 (fixed per
## person), so the camp stirs gradually instead of all at once.
func _wake_tick(world: SimWorld, key: String) -> int:
	var wake_hour := 5.5 + float(SimRng.hash_string(key + "|wake") % 90) / 60.0
	if key == "rowan":
		wake_hour = 9.5   # he kept the night watch
	var tpd := float(world.clock.ticks_per_day)
	var total := world.clock.total_hours()
	var day_start: float = floor(total / 24.0) * 24.0
	var target: float = day_start + wake_hour
	if target <= total:
		target += 24.0
	return world.clock.tick + int(ceil((target - total) / 24.0 * tpd))


func _next_six(world: SimWorld) -> int:
	var tpd := float(world.clock.ticks_per_day)
	var total := world.clock.total_hours()
	var day_start: float = floor(total / 24.0) * 24.0
	var target: float = day_start + 6.0
	if target <= total:
		target += 24.0
	return world.clock.tick + int(ceil((target - total) / 24.0 * tpd))


## Where to eat: the camp stores while they hold food, else the nearest
## stockpile that does (the camp stores may have been moved or emptied).
func _food_stockpile(world: SimWorld, record: Dictionary) -> int:
	var camp := int((world.flags.get("settlement", {}) as Dictionary).get("stockpile", 0))
	if _stockpile_has_food(world, camp):
		return camp
	var pos := Items.vec(record.get("pos", []))
	var best := 0
	var best_dist := INF
	var containers := world.store("containers")
	for container_id in Items.stockpiles(world):
		if not _stockpile_has_food(world, container_id):
			continue
		var dist := pos.distance_squared_to(Items.vec((containers[container_id] as Dictionary).get("pos", [])))
		if dist < best_dist:
			best_dist = dist
			best = container_id
	return best


func _stockpile_has_food(world: SimWorld, stockpile: int) -> bool:
	if stockpile == 0:
		return false
	var items := world.store("items")
	for item_id in Items.stacks_in(world, stockpile):
		var item: Dictionary = items[item_id]
		if int(item.get("count", 0)) <= 0:
			continue
		if str(Defs.item(str(item.get("def", ""))).get("category", "")) == "food":
			return true
	return false


func _stockpile_pos(world: SimWorld, stockpile: int) -> Vector3:
	var containers := world.store("containers")
	if containers.has(stockpile):
		return Items.vec((containers[stockpile] as Dictionary).get("pos", []))
	return settlement_pos(world)
