class_name Subtitles
extends CanvasLayer
## Non-blocking story lines: narration and Ethan's inner voice shown as film
## subtitles near the bottom of the screen while the player keeps control.
## The story sends short scenes here (Story._stage) instead of stopping play
## for a dialogue box when nobody in the world is talking to Ethan.
##
## Lines queue up and each stays long enough to read, then moves on by itself
## (no skip key: "advance" shares Space and the mouse with jump and attack).
## They hold while a dialogue box is open.

const FADE := 0.25
const MIN_TIME := 2.4
const PER_CHAR := 0.055
const MAX_TIME := 7.5
const SPEAKER_COLOR := Color("#ffd58a")

var _queue: Array = []
var _line: Dictionary = {}
var _time := 0.0
var _hold := 0.0

var _box: PanelContainer
var _label: RichTextLabel


func _ready() -> void:
	layer = 9
	add_to_group("subtitles")
	_build()
	Events.subtitles_requested.connect(_on_requested)


func is_busy() -> bool:
	return not _line.is_empty() or not _queue.is_empty()


## The line on screen, for tests ({} when idle).
func current() -> Dictionary:
	return _line


func _build() -> void:
	_box = PanelContainer.new()
	_box.name = "Subtitle"
	_box.anchor_left = 0.5
	_box.anchor_right = 0.5
	_box.anchor_top = 1.0
	_box.anchor_bottom = 1.0
	_box.offset_left = -400.0
	_box.offset_right = 400.0
	_box.offset_top = -150.0
	_box.offset_bottom = -110.0
	_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.06, 0.1, 0.55)
	style.set_corner_radius_all(10)
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	_box.add_theme_stylebox_override("panel", style)
	_box.modulate = Color(1, 1, 1, 0)
	_box.visible = false
	add_child(_box)

	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.scroll_active = false
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("normal_font_size", 20)
	_label.add_theme_font_size_override("italics_font_size", 20)
	_label.add_theme_constant_override("outline_size", 6)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	_box.add_child(_label)


func _on_requested(lines: Array) -> void:
	for line in lines:
		if typeof(line) == TYPE_DICTIONARY:
			_queue.append(line)
	if _line.is_empty():
		_next()


func _next() -> void:
	if _queue.is_empty():
		var was := not _line.is_empty()
		_line = {}
		var tw := create_tween()
		tw.tween_property(_box, "modulate:a", 0.0, FADE)
		tw.tween_callback(func() -> void: _box.visible = _line.size() > 0)
		if was:
			Events.subtitles_finished.emit()
		return
	_line = _queue.pop_front()
	var speaker := str(_line.get("speaker", ""))
	var text := str(_line.get("text", ""))
	var color := Color.from_string(str(_line.get("color", "")), SPEAKER_COLOR)
	var thought := speaker.ends_with("(thought)")
	var body := "[i]%s[/i]" % text if thought else text
	if speaker == "" or speaker == "Narrator" or thought:
		_label.text = "[center]%s[/center]" % body
	else:
		_label.text = "[center][color=#%s]%s:[/color] %s[/center]" % [color.to_html(false), speaker, body]
	_time = 0.0
	_hold = clampf(MIN_TIME + PER_CHAR * text.length(), MIN_TIME, MAX_TIME)
	_box.visible = true
	var tw := create_tween()
	tw.tween_property(_box, "modulate:a", 1.0, FADE)
	Events.dialogue_line_shown.emit(_line)  # voice playback, same as the dialogue box


func _process(delta: float) -> void:
	if _line.is_empty():
		return
	# A dialogue box takes the screen: hide and hold until it closes.
	var ui := get_tree().get_first_node_in_group("dialogue_ui")
	var boxed: bool = ui != null and ui.has_method("is_open") and bool(ui.call("is_open"))
	_box.visible = not boxed
	if boxed:
		return
	_time += delta
	# Stay up for the whole spoken line, not just long enough to read it.
	if _time >= _hold and not (_time < _hold + 12.0 and Audio.voice_playing()):
		_next()
