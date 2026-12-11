class_name VillageSystem
extends SimSystem
## The village as one mind: how far it trusts Ethan, and what it lacks.
##
## flags.village = {
##   trust: 0..100, tier: "wary"|"accepted"|"trusted"|"kin",
##   needs: {food|firewood|shelter|fields: {u: 0..1 urgency, detail: String}},
##   top: [need ids, most urgent first], day: int (last dawn review),
##   gained_today: {reason: amount} (per-day caps), log: [{tick, delta, reason}] }
##
## Trust rises when Ethan helps (quests for the camp, hauling to the stores,
## ideas they accept and master) and falls a little when they refuse him.
## Each tier unlocks more help (see TIERS). Needs are re-read every hour and
## reviewed at dawn; later phases turn them into requests and plans.
## Plain data in world.flags, so it saves and replays like everything else.

const HOUR := 450
const START_TRUST := 15.0
const LOG_SIZE := 10
const DAWN := 6

const TIERS := [
	{"id": "wary", "min": 0.0, "name": "Wary",
		"unlock": "They hear you out on small things."},
	{"id": "accepted", "min": 25.0, "name": "Accepted",
		"unlock": "A villager will go out gathering with you."},
	{"id": "trusted", "min": 50.0, "name": "Trusted",
		"unlock": "A gathering party of three, and they will try bigger ideas like irrigation."},
	{"id": "kin", "min": 75.0, "name": "Kin",
		"unlock": "They ask your view on the village's plans."},
]

## Trust a repeatable kind of help can earn in one day, so hauling firewood
## all day cannot buy the village's faith. Other kinds are not capped.
const DAILY_CAP := {"hauling": 3.0}

const NEED_NAMES := {"food": "Food", "firewood": "Firewood", "shelter": "Shelter", "fields": "Fields"}
const FOOD_DAYS_SAFE := 3.0
const FIREWOOD_PER_HEAD := 2.0


func _init() -> void:
	id = "village"
	cadence = HOUR


func register_commands(registry: CommandRegistry) -> void:
	registry.register("village_trust", _validate_trust, _apply_trust)
	registry.register("village_policy", _validate_policy, _apply_policy)
	registry.register("village_request", _validate_request, _apply_request)
	registry.register("village_party", _validate_party, _apply_party)
	registry.register("party_pos", _validate_party_pos, _apply_party_pos)


func tick(world: SimWorld) -> void:
	if not world.flags.has("settlement"):
		return
	var v := state(world)
	_read_needs(world, v)
	var day := world.clock.day()
	if world.clock.hour() >= DAWN and int(v.get("day", -1)) != day:
		v["day"] = day
		v["gained_today"] = {}
		world.emit("village_dawn", {"day": day, "top": v.get("top", [])})
	if bool(v.get("autonomy", false)):
		_requests(world, v)
	var hour := world.clock.hour()
	if hour >= WORK_START and hour < WORK_END and bool(v.get("autonomy", false)):
		_council(world, v)


# --- state ---------------------------------------------------------------------

## The village record, created on first use once a settlement exists.
static func state(world: SimWorld) -> Dictionary:
	if not world.flags.has("village"):
		world.flags["village"] = {
			"trust": START_TRUST, "tier": tier_of(START_TRUST), "needs": {}, "top": [],
			"day": world.clock.day(), "gained_today": {}, "log": [],
		}
	return world.flags["village"]


static func trust(world: SimWorld) -> float:
	if not world.flags.has("village"):
		return START_TRUST
	return float((world.flags["village"] as Dictionary).get("trust", START_TRUST))


static func tier(world: SimWorld) -> String:
	return tier_of(trust(world))


static func tier_of(value: float) -> String:
	var out := "wary"
	for t in TIERS:
		if value >= float(t["min"]):
			out = str(t["id"])
	return out


static func tier_def(tier_id: String) -> Dictionary:
	for t in TIERS:
		if str(t["id"]) == tier_id:
			return t
	return TIERS[0]


## The next tier above the current one, or {} at the top.
static func next_tier(world: SimWorld) -> Dictionary:
	var now := trust(world)
	for t in TIERS:
		if float(t["min"]) > now:
			return t
	return {}


