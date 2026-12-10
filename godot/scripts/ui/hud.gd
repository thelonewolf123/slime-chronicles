class_name HUD
extends CanvasLayer
## In-game overlay: HP/mana vitals, the interaction prompt with hold progress,
## and transient toasts. Built entirely in code, themed by one Theme.

const BAR_SIZE := Vector2(260.0, 14.0)
const TRAIL_TIME := 0.4
const TOAST_HOLD := 2.5
const TOAST_FADE := 0.35

const HP_COLOR := Color("#5fdc8a")
const MANA_COLOR := Color("#5fa8ff")
const TRAIL_COLOR := Color("#e5484d")
const BAR_BG := Color("#0b0f17")
const PANEL_BG := Color("#0f1420")
const PANEL_ALPHA := 0.78
const ACCENT := Color("#ffd58a")
const MUTED := Color("#9fb0c8")
const TEXT_COLOR := Color("#d7e2f0")
const BOSS_RED := Color("#e05a5a")
const ESSENCE_COLOR := Color("#b48aff")
const COMPASS_HALF_SPAN := 1.3962634  # 80 degrees
const QUEST_WIDTH := 340.0
const COMPASS_WIDTH := 520.0
const COMPASS_HEIGHT := 34.0
const BOSS_WIDTH := 600.0
const BOSS_BAR_HEIGHT := 16.0
const RESOURCE_ORDER := ["wood", "stone", "food", "essence"]
const SLIME_SKILLS := ["water_bolt", "flame_burst", "gale_step", "earthshatter"]

var _root: Control
var _theme: Theme

var _stats: VBoxContainer
var _hp_fill: ProgressBar
var _hp_trail: ProgressBar
var _hp_label: Label
var _mana_fill: ProgressBar
var _mana_label: Label

var _prompt: PanelContainer
## Context button hints ("[G] Pick up Firewood ×4", placement controls).
var _actions: PanelContainer
var _actions_box: VBoxContainer
var _actions_key := ""
var _actions_clock := 0.0
## Hints are a tutorial: each shows for HINT_WINDOW s per situation, and stops
## for good once that action has been used HINT_LEARN times (settings
## "hints_mode": "learning" | "always").
const HINT_LEARN := 3
const HINT_WINDOW := 7.0
var _hint_since := {}
var _was_placing := false
## The stores / carrying panel only shows for a while after something changes.
const RESOURCES_SHOW_TIME := 5.0
var _resources_until := 0.0
var _prompt_label: Label
var _hold: ProgressBar

var _toasts: VBoxContainer
var _toast_queue: Array[String] = []
var _toast_active := false

var _hp_value := 100.0
var _hp_trail_value := 100.0
var _hp_trail_speed := 0.0
var _vitals_init := false
var _prompt_text := ""

# Quest tracker.
var _quest_panel: PanelContainer
var _quest_chapter: Label
var _quest_title: Label
var _quest_objective: Label
var _village_line: Label
var _village_clock := 0.0
var _quest_progress: Label
var _quest_current: Dictionary = {}
var _quest_progress_value := 0
var _quest_tween: Tween

# Compass.
var _compass_panel: PanelContainer
var _compass: Control

# Boss bar.
var _boss_panel: PanelContainer
var _boss_name: Label
var _boss_status: Label
var _boss_fill: ProgressBar
var _boss_trail: ProgressBar
var _boss_enemy: Node = null
var _boss_hp := 0.0
var _boss_trail_value := 0.0
var _boss_trail_speed := 0.0

# Carrying / stockpiles.
var _resources_panel: PanelContainer
var _resources_box: VBoxContainer
var _resources_dirty := false

# Skills.
var _skill_panel: PanelContainer
var _skill_row: HBoxContainer
var _skill_slots: Array[Dictionary] = []

# Forms.
var _form_panel: PanelContainer
var _form_row: HBoxContainer
var _form_hint: Label
var _form_lock: Label
var _essence_holder: Control
var _essence_fill: ProgressBar
var _form_shown := ""

# Quest complete banner.
var _quest_banner: PanelContainer
var _banner_tween: Tween

# Chapter title card.
var _chapter_card: Control
var _chapter_dim: ColorRect
var _chapter_content: VBoxContainer
var _chapter_subtitle: Label
var _chapter_title: Label
var _chapter_tween: Tween

# Damage vignette.
var _vignette: ColorRect
var _vignette_mat: ShaderMaterial
var _damage_flash := 0.0
var _vignette_time := 0.0

var _overlays_hidden := false


class CompassStrip:
	extends Control

	var host: Node = null

	func _init(owner_hud: Node = null) -> void:
		host = owner_hud
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if host != null:
			host.call("draw_compass", self)


func _ready() -> void:
	add_to_group("hud")
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS

	_theme = Theme.new()
	_theme.default_font_size = 18

	_root = Control.new()
	_root.name = "Root"
	_root.anchor_right = 1.0
	_root.anchor_bottom = 1.0
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = _theme
	add_child(_root)

	_build_vignette()
	_build_stats()
	_build_prompt()
	_build_actions()
	_build_toasts()
	_build_quest_tracker()
	_build_compass()
	_build_mood()
	_build_boss_bar()
	_build_resources()
	_build_skill_bar()
	_build_form_bar()
	_build_quest_banner()
	_build_chapter_card()

	Events.toast.connect(_on_toast)
	Events.interact_hint.connect(_on_interact_hint)
	Events.quest_started.connect(_on_quest_started)
	Events.objective_changed.connect(_on_quest_started)
	Events.quest_progress.connect(_on_quest_progress)
	Events.quest_completed.connect(_on_quest_completed)
	Events.chapter_started.connect(_on_chapter_started)
	Events.input_mode_changed.connect(_on_input_mode_changed)
	Events.boss_changed.connect(_on_boss_changed)
	Events.resources_changed.connect(_on_resources_changed)
	if not Sim.sim_event.is_connected(_on_sim_event):
		Sim.sim_event.connect(_on_sim_event)
	Events.building_built.connect(_on_building_built)
	Events.skill_unlocked.connect(_on_skill_unlocked)
	Events.form_unlocked.connect(_on_form_unlocked)
	Events.form_changed.connect(_on_form_changed)
	Events.player_damaged.connect(_on_player_damaged)
	Events.game_started.connect(_on_game_started)
	get_viewport().size_changed.connect(_layout)
	_layout()

	_quest_current = _current_quest()
	_quest_progress_value = int(Game.state.get("quest_progress", 0))
	_refresh_quest()
	_refresh_resources(false)
	_rebuild_skill_bar()
	_rebuild_form_bar()


func _build_stats() -> void:
	_stats = VBoxContainer.new()
	_stats.name = "Vitals"
	_stats.anchor_left = 0.0
	_stats.anchor_top = 1.0
	_stats.anchor_right = 0.0
	_stats.anchor_bottom = 1.0
	_stats.offset_left = 24.0
	_stats.offset_top = -24.0
	_stats.offset_right = 24.0 + BAR_SIZE.x
	_stats.offset_bottom = -24.0
	_stats.grow_horizontal = Control.GROW_DIRECTION_END
	_stats.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_stats.add_theme_constant_override("separation", 6)
	_root.add_child(_stats)

	var hp := _make_bar(HP_COLOR, true)
	_hp_trail = hp["trail"] as ProgressBar
	_hp_fill = hp["fill"] as ProgressBar
	_hp_label = _make_label("HP 100 / 100")
	_stats.add_child(_hp_label)
	_stats.add_child(hp["holder"] as Control)

	var mana := _make_bar(MANA_COLOR, false)
	_mana_fill = mana["fill"] as ProgressBar
	_mana_label = _make_label("Lifeblood 60 / 60")
	_stats.add_child(_mana_label)
	_stats.add_child(mana["holder"] as Control)


func _make_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color("#d7e2f0"))
	return label


