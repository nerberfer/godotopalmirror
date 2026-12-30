extends Node3D
## The weapon in your hand wears your statuses (Drayton, Dec 23 2026: runs should look different from each other; "starts
## pretty quiet and strengthens as the player has more pips of that status"). A pip is 1 of the number beside the status in
## the inventory: what your gear does for it (Drayton, Dec 23 2026: "skill tree purchases should not be reflected"). Your two
## strongest statuses show. Only the Fusions come from the skill tree. The swing trail and the hit slash keep their own colours, which already mean something. notes/weapons.md.
## What your off-hand applies (its gem, scrolls) shows on the shield, staff or hook instead (Drayton, Dec 23 2026).
## Weapon3D makes one each time it builds the weapon, Offhand3D one for the off-hand. No class_name on purpose (preload it).

const COAT := preload("res://shaders/weapon/weapon_looks.gdshader")
const FULL := 5                    # pips for full strength: most runs reach 3 or 4 on a status, a few 5 or 6
const MOST := 2                    # statuses showing at once
const OFF_RISE := 0.6              # flames and drips on an off-hand: shorter, since a raised shield is close to the middle
const RIM := 48                    # directions a shield's rim is measured in (the shader's RIM_STEPS)
const RIM_REACH := 0.035           # m from the rim that ice, sparks and arcs come off it
const LAYERS := 18                 # copies standing off the metal at full strength (flames, drips)
const HEIGHT := 8.0                # the furthest one's `layer` in the shader
const FLAME_STEP := 0.0082         # m it stands off for each 1 of that
const DRIP_STEP := -0.0106
const ALL_OVER := ["maul", "spear"]    # no long edge to follow: patches over the whole head
const SHARDS := 11
const SHARDS_FROM := 0.3
const C_ICE := Color(0.66, 0.86, 1.0)
const C_CRYSTAL := Color(0.68, 0.42, 1.0)
const MOTES := {                   # what falls or floats off it: [FX shape, size, colour, gravity up]
	"burn": [0, 0.012, Color(1.0, 0.62, 0.2), 0.45],
	"poison": [1, 0.008, Color(0.55, 0.9, 0.25), -0.9],
	"chill": [1, 0.007, Color(0.86, 0.96, 1.0), -0.10],
	"blood": [1, 0.007, Color(1.0, 0.45, 0.8), -0.45],
}
const FLAME_SPEED := 5.2           # how fast the fire climbs, in its own pattern's units a second (the shader's `flow`)
const SLIME_SPEED := 0.5
const BLOWN := 1.0                # how far a swing blows flames and drips back, for each m/s of the edge
const BLOWN_MOST := 1.7            # how far they may stretch in all (1 at rest): further, and the copies come apart
const BLOWN_EASE := 14.0
## A learned Fusion blends its two statuses on the weapon (Drayton, Dec 23 2026: "let's do fusions"): what its arcs, its
## shards and its extra motes look like, where it has any (`burn`: lower flames, so the rest shows; `leap`: arcs that
## jump further off it; `more`: that many times the arcs; `quiet`: a status whose own motes it does without). The rest is the shader's, a uniform by the Fusion's name.
const FUSED := {
	"steam_burst": {"quiet": "burn"},
	"toxic_flare": {"motes": [0, 0.012, Color(0.62, 1.0, 0.25), 0.45], "quiet": "burn"},
	"firestorm": {"burn": 0.6, "leap": 1.4, "arcs": [Color(1.0, 0.36, 0.04), Color(1.0, 0.96, 0.66)], "motes": [0, 0.016, Color(1.0, 0.55, 0.12), 0.5]},
	"melting_point": {"burn": 0.45, "shards": Color(1.0, 0.46, 0.12), "motes": [1, 0.012, Color(1.0, 0.55, 0.15), -1.4]},
	"boiling_blood": {"burn": 0.45, "motes": [1, 0.012, Color(1.0, 0.72, 0.74), 0.6]},
	"numbing_venom": {"shards": Color(0.36, 0.86, 0.62), "hang": true, "quiet": "poison"},
	"galvanic": {"arcs": [Color(0.25, 0.80, 0.08), Color(0.86, 1.0, 0.55)]},
	"weak_point": {"shards": Color(0.62, 0.90, 0.30)},
	"superconductor": {"arcs": [Color(0.10, 0.50, 1.0), Color(0.90, 0.98, 1.0)], "more": 2.0, "shards": Color(0.30, 0.75, 1.0)},
	"winter_heart": {"shards": Color(1.0, 0.66, 0.88)},
	"lightning_rod": {"arcs": [Color(0.62, 0.32, 1.0), Color(0.97, 0.92, 1.0)], "rod": true},
	"blood_circuit": {"arcs": [Color(1.0, 0.22, 0.62), Color(1.0, 0.84, 0.94)]},
	"open_vein": {"shards": Color(1.0, 0.24, 0.50), "motes": [1, 0.010, Color(1.0, 0.30, 0.62), -1.6]},
}
const FUSED_LEAST := 2             # pips a Fusion shows its two statuses at, with fewer on your gear
## Skills that put a status on an enemy that doesn't have it yet.
const APPLYING_SKILLS := {"burn": ["kindling", "ash_walker", "searing_crescendo"], "poison": ["venom_edge"],
	"charge": ["live_wire", "live_current"], "crit": ["seam_finder"], "blood": ["red_tide", "sanguine_crescendo"]}
