extends RefCounted
class_name DungeonGenerator
## Pure layout generation (no nodes).
##
## Rooms are drawn on a coarse "block" grid (1 block = 2x2 cells) in one of
## several shapes (rect, oval, cross, L, pillared hall, ring atrium, cavern),
## then joined by A*-routed corridors that wind around obstacles and reuse
## existing floor. Corridors are carved with a 2x2 (sometimes 3x3) brush.
##
## Why blocks and brushes? The tile kit only has pieces for a wall on one side or
## two *adjacent* sides of a cell. A floor that is a union of 2x2 squares can
## never need walls on opposite sides, so every layout is always buildable.
## (A Python twin of this file was run over 600 seeds with zero bad cells.)

const GRID_W := 64
const GRID_H := 64
const SHAPES := ["rect", "oval", "cross", "ell", "hall", "atrium", "cavern", "octagon", "wedge"]
const SHAPE_SIZE := {   # min/max size in blocks
	"rect": Vector2i(4, 6), "oval": Vector2i(5, 7), "cross": Vector2i(5, 7), "ell": Vector2i(5, 7),
	"hall": Vector2i(7, 9), "atrium": Vector2i(5, 7), "cavern": Vector2i(5, 7),
	"octagon": Vector2i(5, 7), "wedge": Vector2i(5, 7),
	"great": Vector2i(11, 13),   # placed first, floor 2+: home of the giant room archetypes
}
## Great rooms per floor: none on floor 1, one from floor 2, two from floor 6.
static func great_count(floor_num: int) -> int:
	return 0 if floor_num < 2 else (1 if floor_num < 6 else 2)
const DIRS4 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

var rng := RandomNumberGenerator.new()
var last_seed := -1    # the seed of the last generate() call

var cells: Dictionary = {}            # Vector2i -> true (all floor)
var rooms: Array[Rect2i] = []         # bounding rects
var shapes: Array[String] = []
var room_cells: Array = []            # per room: Dictionary of its own floor cells
var centers: Array[Vector2i] = []     # top-left of each room's central 2x2 block
var forbidden: Dictionary = {}        # pillar / atrium holes corridors may not carve
var reserved: Dictionary = {}         # walkways: corridor footprints + room centres (keep clear of props)
var corridor_cells: Dictionary = {}   # floor that belongs to no room
## Room cells at an outer corner (walls on two adjacent sides): TallRoom builds them with
## one diagonal wall across the corner instead of two square ones. cell -> Vector2i(sx, sy)
## (the corner's direction). find_chamfers() fills it once the floor is final.
var chamfer: Dictionary = {}
var paths: Dictionary = {}            # every cell a corridor brush passed over (keep walkable)
var blocked: Dictionary = {}          # cells with a solid prop (filled in by LevelDresser)
var sandbox_doors: Dictionary = {}    # sandbox: room index -> first corridor brush cell outside the hub
var start_room := 0
var exit_room := 0


func _reset() -> void:
	cells.clear()
	rooms.clear()
	shapes.clear()
	room_cells.clear()
	centers.clear()
	forbidden.clear()
	reserved.clear()
	corridor_cells.clear()
	paths.clear()
	blocked.clear()
	sandbox_doors.clear()


