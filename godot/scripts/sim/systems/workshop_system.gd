class_name WorkshopSystem
extends SimSystem

## M3 workshops and recipes. Owns the "workshops" store and keeps one supply and
## one craft job on the board per workshop: supply brings a recipe input into the
## workshop's input container, craft turns inputs into outputs on the ground.
## With no sawpit at all, logs are split into firewood by hand at the camp stores.
##
## All state is plain data in the world stores, so a saved world resumes exactly
## where it left off.

const DT := 20
const INPUT_RADIUS := 1.5
const WORKSHOP_ORDER_ITEM := "plank"
const WORKSHOP_ORDER_TARGET := 60
const FIREWOOD_LOW := 20
const JOB_TRAVEL_SLACK := 25.0
const SPLIT_RECIPE := "split_firewood"

const SAWPIT_OFFSET := Vector3(6.0, 0.0, -4.0)


func _init() -> void:
	id = "workshops"
	cadence = DT


# --- placement ---------------------------------------------------------------

## Create a workshop of kind at pos with its input container. Returns the id, or
## 0 when the kind has no def. Called by the place command and by founding.
static func place(world: SimWorld, kind: String, pos: Vector3) -> int:
	var definition: Dictionary = Defs.workshops.get(kind, {})
	if definition.is_empty():
		return 0
	var recipe := first_recipe_for(kind)
	var max_stacks := maxi(1, int(definition.get("input_stacks", 1)))
	var input := Items.make_container(world, "workshop", pos, INPUT_RADIUS, max_stacks, -1, str(definition.get("name", kind)))
	var id: int = world.ids.next()
	world.store("workshops")[id] = {
		"kind": kind,
		"pos": Items.arr(pos),
		"input": input,
		"recipe": recipe,
		"order": order_for(kind),
	}
	world.emit("workshop_placed", {"id": id, "kind": kind, "pos": Items.arr(pos), "input": input})
	return id


## The order a workshop kind keeps: its first defs order, else the M3 default.
static func order_for(kind: String) -> Dictionary:
	var orders: Dictionary = (Defs.workshops.get(kind, {}) as Dictionary).get("orders", {})
	if orders.is_empty():
		return {"item": WORKSHOP_ORDER_ITEM, "target": WORKSHOP_ORDER_TARGET}
	var keys: Array = orders.keys()
	keys.sort()
	return {"item": str(keys[0]), "target": int(orders[keys[0]])}


## Every recipe (by id) made at a workshop kind.
static func recipes_for(kind: String) -> Array[String]:
	var out: Array[String] = []
	var ids: Array = Defs.recipes.keys()
	ids.sort()
	for key in ids:
		if str((Defs.recipes[key] as Dictionary).get("workshop", "")) == kind:
			out.append(str(key))
	return out


## The first recipe (by id) made at a workshop kind, or "" when there is none.
static func first_recipe_for(kind: String) -> String:
	var ids: Array = Defs.recipes.keys()
	ids.sort()
	for key in ids:
		if str((Defs.recipes[key] as Dictionary).get("workshop", "")) == kind:
			return str(key)
	return ""


# --- commands ----------------------------------------------------------------

func register_commands(registry: CommandRegistry) -> void:
	registry.register("place_workshop", _validate_place_workshop, _apply_place_workshop)


func _validate_place_workshop(_world: SimWorld, cmd: SimCommand) -> String:
	# TEMPORARY (M3): M4 replaces this with staking and construction, so until
	# then only the player/system may conjure a finished workshop.
	if cmd.actor != 0:
		return "place_workshop is a system command"
	if not Defs.workshops.has(str(cmd.args.get("kind", ""))):
		return "unknown workshop kind: %s" % str(cmd.args.get("kind", ""))
	return ""


func _apply_place_workshop(world: SimWorld, cmd: SimCommand) -> void:
	place(world, str(cmd.args.get("kind", "")), Items.vec(cmd.args.get("pos", [])))


# --- tick --------------------------------------------------------------------

func tick(world: SimWorld) -> void:
	_finish_curing(world)
	_keep_workshops_supplied(world)
	_split_fallback(world)


