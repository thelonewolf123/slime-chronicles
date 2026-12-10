class_name World
extends Node3D
## Builds the entire outdoor world at runtime from the baked files in
## res://data/world/: chunked terrain, water, scattered props, lighting and
## border walls. Heights are exposed through height_at() for gameplay queries.

const DATA_DIR := "res://data/world/"
const MODEL_DIR := "res://assets/models/nature/"
const WATER_PATH := "res://assets/waternormals.jpg"

const CHUNK := 60                ## terrain chunk edge in samples (edge rows shared)
const PROP_CELL := 128.0          ## prop MultiMesh spatial bucket size in world units
const RANGE_TREE := 230.0        ## base visibility_range_end for trees
const RANGE_ROCK := 160.0        ## base visibility_range_end for rocks
const RANGE_SMALL := 90.0        ## base visibility_range_end for small props
const COLLISION_CELL := 100.0    ## prop collision bucket size in world units
const WATER_SIZE := 1200.0
const BORDER_INSET := 5.0

var meta := {}
var places: Dictionary = {}
var heights := PackedFloat32Array()
var biome_data := PackedByteArray()
var size: int = 601
var half: float = 600.0
var step: float = 2.0
var water_level: float = -1.2
var water_material: StandardMaterial3D = null

var _uv_scroll := Vector2.ZERO
var _prop_count := 0
var _draw_scale: float = 1.0
var _props_root: Node3D = null

## Parsed props.json payload, kept so individual props can be queried at runtime.
var _prop_models: Array = []
var _prop_items: Array = []
## index (position in props.json "items") -> {
##   "mm": Array of [MultiMesh, instance_index] (one per mesh part),
##   "shape": CollisionShape3D or null,
##   "transforms": Array of Transform3D (original instance transforms, same order as "mm")
## }
var _prop_refs: Dictionary = {}
var _hidden_props: Dictionary = {}

## Biome albedo colours, indexed by the byte stored in biome.bin.
var _biome_colors := PackedColorArray([
	Color("#d8c58f"),  # 0 water (shore bed)
	Color("#d8c58f"),  # 1 sand
	Color("#6f8f45"),  # 2 grass
	Color("#4f6e35"),  # 3 forest
	Color("#8a8580"),  # 4 rock
	Color("#eef2f5"),  # 5 snow
	Color("#8c7254"),  # 6 soil: dry, bare earth (the valley, under buildings)
	Color("#93765a"),  # 7 path: packed, trodden earth
])
const BIOME_SOIL := 6
const BIOME_PATH := 7

## Circles (x, z, radius) where baked props are not placed: village clearings.
var _clearings: Array[Vector3] = []


func _ready() -> void:
	_load_data()
	_apply_villages()
	Game.world = self
	_build_terrain()
	_build_water()
	_build_props()
	_build_lighting()
	_build_border()
	print("World built: %d props" % _prop_count)


func _process(delta: float) -> void:
	if water_material == null:
		return
	_uv_scroll += Vector2(0.008, 0.005) * delta
	water_material.uv1_offset = Vector3(_uv_scroll.x, _uv_scroll.y, 0.0)


# --- data --------------------------------------------------------------------

func _load_data() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_DIR + "meta.json"))
	if typeof(parsed) == TYPE_DICTIONARY:
		meta = parsed
	half = float(meta.get("half", 600))
	step = float(meta.get("step", 2))
	size = int(meta.get("size", 601))
	water_level = float(meta.get("water", -1.2))
	places = meta.get("places", {})
	heights = FileAccess.get_file_as_bytes(DATA_DIR + "height.bin").to_float32_array()
	biome_data = FileAccess.get_file_as_bytes(DATA_DIR + "biome.bin")


func _h(i: int, j: int) -> float:
	i = clampi(i, 0, size - 1)
	j = clampi(j, 0, size - 1)
	return heights[j * size + i]


## Bilinear sample of the height grid, clamped to the edge of the map.
func height_at(x: float, z: float) -> float:
	if heights.is_empty():
		return 0.0
	var fx := clampf((x + half) / step, 0.0, float(size - 1))
	var fz := clampf((z + half) / step, 0.0, float(size - 1))
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	var h00 := _h(ix, iz)
	var h10 := _h(ix + 1, iz)
	var h01 := _h(ix, iz + 1)
	var h11 := _h(ix + 1, iz + 1)
	var top := lerpf(h00, h10, tx)
	var bottom := lerpf(h01, h11, tx)
	return lerpf(top, bottom, tz)