func generate(floor_num: int, seed_value: int = -1) -> void:
	if seed_value < 0:
		seed_value = randi()    # pick a seed we can report, so this layout can be rebuilt
	last_seed = seed_value
	rng.seed = seed_value
	_reset()

	var target: int = mini(6 + floor_num, 13)
	# great rooms first, while there's space for them
	var greats := great_count(floor_num)
	for attempt in 80:
		if greats <= 0:
			break
		var gb := rng.randi_range(SHAPE_SIZE["great"].x, SHAPE_SIZE["great"].y)
		var gw := gb * 2
		var gh := rng.randi_range(SHAPE_SIZE["great"].x, SHAPE_SIZE["great"].y) * 2
		if gw > GRID_W - 6 or gh > GRID_H - 6:
			continue
		var gr := Rect2i(rng.randi_range(2, GRID_W - gw - 3), rng.randi_range(2, GRID_H - gh - 3), gw, gh)
		var gclear := true
		for o in rooms:
			if gr.grow(3).intersects(o):
				gclear = false
				break
		if gclear:
			_add_room(gr, "great", _mask("octagon" if rng.randf() < 0.5 else "rect", gw / 2, gh / 2))
			greats -= 1
	for attempt in 400:
		if rooms.size() >= target:
			break
		var shape: String = SHAPES[rng.randi_range(0, SHAPES.size() - 1)]
		var lim: Vector2i = SHAPE_SIZE[shape]
		var bw := rng.randi_range(lim.x, lim.y)
		var bh := rng.randi_range(lim.x, lim.y)
		if shape == "hall":
			bw |= 1   # odd, so the pillars sit symmetrically
			bh |= 1
		var w := bw * 2
		var h := bh * 2
		if w > GRID_W - 6 or h > GRID_H - 6:
			continue
		var r := Rect2i(rng.randi_range(2, GRID_W - w - 3), rng.randi_range(2, GRID_H - h - 3), w, h)
		var clear := true
		for o in rooms:
			if r.grow(3).intersects(o):
				clear = false
				break
		if clear:
			_add_room(r, shape, _mask(shape, bw, bh))

	_connect_rooms()
	for c in centers:
		for dx in range(-1, 3):
			for dz in range(-1, 3):
				reserved[c + Vector2i(dx, dz)] = true
	_pick_start_and_exit()


## One big open room (sandbox mode).
func make_arena(size: int = 22) -> void:
	_reset()
	var r := Rect2i(12, 12, size, size)
	var m: Array = []
	for j in size / 2:
		var row: Array = []
		row.resize(size / 2)
		row.fill(true)
		m.append(row)
	_add_room(r, "rect", m)
	for dx in range(-1, 3):
		for dz in range(-1, 3):
			reserved[centers[0] + Vector2i(dx, dz)] = true
	start_room = 0
	exit_room = 0


## Sandbox: a small central arena with test rooms around it. Each test room is one
## floor theme (index into LevelTheme.THEMES) dressed as that theme's signature room.
## [role, shape, position, theme]. Room 0 is the arena; these follow in order.
const SANDBOX_ROOMS := [
	["storeroom", "rect", Vector2i(23, 4), 0],        # north
	["crystal_garden", "cavern", Vector2i(42, 8), 1], # north-east
	["fungal", "oval", Vector2i(42, 38), 2],          # south-east
	["shrine", "cross", Vector2i(23, 42), 3],         # south
	["ruins", "atrium", Vector2i(4, 38), 4],          # south-west
	["ossuary", "hall", Vector2i(4, 8), 5],           # north-west
]

func make_sandbox_hub() -> void:
	_reset()
	rng.seed = 12345   # same layout every time; only the theme changes
	var arena := Rect2i(22, 22, 12, 12)
	var m: Array = []
	for j in 6:
		var row: Array = []
		row.resize(6)
		row.fill(true)
		m.append(row)
	_add_room(arena, "rect", m)
	for spec in SANDBOX_ROOMS:
		var shape: String = spec[1]
		_add_room(Rect2i(spec[2], Vector2i(10, 10)), shape, _mask(shape, 5, 5))
	# each room gets its own corridor from the hub: other rooms are off-limits while routing
	var base_forbidden := forbidden.duplicate()
	for i in range(1, rooms.size()):
		forbidden = base_forbidden.duplicate()
		for j in range(1, rooms.size()):
			if j != i:
				for c in room_cells[j]:
					forbidden[c] = true
				for c in _ring(rooms[j]):
					forbidden[c] = true
		# and earlier corridors (plus a margin), so every room has its own doorway on the hub
		for c in corridor_cells:
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					var n: Vector2i = c + Vector2i(dx, dz)
					if not room_cells[0].has(n):
						forbidden[n] = true
		var path := _route(centers[0], centers[i], 2)
		if path.is_empty():   # never leave a room cut off: fall back to sharing corridors
			forbidden = base_forbidden.duplicate()
			path = _route(centers[0], centers[i], 2)
		for p in path:
			if not sandbox_doors.has(i) and not (room_cells[0].has(p) and room_cells[0].has(p + Vector2i(1, 1))):
				sandbox_doors[i] = p
			for dx in 2:
				for dz in 2:
					var c: Vector2i = p + Vector2i(dx, dz)
					if not cells.has(c):
						corridor_cells[c] = true
					cells[c] = true
					reserved[c] = true
					paths[c] = true
	forbidden = base_forbidden
	for c in centers:
		for dx in range(-1, 3):
			for dz in range(-1, 3):
				reserved[c + Vector2i(dx, dz)] = true
	start_room = 0
	exit_room = 0


