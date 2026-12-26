extends Node3D
class_name GolemCollapse
## The Opalbusters' end (EnemyModel.death_end "collapse"; Drayton, Dec 24 2026: "the death animation definitely needs some
## work"; remade Dec 25 2026 for the beast body, which has no boulders to come apart by): he has turned to dead stone
## (EnemyModel._petrify), and that breaks up where he lies. The pieces (STONES) are solid, dark inside; they drop, knock on
## the floor, tip over and lie; his crystals break off and shatter where they land; his head goes last. Then the heap
## crumbles to dust. Bodies here are simple: a ball's inertia, their own lowest corner on the floor.
## Which skin goes with which stone is worked out once per model, when the first one appears (prepare); the stones themselves
## are cut from the pose he lies in (cut from the standing one, his stretched flank opened into a hole as he broke). Both on
## worker threads: he lies there whole for the frame or two it takes.

const REST := 0.55                # s the heap lies before it crumbles
const CRUMBLE := 0.5              # the stones go one after another over this long
const PIECE := 0.32               # each of them
const SETTLE := 1.15              # s after the break by which they lie
const HEAD_LATE := 0.16           # his head hangs a moment longer
const GRAVITY := 17.0
const BOUNCE := 0.22
const RUB := 0.55                 # friction
const CORNERS := 20               # points of a stone that can touch the floor
const THUDS := 6                  # sounds, at most
const CHIPS := Color(0.45, 0.34, 0.6)     # of his dead crystals
const INSIDE := Color(0.13, 0.105, 0.15)   # the stone he is made of, where it broke
## Where the pieces of him are, in the model's own space (metres): bone -> middles. Skin belongs to the nearest one, along
## a crooked line. A bone that isn't here is one piece.
const STONES := {
	"Hips": [Vector3(-0.11, 1.34, 0.08), Vector3(-0.13, 1.54, -0.37)],
	"Torso": [Vector3(0.72, 2.86, -0.26), Vector3(-0.16, 1.95, 0.33), Vector3(0.31, 2.71, 0.33), Vector3(-0.05, 2.05, -0.4),
			Vector3(0.54, 1.94, 0.38), Vector3(0.59, 2.26, -0.51), Vector3(0.0, 2.76, -0.43)],
	"ShoulderR": [Vector3(-0.55, 2.5, 0.15), Vector3(-0.72, 2.05, 0.26)],
	"ShoulderL": [Vector3(1.15, 2.42, 0.15), Vector3(1.06, 1.85, 0.27)],
	"ForeR": [Vector3(-0.96, 1.53, 0.37), Vector3(-1.12, 0.77, 0.52)],
	"ForeL": [Vector3(1.07, 1.42, 0.33), Vector3(1.27, 0.75, 0.52)],
}
const CROOKED := 0.13             # metres the breaks wander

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


static var _cuts := {}             # source mesh -> [task id (-1: done), [[surface, its corners' places in the mesh, triangles, open edges]...]]
static var _inside: StandardMaterial3D
static var _greys := {}            # texture -> what it looks like as dead stone

var _pieces: Array[Piece] = []
var _dust := Color.WHITE
var _t := 0.0
var _k := 1.0                      # the model's scale
var _thuds := 0
var _em: EnemyModel                # who breaks, until he has
var _blow := Vector3.ZERO
var _shaping := -1                 # the task that shapes the stones
var _stones: Array = []            # [[mesh arrays, their broken faces, middle, corners, size, surface]...]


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


## Turns `mats` (EnemyModel._mats) to dead stone, 0..1: their own textures with the colour gone, faded in as a detail layer
## through `mask`, a 1x1 picture. Tinting couldn't: the violet went blue and the pink round his crystals stayed pink.
## At 0 it only makes those textures ready.
static func pale(mats: Array, much: float, mask: ImageTexture) -> void:
	if mask:
		var dot := Image.create(1, 1, false, Image.FORMAT_L8)
		dot.fill(Color(much, much, much))
		mask.update(dot)
	for e in mats:
		var mat := e[0] as StandardMaterial3D
		var tex := mat.albedo_texture
		if tex == null:
			continue
		if not _greys.has(tex):
			var img := tex.get_image()
			if img == null:
				continue
			img.clear_mipmaps()
			if String(mat.resource_name).ends_with("_skin"):
				img.adjust_bcs(1.75, 0.8, 0.14)
			else:
				img.adjust_bcs(0.8, 0.8, 0.35)
			_greys[tex] = ImageTexture.create_from_image(img)
		if much > 0.0 and not mat.detail_enabled:
			mat.detail_enabled = true
			mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MIX
			mat.detail_albedo = _greys[tex]
			mat.detail_mask = mask


