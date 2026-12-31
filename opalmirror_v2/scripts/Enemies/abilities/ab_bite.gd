extends EnemyAbility
## Dune Burrower. The final dodge window is aimed at a fixed sector.
const LOCK := MeleeCombo.DODGE_TIME
@export var reach := 2.7
@export var lunge := 1.2
const HALF_ANGLE := PI / 4.0
const RECOVERY := 0.45

var _left := 0.0
var _locked := false
var _struck := false
var _dir := Vector3.FORWARD
var _advance := 0.0
var _jaw: QuadMesh

func _init() -> void:
	dodged_by = ["slide"]
	windup = WIND_STD

func enter():
	enemy.stop()
	enemy.telegraph(windup)
	enemy.play_attack_anim("bite", windup)
	_jaw = enemy.sprite.mesh as QuadMesh
	_advance = 0.0
	Sfx.play_at("burrow", enemy.center(), 2.0, 0.75)
	_left = windup
	_locked = false
	_struck = false

func physics_process(_delta: float):
	enemy.stop()

func process(delta: float):
	_left -= delta
	if not _struck:
		_jaw.center_offset = Vector3.DOWN * (0.24 * smoothstep(windup, 0.0, _left))
	if not _locked and _left <= LOCK:
		if not enemy.player_alive():
			finish()
			return
		_locked = true
		_dir = enemy.direction_to_player()
		enemy.face_lock = _dir                   # the jaws stay on the locked sector
		FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 0.65, SandWave.DUST)
		for angle in [-HALF_ANGLE, 0.0, HALF_ANGLE]:
			var edge := _dir * lunge + _dir.rotated(Vector3.UP, angle) * reach
			FX.dust_ring(enemy.get_parent(), enemy.floor_point() + edge, 0.25, SandWave.DUST)
	if not _struck and _left <= 0.0:
		_struck = true
		_jaw.center_offset = Vector3.ZERO
		var collision := enemy.move_and_collide(_dir * lunge, true)
		_advance = lunge if collision == null else collision.get_travel().length()
		Sfx.play_at("whoosh_heavy", enemy.center())
		enemy.lunge(0.38, _dir)
		FX.dust_ring(enemy.get_parent(), enemy.floor_point() + _dir * 1.2, 0.8, SandWave.DUST)
		if enemy.player_alive():
			_bite(enemy.player)
		enemy.move_and_collide(_dir * lunge)
	if _left <= -RECOVERY:
		finish()

func _flat(pos: Vector3) -> Vector3:
	var offset := pos - enemy.global_position
	offset.y = 0.0
	return offset

func _inside(offset: Vector3) -> bool:
	var forward := offset.dot(_dir)
	return forward >= offset.length() * cos(HALF_ANGLE) and (offset - _dir * minf(forward, _advance)).length() <= reach

func _bite(p: Player) -> void:
	var now := _flat(p.global_position)
	if _inside(now) and enemy.can_see_player():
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

func exit():
	if _jaw:
		_jaw.center_offset = Vector3.ZERO
	super.exit()
