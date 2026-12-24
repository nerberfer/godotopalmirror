class_name RuinFog
extends Node3D
## Ground fog for the ruin floors: knee to chest high in every room, lit only by the torches
## and braziers (dark between them), and pushed aside by whatever moves through it.
##
## A small 2D fluid grid follows the player (shaders/fog/fog_sim.gdshader, two HDR
## SubViewports stepping in turn); each room draws a stack of thin sheets that read the grid
## (shaders/fog/fog_layer.gdshader). Movers stir it: the player (the faster, the wider the
## wake: a dash parts it like a bow wave), landings, enemies, weapon swings and projectiles.
## Others call RuinFog.stir() / stir_segment(); walls and piers hold it still (a mask of the
## floor drawn once from the rooms, hallways and pier footprints).

const GRID := 128                 # cells a side
const CELL := 0.2                 # metres a cell
const SIZE := GRID * CELL         # 25.6 m round the player
const LAYERS := 10                # sheets in the stack (closer together low down, where it's thick)
const HEIGHT := 0.9               # the fog's wispy top above the floor; its body is knee deep
const MAX_STIRS := 32
const MAX_LIGHTS := 12
const MASK_PX := 2048
const SIM := preload("res://shaders/fog/fog_sim.gdshader")
const LAYER := preload("res://shaders/fog/fog_layer.gdshader")

static var active: RuinFog = null
static var _queue: Array = []     # [pos, vel, radius, drag, push, carve]
static var segments := 0          # (blade and thrown sweeps so far: for tests)

var player: Node3D
var _vp: Array[SubViewport] = []
var _mat: Array[ShaderMaterial] = []
var _origin: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _turn := 0
var _started := false
var _layer_mat: ShaderMaterial
var _lights: Array[OmniLight3D] = []
var _was_air := false
var _fall_v := 0.0
var _puff_t := 0.0
var _puff_at := Vector3.ZERO
# the aura: the fog draws back from you in a ring that grows with your speed, pushed out
# ahead of you, its edge curling round you and slowly breathing (see fog_sim's aura)
const AURA_BASE := 1.2            # ring radius (m) as you start to move...
const AURA_PER_SPEED := 0.3       # ... plus this per m/s (about 3 m at a run, 5.7 m in a dash)
const AURA_MAX := 6.75
const AURA_GROW := 12.0           # m/s the ring opens at
const AURA_SHRINK := 0.55         # ... and closes at once you slow (it lingers)
const RUN_SPEED := 6.2            # (Player.RUN_SPEED: how big the ring is the moment you press a key)
var _intent := Vector2.ZERO       # the move keys, as a world direction
var _aura_r := 0.0
var _aura_k := 0.0                # strength 0..1
var _aura_at := Vector3.ZERO
var _aura_dir := Vector2.ZERO
var _aura_spin := 1.0             # which way the edge circles you (per floor)


## Something moving through the fog: drag the air along at vel, push it aside, thin it out.
static func stir(pos: Vector3, vel: Vector3, radius: float = 0.5, carve: float = 3.0, push: float = 0.0, drag: float = 6.0) -> void:
	if active != null and _queue.size() < 64:
		_queue.append([pos, vel, radius, drag, push, carve])


## A blade or a thrown thing sweeping from a to b over dt seconds: stirs along the path.
static func stir_segment(a: Vector3, b: Vector3, dt: float, radius: float = 0.45, carve: float = 12.0) -> void:
	if active == null:
		return
	segments += 1
	var v := (b - a) / maxf(dt, 0.001)
	for k in 3:
		stir(a.lerp(b, (k + 0.5) / 3.0), v, radius, carve, v.length() * 0.15, 10.0)


