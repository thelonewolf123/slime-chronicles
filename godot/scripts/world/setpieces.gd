class_name SetPieces
extends Node3D
## Story set pieces built in code from story.json "setpieces":
##  - ribs:      arches of the First God's ribs breaking out of the ground (the
##               one over the sinkhole is the first thing Ethan sees);
##  - vertebrae: a half-buried run of spine bones;
##  - dam:       Stoneback's dam across the gorge: a solid wall of boulders and
##               roots with a closed sluice gate, and the reservoir behind it.
## The terrain under them (riverbed, gorge, sinkhole) is baked from
## src/world/valley.js.

const BONE := Color("#d9cfb6")
const BONE_DARK := Color("#b8ab8c")

var _bone_mat: StandardMaterial3D
var _bone_dark_mat: StandardMaterial3D


func _ready() -> void:
	_bone_mat = _mat(BONE, 0.85)
	_bone_dark_mat = _mat(BONE_DARK, 0.9)
	var data: Dictionary = Data.raw.get("setpieces", {})
	for entry in data.get("ribs", []):
		_ribcage(_at(entry), deg_to_rad(float(entry[3])), float(entry[4]))
	for entry in data.get("vertebrae", []):
		_spine(_at(entry), deg_to_rad(float(entry[3])), float(entry[4]))
	var dam: Dictionary = data.get("dam", {})
	if not dam.is_empty():
		_build_dam(dam)
	_lifeblood_glow()


# --- the sinkhole's glow ------------------------------------------------------

var _glow: OmniLight3D = null
var _glow_t := 0.0


## Lifeblood seeping through the sinkhole floor: a slow, heartbeat pulse of
## red light, so the pit where Ethan wakes is never pitch dark.
func _lifeblood_glow() -> void:
	var w := _world()
	if w == null or not w.has_method("place_position"):
		return
	var at: Vector3 = w.call("place_position", "sinkhole")
	if at == Vector3.ZERO:
		return
	_glow = OmniLight3D.new()
	_glow.name = "LifebloodGlow"
	_glow.light_color = Color("#ff6a7a")
	_glow.omni_range = 16.0
	_glow.light_energy = 1.2
	_glow.shadow_enabled = false
	add_child(_glow)
	_glow.global_position = at + Vector3(0.0, 1.6, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.05, 0.08)
	mat.emission_enabled = true
	mat.emission = Color("#a02238")
	mat.emission_energy_multiplier = 0.55
	var rng := RandomNumberGenerator.new()
	rng.seed = 911
	for i in 7:
		var crack := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(rng.randf_range(0.5, 1.4), 0.03, rng.randf_range(0.04, 0.08))
		crack.mesh = box
		crack.material_override = mat
		crack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(crack)
		var x := at.x + rng.randf_range(-3.0, 3.0)
		var z := at.z + rng.randf_range(-3.0, 3.0)
		crack.global_position = Vector3(x, Game.height_at(x, z) + 0.005, z)
		crack.rotation.y = rng.randf() * TAU
	set_process(true)


func _process(delta: float) -> void:
	if _glow == null:
		return
	# lub-dub ... lub-dub: a slow, distant heartbeat.
	_glow_t += delta
	var beat := fposmod(_glow_t, 1.6)
	var pulse := exp(-beat * 9.0) + 0.6 * exp(-absf(beat - 0.28) * 9.0)
	_glow.light_energy = 0.9 + pulse * 1.6


func _world() -> Node:
	return Game.world if Game.world != null else get_parent()


func _at(entry: Array) -> Vector3:
	var w := _world()
	var base: Vector3 = w.call("place_position", str(entry[0])) if w != null and w.has_method("place_position") else Vector3.ZERO
	var x := base.x + float(entry[1])
	var z := base.z + float(entry[2])
	return Vector3(x, Game.height_at(x, z), z)


func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


# --- bones ------------------------------------------------------------------

## Five arching ribs either side of a buried spine line.
func _ribcage(centre: Vector3, yaw: float, k: float) -> void:
	var root := Node3D.new()
	root.name = "Ribs"
	add_child(root)
	var along := Vector3(cos(yaw), 0.0, sin(yaw))     # the spine
	var across := Vector3(-along.z, 0.0, along.x)
	var span := 19.0 * k
	var height := 10.0 * k
	for i in 5:
		var offset := along * (float(i) - 2.0) * 3.4 * k
		var a := centre + offset - across * span * 0.5
		var b := centre + offset + across * span * 0.5
		a.y = Game.height_at(a.x, a.z) - 0.6
		b.y = Game.height_at(b.x, b.z) - 0.6
		# The ribs nearer the ends of the cage are shorter.
		var h := height * (1.0 - absf(float(i) - 2.0) * 0.12)
		_arch(root, a, b, h, 0.55 * k, 0.32 * k)


