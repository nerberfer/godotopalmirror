extends Node3D
class_name SporeWeb
## Spore Puffer's spore web (Drayton, Dec 20 2026: the overlaid ring on each seeker was "a bit too
## much... I want something incorporated into the design of the attack to make me want to dash
## through it"). Three glowing spores strung together by sticky strands into one net, too wide to
## sidestep and too tall to jump, that hunts your chest a little faster than you run and keeps
## turning after you. The three pods swing about on their own (Drayton: the first web "looks very
## flat... maybe the 3 balls move a lot more and the web can malform accordingly"), and every strand
## follows them: each vertex keeps its place relative to the three pods (barycentric, CUSTOM0), so
## the net stretches, skews and twists in 3D as they move. All in the spore pod's green (Drayton:
## "the same color as the other attack"). Only a dash's i-frames get through it: dashing through snaps the web (and
## gives the dodge counter, "Dash dodge  Counter!"). Caught, it bursts into a small spore puff, no
## lingering cloud. The strands draw taut and brighten as it closes in, so the moment to dash is in
## the web itself.
## Groups: "EnemyShot" (eta: a move mid-string waits for it), "Strikeable" (a swing snaps it),
## "SporeWeb" (AbSporeWeb counts them).

const SPEED := 7.4               # m/s: a bit faster than your run (6.2)
const TURN := 2.5                # rad/s it can turn toward you
const LAUNCH_TIME := 0.55        # s spreading out of the mouth before it hunts
const LIFE := 7.0                # s hunting before it sags and falls apart
const CHEST_DROP := 0.55         # m under the eye it aims its middle at
const BALL_R := 0.2
const SWING := Vector3(0.75, 0.6, 0.9)     # m each pod swings about its place (x, y, along travel)
## The net in its own frame (x right, y up, travelling along -z; the origin rides at your chest):
## two spores low and wide, just off the floor, one high over your head.
const CORNERS := [Vector3(-1.9, -0.9, 0.0), Vector3(1.9, -0.9, 0.0), Vector3(0.0, 1.4, 0.0)]
const EDGE_IN := 0.15            # m: the strands near the edge still catch you
const PASS_DEPTH := 0.35         # m either side of the net's plane that counts as touching
const TAUT_FROM := 1.2           # s of eta at which the strands start to draw taut
const COLOR := Color(0.55, 0.85, 0.35)   # SporeCloud.COLOR: the spore pod attack's green
const POD_ALBEDO := Color(0.35, 0.5, 0.25)

var source_name := "Spore Puffer's web"
var damage := 6.0
var velocity := Vector3.ZERO
var _t := 0.0
var _hunt_t := 0.0
var _done := false
var _player: Player
var _web: MeshInstance3D
var _web_mat: ShaderMaterial
var _balls: Array[MeshInstance3D] = []
var _light: OmniLight3D
var _last_side := 0.0            # which side of the net the player was on last frame
var _corners: Array[Vector3] = [] # the pods' places now, in the net's frame
var _loose := 1.0
static var _shader: Shader

