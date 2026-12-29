extends EnemyAbility
class_name AbGulp
## GULPING MOSSBACK - the gulp (Drayton, Dec 22 2026: "the gulp tongue should just dart straight at you and be unavoidable"; "i do like
## the idea of the tongue getting you and requiring a timing element but i feel like the pause is not very frog like"; "the stun should
## be more complicated than one timed swing"). A frog waits before it strikes, never after.
##   HOP     it leaps back out of your reach
##   STARE   dead still and silent, for a time you can't count, or till you come near: then the tongue. Your ring is faint: not yet.
##   DART    the tongue takes you, whatever you were doing (no damage: being grabbed is not being hit)
##   REEL    and yanks you in at once. Your combo ring closes on the moment to click: it turns Exposed just before. A swing then lands as
##           you reach its mouth, whatever the weapon: the pull and the bite are fitted to yours. One begun sooner is too early: not
##           Exposed, and bitten.
##   CHOMP   nothing hit it: the jaws shut. Chewed, then spat across the pit, and your combo is over. A perfect block holds them open and
##           counts as the hit (Guardian).
##   PRY     that hit has only wedged them open. It holds you there and swallows: NEED hits in all, each on the beat of your combo, and
##           each knocks them wide again and snaps one of the tongue's coils round you (TongueCoils). Moving only strains at them. Miss a beat and it spits you out (SPAT): no damage, no stun.
##   SMASHED the last one tears them open. `twice`: it hops back and grabs you again, with less time; else (or after both) it lies with its
##           tongue out, Exposed.
## Your combo waits through all of it, and a hit in time carries it on (Drayton: "i just want to be sure a successfully timed hit
## maintains it"). A bite ends it ("make a bit end the combo").
## A pillar between you takes the tongue: it lets go and tries again.

signal over(smashed: bool, missed: bool)

enum Phase { HOP, STARE, DART, REEL, CHOMP, SMASHED, AGAIN, GAGGED, RECOVER, MISS, PRY, SPAT }

const PULL := preload("res://audio/sfx/enemy/mossback_reel.wav")
const PULL_TAIL := 0.9           # the end of its sound, where it is at its top
const LEAVE := 0.3               # the hop_back clip: it leaves the floor...
const LANDS := 0.72              # ...and comes down
const HOP_LEN := 1.0
const FAR := 7.5                 # m from you that it hops to
const NARROW := 1.6              # m it keeps from a wall
const STARE := [0.35, 1.2]       # s, at random...
const STARE_AGAIN := [0.25, 0.7]
const NEAR := 1.2                # ...or till you are this close to being able to hit it (but STARE_MIN at least)
const STARE_MIN := 0.25
const THICK := 1.7               # its tongue
const DART_TIME := 0.08
const ON_BEAT := 0.32            # s after the grab that your ring closes
const OPEN := 0.2                # ...and that it turns Exposed: a click from here on counts
const WINDOW := 0.42             # s from then to click, before the jaws shut
const WINDOW_AGAIN := 0.36
const TAUT := 160.0              # m/s2 the pull starts with
const BITE := 1.95               # m from its middle to yours: in its jaws
const PULL_V := [9.0, 14.0]      # m/s: a snap, and faster if you would not be within reach when a swing on the beat lands
const EARLY_V := 15.0            # ...if you swung too early
const NEED := 3                  # hits to tear its jaws open
const SLACK := 0.3               # s past your next hit on the beat that they shut
const LEAN := 0.4                # PRY: m you can drag yourself toward where you push...
const LURCH := 0.35              # ...and s between two tugs at it
const ONE_HIT := 0.15            # s in which more damage is still the same hit
const OPEN_FOR := 3.0            # s it would stay Exposed (the jaws shut or are smashed long before)
const GRACE := 0.16              # s the jaws wait for a swing that is already on its way
const STUCK := 0.8               # s without coming closer: something is in the way, it lets go
const SHUT := 0.1                # the chomp clip: the jaws meet
const SPIT := 1.0
const CHOMP_LEN := 1.6
const SPAT_AT := 0.16            # the spit_out clip
const SPAT_LEN := 0.85
const SPIT_V := 17.0
const AGAIN_AT := 0.45           # s it reels from the first smash before it hops back
const DOWN := 3.6                # s it lies open after one smash
const DOWN_TWICE := 6.0          # ...after two
const SMASH_LEN := 0.95
const RECOVER_LEN := 1.0
const SPIT_COL := Color(0.62, 0.72, 0.3)

