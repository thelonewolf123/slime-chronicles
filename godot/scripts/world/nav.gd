class_name Nav
extends Node
## Grid pathfinding over the baked nav.bin. Cell (i, j) sits at
## x = -half + i*step, z = -half + j*step. 0 = blocked, 1 = open, 2 = rough.

const NAV_PATH := "res://data/world/nav.bin"
const META_PATH := "res://data/world/meta.json"
const CACHE_MAX := 64
const CACHE_TTL_MS := 3000

var size: int = 601
var half: float = 600.0
var step: float = 2.0
var nav_data := PackedByteArray()

var _astar: AStarGrid2D = null
var _cache: Dictionary = {}      ## Vector4i(from.x, from.y, to.x, to.y) -> {t, p}


func _ready() -> void:
	_load_data()
	Game.nav = self


# --- data --------------------------------------------------------------------

func _load_data() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(META_PATH))
	if typeof(parsed) == TYPE_DICTIONARY:
		var meta: Dictionary = parsed
		half = float(meta.get("half", 600))
		step = float(meta.get("step", 2))
		size = int(meta.get("size", 601))
	nav_data = FileAccess.get_file_as_bytes(NAV_PATH)
	_build_astar()


func _build_astar() -> void:
	_astar = AStarGrid2D.new()
	_astar.region = Rect2i(0, 0, size, size)
	_astar.cell_size = Vector2(1, 1)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.update()

	for j in size:
		for i in size:
			var v := _value(i, j)
			var p := Vector2i(i, j)
			if v == 0:
				_astar.set_point_solid(p, true)
			elif v == 2:
				_astar.set_point_weight_scale(p, 2.5)


func _value(i: int, j: int) -> int:
	i = clampi(i, 0, size - 1)
	j = clampi(j, 0, size - 1)
	var idx := j * size + i
	if idx < 0 or idx >= nav_data.size():
		return 0
	return nav_data[idx]


# --- coordinates -------------------------------------------------------------

## World position -> grid cell, clamped to the map.
func cell_of(p: Vector3) -> Vector2i:
	var i := int(roundf((p.x + half) / step))
	var j := int(roundf((p.z + half) / step))
	return Vector2i(clampi(i, 0, size - 1), clampi(j, 0, size - 1))


## Grid cell -> world position, with terrain height from the World.
func world_of(c: Vector2i) -> Vector3:
	var x := -half + float(c.x) * step
	var z := -half + float(c.y) * step
	return Vector3(x, Game.height_at(x, z), z)


func is_walkable(p: Vector3) -> bool:
	if nav_data.is_empty():
		return false
	var c := cell_of(p)
	return _value(c.x, c.y) != 0


## Spiral outward from c for the nearest open/rough cell. Returns c if none.
func nearest_walkable(c: Vector2i, max_r := 6) -> Vector2i:
	if _value(c.x, c.y) != 0:
		return c
	for r in range(1, max_r + 1):
		# Top and bottom rows of the ring.
		for i in range(c.x - r, c.x + r + 1):
			if _in_bounds(i, c.y - r) and _value(i, c.y - r) != 0:
				return Vector2i(i, c.y - r)
			if _in_bounds(i, c.y + r) and _value(i, c.y + r) != 0:
				return Vector2i(i, c.y + r)
		# Left and right columns, excluding the corners already checked.
		for j in range(c.y - r + 1, c.y + r):
			if _in_bounds(c.x - r, j) and _value(c.x - r, j) != 0:
				return Vector2i(c.x - r, j)
			if _in_bounds(c.x + r, j) and _value(c.x + r, j) != 0:
				return Vector2i(c.x + r, j)
	return c


func _in_bounds(i: int, j: int) -> bool:
	return i >= 0 and j >= 0 and i < size and j < size


# --- pathfinding -------------------------------------------------------------

func find_path(from: Vector3, to: Vector3, max_len := 400) -> PackedVector3Array:
	if _astar == null or nav_data.is_empty():
		return PackedVector3Array()

	var from_cell := nearest_walkable(cell_of(from))
	var to_cell := nearest_walkable(cell_of(to))

	var key := Vector4i(from_cell.x, from_cell.y, to_cell.x, to_cell.y)
	var now := Time.get_ticks_msec()
	var cached = _cache.get(key)
	if cached != null and now - int(cached.t) <= CACHE_TTL_MS:
		return (cached.p as PackedVector3Array).duplicate()
	_cache.erase(key)

	var ids := _astar.get_id_path(from_cell, to_cell, true)
	if ids.size() == 0 or ids.size() > max_len:
		return PackedVector3Array()

	var pts: Array[Vector3] = []
	for id in ids:
		pts.append(world_of(id))

	var out := _string_pull(pts)
	if is_walkable(to):
		out[out.size() - 1] = to

	_cache[key] = {"t": now, "p": out.duplicate()}
	if _cache.size() > CACHE_MAX:
		_cache.erase(_cache.keys()[0])
	return out


## Drop a point when the last kept point can see the one after it directly.
func _string_pull(pts: Array[Vector3]) -> PackedVector3Array:
	var out := PackedVector3Array()
	if pts.is_empty():
		return out
	out.append(pts[0])
	var anchor := 0
	for i in range(1, pts.size() - 1):
		if not _line_walkable(pts[anchor], pts[i + 1]):
			out.append(pts[i])
			anchor = i
	if pts.size() > 1:
		out.append(pts[pts.size() - 1])
	return out


## True when a straight line between a and b stays on walkable cells.
func _line_walkable(a: Vector3, b: Vector3) -> bool:
	var d := a.distance_to(b)
	if d <= 0.001:
		return is_walkable(a)
	var steps := int(ceilf(d))
	for k in steps + 1:
		var t := float(k) / float(steps)
		if not is_walkable(a.lerp(b, t)):
			return false
	return true
