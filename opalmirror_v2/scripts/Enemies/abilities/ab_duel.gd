class_name AbDuel
extends AbRampage
## THE OPALBUSTER BOSS up close: a string of three or four blows, always ending on a slam (two or three until Dec 23
## 2026, when Drayton found him "not attacking the player enough"). Drayton, Dec 23 2026: "how am i supposed
## to dodge his closeup attacks? it seems unclear and i just end up dashing away when he starts". (Backing off beat all three of his
## old blows, and up close his body hid them.) So he stands off STAND m, all of him in view, each blow has a shape of its own with
## one clear answer, and the right answer leaves you where you can hit him:
##   SLAM    rears up, both fists straight overhead, down before him: step aside. The last of a string sticks for STUCK, his head hangs
##           in reach, and he tears a crystal up out of the floor with them (OpalBoss.grow). Back away and you're safe, but he is free again first
##   PLOUGH  crouched, one fist dragged back along the floor, spitting sparks, then ripped through it: a wave of crystal runs out
##           (OpalWave). Jump it. Backing away, it catches you
##   LUNGE   arms thrown wide, legs apart, a roar, and he throws himself at you: slide between his legs. He covers more ground than
##           you can back up, and his arms are too wide to step round
## Missing you costs him nothing but the slam's STUCK. Clean dodges chain into one counter.

const CLIP_AT := 1.2              # where each blow lands in its clip (opalbuster_rig.BLOW_AT)
const STAND := 5.6                # m between you as he winds up (nearer, his fists are over your view)...
const TOO_NEAR := OpalBoss.TOO_NEAR             # ... nearer than this he gives ground first
const GIVE_FOR := OpalBoss.GIVE_FOR             # s of a wind-up he may still shift his feet
const CLOSE := 8.0                # m/s: ... and come after you, between two blows
const STEP := 0.3                 # s before a slam lands he steps in with it
const STEP_TO := 2.9
const STEP_SPEED := 10.0
const SLAM_FAR := 4.4             # m from him the slam reaches
const STUCK := 1.5                # opalbuster_rig.SLAM_STICK
const TEAR := 0.16                # s into tearing them out, the crystal comes up
const AFTER_SLAM := 0.5           # s to be up again
const PULL := 0.35                # s until his fists are free of a slam that doesn't end the string: only the last one sticks
const FLY := 0.5                  # opalbuster_rig.LUNGE_FLY
const FLY_MIN := 7.0              # m
const FLY_MAX := 11.0
const PAST := 3.4                 # m past you he comes down
const ARMS := 2.7                 # m each side of him
const FRONT := 2.0                # m before him his arms shut
const AFTER_LUNGE := 0.5
const AFTER_PLOUGH := 0.25
const BREATH := 0.45
const CUE_ROAR := preload("res://audio/sfx/enemy/opal_wreck.wav")
const FIST := {"slam": "RL", "plough": "L", "lunge": "RL"}

enum Part { WIND, SWEEP, STUCK, FLY, REST }

var boss: OpalBoss
var plan: Array[String] = []
var _i := 0
var _part := Part.WIND
var _u := 0.0                     # s into this part
var _wind_t := 0.0
var _speed := 0.0
var _hit := false                 # this blow struck you
var _grown := false
var _spark := 0.0


func enter():
	boss = enemy.get_node("Boss") as OpalBoss
	reach_k = SLAM_FAR / SLAM_REACH
	enemy.stop()
	plan.assign(boss.next_string())
	_i = 0
	_t = 0.0
	_wind(WIND_STD)


