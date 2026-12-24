extends Node3D
class_name GolemCollapse
## The Opalbusters' end (EnemyModel.death_end "collapse"; Drayton, Dec 24 2026: "the death animation definitely needs some
## work"; before, the body lay there and burst into shrinking chunks): what held him together is gone, so he comes apart
## boulder by boulder. Each stone he is built of (STONES, as opalbuster_body.BOULDERS has them) falls, knocks on the floor,
## tips over and lies; his crystals fly out and shatter where they land; his head falls last, and its eyes are the last light
## to go. Then the heap crumbles to dust. Bodies here are simple: a ball's inertia, their own lowest corner on the floor.
## The stones are cut out of the skinned mesh once per model, on a worker thread when the first one appears (prepare).

const REST := 0.55                # s the heap lies before it crumbles
const CRUMBLE := 0.5              # the stones go one after another over this long
const PIECE := 0.32               # each of them
const SETTLE := 1.15              # s after the break by which they lie
const HEAD_LATE := 0.16           # his head hangs a moment longer
const FADE := 0.9                 # his light dying in the stones
const GRAVITY := 17.0
const BOUNCE := 0.22
const RUB := 0.55                 # friction
const CORNERS := 20               # points of a stone that can touch the floor
const THUDS := 6                  # sounds, at most
const PINK := Color(1.0, 0.45, 0.72)
## His stones in the model's own space (metres): bone -> [centre, half sizes]. opalbuster_body.py's BOULDERS and GEODES,
## without the toes and the small stones that go with a big one.
const STONES := {
	"Hips": [[Vector3(-0.12, 1.47, 0.03), Vector3(0.37, 0.24, 0.32)]],
	"Torso": [[Vector3(-0.05, 1.8, 0.0), Vector3(0.36, 0.13, 0.36)], [Vector3(0.6, 2.05, 0.16), Vector3(0.32, 0.32, 0.29)],
			[Vector3(0.3, 2.6, -0.36), Vector3(0.5, 0.36, 0.5)], [Vector3(0.0, 2.3, -0.48), Vector3(0.36, 0.42, 0.26)],
			[Vector3(0.68, 2.28, -0.46), Vector3(0.34, 0.42, 0.26)], [Vector3(0.38, 2.74, 0.08), Vector3(0.42, 0.13, 0.2)],
			[Vector3(-0.05, 2.17, 0.14), Vector3(0.44, 0.38, 0.36)]],
	"ShoulderL": [[Vector3(1.06, 2.42, 0.1), Vector3(0.4, 0.44, 0.44)], [Vector3(1.08, 1.95, 0.27), Vector3(0.2, 0.22, 0.24)]],
	"ShoulderR": [[Vector3(-0.6, 2.48, 0.1), Vector3(0.48, 0.47, 0.47)], [Vector3(-0.7, 2.06, 0.28), Vector3(0.21, 0.2, 0.24)]],
	"ForeR": [[Vector3(-0.97, 1.42, 0.38), Vector3(0.32, 0.32, 0.31)], [Vector3(-1.13, 0.79, 0.42), Vector3(0.4, 0.33, 0.41)]],
	"ForeL": [[Vector3(1.12, 1.24, 0.38), Vector3(0.31, 0.27, 0.3)], [Vector3(1.27, 0.7, 0.42), Vector3(0.41, 0.3, 0.4)]],
}


class Piece:
	var node: Node3D
	var v := Vector3.ZERO
	var w := Vector3.ZERO
	var r := 0.3                   # its size
	var points: PackedVector3Array  # its corners, about its middle, unturned
	var kind := 0                  # 0 a stone, 1 crystals, 2 his head
	var wait := 0.0
	var floor_y := 0.0
	var look := 0.0                # s until it looks for the floor under it again
	var touched := false
	var gone := -1.0               # s into crumbling
	var at := 0.0                  # when it starts to


static var _cuts := {}             # source mesh -> [task id, [[mesh, bone, middle, corners, size]...]]

var _pieces: Array[Piece] = []
var _mats: Array = []              # EnemyModel._mats
var _dust := Color.WHITE
var _t := 0.0
var _k := 1.0                      # the model's scale
var _light: OmniLight3D
var _thuds := 0


