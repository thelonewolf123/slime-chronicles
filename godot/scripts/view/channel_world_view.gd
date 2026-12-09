class_name ChannelWorldView
extends Node3D

## Draws the sim's channels (line sites, M6): 1 m generated sections tiled
## along each staked line by stage (stakes → trench → lined), water ribbons
## where a channel flows, a headgate at an intake, the spring pool at the brook
## intake, and a status label near the camera. Batched with AssetBatches;
## read-only.

const SYNC_INTERVAL := 1.0
const LABEL_RANGE := 22.0
const SECTION := 1.0
const LIFT := 0.01
const CLEAR_CHUNK := 3.0
const CLEAR_PAD := 0.9
const ASSETS := ["channel_stakes", "channel_trench", "channel_lined", "channel_water", "headgate", "spring_pool"]

## Grass-free rects along channels; FieldWorldView merges them into its own.
static var clear_rects: Array = []

var _batches: AssetBatches
var _labels: Dictionary = {}     ## site id -> Label3D
var _dirty := true
var _timer := 0.0


func _ready() -> void:
	_batches = AssetBatches.new(self)
	if not Sim.sim_event.is_connected(_on_event):
		Sim.sim_event.connect(_on_event)


func _exit_tree() -> void:
	if Sim.sim_event.is_connected(_on_event):
		Sim.sim_event.disconnect(_on_event)


func _on_event(event: Dictionary) -> void:
	var type := str(event.get("type", ""))
	if type.begins_with("site_") or type.begins_with("experiment_") or type in ["building_built", "channel_flow"]:
		_dirty = true


func _process(delta: float) -> void:
	_timer += delta
	if _dirty or _timer >= SYNC_INTERVAL:
		sync()
		_dirty = false
		_timer = 0.0
	_update_labels()


## Number of drawn instances of a section asset (tests).
func count(asset_id: String) -> int:
	return _batches.count(asset_id) if _batches != null else 0


## The section model a line site shows now.
static func section_for(site: Dictionary) -> String:
	var design := Defs.design(str(site.get("design", "")))
	var models: Array = design.get("model_stages", [])
	if models.is_empty():
		return "channel_lined"
	if str(site.get("state", "")) == "complete":
		return str(models[models.size() - 1])
	return str(models[clampi(int(site.get("stage", 0)), 0, models.size() - 1)])


