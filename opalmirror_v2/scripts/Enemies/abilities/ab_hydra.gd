extends EnemyAbility
class_name AbHydra
## THE THORN HYDRA - its heads strike (HydraBoss). One phrase: a list of blows, each a kind and how long after the last one it lands.
##   L  the Plough  drags along the floor to one side, creaking DOWN, and sweeps across it: jump
##   H  the Crest   rears up on the other side, creaking UP, and sweeps across at head height: slide
##   B  the Fang    draws back over the bulb, gaping, rattling, and lunges at your chest: dash
##   X  both sweeps from the same side with a curtain (DashVeil) hung between their necks, floor to over your head: dash
## Each blow winds up WIND_STD, its own way, with its own cue from its own head, so the order they start in is the order they
## land in: hear it, look for it, answer it. Early on they take turns; later the wind-ups overlap (stage: how often it has bloomed).
## A sweep reaches as far as you are, so there is no standing out of it, and runs on past you; a lunge follows you until LOCK
## s from you. Whichever way you avoided it, the head that missed ends up in the floor (HydraBoss.stick), until the phrase is over
## and OPEN s more: choose which to hack at. A head that hit you comes back at once.
## A cut head's blows drop out of the phrase; a wall with one head left is that head's own sweep.
## Once the hedge is up the Fang ends the phrase: missing you, it is the vine to ride, and the others hold off (_hold_back).
## The gaps leave time for one move to end before the next is due: a jump lasts 0.94 s, a slide 0.5 s.

const PHRASES := [
	[
		[["L", 0.0], ["H", 1.9], ["B", 1.8]],
		[["H", 0.0], ["L", 1.8], ["B", 1.8]],
		[["B", 0.0], ["L", 1.7], ["H", 1.9]],
		[["L", 0.0], ["B", 1.8], ["H", 1.7]],
	],
	[
		[["L", 0.0], ["H", 1.1], ["B", 1.0], ["X", 1.9]],
		[["X", 0.0], ["B", 1.2], ["L", 1.3], ["H", 1.2]],
		[["H", 0.0], ["L", 0.85], ["B", 1.1], ["H", 1.0]],
		[["B", 0.0], ["X", 1.3], ["B", 1.4], ["L", 1.1]],
	],
	[
		[["L", 0.0], ["H", 1.05], ["B", 0.8], ["L", 0.9], ["H", 1.05], ["B", 0.8]],
		[["X", 0.0], ["B", 1.0], ["X", 1.0], ["B", 1.0], ["L", 0.8]],
		[["H", 0.0], ["L", 0.75], ["B", 0.9], ["H", 0.7], ["L", 0.8], ["B", 0.9]],
		[["B", 0.0], ["L", 0.75], ["H", 1.05], ["B", 0.8], ["X", 1.2]],
	],
]
const OPEN := [3.0, 2.5, 2.2]     # s the heads stay stuck once the last blow is over (more for each one that missed)
const OPEN_EACH := 0.5
const RIDE_OPEN := 7.0           # s they stay stuck when one of them is the vine to ride, and nothing else comes
const FIRST := 1.35              # s to the first landing
const SWEEP := 0.55
const WALL_SWEEP := 0.75
const START := deg_to_rad(88.0)  # a sweep starts this far to the side of you...
const PAST := deg_to_rad(32.0)   # ...and ends this far beyond
const MIN_R := 3.6
const MAX_R := 19.0
const OVER := 1.4                # m past you its head goes by, so it is the neck that meets you, not a mouthful of teeth...
const WALL_OVER := 2.0           # ...or the middle of the curtain
const WIDE := 0.7                # past the head's middle a sweep still reaches this far
const LOW_Y := 0.42
const HIGH_Y := 1.72
const WALL_Y := 2.35             # the wall's upper head
const SPEED := 19.0
const TURN := 3.2
const LOCK := 0.15
const HIT_R := 0.8
const FLY_ON := 2.6              # m past you the Fang comes down
const FANG_REACH := 20.0
const AGAIN := 0.42              # s a stuck head needs to tear loose for its next blow
const KNOCK := 5.0
const CUES := {
	"L": preload("res://audio/sfx/enemy/hydra_low.wav"),
	"H": preload("res://audio/sfx/enemy/hydra_high.wav"),
	"B": preload("res://audio/sfx/enemy/hydra_fang.wav"),
	"X": preload("res://audio/sfx/enemy/hydra_wall.wav"),
}
const DODGE := {"L": "jump", "H": "slide", "B": "dash", "X": "dash"}

