class_name StakeTool
extends Node
## The build/stake tool (M4). B opens a small picker of known designs plus
## "Stockpile"; choosing one enters placement mode with a translucent ghost five
## metres ahead of the player. R rotates in 90 degree steps, B or interact
## confirms, and menu/Esc cancels without opening the pause menu.
##
## Built entirely in code. The ghost is presentation only; confirming submits
## the ordinary stake_site / stake_stockpile sim command.

const STOCKPILE_ID := "stockpile"
const STOCKPILE_RADIUS := 3.0
const FIELD_ID := "field"
const FIELD_MIN := 4.0
const FIELD_MAX := 16.0
const GHOST_DISTANCE := 5.0
const GHOST_HEIGHT := 2.5
const VALIDATE_INTERVAL := 0.2
const ROTATE_STEP := PI * 0.5

const OK_COLOR := Color("#7ff0d8")
const BAD_COLOR := Color("#a8452f")
const GHOST_ALPHA := 0.35

const PANEL_BG := Color("#0f1420")
const PANEL_ALPHA := 0.78
const MUTED := Color("#9fb0c8")
const TEXT_COLOR := Color("#d7e2f0")
const ACCENT := Color("#ffd58a")

## Where the ghost currently sits (world space, on the ground). Exposed for tests.
var ghost_position := Vector3.ZERO

var _placing := false
var _picking := false
var _entry_id := ""
var _rot := 0.0
var _valid := true
var _validate_timer := 0.0
## Field size while placing a field (metres, 2 m steps; [ ] or wheel resize).
var field_size := Vector2(8.0, 8.0)
## Line designs (channels, M6) are staked by two presses: start, then end.
var line_start: Variant = null
var _readout: Label3D = null

var _picker_layer: CanvasLayer = null
var _entries: Array[String] = []
var _buttons: Array[Button] = []

var _ghost_root: Node3D = null
var _ghost_material: StandardMaterial3D = null
var _scenes: Dictionary = {}       ## asset path -> PackedScene (or null)


func _ready() -> void:
	_picker_layer = CanvasLayer.new()
	_picker_layer.name = "StakePicker"
	_picker_layer.layer = 7
	_picker_layer.visible = false
	add_child(_picker_layer)


func _exit_tree() -> void:
	_clear_ghost()


# --- input -------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if get_tree().paused or Sim.world == null:
		return
	if _player_locked():
		return

	if _picking:
		if Input.is_action_just_pressed("stake") or Input.is_action_just_pressed("interact"):
			_activate_focused()
		return

	if _placing:
		if Input.is_action_just_pressed("form_cycle"):
			_rotate()
		if Input.is_action_just_pressed("stake") or Input.is_action_just_pressed("interact"):
			confirm()
		return

	if Input.is_action_just_pressed("stake"):
		open_picker()