## Starts cutting this model's body up, if nobody has.
static func prepare(model: Node) -> void:
	var body := _body(model)
	if body == null or _cuts.has(body.mesh):
		return
	var surfaces: Array = []
	for s in body.mesh.get_surface_count():
		var a := body.mesh.surface_get_arrays(s)
		if a[Mesh.ARRAY_TEX_UV] != null:                # (without: the outline hull baked into the .glb)
			surfaces.append([a, s])
	var binds: Array[String] = []
	var skel := body.get_node(body.skeleton) as Skeleton3D
	for b in body.skin.get_bind_count():
		var n := String(body.skin.get_bind_name(b))
		binds.append(n if n != "" else skel.get_bone_name(body.skin.get_bind_bone(b)))
	var out: Array = []
	_cuts[body.mesh] = [WorkerThreadPool.add_task(_cut.bind(surfaces, binds, out)), out]


static func _body(model: Node) -> MeshInstance3D:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).skin != null and mi.name != Outline.NODE_NAME:
			return mi
	return null


## (worker thread) Each triangle goes to its bone's nearest stone.
static func _cut(surfaces: Array, binds: Array[String], out: Array) -> void:
	for sf in surfaces:
		var a: Array = sf[0]
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var per := bones.size() / v.size()
		var main := PackedInt32Array()                   # the bone each corner mostly follows
		main.resize(v.size())
		for i in v.size():
			var best := i * per
			for k in range(i * per + 1, i * per + per):
				if weights[k] > weights[best]:
					best = k
			main[i] = bones[best]
		var parts := {}                                  # Vector2i(bone, stone) -> its corners' indices
		for t in range(0, idx.size() - 2, 3):
			var b := main[idx[t]]
			var key := Vector2i(b, 0)
			var stones: Array = STONES.get(binds[b], [])
			if stones.size() > 1:
				var c := (v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0
				var near := INF
				for i in stones.size():
					var d: float = ((c - stones[i][0]) / stones[i][1]).length()
					if d < near:
						near = d
						key.y = i
			if not parts.has(key):
				parts[key] = []
			parts[key].append_array([idx[t], idx[t + 1], idx[t + 2]])
		for key: Vector2i in parts:
			if parts[key].size() < 60:
				continue
			var box := AABB(v[parts[key][0]], Vector3.ZERO)
			for i in parts[key]:
				box = box.expand(v[i])
			var mid := box.get_center()
			var seen := {}
			var pv := PackedVector3Array()
			var pn := PackedVector3Array()
			var pu := PackedVector2Array()
			var pi := PackedInt32Array()
			for i in parts[key]:
				if not seen.has(i):
					seen[i] = pv.size()
					pv.append(v[i] - mid)
					pn.append(n[i])
					pu.append(uv[i])
				pi.append(seen[i])
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = pv
			arr[Mesh.ARRAY_NORMAL] = pn
			arr[Mesh.ARRAY_TEX_UV] = pu
			arr[Mesh.ARRAY_INDEX] = pi
			out.append([arr, key.x, mid, _corners(pv), box.size.length() * 0.29, sf[1]])


## The points furthest out, all ways round.
static func _corners(pv: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in CORNERS:
		var y := 1.0 - 2.0 * (i + 0.5) / CORNERS
		var dir := Vector3(cos(i * 2.39996) * sqrt(1.0 - y * y), y, sin(i * 2.39996) * sqrt(1.0 - y * y))
		var best := pv[0]
		for p in pv:
			if p.dot(dir) > best.dot(dir):
				best = p
		if not out.has(best):
			out.append(best)
	return out


## Takes `em`'s body apart where it stands. `blow`: the speed it is thrown at.
static func begin(em: EnemyModel, blow: Vector3) -> GolemCollapse:
	var c := GolemCollapse.new()
	em.get_parent().add_child(c)
	c._dust = em.death_dust
	c._mats = em._mats
	c._make(em, blow)
	return c


func _make(em: EnemyModel, blow: Vector3) -> void:
	var body := _body(em._model)
	var heart := em.global_position + Vector3.UP
	var skel: Skeleton3D = body.get_node(body.skeleton) if body else null
	if skel:
		_k = skel.global_basis.get_scale().x
		heart = _bone_at(skel, body.skin, _bind(skel, body.skin, "Torso")) * Vector3(0.1, 2.1, 0.0)
		prepare(em._model)
		var cut: Array = _cuts[body.mesh]
		if cut[0] >= 0:
			WorkerThreadPool.wait_for_task_completion(cut[0])
			cut[0] = -1
			for c in cut[1]:                               # (meshes are made here, not on the thread)
				var mesh := ArrayMesh.new()
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, c[0])
				c[0] = mesh
		for c in cut[1]:
			var mat := body.get_active_material(c[5]) as BaseMaterial3D
			if mat:
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED   # the stones are hollow: their insides show too
				mat.next_pass = null
			var mi := MeshInstance3D.new()
			mi.mesh = c[0]
			mi.material_override = mat
			mi.layers = body.layers
			var at: Transform3D = _bone_at(skel, body.skin, c[1])
			_add(mi, Transform3D(at.basis, at * (c[2] as Vector3)), Transform3D.IDENTITY, c[3], c[4], 0)
	# his crystals, a cluster each, and his head with all that is on it
	var head := em.part("Head")
	var on_head: Array[Transform3D] = []
	var head_box := AABB()
	var head_parts: Array[MeshInstance3D] = []
	for n in em.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		if m.skin != null or m.name == Outline.NODE_NAME or String(m.name).begins_with(EnemyLooks.EXPOSED_NAME) or not m.is_visible_in_tree() or m.global_basis.get_scale().x < 0.05 * _k:
			continue
		var top: Node = m
		while top != null and top != em and top != head:
			top = top.get_parent()
		if head != null and top == head:
			var rel := head.global_transform.affine_inverse() * m.global_transform
			head_box = rel * m.get_aabb() if head_parts.is_empty() else head_box.merge(rel * m.get_aabb())
			on_head.append(rel)
			head_parts.append(m)
			continue
		var box := m.get_aabb()
		var mid := box.get_center()
		_add(_copy(m), Transform3D(m.global_basis, m.global_transform * mid), Transform3D(Basis.IDENTITY, -mid), _box_points(box),
				box.size.length() * 0.29, 1)
	if not head_parts.is_empty():
		var mid := head_box.get_center()
		var hold := Node3D.new()
		for i in head_parts.size():
			var mi := _copy(head_parts[i])
			mi.transform = on_head[i]
			hold.add_child(mi)
		var solid := AABB(mid - head_box.size * 0.36, head_box.size * 0.72)          # (its horns' box is mostly air)
		_add(hold, Transform3D(head.global_basis, head.global_transform * mid), Transform3D(Basis.IDENTITY, -mid), _box_points(solid),
				solid.size.length() * 0.29, 2)
	_burst(heart, blow)


static func _bind(skel: Skeleton3D, skin: Skin, bone: String) -> int:
	for b in skin.get_bind_count():
		if String(skin.get_bind_name(b)) == bone or skin.get_bind_bone(b) == skel.find_bone(bone):
			return b
	return 0


## Where bind `b`'s bone has carried the body it holds (the model's own space to the world).
static func _bone_at(skel: Skeleton3D, skin: Skin, b: int) -> Transform3D:
	var bone := skel.find_bone(skin.get_bind_name(b)) if String(skin.get_bind_name(b)) != "" else skin.get_bind_bone(b)
	return skel.global_transform * skel.get_bone_global_pose(bone) * skin.get_bind_pose(b)


static func _copy(m: MeshInstance3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m.mesh
	mi.material_override = m.material_override
	mi.layers = m.layers
	for s in m.mesh.get_surface_count():
		mi.set_surface_override_material(s, m.get_surface_override_material(s))
	return mi


static func _box_points(b: AABB) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 8:
		out.append((b.get_endpoint(i) - b.get_center()) * 0.86)
	return out


func _add(what: Node3D, at: Transform3D, inside: Transform3D, points: PackedVector3Array, r: float, kind: int) -> void:
	var p := Piece.new()
	var size := at.basis.get_scale()
	p.node = Node3D.new()
	add_child(p.node)
	p.node.global_transform = Transform3D(at.basis.orthonormalized(), at.origin)
	what.transform = Transform3D(Basis.from_scale(size), Vector3.ZERO) * inside * what.transform
	p.node.add_child(what)
	for q in points:
		p.points.append(q * size)
	p.r = maxf(r * size.x, 0.08)
	p.kind = kind
	p.floor_y = at.origin.y - 50.0
	_pieces.append(p)


## What was in him goes: a flash, and everything pushed out from his heart.
func _burst(heart: Vector3, blow: Vector3) -> void:
	for p in _pieces:
		var out := p.node.global_position - heart
		var far := out.length()
		out = out.normalized() if far > 0.05 else Vector3.UP
		out.y = maxf(out.y, 0.0) * 0.8
		var push := (3.4 if p.kind == 1 else 1.7) * randf_range(0.75, 1.25)
		p.v = out * push + Vector3.UP * (randf_range(1.4, 2.6) if p.kind == 1 else randf_range(0.2, 1.1)) + blow * randf_range(0.7, 1.15)
		p.w = Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)) * (6.0 if p.kind == 1 else 2.6)
		if p.kind == 2:
			p.wait = HEAD_LATE
			p.v = blow * 0.8 + Vector3.UP * 0.4
			p.w = Vector3(randf_range(-1.5, 1.5), randf_range(-1, 1), randf_range(-1.5, 1.5))
		p.at = SETTLE + REST + CRUMBLE * randf() + (0.12 if p.kind == 2 else 0.0)
	var lvl := get_parent()
	FX.burst(lvl, heart, PINK.lightened(0.35), 30, 8.0 * _k, 0.13, -3.0, 0.45)
	FX.debris(lvl, heart, PINK, 22, 5.0 * _k, 0.09, -11.0, 0.8)
	FX.puffs(lvl, heart, _dust, 14, 2.4 * _k, 0.24, -0.8, 1.0)
	_light = OmniLight3D.new()
	_light.light_color = PINK
	_light.light_energy = 7.0
	_light.omni_range = 7.0 * _k
	add_child(_light)
	_light.global_position = heart
	Sfx.play_at("ward_shatter", heart, 3.0, 0.5)
	Sfx.play_at("crumble_block", heart, 0.0, 0.75)
	var pl := get_tree().get_first_node_in_group("Player") as Player
	if pl and pl.alive and pl.global_position.distance_to(heart) < 9.0:
		pl.add_shake(0.35)


