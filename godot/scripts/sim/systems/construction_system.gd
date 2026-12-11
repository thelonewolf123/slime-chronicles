class_name ConstructionSystem
extends SimSystem

## M4 construction. Owns the world's "sites" store: a design staked on the map
## that rises through delivered materials and work. The board's deliver / build
## job kinds (in JobSystem) do the carrying and the hammering; this system only
## stakes, validates, and advances stages.
##
## All state is plain data in the world stores, so a saved world resumes where
## it left off.

const DT := 20
const SITE_STACKS := 12
const JOB_TRAVEL_SLACK := 25.0
const DELIVER_PRIORITY := 1.2
const BUILD_PRIORITY := 2.0
const REPAIR_PRIORITY := 1.8
## A complete building below this condition keeps a repair job on the board.
const REPAIR_BELOW := 60.0
## Below this condition the building stops providing (beds, storage, workshop).
const SUSPEND_BELOW := 20.0
## Repair materials: 10% of the last stage, at least one unit of each item.
const REPAIR_FRACTION := 0.1
const REPAIR_HOURS := 1.0
const CONDITION_PRECISION := 4
## carpentry needs a saw; masonry and digging a pick. Masonry and digging may
## fall back to bare hands at half power when no pick exists at all.
const TOOL_FOR_SKILL := {
	"carpentry": "saw",
	"masonry": "pick",
	"digging": "pick",
}
const BARE_HANDS_POWER := 0.5


func _init() -> void:
	id = "construction"
	cadence = DT


func register_commands(registry: CommandRegistry) -> void:
	registry.register("stake_site", _validate_stake_site, _apply_stake_site)
	registry.register("cancel_site", _validate_cancel_site, _apply_cancel_site)
	registry.register("place_complete", _validate_place_complete, _apply_place_complete)


# --- public helpers ----------------------------------------------------------

## Ids of sites of a design (alias resolved), newest last. state "" matches all.
static func sites_of(world: SimWorld, design: String, state := "") -> Array[int]:
	var wanted := Defs.design_id(design)
	var out: Array[int] = []
	var sites := world.store("sites")
	for key in sites:
		var record: Dictionary = sites[key]
		if str(record.get("design", "")) != wanted:
			continue
		if state != "" and str(record.get("state", "")) != state:
			continue
		out.append(int(key))
	out.sort()
	return out


## Items still missing for the site's current stage, as item id -> units.
## Empty when the stage is fully supplied (or the site is complete/gone).
static func site_needs(world: SimWorld, site_id: int) -> Dictionary:
	var sites := world.store("sites")
	if not sites.has(site_id):
		return {}
	var site: Dictionary = sites[site_id]
	if str(site.get("state", "")) == "complete":
		return {}
	var design := Defs.design(str(site.get("design", "")))
	var stages: Array = design.get("stages", [])
	var stage := int(site.get("stage", 0))
	if stage < 0 or stage >= stages.size():
		return {}
	var materials: Dictionary = (stages[stage] as Dictionary).get("materials", {})
	var container := int(site.get("delivered", 0))
	var out: Dictionary = {}
	var ids: Array = materials.keys()
	ids.sort()
	for key in ids:
		var need := int(materials[key])
		var have := Items.total_in(world, container, str(key))
		if have < need:
			out[str(key)] = need - have
	return out


## How much of def_id unfinished sites still need, over all their remaining
## stages (less what has been delivered to the current one): stock the village
## sets aside rather than spending elsewhere (the sawpit won't saw these logs).
static func still_needed(world: SimWorld, def_id: String) -> int:
	var total := 0
	var sites := world.store("sites")
	var keys: Array = sites.keys()
	keys.sort()
	for key in keys:
		var site: Dictionary = sites[key]
		if str(site.get("state", "")) == "complete":
			continue
		var stages: Array = Defs.design(str(site.get("design", ""))).get("stages", [])
		var stage := int(site.get("stage", 0))
		for i in range(maxi(stage, 0), stages.size()):
			var need := int(((stages[i] as Dictionary).get("materials", {}) as Dictionary).get(def_id, 0))
			if i == stage:
				need -= Items.total_in(world, int(site.get("delivered", 0)), def_id)
			total += maxi(0, need)
	return total


