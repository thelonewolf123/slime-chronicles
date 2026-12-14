class_name PlaceBanner
extends CanvasLayer

## Names the place you walk into, the way a traveller would notice it:
## "The Dry Riverbed" fades in at the top of the screen, with "New place"
## above it the first time. Places come from World.places (meta.json names).
## Discovered places are remembered in Game.state["discovered"].
## Waits while a dialogue or a chapter card is on screen.

const ENTER_RADIUS := 26.0
const LEAVE_FACTOR := 1.5        ## hysteresis: leave only when well outside
const POLL := 0.4
const HOLD := 2.6
## Bigger places get a wider ring (villages, the dam).
const RADII := {"village": 46.0, "timberhold": 44.0, "spawn": 30.0, "dam": 36.0, "shrine": 30.0}
## Places that are not somewhere you arrive (the opening hole you wake in).
const SKIP := ["sinkhole"]

var current := ""
var shown: Array[String] = []    ## names shown this session, oldest first

var _root: Control
var _kicker: Label
var _title: Label
var _rule: ColorRect
var _tween: Tween
var _poll := 0.0
var _busy_until := 0.0
var _dialogue_open := false
var _pending := ""


func _ready() -> void:
	layer = 4
	_build()
	Events.dialogue_requested.connect(func(_l: Array, _s: Node) -> void: _dialogue_open = true)
	Events.dialogue_finished.connect(func(_s: Node) -> void: _dialogue_open = false)
	Events.chapter_started.connect(func(_c: Dictionary) -> void: _busy_until = _now() + 3.6)
	# Do not announce the place a loaded game starts in.
	current = place_at(_player_pos())


func _build() -> void:
	_root = Control.new()
	_root.name = "PlaceBanner"
	_root.anchor_right = 1.0
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.modulate.a = 0.0
	_root.visible = false
	add_child(_root)

	var box := VBoxContainer.new()
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.offset_top = 92.0
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(box)

	_kicker = Label.new()
	_kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kicker.add_theme_font_size_override("font_size", 15)
	_kicker.add_theme_color_override("font_color", Color("#cfd6c4"))
	_kicker.add_theme_constant_override("outline_size", 5)
	_kicker.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	box.add_child(_kicker)

	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 38)
	_title.add_theme_color_override("font_color", Color("#f3e2b6"))
	_title.add_theme_constant_override("outline_size", 8)
	_title.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.05, 0.8))
	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["Georgia", "Times New Roman", "DejaVu Serif", "serif"])
	_title.add_theme_font_override("font", serif)
	box.add_child(_title)

	var rule_row := CenterContainer.new()
	rule_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(rule_row)
	_rule = ColorRect.new()
	_rule.color = Color("#f3e2b6", 0.7)
	_rule.custom_minimum_size = Vector2(0.0, 2.0)
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule_row.add_child(_rule)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _player_pos() -> Vector3:
	var p := Game.player as Node3D
	if p == null or not is_instance_valid(p):
		return Vector3.INF
	return p.global_position


func _places() -> Dictionary:
	if Game.world == null or not is_instance_valid(Game.world):
		return {}
	return Game.world.places


func radius_of(key: String) -> float:
	return float(RADII.get(key, ENTER_RADIUS))


## The key of the named place you are standing in ("" when in the wilds).
func place_at(pos: Vector3) -> String:
	if pos == Vector3.INF:
		return ""
	var best := ""
	var best_d := INF
	var places := _places()
	for key in places:
		if SKIP.has(str(key)):
			continue
		var place = places[key]
		if typeof(place) != TYPE_DICTIONARY:
			continue
		var at: Array = (place as Dictionary).get("at", [])
		if at.size() < 2:
			continue
		var d := Vector2(pos.x - float(at[0]), pos.z - float(at[1])).length()
		var r := radius_of(str(key))
		if str(key) == current:
			r *= LEAVE_FACTOR
		if d <= r and d < best_d:
			best_d = d
			best = str(key)
	return best


func place_name(key: String) -> String:
	var place = _places().get(key)
	if typeof(place) != TYPE_DICTIONARY:
		return ""
	return str((place as Dictionary).get("name", ""))


func discovered() -> Array:
	var d = Game.state.get("discovered", [])
	if typeof(d) != TYPE_ARRAY:
		d = []
	Game.state["discovered"] = d
	return d


func _process(delta: float) -> void:
	_poll -= delta
	if _poll > 0.0:
		return
	_poll = POLL
	var here := place_at(_player_pos())
	if here != current:
		current = here
		if here != "":
			_pending = here
	if _pending != "" and not _dialogue_open and _now() >= _busy_until and not get_tree().paused:
		var key := _pending
		_pending = ""
		if key == current:
			announce(key)


## Shows the banner for a place now (tests call this directly).
func announce(key: String) -> void:
	var name := place_name(key)
	if name == "":
		return
	var seen := discovered()
	var first := not seen.has(key)
	if first:
		seen.append(key)
	_kicker.text = "NEW PLACE" if first else ""
	_kicker.visible = first
	_title.text = name
	shown.append(name)
	if first:
		Events.sfx.emit("unlock", Vector3.INF)

	if _tween != null and _tween.is_valid():
		_tween.kill()
	_root.visible = true
	_root.modulate.a = 0.0
	_rule.custom_minimum_size.x = 0.0
	var width := clampf(float(name.length()) * 17.0, 140.0, 420.0)
	_tween = create_tween()
	_tween.tween_property(_root, "modulate:a", 1.0, 0.7).set_trans(Tween.TRANS_SINE)
	_tween.parallel().tween_property(_rule, "custom_minimum_size:x", width, 0.9) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_interval(HOLD)
	_tween.tween_property(_root, "modulate:a", 0.0, 1.0).set_trans(Tween.TRANS_SINE)
	_tween.tween_callback(func() -> void: _root.visible = false)


func is_showing() -> bool:
	return _root.visible