## True once the village trusts Ethan at least this much.
static func at_least(world: SimWorld, tier_id: String) -> bool:
	return trust(world) >= float(tier_def(tier_id)["min"])


## Change village trust directly (system side: knowledge, story).
## Returns the amount actually applied after the day's cap.
static func add_trust(world: SimWorld, delta: float, reason: String, kind := "default") -> float:
	if not world.flags.has("settlement"):
		return 0.0
	var v := state(world)
	if delta > 0.0 and DAILY_CAP.has(kind):
		var gained: Dictionary = v.get("gained_today", {})
		var cap := float(DAILY_CAP[kind])
		var room := maxf(0.0, cap - float(gained.get(kind, 0.0)))
		delta = minf(delta, room)
		if delta <= 0.0:
			return 0.0
		gained[kind] = snappedf(float(gained.get(kind, 0.0)) + delta, 0.01)
		v["gained_today"] = gained
	if delta > 0.0 and CrimeSystem.state_at_least(world, "suspicious"):
		delta *= 0.5   # good deeds count for less while they suspect him
	var before := float(v.get("trust", START_TRUST))
	var after := snappedf(clampf(before + delta, 0.0, 100.0), 0.01)
	if after == before:
		return 0.0
	v["trust"] = after
	var entries: Array = v.get("log", [])
	entries.append({"tick": world.clock.tick, "delta": snappedf(after - before, 0.01), "reason": reason})
	while entries.size() > LOG_SIZE:
		entries.pop_front()
	v["log"] = entries
	world.emit("village_trust", {"delta": snappedf(after - before, 0.01), "trust": after, "reason": reason, "kind": kind})
	var old_tier := str(v.get("tier", tier_of(before)))
	var new_tier := tier_of(after)
	if new_tier != old_tier:
		v["tier"] = new_tier
		world.emit("village_tier", {"tier": new_tier, "from": old_tier, "rose": after > before})
	return after - before


func _validate_trust(world: SimWorld, cmd: SimCommand) -> String:
	if not world.flags.has("settlement"):
		return "there is no village yet"
	if str(cmd.args.get("reason", "")) == "":
		return "no reason given"
	return ""


func _apply_trust(world: SimWorld, cmd: SimCommand) -> void:
	add_trust(world, float(cmd.args.get("delta", 0.0)), str(cmd.args.get("reason", "")),
		str(cmd.args.get("kind", "default")))


# --- needs ---------------------------------------------------------------------

## Urgency 0..1 of what the village lacks, re-read from the world.
static func needs(world: SimWorld) -> Dictionary:
	var out := {}
	var people := CitizenSystem.present(world).size()
	if people == 0:
		return out
	var totals := Items.stockpile_totals(world)

	var nutrition := 0.0
	for def_id in totals:
		var def := Defs.item(str(def_id))
		if str(def.get("category", "")) == "food":
			nutrition += float(def.get("nutrition", 0.0)) * float(totals[def_id])
	var per_day := float(Defs.need("food").get("decay_per_day", 60.0)) * people
	var days := nutrition / maxf(per_day, 1.0)
	out["food"] = {"u": _u(1.0 - days / FOOD_DAYS_SAFE), "detail": "%.1f days of food in the stores" % days}

	var wood := float(totals.get("firewood", 0))
	var want := FIREWOOD_PER_HEAD * people
	out["firewood"] = {"u": _u(1.0 - wood / want), "detail": "%d of %d firewood" % [int(wood), int(want)]}

	var beds := 0
	var sites := world.store("sites")
	for site_id in ConstructionSystem.bed_sites(world):
		beds += int((sites[site_id] as Dictionary).get("beds", 0))
	out["shelter"] = {"u": _u(float(people - beds) / float(people)),
		"detail": "%d beds for %d people" % [beds, people]}

	var tiles := 0
	var dry := 0
	var fields := world.store("fields")
	for key in fields:
		for t in (fields[key] as Dictionary).get("tiles", []):
			if str(t.get("state", "")) in ["sown", "growing", "ripe"]:
				tiles += 1
				if float(t.get("moist", 40.0)) < KnowledgeSystem.WILT_MOIST:
					dry += 1
	if fields.is_empty():
		out["fields"] = {"u": 0.6 if days < 5.0 else 0.3, "detail": "Nothing planted yet"}
	elif tiles == 0:
		out["fields"] = {"u": 0.4, "detail": "Fields are marked but not sown"}
	else:
		out["fields"] = {"u": _u(float(dry) / float(tiles)), "detail": "%d of %d planted tiles are dry" % [dry, tiles]}
	return out