## The unfinished site whose footprint contains pos (complete buildings are a
## fallback), or 0 when there is none.
static func site_at(world: SimWorld, pos: Vector3) -> int:
	var sites := world.store("sites")
	var keys: Array = sites.keys()
	keys.sort()
	var complete := 0
	for key in keys:
		var site: Dictionary = sites[key]
		if not _contains(site, pos):
			continue
		if str(site.get("state", "")) == "complete":
			if complete == 0:
				complete = int(key)
			continue
		return int(key)
	return complete


## The site's delivered-materials container, or 0 when it has none.
static func site_container(world: SimWorld, site_id: int) -> int:
	var sites := world.store("sites")
	if not sites.has(site_id):
		return 0
	return int((sites[site_id] as Dictionary).get("delivered", 0))


## Half the longer footprint side, used as a reach/radius for jobs.
static func site_radius(world: SimWorld, site_id: int) -> float:
	var sites := world.store("sites")
	if not sites.has(site_id):
		return 0.0
	var half := _site_half(sites[site_id])
	return maxf(half.x, half.y)


## The materials a repair consumes: 10% of the last stage, min 1 unit each.
static func repair_costs(site: Dictionary) -> Dictionary:
	var design := Defs.design(str(site.get("design", "")))
	var stages: Array = design.get("stages", [])
	if stages.is_empty():
		return {}
	var materials: Dictionary = (stages[stages.size() - 1] as Dictionary).get("materials", {})
	var out: Dictionary = {}
	var ids: Array = materials.keys()
	ids.sort()
	for key in ids:
		var n := int(materials[key])
		out[str(key)] = maxi(1, int(ceil(float(n) * REPAIR_FRACTION)))
	return out


## True when a complete building is worn enough to want a repair.
static func needs_repair(world: SimWorld, site_id: int) -> bool:
	var sites := world.store("sites")
	if not sites.has(site_id):
		return false
	var site: Dictionary = sites[site_id]
	if str(site.get("state", "")) != "complete":
		return false
	return float(site.get("condition", 100.0)) < REPAIR_BELOW


## Repair materials still missing from the site's delivered container.
static func repair_needs(world: SimWorld, site_id: int) -> Dictionary:
	if not needs_repair(world, site_id):
		return {}
	var site: Dictionary = world.store("sites")[site_id]
	var costs := repair_costs(site)
	var container := int(site.get("delivered", 0))
	var out: Dictionary = {}
	for key in costs:
		var need := int(costs[key])
		var have := Items.total_in(world, container, str(key))
		if have < need:
			out[str(key)] = need - have
	return out


## Whatever a deliver job should carry to this site: stage materials while it
## is under construction, repair materials once it is complete and worn.
static func delivery_needs(world: SimWorld, site_id: int) -> Dictionary:
	var sites := world.store("sites")
	if not sites.has(site_id):
		return {}
	if str((sites[site_id] as Dictionary).get("state", "")) == "complete":
		return repair_needs(world, site_id)
	return site_needs(world, site_id)


## Consume the repair materials and bring the building back to condition 100.
## Called by a finished repair job; false when they are no longer present.
static func finish_repair(world: SimWorld, site_id: int) -> bool:
	var sites := world.store("sites")
	if not sites.has(site_id):
		return false
	var site: Dictionary = sites[site_id]
	if str(site.get("state", "")) != "complete":
		return false
	if float(site.get("condition", 100.0)) >= REPAIR_BELOW:
		return false
	if not repair_needs(world, site_id).is_empty():
		return false
	var container := int(site.get("delivered", 0))
	var costs := repair_costs(site)
	for key in costs:
		if not _take(world, container, str(key), int(costs[key])):
			return false
	site["condition"] = 100.0
	if bool(site.get("suspended", false)):
		_lift_suspension(world, site_id, site)
	world.emit("building_repaired", {"site": site_id, "design": str(site.get("design", ""))})
	return true


# --- beds --------------------------------------------------------------------

## True when the site is a finished, functioning building that provides beds.
static func is_bed_site(world: SimWorld, site_id: int) -> bool:
	var sites := world.store("sites")
	if not sites.has(site_id):
		return false
	var site: Dictionary = sites[site_id]
	if str(site.get("state", "")) != "complete":
		return false
	if bool(site.get("suspended", false)):
		return false
	return int(site.get("beds", 0)) > 0


## Ids of functioning bed buildings, ascending.
static func bed_sites(world: SimWorld) -> Array[int]:
	var sites := world.store("sites")
	var keys: Array = sites.keys()
	keys.sort()
	var out: Array[int] = []
	for key in keys:
		if is_bed_site(world, int(key)):
			out.append(int(key))
	return out


