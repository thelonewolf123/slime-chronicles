class_name Spawner
extends Node3D
## Streams the world's resource nodes and roamers around the player.
##
## Resource nodes get deterministic positions from `resource_nodes`, then only
## the ones within NODE_NEAR are kept in the tree. Roamers are spawned per
## entry when the player is at a comfortable distance from their home, and are
## recycled when the player wanders far away.

const SEED := 7331

const BIOME_PATH := "res://data/world/biome.bin"
const BIOME_SIZE := 601
const BIOME_HALF := 600.0
const BIOME_STEP := 2.0
const BIOME_NAMES := ["water", "sand", "grass", "forest", "rock", "snow"]

const NODE_NEAR := 120.0
const CHECK_INTERVAL := 1.0
const RESOURCE_SAFE_RADIUS := 50.0

const ROAMER_MIN := 60.0
const ROAMER_MAX := 160.0
const ROAMER_DESPAWN := 220.0
const ROAMER_RESPAWN := 120.0
const ROAMER_HOME_RADIUS := 8.0
const TOWN_SAFE_RADIUS := 70.0

var _biome := PackedByteArray()

## Resource node data, parallel to the node slots.
var _resource_kind: Array[String] = []
var _resource_position: Array[Vector3] = []
var _resource_nodes: Array = []

## Each entry: {enemy, centre, count, from, live: [{node, respawn_at}]}.
var _roamers: Array[Dictionary] = []
var _spawn_centre := Vector3.ZERO

var _clock := 0.0
var _tick := 0.0


func _ready() -> void:
	_biome = FileAccess.get_file_as_bytes(BIOME_PATH)
	_spawn_centre = _place_centre("spawn")
	_generate_resources()
	_build_roamers()
	_update.call_deferred()


func _process(delta: float) -> void:
	_clock += delta
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = CHECK_INTERVAL
	_update()


func _update() -> void:
	var p := Game.player
	if p == null or not is_instance_valid(p):
		return
	var pos := p.global_position
	_sync_resources(pos)
	_sync_roamers(pos)


# --- resource nodes ---------------------------------------------------------

func _generate_resources() -> void:
	var defs: Dictionary = Data.raw.get("resource_nodes", {})

	var rng := RandomNumberGenerator.new()
	rng.seed = SEED

	for key in defs:
		var kind := String(key)
		var info: Dictionary = defs[key]
		var count := int(info.get("count", 0))
		var biomes: Array = info.get("biome", [])
		var allowed := _biome_indices(biomes)
		if count <= 0 or allowed.is_empty():
			continue

		var placed := 0
		var attempts := 0
		var attempt_limit := maxi(count * 800, 400)
		while placed < count and attempts < attempt_limit:
			attempts += 1
			var x := rng.randf_range(-BIOME_HALF + 20.0, BIOME_HALF - 20.0)
			var z := rng.randf_range(-BIOME_HALF + 20.0, BIOME_HALF - 20.0)
			var biome := _biome_at(x, z)
			if biome == 0 or not allowed.has(biome):
				continue

			var p := Vector3(x, Game.height_at(x, z), z)
			if not _valid_resource_spot(p):
				continue

			_resource_kind.append(kind)
			_resource_position.append(p)
			placed += 1

	_resource_nodes.resize(_resource_position.size())


func _valid_resource_spot(p: Vector3) -> bool:
	for key in ["spawn", "village"]:
		if _flat_dist(p, _place_centre(key)) < RESOURCE_SAFE_RADIUS:
			return false
	if Game.nav != null and not Game.nav.is_walkable(p):
		return false
	return true


## Finds live in the sim (ForageSystem, saved with the world): hand them over
## once, then only show the ones nobody has taken. A find a villager gathers
## while Ethan watches vanishes; regrown ones reappear.
func _sync_resources(player_pos: Vector3) -> void:
	if Sim.world == null:
		return
	var store := Sim.world.store("forage")
	if store.is_empty():
		_seed_forage()
		store = Sim.world.store("forage")
	for i in _resource_position.size():
		var node = _resource_nodes[i]
		var taken := ForageSystem.is_taken(Sim.world, i + 1)
		var near := not taken and _flat_dist(player_pos, _resource_position[i]) <= NODE_NEAR
		if near:
			if node == null or not is_instance_valid(node):
				_spawn_resource(i)
		elif node != null and is_instance_valid(node):
			if not node.get("_eaten"):
				node.queue_free()
			_resource_nodes[i] = null


func _seed_forage() -> void:
	var defs: Dictionary = Data.raw.get("resource_nodes", {})
	var nodes: Array = []
	for i in _resource_position.size():
		var kind := _resource_kind[i]
		var yields := {}
		var res: Dictionary = Data.collectible(kind).get("resources", {})
		for key in res:
			var def_id := Game._item_def(str(key))
			if def_id != "":
				yields[def_id] = int(res[key])
		nodes.append({"kind": kind, "pos": Items.arr(_resource_position[i]), "yield": yields,
			"regrow_days": float((defs.get(kind, {}) as Dictionary).get("regrow_days", 0.0))})
	Sim.execute(SimCommand.new("forage_seed", {"nodes": nodes}, 0))


