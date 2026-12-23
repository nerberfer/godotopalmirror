class_name AbPillarThrow
extends EnemyAbility
## THE OPALBUSTER BOSS - throws up his crystal pillars (OpalPillar) until enough stand, one after another without waiting for
## the last to land. Each is aimed where you are as he lets go: small crystals in a ring show the spot while he heaves, then it
## comes down there. Get out of it. One thrown near a pillar that stands alone comes down face to face with it, OpalPillar.GAP
## apart, so there is always a pair to kick between.

const FIRST := WIND_STD
const NEXT := WIND_QUICK
const FLIGHT := 0.75
const REST := 0.3
const HIT := OpalPillar.RADIUS + 0.45     # m from its middle it hits you
const PIT_ROOM := 12.2                 # pillars stand this near the pit's middle
const CUE := preload("res://audio/sfx/enemy/opal_throw_cue.wav")


## One on its way: where it will stand, and what shows it.
class Shot:
	var at := Vector3.ZERO
	var yaw := 0.0
	var t := -1.0                      # s in the air; below 0 he still holds it
	var from := Vector3.ZERO
	var tell: Node3D
	var tips: Array[MeshInstance3D] = []
	var crystal: Node3D
	var cracks: ShaderMaterial
	var trail := 0.0


var boss: OpalBoss
var _t := 0.0
var _wind := 0.0
var _left := 0
var _held: Shot = null
var _air: Array[Shot] = []


func _init() -> void:
	committed = true
	needs_sight = false
	max_range = 60.0
	windup = FIRST
	dodged_by = ["dash", "slide"]


func enter():
	boss = enemy.get_node("Boss") as OpalBoss
	enemy.stop()
	_air.clear()
	_held = null
	_left = maxi(int(OpalBoss.PILLARS[boss.stage]) - boss.pillars().size(), 0)
	if _left == 0:
		enemy.attack_timer = 0.0
		emit_signal("Transitioned", self, return_state)
		return
	_next(FIRST)


func _next(wind: float) -> void:
	_wind = wind
	_t = 0.0
	_held = Shot.new()
	_make_tell(_held)
	enemy.play_attack_anim("throw", wind)
	boss.glow.charge("RL", wind, 0.05)
	enemy.telegraph(wind + FLIGHT)
	play_cue(CUE, -3.0, maxf(CUE.get_length() - wind, 0.0))


func physics_process(delta: float):
	enemy.stop()
	if not enemy.player_alive():
		finish()
		return
	_t += delta
	var soon := 99.0
	var you := enemy.player.global_position
	for s: Shot in _air.duplicate():
		s.t += delta
		var u := clampf(s.t / FLIGHT, 0.0, 1.0)
		if is_instance_valid(s.crystal):
			_fly(s, u, delta)
		if inside(s.at, you):
			soon = minf(soon, FLIGHT - s.t)
		if u >= 1.0:
			_land(s)
	if _held:
		_aim(_held)
		if _held.at == Vector3.INF:                 # full up
			_drop(_held)
			_held = null
			_left = 0
			_t = 0.0
			enemy.winding = 0.0
			return
		_show(_held, clampf(_t / _wind, 0.0, 1.0))
		if inside(_held.at, you):
			soon = minf(soon, _wind + FLIGHT - _t)
		enemy.winding = maxf(_wind - _t, 0.0)
		if _t >= _wind:
			_let_go()
	elif _air.is_empty() and _t >= REST:
		finish()
	enemy.strike_in = soon


func _let_go() -> void:
	var s := _held
	_held = null
	s.t = 0.0
	s.from = enemy.global_position + Vector3.UP * enemy.body_height
	var part := (enemy.model as EnemyModel).part("HeldShard") if enemy.model else null
	if part:
		s.from = part.global_position
	var mat := OpalPillar.crystal()                # the pillar itself, small from his fists: it grows as it comes
	mat.set_shader_parameter("heat", 0.7)
	s.crystal = Node3D.new()
	s.crystal.add_child(OpalPillar.whole(mat))
	enemy.get_parent().add_child(s.crystal)
	_fly(s, 0.0, 0.0)
	_air.append(s)
	_t = 0.0
	_left -= 1
	if _left > 0:
		_next(NEXT)


