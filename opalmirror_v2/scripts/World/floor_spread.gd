class_name FloorSpread
extends RefCounted
## The floor something on the ground can run over from one spot: metre squares, found a few at a time, never through a wall or over
## a step taller than STEP (Quake, SporeFlood).

const CELL := 1.0
const STEP := 0.7
const WAYS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

var cells := {}                   # Vector2i -> the floor there
var origin := Vector3.ZERO
var reach := 14.0
var _next: Array[Vector2i] = []
var _at := 0
var _space: PhysicsDirectSpaceState3D


func _init(space: PhysicsDirectSpaceState3D, from: Vector3, how_far: float) -> void:
	_space = space
	origin = from
	reach = how_far
	cells[Vector2i.ZERO] = from
	_next.append(Vector2i.ZERO)


## Looks round `n` more squares. True once it has them all.
func spread(n: int) -> bool:
	while n > 0 and _at < _next.size():
		n -= 1
		var c := _next[_at]
		_at += 1
		var from: Vector3 = cells[c]
		for w in WAYS:
			var k := c + w
			var to := from + Vector3(w.x, 0.0, w.y) * CELL
			if cells.has(k) or Vector2(k).length() * CELL > reach or not _ray(from + Vector3.UP * 0.8, to + Vector3.UP * 0.8).is_empty():
				continue
			var hit := _ray(to + Vector3.UP * 0.8, to + Vector3.DOWN * STEP)
			if not hit.is_empty() and (hit.normal as Vector3).y > 0.6:
				cells[k] = hit.position
				_next.append(k)
	return _at >= _next.size()


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	return _space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))


## How high over that floor `at` is; a lot where there is none.
func over(at: Vector3) -> float:
	var off := (at - origin) / CELL
	var c := Vector2i(roundi(off.x), roundi(off.z))
	if cells.has(c):
		return at.y - (cells[c] as Vector3).y
	for w in WAYS:                                   # (against a wall)
		if cells.has(c + w):
			return at.y - (cells[c + w] as Vector3).y
	return 99.0