func _physics_process(delta: float) -> void:
	_t += delta
	if is_instance_valid(_light):
		_light.light_energy = 7.0 * maxf(1.0 - _t / 0.5, 0.0)
		if _t > 0.5:
			_light.queue_free()
			_light = null
	# his light dies in the stones: a flare, then a flicker down to nothing (the eyes hold on longest: a while after all else)
	for e in _mats:
		if e[3]:
			var late := 1.8 if String((e[0] as Material).resource_name).contains("eye") else 1.0
			var g := clampf(_t / (FADE * late), 0.0, 1.0)
			(e[0] as BaseMaterial3D).emission_energy_multiplier = float(e[2]) * lerpf(3.2, 0.0, 1.0 - (1.0 - g) * (1.0 - g)) \
					* (0.8 + 0.2 * sin(_t * 51.0))
	var left := 0
	for p in _pieces:
		if p.node == null:
			continue
		left += 1
		if _t < p.wait:
			continue
		if _t >= p.at:
			_go(p, delta)
		if p.node != null and (_t < SETTLE + 0.5 or p.node.global_position.y > p.floor_y + p.r * 2.0):
			_fall(p, delta)
	if left == 0:
		queue_free()


func _fall(p: Piece, delta: float) -> void:
	var pos := p.node.global_position
	var space := get_world_3d().direct_space_state
	p.look -= delta
	if p.look <= 0.0:                                            # the floor under it
		p.look = 0.1
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * p.r, pos + Vector3.DOWN * 12.0, 1)
		var hit := space.intersect_ray(q)
		p.floor_y = hit.position.y if not hit.is_empty() and hit.normal.y > 0.5 else pos.y - 50.0
	var flat := p.v.slide(Vector3.UP)
	if flat.length() > 0.4:                                      # and the walls round it
		var q := PhysicsRayQueryParameters3D.create(pos, pos + flat * delta + flat.normalized() * p.r * 0.7, 1)
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and absf(hit.normal.y) < 0.5:
			p.v = p.v.bounce(hit.normal) * 0.35
	p.v.y -= GRAVITY * delta
	pos += p.v * delta
	var b := p.node.global_basis
	if p.w.length() > 0.01:
		b = Basis(p.w.normalized(), p.w.length() * delta) * b
	# its lowest corner meets the floor: it stops there, and tips over it
	var low := Vector3.ZERO
	for c in p.points:
		var r := b * c
		if r.y < low.y:
			low = r
	if pos.y + low.y < p.floor_y:
		pos.y = minf(p.floor_y - low.y, pos.y + 4.0 * delta + 0.05)
		var at := p.v + p.w.cross(low)
		if at.y < 0.0:
			var fell := -at.y
			if not p.touched:
				p.touched = true
				_land(p, pos + low, fell)
				if p.node == null:
					return
			var inertia := 0.4 * p.r * p.r
			var push := (1.0 + (BOUNCE if fell > 1.2 else 0.0)) * fell / (1.0 + low.cross(Vector3.UP).length_squared() / inertia)
			var slide := at.slide(Vector3.UP)
			var hold := minf(RUB * push, slide.length() / (1.0 + low.length_squared() / inertia))
			var j := Vector3.UP * push - (slide.normalized() * hold if slide.length() > 0.01 else Vector3.ZERO)
			p.v += j
			p.w += low.cross(j) / inertia
		p.w *= 1.0 - minf(5.0 * delta, 1.0)
		p.w = p.w.limit_length(9.0)
		p.v *= 1.0 - minf(2.0 * delta, 1.0)
	p.node.global_transform = Transform3D(b.orthonormalized(), pos)


