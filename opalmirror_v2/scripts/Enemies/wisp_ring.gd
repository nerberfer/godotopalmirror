extends Node3D
class_name WispRing
## The Crystal Wisp's Ring saw (Drayton, Dec 20 2026): its outer crystal ring, flung flat and spinning at knee height,
## shards out like teeth. It flies at you like a boomerang: out, steering at you (a little ahead of your walk) until
## LOCK_TIME from you, on past you OVERSHOOT, hangs spinning for HANG, then comes back through you again and home to
## the wisp. Jump it each time it passes (two jumps: a chained dodge, two counter links), or dash or slide out of its
## lane at the last moment (an exit counter). Dashing through it hurts (the dash's i-frames don't cover it). Walls turn
## it round early; on the way home it ignores them.
##
## Groups: "EnemyShot" (eta: a move mid-string waits for it).

const GROW := 1.6              # the thrown ring's size against the model's (the model's outer ring is 0.56 m)
const RADIUS := 0.56 * GROW    # its reach from its middle
const BODY_R := 0.35
const RING_H := 0.45           # its plane above the floor (knee height)
const CLEAR := 0.1             # feet this far above its plane clear it
const FLOOR_BELOW := -1.2      # feet further below its floor: out of reach
const AIR_TOP := 2.5
const JUMP_WINDOW := 0.8       # a jump this long before it passes still counts (like the Sand Wave)
const SPEED := 10.0            # m/s (you run 6.2)
const TURN := 3.0              # rad/s it turns toward you while steering
const LOCK_TIME := 0.12
const LEAD := 0.5
const OVERSHOOT := 3.5         # m on past you before it turns
const HANG := 0.45             # s it hangs spinning at the far end
const RANGE := 13.0            # m out at most
const HOME_SPEED := 12.0
const SPIN := 16.0             # rad/s
const LIFE := 8.0              # s: if it's still out, it shatters
const COL := Color(1.0, 0.6, 0.85)
const WHIRR := preload("res://audio/sfx/enemy/wisp_ring_whirr.wav")

enum Phase { OUT, HANG, BACK, HOME }

var damage := 0.0
var source_name := ""
var dodged_by: Array = ["jump"]
var shooter: Node3D:
	get:
		return _wisp if is_instance_valid(_wisp) else null

var _wisp: Enemy
var _anchor: Node3D              # the wisp's Spin0: the ring docks back there
var _look: Node3D
var _phase := Phase.OUT
var _dir := Vector3.FORWARD
var _side := Vector3.RIGHT
var _speed := SPEED
var _run := 0.0
var _after := -1.0
var _prev_along := INF
var _passed := false
var _seen := Vector3.INF
var _vel := Vector3.ZERO
var _hang := 0.0
var _floor := 0.0
var _age := 0.0
var _recall := false             # called home early (the wisp was knocked down or blinked): harmless
var _done := false
var _whirr: AudioStreamPlayer3D
signal docked


## `look`: a copy of the model's ring (it is reparented here and laid flat). `anchor`: where it docks.
func launch(wisp: Enemy, anchor: Node3D, look: Node3D, origin: Vector3, dir: Vector3, dmg: float) -> void:
	_wisp = wisp
	_anchor = anchor
	source_name = wisp.display_name
	damage = dmg
	_dir = Vector3(dir.x, 0.0, dir.z).normalized()
	_side = _dir.cross(Vector3.UP)
	global_position = origin
	_look = look
	add_child(_look)
	_look.transform = Transform3D(Basis().scaled(Vector3.ONE * GROW), Vector3.ZERO)
	_floor = _floor_at(origin, origin.y - RING_H - 1.3)
	add_to_group("EnemyShot")
	var light := OmniLight3D.new()
	light.light_color = COL
	light.light_energy = 0.9
	light.omni_range = 2.5
	add_child(light)
	_whirr = AudioStreamPlayer3D.new()
	var s := WHIRR.duplicate() as AudioStreamWAV
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = int(s.get_length() * s.mix_rate)
	_whirr.stream = s
	_whirr.bus = &"SFX"
	_whirr.volume_db = -10.0
	_whirr.max_distance = 30.0
	add_child(_whirr)
	_whirr.play()


## Come home now, harmless (the wisp was knocked out of the air, blinked or died).
func recall() -> void:
	if _done:
		return
	_recall = true
	_phase = Phase.HOME
	remove_from_group("EnemyShot")


func _physics_process(delta: float) -> void:
	if _done:
		return
	_age += delta
	_look.rotate_y(SPIN * delta)
	if _age > LIFE:
		_shatter()
		return
	var p := get_tree().get_first_node_in_group("Player") as Player
	match _phase:
		Phase.OUT, Phase.BACK:
			if _phase == Phase.BACK:
				_speed = minf(SPEED, _speed + SPEED * delta / 0.3)        # winding back up after the hang
			elif _after >= 0.0:
				_speed = SPEED * maxf(0.15, 1.0 - _after / OVERSHOOT)    # slowing past you, to turn
			if p != null and p.alive and not _passed:
				_steer(p, delta)
			var step := _dir * _speed * delta
			if _blocked(step):
				_turn_round()
				return
			global_position += step
			_run += step.length()
			if _after >= 0.0:
				_after += step.length()
			_ride_floor()
			if p != null and p.alive and not _passed:
				_check_pass(p)
			if _phase == Phase.OUT and (_after >= OVERSHOOT or _run >= RANGE):
				_turn_round()
			elif _phase == Phase.BACK and (_after >= 1.0 or _run >= RANGE * 2.0):
				_phase = Phase.HOME
				remove_from_group("EnemyShot")
		Phase.HANG:
			_hang += delta
			if _hang >= HANG:
				_phase = Phase.BACK
				_speed = 0.0
				_run = 0.0
				_after = -1.0
				_passed = false
				_prev_along = INF
				if p != null and p.alive:
					var to := p.global_position - global_position
					to.y = 0.0
					if to.length() > 0.1:
						_dir = to.normalized()
						_side = _dir.cross(Vector3.UP)
		Phase.HOME:
			_home(delta)


