extends Node
# Save / continue: play to chapter 3, save, rebuild the game from the title with Continue.
var G; var main
func f(n: int) -> void:
	for i in n: await get_tree().physics_frame
func boot() -> void:
	if main: main.queue_free(); await f(5)
	main = load("res://scenes/main.tscn").instantiate()
	get_parent().add_child.call_deferred(main)
	await f(20)
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	G = get_tree().root.get_node("Game")
	get_tree().root.get_node("Game").use_test_save_root("test_save")
	await boot()
	main.menus._start(true)
	await f(10)
	main.story.debug_jump("c3_fields")
	G.state.built = ["hearth"]; G.add_resources({"wood": 33}); G.unlock_form("stoneback"); G.unlock_skill("water_bolt")
	main.player.teleport(Vector3(12, G.height_at(12, 9) + 1, 9))
	await f(30)
	G.save()
	var before := {"q": G.state.quest_index, "built": G.state.built.duplicate(), "wood": G.state.resources.wood, "forms": G.state.forms.duplicate(), "pos": main.player.global_position}
	G.reset()
	get_tree().paused = false
	await boot()
	print("S title has Continue: ", G.has_save())
	main.menus._start(false)
	await f(30)
	var after := {"q": G.state.quest_index, "built": G.state.built, "wood": G.state.resources.wood, "forms": G.state.forms, "pos": main.player.global_position}
	print("S before ", before)
	print("S after  ", after)
	print("S quest=", main.story.current().get("id"), " hearth_node=", (ConstructionSystem.sites_of(Sim.world, "hearth").size() > 0 or not G.state.built.has("hearth")), " ok=", before.q == after.q and before.wood == after.wood and before.pos.distance_to(after.pos) < 2.0)
	get_tree().quit()