var twice := false
var phase := Phase.HOP
var smashes := 0
var hits := 0                    # on its jaws, this grab
var _t := 0.0
var _dir := Vector3.FORWARD
var _hop := Vector3.ZERO         # m/s of the leap
var _wait := 1.0                 # s it stares
var _v := 0.0                    # m/s it draws you in at now
var _early := false              # you swung too soon
var _old := false                # the swing you are in began before it could be too soon
var _speed := 4.0
var _reach := 3.0                # m from its middle at which your weapon lands
var _open := false               # Exposed: a swing begun now lands
var _bite_at := 1.0              # s after the grab that the jaws shut
var _late := 0.0                 # s past the bite, waiting for your swing
var _best := 99.0
var _stuck := 0.0
var _struck := false
var _due := 1.0                  # PRY: s after the last hit that the jaws shut
var _links := 0                  # your combo at the last hit: the next one goes on with it, or it was off the beat
var _tip := Vector3.ZERO
var _spat := false
var _down := 0.0
var _tongue: ToadTongue
var _coils: TongueCoils         # wound round you: one for every hit still to go
var _strain := Vector2.ZERO      # PRY: which way you were pushing
var _strained := 0.0             # s till pulling at it shows again
var _shake := 0.0


func _init() -> void:
	committed = true
	windup = LANDS
	cooldown = 0.0
	max_range = 40.0
	damage_mult = 1.7
	dodged_by = []


func _ready() -> void:
	enemy.hurt.connect(_on_hurt)
	enemy.killed.connect(func(_e: Enemy) -> void: _release())


func enter():
	smashes = 0
	_struck = false
	enemy.telegraph(LEAVE)
	enemy.strike_in = 99.0                   # nothing to dodge
	_tongue = ToadTongue.new()
	_tongue.thick = THICK
	enemy.add_child(_tongue)
	_aim()
	_hop_back()


func _go(p: Phase, anim: String = "") -> void:
	phase = p
	_t = 0.0
	if anim != "":
		enemy.play_anim(anim, 1.0, true)


func _aim() -> void:
	if enemy.player_alive():
		_dir = enemy.direction_to_player()
	enemy.face_lock = _dir


func mouth() -> Vector3:
	return AbBossLash.mouth_of(enemy)


func _chest() -> Vector3:
	return enemy.player.global_position + Vector3.UP * 0.1 - _dir * 0.35


