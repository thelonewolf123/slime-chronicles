class_name SocialSystem
extends SimSystem
## What villagers remember, what they think of Ethan and of each other, and how
## news travels (docs/NPC_AI.md §5.2–5.3, §5.8). Deterministic and saved.
##
## Each citizen record gains:
##   "mem":   [{t, k, a, w, s, v, sh}]  tick, kind, about (-1 = Ethan, else a
##            citizen id), weight, source (seen|told|found), victim id, and the
##            ids it has already been told to.
##   "ethan": opinion of Ethan, -100..100 (the sum of memories, fading slowly).
## Village trust (VillageSystem) stays the village-wide number; this is personal.

const HOUR := 450
const MEM_CAP := 24
const DRIFT_PER_HOUR := 0.15          ## opinions of Ethan fade toward 0
const GOSSIP_MIN := 4.0               ## lighter memories are not worth retelling
const ARGUE_OPINION := -15.0           ## below this two people argue instead of chat
const ARGUE_MOOD := 25.0
const GREET_GAIN := 2.0

## What a memory becomes when retold: kind, share of the weight.
const RETOLD := {
	"saw_kill": ["heard_kill", 0.65], "heard_kill": ["heard_kill", 0.9],
	"found_body": ["heard_body", 0.6], "heard_body": ["heard_body", 0.9],
	"hit_me": ["heard_hit", 0.5], "hit_friend": ["heard_hit", 0.5],
	"saved_me": ["heard_saved", 0.5], "helped": ["heard_helped", 0.5],
	"gift": ["heard_kind", 0.4], "antagonized": ["heard_rude", 0.5],
	"confessed": ["heard_confession", 0.8], "funeral_attended": ["heard_mourned", 0.6],
}

## Journal text for each kind ({who} = the victim or person it is about).
const TEXT := {
	"helped": "You helped them when they asked.",
	"saved_me": "You saved their life.",
	"gift": "You gave them a gift.",
	"greeted": "You stopped to say hello.",
	"antagonized": "You picked a fight with them.",
	"hit_me": "You hit them.",
	"hit_friend": "You hit {who} in front of them.",
	"saw_kill": "They saw you kill {who}.",
	"heard_kill": "They heard you killed {who}.",
	"found_body": "They found {who}'s body.",
	"heard_body": "They heard {who} was found dead.",
	"heard_hit": "They heard you hurt someone.",
	"heard_saved": "They heard you saved someone.",
	"heard_helped": "They heard you've been helping.",
	"heard_kind": "They heard you've been generous.",
	"heard_rude": "They heard you've been picking fights.",
	"confessed": "You confessed to them.",
	"heard_confession": "They heard you confessed.",
	"funeral_attended": "You stood with them at the funeral.",
	"heard_mourned": "They heard you came to the funeral.",
	"grief": "They are grieving {who}.",
	"argued": "They argued with {who}.",
	"treated": "{who} tended their wounds.",
	"alarm": "They were frightened by a beast.",
}


func _init() -> void:
	id = "social"
	cadence = HOUR


func register_commands(registry: CommandRegistry) -> void:
	registry.register("npc_greet", Callable(self, "_validate_npc"), Callable(self, "_apply_greet"))
	registry.register("npc_antagonize", Callable(self, "_validate_npc"), Callable(self, "_apply_antagonize"))
	registry.register("npc_gift", Callable(self, "_validate_gift"), Callable(self, "_apply_gift"))
	registry.register("ethan_pos", Callable(self, "_validate_pos"), Callable(self, "_apply_pos"))


# --- memory ------------------------------------------------------------------

## Record that citizen `cid` lived through `kind`. about -1 = Ethan. Returns
## false when they already hold this memory (same kind, about and victim).
static func remember(world: SimWorld, cid: int, kind: String, about: int, weight: float,
		source := "seen", victim := 0) -> bool:
	var record: Dictionary = world.store("citizens").get(cid, {})
	if record.is_empty():
		return false
	var mem: Array = record.get("mem", [])
	if source == "told":
		for m in mem:
			if str(m.get("k", "")) == kind and int(m.get("v", 0)) == victim and int(m.get("a", 0)) == about:
				return false
	mem.append({"t": world.clock.tick, "k": kind, "a": about, "w": snappedf(weight, 0.01),
		"s": source, "v": victim, "sh": []})
	while mem.size() > MEM_CAP:
		# Forget the faintest memory first (oldest among equals).
		var weakest := 0
		for i in mem.size():
			if absf(float(mem[i].get("w", 0.0))) < absf(float(mem[weakest].get("w", 0.0))):
				weakest = i
		mem.remove_at(weakest)
	record["mem"] = mem
	if about == -1:
		record["ethan"] = snappedf(clampf(float(record.get("ethan", 0.0)) + weight, -100.0, 100.0), 0.01)
	world.emit("citizen_remembered", {"id": cid, "kind": kind, "about": about, "weight": weight})
	return true


