class_name Items
extends RefCounted

## Physical item model for the simulation. Item stacks and containers live in
## the world's plain-data stores, so everything here reads numbers through
## int()/float() and treats positions as [x, y, z] float arrays.

const CELL := 0.9


static func vec(a: Variant) -> Vector3:
	if typeof(a) == TYPE_VECTOR3:
		var v: Vector3 = a
		return v
	if typeof(a) != TYPE_ARRAY:
		return Vector3.ZERO
	var values: Array = a
	if values.size() < 3:
		return Vector3.ZERO
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


static func arr(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


static func stack_max(def_id: String) -> int:
	return maxi(1, int(Defs.item(def_id).get("stack", 1)))


static func spawn(world: SimWorld, def_id: String, count: int, pos: Vector3) -> Array[int]:
	var created: Array[int] = []
	var remaining := int(count)
	if remaining <= 0:
		return created
	var per := stack_max(def_id)
	var items := world.store("items")
	while remaining > 0:
		var n := mini(per, remaining)
		var id: int = world.ids.next()
		items[id] = {
			"def": def_id,
			"count": n,
			"loc": "ground",
			"pos": arr(pos),
			"container": 0,
			"reserved": 0,
		}
		world.emit("item_spawned", {"id": id, "def": def_id, "count": n})
		created.append(id)
		remaining -= n
	return created


## Merge add_count units of age add_age into a stack: the stack's age becomes the
## count-weighted mean, so topping up old food with fresh food is honest.
static func blend_age(record: Dictionary, add_count: int, add_age: float) -> void:
	var have := int(record.get("count", 0))
	var old_age := float(record.get("age", 0.0))
	if not record.has("age") and add_age <= 0.0:
		return
	if have + add_count <= 0:
		return
	record["age"] = snappedf((old_age * float(have) + add_age * float(add_count)) / float(have + add_count), 0.01)


static func make_container(world: SimWorld, kind: String, pos: Vector3, radius: float, max_stacks: int, owner: int, label: String) -> int:
	var id: int = world.ids.next()
	world.store("containers")[id] = {
		"kind": kind,
		"pos": arr(pos),
		"radius": float(radius),
		"max_stacks": int(max_stacks),
		"owner": int(owner),
		"label": label,
	}
	return id


static func stacks_in(world: SimWorld, container_id: int) -> Array[int]:
	var out: Array[int] = []
	if container_id == 0:
		return out
	var items := world.store("items")
	for key in items:
		var record: Dictionary = items[key]
		if int(record.get("container", 0)) == container_id:
			out.append(int(key))
	out.sort()
	return out


static func total_in(world: SimWorld, container_id: int, def_id: String) -> int:
	var total := 0
	var items := world.store("items")
	for id in stacks_in(world, container_id):
		var record: Dictionary = items[id]
		if str(record.get("def", "")) == def_id:
			total += int(record.get("count", 0))
	return total


static func room_for(world: SimWorld, container_id: int, def_id: String) -> int:
	var containers := world.store("containers")
	if not containers.has(container_id):
		return 0
	var container: Dictionary = containers[container_id]
	var max_stacks := int(container.get("max_stacks", 0))
	var used := stacks_in(world, container_id).size()
	var per := stack_max(def_id)
	var room := maxi(0, max_stacks - used) * per
	var items := world.store("items")
	for id in stacks_in(world, container_id):
		var record: Dictionary = items[id]
		if str(record.get("def", "")) == def_id:
			room += maxi(0, per - int(record.get("count", 0)))
	return room


static func spawn_in(world: SimWorld, container_id: int, def_id: String, count: int) -> int:
	var remaining := int(count)
	if remaining <= 0:
		return 0
	var containers := world.store("containers")
	if not containers.has(container_id):
		return remaining
	var per := stack_max(def_id)
	var items := world.store("items")
	for id in stacks_in(world, container_id):
		if remaining <= 0:
			break
		var record: Dictionary = items[id]
		if str(record.get("def", "")) != def_id:
			continue
		var space := per - int(record.get("count", 0))
		if space <= 0:
			continue
		var take := mini(space, remaining)
		blend_age(record, take, 0.0)
		record["count"] = int(record.get("count", 0)) + take
		remaining -= take
	var container: Dictionary = containers[container_id]
	var max_stacks := int(container.get("max_stacks", 0))
	var cpos := vec(container.get("pos", []))
	while remaining > 0 and stacks_in(world, container_id).size() < max_stacks:
		var n := mini(per, remaining)
		var id: int = world.ids.next()
		items[id] = {
			"def": def_id,
			"count": n,
			"loc": "container",
			"pos": arr(cpos),
			"container": container_id,
			"reserved": 0,
		}
		remaining -= n
	return remaining


static func move_to_container(world: SimWorld, item_id: int, container_id: int, count: int = -1) -> int:
	var items := world.store("items")
	var containers := world.store("containers")
	if not items.has(item_id) or not containers.has(container_id):
		return 0
	var source: Dictionary = items[item_id]
	var source_count := int(source.get("count", 0))
	var wanted := source_count if count < 0 else mini(int(count), source_count)
	if wanted <= 0:
		return 0
	if str(source.get("loc", "")) == "container" and int(source.get("container", 0)) == container_id:
		return 0
	var def_id := str(source.get("def", ""))
	var per := stack_max(def_id)
	var moved := mini(wanted, room_for(world, container_id, def_id))
	if moved <= 0:
		return 0
	var remaining := moved
	for id in stacks_in(world, container_id):
		if remaining <= 0:
			break
		if id == item_id:
			continue
		var record: Dictionary = items[id]
		if str(record.get("def", "")) != def_id:
			continue
		var space := per - int(record.get("count", 0))
		if space <= 0:
			continue
		var take := mini(space, remaining)
		blend_age(record, take, float(source.get("age", 0.0)))
		record["count"] = int(record.get("count", 0)) + take
		remaining -= take
	var cpos := vec((containers[container_id] as Dictionary).get("pos", []))
	# Extra item fields (a tool's wear) must survive the move; the new stack is a
	# fresh record, so carry them across by hand.
	var source_wear := float(source.get("wear", 0.0))
	while remaining > 0:
		var n := mini(per, remaining)
		var new_id: int = world.ids.next()
		items[new_id] = {
			"def": def_id,
			"count": n,
			"loc": "container",
			"pos": arr(cpos),
			"container": container_id,
			"reserved": 0,
		}
		if source_wear > 0.0:
			items[new_id]["wear"] = source_wear
		if source.has("age"):
			items[new_id]["age"] = float(source.get("age", 0.0))   # freshness travels
		remaining -= n
	source["count"] = source_count - moved
	if int(source["count"]) <= 0:
		items.erase(item_id)
	world.emit("item_moved", {"id": item_id, "def": def_id, "count": moved, "to": container_id})
	return moved


static func move_to_ground(world: SimWorld, item_id: int, pos: Vector3) -> void:
	var items := world.store("items")
	if not items.has(item_id):
		return
	var record: Dictionary = items[item_id]
	record["loc"] = "ground"
	record["container"] = 0
	record["pos"] = arr(pos)
	world.emit("item_moved", {"id": item_id, "def": str(record.get("def", "")), "count": int(record.get("count", 0)), "to": 0, "pos": arr(pos)})


static func stockpiles(world: SimWorld) -> Array[int]:
	var out: Array[int] = []
	var containers := world.store("containers")
	for key in containers:
		var record: Dictionary = containers[key]
		if str(record.get("kind", "")) == "stockpile":
			out.append(int(key))
	out.sort()
	return out


static func stockpile_at(world: SimWorld, pos: Vector3) -> int:
	var best := 0
	var best_dist := INF
	var containers := world.store("containers")
	for id in stockpiles(world):
		var record: Dictionary = containers[id]
		var centre := vec(record.get("pos", []))
		var dx := centre.x - pos.x
		var dz := centre.z - pos.z
		var dist := sqrt(dx * dx + dz * dz)
		if dist <= float(record.get("radius", 0.0)) and dist < best_dist:
			best_dist = dist
			best = id
	return best


static func stockpile_total(world: SimWorld, def_id: String) -> int:
	var total := 0
	for id in stockpiles(world):
		total += total_in(world, id, def_id)
	return total


static func stockpile_totals(world: SimWorld) -> Dictionary:
	var totals: Dictionary = {}
	var items := world.store("items")
	for container_id in stockpiles(world):
		for item_id in stacks_in(world, container_id):
			var record: Dictionary = items[item_id]
			var def_id := str(record.get("def", ""))
			totals[def_id] = int(totals.get(def_id, 0)) + int(record.get("count", 0))
	var out: Dictionary = {}
	var keys: Array = totals.keys()
	keys.sort()
	for key in keys:
		out[key] = totals[key]
	return out


static func consume_from_stockpiles(world: SimWorld, def_id: String, count: int) -> bool:
	var need := int(count)
	if need <= 0:
		return true
	var available := 0
	var items := world.store("items")
	for container_id in stockpiles(world):
		for item_id in stacks_in(world, container_id):
			var record: Dictionary = items[item_id]
			if str(record.get("def", "")) == def_id and int(record.get("reserved", 0)) == 0:
				available += int(record.get("count", 0))
	if available < need:
		return false
	var remaining := need
	for container_id in stockpiles(world):
		for item_id in stacks_in(world, container_id):
			if remaining <= 0:
				break
			var record: Dictionary = items[item_id]
			if str(record.get("def", "")) != def_id:
				continue
			if int(record.get("reserved", 0)) != 0:
				continue
			var take := mini(remaining, int(record.get("count", 0)))
			if take <= 0:
				continue
			record["count"] = int(record.get("count", 0)) - take
			remaining -= take
			world.emit("item_consumed", {"id": item_id, "def": def_id, "count": take})
			if int(record["count"]) <= 0:
				items.erase(item_id)
		if remaining <= 0:
			break
	return remaining <= 0


static func nearest_ground_item(world: SimWorld, pos: Vector3, max_dist: float) -> int:
	var best := 0
	var best_dist := float(max_dist)
	var items := world.store("items")
	var keys: Array = items.keys()
	keys.sort()
	for key in keys:
		var record: Dictionary = items[key]
		if str(record.get("loc", "")) != "ground":
			continue
		var dist := pos.distance_to(vec(record.get("pos", [])))
		if dist <= max_dist and (best == 0 or dist < best_dist):
			best = int(key)
			best_dist = dist
	return best


static func slot_position(world: SimWorld, item_id: int) -> Vector3:
	var items := world.store("items")
	if not items.has(item_id):
		return Vector3.ZERO
	var record: Dictionary = items[item_id]
	if str(record.get("loc", "")) == "ground":
		return vec(record.get("pos", []))
	var container_id := int(record.get("container", 0))
	var containers := world.store("containers")
	if not containers.has(container_id):
		return vec(record.get("pos", []))
	var container: Dictionary = containers[container_id]
	var centre := vec(container.get("pos", []))
	if str(container.get("kind", "")) != "stockpile":
		return centre
	var ids := stacks_in(world, container_id)
	var index := ids.find(item_id)
	if index < 0:
		return centre
	var count := ids.size()
	var cols := maxi(1, int(ceil(sqrt(float(count)))))
	var rows := maxi(1, int(ceil(float(count) / float(cols))))
	var col := index % cols
	var row := int(floor(float(index) / float(cols)))
	var dx := (float(col) - float(cols - 1) * 0.5) * CELL
	var dz := (float(row) - float(rows - 1) * 0.5) * CELL
	return Vector3(centre.x + dx, centre.y, centre.z + dz)


static func reserve(world: SimWorld, item_id: int, job_id: int) -> bool:
	var items := world.store("items")
	if not items.has(item_id):
		return false
	var record: Dictionary = items[item_id]
	if int(record.get("reserved", 0)) != 0:
		return false
	record["reserved"] = int(job_id)
	return true


static func release(world: SimWorld, item_id: int) -> void:
	var items := world.store("items")
	if not items.has(item_id):
		return
	var record: Dictionary = items[item_id]
	record["reserved"] = 0


static func check_invariants(world: SimWorld) -> Array[String]:
	var errors: Array[String] = []
	var items := world.store("items")
	var containers := world.store("containers")
	for key in items:
		var item_id := int(key)
		var record: Dictionary = items[key]
		var def_id := str(record.get("def", ""))
		var count_f := float(record.get("count", 0))
		if count_f <= 0.0 or count_f != floor(count_f):
			errors.append("item %d: count %s is not a positive whole number" % [item_id, str(record.get("count", "?"))])
		if not Defs.has_item(def_id):
			errors.append("item %d: unknown def %s" % [item_id, def_id])
		elif count_f > float(stack_max(def_id)):
			errors.append("item %d: count %d exceeds stack max %d" % [item_id, int(count_f), stack_max(def_id)])
		var loc := str(record.get("loc", ""))
		var container_id := int(record.get("container", 0))
		if loc == "container":
			if not containers.has(container_id):
				errors.append("item %d: container %d is missing" % [item_id, container_id])
		elif loc == "ground":
			if container_id != 0:
				errors.append("item %d: ground stack has container %d" % [item_id, container_id])
		if int(record.get("reserved", 0)) < 0:
			errors.append("item %d: negative reservation" % item_id)
	for key in containers:
		var container_id := int(key)
		var container: Dictionary = containers[key]
		var max_stacks := int(container.get("max_stacks", 0))
		var used := stacks_in(world, container_id).size()
		if used > max_stacks:
			errors.append("container %d: %d stacks exceeds max_stacks %d" % [container_id, used, max_stacks])
	return errors


static func player_carry(world: SimWorld) -> int:
	return int(world.flags.get("player_carry", 0))
