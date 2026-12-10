class_name Menus
extends CanvasLayer
## Title, pause, journal, settings and credits screens. Built entirely in code.
## Everything is keyboard/gamepad navigable: the first control of each screen
## grabs focus, 'menu' / ui_cancel walks back. Screens that pause the game use
## get_tree().paused and broadcast Events.paused_changed.

signal start_requested(new_game: bool)

const ACCENT := Color("#ffd58a")
const TEXT := Color("#eef4ff")
const SUBTLE := Color("#9fb0c8")
const PANEL_BG := Color("#0f1420")
const DOT_COLOR := Color("#5fa8ff")
const MAP_SIZE := 520.0
const MAP_SAMPLES := 601
const MAP_HALF := 600.0

const DEFAULT_SETTINGS := {
	"vol_Master": 1.0,
	"vol_Music": 0.35,
	"vol_SFX": 0.85,
	"vol_Voice": 1.0,
	"mouse_sensitivity": 0.0025,
	"stick_sensitivity": 2.6,
	"invert_y": false,
	"shake": true,
	"fullscreen": false,
	"shadows": true,
	"draw_distance": 700.0,
	"text_speed": 45.0,
}

var _theme: Theme
var _root: Control

var _title: Control
var _pause: Control
var _journal: Control
var _settings_panel: Control
var _credits: Control
var _confirm: Control

var _title_buttons: VBoxContainer
var _title_first: Button = null
var _title_new_button: Button = null
var _pause_first: Button = null
var _time_button: Button = null
var _journal_first: Button = null
var _settings_first: Control = null
var _credits_first: Button = null
var _confirm_no: Button = null

var _journal_chapter: Label
var _journal_quest: Label
var _journal_objective: Label
var _journal_organs: Label
var _journal_village_title: Label
var _journal_organs_title: Label
var _journal_organs_sep: HSeparator
var _journal_trust: ProgressBar
var _journal_village: Label
var _journal_village_sep: HSeparator
var _journal_quests: VBoxContainer
var _journal_people: ScrollContainer
var _journal_people_list: VBoxContainer
var _journal_people_button: Button
var _journal_map: Control

var _map_overlay: Control
var _map_texture_rect: TextureRect
var _map_player: Label
var _map_marker: Label
var _map_texture: ImageTexture = null
var _map_labels_built := false

var _sliders: Dictionary = {}
var _slider_labels: Dictionary = {}
var _mouse_slider: HSlider
var _draw_option: OptionButton

var _settings_return := "title"
var _journal_return := "play"
var _playing := false

var _syncing := false
var _built := false


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("menus")
	_build_theme()
	_build()
	_built = true
	apply_settings()


func _process(_delta: float) -> void:
	# Any open screen keeps the pointer usable.
	if is_open() and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func is_open() -> bool:
	return _vis(_title) or _vis(_pause) or _vis(_journal) \
		or _vis(_settings_panel) or _vis(_credits) or _vis(_confirm)


# --- construction -----------------------------------------------------------

func _build_theme() -> void:
	_theme = Theme.new()
	_theme.default_font_size = 18

	_theme.set_stylebox("normal", "Button", _button_style(
		Color(0.07, 0.09, 0.13, 0.88), Color(1.0, 1.0, 1.0, 0.10), 1))
	_theme.set_stylebox("hover", "Button", _button_style(
		Color(0.16, 0.14, 0.09, 0.95), ACCENT, 1))
	_theme.set_stylebox("pressed", "Button", _button_style(
		Color(0.22, 0.18, 0.10, 1.0), ACCENT, 1))
	_theme.set_stylebox("hover_pressed", "Button", _button_style(
		Color(0.24, 0.20, 0.11, 1.0), ACCENT, 1))
	_theme.set_stylebox("disabled", "Button", _button_style(
		Color(0.06, 0.07, 0.09, 0.6), Color(1.0, 1.0, 1.0, 0.06), 1))
	_theme.set_stylebox("focus", "Button", _focus_style())
	_theme.set_color("font_color", "Button", TEXT)
	_theme.set_color("font_hover_color", "Button", ACCENT)
	_theme.set_color("font_pressed_color", "Button", ACCENT)
	_theme.set_color("font_hover_pressed_color", "Button", ACCENT)
	_theme.set_color("font_focus_color", "Button", ACCENT)
	_theme.set_color("font_disabled_color", "Button", Color(0.5, 0.55, 0.62, 0.7))
	_theme.set_font_size("font_size", "Button", 20)
	_theme.set_stylebox("panel", "PanelContainer", _panel_style(0.88))


func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.theme = _theme
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_full(_root)
	add_child(_root)

	_build_title()
	_build_pause()
	_build_journal()
	_build_settings()
	_build_credits()
	_build_confirm()


