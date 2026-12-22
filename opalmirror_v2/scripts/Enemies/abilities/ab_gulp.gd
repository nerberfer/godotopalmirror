extends EnemyAbility
class_name AbGulp
## GULPING MOSSBACK - the gulp (Dec 22 2026). Drayton: "the gulp tongue should just dart straight at you and be unavoidable", "the toad
## should light up as yellow as it pulls you in so the player understands they should hit it".
##   WIND    flat on the floor, square to you, jaws opening, a coal of yellow deep in its throat (it scoots back first if you are close:
##           the tongue needs a run)
##   REEL    the tongue has you, whatever you were doing (no damage: being grabbed is not being hit). It drags you in at one speed, fit
##           once to your weapon and never changed on the way: what waits is the start of the pull (`_hold`), so that a slow head has time
##           to be read and swung. The light creeps over its body (GulpGlow): full means a swing begun now lands.
##   CHOMP   nothing hit it: the jaws shut. Chewed, then spat across the pit; no opening. A perfect block holds them open and counts as
##           the hit (Guardian).
##   SMASHED one hit with the light full, a swing or a spell into the open mouth: jaws torn open. `twice`: it grabs you again
##           at once, with less time; else (or after both) it lies with its tongue out, Exposed. Your combo carries on.
## A pillar between you takes the tongue instead, and it tries again.

signal over(smashed: bool, missed: bool)

const CUE := preload("res://audio/sfx/enemy/mossback_gulp.wav")
const CUE_AGAIN := preload("res://audio/sfx/enemy/mossback_regulp.wav")
const PULL := preload("res://audio/sfx/enemy/mossback_reel.wav")

enum Phase { WIND, DART, REEL, CHOMP, SMASHED, AGAIN, GAGGED, RECOVER, MISS }

## The second gulp follows the first (ToadBoss: below half its health).
var twice := false

const AGAIN_AT := 0.6            # the regulp clip: the tongue leaves
const DART_TIME := 0.13
const RUN_UP := 8.0              # m it wants between you before it grabs
const SCOOT := 9.0               # m/s backwards
const SCOOT_AGAIN := 11.0
const BITE := 1.95               # m from its middle to yours: in its jaws
const WINDOW := 0.5              # s from a swing's first chance to land to the bite...
const WINDOW_AGAIN := 0.38       # ...and in the second gulp
const SLOWEST := 3.0             # m/s
const FASTEST := 6.5
const READ := 0.7                # s of light creeping over it before it is full, whatever your weapon
const READ_AGAIN := 0.45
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
var _hold := 0.0                 # s before it starts to pull
var _speed := 4.0
var _reach := 3.0                # m from its middle at which your weapon lands
var _read := 0.7
var _k := 0.0
var _k_from := 0.0               # s to go to full when it caught you
var _late := 0.0                 # s past the bite, waiting for your swing
var _best := 99.0
var _stuck := 0.0
var _struck := false
var _tip := Vector3.ZERO
var _spat := false
var _down := 0.0
var _tongue: ToadTongue
var _glow: GulpGlow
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
	if _glow == null:
		_glow = GulpGlow.new()
		enemy.add_child(_glow)
		_glow.cover(enemy.model)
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


## Where the light starts: down its gullet.
func _throat() -> Vector3:
	return mouth() - _dir * 0.9


func _chest() -> Vector3:
	return enemy.player.global_position + Vector3.UP * 0.1 - _dir * 0.35


func process(delta: float):
	_t += delta
	if not enemy.player_alive() and phase in [Phase.WIND, Phase.DART, Phase.REEL, Phase.AGAIN]:
		over.emit(false, true)
		finish()
		return
	match phase:
		Phase.WIND:
			_aim()
			_hold_combo()
			_glow.set_k(0.12 * smoothstep(0.45, windup, _t), _throat())
			if _t >= windup:
				_dart()
		Phase.DART:
			var u := clampf(_t / DART_TIME, 0.0, 1.0)
			_aim()
			enemy.player.melee.spare_whiff = 0.25
			_glow.set_k(0.12, _throat())
			_tongue.stretch(mouth(), mouth().lerp(_chest(), u))
			if u >= 1.0:
				_catch()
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
			_glow.set_k(0.12 * smoothstep(0.15, AGAIN_AT, _t), _throat())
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


## Backing out of your reach to grab you doesn't end your combo: a counter is primed where it stands.
func _hold_combo() -> void:
	var melee := enemy.player.melee
	melee.spare_whiff = 0.1
	if melee.streak > 0 and not melee.armed and melee.phase in ["", "follow", "hold", "ret"] \
			and enemy.distance_to_player() > float(Game.stats.reach) + enemy.body_radius:
		melee.carry_counter()
	melee.keep_counter()
	melee.keep_primed()


func physics_process(_delta: float):
	match phase:
		Phase.WIND:
			var swinging: bool = _t < 0.45 and enemy.player.melee.phase in ["wind", "active"]      # (a swing already on its way still lands)
			_scoot(SCOOT if _t < windup - 0.3 and not swinging else 0.0)
		Phase.AGAIN:
			_scoot(SCOOT_AGAIN if _t > 0.06 and _t < AGAIN_AT - 0.1 else 0.0)
		Phase.REEL:
			enemy.stop()
			enemy.player.reel(-_dir * _speed if _t >= _hold else Vector3.ZERO)
		Phase.CHOMP:
			enemy.stop()
			if _t < SPIT and enemy.player_alive():
				# held between its teeth, tossed from side to side
				var side := _dir.cross(Vector3.UP) * sin(_t * 13.0) * 1.1
				var off := enemy.global_position + _dir * BITE - enemy.player.global_position
				enemy.player.reel(Vector3(off.x, 0.0, off.z) * 6.0 + side)
		_:
			enemy.stop()


