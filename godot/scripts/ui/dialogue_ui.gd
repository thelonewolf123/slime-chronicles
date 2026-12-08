class_name DialogueUI
extends CanvasLayer
## Bottom-centre dialogue box with typewriter reveal, choices and a slide/fade
## transition. Everything is built in code and driven by Events.dialogue_requested.

signal choice_made(id: String, source: Node)

const REVEAL_SPEED := 45.0
const OPEN_GUARD := 0.15
const FADE_TIME := 0.18
const MAX_DISTANCE := 8.0
const SPEAKER_COLOR := Color("#ffd58a")
const PANEL_BG := Color("#0f1420")

var _lines: Array = []
var _source: Node = null
var _index := 0
var _open := false

var _typing := false
var _chars := 0.0
var _length := 0
var _guard := 0.0

var _choices_open := false
var _choice_buttons: Array[Button] = []

var _root: Control
var _slide: Control
var _panel: PanelContainer
var _speaker: Label
var _body: RichTextLabel
var _hint: Label
var _choice_box: VBoxContainer
var _tween: Tween


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("dialogue_ui")
	_build()
	_slide.visible = false
	get_viewport().size_changed.connect(_layout)
	_layout()
	Events.dialogue_requested.connect(_on_dialogue_requested)
	Events.input_mode_changed.connect(_on_input_mode_changed)
	_refresh_hint()


func is_open() -> bool:
	return _open


func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.anchor_right = 1.0
	_root.anchor_bottom = 1.0
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_slide = Control.new()
	_slide.name = "Slide"
	_slide.anchor_right = 1.0
	_slide.anchor_bottom = 1.0
	_slide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_slide)

	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -450.0
	_panel.offset_right = 450.0
	_panel.offset_top = -40.0
	_panel.offset_bottom = -40.0
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.add_theme_stylebox_override("panel", _panel_style())
	_slide.add_child(_panel)

	var content := VBoxContainer.new()
	content.name = "Content"
	content.add_theme_constant_override("separation", 8)
	_panel.add_child(content)

	_speaker = Label.new()
	_speaker.name = "Speaker"
	_speaker.add_theme_font_size_override("font_size", 20)
	_speaker.add_theme_color_override("font_color", SPEAKER_COLOR)
	_speaker.text = ""
	content.add_child(_speaker)

	_body = RichTextLabel.new()
	_body.name = "Body"
	_body.bbcode_enabled = true
	_body.fit_content = true
	_body.scroll_active = false
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(0.0, 44.0)
	_body.add_theme_font_size_override("normal_font_size", 22)
	content.add_child(_body)

	_choice_box = VBoxContainer.new()
	_choice_box.name = "Choices"
	_choice_box.add_theme_constant_override("separation", 6)
	_choice_box.visible = false
	content.add_child(_choice_box)

	_hint = Label.new()
	_hint.name = "Hint"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.add_theme_font_size_override("font_size", 14)
	_hint.add_theme_color_override("font_color", Color("#9fb0c8"))
	_hint.visible = false
	content.add_child(_hint)


func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PANEL_BG.r, PANEL_BG.g, PANEL_BG.b, 0.88)
	sb.set_corner_radius_all(14)
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color("#ffffff22")
	sb.content_margin_left = 22.0
	sb.content_margin_top = 22.0
	sb.content_margin_right = 22.0
	sb.content_margin_bottom = 22.0
	return sb


func _layout() -> void:
	if _panel == null:
		return
	var vw := get_viewport().get_visible_rect().size.x
	var half := clampf((vw - 80.0) * 0.5, 80.0, 450.0)
	_panel.offset_left = -half
	_panel.offset_right = half


func _on_dialogue_requested(lines: Array, source: Node) -> void:
	var was_open := _open
	_lines = lines.duplicate()
	_source = source
	_index = 0
	_open = true
	_guard = OPEN_GUARD
	_typing = false
	_chars = 0.0
	_length = 0
	_clear_choices()

	if Game.player is Player:
		(Game.player as Player).input_locked = true

	_slide.visible = true
	_animate_in()

	if _lines.is_empty():
		_close()
		return

	_show_line(0)

	if was_open:
		_refresh_hint()


func _show_line(index: int) -> void:
	if index < 0 or index >= _lines.size():
		_close()
		return

	var line := _line_at(index)
	var speaker_text := str(line.get("speaker", ""))
	var color_text := str(line.get("color", "#ffd58a"))
	_speaker.text = speaker_text
	_speaker.add_theme_color_override("font_color", Color.from_string(color_text, SPEAKER_COLOR))

	_body.text = _format(str(line.get("text", "")))
	Events.dialogue_line_shown.emit(line)
	_body.visible_characters = 0
	_length = _body.get_parsed_text().length()
	_chars = 0.0
	_typing = true
	_hint.visible = true
	_clear_choices()


func _tick_typewriter(delta: float) -> void:
	_chars += float(Game.state.get("settings", {}).get("text_speed", REVEAL_SPEED)) * delta
	if _chars >= float(_length):
		_finish_reveal()
	else:
		_body.visible_characters = int(_chars)