enum { WAIT, WIND, STRIKE, DONE }


class Blow:
	var kind := "L"
	var heads: Array = []
	var land := 0.0              # when it meets you, on the phrase's clock, if you stand still
	var wind := 1.2
	var state := WAIT
	var side := 1.0              # which side a sweep comes from (+1 your left..., the sign of its bearing)
	var dir := Vector3.FORWARD   # the line to you it was locked on
	var radius := 6.0
	var t0 := 0.0                # when the strike began
	var judged := false
	var hit := false
	var eta := 99.0
	var vel := Vector3.ZERO      # the Fang's flight
	var locked := false
	var end := Vector3.ZERO
	var last := 0.0
	var scrape := 0.0


var boss: HydraBoss
var blows: Array = []
var _t := 0.0
var _open_t := -1.0              # the opening after the phrase, counting down
var _loose := 0.0
var _wall: HydraWall = null
var _voice := {}
var _last_side := 1.0
var _last_phrase := randi() % 4
var force: Array = []            # a phrase to play next, for tests


func _init() -> void:
	committed = true
	needs_sight = false
	windup = WIND_STD
	max_range = 30.0
	cooldown = 0.0
	dodged_by = ["jump", "slide", "dash"]


func usable(_dist: float, _sees: bool) -> bool:
	return _cd <= 0.0 and _hydra() != null and boss.necks != null and boss.heads_left() > 0 and not boss.want_hedge


func _hydra() -> HydraBoss:
	if boss == null and enemy:
		boss = enemy.get_node_or_null("Boss") as HydraBoss
	return boss


func enter():
	_hydra()
	enemy.stop()
	_t = 0.0
	_open_t = -1.0
	blows.clear()
	var phrase: Array = force
	if phrase.is_empty():
		var all: Array = PHRASES[mini(boss.stage, 2)]
		_last_phrase = (_last_phrase + randi_range(1, all.size() - 1)) % all.size()      # never the same one twice running
		phrase = all[_last_phrase]
	force = []
	var at := FIRST
	var busy := [-9.0, -9.0, -9.0]
	for step in phrase:
		var b := Blow.new()
		b.kind = step[0]
		at += float(step[1]) if not blows.is_empty() else 0.0
		b.heads = {"L": [0], "H": [1], "B": [2], "X": [0, 1]}[b.kind].filter(func(h): return boss.alive(h))
		if b.heads.is_empty():
			at -= float(step[1]) * 0.55 if not blows.is_empty() else 0.0      # its head is off: a beat of peace, not a whole gap
			continue
		if b.kind == "X" and b.heads.size() == 1:
			b.kind = "L" if b.heads[0] == 0 else "H"
		for h in b.heads:                                  # it has to have landed, and torn loose
			at = maxf(at, float(busy[h]) + AGAIN + WIND_STD)
		b.land = at
		for h in b.heads:
			busy[h] = at
		_last_side = -_last_side if b.kind != "B" else _last_side
		b.side = _last_side
		blows.append(b)
	if blows.is_empty():
		finish()
		return
	enemy.telegraph(blows[0].land)


## A blow is winding up or on its way.
func pending() -> bool:
	return _open_t < 0.0


## The next blow you have to answer, or null.
func next_blow() -> Blow:
	var best: Blow = null
	for b in blows:
		if b.state < DONE and not b.judged and (best == null or b.eta < best.eta):
			best = b
	return best


func physics_process(_delta: float):
	enemy.stop()


