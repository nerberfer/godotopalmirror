extends AbEyeVolley
class_name AbEyeGust
## THE UNBLINKING SENTRY - the gust (Drayton, Dec 22 2026: "an attack that does no damage but blasts the player all the
## way to the back wall and forces them to dodge several attacks to close the distance").
##   DRAW   it leans back and draws in air, every eye screwed shut.
##   BLOW   the eyes fly open and you are thrown to the wall behind you. It can't be dodged and it doesn't hurt.
##   RUN    a wind keeps blowing out from it (SentryEyes.blow) while its eyes fire one after another (AbEyeVolley's shots,
##          without the call). Once it has been blind (SentryEyes.sweeps) it also sweeps (AbEyeSweep), by turns; every
##          second gust starts with the sweep. Walking in against it is slow, so several reach you on the way, and each that hits throws you back out
##          (SentryEyes.on_judged). A pillar shelters you but gets you nowhere.
##   SPENT  you got close (SentryEyes.CLOSE): it holds its fire and gasps, though the wind keeps blowing. Hit it: that
##          shuts an eye, stops the wind and brings the next gust. Wait too long and it draws breath and blows you out again
##          (Drayton, Dec 23 2026: no shots up close, they landed almost at once).
## Only that hit stops the wind (Drayton, Dec 22 2026: it "shouldn't stop blowing until it gets hit").

const DRAW := 1.6
const THROW := 25.0                    # m/s outward...
const THROW_UP := 4.5
const THROW_MAX := 0.9                 # ... for this long, or until a wall stops you
const CLEAR := 10.0                    # m of open floor it looks for behind you
const SETTLE := 0.1                    # after you land, before its first wind-up
const WIND := [4.5, 4.7, 4.9]          # m/s against you, by stage (you run at 6.2)
const SHOTS := [4, 6]                  # at least, at most; then a sweep, then shots again (no sweep in the first stage), for as long as you are away
const SHOT_BEAT := [1.1, 1.0, 0.95]
const PAIR_EVERY := [0, 4, 3]          # from the second stage every so many shots come as a quick pair...
const PAIR_GAP := 0.6                  # ... this far apart
const QUICKEN := 0.06                  # less of that for each eye you have shut
const GUST_REACH := 18.0               # the arcs reach you at the wall
const SPENT := 1.6                     # out of breath once you get there (SentryEyes.ARRIVE)...
const DAWDLE := 4.0                    # ... or this long if you hang back just inside CLOSE
const OUT := 1.5                       # m past CLOSE that is out again
const DRAW_CUE := preload("res://audio/sfx/enemy/sentry_draw.wav")
const DUST := Color(0.86, 0.72, 0.55)

enum Phase { DRAW, BLOW, RUN, SPENT }
var phase := Phase.DRAW
var _pt := 0.0
var _at: Array[float] = []             # when each shot leaves, from the first
var _air: CPUParticles3D = null
var _here := 0.0                       # s you have been right at its foot


func enter():
	super.enter()
	_pt = 0.0
	if eyes.wind > 0.0:                    # back from the sweep, and you still aren't there
		_run()
		return
	_draw()


func _draw() -> void:
	phase = Phase.DRAW
	_pt = 0.0
	enemy.play_attack_anim("gust", DRAW)
	enemy.winding = DRAW
	play_cue(DRAW_CUE, -1.0)
	_draw_air()


func _make_order() -> void:
	_deal(randi_range(SHOTS[0], SHOTS[1]))
	_at.clear()
	_time_shots()


## A pair never opens with the jump: you would still be in the air.
func _time_shots() -> void:
	for k in range(_at.size(), order.size()):
		if k == 0:
			_at.append(0.0)
			continue
		var every: int = PAIR_EVERY[eyes.stage]
		var quick: bool = every > 0 and k % every == every - 1 and SentryEyes.KIND[order[k - 1]] != SentryEyes.Kind.LOW \
				and SentryEyes.KIND[order[k - 1]] != SentryEyes.KIND[order[k]]
		_at.append(_at[k - 1] + (PAIR_GAP if quick else _beat()) + leeway(SentryEyes.KIND[order[k - 1]], SentryEyes.KIND[order[k]]))


func _fires_at(k: int) -> float:
	return _first + _at[k]


func _gap(k: int) -> float:
	return _at[k] - _at[k - 1]


func _beat() -> float:
	return float(SHOT_BEAT[eyes.stage]) - QUICKEN * (4 - eyes.open_eyes().size())


func process(delta: float):
	_pt += delta
	match phase:
		Phase.DRAW:
			enemy.winding = maxf(DRAW - _pt, 0.0)
			if _pt >= DRAW:
				_blow()
		Phase.BLOW:
			eyes.staring = true
			for i in 4:
				eyes.flare[i] = maxf(1.0 - _pt * 2.0, 0.0)
			if _pt >= THROW_MAX or (_pt > 0.15 and enemy.player_alive() and not enemy.player.is_blown()):
				eyes.can_shut = true                   # (not before you have landed: a swing already on its way would count)
				eyes.blow(WIND[eyes.stage])
				eyes.gusts += 1
				if eyes.sweeps() and eyes.gusts % 2 == 0:
					emit_signal("Transitioned", self, "Sweep")
					return
				_run()
		Phase.RUN:
			if _away_for_good():
				return
			if eyes.close():
				_hold_fire()
				return
			if eyes.sweeps() and _next >= order.size():
				emit_signal("Transitioned", self, "Sweep")       # (the wind blows on, and it hands back here)
				return
			if not eyes.sweeps() and order.size() - _next < 2:
				_deal_more()
			super.process(delta)
		Phase.SPENT:
			if _away_for_good():
				return
			enemy.strike_in = eyes.next_shot()
			_here += delta if eyes.arrived() else 0.0
			if _here >= SPENT or _pt >= DAWDLE:
				_draw()
			elif enemy.distance_to_player() > SentryEyes.CLOSE + OUT:
				_make_order()
				_next = 0
				_wound = false
				_run()