const MOTES_FROM := 0.4            # a quiet look sheds nothing at rest

static var _verts := {}            # mesh -> [vertices, normals]
static var _outs := {}             # mesh -> _edge_out

var _off := ""                     # "shield", "staff" or "hook"; "" on the weapon
var _rim_mid := Vector2.ZERO       # a shield's middle, and how far its rim is from there each way round
var _rim := PackedFloat32Array()
static var _rims := {}             # mesh -> [middle, rim]
var _near := Vector4.ZERO          # the end of the staff, or the hook: only what is this close wears it
var _skins := {}                   # mesh instance -> the mesh its coats use, when it isn't its own
static var _cut := {}              # [mesh, near] -> that mesh
var fused := ""                   # the Fusion of the two showing, once learned
var look := {}                     # status -> strength (0..1) of the ones showing
var _swing: Array = []             # the thicker motes a swing throws off
var _fires: Array = []             # the coats that burn (White Heat)
var _white := 0.0
var _arc_sets: Array = []
var _moving: Array = []            # [mesh instance, its size, flame materials, slime materials]
var _edge: Array = []              # the ends of the cutting edge
var _was := Vector3.INF
var _wind := Vector3.ZERO
static var _flows := {}            # mesh -> [flame, slime] travelled so far: a rebuilt weapon carries on where it was


## status -> how strong it shows (0..1) on the weapon, or on the off-hand (`off`): from the number beside it in the
## inventory's Build list, for the hand that applies it (ItemDB.kit_hands). The strongest MOST only, the first in that list
## on a tie. The two of a learned Fusion come first, both on one hand, once you can apply both (`applied`).
static func wanted(off: bool = false) -> Dictionary:
	var hands := ItemDB.kit_hands(Game.kit())
	var perks: Dictionary = Game.perks
	if Game.sandbox or Game.dev_run:
		hands.weapon.merge(Game.dev_looks, true)       # F1 > Effects
		hands.offhand.merge(Game.dev_off_looks, true)
		perks = perks.merged(Game.dev_perks)
	var all := {}
	var gear := ItemDB.kit_status(Game.kit())
	for st: String in ItemDB.THEME_ORDER:
		all[st] = maxi(gear[st].size() if gear.has(st) else 0, maxi(int(hands.weapon.get(st, 0)), int(hands.offhand.get(st, 0))))
	var can := applied()
	var pair := _pair(perks, can, all)
	# the Fusion is the weapon's, unless only the off-hand applies its statuses
	var on_off := not pair.is_empty() and not pair.any(func(st): return can.weapon.has(st))
	var n: Dictionary = hands.offhand if off else hands.weapon
	var out := {}
	if on_off == off:
		for st: String in pair:
			out[st] = clampf(float(maxi(int(all[st]), FUSED_LEAST)) / FULL, 0.0, 1.0)
	var ids: Array = n.keys().filter(func(st): return n[st] > 0 and not out.has(st))
	while out.size() < MOST and not ids.is_empty():
		var best: String = ids[0]
		for st: String in ids:
			if n[st] > n[best]:
				best = st
		ids.erase(best)
		out[best] = clampf(float(n[best]) / FULL, 0.0, 1.0)
	return out