static func _body(model: Node) -> MeshInstance3D:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).skin != null and mi.name != Outline.NODE_NAME:
			return mi
	return null


## (worker thread) Each triangle goes to its bone's nearest stone, and each stone is closed where it broke off.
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
				c += CROOKED * Vector3(sin(c.y * 17.0 + c.z * 9.0), sin(c.x * 15.0 + c.z * 13.0), sin(c.x * 11.0 + c.y * 19.0))
				var near := INF
				for i in stones.size():
					var d := c.distance_to(stones[i])
					if d < near:
						near = d
						key.y = i
			if not parts.has(key):
				parts[key] = []
			parts[key].append_array([idx[t], idx[t + 1], idx[t + 2]])
		for key: Vector2i in parts:
			if parts[key].size() < 60:
				continue
			var seen := {}
			var from := PackedInt32Array()
			var tris := PackedInt32Array()
			for i in parts[key]:
				if not seen.has(i):
					seen[i] = from.size()
					from.append(i)
				tris.append(seen[i])
			out.append([sf[1], from, tris, _open_edges(v, from, tris)])


## The edges with a triangle on one side only, as pairs of corners.
static func _open_edges(v: PackedVector3Array, from: PackedInt32Array, tris: PackedInt32Array) -> PackedInt32Array:
	var ids := {}
	var id := PackedInt32Array()                         # the same for corners in the same place
	for i in from:
		var k := Vector3i((v[i] * 5000.0).round())
		if not ids.has(k):
			ids[k] = ids.size()
		id.append(ids[k])
	var open := {}
	for t in range(0, tris.size(), 3):
		for e in 3:
			var a := tris[t + e]
			var b := tris[t + (e + 1) % 3]
			if not open.erase(Vector2i(id[b], id[a])):
				open[Vector2i(id[a], id[b])] = Vector2i(a, b)
	var out := PackedInt32Array()
	for e: Vector2i in open.values():
		out.append_array([e.x, e.y])
	return out


## (worker thread) The stones as he lies: `posed` is his skin's arrays, a set a surface.
static func _shape(posed: Array, cut: Array, out: Array) -> void:
	for c in cut:
		var a: Array = posed[c[0]]
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var from: PackedInt32Array = c[1]
		var box := AABB(v[from[0]], Vector3.ZERO)
		for i in from:
			box = box.expand(v[i])
		var mid := box.get_center()
		var pv := PackedVector3Array()
		var pn := PackedVector3Array()
		var pu := PackedVector2Array()
		for i in from:
			pv.append(v[i] - mid)
			pn.append(n[i])
			pu.append(uv[i])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pv
		arr[Mesh.ARRAY_NORMAL] = pn
		arr[Mesh.ARRAY_TEX_UV] = pu
		arr[Mesh.ARRAY_INDEX] = c[2]
		out.append([arr, _broken_faces(pv, c[3]), mid, _corners(pv), box.size.length() * 0.29, c[0]])


## The faces that close a piece of skin into a solid stone: from its open edges in to one rough middle.
static func _broken_faces(pv: PackedVector3Array, open: PackedInt32Array) -> Array:
	if open.is_empty():
		return []
	var mid := Vector3.ZERO
	for i in open:
		mid += pv[i]
	mid /= open.size()
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	for e in range(0, open.size(), 2):
		var a := pv[open[e]]
		var b := pv[open[e + 1]]
		var rough := 1.0 + 0.16 * sin(a.x * 23.0 + a.y * 31.0 + a.z * 27.0)
		var rough_b := 1.0 + 0.16 * sin(b.x * 23.0 + b.y * 31.0 + b.z * 27.0)
		var c := mid + (a - mid) * 0.55 * rough              # a step in between, so it isn't one cone
		var d := mid + (b - mid) * 0.55 * rough_b
		for tri: Array in [[b, a, c], [b, c, d], [d, c, mid]]:
			var up: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
			v.append_array(tri)
			n.append_array([up, up, up])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	return arr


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


## Takes `em`'s body apart where it lies, and hides it. `blow`: the speed it is thrown at.
static func begin(em: EnemyModel, blow: Vector3) -> GolemCollapse:
	var c := GolemCollapse.new()
	em.get_parent().add_child(c)
	c._dust = em.death_dust
	c._em = em
	c._blow = blow
	c._start(_body(em._model))
	return c


