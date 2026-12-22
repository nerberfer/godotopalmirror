extends MeshInstance3D
class_name SunTell
## The Scarab Sunroller's floor and air markers (AbSunPass): what its wind-up is about to do and so which move clears it.
##   LANE  the ram's path along the floor: step out of it (dash or slide)
##   BLADE a level bar at head height, as wide as the pass: get under it (slide)
##   RING  the ring lying where it will land, bands running out of it: jump
## Drawn by shaders/enemy/sun_tell.gdshader.

enum Kind { LANE, BLADE, RING }
const SHADER := preload("res://shaders/enemy/sun_tell.gdshader")
const LIFT := 0.06                # m off the floor
var kind := Kind.LANE
var _quad := QuadMesh.new()
var _mat := ShaderMaterial.new()


static func make(parent: Node, k: Kind) -> SunTell:
	var t := SunTell.new()
	t.kind = k
	t._mat.shader = SHADER
	t._mat.set_shader_parameter("kind", int(k))
	t._quad.material = t._mat
	t.mesh = t._quad
	t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(t)
	return t


func _size(s: Vector2) -> void:
	_quad.size = s
	_mat.set_shader_parameter("metres", s)


func heat(k: float) -> void:
	_mat.set_shader_parameter("k", clampf(k, 0.0, 1.0))


## LANE: from `a` toward `dir` (flat) for `length` m, `width` across.
func lane(a: Vector3, dir: Vector3, length: float, width: float) -> void:
	_size(Vector2(width, length))
	var side := dir.cross(Vector3.UP).normalized()
	global_transform = Transform3D(Basis(side, -dir, Vector3.UP), a + dir * length * 0.5 + Vector3.UP * LIFT)


## BLADE: centred on `at`, facing along `dir`, hanging `drop` m below its top edge.
func blade(at: Vector3, dir: Vector3, width: float, drop: float) -> void:
	_size(Vector2(width, drop))
	var side := Vector3.UP.cross(dir).normalized()
	global_transform = Transform3D(Basis(side, Vector3.UP, dir), at + Vector3.DOWN * drop * 0.5)


## RING: lying round `at`, drawn at radius `r`.
func ring(at: Vector3, r: float) -> void:
	_size(Vector2.ONE * r * 2.0 / 0.72)
	global_transform = Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), at + Vector3.UP * LIFT)