## The statuses you can put on an enemy, by the hand that does: your gear's, F1's looks, and the skills that apply one
## (on your strikes and moves, so the weapon's). A Fusion doesn't count for itself.
static func applied() -> Dictionary:
	var can := ItemDB.kit_applies(Game.kit())
	for st: String in APPLYING_SKILLS:
		if APPLYING_SKILLS[st].any(func(id): return Game.perk(id)):
			can.weapon[st] = true
	if Game.sandbox or Game.dev_run:
		for st: String in Game.dev_looks:
			if Game.dev_looks[st] > 0:
				can.weapon[st] = true
		for st: String in Game.dev_off_looks:
			if Game.dev_off_looks[st] > 0:
				can.offhand[st] = true
	return can


## The two statuses of a Fusion among `perks` that you can apply both of (`can`), the one with the most pips (`n`) in
## them; [] without one.
static func _pair(perks: Dictionary, can: Dictionary, n: Dictionary) -> Array:
	var best: Array = []
	var most := -1
	if Game.tree != null and not perks.is_empty():
		var T: Script = Game.tree.get_script()
		for key: String in T.FUSIONS:
			if perks.has(T.perk_id(T.FUSIONS[key][0])) and Game.perk(T.perk_id(T.FUSIONS[key][0])):
				var two: Array = Array(key.split("+"))
				if not two.all(func(st): return can.weapon.has(st) or can.offhand.has(st)):
					continue
				var sum := int(n.get(two[0], 0)) + int(n.get(two[1], 0))
				if sum > most:
					most = sum
					best = two
	return best


## The learned Fusion of the two statuses in `on`, if you can apply both, else "".
static func fusion_of(on: Dictionary) -> String:
	if on.size() < 2 or Game.tree == null:
		return ""
	var T: Script = Game.tree.get_script()
	var f: Array = T.fusion_of(on.keys()[0], on.keys()[1])
	var id: String = T.perk_id(f[0]) if not f.is_empty() else ""
	if id == "" or not Game.perk(id):
		return ""
	var can := applied()
	return id if on.keys().all(func(st): return can.weapon.has(st) or can.offhand.has(st)) else ""


## Puts `want` on the assembled weapon: `head` and `shaft` its two models, `a` and `b` the ends of its edge.
func dress(head: Node3D, head_type: String, shaft: Node3D, a: Node3D, b: Node3D, want: Dictionary) -> void:
	look = want
	fused = fusion_of(look)
	if look.is_empty() or a == null or b == null:
		return
	_edge = [a, b]
	for part: Node3D in [shaft, head]:
		for mi: MeshInstance3D in _parts(part):
			_skins[mi] = _skin(mi.mesh, Vector4.ZERO)
			_coat(mi, part == shaft, head_type in ALL_OVER, a, b, 0)
			if part == shaft:
				continue
			for st: String in ["burn", "poison"]:
				for i in ceili(LAYERS * _strength(st)):
					_coat(mi, false, head_type in ALL_OVER, a, b, i + 1, st)
			if look.has("charge"):
				_arcs(mi, _parts(part).size())
			for st: String in ["chill", "crit"]:
				if look.has(st):
					_shards(mi, st)
	for st: String in look:
		if MOTES.has(st) and FUSED.get(fused, {}).get("quiet", "") != st:
			_motes(head, look[st], MOTES[st])
	if FUSED.get(fused, {}).has("motes"):
		_motes(head, maxf(_both(), MOTES_FROM), FUSED[fused].motes)


