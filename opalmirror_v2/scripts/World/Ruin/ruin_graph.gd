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
const STEP_RISE := 0.2        # every stair: 20 cm up, 40 cm deep (the kit's stair_step)
const STEP_RUN := 0.4
const FLIGHT_MAX := 10        # steps per flight before a landing
const CAVE_DOOR_GAP := 10.0   # least distance between two doorways of a cavern       # steepest hallway climb (rise / run); steeper reads as a stair

const GREAT_BAY := 8.4        # a great hall's double bay (the kit's great arch)
const TIER_H := 3.0           # one level up: a great hall's terrace
const CHASM_GAP := 24.0       # the chasm's width across a chasm hall (six 4 m bridge spans on piers)

var rng := RandomNumberGenerator.new()
var force_kind := ""          # tests: make room 1 this kind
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
	var kinds := _plan_kinds(room_count)
	for i in room_count:
		spaces.append(_make_space(kinds[i]))
	_place()
	var edges := _pick_links()
	_split_long(edges)
	_assign_purposes()
	_ease_heights(edges)
	for s in spaces:                       # floors on the step grid, so every climb is whole steps
		s.center.y = snappedf(s.center.y, STEP_RISE)
	for e in edges:
		_link(e[0], e[1])
	_untangle()


# ---------------- spaces ----------------

## The floor's rooms in the order you'll meet them: modest rooms first, grander ones later,
## and the exit always a grand room (a great hall or a chasm bridge hall).
func _plan_kinds(n: int) -> Array:
	var early := ["rotunda", "cavern", "nave", "cavern", "rotunda"]
	var mid := ["nave", "cavern", "rotunda", "nave"]
	var grand := ["great", "chasm"]
	grand.shuffle()
	var out := []
	for i in n:
		var f := float(i) / maxf(n - 1, 1)
		if i == n - 1:
			out.append(grand[0])
		elif i == n - 2 and n >= 6:
			out.append(grand[1] if rng.randf() < 0.6 else "nave")
		elif f < 0.4:
			out.append(early[rng.randi() % early.size()])
		else:
			out.append(mid[rng.randi() % mid.size()])
	if not out.has("nave"):
		out[mini(2, n - 2)] = "nave"
	if force_kind != "" and not out.has(force_kind):
		out[maxi(n - 2, 1)] = force_kind
	return out


func _pick_kind(i: int) -> String:
	var kinds := ["nave", "nave", "rotunda", "cavern", "cavern"]
	if i == 0:
		return "nave"          # every floor has at least one great nave
	if i == 1:
		if force_kind != "":
			return force_kind
		if rng.randf() < 0.45:
			return "great"     # about half the floors have a great hall
	return kinds[rng.randi() % kinds.size()]


func _make_space(kind: String) -> Dictionary:
	var s := {"kind": kind, "purpose": "fight", "center": Vector3.ZERO, "angle": rng.randf() * TAU, "doors": []}
	match kind:
		"nave":
			var bays := rng.randi_range(6, 8)
			s.bay = 4.2
			s.length = bays * 4.2 + 2.0
			s.width = rng.randf_range(12.0, 15.0)
			s.aisle = 2.8
			s.height = rng.randf_range(10.5, 12.5)
			s.radius = Vector2(s.length, s.width).length() * 0.5
		"rotunda":
			s.r = rng.randf_range(8.5, 10.5)
			s.sides = 8                      # long enough faces for a framed doorway
			s.height = rng.randf_range(8.0, 10.0)
			s.radius = s.r
		"cavern":
			s.r = rng.randf_range(10.0, 13.5)
			s.height = rng.randf_range(9.0, 13.0)
			s.radius = s.r * 1.15
		"chamber":
			s.r = 3.6
			s.height = 5.6
			s.radius = s.r
		"great":
			# a split-level great hall: a lower floor, and a terrace one level up across the
			# far end reached by a grand stair (or a pair of them)
			var bays := rng.randi_range(4, 5)
			s.bay = GREAT_BAY
			s.length = bays * GREAT_BAY + 2.0
			s.width = rng.randf_range(22.0, 26.0)
			s.aisle = 3.6
			s.height = 20.0
			s.tier_depth = GREAT_BAY + 1.0                   # the terrace's depth (m)
			s.tier_h = TIER_H
			s.stairs = "twin" if rng.randf() < 0.45 else "central"
			s.radius = Vector2(s.length, s.width).length() * 0.5
		"chasm":
			# a hall split across its middle by a drop into the void: crossed by a bridge of 4 m
			# spans on piers from the deep, and no other way over. The spans meeting either side
			# are always whole; usually one or more of the middle ones have crumbled away
			s.length = rng.randf_range(46.0, 50.0)
			s.width = rng.randf_range(22.0, 26.0)
			s.height = 20.0
			s.gap = CHASM_GAP
			s.broken = rng.randf() < 0.75
			s.radius = Vector2(s.length, s.width).length() * 0.5
	return s


