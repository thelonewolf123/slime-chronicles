extends Node
## Input actions, keyboard + gamepad, defined in code so the bindings live in
## one readable table. Also tracks which device the player is using and
## gives the matching button label for any action (see label()).

const DEADZONE := 0.2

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
	"attack": ["mb:1", KEY_J, "jb:2"],           # X / Square
	"interact": [KEY_F, "jb:3"],                 # Y / Triangle
	"skill": [KEY_E, "jb:10"],                  # RB / R1
	"burst": [KEY_Q, "jb:9"],                   # LB / L1
	"lock_on": ["mb:2", "jb:8"],                 # R3 (right stick click)
	"form_cycle": [KEY_R, "jb:4"],               # View / Create
	"menu": [KEY_ESCAPE, "jb:6"],                # Menu / Options
	"journal": [KEY_TAB, KEY_K, "jb:11"],        # D-pad up
	"pickup": [KEY_G, "jb:12"],                  # D-pad down
	"drop": [KEY_X, "jb:13"],                    # D-pad left
	"stake": [KEY_B, "jb:14"],                   # D-pad right
	"mark": [KEY_M, "jb:15"],
	"lens": [KEY_L, "jb:7"],                     # L3 (left stick click)
	"knowledge": [KEY_N],
	"advance": [KEY_SPACE, KEY_ENTER, "mb:1", "jb:0"],
}

# Joypad button ids follow Godot's SDL layout: 0 A, 1 B, 2 X, 3 Y, 4 Back,
# 6 Start, 8 R3, 9 LB, 10 RB, 11 D-pad up.

const LABELS := {
	"keyboard": {"move_forward": "WASD", "look": "Mouse", "jump": "Space", "dash": "Shift",
		"attack": "LMB", "interact": "F", "skill": "E", "burst": "Q", "lock_on": "RMB",
		"form_cycle": "R", "menu": "Esc", "journal": "Tab", "advance": "Space",
		"pickup": "G", "drop": "X", "stake": "B", "mark": "M", "lens": "L", "knowledge": "N"},
	"xbox": {"move_forward": "L-Stick", "look": "R-Stick", "jump": "A", "dash": "B",
		"attack": "X", "interact": "Y", "skill": "RB", "burst": "LB", "lock_on": "R3",
		"form_cycle": "View", "menu": "Menu", "journal": "D-Pad Up", "advance": "A",
		"pickup": "D-Pad Down", "drop": "D-Pad Left", "stake": "D-Pad Right",
		"mark": "D-Pad Up+", "lens": "L3", "knowledge": "N"},
	"playstation": {"move_forward": "L-Stick", "look": "R-Stick", "jump": "✕", "dash": "○",
		"attack": "□", "interact": "△", "skill": "R1", "burst": "L1", "lock_on": "R3",
		"form_cycle": "Create", "menu": "Options", "journal": "D-Pad Up", "advance": "✕",
		"pickup": "D-Pad Down", "drop": "D-Pad Left", "stake": "D-Pad Right",
		"mark": "D-Pad Up+", "lens": "L3", "knowledge": "N"},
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
		InputMap.add_action(action, DEADZONE)
		for b in table[action]:
			InputMap.action_add_event(action, _event(b))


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
func stick_look(delta: float) -> Vector2:
	var v := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if invert_y:
		v.y = -v.y
	return v * stick_sensitivity * delta