## Returns { holder, fill, trail }. `trail` is null when with_trail is false.
func _make_bar(color: Color, with_trail: bool) -> Dictionary:
	var holder := Control.new()
	holder.custom_minimum_size = BAR_SIZE
	holder.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.clip_contents = false

	var background := Panel.new()
	background.anchor_right = 1.0
	background.anchor_bottom = 1.0
	background.offset_left = 0.0
	background.offset_top = 0.0
	background.offset_right = 0.0
	background.offset_bottom = 0.0
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.add_theme_stylebox_override("panel", _bar_style(BAR_BG, 0.9))
	holder.add_child(background)

	var trail: ProgressBar = null
	if with_trail:
		trail = _make_progress(TRAIL_COLOR, true)
		holder.add_child(trail)
		trail.value = 100.0

	var fill := _make_progress(color, false)
	holder.add_child(fill)

	return {"holder": holder, "fill": fill, "trail": trail}


func _make_progress(color: Color, solid_bg: bool) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.anchor_right = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = 0.0
	bar.offset_top = 0.0
	bar.offset_right = 0.0
	bar.offset_bottom = 0.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 100.0
	if solid_bg:
		bar.add_theme_stylebox_override("background", _bar_style(BAR_BG, 0.0))
	else:
		var empty := StyleBoxEmpty.new()
		bar.add_theme_stylebox_override("background", empty)
	bar.add_theme_stylebox_override("fill", _bar_style(color, 1.0))
	return bar


func _bar_style(color: Color, alpha: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(color.r, color.g, color.b, alpha)
	sb.set_corner_radius_all(7)
	sb.corner_detail = 8
	return sb


func _build_prompt() -> void:
	_prompt = PanelContainer.new()
	_prompt.name = "InteractPrompt"
	_prompt.anchor_left = 0.5
	_prompt.anchor_right = 0.5
	_prompt.anchor_top = 0.64
	_prompt.anchor_bottom = 0.64
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.grow_vertical = Control.GROW_DIRECTION_BOTH
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.add_theme_stylebox_override("panel", _pill_style())
	_prompt.visible = false
	_root.add_child(_prompt)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.add_child(box)

	_prompt_label = Label.new()
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_color_override("font_color", Color("#eef4ff"))
	_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_prompt_label)

	_hold = ProgressBar.new()
	_hold.custom_minimum_size = Vector2(180.0, 5.0)
	_hold.show_percentage = false
	_hold.min_value = 0.0
	_hold.max_value = 1.0
	_hold.value = 0.0
	_hold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hold.add_theme_stylebox_override("background", _bar_style(Color("#ffffff"), 0.12))
	_hold.add_theme_stylebox_override("fill", _bar_style(Color("#ffd58a"), 1.0))
	_hold.visible = false
	box.add_child(_hold)


func _build_actions() -> void:
	_actions = PanelContainer.new()
	_actions.name = "ActionHints"
	# Bottom-right, above the skill bar: clear of the slime and the subtitles.
	_actions.anchor_left = 1.0
	_actions.anchor_right = 1.0
	_actions.anchor_top = 1.0
	_actions.anchor_bottom = 1.0
	_actions.offset_right = -24.0
	_actions.offset_bottom = -106.0
	_actions.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_actions.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_actions.add_theme_stylebox_override("panel", _pill_style())
	_actions.visible = false
	_root.add_child(_actions)
	_actions_box = VBoxContainer.new()
	_actions_box.add_theme_constant_override("separation", 6)
	_actions_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_actions.add_child(_actions_box)


## What the buttons do right here: pick up the item at your feet, drop / store
## what you carry, or the controls of a building placement.
func _action_hints() -> Array:
	var out: Array = []
	if Sim.world == null or Game.player == null or not is_instance_valid(Game.player):
		return out
	var player: Node3D = Game.player
	if bool(player.get("input_locked")):
		return out
	var stake := _stake_tool()
	if stake != null and bool(stake.call("is_placing")):
		return stake.call("placement_hints")
	if stake != null and bool(stake.call("is_picking")):
		return out
	var pos := player.global_position
	var near := Items.nearest_ground_item(Sim.world, pos, CarryController.PICKUP_RANGE)
	if near != 0:
		var rec: Dictionary = Sim.world.store("items").get(near, {})
		out.append(["pickup", "Pick up %s ×%d" % [_item_name(str(rec.get("def", ""))), int(rec.get("count", 0))]])
	var stacks := Items.stacks_in(Sim.world, Items.player_carry(Sim.world))
	if not stacks.is_empty():
		var top: Dictionary = Sim.world.store("items").get(int(stacks[stacks.size() - 1]), {})
		var name := _item_name(str(top.get("def", "")))
		var fwd := -player.global_transform.basis.z
		fwd.y = 0.0
		var at := pos + (fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD) * CarryController.DROP_DISTANCE
		if Items.stockpile_at(Sim.world, at) != 0:
			out.append(["drop", "Store %s in the stores" % name])
		else:
			out.append(["drop", "Drop %s" % name])
	var cutter := player.get_node_or_null("Woodcutter")
	if cutter != null and cutter.has_method("hints"):
		out.append_array(cutter.call("hints"))
	if _greet_target() != null:
		out.append(["greet", "Give %s" % _item_name(str((Sim.world.store("items").get(int(stacks[stacks.size() - 1]), {}) as Dictionary).get("def", ""))) if not stacks.is_empty() else "Greet"])
		out.append(["antagonize", "Antagonise"])
	return out


func _tick_actions(delta: float) -> void:
	if _actions == null:
		return
	_actions_clock -= delta
	if _actions_clock > 0.0:
		return
	_actions_clock = 0.1
	var hints: Array = [] if _overlays_hidden_now() else _tutor(_action_hints())
	var key := str(hints) + Inputs.mode + Inputs.family
	if key == _actions_key:
		return
	_actions_key = key
	for c in _actions_box.get_children():
		_actions_box.remove_child(c)
		c.queue_free()
	for h in hints:
		_actions_box.add_child(_action_row(str(h[0]), str(h[1])))
	_actions.visible = not hints.is_empty()
	_actions.reset_size()


## Count one use of a hinted action (called by the carry controller).
func hint_used(kind: String) -> void:
	var seen := _hints_seen()
	seen[kind] = int(seen.get(kind, 0)) + 1


func _hints_seen() -> Dictionary:
	var s: Dictionary = Game.state.get("settings", {})
	if not s.has("hints_seen") or typeof(s["hints_seen"]) != TYPE_DICTIONARY:
		s["hints_seen"] = {}
		Game.state["settings"] = s
	return s["hints_seen"]


func _hint_kind(hint: Array, placing: bool) -> String:
	if placing:
		return "place"
	if str(hint[0]) == "drop" and str(hint[1]).begins_with("Store"):
		return "store"
	return str(hint[0])


## Filter hints for the tutorial: drop learned ones, and let the rest show only
## for a short while each time the situation changes.
func _tutor(hints: Array) -> Array:
	var stake := _stake_tool()
	var placing := stake != null and bool(stake.call("is_placing"))
	if _was_placing and not placing:
		hint_used("place")
	_was_placing = placing
	var settings: Dictionary = Game.state.get("settings", {})
	var mode := str(settings.get("hints_mode", "learning"))
	if mode == "always":
		return hints
	if mode == "off":
		return []
	var seen := _hints_seen()
	var now := Time.get_ticks_msec() / 1000.0
	var live := {}
	var out: Array = []
	for h in hints:
		var kind := _hint_kind(h, placing)
		if int(seen.get(kind, 0)) >= HINT_LEARN:
			continue
		var key := str(h[1])
		live[key] = true
		if not _hint_since.has(key):
			_hint_since[key] = now
		if kind != "place" and now - float(_hint_since[key]) > HINT_WINDOW:
			continue
		out.append(h)
	for key in _hint_since.keys():
		if not live.has(key):
			_hint_since.erase(key)
	return out