func _turn_round() -> void:
	_phase = Phase.HANG
	_hang = 0.0
	_speed = 0.0


func _home(delta: float) -> void:
	if not is_instance_valid(_wisp) or _wisp.is_dead or not is_instance_valid(_anchor):
		_shatter()
		return
	var to := _anchor.global_position - global_position
	var d := to.length()
	var step := HOME_SPEED * (1.6 if _recall else 1.0) * delta
	if d <= step + 0.05:
		_dock()
		return
	global_position += to / d * step


func _dock() -> void:
	_done = true
	Sfx.play_at("wisp_ring_catch", global_position)
	docked.emit()
	queue_free()


## Off its floor or after its time out: it breaks into pink chips.
func _shatter() -> void:
	if _done:
		return
	_done = true
	FX.debris(get_parent(), global_position, COL, 14, 3.0, 0.1, -9.0, 0.5)
	Sfx.play_at("wisp_shard", global_position, -4.0, 0.8)
	docked.emit()
	queue_free()


## Steers at you (a little ahead of your walk) until LOCK_TIME before it arrives, and holds its line while a dash
## or slide you just made can still count (the Sand Wave's rule).
func _steer(p: Player, delta: float) -> void:
	var pos := p.global_position
	if _seen != Vector3.INF and delta > 0.0:
		var v := (pos - _seen) / delta
		_vel = _vel.lerp(Vector3(v.x, 0.0, v.z), clampf(delta * 12.0, 0.0, 1.0))
	_seen = pos
	var to := pos - global_position
	to.y = 0.0
	if to.length() < 0.05:
		return
	var along := to.dot(_dir)
	if along > 0.0 and along / maxf(_speed, 1.0) <= LOCK_TIME:
		return
	if p.melee.can_evade():
		return
	to += _vel.limit_length(7.0) * (to.length() / SPEED) * LEAD
	var want := atan2(to.x, to.z)
	var have := atan2(_dir.x, _dir.z)
	var turn := clampf(wrapf(want - have, -PI, PI), -TURN * delta, TURN * delta)
	_dir = _dir.rotated(Vector3.UP, turn).normalized()
	_side = _dir.cross(Vector3.UP)


## Its middle crossing you: in reach on the ground you're hit; in the air (a jump just now) it's a counter;
## out of its lane after a dash or slide from inside it, an exit counter.
func _check_pass(p: Player) -> void:
	var rel := p.global_position - global_position
	var along := Vector3(rel.x, 0.0, rel.z).dot(_dir)
	var crossed := _prev_along > 0.0 and along <= 0.0
	_prev_along = along
	if not crossed:
		return
	_passed = true
	_after = 0.0
	var feet := (p.global_position.y - 1.0) - _floor
	if feet <= FLOOR_BELOW or feet >= AIR_TOP:
		return
	if absf(rel.dot(_side)) < RADIUS + BODY_R:
		if feet < RING_H + CLEAR:
			Enemy.strike_player(p, damage, self, 5.0, [])          # dashing through it still hurts
		else:
			p.melee.try_dodge(dodged_by, JUMP_WINDOW)
	elif p.melee.can_evade():
		var origin := p.melee.move_origin - global_position
		if absf(origin.dot(_side)) < RADIUS + BODY_R:
			p.melee.try_evade()


## Seconds until it reaches you (99 if it won't): MeleeCombo waits on it before ending a string.
func eta(p: Node3D) -> float:
	if _done or _recall or _passed or p == null or _phase == Phase.HOME:
		return 99.0
	if _phase == Phase.HANG:
		return 99.0
	var rel := p.global_position - global_position
	var along := Vector3(rel.x, 0.0, rel.z).dot(_dir)
	if along < 0.0 or absf(rel.dot(_side)) > RADIUS + BODY_R + 1.0:
		return 99.0
	return along / maxf(_speed, 2.0)


func _blocked(step: Vector3) -> bool:
	var from := global_position
	var q := PhysicsRayQueryParameters3D.create(from, from + step + _dir * RADIUS, 1)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Keep RING_H over the floor (ramps, stairs); over a pit it keeps the last floor's height.
func _ride_floor() -> void:
	_floor = _floor_at(global_position, _floor)
	global_position.y = lerpf(global_position.y, _floor + RING_H, 0.3)


func _floor_at(at: Vector3, fallback: float) -> float:
	var from := at + Vector3.UP * 1.0
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.5, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if not hit.is_empty() else fallback