func setup(b: RuinBuilder, g: RuinGraph, who: Node3D) -> void:
	player = who
	active = self
	_aura_spin = 1.0 if randf() < 0.5 else -1.0
	_queue.clear()
	var mask := _build_mask(b, g)
	for i in 2:
		var vp := SubViewport.new()
		vp.size = Vector2i(GRID, GRID)
		vp.use_hdr_2d = true
		vp.disable_3d = true
		vp.transparent_bg = true
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var cr := ColorRect.new()
		cr.size = Vector2(GRID, GRID)
		var m := ShaderMaterial.new()
		m.shader = SIM
		m.set_shader_parameter("mask", mask[0])
		m.set_shader_parameter("mask_origin", mask[1])
		m.set_shader_parameter("mask_size", mask[2])
		m.set_shader_parameter("size", SIZE)
		m.set_shader_parameter("cell", CELL)
		cr.material = m
		vp.add_child(cr)
		add_child(vp)
		_vp.append(vp)
		_mat.append(m)
	_mat[0].set_shader_parameter("prev", _vp[1].get_texture())
	_mat[1].set_shader_parameter("prev", _vp[0].get_texture())
	_layer_mat = ShaderMaterial.new()
	_layer_mat.shader = LAYER
	_layer_mat.set_shader_parameter("noise", _noise())
	_layer_mat.set_shader_parameter("sim_size", SIZE)
	_layer_mat.set_shader_parameter("height", HEIGHT)
	_layer_mat.render_priority = 1
	_layer_mat.set_shader_parameter("mask", mask[0])
	_layer_mat.set_shader_parameter("mask_origin", mask[1])
	_layer_mat.set_shader_parameter("mask_size", mask[2])
	for li in g.links.size():                          # hallways too, following their stairs
		var hm := _hall_sheets(g.links[li])
		if hm != null:
			b.solid.add_child(hm)
			b.details.get_or_add("l%d" % li, []).append(hm)
	for si in g.spaces.size():
		var mi := _room_sheets(g.spaces[si])
		if mi == null:
			continue
		b.solid.add_child(mi)
		b.details.get_or_add("s%d" % si, []).append(mi)      # (hidden with the room's detail when far)
	for n in b.solid.find_children("*", "OmniLight3D", true, false) + b.props.find_children("*", "OmniLight3D", true, false):
		_lights.append(n)


func _exit_tree() -> void:
	if active == self:
		active = null
		_queue.clear()


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var feet: Vector3 = player.global_position + Vector3.DOWN * 1.0
	var o := ((Vector2(feet.x, feet.z) - Vector2.ONE * SIZE * 0.5) / CELL).floor() * CELL
	var i := _turn
	var j := 1 - _turn
	var stirs := _gather(feet, delta)
	_aura(feet, delta)
	var pv := PackedVector4Array()
	var rs := PackedVector4Array()
	pv.resize(MAX_STIRS)
	rs.resize(MAX_STIRS)
	for k in mini(stirs.size(), MAX_STIRS):
		var s: Array = stirs[k]
		pv[k] = Vector4(s[0].x, s[0].z, s[1].x, s[1].z)
		rs[k] = Vector4(s[2], s[3], s[4], s[5])
	var m := _mat[i]
	m.set_shader_parameter("origin", o)
	m.set_shader_parameter("prev_origin", _origin[j] if _started else o)
	m.set_shader_parameter("dt", minf(delta, 0.05))
	m.set_shader_parameter("n_stirs", mini(stirs.size(), MAX_STIRS))
	m.set_shader_parameter("stir_pv", pv)
	m.set_shader_parameter("stir_rs", rs)
	m.set_shader_parameter("reset", not _started)
	var ad := _aura_dir * minf(_aura_r * 0.35, 1.8)
	m.set_shader_parameter("aura_pv", Vector4(_aura_at.x + ad.x, _aura_at.z + ad.y, _aura_dir.x, _aura_dir.y))
	m.set_shader_parameter("aura_rs", Vector4(_aura_r, _aura_k, _aura_spin, 0.0))
	m.set_shader_parameter("time", Time.get_ticks_msec() * 0.001)
	_layer_mat.set_shader_parameter("aura", Vector4(_aura_at.x, _aura_at.z, _aura_r, _aura_k))
	_vp[i].render_target_update_mode = SubViewport.UPDATE_ONCE
	_origin[i] = o
	# the sheets read the step finished last frame
	if _started:
		_layer_mat.set_shader_parameter("sim", _vp[j].get_texture())
		_layer_mat.set_shader_parameter("sim_origin", _origin[j])
	_started = true
	_turn = j
	_light_up()


