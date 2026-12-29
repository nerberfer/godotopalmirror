extends EnemyAbility
class_name AbSandWave
## The Dune Burrower's Sand Wave (Drayton, Dec 20 2026; replaced the tail sweep): it rears up (WIND_STD,
## a rising rumble), slams its head into the sand in front of it, and a ridge of sand (SandWave) runs
## along the floor at you. Jump it as it passes to counter, or dash or slide out of its lane at the last
## moment. Its head stays in the sand for a moment after the slam: an opening.
## The Elder Burrower (Dec 22 2026) sends `waves` of them, WAVE_GAP apart, rearing right up again before each (Drayton: the
## second had no wind-up): a jump for each.
const CHARGE := preload("res://audio/sfx/enemy/sand_wave_charge.wav")
const SLAM_REACH := 1.5        # m in front of it where the head goes in and the wave starts (the model's slam spot)
const WAVE_GAP := 1.35         # s between the waves of one slam (burrower_boss.py: the slam2 and slam3 clips)
const RECOVER := 0.8           # s after the slam before it moves again (the head comes back out of the sand)

@export var slam_reach := SLAM_REACH
var waves := 1

var _sent := 0
var _left := 0.0
var _slammed := false
var _dir := Vector3.FORWARD
var _wave: SandWave

func _init() -> void:
	dodged_by = ["jump"]
	windup = WIND_STD
	min_range = 0.0
	max_range = 9.0

func enter():
	enemy.stop()
	enemy.telegraph(windup)
	enemy.play_attack_anim("burrow" if waves <= 1 else "slam%d" % mini(waves, 3), windup)
	play_cue(CHARGE, -7.0)
	_left = windup
	_slammed = false
	_sent = 0
	_wave = null
	_dir = enemy.direction_to_player()

func process(delta: float):
	_left -= delta
	if not enemy.player_alive():
		finish()
		return
	if not _slammed:
		_dir = enemy.direction_to_player()
		if _left <= 0.15:
			enemy.face_lock = _dir            # the head comes down where it will really go in
		var reach := maxf(enemy.distance_to_player() - slam_reach, 0.0)
		enemy.strike_in = maxf(_left, 0.0) + reach / SandWave.SPEED
		if _left <= 0.0:
			_slam()
		return
	enemy.strike_in = 99.0                   # the wave carries the threat now (its eta)
	if _sent < waves:
		enemy.strike_in = maxf(_left + WAVE_GAP * _sent, 0.0) + maxf(enemy.distance_to_player() - slam_reach, 0.0) / SandWave.SPEED
	if _sent < waves:
		# its head comes out of the sand, turns to you as it rears, and comes down where it will really go in
		var next := _left + WAVE_GAP * _sent
		enemy.face_lock = enemy.direction_to_player() if next <= 0.15 else (_dir if next > WAVE_GAP - 0.2 else Vector3.ZERO)
	if _sent < waves and _left <= -WAVE_GAP * _sent:
		_dir = enemy.direction_to_player()
		_send()
	if _left <= -(WAVE_GAP * (waves - 1) + RECOVER):
		finish()

func lands_in() -> float:
	return windup + maxf(enemy.distance_to_player() - slam_reach, 0.0) / SandWave.SPEED

func physics_process(_delta: float):
	enemy.stop()

func _slam() -> void:
	_slammed = true
	enemy.winding = 0.0
	stop_cue()
	_send()

## More waves of this slam still to come.
func pending() -> bool:
	return _sent < waves

func _send() -> void:
	_sent += 1
	# never past you: up close the wave comes up right in front of it
	var origin := enemy.floor_point() + _dir * clampf(enemy.distance_to_player() - 1.0, minf(0.6, slam_reach), slam_reach)
	_wave = SandWave.new()
	enemy.get_parent().add_child(_wave)
	_wave.launch(enemy, origin, _dir, enemy.attack_damage * damage_mult)
	FX.dust_ring(enemy.get_parent(), origin, 1.0, SandWave.DUST)
	FX.debris(enemy.get_parent(), origin + Vector3.UP * 0.3, SandWave.DUST, 22, 4.5, 0.18, -10.0, 0.7)
	Sfx.play_at("sand_wave_slam", origin, 0.0, 1.0 + 0.08 * (_sent - 1))
	if _sent < waves:
		play_cue(CHARGE, -7.0, maxf(CHARGE.get_length() - WAVE_GAP, 0.0))   # (the rumble rises again into the next)

func exit():
	if not _slammed or pending():
		stop_cue()
	super.exit()
