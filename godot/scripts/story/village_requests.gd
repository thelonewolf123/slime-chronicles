class_name VillageRequests
extends Node
## Presents the village's requests (VillageSystem): the villager who is asking
## gets the "!" cue and calls Ethan over; talking to them plays the ask and
## takes the request on; when it is solved they thank him. The story's own
## scenes always come first: a character a story scene is waiting on is left
## to the story.

const ASK := {
	"food": [
		["Ethan", "You look worried."],
		["{asker}", "We're down to {detail}. Eleven mouths, and the children eat first."],
		["{asker}", "Berries, roots, whatever you can find. Bring it to the stores and we'll make it last."],
		["Ethan", "I'll find food."],
	],
	"firewood": [
		["{asker}", "The fire's starving. {detail_cap} in the stores, and the nights out here bite."],
		["{asker}", "Deadwood burns best. Soak it up or carry it, I don't care how. Just get it to the stores."],
		["Ethan", "Leave it to me."],
	],
	"shelter": [
		["{asker}", "People are sleeping on bare ground. {detail_cap}."],
		["{asker}", "Help us get roofs up. Logs and planks to the building sites, and we'll do the rest."],
		["Ethan", "Then let's build."],
	],
	"fields": [
		["{asker}", "The grain won't wait. {detail_cap}."],
		["{asker}", "Help us get the field sown and keep the soil wet. Water is everything out here."],
		["Ethan", "Water I understand. I'll help."],
	],
}
const THANKS := {
	"food": "The stores are full enough to sleep on. Thank you, little one.",
	"firewood": "Listen to that fire. You did that.",
	"shelter": "A roof. An actual roof. They'll remember who helped raise it.",
	"fields": "Look at that soil, dark and wet. We might eat this winter after all.",
}
const VERB := {"food": "needs food in the stores", "firewood": "needs firewood in the stores",
	"shelter": "needs shelter built", "fields": "needs the fields planted and watered"}

var _cued: Node3D = null
var _clock := 0.0


var _party_clock := 0.0
var _talking := ""


func _ready() -> void:
	add_to_group("village_requests")
	Sim.sim_event.connect(_on_sim_event)
	Events.npc_talked.connect(_on_npc_talked)
	Events.choice_made.connect(_on_choice_made)


func _physics_process(delta: float) -> void:
	_party_clock -= delta
	if _party_clock <= 0.0 and Sim.world != null and not VillageSystem.party(Sim.world).is_empty() \
			and Game.player != null and is_instance_valid(Game.player):
		_party_clock = 0.5
		Sim.execute(SimCommand.new("party_pos", {"pos": Items.arr(Game.player.global_position)}, 0))
	_clock -= delta
	if _clock > 0.0:
		return
	_clock = 0.5
	_sync_cue()


## The current request ({} when none), for the HUD and journal.
func current() -> Dictionary:
	return VillageSystem.request(Sim.world) if Sim.world != null else {}


## "Ben needs firewood in the stores (6 of 22 firewood)" for an active request.
func summary() -> String:
	var req := current()
	if req.is_empty():
		return ""
	var name := str((Defs.citizens.get(str(req.get("asker", "")), {}) as Dictionary).get("name", ""))
	var need := str(req.get("need", ""))
	var detail := str(((Sim.world.flags.get("village", {}) as Dictionary).get("needs", {}) as Dictionary).get(need, {}).get("detail", ""))
	if str(req.get("state", "")) == "asking":
		return "%s wants a word with you" % name
	return "%s %s · %s" % [name, str(VERB.get(need, "needs help")), detail]


func _sync_cue() -> void:
	var req := current()
	var want: Node3D = null
	var hour := Sim.world.clock.hour() if Sim.world != null else 12
	# Nobody calls Ethan over at night: the asker goes to bed and asks tomorrow.
	if str(req.get("state", "")) == "asking" and hour >= 7 and hour < 20:
		want = _npc(str(req.get("asker", "")))
	if want != null and _story_owns(want):
		want = null
	if _cued != null and is_instance_valid(_cued) and _cued != want:
		if not _story_owns(_cued):
			_cued.call("set_story_cue", false)
		_cued = null
	if want != null and not bool(want.call("has_story_cue")):
		want.call("set_story_cue", true)
	_cued = want


func _story_owns(npc: Node3D) -> bool:
	var story = Game.story
	if story == null or not is_instance_valid(story) or not story.has_method("staged_anchor"):
		return false
	return story.call("staged_anchor") == npc


func _npc(key: String) -> Node3D:
	for n in get_tree().get_nodes_in_group("npcs"):
		if str(n.get("npc_id")) == key and (n as Node3D).visible:
			return n
	return null


func _on_npc_talked(npc_id: String) -> void:
	var req := current()
	if str(req.get("state", "")) != "asking" or str(req.get("asker", "")) != npc_id:
		_offer_party(npc_id)
		return
	var npc := _npc(npc_id)
	if npc == null or _story_owns(npc):
		return
	npc.call("set_story_cue", false)
	_cued = null
	var lines := _ask_lines(req)
	if Game.story != null and is_instance_valid(Game.story) and Game.story.has_method("play_lines"):
		Game.story.call("play_lines", lines, npc, _accept)
	else:
		_accept()


func _accept() -> void:
	Sim.execute(SimCommand.new("village_request", {"action": "accept"}, 0))