func _button_style(bg: Color, border: Color, width: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(8)
	sb.corner_detail = 8
	sb.border_width_left = width
	sb.border_width_top = width
	sb.border_width_right = width
	sb.border_width_bottom = width
	sb.border_color = border
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 9.0
	sb.content_margin_bottom = 9.0
	return sb


func _focus_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	sb.set_corner_radius_all(8)
	sb.corner_detail = 8
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = ACCENT
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 9.0
	sb.content_margin_bottom = 9.0
	return sb


func _panel_style(alpha: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PANEL_BG.r, PANEL_BG.g, PANEL_BG.b, alpha)
	sb.set_corner_radius_all(16)
	sb.corner_detail = 12
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(1.0, 1.0, 1.0, 0.10)
	sb.content_margin_left = 26.0
	sb.content_margin_top = 22.0
	sb.content_margin_right = 26.0
	sb.content_margin_bottom = 22.0
	return sb


func _full(c: Control) -> void:
	c.anchor_left = 0.0
	c.anchor_top = 0.0
	c.anchor_right = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = 0.0
	c.offset_top = 0.0
	c.offset_right = 0.0
	c.offset_bottom = 0.0


func _background(parent: Control, alpha: float) -> ColorRect:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.05, alpha)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_full(bg)
	parent.add_child(bg)
	return bg


func _label(text: String, size: int, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _title_label(text: String, size: int) -> Label:
	var l := _label(text, size, ACCENT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.75))
	l.add_theme_constant_override("outline_size", 6)
	return l


func _menu_button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0.0, 46.0)
	b.focus_mode = Control.FOCUS_ALL
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(action)
	return b


func _screen(name: String) -> Control:
	var c := Control.new()
	c.name = name
	c.visible = false
	_full(c)
	_root.add_child(c)
	return c


func _centered_panel(screen: Control, width: float) -> VBoxContainer:
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_full(center)
	screen.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(0.9))
	panel.custom_minimum_size = Vector2(width, 0.0)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.name = "Body"
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	return box


func _spacer(parent: Control, height: float) -> Control:
	var s := Control.new()
	s.custom_minimum_size = Vector2(0.0, height)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(s)
	return s


func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


# --- title ------------------------------------------------------------------

func _build_title() -> void:
	_title = _screen("Title")
	_background(_title, 0.52)
	var box := _centered_panel(_title, 470.0)

	var title := _title_label(Data.title(), 56)
	box.add_child(title)

	var subtitle := _title_label("The Little One", 24)
	subtitle.add_theme_color_override("font_color", SUBTLE)
	box.add_child(subtitle)

	_spacer(box, 18.0)

	_title_buttons = VBoxContainer.new()
	_title_buttons.name = "Buttons"
	_title_buttons.add_theme_constant_override("separation", 8)
	box.add_child(_title_buttons)


func _rebuild_title_buttons() -> void:
	_clear(_title_buttons)
	_title_first = null
	_title_new_button = null

	if Game.has_save():
		var cont := _menu_button("Continue", _on_continue)
		_title_buttons.add_child(cont)
		_title_first = cont

	var new_game := _menu_button("New Game", _on_new_game)
	_title_buttons.add_child(new_game)
	_title_new_button = new_game
	if _title_first == null:
		_title_first = new_game

	_title_buttons.add_child(_menu_button("Settings", _on_settings_from_title))
	_title_buttons.add_child(_menu_button("Credits", _on_credits))
	if not OS.has_feature("web"):
		_title_buttons.add_child(_menu_button("Quit", _on_quit))


## Called by main at startup.
func show_title() -> void:
	_playing = false
	_hide_all()
	if get_tree().paused:
		get_tree().paused = false
		Events.paused_changed.emit(false)
	_rebuild_title_buttons()
	_show_screen(_title)
	_focus(_title_first)


func _on_continue() -> void:
	_start(false)


func _on_new_game() -> void:
	if Game.has_save():
		_show_confirm()
	else:
		_start(true)


