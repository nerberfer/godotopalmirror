class_name AbPillarCharge
extends AbCharge
## THE OPALBUSTER BOSS - his charge (the Opalbuster's Wrecker, AbCharge), which only his own crystals can stop: at the edge
## of the island he digs his claws in, and nothing is gained. A crystal doesn't stop him dead. He bursts through and runs on PLOW s more, so hiding behind one
## isn't enough: be out of his line. Every pillar he goes through is a mark under his bar, kept from one charge to the next; at
## OpalBoss.need() he goes down stunned and Exposed. Two pillars in one line count twice.

const PACE := 11.0                     # m/s, all the way (the Opalbuster gathers speed)
const LONG_RUN := 2.4                 # s: from one edge to the other
const PLOW := 0.42
const AGAIN := WIND_STD               # the wind-up of the runs after the first
const DOWN := 6.0

var boss: OpalBoss
var _runs := 0
var _broke := false                   # a pillar, this run
var _jam := 0.0                       # s he has been running on the spot
var _full := false                    # enough of them


func enter():
	boss = enemy.get_node("Boss") as OpalBoss
	windup = WIND_HEAVY
	steer = 1.8
	knock = 10.0
	_runs = int(OpalBoss.RUNS[boss.stage])
	_full = false
	_wind_up()


func _wind_up() -> void:
	_broke = false
	_jam = 0.0
	_runs -= 1
	super.enter()
	enemy.play_attack_anim("paw", windup)
	if windup < WIND_HEAVY:
		play_cue(CUE, -2.0, maxf(CUE.get_length() - windup, 0.0))


func _pace(_at: float) -> float:
	return PACE


func _comes_again() -> bool:
	return false                      # (his next runs are his own: finish)


func _grind(_delta: float) -> void:
	pass


## He steers for you, never round a crystal.
func _way_round() -> Vector3:
	var w := boss.lane_to(enemy.player.global_position)
	return Vector3(w.x, 0, w.z)


func _launch() -> void:
	super._launch()
	if _phase == Phase.RUN:
		_t = LONG_RUN


func process(delta: float):
	if _phase == Phase.STUNNED:
		_stun_t += delta
		if _stun_t >= DOWN:
			boss.reset_marks()
			finish()
		return
	super.process(delta)


func physics_process(delta: float):
	if _phase == Phase.WINDUP and boss.give_ground(windup - _t):
		return
	if _phase == Phase.WINDUP:
		enemy.face_lock = Vector3.ZERO
	if _phase != Phase.RUN:
		super.physics_process(delta)
		return
	if not _broke:
		_steer(delta)
	enemy.move(_dir, PACE)
	for i in enemy.get_slide_collision_count():
		var w := enemy.get_slide_collision(i).get_collider() as OpalPillar
		if w:
			_through(w)
			return
	_jam = _jam + delta if enemy.get_real_velocity().slide(Vector3.UP).length() < 2.5 and _t < LONG_RUN - 0.15 else 0.0
	if _jam > 0.12 or _t < LONG_RUN - 0.08 and enemy.wall_hit_normal() != Vector3.ZERO and enemy.wall_hit_normal().dot(_dir) < -0.4:
		if _broke:
			_skid()
		else:
			_turned()


func _through(w: OpalPillar) -> void:
	w.shatter(_dir)
	_broke = true
	_locked = true
	enemy.face_lock = _dir
	_t = PLOW
	_full = boss.smash() or _full
	if enemy.player_alive():
		enemy.player.add_shake(0.6)


## The end of a run (AbCharge calls it when its time is up).
func _skid() -> void:
	if _full:
		_crash()
		_stun_t = 0.0
		enemy.expose_fallen(DOWN)
		return
	super._skid()


func finish() -> void:
	if _phase == Phase.SKID and not _full and _runs > 0 and not boss.pillars().is_empty() and enemy.player_alive():
		windup = AGAIN
		_wind_up()
		return
	super.finish()


## The edge: his claws tear up the floor.
func _turned() -> void:
	super._skid()
	_skid_v = Vector3.ZERO
	var at := enemy.floor_point() + _dir * 1.2 + Vector3.UP * 0.2
	FX.debris(enemy.get_parent(), at, STONE, 10, 3.0)
	FX.puffs(enemy.get_parent(), at, STONE, 5, 1.2)
	FX.burst(enemy.get_parent(), at, PillarBeam.PINK, 10, 5.0, 0.11)
	Sfx.play_at("golem_stomp", at, 0.0, 0.8)
