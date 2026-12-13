extends Node
## Procedural audio. SFX, ambient wind, crickets and the music pad are all
## synthesised at runtime; only dialogue voices are loaded from disk.
## Listens to Events.sfx, Events.dialogue_line_shown, Events.boss_changed and
## Events.paused_changed.

const MIX_RATE := 22050.0
const BUSES := ["Music", "SFX", "Voice", "Ambient"]
const DEFAULT_LINEAR := {"Music": 0.35, "SFX": 0.85, "Voice": 1.0, "Ambient": 0.4}
const UI_SFX := ["ui_move", "ui_select"]
const VOICE_DIR := "res://assets/voices/"
const DUCK_DB := -8.0

# D major: I - vi - IV - V
const CALM_CHORDS := [
	[293.66, 369.99, 440.00],
	[246.94, 293.66, 369.99],
	[196.00, 246.94, 293.66],
	[220.00, 277.18, 329.63],
]
# D minor family for boss fights.
const BOSS_CHORDS := [
	[293.66, 349.23, 440.00],
	[233.08, 293.66, 349.23],
	[196.00, 233.08, 293.66],
	[220.00, 277.18, 329.63],
]

var _rng := RandomNumberGenerator.new()
var _sfx: Dictionary = {}

var _pool3d: Array[AudioStreamPlayer3D] = []
var _pool2d: Array[AudioStreamPlayer] = []
var _pool3d_i := 0
var _pool_ambient: Array[AudioStreamPlayer3D] = []
var _pool_ambient_i := 0
var _pool2d_i := 0
var _paused := false

var _music_player: AudioStreamPlayer
var _music_time := 0.0
var _music_linear := 0.35
var _music_ducked := false
var _boss: Node = null
var _boss_active := false

var _ambient_player: AudioStreamPlayer
var _ambient_time := 0.0
var _wind_brown := 0.0
var _wind_lp := 0.0
var _wind_prev := 0.0
var _wind_hp := 0.0
var _rain_player: AudioStreamPlayer
var _rain_on := false
var _rain_tween: Tween
var _cricket_player: AudioStreamPlayer
var _cricket_stream: AudioStreamWAV
var _cricket_timer := 1.0

var _voice_player: AudioStreamPlayer
var _manifest: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_setup_buses()
	_synth_sfx()
	_build_pools()
	_init_volumes()
	_start_ambient()
	_start_music()
	_build_voice()
	_load_manifest()
	_build_cricket()

	Events.sfx.connect(play)
	Events.dialogue_line_shown.connect(_on_dialogue_line_shown)
	Events.dialogue_finished.connect(_on_dialogue_finished)
	Events.boss_changed.connect(_on_boss_changed)
	Events.paused_changed.connect(_on_paused_changed)


func _process(delta: float) -> void:
	_tick_voice()
	_tick_crickets(delta)
	if _boss != null and not is_instance_valid(_boss):
		_on_boss_changed(null)


# --- buses -----------------------------------------------------------------

func _setup_buses() -> void:
	for bus in BUSES:
		if AudioServer.get_bus_index(bus) != -1:
			continue
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus)
		AudioServer.set_bus_send(idx, "Master")


func _init_volumes() -> void:
	var settings := _settings()
	for bus in BUSES:
		var key: String = "vol_" + str(bus)
		var v := float(settings.get(key, DEFAULT_LINEAR[bus]))
		set_volume(bus, v)


