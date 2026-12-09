extends Node
class_name MeleeCombo
## Weapon combos (first draft: the Hatchet).
##
## A combo is a chain of steps. Each step has a SHAPE: the path the blade takes
## through your view, in angles relative to where you look (x = degrees to the
## right of the crosshair, y = degrees above it). Hits are found by sweeping that
## path a physics frame at a time, so a right-to-left chop really does reach the
## enemy on your right first.
##
## Phases of a step:  wind (anticipation) -> active (the blade can hit) ->
## follow (follow-through) -> hold (press again to chain) -> ret (back to idle).
## A press during active/follow/hold is buffered and starts the next step as soon
## as the follow-through ends. Holding the button does the same: hold it from the
## first swing and the whole chain plays once. After the finisher (or a glance) you
## have to let go and press again to start over.
##
## Forgiving wall stops, in order of what happens:
##  1. When a step starts, each shape's path is probed for walls. If the planned
##     shape would hit a close wall and another shape is clear, the clear one is
##     used instead (a wall on your right turns the forehand into a backhand, a
##     corridor turns it into the overhead). The combo position (and its damage)
##     stays the same; only the shape changes.
##  2. Only walls stop a swing: floors and ceilings never do.
##  3. Only CLOSE walls stop it (about 55% of reach). A wall the blade would just
##     scrape at full extension is ignored.
##  4. Once the swing has hit an enemy it can't be stopped, and a wall is ignored
##     while an enemy still sits ahead of it on the rest of the path. Enemies
##     always win over walls.
##  5. A stop is a short glance (sparks, a recoil) and the combo resets; you can
##     swing again almost at once.
##
## Hit-stop: on contact the weapon and the enemy freeze for a few hundredths of a
## second (the rest of the world keeps going), Monster Hunter-style. Heavier steps
## freeze longer. The weapon trembles and the enemy shakes while frozen.

# ---------------- data ----------------

## Shapes: blade path in view angles, its half-width, poses for the on-screen weapon.
## Pose = [grip offset (480x270 px), rotation (deg, added to idle), scale, facing]
## facing 1 = as drawn, -1 = mirrored (edge leading to the right). It's blended, so the
## weapon visibly turns in the hand between a forehand and a backhand.
const SHAPES := {
	"fore": {   # forehand chop: high right -> low left
		"from": Vector2(58, 24), "to": Vector2(-58, -14), "width": 16.0,
		"wind": [Vector2(22, -34), 46.0, 1.06, 1.0],
		"strike": [Vector2(-150, -18), -72.0, 1.0, 1.0],
		"follow": [Vector2(-178, 12), -88.0, 0.97, 1.0],
		"mirror": "back",
	},
	"back": {   # backhand: low left -> high right, the weapon turned so the edge leads
		"from": Vector2(-58, -10), "to": Vector2(58, 18), "width": 16.0,
		"wind": [Vector2(-176, -6), -86.0, 1.04, -1.0],
		"strike": [Vector2(28, -44), 56.0, 1.0, -1.0],
		"follow": [Vector2(52, -20), 72.0, 0.97, -1.0],
		"mirror": "fore",
	},
	"over": {   # overhead: straight down through the crosshair
		"from": Vector2(4, 50), "to": Vector2(-4, -45), "width": 22.0,
		"wind": [Vector2(-104, -118), 22.0, 1.14, 1.0],
		"strike": [Vector2(-128, 46), -30.0, 1.02, 1.0],
		"follow": [Vector2(-132, 84), -40.0, 0.98, 1.0],
		"mirror": "",
	},
}

## Combo steps, per head. Timings are seconds at swing speed 1.0.
## dmg / knock: multipliers. stop: hit-stop on contact. blood: spray amount.
## lunge: a small step forward at the start of the active window (on the ground).
const COMBOS := {
	"hatchet": [
		{"shape": "fore", "wind": 0.15, "active": 0.085, "follow": 0.08, "hold": 0.2, "ret": 0.17,
			"dmg": 1.0, "knock": 0.45, "stop": 0.065, "blood": 1.0, "lunge": 1.2},
		{"shape": "back", "wind": 0.1, "active": 0.085, "follow": 0.08, "hold": 0.2, "ret": 0.17,
			"dmg": 1.1, "knock": 0.45, "stop": 0.07, "blood": 1.0, "lunge": 1.0},
		{"shape": "over", "wind": 0.21, "active": 0.075, "follow": 0.11, "hold": 0.0, "ret": 0.26,
			"dmg": 1.4, "knock": 1.6, "stop": 0.12, "blood": 1.6, "lunge": 2.2},
	],
}

