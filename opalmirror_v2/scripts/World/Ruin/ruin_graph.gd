extends RefCounted
class_name RuinGraph
## Layer 1 + 2 of the new generator (see the project doc "level-generator"): what a floor
## is (spaces with a purpose, linked into a graph with loops) and where everything sits
## (real positions, any angle, no grid). RuinBuilder turns the result into geometry.
##
## A space: {kind, purpose, center: Vector3 (floor centre, y = floor height), angle,
##   radius (keep-out circle), poly: PackedVector2Array (world xz outline, counter-clockwise),
##   doors: Array of {link, pos: Vector3, normal: Vector3 (out of the room), width}}
## A link: {a, b, path: PackedVector3Array (floor line from door a to door b)}

const DOOR_W := 3.2
const HALL_W := 3.6
const GAP := 7.0              # least room left between two spaces for a hallway
const LONG_HALL := 26.0       # links longer than this get a small chamber halfway
const MAX_GRADE := 0.32
const CAVE_DOOR_GAP := 10.0   # least distance between two doorways of a cavern       # steepest hallway climb (rise / run); steeper reads as a stair

var rng := RandomNumberGenerator.new()
var spaces: Array = []
var links: Array = []
var start := 0
var exit := 0


func generate(room_count: int, seed_value: int = -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	spaces.clear()
	links.clear()
	for i in room_count:
		spaces.append(_make_space(_pick_kind(i)))
	_place()
	var edges := _pick_links()
	_split_long(edges)
	_assign_purposes()
	_ease_heights(edges)
	for e in edges:
		_link(e[0], e[1])


# ---------------- spaces ----------------

func _pick_kind(i: int) -> String:
	var kinds := ["nave", "nave", "rotunda", "cavern", "cavern"]
	if i == 0:
		return "nave"          # every floor has at least one great nave
	return kinds[rng.randi() % kinds.size()]


func _make_space(kind: String) -> Dictionary:
	var s := {"kind": kind, "purpose": "fight", "center": Vector3.ZERO, "angle": rng.randf() * TAU, "doors": []}
	match kind:
		"nave":
			var bays := rng.randi_range(5, 7)
			s.bay = 4.2
			s.length = bays * 4.2 + 2.0
			s.width = rng.randf_range(11.0, 13.0)
			s.aisle = 2.8
			s.height = rng.randf_range(9.0, 11.0)
			s.radius = Vector2(s.length, s.width).length() * 0.5
		"rotunda":
			s.r = rng.randf_range(7.5, 9.0)
			s.sides = 8                      # long enough faces for a framed doorway
			s.height = rng.randf_range(8.0, 10.0)
			s.radius = s.r
		"cavern":
			s.r = rng.randf_range(8.5, 11.5)
			s.height = rng.randf_range(8.0, 12.0)
			s.radius = s.r * 1.15
		"chamber":
			s.r = 3.6
			s.height = 5.6
			s.radius = s.r
	return s


## World-space outline of a space (needs center and angle set).
func outline(s: Dictionary) -> PackedVector2Array:
	var p := PackedVector2Array()
	var c := Vector2(s.center.x, s.center.z)
	var rot: float = s.angle
	match String(s.kind):
		"nave":
			var hl: float = s.length * 0.5
			var hw: float = s.width * 0.5
			for v in [Vector2(-hl, -hw), Vector2(hl, -hw), Vector2(hl, hw), Vector2(-hl, hw)]:
				p.append(c + v.rotated(rot))
		"rotunda", "chamber":
			var n: int = s.get("sides", 8)
			for k in n:
				p.append(c + Vector2.from_angle(rot + TAU * k / n) * float(s.r))
		"cavern":
			if not s.has("wobble"):
				var w := []
				for k in 18:
					w.append(rng.randf_range(0.78, 1.12))
				s.wobble = w
			var n: int = s.wobble.size()
			for k in n:
				p.append(c + Vector2.from_angle(rot + TAU * k / n) * float(s.r) * float(s.wobble[k]))
	if Geometry2D.is_polygon_clockwise(p):
		p.reverse()
	return p


# ---------------- placement ----------------

func _place() -> void:
	# scatter, then push apart until every pair has room for a hallway between them,
	# pulling gently toward the middle so the floor stays compact
	for s in spaces:
		var a := rng.randf() * TAU
		s.center = Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, 30.0)
	for it in 600:
		var moved := false
		for i in spaces.size():
			for j in range(i + 1, spaces.size()):
				var a: Dictionary = spaces[i]
				var b: Dictionary = spaces[j]
				var d := Vector2(b.center.x - a.center.x, b.center.z - a.center.z)
				var need: float = a.radius + b.radius + GAP
				var l := d.length()
				if l < need:
					var push := (d / maxf(l, 0.01) if l > 0.01 else Vector2.from_angle(rng.randf() * TAU)) * (need - l) * 0.5
					a.center -= Vector3(push.x, 0, push.y)
					b.center += Vector3(push.x, 0, push.y)
					moved = true
		for s in spaces:
			s.center *= 0.995
		if not moved and it > 60:
			break
	# heights: gentle differences between rooms; hallways climb between them
	for s in spaces:
		s.center.y = snappedf(rng.randf_range(-3.5, 3.5), 0.5)
	spaces[0].center.y = 0.0
	for s in spaces:
		s.poly = outline(s)


