extends Node
func _ready() -> void:
	for i in 10: await get_tree().process_frame
	for b in AudioServer.bus_count: print("A bus ", AudioServer.get_bus_name(b), " db=%.1f send=%s" % [AudioServer.get_bus_volume_db(b), AudioServer.get_bus_send(b)])
	for n in ["Ambient", "Music", "MusicBoss", "Voice"]:
		var p: AudioStreamPlayer = Audio.get_node(n)
		print("A ", n, " playing=", p.playing, " paused=", p.stream_paused, " stream=", p.stream, " loop=", (p.stream as AudioStreamWAV).loop_mode if p.stream is AudioStreamWAV else -1)
	Events.boss_changed.emit(Node.new())
	await get_tree().create_timer(1.5).timeout
	print("A boss: calm playing=%s boss db=%.0f playing=%s" % [Audio.get_node("Music").playing, Audio.get_node("MusicBoss").volume_db, Audio.get_node("MusicBoss").playing]); Events.boss_changed.emit(null); await get_tree().create_timer(1.5).timeout; print("A after: calm=%s boss=%s" % [Audio.get_node("Music").playing, Audio.get_node("MusicBoss").playing])
	get_tree().quit()