## Who's stirring the fog this frame: the player (a wake that grows with speed, and a puff
## on a hard landing), enemies near the player, and whatever called stir().
func _gather(feet: Vector3, delta: float) -> Array:
	var out := []
	var v: Vector3 = player.get("velocity") if player.get("velocity") != null else Vector3.ZERO
	var flat := Vector3(v.x, 0.0, v.z)
	var sp := flat.length()
	if sp > 0.4:
		# the wake: wider, harder and further pushed the faster you go
		out.append([feet + flat * 0.05, flat, 0.7 + sp * 0.09, 6.0, sp * 0.8, 3.0 + sp * 0.8])
		# (the parting out ahead of you is the aura, in fog_sim)
	if _intent != Vector2.ZERO and _aura_r > 0.3:
		# the plough: out ahead where the keys point, the fog is shoved aside before you get there
		var ia := Vector3(_intent.x, 0.0, _intent.y).normalized()
		var go := maxf(sp, RUN_SPEED * _intent.length())
		out.append([feet + ia * _aura_r * 0.9, ia * go * 0.4, _aura_r * 0.75, 1.5, 5.0 + go * 0.9, 2.0 + go * 0.25])
	var body := player as CharacterBody3D
	if body != null:
		var air := not body.is_on_floor()
		if air:
			_fall_v = minf(_fall_v, v.y)
		elif _was_air and _fall_v < -6.0:
			_puff_t = 0.18
			_puff_at = feet
		if not air:
			_fall_v = 0.0
		_was_air = air
	if _puff_t > 0.0:
		_puff_t -= delta
		out.append([_puff_at, Vector3.ZERO, 1.8, 0.0, 9.0, 4.0])
	for e in get_tree().get_nodes_in_group("Enemy"):
		var en := e as CharacterBody3D
		if en == null or en.global_position.distance_squared_to(feet) > 196.0:
			continue
		var ev := Vector3(en.velocity.x, 0.0, en.velocity.z)
		if ev.length() > 0.3:
			out.append([en.global_position, ev, 0.8, 5.0, ev.length() * 0.5, 2.0 + ev.length() * 0.6])
	for q in _queue:
		var p: Vector3 = q[0]
		if p.y - feet.y < HEIGHT + 0.8 and absf(p.x - feet.x) < SIZE * 0.5 and absf(p.z - feet.z) < SIZE * 0.5:
			out.append(q)
	_queue.clear()
	return out


## The ring round the player: sized by speed, quick to open, slow to close. It reads what
## you're asking for (the move keys, turned by where you look) as well as how you're moving,
## so it opens and leans the way you're about to go before your speed catches up.
func _aura(feet: Vector3, delta: float) -> void:
	var v: Vector3 = player.get("velocity") if player.get("velocity") != null else Vector3.ZERO
	var flat := Vector2(v.x, v.z)
	var sp := flat.length()
	_intent = _wish()
	var moving := sp > 0.4 or _intent != Vector2.ZERO
	# as fast as you are going, or as fast as you're asking to go, whichever is more
	var go := maxf(sp, RUN_SPEED * _intent.length())
	var want := 0.0 if not moving else minf(AURA_BASE + go * AURA_PER_SPEED, AURA_MAX)
	_aura_r = move_toward(_aura_r, want, (AURA_GROW if want > _aura_r else AURA_SHRINK) * delta)
	_aura_k = move_toward(_aura_k, 1.0 if moving else 0.0, (6.0 if moving else 0.4) * delta)
	# lean toward the keys first (snappy), else along the way you're carried
	var head := _intent.normalized() if _intent != Vector2.ZERO else (flat / sp if sp > 0.4 else Vector2.ZERO)
	if head != Vector2.ZERO:
		_aura_dir = _aura_dir.lerp(head, minf(1.0, 14.0 * delta))
	_aura_at = feet