## The bed building citizen_id should sleep in (0 for the camp ring). Beds are
## handed out in citizen id order across bed buildings in site id order, and a
## citizen keeps the bed recorded on them while it is still valid.
static func free_bed(world: SimWorld, citizen_id: int) -> int:
	var citizens := world.store("citizens")
	if not citizens.has(citizen_id):
		return 0
	var record: Dictionary = citizens[citizen_id]
	var current := int(record.get("bed", 0))
	if current != 0 and is_bed_site(world, current):
		return current
	var rank := -1
	var order := CitizenSystem.present(world)
	for i in order.size():
		if order[i] == citizen_id:
			rank = i
			break
	if rank < 0:
		record["bed"] = 0
		return 0
	var slot := 0
	var sites := world.store("sites")
	for site_id in bed_sites(world):
		var beds := int((sites[site_id] as Dictionary).get("beds", 0))
		if rank < slot + beds:
			record["bed"] = site_id
			return site_id
		slot += beds
	record["bed"] = 0
	return 0


## A point inside the bed building's footprint for this citizen, offset a little
## from the centre and rotated with the building.
static func bed_spot(world: SimWorld, site_id: int, citizen_id: int) -> Vector3:
	var sites := world.store("sites")
	if not sites.has(site_id):
		return CitizenSystem.settlement_pos(world)
	var site: Dictionary = sites[site_id]
	var centre := Items.vec(site.get("pos", []))
	var half := _site_half(site)
	var radius := maxf(0.0, minf(half.x, half.y) - 0.5) * 0.45
	var angle := float(citizen_id) * 2.399963
	var local_x := cos(angle) * radius
	var local_y := sin(angle) * radius
	var rot := float(site.get("rot", 0.0))
	var c := cos(rot)
	var s := sin(rot)
	return Vector3(
		centre.x + local_x * c - local_y * s,
		centre.y,
		centre.z + local_x * s + local_y * c)



## Create a finished building directly. Used by founding (the camp sawpit) and
## by legacy save migration; never offered to the player.
static func place_complete(world: SimWorld, design: String, pos: Vector3, rot := 0.0) -> int:
	var design_id := Defs.design_id(design)
	var definition := Defs.design(design_id)
	if definition.is_empty():
		return 0
	var sites := world.store("sites")
	var site_id: int = world.ids.next()
	var stages: Array = definition.get("stages", [])
	var fp := _footprint(definition)
	var site: Dictionary = {
		"design": design_id,
		"pos": Items.arr(pos),
		"rot": float(rot),
		"stage": stages.size(),
		"delivered": 0,
		"work": 0.0,
		"condition": 100.0,
		"state": "complete",
		"built_tick": world.clock.tick,
		"footprint": [fp.x, fp.y],
	}
	sites[site_id] = site
	_apply_provides(world, site_id, site, definition)
	world.emit("building_built", {"site": site_id, "design": design_id})
	return site_id


## Consume the stage materials and advance one stage; called by a finished
## build job. Returns false when the stage is no longer ready.
static func complete_stage(world: SimWorld, site_id: int, stage_index: int) -> bool:
	var sites := world.store("sites")
	if not sites.has(site_id):
		return false
	var site: Dictionary = sites[site_id]
	if str(site.get("state", "")) == "complete":
		return false
	if int(site.get("stage", 0)) != stage_index:
		return false
	var design := Defs.design(str(site.get("design", "")))
	var stages: Array = design.get("stages", [])
	if stage_index < 0 or stage_index >= stages.size():
		return false
	var materials: Dictionary = (stages[stage_index] as Dictionary).get("materials", {})
	var container := int(site.get("delivered", 0))
	var ids: Array = materials.keys()
	ids.sort()
	for key in ids:
		if Items.total_in(world, container, str(key)) < int(materials[key]):
			return false
	for key in ids:
		_take(world, container, str(key), int(materials[key]))
	site["stage"] = stage_index + 1
	site["work"] = 0.0
	site["state"] = "building"
	world.emit("site_stage", {"site": site_id, "stage": stage_index + 1})
	if int(site["stage"]) >= stages.size():
		site["state"] = "complete"
		site["condition"] = 100.0
		site["built_tick"] = world.clock.tick
		_apply_provides(world, site_id, site, design)
		world.emit("building_built", {"site": site_id, "design": str(site.get("design", ""))})
	return true