func _arch(root: Node3D, a: Vector3, b: Vector3, h: float, r_end: float, r_mid: float) -> void:
	var steps := 14
	var prev := a
	for s in range(1, steps + 1):
		var t := float(s) / float(steps)
		# A slightly lopsided arch, like a rib rather than a doorway.
		var p := a.lerp(b, t) + Vector3(0.0, h * pow(sin(PI * t), 0.75) * (1.0 + 0.12 * (t - 0.5)), 0.0)
		var r := lerpf(r_end, r_mid, sin(PI * t))
		_segment(root, prev, p, r, _bone_mat)
		prev = p


func _segment(root: Node3D, a: Vector3, b: Vector3, r: float, mat: Material) -> void:
	var length := a.distance_to(b)
	if length < 0.01:
		return
	var mesh := CapsuleMesh.new()
	mesh.radius = r
	mesh.height = length + r * 2.0
	mesh.radial_segments = 10
	mesh.rings = 3
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	root.add_child(mi)
	mi.global_position = (a + b) * 0.5
	var dir := (b - a) / length
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	mi.global_basis = Basis.looking_at(dir, up) * Basis(Vector3.RIGHT, PI * 0.5)


## A run of vertebrae half sunk into the ground.
func _spine(start: Vector3, yaw: float, k: float) -> void:
	var root := Node3D.new()
	root.name = "Vertebrae"
	add_child(root)
	var along := Vector3(cos(yaw), 0.0, sin(yaw))
	for i in 6:
		var at := start + along * float(i) * 2.6 * k
		at.y = Game.height_at(at.x, at.z)
		var piece := Node3D.new()
		root.add_child(piece)
		piece.global_position = at + Vector3(0.0, 0.3 * k, 0.0)
		piece.rotation.y = -yaw + PI * 0.5
		var s := k * (1.0 - float(i) * 0.06)
		var body := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.9 * s
		cyl.bottom_radius = 1.0 * s
		cyl.height = 1.5 * s
		body.mesh = cyl
		body.material_override = _bone_mat
		body.rotation.x = PI * 0.5
		piece.add_child(body)
		var spike := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.35, 2.2, 0.8) * s
		spike.mesh = box
		spike.material_override = _bone_dark_mat
		spike.position = Vector3(0.0, 1.4 * s, 0.0)
		spike.rotation.x = -0.25
		piece.add_child(spike)
		for side in [-1.0, 1.0]:
			var wing := MeshInstance3D.new()
			var wbox := BoxMesh.new()
			wbox.size = Vector3(1.8, 0.35, 0.5) * s
			wing.mesh = wbox
			wing.material_override = _bone_dark_mat
			wing.position = Vector3(side * 1.3 * s, 0.4 * s, 0.0)
			wing.rotation.z = side * 0.3
			piece.add_child(wing)
		var col := StaticBody3D.new()
		col.collision_layer = 1
		col.collision_mask = 0
		var shape := CollisionShape3D.new()
		var cs := CylinderShape3D.new()
		cs.radius = 1.0 * s
		cs.height = 2.0 * s
		shape.shape = cs
		col.add_child(shape)
		piece.add_child(col)


# --- the dam ----------------------------------------------------------------

