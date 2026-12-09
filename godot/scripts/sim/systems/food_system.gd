class_name FoodSystem
extends SimSystem

## M5 spoilage. Every food stack ages; when it reaches its def's spoil_days it
## rots away (item_spoiled). Food on the ground ages faster, food under a roof
## (a storage shed's stockpile) slower. Age is carried across moves and merged
## by count (Items.blend_age), so shuffling food does not refresh it.

const DT := 450
const GROUND_RATE := 1.5
const SHELTER_RATE := 0.5


func _init() -> void:
	id = "food"
	cadence = DT


func tick(world: SimWorld) -> void:
	var items := world.store("items")
	var containers := world.store("containers")
	var tpd := float(world.clock.ticks_per_day)
	var spoiled: Array[int] = []
	var keys: Array = items.keys()
	keys.sort()
	for key in keys:
		var record: Dictionary = items[key]
		var definition: Dictionary = Defs.item(str(record.get("def", "")))
		var days := float(definition.get("spoil_days", 0.0))
		if days <= 0.0 or str(definition.get("category", "")) != "food":
			continue
		var rate := 1.0
		if str(record.get("loc", "")) == "ground":
			rate = GROUND_RATE
		else:
			var container: Dictionary = containers.get(int(record.get("container", 0)), {})
			if bool(container.get("sheltered", false)):
				rate = SHELTER_RATE
		var age := float(record.get("age", 0.0)) + float(DT) * rate
		record["age"] = snappedf(age, 0.01)
		if age >= days * tpd:
			spoiled.append(int(key))
	for item_id in spoiled:
		var record: Dictionary = items[item_id]
		items.erase(item_id)
		world.emit("item_spoiled", {"id": item_id, "def": str(record.get("def", "")), "count": int(record.get("count", 0))})


## Fraction of shelf life used, 0..1 (1 = about to rot); 0 for non-perishables.
static func freshness_used(record: Dictionary, world: SimWorld) -> float:
	var days := float(Defs.item(str(record.get("def", ""))).get("spoil_days", 0.0))
	if days <= 0.0:
		return 0.0
	return clampf(float(record.get("age", 0.0)) / (days * float(world.clock.ticks_per_day)), 0.0, 1.0)