## One "[key chip]  what it does" row.
func _action_row(action: String, text: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#ffd58a")
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	chip.add_theme_stylebox_override("panel", sb)
	var key := Label.new()
	key.text = Inputs.label(action)
	key.add_theme_color_override("font_color", Color("#1a1f2b"))
	key.add_theme_font_size_override("font_size", 15)
	chip.add_child(key)
	row.add_child(chip)
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color("#eef4ff"))
	label.add_theme_font_size_override("font_size", 16)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(label)
	return row


func _pill_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PANEL_BG.r, PANEL_BG.g, PANEL_BG.b, 0.8)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 18.0
	sb.content_margin_top = 10.0
	sb.content_margin_right = 18.0
	sb.content_margin_bottom = 10.0
	return sb


func _build_toasts() -> void:
	_toasts = VBoxContainer.new()
	_toasts.name = "Toasts"
	_toasts.anchor_left = 0.5
	_toasts.anchor_right = 0.5
	_toasts.anchor_top = 0.0
	_toasts.anchor_bottom = 0.0
	_toasts.offset_top = 28.0
	_toasts.offset_bottom = 28.0
	_toasts.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toasts.grow_vertical = Control.GROW_DIRECTION_END
	_toasts.alignment = BoxContainer.ALIGNMENT_BEGIN
	_toasts.add_theme_constant_override("separation", 6)
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_toasts)


func _layout() -> void:
	if _stats != null:
		_stats.offset_right = 24.0 + BAR_SIZE.x
	if _toasts != null:
		_toasts.offset_top = 190.0


func _process(delta: float) -> void:
	_tick_vitals(delta)
	_tick_prompt()
	_tick_actions(delta)
	_tick_overlays()
	_tick_quest()
	_tick_compass()
	_tick_mood(delta)
	_tick_boss(delta)
	_tick_resources()
	_tick_skill_bar()
	_tick_form_bar()
	_tick_vignette(delta)


func _tick_vitals(delta: float) -> void:
	var hp := float(Game.state.get("hp", 100.0))
	var hp_max := maxf(1.0, float(Game.state.get("hp_max", 100.0)))
	var mana := float(Game.state.get("mana", 0.0))
	var mana_max := maxf(1.0, float(Game.state.get("mana_max", 1.0)))

	if not _vitals_init:
		_vitals_init = true
		_hp_value = hp
		_hp_trail_value = hp
		_hp_trail_speed = 0.0
	elif hp > _hp_value + 0.001:
		# Healing: the trail snaps forward with the real bar.
		_hp_trail_value = hp
		_hp_trail_speed = 0.0
	elif hp < _hp_value - 0.001:
		# New damage: catch up over TRAIL_TIME from the current gap.
		_hp_trail_speed = maxf(0.0, _hp_trail_value - hp) / TRAIL_TIME
	_hp_value = hp

	if _hp_trail_value > hp:
		_hp_trail_value = maxf(hp, _hp_trail_value - _hp_trail_speed * delta)
	else:
		_hp_trail_value = hp

	_hp_fill.max_value = hp_max
	_hp_fill.value = hp
	if _hp_trail != null:
		_hp_trail.max_value = hp_max
		_hp_trail.value = _hp_trail_value
	_hp_label.text = "HP %d / %d" % [roundi(hp), roundi(hp_max)]

	_mana_fill.max_value = mana_max
	_mana_fill.value = mana
	_mana_label.text = "Lifeblood %d / %d" % [roundi(mana), roundi(mana_max)]


func _tick_prompt() -> void:
	if _prompt_text == "":
		_prompt.visible = false
		return

	_prompt.visible = true
	if _prompt_label.text != _prompt_text:
		_prompt_label.text = _prompt_text

	var progress := 0.0
	if Game.player != null and is_instance_valid(Game.player):
		for child in Game.player.get_children():
			var interactor := child as Interactor
			if interactor != null:
				progress = interactor.hold_progress
				break
	_hold.visible = progress > 0.0
	_hold.value = progress


func _tick_overlays() -> void:
	var hidden := _overlays_hidden_now()
	_overlays_hidden = hidden
	if _stats != null:
		_stats.visible = not hidden
	if _quest_panel != null:
		_quest_panel.visible = not hidden and not _quest_current.is_empty()
	if _compass_panel != null:
		_compass_panel.visible = not hidden
	if _boss_panel != null:
		_boss_panel.visible = not hidden and _boss_enemy != null and is_instance_valid(_boss_enemy)
	if _resources_panel != null:
		_resources_panel.visible = not hidden and _colony_ui()
	if _skill_panel != null:
		_skill_panel.visible = not hidden and not _skill_slots.is_empty()
	if _form_panel != null:
		_form_panel.visible = not hidden and _unlocked_forms().size() > 1


## The colony panel (carrying, stockpiles, build keys, season) only matters
## once the settlers have arrived and the camp exists.
func _colony_ui() -> bool:
	return Sim.world != null and Sim.world.flags.has("settlement")


func _overlays_hidden_now() -> bool:
	if get_tree().paused:
		return true
	for node in get_tree().get_nodes_in_group("dialogue_ui"):
		if node.has_method("is_open") and bool(node.call("is_open")):
			return true
	for node in get_tree().get_nodes_in_group("menus"):
		if node.has_method("is_open"):
			return bool(node.call("is_open"))
	return false


func _has_hearth() -> bool:
	var built: Array = Game.state.get("built", [])
	return built.has("hearth")


func _dialogue_open() -> bool:
	for node in get_tree().get_nodes_in_group("dialogue_ui"):
		if node.has_method("is_open") and bool(node.call("is_open")):
			return true
	return false


func _on_interact_hint(text: String) -> void:
	_prompt_text = text
	if _prompt_label != null:
		_prompt_label.text = text
	if _prompt != null:
		_prompt.visible = text != ""
	if text == "":
		_hold.visible = false


func _on_toast(text: String) -> void:
	if text == "":
		return
	_toast_queue.append(text)
	if not _toast_active:
		_show_next_toast()


func _show_next_toast() -> void:
	if _toast_queue.is_empty():
		_toast_active = false
		return
	_toast_active = true
	var text: String = _toast_queue.pop_front()

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _pill_style())

	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", Color("#eef4ff"))
	panel.add_child(label)

	_toasts.add_child(panel)

	var tween := create_tween()
	tween.tween_interval(TOAST_HOLD)
	tween.tween_property(panel, "modulate:a", 0.0, TOAST_FADE)
	tween.tween_callback(_finish_toast.bind(panel))


func _finish_toast(panel: Control) -> void:
	if is_instance_valid(panel):
		panel.queue_free()
	_show_next_toast()


# --- shared styling ----------------------------------------------------------

func _panel_style(radius := 12, margin_x := 14.0, margin_y := 10.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PANEL_BG.r, PANEL_BG.g, PANEL_BG.b, PANEL_ALPHA)
	sb.set_corner_radius_all(radius)
	sb.corner_detail = 10
	sb.content_margin_left = margin_x
	sb.content_margin_top = margin_y
	sb.content_margin_right = margin_x
	sb.content_margin_bottom = margin_y
	return sb


func _slot_style(active := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PANEL_BG.r, PANEL_BG.g, PANEL_BG.b, 0.82)
	sb.set_corner_radius_all(10)
	sb.corner_detail = 8
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.55) if active else Color(1, 1, 1, 0.10)
	sb.content_margin_left = 6.0
	sb.content_margin_top = 4.0
	sb.content_margin_right = 6.0
	sb.content_margin_bottom = 4.0
	return sb