## Sandbox: a small hub with one great room (24 x 24 cells) off it, for trying the big
## archetypes, their trails / caches / ambush / vents.
func make_sandbox_great(shaft: bool = false) -> void:
	_reset()
	rng.seed = 4242
	var hub := Rect2i(6, 26, 12, 12)
	_add_room(hub, "rect", _mask("rect", 6, 6))
	if shaft:
		_add_room(Rect2i(30, 24, 12, 12), "rect", _mask("rect", 6, 6))     # a Vertical Shaft is narrow
	else:
		_add_room(Rect2i(26, 20, 24, 24), "great", _mask("rect", 12, 12))
	# a small room off the great one only (a Vertical Shaft's top room)
	_add_room(Rect2i(32, 4, 10, 10), "rect", _mask("rect", 5, 5))
	for link in [[0, 1], [1, 2]]:
		var path := _route(centers[link[0]], centers[link[1]], 2)
		for p in path:
			if link[0] == 0 and not sandbox_doors.has(1) and not (room_cells[0].has(p) and room_cells[0].has(p + Vector2i(1, 1))):
				sandbox_doors[1] = p
			for dx in 2:
				for dz in 2:
					var c: Vector2i = p + Vector2i(dx, dz)
					if not cells.has(c):
						corridor_cells[c] = true
					cells[c] = true
					reserved[c] = true
					paths[c] = true
	for c in centers:
		for dx in range(-1, 3):
			for dz in range(-1, 3):
				reserved[c + Vector2i(dx, dz)] = true
	start_room = 0
	exit_room = 0


