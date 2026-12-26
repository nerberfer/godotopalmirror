extends EnemyAbility
class_name AbSlam
## OPALBUSTER - Overhead Slam. Raises both fists, then smashes down in front of it. Read and dodged like the slam that opens its
## combo (AbRampage), since it looks the same: the same strip of floor before it. Dash or slide out of that to counter; running
## into it, a dash included, hurts. (It hit all round it and any dash counted until Dec 24 2026, when Drayton picked the combo's
## rework: one pose has to mean one answer.) Its wind-up cue is the tail of the combo's (the same motion, make_opal_sfx.py), ending
## on the blow; the blow itself is golem_stomp (it used to play as the wind-up began).

const CUE := preload("res://audio/sfx/enemy/opal_slam_cue.wav")

@export var reach: float = 2.3
@export var anim: String = "slam"

var _t := 0.0
var _struck := false
var _dir := Vector3.FORWARD
var _locked := false


func _init() -> void:
	dodged_by = []

func enter():
	_t = windup
	_struck = false
	_locked = false
	enemy.stop()
	enemy.play_attack_anim(anim, windup)
	enemy.telegraph(windup)
	play_cue(CUE, -4.0, CUE.get_length() - windup)

func process(delta: float):
	_t -= delta
	if not _struck:
		_aim()
	if not _struck and _t <= 0.0:
		_struck = true
		enemy.lunge(0.3)
		var at := enemy.floor_point() + _dir * 1.2
		Sfx.play_at("golem_stomp", at + Vector3.UP * 0.5, 1.0)
		FX.dust_ring(enemy.get_parent(), at, 0.8)
		if enemy.player_alive():
			_land(enemy.player)
	if _struck and _t <= -0.45:
		finish()


## It turns with you until AbRampage.SLAM_LOCK before it lands, or until you dash or slide in time.
func _aim() -> void:
	if _locked or not enemy.player_alive():
		return
	var to := enemy.direction_to_player().slide(Vector3.UP)
	_dir = to.normalized() if to.length() > 0.01 else _dir
	var m: MeleeCombo = enemy.player.melee
	if _t <= AbRampage.SLAM_LOCK or m.can_evade() and _t + m._last_move_ago <= m._dodge_time():
		_locked = true
		enemy.face_lock = _dir


func _land(p: Player) -> void:
	p.add_shake(0.4)
	if _in_strip(p.global_position):
		if enemy.height_gap() < 1.2 and enemy.can_see_player():
			enemy.hit_player(damage_mult, 5.0)
	elif p.melee.can_evade() and _in_strip(p.melee.move_origin):
		p.melee.try_evade()                              # dashed or slid out of it in time: a counter


func _in_strip(pos: Vector3) -> bool:
	var rel := (pos - enemy.global_position).slide(Vector3.UP)
	var along := rel.dot(_dir)
	return along > -0.3 and along <= reach + 0.4 and absf(rel.dot(_dir.cross(Vector3.UP))) <= AbRampage.SLAM_HALF + 0.4


func physics_process(_delta: float):
	enemy.stop()