static func has_memory(world: SimWorld, cid: int, kind: String, victim := -999) -> bool:
	var record: Dictionary = world.store("citizens").get(cid, {})
	for m in record.get("mem", []):
		if str(m.get("k", "")) == kind and (victim == -999 or int(m.get("v", 0)) == victim):
			return true
	return false


static func opinion_of_ethan(world: SimWorld, cid: int) -> float:
	return float((world.store("citizens").get(cid, {}) as Dictionary).get("ethan", 0.0))


## A citizen's opinion of another (-100..100).
static func opinion(world: SimWorld, cid: int, other: int) -> float:
	var record: Dictionary = world.store("citizens").get(cid, {})
	return float((record.get("opinions", {}) as Dictionary).get(str(other), 0.0))


static func change_opinion(world: SimWorld, cid: int, other: int, delta: float) -> void:
	var record: Dictionary = world.store("citizens").get(cid, {})
	if record.is_empty():
		return
	var ops: Dictionary = record.get("opinions", {})
	ops[str(other)] = snappedf(clampf(float(ops.get(str(other), 0.0)) + delta, -100.0, 100.0), 0.01)
	record["opinions"] = ops


## One line for the journal ("They saw you kill Ivy.").
static func describe(world: SimWorld, m: Dictionary) -> String:
	var text := str(TEXT.get(str(m.get("k", "")), ""))
	var who_id := int(m.get("v", 0))
	if who_id == 0 and int(m.get("a", 0)) > 0:
		who_id = int(m.get("a", 0))
	var who := str((world.store("citizens").get(who_id, {}) as Dictionary).get("name", "someone"))
	return text.replace("{who}", who)


## The memories worth showing, strongest first.
static func strongest(world: SimWorld, cid: int, count := 3) -> Array:
	var record: Dictionary = world.store("citizens").get(cid, {})
	var mem: Array = (record.get("mem", []) as Array).duplicate()
	mem = mem.filter(func(m): return TEXT.has(str(m.get("k", ""))))
	mem.sort_custom(func(a, b): return absf(float(a.get("w", 0.0))) > absf(float(b.get("w", 0.0))))
	return mem.slice(0, count)


static func opinion_word(value: float) -> String:
	if value >= 40.0: return "Devoted"
	if value >= 15.0: return "Friendly"
	if value > -10.0: return "Neutral"
	if value > -35.0: return "Wary"
	if value > -60.0: return "Hostile"
	return "Hateful"


# --- talk between villagers (called from CitizenSystem when two meet) -------

## Two villagers sit down together: they may argue, and each passes on the
## most striking thing they know that the other hasn't heard.
static func on_chat(world: SimWorld, a: int, b: int) -> void:
	var citizens := world.store("citizens")
	var ra: Dictionary = citizens.get(a, {})
	var rb: Dictionary = citizens.get(b, {})
	if ra.is_empty() or rb.is_empty():
		return
	var rng := world.rng("social")
	var sour := opinion(world, a, b) < ARGUE_OPINION or opinion(world, b, a) < ARGUE_OPINION
	var cranky := float(ra.get("mood", 50.0)) < ARGUE_MOOD and float(rb.get("mood", 50.0)) < ARGUE_MOOD
	if sour or (cranky and rng.randf() < 0.2):
		change_opinion(world, a, b, -2.0)
		change_opinion(world, b, a, -2.0)
		remember(world, a, "argued", b, -2.0)
		remember(world, b, "argued", a, -2.0)
		world.emit("citizen_argued", {"a": a, "b": b})
		return
	_tell(world, a, b, rng)
	_tell(world, b, a, rng)