# --- commands ----------------------------------------------------------------

func _validate_stake_site(world: SimWorld, cmd: SimCommand) -> String:
	var design_id := Defs.design_id(str(cmd.args.get("design", "")))
	var design := Defs.design(design_id)
	if design.is_empty():
		return "unknown design: %s" % str(cmd.args.get("design", ""))
	# M6: a design is staked by someone who holds it (or from a record).
	var unknown := KnowledgeSystem.can_stake(world, design_id)
	if unknown != "":
		return unknown
	var geo := _stake_geometry(design, cmd)
	var is_line := not (design.get("line", {}) as Dictionary).is_empty()
	if is_line:
		if not (cmd.args.has("from") and cmd.args.has("to")):
			return "a channel is staked from one end to the other"
		var reason := KnowledgeSystem.validate_line(world, design_id,
			Items.vec(cmd.args.get("from", [])), Items.vec(cmd.args.get("to", [])))
		if reason != "":
			return reason
	var pos: Vector3 = geo["pos"]
	var rot: float = geo["rot"]
	var half: Vector2 = geo["half"]
	if not is_line and not SimNav.shared().is_walkable(pos):
		return "site is not walkable"

	var sites := world.store("sites")
	for key in sites:
		var other: Dictionary = sites[key]
		# Channels join each other end to side, so lines may touch lines.
		if is_line and IrrigationSystem.is_line(other):
			continue
		if _rects_overlap(pos, half, rot, Items.vec(other.get("pos", [])), _site_half(other), float(other.get("rot", 0.0))):
			return "site overlaps site %d" % int(key)

	var containers := world.store("containers")
	for container_id in Items.stockpiles(world):
		var record: Dictionary = containers[container_id]
		if _rect_circle_overlap(pos, half, rot, Items.vec(record.get("pos", [])), float(record.get("radius", 0.0))):
			return "site overlaps stockpile %d" % container_id
	if not is_line:
		# (validate_line already keeps channels off fields, end beside them.)
		var field := FarmSystem.overlaps_field(world, pos, _rotated_half(half, rot))
		if field != 0:
			return "site overlaps field %d" % field
	return ""


## Centre, rotation (radians, sim convention: local x = (cos, sin) in x/z) and
## half extents of a site about to be staked. Line designs span from..to.
static func _stake_geometry(design: Dictionary, cmd: SimCommand) -> Dictionary:
	var line: Dictionary = design.get("line", {})
	if line.is_empty() or not (cmd.args.has("from") and cmd.args.has("to")):
		return {"pos": Items.vec(cmd.args.get("pos", [])), "rot": float(cmd.args.get("rot", 0.0)),
			"half": _footprint(design) * 0.5, "length": 0.0}
	var from := Items.vec(cmd.args.get("from", []))
	var to := Items.vec(cmd.args.get("to", []))
	var d := Vector2(to.x - from.x, to.z - from.z)
	var length := maxf(0.5, d.length())
	return {"pos": from.lerp(to, 0.5), "rot": atan2(d.y, d.x),
		"half": Vector2(length * 0.5, float(line.get("width", 1.0)) * 0.5), "length": length}


## Axis-aligned half extents of a rotated footprint (for field overlap tests).
static func _rotated_half(half: Vector2, rot: float) -> Vector2:
	var c := absf(cos(rot))   # site rot is in radians
	var s := absf(sin(rot))
	return Vector2(half.x * c + half.y * s, half.x * s + half.y * c)


func _apply_stake_site(world: SimWorld, cmd: SimCommand) -> void:
	var design_id := Defs.design_id(str(cmd.args.get("design", "")))
	var design := Defs.design(design_id)
	var geo := _stake_geometry(design, cmd)
	var pos: Vector3 = geo["pos"]
	var rot: float = geo["rot"]
	var half: Vector2 = geo["half"]
	var sites := world.store("sites")
	var site_id: int = world.ids.next()
	var container := Items.make_container(
		world, "site", pos, maxf(half.x, half.y), SITE_STACKS, site_id,
		str(design.get("name", design_id)))
	sites[site_id] = {
		"design": design_id,
		"pos": Items.arr(pos),
		"rot": rot,
		"stage": 0,
		"delivered": container,
		"work": 0.0,
		"condition": 0.0,
		"state": "staked",
		"built_tick": 0,
		"footprint": [half.x * 2.0, half.y * 2.0],
	}
	if float(geo["length"]) > 0.0:
		var from := Items.vec(cmd.args.get("from", []))
		var to := Items.vec(cmd.args.get("to", []))
		sites[site_id]["ends"] = [Items.arr(from), Items.arr(to)]
	KnowledgeSystem.experiment_staked(world, design_id, site_id)
	world.emit("site_staked", {"site": site_id, "design": design_id, "pos": Items.arr(pos)})