## The pause menu must not open while the picker or a placement is active, so
## both menu and ui_cancel are consumed here (input reaches the player before
## the menus screen).
func _input(event: InputEvent) -> void:
	if get_tree().paused or Sim.world == null:
		return
	if not (_picking or _placing):
		return
	if _player_locked():
		return
	if _placing and _entry_id == FIELD_ID:
		var grow := 0
		if event is InputEventKey and event.pressed and not event.echo:
			if (event as InputEventKey).keycode == KEY_BRACKETRIGHT:
				grow = 1
			elif (event as InputEventKey).keycode == KEY_BRACKETLEFT:
				grow = -1
		elif event is InputEventJoypadButton and event.pressed:
			if (event as InputEventJoypadButton).button_index == JOY_BUTTON_DPAD_UP:
				grow = 1
			elif (event as InputEventJoypadButton).button_index == JOY_BUTTON_DPAD_DOWN:
				grow = -1
		elif event is InputEventMouseButton and event.pressed:
			if (event as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_UP:
				grow = 1
			elif (event as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_DOWN:
				grow = -1
		if grow != 0:
			resize_field(grow)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("menu") or event.is_action_pressed("ui_cancel"):
		if _picking:
			close_picker()
		else:
			cancel_placement()
		get_viewport().set_input_as_handled()


func _player_locked() -> bool:
	var player := get_parent()
	if player == null:
		return true
	var value = player.get("input_locked")
	return value != null and bool(value)


func _player_yaw() -> float:
	var player := get_parent() as Node3D
	if player == null:
		return 0.0
	var body = player.get("body")
	if body is Node3D:
		return (body as Node3D).global_rotation.y
	return player.global_rotation.y


# --- picker ------------------------------------------------------------------

## Show the build picker. Entries: Stockpile plus every start-known design with
## no legacy art, plus the current story build quest's target.
func open_picker() -> void:
	if _placing:
		_finish_placement()
	close_picker()
	_entries = _known_entries()
	_buttons.clear()
	_build_picker()
	_picking = true
	_picker_layer.visible = true
	if not _buttons.is_empty():
		_buttons[0].grab_focus()


func close_picker() -> void:
	_picking = false
	if _picker_layer != null:
		for child in _picker_layer.get_children():
			_picker_layer.remove_child(child)
			child.queue_free()
		_picker_layer.visible = false
	_buttons.clear()


func _known_entries() -> Array[String]:
	var target := _quest_build_target()
	var ids: Array[String] = []
	for key in Defs.designs:
		var id := str(key)
		var design: Dictionary = Defs.designs[key]
		if str(design.get("known", "")) != "start":
			# M6: designs someone here holds (or a record), and experiments.
			if KnowledgeSystem.can_stake(Sim.world, id) == "":
				ids.append(id)
			continue
		var legacy: Dictionary = design.get("legacy", {})
		if legacy.is_empty() or id == target:
			ids.append(id)
	ids.sort()
	return ids


## The current story build quest's design target, or "" when it is not a build.
func _quest_build_target() -> String:
	if Game.story == null or not is_instance_valid(Game.story):
		return ""
	if not Game.story.has_method("current"):
		return ""
	var quest = Game.story.call("current")
	if typeof(quest) != TYPE_DICTIONARY:
		return ""
	var record: Dictionary = quest as Dictionary
	if str(record.get("type", "")) != "build":
		return ""
	return Defs.design_id(str(record.get("target", "")))


func _build_picker() -> void:
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.add_theme_stylebox_override("panel", _panel_style())
	_picker_layer.add_child(panel)

	var box := VBoxContainer.new()
	box.name = "Rows"
	box.add_theme_constant_override("separation", 6)
	box.custom_minimum_size = Vector2(230.0, 0.0)
	panel.add_child(box)

	var title := Label.new()
	title.text = "BUILD"
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", MUTED)
	box.add_child(title)

	_entries.insert(0, FIELD_ID)
	_entries.insert(0, STOCKPILE_ID)
	for id in _entries:
		var button := Button.new()
		button.text = _entry_name(id)
		button.set_meta("entry_id", id)
		button.focus_mode = Control.FOCUS_ALL
		button.custom_minimum_size = Vector2(230.0, 34.0)
		button.add_theme_font_size_override("font_size", 16)
		button.add_theme_color_override("font_color", TEXT_COLOR)
		button.add_theme_color_override("font_hover_color", ACCENT)
		button.add_theme_color_override("font_focus_color", ACCENT)
		button.add_theme_stylebox_override("normal", _button_style(false, false))
		button.add_theme_stylebox_override("hover", _button_style(false, true))
		button.add_theme_stylebox_override("pressed", _button_style(true, true))
		button.add_theme_stylebox_override("focus", _button_style(true, true))
		button.pressed.connect(_on_entry_pressed.bind(id))
		box.add_child(button)
		_buttons.append(button)

	var hint := Label.new()
	hint.text = "%s choose · %s cancel" % [Inputs.label("stake"), Inputs.label("menu")]
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(MUTED.r, MUTED.g, MUTED.b, 0.72))
	box.add_child(hint)


func _on_entry_pressed(id: String) -> void:
	choose(id)


func _activate_focused() -> void:
	var owner := get_viewport().gui_get_focus_owner()
	var id := ""
	if owner != null and owner.has_meta("entry_id"):
		id = str(owner.get_meta("entry_id"))
	if id == "" and not _entries.is_empty():
		id = _entries[0]
	if id != "":
		choose(id)


# --- placement ---------------------------------------------------------------

## Choose an entry ("stockpile" or a design id/alias) and start placing its
## ghost. Closes the picker first.
func choose(entry_id: String) -> void:
	var wanted := entry_id.strip_edges()
	if wanted == "":
		return
	var id := STOCKPILE_ID
	if wanted == FIELD_ID:
		id = FIELD_ID
	elif wanted != STOCKPILE_ID:
		id = Defs.design_id(wanted)
		if Defs.design(id).is_empty():
			return
	close_picker()
	_entry_id = id
	_rot = snappedf(_player_yaw(), ROTATE_STEP)
	_placing = true
	_valid = true
	_build_ghost()
	_validate_timer = 0.0
	_refresh_validity()


## Confirm the current placement. Returns "" and toasts "Staked <name>" on
## success, else the rejection reason.
func confirm() -> String:
	if not _placing:
		return "nothing to place"
	_update_ghost_transform()
	if _is_line() and line_start == null:
		var why := KnowledgeSystem.can_stake(Sim.world, _entry_id)
		if why != "":
			Events.toast.emit(why.capitalize())
			return why
		line_start = ghost_position
		_build_ghost()
		Events.toast.emit("Start staked. Walk to the end and press %s again" % Inputs.label("stake"))
		return ""
	var reason := Sim.execute(_ghost_command())
	if reason != "":
		Events.toast.emit(reason.capitalize())
		_set_valid(false)
		return reason
	Events.toast.emit("Staked %s" % _entry_name(_entry_id))
	_finish_placement()
	return ""


## Grow (+1) or shrink (-1) the field ghost by 2 m on both sides.
func resize_field(steps: int) -> void:
	var side := clampf(field_size.x + 2.0 * float(steps), FIELD_MIN, FIELD_MAX)
	var other := clampf(field_size.y + 2.0 * float(steps), FIELD_MIN, FIELD_MAX)
	field_size = Vector2(side, other)
	if _placing and _entry_id == FIELD_ID:
		_build_ghost()
		_refresh_validity()


func cancel_placement() -> void:
	if _placing:
		_finish_placement()


func is_placing() -> bool:
	return _placing


func is_picking() -> bool:
	return _picking


## Button hints for the current placement, as [action, text] pairs.
func placement_hints() -> Array:
	var out: Array = []
	if not _placing:
		return out
	var name := _entry_name(_entry_id)
	if _is_line():
		out.append(["stake", ("Stake the end of the %s" if line_start != null else "Stake the start of the %s") % name])
	else:
		out.append(["stake", "Place %s" % name])
		out.append(["form_cycle", "Rotate"])
	if _entry_id == FIELD_ID:
		out.append(["field_size", "Resize field"])
	out.append(["menu", "Cancel"])
	return out


func _finish_placement() -> void:
	_placing = false
	_entry_id = ""
	line_start = null
	_clear_ghost()


func _is_line() -> bool:
	return _entry_id != "" and not (Defs.design(_entry_id).get("line", {}) as Dictionary).is_empty()


## Where a line's start snaps: the brook intake for an intake design, else the
## nearest flowing channel, when the ghost is close enough.
func _snap_line_start(at: Vector3) -> Vector3:
	var design := Defs.design(_entry_id)
	if bool(design.get("intake", false)):
		var river: Variant = IrrigationSystem.river_pos(Sim.world)
		if river != null and Vector2(at.x - river.x, at.z - river.z).length() <= IrrigationSystem.INTAKE_REACH * 1.5:
			var r: Vector3 = river
			var toward := Vector3(at.x - r.x, 0.0, at.z - r.z)
			var p := r + (toward.normalized() * 1.2 if toward.length() > 0.1 else Vector3.ZERO)
			return Vector3(p.x, Game.height_at(p.x, p.z), p.z)
	return at


func _process(delta: float) -> void:
	if not _placing:
		return
	_update_ghost_transform()
	_validate_timer -= delta
	if _validate_timer <= 0.0:
		_validate_timer = VALIDATE_INTERVAL
		_refresh_validity()


func _rotate() -> void:
	_rot = wrapf(_rot + ROTATE_STEP, -PI, PI)
	if _ghost_root != null:
		_ghost_root.rotation.y = _rot
	_refresh_validity()


func _update_ghost_transform() -> void:
	var player := get_parent() as Node3D
	if player == null:
		return
	var forward := -player.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var reach := GHOST_DISTANCE
	if _entry_id == FIELD_ID:
		reach += maxf(field_size.x, field_size.y) * 0.5   # keep the field ahead of the player
	var at := player.global_position + forward * reach
	ghost_position = Vector3(at.x, Game.height_at(at.x, at.z), at.z)
	if _is_line():
		if line_start == null:
			ghost_position = _snap_line_start(ghost_position)
		_update_line_ghost()
		return
	if _ghost_root != null and is_instance_valid(_ghost_root):
		_ghost_root.global_position = ghost_position
		_ghost_root.rotation.y = _field_rot_rad() if _entry_id == FIELD_ID else _rot


## Fields turn in whole quarter turns; their rot is in degrees (sim contract).
func _field_rot_deg() -> float:
	return fposmod(snappedf(rad_to_deg(_rot), 90.0), 180.0)


func _field_rot_rad() -> float:
	return deg_to_rad(_field_rot_deg())


func _ghost_command() -> SimCommand:
	if _entry_id == FIELD_ID:
		return SimCommand.new("designate_field", {
			"pos": Items.arr(ghost_position),
			"w": field_size.x, "d": field_size.y,
			"rot": _field_rot_deg(), "crop": "grain",
		}, -1)
	if _entry_id == STOCKPILE_ID:
		return SimCommand.new("stake_stockpile", {
			"pos": Items.arr(ghost_position),
			"radius": STOCKPILE_RADIUS,
		}, -1)
	if _is_line():
		var start: Vector3 = line_start if line_start != null else ghost_position
		return SimCommand.new("stake_site", {
			"design": _entry_id, "from": Items.arr(start), "to": Items.arr(ghost_position),
		}, -1)
	return SimCommand.new("stake_site", {
		"design": _entry_id,
		"pos": Items.arr(ghost_position),
		"rot": _rot,
	}, -1)


func _refresh_validity() -> void:
	var valid := false
	if Sim.world != null and _placing and _entry_id != "":
		if _is_line() and line_start == null:
			valid = KnowledgeSystem.can_stake(Sim.world, _entry_id) == ""
		else:
			valid = Sim.validate(_ghost_command()) == ""
	_set_valid(valid)


func _set_valid(valid: bool) -> void:
	if valid == _valid and _ghost_material != null:
		return
	_valid = valid
	if _ghost_material != null:
		_ghost_material.albedo_color = _ghost_color(valid)


# --- ghost -------------------------------------------------------------------

func _build_ghost() -> void:
	_clear_ghost()
	_ghost_material = _make_ghost_material(_valid)
	var root := Node3D.new()
	root.name = "Ghost"
	root.top_level = true
	if _entry_id == STOCKPILE_ID:
		root.add_child(_ring_ghost())
	elif _entry_id == FIELD_ID:
		root.add_child(_box_ghost(field_size.x, 0.12, field_size.y))
	elif _is_line():
		var width := float((Defs.design(_entry_id).get("line", {}) as Dictionary).get("width", 1.2))
		var peg := _box_ghost(0.15, 0.9, 0.15)
		peg.name = "EndPeg"
		root.add_child(peg)
		if line_start != null:
			var span := _box_ghost(1.0, 0.25, width)
			span.name = "Span"
			root.add_child(span)
		_readout = Label3D.new()
		_readout.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_readout.font_size = 40
		_readout.pixel_size = 0.008
		_readout.outline_size = 10
		_readout.no_depth_test = true
		root.add_child(_readout)
	else:
		var design := Defs.design(_entry_id)
		var legacy: Dictionary = design.get("legacy", {})
		var footprint := _footprint(design)
		if legacy.is_empty():
			var model := _final_model_ghost(design)
			if model != null:
				root.add_child(model)
			else:
				root.add_child(_box_ghost(footprint.x, GHOST_HEIGHT, footprint.y))
		else:
			root.add_child(_box_ghost(footprint.x, GHOST_HEIGHT, footprint.y))
	add_child(root)
	_ghost_root = root
	_update_ghost_transform()


func _final_model_ghost(design: Dictionary) -> Node3D:
	var models: Array = design.get("model_stages", [])
	if models.is_empty():
		return null
	var asset_id := str(models[models.size() - 1])
	var scene := _scene_for(_asset_path(asset_id))
	if scene == null:
		return null
	var instance := scene.instantiate()
	if not (instance is Node3D):
		instance.queue_free()
		return null
	var node := instance as Node3D
	if node is MeshInstance3D:
		var root_mesh := node as MeshInstance3D
		root_mesh.material_override = _ghost_material
		root_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if mesh != null:
			mesh.material_override = _ghost_material
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func _box_ghost(w: float, h: float, d: float) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(w, h, d)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _ghost_material
	instance.position = Vector3(0.0, h * 0.5, 0.0)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


func _ring_ghost() -> MeshInstance3D:
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.01, STOCKPILE_RADIUS - 0.06)
	torus.outer_radius = STOCKPILE_RADIUS + 0.06
	torus.rings = 48
	torus.ring_segments = 6
	var instance := MeshInstance3D.new()
	instance.mesh = torus
	instance.material_override = _ghost_material
	instance.position = Vector3(0.0, 0.06, 0.0)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


