extends EnemyAbility
class_name AbVineLatch
## VINE LASHER - Latch (Drayton, Dec 20 2026: "the vine attack needs a rework"; replaces the Snare's straight vine
## shot from the mouth). The Thorn hydra's long-range attack, past the reach of its High-low whip:
##   1. COCK  - one whip vine draws back into an S beside the stalk, its lesser trap gaping and swaying at you
##              (WIND_STD, `vine_latch`: a seed-pod rattle speeding up under a rising hiss). Committed.
##   2. LUNGE - the vine head strikes like a snake: it flies at your chest at SPEED, the vine stretching out behind it
##              (VineReach on the model's skeleton), turning after you at TURN and leading your walk until LOCK s
##              from you, so walking or a side step can't clear it, and an early dash is followed. Walls and REACH stop it.
##              A dash or slide that will still count when it arrives (MeleeCombo.DODGE_TIME) isn't followed: it strikes
##              where you were, as the Sand Wave holds its line.
##   3. Caught: it bites on (damage), holds HOLD s and yanks you back toward the plant, into its whip's reach.
## The answer is a dash to the side (Drayton, Dec 22 2026: it "should be a side dash instead" of one through it): out of
## its line at the last moment is an exit counter; through the head, or straight back, you are bitten. A slide out of the
## line counts as well. The whip asks for jump-then-slide up close, this for a dash at range: together the Lasher
## teaches all three moves.

const SPEED := 16.0              # m/s the head flies
const TURN := 3.0                # rad/s it turns after you
const LOCK := 0.15               # s from you it stops turning
const SWERVE := 9.0              # rad/s it turns back to where you dashed from
const REACH := 13.0              # most it reaches from its root
const HIT_R := 0.75              # head to your body centre
const HOLD := 0.25               # s it hangs on before the yank
const PULL := 13.0               # yank speed toward the plant
const PULL_UP := 3.0
const PAST := 0.18               # s it flies on after missing
const BACK := 0.35               # s to draw back
const CUE := preload("res://audio/sfx/enemy/vine_latch.wav")
const VINE := Color(0.33, 0.5, 0.16)

enum Phase { COCK, LUNGE, HELD, PAST, BACK }

var _phase := Phase.COCK
var _t := 0.0
var _v := 0                      # which vine: 0 = the right one (W0_), 1 = the left
var _head := Vector3.ZERO        # the head's place, world
var _vel := Vector3.ZERO
var _root := Vector3.ZERO
var _locked := false
var _pvel := Vector3.ZERO        # your horizontal speed, smoothed
var _last_chest := Vector3.INF
var _reach: Array[VineReach] = []


const BELOW_MIN := 3.0           # m: closest it latches on to somebody well below it (the whip can't reach down)


func usable(dist: float, sees: bool) -> bool:
	if enemy.height_gap() < -1.0 and dist >= BELOW_MIN and dist < min_range:
		return _cd <= 0.0 and (sees or not needs_sight)
	return super(dist, sees)


func _init() -> void:
	committed = true
	windup = WIND_STD
	dodged_by = []                   # (dashing through it hurts: see _miss)


func _ready() -> void:
	if enemy:
		enemy.killed.connect(func(_x): _release(true))


func enter():
	enemy.stop()
	_phase = Phase.COCK
	_t = 0.0
	_locked = false
	# the vine nearer you (either, when you are straight ahead)
	_v = randi() % 2
	if enemy.player_alive():
		_v = 0
		var d0 := _vine_bone(0).distance_to(enemy.player.global_position)
		_v = 1
		var d1 := _vine_bone(0).distance_to(enemy.player.global_position)
		_v = (randi() % 2) if absf(d0 - d1) < 0.15 else (0 if d0 < d1 else 1)
	enemy.telegraph(windup)
	enemy.play_attack_anim("latch_%d" % _v, windup)
	play_cue(CUE, -5.0)
	_find_reach()
	for r in _reach:
		r.influence = 0.0


