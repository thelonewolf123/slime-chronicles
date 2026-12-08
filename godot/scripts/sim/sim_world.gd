class_name SimWorld
extends RefCounted

## Authoritative simulation state. Pure data; saved whole. Systems read and
## write the world, and nothing here touches the scene tree, engine time or the
## global RNG.

var world_seed: int = 0
var clock: SimClock = SimClock.new()
var ids: IdAllocator = IdAllocator.new()
var flags: Dictionary = {}        ## world facts, e.g. "dam_broken": true (String keys)
var stores: Dictionary = {}       ## store name (String) -> Dictionary of int id -> Dictionary record. Systems keep their entities here until typed classes replace them.
var outbox: Array[Dictionary] = []  ## events produced this tick; not saved
var _streams: Dictionary = {}     ## stream name (String) -> SimRng


func _init(p_seed: int = 0) -> void:
	world_seed = p_seed


## The named random stream, created on first use. Every stream derives from the
## world seed so a reload reproduces the same rolls.
func rng(stream: String) -> SimRng:
	if not _streams.has(stream):
		_streams[stream] = SimRng.new(SimRng.mix([world_seed, SimRng.hash_string(stream)]))
	return _streams[stream] as SimRng


## The store named name, created empty on first use.
func store(name: String) -> Dictionary:
	if not stores.has(name):
		stores[name] = {}
	return stores[name] as Dictionary


## Append an event to this tick's outbox, stamped with the current tick.
func emit(type: String, data: Dictionary = {}) -> void:
	var event: Dictionary = data.duplicate()
	event["type"] = type
	event["tick"] = clock.tick
	outbox.append(event)


func to_dict() -> Dictionary:
	var flag_dict: Dictionary = {}
	for flag_name in _sorted_keys(flags):
		flag_dict[flag_name] = flags[flag_name]
	var store_dicts: Dictionary = {}
	for store_name in _sorted_keys(stores):
		var records: Dictionary = stores[store_name] as Dictionary
		var record_dict: Dictionary = {}
		for record_id in _sorted_keys(records):
			record_dict[str(record_id)] = records[record_id]
		store_dicts[store_name] = record_dict
	var stream_dicts: Dictionary = {}
	for stream_name in _sorted_keys(_streams):
		stream_dicts[stream_name] = (_streams[stream_name] as SimRng).to_dict()
	return {
		"seed": str(world_seed),
		"clock": clock.to_dict(),
		"ids": ids.to_dict(),
		"flags": flag_dict,
		"stores": store_dicts,
		"streams": stream_dicts,
	}


static func from_dict(d: Dictionary) -> SimWorld:
	var clock_data: Dictionary = d.get("clock", {})
	var ids_data: Dictionary = d.get("ids", {})
	var flag_data: Dictionary = d.get("flags", {})
	var store_data: Dictionary = d.get("stores", {})
	var stream_data: Dictionary = d.get("streams", {})
	var world := SimWorld.new(String(str(d.get("seed", "0"))).to_int())
	world.clock = SimClock.from_dict(clock_data)
	world.ids = IdAllocator.from_dict(ids_data)
	world.flags = flag_data
	for store_name in _sorted_keys(store_data):
		var source: Dictionary = store_data[store_name]
		var records: Dictionary = {}
		for record_key in _sorted_keys(source):
			records[String(str(record_key)).to_int()] = source[record_key]
		world.stores[store_name] = records
	for stream_name in _sorted_keys(stream_data):
		world._streams[stream_name] = SimRng.from_dict(stream_data[stream_name])
	return world


## Stable fingerprint of the whole saved state: same state, same hash.
## The state is normalised through a JSON round trip first (JSON turns every
## number into a float), so a world hashes the same before saving and after loading.
func state_hash() -> String:
	var canonical: Variant = JSON.parse_string(JSON.stringify(to_dict(), "", true))
	return JSON.stringify(canonical, "", true).md5_text()


## Dictionary keys in sorted order, for deterministic output.
static func _sorted_keys(d: Dictionary) -> Array:
	var keys: Array = d.keys()
	keys.sort()
	return keys