func sync() -> void:
	if Sim.world == null:
		_batches.clear()
		return
	var pending := {}
	var sigs := {}
	for asset in ASSETS:
		pending[asset] = []
		sigs[asset] = []
	var rects: Array = []
	var seen := {}
	var sites := Sim.world.store("sites")
	var keys: Array = sites.keys()
	keys.sort()
	for key in keys:
		var site: Dictionary = sites[key]
		if not IrrigationSystem.is_line(site):
			continue
		var site_id := int(key)
		seen[site_id] = true
		var e := IrrigationSystem.ends(site)
		var a: Vector3 = e[0]
		var b: Vector3 = e[1]
		var d := Vector3(b.x - a.x, 0.0, b.z - a.z)
		var length := maxf(0.5, d.length())
		var dir := d / length
		# Godot's +Y rotation takes local +X to (cos, 0, -sin).
		var yaw := atan2(-dir.z, dir.x)
		var n := maxi(1, int(ceil(length / SECTION)))
		var section := section_for(site)
		var complete := str(site.get("state", "")) == "complete"
		var flowing := complete and float(site.get("flow", 0.0)) > 0.0
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(length / float(n), 1.0, 1.0))
		for i in n:
			var p := a.lerp(b, (float(i) + 0.5) / float(n))
			var at := Vector3(p.x, Game.height_at(p.x, p.z) + LIFT, p.z)
			(pending[section] as Array).append(Transform3D(basis, at))
			(sigs[section] as Array).append([site_id, i])
			if flowing:
				(pending["channel_water"] as Array).append(Transform3D(basis, at))
				(sigs["channel_water"] as Array).append([site_id, i])
		var design := Defs.design(str(site.get("design", "")))
		if bool(design.get("intake", false)) and (complete or int(site.get("stage", 0)) >= 2):
			var g := a + dir * 0.4
			(pending["headgate"] as Array).append(Transform3D(Basis(Vector3.UP, yaw), Vector3(g.x, Game.height_at(g.x, g.z), g.z)))
			(sigs["headgate"] as Array).append([site_id])
		if section != "channel_stakes":
			var chunks := maxi(1, int(ceil(length / CLEAR_CHUNK)))
			for i in chunks:
				var p0 := a.lerp(b, float(i) / float(chunks))
				var p1 := a.lerp(b, float(i + 1) / float(chunks))
				rects.append(Rect2(minf(p0.x, p1.x) - CLEAR_PAD, minf(p0.z, p1.z) - CLEAR_PAD,
					absf(p1.x - p0.x) + CLEAR_PAD * 2.0, absf(p1.z - p0.z) + CLEAR_PAD * 2.0))
		_ensure_label(site_id, site, a.lerp(b, 0.5))
	var river: Dictionary = Sim.world.flags.get("river", {})
	if float(river.get("flow", 0.0)) > 0.0:
		var r := Items.vec(river.get("pos", []))
		(pending["spring_pool"] as Array).append(Transform3D(Basis(), Vector3(r.x, Game.height_at(r.x, r.z) + 0.02, r.z)))
		(sigs["spring_pool"] as Array).append([snappedf(r.x, 0.1), snappedf(r.z, 0.1)])
		rects.append(Rect2(r.x - 1.6, r.z - 1.6, 3.2, 3.2))
	for asset in ASSETS:
		_batches.set_instances(str(asset), pending[asset], sigs[asset])
	clear_rects = rects
	for site_id in _labels.keys():
		if not seen.has(site_id):
			(_labels[site_id] as Label3D).queue_free()
			_labels.erase(site_id)


func _ensure_label(site_id: int, site: Dictionary, mid: Vector3) -> void:
	var label := _labels.get(site_id) as Label3D
	if label == null:
		label = Label3D.new()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 44
		label.pixel_size = 0.008
		label.outline_size = 10
		label.no_depth_test = true
		add_child(label)
		_labels[site_id] = label
	label.position = Vector3(mid.x, Game.height_at(mid.x, mid.z) + 1.6, mid.z)
	label.text = status_text(site_id, site)


static func status_text(site_id: int, site: Dictionary) -> String:
	var design := Defs.design(str(site.get("design", "")))
	var name := str(design.get("name", "Channel"))
	if str(site.get("state", "")) == "complete":
		var flow := float(site.get("flow", 0.0))
		if flow > 0.0:
			return "%s · water flowing" % name
		if str(design.get("experiment", "")) != "" and not bool(site.get("works", false)):
			return "%s · being judged" % name
		return "%s · dry" % name
	var stages: Array = design.get("stages", [])
	var stage := clampi(int(site.get("stage", 0)), 0, maxi(0, stages.size() - 1))
	var stage_name := str((stages[stage] as Dictionary).get("name", "")) if not stages.is_empty() else ""
	var needs := ConstructionSystem.site_needs(Sim.world, site_id)
	if not needs.is_empty():
		var parts: Array = []
		for k in needs:
			parts.append("%d %s" % [int(needs[k]), str((Defs.items.get(str(k), {}) as Dictionary).get("name", k)).to_lower()])
		return "%s · %s · needs %s" % [name, stage_name, ", ".join(parts)]
	return "%s · %s" % [name, stage_name]


func _update_labels() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	for site_id in _labels:
		var label: Label3D = _labels[site_id]
		label.visible = cam != null and cam.global_position.distance_to(label.global_position) <= LABEL_RANGE