# ---------------- links ----------------

## Gabriel graph (no crossings, no hallway through a third room), then the shortest tree
## through it, then extra links for loops: at least half the rooms get two or more ways
## in, and the start and exit end up with two separate routes where the layout allows.
func _pick_links() -> Array:
	var n := spaces.size()
	var cand := []
	for i in n:
		for j in range(i + 1, n):
			var a := _xz(spaces[i].center)
			var b := _xz(spaces[j].center)
			var mid := (a + b) * 0.5
			var ok := true
			for k in n:
				if k == i or k == j:
					continue
				var c := _xz(spaces[k].center)
				if c.distance_to(mid) < a.distance_to(b) * 0.5:
					ok = false
				elif Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c) < float(spaces[k].radius) + HALL_W:
					ok = false
			if ok:
				cand.append([i, j, a.distance_to(b)])
	cand.sort_custom(func(x, y): return x[2] < y[2])
	var parent := range(n)
	var find := func(f: Callable, x: int) -> int:
		while parent[x] != x:
			x = parent[x]
		return x
	var chosen := []
	var spare := []
	for e in cand:
		var ra: int = find.call(find, e[0])
		var rb: int = find.call(find, e[1])
		if ra != rb:
			parent[ra] = rb
			chosen.append(e)
		else:
			spare.append(e)
	# start and exit: the two rooms furthest apart along the tree
	var far := _farthest_pair(chosen)
	start = far[0]
	exit = far[1]
	for e in spare:
		if _enough_loops(chosen):
			break
		chosen.append(e)
	return chosen


func _enough_loops(edges: Array) -> bool:
	var deg := {}
	for e in edges:
		deg[e[0]] = deg.get(e[0], 0) + 1
		deg[e[1]] = deg.get(e[1], 0) + 1
	var multi := 0
	for i in spaces.size():
		if deg.get(i, 0) >= 2:
			multi += 1
	if multi * 2 < spaces.size():
		return false
	# two routes start -> exit: no single link whose loss cuts them apart
	for skip in edges.size():
		if not _connected(edges, skip):
			return false
	return true


func _connected(edges: Array, skip: int) -> bool:
	var adj := {}
	for k in edges.size():
		if k == skip:
			continue
		var e: Array = edges[k]
		adj.get_or_add(e[0], []).append(e[1])
		adj.get_or_add(e[1], []).append(e[0])
	var seen := {start: true}
	var todo := [start]
	while not todo.is_empty():
		var x: int = todo.pop_back()
		for y in adj.get(x, []):
			if not seen.has(y):
				seen[y] = true
				todo.append(y)
	return seen.has(exit)


func _farthest_pair(edges: Array) -> Array:
	var best := [0, 0]
	var bd := -1.0
	for i in spaces.size():
		for j in range(i + 1, spaces.size()):
			var d := _xz(spaces[i].center).distance_to(_xz(spaces[j].center))
			if d > bd:
				bd = d
				best = [i, j]
	return best


## Long links get a small chamber halfway (a vestibule or antechamber), so hallways stay
## a sensible length and the floor gets transitional spaces of different sizes.
func _split_long(edges: Array) -> void:
	for k in range(edges.size() - 1, -1, -1):
		var e: Array = edges[k]
		var a: Dictionary = spaces[e[0]]
		var b: Dictionary = spaces[e[1]]
		var gap: float = _xz(a.center).distance_to(_xz(b.center)) - a.radius - b.radius
		if gap < LONG_HALL:
			continue
		var c := _make_space("chamber")
		var t: float = (a.radius + gap * 0.5) / (a.radius + gap + b.radius)
		c.center = a.center.lerp(b.center, t)
		c.center.y = snappedf(lerpf(a.center.y, b.center.y, 0.5), 0.5)
		c.angle = rng.randf() * TAU
		c.purpose = "passage"
		c.poly = outline(c)
		spaces.append(c)
		var ci := spaces.size() - 1
		edges[k] = [e[0], ci, 0.0]
		edges.append([ci, e[1], 0.0])


