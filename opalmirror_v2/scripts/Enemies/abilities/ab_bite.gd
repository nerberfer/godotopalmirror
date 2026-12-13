extends EnemyAbility
## Dune Burrower. The final dodge window is aimed at a fixed sector.
const LOCK := MeleeCombo.DODGE_TIME
const REACH := 2.7
const HALF_ANGLE := PI / 4.0
const RECOVERY := 0.45

var _left := 0.0
var _locked := false
var _struck := false
var _dir := Vector3.FORWARD

func _init() -> void:
	dodged_by = ["slide"]
	windup = WIND_STD

func enter():
	enemy.stop()
	enemy.telegraph(windup)
	enemy.play_attack_anim("bite", windup)
	_left = windup
	_locked = false
	_struck = false

func physics_process(_delta: float):
	enemy.stop()

func process(delta: float):
	_left -= delta
	if not _locked and _left <= LOCK:
		if not enemy.player_alive():
			finish()
			return
		_locked = true
		_dir = enemy.direction_to_player()
		for angle in [-HALF_ANGLE, 0.0, HALF_ANGLE]:
			var edge := _dir.rotated(Vector3.UP, angle) * REACH
			FX.dust_ring(enemy.get_parent(), enemy.floor_point() + edge, 0.25)
	if not _struck and _left <= 0.0:
		_struck = true
		enemy.lunge(0.3, _dir)
		FX.dust_ring(enemy.get_parent(), enemy.floor_point() + _dir * 1.2, 0.8)
		if enemy.player_alive():
			_bite(enemy.player)
	if _left <= -RECOVERY:
		finish()

func _flat(pos: Vector3) -> Vector3:
	var offset := pos - enemy.global_position
	offset.y = 0.0
	return offset

func _inside(offset: Vector3) -> bool:
	return offset.length() <= REACH and offset.dot(_dir) >= offset.length() * cos(HALF_ANGLE)

func _bite(p: Player) -> void:
	var now := _flat(p.global_position)
	if _inside(now):
		enemy.hit_player(damage_mult, 5.0)
	elif p.melee.can_evade():
		var start := _flat(p.melee.move_origin)
		if not _inside(start):
			return
		# Crossing the mouth on the way behind the Burrower is not a sidestep.
		var nearest := Geometry3D.get_closest_point_to_segment(Vector3.ZERO, start, now)
		if nearest.length() <= enemy.body_radius:
			enemy.hit_player(damage_mult, 5.0)
		else:
			p.melee.try_evade()