## The same for an off-hand: `kind` "shield", "staff" or "hook", `on` its meshes (the first burns and drips), `near` where the
## end of the staff or the hook is in the first one's space, and how far round it the look reaches.
func dress_off(kind: String, root: Node3D, on: Array, near: Vector4, want: Dictionary) -> void:
	look = want
	fused = fusion_of(look)
	_off = kind
	if look.is_empty() or on.is_empty():
		return
	_near = near
	_edge = [root, root]
	if kind == "shield":
		var around := _rim_of((on[0] as MeshInstance3D).mesh)
		_rim_mid = around[0]
		_rim = around[1]
	var first: MeshInstance3D = on[0]
	for mi: MeshInstance3D in on:
		var to := mi.global_transform.affine_inverse() * first.global_transform
		var at := to * Vector3(near.x, near.y, near.z)
		_skins[mi] = _skin(mi.mesh, Vector4(at.x, at.y, at.z, near.w))
		if (_skins[mi] as Mesh).get_surface_count() == 0:
			continue
		_near = Vector4(at.x, at.y, at.z, near.w)
		_coat(mi, false, true, root, root, 0)
	_near = near
	for st: String in ["burn", "poison"]:
		for i in ceili(LAYERS * _strength(st)):
			_coat(first, false, true, root, root, i + 1, st)
	if look.has("charge"):
		_arcs(first, 1)
	for st: String in ["chill", "crit"]:
		if look.has(st):
			_shards(first, st)
	for st: String in look:
		if MOTES.has(st) and FUSED.get(fused, {}).get("quiet", "") != st:
			_motes(root, look[st], MOTES[st], [first])
	if FUSED.get(fused, {}).has("motes"):
		_motes(root, maxf(_both(), MOTES_FROM), FUSED[fused].motes, [first])


## `mesh` as one surface, without its baked outline, and only the part round `near` (x, y, z, reach) if that has a reach.
static func _skin(mesh: Mesh, near: Vector4) -> ArrayMesh:
	var key := [mesh, near.snappedf(0.001)]
	if _cut.has(key):
		return _cut[key]
	var at := PackedVector3Array()
	var out := PackedVector3Array()
	var mid := Vector3(near.x, near.y, near.z)
	for i in mesh.get_surface_count():
		if Outline._is_hull(mesh.surface_get_material(i)):
			continue
		var arr := mesh.surface_get_arrays(i)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
		for t in range(0, idx.size() - 2, 3):
			if near.w > 0.0 and minf(v[idx[t]].distance_to(mid), minf(v[idx[t + 1]].distance_to(mid), v[idx[t + 2]].distance_to(mid))) > near.w:
				continue
			for k in 3:
				at.append(v[idx[t + k]])
				out.append(nrm[idx[t + k]])
	var m := ArrayMesh.new()
	if not at.is_empty():
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = at
		arr[Mesh.ARRAY_NORMAL] = out
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_cut[key] = m
	return m


## [a shield's middle, how far its outline is from there in RIM directions], seen face on.
static func _rim_of(mesh: Mesh) -> Array:
	if _rims.has(mesh):
		return _rims[mesh]
	var c := mesh.get_aabb().get_center()
	var mid := Vector2(c.x, c.y)
	var rim := PackedFloat32Array()
	rim.resize(RIM)
	var v: PackedVector3Array = _points(_skin(mesh, Vector4.ZERO))[0]
	for t in range(0, v.size() - 2, 3):
		for k in 3:
			var a := v[t + k]
			var b := v[t + (k + 1) % 3]
			for j in 8:                                    # along each side, so long ones leave no gaps
				var p := a.lerp(b, j / 8.0)
				var out := Vector2(p.x, p.y) - mid
				var i := roundi(fposmod(out.angle() / TAU, 1.0) * RIM) % RIM
				rim[i] = maxf(rim[i], out.length())
	_rims[mesh] = [mid, rim]
	return _rims[mesh]


