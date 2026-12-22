extends Node3D
class_name SporeWeb
## Spore Puffer's spore web (Drayton, Dec 20 2026: the overlaid ring on each seeker was "a bit too
## much... I want something incorporated into the design of the attack to make me want to dash
## through it"). Three glowing spores strung together by a mycelium net (Drayton: a spider web was off theme for
## the puffer, so fungal threads, `_mycelium_mesh`), too wide to
## sidestep and too tall to jump, that hunts your chest a little faster than you run and keeps
## turning after you. The three pods swing about on their own (Drayton: the first web "looks very
## flat... maybe the 3 balls move a lot more and the web can malform accordingly"), and every strand
## follows them: each vertex keeps its place relative to the three pods (barycentric, CUSTOM0), so
## the net stretches, skews and twists in 3D as they move. All in the spore pod's green (Drayton:
## "the same color as the other attack"). Only a dash's i-frames get through it: dashing through snaps the web (and
## gives the dodge counter, "Dash dodge  Counter!"). Caught, it deals its damage, wraps you (Player.ensnare: held
## still, then a fading move and swing slow, weaker dashes) and bursts into a small spore puff, no lingering cloud. The strands draw taut and brighten as it closes in, so the moment to dash is in
## the web itself.
## Spun, then kicked (Drayton, Dec 20 2026: "have the balls spawn first out of its mouth then hover apart so that
## it can use its legs to spin the web between them and kick it towards the player"): AbSporeWeb makes the web with
## hold(); the puffer spits the three pods one after another (SPIT_AT), they float apart to a smaller triangle in front
## of it, its two front tentacles whirl between them and the net grows thread by thread (the rim cords, then hyphae
## creeping inward: `grow` against each vertex's order, CUSTOM0.a) with a thread running from each tentacle tip
## to the strand being laid; then the tentacles draw back and whip forward and kick() sends it at you, opening out to
## full size. Harmless while it's being spun (a swing tears it); the puffer's model clip `spin_web` follows the same
## timeline (`spore_rig.py` WEB_*).
## Groups: "EnemyShot" (eta: a move mid-string waits for it), "Strikeable" (a swing snaps it),
## "SporeWeb" (AbSporeWeb counts them).

## A dash went through it (the Sporemother: its spores stick to your weapon, PufferBoss).
signal cut_through(at: Vector3)