## Smooth normal from neighbouring grid heights (central differences), so the
## normals match across chunk borders.
func _normal(i: int, j: int) -> Vector3:
	var dx := (_h(i + 1, j) - _h(i - 1, j)) / (2.0 * step)
	var dz := (_h(i, j + 1) - _h(i, j - 1)) / (2.0 * step)
	return Vector3(-dx, 1.0, -dz).normalized()


func _biome(i: int, j: int) -> int:
	i = clampi(i, 0, size - 1)
	j = clampi(j, 0, size - 1)
	var idx := j * size + i
	if idx < 0 or idx >= biome_data.size():
		return 2
	return biome_data[idx]


func _vertex_color(i: int, j: int, normal: Vector3) -> Color:
	var b := clampi(_biome(i, j), 0, _biome_colors.size() - 1)
	var col: Color = _biome_colors[b]
	var slope := 1.0 - normal.y
	if b == 2 or b == 3:
		var t := clampf((slope - 0.18) / 0.35, 0.0, 0.85)
		col = col.lerp(_biome_colors[4], t)
	# Slight deterministic tint so large patches do not look flat.
	var h := float(((i * 73856093) ^ (j * 19349663)) & 0xffff) / 65535.0
	var v := 0.94 + h * 0.12
	col = Color(col.r * v, col.g * v, col.b * v)
	return col.srgb_to_linear()


# --- terrain -----------------------------------------------------------------

var _chunks: Array[MeshInstance3D] = []


func _build_terrain() -> void:
	var root := Node3D.new()
	root.name = "Terrain"
	add_child(root)

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.95
	mat.metallic = 0.0

	var chunks := int(ceil(float(size - 1) / float(CHUNK)))
	for cz in chunks:
		for cx in chunks:
			var i0 := cx * CHUNK
			var j0 := cz * CHUNK
			var i1 := mini(i0 + CHUNK, size - 1)
			var j1 := mini(j0 + CHUNK, size - 1)
			var mi := MeshInstance3D.new()
			mi.name = "Chunk_%d_%d" % [cx, cz]
			mi.mesh = _build_chunk(i0, j0, i1, j1)
			mi.material_override = mat
			mi.set_meta("cells", Rect2i(i0, j0, i1 - i0, j1 - j0))
			_chunks.append(mi)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # terrain only receives
			mi.visibility_range_end = 700.0
			root.add_child(mi)

	_build_terrain_collision()


func _build_chunk(i0: int, j0: int, i1: int, j1: int) -> ArrayMesh:
	var cols := i1 - i0 + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var n := _normal(i, j)
			st.set_normal(n)
			st.set_color(_vertex_color(i, j, n))
			st.set_uv(Vector2(float(i), float(j)) / 8.0)
			st.add_vertex(Vector3(-half + i * step, _h(i, j), -half + j * step))
	for j in range(j0, j1):
		for i in range(i0, i1):
			var a := (j - j0) * cols + (i - i0)
			var b := a + 1
			var c := a + cols
			var d := c + 1
			st.add_index(a)
			st.add_index(b)
			st.add_index(c)
			st.add_index(b)
			st.add_index(d)
			st.add_index(c)
	return st.commit()


func _build_terrain_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	body.collision_layer = 1
	body.collision_mask = 0

	var hm := HeightMapShape3D.new()
	hm.map_width = size
	hm.map_depth = size
	hm.map_data = heights

	var shape := CollisionShape3D.new()
	shape.name = "TerrainShape"
	shape.shape = hm
	# HeightMapShape3D is centred on its origin and covers (N-1) cells.
	shape.scale = Vector3(step, 1.0, step)
	body.add_child(shape)
	add_child(body)


# --- water -------------------------------------------------------------------