## First knock on the floor: crystals shatter there and then, stones thud and throw up dust.
func _land(p: Piece, at: Vector3, fell: float) -> void:
	var lvl := get_parent()
	if p.kind == 1:
		FX.debris(lvl, at + Vector3.UP * 0.1, PINK.lerp(Color(0.6, 0.35, 0.95), 0.5), 12, 3.2, 0.08, -10.0, 0.6)
		FX.burst(lvl, at + Vector3.UP * 0.1, PINK.lightened(0.4), 5, 4.0, 0.09, -2.0, 0.25)
		if _thuds < THUDS:
			_thuds += 1
			Sfx.play_at("hit_crystal", at, -4.0, randf_range(0.7, 1.0))
		p.node.queue_free()
		p.node = null
		return
	if fell > 1.5:
		FX.puffs(lvl, at + Vector3.UP * 0.08, _dust, clampi(int(p.r * 14.0), 2, 6), 1.3, 0.16, -0.6, 0.7)
		if _thuds < THUDS or p.kind == 2:
			_thuds += 1
			Sfx.play_at("golem_stomp" if p.kind == 2 else "crumble_block", at, -7.0, randf_range(1.0, 1.35))


## It crumbles where it lies.
func _go(p: Piece, delta: float) -> void:
	if p.gone < 0.0:
		p.gone = 0.0
		var at := p.node.global_position
		FX.debris(get_parent(), at, _dust.darkened(0.35), clampi(int(p.r * 26.0), 4, 12), 1.4, 0.09, -9.0, 0.6)
		FX.puffs(get_parent(), at, _dust, clampi(int(p.r * 10.0), 2, 5), 0.8, 0.18, -0.5, 0.8)
	p.gone += delta
	var u := clampf(p.gone / PIECE, 0.0, 1.0)
	p.node.global_position.y -= p.r * 1.6 * delta / PIECE * u
	p.node.scale = Vector3.ONE * maxf(1.0 - u * u, 0.01)
	if u >= 1.0:
		p.node.queue_free()
		p.node = null