## Takes the looks off a copy of a dressed mesh (the hook in flight, or stuck in an enemy).
static func strip(copy: Node) -> void:
	for c in copy.get_children():
		if c.has_meta("status_look"):
			copy.remove_child(c)
			c.queue_free()


func _mesh(mi: MeshInstance3D) -> Mesh:
	return _skins.get(mi, mi.mesh)


## A shield wears its look round the rim, a staff or launcher near its end: is this point (part space) in reach?
func _reached(v: Vector3) -> bool:
	if _off == "shield":
		var out := Vector2(v.x, v.y) - _rim_mid
		return _rim[int(fposmod(out.angle() / TAU, 1.0) * RIM) % RIM] - out.length() < RIM_REACH
	return _off == "" or v.distance_to(Vector3(_near.x, _near.y, _near.z)) < _near.w * 0.75


func _strength(st: String) -> float:
	return float(look.get(st, 0.0)) * (FUSED.get(fused, {}).get("burn", 1.0) if st == "burn" else 1.0)


## How strong the Fusion shows: as strong as the weaker of its two.
func _both() -> float:
	return look.values().min()


## While the blade is cutting: it throws off more.
func set_swinging(on: bool) -> void:
	for p: CPUParticles3D in _swing:
		p.emitting = on
	for a: Arcs in _arc_sets:
		a.swinging = on


## White Heat: its flames burn white (0..1).
func set_white(k: float) -> void:
	if k == _white:
		return
	_white = k
	for m: ShaderMaterial in _fires:
		m.set_shader_parameter("white", k)


## The model's own meshes, without its outline (Outline) or a set gem.
func _parts(n: Node3D) -> Array:
	return n.find_children("*", "MeshInstance3D", true, false).filter(func(m):
		return m.visible and m.mesh is ArrayMesh and m.name != Outline.NODE_NAME and m.has_meta("weapon_part"))


func _coat(mi: MeshInstance3D, is_haft: bool, all_over: bool, a: Node3D, b: Node3D, layer: int, only: String = "") -> void:
	var m := ShaderMaterial.new()
	m.shader = COAT
	for st: String in look:
		if st != "charge" and (only == "" or only == st):
			m.set_shader_parameter(st, _strength(st))
	if fused != "":
		m.set_shader_parameter(fused, 0.4 + 0.6 * _both())
	var size := _size_of(mi)
	var inv := mi.global_transform.affine_inverse()
	var box := _mesh(mi).get_aabb()
	m.set_shader_parameter("siphon_color", Vector3(EnemyStatus.C_SIPHON.r, EnemyStatus.C_SIPHON.g, EnemyStatus.C_SIPHON.b))
	m.set_shader_parameter("size", size)
	var ea := inv * a.global_position * size
	var eb := inv * b.global_position * size
	m.set_shader_parameter("edge_a", ea)
	m.set_shader_parameter("edge_b", eb)
	m.set_shader_parameter("edge_out", 0.0 if is_haft or all_over else _edge_out(_mesh(mi), size, ea, eb))
	m.set_shader_parameter("all_over", all_over)
	m.set_shader_parameter("haft", is_haft)
	m.set_shader_parameter("low", box.position.y * size.y)
	m.set_shader_parameter("high", box.end.y * size.y)
	m.set_shader_parameter("layer", layer * HEIGHT / LAYERS)
	m.set_shader_parameter("rise", (DRIP_STEP if only == "poison" else FLAME_STEP) * (OFF_RISE if _off != "" else 1.0))
	if _off == "shield":
		m.set_shader_parameter("shield", true)
		m.set_shader_parameter("rim_mid", _rim_mid)
		m.set_shader_parameter("rim", _rim)
	m.set_shader_parameter("near", _near)
	_move_row(mi, size)[3 if only == "poison" else 2].append(m)
	if only == "" and look.has("poison"):
		_move_row(mi, size)[3].append(m)
	if (only == "" or only == "burn") and look.has("burn"):
		_fires.append(m)
	m.render_priority = 1 + (LAYERS + 1 - layer if only == "burn" else layer)      # fire: the hot inside last
	var c := MeshInstance3D.new()
	c.mesh = _mesh(mi)
	c.material_override = m
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.set_meta("status_look", true)
	mi.add_child(c)