func process(delta: float):
	_t += delta
	if not enemy.player_alive() and phase in [Phase.HOP, Phase.STARE, Phase.DART, Phase.REEL, Phase.PRY, Phase.AGAIN]:
		over.emit(false, true)
		finish()
		return
	match phase:
		Phase.HOP:
			_aim()
			if _t >= LEAVE:
				hold_combo(enemy)
				if _t - delta < LEAVE:
					Sfx.play_at("mossback_fling", enemy.center(), 0.0, 1.1)
					FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 1.6)
			if _t >= LANDS and _t - delta < LANDS:
				Sfx.play_at("mossback_land", enemy.floor_point(), -2.0)
				FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 2.0)
				enemy.player.add_shake(0.25)
			if _t >= HOP_LEN:
				_old = enemy.player.melee.phase in ["wind", "charge", "active"]
				var s: Array = STARE_AGAIN if smashes > 0 else STARE
				_wait = randf_range(s[0], s[1])
				_go(Phase.STARE, "stare")
		Phase.STARE:
			_stare_step()
		Phase.DART:
			var u := clampf(_t / DART_TIME, 0.0, 1.0)
			_aim()
			_keep_ring()
			_tongue.stretch(mouth(), mouth().lerp(_chest(), u))
			if u >= 1.0:
				_catch()
		Phase.REEL:
			_reel_step(delta)
		Phase.PRY:
			_pry_step()
		Phase.CHOMP:
			_chomp_step(delta)
		Phase.SMASHED:
			_hang(smoothstep(0.1, 0.6, _t))
			enemy.player.melee.keep_counter()
			if _t >= SMASH_LEN:
				_go(Phase.GAGGED, "gagged")
		Phase.AGAIN:
			_aim()
			_tongue.stretch(mouth(), mouth() + _dir * 1.4 * maxf(1.0 - _t / 0.3, 0.0), 1.0)
			hold_combo(enemy)
			if _t >= AGAIN_AT:
				_hop_back()
		Phase.GAGGED:
			_hang(1.0)
			if _t >= _down - SMASH_LEN:
				enemy.close_weak()
				_go(Phase.RECOVER, "recover")
				Sfx.play_at("toad_slurp", enemy.center(), 0.0, 0.8)
		Phase.RECOVER:
			_hang(1.0 - smoothstep(0.1, 0.65, _t))
			if _t >= RECOVER_LEN:
				over.emit(true, false)
				finish()
		Phase.MISS:
			_tongue.stretch(mouth(), mouth().lerp(_tip, clampf(1.0 - _t / 0.4, 0.0, 1.0)), 1.0)
			if _t >= 0.6:
				over.emit(false, true)
				finish()
		Phase.SPAT:
			_tongue.stretch(mouth(), mouth())
			if not _spat and _t >= SPAT_AT:
				_spit()
			if _t >= SPAT_LEN:
				over.emit(false, false)
				finish()


## The boss taking itself out of your reach (backing off to grab you; its leaping bite, AbLunge) doesn't end your combo: a swing at the
## air it left is free, and a counter is primed where the combo stands.
static func hold_combo(enemy: Enemy) -> void:
	var melee := enemy.player.melee
	melee.spare_whiff = 0.1
	if melee.streak > 0 and not melee.armed and melee.phase in ["", "follow", "hold", "ret"] \
			and enemy.distance_to_player() > float(Game.stats.reach) + enemy.body_radius:
		melee.carry_counter()
	melee.keep_counter()
	melee.keep_primed()


func physics_process(delta: float):
	match phase:
		Phase.HOP:
			if _t >= LEAVE and _t < LANDS:
				enemy.move(_hop.normalized(), _hop.length())
			else:
				enemy.stop()
		Phase.REEL:
			enemy.stop()
			_v = move_toward(_v, _speed, TAUT * delta)
			enemy.player.reel(-_dir * _v if enemy.distance_to_player() > BITE else Vector3.ZERO)
		Phase.PRY:
			enemy.stop()
			enemy.player.reel((_to_jaws() + _strain_at_it(delta)) * 8.0)
		Phase.CHOMP:
			enemy.stop()
			if _t < SPIT and enemy.player_alive():
				# held between its teeth, tossed from side to side
				enemy.player.reel(_to_jaws() * 6.0 + _dir.cross(Vector3.UP) * sin(_t * 13.0) * 1.1)
		_:
			enemy.stop()


## You can't walk out of its jaws, but you can try: you drag yourself a little way and the tongue hauls you back.
func _strain_at_it(delta: float) -> Vector3:
	var p := enemy.player
	var push := Input.get_vector("left", "right", "forward", "back")
	var jerk := Input.is_action_just_pressed("sprint") or Input.is_action_just_pressed("jump") or Input.is_action_just_pressed("slide")
	_strained -= delta
	if (jerk or push.length() > 0.3 and (_strain.length() <= 0.3 or push.dot(_strain) < 0.0)) and _strained <= 0.0:
		_strained = LURCH
		Sfx.play_at("mossback_tug", _chest(), 0.0 if jerk else -4.0)
		p.add_shake(0.3 if jerk else 0.15)
		if is_instance_valid(_coils):
			_coils.strain(push.x)
	_strain = push
	var fwd: Vector3 = -p.camera.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	# it gives at first, then holds
	return (fwd * -push.y + fwd.cross(Vector3.UP) * push.x) * LEAN * (0.45 + 0.55 * clampf(_strained / LURCH, 0.0, 1.0))


