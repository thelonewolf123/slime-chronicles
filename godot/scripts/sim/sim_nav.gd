class_name SimNav
extends RefCounted

## Headless navigation for the simulation. Loads the baked nav.bin / meta.json
## with the same cell maths as scripts/world/nav.gd, but without a scene tree,
## engine time or the World node. The nav data is immutable, so the one shared
## instance is safe to use everywhere.

const NAV_PATH := "res://data/world/nav.bin"
const META_PATH := "res://data/world/meta.json"
const SNAP_RADIUS := 6

static var _shared: SimNav = null

var size: int = 601
var half: float = 600.0
var step: float = 2.0
var nav_data := PackedByteArray()

var _astar: AStarGrid2D = null


## The lazily built shared instance. The simulation data never changes, so
## callers may keep using the same object for the whole process.
static func shared() -> SimNav:
	if _shared == null:
		_shared = SimNav.new()
		_shared._load()
	return _shared


func _load() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(META_PATH))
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
				_astar.set_point_weight_scale(p, 2.0)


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


## Grid cell -> world position (y is left at zero; the sim works in x/z).
func world_of(c: Vector2i) -> Vector3:
	return Vector3(-half + float(c.x) * step, 0.0, -half + float(c.y) * step)


func is_walkable(p: Vector3) -> bool:
	if nav_data.is_empty():
		return false
	var c := cell_of(p)
	return _value(c.x, c.y) != 0


## Spiral outward from c for the nearest open/rough cell, within max_r.
func nearest_walkable(c: Vector2i, max_r: int = SNAP_RADIUS) -> Vector2i:
	if _value(c.x, c.y) != 0:
		return c
	for r in range(1, max_r + 1):
		for i in range(c.x - r, c.x + r + 1):
			if _in_bounds(i, c.y - r) and _value(i, c.y - r) != 0:
				return Vector2i(i, c.y - r)
			if _in_bounds(i, c.y + r) and _value(i, c.y + r) != 0:
				return Vector2i(i, c.y + r)
		for j in range(c.y - r + 1, c.y + r):
			if _in_bounds(c.x - r, j) and _value(c.x - r, j) != 0:
				return Vector2i(c.x - r, j)
			if _in_bounds(c.x + r, j) and _value(c.x + r, j) != 0:
				return Vector2i(c.x + r, j)
	return c


func _in_bounds(i: int, j: int) -> bool:
	return i >= 0 and j >= 0 and i < size and j < size


# --- pathfinding -------------------------------------------------------------

## String-pulled waypoints as [[x, z], ...], starting after from and ending at
## to. An empty array means there is no path (citizens then walk straight).
func find_path(from: Vector3, to: Vector3, max_len: int = 400) -> Array:
	if _astar == null or nav_data.is_empty():
		return []

	var from_cell := nearest_walkable(cell_of(from))
	var to_cell := nearest_walkable(cell_of(to))
	var ids := _astar.get_id_path(from_cell, to_cell, true)
	if ids.is_empty() or ids.size() > max_len:
		return []

	var pts: Array[Vector2] = []
	for id in ids:
		pts.append(Vector2(-half + float(id.x) * step, -half + float(id.y) * step))

	var pulled := _string_pull(pts)
	# The first point is the citizen's own cell; the path starts after it.
	if not pulled.is_empty():
		pulled.remove_at(0)
	if pulled.is_empty():
		pulled.append(Vector2(to.x, to.z))
	if is_walkable(to):
		pulled[pulled.size() - 1] = Vector2(to.x, to.z)

	var out: Array = []
	for p in pulled:
		out.append([p.x, p.y])
	return out


## Drop a point when the last kept point can see the one after it directly.
func _string_pull(pts: Array[Vector2]) -> Array[Vector2]:
	var out: Array[Vector2] = []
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
func _line_walkable(a: Vector2, b: Vector2) -> bool:
	var d := a.distance_to(b)
	if d <= 0.001:
		return _walkable_at(a)
	var steps := int(ceilf(d / maxf(0.001, step * 0.5)))
	for k in steps + 1:
		var t := float(k) / float(steps)
		if not _walkable_at(a.lerp(b, t)):
			return false
	return true


func _walkable_at(p: Vector2) -> bool:
	var c := Vector2i(
		clampi(int(roundf((p.x + half) / step)), 0, size - 1),
		clampi(int(roundf((p.y + half) / step)), 0, size - 1))
	return _value(c.x, c.y) != 0
