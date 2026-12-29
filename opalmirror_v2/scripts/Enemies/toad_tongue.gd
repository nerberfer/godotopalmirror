extends MeshInstance3D
class_name ToadTongue
## A toad's tongue, drawn from its mouth to wherever the tip is: flat, tapering, a groove down its middle and a sticky bulb on the end
## (AbTongue, the Toad Leaper; AbGulp and AbBossLash, the Gulping Mossback, `thick` times as thick).
const SEG := 14                  # rings along it
const SIDES := 8
const COL := Color(0.84, 0.33, 0.4)
const TIP := Color(0.98, 0.58, 0.6)
const GROOVE := Color(0.58, 0.17, 0.26)
const EDGE := 0.02               # outline thickness, m

var thick := 1.0
static var _mat: StandardMaterial3D
static var _edge: StandardMaterial3D


func _init() -> void:
	mesh = ImmediateMesh.new()
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


func _ready() -> void:
	global_transform = Transform3D.IDENTITY


## From `root` to `tip`. `slack` 0..1: it sags and wobbles. `bow` m: how far its middle trails behind to its right (left if negative).
## `lie`: the floor's height, for a tongue that hangs out of the mouth and lies on it (NAN: none).
## `level`: it climbs to the tip's height close to the mouth and runs level from there, so it reads as one high line, not a ramp.
func stretch(root: Vector3, tip: Vector3, slack: float = 0.0, bow: float = 0.0, lie: float = NAN, level: bool = false) -> void:
	var im := mesh as ImmediateMesh
	im.clear_surfaces()
	var span := tip - root
	var total := span.length()
	visible = total >= 0.05
	if not visible:
		return
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.35
		_mat.emission_enabled = true
		_mat.emission = Color(0.4, 0.13, 0.17)       # it has to read as pink flesh in a dark room
		_edge = StandardMaterial3D.new()
		_edge.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_edge.albedo_color = Color(0.05, 0.02, 0.03)
		_edge.cull_mode = BaseMaterial3D.CULL_FRONT
	var fwd := span / total
	var side := fwd.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
	var up := side.cross(fwd).normalized()
	var now := Time.get_ticks_msec() * 0.001
	var pts: Array[Vector3] = []
	var rads: Array[float] = []
	for i in SEG + 1:
		var u := float(i) / SEG
		var arch := sin(PI * u)
		var p := root + span * u - up * arch * (0.05 + 0.3 * slack) * minf(total, 3.0) / 3.0 \
				+ side * sin(u * TAU * 1.5 + now * 30.0) * arch * 0.12 * slack
		p += side * arch * bow * minf(total, 6.0) / 6.0    # the middle trails the whip
		if level:
			var climb := 1.0 - minf(u * total / 2.6, 1.0)      # up to it within 2.6 m, easing off: no elbow
			p.y += (1.0 - climb * climb - u) * span.y
		# thick in the mouth, thin along its length, a sticky bulb on the end
		var r := lerpf(0.2, 0.11, smoothstep(0.0, 0.5, u))
		var bulb_from := 1.0 - minf(0.5 * thick / total, 0.5)
		if u > bulb_from:
			var b := (u - bulb_from) / (1.0 - bulb_from)
			r = lerpf(r, 0.25, sin(minf(b * 1.5, 1.0) * PI * 0.5)) * sqrt(maxf(1.0 - pow(maxf(b - 0.45, 0.0) / 0.55, 2.0), 0.0))
		if not is_nan(lie):
			# out over the jaw and down: it drops faster than it goes out, then runs along the floor
			p.y = maxf(lerpf(root.y, lie, smoothstep(0.15, 0.6, u)), lie + 0.8 * r * thick)
		pts.append(p)
		rads.append(r * thick)
	for pass_i in 2:
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat if pass_i == 0 else _edge)
		var grow := 0.0 if pass_i == 0 else EDGE
		for i in SEG:
			for k in SIDES:
				var quad := [[i, k], [i + 1, k + 1], [i + 1, k], [i, k], [i, k + 1], [i + 1, k + 1]]
				for c in quad:
					var j: int = c[0]
					var a := TAU * float(c[1] % SIDES) / SIDES
					var along := (pts[mini(j + 1, SEG)] - pts[maxi(j - 1, 0)]).normalized()
					var s := along.cross(Vector3.UP)
					s = s.normalized() if s.length() > 0.01 else side
					var n := s.cross(along).normalized()
					var rr := rads[j] + (grow if rads[j] > 0.001 else grow * 0.5)
					# a broad tongue: 1.25 across, 0.8 thick
					var off := s * cos(a) * rr * 1.25 + n * sin(a) * rr * 0.8
					var uu := float(j) / SEG
					var col := COL.lerp(TIP, smoothstep(0.55, 1.0, uu))
					if c[1] % SIDES == 2:
						col = col.lerp(GROOVE, 0.8 * (1.0 - smoothstep(0.7, 0.95, uu)))   # the groove down its middle
					elif sin(a) < -0.5:
						col = col.darkened(0.25)                                             # its underside
					im.surface_set_normal((s * cos(a) * 0.8 + n * sin(a) * 1.25).normalized())
					im.surface_set_color(col)
					im.surface_add_vertex(pts[j] + off)
		im.surface_end()