func _build_dam(d: Dictionary) -> void:
	var w := _world()
	if w == null or not w.has_method("place_position"):
		return
	var place: Vector3 = w.call("place_position", str(d.get("place", "dam")))
	var width := float(d.get("width", 26.0))
	var height := float(d.get("height", 8.5))
	var thick := float(d.get("thickness", 5.0))
	var cx := place.x
	var cz := place.z + float(d.get("dz", -20.0))
	var base_y := Game.height_at(cx, cz) - 0.5

	var dam := Node3D.new()
	dam.name = "Dam"
	add_child(dam)
	dam.global_position = Vector3(cx, base_y, cz)

	# One solid body for the whole wall, sunk well into the cliffs either side.
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width + 6.0, height + 1.0, thick)
	shape.shape = box
	shape.position = Vector3(0.0, (height + 1.0) * 0.5, 0.0)
	body.add_child(shape)
	dam.add_child(body)

	# Boulders, stacked in rough courses, bigger at the bottom.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4401
	var stone := _mat(Color("#7a756b"), 0.95)
	var stone2 := _mat(Color("#8e877a"), 0.95)
	var moss := _mat(Color("#5d6b3a"), 1.0)
	var courses := 5
	for c in courses:
		var y := (float(c) + 0.5) * height / float(courses)
		var size := lerpf(2.4, 1.5, float(c) / float(courses - 1))
		var x := -width * 0.5 - 1.0
		while x < width * 0.5 + 1.0:
			var rock := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radial_segments = 7
			sphere.rings = 4
			sphere.radius = size * 0.5
			sphere.height = size
			rock.mesh = sphere
			rock.material_override = stone if rng.randf() < 0.6 else stone2
			rock.position = Vector3(x + rng.randf_range(-0.2, 0.2), y + rng.randf_range(-0.2, 0.2), thick * 0.5 - size * 0.3)
			rock.scale = Vector3(rng.randf_range(1.0, 1.4), rng.randf_range(0.75, 1.0), rng.randf_range(0.9, 1.3))
			rock.rotation = Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4)
			dam.add_child(rock)
			x += size * rng.randf_range(0.85, 1.1)
	# A core of packed earth between the faces, and a mossy crest.
	var core := MeshInstance3D.new()
	var core_mesh := BoxMesh.new()
	core_mesh.size = Vector3(width + 2.0, height, thick * 0.9)
	core.mesh = core_mesh
	core.material_override = _mat(Color("#5e5343"), 1.0)
	core.position = Vector3(0.0, height * 0.5, -0.2)
	dam.add_child(core)
	var crest := MeshInstance3D.new()
	var crest_mesh := BoxMesh.new()
	crest_mesh.size = Vector3(width + 2.0, 0.5, thick)
	crest.mesh = crest_mesh
	crest.material_override = moss
	crest.position = Vector3(0.0, height + 0.1, 0.0)
	dam.add_child(crest)

	# Roots grown through the stones, as if the dam had been planted.
	var root_mat := _mat(Color("#4e3a26"), 0.9)
	for i in 9:
		var rx := rng.randf_range(-width * 0.45, width * 0.45)
		var top := Vector3(rx, height + 0.3, thick * 0.3)
		var bottom := Vector3(rx + rng.randf_range(-2.0, 2.0), rng.randf_range(0.0, 2.0), thick * 0.5 + 0.4)
		_local_segment(dam, top, bottom, rng.randf_range(0.12, 0.22), root_mat)

	# The sluice: a closed timber gate in a stone frame at the foot of the wall.
	var wood := _mat(Color("#6b4a2e"), 0.85)
	var gate := MeshInstance3D.new()
	var gate_mesh := BoxMesh.new()
	gate_mesh.size = Vector3(3.6, 3.4, 0.35)
	gate.mesh = gate_mesh
	gate.material_override = wood
	gate.position = Vector3(0.0, 1.7, thick * 0.5 + 0.35)
	gate.name = "Sluice"
	dam.add_child(gate)
	for side in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var post_mesh := BoxMesh.new()
		post_mesh.size = Vector3(0.8, 4.4, 0.9)
		post.mesh = post_mesh
		post.material_override = stone2
		post.position = Vector3(side * 2.2, 2.2, thick * 0.5 + 0.3)
		dam.add_child(post)
	for i in 4:
		var plank := MeshInstance3D.new()
		var plank_mesh := BoxMesh.new()
		plank_mesh.size = Vector3(3.5, 0.12, 0.1)
		plank.mesh = plank_mesh
		plank.material_override = _mat(Color("#4a3320"), 0.9)
		plank.position = Vector3(0.0, 0.5 + float(i) * 0.85, thick * 0.5 + 0.55)
		dam.add_child(plank)
	# A thin trickle leaks under the gate: the river is still there.
	var trickle := MeshInstance3D.new()
	var trickle_mesh := BoxMesh.new()
	trickle_mesh.size = Vector3(0.7, 0.04, 6.0)
	trickle.mesh = trickle_mesh
	var water_mat := StandardMaterial3D.new()
	water_mat.albedo_color = Color(0.35, 0.55, 0.62, 0.75)
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mat.roughness = 0.1
	water_mat.metallic = 0.3
	trickle.material_override = water_mat
	trickle.position = Vector3(0.0, 0.55, thick * 0.5 + 3.4)
	dam.add_child(trickle)

	# The reservoir held behind the wall.
	var rect: Array = d.get("reservoir", [])
	if rect.size() == 2:
		var a: Array = rect[0]
		var b: Array = rect[1]
		var lake := MeshInstance3D.new()
		lake.name = "Reservoir"
		var plane := PlaneMesh.new()
		plane.size = Vector2(absf(float(b[0]) - float(a[0])), absf(float(b[1]) - float(a[1])))
		lake.mesh = plane
		var lake_mat := StandardMaterial3D.new()
		lake_mat.albedo_color = Color(0.13, 0.3, 0.36, 0.9)
		lake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		lake_mat.roughness = 0.05
		lake_mat.metallic = 0.35
		lake.material_override = lake_mat
		add_child(lake)
		lake.global_position = Vector3((float(a[0]) + float(b[0])) * 0.5, float(d.get("water", 15.6)), (float(a[1]) + float(b[1])) * 0.5)


func _local_segment(root: Node3D, a: Vector3, b: Vector3, r: float, mat: Material) -> void:
	var length := a.distance_to(b)
	var mesh := CylinderMesh.new()
	mesh.top_radius = r * 0.7
	mesh.bottom_radius = r
	mesh.height = length
	mesh.radial_segments = 6
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	root.add_child(mi)
	mi.position = (a + b) * 0.5
	var dir := (b - a) / maxf(length, 0.001)
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	mi.basis = Basis.looking_at(dir, up) * Basis(Vector3.RIGHT, PI * 0.5)
