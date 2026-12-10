class_name Devourable
extends Node3D
## Something the slime can absorb to gain its essence. Builds its own glowing
## visual from `look`, snaps to the terrain and optionally floats, then hands
## out heal/mana and announces itself through Events when devoured.

const GROUND_OFFSET := 0.05
const FLOAT_HEIGHT := 0.4
const BOB_AMPLITUDE := 0.08
const BOB_SPEED := 2.0
const SPIN_SPEED := 0.8

var kind: String = "herb"
var display_name: String = "Herb"
var look: String = "herb"          ## crystal, moss, herb, core or ore
var color: Color = Color("#9fffe0")
var id: String = ""                ## unique pickup id; "" = not tracked
var heal: float = 0.0              ## hp restored
var mana: float = 8.0              ## mana restored
var resources: Dictionary = {}     ## resource id -> amount granted on devour
var respawn := 0.0                 ## seconds until it reappears; 0 = gone forever
var forage_id := 0                 ## ForageSystem record (wild finds); 0 = none

var _interactable: Interactable = null
var _material: StandardMaterial3D = null
var _floating: bool = false
var _float_base: float = 0.0
var _start_position: Vector3 = Vector3.ZERO
var _time: float = 0.0
var _eaten: bool = false


func _ready() -> void:
	if id != "" and Game.state.eaten_ids.has(id):
		queue_free()
		return
	add_to_group("devourables")
	_material = _make_material()
	_build_visual()
	_build_interactable()
	set_process(false)
	_snap_to_ground.call_deferred()


func _process(delta: float) -> void:
	if _eaten or not _floating:
		return
	_time += delta
	global_position.y = _float_base + sin(_time * BOB_SPEED) * BOB_AMPLITUDE
	rotation.y += delta * SPIN_SPEED


func _snap_to_ground() -> void:
	var ground := Game.height_at(global_position.x, global_position.z)
	_floating = look == "core" or look == "crystal"
	_float_base = ground + (FLOAT_HEIGHT if _floating else GROUND_OFFSET)
	global_position.y = _float_base
	_start_position = global_position
	_time = 0.0
	set_process(_floating)


func _build_interactable() -> void:
	_interactable = Interactable.new()
	_interactable.position = Vector3(0.0, 0.5, 0.0)
	_interactable.prompt_text = "Absorb " + display_name
	_interactable.radius = 2.2
	_interactable.require_facing = false
	_interactable.hold_time = 0.45
	_interactable.interacted.connect(_on_interacted)
	add_child(_interactable)


func _on_interacted(player: Node3D) -> void:
	if _eaten:
		return
	if forage_id != 0 and Sim.world != null:
		var reason := Sim.execute(SimCommand.new("forage_take", {"id": forage_id}, -1))
		if reason != "":
			Events.toast.emit(reason.capitalize())
			queue_free()
			return
	_eaten = true
	set_process(false)
	if _interactable != null:
		_interactable.enabled = false
	Game.record_devour(kind, id)
	for organ_id in Data.collectible(kind).get("organs", []):
		Game.grant_organ(str(organ_id))
	if heal > 0.0:
		Game.heal(heal)
	Game.state.mana = minf(float(Game.state.mana_max), float(Game.state.mana) + mana)
	if not resources.is_empty():
		Game.add_resources(resources, global_position)
	Events.devoured.emit(kind, global_position)
	var reward := _reward_text()
	if reward != "":
		Events.toast.emit(reward)
	else:
		Events.toast.emit("Absorbed " + display_name)

	var target := global_position + Vector3(0.0, 0.5, 0.0)
	if player != null and is_instance_valid(player):
		target = player.global_position + Vector3(0.0, 0.5, 0.0)

	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK)
	tween.set_ease(Tween.EASE_IN)
	tween.set_parallel(true)
	tween.tween_property(self, "global_position", target, 0.35)
	tween.tween_property(self, "scale", Vector3.ZERO, 0.35)
	tween.chain().tween_callback(_finish_devour)


func _reward_text() -> String:
	var names: Dictionary = Data.raw.get("resources", {})
	var parts: Array[String] = []
	for key in resources:
		var amount := int(resources[key])
		if amount <= 0:
			continue
		var label := String(names.get(String(key), String(key)))
		parts.append("+%d %s" % [amount, label])
	return ", ".join(parts)


