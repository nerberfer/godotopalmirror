class_name GuideWind
extends Node3D
## While you hold a combo, between fights, a soft wind blows from you along the shortest way to the nearest enemies (Drayton, Dec 29 2026: "subtle wind showing
## the shortest way to the closest enemies"). notes/world-movement.md.

# s from one gust to the next, and how strong it is: it says more when you need it (Drayton, Dec 29 2026: "it sometimes takes a second
# to pick up before i start moving towards the next room")
const FIRST := [0.12, 0.62]    # the first comes off the fight's last kill...
const SECOND := [1.0, 0.5]
const LOST := [1.5, 0.45]      # ...you stand still or go another way
const WITH := [2.8, 0.3]       # ...you are going its way
const HURRY := [1.2, 0.55]     # ...the combo is about to run out (HURRY_AT s) and you aren't
const HURRY_AT := 4.0
const TURN := 0.6              # the way turns by more than this (cosine): a gust at once, no sooner than TURN_GAP s after the last
const TURN_GAP := 0.7
const SPEED := 13.0            # m/s, twice a run (6.2)
const REACH := 17.0            # m of the way a gust shows
const NEAR := 9.0              # m: enemies closer than this, with no wall between, need no wind
const FIGHT := 26.0            # m: an enemy that is after you within this is a fight
const STRANDS := 7
const FLECKS := 9              # bits of dust or leaf carried along
const TINTS := {"sandstone": Color(1.0, 0.9, 0.7), "grotto": Color(0.8, 1.0, 0.82), "amethyst": Color(0.88, 0.82, 1.0)}
const SOUND := preload("res://audio/sfx/world/guide_wind.wav")
const LOUD := -10.0            # dB at a gust's height: about as loud as the floor's own ambience
const LULL := 0.4              # how much of it stays between gusts

var dungeon: Node              # Dungeon
var target: Node3D             # what it leads to, null while it is still
var way := PackedVector3Array()
var _look_t := 0.0             # s until it looks for the way again
var _quiet := 0.0              # s since the last gust, or since the fight ended
var _count := 0                # gusts since the last fight
var _gusts: Array = []         # [MeshInstance3D, m blown, m to blow]
var _air: AudioStreamPlayer3D  # one breeze all along: gusts swell it and carry it past you, nothing restarts
var _swell := 0.0
var _heading := Vector3.FORWARD
var _shader: Shader = preload("res://shaders/world/guide_wind.gdshader")


func _ready() -> void:
	_air = AudioStreamPlayer3D.new()
	_air.stream = SOUND
	_air.bus = "Ambience"
	_air.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	_air.panning_strength = 0.8
	_air.volume_db = -80.0
	add_child(_air)


## It rises with a gust, sinks to a breath between them and dies away in a fight.
func _breathe(delta: float) -> void:
	var on := target != null and Game.guide_wind
	var gone: float = _gusts[-1][1] if not _gusts.is_empty() else 99.0
	var want := 0.0
	if on:
		want = 1.0 if gone < SPEED * 0.9 else LULL
	_swell = move_toward(_swell, want, delta * ((3.5 if _count == 1 else 1.6) if want > _swell else 0.55 if on else 0.9))
	if _swell <= 0.001:
		if _air.playing:
			_air.stop()
		return
	if not _air.playing:
		_air.play(randf() * SOUND.get_length())
	_air.volume_db = LOUD + linear_to_db(_swell * _swell)
	var p: Player = dungeon.player
	if p:                                            # (from a little upwind to well down the way)
		_air.global_position = p.camera.global_position + _heading * clampf(gone - 5.0, -3.0, 6.0)


func _process(delta: float) -> void:
	_breathe(delta)
	for g: Array in _gusts.duplicate():
		g[1] += SPEED * delta
		(g[0].material_override as ShaderMaterial).set_shader_parameter("gone", g[1])
		if g[1] > g[2]:
			g[0].queue_free()
			_gusts.erase(g)
	_quiet += delta
	var p: Player = dungeon.player
	if not Game.guide_wind or p == null or not p.alive or not p.melee.alive or _fighting(p):
		target = null
		_quiet = 0.0
		_count = 0
		_look_t = 0.0
		return
	_look_t -= delta
	if _look_t > 0.0 or _count == 0 and _quiet < FIRST[0]:
		return
	_look_t = 0.2
	find(p.global_position)
	if target == null:
		return
	var dir := _dir()
	var need := _need(p, dir)
	if _count == 0 or _quiet >= need[0] or _quiet >= TURN_GAP and dir.dot(_heading) < TURN:
		_quiet = 0.0
		_count += 1
		_blow(p, need[1])