func process(delta: float):
	if not enemy.player_alive():
		_drop_all()
		finish()
		return
	_t += delta
	var going := false
	var soon := 99.0
	var wind := 0.0
	for b: Blow in blows:
		if b.state == DONE:
			continue
		# a head cut off in the middle of it: its blow is over
		b.heads = b.heads.filter(func(h): return boss.alive(h))
		if b.heads.is_empty():
			_stop_voice(b)
			b.state = DONE
			continue
		if b.kind == "X" and b.heads.size() == 1 and b.state <= WIND:
			b.kind = "L" if b.heads[0] == 0 else "H"
			_end_wall()
		going = true
		match b.state:
			WAIT:
				b.eta = b.land - _t
				if _t >= b.land - _lead(b) - b.wind:
					_start_wind(b)
			WIND: _wind(b, delta)
			STRIKE: _strike(b, delta)
		if b.state in [WIND, STRIKE] and not b.judged:
			soon = minf(soon, b.eta)
		if b.state == WIND:
			wind = maxf(wind, b.eta)
	enemy.strike_in = soon
	enemy.winding = wind
	if going:
		return
	_opening(delta)


## How long before it lands a blow's strike starts.
func _lead(b: Blow) -> float:
	match b.kind:
		"B":
			var from := boss.necks.at[2] if b.state != WAIT else boss.enemy.floor_point() + Vector3.UP * 3.4
			return clampf(from.distance_to(boss.chest()) - 0.3, 1.0, 16.0) / SPEED
		"X": return WALL_SWEEP * _u_at(0.0)
	return SWEEP * _u_at(0.0)