func _wind(wind: float) -> void:
	var k := plan[_i]
	_part = Part.WIND
	_u = 0.0
	_hit = false
	_wind_t = wind
	_t_slam = _t + wind
	_t_end = _t_slam
	_phase = Phase.SLAM_WIND
	var dodges: Array[String] = []
	if k != "slam":
		dodges.append("jump" if k == "plough" else "slide")
	var cue: AudioStream = {"slam": CUE_SLAM, "plough": CUE_LOW, "lunge": CUE_HIGH}[k]
	_next(cue, {"slam": -3.0, "plough": -4.0, "lunge": -6.0}[k], dodges, _t_slam)
	if cue.get_length() > wind + 0.1:
		play_cue(cue, -3.0, cue.get_length() - wind)
	if k == "lunge":
		Sfx.play_at("opal_growl", enemy.center() + Vector3.UP, 5.0, 0.85)
	var m := enemy.model as EnemyModel
	if m:
		m.start_at["duel_" + k] = CLIP_AT - wind
	enemy.play_anim("duel_" + k, 1.0, true)
	boss.glow.charge(String(FIST[k]), wind, SWEEP if k == "plough" else 0.1)


func physics_process(delta: float):
	if _part == Part.FLY:
		enemy.move(_dir, _speed)
		_catch()
		return
	if _part != Part.WIND or not enemy.player_alive():
		enemy.stop()
		return
	var d := enemy.distance_to_player()
	var to := enemy.direction_to_player().slide(Vector3.UP).normalized()
	var left := _t_slam - _t
	if not _locked:
		enemy.face_lock = to
	if plan[_i] == "slam" and left < STEP:
		if d > STEP_TO:
			enemy.move(_dir if _locked else to, minf((d - STEP_TO) / maxf(left, 0.03), STEP_SPEED))
		else:
			enemy.stop()
	elif boss.give_ground(_u):
		pass
	elif _u < GIVE_FOR and d > STAND + 0.8:
		var w := boss.way_to(enemy.player.global_position)
		enemy.move(Vector3(w.x, 0, w.z), minf(CLOSE, (d - STAND) * 6.0))
	else:
		enemy.stop()


func process(delta: float):
	if not enemy.player_alive():
		finish()
		return
	_t += delta
	_u += delta
	enemy.player.melee.keep_counter()
	var k := plan[_i]
	match _part:
		Part.WIND:
			enemy.winding = maxf(_t_slam - _t, 0.0)
			_aim(_t_slam)
			_foretell(k)
			if k == "plough" and _u > 0.3:
				_drag(delta)
			if _t >= _t_slam:
				enemy.winding = 0.0
				_blow(k)
		Part.SWEEP:
			_drag(delta)
			if _u >= SWEEP:
				_rest(AFTER_PLOUGH)
		Part.STUCK:
			if not _grown and _u >= STUCK + TEAR:
				_grown = true
				boss.grow(enemy.floor_point() + _dir * 2.9)
			if _u >= (STUCK + AFTER_SLAM if _i == plan.size() - 1 else PULL):
				_done()
		Part.FLY:
			if _u >= FLY:
				_land()
		Part.REST:
			if _u >= _t_low:
				_done()


## strike_in: when this blow would reach you where you are now.
func _foretell(k: String) -> void:
	var p := enemy.player
	var d := enemy.distance_to_player()
	var left := maxf(_t_slam - _t, 0.0)
	match k:
		"slam":
			# (he steps in with it: told by where it will reach, not where he stands)
			var rel := (p.global_position - enemy.global_position).slide(Vector3.UP)
			var far := SLAM_FAR + STEP_SPEED * minf(left, STEP)
			var meets := rel.dot(_dir) > -0.3 and rel.dot(_dir) < far and absf(rel.dot(_dir.cross(Vector3.UP))) <= SLAM_HALF + 0.4
			enemy.strike_in = left if meets and _level_ok(p.global_position) else 99.0
		"plough":
			enemy.strike_in = left + SWEEP * 0.4 + maxf(d - OpalWave.FROM, 0.0) / OpalWave.SPEED if d < OpalWave.REACH else 99.0
		"lunge":
			enemy.strike_in = left + maxf(d - FRONT, 0.0) / _fly_speed() if _level_ok(p.global_position) else 99.0


func _fly_speed() -> float:
	return clampf(enemy.distance_to_player() + PAST, FLY_MIN, FLY_MAX) / FLY


