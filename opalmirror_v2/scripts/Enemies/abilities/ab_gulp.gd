extends EnemyAbility
class_name AbGulp
## GULPING MOSSBACK - the gulp (Dec 22 2026). Drayton: "the gulp tongue should just dart straight at you and be unavoidable"; "it should
## just show exposed on the tongue pull"; of the version where any swing in the pull won, "the gulp just feels like a guaranteed lockout for
## it. how can we make it more timing skill dependent ... maybe the first tongue hit also knocks you back and holds you still, then the tugs
## start and the player has to time the swing? too early and the toad pulls you in and bites?".
##   WIND    flat on the floor, square to you, jaws opening
##   HELD    the tongue hits you, whatever you were doing, knocks you back to arm's length of it and holds you there (no damage: being
##           grabbed is not being hit). It leans back and drags you in slowly, for a time you can't count. (It tugged first; Drayton:
##           "the tongue pulling in increments looks a little odd".) Your ring goes faint: not yet.
##   REEL    the real pull, and with it, it is Exposed: that is the moment to swing. A swing begun within WINDOW lands, whatever the weapon:
##           the pull and the bite are fitted to yours. A swing begun in HELD is too early: it yanks you in there and then, not Exposed,
##           and bites.
##   CHOMP   nothing hit it: the jaws shut. Chewed, then spat across the pit. A perfect block holds them open and counts as the hit
##           (Guardian).
##   SMASHED one hit while it is Exposed, a swing or a spell into the open mouth: jaws torn open. `twice`: it grabs you again
##           at once, with less time; else (or after both) it lies with its tongue out, Exposed.
## Your combo waits through all of it, and a hit in time carries it on (Drayton: "i also worry that this could interrupt a combo"; "i just
## want to be sure a successfully timed hit maintains it"). A bite ends it ("make a bit end the combo").
## A pillar between you takes the tongue instead, and it tries again.

signal over(smashed: bool, missed: bool)

const CUE := preload("res://audio/sfx/enemy/mossback_gulp.wav")
const CUE_AGAIN := preload("res://audio/sfx/enemy/mossback_regulp.wav")
const PULL := preload("res://audio/sfx/enemy/mossback_reel.wav")
const STRAIN := preload("res://audio/sfx/enemy/mossback_strain.wav")

enum Phase { WIND, DART, HELD, REEL, CHOMP, SMASHED, AGAIN, GAGGED, RECOVER, MISS }

## The second gulp follows the first (ToadBoss: below half its health).
var twice := false

const AGAIN_AT := 0.6            # the regulp clip: the tongue leaves
const DART_TIME := 0.13
const HELD_AT := 8.0             # m from its middle that you are knocked back to and held (less with a very quick swing)
const KNOCK := 0.4               # s it takes, easing out
const DEAF := 0.4                # s after the tongue hits in which a click does nothing: you were still fighting
const HOLD := [0.55, 1.45]       # s it then drags you slowly before the pull, at random...
const HOLD_AGAIN := [0.45, 1.05]
const DRAG := 0.9                # ...at this many m/s
const TAUT := 45.0               # m/s2: no change of speed on the tongue is a jolt
const BITE := 1.95               # m from its middle to yours: in its jaws
const PULL_V := [5.0, 11.0]      # m/s: as fast as brings you within reach when a swing begun with the pull lands
const EARLY_V := 13.0            # ...if you swung too early
const WINDOW := 0.42             # s from the pull (it turns Exposed) to click, before the jaws shut
const WINDOW_AGAIN := 0.36
const OPEN_FOR := 3.0            # s it would stay Exposed (the jaws shut or are smashed long before)
const GRACE := 0.16              # s the jaws wait for a swing that is already on its way
const STUCK := 0.8               # s without coming closer: something is in the way, it lets go
const SHUT := 0.1                # the chomp clip: the jaws meet
const SPIT := 1.0
const CHOMP_LEN := 1.6
const SPIT_V := 17.0
const DOWN := 3.6                # s it lies open after one smash
const DOWN_TWICE := 6.0          # ...after two
const SMASH_LEN := 0.95
const RECOVER_LEN := 1.0
const SPIT_COL := Color(0.62, 0.72, 0.3)

