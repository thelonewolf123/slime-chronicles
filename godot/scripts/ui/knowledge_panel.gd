class_name KnowledgePanel
extends CanvasLayer

## The Knowledge panel (N, M6): Wren's remembered concepts and where each
## stands. From here the player pitches an idea to a specialist, reads the
## requirements and experiment findings, and has holders teach or record a
## design. Every action is a sim command; the panel only reads state.

const PANEL_BG := Color("#0f1420")
const MUTED := Color("#9fb0c8")
const TEXT := Color("#d7e2f0")
const ACCENT := Color("#ffd58a")
const GOOD := Color("#7ff0d8")
const BAD := Color("#e08a6e")
const APPROACHES := [["puzzle", "The puzzle"], ["craft", "Their craft"], ["harvest", "The harvest"]]
const STATE_NAMES := {
	"remembered": "Remembered: needs a specialist",
	"accepted": "Accepted: ready to experiment",
	"experiment": "Experiment under way",
	"testing": "Testing",
	"known": "Known",
	"proposed": "Proposed",
}

var _root: PanelContainer
var _rows: VBoxContainer
var _students: Dictionary = {}     ## design -> chosen student id
var _teachers: Dictionary = {}     ## design -> chosen teacher id


func _ready() -> void:
	layer = 20
	add_to_group("knowledge_panel")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = PanelContainer.new()
	_root.anchor_left = 0.5
	_root.anchor_right = 0.5
	_root.anchor_top = 0.5
	_root.anchor_bottom = 0.5
	_root.offset_left = -430.0
	_root.offset_right = 430.0
	_root.offset_top = -300.0
	_root.offset_bottom = 300.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(PANEL_BG, 0.92)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(18)
	_root.add_theme_stylebox_override("panel", style)
	add_child(_root)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_root.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	scroll.add_child(_rows)
	_root.visible = false
	if not Sim.sim_event.is_connected(_on_event):
		Sim.sim_event.connect(_on_event)


func _exit_tree() -> void:
	if Sim.sim_event.is_connected(_on_event):
		Sim.sim_event.disconnect(_on_event)


## Toasts for the moments that matter (the panel holds the detail).
func _on_event(event: Dictionary) -> void:
	var concept_name := str((Defs.concepts.get(str(event.get("concept", "")), {}) as Dictionary).get("name", ""))
	var design_name := str(Defs.design(str(event.get("design", ""))).get("name", ""))
	var text := ""
	match str(event.get("type", "")):
		"concept_remembered":
			text = "Ethan remembers something from his old world: %s. Press %s." % [concept_name.to_lower(), Inputs.label("knowledge")]
		"experiment_failed":
			text = "The %s experiment failed. See %s for what was learned." % [concept_name.to_lower(), Inputs.label("knowledge")]
		"experiment_worked":
			text = "The %s experiment works. Testing it now." % concept_name.to_lower()
		"design_granted":
			text = "%s has worked out the %s." % [_name(int(event.get("citizen", 0))), design_name.to_lower()]
		"design_taught":
			text = "%s learned the %s from %s." % [_name(int(event.get("student", 0))), design_name.to_lower(), _name(int(event.get("teacher", 0)))]
		"design_recorded":
			text = "%s wrote down the %s." % [_name(int(event.get("scribe", 0))), design_name.to_lower()]
		"design_lost":
			text = "Nobody left knows the %s. It is lost." % design_name.to_lower()
		"concept_proposed":
			text = "%s has an idea of their own: %s." % [_name(int(event.get("citizen", 0))), concept_name.to_lower()]
	if text != "":
		Events.toast.emit(text)
	if is_open():
		refresh()


func is_open() -> bool:
	return _root != null and _root.visible


func open() -> void:
	if Sim.world == null:
		return
	_root.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()
	_focus_first.call_deferred()


## Put pad / keyboard focus on the first usable button so A works at once.
func _focus_first() -> void:
	var stack: Array[Node] = [_root]
	while not stack.is_empty():
		var n: Node = stack.pop_front()
		if n is Button and not (n as Button).disabled and (n as Control).is_visible_in_tree():
			(n as Button).grab_focus()
			return
		stack.append_array(n.get_children())


func close() -> void:
	_root.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## The toggle is polled (like the build tool), so pad and test presses work.
func _process(_delta: float) -> void:
	if not Input.is_action_just_pressed("knowledge"):
		return
	if is_open():
		close()
	elif not get_tree().paused and Sim.world != null:
		open()


func _input(event: InputEvent) -> void:
	if is_open() and (event.is_action_pressed("menu") or event.is_action_pressed("ui_cancel")):
		close()
		get_viewport().set_input_as_handled()