func _make_label_sized(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


# --- quest tracker -----------------------------------------------------------

func _build_quest_tracker() -> void:
	_quest_panel = PanelContainer.new()
	_quest_panel.name = "QuestTracker"
	_quest_panel.offset_left = 24.0
	_quest_panel.offset_right = 24.0 + QUEST_WIDTH
	_quest_panel.offset_top = 24.0
	_quest_panel.offset_bottom = 24.0
	_quest_panel.grow_vertical = Control.GROW_DIRECTION_END
	_quest_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_panel.add_theme_stylebox_override("panel", _panel_style(12, 16.0, 12.0))
	_root.add_child(_quest_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_panel.add_child(box)

	_quest_chapter = _make_label_sized("", 14, MUTED)
	box.add_child(_quest_chapter)

	_quest_title = _make_label_sized("", 18, ACCENT)
	_quest_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_quest_title)

	_quest_objective = _make_label_sized("", 15, TEXT_COLOR)
	_quest_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_quest_objective)

	_quest_progress = _make_label_sized("", 14, ACCENT)
	box.add_child(_quest_progress)

	# The village's own request, under the story quest.
	_village_line = _make_label_sized("", 14, Color("#9fd8ff"))
	_village_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_village_line.visible = false
	box.add_child(_village_line)
	_quest_panel.visible = false


func _current_quest() -> Dictionary:
	var story = Game.story
	if story != null and is_instance_valid(story) and story.has_method("current"):
		var value = story.call("current")
		if typeof(value) == TYPE_DICTIONARY and not (value as Dictionary).is_empty():
			return value as Dictionary
	var index := int(Game.state.get("quest_index", 0))
	if index >= 0 and index < Data.quests.size():
		var fallback = Data.quests[index]
		if typeof(fallback) == TYPE_DICTIONARY:
			return fallback as Dictionary
	return {}


func _refresh_quest() -> void:
	if _quest_panel == null:
		return
	if _quest_current.is_empty():
		_quest_panel.visible = false
		return

	var chapter_index := int(_quest_current.get("chapter", -1))
	var subtitle := ""
	if chapter_index >= 0 and chapter_index < Data.chapters.size():
		var chapter: Dictionary = Data.chapters[chapter_index]
		subtitle = str(chapter.get("subtitle", ""))
	if subtitle == "":
		subtitle = "Quest"
	_quest_chapter.text = subtitle.to_upper()

	_quest_title.text = str(_quest_current.get("title", ""))
	var objective := str(_quest_current.get("objective", ""))
	_quest_objective.text = _format_objective(objective)

	var kind := str(_quest_current.get("type", ""))
	if kind == "devour" or kind == "kill":
		var count := maxi(1, int(_quest_current.get("count", 1)))
		var done := clampi(_quest_progress_value, 0, count)
		_quest_progress.text = "%d / %d" % [done, count]
		_quest_progress.visible = true
	else:
		_quest_progress.visible = false
	_quest_panel.visible = not _overlays_hidden


func _format_objective(text: String) -> String:
	var hint := Inputs.label("interact")
	var out := text.replace(" F)", " %s)" % hint)
	out = out.replace(" F ", " %s " % hint)
	out = out.replace("(press F", "(press " + hint)
	return out


func _on_quest_started(quest: Dictionary) -> void:
	_quest_current = quest
	_quest_progress_value = int(Game.state.get("quest_progress", 0))
	_refresh_quest()
	if quest.is_empty():
		return
	_quest_slide_in()


func _on_quest_progress(quest: Dictionary, progress: int) -> void:
	_quest_current = quest
	_quest_progress_value = progress
	_refresh_quest()


func _on_quest_completed(_quest: Dictionary) -> void:
	_quest_progress_value = maxi(_quest_progress_value, int(_quest_current.get("count", _quest_progress_value)))
	_refresh_quest()
	_show_quest_banner()


func _tick_quest() -> void:
	_village_clock -= get_process_delta_time()
	if _village_clock <= 0.0 and _village_line != null:
		_village_clock = 0.5
		var req_node := get_tree().get_first_node_in_group("village_requests")
		var text := str(req_node.call("summary")) if req_node != null else ""
		var party := str(req_node.call("party_summary")) if req_node != null else ""
		var rows: Array[String] = []
		if text != "":
			rows.append("Village · " + text)
		if party != "":
			rows.append(party)
		_village_line.text = "\n".join(rows)
		_village_line.visible = not rows.is_empty()
	if _quest_current.is_empty():
		return
	if str(_quest_current.get("type", "")) == "devour" or str(_quest_current.get("type", "")) == "kill":
		var current := int(Game.state.get("quest_progress", 0))
		if current != _quest_progress_value:
			_quest_progress_value = current
			_refresh_quest()


func _quest_slide_in() -> void:
	if _quest_panel == null:
		return
	if _quest_tween != null and _quest_tween.is_valid():
		_quest_tween.kill()
	var target_left := 24.0
	var target_right := 24.0 + QUEST_WIDTH
	_quest_panel.offset_left = target_left - 380.0
	_quest_panel.offset_right = target_right - 380.0
	_quest_panel.modulate.a = 0.0
	_quest_tween = create_tween()
	_quest_tween.set_parallel(true)
	_quest_tween.tween_property(_quest_panel, "offset_left", target_left, 0.32) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_quest_tween.tween_property(_quest_panel, "offset_right", target_right, 0.32) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_quest_tween.tween_property(_quest_panel, "modulate:a", 1.0, 0.24)


