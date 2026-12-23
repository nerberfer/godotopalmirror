class_name AbLiveFloor
extends EnemyAbility
## THE OPALBUSTER BOSS - the floor turns to crystal (LiveFloor). He drives both fists into it, the points creep out from
## them to the walls of the pit, and as they arrive they stand up: be off the ground, and stay off until they sink.
## Drayton, Dec 22 2026: it has to "consistently deal a lot of damage while the player is on the floor", so it hurts at once and
## again every TICK for as long as you stand on it. Three to five waves of it were "too long": the spikes "should last just barely
## longer than the time a jump, two wall jumps, and a dash would keep you in the air". So one wave, of LIVE. That chain was
## measured with real input between two pillars at 48 timings: 3.0 to 3.2 s in the air. One more
## dash, before the first kick (which hands the dash back), covers the rest; without it you take one hit at the end.
## From the second stage a shard flies off his back at where you are just after it goes live: the kick itself takes you out of
## its way. His fists are stuck all the while, so he can be struck from the air.

const LIVE := 3.3
const TICK := 0.62                   # s between hits while you stand on it (Player's invuln_time is 0.6)
const SLAM := 1.1                     # s his fists go in
const RISE := 0.07
const SINK := 0.16
const REST := 0.9
const SHARD_AT := 0.12
const SHARD_TIME := 0.95               # it takes this long from any distance: kick off before it gets there
const SHARD := preload("res://scenes/enemies/projectiles/thrown_crystal.tscn")
const CUE := preload("res://audio/sfx/enemy/opal_slam_cue.wav")
const SWELL := preload("res://audio/sfx/enemy/geo_ring_low.wav")

enum Phase { WIND, LIVE, REST }
var phase := Phase.WIND
var boss: OpalBoss
var floor_: LiveFloor
var _t := 0.0
var _hit := false
var _tick := 0.0
var _shot := false
var _slammed := false


func _init() -> void:
	committed = true
	needs_sight = false
	max_range = 60.0
	windup = WIND_HEAVY
	dodged_by = []


func enter():
	boss = enemy.get_node("Boss") as OpalBoss
	enemy.stop()
	if boss.pillars().is_empty():                  # nothing to kick off: pillars first
		enemy._seq.push_front("Floor")
		emit_signal("Transitioned", self, "Pillars")
		return
	phase = Phase.WIND
	_t = 0.0
	_slammed = false
	boss.quiet()
	enemy.telegraph(windup)
	enemy.play_attack_anim("quake", SLAM)
	boss.glow.charge("RL", SLAM, 0.1)
	play_cue(CUE, -2.0, maxf(CUE.get_length() - SLAM, 0.0))


func physics_process(delta: float):
	enemy.stop()
	_t += delta
	var p := enemy.player
	if not enemy.player_alive():
		finish()
		return
	if phase != Phase.REST:
		p.melee.keep_counter()                    # (a counter you had ready outlasts it)
	match phase:
		Phase.WIND:
			enemy.strike_in = maxf(windup - _t, 0.0)
			enemy.winding = enemy.strike_in
			if not _slammed and _t >= SLAM:
				_slam()
			if _slammed:
				var u := clampf((_t - SLAM) / (windup - SLAM), 0.0, 1.0)
				floor_.front = lerpf(1.0, floor_.reach + 1.0, u)
				floor_.heat = 0.35 + 0.65 * u * u
			if _t >= windup:
				_stand_up()
		Phase.LIVE:
			enemy.strike_in = 99.0
			floor_.up = clampf(_t / RISE, 0.0, 1.0)
			if not _shot and boss.stage > 0 and _t >= SHARD_AT:
				_shot = true
				_fire()
			_tick -= delta
			if _tick <= 0.0 and floor_.under(p):
				_hit = true
				_tick = TICK
				Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, 3.0, [])
				Sfx.play_at("opal_pillar", p.global_position, 0.0, 1.2)
			if _t >= LIVE:
				if not _hit:
					p.melee.try_dodge(["jump", "dash"], LIVE)
				_t = 0.0
				phase = Phase.REST
				enemy.play_anim("quake_free", 1.0, true)
		Phase.REST:
			enemy.strike_in = 99.0
			floor_.up = maxf(1.0 - _t / SINK, 0.0)
			floor_.heat = maxf(1.0 - _t / 0.5, 0.0)
			if _t > SINK:
				floor_.front = lerpf(floor_.reach, 0.0, clampf((_t - SINK) / 0.5, 0.0, 1.0))
			if _t >= REST:
				finish()


func _slam() -> void:
	_slammed = true
	floor_ = LiveFloor.new()
	enemy.get_parent().add_child(floor_)
	floor_.global_position = enemy.floor_point()
	floor_.grow(boss.middle, 16.0)
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 1.6)
	FX.debris(enemy.get_parent(), enemy.floor_point() + Vector3.UP * 0.3, OpalPillar.COLOR, 20, 5.0, 0.16, -10.0, 0.6)
	Sfx.play_at("golem_stomp", enemy.floor_point(), 4.0, 0.7)
	enemy.player.add_shake(0.5)
	play_cue(SWELL, -2.0, maxf(SWELL.get_length() - (windup - SLAM), 0.0))


func _stand_up() -> void:
	phase = Phase.LIVE
	enemy.play_anim("quake_hold")               # stuck fast: he hauls at his fists until it is over
	_t = 0.0
	_hit = false
	_tick = 0.0
	_shot = false
	floor_.heat = 1.0
	Sfx.play_at("crystal_eruption", enemy.player.global_position + Vector3.DOWN, 2.0, 0.85)
	enemy.player.add_shake(0.2)


func _fire() -> void:
	var from := (enemy.model as EnemyModel).part_point("BackShard", enemy.center() + Vector3.UP * enemy.body_height * 0.4) if enemy.model \
			else enemy.center()
	from.y = maxf(from.y, enemy.floor_point().y + enemy.body_height * 0.8)
	var c = SHARD.instantiate()
	enemy.get_parent().add_child(c)
	c.global_position = from
	c.launch((enemy.player.global_position - from) / SHARD_TIME, enemy.attack_damage * 0.6, enemy)
	FX.burst(enemy.get_parent(), from, OpalPillar.COLOR, 10, 4.0, 0.1)
	Sfx.play_at("wisp_shard", from, 3.0, 0.8)


func exit():
	boss.glow.off()
	super.exit()
	if is_instance_valid(floor_):
		floor_.queue_free()
	floor_ = null