func _build_water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(WATER_SIZE, WATER_SIZE)

	water_material = StandardMaterial3D.new()
	var tint := Color("#3d8fb8")
	tint.a = 0.75
	water_material.albedo_color = tint
	water_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_material.roughness = 0.15
	water_material.metallic = 0.1
	water_material.uv1_scale = Vector3(60.0, 60.0, 1.0)
	var normals := load(WATER_PATH) as Texture2D
	if normals != null:
		water_material.normal_enabled = true
		water_material.normal_texture = normals

	var mi := MeshInstance3D.new()
	mi.name = "Water"
	mi.mesh = plane
	mi.material_override = water_material
	mi.position = Vector3(0.0, water_level, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# --- props -------------------------------------------------------------------

func _build_props() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_bytes(DATA_DIR + "props.json").get_string_from_utf8())
	if typeof(data) != TYPE_DICTIONARY:
		return
	var models: Array = data.get("models", [])
	var solid: Array = data.get("solid", [])
	var items: Array = data.get("items", [])
	_prop_models = models
	_prop_items = items
	_prop_refs.clear()
	_hidden_props.clear()

	# Each group entry carries the original item index so props keep a stable
	# runtime id (their position in props.json "items").
	var groups := {}
	for idx in items.size():
		var item = items[idx]
		if typeof(item) != TYPE_ARRAY or item.size() < 6:
			continue
		var m := int(item[0])
		if m < 0 or m >= models.size():
			continue
		if _in_clearing(float(item[1]), float(item[3])):
			continue
		if not groups.has(m):
			groups[m] = []
		groups[m].append([item, idx])

	var props_root := Node3D.new()
	props_root.name = "Props"
	add_child(props_root)
	_props_root = props_root
	var collision_root := Node3D.new()
	collision_root.name = "PropCollision"
	add_child(collision_root)
	var cells := {}

	for m in groups:
		var model_name := String(models[m])
		_build_model_props(model_name, groups[m], solid.has(model_name), props_root, collision_root, cells)


func set_draw_distance(distance: float) -> void:
	_draw_scale = clampf(distance / 700.0, 0.3, 1.5)
	if _props_root == null:
		return
	for child in _props_root.get_children():
		var gi := child as GeometryInstance3D
		if gi == null or not gi.has_meta("base_range"):
			continue
		gi.visibility_range_end = float(gi.get_meta("base_range")) * _draw_scale


func _build_model_props(model_name: String, entries: Array, is_solid: bool, props_root: Node3D, collision_root: Node3D, cells: Dictionary) -> void:
	var path := MODEL_DIR + model_name + ".gltf"
	if not ResourceLoader.exists(path):
		return
	var packed := load(path) as PackedScene
	if packed == null:
		return

	var template := packed.instantiate()
	var mesh_nodes := template.find_children("*", "MeshInstance3D", true, false)

	var transforms: Array[Transform3D] = []
	var prop_indices: Array[int] = []
	for entry in entries:
		var item: Array = entry[0]
		var idx: int = entry[1]
		var basis := Basis(Vector3.UP, float(item[4])).scaled(Vector3.ONE * float(item[5]))
		transforms.append(Transform3D(basis, Vector3(float(item[1]), float(item[2]), float(item[3]))))
		prop_indices.append(idx)
		_prop_refs[idx] = {"mm": [], "shape": null, "transforms": []}

	# Buckets store indices into `transforms`, so the original prop index stays
	# attached to every multimesh instance.
	var buckets: Dictionary = {}
	for k in transforms.size():
		var origin: Vector3 = transforms[k].origin
		var key := Vector2i(floori(origin.x / PROP_CELL), floori(origin.z / PROP_CELL))
		if not buckets.has(key):
			var fresh: Array[int] = []
			buckets[key] = fresh
		var bucket: Array[int] = buckets[key]
		bucket.append(k)

	var base_range: float = RANGE_TREE if _is_tree(model_name) else (RANGE_ROCK if model_name.begins_with("Rock") else RANGE_SMALL)
	var hides_shadows := base_range == RANGE_SMALL

	for node in mesh_nodes:
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var rel := _relative_transform(mi, template)
		var mesh: Mesh = mi.mesh

		for key in buckets:
			var bucket: Array[int] = buckets[key]

			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = bucket.size()
			for k in bucket.size():
				var prop_k: int = bucket[k]
				var inst_xform: Transform3D = transforms[prop_k] * rel
				mm.set_instance_transform(k, inst_xform)
				var refs: Dictionary = _prop_refs[prop_indices[prop_k]]
				refs["mm"].append([mm, k])
				refs["transforms"].append(inst_xform)

			var mmi := MultiMeshInstance3D.new()
			mmi.name = "%s_%s_%d_%d" % [model_name, mi.name, key.x, key.y]
			mmi.multimesh = mm
			mmi.set_meta("base_range", base_range)
			mmi.visibility_range_end = base_range * _draw_scale
			if hides_shadows:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			props_root.add_child(mmi)

	if is_solid:
		var bounds := AABB()
		var has_bounds := false
		for node in mesh_nodes:
			var mi := node as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			var box: AABB = _relative_transform(mi, template) * mi.mesh.get_aabb()
			if has_bounds:
				bounds = bounds.merge(box)
			else:
				bounds = box
				has_bounds = true
		if has_bounds:
			_add_prop_collision(model_name, bounds, entries, collision_root, cells)

	_prop_count += transforms.size()
	template.free()