## A sweep's way across: slow to start, whipping through, hauled up at the end. How far (0..1) at time share u.
static func _way(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


## The share of the sweep's time at which it crosses bearing `b` off the locked line (measured toward its far side).
static func _u_at(b: float) -> float:
	var k := clampf((START + b) / (START + PAST), 0.0, 1.0)
	return 0.5 - sin(asin(1.0 - 2.0 * k) / 3.0)


func _to_player() -> Vector3:
	var d := boss.chest() - enemy.floor_point()
	d.y = 0.0
	return d.normalized() if d.length() > 0.05 else boss.facing()


func _start_wind(b: Blow) -> void:
	b.state = WIND
	for h in b.heads:
		if boss.mode[h] == HydraBoss.Mode.STUCK:
			boss.pull_free(h)
		boss.set_mode(h, HydraBoss.Mode.BUSY)
	# sweeps come from the side their head has further to swing, unless one is waiting there already
	if b.kind in ["L", "H"]:
		var r := boss.necks.at[b.heads[0]] - enemy.floor_point()
		var lean := _to_player().signed_angle_to(Vector3(r.x, 0, r.z), Vector3.UP) if Vector2(r.x, r.z).length() > 0.5 else 0.0
		b.side = signf(lean) if absf(lean) > 0.1 else b.side
	_say(b)


## The cue, from the head itself (they overlap, so each has its own voice).
func _say(b: Blow) -> void:
	var h: int = b.heads.back()
	var v: AudioStreamPlayer3D = _voice.get(h)
	if v == null or not is_instance_valid(v):
		v = AudioStreamPlayer3D.new()
		v.bus = &"SFX"
		v.max_distance = 60.0
		v.unit_size = 14.0
		enemy.get_parent().add_child(v)
		_voice[h] = v
	v.stream = CUES[b.kind]
	v.global_position = boss.necks.at[h]
	v.volume_db = -2.0
	v.play()
	Sfx.groove.cue_dip(v.stream.get_length())


func _stop_voice(b: Blow) -> void:
	for h in b.heads:
		if _voice.has(h) and is_instance_valid(_voice[h]):
			_voice[h].stop()


func _arc(dir: Vector3, bearing: float, r: float, y: float) -> Vector3:
	return enemy.floor_point() + dir.rotated(Vector3.UP, bearing) * r + Vector3.UP * y


func _wind(b: Blow, delta: float) -> void:
	b.eta = maxf(b.land - _t, 0.0)
	var lead := _lead(b)
	var u := clampf(1.0 - (b.land - lead - _t) / b.wind, 0.0, 1.0)
	b.dir = _to_player()
	b.radius = clampf(enemy.distance_to_player() + (WALL_OVER if b.kind == "X" else OVER), MIN_R, MAX_R)
	for h in b.heads:
		boss.glow[h] = smoothstep(0.0, 0.7, u) * (0.85 + 0.15 * sin(_t * 26.0))
		if _voice.has(h) and is_instance_valid(_voice[h]):
			_voice[h].global_position = boss.necks.at[h]
	var hold := smoothstep(0.0, 0.45, u)
	var last := smoothstep(0.82, 1.0, u)                 # the last hitch back before it goes
	if b.kind == "B":
		# back over the bulb in an S, gaping, swaying after you like a snake
		var sway := sin(_t * 6.0) * 0.28 * (1.0 - last)
		var side := Vector3.UP.cross(b.dir)
		var at := enemy.floor_point() + b.dir * (0.3 - 0.75 * last) + side * sway + Vector3.UP * (3.35 + 0.35 * hold - 0.25 * last)
		var shiver := Vector3(sin(_t * 61.0), sin(_t * 53.0), 0.0) * 0.035 * u
		boss.seek(2, at + shiver, (boss.chest() - boss.necks.at[2]).normalized(), 0.35 + 0.65 * smoothstep(0.1, 0.8, u), 9.0, delta)
		if u >= 1.0:
			_launch(b)
		return
	# a sweep: out to its side, in front of you, and held there straining
	var wound := START + deg_to_rad(7.0) * last
	var r := lerpf(maxf(b.radius * 0.55, 3.2), b.radius * 0.75, last)
	for h in b.heads:
		var low: bool = h == 0
		var strain := sin(_t * (17.0 if low else 11.0)) * 0.045 * (0.3 + u)
		var y := LOW_Y if low else (WALL_Y + 0.25 if b.kind == "X" else 3.0 + 0.35 * hold - 0.9 * last)
		var at := _arc(b.dir, b.side * (wound + strain * (1.0 if low else 0.5)), r, y)
		var look := (boss.chest() - boss.necks.at[h]).normalized()
		if low:
			look = Vector3(look.x, -0.05, look.z).normalized()
		boss.seek(h, at, look, 0.25 + (0.25 if low else 0.45) * u + 0.1 * sin(_t * 23.0) * u, 7.5, delta)
		boss.necks.low[h] = move_toward(boss.necks.low[h], 1.0 if low else 0.0, delta * 3.0)
		boss.necks.roll[h] = lerpf(boss.necks.roll[h], 0.0, minf(delta * 5.0, 1.0))
	b.scrape -= delta
	if b.scrape <= 0.0 and u > 0.2:
		b.scrape = lerpf(0.15, 0.05, u)
		if 0 in b.heads:                                 # soil ploughed up where it drags
			var at := boss.necks.at[0]
			at.y = boss.floor_y() + 0.1
			FX.debris(enemy.get_parent(), at, HydraBoss.SOIL, 3, 2.4, 0.12, -9.0, 0.4)
		if 1 in b.heads:
			FX.debris(enemy.get_parent(), boss.necks.at[1], Color(0.2, 0.42, 0.33), 2, 1.4, 0.1, -3.0, 0.8)      # leaves shaken off its mane
	if b.kind == "X":
		if _wall == null:
			_wall = HydraWall.new()
			enemy.get_parent().add_child(_wall)
		_wall.draw_between(boss.necks.points(0), boss.necks.points(1), smoothstep(0.15, 0.75, u), 9.0, boss.chest())
	if u >= 1.0:
		_let_go(b)


func _let_go(b: Blow) -> void:
	b.state = STRIKE
	b.t0 = _t
	b.last = START
	Sfx.play_at("elder_swing" if b.kind != "H" else "whoosh_heavy", boss.necks.at[b.heads[0]], 0.0, {"L": 0.95, "H": 1.15, "X": 0.8}[b.kind])


func _launch(b: Blow) -> void:
	b.state = STRIKE
	b.t0 = _t
	b.vel = (boss.chest() - boss.necks.at[2]).normalized() * SPEED
	Sfx.play_at("whoosh_heavy", boss.necks.at[2], 1.0, 1.05)
	Sfx.play_at("vine_lash", boss.necks.at[2], 0.0, 0.8)
	_spare_dash()


## Never without the one move that answers this.
func _spare_dash() -> void:
	var p := enemy.player
	p.stamina = maxf(p.stamina, minf(Player.COST_DASH, p._stamina_max()))


func _pay_back() -> void:
	var p := enemy.player
	p.stamina = minf(p.stamina + Player.COST_DASH, p._stamina_max())


func _strike(b: Blow, delta: float) -> void:
	if b.kind == "B":
		_fly(b, delta)
	else:
		_sweep(b, delta)


# ---------------------------------------------------------------- the sweeps

func _sweep(b: Blow, delta: float) -> void:
	var span := WALL_SWEEP if b.kind == "X" else SWEEP
	var u := clampf((_t - b.t0) / span, 0.0, 1.0)
	var bear := START - (START + PAST) * _way(u)          # from its side (+) across you (0) and beyond (-)
	# it reaches out to where you are as it comes round
	var r := lerpf(b.radius * 0.75, b.radius, smoothstep(0.0, 0.45, u))
	var spin := -b.side
	for h in b.heads:
		var y := LOW_Y
		if h == 1:
			y = WALL_Y if b.kind == "X" else lerpf(2.45, HIGH_Y, smoothstep(0.0, 0.35, u))
			y = lerpf(y, 0.5, smoothstep(0.8, 1.0, u))                    # down into the floor at the end of it
		var at := _arc(b.dir, b.side * bear, r, y)
		var out := (at - enemy.floor_point()) * Vector3(1, 0, 1)
		var along := Vector3.UP.cross(out.normalized()) * spin
		boss.place(h, at, along * 0.85 + out.normalized() * 0.5 + Vector3.DOWN * 0.15 * smoothstep(0.7, 1.0, u), 0.75, delta)
		boss.necks.roll[h] = lerpf(boss.necks.roll[h], 0.35 * spin, minf(delta * 9.0, 1.0))
	b.scrape -= delta
	if 0 in b.heads and b.scrape <= 0.0:
		b.scrape = 0.03
		var at := boss.necks.at[0]
		FX.debris(enemy.get_parent(), Vector3(at.x, boss.floor_y() + 0.15, at.z), HydraBoss.SOIL, 5, 3.6, 0.14, -9.0, 0.45)
	if b.kind == "X" and _wall:
		_wall.draw_between(boss.necks.points(0), boss.necks.points(1), 1.0, 9.0 if b.judged else _eta_sweep(b, span), boss.chest())
	_judge_sweep(b, bear, span)
	b.last = bear
	if u >= 1.0:
		b.state = DONE
		if b.kind == "X":
			_end_wall()
		if not b.judged:
			_judge_gone(b)
		for h in b.heads:
			if b.hit:
				boss.pull_free(h)
			else:
				boss.stick(h, boss.necks.at[h], boss.necks.aim[h])


## Your bearing off the locked line, positive toward the side it comes from.
func _bearing(b: Blow, pos: Vector3) -> float:
	var d := pos - enemy.floor_point()
	d.y = 0.0
	return b.dir.signed_angle_to(d, Vector3.UP) * b.side if d.length() > 0.05 else 0.0


func _eta_sweep(b: Blow, span: float) -> float:
	var at := _u_at(-_bearing(b, boss.chest()))
	return maxf(b.t0 + at * span - _t, 0.0)


func _in_reach(b: Blow, pos: Vector3) -> bool:
	var d := pos - enemy.floor_point()
	var up := pos.y - Player.FEET - boss.floor_y()
	d.y = 0.0
	return d.length() <= b.radius + WIDE and up > -1.0 and up < 2.5


func _judge_sweep(b: Blow, bear: float, span: float) -> void:
	if b.judged:
		return
	b.eta = _eta_sweep(b, span)
	var p := enemy.player
	var at := p.global_position
	var evading := false
	if not _in_reach(b, at) and p.melee.can_evade() and _in_reach(b, p.melee.move_origin):
		at = p.melee.move_origin                             # dashed or slid out of it
		evading = true
	if not _in_reach(b, at):
		return
	var half := atan2(0.45, maxf(enemy.distance_to_player(), 0.5))
	var mine := _bearing(b, at)
	if mine > b.last + half or mine < bear - half:
		return
	b.judged = true
	b.eta = 99.0
	if evading:
		p.melee.try_evade()
		return
	match b.kind:
		"L": _low(b, p)
		"H": _high(b, p)
		"X": _through(b, p)


func _judge_gone(b: Blow) -> void:
	b.judged = true
	b.eta = 99.0


func _low(b: Blow, p: Player) -> void:
	if enemy.height_gap() >= AbVineWhip.CLEAR_HEIGHT:
		p.melee.try_dodge(["jump"], AbVineWhip.JUMP_WINDOW)
	else:
		_hurt_player(b, p, [], KNOCK)


func _high(b: Blow, p: Player) -> void:
	var body := p.get_node("CollisionShape3D") as CollisionShape3D
	var half := (body.shape as CapsuleShape3D).height * 0.5
	var line := boss.floor_y() + AbVineWhip.HIGH_Y
	if body.global_position.y + half < line - 0.05:
		p.melee.try_dodge(["slide"], AbVineWhip.SLIDE_WINDOW)
	elif body.global_position.y - half <= line + 0.1:
		_hurt_player(b, p, [], KNOCK * 0.7)


func _through(b: Blow, p: Player) -> void:
	if not _hurt_player(b, p, ["dash"], KNOCK) and _sees(p):
		DashVeil.broke(p)
		Sfx.play_at("hydra_part", boss.chest(), -4.0)
		if _wall:
			_wall.tear()


## The way from the head to you is clear (a pillar between you takes the blow). Not from the bulb: its own hedge stands there.
func _sees(p: Player) -> bool:
	var to := boss.chest()
	var from := enemy.floor_point()
	from.y = to.y
	var d := to - from
	if d.length() > 4.5:
		from = to - d.normalized() * (d.length() - 4.0)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	if boss.hedge:
		q.exclude = [boss.hedge.get_rid()]
	return p.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## True if it hurt you (then the head isn't stuck).
func _hurt_player(b: Blow, p: Player, dodges: Array, knock: float) -> bool:
	if not _sees(p):
		return false
	var hp: float = p.health_component.health
	Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, knock, dodges)
	b.hit = p.health_component.health < hp
	if b.hit:
		p.add_shake(0.35)
	return b.hit


