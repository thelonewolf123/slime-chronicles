extends Node
## Input actions, keyboard + gamepad, defined in code so the bindings live in
## one readable table. Also tracks which device the player is using and
## gives the matching button label for any action (see label()).

const DEADZONE := 0.2
## Per-action deadzones. Sticks get a small one here and a proper radial
## deadzone + response curve in code (move_vector / stick_look); triggers need
## a firm half-pull so resting fingers don't fire.
const ACTION_DEADZONE := {
	"move_forward": 0.08, "move_back": 0.08, "move_left": 0.08, "move_right": 0.08,
	"look_left": 0.05, "look_right": 0.05, "look_up": 0.05, "look_down": 0.05,
	"attack": 0.45, "lock_on": 0.45,
}
const STICK_DEADZONE := 0.14     ## radial, rescaled so motion starts smoothly
const LOOK_EXPONENT := 1.8       ## fine aim near centre, fast turns at the edge
const LOOK_BOOST := 1.7          ## extra turn speed after holding full tilt
const LOOK_BOOST_DELAY := 0.22
const LOOK_PITCH_SCALE := 0.62   ## vertical look is slower than horizontal

# action -> [keys..., mouse buttons as "mb:N", joypad buttons as "jb:N",
#            joypad axes as "ja:AXIS:SIGN"]
const BINDINGS := {
	"move_forward": [KEY_W, KEY_UP, "ja:1:-1"],
	"move_back": [KEY_S, KEY_DOWN, "ja:1:1"],
	"move_left": [KEY_A, KEY_LEFT, "ja:0:-1"],
	"move_right": [KEY_D, KEY_RIGHT, "ja:0:1"],
	"look_left": ["ja:2:-1"],
	"look_right": ["ja:2:1"],
	"look_up": ["ja:3:-1"],
	"look_down": ["ja:3:1"],
	"jump": [KEY_SPACE, "jb:0"],                 # A / Cross
	"dash": [KEY_SHIFT, "jb:1"],                 # B / Circle
	"attack": ["mb:1", KEY_J, "jb:2", "ja:5:1"],  # X / Square, or RT / R2 (hold to keep firing)
	"interact": [KEY_F, "jb:3"],                 # Y / Triangle
	"skill": [KEY_E, "jb:10"],                  # RB / R1
	"burst": [KEY_Q, "jb:9"],                   # LB / L1
	"lock_on": ["mb:2", "jb:8", "ja:4:1"],       # LT / L2 (or R3)
	"form_cycle": [KEY_R, "jb:4"],               # View / Create
	"menu": [KEY_ESCAPE, "jb:6"],                # Menu / Options
	"journal": [KEY_TAB, KEY_K, "jb:11"],        # D-pad up
	"pickup": [KEY_G, "jb:12"],                  # D-pad down
	"drop": [KEY_X, "jb:13"],                    # D-pad left
	"stake": [KEY_B, "jb:14"],                   # D-pad right
	"mark": [KEY_M, "jb:15"],
	"lens": [KEY_L, "jb:7"],                     # L3 (left stick click)
	"knowledge": [KEY_N],
	"time_speed": [KEY_T],
	"greet": [KEY_V],
	"cut": [KEY_C],
	"plant": [KEY_P],
	"antagonize": [KEY_Z],
	"advance": [KEY_SPACE, KEY_ENTER, "mb:1", "jb:0"],
}

# Joypad button ids follow Godot's SDL layout: 0 A, 1 B, 2 X, 3 Y, 4 Back,
# 6 Start, 8 R3, 9 LB, 10 RB, 11 D-pad up.

const LABELS := {
	"keyboard": {"move_forward": "WASD", "look": "Mouse", "jump": "Space", "dash": "Shift",
		"attack": "LMB", "interact": "F", "skill": "E", "burst": "Q", "lock_on": "RMB",
		"form_cycle": "R", "menu": "Esc", "journal": "Tab", "advance": "Space",
		"pickup": "G", "drop": "X", "stake": "B", "mark": "M", "lens": "L", "knowledge": "N",
		"field_size": "[ / ]", "time_speed": "T", "greet": "V", "antagonize": "Z",
		"cut": "Hold C", "cut_progress": "C", "plant": "Hold P", "plant_progress": "P"},
	"xbox": {"move_forward": "L-Stick", "look": "R-Stick", "jump": "A", "dash": "B",
		"attack": "RT", "interact": "Y", "skill": "RB", "burst": "LB", "lock_on": "LT",
		"form_cycle": "View", "menu": "Menu", "journal": "D-Pad Up", "advance": "A",
		"pickup": "D-Pad Down", "drop": "D-Pad Left", "stake": "D-Pad Right",
		"mark": "D-Pad Up+", "lens": "L3", "knowledge": "Menu › Knowledge",
		"field_size": "D-Pad Up/Down", "time_speed": "Menu › Time"},
	"playstation": {"move_forward": "L-Stick", "look": "R-Stick", "jump": "✕", "dash": "○",
		"attack": "R2", "interact": "△", "skill": "R1", "burst": "L1", "lock_on": "L2",
		"form_cycle": "Create", "menu": "Options", "journal": "D-Pad Up", "advance": "✕",
		"pickup": "D-Pad Down", "drop": "D-Pad Left", "stake": "D-Pad Right",
		"mark": "D-Pad Up+", "lens": "L3", "knowledge": "Options › Knowledge",
		"field_size": "D-Pad Up/Down", "time_speed": "Options › Time"},
}