func _move_row(mi: MeshInstance3D, size: Vector3) -> Array:
	for row: Array in _moving:
		if row[0] == mi:
			return row
	_moving.append([mi, size, [], []])
	return _moving[-1]


## Fire climbs and slime runs down whichever way the weapon is turned, and a swing blows both back.
func _process(delta: float) -> void:
	if _moving.is_empty() or delta <= 0.0:
		return
	var at: Vector3 = (_edge[0].global_position + _edge[1].global_position) * 0.5
	var v := (at - _was) / delta if _was != Vector3.INF else Vector3.ZERO
	_was = at
	_wind = _wind.lerp((-v * BLOWN).limit_length(BLOWN_MOST * 2.0), 1.0 - exp(-BLOWN_EASE * delta))
	for row: Array in _moving:
		var mi: MeshInstance3D = row[0]
		var inv := mi.global_basis.inverse()
		var size: Vector3 = row[1]
		var flow: Array = _flows.get_or_add(mi.mesh, [Vector3.ZERO, Vector3.ZERO])
		var up := inv * (Vector3.UP + _wind).limit_length(BLOWN_MOST) * size
		flow[0] += up.normalized() * FLAME_SPEED * delta
		for m: ShaderMaterial in row[2]:
			m.set_shader_parameter("lean", up)
			m.set_shader_parameter("flow", flow[0])
		if row[3].is_empty():
			continue
		up = inv * (Vector3.UP - _wind).limit_length(BLOWN_MOST) * size             # (drips hang against it)
		if fused != "numbing_venom":                       # (frozen)
			flow[1] += up.normalized() * SLIME_SPEED * delta
		for m: ShaderMaterial in row[3]:
			m.set_shader_parameter("lean", up)
			m.set_shader_parameter("run_down", flow[1])


## A part's own stretch (the sickle's head, a long haft), without the weapon's size in the hand.
func _size_of(mi: MeshInstance3D) -> Vector3:
	var s := Vector3.ONE
	var n: Node = mi
	while n is Node3D and n != get_parent():
		s *= (n as Node3D).scale
		n = n.get_parent()
	return s


## How far from the line between the edge's ends the metal starts (its nearest twentieth).
static func _edge_out(mesh: Mesh, size: Vector3, a: Vector3, b: Vector3) -> float:
	if not _outs.has(mesh):
		var far := PackedFloat32Array()
		for v: Vector3 in _points(mesh)[0]:
			far.append((v * size).distance_to(Geometry3D.get_closest_point_to_segment(v * size, a, b)))
		far.sort()
		_outs[mesh] = far[far.size() / 20]
	return _outs[mesh]


func _surface(mi: MeshInstance3D) -> Array:
	return _points(_mesh(mi))


static func _points(mesh: Mesh) -> Array:
	if not _verts.has(mesh):
		var arr := mesh.surface_get_arrays(0)
		_verts[mesh] = [arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_NORMAL]]
	return _verts[mesh]


## Its points evenly over it, one for each 1.5 cm: the vertices alone crowd round the socket.
func _spread(mi: MeshInstance3D) -> PackedVector3Array:
	var size := _size_of(mi)
	var seen := {}
	for v: Vector3 in _surface(mi)[0]:
		if not _reached(v):
			continue
		seen.get_or_add((v * size / 0.015).floor(), v)
	return PackedVector3Array(seen.values())