## The move keys as a flat world direction (length 0..1).
func _wish() -> Vector2:
	var iv := Input.get_vector("left", "right", "forward", "back")
	if iv == Vector2.ZERO:
		return Vector2.ZERO
	var h = player.get("head")
	var b: Basis = (h as Node3D).global_transform.basis if h is Node3D else player.global_transform.basis
	var d := b * Vector3(iv.x, 0.0, iv.y)
	var f := Vector2(d.x, d.z)
	return f.normalized() * minf(iv.length(), 1.0) if f.length() > 1e-3 else Vector2.ZERO


## The nearest lit torches and braziers, for the fog's colour.
func _light_up() -> void:
	var cam := get_viewport().get_camera_3d()
	var at: Vector3 = cam.global_position if cam else player.global_position
	var near := []
	for l in _lights:
		if not is_instance_valid(l) or not l.is_visible_in_tree() or l.light_energy <= 0.01:
			continue
		var d := l.global_position.distance_squared_to(at)
		if d < 900.0:
			near.append([d, l])
	near.sort_custom(func(a, b): return a[0] < b[0])
	var pr := PackedVector4Array()
	var ce := PackedVector4Array()
	pr.resize(MAX_LIGHTS)
	ce.resize(MAX_LIGHTS)
	var n := mini(near.size(), MAX_LIGHTS)
	for k in n:
		var l: OmniLight3D = near[k][1]
		var p := l.global_position
		pr[k] = Vector4(p.x, p.y, p.z, l.omni_range * 1.15)
		var c := l.light_color * l.light_energy
		ce[k] = Vector4(c.r, c.g, c.b, 0.0)
	_layer_mat.set_shader_parameter("n_lights", n)
	_layer_mat.set_shader_parameter("light_pr", pr)
	_layer_mat.set_shader_parameter("light_ce", ce)


## A room's stack of fog sheets over its floor outline.
func _room_sheets(s: Dictionary) -> MeshInstance3D:
	var poly: PackedVector2Array = s.poly
	var tri := Geometry2D.triangulate_polygon(poly)
	if tri.is_empty():
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y0 := float(s.center.y)
	for k in LAYERS:
		var t := pow(float(k) / float(LAYERS - 1), 1.6)
		var y := y0 + 0.05 + (HEIGHT - 0.05) * t
		st.set_color(Color(t, 0, 0))
		for idx in tri:
			var p2: Vector2 = poly[idx]
			st.add_vertex(Vector3(p2.x, y, p2.y))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _layer_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## A hallway's stack of fog sheets: one continuous ribbon along its path (shared edges at
## every bend, so no two pieces overlap and double up into bands), rising and falling with it.
func _hall_sheets(l: Dictionary) -> MeshInstance3D:
	if not l.has("path") or (l.path as PackedVector3Array).size() < 2:
		return null
	var path: PackedVector3Array = l.path
	var n := path.size()
	var hw := RuinGraph.HALL_W * 0.5 + 0.3          # (a little past the walls: they fade it)
	# each point: its side direction (averaged across a bend) and its lift (on a stair the path
	# runs along the slope between the step noses: lift the sheets clear of them)
	var side: Array[Vector3] = []
	var lift: Array[float] = []
	for i in n:
		var a := path[maxi(i - 1, 0)]
		var b := path[mini(i + 1, n - 1)]
		var d := Vector3(b.x - a.x, 0.0, b.z - a.z)
		side.append(d.normalized().cross(Vector3.UP) if d.length() > 1e-4 else Vector3.RIGHT)
		var sl := 0.0
		if i > 0 and absf(path[i].y - path[i - 1].y) > 0.05:
			sl = 1.0
		if i < n - 1 and absf(path[i + 1].y - path[i].y) > 0.05:
			sl = 1.0
		lift.append(sl * RuinGraph.STEP_RISE * 1.2)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in LAYERS:
		var t := pow(float(k) / float(LAYERS - 1), 1.6)
		var dy := 0.05 + (HEIGHT - 0.05) * t
		st.set_color(Color(t, 0, 0))
		for i in n - 1:
			var p0 := path[i] + Vector3.UP * (dy + lift[i])
			var p1 := path[i + 1] + Vector3.UP * (dy + lift[i + 1])
			var q := [p0 - side[i] * hw, p0 + side[i] * hw, p1 + side[i + 1] * hw, p1 - side[i + 1] * hw]
			for idx in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(q[idx])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _layer_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## The floor the fog can move over, seen from above (white open, black solid), drawn once:
## [texture, world corner, world size].
func _build_mask(b: RuinBuilder, g: RuinGraph) -> Array:
	var lo := Vector2(INF, INF)
	var hi := -lo
	for s in g.spaces:
		for p: Vector2 in s.poly:
			lo = lo.min(p)
			hi = hi.max(p)
	for l in g.links:
		if l.has("path"):
			for p: Vector3 in l.path:
				lo = lo.min(Vector2(p.x, p.z))
				hi = hi.max(Vector2(p.x, p.z))
	lo -= Vector2.ONE * 4.0
	hi += Vector2.ONE * 4.0
	var world := maxf(hi.x - lo.x, hi.y - lo.y)
	var k := MASK_PX / world
	var vp := SubViewport.new()
	vp.size = Vector2i(MASK_PX, MASK_PX)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var bg := ColorRect.new()
	bg.color = Color.BLACK               # (red: open floor; green: where fog pools, round things that stand on it)
	bg.size = Vector2(MASK_PX, MASK_PX)
	vp.add_child(bg)
	for s in g.spaces:
		for floor_: PackedVector2Array in s.get("floors", [s.poly]):       # (none over an island's abyss)
			var pg := Polygon2D.new()
			var pts := PackedVector2Array()
			for p: Vector2 in floor_:
				pts.append((p - lo) * k)
			pg.polygon = pts
			pg.color = Color(1, 0, 0)
			vp.add_child(pg)
	for l in g.links:
		if not l.has("path"):
			continue
		var ln := Line2D.new()
		for p: Vector3 in l.path:
			ln.add_point((Vector2(p.x, p.z) - lo) * k)
		ln.width = RuinGraph.HALL_W * k
		ln.default_color = Color(1, 0, 0)
		ln.joint_mode = Line2D.LINE_JOINT_ROUND
		vp.add_child(ln)
	# fog pools round the feet of what stands in it: piers, columns and fallen stone
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var pools := []
	for fb in b.fog_blockers:
		pools.append([fb[0], float(fb[1]) + 1.8])
	for d in b.debris_log:
		var xf: Transform3D = d[1]
		pools.append([Vector2(xf.origin.x, xf.origin.z), b._foot(String(d[0])) + 0.9])
	for pl in pools:
		var h := Polygon2D.new()
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		pts.append(((pl[0] as Vector2) - lo) * k)
		cols.append(Color(0, 0.8, 0))
		for a in 17:
			pts.append(((pl[0] as Vector2) + Vector2.from_angle(TAU * a / 16.0) * float(pl[1]) - lo) * k)
			cols.append(Color(0, 0, 0))
		var tris := []
		for a in 16:
			tris.append(PackedInt32Array([0, a + 1, a + 2]))
		h.polygon = pts
		h.vertex_colors = cols
		h.polygons = tris
		h.material = add
		vp.add_child(h)
	for fb in b.fog_blockers:
		var c := Polygon2D.new()
		var pts := PackedVector2Array()
		for a in 12:
			pts.append(((fb[0] as Vector2) + Vector2.from_angle(TAU * a / 12.0) * float(fb[1]) - lo) * k)
		c.polygon = pts
		c.material = CanvasItemMaterial.new()
		(c.material as CanvasItemMaterial).blend_mode = CanvasItemMaterial.BLEND_MODE_MUL     # (solid: no open floor, keep its pool)
		c.color = Color(0, 1, 1)
		vp.add_child(c)
	add_child(vp)
	return [vp.get_texture(), lo, world]


func _noise() -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.012
	n.fractal_octaves = 3
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.noise = n
	return t
