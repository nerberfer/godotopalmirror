class_name RopeCoil
extends Node3D
## The grapple's rope wound round an enemy (Enemy.bind): three turns, drawn tight in 0.15 s, that fall away when it is free.
const TURNS := [-0.28, 0.02, 0.3]        # of its height, from its middle
const THICK := 0.035

var _enemy: Enemy
var _t := 0.0


static func wind(e: Enemy) -> void:
	var c := RopeCoil.new()
	c._enemy = e
	c.top_level = true
	e.add_child(c)


func _ready() -> void:
	# as wide as its biggest piece, near enough: the body it moves with is far slimmer than most models
	var r := _enemy.body_radius * 1.05
	for m: MeshInstance3D in _enemy.find_children("*", "MeshInstance3D", true, false):
		var size: Vector3 = (m.global_transform * m.get_aabb()).size
		if m.is_visible_in_tree() and size.y > 0.6 and size.z > 0.1:
			r = maxf(r, minf(minf(size.x, size.z) * 0.42, _enemy.body_radius * 1.5))
	var tall := (_enemy.center().y - _enemy.floor_point().y) * 2.0 if not _enemy.flying else _enemy.body_radius * 2.0
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = GrappleLine._rope_texture()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.uv1_scale = Vector3(40, 2, 1)
	mat.roughness = 0.85
	var chain = Game.equipped.get("chain")
	mat.albedo_color = GrappleLine.CHAIN_COLORS.get(chain.type if chain != null else "", GrappleLine.CHAIN_COLORS.rope)
	for k in TURNS.size():
		var m := TorusMesh.new()
		var wide := r * (0.82 if k == 2 else 1.0)          # (they narrow toward the top)
		m.inner_radius = wide
		m.outer_radius = wide + THICK * 2.0
		m.rings = 20
		m.ring_segments = 6
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = mat
		mi.position.y = tall * TURNS[k]
		mi.rotation = Vector3(0.16 * (1 if k % 2 else -1), k * 1.3, 0.1)
		add_child(mi)
	_process(0.0)


func _process(delta: float) -> void:
	_t += delta
	if not _enemy.bound():
		FX.debris(_enemy.get_parent(), _enemy.center(), Color(0.55, 0.44, 0.28), 8, 2.5)
		queue_free()
		return
	global_position = _enemy.center()
	scale = Vector3.ONE * lerpf(1.5, 1.0, smoothstep(0.0, 0.15, _t))