func _validate_cancel_site(world: SimWorld, cmd: SimCommand) -> String:
	var site_id := int(cmd.args.get("site", 0))
	var sites := world.store("sites")
	if not sites.has(site_id):
		return "no such site"
	if str((sites[site_id] as Dictionary).get("state", "")) == "complete":
		return "site is already complete"
	return ""


func _apply_cancel_site(world: SimWorld, cmd: SimCommand) -> void:
	var site_id := int(cmd.args.get("site", 0))
	var sites := world.store("sites")
	var site: Dictionary = sites[site_id]
	var pos := Items.vec(site.get("pos", []))
	var container := int(site.get("delivered", 0))
	if container != 0 and world.store("containers").has(container):
		var ids := Items.stacks_in(world, container)
		for item_id in ids:
			Items.move_to_ground(world, item_id, pos)
		world.store("containers").erase(container)
	sites.erase(site_id)
	world.emit("site_cancelled", {"site": site_id, "pos": Items.arr(pos)})


func _validate_place_complete(_world: SimWorld, cmd: SimCommand) -> String:
	if cmd.actor != 0:
		return "place_complete is a system command"
	if Defs.design(str(cmd.args.get("design", ""))).is_empty():
		return "unknown design: %s" % str(cmd.args.get("design", ""))
	return ""


func _apply_place_complete(world: SimWorld, cmd: SimCommand) -> void:
	place_complete(world, str(cmd.args.get("design", "")), Items.vec(cmd.args.get("pos", [])),
		float(cmd.args.get("rot", 0.0)))


# --- tick --------------------------------------------------------------------

func tick(world: SimWorld) -> void:
	var sites := world.store("sites")
	var keys: Array = sites.keys()
	keys.sort()
	for key in keys:
		var site_id := int(key)
		var site: Dictionary = sites[key]
		if str(site.get("state", "")) == "complete":
			_decay_and_repair(world, site_id, site)
			continue
		var design := Defs.design(str(site.get("design", "")))
		var stages: Array = design.get("stages", [])
		var stage := int(site.get("stage", 0))
		if stage < 0 or stage >= stages.size():
			continue
		var stage_def: Dictionary = stages[stage]
		var missing := site_needs(world, site_id)
		if not missing.is_empty():
			_keep_delivering(world, site_id, site, missing)
			continue
		site["state"] = "building"
		_keep_building(world, site_id, site, stage_def, stage)


## Wear a finished building down by its decay, suspend its provides when it is
## nearly ruined, and keep a repair job while it is below 60.
static func _decay_and_repair(world: SimWorld, site_id: int, site: Dictionary) -> void:
	var design := Defs.design(str(site.get("design", "")))
	var decay := float(design.get("decay_per_day", 0.0))
	if decay > 0.0:
		var tpd := maxf(1.0, float(world.clock.ticks_per_day))
		var condition := maxf(0.0, float(site.get("condition", 100.0)) - decay * float(DT) / tpd)
		site["condition"] = _q(condition)
	var condition := float(site.get("condition", 100.0))
	var suspended := condition < SUSPEND_BELOW
	if suspended:
		if not bool(site.get("suspended", false)):
			site["suspended"] = true
		_apply_suspension(world, site_id, site)
	elif bool(site.get("suspended", false)):
		_lift_suspension(world, site_id, site)
	if condition >= REPAIR_BELOW:
		return
	_keep_repairing(world, site_id, site)