const IDLE_POSE := [Vector2.ZERO, 0.0, 1.0, 1.0]
const STOP_FRAC := 0.55          # walls closer than this share of reach stop a swing...
const STOP_MIN := 0.8            # ...clamped to these distances (m)
const STOP_MAX := 1.4
const GLANCE_FREEZE := 0.07
const GLANCE_TIME := 0.2         # recoil, then a quick return; you can swing again after it
const HITSTOP_CAP := 0.16
const CRIT_STOP := 0.03
const EXTRA_TARGET := [1.0, 0.85, 0.7]   # damage for the 1st, 2nd, 3rd+ enemy in one swing
const ATTACK_MOVE := 0.82        # move speed while winding up / striking
const HIT_FROM := 0.3            # the blade must be this far along its path before it can hit...
const WALL_FROM := 0.2           # ...or glance off a wall (so every swing visibly gets going first)

var player: Player
var viewmodel: Viewmodel

var phase := ""                  # "" = idle
var step_i := 0                  # index of the step playing (or the next one, when idle)
var combo_step := 0              # 1-based, for tests / HUD; 0 when idle
var _step: Dictionary
var _shape: Dictionary
var _shape_id := ""
var _t := 0.0
var _speed := 1.0
var _buffered := false
var _held := false              # the button has been held since the press that started this chain
var _freeze := 0.0               # hit-stop: local time stands still
var _freeze_len := 0.0
var _from_pose: Array = IDLE_POSE
var _pose: Array = IDLE_POSE
var _path_prev := Vector2.ZERO
var _hit_ids := {}
var _hits := 0
var _glance_dir := Vector2.ZERO
var _glance_end: Array = IDLE_POSE
var _roll := 0.0                 # camera roll punch (radians), decays
var _whooshed := false

## Whoosh per shape (stereo files travel with the blade). It starts a little before
## the strike so its loudest moment lands on the fastest part of the swing.
const WHOOSH := {"fore": "whoosh_rl", "back": "whoosh_lr", "over": "whoosh_heavy"}
const WHOOSH_LEAD := 0.11


func setup(p: Player, vm: Viewmodel) -> void:
	player = p
	viewmodel = vm


func handles_current() -> bool:
	return COMBOS.has(String(Game.equipped.head.type))


func is_busy() -> bool:
	return phase != ""


## Movement while attacking: slower through the wind-up and strike.
func move_mult() -> float:
	return ATTACK_MOVE if phase in ["wind", "active", "glance"] else 1.0


## Attack pressed.
func press() -> void:
	if phase == "":
		if not handles_current():
			return
		step_i = 0
		_held = true
		_start_step()
	elif phase in ["wind"]:
		pass                                         # mashing during the wind-up does nothing
	else:
		_buffered = true


## Something else took over (meteor, flask, death...): drop the swing at once.
func cancel() -> void:
	if phase == "":
		return
	phase = ""
	combo_step = 0
	step_i = 0
	_buffered = false
	viewmodel.combo_end()


func _start_step() -> void:
	var steps: Array = COMBOS[String(Game.equipped.head.type)]
	step_i = step_i % steps.size()
	_step = steps[step_i]
	combo_step = step_i + 1
	_shape_id = _pick_shape(String(_step.shape))
	_shape = SHAPES[_shape_id]
	_speed = maxf(float(Game.stats.attack_speed), 0.1)
	_from_pose = _pose if phase != "" else IDLE_POSE
	phase = "wind"
	_t = 0.0
	_buffered = false
	_hit_ids.clear()
	_hits = 0
	_whooshed = false
	_path_prev = _shape.from
	viewmodel.combo_begin()


# ---------------- per frame ----------------