## Which way it leads from where you stand.
func _dir() -> Vector3:
	var line := _even(way, 0.5, 3.0)
	var d := line[line.size() - 1] - line[0]
	d.y = 0.0
	return d.normalized()


func _need(p: Player, dir: Vector3) -> Array:
	if _count < 2:
		return FIRST if _count == 0 else SECOND
	if Vector3(p.velocity.x, 0.0, p.velocity.z).dot(dir) > 2.5:
		return WITH
	return HURRY if p.melee.running() and p.melee.time_left < HURRY_AT else LOST


func _fighting(p: Player) -> bool:
	for e: Node in get_tree().get_nodes_in_group("Enemy"):
		if e is Enemy and not e.is_dead and not e.asleep and not e.dummy and e.global_position.distance_to(p.global_position) < FIGHT \
				and e.state_machine.current_state != null and not e.state_machine.current_state is EnemyWander:
			return true
	return false


## The nearest enemies by the way you'd walk, and that way, from `from`. Those the map keeps hidden stay hidden, and a sealed boss waits.
func find(from: Vector3) -> void:
	target = null
	way = PackedVector3Array()
	var foes: Array = []
	var hidden: bool = dungeon.only_hidden_left()
	for e: Node in get_tree().get_nodes_in_group("Enemy"):
		if e is Enemy and not e.is_dead and not e.dummy and (hidden or not e.asleep) and not (dungeon._pit_sealed and e == dungeon._boss_enemy):
			foes.append(e)
	if hidden:
		for s: Node in get_tree().get_nodes_in_group("Surprise"):
			if s.kind == "buried" and not s.sprung:
				foes.append(s)
	if foes.is_empty():
		return
	var here: int = dungeon._nearest_room(Vector2(from.x, from.z))
	var links := _links_from(here)
	var by_way: Array = []
	for f: Node3D in foes:
		var room: int = dungeon._nearest_room(Vector2(f.global_position.x, f.global_position.z))
		if links.has(room):
			by_way.append([_length(_by_halls(from, f.global_position, here, room, links)), f, room])
	by_way.sort_custom(func(a, b): return a[0] < b[0])
	var best := INF
	for c: Array in by_way.slice(0, 4):             # (the rooms and halls give the order, the floor itself the distance)
		var f: Node3D = c[1]
		var to := f.global_position
		var path := NavigationServer3D.map_get_path(get_world_3d().navigation_map, from, to, true)
		var end := path[path.size() - 1] if not path.is_empty() else Vector3.INF
		if path.size() < 2 or Vector2(end.x - to.x, end.z - to.z).length() > 3.0 or path[0].distance_to(from) > 3.0:
			path = _by_halls(from, to, here, c[2], links)       # (over a gap you'd dash, or from up on a ledge)
		var l := _length(path)
		if l < best:
			best = l
			target = f
			way = path
	if best < NEAR and get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.5, target.global_position + Vector3.UP, 1)).is_empty():
		target = null


## Every room you can reach from `here`: room -> [m, the link you came by, the room before]. Not through a sealed boss pit.
func _links_from(here: int) -> Dictionary:
	var ruin: RuinGraph = dungeon.ruin
	var out := {here: [0.0, -1, -1]}
	var open := [here]
	while not open.is_empty():
		open.sort_custom(func(a, b): return out[a][0] < out[b][0])
		var u: int = open.pop_front()
		if dungeon._pit_sealed and u == ruin.exit and u != here:
			continue
		for li in ruin.links.size():
			var l: Dictionary = ruin.links[li]
			if u != l.a and u != l.b:
				continue
			var v: int = l.b if u == l.a else l.a
			var path: PackedVector3Array = l.path
			var far: float = out[u][0] + _length(path) + path[0].distance_to(ruin.spaces[l.a].center) + path[path.size() - 1].distance_to(ruin.spaces[l.b].center)
			if not out.has(v) or far < out[v][0] - 0.01:
				out[v] = [far, li, u]
				if v not in open:
					open.append(v)
	return out


func _by_halls(from: Vector3, to: Vector3, here: int, room: int, links: Dictionary) -> PackedVector3Array:
	var parts: Array = []
	while room != here:
		var l: Dictionary = dungeon.ruin.links[links[room][1]]
		var path: PackedVector3Array = (l.path as PackedVector3Array).duplicate()
		if l.a == room:
			path.reverse()
		parts.push_front(path)
		room = links[room][2]
	var out := PackedVector3Array([from])
	for p: PackedVector3Array in parts:
		out.append_array(p)
	out.append(to)
	return out