func _end_wall() -> void:
	if _wall and is_instance_valid(_wall):
		_wall.fall()
	_wall = null


# ---------------------------------------------------------------- the lunge

func _fly(b: Blow, delta: float) -> void:
	var p := enemy.player
	var at := boss.necks.at[2]
	var to := boss.chest() - at
	if not b.judged:
		b.eta = to.length() / SPEED
		if b.eta > LOCK and not b.locked:
			var walk := p.velocity * Vector3(1, 0, 1)
			var want := (boss.chest() + walk.limit_length(8.0) * minf(b.eta, 0.6) - at).normalized() * SPEED
			var ang := b.vel.angle_to(want)
			var ax := b.vel.cross(want)
			if ang > 0.001 and ax.length() > 0.01:
				b.vel = b.vel.rotated(ax.normalized(), minf(ang, TURN * delta))
		else:
			b.locked = true
	elif at.distance_to(b.end) > 0.3:
		var want := (b.end - at).normalized() * SPEED                 # past you, and down
		b.vel = b.vel.lerp(want, 1.0 - exp(-14.0 * delta))
	var next := at + b.vel * delta
	var q := PhysicsRayQueryParameters3D.create(at, next + b.vel.normalized() * 0.5, 1)
	if boss.hedge:
		q.exclude = [boss.hedge.get_rid()]
	var wall := enemy.get_world_3d().direct_space_state.intersect_ray(q)
	boss.place(2, next, b.vel, 1.0 if not b.judged else 0.3, delta)
	if not b.judged:
		var seg := next - at
		var k := clampf((boss.chest() - at).dot(seg) / maxf(seg.length_squared(), 1e-6), 0.0, 1.0)
		if boss.chest().distance_to(at + seg * k) <= HIT_R:
			b.judged = true
			b.eta = 99.0
			_past(b)
			Sfx.play_at("vine_chomp", next, 0.0, 0.8)
			if not _hurt_player(b, p, ["dash"], KNOCK):
				_pay_back()
		elif b.locked and b.vel.dot(boss.chest() - next) < 0.0 or next.distance_to(enemy.floor_point()) > FANG_REACH:
			b.judged = true
			b.eta = 99.0
			_past(b)
			if p.melee.can_evade():
				var o := p.melee.move_origin + (boss.chest() - p.global_position) - next
				var d := b.vel.normalized()
				if (o - d * o.dot(d)).length() <= HIT_R + 0.3 and p.melee.try_evade():
					_pay_back()
	var down := next.y <= boss.floor_y() + 0.45
	if b.judged and (down or next.distance_to(b.end) < 0.45) or not wall.is_empty() or _t - b.t0 > 1.6:
		b.state = DONE
		if not b.judged:
			_judge_gone(b)
		if b.hit:
			boss.pull_free(2)
		else:
			boss.stick(2, next, b.vel)
			if boss.hedge:
				_hold_back(b)