func _build_quest_banner() -> void:
	_quest_banner = PanelContainer.new()
	_quest_banner.name = "QuestComplete"
	_quest_banner.anchor_left = 0.5
	_quest_banner.anchor_right = 0.5
	_quest_banner.offset_top = 148.0
	_quest_banner.offset_bottom = 148.0
	_quest_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_quest_banner.grow_vertical = Control.GROW_DIRECTION_END
	_quest_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_banner.add_theme_stylebox_override("panel", _panel_style(12, 24.0, 10.0))
	_root.add_child(_quest_banner)

	var label := _make_label_sized("Quest complete", 18, ACCENT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quest_banner.add_child(label)
	_quest_banner.visible = false


func _show_quest_banner() -> void:
	if _quest_banner == null:
		return
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_quest_banner.visible = true
	_quest_banner.modulate.a = 0.0
	_banner_tween = create_tween()
	_banner_tween.tween_property(_quest_banner, "modulate:a", 1.0, 0.18)
	_banner_tween.tween_interval(2.5)
	_banner_tween.tween_property(_quest_banner, "modulate:a", 0.0, 0.35)
	_banner_tween.tween_callback(_hide_quest_banner)


func _hide_quest_banner() -> void:
	if _quest_banner != null:
		_quest_banner.visible = false


# --- compass -----------------------------------------------------------------

# --- village mood badge (CrimeSystem state) ----------------------------------------

const MOOD_COLORS := {"uneasy": Color("#e8c46a"), "suspicious": Color("#e89a4a"),
	"hostile": Color("#e8604a"), "exiled": Color("#c23a3a")}
var _mood_label: Label = null
var _mood_clock := 0.0


func _build_mood() -> void:
	_mood_label = Label.new()
	_mood_label.name = "VillageMood"
	_mood_label.anchor_left = 0.5
	_mood_label.anchor_right = 0.5
	_mood_label.offset_left = -200.0
	_mood_label.offset_right = 200.0
	_mood_label.offset_top = 24.0 + COMPASS_HEIGHT + 6.0
	_mood_label.offset_bottom = 24.0 + COMPASS_HEIGHT + 30.0
	_mood_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mood_label.add_theme_font_size_override("font_size", 15)
	_mood_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_mood_label.add_theme_constant_override("outline_size", 5)
	_mood_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mood_label.visible = false
	_root.add_child(_mood_label)


func _tick_mood(delta: float) -> void:
	if _mood_label == null:
		return
	_mood_clock -= delta
	if _mood_clock > 0.0:
		return
	_mood_clock = 0.5
	var state := "calm"
	if Sim.world != null and Sim.world.flags.has("settlement"):
		state = CrimeSystem.state(Sim.world)
	_mood_label.visible = state != "calm" and not _overlays_hidden
	if _mood_label.visible:
		_mood_label.text = "Village: " + state.capitalize()
		_mood_label.add_theme_color_override("font_color", MOOD_COLORS.get(state, Color.WHITE))


## The villager Ethan could greet right now, or null.
func _greet_target() -> Node3D:
	var player := Game.player
	if player == null or not is_instance_valid(player):
		return null
	for n in get_tree().get_nodes_in_group("villagers"):
		var v := n as Node3D
		if v != null and v.is_visible_in_tree() and v.has_method("brain_alive") and bool(v.call("brain_alive")) \
				and v.global_position.distance_to(player.global_position) < 3.0:
			return v
	return null


func _build_compass() -> void:
	_compass_panel = PanelContainer.new()
	_compass_panel.name = "Compass"
	_compass_panel.anchor_left = 0.5
	_compass_panel.anchor_right = 0.5
	_compass_panel.offset_left = -COMPASS_WIDTH * 0.5
	_compass_panel.offset_right = COMPASS_WIDTH * 0.5
	_compass_panel.offset_top = 24.0
	_compass_panel.offset_bottom = 24.0 + COMPASS_HEIGHT
	_compass_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_compass_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compass_panel.add_theme_stylebox_override("panel", _panel_style(12, 4.0, 4.0))
	_root.add_child(_compass_panel)

	_compass = CompassStrip.new(self)
	_compass.name = "Strip"
	_compass.custom_minimum_size = Vector2(COMPASS_WIDTH - 8.0, COMPASS_HEIGHT - 8.0)
	_compass_panel.add_child(_compass)


func _tick_compass() -> void:
	if _compass == null or _overlays_hidden:
		return
	_compass.queue_redraw()


func _player_position() -> Vector3:
	var p := Game.player
	if p != null and is_instance_valid(p) and p is Node3D:
		return (p as Node3D).global_position
	return Vector3.ZERO


func _camera_yaw() -> float:
	var p := Game.player
	if p != null and is_instance_valid(p):
		var rig = p.get("camera_rig")
		if rig != null and is_instance_valid(rig):
			var value = rig.get("yaw")
			if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
				return float(value)
	return 0.0


func _story_marker() -> Vector3:
	if Game.story == null or not is_instance_valid(Game.story):
		return Vector3.INF
	if not Game.story.has_method("marker"):
		return Vector3.INF
	var value = Game.story.marker()
	if typeof(value) == TYPE_VECTOR3:
		return value
	return Vector3.INF


func _draw_text_centered(c: Control, x: float, y: float, text: String, size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	c.draw_string(font, Vector2(x - width * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _draw_diamond(c: Control, x: float, y: float, radius: float, color: Color) -> void:
	var points := PackedVector2Array([
		Vector2(x, y - radius),
		Vector2(x + radius, y),
		Vector2(x, y + radius),
		Vector2(x - radius, y),
	])
	c.draw_colored_polygon(points, color)


func draw_compass(c: Control) -> void:
	var width := c.size.x
	if width <= 1.0:
		return
	var center_x := width * 0.5
	var half_width := width * 0.5
	var yaw := _camera_yaw()
	var player := _player_position()

	var cardinals := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	for i in 16:
		var heading := TAU * float(i) / 16.0
		var rel := wrapf(heading + yaw, -PI, PI)
		if absf(rel) > COMPASS_HALF_SPAN:
			continue
		var x := center_x + (rel / COMPASS_HALF_SPAN) * half_width
		var major := i % 2 == 0
		var tick_alpha := 0.55 if major else 0.30
		var tick_color := Color(MUTED.r, MUTED.g, MUTED.b, tick_alpha)
		c.draw_line(Vector2(x, 15.0), Vector2(x, 22.0 if major else 19.0), tick_color, 1.0)
		if major:
			var label: String = cardinals[i / 2]
			_draw_text_centered(c, x, 12.0, label, 14, Color(TEXT_COLOR.r, TEXT_COLOR.g, TEXT_COLOR.b, 0.9))

	var marker := _story_marker()
	var marker_x := -9999.0
	if marker != Vector3.INF:
		var m_off := marker - player
		var m_rel := clampf(wrapf(atan2(m_off.x, -m_off.z) + yaw, -PI, PI), -COMPASS_HALF_SPAN, COMPASS_HALF_SPAN)
		marker_x = center_x + (m_rel / COMPASS_HALF_SPAN) * half_width

	# Place names: nearest first, never overlapping each other or the quest marker.
	var taken: Array = [marker_x]
	var nearby := []
	for key in Data.places.keys():
		var place: Dictionary = Data.places[key]
		var arr: Array = place.get("at", [])
		if arr.size() < 2:
			continue
		var dx := float(arr[0]) - player.x
		var dz := float(arr[1]) - player.z
		var d := Vector2(dx, dz).length()
		if d > 4.0 and d < 220.0:
			nearby.append([d, dx, dz, str(place.get("name", key))])
	nearby.sort_custom(func(p, q): return p[0] < q[0])
	for item in nearby:
		var rel := wrapf(atan2(item[1], -item[2]) + yaw, -PI, PI)
		if absf(rel) > COMPASS_HALF_SPAN:
			continue
		var x := center_x + (rel / COMPASS_HALF_SPAN) * half_width
		var clear := true
		for t in taken:
			if absf(float(t) - x) < 90.0:
				clear = false
				break
		c.draw_circle(Vector2(x, 25.0), 2.2, Color(MUTED.r, MUTED.g, MUTED.b, 0.8))
		if clear:
			taken.append(x)
			_draw_text_centered(c, x, 32.0, item[3], 11, Color(MUTED.r, MUTED.g, MUTED.b, 0.8))

	if marker != Vector3.INF:
		var offset := marker - player
		var bearing := atan2(offset.x, -offset.z)
		var rel := wrapf(bearing + yaw, -PI, PI)
		var clamped := clampf(rel, -COMPASS_HALF_SPAN, COMPASS_HALF_SPAN)
		var x := center_x + (clamped / COMPASS_HALF_SPAN) * half_width
		_draw_diamond(c, x, 15.0, 5.5, ACCENT)
		var distance := Vector2(offset.x, offset.z).length()
		_draw_text_centered(c, x, 31.0, "%d m" % roundi(distance), 14, Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.92))


# --- boss bar ----------------------------------------------------------------

func _build_boss_bar() -> void:
	_boss_panel = PanelContainer.new()
	_boss_panel.name = "BossBar"
	_boss_panel.anchor_left = 0.5
	_boss_panel.anchor_right = 0.5
	_boss_panel.offset_left = -BOSS_WIDTH * 0.5
	_boss_panel.offset_right = BOSS_WIDTH * 0.5
	_boss_panel.offset_top = 64.0
	_boss_panel.offset_bottom = 64.0
	_boss_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_boss_panel.grow_vertical = Control.GROW_DIRECTION_END
	_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.add_theme_stylebox_override("panel", _panel_style(12, 14.0, 8.0))
	_root.add_child(_boss_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.add_child(box)

	_boss_name = _make_label_sized("", 16, Color("#f4e7e7"))
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_boss_name)

	_boss_status = _make_label_sized("", 13, Color("#ffb38a"))
	_boss_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_status.visible = false

	var bar := _make_bar(BOSS_RED, true)
	_boss_fill = bar.get("fill") as ProgressBar
	_boss_trail = bar.get("trail") as ProgressBar
	var holder := bar.get("holder") as Control
	holder.custom_minimum_size = Vector2(BOSS_WIDTH - 28.0, BOSS_BAR_HEIGHT)
	box.add_child(holder)
	box.add_child(_boss_status)
	_boss_panel.visible = false


func _on_boss_changed(enemy: Node) -> void:
	_boss_enemy = enemy
	if enemy == null or not is_instance_valid(enemy):
		_boss_enemy = null
		if _boss_panel != null:
			_boss_panel.visible = false
		return
	_boss_hp = _enemy_hp(enemy)
	_boss_trail_value = _boss_hp
	_boss_trail_speed = 0.0
	if _boss_name != null:
		var value = enemy.get("display_name")
		_boss_name.text = str(value) if value != null and str(value) != "" else str(enemy.name)
	if _boss_panel != null and not _overlays_hidden:
		_boss_panel.visible = true


func _enemy_hp(enemy: Node) -> float:
	var value = enemy.get("hp")
	if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
		return maxf(0.0, float(value))
	return 0.0


func _tick_boss(delta: float) -> void:
	if _boss_enemy == null:
		return
	if not is_instance_valid(_boss_enemy) or _boss_enemy.is_queued_for_deletion():
		_boss_enemy = null
		if _boss_panel != null:
			_boss_panel.visible = false
		return

	var hp := _enemy_hp(_boss_enemy)
	var max_hp = _boss_enemy.get("max_hp")
	var hp_max := 1.0
	if typeof(max_hp) == TYPE_FLOAT or typeof(max_hp) == TYPE_INT:
		hp_max = maxf(1.0, float(max_hp))

	if hp > _boss_hp + 0.001:
		_boss_trail_value = hp
		_boss_trail_speed = 0.0
	elif hp < _boss_hp - 0.001:
		_boss_trail_speed = maxf(0.0, _boss_trail_value - hp) / TRAIL_TIME
	_boss_hp = hp

	if _boss_trail_value > hp:
		_boss_trail_value = maxf(hp, _boss_trail_value - _boss_trail_speed * delta)
	else:
		_boss_trail_value = hp

	if _boss_status != null:
		var status := str(_boss_enemy.call("boss_status")) if _boss_enemy.has_method("boss_status") else ""
		_boss_status.text = status
		_boss_status.visible = status != ""
		_boss_status.add_theme_color_override("font_color", Color("#ffd27a") if status.begins_with("ROOTS") else Color("#c9b8a8"))

	if _boss_fill != null:
		_boss_fill.max_value = hp_max
		_boss_fill.value = hp
	if _boss_trail != null:
		_boss_trail.max_value = hp_max
		_boss_trail.value = _boss_trail_value

	if hp <= 0.0:
		_boss_enemy = null
		if _boss_panel != null:
			_boss_panel.visible = false


# --- resources ---------------------------------------------------------------

func _build_resources() -> void:
	_resources_panel = PanelContainer.new()
	_resources_panel.name = "Resources"
	_resources_panel.anchor_left = 1.0
	_resources_panel.anchor_right = 1.0
	_resources_panel.offset_left = -24.0 - 230.0
	_resources_panel.offset_right = -24.0
	_resources_panel.offset_top = 24.0
	_resources_panel.offset_bottom = 24.0
	_resources_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_resources_panel.grow_vertical = Control.GROW_DIRECTION_END
	_resources_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resources_panel.add_theme_stylebox_override("panel", _panel_style(12, 14.0, 10.0))
	_root.add_child(_resources_panel)

	_resources_box = VBoxContainer.new()
	_resources_box.name = "Rows"
	_resources_box.add_theme_constant_override("separation", 4)
	_resources_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resources_panel.add_child(_resources_box)

	_resources_panel.visible = false


func _resource_title(text: String) -> void:
	_resources_box.add_child(_make_label_sized(text, 14, MUTED))


func _resource_muted(text: String) -> void:
	_resources_box.add_child(_make_label_sized(text, 14, Color(MUTED.r, MUTED.g, MUTED.b, 0.62)))


func _resource_carry_row(text: String) -> void:
	_resources_box.add_child(_make_label_sized(text, 15, TEXT_COLOR))


func _resource_store_row(text: String, count: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resources_box.add_child(row)

	var name_label := _make_label_sized(text, 15, TEXT_COLOR)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)

	var value_label := _make_label_sized(str(count), 15, Color("#eef4ff"))
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.custom_minimum_size = Vector2(40.0, 0.0)
	row.add_child(value_label)


func _item_name(def_id: String) -> String:
	var name := str(Defs.item(def_id).get("name", ""))
	return name if name != "" else def_id.capitalize()


func _refresh_resources(_pulse := false) -> void:
	if _resources_box == null:
		return
	for child in _resources_box.get_children():
		_resources_box.remove_child(child)
		child.queue_free()

	_resource_title("CARRYING")
	var carried := 0
	if Sim.world != null:
		var carry := Items.player_carry(Sim.world)
		for item_id in Items.stacks_in(Sim.world, carry):
			if carried >= 4:
				break
			var record: Dictionary = Sim.world.store("items").get(item_id, {})
			var def_id := str(record.get("def", ""))
			_resource_carry_row("%s ×%d" % [_item_name(def_id), int(record.get("count", 0))])
			carried += 1
	if carried == 0:
		_resource_muted("—")

	_resource_title("IN STOCKPILES")
	var totals: Dictionary = {}
	if Sim.world != null:
		totals = Items.stockpile_totals(Sim.world)
	if totals.is_empty():
		if Sim.world != null and not Items.stockpiles(Sim.world).is_empty():
			_resource_muted("Empty — drop items inside the ring")
		else:
			_resource_muted("No stockpile yet — %s to stake one" % Inputs.label("stake"))
	else:
		for def_id in totals:
			_resource_store_row(_item_name(str(def_id)), int(totals[def_id]))

	_resource_muted("%s build/stake · %s mark tree/rock · %s field lens" % [
		Inputs.label("stake"), Inputs.label("mark"), Inputs.label("lens"),
	])
	if Sim.world != null and Sim.world.flags.has("settlement"):
		var tier := VillageSystem.tier_def(VillageSystem.tier(Sim.world))
		_resource_title("VILLAGE")
		_resource_store_row("Trust · %s" % str(tier["name"]), roundi(VillageSystem.trust(Sim.world)))
	if Sim.world != null:
		var weather := "rain" if WeatherSystem.raining(Sim.world) else "dry"
		_resource_muted("Day %d · %s season · %s" % [Sim.world.clock.day() + 1, Sim.world.clock.season(), weather])


func _tick_resources() -> void:
	if _resources_panel == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var visible := not _overlays_hidden and _colony_ui() and (now < _resources_until or _stake_busy())
	if _resources_panel.visible != visible:
		_resources_panel.visible = visible
	if _resources_dirty:
		_resources_dirty = false
		_refresh_resources(false)


func _on_resources_changed() -> void:
	_resources_dirty = true


## Show the stores / carrying panel for a few seconds (it hides itself again).
## Called when the player picks up, drops or stores something.
func peek_resources() -> void:
	_peek_resources()


func _peek_resources() -> void:
	_resources_until = Time.get_ticks_msec() / 1000.0 + RESOURCES_SHOW_TIME


func _stake_busy() -> bool:
	var stake := _stake_tool()
	return stake != null and (bool(stake.call("is_picking")) or bool(stake.call("is_placing")))


func _stake_tool() -> Node:
	if Game.player == null or not is_instance_valid(Game.player):
		return null
	return Game.player.get_node_or_null("Stake")


func _on_sim_event(event: Dictionary) -> void:
	var type := str(event.get("type", ""))
	if type.begins_with("item_") or type.begins_with("stockpile_"):
		_resources_dirty = true
		if type == "stockpile_staked":
			_peek_resources()
	elif type == "village_trust":
		var delta := float(event.get("delta", 0.0))
		# Small hauling gains add up quietly; real help gets a word.
		if absf(delta) >= 1.0:
			var why := str(event.get("reason", ""))
			Events.toast.emit("Village trust %+d · %s" % [roundi(delta), why.left(1).to_upper() + why.substr(1)])
		_resources_dirty = true
	elif type == "village_plan":
		Events.toast.emit("The village: %s" % str(event.get("text", "")))
	elif type == "village_tier":
		var t := VillageSystem.tier_def(str(event.get("tier", "")))
		if bool(event.get("rose", true)):
			Events.toast.emit("The village now sees you as %s. %s" % [str(t["name"]), str(t["unlock"])])
		else:
			Events.toast.emit("The village's trust has slipped to %s." % str(t["name"]))
		_peek_resources()


func _on_building_built(_building_id: String) -> void:
	_resources_dirty = true


# --- skill bar ---------------------------------------------------------------

func _build_skill_bar() -> void:
	_skill_panel = PanelContainer.new()
	_skill_panel.name = "SkillBar"
	_skill_panel.anchor_left = 1.0
	_skill_panel.anchor_right = 1.0
	_skill_panel.anchor_top = 1.0
	_skill_panel.anchor_bottom = 1.0
	_skill_panel.offset_left = -24.0
	_skill_panel.offset_right = -24.0
	_skill_panel.offset_top = -24.0
	_skill_panel.offset_bottom = -24.0
	_skill_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_skill_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_skill_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_panel.add_theme_stylebox_override("panel", _panel_style(12, 8.0, 8.0))
	_root.add_child(_skill_panel)

	_skill_row = HBoxContainer.new()
	_skill_row.add_theme_constant_override("separation", 6)
	_skill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_panel.add_child(_skill_row)
	_skill_panel.visible = false


func _rebuild_skill_bar() -> void:
	if _skill_row == null:
		return
	for child in _skill_row.get_children():
		child.queue_free()
	_skill_slots.clear()

	var form := _current_form()
	if form != "slime":
		var info: Dictionary = Data.form(form)
		var attack = info.get("attack", {})
		if typeof(attack) == TYPE_DICTIONARY and not (attack as Dictionary).is_empty():
			var attack_name := str((attack as Dictionary).get("name", "Attack"))
			var attack_cd := float((attack as Dictionary).get("cooldown", 0.0))
			_add_skill_slot("attack", attack_name, "attack", attack_cd)
		var skill = info.get("skill", {})
		if typeof(skill) == TYPE_DICTIONARY and not (skill as Dictionary).is_empty():
			var skill_name := str((skill as Dictionary).get("name", "Skill"))
			var skill_cd := float((skill as Dictionary).get("cooldown", 0.0))
			_add_skill_slot("skill", skill_name, "skill", skill_cd)
	else:
		var skills: Dictionary = Game.state.get("skills", {})
		for skill_id: String in _slot_order():
			if not bool(skills.get(skill_id, false)):
				continue
			var skill: Dictionary = Data.skill(skill_id)
			var action := str(skill.get("action", "attack"))
			var skill_name := str(skill.get("name", skill_id.capitalize()))
			_add_skill_slot(action, skill_name, skill_id, float(skill.get("cooldown", 0.0)))


## Base-body skills in button order (attack, skill, burst, dash), one per button.
func _slot_order() -> Array[String]:
	var out: Array[String] = []
	var skills: Dictionary = Game.state.get("skills", {})
	var all: Dictionary = Data.raw.get("skills", {})
	for action in ["attack", "skill", "burst", "dash"]:
		for id in all:
			if str((all[id] as Dictionary).get("action", "")) == action and bool(skills.get(id, false)):
				out.append(str(id))
				break
	return out


func _add_skill_slot(action: String, skill_name: String, cooldown_id: String, max_cooldown: float) -> void:
	var slot := Control.new()
	slot.custom_minimum_size = Vector2(98.0, 62.0)
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_row.add_child(slot)

	var background := PanelContainer.new()
	background.anchor_right = 1.0
	background.anchor_bottom = 1.0
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.add_theme_stylebox_override("panel", _slot_style())
	slot.add_child(background)

	var content := VBoxContainer.new()
	content.anchor_right = 1.0
	content.anchor_bottom = 1.0
	content.offset_left = 5.0
	content.offset_top = 4.0
	content.offset_right = -5.0
	content.offset_bottom = -4.0
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 1)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(content)

	var key_label := _make_label_sized(Inputs.label(action), 14, ACCENT)
	key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(key_label)

	var name_label := _make_label_sized(skill_name, 14, TEXT_COLOR)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(name_label)

	var overlay := ColorRect.new()
	overlay.anchor_right = 1.0
	overlay.anchor_bottom = 1.0
	overlay.color = Color(0.02, 0.03, 0.05, 0.66)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.visible = false
	slot.add_child(overlay)

	var cooldown_label := _make_label_sized("", 16, Color("#f4f7ff"))
	cooldown_label.anchor_right = 1.0
	cooldown_label.anchor_bottom = 1.0
	cooldown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cooldown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cooldown_label.visible = false
	slot.add_child(cooldown_label)

	_skill_slots.append({
		"overlay": overlay,
		"label": cooldown_label,
		"id": cooldown_id,
		"max": maxf(0.001, max_cooldown),
	})


func _tick_skill_bar() -> void:
	if _skill_panel == null:
		return
	var player := Game.player
	var has_cooldown := player != null and is_instance_valid(player) and player.has_method("cooldown_left")
	for entry in _skill_slots:
		var overlay := entry.get("overlay") as ColorRect
		var cooldown_label := entry.get("label") as Label
		if overlay == null:
			continue
		var left := 0.0
		if has_cooldown:
			left = maxf(0.0, _as_float(player.call("cooldown_left", entry.get("id", "")), 0.0))
		if left > 0.01:
			overlay.visible = true
			cooldown_label.visible = true
			cooldown_label.text = "%.1f" % left
			var total := float(entry.get("max", 1.0))
			overlay.color = Color(0.02, 0.03, 0.05, clampf(0.35 + 0.45 * (left / total), 0.35, 0.8))
		else:
			overlay.visible = false
			cooldown_label.visible = false


func _as_float(value, fallback: float) -> float:
	if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
		return float(value)
	return fallback


func _on_skill_unlocked(_skill_id: String) -> void:
	_rebuild_skill_bar()


# --- form bar ----------------------------------------------------------------

func _build_form_bar() -> void:
	_form_panel = PanelContainer.new()
	_form_panel.name = "FormBar"
	_form_panel.anchor_left = 0.5
	_form_panel.anchor_right = 0.5
	_form_panel.anchor_top = 1.0
	_form_panel.anchor_bottom = 1.0
	_form_panel.offset_left = -235.0
	_form_panel.offset_right = 235.0
	_form_panel.offset_top = -104.0
	_form_panel.offset_bottom = -64.0
	_form_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_form_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_form_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_form_panel.add_theme_stylebox_override("panel", _panel_style(12, 14.0, 8.0))
	_root.add_child(_form_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_form_panel.add_child(box)

	_form_row = HBoxContainer.new()
	_form_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_form_row.add_theme_constant_override("separation", 6)
	_form_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_form_row)

	_essence_holder = Control.new()
	_essence_holder.custom_minimum_size = Vector2(220.0, 6.0)
	_essence_holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_essence_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_essence_holder)

	var essence_bg := Panel.new()
	essence_bg.anchor_right = 1.0
	essence_bg.anchor_bottom = 1.0
	essence_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	essence_bg.add_theme_stylebox_override("panel", _bar_style(BAR_BG, 0.9))
	_essence_holder.add_child(essence_bg)

	_essence_fill = _make_progress(ESSENCE_COLOR, false)
	_essence_holder.add_child(_essence_fill)

	_form_lock = _make_label_sized("", 14, ACCENT)
	_form_lock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_form_lock)

	_form_hint = _make_label_sized("", 14, MUTED)
	_form_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_form_hint)

	_form_panel.visible = false


