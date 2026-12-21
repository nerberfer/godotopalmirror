extends Node3D
class_name ShellBurst
## The Elder Geodeback's shell-phase rings (AbShellPhase; Drayton, Dec 20 2026: more varied attacks in that stage,
## telegraphed so the string can be kept up). Each expands from the shell along the floor like the Stomp's ring, but
## asks for a different move:
##   HIGH  a halo of amethyst shards spinning out at head height (HIGH_Y, the Toad tongue's and Vine whip's line):
##         slide or crouch under it for the counter; standing you're cut.
##   WALL  a palisade of crystal spikes bursting up out of the floor, too tall to jump: dash through it for the
##         counter (`Enemy.strike_player(.., ["dash"])`).
## (The low ring, jump it, is a plain Shockwave.) One contact check as the ring passes you, like Shockwave.

enum Kind { HIGH, WALL }

const THICKNESS := 0.4
const HIGH_Y := 1.6               # the halo's line over the floor
const WALL_H := 2.4               # the spikes' height: no jump clears it
const FLOOR_BELOW := -1.2         # (Shockwave's levels: below this you're on a lower floor, above AIR_TOP a higher one)
const AIR_TOP := 3.0
const GAP := 0.5                  # m between shards or spikes round the ring
const MAX_PARTS := 96
const AMETHYST := Color(1.0, 0.45, 0.82)   # the Geodeback's magenta crystal

var kind := Kind.HIGH
var speed := 9.0
var max_radius := 11.0
var damage := 10.0
var source: Node3D = null
var _r := 0.3
var _hit := false
var _spin := 0.0
var _glow: MeshInstance3D
var _torus: TorusMesh
var _mat: StandardMaterial3D
var _parts: MultiMeshInstance3D
var _rand: Array = []


var _origin := Vector3.ZERO


## Call before adding it to the tree.
func setup(origin: Vector3, k: Kind, spd: float, rng: float, dmg: float, src: Node3D) -> void:
	_origin = origin
	kind = k
	speed = spd
	max_radius = rng
	damage = dmg
	source = src


func _ready() -> void:
	global_position = _origin + Vector3.UP * 0.05
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_color = Color(AMETHYST.r, AMETHYST.g, AMETHYST.b, 0.8)
	_torus = TorusMesh.new()
	_torus.rings = 48
	_torus.ring_segments = 6
	_torus.material = _mat
	_glow = MeshInstance3D.new()
	_glow.mesh = _torus
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# HIGH: a thin glowing band at head height (the line to duck); WALL: a crack along the floor under the spikes
	_glow.position.y = HIGH_Y if kind == Kind.HIGH else 0.0
	_glow.scale = Vector3(1, 0.25 if kind == Kind.HIGH else 0.1, 1)
	add_child(_glow)
	# the shards or spikes: crystal points, outlined like every enemy part
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.radial_segments = 6
	cone.rings = 1
	if kind == Kind.HIGH:
		cone.bottom_radius = 0.09
		cone.height = 0.7
	else:
		cone.bottom_radius = 0.2
		cone.height = 1.0
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.79, 0.23, 0.6)
	cmat.emission_enabled = true
	cmat.emission = AMETHYST
	cmat.emission_energy_multiplier = 0.9
	cmat.roughness = 0.3
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, cone.get_mesh_arrays())
	am.surface_set_material(0, cmat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Outline.mesh_with_outline(am)
	mm.instance_count = MAX_PARTS
	mm.visible_instance_count = 0
	_parts = MultiMeshInstance3D.new()
	_parts.multimesh = mm
	add_child(_parts)
	var rng := RandomNumberGenerator.new()
	for i in MAX_PARTS:
		_rand.append([rng.randf_range(-0.3, 0.3), rng.randf_range(0.7, 1.15), rng.randf_range(-0.25, 0.25), rng.randf() * TAU])
	_update()


func _physics_process(delta: float) -> void:
	_r += speed * delta
	_spin += delta * 5.0
	if _r >= max_radius:
		queue_free()
		return
	_update()
	if _hit:
		return
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p == null or not p.alive:
		return
	var flat := Vector3(p.global_position.x - global_position.x, 0, p.global_position.z - global_position.z)
	var feet := (p.global_position.y - 1.0) - global_position.y
	if absf(flat.length() - _r) >= THICKNESS + 0.35 or feet <= FLOOR_BELOW or feet >= AIR_TOP:
		return
	_hit = true
	if kind == Kind.WALL:
		if feet < WALL_H:
			Enemy.strike_player(p, damage, self, 8.0, ["dash"])     # dashed through it on time: a counter
		return
	var body := p.get_node("CollisionShape3D") as CollisionShape3D
	var half := (body.shape as CapsuleShape3D).height * 0.5
	var line := global_position.y + HIGH_Y
	if body.global_position.y + half < line - 0.05:
		p.melee.try_dodge(["slide"])                              # slid or crouched under it on time: a counter
	elif body.global_position.y - half > line + 0.1:
		pass                                                      # over it
	else:
		Enemy.strike_player(p, damage, self, 7.0, [])


func _update() -> void:
	_torus.inner_radius = maxf(_r - (0.12 if kind == Kind.HIGH else THICKNESS), 0.01)
	_torus.outer_radius = _r + (0.12 if kind == Kind.HIGH else THICKNESS)
	var life := clampf(_r / max_radius, 0.0, 1.0)
	_mat.albedo_color.a = 0.8 * (1.0 - life)
	var n := clampi(int(TAU * _r / GAP), 8, MAX_PARTS)
	var mm := _parts.multimesh
	mm.visible_instance_count = n
	for i in n:
		var rd: Array = _rand[i]
		var a: float = (float(i) + float(rd[0])) / n * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		var tangent := out.cross(Vector3.UP)
		var xf: Transform3D
		if kind == Kind.HIGH:
			# a shard lying along the ring, point first, spinning about its length, a little above or below the line
			var t := tangent.normalized()
			var b := Basis(Quaternion(Vector3.UP, t))                      # the cone's +y along the ring
			b = Basis(t, _spin + float(rd[3])) * b
			var s := 1.0 - smoothstep(0.75, 1.0, life)
			b = b.scaled_local(Vector3(s, s * float(rd[1]), s))
			xf = Transform3D(b, out * _r + Vector3.UP * (HIGH_Y + float(rd[2]) * 0.3))
		else:
			# a spike bursting up out of the floor, leaning out a little, then sinking at the end
			var grow := smoothstep(0.0, 0.08, life) * (1.0 - smoothstep(0.75, 1.0, life))
			var h: float = WALL_H * float(rd[1]) * grow
			var b := Basis(Vector3.UP, float(rd[3]))
			b = Basis(tangent.normalized(), -0.18 + float(rd[2]) * 0.4) * b
			b = b.scaled_local(Vector3(maxf(grow, 0.05), maxf(h, 0.02), maxf(grow, 0.05)))
			xf = Transform3D(b, out * _r + b.y * 0.5 + Vector3.DOWN * 0.05)
		mm.set_instance_transform(i, xf)


func time_to_contact(player: Node3D) -> float:
	var offset := player.global_position - global_position
	var dist := Vector2(offset.x, offset.z).length() - THICKNESS - 0.35
	var feet := (player.global_position.y - 1.0) - global_position.y
	if feet <= FLOOR_BELOW or feet >= AIR_TOP:
		return 99.0
	if _hit or dist >= max_radius or dist + 2.0 * (THICKNESS + 0.35) < _r:
		return 99.0
	return maxf(0.0, dist - _r) / speed