static func _tell(world: SimWorld, teller: int, listener: int, rng: SimRng) -> void:
	var rt: Dictionary = world.store("citizens")[teller]
	var mem: Array = rt.get("mem", [])
	var best := -1
	for i in mem.size():
		var m: Dictionary = mem[i]
		if not RETOLD.has(str(m.get("k", ""))) or absf(float(m.get("w", 0.0))) < GOSSIP_MIN:
			continue
		if (m.get("sh", []) as Array).has(listener):
			continue
		if best < 0 or absf(float(m.get("w", 0.0))) > absf(float(mem[best].get("w", 0.0))):
			best = i
	if best < 0:
		return
	var warmth := float((rt.get("temperament", {}) as Dictionary).get("warmth", 0.5))
	if rng.randf() > 0.55 + warmth * 0.4:
		return
	var m: Dictionary = mem[best]
	(m["sh"] as Array).append(listener)
	var retold: Array = RETOLD[str(m.get("k", ""))]
	var kind := str(retold[0])
	var weight := float(m.get("w", 0.0)) * float(retold[1])
	if remember(world, listener, kind, int(m.get("a", -1)), weight, "told", int(m.get("v", 0))):
		world.emit("gossip", {"from": teller, "to": listener, "kind": kind, "victim": int(m.get("v", 0))})
		if kind in ["heard_kill", "heard_body"]:
			CrimeSystem.on_learned_death(world, listener, int(m.get("v", 0)), kind == "heard_kill")


# --- tick --------------------------------------------------------------------

func tick(world: SimWorld) -> void:
	var citizens := world.store("citizens")
	for key in citizens:
		var r: Dictionary = citizens[key]
		var e := float(r.get("ethan", 0.0))
		if e != 0.0:
			r["ethan"] = snappedf(move_toward(e, 0.0, DRIFT_PER_HOUR), 0.01)


# --- commands from Ethan ------------------------------------------------------

func _validate_npc(world: SimWorld, cmd: SimCommand) -> String:
	var cid := int(cmd.args.get("citizen", 0))
	var r: Dictionary = world.store("citizens").get(cid, {})
	if r.is_empty() or str(r.get("status", "")) != "present":
		return "nobody there"
	return ""


func _apply_greet(world: SimWorld, cmd: SimCommand) -> void:
	var cid := int(cmd.args.get("citizen", 0))
	var r: Dictionary = world.store("citizens")[cid]
	var day := world.clock.day()
	if int(r.get("greeted_day", -1)) == day:
		return
	r["greeted_day"] = day
	remember(world, cid, "greeted", -1, GREET_GAIN)


func _apply_antagonize(world: SimWorld, cmd: SimCommand) -> void:
	var cid := int(cmd.args.get("citizen", 0))
	remember(world, cid, "antagonized", -1, -6.0)
	world.emit("npc_antagonized", {"id": cid})


func _validate_gift(world: SimWorld, cmd: SimCommand) -> String:
	var why := _validate_npc(world, cmd)
	if why != "":
		return why
	if Items.stacks_in(world, Items.player_carry(world)).is_empty():
		return "nothing to give"
	return ""


## Ethan hands over what he carries: it goes into the village stores (or the
## villager keeps it when there are none).
func _apply_gift(world: SimWorld, cmd: SimCommand) -> void:
	var cid := int(cmd.args.get("citizen", 0))
	var r: Dictionary = world.store("citizens")[cid]
	var stacks := Items.stacks_in(world, Items.player_carry(world))
	var item_id := int(stacks[stacks.size() - 1])
	var count := int((world.store("items").get(item_id, {}) as Dictionary).get("count", 1))
	var moved := 0
	for sp in Items.stockpiles(world):
		moved += Items.move_to_container(world, item_id, sp)
		if not world.store("items").has(item_id):
			break
	if world.store("items").has(item_id) and moved < count:
		var left: Dictionary = world.store("items")[item_id]
		if str(left.get("loc", "")) == "container" and int(left.get("container", 0)) == Items.player_carry(world):
			world.store("items").erase(item_id)
	world.emit("item_given", {"to": cid, "count": count})
	var day := world.clock.day()
	var given := int(r.get("gifts_today", 0)) if int(r.get("gift_day", -1)) == day else 0
	if given >= 3:
		return   # gratitude has limits
	r["gift_day"] = day
	r["gifts_today"] = given + 1
	remember(world, cid, "gift", -1, minf(8.0, 2.0 + float(count)))
	world.emit("npc_gifted", {"id": cid})


func _validate_pos(_world: SimWorld, cmd: SimCommand) -> String:
	return "" if cmd.args.has("pos") else "pos required"


## Where Ethan is (for Nina tagging along, funerals, Rowan's watch).
func _apply_pos(world: SimWorld, cmd: SimCommand) -> void:
	world.flags["ethan"] = {"pos": cmd.args.get("pos", []), "tick": world.clock.tick}


static func ethan_pos(world: SimWorld) -> Vector3:
	var e: Dictionary = world.flags.get("ethan", {})
	if e.is_empty() or world.clock.tick - int(e.get("tick", 0)) > 900:
		return Vector3.INF
	return Items.vec(e.get("pos", []))