func _start(new_game: bool) -> void:
	_hide_all()
	_playing = true
	if get_tree().paused:
		get_tree().paused = false
		Events.paused_changed.emit(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	start_requested.emit(new_game)


func _on_quit() -> void:
	get_tree().quit()


# --- pause ------------------------------------------------------------------

func _build_pause() -> void:
	_pause = _screen("Pause")
	_background(_pause, 0.6)
	var box := _centered_panel(_pause, 360.0)

	var title := _title_label("Paused", 40)
	box.add_child(title)
	_spacer(box, 8.0)

	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	box.add_child(buttons)

	_pause_first = _menu_button("Resume", _on_resume)
	buttons.add_child(_pause_first)
	buttons.add_child(_menu_button("Journal", _on_journal_from_pause))
	buttons.add_child(_menu_button("Knowledge", _on_knowledge_from_pause))
	buttons.add_child(_menu_button("Settings", _on_settings_from_pause))
	_time_button = _menu_button("Time  ×1", _on_time_from_pause)
	buttons.add_child(_time_button)
	buttons.add_child(_menu_button("Save Game", _on_save))
	buttons.add_child(_menu_button("Quit to Title", _on_quit_to_title))


func open_pause() -> void:
	if not _playing:
		return
	_hide_screens()
	_refresh_time_button()
	_pause.visible = true
	_pause_game()
	_focus(_pause_first)


## Pause › Time: cycle 1× / 2× / 4× / 8× (the controller's way to fast-forward).
func _on_time_from_pause() -> void:
	var tc := get_tree().get_first_node_in_group("time_control")
	if tc != null:
		tc.cycle()
	_refresh_time_button()


func _refresh_time_button() -> void:
	var tc := get_tree().get_first_node_in_group("time_control")
	if _time_button != null and tc != null:
		_time_button.text = "Time  ×%d   (%s)" % [int(tc.speed()), Inputs.label("time_speed")] \
			if Inputs.mode == "keyboard" else "Time  ×%d" % int(tc.speed())


func _on_resume() -> void:
	close_pause()


func close_pause() -> void:
	_hide_all()
	_resume()


func _resume() -> void:
	get_tree().paused = false
	Events.paused_changed.emit(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _pause_game() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not get_tree().paused:
		get_tree().paused = true
		Events.paused_changed.emit(true)


func _on_knowledge_from_pause() -> void:
	var panel := get_tree().get_first_node_in_group("knowledge_panel")
	if panel == null:
		return
	close_pause()
	panel.call("open")


func _on_save() -> void:
	Game.save()
	Events.toast.emit("Saved")


func _on_quit_to_title() -> void:
	Game.save()
	get_tree().paused = false
	Events.paused_changed.emit(false)
	_hide_all()
	get_tree().reload_current_scene()


# --- journal ----------------------------------------------------------------

func _build_journal() -> void:
	_journal = _screen("Journal")
	_background(_journal, 0.72)
	var box := _centered_panel(_journal, 920.0)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	box.add_child(header)
	header.add_child(_title_label("Journal", 36))

	var header_gap := Control.new()
	header_gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(header_gap)
	_journal_people_button = _menu_button("People", _on_people_toggle)
	_journal_people_button.custom_minimum_size = Vector2(140.0, 0.0)
	header.add_child(_journal_people_button)
	var hint := _label("[" + Inputs.label("menu") + "] Back", 18, SUBTLE)
	header.add_child(hint)

	var content := HBoxContainer.new()
	content.add_theme_constant_override("separation", 24)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(content)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(340.0, 0.0)
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	content.add_child(left)

	_journal_chapter = _label("", 18, ACCENT)
	_journal_chapter.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_journal_chapter)

	_journal_quest = _label("", 24)
	_journal_quest.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_journal_quest)

	_journal_objective = _label("", 18, SUBTLE)
	_journal_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_journal_objective)

	left.add_child(HSeparator.new())

	# The village: trust in Ethan, what the next tier brings, what it lacks.
	_journal_village_title = _label("Village", 18, ACCENT)
	left.add_child(_journal_village_title)
	_journal_trust = ProgressBar.new()
	_journal_trust.min_value = 0.0
	_journal_trust.max_value = 100.0
	_journal_trust.show_percentage = false
	_journal_trust.custom_minimum_size = Vector2(0.0, 10.0)
	_journal_trust.add_theme_stylebox_override("background", _bar_style(Color(1, 1, 1, 0.12)))
	_journal_trust.add_theme_stylebox_override("fill", _bar_style(ACCENT))
	left.add_child(_journal_trust)
	_journal_village = _label("", 16, SUBTLE)
	_journal_village.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_journal_village)
	_journal_village_sep = HSeparator.new()
	left.add_child(_journal_village_sep)

	_journal_organs_title = _label("Organs", 18, ACCENT)
	left.add_child(_journal_organs_title)
	_journal_organs = _label("", 16, SUBTLE)
	_journal_organs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_journal_organs)

	_journal_organs_sep = HSeparator.new()
	left.add_child(_journal_organs_sep)

	var done := _label("Completed quests", 18, ACCENT)
	left.add_child(done)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(340.0, 120.0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)

	_journal_quests = VBoxContainer.new()
	_journal_quests.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_journal_quests.add_theme_constant_override("separation", 4)
	scroll.add_child(_journal_quests)

	var map := _build_map()
	content.add_child(map)
	_journal_map = map

	# People: what each villager thinks of Ethan and why (SocialSystem).
	_journal_people = ScrollContainer.new()
	_journal_people.name = "People"
	_journal_people.custom_minimum_size = Vector2(MAP_SIZE, MAP_SIZE)
	_journal_people.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_journal_people.visible = false
	content.add_child(_journal_people)
	_journal_people_list = VBoxContainer.new()
	_journal_people_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_journal_people_list.add_theme_constant_override("separation", 10)
	_journal_people.add_child(_journal_people_list)

	_journal_first = _menu_button("Back", _on_back)
	box.add_child(_journal_first)


func _build_map() -> Control:
	var overlay := Control.new()
	overlay.name = "Map"
	overlay.custom_minimum_size = Vector2(MAP_SIZE, MAP_SIZE)
	overlay.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	overlay.clip_contents = true
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_overlay = overlay

	_map_texture_rect = TextureRect.new()
	_map_texture_rect.name = "Terrain"
	_map_texture_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_map_texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_texture_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_map_texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_full(_map_texture_rect)
	overlay.add_child(_map_texture_rect)

	var frame := Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	frame_style.border_width_left = 2
	frame_style.border_width_top = 2
	frame_style.border_width_right = 2
	frame_style.border_width_bottom = 2
	frame_style.border_color = Color(1.0, 1.0, 1.0, 0.18)
	frame_style.set_corner_radius_all(4)
	frame.add_theme_stylebox_override("panel", frame_style)
	frame.z_index = 4
	_full(frame)
	overlay.add_child(frame)

	_build_map_labels()

	_map_player = _map_icon("●", 20, DOT_COLOR)
	overlay.add_child(_map_player)
	_map_marker = _map_icon("◆", 20, ACCENT)
	overlay.add_child(_map_marker)

	return overlay


