class_name KillBurst
extends Node3D
## The hit the glow promised (EnemyLooks.doomed, Drayton, Dec 24 2026: "i want the player to see the indicator and be
## excited to last hit"): the light round the enemy bursts outward, breaks into sparks, and they fly home to your weapon.
## No shake and nothing at the screen's edges: those mean you were hit.

const LIGHT := Color(0.90, 0.28, 0.22)
const HOT := Color(1.0, 0.72, 0.62)
const SPARKS := 10
const OUT := 0.16                  # s the sparks fly out
const HOME := 0.34                 # ...and back to you, each a little after the last
const BLOOM := 0.26                # s the burst of light lasts
static var _glow_tex: GradientTexture2D
static var _spark_tex: ImageTexture

var _p: Node3D
var _t := 0.0
var _r := 1.0
var _bloom: MeshInstance3D
var _bits: Array = []              # [mesh, way out, delay]


static func spawn(enemy: Enemy, player: Node3D) -> KillBurst:
	var b := KillBurst.new()
	b._p = player
	b._r = maxf(enemy.body_radius, enemy.body_height * 0.5)
	enemy.get_parent().add_child(b)
	b.global_position = enemy.center()
	b._make(enemy)
	Sfx.play_at("kill_finish", b.global_position)
	return b


func _make(enemy: Enemy) -> void:
	_bloom = _quad(_r * 3.0, LIGHT, _soft())
	add_child(_bloom)
	for i in SPARKS:
		var way := Vector3(randf_range(-1, 1), randf_range(-0.5, 1.0), randf_range(-1, 1)).normalized()
		var s := _quad(randf_range(0.05, 0.09), LIGHT if i % 3 == 0 else HOT, _spark())
		add_child(s)
		s.position = way * Vector3(enemy.body_radius, enemy.body_height * 0.4, enemy.body_radius) * 0.6
		_bits.append([s, s.position, way * randf_range(0.7, 1.3) * (0.5 + _r * 0.6), randf() * 0.12])


static func _soft() -> Texture2D:
	if _glow_tex == null:
		_glow_tex = GradientTexture2D.new()
		_glow_tex.width = 32
		_glow_tex.height = 32
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.5)
		_glow_tex.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
		g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.65), Color(1, 1, 1, 0)])
		_glow_tex.gradient = g
	return _glow_tex


## A hard little pixel diamond with a hot middle.
static func _spark() -> Texture2D:
	if _spark_tex == null:
		var img := Image.create(7, 7, false, Image.FORMAT_RGBA8)
		for x in 7:
			for y in 7:
				var d := absi(x - 3) + absi(y - 3)
				img.set_pixel(x, y, Color(1, 1, 1, 1.0 if d <= 1 else (0.7 if d == 2 else (0.25 if d == 3 else 0.0))))
		_spark_tex = ImageTexture.create_from_image(img)
	return _spark_tex


static func _quad(size: float, col: Color, tex: Texture2D) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.albedo_texture = tex
	m.albedo_color = col
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _process(delta: float) -> void:
	_t += delta
	var u := clampf(_t / BLOOM, 0.0, 1.0)
	_bloom.scale = Vector3.ONE * lerpf(0.7, 1.7, 1.0 - (1.0 - u) * (1.0 - u))
	_tint(_bloom, LIGHT.lerp(HOT, 1.0 - u), 0.25 * (1.0 - u))
	var busy := u < 1.0
	var cam := get_viewport().get_camera_3d()
	var hand := global_position
	if cam and is_instance_valid(_p):
		hand = cam.global_transform * Vector3(0.30, -0.26, -0.75)          # the weapon, low and right
	for b in _bits:
		var s: MeshInstance3D = b[0]
		var t: float = _t - OUT - b[3]
		if t >= HOME:
			s.visible = false
			continue
		busy = true
		var o := clampf((_t) / (OUT + b[3]), 0.0, 1.0)
		var far: Vector3 = global_position + b[1] + (b[2] as Vector3) * (1.0 - (1.0 - o) * (1.0 - o))
		var k := clampf(t / HOME, 0.0, 1.0)
		s.global_position = far.lerp(hand, k * k)
		s.scale = Vector3.ONE * lerpf(1.0, 0.22, k)
	if not busy:
		queue_free()


func _tint(mi: MeshInstance3D, col: Color, a: float) -> void:
	((mi.mesh as QuadMesh).material as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, a)