func _to_jaws() -> Vector3:
	var off := enemy.global_position + _dir * BITE - enemy.player.global_position
	return Vector3(off.x, 0.0, off.z)


# ---------------------------------------------------------------- the hop, the stare

## Away from you, or as near it as there is room for.
func _hop_back() -> void:
	_go(Phase.HOP, "hop_back")
	enemy.close_weak()
	var want := maxf(FAR - enemy.distance_to_player(), 0.0)
	var space := enemy.get_world_3d().direct_space_state
	var from := enemy.center()
	var best := -1.0
	for a: float in [0.0, 25.0, -25.0, 50.0, -50.0, 75.0, -75.0]:
		var d := (-_dir).rotated(Vector3.UP, deg_to_rad(a))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + d * (want + NARROW + enemy.body_radius), 1))
		var room := want if hit.is_empty() else clampf(from.distance_to(hit.position) - NARROW - enemy.body_radius, 0.0, want)
		if room > best + 0.5:
			best = room
			_hop = d * room / (LANDS - LEAVE)


func _stare_step() -> void:
	_aim()
	enemy.strike_in = 99.0
	_keep_ring()
	if _t >= _wait or (_t >= STARE_MIN and enemy.distance_to_player() < float(Game.stats.reach) * 0.95 + enemy.body_radius + NEAR):
		_dart()


## Your combo waits for the tongue. A swing at the air it left is free; one begun since it landed isn't.
func _keep_ring() -> void:
	var melee := enemy.player.melee
	if not melee.phase in ["wind", "charge", "active"]:
		_old = false
	if _old:
		melee.spare_whiff = 0.1
	if melee.streak > 0 and not melee.armed and melee.phase in ["", "follow", "hold", "ret"]:
		melee.carry_counter()
	melee.keep_counter()
	melee.keep_primed()
	melee.not_yet = 0.1


# ---------------------------------------------------------------- the tongue

func _dart() -> void:
	Sfx.play_at("mossback_dart", mouth(), 2.0)
	var from := mouth()
	var q := PhysicsRayQueryParameters3D.create(from, _chest(), 1)
	var hit := enemy.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_tip = hit.position
		Sfx.play_at("toad_tongue", _tip)
		_go(Phase.MISS, "recover")
		return
	_go(Phase.DART, "snap")


func _catch() -> void:
	var p := enemy.player
	var melee := p.melee
	_early = melee.phase in ["wind", "charge"] and not _old
	if not _early and (melee.streak > 0 or melee.phase != ""):
		melee.carry_counter()                    # the string holds on till it has something to hit again
	_reach = float(Game.stats.reach) * 0.95 + enemy.body_radius
	_open = false
	_struck = false
	hits = 0
	_drop_coils()
	_coils = TongueCoils.new(NEED)
	p.camera.add_child(_coils)
	_v = 0.0
	var swing := melee.fresh_hit_in()
	_speed = clampf((enemy.distance_to_player() - _reach) / (ON_BEAT + swing) * 1.15, PULL_V[0], PULL_V[1])
	_bite_at = OPEN + swing + (WINDOW_AGAIN if smashes > 0 else WINDOW)
	if _early:
		_too_early()
	_late = 0.0
	_best = 99.0
	_stuck = 0.0
	_go(Phase.REEL, "gulp_pull")
	p.reel(Vector3.ZERO)
	p.add_shake(0.6)
	Sfx.play_at("mossback_caught", p.global_position, 1.0)
	FX.burst(enemy.get_parent(), _chest(), ToadTongue.TIP, 14, 3.0)


func _too_early() -> void:
	_early = true
	_speed = EARLY_V
	_bite_at = 0.0


