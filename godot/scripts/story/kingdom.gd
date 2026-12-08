class_name Kingdom
extends Node3D
## Nation building at Hollowhaven: plots, procedural buildings, production and
## the townsfolk who move in once there is housing.
##
## State that must survive a reload lives in Game.state.built. Everything here
## rebuilds itself from that list on _ready.

const CITIZEN_CAP := 18
const CITIZEN_MODEL := "res://assets/models/characters/lyra.glb"
const WOLF_MODEL := "res://assets/models/characters/thornwolf.glb"
const WALK_SPEED := 1.3
const BUILD_RADIUS := 3.5
const GLOW := Color("#ffd58a")

var centre := Vector3.ZERO

var _mats: Dictionary = {}
var _plot_root: Node3D = null
var _rings: Array[Dictionary] = []
var _prod: Dictionary = {}
var _wheels: Array[Node3D] = []
var _fires: Array[Dictionary] = []
var _flames: Array[Dictionary] = []
var _citizens: Array[Dictionary] = []
var _wolves: Array[Dictionary] = []
var _time := 0.0

var _hair_colors := ["#3b2a1e", "#6b4a2f", "#cfae74", "#1e1a2a", "#a8562f"]
var _cloth_colors := ["#5f8a3a", "#a8452f", "#c9a85a", "#4f6e8a", "#8a5a3a"]


func _ready() -> void:
	Game.kingdom = self
	var place := "spawn"
	if Data.raw.has("kingdom"):
		place = String(Data.raw.kingdom.get("place", "spawn"))
	centre = Game.world.place_position(place) if Game.world != null else Vector3.ZERO

	_make_materials()

	_plot_root = Node3D.new()
	_plot_root.name = "Plots"
	add_child(_plot_root)

	for id in Game.state.get("built", []):
		_construct(String(id), true)
		_prod[String(id)] = 0.0

	Events.quest_started.connect(_on_quest_started)
	Events.resources_changed.connect(_refresh_plots)
	Events.building_built.connect(_on_building_built)

	_refresh_plots()
	_sync_population()


# --- materials ---------------------------------------------------------------

func _make_materials() -> void:
	_mats["wood"] = _mat(Color("#8a5a3a"))
	_mats["dark"] = _mat(Color("#5a3a24"))
	_mats["stone"] = _mat(Color("#9a958c"))
	_mats["roof"] = _mat(Color("#a8452f"))
	_mats["thatch"] = _mat(Color("#c9a85a"))
	_mats["moss"] = _mat(Color("#5f8a3a"))

	var glow := _mat(GLOW)
	glow.emission_enabled = true
	glow.emission = GLOW
	glow.emission_energy_multiplier = 2.0
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mats["glow"] = glow


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	m.metallic = 0.0
	return m


# --- geometry helpers --------------------------------------------------------