func _unlocked_forms() -> Array:
	var forms = Game.state.get("forms", ["slime"])
	if typeof(forms) == TYPE_ARRAY:
		return forms
	return ["slime"]


func _forms_node() -> Node:
	var player := Game.player
	if player != null and is_instance_valid(player):
		return player.get_node_or_null("Forms")
	return null


func _current_form() -> String:
	var forms := _forms_node()
	if forms != null and forms.has_method("current"):
		var value: Variant = forms.call("current")
		if typeof(value) == TYPE_STRING and str(value) != "":
			return str(value)
	return str(Game.state.get("form", "slime"))


func _form_value(method: String, id: String, fallback: float) -> float:
	var forms := _forms_node()
	if forms != null and forms.has_method(method):
		return _as_float(forms.call(method, id), fallback)
	return fallback


func _form_essence_max() -> float:
	var rules = Data.raw.get("form_rules", {})
	if typeof(rules) == TYPE_DICTIONARY:
		return maxf(1.0, float((rules as Dictionary).get("essence_max", 100.0)))
	return 100.0


func _rebuild_form_bar() -> void:
	if _form_row == null:
		return
	for child in _form_row.get_children():
		child.queue_free()

	var unlocked := _unlocked_forms()
	if unlocked.size() <= 1:
		_form_panel.visible = false
		return

	var current := _current_form()
	for raw_id in unlocked:
		var form_id := str(raw_id)
		var info: Dictionary = Data.form(form_id)
		var active := form_id == current
		var pill := PanelContainer.new()
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_theme_stylebox_override("panel", _slot_style(active))
		_form_row.add_child(pill)

		var pill_color := ACCENT if active else TEXT_COLOR
		var label := _make_label_sized(str(info.get("name", form_id.capitalize())), 14, pill_color)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pill.add_child(label)

	_update_form_state()
	_form_panel.visible = not _overlays_hidden
	_form_shown = current


