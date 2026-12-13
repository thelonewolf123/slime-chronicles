extends Node
# Renders the procedural music and wind into seamless loops (web sample playback
# cannot play AudioStreamGenerator, and per-sample GDScript costs frame time).
func render(seconds: float, fn: Callable) -> PackedFloat32Array:
	var out := PackedFloat32Array(); out.resize(int(seconds * Audio.MIX_RATE))
	for i in out.size(): out[i] = fn.call()
	return out
func save(path: String, s: PackedFloat32Array) -> void:
	var b := PackedByteArray(); b.resize(s.size() * 2)
	for i in s.size(): b.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new(); w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = int(Audio.MIX_RATE); w.data = b
	print("R ", path, " err=", w.save_to_wav(path), " len=%.1fs" % (s.size() / Audio.MIX_RATE))
func _ready() -> void:
	Audio.set_process(false)
	Audio._boss_active = false; Audio._music_time = 0.0
	save("res://assets/audio/music_calm.wav", render(32.0, Audio._music_sample))   # 4 chords x 8 s
	Audio._boss_active = true; Audio._music_time = 0.0
	save("res://assets/audio/music_boss.wav", render(8.0, Audio._music_sample))    # 4 chords x 2 s
	Audio._ambient_time = 0.0
	var wind := render(26.0, Audio._ambient_sample)
	var fade := int(2.0 * Audio.MIX_RATE); var n := wind.size() - fade
	var loop := wind.slice(0, n)
	for i in fade:  # crossfade the tail into the head so the loop is seamless
		var a := float(i) / fade
		loop[i] = wind[n + i] * (1.0 - a) + wind[i] * a
	save("res://assets/audio/wind.wav", loop)
	Audio._combat_time = 0.0
	save("res://assets/audio/music_combat.wav", render(8.0, Audio._combat_sample))   # 4 chords x 2 s
	Audio._rain_time = 0.0
	var rain := render(14.0, Audio._rain_sample)
	var rn := rain.size() - fade
	var rloop := rain.slice(0, rn)
	for i in fade:
		var a := float(i) / fade
		rloop[i] = rain[rn + i] * (1.0 - a) + rain[i] * a
	save("res://assets/audio/rain.wav", rloop)
	get_tree().quit()