func _part(parent: Node3D, mesh: Mesh, pos: Vector3, key: String, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.material_override = _mats.get(key, _mats["wood"])
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, pos: Vector3, key: String, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(parent, mesh, pos, key, rot)


func _prism(parent: Node3D, size: Vector3, pos: Vector3, key: String, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := PrismMesh.new()
	mesh.size = size
	return _part(parent, mesh, pos, key, rot)


func _cyl(parent: Node3D, radius: float, height: float, pos: Vector3, key: String, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	return _part(parent, mesh, pos, key, rot)


func _sphere(parent: Node3D, radius: float, height: float, pos: Vector3, key: String, flat := 1.0) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 8
	var mi := _part(parent, mesh, pos, key)
	mi.scale = Vector3(1.0, flat, 1.0)
	return mi


func _new_body(parent: Node3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	parent.add_child(body)
	return body


func _add_shape(body: StaticBody3D, size: Vector3, pos: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = pos
	body.add_child(col)


func _add_body(parent: Node3D, size: Vector3, pos: Vector3) -> void:
	var body := _new_body(parent)
	_add_shape(body, size, pos)


# --- plots -------------------------------------------------------------------

func plot_position(id: String) -> Vector3:
	var b := Data.building(id)
	if b.is_empty():
		return centre
	var plot: Array = b.get("plot", [0, 0])
	var x := centre.x + float(plot[0])
	var z := centre.z + float(plot[1])
	return Vector3(x, Game.height_at(x, z), z)


func available(id: String) -> bool:
	if Game.state.built.has(id):
		return false
	var b := Data.building(id)
	if b.is_empty():
		return false

	# The hearth is the first fire; nothing else can be raised before it.
	if id != "hearth" and not Game.state.built.has("hearth"):
		return false

	var unlock := String(b.get("unlock", ""))
	if unlock != "" and not Game.flag(unlock):
		return false

	# The den is a choice-driven reward: once the pack is spared it is simply
	# available, no build quest required.
	if id == "den":
		return true

	if _current_build_quest_target() == id:
		return true

	# Anything the story has already introduced stays available forever.
	var index := int(Game.state.get("quest_index", 0))
	for quest in Data.quests:
		if int(quest.get("index", -1)) >= index:
			continue
		if String(quest.get("type", "")) == "build" and String(quest.get("target", "")) == id:
			return true
	return false


func _current_build_quest_target() -> String:
	if Game.story == null or not Game.story.has_method("current"):
		return ""
	var q: Variant = Game.story.current()
	if typeof(q) != TYPE_DICTIONARY:
		return ""
	var quest: Dictionary = q
	if quest.is_empty():
		return ""
	if String(quest.get("type", "")) != "build":
		return ""
	return String(quest.get("target", ""))


func _refresh_plots() -> void:
	if _plot_root == null:
		return
	_rings.clear()
	for child in _plot_root.get_children():
		child.queue_free()

	var buildings: Dictionary = Data.raw.get("buildings", {})
	for id in buildings.keys():
		if available(String(id)):
			_make_plot(String(id))


func _make_plot(id: String) -> void:
	var b := Data.building(id)
	if b.is_empty():
		return
	var pos := plot_position(id)
	var size: Array = b.get("size", [4, 4])
	var w := float(size[0])
	var d := float(size[1])

	var root := Node3D.new()
	root.name = "Plot_" + id
	root.position = pos
	_plot_root.add_child(root)

	# Translucent footprint.
	var foot_mesh := BoxMesh.new()
	foot_mesh.size = Vector3(w, 0.05, d)
	var foot_mat := StandardMaterial3D.new()
	foot_mat.albedo_color = Color(GLOW.r, GLOW.g, GLOW.b, 0.16)
	foot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foot_mat.emission_enabled = true
	foot_mat.emission = GLOW
	foot_mat.emission_energy_multiplier = 0.3
	foot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	foot_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var foot := MeshInstance3D.new()
	foot.name = "Footprint"
	foot.mesh = foot_mesh
	foot.material_override = foot_mat
	foot.position = Vector3(0.0, 0.05, 0.0)
	root.add_child(foot)

	# Glowing, pulsing ring.
	var ring_radius := maxf(1.2, minf(w, d) * 0.42)
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.2, ring_radius - 0.14)
	torus.outer_radius = ring_radius + 0.14
	torus.rings = 6
	torus.ring_segments = 48
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(GLOW.r, GLOW.g, GLOW.b, 0.8)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.emission_enabled = true
	ring_mat.emission = GLOW
	ring_mat.emission_energy_multiplier = 1.4
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	ring.mesh = torus
	ring.material_override = ring_mat
	ring.position = Vector3(0.0, 0.1, 0.0)
	root.add_child(ring)
	_rings.append({"mat": ring_mat, "phase": randf() * TAU})

	# Name + cost.
	var cost: Dictionary = b.get("cost", {})
	var bname := String(b.get("name", id))
	var cost_text := _cost_text(cost)
	var label := Label3D.new()
	label.name = "PlotLabel"
	label.text = bname if cost_text == "" else "%s\n%s" % [bname, cost_text]
	label.font_size = 64
	label.pixel_size = 0.0075
	label.outline_size = 10
	label.modulate = GLOW
	label.outline_modulate = Color("#2b1c10")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = Vector3(0.0, 2.3, 0.0)
	root.add_child(label)

	# Build interaction.
	var interact := Interactable.new()
	interact.name = "Build"
	interact.radius = BUILD_RADIUS
	interact.require_facing = false
	interact.prompt_text = _build_prompt(id, b)
	interact.position = Vector3(0.0, 0.6, 0.0)
	interact.interacted.connect(_on_plot_interacted.bind(id))
	root.add_child(interact)


func _on_plot_interacted(_player: Node3D, id: String) -> void:
	_build(id)


func _build_prompt(id: String, b: Dictionary) -> String:
	var bname := String(b.get("name", id))
	var cost: Dictionary = b.get("cost", {})
	if not Game.can_afford(cost):
		return "%s: need %s" % [bname, _missing_text(cost)]
	if cost.is_empty():
		return "Build %s" % bname
	return "Build %s (%s)" % [bname, _cost_text(cost)]


func _cost_text(cost: Dictionary) -> String:
	var parts := PackedStringArray()
	for k in cost:
		parts.append("%d %s" % [int(cost[k]), _res_name(String(k))])
	return " · ".join(parts)


func _missing_text(cost: Dictionary) -> String:
	var parts := PackedStringArray()
	for k in cost:
		var have := int(Game.state.resources.get(k, 0))
		var need := int(cost[k]) - have
		if need > 0:
			parts.append("%d %s" % [need, _res_name(String(k))])
	if parts.is_empty():
		return _cost_text(cost)
	return " · ".join(parts)


func _res_name(key: String) -> String:
	var names: Dictionary = Data.raw.get("resources", {})
	return String(names.get(key, key.capitalize()))


# --- building ----------------------------------------------------------------

func _build(id: String) -> void:
	if not available(id):
		return
	if not _is_slime_form():
		Events.toast.emit("Only your slime body can build (switch back to slime)")
		return

	var b := Data.building(id)
	var cost: Dictionary = b.get("cost", {})
	if not Game.can_afford(cost):
		Events.toast.emit("%s: need %s" % [String(b.get("name", id)), _missing_text(cost)])
		return

	Game.pay(cost)
	Game.state.built.append(id)
	_construct(id, false)
	Events.building_built.emit(id)
	Events.sfx.emit("build", plot_position(id))
	_push_player_out(id)
	Game.save()


func _is_slime_form() -> bool:
	if Game.player == null:
		return true
	var forms := Game.player.get_node_or_null("Forms")
	if forms != null and forms.has_method("is_slime"):
		return bool(forms.is_slime())
	return true


func _push_player_out(id: String) -> void:
	var player := Game.player
	if player == null:
		return
	var b := Data.building(id)
	var size: Array = b.get("size", [4, 4])
	var w := float(size[0])
	var d := float(size[1])
	var p := player.global_position
	var at := plot_position(id)
	var dx := p.x - at.x
	var dz := p.z - at.z
	if absf(dx) > w * 0.5 or absf(dz) > d * 0.5:
		return

	var outside_x := w * 0.5 + 1.0
	var outside_z := d * 0.5 + 1.0
	var along_x := outside_x - absf(dx)
	var along_z := outside_z - absf(dz)
	var target := p
	if along_x <= along_z:
		var sx := 1.0 if dx >= 0.0 else -1.0
		target.x = at.x + sx * outside_x
	else:
		var sz := 1.0 if dz >= 0.0 else -1.0
		target.z = at.z + sz * outside_z
	target.y = Game.height_at(target.x, target.z) + 0.6
	player.teleport(target)


func _construct(id: String, instant: bool) -> void:
	var b := Data.building(id)
	if b.is_empty():
		return
	var size: Array = b.get("size", [4, 4])
	var w := float(size[0])
	var d := float(size[1])
	var base := plot_position(id)

	var root := Node3D.new()
	root.name = "Building_" + id
	root.position = base
	add_child(root)

	_build_style(root, String(b.get("style", "house")), w, d)

	if instant:
		root.scale = Vector3.ONE
		root.position = base
	else:
		root.scale = Vector3(1.0, 0.05, 1.0)
		root.position = base + Vector3(0.0, -1.0, 0.0)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(root, "scale", Vector3.ONE, 1.2) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(root, "position", base, 1.2) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_dust(base, w, d)


func _build_style(root: Node3D, style: String, w: float, d: float) -> void:
	match style:
		"hearth":
			_build_hearth(root, w, d)
		"house":
			_build_house(root, w, d)
		"workshop":
			_build_workshop(root, w, d)
		"quarry":
			_build_quarry(root, w, d)
		"farm":
			_build_farm(root, w, d)
		"den":
			_build_den(root, w, d)
		"market":
			_build_market(root, w, d)
		"tower":
			_build_tower(root, w, d)
		"sanctum":
			_build_sanctum(root, w, d)
		_:
			_build_house(root, w, d)


func _build_hearth(root: Node3D, _w: float, _d: float) -> void:
	# Ring of stones.
	for i in 8:
		var a := TAU * float(i) / 8.0
		_box(root, Vector3(0.8, 0.55, 0.5),
			Vector3(cos(a) * 1.7, 0.28, sin(a) * 1.7), "stone", Vector3(0.0, a, 0.0))
	# Crossed logs.
	for i in 3:
		_cyl(root, 0.14, 2.2, Vector3(0.0, 0.18 + i * 0.16, 0.0), "dark",
			Vector3(0.0, TAU * float(i) / 3.0, PI * 0.5))
	# Flames.
	for i in 4:
		var a := TAU * float(i) / 4.0
		var flame := _prism(root, Vector3(0.45, 1.1 + 0.15 * float(i % 2), 0.45),
			Vector3(cos(a) * 0.32, 0.55, sin(a) * 0.32), "glow",
			Vector3(0.0, a, 0.0))
		_flames.append({"node": flame, "phase": randf() * TAU})

	var light := OmniLight3D.new()
	light.light_color = GLOW
	light.omni_range = 7.0
	light.light_energy = 1.6
	light.position = Vector3(0.0, 1.2, 0.0)
	light.shadow_enabled = false
	root.add_child(light)
	_fires.append({"light": light, "phase": randf() * TAU, "energy": 1.6})

	_add_body(root, Vector3(3.4, 0.9, 3.4), Vector3(0.0, 0.45, 0.0))


func _build_house(root: Node3D, w: float, d: float) -> void:
	var wall_h := 2.2
	_box(root, Vector3(w * 0.8, wall_h, d * 0.8), Vector3(0.0, wall_h * 0.5, 0.0), "wood")
	_prism(root, Vector3(w * 0.92, 1.7, d * 0.92), Vector3(0.0, wall_h + 0.85, 0.0), "roof")
	# Door.
	_box(root, Vector3(0.9, 1.5, 0.12), Vector3(0.0, 0.75, d * 0.4 + 0.01), "dark")
	# Windows.
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(0.65, 0.6, 0.1), Vector3(sx * w * 0.22, 1.45, d * 0.4 + 0.02), "glow")
	# Chimney.
	_box(root, Vector3(0.5, 1.3, 0.5), Vector3(w * 0.24, wall_h + 1.0, d * 0.12), "stone")
	_add_body(root, Vector3(w * 0.8, wall_h, d * 0.8), Vector3(0.0, wall_h * 0.5, 0.0))


func _build_workshop(root: Node3D, w: float, d: float) -> void:
	# Open shed: four posts and a slanted roof.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(root, Vector3(0.24, 2.5, 0.24),
				Vector3(sx * w * 0.36, 1.25, sz * d * 0.38), "dark")
	_box(root, Vector3(w * 0.78, 2.2, 0.16), Vector3(0.0, 1.1, -d * 0.38), "wood")
	_box(root, Vector3(w * 0.98, 0.16, d * 1.02), Vector3(0.0, 2.6, 0.0), "roof",
		Vector3(0.0, 0.0, deg_to_rad(-9.0)))
	_box(root, Vector3(w * 0.7, 0.8, 0.6), Vector3(0.0, 0.4, d * 0.1), "wood")

	# Log pile.
	for i in 4:
		_cyl(root, 0.2, 2.2, Vector3(-w * 0.22, 0.22 + float(i % 2) * 0.38,
			d * 0.18 + float(floori(float(i) / 2.0)) * 0.44), "dark" if i % 2 == 0 else "wood",
			Vector3(0.0, 0.0, PI * 0.5))

	# Saw wheel, spins while producing.
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.78
	mesh.bottom_radius = 0.78
	mesh.height = 0.12
	mesh.radial_segments = 16
	var wheel := _part(root, mesh, Vector3(w * 0.32, 1.55, 0.0), "stone",
		Vector3(PI * 0.5, 0.0, 0.0))
	_wheels.append(wheel)
	_box(root, Vector3(0.14, 1.4, 0.14), Vector3(w * 0.32, 0.7, 0.0), "dark")

	_add_body(root, Vector3(w * 0.8, 2.4, d * 0.8), Vector3(0.0, 1.2, 0.0))


func _build_quarry(root: Node3D, w: float, d: float) -> void:
	# Sunken stone blocks.
	for i in 6:
		var row := float(floori(float(i) / 3.0))
		var x := -w * 0.28 + float(i % 3) * 0.95
		var z := -d * 0.1 + row * 1.0
		_box(root, Vector3(0.85, 0.7, 0.85), Vector3(x, 0.35 + row * 0.5, z), "stone")
	_box(root, Vector3(w * 0.55, 0.3, d * 0.55), Vector3(-w * 0.1, 0.05, 0.0), "stone")

	# Crane: two posts and a beam.
	var cx := w * 0.3
	for sz in [-1.0, 1.0]:
		_box(root, Vector3(0.3, 3.6, 0.3), Vector3(cx, 1.8, sz * d * 0.28), "dark")
	_box(root, Vector3(0.3, 0.3, d * 0.76), Vector3(cx, 3.6, 0.0), "wood")
	_box(root, Vector3(0.06, 1.5, 0.06), Vector3(cx, 2.8, 0.0), "dark")
	_box(root, Vector3(1.0, 0.5, 1.0), Vector3(cx, 1.8, 0.0), "stone")

	_add_body(root, Vector3(w * 0.85, 2.2, d * 0.85), Vector3(0.0, 1.1, 0.0))


func _build_farm(root: Node3D, w: float, d: float) -> void:
	var hx := w * 0.45
	var hz := d * 0.45
	# Fence posts + rails.
	var nx := int(ceil(w / 1.8))
	var nz := int(ceil(d / 1.8))
	for i in nx + 1:
		var x := -hx + (2.0 * hx) * float(i) / float(nx)
		for sz in [-1.0, 1.0]:
			_box(root, Vector3(0.14, 0.95, 0.14), Vector3(x, 0.47, sz * hz), "dark")
	for i in nz + 1:
		var z := -hz + (2.0 * hz) * float(i) / float(nz)
		for sx in [-1.0, 1.0]:
			_box(root, Vector3(0.14, 0.95, 0.14), Vector3(sx * hx, 0.47, z), "dark")
	for sz in [-1.0, 1.0]:
		_box(root, Vector3(w * 0.9, 0.1, 0.1), Vector3(0.0, 0.4, sz * hz), "wood")
		_box(root, Vector3(w * 0.9, 0.1, 0.1), Vector3(0.0, 0.72, sz * hz), "wood")
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(0.1, 0.1, d * 0.9), Vector3(sx * hx, 0.4, 0.0), "wood")
		_box(root, Vector3(0.1, 0.1, d * 0.9), Vector3(sx * hx, 0.72, 0.0), "wood")

	# Rows of green mounds.
	for r in 3:
		for c in 4:
			var x := -w * 0.28 + float(c) * (w * 0.18)
			var z := -d * 0.24 + float(r) * (d * 0.24)
			_sphere(root, 0.55, 0.6, Vector3(x, 0.2, z), "moss", 0.5)

	_add_body(root, Vector3(w * 0.92, 0.55, d * 0.92), Vector3(0.0, 0.27, 0.0))


func _build_den(root: Node3D, w: float, d: float) -> void:
	var r := maxf(w, d) * 0.45
	_sphere(root, r, r * 1.1, Vector3(0.0, 0.0, 0.0), "dark", 0.45)
	_sphere(root, r * 0.7, r * 0.8, Vector3(-r * 0.35, 0.0, r * 0.2), "moss", 0.35)
	# Dark entrance.
	_box(root, Vector3(1.8, 1.25, 0.55), Vector3(0.0, 0.62, d * 0.32), "dark")
	_box(root, Vector3(0.5, 0.4, 0.4), Vector3(-w * 0.35, 0.2, d * 0.3), "stone")
	_box(root, Vector3(0.4, 0.3, 0.5), Vector3(w * 0.32, 0.15, d * 0.28), "stone")
	_add_body(root, Vector3(w * 0.8, 1.4, d * 0.8), Vector3(0.0, 0.7, 0.0))


func _build_market(root: Node3D, w: float, d: float) -> void:
	var body := _new_body(root)
	var stripes := ["roof", "thatch", "moss"]
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var base := Vector3(sx * w * 0.24, 0.0, sz * d * 0.24)
			# Posts.
			for px in [-1.0, 1.0]:
				for pz in [-1.0, 1.0]:
					_box(root, Vector3(0.16, 2.2, 0.16),
						base + Vector3(px * 0.95, 1.1, pz * 0.8), "dark")
			# Counter.
			_box(root, Vector3(1.9, 0.85, 0.7), base + Vector3(0.0, 0.42, 0.25), "wood")
			# Striped canopy.
			for k in 6:
				var sw := 2.3 / 6.0
				var offset := 1 if sz > 0.0 else 0
				var key: String = stripes[(k + offset) % stripes.size()]
				_box(root, Vector3(sw * 0.98, 0.08, 2.0),
					base + Vector3(-1.15 + sw * (float(k) + 0.5), 2.3, 0.0), key)
			_add_shape(body, Vector3(2.2, 1.0, 1.7), base + Vector3(0.0, 0.5, 0.2))


func _build_tower(root: Node3D, w: float, d: float) -> void:
	_box(root, Vector3(w * 0.55, 7.0, d * 0.55), Vector3(0.0, 3.5, 0.0), "stone")
	# Wooden top platform.
	_box(root, Vector3(w * 0.95, 0.35, d * 0.95), Vector3(0.0, 7.1, 0.0), "dark")
	_prism(root, Vector3(w * 0.9, 1.6, d * 0.9), Vector3(0.0, 8.1, 0.0), "roof")
	# Lantern.
	_box(root, Vector3(0.5, 0.6, 0.5), Vector3(0.0, 7.55, 0.0), "glow")
	var light := OmniLight3D.new()
	light.light_color = GLOW
	light.omni_range = 10.0
	light.light_energy = 1.8
	light.position = Vector3(0.0, 8.0, 0.0)
	light.shadow_enabled = false
	root.add_child(light)
	_add_body(root, Vector3(w * 0.55, 7.0, d * 0.55), Vector3(0.0, 3.5, 0.0))


func _build_sanctum(root: Node3D, w: float, d: float) -> void:
	var radius := w * 0.48
	_cyl(root, radius, 0.3, Vector3(0.0, 0.15, 0.0), "stone")
	var ring := radius * 0.72
	for i in 8:
		var a := TAU * float(i) / 8.0
		_cyl(root, 0.22, 3.4, Vector3(cos(a) * ring, 1.7, sin(a) * ring), "stone")
	# Emissive half-sphere dome.
	var dome_mesh := SphereMesh.new()
	dome_mesh.radius = ring + 0.4
	dome_mesh.height = ring + 0.4
	dome_mesh.is_hemisphere = true
	dome_mesh.radial_segments = 24
	dome_mesh.rings = 12
	var dome := MeshInstance3D.new()
	dome.name = "Dome"
	dome.mesh = dome_mesh
	dome.material_override = _mats["glow"]
	dome.position = Vector3(0.0, 3.4, 0.0)
	root.add_child(dome)

	var light := OmniLight3D.new()
	light.light_color = GLOW
	light.omni_range = 12.0
	light.light_energy = 1.2
	light.position = Vector3(0.0, 4.0, 0.0)
	light.shadow_enabled = false
	root.add_child(light)

	_add_body(root, Vector3(w * 0.9, 0.6, d * 0.9), Vector3(0.0, 0.3, 0.0))


# --- construction effects ----------------------------------------------------

func _dust(base: Vector3, w: float, d: float) -> void:
	var p := CPUParticles3D.new()
	p.amount = 20
	p.lifetime = 0.8
	p.one_shot = true
	p.explosiveness = 0.9
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = maxf(w, d) * 0.3
	p.direction = Vector3.UP
	p.spread = 55.0
	p.gravity = Vector3(0.0, -2.5, 0.0)
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.scale_amount_min = 0.25
	p.scale_amount_max = 0.65
	p.color = Color("#d8c9a3")
	var quad := QuadMesh.new()
	quad.size = Vector2(0.3, 0.3)
	p.mesh = quad
	add_child(p)
	p.global_position = base + Vector3(0.0, 0.2, 0.0)
	p.finished.connect(p.queue_free)
	p.emitting = true


func _float_production(id: String, produce: Dictionary) -> void:
	var parts := PackedStringArray()
	for k in produce:
		parts.append("+%d %s" % [int(produce[k]), _res_name(String(k))])
	if parts.is_empty():
		return
	var pos := plot_position(id) + Vector3(0.0, 3.8, 0.0)
	var label := Label3D.new()
	label.text = " · ".join(parts)
	label.font_size = 56
	label.pixel_size = 0.006
	label.outline_size = 9
	label.modulate = GLOW
	label.outline_modulate = Color("#2b1c10")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	add_child(label)
	label.global_position = pos
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(label, "position", pos + Vector3(0.0, 2.2, 0.0), 1.6)
	tw.tween_property(label, "modulate", Color(GLOW.r, GLOW.g, GLOW.b, 0.0), 1.6)
	tw.finished.connect(label.queue_free)


# --- production --------------------------------------------------------------

func _tick_production(delta: float) -> void:
	for raw_id in Game.state.get("built", []):
		var id := String(raw_id)
		var b := Data.building(id)
		var produce: Dictionary = b.get("produce", {})
		if produce.is_empty():
			continue
		var every := float(b.get("every", 0.0))
		if every <= 0.0:
			continue
		var elapsed := float(_prod.get(id, 0.0)) + delta
		while elapsed >= every:
			elapsed -= every
			Game.add_resources(produce)
			_float_production(id, produce)
		_prod[id] = elapsed


# --- citizens ----------------------------------------------------------------

func housing() -> int:
	var total := 0
	for raw_id in Game.state.get("built", []):
		total += int(Data.building(String(raw_id)).get("housing", 0))
	return total


func population() -> int:
	return _citizens.size() + _wolves.size()


func _sync_population() -> void:
	var den_housing := 0
	if Game.state.built.has("den"):
		den_housing = int(Data.building("den").get("housing", 0))
	var citizen_target := clampi(housing() - den_housing, 0, CITIZEN_CAP)

	while _citizens.size() > citizen_target:
		var entry: Dictionary = _citizens.pop_back()
		var node: Node = entry.get("node")
		if node != null and is_instance_valid(node):
			node.queue_free()
	while _citizens.size() < citizen_target:
		_citizens.append(_spawn_citizen())

	while _wolves.size() > den_housing:
		var entry: Dictionary = _wolves.pop_back()
		var node: Node = entry.get("node")
		if node != null and is_instance_valid(node):
			node.queue_free()
	while _wolves.size() < den_housing:
		_wolves.append(_spawn_wolf())


func _spawn_citizen() -> Dictionary:
	var model := CreatureModel.new()
	model.name = "Citizen_%d" % _citizens.size()
	add_child(model)
	model.setup(CITIZEN_MODEL, randf_range(1.5, 1.8), _random_tint())
	var pos := _random_plot_ground()
	model.global_position = pos
	model.rotation.y = randf() * TAU
	model.play("Idle")
	return {"node": model, "target": pos, "idle": randf_range(3.0, 8.0)}


func _spawn_wolf() -> Dictionary:
	var model := CreatureModel.new()
	model.name = "Wolf_%d" % _wolves.size()
	add_child(model)
	model.setup(WOLF_MODEL, 1.2, {"Main": "=#3b3450"})
	var base := plot_position("den")
	var a := randf() * TAU
	var r := randf_range(1.5, 4.0)
	var pos := Vector3(base.x + cos(a) * r, 0.0, base.z + sin(a) * r)
	pos.y = Game.height_at(pos.x, pos.z)
	model.global_position = pos
	model.rotation.y = randf() * TAU
	model.play("Idle")
	return {"node": model, "target": pos, "idle": 999.0}


func _random_tint() -> Dictionary:
	var hair: String = _hair_colors[randi() % _hair_colors.size()]
	var cloth: String = _cloth_colors[randi() % _cloth_colors.size()]
	var cloth2: String = _cloth_colors[randi() % _cloth_colors.size()]
	var pants: String = _cloth_colors[randi() % _cloth_colors.size()]
	return {
		"Hair_Brown": "=" + hair,
		"LightGreen": "=" + cloth,
		"Green": "=" + cloth2,
		"Brown_02": "=" + pants,
	}


func _random_plot_ground() -> Vector3:
	var ids: Array = Data.raw.get("buildings", {}).keys()
	if ids.is_empty():
		return centre
	var id := String(ids[randi() % ids.size()])
	var p := plot_position(id)
	p.x += randf_range(-2.0, 2.0)
	p.z += randf_range(-2.0, 2.0)
	p.y = Game.height_at(p.x, p.z)
	return p


func _tick_citizens(delta: float) -> void:
	for entry in _citizens:
		var model := entry.get("node") as CreatureModel
		if model == null or not is_instance_valid(model):
			continue
		if float(entry.get("idle", 0.0)) > 0.0:
			entry["idle"] = float(entry["idle"]) - delta
			model.play("Idle")
			if float(entry["idle"]) <= 0.0:
				entry["target"] = _random_plot_ground()
			continue

		var target: Vector3 = entry.get("target", model.global_position)
		var pos := model.global_position
		var flat := Vector3(target.x - pos.x, 0.0, target.z - pos.z)
		var dist := flat.length()
		if dist < 0.4:
			entry["idle"] = randf_range(3.0, 8.0)
			model.play("Idle")
			continue

		var dir := flat / dist
		pos.x += dir.x * WALK_SPEED * delta
		pos.z += dir.z * WALK_SPEED * delta
		pos.y = Game.height_at(pos.x, pos.z)
		model.global_position = pos
		model.rotation.y = atan2(-dir.x, -dir.z)
		model.play(["Walk", "Run"])

	# Wolves stay by the den, lying down.
	for entry in _wolves:
		var model := entry.get("node") as CreatureModel
		if model != null and is_instance_valid(model):
			model.play("Idle")


# --- per-frame ---------------------------------------------------------------

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	_time += delta

	for ring in _rings:
		var mat := ring.get("mat") as StandardMaterial3D
		if mat == null:
			continue
		var a := 0.35 + 0.4 * (0.5 + 0.5 * sin(_time * 2.6 + float(ring.get("phase", 0.0))))
		mat.albedo_color = Color(GLOW.r, GLOW.g, GLOW.b, a)
		mat.emission_energy_multiplier = 0.8 + a

	for wheel in _wheels:
		if is_instance_valid(wheel):
			wheel.rotate_object_local(Vector3.UP, delta * 3.2)

	for fire in _fires:
		var light := fire.get("light") as OmniLight3D
		if light == null:
			continue
		var flicker := 0.85 + 0.15 * sin(_time * 13.0 + float(fire.get("phase", 0.0)))
		light.light_energy = float(fire.get("energy", 1.6)) * flicker

	for flame in _flames:
		var node := flame.get("node") as Node3D
		if node == null:
			continue
		var phase := float(flame.get("phase", 0.0))
		node.rotation.x = sin(_time * 6.0 + phase) * 0.08
		node.rotation.z = cos(_time * 5.0 + phase) * 0.08
		var s := 1.0 + sin(_time * 9.0 + phase) * 0.1
		node.scale = Vector3(s, 1.0, s)

	_tick_production(delta)
	_tick_citizens(delta)


func _on_quest_started(_quest: Dictionary) -> void:
	_refresh_plots()


func _on_building_built(_id: String) -> void:
	_prod[_id] = 0.0
	_refresh_plots()
	_sync_population()