func _update_form_state() -> void:
	var current := _current_form()
	var non_slime := current != "slime"
	_essence_holder.visible = non_slime
	if non_slime:
		var essence_max := _form_essence_max()
		_essence_fill.max_value = essence_max
		_essence_fill.value = clampf(_form_value("essence", current, 0.0), 0.0, essence_max)
		var lockout := _form_value("lockout", current, 0.0)
		_form_lock.visible = lockout > 0.01
		_form_lock.text = "Locked  %.1fs" % lockout
	else:
		_form_lock.visible = false
		_form_lock.text = ""
	_form_hint.text = "Change form:  " + Inputs.label("form_cycle")


func _tick_form_bar() -> void:
	if _form_panel == null:
		return
	if _current_form() != _form_shown:
		_form_shown = _current_form()
		_rebuild_form_bar()
		return
	if _form_panel.visible:
		_update_form_state()


func _on_form_unlocked(_form_id: String) -> void:
	_rebuild_form_bar()
	_rebuild_skill_bar()


func _on_form_changed(_form_id: String) -> void:
	_rebuild_form_bar()
	_rebuild_skill_bar()


func _on_game_started(_new_game: bool) -> void:
	_quest_current = _current_quest()
	_quest_progress_value = int(Game.state.get("quest_progress", 0))
	_refresh_quest()
	_refresh_resources(false)
	_rebuild_skill_bar()
	_rebuild_form_bar()


