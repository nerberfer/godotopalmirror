class_name AbWallThrow
extends EnemyAbility
## THE OPALBUSTER BOSS - throws up his crystal walls (CrystalWall) until enough stand. Each is aimed where you are as he lets
## go: small crystals along its foot show the spot and how it will stand while he heaves, then it comes down there. Get out of
## it. One thrown near a wall that stands alone comes down facing it, CrystalWall.GAP apart, so there is always a pair to
## kick between.

const FIRST := WIND_STD
const NEXT := WIND_QUICK
const FLIGHT := 0.75
const REST := 0.7
const HALF := Vector2(CrystalWall.WIDTH * 0.5 + 0.3, CrystalWall.THICK * 0.5 + 0.55)      # it hits you in here
const PIT_ROOM := 12.6                 # walls stand this near the pit's middle
const CUE := preload("res://audio/sfx/enemy/opal_throw_cue.wav")

var boss: OpalBoss
var _t := 0.0
var _wind := 0.0
var _left := 0
var _at := Vector3.ZERO
var _yaw := 0.0
var _flying := false
var _from := Vector3.ZERO
var _tell: Node3D
var _tips: Array[MeshInstance3D] = []
var _crystal: Node3D


func _init() -> void:
	committed = true
	needs_sight = false
	max_range = 60.0
	windup = FIRST
	dodged_by = ["dash", "slide"]


func enter():
	boss = enemy.get_node("Boss") as OpalBoss
	enemy.stop()
	_left = maxi(int(OpalBoss.WALLS[boss.stage]) - boss.walls().size(), 0)
	if _left == 0:
		finish()
		return
	_make_tell()
	_next(FIRST)


func _next(wind: float) -> void:
	_wind = wind
	_t = 0.0
	_flying = false
	enemy.play_attack_anim("throw", wind)
	boss.glow.charge("RL", wind, 0.05)
	enemy.telegraph(wind + FLIGHT)
	play_cue(CUE, -3.0, CUE.get_length() - wind)


func physics_process(delta: float):
	enemy.stop()
	if not enemy.player_alive():
		finish()
		return
	_t += delta
	if _left == 0:
		if _t >= REST:
			finish()
		return
	if not _flying:
		_aim()
		_show(clampf(_t / _wind, 0.0, 1.0))
		enemy.strike_in = _wind + FLIGHT - _t if _inside(enemy.player.global_position) else 99.0
		enemy.winding = maxf(_wind - _t, 0.0)
		if _t >= _wind:
			_let_go()
		return
	var u := clampf(_t / FLIGHT, 0.0, 1.0)
	if is_instance_valid(_crystal):
		_crystal.global_position = _from.lerp(_at + Vector3.UP * 0.4, u) + Vector3.UP * 4.0 * 1.6 * u * (1.0 - u)
	enemy.strike_in = FLIGHT - _t if _inside(enemy.player.global_position) else 99.0
	if u >= 1.0:
		_land()


func _let_go() -> void:
	_flying = true
	_t = 0.0
	_from = enemy.global_position + Vector3.UP * enemy.body_height
	var held := (enemy.model as EnemyModel).part("HeldShard") if enemy.model else null
	if held:
		_from = held.global_position
	_crystal = ThrownAmethyst.new()
	enemy.get_parent().add_child(_crystal)
	_crystal.scale = Vector3.ONE * 2.8
	_crystal.global_position = _from
	enemy.face_lock = (_at - enemy.global_position).slide(Vector3.UP).normalized()


func _land() -> void:
	if is_instance_valid(_crystal):
		_crystal.queue_free()
	var p := enemy.player
	var w := CrystalWall.plant(enemy.get_parent(), _at, _yaw, enemy)
	p.add_shake(0.35)
	if _inside(p.global_position):
		Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, 6.0, dodged_by)
		var l := w.flat_local(p.global_position)               # never inside it
		var out := CrystalWall.THICK * 0.5 + 0.5
		if absf(l.y) < out and absf(l.x) < CrystalWall.WIDTH * 0.5 + 0.4:
			p.global_position += w.normal() * ((out if l.y >= 0.0 else -out) - l.y)
	elif p.melee.can_evade() and _inside(p.melee.move_origin):
		p.melee.try_evade()
	_left -= 1
	enemy.face_lock = Vector3.ZERO
	_show(0.0)
	if _left > 0:
		_next(NEXT)
	else:
		_t = 0.0
		enemy.strike_in = 99.0