func _build_map_labels() -> void:
	if _map_labels_built:
		return
	_map_labels_built = true
	for key in Data.places:
		var place = Data.places[key]
		if typeof(place) != TYPE_DICTIONARY:
			continue
		var at = place.get("at", [])
		if typeof(at) != TYPE_ARRAY or at.size() < 2:
			continue
		var p := _map_point(float(at[0]), float(at[1]))
		var label := _label(str(place.get("name", key)), 12, Color("#f7f1e3"))
		label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
		label.add_theme_constant_override("outline_size", 3)
		label.position = p + Vector2(4.0, -8.0)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.z_index = 2
		_map_overlay.add_child(label)


func _map_icon(glyph: String, size: int, color: Color) -> Label:
	var icon := _label(glyph, size, color)
	icon.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	icon.add_theme_constant_override("outline_size", 4)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.z_index = 3
	return icon


func open_journal(from_pause := false) -> void:
	if not _playing:
		return
	_journal_return = "pause" if from_pause else "play"
	_hide_screens()
	_journal.visible = true
	_pause_game()
	_refresh_journal()
	_focus(_journal_first)


func _on_journal_from_pause() -> void:
	open_journal(true)


func close_journal() -> void:
	if _journal_return == "pause" and _playing:
		_hide_screens()
		_pause.visible = true
		_focus(_pause_first)
		return
	_hide_all()
	_resume()


func _refresh_journal() -> void:
	var quest: Dictionary = {}
	if Game.story != null and is_instance_valid(Game.story) and Game.story.has_method("current"):
		var value = Game.story.call("current")
		if typeof(value) == TYPE_DICTIONARY:
			quest = value

	var quest_index := int(Game.state.get("quest_index", 0))
	var chapter_index := int(quest.get("chapter", 0))
	if quest.is_empty() and not Data.quests.is_empty():
		var last := clampi(quest_index, 0, Data.quests.size() - 1)
		var last_quest = Data.quests[last]
		if typeof(last_quest) == TYPE_DICTIONARY:
			chapter_index = int(last_quest.get("chapter", 0))

	if chapter_index >= 0 and chapter_index < Data.chapters.size():
		var chapter: Dictionary = Data.chapters[chapter_index]
		var subtitle := str(chapter.get("subtitle", ""))
		var title := str(chapter.get("title", ""))
		if subtitle == "":
			_journal_chapter.text = title
		else:
			_journal_chapter.text = subtitle + " — " + title
	else:
		_journal_chapter.text = ""

	if quest.is_empty():
		_journal_quest.text = "The story is complete."
		_journal_objective.text = "Every quest in this chapter has been finished."
	else:
		_journal_quest.text = str(quest.get("title", "Quest"))
		_journal_objective.text = str(quest.get("objective", ""))

	var organ_lines: Array[String] = []
	for organ_id in Game.state.get("organs", []):
		var organ := Data.organ(str(organ_id))
		organ_lines.append("%s: %s" % [str(organ.get("name", organ_id)), str(organ.get("desc", ""))])
	_journal_organs.text = "\n".join(organ_lines)
	# This story has no organs to collect: keep the column for the village.
	for c in [_journal_organs_title, _journal_organs, _journal_organs_sep]:
		c.visible = not organ_lines.is_empty()

	_clear(_journal_quests)
	var completed := 0
	for entry in Data.quests:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var q: Dictionary = entry
		if int(q.get("chapter", -1)) != chapter_index:
			continue
		if int(q.get("index", 0)) >= quest_index:
			continue
		var row := _label("✓  " + str(q.get("title", "Quest")), 18, TEXT)
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_journal_quests.add_child(row)
		completed += 1
	if completed == 0:
		_journal_quests.add_child(_label("No quests completed yet.", 18, SUBTLE))

	_refresh_village()
	_update_map()


func _on_people_toggle() -> void:
	var show := not _journal_people.visible
	_journal_people.visible = show
	_journal_map.visible = not show
	_journal_people_button.text = "Map" if show else "People"
	if show:
		_refresh_people()