# --- content -----------------------------------------------------------------

func refresh() -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_label("KNOWLEDGE", 13, MUTED)
	_label("Ideas Ethan remembers from his old world become designs only when a specialist works them out, and they stay only while someone holds them.", 14, MUTED)
	var any := false
	for concept_id in _sorted(Defs.concepts.keys()):
		var state := KnowledgeSystem.state_of(Sim.world, concept_id)
		if state == "latent":
			continue
		any = true
		_separator()
		_concept(str(concept_id), state)
	if not any:
		_label("Nothing yet. Problems in the settlement will bring ideas back.", 15, TEXT)
	_separator()
	_label("N or Esc to close", 12, MUTED)


func _concept(concept_id: String, state: String) -> void:
	var def: Dictionary = Defs.concepts[concept_id]
	var c := KnowledgeSystem.concept(Sim.world, concept_id)
	_label("%s · %s" % [str(def.get("name", concept_id)), str(STATE_NAMES.get(state, state))], 19, ACCENT)
	_label(str(def.get("summary", "")), 14, TEXT)
	var specialist := int(c.get("specialist", 0))
	match state:
		"remembered":
			_pitch_rows(concept_id, c)
		"accepted", "experiment":
			_label("Specialist: %s" % _name(specialist), 14, TEXT)
			var reqs: Dictionary = def.get("requirements", {})
			if not reqs.is_empty():
				_label("Needs: %s" % str(reqs.get("text", "")), 14, TEXT)
				_label("Materials: %s" % _counts(reqs.get("materials", {})), 14, MUTED)
			_findings(c)
			if state == "accepted":
				_label("Build tool (B) → %s: stake it from the brook to a field." % str(Defs.design(str((def.get("experiment", {}) as Dictionary).get("design", ""))).get("name", "test")), 14, GOOD)
			else:
				_label("The prototype is being built.", 14, MUTED)
		"testing":
			var test: Dictionary = c.get("test", {})
			var samples: Array = test.get("samples", [])
			var tpd := float(Sim.world.clock.ticks_per_day)
			var days := float(Sim.world.clock.tick - int(test.get("start", 0))) / tpd
			var total := float(int(test.get("until", 0)) - int(test.get("start", 0))) / tpd
			var gain := 0.0
			for s in samples:
				gain += float(s)
			gain /= maxf(1.0, float(samples.size()))
			_label("Day %.1f of %.0f · fed fields %+.0f moisture against the rest" % [days, total, gain], 14, TEXT)
			_findings(c)
		"known":
			for design in def.get("grants", []):
				_design_rows(str(design))
		"proposed":
			_label("%s proposes this. A future idea: not buildable yet." % _name(specialist), 14, GOOD)


func _pitch_rows(concept_id: String, c: Dictionary) -> void:
	var last := _last(c, "pitch")
	if not last.is_empty():
		var who := _name(int(last.get("citizen", 0)))
		var how := str(last.get("approach", ""))
		_label("%s %s when you spoke of %s." % [who, "agreed" if bool(last.get("accepted", false)) else "was not convinced",
			{"puzzle": "the puzzle of it", "craft": "their own craft", "harvest": "the harvest"}.get(how, how)], 14, BAD)
	var lost := _last(c, "lost")
	if not lost.is_empty():
		_label("Nobody who knew it is left. It has to be worked out again.", 14, BAD)
	var candidates := KnowledgeSystem.candidates(Sim.world, concept_id)
	if candidates.is_empty():
		_label("Nobody here has the skill to take it on.", 14, MUTED)
		return
	_label("Pitch it to:", 14, MUTED)
	for citizen_id in candidates:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_rows.add_child(row)
		var tag := Label.new()
		tag.text = _name(citizen_id)
		tag.custom_minimum_size = Vector2(150.0, 0.0)
		tag.add_theme_color_override("font_color", TEXT)
		row.add_child(tag)
		for approach in APPROACHES:
			var cmd := SimCommand.new("pitch_concept", {"concept": concept_id, "citizen": citizen_id, "approach": approach[0]}, -1)
			row.add_child(_button(str(approach[1]), _run.bind(cmd), Sim.validate(cmd) == ""))


func _findings(c: Dictionary) -> void:
	var failed := _last(c, "experiment")
	if not failed.is_empty() and str(failed.get("result", "")) == "fail":
		_label("Attempt %d failed: %s" % [int(failed.get("attempt", 0)), str(failed.get("text", ""))], 14, BAD)
	var findings: Array = c.get("findings", [])
	if not findings.is_empty():
		var names: Array = []
		for f in findings:
			names.append(str(Defs.findings.get(str(f), f)))
		_label("Findings: %s" % "; ".join(names), 14, GOOD)


