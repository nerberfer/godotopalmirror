extends EnemyAbility
class_name AbDive
## SCARAB SWARMER - Dive (enemy rework, Dec 2026: Sandstone, floors 1-2, teaches the beat).
##   WINDUP (WIND_QUICK 0.9 s): stops in the air, wings flared, buzzing up in pitch
##          (scarab_buzz), still turning to follow you.
##   DIVE:  rams in a straight line through where you stood when it committed. Dash or slide
##          out of its path to counter. Running into it (a dash or slide through it included)
##          always hurts (Drayton, Dec 20 2026: a slide into the dive dodged it). Walking clear
##          gives no counter.
##   SKID:  it overshoots and ploughs to a stop low, at chest height (clip "crash", then dazed in "stunned"), for SKID_TIME: open to a string
##          (hops across the pack count as one string). A counter's free hold keeps it there.
##   RISE:  climbs back up to rejoin the swarm.
## The pack takes turns (Enemy.takes_turns): only one scarab winds up or dives at a time.

@export var dive_speed: float = 15.0
@export var dive_time: float = 0.7
@export var hit_radius: float = 1.1
## How long it stays down after a dive, in reach (about two beats on any weapon).
@export var skid_time: float = 2.0
## Its height above the floor while skidding (chest height: a level swing reaches it).
@export var skid_height: float = 1.0

enum Phase { WINDUP, DIVE, SKID, RISE }
var _phase := Phase.WINDUP
var _t := 0.0
var _dir := Vector3.ZERO
var _hit := false
var _launch_pos := Vector3.ZERO
var _hover := 0.0
var _skid_v := Vector3.ZERO
var _crashing := false
const CRASH := 0.6               # s of the crash clip (scarab_rig.py) before it hangs there dazed


func _init() -> void:
	dodged_by = []      # no contact dodge: touching the diving scarab hurts, even mid-dash
	windup = WIND_QUICK

func enter():
	_phase = Phase.WINDUP
	_t = windup
	_hit = false
	_hover = enemy.hover_height
	enemy.stop()
	enemy.play_attack_anim("dive_windup", windup)
	enemy.telegraph(windup)

## Snatched out of its dive.
func hook_open() -> bool:
	return _phase == Phase.DIVE

func process(delta: float):
	_t -= delta
	match _phase:
		Phase.WINDUP:
			if _t <= 0.0:
				_launch()
		Phase.DIVE:
			if not _hit and enemy.player_alive():   # lands when it reaches you (Enemy.strike_in)
				enemy.strike_in = maxf(enemy.center().distance_to(enemy.player.global_position) - _reach_r(), 0.0) / dive_speed
			elif _hit:
				enemy.strike_in = 99.0
			if not _hit and enemy.player_alive():
				var d := enemy.center().distance_to(enemy.player.global_position)
				if d < _reach_r():
					_hit = true
					enemy.hit_player(damage_mult, 6.0)
				elif _left_path():
					_hit = true
			if _t <= 0.0 or (enemy.get_slide_collision_count() > 0 and _t < dive_time - 0.1):
				_skid()
		Phase.SKID:
			if _crashing and _t <= skid_time - CRASH:
				_crashing = false
				enemy.play_anim("stunned", 1.0, true)
			if _t <= 0.0:
				_phase = Phase.RISE
				_t = 0.6
				enemy.hover_height = _hover
				enemy.play_anim("rise", 1.0, true)
		Phase.RISE:
			if _t <= 0.0:
				finish()

func physics_process(delta: float):
	match _phase:
		Phase.DIVE:
			pass                                     # kinematic: flies along its velocity
		Phase.SKID:
			# slides on along its dive, slowing to a stop
			_skid_v = _skid_v.move_toward(Vector3.ZERO, 9.0 * delta)
			enemy.move(_skid_v, _skid_v.length())
		_:
			enemy.stop()

func _launch() -> void:
	if not enemy.player_alive():
		finish()
		return
	_phase = Phase.DIVE
	_t = dive_time
	var target := enemy.player.global_position + Vector3.DOWN * 0.4
	_launch_pos = enemy.center()
	_dir = (target - _launch_pos).normalized()
	enemy.kinematic = true
	enemy.unstoppable = true
	enemy.velocity = _dir * dive_speed
	enemy.play_anim("dive", 1.0, true)
	Sfx.play_at("scarab_ram", _launch_pos)

## Award a miss only once the dive reaches the old position and will pass clear. "Reaches" is judged
## with the same swept hit shape as the contact check and strike_in (the front of the hit sphere,
## REACH_R ahead of its centre), so a dash timed from the shown ETA is still inside its dodge window
## when it is judged (Codex review, Dec 2026: waiting for the centre took ~0.1 s more, past DODGE_TIME).
func _left_path() -> bool:
	var melee := enemy.player.melee
	if not melee.can_evade():
		return false
	var along := (melee.move_origin - _launch_pos).dot(_dir)
	var closest := _launch_pos + _dir * along
	if along < 0.0 or (enemy.center() - closest).dot(_dir) < -_reach_r():
		return false
	var now := enemy.player.global_position
	var ahead := maxf(0.0, (now - enemy.center()).dot(_dir))
	if now.distance_to(enemy.center() + _dir * ahead) <= _reach_r():
		return false
	return closest.distance_to(melee.move_origin) <= _reach_r() and melee.try_evade()


## The hit sphere's radius round its centre: the contact check, strike_in and the exit counter all use it.
func _reach_r() -> float:
	return hit_radius + 0.5

## Down at chest height, sliding on: its window.
func _skid() -> void:
	_phase = Phase.SKID
	_t = skid_time
	enemy.strike_in = 99.0
	enemy.kinematic = false
	enemy.unstoppable = false
	enemy.velocity = Vector3.ZERO
	enemy.hover_height = skid_height
	enemy.reset_hover_base()                               # dove off a ledge: skid and rise over this floor
	_skid_v = Vector3(_dir.x, 0.0, _dir.z) * 3.0          # a short slide: it stays in reach
	_crashing = true
	enemy.play_anim("crash", 1.0, true)
	Sfx.play_at("scarab_crash", enemy.center())
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 0.7)

func exit():
	super()
	enemy.kinematic = false
	if _hover > 0.0:
		enemy.hover_height = _hover
