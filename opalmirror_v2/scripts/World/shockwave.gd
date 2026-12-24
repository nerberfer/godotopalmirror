extends Node3D
## Expanding ring along the floor (Geodeback's Quake Stomp and shell phase). Drawn as the floor cracking and heaving up
## in its shell stone and crystal (GeodeRing LOW); the title screen's Sentry colours it as a plain band with its spikes.
## Hits the player once if the ring passes under them while they're on the ground.

## You jumped it in time (the Sporemother's ring leaves a spore on you).
signal cleared

const THICKNESS := 0.45
## Vertical reach, measured from the ring's floor to the player's feet: below FLOOR_BELOW the player is
## on a lower level (a ramp or stair drop is still in reach), above AIR_TOP they are on a higher one.
const FLOOR_BELOW := -1.2
const AIR_TOP := 2.5

var speed := 8.0
var max_radius := 9.0
var damage := 10.0
var source: Node3D = null
## Jumping over the ring is the dodge: being in the air from a jump as it passes avoids it and
## primes a counter (the jump can come a little earlier than for a strike: JUMP_WINDOW).
const JUMP_WINDOW := 0.8
var dodged_by: Array = ["jump"]
var arc := PI                      # only this far round each side of its +Z (the Sporemother's thorn wave; its `look` needs the same arc)
var _r := 0.3
## Drawn no smaller than this (a wind-up already showed it standing there, AbShellPhase).
var show_from := 0.0
var look: GeodeRing = null         # a wind-up can hand over the ring it was showing (set it before adding this to the tree)
var _hit := false
var _mesh: MeshInstance3D
var _torus: TorusMesh
var _mat: StandardMaterial3D
## Optional stone ring (use_shards): spikes of rock thrown up from the floor along the ring.
const SHARD_GAP := 0.4
const MAX_SHARDS := 96
var _shard_sets: Array[MultiMeshInstance3D] = []
var _rand: Array = []          # per slot: [angle jitter, height, outward tilt, spin]

func setup(origin: Vector3, spd: float, rng: float, dmg: float, src: Node3D) -> void:
	global_position = origin + Vector3.UP * 0.08
	speed = spd
	max_radius = rng
	damage = dmg
	source = src

func _ready() -> void:
	if look:
		look.reparent(self, false)
		look.position = Vector3.ZERO
	else:
		look = GeodeRing.new()
		look.setup(GeodeRing.Kind.LOW, max_radius, maxf(show_from, 0.5))
		add_child(look)
	look.show_at(maxf(_r, show_from))


## The plain band instead (set_color, use_shards).
func _make_band() -> void:
	if _mesh:
		return
	look.queue_free()
	look = null
	_torus = TorusMesh.new()
	_torus.rings = 48
	_torus.ring_segments = 6
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_color = Color(0.85, 0.7, 1.0, 0.85)
	_mat.emission_enabled = true
	_mat.emission = Color(0.7, 0.45, 1.0)
	_mat.emission_energy_multiplier = 1.5
	_torus.material = _mat
	_mesh = MeshInstance3D.new()
	_mesh.mesh = _torus
	_mesh.scale = Vector3(1, 0.35, 1)
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	_update_mesh()

func _physics_process(delta: float) -> void:
	_r += speed * delta
	if _r >= max_radius:
		queue_free()
		return
	if look:
		look.show_at(maxf(_r, show_from))
	else:
		_update_mesh()
		_update_shards()
		_mat.albedo_color.a = 0.85 * (1.0 - _r / max_radius)
	if _hit:
		return
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p == null or not p.alive:
		return
	var flat := Vector3(p.global_position.x - global_position.x, 0, p.global_position.z - global_position.z)
	if not _in_arc(flat):
		return
	var feet_height := (p.global_position.y - 1.0) - global_position.y
	if absf(flat.length() - _r) < THICKNESS + 0.35 and feet_height > FLOOR_BELOW:
		if feet_height < 0.45 and not _over_own_floor(p):
			_hit = true
			Enemy.strike_player(p, damage, self, 8.0, [])   # on the ground as it passes: no dodge
		elif feet_height < AIR_TOP:
			_hit = true                  # cleared it in the air: a counter if it was a jump just now
			if p.melee.try_dodge(dodged_by, JUMP_WINDOW):
				cleared.emit()