func _read_needs(world: SimWorld, v: Dictionary) -> void:
	var n := needs(world)
	v["needs"] = n
	var keys: Array = n.keys()
	keys.sort_custom(func(a, b):
		var ua := float((n[a] as Dictionary)["u"])
		var ub := float((n[b] as Dictionary)["u"])
		return ua > ub if ua != ub else str(a) < str(b))
	v["top"] = keys


static func _u(x: float) -> float:
	return snappedf(clampf(x, 0.0, 1.0), 0.01)


## "Food (2.1 days of food in the stores)" lines, most urgent first.
static func need_lines(world: SimWorld, limit := 4) -> Array[String]:
	var out: Array[String] = []
	if not world.flags.has("village"):
		return out
	var v: Dictionary = world.flags["village"]
	var n: Dictionary = v.get("needs", {})
	for key in v.get("top", []):
		if out.size() >= limit:
			break
		var need: Dictionary = n.get(key, {})
		var u := float(need.get("u", 0.0))
		var level := "urgent" if u >= 0.66 else ("wanted" if u >= 0.33 else "fine")
		out.append("%s — %s (%s)" % [str(NEED_NAMES.get(key, key)), level, str(need.get("detail", ""))])
	return out


# --- the council: the village plans its own work --------------------------------
# Every working hour the village looks at what it lacks and starts at most one
# project of each kind it does not already have under way: marking trees (and
# stone) when wood runs short, staking a shelter, laying out a field. Citizens
# then do the work through the job board like any staked site. Designs the
# story is about to ask Ethan for are left to him (village_policy.reserved).

const WORK_START := 7
const WORK_END := 18
const PLAN_LOG := 6
const COUNCIL_REACH := 70.0       ## how far from the camp they will fell or quarry
const WOOD_WANTED := 8            ## logs + planks kept in hand for building and fuel
const STONE_WANTED := 6
const MARK_BATCH := 3
const SHELTER_DESIGNS := ["lean_to", "longhouse"]
const FIELD_SIZE := 8.0


func _validate_policy(_world: SimWorld, _cmd: SimCommand) -> String:
	return ""


func _apply_policy(world: SimWorld, cmd: SimCommand) -> void:
	if not world.flags.has("settlement"):
		return
	var v := state(world)
	if cmd.args.has("reserved"):
		var reserved: Array = []
		for d in cmd.args.get("reserved", []):
			reserved.append(str(d))
		v["reserved"] = reserved
	if cmd.args.has("autonomy"):
		v["autonomy"] = bool(cmd.args.get("autonomy", true))


## What the village is working on by itself, newest last ("Staked a lean-to").
static func plans(world: SimWorld) -> Array:
	if not world.flags.has("village"):
		return []
	return (world.flags["village"] as Dictionary).get("plans", [])


