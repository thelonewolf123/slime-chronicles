class_name IdAllocator
extends RefCounted

## Hands out sequential entity ids and persists its cursor so ids stay unique
## across saves and reloads.

var next_id: int = 1


## The next free id; the cursor is advanced past it.
func next() -> int:
	var id: int = next_id
	next_id += 1
	return id


func to_dict() -> Dictionary:
	return {"next_id": next_id}


static func from_dict(d: Dictionary) -> IdAllocator:
	var allocator := IdAllocator.new()
	allocator.next_id = int(d.get("next_id", 1))
	return allocator
