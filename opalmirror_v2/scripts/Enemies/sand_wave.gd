extends Node3D
class_name SandWave
## The Dune Burrower's Sand Wave (Drayton, Dec 20 2026; replaced the tail sweep): its head slams into the
## sand and a ridge of sand runs along the floor at you. Jump it as it passes (a counter), or dash or slide
## sideways out of its lane at the last moment (an exit counter). Walking can't clear it: it steers after
## you until it is LOCK_TIME from you, and the lane is wider than you walk in that time. A dash through it
## still hurts (the dash's i-frames don't cover it).
##
## Groups: "EnemyShot" (eta: a move mid-string waits for it).

const SPEED := 9.0             # m/s (you run 6.2)
const TURN := 3.5              # rad/s it turns toward you while steering
const LOCK_TIME := 0.12        # s before it reaches you it stops steering (you walk 0.74 m in that time)
const LEAD := 0.5              # share of your walk to its arrival that it aims ahead of you
const HALF_W := 1.7            # half the lane; you are in it within HALF_W + BODY_R of its line (Drayton, Dec 20 2026:
                               # wider; it was 1.0)
const BOW := 0.7               # the ridge is a crescent: its ends trail this far behind its middle
const BODY_R := 0.35
const HEIGHT := 0.6            # the crest, for the look
const CLEAR := 0.5             # feet this far above its floor clear it
const FLOOR_BELOW := -1.2      # feet further below its floor: on a lower level, out of reach
const AIR_TOP := 2.5           # feet further above: on a higher level
const JUMP_WINDOW := 0.8       # a jump this long before it passes still counts (like the Sentry's ring)
const RANGE := 14.0            # m it runs before it sinks
const RISE := 0.12             # s to rise out of the floor
const SINK := 0.35             # s to sink back after it has passed or run out
const AFTER := 1.5             # m it runs on after passing you
const SAND := Color(0.8, 0.66, 0.46)
const CREST := Color(1.0, 0.86, 0.52)
const DUST := Color(0.74, 0.55, 0.34)      # thrown into the air it is drawn unlit, so darker or it reads as white