## Repair first needs its materials in the site container (ordinary deliver
## jobs), then one build-like work step on a "repair" job.
static func _keep_repairing(world: SimWorld, site_id: int, site: Dictionary) -> void:
	if _has_repair_job(world, site_id):
		return
	var missing := repair_needs(world, site_id)
	if not missing.is_empty():
		_ensure_repair_container(world, site_id, site)
		_keep_delivering(world, site_id, site, missing)
		return
	var design := Defs.design(str(site.get("design", "")))
	var stages: Array = design.get("stages", [])
	var stage_def: Dictionary = stages[stages.size() - 1] if not stages.is_empty() else {}
	var skill := str(stage_def.get("skill", ""))
	var pos := Items.vec(site.get("pos", []))
	var travel := JobSystem._flat_dist(CitizenSystem.settlement_pos(world), pos)
	JobSystem.create_job(world, "repair", {
		"pos": pos,
		"target": site_id,
		"stage": "to_tool",
		"skill": skill,
		"tool": str(TOOL_FOR_SKILL.get(skill, "")),
		"work_needed": JobSystem.work_seconds(world, REPAIR_HOURS),
		"priority": REPAIR_PRIORITY,
		"timeout": JobSystem._timeout_for(world, travel + JOB_TRAVEL_SLACK, REPAIR_HOURS + 6.0),
	})


## A complete building may predate having a site container (founding, legacy
## migration); repairs need one to hold the delivered materials.
static func _ensure_repair_container(world: SimWorld, site_id: int, site: Dictionary) -> void:
	var container := int(site.get("delivered", 0))
	if container != 0 and world.store("containers").has(container):
		return
	var pos := Items.vec(site.get("pos", []))
	var half := _site_half(site)
	var design := Defs.design(str(site.get("design", "")))
	site["delivered"] = Items.make_container(
		world, "site", pos, maxf(half.x, half.y), SITE_STACKS, site_id,
		str(design.get("name", site.get("design", ""))))


# --- suspension --------------------------------------------------------------

## Below condition 20 the building stops providing: storage accepts nothing new
## and the workshop is skipped. Beds are filtered by is_bed_site/suspended.
static func _apply_suspension(world: SimWorld, _site_id: int, site: Dictionary) -> void:
	var stockpile := int(site.get("stockpile", 0))
	var containers := world.store("containers")
	if stockpile != 0 and containers.has(stockpile):
		var record: Dictionary = containers[stockpile]
		if not site.has("stockpile_stacks"):
			site["stockpile_stacks"] = int(record.get("max_stacks", 0))
		record["max_stacks"] = Items.stacks_in(world, stockpile).size()
	var workshop := int(site.get("workshop", 0))
	var workshops := world.store("workshops")
	if workshop != 0 and workshops.has(workshop):
		(workshops[workshop] as Dictionary)["suspended"] = true


static func _lift_suspension(world: SimWorld, _site_id: int, site: Dictionary) -> void:
	site["suspended"] = false
	var stockpile := int(site.get("stockpile", 0))
	var containers := world.store("containers")
	if stockpile != 0 and containers.has(stockpile) and site.has("stockpile_stacks"):
		(containers[stockpile] as Dictionary)["max_stacks"] = int(site["stockpile_stacks"])
	site.erase("stockpile_stacks")
	var workshop := int(site.get("workshop", 0))
	var workshops := world.store("workshops")
	if workshop != 0 and workshops.has(workshop):
		(workshops[workshop] as Dictionary).erase("suspended")


## One deliver job per missing item keeps the site's container filling without
## flooding the board (each job carries as much as a pair of hands will hold).
static func _keep_delivering(world: SimWorld, site_id: int, site: Dictionary, missing: Dictionary) -> void:
	if _has_build_job(world, site_id) or _has_repair_job(world, site_id):
		# The claimant carries the build job through stages and fetches the
		# next batch themselves; a competing deliver job would only race it.
		return
	var ids: Array = missing.keys()
	ids.sort()
	var site_pos := Items.vec(site.get("pos", []))
	for key in ids:
		var def_id := str(key)
		if _has_deliver_job(world, site_id, def_id):
			continue
		var stack := WorkshopSystem._find_stockpiled(world, [def_id], site_pos)
		if stack == 0:
			continue
		var stack_pos := Items.slot_position(world, stack)
		var travel := JobSystem._flat_dist(CitizenSystem.settlement_pos(world), stack_pos) \
			+ JobSystem._flat_dist(stack_pos, site_pos)
		JobSystem.create_job(world, "deliver", {
			"pos": stack_pos,
			"item": stack,
			"def": def_id,
			"target": site_id,
			"stage": "to_item",
			"skill": "hauling",
			"priority": DELIVER_PRIORITY,
			"timeout": JobSystem._timeout_for(world, travel + JOB_TRAVEL_SLACK, 0.0),
		})