func _on_input_mode_changed(_mode: String, _family: String) -> void:
	_refresh_quest()
	_rebuild_skill_bar()
	_rebuild_form_bar()


# --- chapter card ------------------------------------------------------------

func _build_chapter_card() -> void:
	_chapter_card = Control.new()
	_chapter_card.name = "ChapterCard"
	_chapter_card.anchor_right = 1.0
	_chapter_card.anchor_bottom = 1.0
	_chapter_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chapter_card.visible = false
	_root.add_child(_chapter_card)

	_chapter_dim = ColorRect.new()
	_chapter_dim.anchor_right = 1.0
	_chapter_dim.anchor_bottom = 1.0
	_chapter_dim.color = Color(0.015, 0.022, 0.038, 0.0)
	_chapter_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chapter_card.add_child(_chapter_dim)

	_chapter_content = VBoxContainer.new()
	_chapter_content.anchor_left = 0.5
	_chapter_content.anchor_right = 0.5
	_chapter_content.anchor_top = 0.5
	_chapter_content.anchor_bottom = 0.5
	_chapter_content.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_chapter_content.grow_vertical = Control.GROW_DIRECTION_BOTH
	_chapter_content.alignment = BoxContainer.ALIGNMENT_CENTER
	_chapter_content.add_theme_constant_override("separation", 10)
	_chapter_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chapter_card.add_child(_chapter_content)

	_chapter_subtitle = _make_label_sized("", 18, MUTED)
	_chapter_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chapter_content.add_child(_chapter_subtitle)

	_chapter_title = _make_label_sized("", 54, ACCENT)
	_chapter_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chapter_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chapter_title.custom_minimum_size = Vector2(780.0, 0.0)
	_chapter_title.add_theme_constant_override("outline_size", 8)
	_chapter_title.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.05, 0.85))
	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["Georgia", "Times New Roman", "DejaVu Serif", "serif"])
	_chapter_title.add_theme_font_override("font", serif)
	_chapter_content.add_child(_chapter_title)


func _on_chapter_started(chapter: Dictionary) -> void:
	if _chapter_card == null:
		return
	_chapter_subtitle.text = str(chapter.get("subtitle", ""))
	_chapter_title.text = str(chapter.get("title", "")).to_upper()
	_chapter_card.visible = true
	_chapter_dim.color = Color(0.015, 0.022, 0.038, 0.0)
	_chapter_content.modulate.a = 0.0

	if _chapter_tween != null and _chapter_tween.is_valid():
		_chapter_tween.kill()
	_chapter_tween = create_tween()
	_chapter_tween.tween_property(_chapter_dim, "color:a", 0.62, 0.6)
	_chapter_tween.parallel().tween_property(_chapter_content, "modulate:a", 1.0, 0.6)
	_chapter_tween.tween_interval(2.0)
	_chapter_tween.tween_property(_chapter_dim, "color:a", 0.0, 0.6)
	_chapter_tween.parallel().tween_property(_chapter_content, "modulate:a", 0.0, 0.6)
	_chapter_tween.tween_callback(_hide_chapter_card)


func _hide_chapter_card() -> void:
	if _chapter_card != null:
		_chapter_card.visible = false


# --- damage vignette ---------------------------------------------------------

func _build_vignette() -> void:
	_vignette = ColorRect.new()
	_vignette.name = "DamageVignette"
	_vignette.anchor_right = 1.0
	_vignette.anchor_bottom = 1.0
	_vignette.color = Color.WHITE
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;

uniform vec4 tint : source_color = vec4(0.72, 0.055, 0.055, 1.0);
uniform float intensity : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = UV - vec2(0.5);
	p.x *= 1.12;
	float d = length(p) * 1.75;
	float edge = smoothstep(0.46, 1.08, d);
	COLOR = vec4(tint.rgb, edge * intensity);
}
"""
	_vignette_mat = ShaderMaterial.new()
	_vignette_mat.shader = shader
	_vignette_mat.set_shader_parameter("intensity", 0.0)
	_vignette.material = _vignette_mat
	_root.add_child(_vignette)


func _on_player_damaged(_amount: float) -> void:
	_damage_flash = 1.0


func _tick_vignette(delta: float) -> void:
	if _vignette_mat == null:
		return
	_vignette_time += delta
	_damage_flash = maxf(0.0, _damage_flash - delta * 2.4)
	var intensity := _damage_flash * 0.85
	var hp := float(Game.state.get("hp", 100.0))
	var hp_max := maxf(1.0, float(Game.state.get("hp_max", 100.0)))
	if hp / hp_max < 0.25:
		var pulse := 0.12 + 0.06 * (0.5 + 0.5 * sin(_vignette_time * 4.0))
		intensity = maxf(intensity, pulse)
	_vignette_mat.set_shader_parameter("intensity", clampf(intensity, 0.0, 1.0))

