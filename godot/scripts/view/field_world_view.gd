class_name FieldWorldView
extends Node3D

## Draws the sim's fields: one generated tile model per 2 x 2 m tile chosen by
## its state (tilled, sprout, young, ripe, wilted, dead), batched per model
## with AssetBatches. Corner stakes mark the field edge, a small red tag marks
## pests, and a label near the camera sums the field up.
##
## The lens (L) overlays every tile with its moisture or fertility. Read-only.

const SYNC_INTERVAL := 1.5
const LABEL_RANGE := 24.0
const TILE := 2.0
const LIFT := 0.02

const MODELS := {
	"tilled": "field_tilled",
	"sown": "field_sprout",
	"young": "field_grain_young",
	"ripe": "field_grain_ripe",
	"wilted": "field_grain_wilted",
	"dead": "field_dead",
}
const LENSES := ["off", "moisture", "fertility"]
const DRY := Color("#b58a3c")
const WET := Color("#2f8f9d")
const POOR := Color("#6e6a63")
const RICH := Color("#5f9a3a")
const IRRIGATED := Color("#46c8e8")

static var lens := "off"

var _batches: AssetBatches
var _overlay: MultiMeshInstance3D
var _stakes: MultiMeshInstance3D
var _pests: MultiMeshInstance3D
var _labels: Dictionary = {}     ## field id -> Label3D
var _legend: Label
var _sigs: Dictionary = {}
var _dirty := true
var _timer := 0.0


func _ready() -> void:
	_batches = AssetBatches.new(self)
	_overlay = _make_mm("LensOverlay", _quad_mesh(), true)
	_stakes = _make_mm("FieldStakes", _box_mesh(Vector3(0.08, 0.6, 0.08), Color("#8a5a34")), false)
	_pests = _make_mm("PestTags", _box_mesh(Vector3(0.25, 0.25, 0.25), Color("#a8452f"), true), false)
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_legend = Label.new()
	_legend.anchor_left = 0.5
	_legend.anchor_right = 0.5
	_legend.anchor_top = 1.0
	_legend.anchor_bottom = 1.0
	_legend.offset_top = -64.0
	_legend.offset_left = -260.0
	_legend.offset_right = 260.0
	_legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_legend.add_theme_font_size_override("font_size", 15)
	_legend.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_legend.add_theme_constant_override("outline_size", 4)
	_legend.visible = false
	layer.add_child(_legend)
	if not Sim.sim_event.is_connected(_on_event):
		Sim.sim_event.connect(_on_event)


func _exit_tree() -> void:
	if Sim.sim_event.is_connected(_on_event):
		Sim.sim_event.disconnect(_on_event)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("lens"):
		cycle_lens()
		get_viewport().set_input_as_handled()


func cycle_lens() -> void:
	lens = LENSES[(LENSES.find(lens) + 1) % LENSES.size()]
	_sigs.erase("overlay")
	_dirty = true


func _on_event(event: Dictionary) -> void:
	var type := str(event.get("type", ""))
	if type.begins_with("field_") or type.begins_with("tile_") or type in ["harvested", "pest_outbreak", "pest_spread"]:
		_dirty = true


func _process(delta: float) -> void:
	_timer += delta
	if _dirty or _timer >= SYNC_INTERVAL:
		sync()
		_dirty = false
		_timer = 0.0
	_update_labels()


## Visual model for a tile, or "" for wild ground (left as grass).
static func model_for(t: Dictionary) -> String:
	var state := str(t.get("state", "wild"))
	var health := float(t.get("health", 100.0))
	var moist := float(t.get("moist", 40.0))
	match state:
		"tilled":
			return MODELS["tilled"]
		"dead":
			return MODELS["dead"]
		"sown":
			return MODELS["sown"]
		"growing", "ripe":
			if health < 50.0 and moist < 20.0:
				return MODELS["wilted"]
			return MODELS["ripe"] if state == "ripe" else MODELS["young"]
	return ""


func tile_count(model: String) -> int:
	return _batches.count(model) if _batches != null else 0


