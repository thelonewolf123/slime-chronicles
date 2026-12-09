class_name WeatherSystem
extends SimSystem

## M5 climate. Rolls the day's weather at midnight (seeded per day, so it is
## deterministic and survives saves) and moves field moisture every hour: rain
## soaks the soil, dry hours bake it. Also finds where water can be drawn.
##
## World state: flags.weather = {"rain": bool, "since": tick, "day": int},
## flags.water_pos = [x, y, z] (absent when no water is in reach).

const DT := 450                       ## one game hour
const RAIN_CHANCE := {"wet": 0.70, "dry": 0.08}
const RAIN_SOAK := 6.0                ## moisture per rainy hour
const DRY_LOSS := {"dry": 1.0, "wet": 0.4}   ## moisture lost per dry hour
const WATER_SEARCH_RADIUS := 140.0
const HEIGHT_PATH := "res://data/world/height.bin"
const META_PATH := "res://data/world/meta.json"

static var _heights := PackedFloat32Array()
static var _water_level := -1.2


func _init() -> void:
	id = "weather"
	cadence = DT


func register_commands(registry: CommandRegistry) -> void:
	registry.register("set_weather", _validate_set_weather, _apply_set_weather)


func _validate_set_weather(_world: SimWorld, cmd: SimCommand) -> String:
	if cmd.actor > 0:
		return "set_weather is a system command"
	return ""


## Debug/test override: force rain on or off for the rest of the day.
func _apply_set_weather(world: SimWorld, cmd: SimCommand) -> void:
	world.flags["weather"] = {
		"rain": bool(cmd.args.get("rain", false)),
		"since": world.clock.tick,
		"day": world.clock.day(),
	}
	world.emit("weather_changed", world.flags["weather"])


func tick(world: SimWorld) -> void:
	_roll_day(world)
	_apply_hour(world)


static func raining(world: SimWorld) -> bool:
	return bool((world.flags.get("weather", {}) as Dictionary).get("rain", false))


## Once per game day: wet season usually rains, dry season rarely does.
static func _roll_day(world: SimWorld) -> void:
	var day := world.clock.day()
	var weather: Dictionary = world.flags.get("weather", {})
	if weather.has("day") and int(weather.get("day", -1)) == day:
		return
	var season := world.clock.season()
	var roll := SimRng.roll(world.world_seed, SimRng.hash_string("rain"), 0, day)
	var rain := roll < float(RAIN_CHANCE.get(season, 0.1))
	world.flags["weather"] = {"rain": rain, "since": world.clock.tick, "day": day}
	if bool(weather.get("rain", false)) != rain or weather.is_empty():
		world.emit("weather_changed", world.flags["weather"])


static func _apply_hour(world: SimWorld) -> void:
	var delta := RAIN_SOAK if raining(world) else -float(DRY_LOSS.get(world.clock.season(), 1.0))
	var fields := world.store("fields")
	for key in fields:
		for tile in (fields[key] as Dictionary).get("tiles", []):
			var t: Dictionary = tile
			t["moist"] = snappedf(clampf(float(t.get("moist", 40.0)) + delta, 0.0, 100.0), 0.01)


# --- water source ---------------------------------------------------------------

## Find the nearest walkable shore cell within reach of pos and store it in
## flags.water_pos. Called at founding; a no-op when already known.
static func locate_water(world: SimWorld, pos: Vector3) -> void:
	if world.flags.has("water_pos"):
		return
	_load_heights()
	var nav := SimNav.shared()
	if _heights.is_empty() or nav.size <= 0:
		push_warning("WeatherSystem: no height data; hand-watering disabled")
		return
	var centre := nav.cell_of(pos)
	var r := int(ceil(WATER_SEARCH_RADIUS / nav.step))
	var best := Vector2i(-1, -1)
	var best_d := INF
	for j in range(centre.y - r, centre.y + r + 1):
		for i in range(centre.x - r, centre.x + r + 1):
			if i < 1 or j < 1 or i >= nav.size - 1 or j >= nav.size - 1:
				continue
			var d := float((i - centre.x) * (i - centre.x) + (j - centre.y) * (j - centre.y))
			if d >= best_d or d > float(r * r):
				continue
			if _h(nav.size, i, j) < _water_level:
				continue
			if not nav.is_walkable(nav.world_of(Vector2i(i, j))):
				continue
			if _wet_neighbour(nav.size, i, j):
				best = Vector2i(i, j)
				best_d = d
	if best.x < 0:
		push_warning("WeatherSystem: no water within %d m of the settlement; hand-watering disabled" % int(WATER_SEARCH_RADIUS))
		return
	var at := nav.world_of(best)
	at.y = _h(nav.size, best.x, best.y)
	world.flags["water_pos"] = Items.arr(at)


static func water_pos(world: SimWorld) -> Variant:
	if not world.flags.has("water_pos"):
		return null
	return Items.vec(world.flags["water_pos"])


static func _wet_neighbour(size: int, i: int, j: int) -> bool:
	for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if _h(size, i + o.x, j + o.y) < _water_level:
			return true
	return false


static func _h(size: int, i: int, j: int) -> float:
	return _heights[clampi(j, 0, size - 1) * size + clampi(i, 0, size - 1)]


static func _load_heights() -> void:
	if not _heights.is_empty():
		return
	_heights = FileAccess.get_file_as_bytes(HEIGHT_PATH).to_float32_array()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(META_PATH))
	if typeof(parsed) == TYPE_DICTIONARY:
		_water_level = float((parsed as Dictionary).get("water", -1.2))


## Ground height at a world position (bilinear over the height grid), or NAN
## when no height data is loaded. Irrigation uses it to judge a channel's fall.
static func ground_height(pos: Vector3) -> float:
	_load_heights()
	var nav := SimNav.shared()
	if _heights.is_empty() or nav.size <= 0:
		return NAN
	var fx := (pos.x + nav.half) / nav.step
	var fz := (pos.z + nav.half) / nav.step
	var i := int(floorf(fx))
	var j := int(floorf(fz))
	var tx := fx - float(i)
	var tz := fz - float(j)
	var a := lerpf(_h(nav.size, i, j), _h(nav.size, i + 1, j), tx)
	var b := lerpf(_h(nav.size, i, j + 1), _h(nav.size, i + 1, j + 1), tx)
	return lerpf(a, b, tz)