## Ice or crystal growing out of the head: the same spots every time, so each pip adds to what was there.
func _shards(mi: MeshInstance3D, st: String) -> void:
	var k := clampf((float(look[st]) - SHARDS_FROM) / (1.0 - SHARDS_FROM), 0.0, 1.0)
	var col: Color = FUSED.get(fused, {}).get("shards", C_ICE if st == "chill" else C_CRYSTAL)
	var up := -1.0 if FUSED.get(fused, {}).has("hang") else 1.0        # Numbing Venom: icicles
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.2
	mat.emission_enabled = true
	mat.emission = col * 0.35
	var at: Array = _surface(mi)
	var size := _size_of(mi)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11 if st == "chill" else 23
	for i in roundi(SHARDS * k):
		var v := rng.randi_range(0, at[0].size() - 1)
		for j in 40:
			if _reached(at[0][v]):
				break
			v = rng.randi_range(0, at[0].size() - 1)
		var h := rng.randf_range(0.014, 0.034) * lerpf(0.6, 1.0, k)
		var out: Vector3 = (at[1][v] + Vector3(rng.randf_range(-0.4, 0.4), 0.35 if up > 0.0 else -1.6, rng.randf_range(-0.4, 0.4))).normalized()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.height = h
		cone.bottom_radius = h * 0.22
		cone.radial_segments = 5
		cone.rings = 1
		cone.material = mat
		var s := MeshInstance3D.new()
		s.mesh = cone
		s.transform = Transform3D(Basis.from_scale(Vector3.ONE / size) * Basis(Quaternion(Vector3.UP, out)), at[0][v] + out * h * 0.35 / size)
		s.set_meta("status_look", true)
		mi.add_child(s)


func _arcs(mi: MeshInstance3D, parts: int) -> void:
	var a := Arcs.new()
	a.points = _spread(mi)
	a.k = look.charge
	a.more = FUSED.get(fused, {}).get("more", 1.0)
	a.cols = FUSED.get(fused, {}).get("arcs", a.cols)
	a.leap = FUSED.get(fused, {}).get("leap", 1.0)
	a.rod = FUSED.get(fused, {}).has("rod")
	a.share = 1.0 / parts
	a.size = _size_of(mi)
	a.set_meta("status_look", true)
	mi.add_child(a)
	_arc_sets.append(a)


## `kind`: a row of MOTES.
func _motes(head: Node3D, k: float, kind: Array, on: Array = []) -> void:
	var spots := PackedVector3Array()
	for mi: MeshInstance3D in _parts(head) if on.is_empty() else on:
		var to := head.global_transform.affine_inverse() * mi.global_transform
		for v: Vector3 in _spread(mi):
			spots.append(to * v)
	for swing: bool in [false, true]:
		if not swing and k < MOTES_FROM:
			continue
		var p := CPUParticles3D.new()
		p.amount = maxi(roundi((55.0 if swing else 16.0) * k), 3)
		p.lifetime = 0.9
		p.lifetime_randomness = 0.4
		p.preprocess = 0.0 if swing else 0.9         # (a rebuilt weapon already sheds)
		p.local_coords = false                       # left behind in the air
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS      # off the metal itself
		p.emission_points = spots
		p.direction = Vector3.UP
		p.spread = 25.0
		p.initial_velocity_min = 0.02
		p.initial_velocity_max = 0.12
		p.gravity = Vector3(0.0, kind[3], 0.0)
		p.color = kind[2]
		FX.shape(p, kind[0], kind[1])
		p.color_ramp = null                          # they shrink away: fading ones come out dark in the weapon's own view
		p.scale_amount_curve = _shrink()
		p.emitting = not swing
		p.set_meta("status_look", true)
		head.add_child(p)
		if swing:
			_swing.append(p)


static func _shrink() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.5))
	c.add_point(Vector2(0.3, 1.0))
	c.add_point(Vector2(1.0, 0.0))
	return c


