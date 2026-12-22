extends Node3D
class_name SunTell
## The Scarab Queen's attack indicators (AbSunPass). Drayton, Dec 22 2026, on the first ones, flat glowing quads: "i want the level of
## quality of the geodeback ring indicators". So, like GeodeRing, each is the attack itself held ready in pieces of her own
## materials (sandstone, lapis, gold; assets/models/fx/sun_ring.glb, tools/models/sun_fx.py), and goes on into the attack:
##   LANE   the ram: the floor breaks open from her to you and past, stones and gold rays heaving up along both edges and
##          molten light running down the cracks between. She ploughs along it, throwing them up as she passes, and they sink behind.
##   BLADE  the high pass: lapis and gold rays fly up from the floor into a level line at head height, one row whirling along it, the
##          other a rake of blades swept forward and out from the middle, with streaks of light between, and she carries it at you. Get under it.
## (The slam's ring is a GeodeRing LOW in SKIN.) The lane follows your steps while she aims, so its stones never slide: each
## belongs to a spot of the floor and rises when the edge comes over it.

enum Kind { LANE, BLADE }

const PIECES := preload("res://assets/models/fx/sun_ring.glb")
const TINT := Color(1.0, 0.56, 0.14)
const SKIN := {"pieces": PIECES, "tint": TINT, "hot": Color(1.0, 0.86, 0.5), "deep": Color(1.0, 0.62, 0.4)}
const FLOOR := preload("res://shaders/enemy/sun_lane.gdshader")
const STREAKS := preload("res://shaders/enemy/sun_streaks.gdshader")
const CELL := 0.42                # m from one spot of the floor that can break to the next
const MOST := 160                 # of one piece at once
const EDGE := 0.1                 # the stones stand this far outside the lane
const RAYS := 11                  # in each of the line's two rows
const FADE := 0.35                # s to sink away

var kind := Kind.LANE
var _sets := {}                   # piece name -> MultiMesh
var _light: MeshInstance3D
var _quad := QuadMesh.new()
var _mat := ShaderMaterial.new()
var _stones := {}                 # LANE: spot -> [height now, piece, size, basis, where]
var _flow := 0.0                  # how far the light has run
var _left := 1.0
var _going := false
var _blade_at := Transform3D.IDENTITY
var _wide := 1.0


static func make(parent: Node, k: Kind) -> SunTell:
	var t := SunTell.new()
	t.kind = k
	parent.add_child(t)
	return t


## How far along a lane `length` m long the floor has broken, u of the way through the wind-up.
static func front(u: float, length: float) -> float:
	return u * 2.2 * length


func _ready() -> void:
	var meshes := GeodeRing.meshes_of(PIECES)
	for nm in (["SlabA", "SlabB", "SlabC", "PointA", "PointB"] if kind == Kind.LANE else ["Shard", "SlabC"]):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[nm]
		mm.instance_count = MOST if kind == Kind.LANE else RAYS * 2
		mm.visible_instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.custom_aabb = AABB(Vector3(-40, -2, -40), Vector3(80, 8, 80))
		add_child(mi)
		_sets[nm] = mm
	_mat.shader = FLOOR if kind == Kind.LANE else STREAKS
	_mat.set_shader_parameter("tint", TINT)
	_quad.material = _mat
	_light = MeshInstance3D.new()
	_light.mesh = _quad
	_light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_light)