var phase := Phase.WIND
var smashes := 0
var _t := 0.0
var _dir := Vector3.FORWARD
var _pull_at := 1.0              # s after the grab that it really pulls
var _v := 0.0                    # m/s it draws you in at now
var _early := false              # you swung before the pull
var _forgiven := false           # this swing began within DEAF
var _speed := 4.0
var _far := 8.0                  # m from its middle that it holds you at
var _reach := 3.0                # m from its middle at which your weapon lands
var _open := false               # Exposed: a swing begun now lands
var _bite_at := 1.0              # s after the pull that the jaws shut
var _late := 0.0                 # s past the bite, waiting for your swing
var _best := 99.0
var _stuck := 0.0
var _struck := false
var _tip := Vector3.ZERO
var _spat := false
var _down := 0.0
var _tongue: ToadTongue
var _shake := 0.0


func _init() -> void:
	committed = true
	windup = WIND_STD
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
	_go(Phase.WIND, "gulp")
	enemy.telegraph(windup)
	enemy.strike_in = 99.0                   # nothing to dodge
	play_cue(CUE, 0.0)
	_tongue = ToadTongue.new()
	_tongue.thick = 1.7
	enemy.add_child(_tongue)
	_aim()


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
	if not enemy.player_alive() and phase in [Phase.WIND, Phase.DART, Phase.HELD, Phase.REEL, Phase.AGAIN]:
		over.emit(false, true)
		finish()
		return
	match phase:
		Phase.WIND:
			_aim()
			hold_combo(enemy)
			if _t >= windup:
				_dart()
		Phase.DART:
			var u := clampf(_t / DART_TIME, 0.0, 1.0)
			_aim()
			enemy.player.melee.spare_whiff = 0.25
			_tongue.stretch(mouth(), mouth().lerp(_chest(), u))
			if u >= 1.0:
				_catch()
		Phase.HELD:
			_held_step()
		Phase.REEL:
			_reel_step(delta)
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
			enemy.player.melee.keep_counter()
			enemy.player.melee.keep_primed()
			if _t >= AGAIN_AT:
				_dart()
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
		Phase.HELD:
			enemy.stop()
			if _t < KNOCK:
				_v = clampf((enemy.distance_to_player() - _far) * 11.0, -26.0, 26.0)
			else:
				_v = move_toward(_v, DRAG, TAUT * delta)
			enemy.player.reel(-_dir * _v)
		Phase.REEL:
			enemy.stop()
			_v = move_toward(_v, _speed, TAUT * delta)
			enemy.player.reel(-_dir * _v if enemy.distance_to_player() > BITE else Vector3.ZERO)
		Phase.CHOMP:
			enemy.stop()
			if _t < SPIT and enemy.player_alive():
				# held between its teeth, tossed from side to side
				var side := _dir.cross(Vector3.UP) * sin(_t * 13.0) * 1.1
				var off := enemy.global_position + _dir * BITE - enemy.player.global_position
				enemy.player.reel(Vector3(off.x, 0.0, off.z) * 6.0 + side)
		_:
			enemy.stop()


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
	_go(Phase.DART)


func _catch() -> void:
	var p := enemy.player
	var melee := p.melee
	if melee.streak > 0 or melee.phase != "":
		melee.carry_counter()                    # the string holds on till it has something to hit again
	_reach = float(Game.stats.reach) * 0.95 + enemy.body_radius
	_far = clampf(_reach + 0.9 * PULL_V[1] * melee.fresh_hit_in(), 5.0, HELD_AT)
	_open = false
	_early = false
	_forgiven = false
	_struck = false
	_v = 0.0
	var hold: Array = HOLD_AGAIN if smashes > 0 else HOLD
	melee.deaf = DEAF
	_pull_at = KNOCK + randf_range(hold[0], hold[1])
	_go(Phase.HELD, "gulp_hold")
	p.reel(Vector3.ZERO)
	p.add_shake(0.6)
	Sfx.play_at("mossback_caught", p.global_position, 1.0)
	play_cue(STRAIN, 0.0)
	FX.burst(enemy.get_parent(), _chest(), ToadTongue.TIP, 14, 3.0)


## Held at the end of its tongue.
func _held_step() -> void:
	var p := enemy.player
	var melee := p.melee
	_aim()
	enemy.strike_in = 99.0
	_tongue.stretch(mouth(), _chest(), 0.25 * (1.0 - smoothstep(0.0, KNOCK, _t)))
	if not melee.phase in ["wind", "charge", "active"]:
		_forgiven = false
	elif _t <= DEAF or (_forgiven and melee.phase == "active"):
		_forgiven = true                         # one begun before it could know plays out in the air
		melee.carry_counter()
	else:
		_early = true
		_pull()
		return
	melee.spare_whiff = 0.1
	melee.keep_counter()
	melee.keep_primed()
	melee.not_yet = 0.1
	if _t >= _pull_at:
		_pull()


