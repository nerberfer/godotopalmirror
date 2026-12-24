class_name AbIslandBreak
extends EnemyAbility
## THE OPALBUSTER BOSS - the end of a stage: he goes to the middle of the island, leaps as high as he can and comes down on it, and
## the ring round it breaks off (BossIsland). Its seams light up from the moment he crouches: WARN s to get off it. It strikes
## nobody itself; the drop does.

const GO_TIME := 3.5             # s at most he takes to get there
const WARN := 1.5                # s crouched
const UP := 9.5                  # m/s
const REST := 1.0
const CLEAR := 3.2               # m round the middle that he clears of crystals
const SHOVE := 7.0               # m/s: you are pushed out from under him
const CUE := preload("res://audio/sfx/enemy/opal_wreck.wav")

enum Phase { GO, WIND, AIR, REST }
var phase := Phase.GO
var boss: OpalBoss
var _t := 0.0


func _init() -> void:
	committed = true
	needs_sight = false
	max_range = 60.0
	windup = WARN


func enter():
	boss = enemy.get_node("Boss") as OpalBoss
	phase = Phase.GO
	_t = 0.0
	boss.quiet()
	enemy.play_anim("gallop", OpalStalk.GALLOP / OpalStalk.GALLOP_CLIP, true)


func physics_process(delta: float):
	_t += delta
	enemy.strike_in = 99.0
	match phase:
		Phase.GO:
			var gap := (boss.middle - enemy.global_position).slide(Vector3.UP).length()
			if gap < 4.5:                                   # nothing stands where he means to come down
				for c in boss.pillars():
					if (c.global_position - boss.middle).slide(Vector3.UP).length() < CLEAR:
						c.shatter((c.global_position - enemy.global_position).slide(Vector3.UP).normalized())
			if gap < 1.2 or _t > GO_TIME:
				_crouch()
				return
			var w := boss.way_to(boss.middle)
			enemy.move(Vector3(w.x, 0, w.z), OpalStalk.GALLOP if gap > 2.0 else 4.0)
		Phase.WIND:
			enemy.stop()
			enemy.winding = maxf(WARN - _t, 0.0)
			_warn(0.25 + 0.5 * _t / WARN)
			if _t >= WARN:
				phase = Phase.AIR
				_t = 0.0
				enemy.kinematic = true
				_through(true)
				enemy.velocity = Vector3.UP * UP
				enemy.play_anim("leap_air", 1.0, true)
				Sfx.play_at("toad_leap", enemy.center(), 3.0, 0.55)
				FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 1.6)
		Phase.AIR:
			enemy.velocity.y -= Enemy.GRAVITY * 1.25 * delta
			_warn(0.75 + 0.25 * minf(_t / 1.4, 1.0))
			if _t > 0.3 and enemy.is_on_floor():
				_come_down()
		Phase.REST:
			enemy.stop()
			_make_room()
			if _t >= REST:
				finish()


func _crouch() -> void:
	phase = Phase.WIND
	_t = 0.0
	enemy.stop()
	enemy.telegraph(WARN)
	var m := enemy.model as EnemyModel
	if m:
		m.strike_at["leap_windup"] = 0.7
	enemy.play_attack_anim("leap_up", WARN)
	boss.glow.charge("RL", WARN + 1.4, 0.1)
	play_cue(CUE, 0.0, maxf(CUE.get_length() - WARN - 0.5, 0.0))
	if enemy.player_alive():
		enemy.player.add_shake(0.25)


func _warn(heat: float) -> void:
	var island := BossIsland.of(enemy)
	if island:
		island.warn(heat)


func _come_down() -> void:
	phase = Phase.REST
	_t = 0.0
	enemy.kinematic = false
	enemy.velocity = Vector3.ZERO
	enemy.play_anim("land", 1.0, true)
	var at := enemy.floor_point()
	FX.dust_ring(enemy.get_parent(), at, 2.4)
	FX.debris(enemy.get_parent(), at + Vector3.UP * 0.3, BossIsland.GLINT, 24, 6.0, 0.17, -10.0, 0.8)
	Sfx.play_at("golem_stomp", at, 6.0, 0.6)
	if enemy.player_alive():
		enemy.player.add_shake(0.9)
	var island := BossIsland.of(enemy)
	if island:
		island.drop()


## You can't stand on him, nor he on you.
func _through(on: bool) -> void:
	var p: Player = enemy.player
	if on:
		enemy.add_collision_exception_with(p)
		p.add_collision_exception_with(enemy)
	else:
		enemy.remove_collision_exception_with(p)
		p.remove_collision_exception_with(enemy)


func _make_room() -> void:
	var off := enemy.player.global_position - enemy.global_position
	off.y = 0.0
	if off.length() > enemy.body_radius + 0.6:
		return
	off = off.normalized() if off.length() > 0.1 else enemy.global_basis.z
	enemy.player.velocity.x = off.x * SHOVE
	enemy.player.velocity.z = off.z * SHOVE


func exit():
	enemy.kinematic = false
	_through(false)
	boss.glow.off()
	super.exit()