func _start(body: MeshInstance3D) -> void:
	if body == null:
		return
	prepare(_em._model)
	var cut: Array = _cuts[body.mesh]
	if cut[0] >= 0:
		WorkerThreadPool.wait_for_task_completion(cut[0])
		cut[0] = -1
	if DisplayServer.get_name() == "headless":            # (tests: nothing to bake the pose with)
		return
	var now := body.bake_mesh_from_current_skeleton_pose()
	var posed: Array = []
	for i in now.get_surface_count():
		posed.append(now.surface_get_arrays(i))
	_shaping = WorkerThreadPool.add_task(_shape.bind(posed, cut[1], _stones))


func _exit_tree() -> void:
	if _shaping >= 0:
		WorkerThreadPool.wait_for_task_completion(_shaping)
		_shaping = -1


func _make(em: EnemyModel, blow: Vector3) -> void:
	if _inside == null:
		_inside = StandardMaterial3D.new()
		_inside.albedo_color = INSIDE
		_inside.roughness = 1.0
		_inside.cull_mode = BaseMaterial3D.CULL_DISABLED
	var body := _body(em._model)
	var heart := em.part_point("Torso", em.global_position + Vector3.UP)
	if body:
		var skel := body.get_node(body.skeleton) as Skeleton3D
		_k = skel.global_basis.get_scale().x
		for c in _stones:
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, c[0])
			var mat := body.get_active_material(c[5]) as BaseMaterial3D
			if mat:
				mat.next_pass = null
			var mi := MeshInstance3D.new()
			if not (c[1] as Array).is_empty():
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, c[1])
			mi.mesh = mesh
			mi.set_surface_override_material(0, mat)
			if mesh.get_surface_count() > 1:
				mi.set_surface_override_material(1, _inside)
			mi.layers = body.layers
			_add(mi, Transform3D(skel.global_basis, skel.global_transform * (c[2] as Vector3)), Transform3D.IDENTITY, c[3], c[4], 0)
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
	em._model.visible = false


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


## Everything gives way at once, pushed out a little from his heart.
func _burst(heart: Vector3, blow: Vector3) -> void:
	for p in _pieces:
		var out := p.node.global_position - heart
		var far := out.length()
		out = out.normalized() if far > 0.05 else Vector3.UP
		out.y = maxf(out.y, 0.0) * 0.8
		var push := (2.6 if p.kind == 1 else 1.3) * randf_range(0.75, 1.25)
		p.v = out * push + Vector3.UP * (randf_range(1.4, 2.6) if p.kind == 1 else randf_range(0.2, 1.1)) + blow * randf_range(0.7, 1.15)
		p.w = Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)) * (6.0 if p.kind == 1 else 2.6)
		if p.kind == 2:
			p.wait = HEAD_LATE
			p.v = blow * 0.8 + Vector3.UP * 0.4
			p.w = Vector3(randf_range(-1.5, 1.5), randf_range(-1, 1), randf_range(-1.5, 1.5))
		p.at = SETTLE + REST + CRUMBLE * randf() + (0.12 if p.kind == 2 else 0.0)
	var lvl := get_parent()
	FX.debris(lvl, heart, INSIDE.lightened(0.25), 26, 4.4 * _k, 0.1, -11.0, 0.8)
	FX.debris(lvl, heart, CHIPS, 12, 5.0 * _k, 0.08, -11.0, 0.8)
	FX.puffs(lvl, heart, _dust, 18, 2.6 * _k, 0.26, -0.8, 1.1)
	Sfx.play_at("ward_shatter", heart, 3.0, 0.5)
	Sfx.play_at("crumble_block", heart, 0.0, 0.75)
	var pl := get_tree().get_first_node_in_group("Player") as Player
	if pl and pl.alive and pl.global_position.distance_to(heart) < 9.0:
		pl.add_shake(0.35)


func _physics_process(delta: float) -> void:
	if _pieces.is_empty() and _em != null:
		if _shaping >= 0 and not WorkerThreadPool.is_task_completed(_shaping):
			return
		if _shaping >= 0:
			WorkerThreadPool.wait_for_task_completion(_shaping)
			_shaping = -1
		if is_instance_valid(_em):
			_make(_em, _blow)
		_em = null
	_t += delta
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
		FX.debris(lvl, at + Vector3.UP * 0.1, CHIPS, 12, 3.2, 0.08, -10.0, 0.6)
		FX.burst(lvl, at + Vector3.UP * 0.1, CHIPS.lightened(0.3), 5, 4.0, 0.09, -2.0, 0.25)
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
