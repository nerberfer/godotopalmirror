extends EnemyAbility
## A low fan of sand. Jump above it or step clear of the marked sector.
const REACH := 3.25
const HALF_ANGLE := deg_to_rad(75.0)
const CLEAR_HEIGHT := 0.55

var _left := 0.0
var _locked := false
var _struck := false
var _dir := Vector3.FORWARD
var _sprite: QuadMesh

func _init() -> void:
	dodged_by = ["jump"]
	windup = WIND_STD

func enter():
	enemy.stop()
	enemy.telegraph(windup)
	enemy.play_attack_anim("burrow", windup)
	Sfx.play_at("sand_blast", enemy.center(), -2.0, 1.1)
	_sprite = enemy.sprite.mesh as QuadMesh
	_left = windup
	_locked = false
	_struck = false

func process(delta: float):
	_left -= delta
	if not enemy.player_alive():
		finish()
		return
	if not _struck:
		_sprite.center_offset = Vector3.LEFT * (0.35 * clampf(1.0 - _left / windup, 0.0, 1.0))
	if not _locked and _left <= MeleeCombo.DODGE_TIME:
		_locked = true
		_dir = enemy.direction_to_player()
		_mark(0.25)
	if not _struck and _left <= 0.0:
		_struck = true
		_sprite.center_offset = Vector3.ZERO
		enemy.lunge(0.45, _dir.rotated(Vector3.UP, HALF_ANGLE))
		_mark(0.65)
		_sweep(enemy.player)
	if _left <= -0.45:
		finish()

func _mark(size: float) -> void:
	for i in 7:
		var angle := lerpf(-HALF_ANGLE, HALF_ANGLE, float(i) / 6.0)
		var pos := enemy.floor_point() + _dir.rotated(Vector3.UP, angle) * REACH
		FX.dust_ring(enemy.get_parent(), pos, size)

func _inside(pos: Vector3) -> bool:
	var offset := pos - enemy.global_position
	offset.y = 0.0
	return offset.length() <= REACH and offset.dot(_dir) >= offset.length() * cos(HALF_ANGLE)

func _sweep(p: Player) -> void:
	if _inside(p.global_position):
		if not enemy.can_see_player():
			return
		if enemy.height_gap() >= CLEAR_HEIGHT:
			p.melee.try_dodge(dodged_by)
		elif enemy.height_gap() > -1.0:
			Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, 5.0, [])
	elif _inside(p.melee.move_origin):
		p.melee.try_evade()

func exit():
	if _sprite:
		_sprite.center_offset = Vector3.ZERO
	super.exit()