## Backwards till there is RUN_UP between you (or a wall behind it).
func _scoot(v: float) -> void:
	if v <= 0.0 or enemy.distance_to_player() >= RUN_UP:
		enemy.stop()
		return
	enemy.move(-_dir, v)


# ---------------------------------------------------------------- the tongue

func _dart() -> void:
	Sfx.play_at("mossback_dart", mouth(), 2.0)
	var from := mouth()
	var q := PhysicsRayQueryParameters3D.create(from, _chest(), 1)
	var hit := enemy.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_tip = hit.position
		_glow.set_k(0.0, from)
		Sfx.play_at("toad_tongue", _tip)
		_go(Phase.MISS, "recover")
		return
	_go(Phase.DART)


func _catch() -> void:
	var p := enemy.player
	var melee := p.melee
	if melee.streak > 0 or melee.phase != "":
		melee.carry_counter()                    # the string holds on till it has something to hit again
	var again := smashes > 0
	_reach = float(Game.stats.reach) * 0.95 + enemy.body_radius
	_speed = clampf((_reach - BITE) / (WINDOW_AGAIN if again else WINDOW), SLOWEST, FASTEST)
	_read = READ_AGAIN if again else READ
	var travel := maxf(enemy.distance_to_player() - _reach, 0.0) / _speed
	_hold = maxf(_swing_time() + _read - travel, 0.12)
	_struck = false
	_late = 0.0
	_best = 99.0
	_stuck = 0.0
	_k = 0.12
	_go(Phase.REEL, "gulp_pull")
	_k_from = maxf(_to_full(), 0.05)
	play_cue(PULL, 0.0, maxf(PULL.get_length() - PULL_TAIL - _k_from, 0.0))
	p.reel(Vector3.ZERO)
	p.add_shake(0.45)
	Sfx.play_at("mossback_caught", p.global_position, 0.0)
	FX.burst(enemy.get_parent(), _chest(), ToadTongue.TIP, 14, 3.0)


## s from a click to the blow, as you stand now: what is left of a swing, then a fresh one.
func _swing_time() -> float:
	var melee := enemy.player.melee
	return melee.next_hit_in() if melee.phase in ["active", "follow"] else melee.fresh_hit_in()


## The reel's sound swells to its top this long before its end: played from where the top falls on the full light.
const PULL_TAIL := 0.9

## s till a swing begun at once would land: 0 is the moment the light is full.
func _to_full() -> float:
	return maxf(_hold - _t, 0.0) + maxf(enemy.distance_to_player() - _reach, 0.0) / _speed - enemy.player.melee.fresh_hit_in()


func _reel_step(delta: float) -> void:
	var p := enemy.player
	enemy.strike_in = 99.0
	p.melee.keep_counter()
	p.melee.keep_primed()
	_tongue.stretch(mouth(), _chest(), 0.12)
	var was := _k
	_k = clampf(maxf(_k, 1.0 - 0.88 * _to_full() / _k_from), 0.0, 1.0)
	_glow.set_k(_k, _throat())
	if _k >= 1.0 and was < 1.0:
		Sfx.play_at("mossback_ripe", mouth(), 2.0)
	if _struck:
		_smash()
		return
	var d := enemy.distance_to_player()
	if d < _best - 0.02 or _t < _hold:
		_best = minf(d, _best)
		_stuck = 0.0
	else:
		_stuck += delta
	if d <= BITE + 0.05 or (_stuck > STUCK and d < _reach):
		# the swing that is already falling counts
		_late += delta
		var swinging := p.melee.phase in ["wind", "active", "charge"]
		if not swinging or _late > GRACE:
			_go(Phase.CHOMP, "chomp")
			_spat = false
			_shake = 0.0
	elif _stuck > STUCK:
		_tip = _chest()
		p.let_go()
		_glow.set_k(0.0, mouth())
		_go(Phase.MISS, "recover")


## Any blow with the light full. (Before that it is a blow like any other.)
func _on_hurt(attack: Attack) -> void:
	if phase == Phase.REEL and not attack.status_tick and _k >= 1.0 and enemy.state_machine.current_state == self:
		_struck = true


# ---------------------------------------------------------------- the jaws

func _smash() -> void:
	smashes += 1
	stop_cue()
	var p := enemy.player
	p.let_go()
	_glow.set_k(0.0, mouth())
	enemy.expose(SMASH_LEN, true)
	p.melee.carry_counter()
	p.add_shake(0.7)
	Sfx.play_at("mossback_smash", mouth(), 3.0)
	FX.burst(enemy.get_parent(), mouth(), GulpGlow.YELLOW, 34, 8.0, 0.16)
	FX.burst(enemy.get_parent(), mouth(), SPIT_COL, 18, 4.0, 0.13)
	FX.debris(enemy.get_parent(), mouth(), Color(0.74, 0.66, 0.5), 12, 6.0, 0.12)       # teeth
	if twice and smashes == 1:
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
	if _t < SPIT:
		_glow.set_k(maxf(1.0 - _t / 0.3, 0.0) * 0.6, _throat())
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
	if _glow:
		_glow.set_k(0.0, Vector3.ZERO)
	if is_instance_valid(enemy.player):
		enemy.player.let_go()


func exit():
	super()
	_release()
	enemy.close_weak()