func _refresh_people() -> void:
	for c in _journal_people_list.get_children():
		c.queue_free()
	if Sim.world == null or Sim.world.store("citizens").is_empty():
		_journal_people_list.add_child(_label("Nobody has settled with you yet.", 16, SUBTLE))
		return
	var w := Sim.world
	var citizens := w.store("citizens")
	var ids := citizens.keys()
	ids.sort()
	for id in ids:
		var r: Dictionary = citizens[id]
		var status := str(r.get("status", ""))
		if status in ["", "absent", "pending"]:
			continue
		var opinion := float(r.get("ethan", 0.0))
		var state := ""
		match status:
			"dead":
				state = "Buried" if bool(r.get("buried", false)) else "Dead"
			"present":
				if str(r.get("activity", "")) == "down":
					state = "Knocked out"
				elif bool(r.get("injured", false)):
					state = "Injured"
				elif w.clock.tick < int(r.get("grief_until", 0)):
					state = "Grieving"
				else:
					state = str(r.get("activity", "idle")).capitalize()
			_:
				state = status.capitalize()
		var head := _label("%s — %s" % [str(r.get("name", "")), str(r.get("role", ""))], 18, ACCENT)
		_journal_people_list.add_child(head)
		var info := "%s · Thinks of you: %s (%d)" % [state, SocialSystem.opinion_word(opinion), roundi(opinion)]
		if float(r.get("susp", 0.0)) >= 15.0 and status == "present":
			info += " · Suspicious"
		var body := _label(info, 15, Color("#f7f1e3"))
		_journal_people_list.add_child(body)
		for m in SocialSystem.strongest(w, int(id), 3):
			var why := _label("  • " + SocialSystem.describe(w, m), 14, SUBTLE)
			why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_journal_people_list.add_child(why)


func _refresh_village() -> void:
	if _journal_people != null and _journal_people.visible:
		_refresh_people()
	var has := Sim.world != null and Sim.world.flags.has("settlement")
	for c in [_journal_village_title, _journal_trust, _journal_village, _journal_village_sep]:
		c.visible = has
	if not has:
		return
	var w := Sim.world
	var value := VillageSystem.trust(w)
	var tier := VillageSystem.tier_def(VillageSystem.tier(w))
	_journal_trust.value = value
	var lines: Array[String] = []
	lines.append("Trust %d — %s. %s" % [roundi(value), str(tier["name"]), str(tier["unlock"])])
	var mood := CrimeSystem.state(w)
	if mood != "calm":
		lines.append("The village is %s. %s" % [mood, str(VillageMood.STATE_TEXT.get(mood, ""))])
	var next := VillageSystem.next_tier(w)
	if not next.is_empty():
		lines.append("At %d (%s): %s" % [roundi(float(next["min"])), str(next["name"]), str(next["unlock"])])
	var plans := VillageSystem.plans(w)
	if not plans.is_empty():
		lines.append("")
		lines.append("Working on by themselves:")
		for i in range(plans.size() - 1, maxi(-1, plans.size() - 4), -1):
			lines.append("  • " + str((plans[i] as Dictionary).get("text", "")))
	var needs := VillageSystem.need_lines(w, 4)
	if not needs.is_empty():
		lines.append("")
		lines.append("What the village needs:")
		for n in needs:
			lines.append("  • " + n)
	_journal_village.text = "\n".join(lines)


