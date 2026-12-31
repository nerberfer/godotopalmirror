class_name Quake
extends Node3D
## The Geodeback's quake (AbQuake): ring after ring of crystal heaves up out of the floor and rolls out from the slam, too close
## together to land between (GAP), so a jump only clears the first. It runs over the floor it can reach (FloorSpread), not through walls.

const REACH := 24.0
const SPEED := 13.0               # twice your run: you can't stay ahead of it
const ROLLS := 7
const GAP := 0.28                 # s between two rings (a jump is about 0.9 s long)
const OVER := 0.45                # feet this high clear them, as for its Stomp
const HIT_GAP := 0.5
const TALL := 0.95
const LASTS := ROLLS * GAP

var source: Enemy
var _damage := 7.0
var _floor: FloorSpread
var _t := -1.0                    # s since the slam
var _creep := 0.0
var _hit := 0.0
var _points: Array = []           # [set, index, place, distance, basis, size], nearest first
var _sets: Array[MultiMesh] = []
var _cracks: ShaderMaterial
var _from := 0


func setup(by: Enemy, at: Vector3, dmg: float) -> void:
	source = by
	_damage = dmg
	global_position = at
	_floor = FloorSpread.new(get_world_3d().direct_space_state, at, REACH)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 2.0 * (REACH + 1.0)
	_cracks = skin()
	_cracks.set_shader_parameter("trail", 2.0)
	_cracks.set_shader_parameter("rim", GeodeRing.rim_of(self))
	_cracks.set_shader_parameter("power", 0.0)
	plane.material = _cracks
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.position.y = 0.05
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func slam() -> void:
	_floor.spread(9999)
	if _sets.is_empty():
		_build()
	_t = 0.0


static func skin() -> ShaderMaterial:
	return GeodeRing._shader(_banded())


## The rings' cracks (GeodeRing), lit under each crest and dark between them.
static func _banded() -> String:
	return GeodeRing.CRACKS.replace("void vertex()", "uniform float since = -1.0;\nvoid vertex()").replace("	ALPHA =",
			"	if (since >= 0.0) { v *= 0.12 + 1.3 * pow(sin(3.14159 * fract((since - length(p) / %.2f) / %.2f)), 4.0); }\n	ALPHA =" % [SPEED, GAP])


## It never came down.
func cancel() -> void:
	if _t < 0.0:
		queue_free()


func _build() -> void:
	var rng := RandomNumberGenerator.new()
	var by_set := [[], []]
	for at: Vector3 in _floor.cells.values():
		if rng.randf() < 0.12:
			continue
		var p := at - _floor.origin + Vector3(rng.randf_range(-0.4, 0.4), -0.04, rng.randf_range(-0.4, 0.4))
		var d := Vector2(p.x, p.z).length()
		if d < 1.6:
			continue
		var lean := Basis(Vector3(p.z, 0, -p.x).normalized(), rng.randf_range(0.1, 0.45)) * Basis(Vector3.UP, rng.randf() * TAU)
		by_set[0 if rng.randf() < 0.75 else 1].append([p, d, lean, rng.randf_range(0.7, 1.2)])
	var meshes := GeodeRing.meshes_of(GeodeRing.PIECES)
	for k in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes["Shard" if k == 0 else "PointA"]
		mm.instance_count = by_set[k].size()
		for i in by_set[k].size():
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), by_set[k][i][0]))
			_points.append([k, i] + by_set[k][i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-REACH - 1, -8, -REACH - 1), Vector3(REACH * 2 + 2, 18, REACH * 2 + 2))
		add_child(mi)
		_sets.append(mm)
	_points.sort_custom(func(a: Array, b: Array) -> bool: return a[3] < b[3])


## 0 flat .. 1 at a ring's crest, `d` m out.
func _height(d: float) -> float:
	var u := _t - d / SPEED
	if u <= 0.0 or u >= LASTS:
		return 0.0
	return pow(sin(PI * fmod(u, GAP) / GAP), 2.0) * (1.0 - smoothstep(REACH - 3.0, REACH, d))


func _process(_delta: float) -> void:
	if _t < 0.0:                                     # rearing up: the floor under it starts to give
		_creep += _delta
		_cracks.set_shader_parameter("r", minf(_creep * 1.3, 3.0))
		_cracks.set_shader_parameter("power", minf(_creep * 0.4, 0.8))
		return
	var front := _t * SPEED
	if front > REACH + LASTS * SPEED:
		queue_free()
		return
	_cracks.set_shader_parameter("r", minf(front, REACH))
	_cracks.set_shader_parameter("since", _t)
	_cracks.set_shader_parameter("trail", LASTS * SPEED)
	_cracks.set_shader_parameter("inner", front - LASTS * SPEED)
	_cracks.set_shader_parameter("power", 1.0 - smoothstep(REACH, REACH + LASTS * SPEED, front))
	for i in range(_from, _points.size()):
		var p: Array = _points[i]
		var d: float = p[3]
		if d > front:
			break
		var h := _height(d) * TALL * float(p[5])
		var done := d < front - LASTS * SPEED
		if done and i == _from:
			_from += 1
		var b := Basis.from_scale(Vector3.ONE * 0.001) if h < 0.01 else (p[4] as Basis).scaled_local(Vector3(0.55, h, 0.55))
		_sets[p[0]].set_instance_transform(p[1], Transform3D(b, p[2]))


func _physics_process(delta: float) -> void:
	if _t < 0.0:
		if _sets.is_empty() and _floor and _floor.spread(60):
			_build()
		return
	_t += delta
	_hit -= delta
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p == null or not p.alive:
		return
	var off := p.global_position - global_position
	var d := Vector2(off.x, off.z).length()
	var u := _t - d / SPEED
	if d > REACH or u < -0.3 or u > LASTS:
		return
	p.over_floor(OVER)
	var over := _floor.over(p.global_position + Vector3.DOWN * Player.FEET)
	if over > 8.0 or u < 0.0:
		return
	p.add_shake(0.02)
	if over < OVER and over > -1.0 and _hit <= 0.0:
		_hit = HIT_GAP
		Enemy.strike_player(p, _damage, source if is_instance_valid(source) else self, 3.0, [])
