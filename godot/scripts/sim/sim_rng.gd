class_name SimRng
extends RefCounted

## Deterministic random stream for the simulation. Holds its own
## RandomNumberGenerator so the simulation never touches the global RNG, and can
## be saved and restored exactly through to_dict()/from_dict().

const FNV_OFFSET := 2166136261
const FNV_PRIME := 16777619
const U32_RANGE := 4294967296.0

var seed_value: int
var _rng: RandomNumberGenerator


func _init(p_seed: int = 0) -> void:
	_rng = RandomNumberGenerator.new()
	_rng.seed = p_seed
	seed_value = p_seed


## Uniform float in [0, 1).
func randf() -> float:
	return _rng.randf()


## Uniform float in [from, to].
func randf_range(from: float, to: float) -> float:
	return _rng.randf_range(from, to)


## Uniform int in [from, to].
func randi_range(from: int, to: int) -> int:
	return _rng.randi_range(from, to)


## True with probability p.
func chance(p: float) -> bool:
	return randf() < p


## A random element of arr, or null when arr is empty.
func pick(arr: Array) -> Variant:
	if arr.is_empty():
		return null
	return arr[randi_range(0, arr.size() - 1)]


## The generator's internal state, for exact save/restore.
func get_state() -> int:
	return _rng.state


func set_state(s: int) -> void:
	_rng.state = s


## 64-bit values are stored as strings: JSON numbers are doubles and would
## lose precision, breaking determinism after a load.
func to_dict() -> Dictionary:
	return {"seed": str(seed_value), "state": str(get_state())}


static func from_dict(d: Dictionary) -> SimRng:
	var rng := SimRng.new(String(str(d.get("seed", "0"))).to_int())
	rng.set_state(String(str(d.get("state", "0"))).to_int())
	return rng


## FNV-1a 32-bit over the eight bytes of each int value.
static func mix(values: Array) -> int:
	var h: int = FNV_OFFSET
	for v in values:
		var n: int = int(v)
		for i in 8:
			var byte: int = (n >> (8 * i)) & 0xFF
			h = ((h ^ byte) * FNV_PRIME) & 0xFFFFFFFF
	return h


## FNV-1a 32-bit over the UTF-8 bytes of s.
static func hash_string(s: String) -> int:
	var h: int = FNV_OFFSET
	var bytes: PackedByteArray = s.to_utf8_buffer()
	for byte in bytes:
		h = ((h ^ byte) * FNV_PRIME) & 0xFFFFFFFF
	return h


## Stateless roll in [0, 1) for a (world, stream, entity, tick) coordinate.
static func roll(world_seed: int, stream: int, entity_id: int, tick: int) -> float:
	return float(mix([world_seed, stream, entity_id, tick])) / U32_RANGE