func _bar_style(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(5)
	return sb


func _update_map() -> void:
	_ensure_map_texture()

	var player_ok := false
	if Game.player != null and is_instance_valid(Game.player):
		var pos: Vector3 = Game.player.global_position
		_map_player.position = _map_point(pos.x, pos.z) - Vector2(9.0, 12.0)
		player_ok = true
	_map_player.visible = player_ok

	var marker_ok := false
	if Game.story != null and is_instance_valid(Game.story) and Game.story.has_method("marker"):
		var marker = Game.story.call("marker")
		if typeof(marker) == TYPE_VECTOR3:
			var m: Vector3 = marker
			if absf(m.x) < 1.0e20 and absf(m.z) < 1.0e20:
				_map_marker.position = _map_point(m.x, m.z) - Vector2(8.0, 12.0)
				marker_ok = true
	_map_marker.visible = marker_ok


func _ensure_map_texture() -> void:
	if _map_texture != null:
		return

	var biome := FileAccess.get_file_as_bytes("res://data/world/biome.bin")
	var heights := FileAccess.get_file_as_bytes("res://data/world/height.bin").to_float32_array()
	var colors := PackedColorArray([
		Color("#3d8fb8"),  # 0 water
		Color("#d8c58f"),  # 1 sand
		Color("#6f8f45"),  # 2 grass
		Color("#4f6e35"),  # 3 forest
		Color("#8a8580"),  # 4 rock
		Color("#eef2f5"),  # 5 snow
	])

	var img := Image.create(MAP_SAMPLES, MAP_SAMPLES, false, Image.FORMAT_RGBA8)
	for j in MAP_SAMPLES:
		for i in MAP_SAMPLES:
			var idx := j * MAP_SAMPLES + i
			var b := 2
			if idx < biome.size():
				b = biome[idx]

			var col: Color = colors[clampi(b, 0, colors.size() - 1)]
			var shade := 1.0
			if idx < heights.size():
				var left := heights[j * MAP_SAMPLES + maxi(i - 1, 0)]
				var right := heights[j * MAP_SAMPLES + mini(i + 1, MAP_SAMPLES - 1)]
				var up := heights[maxi(j - 1, 0) * MAP_SAMPLES + i]
				var down := heights[mini(j + 1, MAP_SAMPLES - 1) * MAP_SAMPLES + i]
				# Light from the north-west, in world units per sample.
				shade = clampf(1.0 - ((right - left) + (down - up)) * 0.045, 0.68, 1.24)
			col = Color(col.r * shade, col.g * shade, col.b * shade, 1.0)
			img.set_pixel(i, j, col)

	_map_texture = ImageTexture.create_from_image(img)
	_map_texture_rect.texture = _map_texture


func _map_point(x: float, z: float) -> Vector2:
	var u := clampf((x + MAP_HALF) / (MAP_HALF * 2.0), 0.0, 1.0)
	var v := clampf((z + MAP_HALF) / (MAP_HALF * 2.0), 0.0, 1.0)
	return Vector2(u * MAP_SIZE, v * MAP_SIZE)


# --- settings ---------------------------------------------------------------

func _build_settings() -> void:
	_settings_panel = _screen("Settings")
	_background(_settings_panel, 0.8)
	var box := _centered_panel(_settings_panel, 660.0)

	box.add_child(_title_label("Settings", 40))

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(600.0, 470.0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)

	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 10)
	scroll.add_child(rows)

	var s := _settings()

	_section(rows, "Audio")
	_volume_row(rows, "Master", "Master", float(s.get("vol_Master", 1.0)))
	_volume_row(rows, "Music", "Music", float(s.get("vol_Music", 0.35)))
	_volume_row(rows, "SFX", "SFX", float(s.get("vol_SFX", 0.85)))
	_volume_row(rows, "Voice", "Voice", float(s.get("vol_Voice", 1.0)))

	rows.add_child(HSeparator.new())
	_section(rows, "Controls")
	_mouse_slider = _slider_row(rows, "mouse_sensitivity", "Mouse sensitivity",
		0.001, 0.006, 0.0001, float(s.get("mouse_sensitivity", 0.0025)))
	_slider_row(rows, "stick_sensitivity", "Stick sensitivity",
		1.0, 5.0, 0.1, float(s.get("stick_sensitivity", 2.6)))
	_toggle_row(rows, "Invert Y", bool(s.get("invert_y", false)), _on_invert_y)
	_toggle_row(rows, "Always show button hints", str(s.get("hints_mode", "learning")) == "always", _on_hints_always)

	rows.add_child(HSeparator.new())
	_section(rows, "Display")
	_toggle_row(rows, "Fullscreen", bool(s.get("fullscreen", false)), _on_fullscreen)
	_toggle_row(rows, "Shadows", bool(s.get("shadows", true)), _on_shadows)
	_toggle_row(rows, "Camera shake", bool(s.get("shake", true)), _on_shake)
	_draw_distance_row(rows, float(s.get("draw_distance", 700.0)))

	rows.add_child(HSeparator.new())
	_section(rows, "Interface")
	_slider_row(rows, "text_speed", "Text speed",
		30.0, 90.0, 1.0, float(s.get("text_speed", 45.0)))

	box.add_child(_menu_button("Back", _on_back))
	_settings_first = _mouse_slider


func _section(parent: Control, text: String) -> void:
	var row := _label(text, 18, ACCENT)
	parent.add_child(row)


func _slider_row(parent: Control, key: String, text: String, min_value: float,
		max_value: float, step: float, value: float) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	var name_label := _label(text, 18)
	name_label.custom_minimum_size = Vector2(200.0, 0.0)
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name_label)

	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(220.0, 24.0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_ALL
	slider.value_changed.connect(_on_slider_changed.bind(key))
	row.add_child(slider)
	_sliders[key] = slider

	var value_label := _label("", 18, SUBTLE)
	value_label.custom_minimum_size = Vector2(70.0, 0.0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(value_label)
	_slider_labels[key] = value_label
	_update_slider_label(key, value)

	return slider


func _volume_row(parent: Control, bus: String, text: String, value: float) -> void:
	_slider_row(parent, "vol_" + bus, text, 0.0, 1.0, 0.01, value)


func _toggle_row(parent: Control, text: String, value: bool, action: Callable) -> CheckButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	var name_label := _label(text, 18)
	name_label.custom_minimum_size = Vector2(200.0, 0.0)
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name_label)

	var toggle := CheckButton.new()
	toggle.button_pressed = value
	toggle.focus_mode = Control.FOCUS_ALL
	toggle.add_theme_font_size_override("font_size", 18)
	toggle.toggled.connect(action)
	row.add_child(toggle)
	return toggle


func _draw_distance_row(parent: Control, value: float) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	var name_label := _label("Draw distance", 18)
	name_label.custom_minimum_size = Vector2(200.0, 0.0)
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name_label)

	_draw_option = OptionButton.new()
	_draw_option.add_item("Near (350)")
	_draw_option.add_item("Far (700)")
	_draw_option.selected = 1 if value >= 525.0 else 0
	_draw_option.custom_minimum_size = Vector2(220.0, 40.0)
	_draw_option.focus_mode = Control.FOCUS_ALL
	_draw_option.add_theme_font_size_override("font_size", 18)
	_draw_option.item_selected.connect(_on_draw_distance)
	row.add_child(_draw_option)


func _on_settings_from_title() -> void:
	_settings_return = "title"
	_hide_screens()
	_settings_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_focus(_settings_first)