## World-space outline of a space (needs center and angle set).
func outline(s: Dictionary) -> PackedVector2Array:
	var p := PackedVector2Array()
	var c := Vector2(s.center.x, s.center.z)
	var rot: float = s.angle
	match String(s.kind):
		"nave", "great", "chasm":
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
	# strung out in order along a winding line from the start, so the grander rooms lie
	# further on and the exit ends up at the floor's edge
	var heading := rng.randf() * TAU
	var at := Vector2.ZERO
	for i in spaces.size():
		var s: Dictionary = spaces[i]
		if i > 0:
			heading += rng.randf_range(-0.9, 0.9)
			at += Vector2.from_angle(heading) * (float(spaces[i - 1].radius) + float(s.radius) + GAP)
		s.center = Vector3(at.x, 0, at.y) + Vector3(rng.randf_range(-4, 4), 0, rng.randf_range(-4, 4))
	_relax()
	# the exit (the last, grandest room) must sit at the floor's edge: if another of the last
	# rooms ended up further out, trade places with it and settle again
	var n := spaces.size()
	var mid := Vector3.ZERO
	for s in spaces:
		mid += s.center
	mid /= n
	var far_i := n - 1
	for i in range(maxi(n - 3, 1), n):
		if _xz(spaces[i].center - mid).length() > _xz(spaces[far_i].center - mid).length():
			far_i = i
	if far_i != n - 1:
		var tmp: Vector3 = spaces[far_i].center
		spaces[far_i].center = spaces[n - 1].center
		spaces[n - 1].center = tmp
		_relax()
	# heights: gentle differences between rooms; hallways climb between them
	for s in spaces:
		s.center.y = snappedf(rng.randf_range(-3.5, 3.5), 0.5)
	spaces[0].center.y = 0.0
	for s in spaces:
		s.poly = outline(s)


## Push the rooms apart until every pair has room for a hallway between them, pulling them
## gently toward the middle so the floor stays compact.
func _relax() -> void:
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
			s.center *= 0.999
		if not moved and it > 60:
			break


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
	start = 0
	exit = n - 1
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
	var da := _door(a, _xz(b.center), li, b.center.y)
	var db := _door(b, _xz(a.center), li, a.center.y)
	links.append({"a": i, "b": j, "da": da, "db": db})
	_route(li)


