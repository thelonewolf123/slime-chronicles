class_name IrrigationSystem
extends SimSystem

## M6 water network (docs/specs/m6-engineering.md §4). Hourly: work out which
## finished channels carry water from the brook intake, then keep every field
## a flowing channel ends beside moist.
##
## flags.river = {pos, flow}: the intake on the running brook. M10 ties flow to
## the Ossuant outcome; until then founding finds the brook and sets flow 1.

const DT := 450
const INTAKE_REACH := 4.0
const JOIN_REACH := 2.5
const FEED_REACH := 3.0
const UPHILL_SLACK := 0.2
const FIELDS_PER_FLOW := 4.0
const FLOOR_BASE := 50.0
const FLOOR_GAIN := 35.0
const RIVER_MIN_DIST := 30.0
const RIVER_MAX_DIST := 140.0
const RIVER_MIN_RISE := 3.0


func _init() -> void:
	id = "irrigation"
	cadence = DT


func register_commands(registry: CommandRegistry) -> void:
	registry.register("set_river", _validate_set_river, _apply_set_river)


func _validate_set_river(_world: SimWorld, cmd: SimCommand) -> String:
	if cmd.actor > 0:
		return "set_river is a system command"
	if Items.vec(cmd.args.get("pos", [])) == Vector3.ZERO and not cmd.args.has("flow"):
		return "set_river needs pos or flow"
	return ""


func _apply_set_river(world: SimWorld, cmd: SimCommand) -> void:
	var river: Dictionary = world.flags.get("river", {})
	if cmd.args.has("pos"):
		var pos := Items.vec(cmd.args.get("pos", []))
		pos.y = WeatherSystem.ground_height(pos) if not is_nan(WeatherSystem.ground_height(pos)) else pos.y
		river["pos"] = Items.arr(pos)
	if cmd.args.has("flow"):
		river["flow"] = clampf(float(cmd.args.get("flow", 1.0)), 0.0, 1.0)
	elif not river.has("flow"):
		river["flow"] = 1.0
	world.flags["river"] = river
	update(world)


func tick(world: SimWorld) -> void:
	update(world)


## Find the brook intake upslope of the camp (founding). Deterministic scan.
static func locate_river(world: SimWorld, camp: Vector3) -> void:
	if world.flags.has("river"):
		return
	var nav := SimNav.shared()
	var camp_h := WeatherSystem.ground_height(camp)
	if nav.size <= 0 or is_nan(camp_h):
		push_warning("IrrigationSystem: no height data; no brook intake")
		return
	var centre := nav.cell_of(camp)
	var r := int(ceil(RIVER_MAX_DIST / nav.step))
	var best := Vector3.ZERO
	var best_d := INF
	for j in range(centre.y - r, centre.y + r + 1):
		for i in range(centre.x - r, centre.x + r + 1):
			var p := nav.world_of(Vector2i(i, j))
			var d := Vector2(p.x - camp.x, p.z - camp.z).length()
			if d < RIVER_MIN_DIST or d > RIVER_MAX_DIST or d >= best_d:
				continue
			if not nav.is_walkable(p):
				continue
			var h := WeatherSystem.ground_height(p)
			if h < camp_h + RIVER_MIN_RISE:
				continue
			best = p
			best.y = h
			best_d = d
	if best_d == INF:
		push_warning("IrrigationSystem: no brook intake above the camp")
		return
	world.flags["river"] = {"pos": Items.arr(best), "flow": 1.0}


static func river_pos(world: SimWorld) -> Variant:
	var river: Dictionary = world.flags.get("river", {})
	if river.is_empty():
		return null
	return Items.vec(river.get("pos", []))


static func river_flow(world: SimWorld) -> float:
	return float((world.flags.get("river", {}) as Dictionary).get("flow", 0.0))


## [start, end] of a line site (from its stored ends, else its footprint).
static func ends(site: Dictionary) -> Array[Vector3]:
	var stored: Array = site.get("ends", [])
	if stored.size() == 2:
		return [Items.vec(stored[0]), Items.vec(stored[1])]
	var pos := Items.vec(site.get("pos", []))
	var fp: Array = site.get("footprint", [1.0, 1.0])
	var rot := float(site.get("rot", 0.0))
	var half := Vector3(cos(rot), 0.0, sin(rot)) * float(fp[0]) * 0.5
	return [pos - half, pos + half]


static func is_line(site: Dictionary) -> bool:
	return not (Defs.design(str(site.get("design", ""))).get("line", {}) as Dictionary).is_empty()


## Ids of finished line sites, ascending.
static func segments(world: SimWorld) -> Array[int]:
	var out: Array[int] = []
	var sites := world.store("sites")
	for key in sites:
		var site: Dictionary = sites[key]
		if str(site.get("state", "")) == "complete" and is_line(site):
			out.append(int(key))
	out.sort()
	return out


