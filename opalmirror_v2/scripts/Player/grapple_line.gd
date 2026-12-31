extends Node3D
class_name GrappleLine
## The grapple's rope and hook in the world. Player.draw()s it each frame.
## The rope is a round twisted tube from the launcher's eye to the hook: it trails with slack and a travelling
## ripple while the hook flies, then snaps taut with a quick twang when it bites. The hook is the 3D launcher's
## own docked hook (Viewmodel.hook_model), claws first; without the 3D arm it falls back to the old icon.

const CHAIN_COLORS := {"rope": Color(0.62, 0.5, 0.32), "iron": Color(0.42, 0.44, 0.5),
	"long": Color(0.3, 0.3, 0.36), "spring": Color(0.85, 0.68, 0.3)}
const RADIUS := 0.011          # rope thickness (m)
const SEGS := 28               # along the rope
const SIDES := 6               # round it
const TWIST_LEN := 0.035       # one twist of the strands (m)
const HOOK_SIZE := 3.5         # the flying hook, relative to the docked one (it reads at a distance)
const HOOK_NEAR := 1.0         # ... as it leaves the launcher (about the docked hook's size on screen)
const GROW := 2.0              # it grows to HOOK_SIZE over this many metres
const SLACK := 0.07            # sag while flying, x rope length (gone as the hook arrives)
const HANGMAN := Color(0.2, 0.17, 0.2)
const HANGMAN_LIGHT := Color(0.62, 0.78, 0.92)
const RIPPLE := 0.05           # travelling wave while flying (m)
const TWANG := 0.07            # the snap when the hook bites (m), dies over ~0.4 s
const RECALL := 0.16           # the hook reeling back into the launcher after a miss or a release (s)

var source: Node               # the Viewmodel: hook_model()
var bends: Array = []          # corners it lies round, from the hook on (Player._bends)
var _rope: MeshInstance3D
var _im: ImmediateMesh
var _mat: StandardMaterial3D
var _hook: Sprite3D
var _hook3d: Node3D            # pivot at the hook's eye, +Z toward the claws
var _hook3d_src: Node          # the docked hook it was copied from (another hook equipped = copy again)
var _hook_reach := 0.0         # eye to claw tips (m, at HOOK_SIZE)
var _hook_type := ""
var _state := ""
var _since := 0.0              # time in this state
var _time := 0.0
var _last_to := Vector3.ZERO    # where the hook was last drawn
var _back_t := -1.0             # time into the recall (-1: not recalling)
var _last_type := ""


func _ready() -> void:
	top_level = true
	_mat = StandardMaterial3D.new()
	_mat.albedo_texture = _rope_texture()
	_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_mat.roughness = 0.85
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.albedo_color = CHAIN_COLORS.rope
	_im = ImmediateMesh.new()
	_rope = MeshInstance3D.new()
	_rope.mesh = _im
	_rope.material_override = _mat
	_rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rope)
	_hook = Sprite3D.new()
	_hook.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hook.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_hook.pixel_size = 0.018
	_hook.shaded = false
	add_child(_hook)
	visible = false


## The colour of the chain you have on. Hangman's Rope is dark, with pale light running between its strands.
static func dress(mat: StandardMaterial3D) -> void:
	var ch = Game.equipped.get("chain")
	var hangman := Game.perk("hangman")
	mat.albedo_color = CHAIN_COLORS.get(ch.type if ch != null else "", CHAIN_COLORS.rope) if not hangman else HANGMAN
	mat.emission_enabled = hangman
	if hangman and mat.emission_texture == null:
		mat.emission_texture = _rope_texture(true)
		mat.emission = HANGMAN_LIGHT
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY


## Two strands twisted round each other: light and dark diagonal bands (white, tinted by albedo_color).
## `lit`: only the groove between them, for its light.
static func _rope_texture(lit := false) -> ImageTexture:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	for y in 8:
		for x in 8:
			var b := float((x + y) % 4)                 # diagonal bands, 4 px a strand
			var v: float = [1.0, 0.86, 0.66, 0.8][int(b)]
			if lit:
				v = 1.0 if int(b) == 2 else 0.0
			img.set_pixel(x, y, Color(v, v, v))
	return ImageTexture.create_from_image(img)