func _keep_building(world: SimWorld, site_id: int, site: Dictionary, stage_def: Dictionary, stage: int) -> void:
	if _has_build_job(world, site_id):
		return
	var skill := str(stage_def.get("skill", ""))
	var hours := float(stage_def.get("work_hours", 1.0)) * _length_scale(site)
	var site_pos := Items.vec(site.get("pos", []))
	var travel := JobSystem._flat_dist(CitizenSystem.settlement_pos(world), site_pos)
	JobSystem.create_job(world, "build", {
		"pos": site_pos,
		"target": site_id,
		"stage": "to_tool",
		"skill": skill,
		"tool": str(TOOL_FOR_SKILL.get(skill, "")),
		"work_needed": JobSystem.work_seconds(world, hours),
		"priority": BUILD_PRIORITY,
		"timeout": JobSystem._timeout_for(world, travel + JOB_TRAVEL_SLACK, hours),
		"index": stage,
	})


static func _has_deliver_job(world: SimWorld, site_id: int, def_id: String) -> bool:
	var jobs := world.store("jobs")
	for key in jobs:
		var job: Dictionary = jobs[key]
		if str(job.get("kind", "")) != "deliver":
			continue
		if int(job.get("target", 0)) != site_id:
			continue
		if str(job.get("def", "")) == def_id:
			return true
	return false


static func _has_build_job(world: SimWorld, site_id: int) -> bool:
	var jobs := world.store("jobs")
	for key in jobs:
		var job: Dictionary = jobs[key]
		if str(job.get("kind", "")) == "build" and int(job.get("target", 0)) == site_id:
			return true
	return false


static func _has_repair_job(world: SimWorld, site_id: int) -> bool:
	var jobs := world.store("jobs")
	for key in jobs:
		var job: Dictionary = jobs[key]
		if str(job.get("kind", "")) == "repair" and int(job.get("target", 0)) == site_id:
			return true
	return false


## Round a condition to the precision JSON preserves, so a saved world resumes
## with the exact same number.
static func _q(value: float) -> float:
	return String.num(value, CONDITION_PRECISION).to_float()


# --- provides ----------------------------------------------------------------

static func _apply_provides(world: SimWorld, site_id: int, site: Dictionary, design: Dictionary) -> void:
	var provides: Dictionary = design.get("provides", {})
	var pos := Items.vec(site.get("pos", []))
	if provides.has("beds"):
		site["beds"] = int(provides["beds"])
	if provides.has("storage_stacks"):
		var half := _footprint(design) * 0.5
		var radius := maxf(2.0, maxf(half.x, half.y))
		var stockpile := Items.make_container(
			world, "stockpile", pos, radius, int(provides["storage_stacks"]), -1,
			str(design.get("name", site.get("design", ""))))
		site["stockpile"] = stockpile
		# Under a roof food keeps twice as long (FoodSystem).
		(world.store("containers")[stockpile] as Dictionary)["sheltered"] = true
		world.emit("stockpile_staked", {"id": stockpile})
	if provides.has("workshop"):
		var workshop := WorkshopSystem.place(world, str(provides["workshop"]), pos)
		if workshop != 0:
			site["workshop"] = workshop
	if bool(provides.get("hearth", false)):
		world.flags["hearth"] = site_id
	if bool(provides.get("drying", false)):
		site["drying"] = true


## Remove count units of def_id from the container; false if it is short.
static func _take(world: SimWorld, container_id: int, def_id: String, count: int) -> bool:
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


# --- geometry ----------------------------------------------------------------

## A line site's work scales with its staked length against the nominal one.
static func _length_scale(site: Dictionary) -> float:
	var design := Defs.design(str(site.get("design", "")))
	if (design.get("line", {}) as Dictionary).is_empty():
		return 1.0
	var nominal := _footprint(design).x
	var fp: Array = site.get("footprint", [])
	if fp.size() < 2 or nominal <= 0.0:
		return 1.0
	return clampf(float(fp[0]) / nominal, 0.25, 4.0)


static func _footprint(design: Dictionary) -> Vector2:
	var fp: Array = design.get("footprint", [1.0, 1.0])
	if fp.size() < 2:
		return Vector2.ONE
	return Vector2(maxf(0.5, float(fp[0])), maxf(0.5, float(fp[1])))