static func _uphill(site: Dictionary) -> bool:
	var e := ends(site)
	var h0 := WeatherSystem.ground_height(e[0])
	var h1 := WeatherSystem.ground_height(e[1])
	if is_nan(h0) or is_nan(h1):
		return false
	return h1 > h0 + UPHILL_SLACK


## {site_id: strength} for every segment that carries water.
static func flowing(world: SimWorld) -> Dictionary:
	var out: Dictionary = {}
	var flow := river_flow(world)
	var river: Variant = river_pos(world)
	if flow <= 0.0 or river == null:
		return out
	var sites := world.store("sites")
	var segs := segments(world)
	for site_id in segs:
		var site: Dictionary = sites[site_id]
		var design := Defs.design(str(site.get("design", "")))
		if not bool(design.get("intake", false)) or not bool(site.get("works", false)):
			continue
		if _flat(ends(site)[0], river) > INTAKE_REACH or _uphill(site):
			continue
		out[site_id] = flow * float(site.get("quality", 1.0))
	var changed := true
	while changed:
		changed = false
		for site_id in segs:
			if out.has(site_id):
				continue
			var site: Dictionary = sites[site_id]
			var design := Defs.design(str(site.get("design", "")))
			if bool(design.get("intake", false)) or _uphill(site):
				continue
			var start := ends(site)[0]
			for other in out.keys():
				var e := ends(sites[other])
				if _segment_dist(start, e[0], e[1]) <= JOIN_REACH:
					out[site_id] = minf(float(out[other]), float(site.get("quality", 1.0)))
					changed = true
					break
	return out


## The flowing segment whose line passes within JOIN_REACH of pos, or 0.
static func network_at(world: SimWorld, pos: Vector3) -> int:
	var sites := world.store("sites")
	var flows := flowing(world)
	var keys: Array = flows.keys()
	keys.sort()
	for site_id in keys:
		var e := ends(sites[site_id])
		if _segment_dist(pos, e[0], e[1]) <= JOIN_REACH:
			return int(site_id)
	return 0


## The nearest field within reach of pos (rect distance), or 0.
static func nearest_field(world: SimWorld, pos: Vector3, reach: float) -> int:
	var fields := world.store("fields")
	var keys: Array = fields.keys()
	keys.sort()
	var best := 0
	var best_d := INF
	for key in keys:
		var d := field_distance(fields[key], pos)
		if d <= reach and d < best_d:
			best = int(key)
			best_d = d
	return best


static func field_distance(field: Dictionary, pos: Vector3) -> float:
	var c := Items.vec(field.get("pos", []))
	var half := FarmSystem.half_extents(field)
	var dx := maxf(absf(pos.x - c.x) - half.x, 0.0)
	var dz := maxf(absf(pos.z - c.z) - half.y, 0.0)
	return Vector2(dx, dz).length()


## Recompute the network and water the fields it feeds.
static func update(world: SimWorld) -> void:
	var flows := flowing(world)
	var sites := world.store("sites")
	for site_id in segments(world):
		var strength := float(flows.get(site_id, 0.0))
		var site: Dictionary = sites[site_id]
		if absf(float(site.get("flow", 0.0)) - strength) > 0.0001:
			site["flow"] = snappedf(strength, 0.001)
			world.emit("channel_flow", {"site": site_id, "flow": site["flow"]})
	var fed: Dictionary = {}
	var keys: Array = flows.keys()
	keys.sort()
	for site_id in keys:
		var end := ends(sites[site_id])[1]
		var field_id := nearest_field(world, end, FEED_REACH)
		if field_id != 0:
			fed[field_id] = maxf(float(fed.get(field_id, 0.0)), float(flows[site_id]))
	var capacity := river_flow(world) * FIELDS_PER_FLOW
	var share := 1.0
	if fed.size() > 0 and float(fed.size()) > capacity:
		share = capacity / float(fed.size())
	var fields := world.store("fields")
	for key in fields:
		var field: Dictionary = fields[key]
		var strength := float(fed.get(int(key), 0.0)) * share
		field["irrigated"] = snappedf(strength, 0.001)
		var floor_moist := FLOOR_BASE + FLOOR_GAIN * strength
		for t in field.get("tiles", []):
			var tile: Dictionary = t
			if strength > 0.0:
				tile["irrigated"] = true
				tile["moist"] = snappedf(maxf(float(tile.get("moist", 0.0)), floor_moist), 0.01)
			elif tile.has("irrigated"):
				tile.erase("irrigated")


static func _segment_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var ap := Vector2(p.x - a.x, p.z - a.z)
	var len2 := ab.length_squared()
	var t := 0.0 if len2 <= 0.0001 else clampf(ap.dot(ab) / len2, 0.0, 1.0)
	return (ap - ab * t).length()


static func _flat(a: Vector3, b: Variant) -> float:
	var bv: Vector3 = b
	return Vector2(a.x - bv.x, a.z - bv.z).length()