## LANE: from `a` on the floor toward `dir` (flat) for `length` m, `width` across; u of the way through the wind-up. gone: how far
## she has come along it, below 0 before she sets off.
func lane(a: Vector3, dir: Vector3, length: float, width: float, u: float, gone: float) -> void:
	global_position = a
	var dt := get_process_delta_time()
	var side := dir.cross(Vector3.UP).normalized()
	var reach := front(u, length)
	var want := {}
	for s in [-1.0, 1.0]:
		for i in int(length / CELL) + 1:
			for j in [-1.0, 0.0, 1.0]:
				var p: Vector3 = a + dir * (i * CELL) + side * s * (width * 0.5 + EDGE + j * CELL)
				var spot := Vector2i(roundi(p.x / CELL), roundi(p.z / CELL))
				if want.has(spot):
					continue
				var r := _rand(spot)
				var at := Vector3((spot.x + r[0] * 0.7 - 0.35) * CELL, a.y, (spot.y + r[1] * 0.7 - 0.35) * CELL)
				var along := (at - a).dot(dir)
				var off := absf((at - a).dot(side)) - width * 0.5 - EDGE
				var h := (1.0 - smoothstep(0.16, 0.3, absf(off))) * smoothstep(0.6, 1.6, along) * (1.0 - smoothstep(length - 1.2, length, along))
				h *= smoothstep(0.0, 1.4, reach - along) * lerpf(0.45, 1.0, u)
				if gone >= 0.0:
					h *= (1.0 + 0.45 * (1.0 - smoothstep(0.0, 1.6, absf(gone - along)))) * (1.0 - smoothstep(0.6, 4.0, gone - along))
				want[spot] = h
				if h > 0.02 and (not _stones.has(spot) or _stones[spot][0] < 0.05):
					_stones[spot] = _stone(at, r, (side * signf((at - a).dot(side)) + dir * 0.55).normalized())
	for spot in _stones.keys():
		var q: Array = _stones[spot]
		var h: float = want.get(spot, 0.0)
		q[0] = move_toward(q[0], h, dt * (7.0 if h > q[0] else 3.5))
		if q[0] <= 0.02 and h <= 0.02:
			_stones.erase(spot)
	_draw_stones(u if gone < 0.0 else 0.0)
	var over := 1.2                                          # the light spills this far past the edges
	_quad.size = Vector2(width + over, length)
	_light.global_transform = Transform3D(Basis(side, -dir, Vector3.UP), a + dir * length * 0.5 + Vector3.UP * 0.05)
	_flow += dt * lerpf(3.0, 10.0, u)
	_mat.set_shader_parameter("metres", _quad.size)
	_mat.set_shader_parameter("half_width", width * 0.5)
	_mat.set_shader_parameter("front", reach)
	_mat.set_shader_parameter("gone", gone)
	_mat.set_shader_parameter("flow", _flow)
	_mat.set_shader_parameter("power", (0.55 + 0.45 * u) * _left)


static func _rand(spot: Vector2i) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(spot)
	return [rng.randf(), rng.randf(), rng.randf(), rng.randf(), rng.randf()]


## One stone or ray, leaning out from the lane and on along it, the way she will come.
static func _stone(at: Vector3, r: Array, out: Vector3) -> Array:
	var ray: bool = r[2] < 0.45
	var nm: String = ("PointA" if r[3] < 0.5 else "PointB") if ray else ("SlabC" if r[3] < 0.22 else ("SlabA" if r[3] < 0.6 else "SlabB"))
	var across := Vector3.UP.cross(out)
	var b := Basis(across, 0.25 + 0.4 * float(r[4])) * Basis(Vector3.UP, (float(r[3]) - 0.5) * 0.9) * Basis(across, Vector3.UP, out)
	return [0.0, nm, lerpf(0.5, 0.78, r[4]) if ray else lerpf(0.36, 0.56, r[4]), b, at]


func _draw_stones(strain: float) -> void:
	var used := {}
	var now := Time.get_ticks_msec() * 0.03
	for spot in _stones:
		var q: Array = _stones[spot]
		var h: float = q[0] * _left
		var nm: String = q[1]
		var i: int = used.get(nm, 0)
		var mm: MultiMesh = _sets[nm]
		if h <= 0.02 or i >= mm.instance_count:
			continue
		var size: float = q[2]
		var b: Basis = q[3]
		var pos: Vector3 = q[4]
		b = Basis(b.x, sin(now + pos.x * 5.0 + pos.z * 3.0) * 0.04 * strain) * b
		if nm.begins_with("Slab"):
			pos += Vector3.DOWN * size * 0.95 * (1.0 - minf(h, 1.3))
			b = b.scaled_local(Vector3.ONE * size)
		else:
			pos += Vector3.DOWN * 0.05
			b = b.scaled_local(Vector3(size * (0.4 + 0.6 * h), size * h, size * (0.4 + 0.6 * h)))
		mm.set_instance_transform(i, global_transform.affine_inverse() * Transform3D(b, pos))
		used[nm] = i + 1
	for nm in _sets:
		_sets[nm].visible_instance_count = used.get(nm, 0)