func _finish_devour() -> void:
	if respawn > 0.0:
		_hide_and_respawn()
	else:
		queue_free()


func _hide_and_respawn() -> void:
	global_position = _start_position
	visible = false
	set_process(false)
	await get_tree().create_timer(respawn).timeout
	if not is_inside_tree():
		return
	_eaten = false
	global_position = _start_position
	scale = Vector3.ZERO
	visible = true
	if _interactable != null:
		_interactable.enabled = true
	set_process(_floating)
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale", Vector3.ONE, 0.35)


## Build a devourable configured from Data.collectible(kind).
static func make(kind: String, id := "") -> Devourable:
	var d := Devourable.new()
	d.kind = kind
	d.id = id
	var info := Data.collectible(kind)
	d.display_name = String(info.get("name", kind.capitalize()))
	if info.has("look"):
		d.look = String(info["look"])
	if info.has("color"):
		d.color = Color(String(info["color"]))
	d.heal = float(info.get("heal", 0.0))
	d.mana = float(info.get("mana", 0.0))
	var res = info.get("resources", {})
	if typeof(res) == TYPE_DICTIONARY:
		d.resources = (res as Dictionary).duplicate()
	return d


func _make_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.35
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.6
	return mat


func _build_visual() -> void:
	match look:
		"crystal":
			_build_crystal()
		"moss":
			_build_moss()
		"core":
			_build_core()
		"ore":
			_build_ore()
		"log":
			_build_log()
		_:
			_build_herb()
	_build_light()


func _build_crystal() -> void:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 4
	mesh.rings = 2
	mesh.radius = 0.6
	mesh.height = 1.4
	var part := _add_part(mesh, Vector3.ZERO, Vector3(0.35, 0.7, 0.35))
	part.rotation.y = PI * 0.25


func _build_moss() -> void:
	var blob := SphereMesh.new()
	blob.radial_segments = 8
	blob.rings = 4
	blob.radius = 0.45
	blob.height = 0.9
	_add_part(blob, Vector3(0.0, 0.08, 0.0), Vector3(0.9, 0.3, 0.9))
	_add_part(blob, Vector3(0.22, 0.06, 0.1), Vector3(0.6, 0.25, 0.6))
	_add_part(blob, Vector3(-0.18, 0.05, 0.16), Vector3(0.55, 0.22, 0.55))
	_add_part(blob, Vector3(0.02, 0.04, -0.24), Vector3(0.5, 0.2, 0.5))


func _build_herb() -> void:
	var leaf := BoxMesh.new()
	leaf.size = Vector3(0.06, 0.5, 0.16)
	for i in 3:
		var part := _add_part(leaf, Vector3(0.0, 0.25, 0.0), Vector3.ONE)
		part.rotation.y = TAU * float(i) / 3.0
		part.rotation.z = deg_to_rad(18.0) * (1.0 if i % 2 == 0 else -1.0)


func _build_core() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.3
	mesh.height = 0.6
	_add_part(mesh, Vector3.ZERO, Vector3.ONE)


func _build_ore() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.4, 0.4, 0.4)
	var part := _add_part(mesh, Vector3(0.0, 0.2, 0.0), Vector3.ONE)
	part.rotation = Vector3(0.28, 0.6, 0.18)


func _build_log() -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.14
	mesh.bottom_radius = 0.16
	mesh.height = 1.1
	mesh.radial_segments = 8

	var lower := _add_part(mesh, Vector3(0.0, 0.16, 0.0), Vector3.ONE)
	lower.rotation = Vector3(0.0, deg_to_rad(20.0), PI * 0.5)

	var upper := _add_part(mesh, Vector3(0.0, 0.34, 0.0), Vector3.ONE)
	upper.rotation = Vector3(0.0, deg_to_rad(-35.0), PI * 0.5)


func _build_light() -> void:
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 0.3, 0.0)
	light.light_color = color
	light.omni_range = 3.0
	light.light_energy = 0.8
	add_child(light)


func _add_part(mesh: Mesh, offset: Vector3, part_scale: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = offset
	part.scale = part_scale
	part.material_override = _material
	add_child(part)
	return part