func _physics_process(delta: float) -> void:
	_roll = move_toward(_roll, 0.0, delta * 0.9)
	if player and player.camera:
		player.camera.rotation.z = _roll if Game.settings.screen_shake else 0.0
	if phase == "":
		return
	if not player.alive or not handles_current():
		cancel()                                     # died, or swapped to a weapon without a combo
		return
	if not Input.is_action_pressed("attack"):
		_held = false
	elif _held and phase in ["follow", "hold"] and step_i + 1 < COMBOS[String(Game.equipped.head.type)].size():
		_buffered = true                             # holding the button chains the next step
	if _freeze > 0.0:
		_freeze -= delta
		_apply_pose(clampf(_freeze / maxf(_freeze_len, 0.001), 0.0, 1.0))
		return
	_t += delta * _speed
	match phase:
		"wind":
			var k := _ease_in_out(clampf(_t / float(_step.wind), 0.0, 1.0))
			_pose = _lerp_pose(_from_pose, _shape.wind, k)
			if not _whooshed and _t >= float(_step.wind) - WHOOSH_LEAD:
				_whooshed = true
				Sfx.play(String(WHOOSH.get(_shape_id, "whoosh_c")), 0.0, sqrt(_speed))
			if _t >= float(_step.wind):
				_next_phase("active")
				_on_active_start()
				_sweep()                             # the first frame of the strike counts
		"active":
			_sweep()
		"follow":
			var k := _ease_out(clampf(_t / float(_step.follow), 0.0, 1.0))
			_pose = _lerp_pose(_shape.strike, _shape.follow, k)
			if _t >= float(_step.follow):
				viewmodel.combo_trail(false)
				if _buffered and step_i + 1 < COMBOS[String(Game.equipped.head.type)].size():
					step_i += 1
					_start_step()
				else:
					_next_phase("hold")
		"hold":
			_pose = _lerp_pose(_shape.follow, _shape.follow, 0.0)
			if _buffered and step_i + 1 < COMBOS[String(Game.equipped.head.type)].size():
				step_i += 1
				_start_step()
			elif _t >= float(_step.hold):
				_next_phase("ret")
		"ret":
			var k := _ease_in_out(clampf(_t / float(_step.ret), 0.0, 1.0))
			_pose = _lerp_pose(_shape.follow, IDLE_POSE, k)
			if _buffered and _t >= float(_step.ret) * 0.4:
				# the chain is over: a new press starts a fresh combo partway through the return
				step_i = 0
				_held = Input.is_action_pressed("attack")
				_start_step()
			elif _t >= float(_step.ret):
				_finish(_buffered)
		"glance":
			_glance_anim()
	if phase != "":
		_apply_pose(0.0)


func _next_phase(p: String) -> void:
	phase = p
	_t = 0.0


func _finish(restart: bool) -> void:
	phase = ""
	combo_step = 0
	step_i = 0
	_pose = IDLE_POSE
	viewmodel.combo_end()
	if restart:
		_start_step()


func _apply_pose(tremble: float) -> void:
	viewmodel.set_combo_pose(_pose[0], _pose[1], _pose[2], _pose[3], tremble)


# ---------------- the strike ----------------

func _on_active_start() -> void:
	viewmodel.combo_trail(true)
	var lunge := float(_step.get("lunge", 0.0))
	if lunge > 0.0 and player.is_on_floor():
		var fwd := _flat_forward()
		# don't lunge into a wall that's right there
		var q := PhysicsRayQueryParameters3D.create(player.global_position, player.global_position + fwd * 1.0, 1)
		if player.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			player.velocity += fwd * lunge


## Move the blade along its path for this frame and resolve what it touches.
func _sweep() -> void:
	var dur := float(_step.active)
	var u := clampf(_t / dur, 0.0, 1.0)
	var k := _ease_in_out(u)
	var p: Vector2 = (_shape.from as Vector2).lerp(_shape.to, k)
	_pose = _lerp_pose(_shape.wind, _shape.strike, k)
	var landed := false
	if k >= HIT_FROM:
		landed = _hit_enemies(_path_prev, p)
		_strike_projectiles(_path_prev, p)
		_path_prev = p
	if not landed and _hits == 0 and k >= WALL_FROM and _wall_stop(p):
		return
	if u >= 1.0:
		_next_phase("follow")