## Cells in a one-cell ring around a rect (keeps corridors from grazing other rooms).
func _ring(r: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var g := r.grow(1)
	for x in range(g.position.x, g.end.x):
		for z in range(g.position.y, g.end.y):
			if not r.has_point(Vector2i(x, z)):
				out.append(Vector2i(x, z))
	return out


# ---------------- room shapes ----------------

## Boolean mask on the block grid: m[j][i] is true where the room has floor.
func _mask(shape: String, bw: int, bh: int) -> Array:
	var m: Array = []
	for j in bh:
		var row: Array = []
		row.resize(bw)
		row.fill(true)
		m.append(row)
	var cx := (bw - 1) / 2.0
	var cy := (bh - 1) / 2.0
	match shape:
		"oval":
			for j in bh:
				for i in bw:
					var u := (i - cx) / (bw / 2.0)
					var v := (j - cy) / (bh / 2.0)
					m[j][i] = u * u + v * v <= 1.05
		"cross":
			# a room with notched corners (thin arms would just look like corridors)
			var notch := 1 if mini(bw, bh) < 7 else 2
			for j in bh:
				for i in bw:
					var cx_out := i < notch or i >= bw - notch
					var cy_out := j < notch or j >= bh - notch
					m[j][i] = not (cx_out and cy_out)
		"ell":
			var qx := rng.randi_range(1, bw / 2)
			var qy := rng.randi_range(1, bh / 2)
			var right := rng.randf() < 0.5
			var bottom := rng.randf() < 0.5
			for j in bh:
				for i in bw:
					var inx: bool = i >= bw - qx if right else i < qx
					var iny: bool = j >= bh - qy if bottom else j < qy
					if inx and iny:
						m[j][i] = false
		"hall", "atrium":
			pass        # big open floors: their structure comes from the room layout, not solid walls
		"octagon":
			# corners cut at 45 degrees (the chamfers smooth the steps), and sometimes a bay
			# pushed out of one side
			var cut := maxi(1, mini(bw, bh) / 3)
			for j in bh:
				for i in bw:
					var di := mini(i, bw - 1 - i)
					var dj := mini(j, bh - 1 - j)
					m[j][i] = di + dj >= cut
			if rng.randf() < 0.6:
				# a bay: shave one side back a block, except a stretch in the middle
				var side := rng.randi_range(0, 3)
				for j in bh:
					for i in bw:
						var edge := (side == 0 and j == 0) or (side == 1 and j == bh - 1) or (side == 2 and i == 0) or (side == 3 and i == bw - 1)
						var mid := absf((i if side < 2 else j) - ((bw if side < 2 else bh) - 1) / 2.0) <= 1.0
						if edge and not mid:
							m[j][i] = false
		"wedge":
			# a rectangle with one corner sliced off: one long diagonal wall
			var flip_x := rng.randf() < 0.5
			var flip_y := rng.randf() < 0.5
			for j in bh:
				for i in bw:
					var u := float(bw - 1 - i if flip_x else i) / maxf(bw - 1, 1)
					var v := float(bh - 1 - j if flip_y else j) / maxf(bh - 1, 1)
					m[j][i] = u + v <= 1.45
		"cavern":
			for j in bh:
				for i in bw:
					var u := (i - cx) / (bw / 2.0)
					var v := (j - cy) / (bh / 2.0)
					m[j][i] = u * u + v * v <= 1.15 and rng.randf() < 0.78
			for step in 2:
				var n: Array = []
				for j in bh:
					var row: Array = []
					for i in bw:
						var c := 0
						for dj in [-1, 0, 1]:
							for di in [-1, 0, 1]:
								var a: int = i + di
								var b: int = j + dj
								if a >= 0 and a < bw and b >= 0 and b < bh and m[b][a]:
									c += 1
						row.append(c >= 5 or (m[j][i] and c >= 4))
					n.append(row)
				m = n
			# keep only the blob connected to the centre
			var ci := int(cx)
			var cj := int(cy)
			m[cj][ci] = true
			var keep := {Vector2i(ci, cj): true}
			var stack: Array[Vector2i] = [Vector2i(ci, cj)]
			while not stack.is_empty():
				var p: Vector2i = stack.pop_back()
				for d in DIRS4:
					var q: Vector2i = p + d
					if q.x >= 0 and q.x < bw and q.y >= 0 and q.y < bh and m[q.y][q.x] and not keep.has(q):
						keep[q] = true
						stack.append(q)
			for j in bh:
				for i in bw:
					m[j][i] = keep.has(Vector2i(i, j))
	if shape in ["rect", "oval", "cross", "ell", "octagon", "wedge"] and mini(bw, bh) >= 5 and rng.randf() < VARY_CHANCE:
		var before: Array = []
		for row in m:
			before.append((row as Array).duplicate())
		_vary(m, bw, bh)
		if not _mask_connected(m, bw, bh):
			m = before
	return _fill_holes(m, bw, bh)


func _mask_connected(m: Array, bw: int, bh: int) -> bool:
	var start := Vector2i(-1, -1)
	var total := 0
	for j in bh:
		for i in bw:
			if m[j][i]:
				total += 1
				if start.x < 0:
					start = Vector2i(i, j)
	if total < 8:
		return false
	var seen := {start: true}
	var stack: Array[Vector2i] = [start]
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		for d in DIRS4:
			var q: Vector2i = p + d
			if q.x >= 0 and q.x < bw and q.y >= 0 and q.y < bh and m[q.y][q.x] and not seen.has(q):
				seen[q] = true
				stack.append(q)
	return seen.size() == total


## Variety inside the standard shapes: one or two of
##  - a corner sliced off (a diagonal wall),
##  - a notch bitten into a side (a concave corner pair: cover, a wall to kick off),
##  - a stepped bite: a notch with its inner corners cut (an angled alcove into the room).
const VARY_CHANCE := 0.75
func _vary(m: Array, bw: int, bh: int) -> void:
	for n in rng.randi_range(1, 2):
		match rng.randi_range(0, 2):
			0:      # diagonal corner
				var k := rng.randi_range(2, mini(bw, bh) / 2)
				var fx := rng.randf() < 0.5
				var fy := rng.randf() < 0.5
				for j in bh:
					for i in bw:
						var u: int = (bw - 1 - i) if fx else i
						var v: int = (bh - 1 - j) if fy else j
						if u + v < k:
							m[j][i] = false
			_:      # a notch (sometimes with sloped sides) in the middle of a side
				var side := rng.randi_range(0, 3)
				var along := bw if side < 2 else bh
				var across := bh if side < 2 else bw
				var w := rng.randi_range(1, maxi(1, along / 3))
				var depth := rng.randi_range(1, maxi(1, across / 4))
				var start := rng.randi_range(1, maxi(1, along - w - 1))
				var sloped := rng.randf() < 0.5
				for t in range(maxi(0, start - depth), mini(along, start + w + depth)):
					for dd in depth:
						# sloped: the notch narrows with depth (45-degree sides after chamfering)
						var lo := start - (depth - 1 - dd) if sloped else start
						var hi := start + w - 1 + (depth - 1 - dd) if sloped else start + w - 1
						if t < lo or t > hi:
							continue
						var i: int = t if side < 2 else (dd if side == 2 else bw - 1 - dd)
						var j: int = (dd if side == 0 else bh - 1 - dd) if side < 2 else t
						m[j][i] = false


## Blocks outside the room that can't reach the mask's border (walls standing in the
## middle of the room) become floor: rooms stay open.
static func _fill_holes(m: Array, bw: int, bh: int) -> Array:
	var outside := {}
	var stack: Array[Vector2i] = []
	for j in bh:
		for i in bw:
			if (i == 0 or j == 0 or i == bw - 1 or j == bh - 1) and not m[j][i]:
				outside[Vector2i(i, j)] = true
				stack.append(Vector2i(i, j))
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		for d in DIRS4:
			var q: Vector2i = p + d
			if q.x >= 0 and q.x < bw and q.y >= 0 and q.y < bh and not m[q.y][q.x] and not outside.has(q):
				outside[q] = true
				stack.append(q)
	for j in bh:
		for i in bw:
			if not m[j][i] and not outside.has(Vector2i(i, j)):
				m[j][i] = true
	return m


func _add_room(r: Rect2i, shape: String, m: Array) -> void:
	var bh := m.size()
	var bw: int = m[0].size()
	var own := {}
	var best_d := INF
	var center := r.position
	for j in bh:
		for i in bw:
			if not m[j][i]:
				continue
			for dx in 2:
				for dz in 2:
					own[r.position + Vector2i(i * 2 + dx, j * 2 + dz)] = true
			var d := pow(i - (bw - 1) / 2.0, 2) + pow(j - (bh - 1) / 2.0, 2)
			if d < best_d:
				best_d = d
				center = r.position + Vector2i(i * 2, j * 2)
	own = _erode_corners(own, center)
	if own.size() < 16:
		return
	rooms.append(r)
	shapes.append(shape)
	room_cells.append(own)
	centers.append(center)
	for c in own:
		cells[c] = true
	# interior holes: bbox cells outside the room that can't reach the bbox border
	var outside := {}
	var stack: Array[Vector2i] = []
	for x in range(r.position.x, r.end.x):
		for z in [r.position.y, r.end.y - 1]:
			stack.append(Vector2i(x, z))
	for z in range(r.position.y, r.end.y):
		for x in [r.position.x, r.end.x - 1]:
			stack.append(Vector2i(x, z))
	var seeds: Array[Vector2i] = []
	for c in stack:
		if not own.has(c) and not outside.has(c):
			outside[c] = true
			seeds.append(c)
	while not seeds.is_empty():
		var c: Vector2i = seeds.pop_back()
		for d in DIRS4:
			var n: Vector2i = c + d
			if r.has_point(n) and not own.has(n) and not outside.has(n):
				outside[n] = true
				seeds.append(n)
	for x in range(r.position.x, r.end.x):
		for z in range(r.position.y, r.end.y):
			var c := Vector2i(x, z)
			if not own.has(c) and not outside.has(c):
				forbidden[c] = true


# ---------------- corridors ----------------

func _connect_rooms() -> void:
	var n := rooms.size()
	# minimum spanning tree (Prim) so every room is reachable...
	var connected := {0: true}
	var edges: Array[Vector2i] = []
	while connected.size() < n:
		var best_d := 1 << 30
		var best := Vector2i(-1, -1)
		for a in connected.keys():
			for b in n:
				if connected.has(b):
					continue
				var d: int = absi(centers[a].x - centers[b].x) + absi(centers[a].y - centers[b].y)
				if d < best_d:
					best_d = d
					best = Vector2i(a, b)
		edges.append(best)
		connected[best.y] = true
	# ...plus a few loops to run around
	var extra := 2 + (1 if n > 9 else 0)
	for attempt in extra * 4:
		if extra <= 0:
			break
		var a := rng.randi_range(0, n - 1)
		var b := rng.randi_range(0, n - 1)
		if a != b and not edges.has(Vector2i(a, b)) and not edges.has(Vector2i(b, a)):
			edges.append(Vector2i(a, b))
			extra -= 1
	for e in edges:
		var size := 3 if rng.randf() < 0.22 else 2
		var path := _route(centers[e.x], centers[e.y], size)
		if path.is_empty() and size == 3:
			size = 2
			path = _route(centers[e.x], centers[e.y], 2)
		for p in path:
			for dx in size:
				for dz in size:
					var c: Vector2i = p + Vector2i(dx, dz)
					if not cells.has(c):
						corridor_cells[c] = true
					cells[c] = true
					reserved[c] = true
					paths[c] = true


func _brush_ok(p: Vector2i, size: int) -> bool:
	if p.x < 1 or p.y < 1 or p.x + size > GRID_W - 1 or p.y + size > GRID_H - 1:
		return false
	for dx in size:
		for dz in size:
			if forbidden.has(p + Vector2i(dx, dz)):
				return false
	return true


## A* over brush positions (top-left of a size x size square). Prefers existing
## floor, wiggles a little (random step costs), penalises turns, never carves holes.
func _route(a: Vector2i, b: Vector2i, size: int) -> Array[Vector2i]:
	var none: Array[Vector2i] = []
	var nudges := [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)]
	var found := false
	for d in nudges:
		if _brush_ok(a + d, size):
			a += d
			found = true
			break
	if not found:
		return none
	found = false
	for d in nudges:
		if _brush_ok(b + d, size):
			b += d
			found = true
			break
	if not found:
		return none

	var noise := {}
	# state key = position * 5 + incoming direction (0..3, 4 = none)
	var g := {}
	var prev := {}
	var heap := _Heap.new()
	var start_key := _key(a, 4)
	g[start_key] = 0.0
	heap.push(0.0, start_key)
	while not heap.is_empty():
		var top: Array = heap.pop()
		var key: int = top[1]
		var p := Vector2i((key / 5) % GRID_W, (key / 5) / GRID_W)
		var di: int = key % 5
		if p == b:
			var path: Array[Vector2i] = [p]
			while prev.has(key):
				key = prev[key]
				path.append(Vector2i((key / 5) % GRID_W, (key / 5) / GRID_W))
			path.reverse()
			return path
		var gk: float = g[key]
		if top[0] - (absi(p.x - b.x) + absi(p.y - b.y)) > gk + 0.0001:
			continue   # stale heap entry
		for k in 4:
			var np: Vector2i = p + DIRS4[k]
			if not _brush_ok(np, size):
				continue
			var step := 1.0
			var all_floor := true
			for dx in size:
				for dz in size:
					if not cells.has(np + Vector2i(dx, dz)):
						all_floor = false
			if not all_floor:
				if not noise.has(np):
					noise[np] = rng.randf() * 1.6
				step = 2.0 + noise[np]
			if di != 4 and di != k:
				step += 1.5
			var nk := _key(np, k)
			var ng := gk + step
			if ng < g.get(nk, INF):
				g[nk] = ng
				prev[nk] = key
				heap.push(ng + absi(np.x - b.x) + absi(np.y - b.y), nk)
	return none