## Over in a high arc, turning over once, upright and full-sized as it comes down foot first.
func _fly(s: Shot, u: float, delta: float) -> void:
	var way := (s.at - s.from).slide(Vector3.UP).normalized()
	var over := (1.0 - u) * (1.0 - u)
	var b := Basis(Vector3.UP.cross(way).normalized(), 2.6 * over) * Basis(Vector3.UP, s.yaw + 5.0 * over)
	s.crystal.global_transform = Transform3D(b.scaled_local(Vector3.ONE * lerpf(0.2, 1.0, smoothstep(0.0, 0.85, u))),
			s.from.lerp(s.at, 1.0 - pow(1.0 - u, 1.4)) + Vector3.UP * 4.0 * 3.4 * u * (1.0 - u))
	var eye: Vector3 = s.crystal.global_transform.affine_inverse() * enemy.player.camera.global_position
	s.crystal.visible = Vector2(eye.x, eye.z).length() > OpalPillar.RADIUS + 0.1 or eye.y > OpalPillar.HEIGHT or eye.y < -0.9      # (black from inside)
	s.trail -= delta
	if s.trail <= 0.0 and u < 0.95:
		s.trail = 0.05
		FX.burst(enemy.get_parent(), s.crystal.global_position + b.y * 1.5 * u, PillarBeam.PINK, 4, 1.5, 0.11, -2.0, 0.45)


func _land(s: Shot) -> void:
	_air.erase(s)
	_drop(s)
	var p := enemy.player
	var pillar := OpalPillar.plant(enemy.get_parent(), s.at, s.yaw, enemy)
	p.add_shake(0.35)
	if inside(s.at, p.global_position):
		Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, 6.0, dodged_by)
		var out := (p.global_position - pillar.global_position).slide(Vector3.UP)      # never inside it
		if out.length() < OpalPillar.RADIUS + 0.5:
			out = out.normalized() if out.length() > 0.05 else (p.global_position - enemy.global_position).slide(Vector3.UP).normalized()
			p.global_position = Vector3(s.at.x, p.global_position.y, s.at.z) + out * (OpalPillar.RADIUS + 0.5)
	elif p.melee.can_evade() and inside(s.at, p.melee.move_origin):
		p.melee.try_evade()
	if _held == null and _air.is_empty():
		_t = 0.0


static func inside(spot: Vector3, at: Vector3) -> bool:
	var d := at - spot
	return d.y < 3.2 and d.y > -0.5 and Vector2(d.x, d.z).length() < HIT


# ---------------------------------------------------------------- where it goes
## Where pillars stand or are about to: [position, yaw].
func _spots() -> Array:
	var out := []
	for p in boss.pillars():
		out.append([p.global_position, p.rotation.y])
	for s in _air:
		out.append([s.at, s.yaw])
	return out


func _aim(s: Shot) -> void:
	var p := enemy.player.global_position
	p.y = boss.middle.y
	var spots := _spots()
	var best := 99.0
	var must := _left == 1 and not spots.any(paired.bind(spots))      # the last throw always leaves a pair, wherever you ran
	for o: Array in spots:
		if paired(o, spots):
			continue
		for i in 6:
			var spot: Vector3 = o[0] + Vector3.BACK.rotated(Vector3.UP, o[1] + i * TAU / 6.0) * OpalPillar.APART
			var d := spot.distance_to(p)
			if d < best and (d < 6.0 or must) and _clear(spot, spots):
				best = d
				s.at = spot
				s.yaw = o[1]
	if best < 99.0:
		return
	var way := (p - enemy.global_position).slide(Vector3.UP)
	way = way.normalized() if way.length() > 0.1 else Vector3.FORWARD
	s.yaw = atan2(way.x, way.z)
	# at you, else the nearest free spot round you; first only where a second one can still face it
	for pair: bool in [true, false]:
		for far: float in [0.0, 1.5, 3.0, 4.5, 6.0, 8.0, 10.0]:
			for i in (1 if far == 0.0 else 12):
				var spot := p + way.rotated(Vector3.UP, (i + 1) / 2 * (PI / 6.0) * (1.0 if i % 2 == 1 else -1.0)) * far
				if _clear(spot, spots) and (not pair or _pair_room(spot, s.yaw, spots)):
					s.at = spot
					return
	for far: float in [12.0, 9.0, 6.0, 3.0, 0.0]:                       # nothing round you: anywhere in the pit
		for i in (1 if far == 0.0 else 12):
			var spot := boss.middle + way.rotated(Vector3.UP, i * TAU / 12.0) * far
			if _clear(spot, spots):
				s.at = spot
				return
	s.at = Vector3.INF