## Enemies whose body (as a box in view angles) the blade's path segment passes over.
func _hit_enemies(a: Vector2, b: Vector2) -> bool:
	var st: Dictionary = Game.stats
	var reach := float(st.reach)
	var eye: Vector3 = player.camera.global_position
	var space := player.get_world_3d().direct_space_state
	var cam_pitch := float(player.camera.rotation.x)
	var landed_now: Array = []
	for node in get_tree().get_nodes_in_group("Enemy"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dead or _hit_ids.has(enemy.get_instance_id()):
			continue
		var box := _view_box(enemy, eye, cam_pitch, reach)
		if box.size == Vector2.ZERO:
			continue
		var width := float(_shape.width)
		if _seg_rect_dist(a, b, box) > width:
			continue
		var center: Vector3 = enemy.global_position + Vector3.UP * enemy.body_height * 0.5
		var q := PhysicsRayQueryParameters3D.create(eye, center, 1)
		if not space.intersect_ray(q).is_empty():
			continue
		landed_now.append(enemy)
	if landed_now.is_empty():
		return false
	var tangent := (b - a)
	if tangent.length() < 0.01:
		tangent = (_shape.to as Vector2) - (_shape.from as Vector2)
	var push := _view_dir_world(tangent.normalized())
	var stop := float(_step.stop)
	var crit_any := false
	for enemy in landed_now:
		var mult: float = float(_step.dmg) * float(EXTRA_TARGET[mini(_hits, EXTRA_TARGET.size() - 1)])
		var contact := _contact_point(enemy, eye, b)
		var sound := "hit_heavy" if _shape_id == "over" else "hit_flesh"
		var res: Dictionary = player.deal_melee_hit(enemy, mult, float(_step.knock), push, contact,
				float(_step.blood), sound, -4.0 * _hits)       # extra targets a bit quieter
		_hit_ids[enemy.get_instance_id()] = true
		_hits += 1
		if res.get("crit", false):
			crit_any = true
	# hit-stop: the first contact freezes fully, more targets add a little
	var hs := stop + (CRIT_STOP if crit_any else 0.0) + 0.012 * (landed_now.size() - 1)
	if _freeze_len > 0.0 and _hits > landed_now.size():
		hs = 0.03                                     # already froze earlier in this swing
	hs = minf(hs, HITSTOP_CAP)
	_freeze = hs
	_freeze_len = hs
	for enemy in landed_now:
		enemy.hitstop(hs)
	viewmodel.kick(0.7 + 0.5 * float(_step.dmg - 1.0))
	# camera rolls a touch with the swing (no positional shake in first person)
	_roll = clampf(-tangent.normalized().x * 0.02 * float(_step.dmg), -0.04, 0.04)
	if _shape_id == "over":
		player.add_shake(0.18)
	player.on_melee_landed()
	return true


## Wisp seekers and other "Strikeable" projectiles can be batted away mid-swing.
func _strike_projectiles(a: Vector2, b: Vector2) -> void:
	var reach := float(Game.stats.reach)
	var eye: Vector3 = player.camera.global_position
	var cam_pitch := float(player.camera.rotation.x)
	for node in get_tree().get_nodes_in_group("Strikeable"):
		var n3 := node as Node3D
		if n3 == null or _hit_ids.has(n3.get_instance_id()):
			continue
		var to: Vector3 = n3.global_position - eye
		var dh := Vector2(to.x, to.z).length()
		if dh > reach + 0.6:
			continue
		var ang := _view_angles(to, cam_pitch)
		var r := rad_to_deg(atan2(0.35, maxf(dh, 0.1)))
		var box := Rect2(ang - Vector2(r, r), Vector2(r, r) * 2.0)
		if _seg_rect_dist(a, b, box) <= float(_shape.width) + 4.0:
			_hit_ids[n3.get_instance_id()] = true
			n3.call("struck")


## An enemy as a rectangle in view angles (x: yaw right, y: pitch up). Zero size = out of reach.
func _view_box(enemy: Enemy, eye: Vector3, cam_pitch: float, reach: float) -> Rect2:
	var to: Vector3 = enemy.global_position - eye
	var dh := Vector2(to.x, to.z).length()
	if dh > reach + enemy.body_radius:
		return Rect2()
	var fwd := _flat_forward()
	var right := fwd.cross(Vector3.UP)
	var yaw := rad_to_deg(atan2(to.dot(right), to.dot(fwd)))
	var r := rad_to_deg(atan2(enemy.body_radius, maxf(dh, 0.1)))
	if dh < enemy.body_radius + 0.35:
		r = 80.0                                      # right up against you: it fills the view
	var feet := enemy.global_position.y - eye.y
	var lo := rad_to_deg(atan2(feet, maxf(dh, 0.1)) - cam_pitch)
	var hi := rad_to_deg(atan2(feet + enemy.body_height, maxf(dh, 0.1)) - cam_pitch)
	return Rect2(Vector2(yaw - r, lo), Vector2(r * 2.0, maxf(hi - lo, 1.0)))


## View angles (yaw right, pitch up, degrees) of an offset from the eye.
func _view_angles(to: Vector3, cam_pitch: float) -> Vector2:
	var fwd := _flat_forward()
	var right := fwd.cross(Vector3.UP)
	var dh := Vector2(to.x, to.z).length()
	var yaw := rad_to_deg(atan2(to.dot(right), to.dot(fwd)))
	var pitch := rad_to_deg(atan2(to.y, maxf(dh, 0.01)) - cam_pitch)
	return Vector2(yaw, pitch)


## World direction for a point on the blade path (view angles, degrees).
func _view_dir(p: Vector2) -> Vector3:
	var yaw := deg_to_rad(p.x)
	var pitch := deg_to_rad(p.y)
	var local := Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
	return (player.camera.global_transform.basis * local).normalized()


## World direction the blade is travelling, for knockback and blood.
func _view_dir_world(t: Vector2) -> Vector3:
	var b: Basis = player.camera.global_transform.basis
	return (b.x * t.x + b.y * t.y).normalized()


## Where on the enemy the blade meets it: along the blade's line, on the near side of
## the body, kept within its width and height.
func _contact_point(enemy: Enemy, eye: Vector3, p: Vector2) -> Vector3:
	var dir := _view_dir(p)
	var c: Vector3 = enemy.global_position
	var to := c - eye
	var dh := Vector2(to.x, to.z).length()
	var flat := maxf(Vector2(dir.x, dir.z).length(), 0.05)
	var reach_h := maxf(dh - enemy.body_radius * 0.7, 0.3)
	var pt := eye + dir * (reach_h / flat)
	var off := Vector2(pt.x - c.x, pt.z - c.z)
	if off.length() > enemy.body_radius:
		off = off.normalized() * enemy.body_radius
	var y := clampf(pt.y, c.y + enemy.body_height * 0.2, c.y + enemy.body_height * 0.9)
	return Vector3(c.x + off.x, y, c.z + off.y)


# ---------------- walls ----------------

func _stop_dist() -> float:
	return clampf(float(Game.stats.reach) * STOP_FRAC, STOP_MIN, STOP_MAX)


## Returns the distance to a wall along this view direction (INF if none within `dist`).
## Floors and ceilings don't count.
func _wall_along(p: Vector2, dist: float) -> Dictionary:
	var eye: Vector3 = player.camera.global_position
	var q := PhysicsRayQueryParameters3D.create(eye, eye + _view_dir(p) * dist, 1)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or absf((hit.normal as Vector3).y) > 0.65:
		return {}
	hit["dist"] = eye.distance_to(hit.position)
	return hit


## Is there an enemy still ahead on the rest of this swing, nearer than `d`?
func _enemy_ahead(from: Vector2, d: float) -> bool:
	var eye: Vector3 = player.camera.global_position
	var cam_pitch := float(player.camera.rotation.x)
	var reach := float(Game.stats.reach)
	for node in get_tree().get_nodes_in_group("Enemy"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dead:
			continue
		var box := _view_box(enemy, eye, cam_pitch, reach)
		if box.size == Vector2.ZERO:
			continue
		var to: Vector3 = enemy.global_position - eye
		if Vector2(to.x, to.z).length() - enemy.body_radius > d:
			continue
		if _seg_rect_dist(from, _shape.to, box) <= float(_shape.width):
			return true
	return false


func _wall_stop(p: Vector2) -> bool:
	var hit := _wall_along(p, _stop_dist())
	if hit.is_empty():
		return false
	if _enemy_ahead(p, float(hit.dist)):
		return false
	_glance(hit)
	return true


func _glance(hit: Dictionary) -> void:
	phase = "glance"
	_t = 0.0
	_freeze = GLANCE_FREEZE
	_freeze_len = GLANCE_FREEZE
	_glance_dir = ((_shape.to as Vector2) - (_shape.from as Vector2)).normalized()
	_from_pose = _pose
	viewmodel.combo_trail(false)
	viewmodel.kick(1.1)
	var pos: Vector3 = hit.position
	var n: Vector3 = hit.normal
	var along := _view_dir_world(_glance_dir)
	BloodSpray.sparks(player, pos + n * 0.03, n, along, 1.0)
	Sfx.play_at("clang_stone", pos)
	FX.burst(player.get_parent(), pos + n * 0.06, Color(0.45, 0.4, 0.38, 0.9), 5, 1.4, 0.035, -6.0, 0.45)
	player.add_shake(0.12)
	_roll = clampf(_glance_dir.x * 0.025, -0.03, 0.03)
	step_i = 0                                        # the chain is broken
	combo_step = 0
	_held = false                                     # holding won't swing again; press to restart


func _glance_anim() -> void:
	# the blade bites, then rebounds hard the way it came, wobbles, and goes home
	var total := GLANCE_TIME + 0.16
	if _t < GLANCE_TIME:
		var k := _t / GLANCE_TIME
		var snap := 1.0 - pow(1.0 - minf(k / 0.3, 1.0), 3.0)      # fast out...
		var settle := 1.0 - smoothstep(0.3, 1.0, k) * 0.55         # ...then eases part-way back
		var back := snap * settle
		var wob := sin(k * PI * 6.0) * (1.0 - k) * 5.0
		var p0: Vector2 = _from_pose[0]
		var pos := p0 - _glance_dir * Vector2(1, -1) * 42.0 * back + Vector2(wob, wob * 0.4) + Vector2(0, 10) * back
		var rot := float(_from_pose[1]) + _glance_dir.x * 24.0 * back
		_pose = [pos, rot, float(_from_pose[2]) * (1.0 - 0.04 * back), _from_pose[3]]
		_glance_end = _pose
	else:
		var k := _ease_in_out(clampf((_t - GLANCE_TIME) / (total - GLANCE_TIME), 0.0, 1.0))
		_pose = _lerp_pose(_glance_end, IDLE_POSE, k)
	if _t >= total:
		if _buffered:
			_held = Input.is_action_pressed("attack")
		_finish(_buffered)


## Pick the shape for this step that fits the space: the planned one if its path is
## clear of close walls, else its mirror, else the overhead; if none is clear, the one
## that gets furthest before touching a wall.
func _pick_shape(planned: String) -> String:
	var order: Array[String] = [planned]
	var m := String(SHAPES[planned].mirror)
	if m != "":
		order.append(m)
	if not "over" in order:
		order.append("over")
	var best := planned
	var best_clear := -1.0
	var d := _stop_dist()
	for id in order:
		var sh: Dictionary = SHAPES[id]
		var clear := 1.0
		for i in 7:
			var f := i / 6.0
			var p: Vector2 = (sh.from as Vector2).lerp(sh.to, f)
			var hit := _wall_along(p, d)
			if not hit.is_empty():
				# a wall behind an enemy on this line doesn't count
				var saved := _shape
				_shape = sh
				var shielded := _enemy_ahead(p, float(hit.dist))
				_shape = saved
				if not shielded:
					clear = f
					break
		if clear >= 1.0:
			return id
		if clear > best_clear:
			best_clear = clear
			best = id
	return best


# ---------------- helpers ----------------

func _flat_forward() -> Vector3:
	var f: Vector3 = -player.head.global_transform.basis.z
	f.y = 0.0
	return f.normalized()


func _lerp_pose(a: Array, b: Array, k: float) -> Array:
	return [(a[0] as Vector2).lerp(b[0], k), lerpf(a[1], b[1], k), lerpf(a[2], b[2], k), lerpf(a[3], b[3], k)]


func _ease_in_out(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


func _ease_out(x: float) -> float:
	return 1.0 - (1.0 - x) * (1.0 - x)


## Shortest distance from segment ab to rectangle r (0 if they touch).
func _seg_rect_dist(a: Vector2, b: Vector2, r: Rect2) -> float:
	var best := INF
	var n := 8
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
		var dy := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
		best = minf(best, Vector2(dx, dy).length())
		if best <= 0.0:
			return 0.0
	return best