func _key(p: Vector2i, dir: int) -> int:
	return (p.y * GRID_W + p.x) * 5 + dir


## Minimal binary min-heap of [priority, value] pairs.
class _Heap:
	var items: Array = []

	func is_empty() -> bool:
		return items.is_empty()

	func push(pri: float, val: int) -> void:
		items.append([pri, val])
		var i := items.size() - 1
		while i > 0:
			var parent := (i - 1) / 2
			if items[parent][0] <= items[i][0]:
				break
			var t = items[parent]
			items[parent] = items[i]
			items[i] = t
			i = parent

	func pop() -> Array:
		var top: Array = items[0]
		var last: Array = items.pop_back()
		if not items.is_empty():
			items[0] = last
			var i := 0
			var n := items.size()
			while true:
				var l := i * 2 + 1
				var r := l + 1
				var m := i
				if l < n and items[l][0] < items[m][0]:
					m = l
				if r < n and items[r][0] < items[m][0]:
					m = r
				if m == i:
					break
				var t = items[m]
				items[m] = items[i]
				items[i] = t
				i = m
		return top


# ---------------- queries ----------------

## Start in a random room; exit goes in the room farthest away by walking distance.
func _pick_start_and_exit() -> void:
	# never start or end in a great room (they're for the big archetypes)
	var normal: Array = []
	for i in rooms.size():
		if shapes[i] != "great":
			normal.append(i)
	if normal.is_empty():
		normal = range(rooms.size())
	start_room = normal[rng.randi_range(0, normal.size() - 1)]
	var dist := {}
	var queue: Array[Vector2i] = [centers[start_room]]
	dist[centers[start_room]] = 0
	var qi := 0
	while qi < queue.size():
		var c: Vector2i = queue[qi]
		qi += 1
		for d in DIRS4:
			var n: Vector2i = c + d
			if cells.has(n) and not dist.has(n):
				dist[n] = dist[c] + 1
				queue.append(n)
	var best := -1
	for i in rooms.size():
		var dd: int = dist.get(centers[i], -1)
		if i != start_room and dd > best and (shapes[i] != "great" or normal.size() < 2):
			best = dd
			exit_room = i


