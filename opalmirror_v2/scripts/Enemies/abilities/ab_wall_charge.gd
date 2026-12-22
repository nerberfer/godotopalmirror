class_name AbWallCharge
extends AbCharge
## THE OPALBUSTER BOSS - his charge (the Opalbuster's Wrecker, AbCharge), which only his own crystal walls can stop: the pit's
## stone just turns him round. A wall doesn't stop him dead. He bursts through and runs on PLOW s more, so hiding behind one
## isn't enough: be out of his line. Every wall he goes through is a mark under his bar, kept from one charge to the next; at
## OpalBoss.need() he goes down stunned and Exposed. Two walls in one line count twice.

const LONG_RUN := 2.4                 # s: the pit is wide
const PLOW := 0.42
const AGAIN := WIND_STD               # the wind-up of the runs after the first
const DOWN := 6.0

var boss: OpalBoss
var _runs := 0
var _broke := false                   # a wall, this run
var _full := false                    # enough of them


func enter():
	boss = enemy.get_node("Boss") as OpalBoss
	windup = WIND_HEAVY
	_runs = boss.need()
	_full = false
	_wind_up()


func _wind_up() -> void:
	_broke = false
	_runs -= 1
	super.enter()
	enemy.play_attack_anim("paw", windup)
	if windup < WIND_HEAVY:
		play_cue(CUE, -2.0, maxf(CUE.get_length() - windup, 0.0))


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
	if _phase != Phase.RUN:
		super.physics_process(delta)
		return
	if not _broke:
		_steer(delta)
	enemy.move(_dir, SPEED)
	for i in enemy.get_slide_collision_count():
		var w := enemy.get_slide_collision(i).get_collider() as CrystalWall
		if w:
			_through(w)
			return
	if _t < LONG_RUN - 0.08 and enemy.wall_hit_normal() != Vector3.ZERO and enemy.wall_hit_normal().dot(_dir) < -0.4:
		if _broke:
			_skid()
		else:
			_turned()


func _through(w: CrystalWall) -> void:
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
		_crash(true)
		_stun_t = 0.0
		enemy.expose_weak(DOWN)
		return
	super._skid()


func finish() -> void:
	if _phase == Phase.SKID and _runs > 0 and not boss.walls().is_empty() and enemy.player_alive():
		windup = AGAIN
		_wind_up()
		return
	super.finish()


## The pit's stone: he shakes it off.
func _turned() -> void:
	super._skid()
	_skid_v = -_dir * 2.5
	var at := enemy.center() + _dir * enemy.body_radius
	FX.debris(enemy.get_parent(), at, STONE, 10, 3.0)
	FX.puffs(enemy.get_parent(), at, STONE, 5, 1.2)
	Sfx.play_at("golem_stomp", at, 0.0, 0.8)