func physics_process(_delta: float):
	enemy.stop()


func process(delta: float):
	_t += delta
	match _phase:
		Phase.COCK:
			if _t >= windup:
				_launch()
		Phase.LUNGE:
			_fly(delta)
		Phase.HELD:
			if enemy.player_alive():
				_head = _chest(enemy.player)
			_set_target(_head, 1.0)
			if _t >= HOLD:
				_yank()
		Phase.PAST:
			_head += _vel * delta
			_set_target(_head, 1.0)
			if _t >= PAST:
				_start_back()
		Phase.BACK:
			var k := clampf(_t / BACK, 0.0, 1.0)
			_set_target(_head, 1.0 - k * k * (3.0 - 2.0 * k))
			if _t >= BACK:
				finish()


func exit():
	super()
	_release(false)


func _facing() -> Vector3:
	var f := -enemy.global_basis.z
	if enemy.model and "forward" in enemy.model:
		f = enemy.model.global_basis * (enemy.model.forward as Vector3)
	f.y = 0.0
	return f.normalized() if f.length() > 0.01 else Vector3.FORWARD


func _find_reach() -> void:
	_reach.clear()
	if enemy.model == null:
		return
	for sk in enemy.model.find_children("*", "Skeleton3D", true, false):
		var have := {}
		for c in sk.get_children():
			if c is VineReach:
				have[(c as VineReach).prefix] = c
		for i in 2:
			var pre := "W%d_" % i
			if not have.has(pre):
				var r := VineReach.new()
				r.prefix = pre
				sk.add_child(r)
				have[pre] = r
		_reach.append(have["W0_"])
		_reach.append(have["W1_"])
		return


func _vine_bone(k: int) -> Vector3:
	if enemy.model == null:
		return enemy.center()
	for sk in enemy.model.find_children("*", "Skeleton3D", true, false):
		var b: int = (sk as Skeleton3D).find_bone("W%d_%d" % [_v, k])
		if b >= 0:
			return (sk as Skeleton3D).global_transform * (sk as Skeleton3D).get_bone_global_pose(b).origin
	return enemy.center()


func _chest(p: Player) -> Vector3:
	var body := p.get_node_or_null("CollisionShape3D") as Node3D
	return body.global_position if body else p.global_position + Vector3.UP * 0.9


func _set_target(at: Vector3, w: float) -> void:
	if _v < _reach.size() and is_instance_valid(_reach[_v]):
		_reach[_v].target = at
		_reach[_v].influence = w


## The head leaves the cocked pose and strikes.
func _launch() -> void:
	_phase = Phase.LUNGE
	_t = 0.0
	_root = _vine_bone(0)
	_head = _vine_bone(VINE_N - 1)
	var aim := (_chest(enemy.player) - _head) if enemy.player_alive() else _facing()
	_vel = aim.normalized() * SPEED
	_pvel = Vector3.ZERO
	_last_chest = Vector3.INF
	enemy.face_lock = Vector3(aim.x, 0.0, aim.z).normalized()
	Sfx.play_at("whoosh_heavy", _head, 0.0, 1.25)
	Sfx.play_at("vine_lash", _head, -2.0, 1.1)
	_set_target(_head, 1.0)

const VINE_N := 10