func _council(world: SimWorld, v: Dictionary) -> void:
	var n: Dictionary = v.get("needs", {})
	var totals := Items.stockpile_totals(world)
	var open_sites := _open_sites(world)
	var wood := int(totals.get("log", 0)) + int(totals.get("plank", 0))
	var wood_needed := WOOD_WANTED
	var stone_needed := 0
	for site in open_sites:
		var lacking := ConstructionSystem.site_needs(world, int(site.get("_id", 0)))
		wood_needed += int(lacking.get("log", 0)) + int(lacking.get("plank", 0))
		stone_needed += int(lacking.get("stone", 0))
	var firewood_u := float((n.get("firewood", {}) as Dictionary).get("u", 0.0))
	if firewood_u >= 0.5:
		wood_needed += 4
	# Logs are their own need: planks can't become a frame, and the sawpit
	# turns a log into six planks.
	var logs := int(totals.get("log", 0)) + _logs_lying(world)
	var plank_short := maxi(0, ConstructionSystem.still_needed(world, "plank") - int(totals.get("plank", 0)))
	var logs_needed := ConstructionSystem.still_needed(world, "log") + int(ceil(plank_short / 6.0))
	if (wood < wood_needed or logs < logs_needed) and _marked_trees(world) < MARK_BATCH:
		var marked := _mark_trees(world, MARK_BATCH)
		if marked > 0:
			_plan(world, v, "wood", "Marked %d trees for felling" % marked)
	if stone_needed > 0 and int(totals.get("stone", 0)) < maxi(stone_needed, STONE_WANTED) and _marked_outcrops(world) == 0:
		if _mark_outcrop(world):
			_plan(world, v, "stone", "Marked a rock outcrop for quarrying")

	var shelter_u := float((n.get("shelter", {}) as Dictionary).get("u", 0.0))
	if shelter_u >= 0.34 and not _any_open(open_sites, SHELTER_DESIGNS):
		for design in SHELTER_DESIGNS:
			if _reserved(v, design) or KnowledgeSystem.can_stake(world, design) != "":
				continue
			if _stake(world, design):
				_plan(world, v, "shelter", "Staked a %s for beds" % Defs.design(design).get("name", design).to_lower())
				break

	# What Ethan taught them, they put to use: a known sawpit gets built so
	# logs become planks (the walls and roofs everything else waits on).
	if not _reserved(v, "sawpit") and KnowledgeSystem.can_stake(world, "sawpit") == "" \
			and ConstructionSystem.sites_of(world, "sawpit").is_empty():
		if _stake(world, "sawpit"):
			_plan(world, v, "sawpit", "Started a sawpit, using what you taught them")

	var fields_u := float((n.get("fields", {}) as Dictionary).get("u", 0.0))
	if fields_u >= 0.5 and world.store("fields").size() < 2 and int(totals.get("seed_grain", 0)) > 0 \
			and not _reserved(v, "field"):
		if _designate_field(world):
			_plan(world, v, "fields", "Laid out a new grain field")


func _plan(world: SimWorld, v: Dictionary, kind: String, text: String) -> void:
	var log_entries: Array = v.get("plans", [])
	log_entries.append({"tick": world.clock.tick, "kind": kind, "text": text})
	while log_entries.size() > PLAN_LOG:
		log_entries.pop_front()
	v["plans"] = log_entries
	world.emit("village_plan", {"kind": kind, "text": text})


static func _reserved(v: Dictionary, design: String) -> bool:
	return (v.get("reserved", []) as Array).has(design)