func sync() -> void:
	if Sim.world == null:
		_batches.clear()
		return
	var pending := {}
	var sigs := {}
	var overlay_x: Array = []
	var overlay_c: Array = []
	var stakes: Array = []
	var pests: Array = []
	var clear: Array = []
	var fields := Sim.world.store("fields")
	var keys: Array = fields.keys()
	keys.sort()
	for key in keys:
		var field: Dictionary = fields[key]
		var tiles: Array = field.get("tiles", [])
		var yaw := deg_to_rad(float(field.get("rot", 0.0)))
		for index in tiles.size():
			var t: Dictionary = tiles[index]
			var p := FarmSystem.tile_pos(field, index)
			var origin := Vector3(p.x, Game.height_at(p.x, p.z) + LIFT, p.z)
			var model := model_for(t)
			if model != "":
				# Young grain grows taller with growth; others are full size.
				var basis := Basis(Vector3.UP, yaw)
				if model == MODELS["young"]:
					basis = basis.scaled(Vector3(1.0, 0.45 + 0.55 * clampf(float(t.get("growth", 0.5)), 0.0, 1.0), 1.0))
				if not pending.has(model):
					pending[model] = []
					sigs[model] = []
				(pending[model] as Array).append(Transform3D(basis, origin))
				(sigs[model] as Array).append([int(key), index, int(float(t.get("growth", 0.0)) * 10.0)])
			if bool(t.get("pest", false)):
				pests.append(Transform3D(Basis(), origin + Vector3(0.0, 1.1, 0.0)))
			if lens != "off":
				overlay_x.append(Transform3D(Basis(Vector3.UP, yaw), origin + Vector3(0.0, 0.12, 0.0)))
				overlay_c.append(lens_color(t))
		var half := FarmSystem.half_extents(field)
		var c := Items.vec(field.get("pos", []))
		clear.append(Rect2(c.x - half.x, c.z - half.y, half.x * 2.0, half.y * 2.0))
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var x: float = c.x + corner.x * half.x
			var z: float = c.z + corner.y * half.y
			stakes.append(Transform3D(Basis(), Vector3(x, Game.height_at(x, z) + 0.3, z)))
		_ensure_label(int(key), field)
	for asset in MODELS.values():
		_batches.set_instances(str(asset), pending.get(asset, []), sigs.get(asset, []))
	_clear_grass(clear + ChannelWorldView.clear_rects)
	_fill(_stakes, stakes, [])
	_fill(_pests, pests, [])
	_fill(_overlay, overlay_x, overlay_c)
	for field_id in _labels.keys():
		if not fields.has(field_id):
			(_labels[field_id] as Label3D).queue_free()
			_labels.erase(field_id)
	_legend.visible = lens != "off"
	_legend.text = "Lens: moisture  (ochre dry → teal wet, bright = irrigated)   L to cycle" if lens == "moisture" \
		else "Lens: fertility  (grey poor → green rich)   L to cycle"


## Fields are worked soil: no grass grows on them.
func _clear_grass(rects: Array) -> void:
	if _sigs.get("grass", []) == rects:
		return
	_sigs["grass"] = rects.duplicate()
	var grass := get_tree().root.find_child("Grass", true, false) if is_inside_tree() else null
	if grass != null and grass.has_method("set_clear_rects"):
		grass.set_clear_rects(rects)


static func lens_color(t: Dictionary) -> Color:
	var col: Color
	if lens == "moisture":
		col = DRY.lerp(WET, clampf(float(t.get("moist", 0.0)) / 100.0, 0.0, 1.0))
		if bool(t.get("irrigated", false)):
			col = col.lerp(IRRIGATED, 0.5)
	else:
		col = POOR.lerp(RICH, clampf((float(t.get("fert", 0.0)) - 20.0) / 70.0, 0.0, 1.0))
	col.a = 0.55
	return col


func _ensure_label(field_id: int, field: Dictionary) -> void:
	var label := _labels.get(field_id) as Label3D
	if label == null:
		label = Label3D.new()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 48
		label.pixel_size = 0.008
		label.outline_size = 8
		label.no_depth_test = true
		add_child(label)
		_labels[field_id] = label
	var c := Items.vec(field.get("pos", []))
	label.position = Vector3(c.x, Game.height_at(c.x, c.z) + 2.2, c.z)
	label.text = summary(field)


## "Field — 6 growing · 2 ripe · dry!" style summary of a field.
static func summary(field: Dictionary) -> String:
	var counts := {}
	var thirsty := 0
	var pests := 0
	for t in field.get("tiles", []):
		var s := str((t as Dictionary).get("state", "wild"))
		counts[s] = int(counts.get(s, 0)) + 1
		if s in ["sown", "growing", "ripe"] and float((t as Dictionary).get("moist", 40.0)) < FarmSystem.WATER_BELOW:
			thirsty += 1
		if bool((t as Dictionary).get("pest", false)):
			pests += 1
	var parts: Array[String] = []
	for s in ["wild", "tilled", "sown", "growing", "ripe", "dead"]:
		if counts.has(s):
			parts.append("%d %s" % [int(counts[s]), s])
	var line := "Grain field — " + " · ".join(parts)
	if float(field.get("irrigated", 0.0)) > 0.0:
		line += "\nirrigated by channel"
	elif thirsty > 0:
		line += "\n%d tiles need water" % thirsty
	if pests > 0:
		line += "\nrootworm on %d tiles" % pests
	return line


func _update_labels() -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	for field_id in _labels:
		var label: Label3D = _labels[field_id]
		label.visible = camera != null and camera.global_position.distance_to(label.global_position) < LABEL_RANGE


# --- multimesh helpers -------------------------------------------------------------

func _make_mm(node_name: String, mesh: Mesh, colors: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	mm.instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = mm
	node.custom_aabb = AssetBatches.EMPTY_AABB
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(node)
	return node


func _fill(node: MultiMeshInstance3D, xforms: Array, colors: Array) -> void:
	var sig := [xforms.size(), xforms.hash(), colors.hash()]
	if _sigs.get(node.name, []) == sig:
		return
	_sigs[node.name] = sig
	var mm := node.multimesh
	mm.instance_count = xforms.size()
	var bounds := AssetBatches.EMPTY_AABB
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
		var box: AABB = (xforms[i] as Transform3D) * mm.mesh.get_aabb()
		bounds = box if i == 0 else bounds.merge(box)
	node.custom_aabb = bounds.grow(0.5)


static func _quad_mesh() -> Mesh:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(TILE * 0.94, TILE * 0.94)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material = mat
	return mesh


static func _box_mesh(size: Vector3, color: Color, unshaded := false) -> Mesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	return mesh