func _fly(delta: float) -> void:
	if not enemy.player_alive():
		_start_back()
		return
	var p: Player = enemy.player
	var chest := _chest(p)
	# your walking speed, from where you were (Player.velocity misses knockback and teleports, and tests move you)
	if _last_chest != Vector3.INF and delta > 0.0:
		var v := (chest - _last_chest) / delta
		v.y = 0.0
		_pvel = _pvel.lerp(v if v.length() < 15.0 else Vector3.ZERO, minf(1.0, delta * 12.0))
	_last_chest = chest
	var to := chest - _head
	var eta := to.length() / SPEED
	var from := p.melee.move_origin + (chest - p.global_position)
	var there := from.distance_to(_head) / SPEED
	var dodging := p.melee.can_evade() and p.melee.move_ago() + there <= MeleeCombo.DODGE_TIME
	if (there if dodging else eta) > LOCK and not _locked:   # turns after you until the last moment, leading your walk
		var at := from if dodging else chest + _pvel * minf(eta, 0.6)
		var want := (at - _head).normalized() * SPEED
		var ang := _vel.angle_to(want)
		if ang > 0.001:
			var ax := _vel.cross(want).normalized()
			if ax.length() > 0.5:
				_vel = _vel.rotated(ax, minf(ang, (SWERVE if dodging else TURN) * delta))
	else:
		_locked = true
	enemy.strike_in = eta if _vel.dot(to) > 0.0 else 99.0
	var prev := _head
	var nxt := _head + _vel * delta
	# walls and floors stop it
	var q := PhysicsRayQueryParameters3D.create(prev, nxt, 1)
	var hit := enemy.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_head = hit.position
		_set_target(_head, 1.0)
		FX.debris(enemy.get_parent(), _head, Color(0.36, 0.28, 0.2), 6, 2.5, 0.12, -9.0, 0.4)
		Sfx.play_at("vine_chomp", _head, -6.0, 1.2)
		_miss(p)
		_start_back()
		return
	_head = nxt
	_set_target(_head, 1.0)
	# contact: the closest the segment came to your body centre
	var seg := nxt - prev
	var u := clampf((chest - prev).dot(seg) / maxf(seg.length_squared(), 1e-6), 0.0, 1.0)
	if chest.distance_to(prev + seg * u) <= HIT_R:
		_contact(p)
		return
	var line := _vel.normalized()
	var off := chest - _head
	# past the spot you dodged from, and you are out of its line: judged there, however far on you have got
	var dodged := p.melee.can_evade() and line.dot(from - _head) <= 0.0 and (off - line * off.dot(line)).length() > HIT_R
	if dodged or _head.distance_to(_root) >= REACH or (_locked and _vel.dot(off) < 0.0):
		_miss(p)
		_phase = Phase.PAST
		_t = 0.0


func _contact(p: Player) -> void:
	enemy.strike_in = 99.0
	var hp: float = p.health_component.health
	if not Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, 0.0, dodged_by) \
			or p.health_component.health >= hp:
		# the bite did nothing (damage immunity after a hit, a perfect block, Ward):
		# it snaps shut on air and flies on past, no hold or yank (like the Spore web's ensnare)
		Sfx.play_at("vine_chomp", _head, -4.0, 1.35)
		_phase = Phase.PAST
		_t = 0.0
		return
	_phase = Phase.HELD
	_t = 0.0
	Sfx.play_at("vine_chomp", _head, -2.0, 1.25)
	p.add_shake(0.3)
	FX.burst(enemy.get_parent(), _head, VINE, 10, 2.5)


## Missed you: a dash or slide out of its line just before counts.
func _miss(p: Player) -> void:
	enemy.strike_in = 99.0
	if p.melee.can_evade():
		var o := p.melee.move_origin + (_chest(p) - p.global_position)
		var d := _vel.normalized()
		var rel := o - _head
		if (rel - d * rel.dot(d)).length() <= HIT_R + 0.3:      # you were in its line when you moved
			p.melee.try_evade()


func _yank() -> void:
	var p: Player = enemy.player
	if enemy.player_alive():
		var pull := enemy.global_position - p.global_position
		pull.y = 0.0
		p.velocity = pull.normalized() * PULL + Vector3.UP * PULL_UP
		p.add_shake(0.35)
	Sfx.play_at("vine_lash", _head, 0.0, 0.85)
	_start_back()


func _start_back() -> void:
	_phase = Phase.BACK
	_t = 0.0
	enemy.strike_in = 99.0
	enemy.face_lock = Vector3.ZERO


func _release(now: bool) -> void:
	for r in _reach:
		if is_instance_valid(r) and (now or r.influence > 0.0):
			r.influence = 0.0