static func _length(path: PackedVector3Array) -> float:
	var l := 0.0
	for i in range(1, path.size()):
		l += path[i].distance_to(path[i - 1])
	return l


## Points every `gap` m along a path, for `far` m, its corners rounded off.
static func _even(path: PackedVector3Array, gap: float, far: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var next := 0.0
	var gone := 0.0
	for i in range(1, path.size()):
		var l := path[i].distance_to(path[i - 1])
		while next <= gone + l and next <= far and l > 0.001:
			out.append(path[i - 1].lerp(path[i], (next - gone) / l))
			next += gap
		gone += l
	for k in 4:
		var was := out.duplicate()
		for i in range(1, out.size() - 1):
			out[i] = (was[i - 1] + was[i] * 2.0 + was[i + 1]) * 0.25
	return out


## One gust. It starts upwind of you and passes through what you're looking at, so you see it turn whichever way you face.
func _blow(p: Player, strength: float) -> void:
	var feet := p.global_position
	var floor_y: float = way[0].y if absf(way[0].y - feet.y) < 3.0 else feet.y - 1.0
	var line := _even(way, 0.5, REACH)
	if line.size() < 6:
		return
	var dir := line[mini(5, line.size() - 1)] - line[0]
	dir.y = 0.0
	dir = dir.normalized()
	_heading = dir
	var look: Vector3 = -p.camera.global_basis.z
	look.y = 0.0
	look = look.normalized()
	var by: Vector3 = Vector3(feet.x, floor_y, feet.z) + look * 2.6 * (1.0 - absf(look.dot(dir)))
	var up: Vector3 = by - dir * (1.5 + 3.5 * clampf(-look.dot(dir), 0.0, 1.0))      # further upwind when it blows at you
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(feet.x, floor_y + 1.2, feet.z), up + Vector3.UP * 1.2, 1))
	if not hit.is_empty():
		up = Vector3(hit.position.x, floor_y, hit.position.z)
	var bent := PackedVector3Array([up, by])
	for i in range(4, line.size()):
		bent.append(line[i])
	line = _even(bent, 0.35, REACH)
	if line.size() < 6:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var longest := 0.0
	for k in STRANDS + FLECKS:
		var fleck := k >= STRANDS
		var lane := randf_range(-1.1, 1.1) if fleck else lerpf(-1.05, 1.05, (k + randf()) / STRANDS)
		var high := randf_range(0.3, 1.9)
		var sway := randf_range(0.1, 0.28)
		var turn := randf_range(0.5, 0.9)
		var ph := randf() * TAU
		var late := randf_range(0.0, 5.0 if _count > 1 else 2.0)
		var long := randf_range(0.25, 0.4) if fleck else randf_range(3.5, 6.0)
		var wide := randf_range(0.35, 0.6) if fleck else randf_range(0.2, 0.42)
		var a := randf_range(0.7, 1.0) if fleck else randf_range(0.5, 1.0)
		longest = maxf(longest, late + long)
		var pts := PackedVector3Array()
		for i in line.size():
			var run := line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]
			var side := Vector3(-run.z, 0.0, run.x).normalized()
			var s := i * 0.35
			pts.append(line[i] + side * (lane + sway * sin(s * turn + ph)) + Vector3.UP * (high + sway * 0.8 * sin(s * turn * 1.3 + ph * 2.0)))
		for i in pts.size() - 1:
			for c: Array in [[i, -1.0], [i + 1, -1.0], [i + 1, 1.0], [i, -1.0], [i + 1, 1.0], [i, 1.0]]:
				var j: int = c[0]
				st.set_normal((pts[mini(j + 1, pts.size() - 1)] - pts[maxi(j - 1, 0)]).normalized())
				st.set_uv(Vector2(j * 0.35, c[1]))
				st.set_uv2(Vector2(late, long))
				st.set_color(Color(wide, 0, 0, a * clampf((pts.size() - 1 - j) / 6.0, 0.0, 1.0)))
				st.add_vertex(pts[j])
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("tint", TINTS.get(String(dungeon.ruin.biome), Color(0.95, 0.95, 1.0)))
	mat.set_shader_parameter("strength", strength)
	m.material_override = mat
	add_child(m)
	_gusts.append([m, 0.0, line.size() * 0.35 + longest])