## Room beside a pillar here for one that would face it.
func _pair_room(spot: Vector3, yaw: float, spots: Array) -> bool:
	for i in 6:
		if _clear(spot + Vector3.BACK.rotated(Vector3.UP, yaw + i * TAU / 6.0) * OpalPillar.APART, spots):
			return true
	return false


## Does it stand face to face with another?
static func paired(o: Array, spots: Array) -> bool:
	for q: Array in spots:
		var d: Vector3 = (q[0] - o[0]).slide(Vector3.UP)
		if absf(d.length() - OpalPillar.APART) < 0.3:
			var turn := fposmod(atan2(d.x, d.z) - float(o[1]) + PI / 6.0, TAU / 6.0) - PI / 6.0
			if absf(turn) < 0.12:
				return true
	return false


## Room for a pillar here: in the pit, off him, off the pit's own stone, and he fits between it and the others.
func _clear(spot: Vector3, spots: Array) -> bool:
	if (spot - boss.middle).slide(Vector3.UP).length() > PIT_ROOM:
		return false
	if (spot - enemy.global_position).slide(Vector3.UP).length() < enemy.body_radius + OpalPillar.RADIUS + 0.3:
		return false
	for o: Array in spots:
		if (o[0] as Vector3).distance_to(spot) < OpalPillar.APART - 0.05:
			return false
	var shape := CylinderShape3D.new()
	shape.radius = OpalPillar.RADIUS + 0.35
	shape.height = 2.0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform.origin = spot + Vector3.UP * 1.5
	q.collision_mask = 1
	return enemy.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


# ---------------------------------------------------------------- the spot it will stand on
func _make_tell(s: Shot) -> void:
	s.tell = Node3D.new()
	enemy.get_parent().add_child(s.tell)
	for i in 12:
		var m := MeshInstance3D.new()
		m.mesh = GeodeRing.meshes_of(GeodeRing.PIECES)["PointA" if i % 2 == 0 else "PointB"]
		var a := i * TAU / 12.0
		m.position = Vector3(sin(a), 0, cos(a)) * OpalPillar.RADIUS
		m.rotation = Vector3(cos(a) * 0.3, a, -sin(a) * 0.3)
		s.tell.add_child(m)
		s.tips.append(m)
	s.cracks = OpalPillar.floor_cracks(s.tell, 2.2)
	_show(s, 0.0)


func _show(s: Shot, u: float) -> void:
	s.tell.visible = u > 0.02
	s.tell.global_position = s.at
	s.tell.rotation.y = s.yaw
	s.cracks.set_shader_parameter("r", 0.4 + 1.1 * u)
	s.cracks.set_shader_parameter("power", 0.3 + 0.7 * u)
	for i in s.tips.size():
		var h := clampf(u * 2.2 - (i % 4) * 0.2, 0.05, 1.0)
		s.tips[i].scale = Vector3(0.6 + 0.4 * h, h, 0.6 + 0.4 * h) * 0.75


func _drop(s: Shot) -> void:
	if is_instance_valid(s.tell):
		s.tell.queue_free()
	if is_instance_valid(s.crystal):
		s.crystal.queue_free()


func exit():
	if boss.glow:
		boss.glow.off()
	super.exit()
	if _held:
		_drop(_held)
		_held = null
	for s in _air:
		_drop(s)
	_air.clear()