func _ask_lines(req: Dictionary) -> Array:
	var need := str(req.get("need", ""))
	var name := str((Defs.citizens.get(str(req.get("asker", "")), {}) as Dictionary).get("name", "Mira"))
	var detail := str(((Sim.world.flags.get("village", {}) as Dictionary).get("needs", {}) as Dictionary).get(need, {}).get("detail", ""))
	var out: Array = []
	for pair in ASK.get(need, []):
		var text := str(pair[1]).replace("{detail}", detail).replace("{detail_cap}", detail.left(1).to_upper() + detail.substr(1))
		out.append({"s": str(pair[0]).replace("{asker}", name), "t": text})
	return out


# --- gathering party ------------------------------------------------------------

## True when talking to this villager should offer the gathering party (the
## director then skips their stock line).
func offers_party(npc_id: String) -> bool:
	if Sim.world == null or not Sim.world.flags.has("settlement"):
		return false
	var req := current()
	if str(req.get("state", "")) == "asking" and str(req.get("asker", "")) == npc_id:
		return true
	var cid := CitizenSystem.by_key(Sim.world, npc_id)
	if cid == 0:
		return false
	if VillageSystem.in_party(Sim.world, cid):
		return true
	if CrimeSystem.state_at_least(Sim.world, "uneasy") or SocialSystem.opinion_of_ethan(Sim.world, cid) < -20.0:
		return false
	var age := int((Defs.citizens.get(npc_id, {}) as Dictionary).get("age", 30))
	return age >= CitizenSystem.ADULT_AGE and VillageSystem.party_room(Sim.world) > 0 \
		and int(VillageSystem.PARTY_SIZE.get(VillageSystem.tier(Sim.world), 0)) > 0


func _offer_party(npc_id: String) -> void:
	if not offers_party(npc_id):
		return
	var npc := _npc(npc_id)
	if npc == null or _story_owns(npc) or bool(npc.call("has_story_cue")):
		return
	var cid := CitizenSystem.by_key(Sim.world, npc_id)
	var name := str((Defs.citizens.get(npc_id, {}) as Dictionary).get("name", npc_id))
	_talking = npc_id
	var lines: Array = []
	var own = (Data.npc(npc_id) as Dictionary).get("line", {})
	if typeof(own) == TYPE_DICTIONARY and not (own as Dictionary).is_empty() and not VillageSystem.in_party(Sim.world, cid):
		lines.append(own)   # their own word first, then the offer
	if VillageSystem.in_party(Sim.world, cid):
		lines.append({"s": name, "t": "Where to next?", "choices": [
			{"id": "party_stay", "text": "Keep with me"},
			{"id": "party_leave", "text": "Head back to camp"}]})
	else:
		lines.append({"s": name, "t": "Need a hand out there? The others can spare me for a while.", "choices": [
			{"id": "party_join", "text": "Come gather with me"},
			{"id": "party_no", "text": "Not now"}]})
	Game.story.call("play_lines", lines, npc)


func _on_choice_made(id: String) -> void:
	if not id.begins_with("party_") or _talking == "" or Sim.world == null:
		return
	var flags = Game.state.get("flags", {})
	if typeof(flags) == TYPE_DICTIONARY:
		(flags as Dictionary).erase("choice_" + id)   # a passing choice, not a story flag
	var cid := CitizenSystem.by_key(Sim.world, _talking)
	var name := str((Defs.citizens.get(_talking, {}) as Dictionary).get("name", _talking))
	_talking = ""
	match id:
		"party_join":
			var pos := Items.arr(Game.player.global_position) if Game.player != null else []
			var why := Sim.execute(SimCommand.new("village_party", {"action": "join", "citizen": cid, "pos": pos}, 0))
			if why != "":
				Events.toast.emit("%s: %s" % [name, why.left(1).to_upper() + why.substr(1)])
		"party_leave":
			Sim.execute(SimCommand.new("village_party", {"action": "leave", "citizen": cid}, 0))


## "Gathering with you: Ben, Clara" or "".
func party_summary() -> String:
	if Sim.world == null:
		return ""
	var names: Array[String] = []
	var citizens := Sim.world.store("citizens")
	for cid in VillageSystem.party(Sim.world):
		names.append(str((citizens.get(int(cid), {}) as Dictionary).get("name", "?")))
	return "" if names.is_empty() else "Gathering with you: " + ", ".join(names)


func _on_sim_event(event: Dictionary) -> void:
	var type := str(event.get("type", ""))
	if type == "party_joined" or type == "party_left":
		var rec: Dictionary = Sim.world.store("citizens").get(int(event.get("citizen", 0)), {})
		var who := str(rec.get("name", "Someone"))
		if type == "party_joined":
			Events.toast.emit("%s comes gathering with you" % who)
		else:
			var why := {"dusk": "heads home before dark", "needs": "is worn out and heads home", "sent home": "heads back to camp"}
			Events.toast.emit("%s %s" % [who, str(why.get(str(event.get("why", "")), "heads home"))])
		return
	if type != "village_request":
		return
	var state := str(event.get("state", ""))
	var name := str((Defs.citizens.get(str(event.get("asker", "")), {}) as Dictionary).get("name", ""))
	match state:
		"asking":
			Events.toast.emit("%s wants a word with you" % name)
		"done":
			Events.subtitles_requested.emit([{"speaker": name, "text": str(THANKS.get(str(event.get("need", "")), "Thank you.")),
				"color": Color("#ffd58a")}])
	_sync_cue()