static func _open_sites(world: SimWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var sites := world.store("sites")
	for key in sites:
		var site: Dictionary = sites[key]
		if str(site.get("state", "")) != "complete":
			var view := site.duplicate()
			view["_id"] = int(key)
			out.append(view)
	return out


static func _any_open(open_sites: Array[Dictionary], designs: Array) -> bool:
	for site in open_sites:
		if designs.has(str(site.get("design", ""))):
			return true
	return false


static func _marked_trees(world: SimWorld) -> int:
	var count := 0
	var trees := world.store("trees")
	for key in trees:
		var t: Dictionary = trees[key]
		if bool(t.get("marked", false)) and str(t.get("state", "")) == "standing":
			count += 1
	return count


static func _marked_outcrops(world: SimWorld) -> int:
	var count := 0
	var outcrops := world.store("outcrops")
	for key in outcrops:
		if bool((outcrops[key] as Dictionary).get("marked", false)):
			count += 1
	return count


## Mark the nearest standing, unmarked trees to the camp. Returns how many.
func _mark_trees(world: SimWorld, count: int) -> int:
	var centre := CitizenSystem.settlement_pos(world)
	var trees := world.store("trees")
	var options: Array = []
	for key in trees:
		var t: Dictionary = trees[key]
		if bool(t.get("marked", false)) or str(t.get("state", "")) != "standing":
			continue
		var d := CitizenSystem._flat_dist(centre, Items.vec(t.get("pos", [])))
		if d <= COUNCIL_REACH:
			options.append([d, int(key)])
	options.sort()
	var done := 0
	for o in options:
		if done >= count:
			break
		var cmd := SimCommand.new("mark_tree", {"tree": int(o[1]), "marked": true}, 0)
		if Sim.validate(cmd) == "" and Sim.execute(cmd) == "":
			done += 1
	if done >= count:
		return done
	# The camp's own trees are gone (stumps stay): reach into the forest.
	var wild: Array = []
	var claimed := {}
	for key in trees:
		claimed[int((trees[key] as Dictionary).get("prop", -1))] = true
	for prop in NatureSystem.props_near(centre, COUNCIL_REACH):
		if not claimed.has(prop):
			wild.append([CitizenSystem._flat_dist(centre, NatureSystem.prop_tree(prop).pos), prop])
	wild.sort()
	for o in wild:
		if done >= count:
			break
		var cmd := SimCommand.new("mark_wild_tree", {"prop": int(o[1]), "marked": true}, 0)
		if Sim.validate(cmd) == "" and Sim.execute(cmd) == "":
			done += 1
	return done


## Logs felled but not yet hauled in, around the camp (they're coming).
static func _logs_lying(world: SimWorld) -> int:
	var centre := CitizenSystem.settlement_pos(world)
	var items := world.store("items")
	var n := 0
	for key in items:
		var r: Dictionary = items[key]
		if str(r.get("def", "")) == "log" and str(r.get("loc", "")) == "ground" \
				and CitizenSystem._flat_dist(centre, Items.vec(r.get("pos", []))) <= COUNCIL_REACH:
			n += int(r.get("count", 1))
	return n


func _mark_outcrop(world: SimWorld) -> bool:
	var id_ := NatureSystem.nearest_outcrop(world, CitizenSystem.settlement_pos(world), COUNCIL_REACH)
	if id_ == 0:
		return false
	var cmd := SimCommand.new("mark_outcrop", {"outcrop": id_, "marked": true}, 0)
	return Sim.validate(cmd) == "" and Sim.execute(cmd) == ""


## Rings around the camp, nearest first, in a fixed order (deterministic).
static func _spots(world: SimWorld, from_r := 9.0, to_r := 34.0) -> Array[Vector3]:
	var centre := CitizenSystem.settlement_pos(world)
	var out: Array[Vector3] = []
	var r := from_r
	while r <= to_r:
		var steps := maxi(8, int(r * 0.9))
		for k in steps:
			var a := float(k) * TAU / float(steps) + r * 0.37
			out.append(Vector3(centre.x + cos(a) * r, centre.y, centre.z + sin(a) * r))
		r += 4.0
	return out


func _stake(world: SimWorld, design: String) -> bool:
	for at in _spots(world):
		var cmd := SimCommand.new("stake_site", {"design": design, "pos": Items.arr(at), "rot": 0.0, "by": "village"}, 0)
		if Sim.validate(cmd) == "":
			return Sim.execute(cmd) == ""
	return false


func _designate_field(world: SimWorld) -> bool:
	for at in _spots(world, 14.0, 42.0):
		var cmd := SimCommand.new("designate_field", {"pos": Items.arr(at), "w": FIELD_SIZE, "d": FIELD_SIZE, "rot": 0.0, "crop": "grain"}, 0)
		if Sim.validate(cmd) == "":
			return Sim.execute(cmd) == ""
	return false


# --- requests: the village brings its problems to Ethan ---------------------------
# Once an hour by day, if nobody is already asking, the most urgent need (>= 0.5)
# that has not been asked about lately becomes a request, voiced by whoever
# cares most (Ben for firewood, Elsie for the fields, ...). Ethan talks to them
# to take it on; when the need eases below REQUEST_DONE the village thanks him
# with trust. Requests left too long lapse (a taken-on one costs a little).

const REQUEST_MIN := 0.5
const REQUEST_DONE := 0.25
const REQUEST_TRUST := 8.0
const REQUEST_LAPSE_TRUST := -2.0
const ASK_HOURS := 24
const ACTIVE_HOURS := 48
const REASK_HOURS := 36
const ASKERS := {"food": "mira", "firewood": "ben", "shelter": "clara", "fields": "elsie"}


static func request(world: SimWorld) -> Dictionary:
	if not world.flags.has("village"):
		return {}
	return (world.flags["village"] as Dictionary).get("request", {})


func _requests(world: SimWorld, v: Dictionary) -> void:
	var req: Dictionary = v.get("request", {})
	var hour_ticks := world.clock.ticks_per_day / 24
	var n: Dictionary = v.get("needs", {})
	if not req.is_empty():
		var u := float((n.get(req.get("need", ""), {}) as Dictionary).get("u", 0.0))
		var age := (world.clock.tick - int(req.get("since", 0))) / maxi(hour_ticks, 1)
		if str(req.get("state", "")) == "active" and u <= REQUEST_DONE:
			_close_request(world, v, "done")
			add_trust(world, REQUEST_TRUST, "You solved %s's problem: %s" % [_asker_name(req), _need_word(req)], "request")
		elif str(req.get("state", "")) == "asking" and (age >= ASK_HOURS or u < REQUEST_MIN * 0.5):
			_close_request(world, v, "lapsed")
		elif str(req.get("state", "")) == "active" and age >= ACTIVE_HOURS:
			_close_request(world, v, "expired")
			add_trust(world, REQUEST_LAPSE_TRUST, "%s's problem went unsolved" % _asker_name(req), "request")
		return
	var hour := world.clock.hour()
	if hour < WORK_START or hour >= WORK_END:
		return
	if CrimeSystem.state_at_least(world, "uneasy"):
		return   # nobody asks favours of someone they're unsure of
	var asked: Dictionary = v.get("asked", {})
	for need in v.get("top", []):
		var u := float((n.get(need, {}) as Dictionary).get("u", 0.0))
		if u < REQUEST_MIN:
			break
		if world.clock.tick - int(asked.get(need, -1000000)) < REASK_HOURS * hour_ticks:
			continue
		var asker := _asker_for(world, str(need))
		if asker == "":
			continue
		asked[need] = world.clock.tick
		v["asked"] = asked
		v["request"] = {"need": str(need), "asker": asker, "state": "asking", "since": world.clock.tick}
		world.emit("village_request", {"state": "asking", "need": str(need), "asker": asker})
		return


func _close_request(world: SimWorld, v: Dictionary, how: String) -> void:
	var req: Dictionary = v.get("request", {})
	v["request"] = {}
	world.emit("village_request", {"state": how, "need": str(req.get("need", "")), "asker": str(req.get("asker", ""))})


## The asker for a need: its usual champion, else any present adult story
## character, else nobody.
static func _asker_for(world: SimWorld, need: String) -> String:
	var first := str(ASKERS.get(need, "mira"))
	for key in [first, "mira", "ben", "clara", "elsie", "tom"]:
		var id_ := CitizenSystem.by_key(world, key)
		if id_ != 0 and str((world.store("citizens")[id_] as Dictionary).get("status", "")) == "present":
			return key
	return ""


static func _asker_name(req: Dictionary) -> String:
	return str((Defs.citizens.get(str(req.get("asker", "")), {}) as Dictionary).get("name", "someone"))


static func _need_word(req: Dictionary) -> String:
	return str(NEED_NAMES.get(str(req.get("need", "")), "help")).to_lower()


func _validate_request(world: SimWorld, cmd: SimCommand) -> String:
	var req := request(world)
	if req.is_empty():
		return "nobody is asking for anything"
	var action := str(cmd.args.get("action", ""))
	if action == "accept" and str(req.get("state", "")) != "asking":
		return "already taken on"
	if not action in ["accept", "decline"]:
		return "unknown action"
	return ""


func _apply_request(world: SimWorld, cmd: SimCommand) -> void:
	var v := state(world)
	var req: Dictionary = v.get("request", {})
	if str(cmd.args.get("action", "")) == "decline":
		_close_request(world, v, "declined")
		return
	req["state"] = "active"
	req["since"] = world.clock.tick
	v["request"] = req
	world.emit("village_request", {"state": "active", "need": str(req.get("need", "")), "asker": str(req.get("asker", ""))})


# --- gathering party: villagers who go out with Ethan ------------------------------
# From Accepted on, Ethan can ask villagers to come gathering. Party members
# follow him and take the work near him first (felling what he marks, carrying
# what he drops back to the stores); CitizenSystem runs their behaviour. They
# head home at dusk, when hunger or exhaustion bite, or when he sends them.

const PARTY_SIZE := {"wary": 0, "accepted": 1, "trusted": 3, "kin": 4}
const PARTY_RADIUS := 25.0
const PARTY_HOME_HOUR := 19


static func party(world: SimWorld) -> Array:
	if not world.flags.has("village"):
		return []
	return (world.flags["village"] as Dictionary).get("party", [])


static func party_room(world: SimWorld) -> int:
	return int(PARTY_SIZE.get(tier(world), 0)) - party(world).size()


static func party_pos(world: SimWorld) -> Vector3:
	if not world.flags.has("village"):
		return Vector3.ZERO
	return Items.vec((world.flags["village"] as Dictionary).get("party_pos", []))


static func in_party(world: SimWorld, citizen_id: int) -> bool:
	return party(world).has(citizen_id)


## Remove a citizen from the party (system side: night, needs).
static func leave_party(world: SimWorld, citizen_id: int, why: String) -> void:
	var members := party(world)
	if not members.has(citizen_id):
		return
	members.erase(citizen_id)
	(world.flags["village"] as Dictionary)["party"] = members
	world.emit("party_left", {"citizen": citizen_id, "why": why})


func _validate_party(world: SimWorld, cmd: SimCommand) -> String:
	if not world.flags.has("settlement"):
		return "there is no village yet"
	var citizen := int(cmd.args.get("citizen", 0))
	var citizens := world.store("citizens")
	var action := str(cmd.args.get("action", ""))
	if action == "dismiss":
		return ""
	if not citizens.has(citizen):
		return "no such villager"
	if action == "leave":
		return "" if in_party(world, citizen) else "not in the party"
	if action != "join":
		return "unknown action"
	if in_party(world, citizen):
		return "already with you"
	if CrimeSystem.state_at_least(world, "uneasy"):
		return "nobody wants to go out alone with you right now"
	var willing := SocialSystem.opinion_of_ethan(world, citizen)
	if willing < -20.0:
		return "they don't trust you enough to go out with you"
	if party_room(world) <= 0:
		return "the village will not spare anyone else" if int(PARTY_SIZE.get(tier(world), 0)) > 0 \
			else "the village does not trust you enough yet"
	var record: Dictionary = citizens[citizen]
	var age := int((Defs.citizens.get(str(record.get("key", "")), {}) as Dictionary).get("age", 30))
	if age < CitizenSystem.ADULT_AGE:
		return "too young to go out"
	if world.clock.hour() >= PARTY_HOME_HOUR or world.clock.hour() < WORK_START:
		return "it is too late to go out"
	return ""


func _apply_party(world: SimWorld, cmd: SimCommand) -> void:
	var v := state(world)
	var citizen := int(cmd.args.get("citizen", 0))
	match str(cmd.args.get("action", "")):
		"join":
			var members: Array = v.get("party", [])
			members.append(citizen)
			v["party"] = members
			if cmd.args.has("pos"):
				v["party_pos"] = cmd.args.get("pos")
			var record: Dictionary = world.store("citizens")[citizen]
			var job_id := int(record.get("job", 0))
			if job_id != 0:
				JobSystem.release(world, job_id, "party")
			record["job"] = 0
			record["target"] = []
			record["path"] = []
			record["until"] = 0
			world.emit("party_joined", {"citizen": citizen})
		"leave":
			leave_party(world, citizen, "sent home")
		"dismiss":
			for c in party(world).duplicate():
				leave_party(world, int(c), "sent home")


func _validate_party_pos(_world: SimWorld, cmd: SimCommand) -> String:
	return "" if (cmd.args.get("pos", []) as Array).size() >= 3 else "no position"


func _apply_party_pos(world: SimWorld, cmd: SimCommand) -> void:
	if world.flags.has("village"):
		(world.flags["village"] as Dictionary)["party_pos"] = cmd.args.get("pos")