func _design_rows(design: String) -> void:
	var name := str(Defs.design(design).get("name", design))
	var holders := KnowledgeSystem.holders(Sim.world, design)
	var parts: Array = []
	for citizen_id in holders:
		var p := KnowledgeSystem.proficiency(Sim.world, citizen_id, design)
		parts.append("%s (%s)" % [_name(citizen_id), "master" if p >= 1.0 else "learning"])
	_label("%s · held by %s" % [name, ", ".join(parts) if not parts.is_empty() else "nobody"], 15, TEXT)
	var recorded := KnowledgeSystem.recorded(Sim.world, design)
	if recorded:
		_label("Written down: it will not be lost.", 14, GOOD)
	elif holders.size() == 1:
		_label("Only one person knows this. If they leave, it is gone.", 14, BAD)
	# Teach: teacher → student.
	var teachers: Array[int] = holders.duplicate()
	if recorded:
		for citizen_id in KnowledgeSystem.literate_present(Sim.world):
			if not citizen_id in teachers:
				teachers.append(citizen_id)
	var students: Array[int] = []
	for citizen_id in CitizenSystem.present(Sim.world):
		if KnowledgeSystem.proficiency(Sim.world, citizen_id, design) <= 0.0:
			students.append(citizen_id)
	if not teachers.is_empty() and not students.is_empty():
		var teacher := int(_teachers.get(design, teachers[0]))
		if not teacher in teachers:
			teacher = teachers[0]
		var student := int(_students.get(design, students[0]))
		if not student in students:
			student = students[0]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_rows.add_child(row)
		row.add_child(_button("Teacher: %s" % _name(teacher), _cycle.bind(_teachers, design, teachers, teacher), true))
		row.add_child(_button("Student: %s" % _name(student), _cycle.bind(_students, design, students, student), true))
		var cmd := SimCommand.new("teach", {"teacher": teacher, "student": student, "design": design}, -1)
		row.add_child(_button("Teach", _run.bind(cmd), Sim.validate(cmd) == ""))
	if not recorded:
		for scribe in KnowledgeSystem.literate_present(Sim.world):
			var cmd := SimCommand.new("record_design", {"design": design, "scribe": scribe}, -1)
			_rows.add_child(_button("Have %s write it down" % _name(scribe), _run.bind(cmd), Sim.validate(cmd) == ""))


func _cycle(store: Dictionary, design: String, options: Array[int], current: int) -> void:
	var i := options.find(current)
	store[design] = options[(i + 1) % options.size()]
	refresh()


func _run(cmd: SimCommand) -> void:
	var reason := Sim.execute(cmd)
	if reason != "":
		Events.toast.emit(reason.capitalize())
	else:
		match cmd.kind:
			"pitch_concept":
				var accepted := KnowledgeSystem.state_of(Sim.world, str(cmd.args.get("concept", ""))) != "remembered"
				Events.toast.emit("%s %s" % [_name(int(cmd.args.get("citizen", 0))), "takes it on" if accepted else "is not convinced"])
			"teach":
				Events.toast.emit("%s will teach %s" % [_name(int(cmd.args.get("teacher", 0))), _name(int(cmd.args.get("student", 0)))])
			"record_design":
				Events.toast.emit("%s will write it down" % _name(int(cmd.args.get("scribe", 0))))
	refresh()


# --- widgets -----------------------------------------------------------------

func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(800.0, 0.0)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	_rows.add_child(label)
	return label


func _separator() -> void:
	var sep := HSeparator.new()
	sep.modulate = Color(1, 1, 1, 0.25)
	_rows.add_child(sep)


func _button(text: String, action: Callable, enabled: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.disabled = not enabled
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 14)
	button.pressed.connect(action)
	return button


static func _name(citizen_id: int) -> String:
	if Sim.world == null or not Sim.world.store("citizens").has(citizen_id):
		return "nobody"
	return str((Sim.world.store("citizens")[citizen_id] as Dictionary).get("name", "?")).get_slice(" ", 0)


static func _counts(items: Dictionary) -> String:
	var parts: Array = []
	for k in _sorted(items.keys()):
		parts.append("%d %s" % [int(items[k]), str((Defs.items.get(str(k), {}) as Dictionary).get("name", k)).to_lower()])
	return ", ".join(parts)


static func _last(c: Dictionary, event: String) -> Dictionary:
	var history: Array = c.get("history", [])
	for i in range(history.size() - 1, -1, -1):
		if str((history[i] as Dictionary).get("event", "")) == event:
			return history[i]
	return {}


static func _sorted(keys: Array) -> Array:
	var out := keys.duplicate()
	out.sort()
	return out