func _blow(k: String) -> void:
	_u = 0.0
	_locked = true
	enemy.face_lock = _dir
	match k:
		"slam":
			var hp: float = enemy.player.health_component.health
			_slam()                                    # (AbRampage: the strip, the dust and the dodge)
			_hit = enemy.player.health_component.health < hp
			OpalPillar.floor_cracks(_scar(), 2.6).set_shader_parameter("power", 0.8)
			_part = Part.STUCK
			_grown = false
			enemy.strike_in = 99.0
		"plough":
			_part = Part.SWEEP
			Sfx.play_at("whoosh_heavy", enemy.center(), 1.0, 0.85)
			OpalWave.send(enemy, enemy.floor_point(), _dir, enemy.attack_damage * damage_mult, SWEEP * 0.4)
			enemy.strike_in = 99.0
		"lunge":
			_part = Part.FLY
			_speed = _fly_speed()
			_resolved = false
			enemy.unstoppable = true
			_through(true)
			FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 1.2)
			Sfx.play_at("whoosh_heavy", enemy.center(), 3.0, 0.65)


## A patch of floor cracked by his fists, gone by the time he has them out.
func _scar() -> Node3D:
	var n := Node3D.new()
	enemy.get_parent().add_child(n)
	n.global_position = enemy.floor_point() + _dir * 2.4
	n.get_tree().create_timer(STUCK + TEAR).timeout.connect(n.queue_free)
	return n


## The fist in the floor: sparks and chips where it is.
func _drag(delta: float) -> void:
	_spark -= delta
	if _spark > 0.0:
		return
	_spark = 0.05
	var at := boss.glow.fist("L", enemy.floor_point())
	at.y = enemy.floor_point().y + 0.12
	FX.burst(enemy.get_parent(), at, PillarBeam.PINK, 4, 4.5, 0.1, -7.0, 0.4)
	FX.debris(enemy.get_parent(), at, STONE, 2, 3.0, 0.12, -9.0, 0.4)


# ---------------------------------------------------------------- the lunge
## You and he pass through each other while he is in the air: between his legs is a way through.
func _through(on: bool) -> void:
	var p: Player = enemy.player
	if p == null:
		return
	if on:
		enemy.add_collision_exception_with(p)
		p.add_collision_exception_with(enemy)
	else:
		enemy.remove_collision_exception_with(p)
		p.remove_collision_exception_with(enemy)


func _catch() -> void:
	if _resolved or not enemy.player_alive():
		return
	var p: Player = enemy.player
	var rel := (p.global_position - enemy.global_position).slide(Vector3.UP)
	enemy.strike_in = maxf(rel.dot(_dir) - FRONT, 0.0) / _speed
	if rel.dot(_dir) > FRONT:
		return
	_resolved = true
	enemy.strike_in = 99.0
	if absf(rel.dot(_dir.cross(Vector3.UP))) > ARMS or rel.dot(_dir) < -1.5 or not _level_ok(p.global_position):
		return
	var was: float = p.health_component.health
	_high_contact(p)                                   # (AbRampage: low enough is a slide between his legs, on time a counter)
	_hit = p.health_component.health < was


func _land() -> void:
	enemy.unstoppable = false
	enemy.strike_in = 99.0
	var at := enemy.floor_point() + _dir * 1.6
	FX.dust_ring(enemy.get_parent(), at, 1.3)
	FX.debris(enemy.get_parent(), at + Vector3.UP * 0.2, STONE, 10, 4.0, 0.15, -10.0, 0.5)
	Sfx.play_at("golem_stomp", at, 1.0, 0.85)
	if enemy.distance_to_player() < 10.0:
		enemy.player.add_shake(0.35)
	_rest(AFTER_LUNGE)


func _rest(time: float) -> void:
	_part = Part.REST
	_u = 0.0
	_t_low = time


func _done() -> void:
	if enemy.distance_to_player() > enemy.body_radius + 0.6:
		_through(false)
	elif _part == Part.REST and _u < _t_low + 1.0:
		return                                             # (you are still under him)
	enemy.face_lock = Vector3.ZERO
	_i += 1
	if _i < plan.size():
		_wind(WIND_QUICK + (0.1 if plan[_i] == "lunge" else 0.0))
		return
	finish()


func exit():
	_through(false)
	boss.glow.off()
	super.exit()