const SPEED := 7.4               # m/s: a bit faster than your run (6.2)
const TURN := 2.5                # rad/s it can turn toward you
const LAUNCH_TIME := 0.35        # s after the kick, opening out to full size before it hunts
const KICK_SPEED := 8.5          # m/s straight out of the kick
## Spinning, in seconds from the start of the attack (the clip spin_web in spore_rig.py follows these)
const SPIT_AT := [0.45, 0.65, 0.85]    # each pod leaves the mouth
const FLY_TIME := 0.45           # s for a pod to float out to its place
const SPIN_FROM := 1.1           # the web grows between these
const SPIN_TO := 2.1
const KICK_AT := 2.4             # the tentacles' kick sends it
const HOLD_SPREAD := 0.6         # the net's size while it is spun (x its full size)
const HOLD_UP := 0.42            # m: its middle above the puffer's origin, and ahead of it
const HOLD_AHEAD := 1.3
const MOUTH_UP := 0.88           # m: the mouth above the puffer's origin, when the model has no Mouth bone
const SPINNERS := [["T0_8", "T0_9"], ["T1_8", "T1_9"]]   # the front tentacles' last two joints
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
var _cracks: MeshInstance3D
var _crack_mat: ShaderMaterial
var _balls: Array[MeshInstance3D] = []
var _light: OmniLight3D
var _last_side := 0.0            # which side of the net the player was on last frame
var _corners: Array[Vector3] = [] # the pods' places now, in the net's frame
var _loose := 1.0
var _spread := HOLD_SPREAD
var _big := 1.0                  # a bigger puffer's web is spun as much bigger, and further off (the Sporemother)
var _park := Vector3.INF         # hung up behind you instead of hunting (park), until let_go
var _park_from := Vector3.ZERO
var _parked := false             # it hangs there
const PARK_TIME := 1.1           # s to fly there
const DRIFT := 5.0               # m/s it moves its place at (shift)
var _held := false               # being spun in front of the puffer (not yet kicked)
var _spin_t := 0.0               # seconds into the attack (AbSporeWeb sets it)
var _owner: Enemy
var _fwd := Vector3.FORWARD
var _grow := 1.0
var _paths: Array = []           # [order from, order to, a, b]: each thread in the order it is laid
var _strands: Array[MeshInstance3D] = []
var _skel: Skeleton3D
var _mouth_bone := -1
var _tip_bones: Array = []
var _kick_flash := 0.0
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
uniform float grow = 1.0;        // how much of the web is spun yet (each vertex's order is CUSTOM0.a)
uniform vec2 you;                // where your chest will meet it, in its frame
uniform float near = 0.0;        // the strands there strain and turn opal as the moment to dash comes (as DashVeil's curtains)
uniform vec3 opal : source_color = vec3(0.62, 0.93, 1.0);
varying vec2 off;
varying vec3 rest;
varying float ord;
void vertex() {
	rest = VERTEX;
	ord = CUSTOM0.a;
	vec3 p = CUSTOM0.x * c0 + CUSTOM0.y * c1 + CUSTOM0.z * c2;
	float b = UV2.x;
	p.z += b * (0.15 + 0.85 * loose);
	p.z += sin(TIME * 4.0 + rest.x * 1.6 + rest.y * 1.2) * 0.12 * (0.2 + loose) * b;
	p.x += sin(TIME * 3.1 + rest.y * 2.0) * 0.06 * loose * b;
	off = (p.xy - you) * vec2(1.0, 0.6);
	p.z -= 0.35 * near * exp(-dot(off, off) / 0.4);         // (straining toward you)
	VERTEX = p;
}
void fragment() {
	if (ord > grow) {
		discard;
	}
	float front = 1.0 - smoothstep(0.0, 0.04, grow - ord);   // the strand being laid glows
	float across = abs(UV.y * 2.0 - 1.0);
	float core = 1.0 - smoothstep(0.0, 1.0, across);
	float bead = UV2.y;
	float glint = sheen * smoothstep(0.9, 1.0, sin(rest.x * 2.0 - rest.y * 1.4 + TIME * 9.0));
	vec3 bright = mix(tint.rgb, vec3(0.85, 1.0, 0.6), 0.6);
	vec3 c = mix(tint.rgb * 0.7, bright, clamp(core * 0.5 + glow * 0.4 + bead * 0.7 + glint + front, 0.0, 1.0));
	float rim = clamp(1.5 * near * exp(-dot(off, off) / 0.45), 0.0, 1.0);
	c = mix(c, opal, rim);
	ALBEDO = c;
	ALPHA = clamp((0.3 + 0.7 * core) * COLOR.a * (0.55 + 0.45 * glow) + bead * 0.45 + glint + front * 0.5 + rim * (0.3 + core), 0.0, 1.0);
}
"""


## Call right after adding it to the tree, as the attack starts: the puffer spins it in front of itself.
func hold(src: Enemy, dmg: float) -> void:
	_owner = src
	damage = dmg
	source_name = src.display_name + "'s web"
	_player = get_tree().get_first_node_in_group("Player") as Player
	_held = true
	if src.model and "model_scale" in src.model:
		_big = maxf(float(src.model.model_scale), 1.0)
	if src.boss:
		remove_from_group("Strikeable")     # hers are too thick to cut: a swing at her while she spun it cost her the attack
	_spread = HOLD_SPREAD * _big
	_grow = 0.0
	_fwd = _model_forward()
	_build()
	_find_spinners()
	_place_held()
	for b in _balls:
		b.visible = false


## AbSporeWeb: seconds into the attack, which drive the spinning.
func set_spin_time(t: float) -> void:
	_spin_t = t


## The tentacles' kick: off it goes along `dir`, opening out to full size, then it hunts you.
func kick(dir: Vector3) -> void:
	if _done or not _held:
		return
	_held = false
	_grow = 1.0
	_t = 0.0
	velocity = dir.normalized() * KICK_SPEED
	_kick_flash = 1.0
	for st in _strands:
		st.visible = false
	FX.burst(get_parent(), global_position, COLOR.lightened(0.3), 14, 3.5, 0.1, 0.0, 0.35)
	Sfx.play_at("web_launch", global_position)


## Kicked over your head to hang at `at` (the net's middle), harmless and open, until let_go sends it hunting.
func park(at: Vector3) -> void:
	kick(at - global_position)
	_park = at
	_park_from = global_position


func parked() -> bool:
	return _parked and not _done


## s it takes to reach you from where it hangs.
func travel() -> float:
	return maxf(_aim().distance_to(global_position) - PASS_DEPTH, 0.0) / SPEED


## Hang somewhere else: it drifts there.
func shift(to: Vector3) -> void:
	if parked() and _park != Vector3.INF:
		_park = to


func let_go() -> void:
	if _done or _park == Vector3.INF:
		return
	_park = Vector3.INF
	_parked = false
	_t = LAUNCH_TIME
	_kick_flash = 1.0
	_last_side = 0.0
	velocity = (_aim() - global_position).normalized() * SPEED
	Sfx.play_at("web_launch", global_position, 5.0, 0.85)


## Flying to where it hangs, over your head, then swaying there, always square to you.
func _hang(delta: float) -> void:
	if _parked:
		global_position = _toward_park(DRIFT * delta) + Vector3.UP * 0.08 * (sin(_t * 2.2) - sin((_t - delta) * 2.2))
		_face(_flat(_aim() - global_position))
		return
	var u := clampf(_t / PARK_TIME, 0.0, 1.0)
	_spread = lerpf(HOLD_SPREAD * _big, 1.0, u)
	var e := smoothstep(0.0, 1.0, u)
	global_position = _park_from.lerp(_park, e) + Vector3.UP * (2.6 * 4.0 * e * (1.0 - e) + 0.08 * sin(_t * 2.2) * u)
	_parked = u >= 1.0
	velocity = Vector3.ZERO
	_face(_flat(_aim() - global_position))


## A step on the way to where it should hang, round you and never through you.
func _toward_park(step: float) -> Vector3:
	var mid := _aim()
	var from := _flat(global_position - mid)
	var to := _flat(_park - mid)
	if from.distance_to(to) <= step or from.length() < 0.5:
		return global_position.move_toward(_park, step)
	var r := maxf(from.length(), 0.5)
	var ang := from.signed_angle_to(to, Vector3.UP)
	var turn := clampf(ang, -step / r, step / r)
	var out := from.normalized().rotated(Vector3.UP, turn) * move_toward(r, maxf(to.length(), 4.0), step * 0.7)
	return Vector3(mid.x + out.x, move_toward(global_position.y, _park.y, step), mid.z + out.z)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


## The attack ended before the kick (the puffer died or was interrupted): the half-spun web falls apart.
func tear() -> void:
	if _held:
		_snap(false)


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
		b.position = c * _spread
		add_child(b)
		_balls.append(b)
		_corners.append(c * _spread)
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
	_web.mesh = _mycelium_mesh()
	_web.custom_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))   # the shader moves every vertex
	_web.material_override = _web_mat
	_web.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_web)
	_cracks = MeshInstance3D.new()
	_cracks.mesh = ImmediateMesh.new()
	_cracks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crack_mat = DashVeil.make(COLOR.darkened(0.6), COLOR)
	_crack_mat.set_shader_parameter("body", 0.0)
	add_child(_cracks)
	_light = OmniLight3D.new()
	_light.light_color = COLOR
	_light.light_energy = 0.6
	_light.omni_range = 2.5
	add_child(_light)
	# loose threads while it is spun: mouth to each flying pod, and tentacle tips to the strand being laid
	var thread := CylinderMesh.new()
	thread.top_radius = 0.012
	thread.bottom_radius = 0.012
	thread.height = 1.0
	thread.radial_segments = 4
	thread.rings = 1
	var tmat := StandardMaterial3D.new()
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tmat.albedo_color = Color(COLOR.lightened(0.35), 0.8)
	thread.material = tmat
	for i in 5:
		var st := MeshInstance3D.new()
		st.mesh = thread
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		st.top_level = true
		st.visible = false
		add_child(st)
		_strands.append(st)


## A mycelium net in the net's plane (Drayton, Dec 20 2026: a spider web is off theme for the puffer): thick wavy
## cords along the rim between the pods (rhizomorphs), then hyphae creeping inward from the pods and the cords,
## wandering and forking, glowing nodules at their forks and tips. Laid in that order (`grow`): the cords 0-0.12,
## then every hypha outward from where it starts, all at once, so the net creeps in from the rim and closes in the
## middle. `_paths` entries carry which hypha they belong to, so the tentacle threads can follow one each.
func _mycelium_mesh() -> ArrayMesh:
	var cs: Array[Vector2] = []
	for c in CORNERS:
		cs.append(Vector2(c.x, c.y))
	var hub := (cs[0] + cs[1] + cs[2]) / 3.0 + Vector2(0.0, -0.15)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	_paths.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	# the cords: each rim edge as a wavy rope, laid one after another
	for i in 3:
		var a := cs[i]
		var b := cs[(i + 1) % 3]
		var nrm := (b - a).orthogonal().normalized()
		var prev := a
		for k in range(1, 9):
			var u := k / 8.0
			var p := a.lerp(b, u)
			if k < 8:
				p += nrm * rng.randf_range(-0.07, 0.07)
			_thread(st, prev, p, hub, 0.0, 0.03, 1.0, 0.04 * i + 0.04 * (k - 1) / 8.0, 0.04 * i + 0.04 * k / 8.0, 1, -1)
			prev = p
	# the hyphae: from each pod and from points along the cords, wandering inward and forking
	var stack: Array = []           # [pos, dir, life, depth, dist, seed]
	var n_seed := 0
	for i in 3:
		stack.append([cs[i], (hub - cs[i]).normalized(), 2.0, 0, 0.0, n_seed])
		n_seed += 1
	for i in 3:
		for k in [0.15, 0.32, 0.5, 0.68, 0.85]:
			var p := cs[i].lerp(cs[(i + 1) % 3], k)
			stack.append([p, (hub - p).normalized().rotated(rng.randf_range(-0.7, 0.7)), rng.randf_range(0.7, 1.4), 0, 0.0, n_seed])
			n_seed += 1
	var segs: Array = []            # [a, b, width, dist a, dist b, seed]
	var dots: Array = []            # [pos, radius, dist]
	var max_d := 0.01
	var widths := [0.026, 0.018, 0.013, 0.01]
	while not stack.is_empty():
		var h: Array = stack.pop_back()
		var p: Vector2 = h[0]
		var dir: Vector2 = h[1]
		var life: float = h[2]
		var depth: int = h[3]
		var dist: float = h[4]
		var to_hub := (hub - p).normalized()
		dir = dir.rotated(rng.randf_range(-0.45, 0.45)).lerp(to_hub, 0.05).normalized()
		var step := rng.randf_range(0.13, 0.2)
		var q := p + dir * step
		var w := _bary(q)
		if w.r < 0.02 or w.g < 0.02 or w.b < 0.02:
			dots.append([p, rng.randf_range(0.02, 0.035), dist])
			continue
		# thinner toward the tip
		segs.append([p, q, widths[mini(depth, 3)] * clampf(0.55 + 0.45 * life, 0.55, 1.0), dist, dist + step, h[5]])
		max_d = maxf(max_d, dist + step)
		life -= step
		if life <= 0.0:
			dots.append([q, rng.randf_range(0.03, 0.05), dist + step])
			continue
		if depth < 3 and rng.randf() < 0.35:
			var side := 1.0 if rng.randf() < 0.5 else -1.0
			stack.append([q, dir.rotated(side * rng.randf_range(0.5, 0.9)), life * 0.6, depth + 1, dist + step, h[5]])
			if rng.randf() < 0.5:
				dots.append([q, rng.randf_range(0.02, 0.03), dist + step])
		stack.append([q, dir, life, depth, dist + step, h[5]])
	for sg in segs:
		var o0: float = 0.12 + 0.88 * sg[3] / max_d
		var o1: float = 0.12 + 0.88 * sg[4] / max_d
		_thread(st, sg[0], sg[1], hub, 0.0, sg[2], 0.85, o0, o1, 1, sg[5])
	for d in dots:
		_bead(st, d[0], hub, d[1], 0.12 + 0.88 * float(d[2]) / max_d)
	_paths.sort_custom(func(x, y): return x[0] < y[0])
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
func _thread(st: SurfaceTool, a: Vector2, b: Vector2, hub: Vector2, sag: float, width: float, bright: float,
		o0: float, o1: float, segs: int = 6, strand: int = -1) -> void:
	_paths.append([o0, o1, a, b, strand])
	var mid := (a + b) * 0.5
	var pts: Array[Vector2] = []
	for k in segs + 1:
		var u := float(k) / segs
		var p := a.lerp(b, u)
		pts.append(p + (hub - mid) * sag * 4.0 * u * (1.0 - u))
	for k in segs:
		var d := (pts[k + 1] - pts[k]).normalized()
		var p0 := pts[k] - d * width * 0.8          # overlapping a little, so the joints don't show gaps
		var p1 := pts[k + 1] + d * width * 0.8
		var nrm := Vector2(-d.y, d.x) * width
		var q := [p0 - nrm, p0 + nrm, p1 + nrm, p1 - nrm]
		var uv := [Vector2(0, 0), Vector2(0, 1), Vector2(0, 1), Vector2(0, 0)]
		var ords := [lerpf(o0, o1, float(k) / segs), lerpf(o0, o1, float(k) / segs),
				lerpf(o0, o1, float(k + 1) / segs), lerpf(o0, o1, float(k + 1) / segs)]
		for idx in [0, 1, 2, 0, 2, 3]:
			var v: Vector2 = q[idx]
			var c := _bary(v)
			c.a = ords[idx]
			st.set_color(Color(1, 1, 1, bright))
			st.set_uv(uv[idx])
			st.set_uv2(Vector2(_billow(v, hub), 0.0))
			st.set_custom(0, c)
			st.add_vertex(Vector3(v.x, v.y, 0.0))


## A dew bead: a small bright diamond on a thread.
func _bead(st: SurfaceTool, c: Vector2, hub: Vector2, r: float, o: float) -> void:
	# a round glowing nodule: a fan, bright in the middle (UV.y 0.5) and soft at the rim (UV.y 0)
	for k in 8:
		var a0 := c + Vector2.from_angle(TAU * k / 8.0) * r
		var a1 := c + Vector2.from_angle(TAU * (k + 1) / 8.0) * r
		for pair in [[c, 0.5], [a0, 0.0], [a1, 0.0]]:
			var v: Vector2 = pair[0]
			var w := _bary(v)
			w.a = o
			st.set_color(Color(1, 1, 1, 1.0))
			st.set_uv(Vector2(0, pair[1]))
			st.set_uv2(Vector2(_billow(c, hub), 1.0))
			st.set_custom(0, w)
			st.add_vertex(Vector3(v.x, v.y, 0.0))


func _face(dir: Vector3) -> void:
	if dir.length() < 0.01:
		return
	var f := dir.normalized()
	var up := Vector3.UP if absf(f.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var s := scale
	global_transform.basis = Basis.looking_at(f, up)
	scale = s


## Where the puffer's model faces (flat), else toward you.
func _model_forward() -> Vector3:
	var m = _owner.get("model") if _owner else null
	if m and is_instance_valid(m) and m.get("_model"):
		var z: Vector3 = (m.get("_model") as Node3D).global_basis.z
		z.y = 0.0
		if z.length() > 0.01:
			return z.normalized()
	var to := (_aim() - global_position) if _owner == null else (_aim() - _owner.global_position)
	to.y = 0.0
	return to.normalized() if to.length() > 0.01 else Vector3.FORWARD


## While it is spun: in front of the puffer's face, turning with it.
func _place_held() -> void:
	_fwd = _model_forward()
	global_position = _owner.global_position + Vector3.UP * HOLD_UP * _big + _fwd * HOLD_AHEAD * _big
	_face(_fwd)


func _find_spinners() -> void:
	var m = _owner.get("model")
	if m == null or not is_instance_valid(m) or m.get("_model") == null:
		return
	var sks := (m.get("_model") as Node).find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return
	_skel = sks[0]
	_mouth_bone = _skel.find_bone("Mouth")
	for pair in SPINNERS:
		var a := _skel.find_bone(pair[0])
		var b := _skel.find_bone(pair[1])
		if a >= 0 and b >= 0:
			_tip_bones.append([a, b])


## A spinning tentacle's tip in the world (past its last joint, along the last segment).
func _tip(i: int) -> Vector3:
	var pair: Array = _tip_bones[i]
	var a := _skel.global_transform * _skel.get_bone_global_pose(pair[0]).origin
	var b := _skel.global_transform * _skel.get_bone_global_pose(pair[1]).origin
	return b + (b - a) * 0.85


## Where tentacle j is laying the net now (rest frame), from `_grow`: on the rim cords first, then the growing tip
## of one of its hyphae (even ones for the first tentacle, odd for the second). Null when it has nothing to lay.
func _laying_at(j: int):
	for pth in _paths:
		if pth[0] <= _grow and _grow <= pth[1] and (pth[4] < 0 or int(pth[4]) % 2 == j):
			var u := clampf(inverse_lerp(pth[0], pth[1], _grow), 0.0, 1.0)
			return (pth[2] as Vector2).lerp(pth[3], u)
	return null


## A rest-frame point of the net where it is now (between the pods as they are).
func _net_point(v: Vector2) -> Vector3:
	var w := _bary(v)
	return w.r * _corners[0] + w.g * _corners[1] + w.b * _corners[2]


func _strand(i: int, a: Vector3, b: Vector3, alpha: float) -> void:
	var st := _strands[i]
	var d := b - a
	if alpha <= 0.01 or d.length() < 0.02:
		st.visible = false
		return
	st.visible = true
	var y := d.normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	st.global_transform = Transform3D(Basis(x, y * d.length(), x.cross(y)), (a + b) * 0.5)
	st.transparency = 1.0 - alpha


func _aim() -> Vector3:
	if _player == null or not is_instance_valid(_player):
		return global_position + velocity
	return _player.camera.global_position + Vector3.DOWN * CHEST_DROP


## Seconds until the net reaches `p` (99 while it is still being spun, or heading away).
## MeleeCombo._threat_soon reads it, and the strands draw taut by it.
func eta(_p: Node3D) -> float:
	if _done or _held or _park != Vector3.INF:
		return 99.0
	var to := _aim() - global_position
	var closing := velocity.dot(to.normalized())
	if closing <= 0.5:
		return 99.0
	return maxf(to.length() - PASS_DEPTH, 0.0) / closing


func _physics_process(delta: float) -> void:
	if _done:
		return
	if _held:
		if _owner == null or not is_instance_valid(_owner) or _owner.is_dead:
			_snap(false)
			return
		_place_held()
		return
	_t += delta
	if _park != Vector3.INF:
		_hang(delta)
		return
	var was := global_position
	if _t < LAUNCH_TIME:
		# just kicked: straight out, opening out to full size
		var k := _t / LAUNCH_TIME
		_spread = lerpf(HOLD_SPREAD * _big, 1.0, 1.0 - (1.0 - k) * (1.0 - k))
		_face(velocity)
	else:
		_spread = 1.0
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
	var hp: float = p.health_component.health
	if not Enemy.strike_player(p, damage, self, 2.0, ["dash"]) or dashing:
		cut_through.emit(p.camera.global_position + velocity.normalized() * 0.8)
		_snap(true)                   # dashed through: the counter is primed
	else:
		# caught (and not blocked or soaked): the net wraps you, held still then slowed (Player.ensnare)
		if p.health_component.health < hp:
			p.ensnare()
		_burst()


## The opal cracks every dash-through attack shows (DashVeil), across the net between its pods.
func _draw_cracks(at: Vector3, e: float) -> void:
	var m := _cracks.mesh as ImmediateMesh
	m.clear_surfaces()
	if e > DashVeil.CRACK_FROM:
		return
	DashVeil.follow(_crack_mat, at.x, e)
	m.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _crack_mat)
	for c in _corners:
		m.surface_set_uv(Vector2(c.x, (c.y - at.y + 1.25) / DashVeil.TALL))      # (they spread from 1.25 m up: your chest)
		m.surface_add_vertex(c)
	m.surface_end()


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
	if _player:
		var at := to_local(_aim())
		_web_mat.set_shader_parameter("you", Vector2(at.x, at.y))
		_web_mat.set_shader_parameter("near", smoothstep(DashVeil.CRACK_FROM, DashVeil.CRACK_BY, e))
		_draw_cracks(at, e)
	if _held:
		_process_held()
	else:
		# the pods swing about on their own, less as it pulls taut; the strands follow them
		_kick_flash = maxf(_kick_flash - _delta * 3.0, 0.0)
		var amp := (0.3 + 0.7 * _loose) * clampf(_t / 0.6, 0.0, 1.0)
		var tt := _t + 1.0
		for i in 3:
			var ph := float(i) * 2.1
			var off := Vector3(sin(tt * (1.7 + 0.4 * i) + ph) * SWING.x,
					sin(tt * (2.3 - 0.3 * i) + ph * 1.7) * SWING.y,
					sin(tt * (1.3 + 0.5 * i) + ph * 0.6) * SWING.z) * amp
			_corners[i] = CORNERS[i] * _spread + off
			_balls[i].position = _corners[i]
			_balls[i].rotation = Vector3(_t * 1.3 + i, _t * 0.9 + i * 2.0, 0.0)
			_balls[i].scale = Vector3.ONE * (1.0 + 0.1 * sin(_t * 12.0 + i * 2.0) + 0.2 * k)
		_web_mat.set_shader_parameter("glow", maxf(k, _kick_flash))
	_web_mat.set_shader_parameter("grow", _grow)
	_web_mat.set_shader_parameter("c0", _corners[0])
	_web_mat.set_shader_parameter("c1", _corners[1])
	_web_mat.set_shader_parameter("c2", _corners[2])
	_light.light_energy = (0.6 + 0.6 * k) * (0.3 + 0.7 * _grow)
	if not _held and randf() < _delta * 10.0:
		FX.puffs(get_parent(), to_global(_corners[randi() % 3]), COLOR, 1, 0.3, 0.07, 0.0, 0.4)


## Being spun: the pods leave the mouth one after another and float apart to their places, then the web grows
## between them from the frame inward-out, a thread running from each front tentacle's tip to the strand being laid.
func _process_held() -> void:
	var t := _spin_t
	_loose = 0.35
	_web_mat.set_shader_parameter("loose", _loose)
	_web_mat.set_shader_parameter("glow", 0.25 + 0.5 * clampf((t - SPIN_TO) / (KICK_AT - SPIN_TO), 0.0, 1.0))
	_web_mat.set_shader_parameter("sheen", 0.0)
	var mouth := to_local(_owner.global_position + Vector3.UP * MOUTH_UP + _fwd * 0.05)
	if _mouth_bone >= 0 and is_instance_valid(_skel):
		mouth = to_local(_skel.global_transform * _skel.get_bone_global_pose(_mouth_bone).origin)
	for i in 3:
		var since: float = t - SPIT_AT[i]
		var b := _balls[i]
		var home: Vector3 = CORNERS[i] * _spread + Vector3(sin(t * 2.1 + i * 2.0) * 0.05, sin(t * 2.7 + i) * 0.07, 0.0)
		if since < 0.0:
			b.visible = false
			_corners[i] = mouth
			_strand(i, to_global(mouth), to_global(mouth), 0.0)
			continue
		if not b.visible:
			b.visible = true
			FX.puffs(get_parent(), to_global(mouth), COLOR, 8, 1.5, 0.08, -1.0, 0.35)
		var k := clampf(since / FLY_TIME, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - k, 3.0)
		# out of the mouth, bobbing up a little on the way, easing into place
		var p := mouth.lerp(home, e) + Vector3(0.0, 0.25 * sin(PI * k), 0.0)
		_corners[i] = p
		b.position = p
		b.rotation = Vector3(t * 1.3 + i, t * 0.9 + i * 2.0, 0.0)
		b.scale = Vector3.ONE * lerpf(0.5, 1.0, e) * (1.0 + 0.08 * sin(t * 10.0 + i * 2.0))
		# a thread trails from the mouth to it while it flies, fading once it's in place
		_strand(i, to_global(mouth), to_global(p), clampf(1.0 - (since - FLY_TIME) / 0.3, 0.0, 1.0) * 0.8)
	_grow = clampf((t - SPIN_FROM) / (SPIN_TO - SPIN_FROM), 0.0, 1.0)
	# the spinning tentacles' threads to the strand being laid
	for j in 2:
		var at = _laying_at(j) if _grow > 0.0 and _grow < 1.0 else null
		if at != null and j < _tip_bones.size():
			_strand(3 + j, _tip(j), to_global(_net_point(at)), 0.9)
		else:
			_strand(3 + j, Vector3.ZERO, Vector3.ZERO, 0.0)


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
		FX.puffs(get_parent(), a, COLOR, 10 if dodged else 8, 3.0, 0.12, 0.0, 0.45)
		FX.puffs(get_parent(), (a + b) * 0.5, COLOR.lightened(0.3), 8 if dodged else 5, 2.5, 0.08, -2.0, 0.4)
	Sfx.play_at("web_snap", global_position)
	queue_free()


## It caught you: a small spore puff, no lingering cloud.
func _burst() -> void:
	if _done:
		return
	_done = true
	# puffs from the pods, not at its middle: that's your face, where big motes filled the screen
	for i in 3:
		FX.puffs(get_parent(), to_global(_corners[i]), COLOR, 8, 1.6, 0.12, -1.0, 0.7)
	Sfx.play_at("spore_puff", global_position)
	queue_free()
