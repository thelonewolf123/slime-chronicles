class_name LegacyBuildingArt
extends RefCounted
## Procedural meshes for the legacy story buildings (lodge, quarry, garden, den,
## market, watchtower, sanctum). This is the old Kingdom's building art moved
## here unchanged: pure static builders with no plots, production, population or
## interactables. Used only to draw finished legacy designs.

const GLOW := Color("#ffd58a")

static var _mats: Dictionary = {}


## A fresh building root (meshes plus collision) for a legacy style.
static func build(style: String, w: float, d: float) -> Node3D:
	_make_materials()
	var root := Node3D.new()
	root.name = "LegacyBuilding"
	_build_style(root, style, w, d)
	return root


# --- materials ---------------------------------------------------------------

static func _make_materials() -> void:
	if not _mats.is_empty():
		return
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


static func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	m.metallic = 0.0
	return m


# --- geometry helpers --------------------------------------------------------

static func _part(parent: Node3D, mesh: Mesh, pos: Vector3, key: String, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.material_override = _mats.get(key, _mats["wood"])
	parent.add_child(mi)
	return mi


static func _box(parent: Node3D, size: Vector3, pos: Vector3, key: String, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(parent, mesh, pos, key, rot)


static func _prism(parent: Node3D, size: Vector3, pos: Vector3, key: String, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := PrismMesh.new()
	mesh.size = size
	return _part(parent, mesh, pos, key, rot)


static func _cyl(parent: Node3D, radius: float, height: float, pos: Vector3, key: String, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	return _part(parent, mesh, pos, key, rot)


static func _sphere(parent: Node3D, radius: float, height: float, pos: Vector3, key: String, flat := 1.0) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 8
	var mi := _part(parent, mesh, pos, key)
	mi.scale = Vector3(1.0, flat, 1.0)
	return mi


static func _new_body(parent: Node3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	parent.add_child(body)
	return body


static func _add_shape(body: StaticBody3D, size: Vector3, pos: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = pos
	body.add_child(col)


static func _add_body(parent: Node3D, size: Vector3, pos: Vector3) -> void:
	var body := _new_body(parent)
	_add_shape(body, size, pos)


# --- styles ------------------------------------------------------------------

static func _build_style(root: Node3D, style: String, w: float, d: float) -> void:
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


static func _build_hearth(root: Node3D, _w: float, _d: float) -> void:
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
		_prism(root, Vector3(0.45, 1.1 + 0.15 * float(i % 2), 0.45),
			Vector3(cos(a) * 0.32, 0.55, sin(a) * 0.32), "glow",
			Vector3(0.0, a, 0.0))

	var light := OmniLight3D.new()
	light.light_color = GLOW
	light.omni_range = 7.0
	light.light_energy = 1.6
	light.position = Vector3(0.0, 1.2, 0.0)
	light.shadow_enabled = false
	root.add_child(light)

	_add_body(root, Vector3(3.4, 0.9, 3.4), Vector3(0.0, 0.45, 0.0))


static func _build_house(root: Node3D, w: float, d: float) -> void:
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


static func _build_workshop(root: Node3D, w: float, d: float) -> void:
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

	# Saw wheel.
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.78
	mesh.bottom_radius = 0.78
	mesh.height = 0.12
	mesh.radial_segments = 16
	_part(root, mesh, Vector3(w * 0.32, 1.55, 0.0), "stone",
		Vector3(PI * 0.5, 0.0, 0.0))
	_box(root, Vector3(0.14, 1.4, 0.14), Vector3(w * 0.32, 0.7, 0.0), "dark")

	_add_body(root, Vector3(w * 0.8, 2.4, d * 0.8), Vector3(0.0, 1.2, 0.0))


static func _build_quarry(root: Node3D, w: float, d: float) -> void:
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


static func _build_farm(root: Node3D, w: float, d: float) -> void:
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


static func _build_den(root: Node3D, w: float, d: float) -> void:
	var r := maxf(w, d) * 0.45
	_sphere(root, r, r * 1.1, Vector3(0.0, 0.0, 0.0), "dark", 0.45)
	_sphere(root, r * 0.7, r * 0.8, Vector3(-r * 0.35, 0.0, r * 0.2), "moss", 0.35)
	# Dark entrance.
	_box(root, Vector3(1.8, 1.25, 0.55), Vector3(0.0, 0.62, d * 0.32), "dark")
	_box(root, Vector3(0.5, 0.4, 0.4), Vector3(-w * 0.35, 0.2, d * 0.3), "stone")
	_box(root, Vector3(0.4, 0.3, 0.5), Vector3(w * 0.32, 0.15, d * 0.28), "stone")
	_add_body(root, Vector3(w * 0.8, 1.4, d * 0.8), Vector3(0.0, 0.7, 0.0))


static func _build_market(root: Node3D, w: float, d: float) -> void:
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


static func _build_tower(root: Node3D, w: float, d: float) -> void:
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


static func _build_sanctum(root: Node3D, w: float, d: float) -> void:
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