var mode := "keyboard"        ## "keyboard" | "gamepad"
var family := "xbox"          ## "xbox" | "playstation"
var mouse_sensitivity := 0.0025
var stick_sensitivity := 2.6
var invert_y := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func _build() -> void:
	var table := BINDINGS
	for action in table:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		InputMap.add_action(action, float(ACTION_DEADZONE.get(action, DEADZONE)))
		for b in table[action]:
			InputMap.action_add_event(action, _event(b))
	# Godot's ui_accept / ui_cancel ship keyboard-only here: add pad A and B so
	# every menu, slider, option list and dialogue choice works on a controller.
	for pair in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var j := InputEventJoypadButton.new()
		j.button_index = pair[1]
		if not InputMap.action_has_event(pair[0], j):
			InputMap.action_add_event(pair[0], j)


func _event(b) -> InputEvent:
	if b is int:
		var k := InputEventKey.new()
		k.physical_keycode = b
		return k
	var parts: PackedStringArray = String(b).split(":")
	match parts[0]:
		"mb":
			var m := InputEventMouseButton.new()
			m.button_index = int(parts[1])
			return m
		"jb":
			var j := InputEventJoypadButton.new()
			j.button_index = int(parts[1])
			return j
		"ja":
			var a := InputEventJoypadMotion.new()
			a.axis = int(parts[1])
			a.axis_value = float(parts[2])
			return a
	return null


func _input(event: InputEvent) -> void:
	var next := mode
	if event is InputEventJoypadButton and event.pressed:
		next = "gamepad"
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.5:
		next = "gamepad"
	elif event is InputEventKey and event.pressed:
		next = "keyboard"
	elif event is InputEventMouseButton and event.pressed:
		next = "keyboard"
	elif event is InputEventMouseMotion and event.relative.length() > 4.0:
		next = "keyboard"
	if next == "gamepad":
		var fam := pad_family(Input.get_joy_name(event.device) + " " + Input.get_joy_guid(event.device))
		if fam != family or mode != "gamepad":
			family = fam
			_set_mode("gamepad")
	elif next != mode:
		_set_mode(next)


func _set_mode(m: String) -> void:
	mode = m
	Events.input_mode_changed.emit(mode, family)


## "playstation" for Sony pads (vendor 054c appears in the GUID), else "xbox".
static func pad_family(id: String) -> String:
	var s := id.to_lower()
	for k in ["054c", "4c05", "sony", "dualsense", "dualshock", "playstation", "ps4", "ps5"]:
		if s.contains(k):
			return "playstation"
	return "xbox"


## Button label for an action in the current input mode, e.g. label("interact") -> "F" or "Y".
func label(action: String) -> String:
	var table: Dictionary = LABELS["keyboard" if mode == "keyboard" else family]
	return table.get(action, action)


## "[F] Talk to Lyra" style prompt.
func prompt(action: String, text: String) -> String:
	return "[%s] %s" % [label(action), text]


## Camera look input for this frame from the right stick (radians), already scaled.
var _look_vel := Vector2.ZERO
var _full_tilt := 0.0


func stick_look(delta: float) -> Vector2:
	var raw := Vector2(
		Input.get_action_raw_strength("look_right") - Input.get_action_raw_strength("look_left"),
		Input.get_action_raw_strength("look_down") - Input.get_action_raw_strength("look_up"))
	var v := shape_stick(raw, LOOK_EXPONENT)
	if invert_y:
		v.y = -v.y
	# Holding the stick at the edge ramps turn speed up (quick 180s) without
	# making small corrections twitchy.
	if raw.length() > 0.95:
		_full_tilt += delta
	else:
		_full_tilt = 0.0
	var boost := 1.0 + (LOOK_BOOST - 1.0) * clampf((_full_tilt - LOOK_BOOST_DELAY) / 0.35, 0.0, 1.0)
	var want := Vector2(v.x * boost, v.y * LOOK_PITCH_SCALE) * stick_sensitivity
	# Light smoothing: removes stick jitter, keeps the camera responsive.
	_look_vel = _look_vel.lerp(want, 1.0 - exp(-20.0 * delta))
	if want == Vector2.ZERO and _look_vel.length() < 0.02:
		_look_vel = Vector2.ZERO
	return _look_vel * delta


## True while the right stick is being used to look.
func is_looking() -> bool:
	return _look_vel.length() > 0.05


## Movement vector with a radial deadzone, rescaled so it starts at zero and
## keeps analogue speed (walk on a light tilt, run on a full one).
func move_vector() -> Vector2:
	var raw := Vector2(
		Input.get_action_raw_strength("move_right") - Input.get_action_raw_strength("move_left"),
		Input.get_action_raw_strength("move_back") - Input.get_action_raw_strength("move_forward"))
	if mode == "keyboard":
		return raw.limit_length(1.0)
	return shape_stick(raw, 1.25)


static func shape_stick(raw: Vector2, exponent: float) -> Vector2:
	var m := raw.length()
	if m < STICK_DEADZONE:
		return Vector2.ZERO
	var t := clampf((m - STICK_DEADZONE) / (1.0 - STICK_DEADZONE), 0.0, 1.0)
	return raw / m * pow(t, exponent)


## Controller rumble (no-op on keyboard): weak/strong motor 0..1, seconds.
func rumble(weak: float, strong: float, duration: float) -> void:
	if mode != "gamepad":
		return
	for device in Input.get_connected_joypads():
		Input.start_joy_vibration(device, weak, strong, duration)