## The hallway's floor line for link li, from its doorway at a to its doorway at b.
func _route(li: int) -> void:
	var l: Dictionary = links[li]
	var da: Dictionary = l.da
	var db: Dictionary = l.db
	var p0: Vector3 = da.pos
	var p3: Vector3 = db.pos
	var run := _xz(p0).distance_to(_xz(p3))
	var reach := run * 0.38
	var p1: Vector3 = p0 + da.normal * reach
	var p2: Vector3 = p3 + db.normal * reach
	# the curve, finely sampled, with its length so far at each sample
	var dense := PackedVector3Array()
	var acc := PackedFloat32Array()
	var total := 0.0
	for k in 121:
		var q := p0.bezier_interpolate(p1, p2, p3, k / 120.0)
		if k > 0:
			total += _xz(q).distance_to(_xz(dense[k - 1]))
		dense.append(q)
		acc.append(total)
	# the climb as flights of whole steps with level landings between, level at both ends
	var dy := p3.y - p0.y
	var n := int(round(absf(dy) / STEP_RISE))
	var flights := []
	var run_k := STEP_RUN
	if n > 0:
		var nf := int(ceil(float(n) / FLIGHT_MAX))
		if n * run_k > total * 0.9:
			run_k = total * 0.9 / n                         # (never with MAX_GRADE, but just in case)
		# the flights (with short landings between them) gathered in the middle of the
		# hallway, where its curve is straightest: a stair on a tight bend is too steep on
		# its inside to walk
		var free := total - n * run_k
		var landing := clampf(free * 0.15, 1.2, 2.4) if nf > 1 else 0.0
		var group_len := n * run_k + landing * (nf - 1)
		var at := maxf((total - group_len) * 0.5, 0.5)
		var done := 0
		for f in nf:
			var cnt := (n - done) / (nf - f)
			flights.append({"s0": at, "steps": cnt, "run": run_k, "y0": p0.y + signf(dy) * done * STEP_RISE, "dir": signf(dy)})
			at += cnt * run_k + landing
			done += cnt
	# the path: a point about every 1.2 m plus one at each flight's ends, at the profile's height
	var marks := []
	var count := maxi(int(total / 1.2), 6)
	for k in count + 1:
		marks.append(total * k / count)
	for f in flights:
		marks.append(f.s0 + 0.001)
		marks.append(f.s0 + f.steps * f.run - 0.001)
	marks.sort()
	var path := PackedVector3Array()
	var di := 1
	for sd: float in marks:
		while di < 120 and acc[di] < sd:
			di += 1
		var t := clampf((sd - acc[di - 1]) / maxf(acc[di] - acc[di - 1], 0.0001), 0.0, 1.0)
		var q := dense[di - 1].lerp(dense[di], t)
		q.y = _profile(sd, p0.y, flights)
		path.append(q)
	l.path = path
	l.flights = flights


## Two hallways leaving the same room can get their doorways in the wrong order, so they
## cross just outside it and their walls cut through each other: swap those two doorways
## (position and facing) and route both again, until nothing crosses.
func _untangle() -> void:
	for it in 6:
		var swapped := false
		for i in links.size():
			for j in range(i + 1, links.size()):
				var li: Dictionary = links[i]
				var lj: Dictionary = links[j]
				var room := -1
				for r in [li.a, li.b]:
					if r == lj.a or r == lj.b:
						room = r
				if room < 0 or not _paths_cross(li.path, lj.path):
					continue
				var di: Dictionary = li.da if li.a == room else li.db
				var dj: Dictionary = lj.da if lj.a == room else lj.db
				for k in ["pos", "normal", "upper"]:
					var t = di.get(k)
					if dj.has(k):
						di[k] = dj[k]
					else:
						di.erase(k)
					if t != null:
						dj[k] = t
					else:
						dj.erase(k)
				_route(i)
				_route(j)
				swapped = true
		if not swapped:
			return


static func _paths_cross(p: PackedVector3Array, q: PackedVector3Array) -> bool:
	for a in range(1, p.size()):
		for b in range(1, q.size()):
			if absf(p[a].y - q[b].y) > 6.0:
				continue
			if Geometry2D.segment_intersects_segment(Vector2(p[a - 1].x, p[a - 1].z), Vector2(p[a].x, p[a].z),
					Vector2(q[b - 1].x, q[b - 1].z), Vector2(q[b].x, q[b].z)) != null:
				return true
	return false


## Floor height along a hallway: level, except up (or down) each flight in a straight line
## from its first step's foot to its last step's top.
static func _profile(sd: float, y_start: float, flights: Array) -> float:
	var y := y_start
	for f in flights:
		var length: float = f.steps * f.run
		if sd <= f.s0:
			return y
		var t := clampf((sd - f.s0) / length, 0.0, 1.0)
		y = f.y0 + f.dir * f.steps * STEP_RISE * t
		if t < 1.0:
			return y
	return y





func _door(s: Dictionary, toward: Vector2, link_index: int, toward_y: float = 0.0) -> Dictionary:
	var c := _xz(s.center)
	var dir := (toward - c).normalized()
	if String(s.kind) == "great":
		return _great_door(s, dir, link_index, toward_y)
	if String(s.kind) == "chasm":
		return _chasm_door(s, dir, link_index)
	var h := _hit(s, dir)
	# caverns: keep doorways well apart, so the flat rock round each frame stays a short
	# band and never runs into the next one (try turning a little either way)
	if String(s.kind) == "cavern":
		var best_gap := -1.0
		for off in [0.0, 15.0, -15.0, 30.0, -30.0, 45.0, -45.0, 60.0, -60.0]:
			var hh := _hit(s, dir.rotated(deg_to_rad(off)))
			var gap := INF
			for d in s.doors:
				gap = minf(gap, Vector2(d.pos.x, d.pos.z).distance_to(hh[0]))
			if gap >= CAVE_DOOR_GAP:
				h = hh
				break
			if gap > best_gap:                 # (none far enough: the one furthest from the rest)
				best_gap = gap
				h = hh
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