func _make_ghost_material(valid: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = _ghost_color(valid)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_receive_shadows = true
	return material


func _ghost_color(valid: bool) -> Color:
	var base := OK_COLOR if valid else BAD_COLOR
	return Color(base.r, base.g, base.b, GHOST_ALPHA)


func _clear_ghost() -> void:
	if _ghost_root != null and is_instance_valid(_ghost_root):
		remove_child(_ghost_root)
		_ghost_root.queue_free()
	_ghost_root = null
	_ghost_material = null


# --- helpers -----------------------------------------------------------------

func _entry_name(id: String) -> String:
	if id == STOCKPILE_ID:
		return "Stockpile"
	if id == FIELD_ID:
		return "Field (grain)"
	var design := Defs.design(id)
	var name := str(design.get("name", ""))
	return name if name != "" else id.capitalize()


func _footprint(design: Dictionary) -> Vector2:
	var footprint: Array = design.get("footprint", [4.0, 4.0])
	var w := float(footprint[0]) if footprint.size() > 0 else 4.0
	var d := float(footprint[1]) if footprint.size() > 1 else 4.0
	return Vector2(w, d)


func _asset_path(asset_id: String) -> String:
	var record = Defs.assets.get(asset_id, {})
	if typeof(record) == TYPE_DICTIONARY:
		return str((record as Dictionary).get("path", ""))
	return ""


func _scene_for(path: String) -> PackedScene:
	if path == "":
		return null
	if _scenes.has(path):
		return _scenes[path] as PackedScene
	var scene: PackedScene = null
	if ResourceLoader.exists(path):
		var resource: Resource = load(path)
		if resource is PackedScene:
			scene = resource as PackedScene
	_scenes[path] = scene
	return scene


# --- styling -----------------------------------------------------------------

func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PANEL_BG.r, PANEL_BG.g, PANEL_BG.b, PANEL_ALPHA)
	sb.set_corner_radius_all(12)
	sb.corner_detail = 10
	sb.content_margin_left = 14.0
	sb.content_margin_top = 12.0
	sb.content_margin_right = 14.0
	sb.content_margin_bottom = 12.0
	return sb