func _on_settings_from_pause() -> void:
	_settings_return = "pause"
	_hide_screens()
	_settings_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_focus(_settings_first)


func _close_settings() -> void:
	if _settings_return == "pause" and _playing:
		_hide_screens()
		_pause.visible = true
		_focus(_pause_first)
	else:
		_hide_screens()
		_title.visible = true
		_focus(_title_first)


func _on_slider_changed(value: float, key: String) -> void:
	_update_slider_label(key, value)
	if _syncing:
		return

	var s := _settings()
	s[key] = value

	match key:
		"vol_Master", "vol_Music", "vol_SFX", "vol_Voice":
			Audio.set_volume(key.substr(4), value)
		"mouse_sensitivity":
			Inputs.mouse_sensitivity = clampf(value, 0.001, 0.006)
		"stick_sensitivity":
			Inputs.stick_sensitivity = clampf(value, 1.0, 5.0)
		"text_speed":
			pass
	Game.save()


func _update_slider_label(key: String, value: float) -> void:
	if not _slider_labels.has(key):
		return
	var label: Label = _slider_labels[key]
	match key:
		"vol_Master", "vol_Music", "vol_SFX", "vol_Voice":
			label.text = "%d%%" % roundi(value * 100.0)
		"mouse_sensitivity":
			label.text = "%.4f" % value
		"stick_sensitivity":
			label.text = "%.1f" % value
		"text_speed":
			label.text = "%d" % roundi(value)
		_:
			label.text = str(value)


## Off (default): button hints teach, then fade once each action is learned.
func _on_hints_always(on: bool) -> void:
	if _syncing:
		return
	_settings()["hints_mode"] = "always" if on else "learning"
	Game.save()


func _on_invert_y(on: bool) -> void:
	if _syncing:
		return
	var s := _settings()
	s["invert_y"] = on
	Inputs.invert_y = on
	Game.save()


func _on_shake(on: bool) -> void:
	if _syncing:
		return
	var s := _settings()
	s["shake"] = on
	Game.save()


func _on_fullscreen(on: bool) -> void:
	if _syncing:
		return
	var s := _settings()
	s["fullscreen"] = on
	_apply_fullscreen(on)
	Game.save()


func _on_shadows(on: bool) -> void:
	if _syncing:
		return
	var s := _settings()
	s["shadows"] = on
	_apply_shadows(on)
	Game.save()


func _on_draw_distance(index: int) -> void:
	if _syncing:
		return
	var distance := 350.0 if index == 0 else 700.0
	var s := _settings()
	s["draw_distance"] = distance
	_apply_draw_distance(distance)
	Game.save()


## Applies the saved values to controls and the live systems. Main calls this
## once at startup; every settings change also applies immediately.
func apply_settings() -> void:
	var s := _settings()
	for key in DEFAULT_SETTINGS:
		if not s.has(key):
			s[key] = DEFAULT_SETTINGS[key]

	Audio.set_volume("Master", float(s.get("vol_Master", 1.0)))
	Audio.set_volume("Music", float(s.get("vol_Music", 0.35)))
	Audio.set_volume("SFX", float(s.get("vol_SFX", 0.85)))
	Audio.set_volume("Voice", float(s.get("vol_Voice", 1.0)))

	Inputs.mouse_sensitivity = clampf(float(s.get("mouse_sensitivity", 0.0025)), 0.001, 0.006)
	Inputs.stick_sensitivity = clampf(float(s.get("stick_sensitivity", 2.6)), 1.0, 5.0)
	Inputs.invert_y = bool(s.get("invert_y", false))

	_apply_fullscreen(bool(s.get("fullscreen", false)))
	_apply_shadows(bool(s.get("shadows", true)))
	_apply_draw_distance(float(s.get("draw_distance", 700.0)))

	if _built:
		_sync_settings_controls(s)


func _sync_settings_controls(s: Dictionary) -> void:
	_syncing = true
	_set_slider_value("vol_Master", float(s.get("vol_Master", 1.0)))
	_set_slider_value("vol_Music", float(s.get("vol_Music", 0.35)))
	_set_slider_value("vol_SFX", float(s.get("vol_SFX", 0.85)))
	_set_slider_value("vol_Voice", float(s.get("vol_Voice", 1.0)))
	_set_slider_value("mouse_sensitivity", float(s.get("mouse_sensitivity", 0.0025)))
	_set_slider_value("stick_sensitivity", float(s.get("stick_sensitivity", 2.6)))
	_set_slider_value("text_speed", float(s.get("text_speed", 45.0)))
	if _draw_option != null:
		_draw_option.selected = 1 if float(s.get("draw_distance", 700.0)) >= 525.0 else 0
	_syncing = false


func _set_slider_value(key: String, value: float) -> void:
	if not _sliders.has(key):
		return
	var slider: HSlider = _sliders[key]
	slider.value = value
	_update_slider_label(key, value)


func _apply_fullscreen(on: bool) -> void:
	var mode := DisplayServer.window_get_mode()
	if on:
		if mode != DisplayServer.WINDOW_MODE_FULLSCREEN \
				and mode != DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		if mode == DisplayServer.WINDOW_MODE_FULLSCREEN \
				or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