## Shock: jagged arcs that jump between points of the head, creep over it for a moment and go out. The first pip only spits
## one now and then.
class Arcs extends MeshInstance3D:
	const STEPS := 7
	const LIFE := [0.16, 0.34]
	const JITTER := 0.045      # s between the small twitches of one
	const CREEP := 0.10        # m/s its far end walks
	var points: PackedVector3Array
	var k := 1.0
	var cols: Array = [Color(0.95, 0.66, 0.12), Color(1.0, 0.98, 0.80)]      # their glow and their core
	var more := 1.0
	var leap := 1.0            # how far they bow out from it
	var rod := false           # Lightning Rod: now and then one stands straight up off the top
	var share := 1.0           # of the arcs, when the head is several meshes
	var size := Vector3.ONE
	var swinging := false
	var _t := 0.0
	var _live: Array = []      # [from, to, bow, kinks, age, life, walk, length]
	var _top := Vector3.ZERO
	var _rng := RandomNumberGenerator.new()
	static var _mat: StandardMaterial3D

	func _ready() -> void:
		if _mat == null:
			_mat = StandardMaterial3D.new()
			_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_mat.vertex_color_use_as_albedo = true
			_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			_mat.no_depth_test = true
		mesh = ImmediateMesh.new()
		material_override = _mat
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_top = points[0] * size if not points.is_empty() else Vector3.ZERO
		for v in points:
			if v.y * size.y > _top.y:
				_top = v * size
		_step(0.0)

	func _process(delta: float) -> void:
		_step(delta)

	func _step(delta: float) -> void:
		var im: ImmediateMesh = mesh
		im.clear_surfaces()
		if points.is_empty():
			return
		var want := k * 5.0 * share * more * (1.8 if swinging else 1.0)      # lit at once, on average
		if _rng.randf() < want * delta / 0.25:
			_live.append(_strike())
		_t += delta
		var twitch := _t >= JITTER
		if twitch:
			_t = 0.0
		for arc: Array in _live:
			arc[4] += delta
			arc[1] += arc[6] * delta
			if twitch:
				for j in arc[3].size():
					arc[3][j] = arc[3][j] * 0.6 + _kink() * 0.6 * arc[7]
		_live = _live.filter(func(arc): return arc[4] < arc[5])
		if _live.is_empty():
			return
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for arc: Array in _live:
			var u: float = arc[4] / arc[5]
			var thick := 1.25 - 0.95 * u                                    # struck bright, thinning out
			var prev: Vector3 = arc[0]
			for j in range(1, STEPS + 1):
				var w := float(j) / STEPS
				var q: Vector3 = (arc[0] as Vector3).lerp(arc[1], minf(w, 1.0)) + arc[2] * sin(w * PI)
				if j < STEPS:
					q += arc[3][j - 1]
				_line(im, prev, q, 0.0030 * thick, cols[0])
				_line(im, prev, q, 0.0014 * thick, cols[1])
				prev = q
		im.surface_end()

	func _kink() -> Vector3:
		return Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 0.15

	func _strike() -> Array:
		var a := points[_rng.randi_range(0, points.size() - 1)] * size
		var b := points[_rng.randi_range(0, points.size() - 1)] * size
		for i in 6:                                                         # far enough to read as a jump
			if a.distance_to(b) > 0.07:
				break
			b = points[_rng.randi_range(0, points.size() - 1)] * size
		b = a + (b - a).limit_length(lerpf(0.08, 0.2, k))
		var bow := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.3, 1), _rng.randf_range(-1, 1)) * 0.030 * leap
		var far := a.distance_to(b)
		if rod and _rng.randf() < 0.3:
			a = _top
			b = a + Vector3(_rng.randf_range(-0.03, 0.03), 0.20, _rng.randf_range(-0.03, 0.03))
			bow *= 0.4
		var kinks: Array = []
		for j in STEPS - 1:
			kinks.append(_kink() * far)
		var walk := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), 0.0).normalized() * CREEP
		return [a, b, bow, kinks, 0.0, _rng.randf_range(LIFE[0], LIFE[1]), walk, far]

	func _line(im: ImmediateMesh, a: Vector3, b: Vector3, w: float, c: Color) -> void:
		var side := (b - a).cross(Vector3(0.3, 0.1, 1.0)).normalized() * w
		for s: Vector3 in [side, (b - a).cross(side).normalized() * w]:
			for v: Vector3 in [a - s, a + s, b + s, a - s, b + s, b - s]:
				im.surface_set_color(c)
				im.surface_add_vertex(v / size)