func _finish_reveal() -> void:
	_typing = false
	_chars = float(_length)
	_body.visible_characters = -1

	var line := _line_at(_index)
	var choices = line.get("choices", [])
	if typeof(choices) == TYPE_ARRAY:
		var list: Array = choices
		if not list.is_empty():
			_show_choices(list)
			return
	_hint.visible = true


func _line_at(index: int) -> Dictionary:
	if index < 0 or index >= _lines.size():
		return {}
	var value = _lines[index]
	if typeof(value) == TYPE_DICTIONARY:
		return value
	return {}


func _show_choices(choices: Array) -> void:
	_clear_choices()
	for entry in choices:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var data: Dictionary = entry
		var button := Button.new()
		button.text = str(data.get("text", ""))
		button.custom_minimum_size = Vector2(0.0, 38.0)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.focus_mode = Control.FOCUS_ALL
		button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
		button.add_theme_font_size_override("font_size", 20)
		button.pressed.connect(_on_choice_pressed.bind(str(data.get("id", ""))))
		_choice_box.add_child(button)
		_choice_buttons.append(button)
	if _choice_buttons.is_empty():
		_hint.visible = true
		return
	_choice_box.visible = true
	_choices_open = true
	_hint.visible = false
	if not _choice_buttons.is_empty():
		_choice_buttons[0].grab_focus()


func _clear_choices() -> void:
	for button in _choice_buttons:
		if is_instance_valid(button):
			button.queue_free()
	_choice_buttons.clear()
	if _choice_box != null:
		_choice_box.visible = false
	_choices_open = false


func _on_choice_pressed(id: String) -> void:
	if not _open:
		return
	_guard = 0.2
	_clear_choices()

	var flags = Game.state.get("flags", {})
	if typeof(flags) != TYPE_DICTIONARY:
		flags = {}
		Game.state["flags"] = flags
	flags["choice_" + id] = true

	choice_made.emit(id, _source)
	_next_line()


func _next_line() -> void:
	if _index + 1 >= _lines.size():
		_close()
		return
	_index += 1
	_show_line(_index)


func _advance() -> void:
	if _typing:
		_finish_reveal()
		return
	_next_line()


func _process(delta: float) -> void:
	if not _open:
		return

	if _guard > 0.0:
		_guard = maxf(0.0, _guard - delta)
	if _check_distance():
		return

	var pressed := Input.is_action_just_pressed("advance") and _guard <= 0.0

	if _typing:
		_tick_typewriter(delta)
		if _typing:
			if pressed:
				_finish_reveal()
			return
		if _choices_open:
			return
		if pressed:
			_next_line()
		return

	if _choices_open:
		return
	if pressed:
		_advance()


## Safety: a dialogue whose speaker ran away should not keep the player locked.
func _check_distance() -> bool:
	if not (_source is Node3D) or not is_instance_valid(_source):
		return false
	if Game.player == null:
		return false
	var speaker := _source as Node3D
	if speaker.global_position.distance_to(Game.player.global_position) > MAX_DISTANCE:
		_close()
		return true
	return false


func _on_input_mode_changed(_mode: String, _family: String) -> void:
	_refresh_hint()


func _refresh_hint() -> void:
	if _hint != null:
		_hint.text = "▼ " + Inputs.label("advance")


func _close() -> void:
	if not _open:
		return
	_open = false
	_typing = false
	_clear_choices()

	var source := _source
	_source = null
	_lines = []
	_index = 0

	if Game.player is Player:
		(Game.player as Player).input_locked = false

	_animate_out()
	Events.dialogue_finished.emit(source)


func _animate_in() -> void:
	_kill_tween()
	_slide.visible = true
	_slide.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_slide.position = Vector2(0.0, 20.0)
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(_slide, "modulate:a", 1.0, FADE_TIME)
	_tween.tween_property(_slide, "position:y", 0.0, FADE_TIME) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _animate_out() -> void:
	_kill_tween()
	_slide.visible = true
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(_slide, "modulate:a", 0.0, FADE_TIME)
	_tween.tween_property(_slide, "position:y", 20.0, FADE_TIME) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.chain().tween_callback(_hide_slide)


func _hide_slide() -> void:
	_slide.visible = false
	_slide.position = Vector2.ZERO
	_slide.modulate = Color.WHITE


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


const ACTION_WORDS := {"attack": "attack", "skill": "skill", "burst": "burst", "form cycle": "form_cycle",
	"jump": "jump", "interact": "interact", "dash": "dash"}

## Display formatting: "[Aqua Bolt]" becomes a highlighted name, and generic
## action words ("Press attack", "hold jump") become the player's real button.
func _format(text: String) -> String:
	var re := RegEx.new()
	re.compile("\\[([^\\]]+)\\]")
	var out := re.sub(text, "[color=#ffd58a]$1[/color]", true)
	for word in ACTION_WORDS:
		var lbl := "[b]" + Inputs.label(ACTION_WORDS[word]) + "[/b]"
		for verb in ["Press ", "press ", "hold ", "Hold "]:
			out = out.replace(verb + word, verb + lbl)
	return out
