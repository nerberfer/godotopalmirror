extends EnemyAbility
class_name AbLunge
## GULPING MOSSBACK - the leaping bite (Drayton, Dec 22 2026, of the slingshot along its own tongue that this replaces: it "feels a bit
## weird for the lunge. instead can we have it squat back and leap forward with it's mouth open for a bite?").
##   WIND   it shuffles back onto its haunches, growling, its mouth shut
##   FLY    it leaps, jaws wide, turning with you until LOCK before its mouth is on you: walking doesn't save you, a dash does
##   BITE   the jaws snap where you stood. It comes down just past you (or stops on you, if it got you): this is the boss you stay close
##          to, and your combo with it.
const GO := 1.2                  # the lunge clip: it leaves the floor
const SPEED := 17.0
const LOCK := 0.16               # s before the bite that it stops turning with you
const MOUTH := 1.7               # m from its middle to its teeth
const LANE := 1.7                # m either side of its path that its mouth takes (with yours)
const PAST := 2.6                # m past you it lands
const BACK := 4.5                # m/s: the shuffle back...
const ROOM := 5.0                # ...if you are closer than this
const LONGEST := 1.1             # s in the air
const BITE_LEN := 0.95           # the bite clip
const CUE := preload("res://audio/sfx/enemy/mossback_lunge.wav")

enum Phase { WIND, FLY, BITE }
var phase := Phase.WIND
var _t := 0.0
var _dir := Vector3.FORWARD
var _locked := false
var _from := Vector3.ZERO        # where it was when it stopped turning
var _along := 0.0                # m to you from there
var _goal := 0.0                 # m from there that it comes down
var _down := false
var _slow := 0.0                 # s it has hardly moved: something is in its way
var _was := Vector3.ZERO


func _init() -> void:
	dodged_by = ["dash"]
	committed = true
	windup = GO
	cooldown = 0.0
	max_range = 30.0
	damage_mult = 1.25


func enter():
	phase = Phase.WIND
	_t = 0.0
	_locked = false
	_down = false
	_slow = 0.0
	enemy.stop()
	enemy.play_anim("lunge", 1.0, true)
	enemy.telegraph(GO + 0.2)
	play_cue(CUE, 0.0)
	_aim()


func _aim() -> void:
	if enemy.player_alive():
		_dir = enemy.direction_to_player()
	enemy.face_lock = _dir


func process(delta: float):
	_t += delta
	match phase:
		Phase.WIND:
			_aim()
			enemy.strike_in = GO - _t + maxf(enemy.distance_to_player() - MOUTH, 0.0) / SPEED
			if _t >= GO:
				_leap()
		Phase.FLY, Phase.BITE:
			if enemy.player_alive():
				AbGulp.hold_combo(enemy)         # it leaps out from under your counter: the combo waits while it comes down
			if phase == Phase.BITE and _t >= BITE_LEN:
				finish()


func _leap() -> void:
	phase = Phase.FLY
	_t = 0.0
	Sfx.play_at("mossback_fling", enemy.center(), 2.0)
	enemy.play_anim("lunge_air", 1.0, true)
	if enemy.player:
		enemy.add_collision_exception_with(enemy.player)        # it bites you or misses you, it never shoves you along
		enemy.player.add_collision_exception_with(enemy)
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 1.6)


func physics_process(delta: float):
	if phase == Phase.WIND:
		if _t > 0.2 and _t < 0.65 and enemy.distance_to_player() < ROOM:
			enemy.move(-_dir, BACK)
		else:
			enemy.stop()
		return
	if _down:
		enemy.stop()
		return
	if not _locked:
		_aim()
		if enemy.distance_to_player() - MOUTH <= SPEED * LOCK or not enemy.player_alive():
			_locked = true
			_from = enemy.global_position
			_along = enemy.distance_to_player()
			_goal = _along + PAST
	enemy.move(_dir, SPEED)
	_slow = _slow + delta if enemy.global_position.distance_to(_was) < SPEED * delta * 0.25 else 0.0
	_was = enemy.global_position
	var gone := (enemy.global_position - _from).dot(_dir) if _locked else 0.0
	var blocked := _slow > 0.12 or (phase == Phase.FLY and _t > LONGEST)
	if phase == Phase.FLY:
		enemy.strike_in = maxf((_along - gone if _locked else enemy.distance_to_player()) - MOUTH, 0.0) / SPEED
		if blocked or (_locked and _along - gone <= MOUTH):
			_bite(gone, blocked)
	if blocked or (_locked and gone >= _goal):
		_land()


## The jaws shut: on you, or on where you were.
func _bite(gone: float, blocked: bool) -> void:
	phase = Phase.BITE
	_t = 0.0
	enemy.strike_in = 99.0
	enemy.play_anim("bite", 1.0, true)
	Sfx.play_at("mossback_chomp", AbBossLash.mouth_of(enemy), 1.0, 1.2)
	if not enemy.player_alive():
		return
	var p := enemy.player
	var rel := p.global_position - enemy.global_position
	rel.y = 0.0
	var ahead := rel.dot(_dir)
	var beside := (rel - _dir * ahead).length()
	if blocked and ahead > MOUTH + 0.8:
		return                                       # a wall or a pillar stopped it short of you
	if beside > LANE or p.global_position.y - 1.0 > enemy.floor_point().y + enemy.body_height:
		evade(beside, LANE)
	elif Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, 7.0, dodged_by):
		_goal = gone + 0.4                           # got you: it comes down right there


func _land() -> void:
	_down = true
	enemy.stop()
	enemy._knock = Vector3.ZERO
	enemy.velocity = Vector3.ZERO
	enemy.face_lock = Vector3.ZERO
	Sfx.play_at("mossback_land", enemy.center(), 1.0)
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 2.4)
	FX.debris(enemy.get_parent(), enemy.floor_point() + Vector3.UP * 0.3, Color(0.42, 0.5, 0.36), 16, 4.0, 0.14)
	if enemy.player_alive() and enemy.distance_to_player() < 14.0:
		enemy.player.add_shake(0.45)
	_part()


func _part() -> void:
	if enemy.player and is_instance_valid(enemy.player):
		enemy.remove_collision_exception_with(enemy.player)
		enemy.player.remove_collision_exception_with(enemy)


func exit():
	super()
	_part()