func _in_arc(off: Vector3) -> bool:
	return arc >= PI or absf(angle_difference(atan2(off.x, off.z), global_rotation.y)) <= arc


## Jumping on a lower step than the ring's: as high over your own floor as the jump has to be over the ring's.
func _over_own_floor(p: Player) -> bool:
	if p.is_on_floor():
		return false
	var feet := p.global_position + Vector3.DOWN * 0.95
	var q := PhysicsRayQueryParameters3D.create(feet, feet + Vector3.DOWN * 0.5, 1)
	return p.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _update_mesh() -> void:
	var r := maxf(_r, show_from)
	_torus.inner_radius = maxf(r - THICKNESS, 0.01)
	_torus.outer_radius = r + THICKNESS


## Recolour the ring (call after adding it to the tree).
func set_color(c: Color) -> void:
	_make_band()
	_mat.albedo_color = Color(c.r, c.g, c.b, 0.85)
	_mat.emission = c

func time_to_contact(player: Node3D) -> float:
	var offset := player.global_position - global_position
	var dist := Vector2(offset.x, offset.z).length() - THICKNESS - 0.35
	var feet_height := (player.global_position.y - 1.0) - global_position.y
	if feet_height <= FLOOR_BELOW or feet_height >= AIR_TOP:
		return 99.0                      # on another level: this ring never reaches them
	if _hit or not _in_arc(offset) or dist >= max_radius or dist + 2.0 * (THICKNESS + 0.35) < _r:
		return 99.0
	return maxf(0.0, dist - _r) / speed


## Show the ring as stone spikes (the mesh of `shard_scene`, base at its origin) bursting up out of the floor, over a
## thin glowing crack of `crack` colour. Call after adding it to the tree.
func use_shards(shard_scene: PackedScene, crack: Color) -> void:
	_make_band()
	var inst := shard_scene.instantiate()
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Outline.mesh_with_outline((mi as MeshInstance3D).mesh)   # the game's one outline, not the baked hull
		mm.instance_count = MAX_SHARDS
		mm.visible_instance_count = 0
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mmi)
		_shard_sets.append(mmi)
	inst.free()
	var rng := RandomNumberGenerator.new()
	for i in MAX_SHARDS:
		_rand.append([rng.randf_range(-0.35, 0.35), rng.randf_range(0.55, 1.25), rng.randf_range(0.2, 0.55), rng.randf() * TAU])
	# the floor glow becomes a thin crack under the spikes
	_mat.albedo_color = Color(crack.r, crack.g, crack.b, 0.7)
	_mat.emission = crack
	_mesh.scale = Vector3(1, 0.12, 1)
	_update_shards()


func _update_shards() -> void:
	if _shard_sets.is_empty():
		return
	var n := clampi(int(TAU * _r / SHARD_GAP), 8, MAX_SHARDS)
	var life := clampf(_r / max_radius, 0.0, 1.0)
	var grow := smoothstep(0.0, 0.12, life) * (1.0 - smoothstep(0.7, 1.0, life))   # burst up, then sink at the end
	for mmi in _shard_sets:
		mmi.multimesh.visible_instance_count = n
	for i in n:
		var rd: Array = _rand[i]
		var a: float = (float(i) + float(rd[0])) / n * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		var h: float = rd[1] * grow
		var b := Basis(Vector3.UP, rd[3])                                    # turn each spike its own way
		b = Basis(out.cross(Vector3.UP).normalized(), -float(rd[2])) * b     # and lean it outward
		b = b.scaled_local(Vector3(maxf(grow, 0.05), maxf(h, 0.02), maxf(grow, 0.05)))
		var xf := Transform3D(b, out * _r + Vector3.DOWN * 0.1)
		for mmi in _shard_sets:
			mmi.multimesh.set_instance_transform(i, xf)