## For every workshop: post a supply job while its order is unmet and an input
## is missing, or a craft job once the input container holds the recipe inputs.
func _keep_workshops_supplied(world: SimWorld) -> void:
	var workshops := world.store("workshops")
	var keys: Array = workshops.keys()
	keys.sort()
	for key in keys:
		var workshop_id := int(key)
		var workshop: Dictionary = workshops[key]
		if bool(workshop.get("suspended", false)):
			continue
		var input := int(workshop.get("input", 0))
		if not world.store("containers").has(input):
			continue
		_choose_recipe(world, workshop_id, workshop)
		var recipe: Dictionary = Defs.recipes.get(str(workshop.get("recipe", "")), {})
		if recipe.is_empty():
			continue
		if _racks_full(workshop):
			continue
		var order: Dictionary = workshop.get("order", {})
		var ordered := Items.stockpile_total(world, str(order.get("item", "")))
		var target := int(order.get("target", 0))
		var inputs: Dictionary = recipe.get("inputs", {})
		var missing := _missing_inputs(world, input, inputs)
		if not _spare_inputs(world, input, inputs):
			continue
		if ordered < target and not missing.is_empty() and not _has_job(world, "supply", workshop_id):
			_post_supply(world, workshop_id, workshop, missing)
		if ordered < target and missing.is_empty() and not _has_job(world, "craft", workshop_id) \
				and _can_work(world, recipe):
			_post_craft(world, workshop_id, Items.vec(workshop.get("pos", [])), recipe)


## False when crafting would eat stock a building site still needs (the
## sawpit leaves the logs for a hall's frame alone). Inputs already in the
## workshop are committed and don't count.
static func _spare_inputs(world: SimWorld, input: int, inputs: Dictionary) -> bool:
	for key in inputs:
		var def_id := str(key)
		var need := int(inputs[key]) - Items.total_in(world, input, def_id)
		if need <= 0:
			continue
		var reserved := ConstructionSystem.still_needed(world, def_id)
		if reserved > 0 and Items.stockpile_total(world, def_id) - need < reserved:
			return false
	return true


## Workshops with several recipes (the hearth) switch to one whose missing
## inputs can all be found, but never while a job for the workshop is open.
func _choose_recipe(world: SimWorld, workshop_id: int, workshop: Dictionary) -> void:
	var options := recipes_for(str(workshop.get("kind", "")))
	if options.size() <= 1:
		return
	if _has_job(world, "supply", workshop_id) or _has_job(world, "craft", workshop_id):
		return
	var input := int(workshop.get("input", 0))
	var current := str(workshop.get("recipe", ""))
	if _obtainable(world, input, current):
		return
	for recipe_id in options:
		if recipe_id != current and _obtainable(world, input, recipe_id):
			workshop["recipe"] = recipe_id
			world.emit("workshop_recipe", {"id": workshop_id, "recipe": recipe_id})
			return


## True when every input of recipe_id is in the container or stockpiled.
static func _obtainable(world: SimWorld, input: int, recipe_id: String) -> bool:
	var recipe: Dictionary = Defs.recipes.get(recipe_id, {})
	if recipe.is_empty():
		return false
	var inputs: Dictionary = recipe.get("inputs", {})
	for key in inputs:
		var have := Items.total_in(world, input, str(key))
		if have < int(inputs[key]) and Items.stockpile_total(world, str(key)) < int(inputs[key]) - have:
			return false
	return true


# --- passive curing (drying racks) --------------------------------------------

static func _racks_full(workshop: Dictionary) -> bool:
	var racks := int((Defs.workshops.get(str(workshop.get("kind", "")), {}) as Dictionary).get("racks", 0))
	return racks > 0 and (workshop.get("curing", []) as Array).size() >= racks