func _reel_step(delta: float) -> void:
	var p := enemy.player
	var melee := p.melee
	enemy.strike_in = 99.0
	melee.keep_counter()
	melee.keep_primed()
	_tongue.stretch(mouth(), _chest(), 0.0)
	if _struck:
		_wedge()
		return
	if not _open and not _early:
		if not melee.phase in ["wind", "charge", "active"]:
			_old = false
		elif not _old and melee.phase != "active":
			_too_early()
	if _early:
		melee.spare_whiff = 0.3
	else:
		melee.ring_cue(ON_BEAT - _t, _bite_at - melee.fresh_hit_in() - ON_BEAT)
		if not _open and _t >= OPEN:
			_open = true
			enemy.expose(OPEN_FOR, true)
			Sfx.play_at("mossback_ripe", mouth(), 2.0)
			play_cue(PULL, 0.0, PULL.get_length() - PULL_TAIL)
	var d := enemy.distance_to_player()
	if d < _best - 0.02:
		_best = d
		_stuck = 0.0
	else:
		_stuck += delta
	if d <= BITE + 0.05 or (_stuck > STUCK and d < _reach):
		# the swing that is already falling counts
		var swinging := not _early and melee.phase in ["wind", "active", "charge"]
		if _t > _bite_at + (GRACE if swinging else 0.0):
			enemy.close_weak()
			_go(Phase.CHOMP, "chomp")
			_spat = false
			_shake = 0.0
	elif _stuck > STUCK:
		_tip = _chest()
		p.let_go()
		_drop_coils()
		enemy.close_weak()
		_go(Phase.MISS, "recover")


## Any blow while it is Exposed. (Before that it is a blow like any other.)
func _on_hurt(attack: Attack) -> void:
	if attack.status_tick or enemy.state_machine.current_state != self:
		return
	if (phase == Phase.REEL and _open) or (phase == Phase.PRY and _t > ONE_HIT):
		_struck = true


# ---------------------------------------------------------------- the jaws

## A hit on its jaws: wide open again, till your next one is due. The last tears them.
func _wedge(blocked := false) -> void:
	hits += 1
	if is_instance_valid(_coils):
		_coils.keep(NEED - hits)
		FX.burst(enemy.get_parent(), _chest() + Vector3.UP * 0.2, ToadTongue.TIP, 10, 3.5)
	if hits >= NEED:
		_smash()
		return
	_struck = false
	var p := enemy.player
	var melee := p.melee
	_links = melee.streak
	if blocked:
		_due = OPEN + melee.fresh_hit_in() + WINDOW         # your shield did it: a fresh swing
		melee.carry_counter()
	else:
		_due = melee.next_hit_in() + SLACK
		if melee.finished_loop():
			_due += OPEN                                  # a fresh swing after a loop's last strike
			melee.carry_counter()
	_strain = Vector2.ZERO
	_strained = 0.0
	_go(Phase.PRY, "pried")
	enemy.expose(OPEN_FOR, true)
	p.add_shake(0.35 + 0.1 * hits)
	Sfx.play_at("mossback_smash", mouth(), -2.0 + hits, 1.25 - 0.12 * hits)
	FX.burst(enemy.get_parent(), mouth(), Enemy.EXPOSURE_COLOR, 12 + 6 * hits, 5.0, 0.14)
	FX.debris(enemy.get_parent(), mouth(), Color(0.74, 0.66, 0.5), 4, 5.0, 0.1)


func _pry_step() -> void:
	var melee := enemy.player.melee
	enemy.strike_in = 99.0
	_tongue.thick = 0.8
	_tongue.stretch(mouth(), _chest() + Vector3.DOWN * 0.1)      # what holds you: from its gullet to the coils
	if is_instance_valid(_coils):
		_coils.squeeze(_t / _due)
	if melee.armed:
		melee.keep_counter()
		melee.keep_primed()
	if _struck and (melee.streak < _links or melee.running() and melee.streak == _links or (melee.streak == 0 and melee.phase == "active")):
		_give_up()                                   # off the beat: that one doesn't hold them
	elif _struck:
		_wedge()
	elif _t >= _due + (GRACE if melee.phase == "active" else 0.0):
		_give_up()


func _give_up() -> void:
	stop_cue()
	enemy.close_weak()
	_spat = false
	_go(Phase.SPAT, "spit_out")


