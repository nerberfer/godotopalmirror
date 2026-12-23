class_name AbLiveFloor
extends EnemyAbility
## THE OPALBUSTER BOSS - the floor turns to crystal (LiveFloor). He drives both fists into it, the points creep out from
## them to the edge of the island, and as they arrive they stand up: be off the ground, and stay off until they sink. Two crystals
## face to face come up near you as his fists go in, or the half that is missing if one stands there, so there is always a way (each takes
## OpalPillar.KICKS kicks).
## THE DIVE: his fists are stuck and the crystals on his back burn. Come down on him off a crystal and strike him, and it is over at
## once: the floor sinks and he goes over on his back for FLOORED (Drayton, Dec 23 2026, agreed to it as the fight's big moment;
## living through the floor is enough to win).
## Drayton, Dec 22 2026: it has to "consistently deal a lot of damage while the player is on the floor", so it hurts at once and
## again every TICK for as long as you stand on it. Three to five waves of it were "too long": the spikes "should last just barely
## longer than the time a jump, two wall jumps, and a dash would keep you in the air". So one wave, of LIVE. That chain was
## measured with real input between two pillars at 48 timings: 3.0 to 3.2 s in the air. One more
## dash, before the first kick (which hands the dash back), covers the rest; without it you take one hit at the end.

const LIVE := 3.3
const TICK := 0.62                   # s between hits while you stand on it (Player's invuln_time is 0.6)
const NEAR_YOU := 6.0                # m: a pair further off than this is no use to you
const SLAM := 1.1                     # s his fists go in
const RISE := 0.07
const SINK := 0.16
const REST := 0.9
const WARN := 1.5                    # s from his fists going in until the points stand: to the crystals and up
const DIVE_UP := 0.5                 # m your feet have to be up if you kicked off a crystal, ...
const DIVE_HIGH := 1.25              # ... and if you got there some other way (a jump from the floor gets 1.08)
const FLOORED := 3.0                 # s on his back and Exposed (opalbuster_rig.FLOORED), ...
const UP_AGAIN := 0.8                # ... then to his feet
const CUE := preload("res://audio/sfx/enemy/opal_slam_cue.wav")
const SWELL := preload("res://audio/sfx/enemy/geo_ring_low.wav")

enum Phase { WIND, LIVE, REST, FLOORED }
var phase := Phase.WIND
var boss: OpalBoss
var floor_: LiveFloor
var _t := 0.0
var _hit := false
var _tick := 0.0
var _slammed := false


func _init() -> void:
	committed = true
	needs_sight = false
	max_range = 60.0
	windup = SLAM + WARN
	dodged_by = []


func enter():
	boss = enemy.get_node("Boss") as OpalBoss
	enemy.stop()
	phase = Phase.WIND
	_t = 0.0
	_slammed = false
	boss.quiet()
	enemy.telegraph(windup)
	enemy.play_attack_anim("quake", SLAM)
	boss.glow.charge("RL", SLAM, 0.1)
	play_cue(CUE, -2.0, maxf(CUE.get_length() - SLAM, 0.0))
	if not enemy.hurt.is_connected(_struck):
		enemy.hurt.connect(_struck)


func physics_process(delta: float):
	if _t > OpalBoss.GIVE_FOR or not boss.give_ground(_t):
		enemy.face_lock = Vector3.ZERO
		enemy.stop()
	_t += delta
	var p := enemy.player
	if not enemy.player_alive():
		finish()
		return
	if phase < Phase.REST:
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
				boss.glow.off()
				enemy.play_anim("quake_free", 1.0, true)
		Phase.REST:
			_sink()
			if _t >= REST:
				finish()
		Phase.FLOORED:
			_sink()
			if _t >= FLOORED + UP_AGAIN:
				finish()


func _sink() -> void:
	enemy.strike_in = 99.0
	floor_.up = minf(floor_.up, maxf(1.0 - _t / SINK, 0.0))
	floor_.heat = maxf(1.0 - _t / 0.5, 0.0)
	if _t > SINK:
		floor_.front = minf(floor_.front, lerpf(floor_.reach, 0.0, clampf((_t - SINK) / 0.5, 0.0, 1.0)))


## A blow of yours from up in the air while his fists are stuck.
func _struck(attack: Attack) -> void:
	if enemy.state_machine.current_state != self or not _slammed or phase >= Phase.REST or attack.status_tick or not attack.slashed:
		return
	var p := enemy.player
	var need := DIVE_UP if p._walljumps > 0 else DIVE_HIGH
	if attack.attacker != p or p.is_on_floor() or p.global_position.y - Player.FEET < boss.middle.y + need or enemy.is_dead:
		return
	phase = Phase.FLOORED
	_t = 0.0
	stop_cue()
	boss.glow.off()
	enemy.winding = 0.0
	enemy.calm(0.1)
	enemy.play_anim("floored", 1.0, true)
	enemy.expose_fallen(FLOORED)
	p.health_component.grant_invuln(0.5)             # (you land as the points go down)
	p.add_shake(0.7)
	var at := enemy.center() + Vector3.UP * enemy.body_height * 0.35
	FX.burst(enemy.get_parent(), at, PillarBeam.PINK, 30, 8.0, 0.15)
	FX.debris(enemy.get_parent(), at, OpalPillar.COLOR, 22, 6.0, 0.17, -10.0, 0.8)
	Sfx.play_at("opal_crash", at, 3.0, 0.8)
	Sfx.play_at("opal_wreck", at, 0.0, 1.2)


## Straight from this into the charge, in his last stage.
func finish() -> void:
	super.finish()
	if boss.stage == 2 and phase == Phase.REST:
		enemy.attack_timer = 0.0


## Two crystals to kick between, unless two of those standing will do.
func _raise_pair() -> void:
	var mine := boss.pillars()
	for a in mine:
		for b in mine:
			var gap := a.global_position.distance_to(b.global_position)
			if a != b and a._kicks == 0 and b._kicks == 0 and gap > 4.6 and gap < 6.6 and a.faces(b) and b.faces(a) \
					and enemy.player.global_position.distance_to((a.global_position + b.global_position) * 0.5) < NEAR_YOU:
				return
	for a in mine:                                    # one that stands near you gets the other half
		var at := boss.partner_spot(a, NEAR_YOU) if a._kicks == 0 else Vector3.INF
		if at != Vector3.INF:
			for p in mine:
				if p != a:
					p.shatter(Vector3.ZERO)
			OpalPillar.plant(enemy.get_parent(), at, a.rotation.y, enemy)
			return
	var spots := boss.pair_spots()
	if spots.is_empty():
		return
	for p in mine:                                    # (his fists shake the old ones down)
		p.shatter(Vector3.ZERO)
	for i in 2:
		OpalPillar.plant(enemy.get_parent(), spots[i], spots[2], enemy)


func _slam() -> void:
	_slammed = true
	floor_ = LiveFloor.new()
	enemy.get_parent().add_child(floor_)
	floor_.global_position = enemy.floor_point()
	_raise_pair()
	floor_.grow(boss.middle, boss.room() - 0.3)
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
	boss.glow.charge("B", 0.5, LIVE)
	floor_.heat = 1.0
	Sfx.play_at("crystal_eruption", enemy.player.global_position + Vector3.DOWN, 2.0, 0.85)
	enemy.player.add_shake(0.2)


func exit():
	boss.glow.off()
	super.exit()
	enemy.play_anim(enemy.idle_anim)
	if is_instance_valid(floor_):
		floor_.queue_free()
	floor_ = null