## Pull linked rooms' heights together until no hallway climbs steeper than MAX_GRADE.
func _ease_heights(edges: Array) -> void:
	for it in 80:
		var worst := 0.0
		for e in edges:
			var a: Dictionary = spaces[e[0]]
			var b: Dictionary = spaces[e[1]]
			var run: float = maxf(_xz(a.center).distance_to(_xz(b.center)) - a.radius - b.radius, 2.0)
			var dy: float = b.center.y - a.center.y
			var over := absf(dy) - run * MAX_GRADE
			if over > 0.0:
				a.center.y += signf(dy) * over * 0.5
				b.center.y -= signf(dy) * over * 0.5
				worst = maxf(worst, over)
		if worst < 0.01:
			break


func _assign_purposes() -> void:
	spaces[start].purpose = "start"
	spaces[exit].purpose = "exit"


## A doorway on each room's outline facing the other room, and the hallway's floor line
## between them: a curve leaving each door straight out, climbing smoothly (never steeper
## than MAX_GRADE; the builder draws the steep parts as stairs).
func _link(i: int, j: int) -> void:
	var a: Dictionary = spaces[i]
	var b: Dictionary = spaces[j]
	var li := links.size()
	var da := _door(a, _xz(b.center), li)
	var db := _door(b, _xz(a.center), li)
	var p0: Vector3 = da.pos
	var p3: Vector3 = db.pos
	var run := _xz(p0).distance_to(_xz(p3))
	var reach := run * 0.38
	var p1: Vector3 = p0 + da.normal * reach
	var p2: Vector3 = p3 + db.normal * reach
	var steps := maxi(int(run / 1.2), 6)
	var path := PackedVector3Array()
	for k in steps + 1:
		var t := float(k) / steps
		var q := p0.bezier_interpolate(p1, p2, p3, t)
		q.y = lerpf(p0.y, p3.y, smoothstep(0.0, 1.0, t))
		path.append(q)
	links.append({"a": i, "b": j, "path": path})


func _door(s: Dictionary, toward: Vector2, link_index: int) -> Dictionary:
	var c := _xz(s.center)
	var dir := (toward - c).normalized()
	var h := _hit(s, dir)
	# caverns: keep doorways well apart, so the flat rock round each frame stays a short
	# band and never runs into the next one (try turning a little either way)
	if String(s.kind) == "cavern":
		for off in [0.0, 15.0, -15.0, 30.0, -30.0, 45.0, -45.0, 60.0, -60.0]:
			var hh := _hit(s, dir.rotated(deg_to_rad(off)))
			var ok := true
			for d in s.doors:
				if Vector2(d.pos.x, d.pos.z).distance_to(hh[0]) < CAVE_DOOR_GAP:
					ok = false
			if ok:
				h = hh
				break
	var hit: Vector2 = h[0]
	if String(s.kind) == "nave":
		hit = _nave_bay(s, hit)
	var d := {"link": link_index, "pos": Vector3(hit.x, s.center.y, hit.y),
		"normal": Vector3(h[1].x, 0, h[1].y), "width": DOOR_W}
	s.doors.append(d)
	return d


## Where a ray from the room's centre leaves its outline: [point, outward normal], kept off the corners.
func _hit(s: Dictionary, dir: Vector2) -> Array:
	var c := _xz(s.center)
	var poly: PackedVector2Array = s.poly
	var far := c + dir * 200.0
	for k in poly.size():
		var e0 := poly[k]
		var e1 := poly[(k + 1) % poly.size()]
		var x = Geometry2D.segment_intersects_segment(c, far, e0, e1)
		if x != null:
			var t := (e1 - e0).normalized()
			var edge_n := Vector2(t.y, -t.x)       # outward for a counter-clockwise outline
			if edge_n.dot(dir) < 0.0:
				edge_n = -edge_n
			var along := (Vector2(x) - e0).dot(t)
			var len := e0.distance_to(e1)
			var hit := e0 + t * clampf(along, DOOR_W * 0.5 + 0.6, maxf(len - DOOR_W * 0.5 - 0.6, DOOR_W * 0.5 + 0.6))
			return [hit, edge_n]
	return [c, dir]


## A doorway in a nave's long wall goes in the middle of a bay (between two piers of the
## arcade), never behind a pier. Same bay layout as RuinBuilder._nave.
func _nave_bay(s: Dictionary, hit: Vector2) -> Vector2:
	var c := _xz(s.center)
	var ax := Vector2.from_angle(s.angle)
	var ac := Vector2(-ax.y, ax.x)
	var u := (hit - c).dot(ax)
	var v := (hit - c).dot(ac)
	if absf(absf(v) - float(s.width) * 0.5) > 0.6:
		return hit                     # an end wall: the nave's middle is open
	var bay: float = s.bay
	var nb := int(floor((float(s.length) - 2.0) / bay))
	var best := u
	var bd := INF
	for k in nb:
		var x := -nb * bay * 0.5 + (k + 0.5) * bay
		if absf(x - u) < bd:
			bd = absf(x - u)
			best = x
	return c + ax * best + ac * v


static func _xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