## BLADE: over `at` on the floor, square to `dir`, `width` across, `height` m up; u of the way through the wind-up.
func blade(at: Vector3, dir: Vector3, width: float, height: float, u: float) -> void:
	_blade_at = Transform3D(Basis(Vector3.UP.cross(dir).normalized(), Vector3.UP, dir), at)
	_wide = width
	_flow += get_process_delta_time() * lerpf(0.5, 2.4, u)
	_draw_blade(height, u)


func _draw_blade(height: float, u: float) -> void:
	global_transform = _blade_at
	var up := smoothstep(0.0, 0.3, u)
	var used := {}
	for row in 2:
		for i in RAYS:
			var r := _rand(Vector2i(i, row + 900))
			var rise := smoothstep(0.0, 1.0, up * 1.4 - 0.4 * float(r[1]))
			var y := lerpf(0.15, height + (float(r[2]) - 0.5) * 0.12, rise)
			var x: float
			var b: Basis
			var size: float
			var nm := "Shard"
			if row == 0:                                      # whirling along the line
				x = fposmod((i + 0.6 * float(r[0])) / RAYS + _flow * 0.16, 1.0) * 2.0 - 1.0
				b = Basis(Vector3.BACK, (float(r[4]) - 0.5) * 0.4) * Basis(Vector3.RIGHT, _flow * 3.0 + float(r[3]) * TAU)
				size = lerpf(0.6, 0.8, r[4])
				if i % 4 == 3:
					nm = "SlabC"
					size *= 0.34
					b = b * Basis(Vector3.BACK, PI * 0.5)
			else:                                             # the rake: running out from the middle to both ends
				var run := fposmod((i / 2 + 0.3 * float(r[0])) / ceilf(RAYS * 0.5) + _flow * 0.22, 1.0)
				var way := 1.0 if i % 2 == 0 else -1.0
				x = run * way
				b = Basis(Vector3.UP, -way * lerpf(0.95, 0.5, run)) * Basis(Vector3.BACK, way * -0.1)
				if way < 0.0:
					b = b * Basis(Vector3.UP, PI)
				size = lerpf(0.95, 1.2, r[4])
			var s := smoothstep(1.0, 0.85, absf(x)) * (0.3 + 0.7 * up) * _left
			if row == 1:
				s *= smoothstep(0.0, 0.12, absf(x))
			if s <= 0.02:
				continue
			var n: int = used.get(nm, 0)
			_sets[nm].set_instance_transform(n, Transform3D(b.scaled_local(Vector3.ONE * size * s),
					Vector3(x * _wide * 0.5, y, 0.1 if row == 1 else -0.08)))
			used[nm] = n + 1
	for nm in _sets:
		_sets[nm].visible_instance_count = used.get(nm, 0)
	_quad.size = Vector2(_wide, 0.6)
	_light.position = Vector3.UP * height
	_mat.set_shader_parameter("metres", _quad.size)
	_mat.set_shader_parameter("flow", _flow)
	_mat.set_shader_parameter("power", up * (0.8 + 0.6 * u) * _left)
	_blade_h = height


var _blade_h := 0.0


## It is over: the stones sink, the rays go out.
func let_go() -> void:
	_going = true


func _process(delta: float) -> void:
	if not _going:
		return
	_left -= delta / FADE
	if _left <= 0.0:
		queue_free()
		return
	_mat.set_shader_parameter("power", _left)
	if kind == Kind.LANE:
		_draw_stones(0.0)
	else:
		_flow += delta * 2.4
		_draw_blade(_blade_h, 1.0)
