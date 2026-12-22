class_name OpalPath
extends RefCounted
## The Opalbuster boss's way round his pillars. They come and go, so the level's navmesh doesn't know them, and feeling his way
## round what he bumped into made him "really easy to avoid" (Drayton, Dec 22 2026). A grid over the pit instead: closed where
## his body doesn't fit, for good beside the pit's own stone and for as long as it stands round each pillar.

const CELL := 0.5
const HALF := 16.0                    # m from the pit's middle
const ROOM := 0.12                    # m he keeps clear of a pillar

var _grid := AStarGrid2D.new()
var _stone := {}                      # cells the pit itself closes
var _shut: Array[Vector2i] = []       # cells the pillars close now
var _known := []                      # ... and which pillars those were
var _middle := Vector3.ZERO
var _body := 1.6                     # his radius


func setup(world: World3D, middle: Vector3, body: float) -> void:
	_middle = middle
	_body = body
	var n := int(HALF * 2.0 / CELL) + 1
	_grid.region = Rect2i(0, 0, n, n)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	var space := world.direct_space_state
	var shape := CylinderShape3D.new()
	shape.radius = _body
	shape.height = 1.4
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1
	for x in n:
		for y in n:
			var at := _at(Vector2i(x, y))
			q.transform.origin = at + Vector3.UP * 1.3
			var floor_ := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at + Vector3.DOWN * 0.6, 1)
			if not space.intersect_shape(q, 1).is_empty() or space.intersect_ray(floor_).is_empty():
				_grid.set_point_solid(Vector2i(x, y))
				_stone[Vector2i(x, y)] = true


## The same pit for one who runs through pillars (his charge): only its stone is in the way.
func bare() -> OpalPath:
	var o := OpalPath.new()
	o._middle = _middle
	o._body = _body
	o._stone = _stone
	o._grid.region = _grid.region
	o._grid.diagonal_mode = _grid.diagonal_mode
	o._grid.update()
	for c: Vector2i in _stone:
		o._grid.set_point_solid(c)
	return o


func _at(c: Vector2i) -> Vector3:
	return _middle + Vector3(c.x * CELL - HALF, 0.0, c.y * CELL - HALF)


func _cell(p: Vector3) -> Vector2i:
	var d := (p - _middle + Vector3(HALF, 0, HALF)) / CELL
	var top := _grid.region.size.x - 1
	return Vector2i(clampi(roundi(d.x), 0, top), clampi(roundi(d.z), 0, top))


func _mark(pillars: Array[OpalPillar]) -> void:
	if _known == pillars:
		return
	_known = pillars.duplicate()
	for c in _shut:
		_grid.set_point_solid(c, false)
	_shut.clear()
	var far := OpalPillar.RADIUS + _body + ROOM
	var r := ceili(far / CELL)
	for p in pillars:
		var mid := _cell(p.global_position)
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				var c := mid + Vector2i(x, y)
				if _grid.region.has_point(c) and not _stone.has(c) and not _grid.is_point_solid(c) \
						and (_at(c) - p.global_position).slide(Vector3.UP).length() < far:
					_grid.set_point_solid(c)
					_shut.append(c)


## The nearest cell his body fits in.
func _open(p: Vector3) -> Vector2i:
	var c := _cell(p)
	if not _grid.is_point_solid(c):
		return c
	for r in range(1, 9):
		var best := Vector2i(-1, -1)
		var near := INF
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				if maxi(absi(x), absi(y)) != r:
					continue
				var o := c + Vector2i(x, y)
				if _grid.region.has_point(o) and not _grid.is_point_solid(o):
					var d := _at(o).distance_squared_to(p)
					if d < near:
						near = d
						best = o
		if best.x >= 0:
			return best
	return c


## Which way to go now, flat, and how far it is in all (Vector4: x, 0, z, metres).
func way(from: Vector3, to: Vector3, pillars: Array[OpalPillar]) -> Vector4:
	_mark(pillars)
	from.y = _middle.y
	to.y = _middle.y
	var straight := to - from
	if _free(from, to):
		var s := straight.normalized()
		return Vector4(s.x, 0.0, s.z, straight.length())
	var cells := _grid.get_id_path(_open(from), _open(to), true)
	if cells.is_empty():
		var s := straight.normalized()
		return Vector4(s.x, 0.0, s.z, straight.length())
	var far := 0.0
	var prev := from
	for c in cells:
		far += prev.distance_to(_at(c))
		prev = _at(c)
	far += prev.distance_to(to)
	var next := _at(cells[0])                    # the furthest point of it he can walk straight to
	for i in range(cells.size() - 1, 0, -1):
		if _free(from, _at(cells[i])):
			next = _at(cells[i])
			break
	var d := (next - from)
	if d.length() < 0.15 and cells.size() > 1:
		d = _at(cells[1]) - from
	d = d.normalized()
	return Vector4(d.x, 0.0, d.z, far)


func _free(a: Vector3, b: Vector3) -> bool:
	var n := ceili(a.distance_to(b) / (CELL * 0.6))
	for i in n + 1:
		if _grid.is_point_solid(_cell(a.lerp(b, float(i) / maxf(n, 1.0)))):
			return false
	return true