func _spawn_resource(index: int) -> void:
	var d := Devourable.make(_resource_kind[index])
	d.respawn = 0.0              # no timers: regrowth is the sim's (ForageSystem)
	d.forage_id = index + 1
	add_child(d)
	d.global_position = _resource_position[index]
	_resource_nodes[index] = d


# --- roamers ----------------------------------------------------------------

func _build_roamers() -> void:
	var list: Array = Data.raw.get("roamers", [])
	for entry in list:
		var centre := _place_centre(String(entry.get("at", "spawn")))
		var offset: Array = entry.get("offset", [0, 0])
		if offset.size() >= 2:
			centre += Vector3(float(offset[0]), 0.0, float(offset[1]))
		centre.y = Game.height_at(centre.x, centre.z)

		var count := int(entry.get("count", 0))
		var live: Array = []
		for i in count:
			live.append({"node": null, "respawn_at": 0.0})

		_roamers.append({
			"enemy": String(entry.get("enemy", "wolf")),
			"centre": centre,
			"count": count,
			"from": String(entry.get("from", "")),
			"live": live,
		})


func _sync_roamers(player_pos: Vector3) -> void:
	for ei in _roamers.size():
		var entry: Dictionary = _roamers[ei]
		if not _roamer_unlocked(entry):
			_despawn_entry(ei)
			continue

		var centre: Vector3 = entry["centre"]
		var dist := _flat_dist(player_pos, centre)
		if dist > ROAMER_DESPAWN:
			_despawn_entry(ei)
			continue
		if dist < ROAMER_MIN or dist > ROAMER_MAX:
			continue

		var live: Array = entry["live"]
		for si in live.size():
			var slot: Dictionary = live[si]
			var node = slot.get("node")
			if node != null and is_instance_valid(node):
				continue
			slot["node"] = null
			if _clock < float(slot.get("respawn_at", 0.0)):
				continue
			_spawn_roamer(ei, si)


func _spawn_roamer(ei: int, si: int) -> void:
	var entry: Dictionary = _roamers[ei]
	var slot: Dictionary = entry["live"][si]

	var centre: Vector3 = entry["centre"]
	var home := _find_roamer_home(centre)
	if home == Vector3.INF:
		slot["respawn_at"] = _clock + 3.0
		return

	if _hearth_built() and _flat_dist(home, _spawn_centre) < TOWN_SAFE_RADIUS:
		slot["respawn_at"] = _clock + 3.0
		return

	var e := Enemy.new()
	e.configure(String(entry["enemy"]))
	e.home = home
	e.tree_exited.connect(_on_roamer_tree_exited.bind(ei, si))
	add_child(e)
	e.global_position = home

	slot["node"] = e
	slot["respawn_at"] = 0.0


func _find_roamer_home(centre: Vector3) -> Vector3:
	for i in 8:
		var angle := randf() * TAU
		var radius := randf_range(0.0, ROAMER_HOME_RADIUS)
		var p := centre + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		p.y = Game.height_at(p.x, p.z)
		if _biome_at(p.x, p.z) == 0:
			continue
		if Game.nav != null and not Game.nav.is_walkable(p):
			continue
		return p
	return Vector3.INF


func _despawn_entry(ei: int) -> void:
	var live: Array = _roamers[ei]["live"]
	for si in live.size():
		_despawn_roamer(ei, si)


func _despawn_roamer(ei: int, si: int) -> void:
	var slot: Dictionary = _roamers[ei]["live"][si]
	var node = slot.get("node")
	slot["node"] = null
	slot["respawn_at"] = 0.0
	if node != null and is_instance_valid(node):
		node.queue_free()


func _on_roamer_tree_exited(ei: int, si: int) -> void:
	var slot: Dictionary = _roamers[ei]["live"][si]
	if slot.get("node") == null:
		return
	slot["node"] = null
	slot["respawn_at"] = _clock + ROAMER_RESPAWN


func _roamer_unlocked(entry: Dictionary) -> bool:
	var from := String(entry.get("from", ""))
	if from == "":
		return true
	return Data.quest_index(from) <= int(Game.state.get("quest_index", 0))


func _hearth_built() -> bool:
	var built: Array = Game.state.get("built", [])
	return built.has("hearth")


# --- helpers ----------------------------------------------------------------

func _biome_at(x: float, z: float) -> int:
	var i := clampi(int(roundf((x + BIOME_HALF) / BIOME_STEP)), 0, BIOME_SIZE - 1)
	var j := clampi(int(roundf((z + BIOME_HALF) / BIOME_STEP)), 0, BIOME_SIZE - 1)
	var idx := j * BIOME_SIZE + i
	if idx < 0 or idx >= _biome.size():
		return 0
	return int(_biome[idx])


func _biome_indices(names: Array) -> Array[int]:
	var out: Array[int] = []
	for name in names:
		var idx := BIOME_NAMES.find(String(name))
		if idx >= 0 and not out.has(idx):
			out.append(idx)
	return out


func _place_centre(key: String) -> Vector3:
	var place = Data.places.get(key)
	if typeof(place) != TYPE_DICTIONARY:
		return Vector3.ZERO
	var at: Array = place.get("at", [])
	if at.size() < 2:
		return Vector3.ZERO
	var x := float(at[0])
	var z := float(at[1])
	return Vector3(x, Game.height_at(x, z), z)


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