## Called by JobSystem when craft work finishes. A passive recipe hangs its
## batch on the workshop until ready_at instead of producing at once; returns
## true when it did so (the caller then spawns nothing).
static func start_curing(world: SimWorld, workshop_id: int, recipe_id: String) -> bool:
	var recipe: Dictionary = Defs.recipes.get(recipe_id, {})
	var hours := float(recipe.get("passive_hours", 0.0))
	if hours <= 0.0 or not world.store("workshops").has(workshop_id):
		return false
	var workshop: Dictionary = world.store("workshops")[workshop_id]
	var curing: Array = workshop.get("curing", [])
	var ready_at := world.clock.tick + int(hours * float(world.clock.ticks_per_day) / 24.0)
	curing.append({"recipe": recipe_id, "ready_at": ready_at})
	workshop["curing"] = curing
	world.emit("curing_started", {"id": workshop_id, "recipe": recipe_id, "ready_at": ready_at})
	return true


## Batches whose time is up drop their outputs beside the workshop.
func _finish_curing(world: SimWorld) -> void:
	var workshops := world.store("workshops")
	var keys: Array = workshops.keys()
	keys.sort()
	for key in keys:
		var workshop: Dictionary = workshops[key]
		var curing: Array = workshop.get("curing", [])
		if curing.is_empty():
			continue
		var left: Array = []
		var pos := Items.vec(workshop.get("pos", []))
		var n := 0
		for batch in curing:
			if world.clock.tick < int((batch as Dictionary).get("ready_at", 0)):
				left.append(batch)
				continue
			var recipe: Dictionary = Defs.recipes.get(str((batch as Dictionary).get("recipe", "")), {})
			var outputs: Dictionary = recipe.get("outputs", {})
			var ids: Array = outputs.keys()
			ids.sort()
			for def_id in ids:
				Items.spawn(world, str(def_id), int(outputs[def_id]), pos + Vector3(1.2 + 0.4 * n, 0.0, 0.8))
				n += 1
			world.emit("cured", {"id": int(key), "recipe": str((batch as Dictionary).get("recipe", ""))})
		workshop["curing"] = left


## Hand-splitting fallback: with no sawpit, logs become firewood at the camp
## stores whenever firewood runs low. The log is consumed from the stockpile
## directly when the work completes.
func _split_fallback(world: SimWorld) -> void:
	if _has_sawpit(world):
		return
	if Items.stockpile_total(world, "firewood") >= FIREWOOD_LOW:
		return
	if _has_job(world, "craft", 0):
		return
	if _find_stockpiled(world, ["log"], CitizenSystem.settlement_pos(world)) == 0:
		return
	var recipe: Dictionary = Defs.recipes.get(SPLIT_RECIPE, {})
	if recipe.is_empty() or not _can_work(world, recipe):
		return
	_post_craft(world, 0, CitizenSystem.settlement_pos(world), recipe)


# --- job creation ------------------------------------------------------------

func _post_supply(world: SimWorld, workshop_id: int, workshop: Dictionary, missing: Array[String]) -> void:
	var at := Items.vec(workshop.get("pos", []))
	var stack := 0
	for def_id in missing:
		stack = _find_stockpiled(world, [def_id], at)
		if stack != 0:
			break
	if stack == 0:
		return
	var stack_pos := Items.slot_position(world, stack)
	var travel := JobSystem._flat_dist(at, stack_pos) + JobSystem._flat_dist(CitizenSystem.settlement_pos(world), at)
	JobSystem.create_job(world, "supply", {
		"pos": stack_pos,
		"item": stack,
		"target": workshop_id,
		"stage": "to_item",
		"skill": "hauling",
		"priority": 1.0,
		"timeout": JobSystem._timeout_for(world, travel + JOB_TRAVEL_SLACK, 0.0),
	})


func _post_craft(world: SimWorld, workshop_id: int, pos: Vector3, recipe: Dictionary) -> void:
	var hours := float(recipe.get("work_hours", 1.0))
	var travel := JobSystem._flat_dist(CitizenSystem.settlement_pos(world), pos)
	JobSystem.create_job(world, "craft", {
		"pos": pos,
		"target": workshop_id,
		"stage": "to_tool",
		"skill": str(recipe.get("skill", "")),
		"tool": str(recipe.get("tool", "")),
		"work_needed": JobSystem.work_seconds(world, hours),
		"priority": 1.0,
		"timeout": JobSystem._timeout_for(world, travel + JOB_TRAVEL_SLACK, hours),
	})


# --- recipe helpers ----------------------------------------------------------