const WEB_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.55, 0.85, 0.35, 1.0);
uniform vec3 c0;                 // the three pods, in the net's frame
uniform vec3 c1;
uniform vec3 c2;
uniform float loose = 1.0;       // 1 = billowing and fluttering, 0 = drawn taut
uniform float glow = 0.0;        // brightens as it closes in
uniform float sheen = 0.0;       // a glint running across the strands once taut
varying vec3 rest;
void vertex() {
	rest = VERTEX;
	vec3 p = CUSTOM0.x * c0 + CUSTOM0.y * c1 + CUSTOM0.z * c2;
	float b = UV2.x;
	p.z += b * (0.15 + 0.85 * loose);
	p.z += sin(TIME * 4.0 + rest.x * 1.6 + rest.y * 1.2) * 0.12 * (0.2 + loose) * b;
	p.x += sin(TIME * 3.1 + rest.y * 2.0) * 0.06 * loose * b;
	VERTEX = p;
}
void fragment() {
	float across = abs(UV.y * 2.0 - 1.0);
	float core = 1.0 - smoothstep(0.0, 1.0, across);
	float bead = UV2.y;
	float glint = sheen * smoothstep(0.9, 1.0, sin(rest.x * 2.0 - rest.y * 1.4 + TIME * 9.0));
	vec3 bright = mix(tint.rgb, vec3(0.85, 1.0, 0.6), 0.6);
	vec3 c = mix(tint.rgb * 0.7, bright, clamp(core * 0.5 + glow * 0.4 + bead * 0.7 + glint, 0.0, 1.0));
	ALBEDO = c;
	ALPHA = clamp((0.3 + 0.7 * core) * COLOR.a * (0.55 + 0.45 * glow) + bead * 0.45 + glint, 0.0, 1.0);
}
"""


## Call right after adding it to the tree.
func launch(from: Vector3, vel: Vector3, dmg: float, src: Enemy) -> void:
	global_position = from
	velocity = vel
	damage = dmg
	if src:
		source_name = src.display_name + "'s web"
	_player = get_tree().get_first_node_in_group("Player") as Player
	_build()
	_face(vel)
	scale = Vector3.ONE * 0.15


func _ready() -> void:
	add_to_group("EnemyShot")
	add_to_group("Strikeable")
	add_to_group("SporeWeb")


func _build() -> void:
	var m := SphereMesh.new()
	m.radius = BALL_R
	m.height = BALL_R * 2.0
	m.radial_segments = 12
	m.rings = 6
	var mat := StandardMaterial3D.new()          # the spore pod's look (SporeCloud)
	mat.albedo_color = POD_ALBEDO
	mat.emission_enabled = true
	mat.emission = COLOR
	mat.emission_energy_multiplier = 0.9
	m.material = mat
	var nub := CylinderMesh.new()       # little spore nubs round the pod, like the puffer's spikes
	nub.top_radius = 0.0
	nub.bottom_radius = 0.05
	nub.height = 0.13
	nub.radial_segments = 5
	nub.rings = 1
	nub.material = mat
	for c in CORNERS:
		var b := MeshInstance3D.new()
		b.mesh = m
		b.position = c
		add_child(b)
		_balls.append(b)
		_corners.append(c)
		for j in 7:
			var dir := Vector3(sin(j * 2.4) * cos(j * 1.3), cos(j * 2.4), sin(j * 2.4) * sin(j * 1.3)).normalized()
			var spike := MeshInstance3D.new()
			spike.mesh = nub
			spike.position = dir * BALL_R * 0.95
			spike.basis = Basis(Quaternion(Vector3.UP, dir))
			b.add_child(spike)
	if _shader == null:
		_shader = Shader.new()
		_shader.code = WEB_SHADER
	_web_mat = ShaderMaterial.new()
	_web_mat.shader = _shader
	_web_mat.set_shader_parameter("tint", COLOR)
	_web = MeshInstance3D.new()
	_web.mesh = _web_mesh()
	_web.custom_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))   # the shader moves every vertex
	_web.material_override = _web_mat
	_web.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_web)
	_light = OmniLight3D.new()
	_light.light_color = COLOR
	_light.light_energy = 0.6
	_light.omni_range = 2.5
	add_child(_light)


## An orb web in the net's plane, as flat ribbons: frame threads along the rim (thick), spokes from
## the hub to the rim, and a sticky spiral that sags toward the hub between each pair of spokes,
## beaded with dew. UV.y runs across a ribbon (a soft edge and a bright core); UV2.x is how far it
## billows back like a sail (0 at the rim, 1 at the hub) and the shader moves it.
func _web_mesh() -> ArrayMesh:
	var corners2: Array[Vector2] = []
	for c in CORNERS:
		corners2.append(Vector2(c.x, c.y))
	var hub := (corners2[0] + corners2[1] + corners2[2]) / 3.0 + Vector2(0.0, -0.15)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var rim_at := func(ang: float) -> float:
		var d := Vector2(cos(ang), sin(ang))
		var best := 99.0
		for i in 3:
			var a: Vector2 = corners2[i]
			var e: Vector2 = corners2[(i + 1) % 3] - a
			var den := d.x * e.y - d.y * e.x
			if absf(den) < 1e-5:
				continue
			var w := a - hub
			var t := (w.x * e.y - w.y * e.x) / den
			var u := (w.x * d.y - w.y * d.x) / den
			if t > 0.0 and u >= 0.0 and u <= 1.0:
				best = minf(best, t)
		return best
	var pt := func(ang: float, r: float) -> Vector2:
		return hub + Vector2(cos(ang), sin(ang)) * rim_at.call(ang) * r
	# frame threads: each rim edge, sagging a little inward
	for i in 3:
		_thread(st, corners2[i], corners2[(i + 1) % 3], hub, 0.05, 0.026, 1.0)
	# spokes: one to each spore, two more between each pair
	var spokes: Array[float] = []
	for i in 3:
		var a0 := (corners2[i] - hub).angle()
		var a1 := (corners2[(i + 1) % 3] - hub).angle()
		if a1 < a0:
			a1 += TAU
		for k in 3:
			spokes.append(fposmod(lerpf(a0, a1, k / 3.0), TAU))
	spokes.sort()
	for a in spokes:
		_thread(st, hub, pt.call(a, 1.0), hub, 0.0, 0.016, 0.9)
	# the sticky spiral, outward from the hub, sagging toward it between spokes
	var turns := 5.0
	var n := spokes.size()
	var steps := int(turns * n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for s_i in steps:
		var a := spokes[s_i % n]
		var b := spokes[(s_i + 1) % n]
		var r0 := 0.16 + 0.8 * float(s_i) / steps
		var r1 := 0.16 + 0.8 * float(s_i + 1) / steps
		var p0: Vector2 = pt.call(a, r0)
		var p1: Vector2 = pt.call(b, r1)
		_thread(st, p0, p1, hub, 0.18, 0.011, 0.75)
		if rng.randf() < 0.55:           # a dew bead caught on the thread
			var bead := p0.lerp(p1, rng.randf_range(0.3, 0.7))
			var mid := (p0 + p1) * 0.5
			bead = bead.lerp(hub, 0.18 * 0.5 * (1.0 - absf(bead.distance_to(mid)) / maxf(p0.distance_to(p1) * 0.5, 0.01)))
			_bead(st, bead, hub, rng.randf_range(0.025, 0.045))
	return st.commit()


## A point's place relative to the three pods at rest (barycentric; may go a little past the rim).
static func _bary(v: Vector2, cs: Array = CORNERS) -> Color:
	var a := Vector2(cs[0].x, cs[0].y)
	var b := Vector2(cs[1].x, cs[1].y)
	var c := Vector2(cs[2].x, cs[2].y)
	var d := (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
	var w0 := ((b.y - c.y) * (v.x - c.x) + (c.x - b.x) * (v.y - c.y)) / d
	var w1 := ((c.y - a.y) * (v.x - c.x) + (a.x - c.x) * (v.y - c.y)) / d
	return Color(w0, w1, 1.0 - w0 - w1, 0.0)


## How far a point billows back: 1 at the hub, 0 at the rim.
func _billow(p: Vector2, hub: Vector2) -> float:
	var r := clampf(p.distance_to(hub) / 1.9, 0.0, 1.0)
	return 1.0 - r * r


## One thread from a to b as a ribbon, its middle sagging `sag` of the way toward the hub.
func _thread(st: SurfaceTool, a: Vector2, b: Vector2, hub: Vector2, sag: float, width: float, bright: float) -> void:
	var segs := 6
	var mid := (a + b) * 0.5
	var pts: Array[Vector2] = []
	for k in segs + 1:
		var u := float(k) / segs
		var p := a.lerp(b, u)
		pts.append(p + (hub - mid) * sag * 4.0 * u * (1.0 - u))
	for k in segs:
		var p0 := pts[k]
		var p1 := pts[k + 1]
		var d := (p1 - p0).normalized()
		var nrm := Vector2(-d.y, d.x) * width
		var q := [p0 - nrm, p0 + nrm, p1 + nrm, p1 - nrm]
		var uv := [Vector2(0, 0), Vector2(0, 1), Vector2(0, 1), Vector2(0, 0)]
		for idx in [0, 1, 2, 0, 2, 3]:
			var v: Vector2 = q[idx]
			st.set_color(Color(1, 1, 1, bright))
			st.set_uv(uv[idx])
			st.set_uv2(Vector2(_billow(v, hub), 0.0))
			st.set_custom(0, _bary(v))
			st.add_vertex(Vector3(v.x, v.y, 0.0))


## A dew bead: a small bright diamond on a thread.
func _bead(st: SurfaceTool, c: Vector2, hub: Vector2, r: float) -> void:
	var q := [c + Vector2(0, r), c + Vector2(r, 0), c + Vector2(0, -r), c + Vector2(-r, 0)]
	for idx in [0, 1, 2, 0, 2, 3]:
		var v: Vector2 = q[idx]
		st.set_color(Color(1, 1, 1, 1.0))
		st.set_uv(Vector2(0, 0.5))
		st.set_uv2(Vector2(_billow(c, hub), 1.0))
		st.set_custom(0, _bary(v))
		st.add_vertex(Vector3(v.x, v.y, 0.0))


func _face(dir: Vector3) -> void:
	if dir.length() < 0.01:
		return
	var f := dir.normalized()
	var up := Vector3.UP if absf(f.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var s := scale
	global_transform.basis = Basis.looking_at(f, up)
	scale = s


func _aim() -> Vector3:
	if _player == null or not is_instance_valid(_player):
		return global_position + velocity
	return _player.camera.global_position + Vector3.DOWN * CHEST_DROP


## Seconds until the net reaches `p` (99 while still spreading out or heading away).
## MeleeCombo._threat_soon reads it, and the strands draw taut by it.
func eta(_p: Node3D) -> float:
	if _done or _t < LAUNCH_TIME:
		return 99.0
	var to := _aim() - global_position
	var closing := velocity.dot(to.normalized())
	if closing <= 0.5:
		return 99.0
	return maxf(to.length() - PASS_DEPTH, 0.0) / closing


func _physics_process(delta: float) -> void:
	if _done:
		return
	_t += delta
	var was := global_position
	if _t < LAUNCH_TIME:
		# spreading out of the mouth: the spores fly apart and the strands stretch between them
		var k := _t / LAUNCH_TIME
		scale = Vector3.ONE * lerpf(0.15, 1.0, 1.0 - (1.0 - k) * (1.0 - k))
		velocity = velocity.lerp(Vector3.ZERO, clampf(delta * 3.0, 0.0, 1.0))
		_face((_aim() - global_position).lerp(velocity, 0.3))
	else:
		scale = Vector3.ONE
		_hunt_t += delta
		var to := _aim() - global_position
		var want := to.normalized()
		var cur := velocity.normalized() if velocity.length() > 0.1 else want
		var ang := cur.angle_to(want)
		# missed and you're behind it: it slows and turns harder, so it comes back at you instead
		# of circling you (a fixed turn rate orbits anything inside its turning circle)
		var spd := lerpf(velocity.length(), SPEED * (0.5 + 0.5 * maxf(cos(ang), 0.0)), clampf(delta * 4.0, 0.0, 1.0))
		var turn := TURN * (1.0 + 1.5 * clampf(1.0 - to.length() / 3.0, 0.0, 1.0))
		if ang > 0.001:
			var axis := cur.cross(want)
			if axis.length() < 0.001:
				axis = Vector3.UP
			cur = cur.rotated(axis.normalized(), minf(ang, turn * delta))
		velocity = cur * maxf(spd, 2.0)
		_face(velocity)
		if _hunt_t > LIFE:
			_snap(false)
			return
	global_position += velocity * delta
	# the middle hitting a wall or the floor tears it harmlessly
	var q := PhysicsRayQueryParameters3D.create(was, global_position + velocity.normalized() * 0.3, 1)
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		_snap(false)
		return
	if _t >= LAUNCH_TIME:
		_check_player()


## The player touches the net when part of their body is within the triangle (plus EDGE_IN) and
## within PASS_DEPTH of its plane, or crossed the plane since last frame.
func _check_player() -> void:
	var p := _player
	if p == null or not is_instance_valid(p) or not p.alive:
		return
	var inv := global_transform.affine_inverse()
	var feet: Vector3 = p.global_position + Vector3.UP * 0.3
	var eye: Vector3 = p.camera.global_position
	var touched := false
	var side_now := 0.0
	for k in [0.0, 0.5, 1.0]:
		var l: Vector3 = inv * feet.lerp(eye, k)
		var w := _bary(Vector2(l.x, l.y), _corners)
		# the net's depth there: between the pods, pushed back by the billow near the middle
		var hub := (_corners[0] + _corners[1] + _corners[2]) / 3.0
		var r := clampf(Vector2(l.x - hub.x, l.y - hub.y).length() / 1.9, 0.0, 1.0)
		var z := w.r * _corners[0].z + w.g * _corners[1].z + w.b * _corners[2].z + (1.0 - r * r) * (0.15 + 0.85 * _loose)
		var dz := l.z - z
		if k == 0.5:
			side_now = dz
		var crossed := _last_side != 0.0 and signf(dz) != signf(_last_side)
		if (absf(dz) < PASS_DEPTH or (crossed and k == 0.5)) and _in_net(Vector2(l.x, l.y)):
			touched = true
	_last_side = side_now
	if not touched:
		return
	var dashing: bool = p.health_component._dash_invuln > 0.0
	if not Enemy.strike_player(p, damage, self, 2.0, ["dash"]) or dashing:
		_snap(true)                   # dashed through: the counter is primed
	else:
		_burst()


func _in_net(pt: Vector2) -> bool:
	var a := Vector2(_corners[0].x, _corners[0].y)
	var b := Vector2(_corners[1].x, _corners[1].y)
	var c := Vector2(_corners[2].x, _corners[2].y)
	for e in [[a, b, c], [b, c, a], [c, a, b]]:
		var p0: Vector2 = e[0]
		var p1: Vector2 = e[1]
		var other: Vector2 = e[2]
		var n := (p1 - p0).orthogonal().normalized()
		if n.dot(other - p0) < 0.0:
			n = -n
		if n.dot(pt - p0) < -EDGE_IN:
			return false
	return true


func _process(_delta: float) -> void:
	if _done or _web_mat == null:
		return
	# the strands draw taut and brighten as it closes in: the moment to dash is in the web itself
	var e := eta(_player) if _player else 99.0
	var k := 1.0 - clampf(e / TAUT_FROM, 0.0, 1.0)
	var close := e < MeleeCombo.DODGE_TIME
	var shimmer := 0.5 + 0.5 * sin(_t * 9.0)
	_loose = 1.0 - k
	_web_mat.set_shader_parameter("loose", _loose)       # billowing and fluttering until it draws taut
	_web_mat.set_shader_parameter("glow", k)
	_web_mat.set_shader_parameter("sheen", 0.6 + 0.4 * shimmer if close else 0.0)
	# the pods swing about on their own, less as it pulls taut; the strands follow them
	var amp := 0.3 + 0.7 * _loose
	for i in 3:
		var ph := float(i) * 2.1
		var off := Vector3(sin(_t * (1.7 + 0.4 * i) + ph) * SWING.x,
				sin(_t * (2.3 - 0.3 * i) + ph * 1.7) * SWING.y,
				sin(_t * (1.3 + 0.5 * i) + ph * 0.6) * SWING.z) * amp
		_corners[i] = CORNERS[i] + off
		_balls[i].position = _corners[i]
		_balls[i].rotation = Vector3(_t * 1.3 + i, _t * 0.9 + i * 2.0, 0.0)
		_balls[i].scale = Vector3.ONE * (1.0 + 0.1 * sin(_t * 12.0 + i * 2.0) + 0.2 * k)
	_web_mat.set_shader_parameter("c0", _corners[0])
	_web_mat.set_shader_parameter("c1", _corners[1])
	_web_mat.set_shader_parameter("c2", _corners[2])
	_light.light_energy = 0.6 + 0.6 * k
	if randf() < _delta * 10.0:
		FX.burst(get_parent(), to_global(_corners[randi() % 3]), COLOR, 1, 0.3, 0.07, 0.0, 0.4)


## Called by the player's swing.
func struck() -> void:
	_snap(false)


## The web tears: spores pop, the strands spray off along the rim.
func _snap(dodged: bool) -> void:
	if _done:
		return
	_done = true
	for i in 3:
		var a: Vector3 = to_global(_corners[i])
		var b: Vector3 = to_global(_corners[(i + 1) % 3])
		FX.burst(get_parent(), a, COLOR, 10 if dodged else 8, 3.0, 0.12, 0.0, 0.45)
		FX.burst(get_parent(), (a + b) * 0.5, COLOR.lightened(0.3), 8 if dodged else 5, 2.5, 0.08, -2.0, 0.4)
	Sfx.play_at("web_snap", global_position)
	queue_free()


## It caught you: a small spore puff, no lingering cloud.
func _burst() -> void:
	if _done:
		return
	_done = true
	FX.burst(get_parent(), global_position, COLOR, 22, 2.0, 0.2, -1.0, 0.8)
	Sfx.play_at("spore_puff", global_position)
	queue_free()
