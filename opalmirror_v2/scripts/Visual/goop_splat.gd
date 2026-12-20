extends Node3D
class_name GoopSplat
## Blobs of blood and skin thrown out when the Toad Leaper's skin splits; they land as small drops and sink
## into the floor. The body itself melts down in place (EnemyModel "blood", Drayton, Dec 20 2026: it shouldn't
## disappear, it should malform and melt into the floor as goop). `puddle` adds a pool under it (unused there now).

const GRAVITY := 14.0
const BLOBS := 22
const SEEP_FROM := 1.0         # s after the pop the goop starts seeping away
const SEEP_TIME := 2.2         # s to sink out of sight
const BLOOD := Color(0.5, 0.04, 0.07)
const SKIN := Color(0.4, 0.46, 0.22)

var _floor := 0.0
var _t := 0.0
var _blobs: Array = []         # [mesh, velocity, landed, splat scale, floor y here (local)]
var _puddle: MeshInstance3D
var _puddle_r := 1.0

static func spawn(parent: Node, at: Vector3, floor_y: float, radius: float, blobs: int = BLOBS,
		puddle: bool = true) -> GoopSplat:
	var g := GoopSplat.new()
	parent.add_child(g)
	g.global_position = Vector3(at.x, floor_y, at.z)
	g._start(at.y - floor_y, radius, blobs, puddle)
	return g

func _material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.12
	m.metallic_specular = 0.9
	return m

func _start(height: float, radius: float, blobs: int, puddle: bool) -> void:
	_floor = global_position.y
	_puddle_r = radius
	var blood := _material(BLOOD)
	var skin := _material(SKIN)
	var dark := _material(BLOOD.darkened(0.35))
	_puddle = MeshInstance3D.new()
	var pm := SphereMesh.new()
	pm.radius = 1.0
	pm.height = 2.0
	pm.radial_segments = 18
	pm.rings = 6
	pm.material = dark
	_puddle.mesh = pm
	_puddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_puddle.scale = Vector3(0.05, 0.02, 0.05)
	_puddle.visible = puddle
	add_child(_puddle)
	for i in blobs:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		var r := randf_range(0.05, 0.13) if puddle else randf_range(0.035, 0.075)
		sm.radius = r
		sm.height = r * 2.0
		sm.radial_segments = 10
		sm.rings = 5
		sm.material = skin if i % 4 == 0 else blood
		mi.mesh = sm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		var a := TAU * float(i) / blobs + randf_range(-0.25, 0.25)
		var out := randf_range(1.5, 4.5)
		mi.position = Vector3(cos(a), 0.0, sin(a)) * radius * 0.3 + Vector3.UP * maxf(height, 0.3)
		var splat := Vector3(randf_range(1.6, 2.4), 0.22, randf_range(1.6, 2.4)) if puddle \
				else Vector3(randf_range(1.2, 1.5), 0.45, randf_range(1.2, 1.5))
		_blobs.append([mi, Vector3(cos(a) * out, randf_range(1.5, 4.0), sin(a) * out), false, splat, 0.0])

func _process(delta: float) -> void:
	_t += delta
	# the puddle spreads out under where it was
	var spread := clampf(_t / 0.35, 0.0, 1.0)
	spread = 1.0 - (1.0 - spread) * (1.0 - spread)
	var seep := clampf((_t - SEEP_FROM) / SEEP_TIME, 0.0, 1.0)
	_puddle.scale = Vector3(_puddle_r * (0.05 + 0.95 * spread) * (1.0 + 0.15 * seep), 0.06 * (1.0 - seep) + 0.005,
			_puddle_r * (0.05 + 0.95 * spread) * (1.0 + 0.15 * seep))
	_puddle.position.y = -0.03 - 0.05 * seep
	for b in _blobs:
		var mi: MeshInstance3D = b[0]
		if not b[2]:
			b[1].y -= GRAVITY * delta
			mi.position += b[1] * delta
			var v: Vector3 = b[1]
			var up := Vector3.RIGHT if absf(v.normalized().y) > 0.98 else Vector3.UP
			mi.basis = Basis.looking_at(v.normalized(), up).scaled_local(Vector3(0.7, 0.7, 1.0 + 0.15 * v.length()))   # drawn out in flight
			if mi.position.y <= b[4] + 0.02 and b[1].y < 0.0:
				# the real floor here: a step catches it, past a ledge it falls on (never left hanging in the air)
				var fy: float = b[4]
				var at := global_position + Vector3(mi.position.x, fy, mi.position.z)
				var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at + Vector3.DOWN * 4.0, 1)
				var hit := get_world_3d().direct_space_state.intersect_ray(q)
				if hit.is_empty():
					b[4] = fy - 50.0
					continue
				var y: float = hit.position.y - global_position.y
				if y < fy - 0.05:
					b[4] = y
					continue
				b[4] = y
				b[2] = true
				mi.position.y = y
				mi.basis = Basis.IDENTITY
				mi.scale = b[3]
			continue
		# splatted: flat on the floor, then sinking into it as it seeps away
		var r: float = (mi.mesh as SphereMesh).radius
		mi.scale.y = b[3].y * (1.0 - 0.8 * seep)
		mi.position.y = b[4] - r * mi.scale.y * 1.2 * seep
		mi.scale.x = b[3].x * (1.0 + 0.2 * seep)
		mi.scale.z = b[3].z * (1.0 + 0.2 * seep)
	if seep >= 1.0:
		queue_free()