## A great hall's doorways sit at fixed places on either level: the end wall's middle, or a
## side wall in the middle of a bay well clear of the stair and terrace edge. A doorway
## goes on the terrace when the room it leads to is higher (so the hallway climbs less).
func _great_door(s: Dictionary, dir: Vector2, link_index: int, toward_y: float) -> Dictionary:
	var c := _xz(s.center)
	var ax := Vector2.from_angle(s.angle)
	var ac := Vector2(-ax.y, ax.x)
	var hl: float = s.length * 0.5
	var hw: float = s.width * 0.5
	var split: float = hl - float(s.tier_depth)
	var nb := int(floor((float(s.length) - 2.0) / GREAT_BAY))
	var want_up: bool = toward_y >= float(s.center.y) + 1.5
	var best := {}
	var best_score := INF
	for up in ([true, false] if want_up else [false, true]):
		var socks := []
		socks.append([c + ax * (hl if up else -hl), ax * (1.0 if up else -1.0)])
		for k in nb:
			var u := -nb * GREAT_BAY * 0.5 + (k + 0.5) * GREAT_BAY
			if (up and u > split + 2.5) or (not up and u < split - float(GREAT_BAY) * 0.85):
				for sd: float in [-1.0, 1.0]:
					socks.append([c + ax * u + ac * sd * hw, ac * sd])
		for sk in socks:
			var free := true
			for d in s.doors:
				if Vector2(d.pos.x, d.pos.z).distance_to(sk[0]) < DOOR_W + 2.0:
					free = false
			if not free:
				continue
			var score: float = 1.0 - (sk[1] as Vector2).dot(dir)
			if score < best_score:
				best_score = score
				best = {"link": link_index, "pos": Vector3(sk[0].x, s.center.y + (TIER_H if up else 0.0), sk[0].y),
					"normal": Vector3(sk[1].x, 0, sk[1].y), "width": DOOR_W, "upper": up}
		if not best.is_empty():
			break
	if best.is_empty():                     # (every socket taken: fall back to the ray)
		var h := _hit(s, dir)
		best = {"link": link_index, "pos": Vector3(h[0].x, s.center.y, h[0].y), "normal": Vector3(h[1].x, 0, h[1].y), "width": DOOR_W}
	s.doors.append(best)
	return best


## A chasm hall's doorways: each end wall's middle, or a side wall in the middle of either
## solid half (never onto the chasm).
func _chasm_door(s: Dictionary, dir: Vector2, link_index: int) -> Dictionary:
	var c := _xz(s.center)
	var ax := Vector2.from_angle(s.angle)
	var ac := Vector2(-ax.y, ax.x)
	var hl: float = s.length * 0.5
	var hw: float = s.width * 0.5
	var mid_half: float = (hl + float(s.gap) * 0.5) * 0.5
	var socks := [[c + ax * hl, ax], [c - ax * hl, -ax]]
	for su: float in [-1.0, 1.0]:
		for sd: float in [-1.0, 1.0]:
			socks.append([c + ax * su * mid_half + ac * sd * hw, ac * sd])
	var best := {}
	var best_score := INF
	for sk in socks:
		var free := true
		for d in s.doors:
			if Vector2(d.pos.x, d.pos.z).distance_to(sk[0]) < DOOR_W + 2.0:
				free = false
		if not free:
			continue
		var score: float = 1.0 - (sk[1] as Vector2).dot(dir)
		if score < best_score:
			best_score = score
			best = {"link": link_index, "pos": Vector3(sk[0].x, s.center.y, sk[0].y), "normal": Vector3(sk[1].x, 0, sk[1].y), "width": DOOR_W}
	if best.is_empty():
		var h := _hit(s, dir)
		best = {"link": link_index, "pos": Vector3(h[0].x, s.center.y, h[0].y), "normal": Vector3(h[1].x, 0, h[1].y), "width": DOOR_W}
	s.doors.append(best)
	return best


static func _xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