## The way over the hedge lies open: whatever hasn't struck yet is called off, so there is time to see it and take it
## (Drayton, Dec 22 2026: "i just get spammed with attacks before i can do anything on the blue vine").
func _hold_back(fang: Blow) -> void:
	for b: Blow in blows:
		if b == fang or not b.state in [WAIT, WIND]:
			continue
		if b.state == WIND:
			_stop_voice(b)
			for h in b.heads:
				if boss.mode[h] == HydraBoss.Mode.BUSY:
					boss.set_mode(h, HydraBoss.Mode.FREE)
			if b.kind == "X":
				_end_wall()
		b.state = DONE


func _past(b: Blow) -> void:
	var d := Vector3(b.vel.x, 0.0, b.vel.z).normalized()
	b.end = boss.chest() + d * FLY_ON
	b.end.y = boss.floor_y() + 0.35


# ---------------------------------------------------------------- the opening

func _opening(delta: float) -> void:
	var stuck := boss.stuck_heads()
	enemy.strike_in = 99.0
	enemy.winding = 0.0
	if _open_t < 0.0:
		_open_t = float(OPEN[mini(boss.stage, 2)]) + OPEN_EACH * (stuck.size() - 1) if not stuck.is_empty() else 0.5
		if boss.hedge and 2 in stuck:
			_open_t = RIDE_OPEN
		_loose = 0.0
	_open_t = maxf(_open_t - delta, 0.0)
	if _open_t > 0.0 and not (stuck.is_empty() and _open_t > 0.5):
		return
	# out they come, one after the other
	_loose -= delta
	if _loose <= 0.0:
		_loose = 0.3
		if stuck.is_empty():
			finish()
		else:
			boss.pull_free(stuck[0])


func _drop_all() -> void:
	_end_wall()
	for b in blows:
		_stop_voice(b)
	blows.clear()
	if boss:
		for h in 3:
			if boss.mode[h] in [HydraBoss.Mode.BUSY, HydraBoss.Mode.STUCK]:
				boss.pull_free(h)


func exit():
	_drop_all()
	super.exit()


func _exit_tree() -> void:
	for h in _voice:
		if is_instance_valid(_voice[h]):
			_voice[h].queue_free()
	if _wall and is_instance_valid(_wall):
		_wall.queue_free()