## Transform of `node` relative to `root`, without relying on global_transform
## (the template is instantiated off-tree).
func _relative_transform(node: Node3D, root: Node3D) -> Transform3D:
	var t := node.transform
	var p := node.get_parent()
	while p != null and p != root:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


func _is_tree(model_name: String) -> bool:
	return model_name.contains("Tree") or model_name.contains("Pine")


func _add_prop_collision(model_name: String, bounds: AABB, entries: Array, root: Node3D, cells: Dictionary) -> void:
	var tree := _is_tree(model_name)
	if not tree and not model_name.begins_with("Rock"):
		return

	var radius := clampf(0.12 * maxf(bounds.size.x, bounds.size.z), 0.25, 0.8)
	var trunk_height := bounds.size.y * 0.6
	var box_size := bounds.size * 0.85

	for entry in entries:
		var item: Array = entry[0]
		var idx: int = entry[1]
		var pos := Vector3(float(item[1]), float(item[2]), float(item[3]))
		var rot := float(item[4])
		var s := float(item[5])
		var basis := Basis(Vector3.UP, rot)

		var node := CollisionShape3D.new()
		if tree:
			var cyl := CylinderShape3D.new()
			cyl.radius = radius * s
			cyl.height = trunk_height * s
			node.shape = cyl
			node.transform = Transform3D(basis, pos + Vector3(0.0, cyl.height * 0.5, 0.0))
		else:
			var box := BoxShape3D.new()
			box.size = box_size * s
			node.shape = box
			node.transform = Transform3D(basis, pos + basis * (bounds.get_center() * s))

		var key := Vector2i(floori(pos.x / COLLISION_CELL), floori(pos.z / COLLISION_CELL))
		var body: StaticBody3D = cells.get(key)
		if body == null:
			body = StaticBody3D.new()
			body.name = "Props_%d_%d" % [key.x, key.y]
			body.collision_layer = 1
			body.collision_mask = 0
			root.add_child(body)
			cells[key] = body
		body.add_child(node)

		var refs = _prop_refs.get(idx)
		if typeof(refs) == TYPE_DICTIONARY:
			refs["shape"] = node


# --- prop visibility ---------------------------------------------------------

## Hide or restore a single baked prop without rebuilding the world. Hidden props
## keep their multimesh slots but collapse them to zero scale and disable their
## collision shape, so batched draws stay intact.
func set_prop_hidden(index: int, hidden: bool) -> void:
	var refs = _prop_refs.get(index)
	if typeof(refs) != TYPE_DICTIONARY:
		return
	if hidden:
		if _hidden_props.has(index):
			return
		var mms: Array = refs["mm"]
		var xforms: Array = refs["transforms"]
		for k in mms.size():
			var mm: MultiMesh = mms[k][0]
			var inst: int = mms[k][1]
			var origin: Vector3 = (xforms[k] as Transform3D).origin
			mm.set_instance_transform(inst, Transform3D(Basis().scaled(Vector3.ZERO), origin))
		var shape = refs["shape"]
		if shape is CollisionShape3D:
			(shape as CollisionShape3D).disabled = true
		_hidden_props[index] = true
	else:
		if not _hidden_props.has(index):
			return
		var mms: Array = refs["mm"]
		var xforms: Array = refs["transforms"]
		for k in mms.size():
			var mm: MultiMesh = mms[k][0]
			var inst: int = mms[k][1]
			mm.set_instance_transform(inst, xforms[k])
		var shape = refs["shape"]
		if shape is CollisionShape3D:
			(shape as CollisionShape3D).disabled = false
		_hidden_props.erase(index)