## Inputs of recipe still missing from the container, as an Array[String] of def
## ids. Reads numbers through int() because a loaded save holds floats.
static func _missing_inputs(world: SimWorld, container_id: int, inputs: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var ids: Array = inputs.keys()
	ids.sort()
	for key in ids:
		if Items.total_in(world, container_id, str(key)) < int(inputs[key]):
			out.append(str(key))
	return out


## True while a tool the craft needs exists somewhere; a craft with a missing
## tool cannot finish, so the workshop waits instead of churning jobs.
static func _can_work(world: SimWorld, recipe: Dictionary) -> bool:
	var tool_kind := str(recipe.get("tool", ""))
	return tool_kind == "" or JobSystem._any_tool_exists(world, tool_kind)


static func _has_job(world: SimWorld, kind: String, target_id: int) -> bool:
	var jobs := world.store("jobs")
	for key in jobs:
		var job: Dictionary = jobs[key]
		if str(job.get("kind", "")) != kind:
			continue
		if int(job.get("target", 0)) == target_id:
			return true
	return false


static func _has_sawpit(world: SimWorld) -> bool:
	var workshops := world.store("workshops")
	for key in workshops:
		var workshop: Dictionary = workshops[key]
		if bool(workshop.get("suspended", false)):
			continue
		if str(workshop.get("kind", "")) == "sawpit":
			return true
	return false


## The nearest unreserved stockpiled stack of one of defs to near, or 0.
static func _find_stockpiled(world: SimWorld, defs: Array, near: Vector3) -> int:
	var items := world.store("items")
	var best := 0
	var best_dist := INF
	for container_id in Items.stockpiles(world):
		for item_id in Items.stacks_in(world, container_id):
			var record: Dictionary = items[item_id]
			if int(record.get("reserved", 0)) != 0:
				continue
			if not defs.has(str(record.get("def", ""))):
				continue
			var dist := Items.slot_position(world, item_id).distance_squared_to(near)
			if dist < best_dist:
				best_dist = dist
				best = item_id
	return best


# --- crafting completion helpers (used by JobSystem) --------------------------

## The recipe id work at this workshop follows, or "" when the workshop is gone.
static func recipe_of(world: SimWorld, workshop_id: int) -> String:
	if workshop_id == 0:
		return SPLIT_RECIPE
	var workshops := world.store("workshops")
	if not workshops.has(workshop_id):
		return ""
	var workshop: Dictionary = workshops[workshop_id]
	if bool(workshop.get("suspended", false)):
		return ""
	return str(workshop.get("recipe", ""))


## Remove the recipe inputs: from the workshop's input container, or from the
## stockpiles for hand work at the camp. False when they are no longer present.
static func take_inputs(world: SimWorld, workshop_id: int, recipe: Dictionary) -> bool:
	var inputs: Dictionary = recipe.get("inputs", {})
	var container := 0
	if workshop_id != 0:
		var workshops := world.store("workshops")
		if not workshops.has(workshop_id):
			return false
		container = int((workshops[workshop_id] as Dictionary).get("input", 0))
	var ids: Array = inputs.keys()
	ids.sort()
	for key in ids:
		var def_id := str(key)
		var need := int(inputs[key])
		if container != 0:
			if not _take_from_container(world, container, def_id, need):
				return false
		elif not Items.consume_from_stockpiles(world, def_id, need):
			return false
	return true


static func _take_from_container(world: SimWorld, container_id: int, def_id: String, count: int) -> bool:
	if Items.total_in(world, container_id, def_id) < count:
		return false
	var items := world.store("items")
	var remaining := count
	for item_id in Items.stacks_in(world, container_id):
		if remaining <= 0:
			break
		var record: Dictionary = items[item_id]
		if str(record.get("def", "")) != def_id:
			continue
		var take := mini(remaining, int(record.get("count", 0)))
		if take <= 0:
			continue
		record["count"] = int(record.get("count", 0)) - take
		remaining -= take
		if int(record["count"]) <= 0:
			items.erase(item_id)
		world.emit("item_consumed", {"id": item_id, "def": def_id, "count": take})
	return remaining <= 0