func _button_style(active: bool, bright: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	var alpha := 0.92 if bright else 0.82
	sb.bg_color = Color(PANEL_BG.r + 0.02, PANEL_BG.g + 0.02, PANEL_BG.b + 0.03, alpha)
	sb.set_corner_radius_all(9)
	sb.corner_detail = 8
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.55) if active else Color(1, 1, 1, 0.10)
	sb.content_margin_left = 12.0
	sb.content_margin_top = 6.0
	sb.content_margin_right = 12.0
	sb.content_margin_bottom = 6.0
	return sb


## Line ghost: a peg at the cursor, and once the start is set a span from it to
## the cursor, with a length / fall readout (the survey).
func _update_line_ghost() -> void:
	if _ghost_root == null or not is_instance_valid(_ghost_root):
		return
	_ghost_root.global_position = Vector3.ZERO
	_ghost_root.rotation = Vector3.ZERO
	var peg := _ghost_root.get_node_or_null("EndPeg") as Node3D
	if peg != null:
		peg.position = ghost_position + Vector3(0.0, 0.45, 0.0)
	var text := "Start here (at the brook)" if bool(Defs.design(_entry_id).get("intake", false)) else "Start on a flowing channel"
	var span := _ghost_root.get_node_or_null("Span") as Node3D
	if line_start != null and span != null:
		var a: Vector3 = line_start
		var d := Vector3(ghost_position.x - a.x, 0.0, ghost_position.z - a.z)
		var length := maxf(0.1, d.length())
		var mid := a.lerp(ghost_position, 0.5)
		span.position = Vector3(mid.x, (a.y + ghost_position.y) * 0.5 + 0.12, mid.z)
		span.rotation = Vector3(0.0, atan2(-d.z, d.x), 0.0)
		span.scale = Vector3(length, 1.0, 1.0)
		text = line_readout(_entry_id, a, ghost_position)
	if _readout != null:
		_readout.position = ghost_position + Vector3(0.0, 1.4, 0.0)
		_readout.text = text


## "12 m · fall 1.3%" plus the target range once an experiment taught it.
static func line_readout(design_id: String, a: Vector3, b: Vector3) -> String:
	var length := Vector2(b.x - a.x, b.z - a.z).length()
	var fall := KnowledgeSystem.fall_of(a, b)
	var text := "%.0f m" % length
	if not is_nan(fall):
		text += " · fall %.1f%%" % (fall * 100.0)
	var concept_id := str(Defs.design(design_id).get("known", ""))
	var findings: Array = (KnowledgeSystem.peek(Sim.world).get("concepts", {}) as Dictionary).get(concept_id, {}).get("findings", [])
	if "steeper_fall" in findings or "gentler_slope" in findings or design_id == "channel":
		text += "  (aim 0.5–4%)"
	return text
