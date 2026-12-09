class_name DayNight
extends Node
## Advances Game.state.time and drives the World's sun, sky and ambient light.
## Night reuses the same DirectionalLight3D as a soft moon. Every value is
## smoothed per frame so a skip_to() never pops the lighting.

const SMOOTH_SPEED := 2.5          ## exponential smoothing rate (per second)
const SUNRISE := 6.0
const SUNSET := 20.0

## Time -> [sky_top, sky_horizon] keyframes, wrapped at 24h.
const SKY_KEYS := [
	[0.0, "#0b1026", "#1c2444"],   # night
	[6.0, "#5a6fa8", "#f2b38a"],   # dawn
	[13.0, "#6fa8dc", "#cfe3f0"],  # day
	[20.0, "#4a4f8a", "#f09a6a"],  # dusk
	[24.0, "#0b1026", "#1c2444"],  # night
]

var minutes_per_hour := 0.75       ## real minutes per game hour (full day = 18 min)
var paused := false

var _sun: DirectionalLight3D = null
var _world_env: WorldEnvironment = null
var _env: Environment = null
var _sky_mat: ProceduralSkyMaterial = null

var _last_hour := -1

# Smoothed/current values, lerped toward their per-time targets.
var _elevation := 62.0
var _yaw := 35.0
var _energy := 1.05
var _light_color := Color("#fff1d8")
var _sky_top := Color("#6fa8dc")
var _sky_horizon := Color("#cfe3f0")
var _ambient := 0.45
var _fog := Color("#cfe3f0")


func _ready() -> void:
	_resolve_nodes()
	_last_hour = hour()
	# Start already matching the loaded time so the first frame does not ease in
	# from the defaults above.
	var state := _target_state(_now())
	_elevation = float(state["elevation"])
	_yaw = float(state["yaw"])
	_energy = float(state["energy"])
	_light_color = state["color"]
	_sky_top = state["sky_top"]
	_sky_horizon = state["sky_horizon"]
	_ambient = float(state["ambient"])
	_fog = state["sky_horizon"]
	_apply()


func _process(delta: float) -> void:
	_resolve_nodes()
	var t := _now()
	var tree := get_tree()
	if not paused and tree != null and not tree.paused:
		if Sim.world != null:
			t = Sim.world.clock.hour_f()
		else:
			t = fposmod(t + delta / (minutes_per_hour * 60.0), 24.0)
		Game.state.time = t
		_check_hour()

	var target := _target_state(t)
	var w := 1.0 - exp(-SMOOTH_SPEED * delta)
	_elevation = lerpf(_elevation, float(target["elevation"]), w)
	_yaw = _lerp_angle_deg(_yaw, float(target["yaw"]), w)
	# Overcast while it rains (M5 weather): the sun dims and the sky greys.
	var overcast := 0.6 if Sim.world != null and WeatherSystem.raining(Sim.world) else 1.0
	_energy = lerpf(_energy, float(target["energy"]) * overcast, w)
	_light_color = _light_color.lerp(target["color"], w)
	_sky_top = _sky_top.lerp(target["sky_top"], w)
	_sky_horizon = _sky_horizon.lerp(target["sky_horizon"], w)
	_ambient = lerpf(_ambient, float(target["ambient"]), w)
	_fog = _fog.lerp(target["sky_horizon"], w)
	_apply()


# --- public ------------------------------------------------------------------

func hour() -> int:
	return int(fposmod(floorf(_now()), 24.0))


func is_night() -> bool:
	var h := hour()
	return h < 6 or h >= 20


## Jump the clock to any hour (float allowed). Lighting eases there.
func skip_to(hour: float) -> void:
	if Sim.world != null:
		Sim.world.clock.set_hour(hour)
	Game.state.time = fposmod(hour, 24.0)
	_check_hour()


# --- node discovery ----------------------------------------------------------

func _resolve_nodes() -> void:
	if Game.world == null:
		return
	if _sun == null:
		for n in Game.world.find_children("*", "DirectionalLight3D", true, false):
			_sun = n as DirectionalLight3D
			break
	if _world_env == null:
		for n in Game.world.find_children("*", "WorldEnvironment", true, false):
			_world_env = n as WorldEnvironment
			break
	if _world_env != null:
		_env = _world_env.environment
		if _sky_mat == null and _env != null and _env.sky != null:
			if _env.sky.sky_material is ProceduralSkyMaterial:
				_sky_mat = _env.sky.sky_material as ProceduralSkyMaterial