func is_prop_hidden(index: int) -> bool:
	return _hidden_props.has(index)


## Metadata of a baked prop by its index (position in props.json "items").
func prop_info(index: int) -> Dictionary:
	if index < 0 or index >= _prop_items.size():
		return {}
	var item = _prop_items[index]
	if typeof(item) != TYPE_ARRAY or item.size() < 6:
		return {}
	var m := int(item[0])
	var model_name := ""
	if m >= 0 and m < _prop_models.size():
		model_name = String(_prop_models[m])
	return {
		"model": model_name,
		"pos": Vector3(float(item[1]), float(item[2]), float(item[3])),
		"rot": float(item[4]),
		"scale": float(item[5]),
	}


# --- lighting ----------------------------------------------------------------

func _build_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	sun.light_energy = 1.05
	sun.light_color = Color("#fff1d8")
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#6fa8dc")
	sky_mat.sky_horizon_color = Color("#cfe3f0")
	sky_mat.ground_horizon_color = Color("#a9bfa0")
	sky_mat.ground_bottom_color = Color("#4d5a44")

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.9
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_light_color = Color("#cfe3f0")
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.3
	env.fog_aerial_perspective = 0.4

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)


# --- border ------------------------------------------------------------------

func _build_border() -> void:
	var d := half - BORDER_INSET
	var walls := [
		[Vector3(0.0, 100.0, d), Vector3(WATER_SIZE, 200.0, 10.0)],
		[Vector3(0.0, 100.0, -d), Vector3(WATER_SIZE, 200.0, 10.0)],
		[Vector3(d, 100.0, 0.0), Vector3(10.0, 200.0, WATER_SIZE)],
		[Vector3(-d, 100.0, 0.0), Vector3(10.0, 200.0, WATER_SIZE)],
	]
	for k in walls.size():
		var wall := StaticBody3D.new()
		wall.name = "Border_%d" % k
		wall.collision_layer = 1
		wall.collision_mask = 0
		wall.position = walls[k][0]

		var box := BoxShape3D.new()
		box.size = walls[k][1]
		var shape := CollisionShape3D.new()
		shape.shape = box
		wall.add_child(shape)
		add_child(wall)


# --- places ------------------------------------------------------------------

# --- villages and cleared ground ---------------------------------------------

## Village clearings from story.json "villages": flatten the ground, lay bare
## soil with a ragged edge, trodden paths, and keep baked trees/bushes out.
## Runs on the raw grids before terrain, collision and grass are built.
func _apply_villages() -> void:
	var villages: Dictionary = Data.raw.get("villages", {})
	for id in villages:
		var v: Dictionary = villages[id]
		var place = places.get(str(v.get("place", "")))
		if typeof(place) != TYPE_DICTIONARY:
			continue
		var at: Array = (place as Dictionary).get("at", [0, 0])
		var cx := float(at[0])
		var cz := float(at[1])
		var clear := float(v.get("clear", 40.0))
		var flat := float(v.get("flatten", clear * 0.75))
		var soil := float(v.get("soil", flat))
		_clearings.append(Vector3(cx, cz, clear))

		# Ground level: mean height across the village core.
		var sum := 0.0
		var n := 0
		for dz in range(-12, 13, 4):
			for dx in range(-12, 13, 4):
				sum += height_at(cx + dx, cz + dz)
				n += 1
		var level := sum / float(n)

		var paths: Array = v.get("paths", [])
		var r_cells := int(ceil((clear + 12.0) / step))
		var ci := int(round((cx + half) / step))
		var cj := int(round((cz + half) / step))
		for j in range(maxi(0, cj - r_cells), mini(size, cj + r_cells + 1)):
			for i in range(maxi(0, ci - r_cells), mini(size, ci + r_cells + 1)):
				var x := -half + i * step
				var z := -half + j * step
				var d := Vector2(x - cx, z - cz).length()
				var idx := j * size + i
				if d < clear:
					var t := smoothstep(flat, clear, d)
					heights[idx] = lerpf(level + _ground_noise(x, z) * 0.12, heights[idx], t)
				var ang := atan2(z - cz, x - cx)
				var edge := soil + sin(ang * 5.0 + 1.3) * 2.2 + sin(ang * 11.0) * 1.1 + (_ground_noise(x, z) - 0.5) * 3.0
				if d < edge and biome_data[idx] != 0:
					biome_data[idx] = BIOME_SOIL
				for path in paths:
					var a := deg_to_rad(float(path[0]))
					var length := float(path[1])
					var dir := Vector2(cos(a), sin(a))
					var rel := Vector2(x - cx, z - cz)
					var along := clampf(rel.dot(dir), 0.0, length)
					var off := (rel - dir * along).length()
					var width := 2.6 + sin(along * 0.35) * 0.5
					if along > 6.0 and off < width and biome_data[idx] != 0:
						biome_data[idx] = BIOME_PATH


