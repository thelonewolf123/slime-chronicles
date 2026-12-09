extends Node
## Read-only game content from res://data/story/story.json (built from
## story-src/story.mjs). Quests are flattened across chapters in order.

var raw: Dictionary = {}
var quests: Array = []          ## each quest Dictionary gets "chapter" (index) and "index"
var chapters: Array = []
var places: Dictionary = {}     ## from data/world/meta.json


func _ready() -> void:
	raw = JSON.parse_string(FileAccess.get_file_as_string("res://data/story/story.json"))
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/meta.json"))
	places = meta.places
	chapters = raw.chapters
	for ci in chapters.size():
		for q in chapters[ci].quests:
			q["chapter"] = ci
			q["index"] = quests.size()
			quests.append(q)


func enemy(kind: String) -> Dictionary: return raw.enemies.get(kind, {})
func collectible(kind: String) -> Dictionary: return raw.collectibles.get(kind, {})
func npc(id: String) -> Dictionary: return raw.npcs.get(id, {})
func building(id: String) -> Dictionary: return raw.buildings.get(id, {})
func form(id: String) -> Dictionary: return raw.forms.get(id, {})
func skill(id: String) -> Dictionary: return raw.skills.get(id, {})
func organ(id: String) -> Dictionary: return raw.get("organs", {}).get(id, {})
## The game's title (story.json "title").
func title() -> String: return str(raw.get("title", "God's Heir"))
func speaker_color(name: String) -> Color: return Color(raw.speakers.get(name, "#ffd58a"))
func quest_index(id: String) -> int:
	for q in quests:
		if q.id == id: return q.index
	return -1


## Lines with their if/unless flags resolved, converted to the dialogue
## format {speaker, text, color, choices?, bg?}.
func resolve_lines(lines: Array) -> Array:
	var out := []
	for l in lines:
		if l.has("if") and not Game.flag("choice_" + l["if"]) and not Game.flag(l["if"]): continue
		if l.has("unless") and (Game.flag("choice_" + l["unless"]) or Game.flag(l["unless"])): continue
		var d := {"speaker": l.s, "text": l.t, "color": raw.speakers.get(l.s, "#ffd58a")}
		if l.has("choices"): d["choices"] = l.choices
		if l.has("bg"): d["bg"] = l.bg
		out.append(d)
	return out