func _apply_shadows(on: bool) -> void:
	if Game.world == null or not is_instance_valid(Game.world):
		return
	var lights = Game.world.find_children("*", "DirectionalLight3D", true, false)
	for node in lights:
		var light := node as DirectionalLight3D
		if light != null:
			light.shadow_enabled = on


func _apply_draw_distance(distance: float) -> void:
	if Game.world == null or not is_instance_valid(Game.world):
		return
	Game.world.set_draw_distance(distance)
	var grass := Game.world.get_node_or_null("Grass") as Grass
	if grass != null:
		var count: int = Grass.count_for(distance)
		if grass.multimesh == null or grass.multimesh.instance_count != count:
			grass.set_blade_count(count)


func _settings() -> Dictionary:
	var data = Game.state.get("settings", {})
	if typeof(data) != TYPE_DICTIONARY:
		data = {}
		Game.state["settings"] = data
	return data


# --- credits ----------------------------------------------------------------

func _build_credits() -> void:
	_credits = _screen("Credits")
	_background(_credits, 0.66)
	var box := _centered_panel(_credits, 520.0)

	box.add_child(_title_label("Credits", 40))
	_spacer(box, 6.0)

	var lines := [
		"God's Heir: an original story and game.",
		"Nature models: Quaternius (CC0)",
		"Characters: Quaternius (CC0)",
		"Made with Godot Engine",
	]
	for text in lines:
		var label := _label(text, 20)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(label)

	_spacer(box, 10.0)
	_credits_first = _menu_button("Back", _on_back)
	box.add_child(_credits_first)


func _on_credits() -> void:
	_hide_screens()
	_credits.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_focus(_credits_first)


# --- confirm ----------------------------------------------------------------

func _build_confirm() -> void:
	_confirm = _screen("Confirm")
	_background(_confirm, 0.55)
	var box := _centered_panel(_confirm, 440.0)

	box.add_child(_title_label("Start Over?", 34))

	var body := _label("Start over? Your save will be replaced.", 20)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(body)

	_spacer(box, 6.0)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 10)
	box.add_child(buttons)

	var yes := _menu_button("Start Over", _on_confirm_yes)
	yes.custom_minimum_size = Vector2(160.0, 46.0)
	buttons.add_child(yes)

	_confirm_no = _menu_button("Cancel", _on_confirm_no)
	_confirm_no.custom_minimum_size = Vector2(130.0, 46.0)
	buttons.add_child(_confirm_no)


func _show_confirm() -> void:
	_confirm.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_focus(_confirm_no)


func _cancel_confirm() -> void:
	_confirm.visible = false
	_focus(_title_new_button)


func _on_confirm_yes() -> void:
	_confirm.visible = false
	_start(true)


func _on_confirm_no() -> void:
	_cancel_confirm()


# --- navigation -------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("menu"):
		_on_menu()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("journal"):
		if _on_journal_action():
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("ui_cancel"):
		if _on_back():
			get_viewport().set_input_as_handled()
		return

	# Gamepad B / Circle also walks back, even if ui_cancel is unbound there.
	if event is InputEventJoypadButton:
		var button := event as InputEventJoypadButton
		if button.pressed and button.button_index == JOY_BUTTON_B and is_open():
			if _on_back():
				get_viewport().set_input_as_handled()


func _on_menu() -> void:
	if _vis(_confirm):
		_cancel_confirm()
		return
	if _vis(_title):
		return
	if _vis(_credits):
		_on_back()
		return
	if _vis(_settings_panel):
		_on_back()
		return
	if _vis(_journal):
		close_journal()
		return
	if _vis(_pause):
		close_pause()
		return
	if _playing:
		open_pause()


func _on_journal_action() -> bool:
	if _vis(_journal):
		close_journal()
		return true
	if not _playing:
		return false
	if _vis(_title) or _vis(_pause) or _vis(_settings_panel) \
			or _vis(_credits) or _vis(_confirm):
		return false
	open_journal(false)
	return true


## Returns true when something was dismissed.
func _on_back() -> bool:
	if _vis(_confirm):
		_cancel_confirm()
		return true
	if _vis(_credits):
		_hide_screens()
		_title.visible = true
		_focus(_title_first)
		return true
	if _vis(_settings_panel):
		_close_settings()
		return true
	if _vis(_journal):
		close_journal()
		return true
	if _vis(_pause):
		close_pause()
		return true
	return false


func _show_screen(screen: Control) -> void:
	_hide_screens()
	screen.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _hide_screens() -> void:
	if _title != null:
		_title.visible = false
	if _pause != null:
		_pause.visible = false
	if _journal != null:
		_journal.visible = false
	if _settings_panel != null:
		_settings_panel.visible = false
	if _credits != null:
		_credits.visible = false


func _hide_all() -> void:
	_hide_screens()
	if _confirm != null:
		_confirm.visible = false


func _vis(c: Control) -> bool:
	return c != null and c.visible


func _focus(c: Control) -> void:
	if c != null and is_instance_valid(c) and c.visible and c.is_inside_tree():
		c.grab_focus()