## state: Player._hook_state ("fly", "zip", "hold", "swing"); k: 0..1 how far the hook has flown.
func draw(from: Vector3, to: Vector3, hook_type: String, state := "zip", k := 1.0) -> void:
	if state != "back":
		_back_t = -1.0
		_last_to = to
		_last_type = hook_type
	var dt := get_process_delta_time()
	_time += dt
	if state != _state:
		_state = state
		_since = 0.0
	else:
		_since += dt
	_ensure_hook(hook_type)
	dress(_mat)
	var d: Vector3 = to - (bends[0][0] if not bends.is_empty() else from)
	var len := maxf(d.length(), 0.01)
	var dir := d / len
	var up := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
	# the hook: claws toward where it flies, its eye where the rope ends
	var rope_end := to
	if _hook3d:
		var back := minf(_hook_reach, len * 0.5) if state in ["zip", "hold", "swing"] else 0.0
		rope_end = to - dir * back
		_hook3d.global_position = rope_end
		if len > 0.05:
			var sz := lerpf(HOOK_NEAR, HOOK_SIZE, smoothstep(0.0, GROW, len))
			_hook3d.global_basis = Basis.looking_at(dir, up, true).scaled(Vector3.ONE * sz)
	else:
		_hook.global_position = to
	_build_rope(from, rope_end, state, k)


## The hook is free (missed, released, or the pull ended): reel it back to the launcher, then hide.
func retract(from: Vector3) -> void:
	if not visible:
		return
	if _back_t < 0.0:
		_back_t = 0.0
	_back_t += get_process_delta_time()
	var k := 1.0 - clampf(_back_t / RECALL, 0.0, 1.0)
	if k <= 0.0:
		visible = false
		_back_t = -1.0
		return
	draw(from, from.lerp(_last_to, k * k), _last_type, "back", k)


func _ensure_hook(hook_type: String) -> void:
	var hm: Array = source.hook_model() if source != null and source.has_method("hook_model") else []
	var want3d := not hm.is_empty()
	if _hook3d != null and (not want3d or hm[0] != _hook3d_src):
		_hook3d.queue_free()
		_hook3d = null
	if want3d and _hook3d == null:
		_hook3d_src = hm[0]
		var mi := (hm[0] as MeshInstance3D).duplicate() as MeshInstance3D
		preload("res://scripts/Player/weapon_looks.gd").strip(mi)
		mi.transform = Transform3D(Basis.IDENTITY, -(hm[1] as Vector3))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = true
		_hook3d = Node3D.new()
		_hook3d.add_child(mi)
		add_child(_hook3d)
		var box := mi.get_aabb()
		_hook_reach = maxf(box.end.z - (hm[1] as Vector3).z, 0.0) * HOOK_SIZE
	_hook.visible = _hook3d == null
	if _hook3d == null and hook_type != _hook_type:
		_hook_type = hook_type
		_hook.texture = load("res://assets/weapons/icons/hook_%s.png" % hook_type)


## The rope as a tube along a bent line: slack and a ripple while flying, a decaying twang once it bites.
func _build_rope(a: Vector3, end: Vector3, state: String, k: float) -> void:
	var b: Vector3 = bends[-1][0] if not bends.is_empty() else end
	var d := b - a
	var len := maxf(d.length(), 0.01)
	var dir := d / len
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.01:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized()
	var down := side.cross(dir).normalized()       # perpendicular to the rope, mostly downward
	if down.y > 0.0:
		down = -down
	var pts: Array[Vector3] = []
	for i in SEGS + 1:
		var t := float(i) / SEGS
		var bell := sin(PI * t)
		var off := Vector3.ZERO
		if state == "fly" or state == "back":
			var loose := 1.0 - k if state == "fly" else 0.6 * k
			off += down * len * SLACK * bell * loose
			off += side * RIPPLE * bell * loose * sin(t * len * 2.2 - _time * 22.0)
		else:
			var tw := TWANG * exp(-8.0 * _since) * sin(_since * 48.0)
			off += (down * 0.7 + side * 0.5) * tw * bell
		pts.append(a + d * t + off)
	for i in range(bends.size() - 2, -1, -1):
		pts.append(bends[i][0])
	if not bends.is_empty():
		pts.append(end)
	var last := pts.size() - 1
	_im.clear_surfaces()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	var along := 0.0
	for i in pts.size():
		var p: Vector3 = pts[i]
		var tang: Vector3 = (pts[mini(i + 1, last)] - pts[maxi(i - 1, 0)]).normalized()
		var n1 := tang.cross(side if absf(tang.dot(side)) < 0.95 else Vector3.UP).normalized()
		var n2 := tang.cross(n1).normalized()
		if i > 0:
			along += pts[i].distance_to(pts[i - 1])
		var ring: Array = []
		for j in SIDES + 1:
			var ang := TAU * j / SIDES
			var nrm := n1 * cos(ang) + n2 * sin(ang)
			ring.append([p + nrm * RADIUS, nrm, Vector2(float(j) / SIDES, along / TWIST_LEN)])
		rings.append(ring)
	for i in last:
		for j in SIDES:
			var q := [rings[i][j], rings[i][j + 1], rings[i + 1][j + 1], rings[i + 1][j]]
			for idx in [0, 1, 2, 0, 2, 3]:
				_im.surface_set_normal(q[idx][1])
				_im.surface_set_uv(q[idx][2])
				_im.surface_add_vertex(q[idx][0])
	_im.surface_end()