static func _site_half(site: Dictionary) -> Vector2:
	var fp: Array = site.get("footprint", [])
	if fp.size() >= 2:
		return Vector2(maxf(0.5, float(fp[0])) * 0.5, maxf(0.5, float(fp[1])) * 0.5)
	return _footprint(Defs.design(str(site.get("design", "")))) * 0.5


## pos moved just outside any building footprint it falls in (plus margin), on
## the side facing `from`. hot_only: only fires (a working hearth) — job walks
## keep their reach, but nobody should stand in the flames.
static func clear_spot(world: SimWorld, pos: Vector3, from: Vector3, hot_only := false, margin := 0.7) -> Vector3:
	var sites := world.store("sites")
	var out := pos
	for key in sites:
		var site: Dictionary = sites[key]
		if not (site.get("line", {}) as Dictionary).is_empty() or str(site.get("design", "")) in ["channel", "test_channel"]:
			continue
		var design := Defs.design(str(site.get("design", "")))
		var hot := bool((design.get("provides", {}) as Dictionary).get("hearth", false))
		if hot_only and not hot:
			continue
		if not hot and str(site.get("state", "")) != "complete" and int(site.get("stage", 0)) == 0:
			continue   # bare stakes: walk across them
		var centre := Items.vec(site.get("pos", []))
		var half := _site_half(site) + Vector2(margin, margin)
		var local := _local(Vector3(out.x - centre.x, 0.0, out.z - centre.z), float(site.get("rot", 0.0)))
		if absf(local.x) > half.x or absf(local.y) > half.y:
			continue
		# Step out along the line toward `from`, to the footprint's edge.
		var rot := float(site.get("rot", 0.0))
		var dir := _local(Vector3(from.x - centre.x, 0.0, from.z - centre.z), rot)
		if dir.length_squared() < 0.01:
			dir = local
		if dir.length_squared() < 0.01:
			dir = Vector2(1.0, 0.0)
		dir = dir.normalized()
		var t := INF
		if absf(dir.x) > 0.001:
			t = half.x / absf(dir.x)
		if absf(dir.y) > 0.001:
			t = minf(t, half.y / absf(dir.y))
		var l := dir * t
		var c := cos(rot)
		var s := sin(rot)
		out = Vector3(centre.x + l.x * c - l.y * s, out.y, centre.z + l.x * s + l.y * c)
	return out


static func _contains(site: Dictionary, pos: Vector3) -> bool:
	var centre := Items.vec(site.get("pos", []))
	var half := _site_half(site)
	var local := _local(Vector3(pos.x - centre.x, 0.0, pos.z - centre.z), float(site.get("rot", 0.0)))
	return absf(local.x) <= half.x and absf(local.y) <= half.y


## World offset rotated into the site's local frame (x = width, y = depth).
static func _local(offset: Vector3, rot: float) -> Vector2:
	var c := cos(rot)
	var s := sin(rot)
	return Vector2(offset.x * c + offset.z * s, -offset.x * s + offset.z * c)


## Separating-axis test for two rotated rectangles on the ground plane.
static func _rects_overlap(a_pos: Vector3, a_half: Vector2, a_rot: float,
		b_pos: Vector3, b_half: Vector2, b_rot: float) -> bool:
	var ac := Vector2(cos(a_rot), sin(a_rot))
	var az := Vector2(-sin(a_rot), cos(a_rot))
	var bc := Vector2(cos(b_rot), sin(b_rot))
	var bz := Vector2(-sin(b_rot), cos(b_rot))
	var axes: Array[Vector2] = [ac, az, bc, bz]
	var delta := Vector2(b_pos.x - a_pos.x, b_pos.z - a_pos.z)
	for axis in axes:
		var ra := a_half.x * absf(ac.dot(axis)) + a_half.y * absf(az.dot(axis))
		var rb := b_half.x * absf(bc.dot(axis)) + b_half.y * absf(bz.dot(axis))
		if absf(delta.dot(axis)) > ra + rb:
			return false
	return true


## Rectangle (pos/half/rot) against a stockpile circle.
static func _rect_circle_overlap(pos: Vector3, half: Vector2, rot: float,
		centre: Vector3, radius: float) -> bool:
	var local := _local(Vector3(centre.x - pos.x, 0.0, centre.z - pos.z), rot)
	var closest := Vector2(
		clampf(local.x, -half.x, half.x),
		clampf(local.y, -half.y, half.y))
	return local.distance_to(closest) <= radius
