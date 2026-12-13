extends Node3D
## Root scene. Boot order:
##   1. World, sky, camera and menus (the title screen floats over the live world)
##   2. On New Game / Continue: load or reset Game.state, then build every
##      stateful system in dependency order and hand control to the Story.

var world: World
var nav: Nav
var daynight: DayNight
var rig: CameraRig
var menus: Menus
var player: Player
var hud: HUD
var dialogue: DialogueUI
var subtitles: Subtitles
var time_control: TimeControl
var story: Story
var npcs: NPCDirector
var spawner: Spawner

var _title_orbit := true
var _orbit_t := 0.0


func _ready() -> void:
	# Hi-DPI browsers would render the 3D scene at 2x (4x the pixels); render 3D at
	# CSS resolution and let the HUD stay crisp.
	if OS.has_feature("web"):
		var dpr: float = DisplayServer.screen_get_scale()
		if dpr > 1.0:
			get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			get_viewport().scaling_3d_scale = clampf(1.0 / dpr, 0.5, 1.0)
	world = World.new()
	world.name = "World"
	add_child(world)
	var grass := Grass.new()
	grass.name = "Grass"
	world.add_child(grass)
	var villages := VillageView.new()
	villages.name = "Villages"
	world.add_child(villages)
	var setpieces := SetPieces.new()
	setpieces.name = "SetPieces"
	world.add_child(setpieces)
	var settings: Dictionary = Game.state.get("settings", {})
	grass.setup(world, Grass.count_for(float(settings.get("draw_distance", 700.0))))
	nav = Nav.new()
	nav.name = "Nav"
	add_child(nav)
	daynight = DayNight.new()
	daynight.name = "DayNight"
	add_child(daynight)

	rig = CameraRig.new()
	rig.name = "CameraRig"
	add_child(rig)

	menus = Menus.new()
	menus.name = "Menus"
	add_child(menus)
	menus.apply_settings()
	menus.start_requested.connect(_start)
	menus.show_title()


func _process(delta: float) -> void:
	if not _title_orbit:
		return
	# Slow orbit over the ribs of the sinkhole behind the title screen.
	_orbit_t += delta * 0.05
	var c := world.place_position("sinkhole")
	rig.global_position = c + Vector3(cos(_orbit_t) * 30.0, 14.0, sin(_orbit_t) * 30.0)
	rig.yaw = -_orbit_t + PI * 0.5
	rig.pitch = -0.28


## Where a new game wakes up (story.json "start"): the bottom of the sinkhole.
func _start_position() -> Vector3:
	var start: Dictionary = Data.raw.get("start", {})
	var at := world.place_position(str(start.get("place", "spawn")))
	var off: Array = start.get("offset", [0, 0])
	var x := at.x + float(off[0])
	var z := at.z + float(off[1])
	return Vector3(x, world.height_at(x, z) + 1.0, z)


func _start(new_game: bool) -> void:
	if new_game or not Game.load_save():
		Game.reset()
		Game.state.time = float(Data.raw.get("start", {}).get("hour", 9.0))
		Game.state.skills["tendril_lash"] = true
	_title_orbit = false
	Game.begin_sim()
	menus.apply_settings()

	story = Story.new()
	story.name = "Story"
	add_child(story)

	player = Player.new()
	player.name = "Player"
	player.camera_rig = rig
	var interactor := Interactor.new()
	interactor.name = "Interactor"
	player.add_child(interactor)
	var forms := Forms.new()
	forms.name = "Forms"
	player.add_child(forms)
	var carry := CarryController.new()
	carry.name = "Carry"
	player.add_child(carry)
	var stake := StakeTool.new()
	stake.name = "Stake"
	player.add_child(stake)
	var woodcutter := Woodcutter.new()
	woodcutter.name = "Woodcutter"
	player.add_child(woodcutter)
	add_child(player)
	rig.target = player

	var spawn := _start_position()
	var pos := spawn
	if Game.state.position is Array and Game.state.position.size() == 3:
		pos = Vector3(Game.state.position[0], Game.state.position[1] + 0.5, Game.state.position[2])
	player.teleport(pos)
	player.respawn_point = spawn
	if new_game:
		# Wake facing the way out of the sinkhole.
		var mouth := world.place_position("sinkholeMouth")
		var look := mouth - pos
		rig.yaw = atan2(-look.x, -look.z)
		rig.pitch = -0.22
	# The colony (citizens, camp stores, sawpit) only exists once the story
	# brings settlers; a save that already has one keeps it.
	Game.ensure_settlement()
	Events.quest_started.connect(func(_q: Dictionary) -> void: Game.ensure_settlement())
	Game.migrate_legacy_buildings()
	Game.migrate_legacy_resources(player.global_position + Vector3(3, 0, 0))

	npcs = NPCDirector.new()
	npcs.name = "NPCs"
	add_child(npcs)
	spawner = Spawner.new()
	spawner.name = "Spawner"
	add_child(spawner)

	var items := ItemWorldView.new()
	items.name = "Items"
	add_child(items)

	var citizens := CitizenWorldView.new()
	citizens.name = "Citizens"
	add_child(citizens)

	var nature := NatureWorldView.new()
	nature.name = "Nature"
	add_child(nature)

	var workshops := WorkshopWorldView.new()
	workshops.name = "Workshops"
	add_child(workshops)

	var buildings := BuildingWorldView.new()
	buildings.name = "Buildings"
	add_child(buildings)

	var fields := FieldWorldView.new()
	fields.name = "Fields"
	add_child(fields)

	var channels := ChannelWorldView.new()
	channels.name = "Channels"
	add_child(channels)

	var weather := WeatherView.new()
	weather.name = "Weather"
	add_child(weather)

	var ambience := AmbienceView.new()
	ambience.name = "Ambience"
	add_child(ambience)

	hud = HUD.new()
	add_child(hud)
	var place_banner := PlaceBanner.new()
	place_banner.name = "PlaceBanner"
	add_child(place_banner)
	var knowledge := KnowledgePanel.new()
	knowledge.name = "Knowledge"
	add_child(knowledge)
	dialogue = DialogueUI.new()
	add_child(dialogue)
	subtitles = Subtitles.new()
	var requests := VillageRequests.new()
	requests.name = "VillageRequests"
	add_child(requests)
	var mood := VillageMood.new()
	mood.name = "VillageMood"
	add_child(mood)
	subtitles.name = "Subtitles"
	add_child(subtitles)
	time_control = TimeControl.new()
	time_control.name = "TimeControl"
	add_child(time_control)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Events.game_started.emit(new_game)
	story.start(new_game or not Game.flag("story_started"))
	Game.set_flag("story_started")