func _deal_more() -> void:
	var was := order.duplicate()
	_deal(SHOTS[1])
	if SentryEyes.KIND[order[0]] == SentryEyes.KIND[was.back()]:
		order.pop_front()                  # (never the same move twice running)
	was.append_array(order)
	order = was
	_called = order.size()
	_time_shots()


## You died, or climbed out of its pit: nobody to blow at.
func _away_for_good() -> bool:
	if eyes.wind > 0.0 and enemy.player_alive() and absf(enemy.height_gap()) <= EnemyWander.BOSS_WAKE_GAP + 1.0:
		return false
	eyes.calm()
	finish()
	return true


func _run() -> void:
	phase = Phase.RUN
	_t = 0.0
	_called = order.size()                 # no call: you can see them coming
	_first = SETTLE + WIND_STD


func _blow() -> void:
	phase = Phase.BLOW
	_pt = 0.0
	stop_cue()
	enemy.winding = 0.0
	_stop_air()
	var at := enemy.floor_point()
	Sfx.play_at("sentry_gust", enemy.center(), 3.0)
	FX.dust_ring(enemy.get_parent(), at, 2.2, DUST)
	var p := spray(enemy, 0.8, 70, 26.0, FX.PUFF, 0.55, 0.7)
	p.one_shot = true
	p.explosiveness = 0.95
	p.emitting = true
	p.get_tree().create_timer(2.0).timeout.connect(p.queue_free)
	if enemy.player_alive():
		enemy.player.blow_away(_way_out() * THROW, THROW_MAX, THROW_UP)
		enemy.player.add_shake(0.6)


## Straight out from it, or as little to the side as clears the pillars.
func _way_out() -> Vector3:
	var out := enemy.direction_to_player()
	out.y = 0.0
	out = out.normalized()
	var space := enemy.get_world_3d().direct_space_state
	var from := enemy.player.global_position
	var best := out
	var far := 0.0
	for deg: float in [0.0, 12.0, -12.0, 24.0, -24.0, 36.0, -36.0, 50.0, -50.0]:
		var way := out.rotated(Vector3.UP, deg_to_rad(deg))
		var clear := CLEAR
		for side: float in [-0.6, 0.0, 0.6]:
			var at := from + way.cross(Vector3.UP) * side
			var q := PhysicsRayQueryParameters3D.create(at, at + way * CLEAR, enemy.player.collision_mask,
					[enemy.get_rid(), enemy.player.get_rid()])
			var hit := space.intersect_ray(q)
			if hit:
				clear = minf(clear, at.distance_to(hit.position))
		if clear > far + 0.5:
			far = clear
			best = way
		if clear >= CLEAR:
			break
	return best


## You made it in: it gasps, and for that long nothing but the wind comes at you.
func _hold_fire() -> void:
	phase = Phase.SPENT
	_here = 0.0
	_pt = 0.0
	stop_cue()
	enemy.winding = 0.0
	eyes.staring = false
	eyes.flare.fill(0.0)
	enemy.play_anim("float", 1.0)
	Sfx.play_at("eye_strain", enemy.center(), 2.0, 0.55)


func _reach() -> float:
	return GUST_REACH


## Streaks of dusty air drawn into it.
func _draw_air() -> void:
	_stop_air()
	_air = spray(enemy, 1.4, 60, 1.0, FX.STREAK, 0.16, 0.7)
	_air.emission_ring_radius = 6.0
	_air.emission_ring_inner_radius = 3.5
	_air.radial_accel_min = -26.0
	_air.radial_accel_max = -18.0
	_air.emitting = true


func _stop_air() -> void:
	if is_instance_valid(_air):
		_air.emitting = false
		_air.get_tree().create_timer(1.5).timeout.connect(_air.queue_free)
	_air = null


## Particles sent out flat, every way round, from a ring `up` metres above the Sentry's foot.
static func spray(e: Enemy, up: float, amount: int, speed: float, style: int, size: float, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	FX.shape(p, style, size)
	p.emitting = false
	p.amount = amount
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_height = 2.6 if style == FX.STREAK else 1.0
	p.emission_ring_radius = 1.6
	p.emission_ring_inner_radius = 0.9
	p.direction = Vector3.RIGHT
	p.spread = 180.0
	p.flatness = 1.0
	p.initial_velocity_min = speed * 0.7
	p.initial_velocity_max = speed
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	p.color = DUST
	e.get_parent().add_child(p)
	p.global_position = e.floor_point() + Vector3.UP * up
	return p


func exit():
	super.exit()
	_stop_air()