## The same loose sand as the heap round the Burrower's neck (LiveSand; Drayton, Dec 21 2026): grain that stays put in
## the world while the ridge runs through it, folds of sand sliding down its back, and an edge that breaks up into
## grains. The glow keeps it readable in a dark room.
const SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain : filter_nearest, repeat_enable;
varying vec3 wpos;
varying float rise;
varying float groove;
void vertex() {
	rise = VERTEX.y;
	float fold = sin(VERTEX.z * 8.0 - TIME * 16.0 + sin(VERTEX.x * 3.0) * 1.2);
	groove = fold * smoothstep(0.03, 0.2, rise) * smoothstep(-0.1, 0.5, VERTEX.z);
	VERTEX.y += 0.03 * groove;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float g = texture(grain, wpos.xz * 3.0).r;
	float g2 = texture(grain, wpos.xz * 0.9 + vec2(0.37, 0.61)).r;
	vec3 c = COLOR.rgb * (0.8 + 0.3 * g) * (0.92 + 0.14 * g2) * (1.0 + 0.16 * groove);
	ALBEDO = c;
	EMISSION = c * vec3(0.3, 0.25, 0.16);
	ALPHA = smoothstep(-0.02, 0.12, rise) + (g - 0.5) * 0.8;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 1.0;
	SPECULAR = 0.2;
}
"""
static var _shader: Shader

var damage := 0.0
var source_name := ""
var shooter: Node3D:
	get:
		return _source if is_instance_valid(_source) else null
var dodged_by: Array = ["jump"]

var _source: Node3D
var _dir := Vector3.FORWARD
var _side := Vector3.RIGHT
var _run := 0.0
var _after := -1.0             # m run since it passed you (< 0: not yet)
var _prev_along := INF
var _seen := Vector3.INF       # where you were last frame, and how fast you're going (smoothed)
var _vel := Vector3.ZERO
var _passed := false
var _age := 0.0
var _sink := -1.0              # s into sinking (< 0: not sinking)
var _body: MeshInstance3D
var _spray: CPUParticles3D

func launch(src: Node3D, origin: Vector3, dir: Vector3, dmg: float) -> void:
	_source = src
	source_name = String(src.get("display_name")) if src.get("display_name") != null else ""
	damage = dmg
	_dir = Vector3(dir.x, 0.0, dir.z).normalized()
	_side = _dir.cross(Vector3.UP)
	global_position = origin
	_orient()
	add_to_group("EnemyShot")

func _ready() -> void:
	_body = MeshInstance3D.new()
	_body.mesh = _ridge_mesh()
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.scale = Vector3(1.0, 0.01, 1.0)
	add_child(_body)
	_spray = CPUParticles3D.new()
	FX.shape(_spray, FX.GRAIN, 0.12)
	_spray.amount = 48
	_spray.lifetime = 0.55
	_spray.local_coords = false
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_spray.emission_box_extents = Vector3(HALF_W, 0.05, 0.1)
	_spray.direction = Vector3(0, 1, -0.6)
	_spray.spread = 35.0
	_spray.initial_velocity_min = 1.5
	_spray.initial_velocity_max = 4.0
	_spray.gravity = Vector3(0, -12, 0)
	_spray.scale_amount_min = 0.6
	_spray.scale_amount_max = 1.3
	_spray.color = DUST
	_spray.position = Vector3(0, HEIGHT * 0.8, 0)
	add_child(_spray)

## Turn the ridge (built facing -Z) to face _dir.
func _orient() -> void:
	basis = Basis(Vector3.UP, atan2(-_dir.x, -_dir.z))

## A ridge of sand: a steep front, the crest, and a long low back trailing behind; pale gold along the crest.
func _ridge_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xs := 17
	var zs := 16
	var w := HALF_W * 1.2
	var pts := []
	for j in zs:
		var row := []
		var z := lerpf(-0.6, 2.4, float(j) / (zs - 1))       # -Z is the front
		for i in xs:
			var x := lerpf(-w, w, float(i) / (xs - 1))
			var across := pow(maxf(cos(PI * 0.5 * x / w), 0.0), 0.7)
			var bow := BOW * (x / w) * (x / w)
			var prof := 0.0
			if z < 0.0:
				prof = pow(1.0 + z / 0.6, 1.6)               # steep front
			else:
				prof = exp(-z / 0.8)                         # long trailing back
			var h := HEIGHT * prof * across - 0.04
			var c := SAND.lerp(CREST, clampf(prof * across * 1.4 - 0.5, 0.0, 1.0))
			c = c.darkened(0.25 * clampf(z / 2.4, 0.0, 1.0))
			row.append([Vector3(x, h, z + bow), c])
		pts.append(row)
	for j in zs - 1:
		for i in xs - 1:
			var a: Array = pts[j][i]
			var b: Array = pts[j][i + 1]
			var c2: Array = pts[j + 1][i + 1]
			var d: Array = pts[j + 1][i]
			for v in [a, b, c2, a, c2, d]:
				st.set_color(v[1])
				st.add_vertex(v[0])
	st.generate_normals()
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("grain", SandHeap.grain())
	st.set_material(mat)
	return st.commit()

func _physics_process(delta: float) -> void:
	_age += delta
	var p := get_tree().get_first_node_in_group("Player") as Player
	if _sink >= 0.0:
		_sink += delta
		_body.scale.y = maxf(0.01, 1.0 - _sink / SINK)
		if _sink >= SINK + 0.6:
			queue_free()
		elif _sink >= SINK:
			_body.visible = false
		return
	_body.scale.y = minf(1.0, _age / RISE)
	if p != null and p.alive and not _passed:
		_steer(p, delta)
	var step := _dir * SPEED * delta
	if _blocked(step):
		_collapse()
		return
	global_position += step
	_run += step.length()
	if _after >= 0.0:
		_after += step.length()
	_follow_floor()
	if p != null and p.alive and not _passed:
		_check_pass(p)
	if _run >= RANGE or _after >= AFTER:
		_collapse()

## Steers at you (a little ahead of where you're walking) until LOCK_TIME before it arrives; it holds its line
## while a dash or slide you just made can still count, so a late sidestep out of the lane works, and an
## early one is followed.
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
	if along > 0.0 and along / SPEED <= LOCK_TIME:
		return
	if p.melee.can_evade():
		return
	to += _vel.limit_length(7.0) * (to.length() / SPEED) * LEAD     # aim a little ahead of where you're walking
	var want := atan2(to.x, to.z)
	var have := atan2(_dir.x, _dir.z)
	var turn := clampf(wrapf(want - have, -PI, PI), -TURN * delta, TURN * delta)
	_dir = _dir.rotated(Vector3.UP, turn).normalized()
	_side = _dir.cross(Vector3.UP)
	_orient()

## The front crossing your position: in the lane on the ground you're hit; in the air (a jump just now) it's
## a counter; outside the lane after a dash or slide from inside it, an exit counter.
func _check_pass(p: Player) -> void:
	var rel := p.global_position - global_position
	# out of the lane you're judged as its middle passes, not its trailing end, so a late dash out still counts
	var inside := absf(rel.dot(_side)) < HALF_W + BODY_R
	var along := _along(rel) if inside else Vector3(rel.x, 0.0, rel.z).dot(_dir)
	var crossed := _prev_along > 0.0 and along <= 0.0
	_prev_along = along
	if not crossed:
		return
	_passed = true
	_after = 0.0
	var feet := (p.global_position.y - 1.0) - global_position.y
	if feet <= FLOOR_BELOW or feet >= AIR_TOP:
		return
	if inside:
		if feet < CLEAR:
			Enemy.strike_player(p, damage, self, 6.0, [])        # dashing through it still hurts
		else:
			p.melee.try_dodge(dodged_by, JUMP_WINDOW)
	elif p.melee.can_evade():
		var origin := p.melee.move_origin - global_position
		if absf(origin.dot(_side)) < HALF_W + BODY_R:
			p.melee.try_evade()

## Seconds until it reaches you (99 if it won't): MeleeCombo waits on it before ending a string.
func eta(p: Node3D) -> float:
	if _passed or _sink >= 0.0 or p == null:
		return 99.0
	var rel := p.global_position - global_position
	var along := _along(rel)
	if along < 0.0 or absf(rel.dot(_side)) > HALF_W + BODY_R + 1.0:
		return 99.0
	var feet := (p.global_position.y - 1.0) - global_position.y
	if feet <= FLOOR_BELOW or feet >= AIR_TOP:
		return 99.0
	return along / SPEED

## How far ahead of the crest you are, along its run: the crescent's ends trail behind its middle.
func _along(rel: Vector3) -> float:
	var lat := clampf(absf(rel.dot(_side)) / HALF_W, 0.0, 1.0)
	return Vector3(rel.x, 0.0, rel.z).dot(_dir) + BOW * lat * lat

func _blocked(step: Vector3) -> bool:
	var from := global_position + Vector3.UP * 0.5
	var q := PhysicsRayQueryParameters3D.create(from, from + step + _dir * 0.3, 1)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()

## Ride the floor (ramps, stairs); off a ledge or over a pit it breaks up.
func _follow_floor() -> void:
	var from := global_position + Vector3.UP * 1.0
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 2.5, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		_collapse()
		return
	global_position.y = hit.position.y

func _collapse() -> void:
	if _sink >= 0.0:
		return
	_sink = 0.0
	_spray.emitting = false
	remove_from_group("EnemyShot")
	FX.debris(get_parent(), global_position + Vector3.UP * 0.3, DUST, 18, 3.0, 0.16, -9.0, 0.6)