func is_floor(c: Vector2i) -> bool:
	return cells.has(c)


## Directions from cell c that are wall (not floor).
func walls_of(c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if chamfer.has(c):
		return out          # a diagonal wall: nothing square to hang things on
	for d in DIRS4:
		if not cells.has(c + d):
			out.append(d)
	return out


## The outer cell of every two-cell step in a room's outline goes, so the steps are one
## cell and the chamfers make clean 45-degree walls (a rectangle loses its four corners).
func _erode_corners(own: Dictionary, center: Vector2i) -> Dictionary:
	var out := own.duplicate()
	for c: Vector2i in own:
		if absi(c.x - center.x) <= 2 and absi(c.y - center.y) <= 2:
			continue
		for sx in [1, -1]:
			for sy in [1, -1]:
				if not own.has(c + Vector2i(sx, 0)) and not own.has(c + Vector2i(0, sy)) and not own.has(c + Vector2i(sx, sy)) \
						and own.has(c - Vector2i(sx, 0)) and own.has(c - Vector2i(0, sy)):
					out.erase(c)
	return out


## Every room cell with solid rock on two adjacent sides (and the corner between).
func find_chamfers() -> void:
	chamfer.clear()
	for room in room_cells:
		for c: Vector2i in room:
			for sx in [1, -1]:
				for sy in [1, -1]:
					var a: Vector2i = c + Vector2i(sx, 0)
					var b: Vector2i = c + Vector2i(0, sy)
					if not cells.has(a) and not cells.has(b) and not cells.has(c + Vector2i(sx, sy)) \
							and room.has(c - Vector2i(sx, 0)) and room.has(c - Vector2i(0, sy)):
						chamfer[c] = Vector2i(sx, sy)


## Random floor cell of a room whose whole (2*inset+1)^2 neighbourhood is floor.
func random_cell_in_room(room_index: int, inset: int = 1) -> Vector2i:
	var own: Dictionary = room_cells[room_index]
	var keys: Array = own.keys()
	for attempt in 40:
		var c: Vector2i = keys[rng.randi_range(0, keys.size() - 1)]
		var ok := not blocked.has(c)
		for dx in range(-inset, inset + 1):
			for dz in range(-inset, inset + 1):
				if not cells.has(c + Vector2i(dx, dz)):
					ok = false
		if ok:
			return c
	return centers[room_index]


## Maximal straight runs of cells (from `src`) that have exactly one wall, all on the
## same side. Returns [[wall_dir, [cells in order]], ...]. Used for torches and shelves.
func wall_runs(src: Dictionary) -> Array:
	var by_dir := {}
	for c in src:
		var w := walls_of(c)
		if w.size() == 1:
			if not by_dir.has(w[0]):
				by_dir[w[0]] = {}
			by_dir[w[0]][c] = true
	var runs: Array = []
	for d in by_dir:
		var s: Dictionary = by_dir[d]
		var along := Vector2i(0, 1) if d.x != 0 else Vector2i(1, 0)
		var seen := {}
		for c in s:
			if seen.has(c):
				continue
			var st: Vector2i = c
			while s.has(st - along):
				st -= along
			var run: Array[Vector2i] = []
			var p := st
			while s.has(p):
				run.append(p)
				seen[p] = true
				p += along
			runs.append([d, run])
	return runs