func _spit() -> void:
	_spat = true
	_drop_coils()
	var p := enemy.player
	if not enemy.player_alive():
		return
	p.let_go()
	p.blow_away(_way_out() * SPIT_V, 0.6, 5.0)
	p.add_shake(0.6)
	Sfx.play_at("mossback_spit", mouth(), 2.0)
	FX.burst(enemy.get_parent(), mouth() + _dir * 0.6, SPIT_COL, 26, 6.0, 0.14)


func _smash() -> void:
	smashes += 1
	stop_cue()
	_drop_coils()
	var p := enemy.player
	p.let_go()
	p.melee.carry_counter()
	p.add_shake(0.7)
	Sfx.play_at("mossback_smash", mouth(), 3.0)
	FX.burst(enemy.get_parent(), mouth(), Enemy.EXPOSURE_COLOR, 34, 8.0, 0.16)
	FX.burst(enemy.get_parent(), mouth(), SPIT_COL, 18, 4.0, 0.13)
	FX.debris(enemy.get_parent(), mouth(), Color(0.74, 0.66, 0.5), 12, 6.0, 0.12)       # teeth
	if twice and smashes == 1:
		enemy.close_weak()                       # it shows again when the second pull can be hit
		_go(Phase.AGAIN, "smashed")
		return
	_down = DOWN_TWICE if smashes > 1 else DOWN
	enemy.expose_fallen(_down)
	_go(Phase.SMASHED, "smashed")


## Its tongue hanging out over its jaw and along the floor.
func _hang(out: float) -> void:
	var root := mouth()
	var floor_y := enemy.floor_point().y
	var sway := _dir.cross(Vector3.UP) * 0.35 * sin(_t * 3.4)
	var tip := root + (_dir * 2.1 + sway) * out
	tip.y = lerpf(root.y, floor_y + 0.2, out)
	_tongue.stretch(root, tip, 0.0, 0.25 * sin(_t * 2.3), lerpf(root.y - 0.2, floor_y, out))


func _chomp_step(delta: float) -> void:
	var p := enemy.player
	_tongue.stretch(mouth(), mouth())
	if not _spat:
		p.melee.deaf = 0.1                           # no swinging in there
	if not _spat and _t >= SHUT and _shake <= 0.0 and _late >= 0.0:
		_late = -1.0
		_shake = 0.3
		stop_cue()
		Sfx.play_at("mossback_chomp", mouth(), 3.0)
		var blocks: int = p.melee.blocks
		Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, 0.0, [])
		if p.melee.blocks > blocks:
			_wedge(true)                             # a perfect block: the shield props its jaws open
			return
		p.melee.drop_combo()
		p.add_shake(0.9)
	if not enemy.player_alive():
		return
	_shake -= delta
	if _shake <= 0.0 and _t < SPIT - 0.15 and _late < 0.0:
		_shake = 0.27
		p.add_shake(0.5)                             # chewing
	if not _spat and _t >= SPIT:
		_spit()
	if _t >= CHOMP_LEN:
		over.emit(false, false)
		finish()


## Across the pit: the way with the most room, near enough the way it faces.
func _way_out() -> Vector3:
	var space := enemy.get_world_3d().direct_space_state
	var from := enemy.center()
	var best := _dir
	var most := -1.0
	for a: float in [0.0, 20.0, -20.0, 40.0, -40.0, 60.0, -60.0]:
		var d := _dir.rotated(Vector3.UP, deg_to_rad(a))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + d * 14.0, 1))
		var room := (from.distance_to(hit.position) if not hit.is_empty() else 14.0) - absf(a) * 0.03
		if room > most:
			most = room
			best = d
	return best


func _drop_coils() -> void:
	if is_instance_valid(_coils):
		_coils.let_go()
	_coils = null
	if is_instance_valid(_tongue):
		_tongue.thick = THICK


func _release() -> void:
	_drop_coils()
	if is_instance_valid(_tongue):
		_tongue.queue_free()
	_tongue = null
	if is_instance_valid(enemy.player):
		enemy.player.let_go()


func exit():
	super()
	_release()
	enemy.close_weak()