## Sets a bus volume from 0..1 linear and remembers it in Game.state.settings.
func set_volume(bus: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx == -1:
		return
	var v := clampf(linear, 0.0, 1.0)
	if bus == "Music":
		_music_linear = v
		_apply_music_volume()
	else:
		AudioServer.set_bus_volume_db(idx, _db(v))
	var settings := _settings()
	settings["vol_" + bus] = v


func _db(linear: float) -> float:
	return -80.0 if linear <= 0.0001 else linear_to_db(linear)


func _settings() -> Dictionary:
	var data = Game.state.get("settings", {})
	if typeof(data) != TYPE_DICTIONARY:
		data = {}
		Game.state["settings"] = data
	return data


func _apply_music_volume() -> void:
	var idx := AudioServer.get_bus_index("Music")
	if idx == -1:
		return
	var db := _db(_music_linear)
	if _music_ducked:
		db += DUCK_DB
	AudioServer.set_bus_volume_db(idx, db)


func _set_music_ducked(on: bool) -> void:
	if _music_ducked == on:
		return
	_music_ducked = on
	_apply_music_volume()


# --- SFX synthesis ---------------------------------------------------------

func _buffer(dur: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(dur * MIX_RATE))
	return b


func _env(t: float, dur: float, attack: float, release: float) -> float:
	var a := 1.0 if attack <= 0.0 else clampf(t / attack, 0.0, 1.0)
	var r := 1.0 if release <= 0.0 else clampf((dur - t) / release, 0.0, 1.0)
	return minf(a, r)


func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var n := samples.size()
	var data := PackedByteArray()
	data.resize(n * 2)
	var fade := maxi(1, int(0.003 * MIX_RATE))
	for i in n:
		var g := 1.0
		if i < fade:
			g = float(i) / float(fade)
		if i >= n - fade:
			g = minf(g, float(n - 1 - i) / float(fade))
		var v := clampf(samples[i] * g, -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(MIX_RATE)
	wav.stereo = false
	wav.data = data
	return wav


func _synth_sfx() -> void:
	_sfx = {
		"jump": _sfx_jump(),
		"land": _sfx_land(),
		"shoot": _sfx_shoot(),
		"hit": _sfx_hit(),
		"enemy_hit": _sfx_enemy_hit(),
		"enemy_die": _sfx_enemy_die(),
		"enemy_attack": _sfx_enemy_attack(),
		"slam": _sfx_slam(),
		"devour": _sfx_devour(),
		"pickup": _sfx_pickup(),
		"build": _sfx_build(),
		"ui_move": _sfx_ui_move(),
		"ui_select": _sfx_ui_select(),
		"quest": _sfx_quest(),
		"unlock": _sfx_unlock(),
		"dash": _sfx_dash(),
		"burst": _sfx_burst(),
		"quake": _sfx_quake(),
		"hurt": _sfx_hurt(),
		"squelch": _sfx_squelch(),
		"step": _sfx_step(),
		"bird_a": _sfx_bird_two_note(),
		"bird_b": _sfx_bird_trill(),
		"bird_c": _sfx_bird_whistle(),
		"owl": _sfx_owl(),
	}


func _sfx_jump() -> AudioStreamWAV:
	var dur := 0.12
	var b := _buffer(dur)
	var phase := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var f := lerpf(280.0, 880.0, t / dur)
		phase += TAU * f / MIX_RATE
		var e := _env(t, dur, 0.008, 0.035)
		b[i] = (sin(phase) * 0.5 + sin(phase * 2.0) * 0.12) * e * 0.8
	return _to_wav(b)


func _sfx_land() -> AudioStreamWAV:
	var dur := 0.1
	var b := _buffer(dur)
	var phase := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var f := lerpf(150.0, 42.0, pow(t / dur, 0.5))
		phase += TAU * f / MIX_RATE
		var e := _env(t, dur, 0.004, 0.04)
		var n := _rng.randf_range(-1.0, 1.0) * exp(-t * 45.0) * 0.25
		b[i] = (sin(phase) * 0.65 + n) * e * 0.9
	return _to_wav(b)


func _sfx_shoot() -> AudioStreamWAV:
	var dur := 0.18
	var b := _buffer(dur)
	var phase := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var f := lerpf(760.0, 160.0, pow(t / dur, 0.7))
		phase += TAU * f / MIX_RATE
		var e := _env(t, dur, 0.005, 0.06)
		var n := _rng.randf_range(-1.0, 1.0) * exp(-t * 22.0) * 0.18
		b[i] = (sin(phase) * 0.5 + n) * e
	return _to_wav(b)


func _sfx_hit() -> AudioStreamWAV:
	var dur := 0.08
	var b := _buffer(dur)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var n := _rng.randf_range(-1.0, 1.0)
		lp += (n - lp) * 0.45
		var e := _env(t, dur, 0.001, 0.025)
		b[i] = lp * exp(-t * 28.0) * e * 0.8
	return _to_wav(b)


func _sfx_enemy_hit() -> AudioStreamWAV:
	var dur := 0.1
	var b := _buffer(dur)
	for i in b.size():
		var t := float(i) / MIX_RATE
		var n := _rng.randf_range(-1.0, 1.0)
		var buzz := 1.0 if sin(TAU * 95.0 * t) >= 0.0 else -1.0
		var e := _env(t, dur, 0.002, 0.03)
		b[i] = (n * 0.45 + buzz * 0.22) * exp(-t * 24.0) * e * 0.9
	return _to_wav(b)


func _sfx_enemy_die() -> AudioStreamWAV:
	var dur := 0.4
	var b := _buffer(dur)
	var phase := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var f := lerpf(520.0, 70.0, pow(t / dur, 0.8))
		f *= 1.0 + 0.02 * sin(TAU * 6.0 * t)
		phase += TAU * f / MIX_RATE
		var e := _env(t, dur, 0.01, 0.1)
		b[i] = (sin(phase) * 0.4 + sin(phase * 0.5) * 0.15) * e * 0.8
	return _to_wav(b)


func _sfx_enemy_attack() -> AudioStreamWAV:
	var dur := 0.2
	var b := _buffer(dur)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var n := _rng.randf_range(-1.0, 1.0)
		lp += (n - lp) * 0.12
		var swell := sin(PI * clampf(t / dur, 0.0, 1.0))
		b[i] = (lp * 0.9 + (n - lp) * 0.3) * swell * 0.7
	return _to_wav(b)


func _sfx_slam() -> AudioStreamWAV:
	var dur := 0.5
	var b := _buffer(dur)
	var phase := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var f := lerpf(82.0, 28.0, t / dur)
		phase += TAU * f / MIX_RATE
		var n := _rng.randf_range(-1.0, 1.0) * exp(-t * 12.0) * 0.12
		var e := _env(t, dur, 0.005, 0.35)
		b[i] = (sin(phase) * 0.55 + n) * e
	return _to_wav(b)


func _sfx_devour() -> AudioStreamWAV:
	var dur := 0.35
	var b := _buffer(dur)
	var phase := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var wobble := 1.0 + 0.35 * sin(TAU * 6.5 * t)
		var f := (120.0 + 40.0 * sin(TAU * 3.1 * t)) * wobble
		phase += TAU * f / MIX_RATE
		var e := _env(t, dur, 0.02, 0.08)
		var wet := _rng.randf_range(-1.0, 1.0) * exp(-t * 8.0) * 0.06
		b[i] = (sin(phase) * 0.45 + sin(phase * 2.0 + sin(TAU * 9.0 * t) * 2.0) * 0.12 + wet) * e
	return _to_wav(b)


func _sfx_pickup() -> AudioStreamWAV:
	var dur := 0.25
	var b := _buffer(dur)
	var split := 0.11
	for i in b.size():
		var t := float(i) / MIX_RATE
		var f := 1046.5
		var lt := t
		if t >= split:
			f = 1318.51
			lt = t - split
		var e := _env(t, dur, 0.004, 0.05) * exp(-lt * 16.0)
		b[i] = (sin(TAU * f * lt) * 0.5 + sin(TAU * f * 2.01 * lt) * 0.15) * e
	return _to_wav(b)


func _sfx_build() -> AudioStreamWAV:
	var dur := 0.6
	var b := _buffer(dur)
	for i in b.size():
		var t := float(i) / MIX_RATE
		var k := fmod(t, 0.2)
		var knock := exp(-k * 48.0)
		var n := _rng.randf_range(-1.0, 1.0)
		b[i] = (n * 0.35 + sin(TAU * 185.0 * k) * 0.4) * knock * 0.8
	return _to_wav(b)


func _sfx_ui_move() -> AudioStreamWAV:
	var dur := 0.04
	var b := _buffer(dur)
	for i in b.size():
		var t := float(i) / MIX_RATE
		var e := _env(t, dur, 0.001, 0.015)
		b[i] = sin(TAU * 1400.0 * t) * e * 0.28
	return _to_wav(b)


func _sfx_ui_select() -> AudioStreamWAV:
	var dur := 0.08
	var b := _buffer(dur)
	for i in b.size():
		var t := float(i) / MIX_RATE
		var e := _env(t, dur, 0.002, 0.03)
		var v := sin(TAU * 620.0 * t) * 0.35 + sin(TAU * 1480.0 * t) * 0.12
		b[i] = v * e
	return _to_wav(b)


func _sfx_quest() -> AudioStreamWAV:
	var dur := 0.7
	var b := _buffer(dur)
	var freqs := [587.33, 739.99, 880.0]
	for i in b.size():
		var t := float(i) / MIX_RATE
		var idx := mini(int(t / 0.2), 2)
		var lt := fmod(t, 0.2)
		var f: float = freqs[idx]
		var e := _env(t, dur, 0.006, 0.08) * exp(-lt * 9.0)
		b[i] = (sin(TAU * f * lt) * 0.45 + sin(TAU * f * 2.0 * lt) * 0.12) * e
	return _to_wav(b)


func _sfx_unlock() -> AudioStreamWAV:
	var dur := 1.0
	var b := _buffer(dur)
	var freqs := [1318.51, 1567.98, 1760.0, 2349.32]
	for i in b.size():
		var t := float(i) / MIX_RATE
		var e := _env(t, dur, 0.12, 0.4)
		var n := _rng.randf_range(-1.0, 1.0) * 0.02
		var v := 0.0
		for k in freqs.size():
			var f: float = freqs[k]
			var lfo := 0.5 + 0.5 * sin(TAU * (3.0 + 0.7 * float(k)) * t)
			v += sin(TAU * f * t) * lfo * 0.25
		b[i] = (v + n) * e * 0.5
	return _to_wav(b)


func _sfx_dash() -> AudioStreamWAV:
	var dur := 0.25
	var b := _buffer(dur)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var n := _rng.randf_range(-1.0, 1.0)
		lp += (n - lp) * 0.2
		var swell := pow(sin(PI * clampf(t / dur, 0.0, 1.0)), 1.5)
		b[i] = (n - lp) * swell * 0.32
	return _to_wav(b)


func _sfx_burst() -> AudioStreamWAV:
	var dur := 0.5
	var b := _buffer(dur)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var n := _rng.randf_range(-1.0, 1.0)
		lp += (n - lp) * 0.05
		var e := _env(t, dur, 0.02, 0.25)
		var pulse := 0.8 + 0.2 * sin(TAU * 9.0 * t)
		b[i] = (lp * 1.3 + sin(TAU * 70.0 * t) * 0.2) * e * pulse * 0.55
	return _to_wav(b)


func _sfx_quake() -> AudioStreamWAV:
	var dur := 0.7
	var b := _buffer(dur)
	var brown := 0.0
	var prev := 0.0
	var hp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var n := _rng.randf_range(-1.0, 1.0)
		brown = clampf(brown + n * 0.05, -1.0, 1.0)
		hp = brown - prev + 0.995 * hp
		prev = brown
		var e := _env(t, dur, 0.08, 0.3)
		b[i] = (hp * 1.8 + sin(TAU * 35.0 * t) * 0.3) * e * 0.5
	return _to_wav(b)


func _sfx_hurt() -> AudioStreamWAV:
	var dur := 0.15
	var b := _buffer(dur)
	for i in b.size():
		var t := float(i) / MIX_RATE
		var sq := 1.0 if fmod(t * 160.0, 1.0) < 0.5 else -1.0
		var trem := 0.6 + 0.4 * sin(TAU * 35.0 * t)
		var e := _env(t, dur, 0.005, 0.04)
		b[i] = (sq * 0.16 + sin(TAU * 80.0 * t) * 0.2) * trem * e
	return _to_wav(b)


# --- playback pool ---------------------------------------------------------

func _sfx_squelch() -> AudioStreamWAV:
	var dur := 0.11
	var b := _buffer(dur)
	var phase := 0.0
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var f := lerpf(210.0, 70.0, pow(t / dur, 0.6))
		phase += TAU * f / MIX_RATE
		var n := _rng.randf_range(-1.0, 1.0)
		lp += (n - lp) * 0.2
		var e := _env(t, dur, 0.006, 0.06)
		b[i] = (sin(phase) * 0.22 + sin(phase * 3.0) * 0.05 + lp * 0.12 * exp(-t * 30.0)) * e
	return _to_wav(b)


func _sfx_step() -> AudioStreamWAV:
	var dur := 0.12
	var b := _buffer(dur)
	var phase := 0.0
	var lp := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var f := lerpf(95.0, 45.0, t / dur)
		phase += TAU * f / MIX_RATE
		var n := _rng.randf_range(-1.0, 1.0)
		lp += (n - lp) * 0.3
		var e := _env(t, dur, 0.002, 0.08)
		b[i] = (sin(phase) * 0.3 + lp * 0.25 * exp(-t * 40.0)) * e
	return _to_wav(b)


## A bird note: a fast pitch sweep with a little warble.
func _chirp(b: PackedFloat32Array, start: float, dur: float, f0: float, f1: float, amp: float) -> void:
	var i0 := int(start * MIX_RATE)
	var n := int(dur * MIX_RATE)
	var phase := 0.0
	for k in n:
		var i := i0 + k
		if i >= b.size():
			break
		var t := float(k) / MIX_RATE
		var u := t / dur
		var f := lerpf(f0, f1, u) * (1.0 + 0.03 * sin(TAU * 38.0 * t))
		phase += TAU * f / MIX_RATE
		var e := sin(PI * u)
		b[i] += sin(phase) * e * e * amp


func _sfx_bird_two_note() -> AudioStreamWAV:
	var b := _buffer(0.6)
	_chirp(b, 0.0, 0.16, 3400.0, 3900.0, 0.5)
	_chirp(b, 0.26, 0.24, 3100.0, 2500.0, 0.45)
	return _to_wav(b)


func _sfx_bird_trill() -> AudioStreamWAV:
	var b := _buffer(0.75)
	for k in 7:
		var f := 4300.0 - float(k) * 120.0
		_chirp(b, float(k) * 0.095, 0.06, f, f - 900.0, 0.42)
	return _to_wav(b)


func _sfx_bird_whistle() -> AudioStreamWAV:
	var b := _buffer(0.9)
	_chirp(b, 0.0, 0.35, 2100.0, 2900.0, 0.45)
	_chirp(b, 0.45, 0.4, 2900.0, 2300.0, 0.38)
	return _to_wav(b)


func _sfx_owl() -> AudioStreamWAV:
	var dur := 1.3
	var b := _buffer(dur)
	var phase := 0.0
	for i in b.size():
		var t := float(i) / MIX_RATE
		var hoot := 0.0
		var f := 390.0
		if t < 0.32:
			hoot = sin(PI * t / 0.32)
		elif t > 0.5 and t < 1.2:
			var u := (t - 0.5) / 0.7
			hoot = sin(PI * u)
			f = lerpf(400.0, 350.0, u)
		phase += TAU * f / MIX_RATE
		b[i] = (sin(phase) * 0.5 + sin(phase * 2.0) * 0.06) * hoot * hoot * 0.7
	return _to_wav(b)


func _build_pools() -> void:
	for i in 12:
		var p := AudioStreamPlayer3D.new()
		p.name = "SFX3D%d" % i
		p.bus = "SFX"
		p.unit_size = 6.0
		p.max_distance = 60.0
		add_child(p)
		_pool3d.append(p)
	for i in 3:
		var a := AudioStreamPlayer3D.new()
		a.name = "Ambient3D%d" % i
		a.bus = "Ambient"
		a.unit_size = 14.0
		a.max_distance = 90.0
		add_child(a)
		_pool_ambient.append(a)
	for i in 6:
		var p := AudioStreamPlayer.new()
		p.name = "SFX2D%d" % i
		p.bus = "SFX"
		add_child(p)
		_pool2d.append(p)


func _claim_3d() -> AudioStreamPlayer3D:
	var p := _pool3d[_pool3d_i]
	_pool3d_i = (_pool3d_i + 1) % _pool3d.size()
	return p


func _claim_2d() -> AudioStreamPlayer:
	var p := _pool2d[_pool2d_i]
	_pool2d_i = (_pool2d_i + 1) % _pool2d.size()
	return p


## Wildlife and other world sounds on the Ambient bus, from their own small
## pool so they never steal a voice from combat sounds.
func play_ambient(name: String, at: Vector3, pitch_var: float = 0.12) -> void:
	if not _sfx.has(name) or _paused or _pool_ambient.is_empty():
		return
	var p := _pool_ambient[_pool_ambient_i]
	_pool_ambient_i = (_pool_ambient_i + 1) % _pool_ambient.size()
	p.stop()
	p.global_position = at
	p.stream = _sfx[name]
	p.pitch_scale = maxf(0.01, 1.0 + _rng.randf_range(-pitch_var, pitch_var))
	p.play()


## Plays a synthesised SFX by name. Vector3.INF means non-positional.
func play(name: String, at: Vector3 = Vector3.INF, pitch_var: float = 0.08) -> void:
	if not _sfx.has(name):
		return
	var is_ui := UI_SFX.has(name)
	var positional := at != Vector3.INF
	var p: Node
	if positional:
		var p3 := _claim_3d()
		p3.global_position = at
		p = p3
	else:
		p = _claim_2d()
	p.stop()
	p.set_meta("ui", is_ui)
	p.stream = _sfx[name]
	p.pitch_scale = maxf(0.01, 1.0 + _rng.randf_range(-pitch_var, pitch_var))
	p.volume_db = 0.0
	p.play()
	if _paused and not is_ui:
		p.stream_paused = true


func _on_paused_changed(paused: bool) -> void:
	_paused = paused
	for p in _pool3d:
		if not bool(p.get_meta("ui", false)):
			p.stream_paused = paused
	for p in _pool2d:
		if not bool(p.get_meta("ui", false)):
			p.stream_paused = paused


# --- ambient wind + crickets ----------------------------------------------

func _start_ambient() -> void:
	_ambient_player = _loop_player("Ambient", "Ambient", "res://assets/audio/wind.wav", 0.0)
	_rain_player = _loop_player("Rain", "Ambient", "res://assets/audio/rain.wav", -60.0)
	_rain_player.stop()


## Fades the rain loop in or out (WeatherView/AmbienceView call this).
func set_rain(on: bool) -> void:
	if _rain_player == null or _rain_player.stream == null or on == _rain_on:
		return
	_rain_on = on
	if _rain_tween != null and _rain_tween.is_valid():
		_rain_tween.kill()
	if on and not _rain_player.playing:
		_rain_player.play()
	_rain_tween = create_tween()
	_rain_tween.tween_property(_rain_player, "volume_db", -4.0 if on else -60.0, 2.5)
	if not on:
		_rain_tween.tween_callback(_rain_player.stop)


func rain_on() -> bool:
	return _rain_on


## A looping player for a pre-rendered track (see tools/render_audio.gd). Web
## builds use Web Audio sample playback, which cannot play generator streams.
func _loop_player(node_name: String, bus: String, path: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.bus = bus
	p.volume_db = db
	var wav := load(path) as AudioStreamWAV
	if wav != null:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * float(wav.mix_rate))
		p.stream = wav
	add_child(p)
	if wav != null:
		p.play()
	return p


func _ambient_sample() -> float:
	var dt := 1.0 / MIX_RATE
	_ambient_time += dt
	var n := _rng.randf_range(-1.0, 1.0)
	_wind_brown = clampf(_wind_brown + n * 0.03, -1.0, 1.0)
	_wind_lp += (_wind_brown - _wind_lp) * 0.02
	_wind_hp = _wind_brown - _wind_prev + 0.995 * _wind_hp
	_wind_prev = _wind_brown
	var lfo := 0.6 + 0.4 * sin(_ambient_time * 0.35)
	return (_wind_lp * 0.6 + _wind_hp * 0.4) * 0.28 * lfo



func _build_cricket() -> void:
	_cricket_stream = _make_cricket()
	_cricket_player = AudioStreamPlayer.new()
	_cricket_player.name = "Crickets"
	_cricket_player.bus = "Ambient"
	_cricket_player.volume_db = -18.0
	_cricket_player.stream = _cricket_stream
	add_child(_cricket_player)
	_cricket_timer = _rng.randf_range(0.5, 2.0)


func _make_cricket() -> AudioStreamWAV:
	var dur := 0.16
	var b := _buffer(dur)
	for i in b.size():
		var t := float(i) / MIX_RATE
		var e := _env(t, dur, 0.01, 0.05)
		var am := 0.5 + 0.5 * sin(TAU * 45.0 * t)
		var v := sin(TAU * 4300.0 * t) * 0.7 + sin(TAU * 5100.0 * t) * 0.3
		b[i] = v * e * am * 0.5
	return _to_wav(b)


func _tick_crickets(delta: float) -> void:
	if _paused or not _is_night():
		return
	_cricket_timer -= delta
	if _cricket_timer > 0.0:
		return
	_cricket_timer = _rng.randf_range(0.5, 2.0)
	if _cricket_player.playing:
		return
	_cricket_player.pitch_scale = _rng.randf_range(0.9, 1.15)
	_cricket_player.volume_db = _rng.randf_range(-24.0, -14.0)
	_cricket_player.play()


func _is_night() -> bool:
	var h := float(Game.state.get("time", 12.0))
	return h < 6.0 or h >= 20.0


# --- music -----------------------------------------------------------------

var _boss_player: AudioStreamPlayer
var _music_tween: Tween


var _combat_player: AudioStreamPlayer
var _combat_active := false


func _start_music() -> void:
	_music_player = _loop_player("Music", "Music", "res://assets/audio/music_calm.wav", 0.0)
	_boss_player = _loop_player("MusicBoss", "Music", "res://assets/audio/music_boss.wav", -60.0)
	_boss_player.stop()  # web sample playback ignores stream_paused on loops
	_combat_player = _loop_player("MusicCombat", "Music", "res://assets/audio/music_combat.wav", -60.0)
	_combat_player.stop()


## The track that should be playing now: boss > combat > calm.
func _music_target() -> AudioStreamPlayer:
	if _boss_active:
		return _boss_player
	if _combat_active and _combat_player.stream != null:
		return _combat_player
	return _music_player


func _retarget_music(old_target: AudioStreamPlayer) -> void:
	var to := _music_target()
	if to != old_target:
		_crossfade(to, old_target)


func _on_boss_changed(enemy: Node) -> void:
	_boss = enemy
	var active := enemy != null
	if active == _boss_active:
		return
	var before := _music_target()
	_boss_active = active
	_retarget_music(before)


## Ordinary fights get their own tension loop (AmbienceView decides when).
func set_combat(on: bool) -> void:
	if on == _combat_active:
		return
	var before := _music_target()
	_combat_active = on
	_retarget_music(before)


func combat_music_on() -> bool:
	return _combat_active


func _crossfade(to_player: AudioStreamPlayer, from_player: AudioStreamPlayer) -> void:
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	if not to_player.playing:
		to_player.play()
	_music_tween = create_tween().set_parallel(true)
	_music_tween.tween_property(to_player, "volume_db", 0.0, 1.2)
	for p in [_music_player, _boss_player, _combat_player]:
		if p != null and p != to_player and p.playing:
			_music_tween.tween_property(p, "volume_db", -60.0, 1.2)
	_music_tween.chain().tween_callback(func() -> void:
		for p in [_music_player, _boss_player, _combat_player]:
			if p != null and p != to_player:
				p.stop())


## Offline synthesis used by tools/render_audio.gd to bake the music loops.
func _music_sample() -> float:
	_music_time += 1.0 / MIX_RATE
	var chord_len := 2.0 if _boss_active else 8.0
	var chords: Array = BOSS_CHORDS if _boss_active else CALM_CHORDS
	var ci := int(_music_time / chord_len) % chords.size()
	var local := fmod(_music_time, chord_len)
	var attack := 0.25 if _boss_active else 1.6
	var release := 0.35 if _boss_active else 2.0
	var env := minf(1.0, local / attack) * minf(1.0, (chord_len - local) / release)
	env = clampf(env, 0.0, 1.0)
	var t := _music_time
	var notes: Array = chords[ci]
	var v := 0.0
	for i in notes.size():
		var f: float = notes[i]
		var detune := 1.0 + 0.0015 * float(i - 1)
		v += sin(TAU * f * detune * t) * 0.33
		v += sin(TAU * f * 2.0 * t + 0.5) * 0.06
	var bass: float = notes[0]
	v += sin(TAU * bass * 0.5 * t) * 0.25
	v *= env * (0.16 if _boss_active else 0.20)
	if _boss_active:
		var beat := fmod(t, 0.5)
		v += sin(TAU * 55.0 * beat) * exp(-beat * 20.0) * 0.3
		var tick := maxf(0.0, 1.0 - beat / 0.25)
		v += sin(TAU * 880.0 * t) * tick * tick * 0.02
	return clampf(v, -1.0, 1.0)



## Offline synthesis of the fight loop (tools/render_audio.gd): A minor,
## i - VI - III - VII on 2 s chords, with a heartbeat kick and a soft
## tremolo string so ordinary fights feel tense without the boss's urgency.
const COMBAT_CHORDS := [
	[220.00, 261.63, 329.63],
	[174.61, 220.00, 261.63],
	[261.63, 329.63, 392.00],
	[196.00, 246.94, 293.66],
]
var _combat_time := 0.0


func _combat_sample() -> float:
	_combat_time += 1.0 / MIX_RATE
	var t := _combat_time
	var chord_len := 2.0
	var ci := int(t / chord_len) % COMBAT_CHORDS.size()
	var local := fmod(t, chord_len)
	var env := clampf(minf(1.0, local / 0.08) * minf(1.0, (chord_len - local) / 0.3), 0.0, 1.0)
	var notes: Array = COMBAT_CHORDS[ci]
	var trem := 0.65 + 0.35 * sin(TAU * 7.5 * t)
	var v := 0.0
	for i in notes.size():
		var f: float = notes[i]
		v += sin(TAU * f * (1.0 + 0.002 * float(i - 1)) * t) * 0.26 * trem
	v += sin(TAU * float(notes[0]) * 0.5 * t) * 0.3
	v *= env * 0.17
	# Heartbeat: two kicks per beat at 100 bpm.
	var beat := fmod(t, 0.6)
	v += sin(TAU * lerpf(70.0, 40.0, minf(1.0, beat / 0.12)) * beat) * exp(-beat * 18.0) * 0.32
	var beat2 := beat - 0.18
	if beat2 > 0.0:
		v += sin(TAU * 55.0 * beat2) * exp(-beat2 * 22.0) * 0.18
	# Off-beat shaker.
	var off := fmod(t + 0.3, 0.6)
	v += _rng.randf_range(-1.0, 1.0) * exp(-off * 60.0) * 0.035
	return clampf(v, -1.0, 1.0)


## Offline rain: pink-ish hiss with a slow swell and scattered drips.
var _rain_lp := 0.0
var _rain_lp2 := 0.0
var _rain_time := 0.0
var _drip_amp := 0.0
var _drip_f := 1200.0
var _drip_phase := 0.0


func _rain_sample() -> float:
	_rain_time += 1.0 / MIX_RATE
	var n := _rng.randf_range(-1.0, 1.0)
	_rain_lp += (n - _rain_lp) * 0.35
	_rain_lp2 += (_rain_lp - _rain_lp2) * 0.08
	var hiss := (_rain_lp - _rain_lp2 * 0.6) * 0.5
	var swell := 0.8 + 0.2 * sin(_rain_time * 0.4) * sin(_rain_time * 0.13 + 1.0)
	if _rng.randf() < 0.0004:
		_drip_amp = _rng.randf_range(0.08, 0.2)
		_drip_f = _rng.randf_range(900.0, 2200.0)
		_drip_phase = 0.0
	_drip_phase += TAU * _drip_f / MIX_RATE
	_drip_f *= 0.9995
	_drip_amp *= 0.9985
	return clampf(hiss * swell + sin(_drip_phase) * _drip_amp, -1.0, 1.0)


# --- voices ----------------------------------------------------------------

func _build_voice() -> void:
	_voice_player = AudioStreamPlayer.new()
	_voice_player.name = "Voice"
	_voice_player.bus = "Voice"
	add_child(_voice_player)


func _load_manifest() -> void:
	_manifest.clear()
	var path := VOICE_DIR + "manifest.json"
	if not FileAccess.file_exists(path):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) == TYPE_DICTIONARY:
		_manifest = parsed


func _on_dialogue_line_shown(line: Dictionary) -> void:
	_voice_player.stop()
	_set_music_ducked(false)
	var key := str(line.get("speaker", "")) + "|" + str(line.get("text", ""))
	var file := str(_manifest.get(key, ""))
	if file.is_empty():
		return
	var path := VOICE_DIR + file
	if not ResourceLoader.exists(path):
		return
	var stream = load(path)
	if stream is AudioStream:
		_voice_player.stream = stream
		_voice_player.play()
		_set_music_ducked(true)


## The recorded line for "Speaker|text", or null (barks play it positionally).
func voice_stream(speaker: String, text: String) -> AudioStream:
	var file := str(_manifest.get(speaker + "|" + text, ""))
	if file.is_empty():
		return null
	var path := VOICE_DIR + file
	if not ResourceLoader.exists(path):
		return null
	return load(path) as AudioStream


## True while a voice line is still being spoken (subtitles wait for it).
func voice_playing() -> bool:
	return _voice_player != null and _voice_player.playing


func _on_dialogue_finished(_source: Node) -> void:
	_voice_player.stop()
	_set_music_ducked(false)


func _tick_voice() -> void:
	if _music_ducked and not _voice_player.playing:
		_set_music_ducked(false)