func _inside(at: Vector3) -> bool:
	var d := at - _at
	if d.y > 3.2 or d.y < -0.5:
		return false
	return absf(d.dot(Vector3(cos(_yaw), 0, -sin(_yaw)))) < HALF.x and absf(d.dot(Vector3(sin(_yaw), 0, cos(_yaw)))) < HALF.y


# ---------------------------------------------------------------- where it goes
func _aim() -> void:
	var p := enemy.player.global_position
	p.y = boss.middle.y
	var best := 99.0
	var must := _left == 1 and not boss.walls().any(_paired)      # the last throw always leaves a pair, wherever you ran
	for w in boss.walls():
		if _paired(w):
			continue
		for s: float in [1.0, -1.0]:
			var spot := w.global_position + w.normal() * s * (CrystalWall.GAP + CrystalWall.THICK)
			var d := spot.distance_to(p)
			if d < best and (d < 9.0 or must) and _clear(spot):
				best = d
				_at = spot
				_yaw = w.rotation.y
	if best < 99.0:
		return
	var way := (p - enemy.global_position).slide(Vector3.UP)
	way = way.normalized() if way.length() > 0.1 else Vector3.FORWARD
	_yaw = atan2(way.x, way.z)
	# at you, else the nearest free spot round you; first only where a second wall can still face it
	for pair: bool in [true, false]:
		for far: float in [0.0, 1.5, 3.0, 4.5, 6.0, 8.0, 10.0]:
			for i in (1 if far == 0.0 else 12):
				var spot := p + way.rotated(Vector3.UP, (i + 1) / 2 * (PI / 6.0) * (1.0 if i % 2 == 1 else -1.0)) * far
				if _clear(spot) and (not pair or _pair_room(spot)):
					_at = spot
					return
	_at = p


## Room on one side of a wall here (standing at _yaw) for the one that would face it.
func _pair_room(spot: Vector3) -> bool:
	var n := Vector3(sin(_yaw), 0, cos(_yaw)) * (CrystalWall.GAP + CrystalWall.THICK)
	return _clear(spot + n) or _clear(spot - n)


func _paired(w: CrystalWall) -> bool:
	for o in boss.walls():
		if o != w:
			var l := w.flat_local(o.global_position)
			if absf(l.x) < 1.2 and absf(absf(l.y) - CrystalWall.GAP - CrystalWall.THICK) < 0.6:
				return true
	return false


## Room for a wall here: in the pit, off him, off the pit's own stone and the other walls.
func _clear(spot: Vector3) -> bool:
	if (spot - boss.middle).slide(Vector3.UP).length() > PIT_ROOM:
		return false
	if (spot - enemy.global_position).slide(Vector3.UP).length() < enemy.body_radius + 1.6:
		return false
	for w in boss.walls():
		if w.global_position.distance_to(spot) < 3.6:
			return false
	var shape := CylinderShape3D.new()
	shape.radius = 1.5
	shape.height = 2.0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform.origin = spot + Vector3.UP * 1.5
	q.collision_mask = 1
	return enemy.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


# ---------------------------------------------------------------- the spot it will stand on
func _make_tell() -> void:
	if _tell:
		_tell.queue_free()
	_tips.clear()
	_tell = Node3D.new()
	enemy.get_parent().add_child(_tell)
	for i in 9:
		var m := MeshInstance3D.new()
		m.mesh = GeodeRing.meshes_of(GeodeRing.PIECES)["PointA" if i % 2 == 0 else "PointB"]
		m.position = Vector3(lerpf(-CrystalWall.WIDTH * 0.5, CrystalWall.WIDTH * 0.5, i / 8.0), 0, 0.12 if i % 2 == 0 else -0.12)
		m.rotation.z = randf_range(-0.25, 0.25)
		_tell.add_child(m)
		_tips.append(m)
	_show(0.0)


func _show(u: float) -> void:
	if not is_instance_valid(_tell):
		return
	_tell.visible = u > 0.02
	_tell.global_position = _at
	_tell.rotation.y = _yaw
	for i in _tips.size():
		# they come up from the middle outward
		var h := clampf(u * 2.2 - absf(i - 4) * 0.22, 0.05, 1.0)
		_tips[i].scale = Vector3(0.6 + 0.4 * h, h, 0.6 + 0.4 * h) * 0.6


func exit():
	boss.glow.off()
	super.exit()
	if is_instance_valid(_tell):
		_tell.queue_free()
	if is_instance_valid(_crystal):
		_crystal.queue_free()
	_tips.clear()