## Cheap deterministic 0..1 value noise for ragged edges and ground relief.
func _ground_noise(x: float, z: float) -> float:
	return 0.5 + 0.25 * sin(x * 0.37 + z * 0.11) + 0.25 * sin(z * 0.29 - x * 0.17 + 1.7)


func _in_clearing(x: float, z: float) -> bool:
	for c in _clearings:
		if Vector2(x - c.x, z - c.y).length() < c.z:
			return true
	return false


## Bare the ground under something built at runtime (a colony building): soil
## inside `radius`, then rebuild the terrain chunks it touches.
func paint_soil(center: Vector3, radius: float) -> void:
	var r_cells := int(ceil((radius + 2.0) / step))
	var ci := int(round((center.x + half) / step))
	var cj := int(round((center.z + half) / step))
	var changed := false
	for j in range(maxi(0, cj - r_cells), mini(size, cj + r_cells + 1)):
		for i in range(maxi(0, ci - r_cells), mini(size, ci + r_cells + 1)):
			var x := -half + i * step
			var z := -half + j * step
			var ang := atan2(z - center.z, x - center.x)
			var edge := radius + sin(ang * 4.0 + center.x) * 0.6 + (_ground_noise(x, z) - 0.5) * 1.2
			var idx := j * size + i
			if Vector2(x - center.x, z - center.z).length() < edge \
					and biome_data[idx] != 0 and biome_data[idx] != BIOME_PATH:
				if biome_data[idx] != BIOME_SOIL:
					biome_data[idx] = BIOME_SOIL
					changed = true
	if not changed:
		return
	var touched := Rect2i(ci - r_cells, cj - r_cells, r_cells * 2 + 1, r_cells * 2 + 1)
	for mi in _chunks:
		var cells: Rect2i = mi.get_meta("cells")
		if cells.grow(1).intersects(touched):
			mi.mesh = _build_chunk(cells.position.x, cells.position.y, cells.end.x, cells.end.y)


## Why nothing can be planted at (x, z), or "" when the ground takes a tree:
## grass, forest floor or bare soil, above the water and not too steep.
func plant_ground(x: float, z: float) -> String:
	var i := int(round((x + half) / step))
	var j := int(round((z + half) / step))
	if i < 1 or j < 1 or i >= size - 1 or j >= size - 1:
		return "beyond the valley"
	if height_at(x, z) < water_level + 0.4:
		return "too wet to plant here"
	var b := _biome(i, j)
	match b:
		0, 1:
			return "nothing takes root in sand"
		4:
			return "bare rock: no soil to plant in"
		5:
			return "the ground is frozen"
		BIOME_PATH:
			return "the path is packed too hard"
	if _normal(i, j).y < 0.82:
		return "too steep to plant here"
	return ""


func place_position(key: String) -> Vector3:
	var place = places.get(key)
	if typeof(place) != TYPE_DICTIONARY:
		return Vector3.ZERO
	var at: Array = place.get("at", [])
	if at.size() < 2:
		return Vector3.ZERO
	var x := float(at[0])
	var z := float(at[1])
	return Vector3(x, height_at(x, z), z)