## The real pull: Exposed, unless you swung too early.
func _pull() -> void:
	var swing := enemy.player.melee.fresh_hit_in()
	var d := enemy.distance_to_player()
	_speed = EARLY_V if _early else clampf((d - _reach) / maxf(swing, 0.05) * 1.1, PULL_V[0], PULL_V[1])
	_bite_at = 0.0 if _early else swing + (WINDOW_AGAIN if smashes > 0 else WINDOW)
	_late = 0.0
	_best = 99.0
	_stuck = 0.0
	stop_cue()
	_go(Phase.REEL, "gulp_pull")
	enemy.player.add_shake(0.5)
	Sfx.play_at("mossback_dart", mouth(), 0.0, 0.8)
	if _early:
		return
	_open = true
	enemy.expose(OPEN_FOR, true)
	Sfx.play_at("mossback_ripe", mouth(), 2.0)
	play_cue(PULL, 0.0, PULL.get_length() - PULL_TAIL)


## The end of the reel's sound, where it is at its top.
const PULL_TAIL := 0.9


func _reel_step(delta: float) -> void:
	var p := enemy.player
	enemy.strike_in = 99.0
	p.melee.keep_counter()
	p.melee.keep_primed()
	if _early:
		p.melee.spare_whiff = 0.3
	_tongue.stretch(mouth(), _chest(), 0.0)
	if _struck:
		_smash()
		return
	var d := enemy.distance_to_player()
	if d < _best - 0.02:
		_best = d
		_stuck = 0.0
	else:
		_stuck += delta
	if d <= BITE + 0.05 or (_stuck > STUCK and d < _reach):
		# the swing that is already falling counts
		var swinging := not _early and p.melee.phase in ["wind", "active", "charge"]
		if _t > _bite_at + (GRACE if swinging else 0.0):
			enemy.close_weak()
			_go(Phase.CHOMP, "chomp")
			_spat = false
			_shake = 0.0
	elif _stuck > STUCK:
		_tip = _chest()
		p.let_go()
		enemy.close_weak()
		_go(Phase.MISS, "recover")


## Any blow while it is Exposed. (Before that it is a blow like any other.)
func _on_hurt(attack: Attack) -> void:
	if phase == Phase.REEL and not attack.status_tick and _open and enemy.state_machine.current_state == self:
		_struck = true


# ---------------------------------------------------------------- the jaws

func _smash() -> void:
	smashes += 1
	stop_cue()
	var p := enemy.player
	p.let_go()
	p.melee.carry_counter()
	p.add_shake(0.7)
	Sfx.play_at("mossback_smash", mouth(), 3.0)
	FX.burst(enemy.get_parent(), mouth(), Enemy.EXPOSURE_GOLD, 34, 8.0, 0.16)
	FX.burst(enemy.get_parent(), mouth(), SPIT_COL, 18, 4.0, 0.13)
	FX.debris(enemy.get_parent(), mouth(), Color(0.74, 0.66, 0.5), 12, 6.0, 0.12)       # teeth
	if twice and smashes == 1:
		enemy.close_weak()                       # it shows again when the second pull can be hit
		_go(Phase.AGAIN, "regulp")
		play_cue(CUE_AGAIN, 1.0)
		return
	_down = DOWN_TWICE if smashes > 1 else DOWN
	enemy.expose(_down, true)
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
			_smash()                                 # a perfect block: the shield props its jaws open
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
		_spat = true
		p.let_go()
		p.blow_away(_way_out() * SPIT_V, 0.6, 5.0)
		p.add_shake(0.6)
		Sfx.play_at("mossback_spit", mouth(), 2.0)
		FX.burst(enemy.get_parent(), mouth() + _dir * 0.6, SPIT_COL, 26, 6.0, 0.14)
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


func _release() -> void:
	if is_instance_valid(_tongue):
		_tongue.queue_free()
	_tongue = null
	if is_instance_valid(enemy.player):
		enemy.player.let_go()


func exit():
	super()
	_release()
	enemy.close_weak()