# --- time helpers ------------------------------------------------------------

func _now() -> float:
	if Game.state.has("time"):
		return float(Game.state.time)
	return 9.0


func _check_hour() -> void:
	var h := hour()
	if h != _last_hour:
		_last_hour = h
		Events.hour_changed.emit(h)


## Distance from the sun's arc; positive only between sunrise and sunset.
func _sun_elevation(t: float) -> float:
	var p := (t - SUNRISE) / (SUNSET - SUNRISE)
	if p < 0.0 or p > 1.0:
		return -1.0
	return sin(p * PI) * 62.0


## Moon arc runs across the night (20:00 -> 06:00); peak elevation ~55 deg.
func _moon_elevation(t: float) -> float:
	var p := fposmod(t - SUNSET, 24.0) / (24.0 - SUNSET + SUNRISE)
	return sin(clampf(p, 0.0, 1.0) * PI) * 55.0


## Target lighting values for a given clock hour.
func _target_state(t: float) -> Dictionary:
	var elevation := _sun_elevation(t)
	var yaw := 35.0 + t * 7.0
	var energy := 0.0
	var color := Color("#fff1d8")
	var day_factor := 0.0

	if elevation >= 0.0:
		# Daylight: energy ramps with the sun's height.
		var p := (t - SUNRISE) / (SUNSET - SUNRISE)
		energy = 1.05 * sin(p * PI)
		day_factor = clampf(elevation / 30.0, 0.0, 1.0)
		color = Color("#fff1d8").lerp(Color("#ffcf9a"), day_factor_inv(elevation))
	else:
		# Night: soft moon, opposite side of the sky.
		elevation = _moon_elevation(t)
		yaw += 180.0
		energy = 0.18
		color = Color("#9fb4ff")
		day_factor = 0.0

	var sky := _sky_colors(t)
	var ambient := lerpf(0.18, 0.45, day_factor)

	return {
		"elevation": elevation,
		"yaw": yaw,
		"energy": energy,
		"color": color,
		"sky_top": sky[0],
		"sky_horizon": sky[1],
		"ambient": ambient,
	}


## 1.0 when the sun is on the horizon (warm), 0.0 high in the sky (neutral).
func day_factor_inv(elevation: float) -> float:
	return clampf(1.0 - elevation / 25.0, 0.0, 1.0)


## Blend the sky top/horizon colours across the keyframe table.
func _sky_colors(t: float) -> Array:
	for i in SKY_KEYS.size() - 1:
		var a0 := float(SKY_KEYS[i][0])
		var a1 := float(SKY_KEYS[i + 1][0])
		if t <= a1:
			var f := smoothstep(0.0, 1.0, (t - a0) / maxf(a1 - a0, 0.0001))
			var top := Color(str(SKY_KEYS[i][1])).lerp(Color(str(SKY_KEYS[i + 1][1])), f)
			var horizon := Color(str(SKY_KEYS[i][2])).lerp(Color(str(SKY_KEYS[i + 1][2])), f)
			return [top, horizon]
	return [Color(str(SKY_KEYS[0][1])), Color(str(SKY_KEYS[0][2]))]


## Shortest-path interpolation for angles in degrees.
func _lerp_angle_deg(from: float, to: float, weight: float) -> float:
	var diff := fposmod(to - from + 180.0, 360.0) - 180.0
	return from + diff * weight


# --- apply -------------------------------------------------------------------

func _apply() -> void:
	if _sun != null:
		_sun.rotation_degrees = Vector3(-_elevation, _yaw, 0.0)
		_sun.light_energy = _energy
		_sun.light_color = _light_color
		_sun.shadow_enabled = _energy >= 0.05

	if _sky_mat != null:
		_sky_mat.sky_top_color = _sky_top
		_sky_mat.sky_horizon_color = _sky_horizon

	if _env != null:
		_env.ambient_light_energy = _ambient
		if _env.fog_enabled:
			_env.fog_light_color = _fog
