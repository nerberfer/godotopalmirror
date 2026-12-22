extends MeshInstance3D
class_name HydraWall
## The curtain between the Thorn Hydra's two sweeping necks (AbHydra, blow X), from the low one on the floor to the high one
## over your head, so neither a jump nor a slide gets by: DashVeil's look, as every attack you dash through, in the
## hydra's leaf green and the pink of its maws.

const COLS := 26
const FROM := 0.1                # share of the necks nearest the mound that carries none of it
const DARK := Color(0.04, 0.13, 0.07)
const HOT := Color(0.95, 0.32, 0.42)
const FALL := 0.25

var _mat: ShaderMaterial = DashVeil.make(DARK, HOT)
var _im := ImmediateMesh.new()
var _falling := -1.0
var _you := 0.0
var _torn := -1.0


func _init() -> void:
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 30, 80))
	_mat.set_shader_parameter("along", DashVeil.SWEEPING)


static func _at(pts: PackedVector3Array, u: float) -> Vector3:
	var f := clampf(u, 0.0, 1.0) * (pts.size() - 1)
	var i := mini(int(f), pts.size() - 2)
	return pts[i].lerp(pts[i + 1], f - i)


## `grown`: how far it has climbed from the low neck to the high one. `eta`: seconds until it reaches you, who stand at `you`.
func draw_between(lo: PackedVector3Array, hi: PackedVector3Array, grown: float, eta: float, you: Vector3) -> void:
	if lo.size() < 2 or hi.size() < 2 or not is_inside_tree() or grown <= 0.0:
		return
	var from := lo[0]
	global_transform = Transform3D(Basis.IDENTITY, from)      # (drawn round here: its box is what the camera culls by)
	var near := INF
	var gone := 0.0
	var a := _at(lo, FROM) - Vector3.UP * 0.35
	var b := _at(hi, FROM)
	_im.clear_surfaces()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat)
	for c in COLS:
		var u := lerpf(FROM, 1.0, float(c + 1) / COLS)
		var a2 := _at(lo, u) - Vector3.UP * 0.35
		var b2 := _at(hi, u)
		var next := gone + ((a2 + b2) * 0.5).distance_to((a + b) * 0.5)
		var top := a.lerp(b, grown)
		var top2 := a2.lerp(b2, grown)
		for v: Array in [[a, gone, 0.0], [a2, next, 0.0], [top, gone, 1.0], [top, gone, 1.0], [a2, next, 0.0], [top2, next, 1.0]]:
			_im.surface_set_uv(Vector2(v[1], v[2]))
			_im.surface_add_vertex(v[0] - from)
		var off := ((a + b) * 0.5 - you) * Vector3(1, 0, 1)
		if off.length() < near:
			near = off.length()
			_you = gone
		a = a2
		b = b2
		gone = next
	_im.surface_end()
	DashVeil.follow(_mat, _you, eta)


## You dashed through it.
func tear() -> void:
	_torn = 0.0


## It is over: the curtain fades off the necks.
func fall() -> void:
	_falling = FALL


func _process(delta: float) -> void:
	if _torn >= 0.0:
		if _torn == 0.0:
			_mat.set_shader_parameter("torn_at", _you)
		_torn += delta
		_mat.set_shader_parameter("torn", clampf(_torn / DashVeil.TEAR, 0.05, 1.0))
	if _falling < 0.0:
		return
	_falling -= delta
	_mat.set_shader_parameter("solid", maxf(_falling / FALL, 0.0))
	if _falling <= 0.0:
		queue_free()
