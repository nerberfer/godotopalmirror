extends RefCounted
class_name TallRoom
## Builds a room with a high ceiling (for platforms) out of plain geometry,
## instead of GridMap tiles: the tile kit's pieces each include a ceiling at
## 3.75 m, so they can't be stacked.
## Floor, walls and ceiling use the floor theme's own pixel textures (PropMesh
## materials, mapped in world space at the walls' texel density). Above every
## doorway a "lintel" wall fills the gap between the corridor's normal ceiling
## and this room's high one. One trimesh collider covers it all (and the navmesh
## bakes from it like any other wall).

const HEIGHT := 6.0
const LOW_CEILING := 3.75     # normal tile ceiling: 2.5 tile units * 1.5 scale


## cell_h: ceiling height of every tall-room cell, so where two rooms touch only the
## difference in height gets a wall (and no corridor-mouth fill).
## split: optional SplitLevel layout for this room ({"levels": .., "ramps": ..}):
## raised / sunken cells and ramps, with cliff faces wherever neighbouring floors differ.
## ceil_parent: if set, the ceiling goes on its own body there (not under the
## NavigationRegion, so the navmesh can't walk on top of it); the body is in the
## returned body's "ceiling" meta.
## door_y: corridor cell outside a doorway -> its floor height relative to this room's
## floor (the room is built at 0; dungeon.gd lifts it to its base height). A raised
## doorway gets wall below it as well as above.
## style: "angled" (built rooms: clean 45-degree walls at the corners) or "cave" (the
## same, with the outer walls bulging and leaning, drawn rough; collision stays flat).
static func build(parent: Node3D, gen: DungeonGenerator, i: int, to_world: Callable, s: float, height: float = HEIGHT, cell_h: Dictionary = {}, split: Dictionary = {}, ceil_parent: Node3D = null, door_y: Dictionary = {}, style: String = "angled") -> StaticBody3D:
	var own: Dictionary = gen.room_cells[i]
	var levels: Dictionary = split.get("levels", {})
	var ramps: Dictionary = split.get("ramps", {})
	var floor_st := _begin()
	var wall_st := _begin()
	var ceil_st := _begin()
	var coll_st := _begin()          # stairs: an invisible ramp you actually walk on
	var tread_st := _begin()         # stairs: the steps you see (not collided with)
	var riser_st := _begin()
	var rough_st := _begin()         # cave walls: the bumpy surface you see (collision is the flat one in coll_st)
	var cave := style == "cave"
	var h := s * 0.5
	# single-cell pillars to build round: standing alone on level floor, taller than it
	var pillars := {}
	for c in split.get("round", {}):
		if ramps.has(c):
			continue
		var base := INF
		var ok := true
		for d in DungeonGenerator.DIRS4:
			var n: Vector2i = c + d
			if not own.has(n) or ramps.has(n):
				ok = false
				break
			var nl := float(levels.get(n, 0.0))
			if base == INF:
				base = nl
			elif absf(nl - base) > 0.01:
				ok = false
				break
		if ok and float(levels.get(c, 0.0)) - base > 0.3:
			pillars[c] = base
	# rounded tier / pit corners (see _round_corners)
	var rc := _round_corners(own, levels, ramps, pillars, to_world, h)
	var cut_tops: Dictionary = rc[0]
	var edge_trims: Dictionary = rc[1]
	for e in rc[2]:
		_round_piece(floor_st, wall_st, e, h * 0.8)
	for c in own:
		var p: Vector3 = to_world.call(c)
		p.y = 0.0
		var x0 := p.x - h
		var x1 := p.x + h
		var z0 := p.z - h
		var z1 := p.z + h
		var corners: Array[Vector3] = [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)]
		for k in 4:
			var cv: Vector3 = corners[k]
			cv.y = float(pillars[c]) if pillars.has(c) else SplitLevel.height_at(levels, ramps, c, p, cv, s)
			corners[k] = cv
		var fn := (corners[2] - corners[0]).cross(corners[1] - corners[3]).normalized()
		if fn.y < 0.0:
			fn = -fn
		# an outer corner: half the cell is floor, a diagonal wall closes it off
		var ch: Vector2i = gen.chamfer.get(c, Vector2i.ZERO)
		var chamfered: bool = ch != Vector2i.ZERO and not ramps.has(c) and not pillars.has(c) and not cut_tops.has(c) \
				and float(levels.get(c, 0.0)) > -1.0 and not split.get("decks", {}).has(c)
		if chamfered:
			var q := Vector3(p.x - ch.x * h, corners[0].y, p.z - ch.y * h)       # the inner corner
			var a := q + Vector3(ch.x * 2.0 * h, 0, 0)
			var b := q + Vector3(0, 0, ch.y * 2.0 * h)
			_tri(floor_st, q, a, b, Vector3.UP)
			_quad(ceil_st, Vector3(x0, height, z0), Vector3(x0, height, z1), Vector3(x1, height, z1), Vector3(x1, height, z0), Vector3.DOWN)
			var nrm := -Vector3(ch.x, 0, ch.y).normalized()
			_outer(wall_st, coll_st, rough_st, cave, a, b, q.y, height, nrm)
			for d in DungeonGenerator.DIRS4:
				var n: Vector2i = c + d
				if d == Vector2i(ch.x, 0) or d == Vector2i(0, ch.y):
					continue
				if own.has(n) and not pillars.has(n):
					_cliff(wall_st, levels, ramps, c, n, p, d, h, s, edge_trims.get(Vector4i(c.x, c.y, d.x, d.y), []), h * 0.8)
			continue
		if ramps.has(c) and bool(ramps[c].get("stairs", false)):
			_quad(coll_st, corners[0], corners[1], corners[2], corners[3], fn)
			_stairs(tread_st, riser_st, gen, levels, ramps, c, p, h, s)
		elif cut_tops.has(c):
			_cut_top(floor_st, p, h, corners[0].y, cut_tops[c], h * 0.8)
		else:
			_quad(floor_st, corners[0], corners[1], corners[2], corners[3], fn)
		_quad(ceil_st, Vector3(x0, height, z0), Vector3(x0, height, z1), Vector3(x1, height, z1), Vector3(x1, height, z0), Vector3.DOWN)
		if pillars.has(c):
			_cylinder(wall_st, floor_st, p, h * 0.92, float(pillars[c]), float(levels[c]), 12, true)
		var cmin := minf(minf(corners[0].y, corners[1].y), minf(corners[2].y, corners[3].y))
		_soften_corners(wall_st, gen, own, levels, ramps, c, p, h, s, height, cmin)
		for d in DungeonGenerator.DIRS4:
			var n: Vector2i = c + d
			var y0 := 0.0
			if not gen.cells.has(n):
				# outer wall: from the lowest point of this edge up
				var ea := _edge_pts(p, d, h)
				y0 = minf(SplitLevel.height_at(levels, ramps, c, p, ea[0], s), SplitLevel.height_at(levels, ramps, c, p, ea[1], s))
			if gen.cells.has(n):
				if own.has(n):
					if not pillars.has(n):          # round pillars build their own sides
						_cliff(wall_st, levels, ramps, c, n, p, d, h, s, edge_trims.get(Vector4i(c.x, c.y, d.x, d.y), []), h * 0.8)
					continue
				if cell_h.has(n):
					# another tall room: open below its ceiling, wall above it (if we're taller)
					var other: float = cell_h[n]
					if other >= height - 0.01:
						continue
					y0 = other - 0.02
				else:
					var dy := float(door_y.get(n, 0.0))
					var fl := minf(SplitLevel.height_at(levels, ramps, c, p, _edge_pts(p, d, h)[0], s),
							SplitLevel.height_at(levels, ramps, c, p, _edge_pts(p, d, h)[1], s))
					if dy > fl + 0.01:
						_wall(wall_st, p, d, h, fl, dy)     # under a raised doorway
					y0 = dy + LOW_CEILING - 0.02     # doorway: only the part above the corridor's ceiling
					_doorway_corners(wall_st, gen, p, c, d, h, s, dy)
			if not gen.cells.has(n):
				var ep := _edge_pts(p, d, h)
				_outer(wall_st, coll_st, rough_st, cave, ep[0], ep[1], y0, height, Vector3(-d.x, 0, -d.y))
			else:
				_wall(wall_st, p, d, h, y0, height)
	_decks(floor_st, wall_st, ceil_st, split, own, levels, ramps, to_world, h)
	_deck_flights(coll_st, tread_st, riser_st, wall_st, gen, split, own, to_world, h, s)
	_plats(floor_st, wall_st, split, to_world, h)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	parent.add_child(body)
	var faces := PackedVector3Array()
	# [surface, material (null = collision only), collides?]
	var parts: Array = [[floor_st, PropMesh.floor_stone, true], [wall_st, PropMesh.stone, true],
			[coll_st, null, true], [tread_st, PropMesh.floor_stone, false], [riser_st, PropMesh.stone, false],
			[rough_st, PropMesh.stone, false]]
	if ceil_parent:
		body.set_meta("ceiling", CorridorBuilder._commit(ceil_parent, [[ceil_st, PropMesh.ceiling, true]]))
	else:
		parts.append([ceil_st, PropMesh.ceiling, true])
	for tri in parts:
		var mesh: ArrayMesh = (tri[0] as SurfaceTool).commit()
		if mesh.get_surface_count() == 0:
			continue
		if tri[1] != null:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = tri[1]
			body.add_child(mi)
		if tri[2]:
			faces.append_array(mesh.get_faces())
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	return body


## Decks (walkways with open floor underneath): a slab per cell (top, underside, and
## sides where it ends), low rails on the edges RoomLayout picked, and square support
## posts down to the floor. All of it collides, so the navmesh walks the tops and
## routes around the posts underneath.
const RAIL_H := 0.55
const RAIL_T := 0.1
const POST_R := 0.18

static func _decks(floor_st: SurfaceTool, wall_st: SurfaceTool, ceil_st: SurfaceTool, split: Dictionary, own: Dictionary,
		levels: Dictionary, ramps: Dictionary, to_world: Callable, h: float) -> void:
	var decks: Dictionary = split.get("decks", {})
	var flights: Dictionary = split.get("deck_ramps", {})
	if decks.is_empty():
		return
	var rails: Dictionary = split.get("rails", {})
	var posts: Dictionary = split.get("posts", {})
	var thick := RoomLayout.DECK_THICK
	for c: Vector2i in decks:
		var top := float(decks[c])
		var bot := top - thick
		var p: Vector3 = to_world.call(c)
		p.y = 0.0
		var x0 := p.x - h
		var x1 := p.x + h
		var z0 := p.z - h
		var z1 := p.z + h
		_quad(floor_st, Vector3(x0, top, z0), Vector3(x1, top, z0), Vector3(x1, top, z1), Vector3(x0, top, z1), Vector3.UP)
		_quad(ceil_st, Vector3(x0, bot, z0), Vector3(x0, bot, z1), Vector3(x1, bot, z1), Vector3(x1, bot, z0), Vector3.DOWN)
		for d in DungeonGenerator.DIRS4:
			var n: Vector2i = c + d
			if not own.has(n):
				continue                   # the room's wall
			if decks.has(n) and absf(float(decks[n]) - top) < 0.01:
				continue
			if ramps.has(n) and (ramps[n].u as Vector2i) == -d and absf(float(ramps[n].hi) - top) < 0.01:
				continue                   # its stairs come up here
			if flights.has(n) and (absf(float(flights[n].hi) - top) < 0.01 or absf(float(flights[n].lo) - top) < 0.01) \
					and ((flights[n].u as Vector2i) == d or (flights[n].u as Vector2i) == -d):
				continue                   # a flight in the air carries on from here
			_wall(wall_st, p, d, h, bot, top)
			if rails.has(Vector4i(c.x, c.y, d.x, d.y)):
				_rail(wall_st, p, d, h, top)
		if posts.has(c):
			var fy := float(levels.get(c, 0.0))
			for d in DungeonGenerator.DIRS4:
				var face := p + Vector3(d.x, 0, d.y) * POST_R
				var side := Vector3(d.y, 0, d.x) * POST_R
				_quad(wall_st, face - side + Vector3.UP * fy, face + side + Vector3.UP * fy,
						face + side + Vector3.UP * bot, face - side + Vector3.UP * bot, Vector3(d.x, 0, d.y))


## Flights of stairs in the air (the Vertical Shaft's walkway): a sloped walking surface
## with steps drawn on it, a sloped underside DECK_THICK below, and thin side faces
## between the two (no wall down to the floor: it's open underneath).
static func _deck_flights(coll_st: SurfaceTool, tread_st: SurfaceTool, riser_st: SurfaceTool, wall_st: SurfaceTool,
		gen: DungeonGenerator, split: Dictionary, own: Dictionary, to_world: Callable, h: float, s: float) -> void:
	var flights: Dictionary = split.get("deck_ramps", {})
	if flights.is_empty():
		return
	var decks: Dictionary = split.get("decks", {})
	var thick := RoomLayout.DECK_THICK
	# side faces of the steps stop at the slab: tell _stairs every neighbour is "high"
	var fake := {}
	for c: Vector2i in flights:
		for d: Vector2i in DungeonGenerator.DIRS4:
			var n: Vector2i = c + d
			fake[n] = float(decks[n]) if decks.has(n) else 1000.0
	for c: Vector2i in flights:
		var p: Vector3 = to_world.call(c)
		p.y = 0.0
		var x0 := p.x - h
		var x1 := p.x + h
		var z0 := p.z - h
		var z1 := p.z + h
		var corners: Array[Vector3] = [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)]
		for k in 4:
			var cv: Vector3 = corners[k]
			cv.y = SplitLevel.height_at({}, flights, c, p, cv, s)
			corners[k] = cv
		_quad(coll_st, corners[0], corners[1], corners[2], corners[3], Vector3.UP)
		_stairs(tread_st, riser_st, gen, fake, flights, c, p, h, s)
		var down := Vector3.DOWN * thick
		_quad(wall_st, corners[0] + down, corners[3] + down, corners[2] + down, corners[1] + down, Vector3.DOWN)
		# slab edges where it isn't joined to more walkway
		var edges := [[0, 1, Vector2i(0, -1)], [1, 2, Vector2i(1, 0)], [2, 3, Vector2i(0, 1)], [3, 0, Vector2i(-1, 0)]]
		for e in edges:
			var n: Vector2i = c + (e[2] as Vector2i)
			if not own.has(n) or flights.has(n) or decks.has(n):
				continue
			var a: Vector3 = corners[e[0]]
			var b: Vector3 = corners[e[1]]
			_quad(wall_st, a + down, b + down, b, a, Vector3(float(e[2].x), 0, float(e[2].y)))


## Floating platforms (the Vertical Shaft): a slab per platform, PLAT_THICK deep, sides
## wherever the platform ends.
static func _plats(floor_st: SurfaceTool, wall_st: SurfaceTool, split: Dictionary, to_world: Callable, h: float) -> void:
	for pl in split.get("plats", []):
		var top := float(pl.top)
		var bot := top - RoomLayout.PLAT_THICK
		var cells := {}
		for c in pl.cells:
			cells[c] = true
		for c: Vector2i in cells:
			var p: Vector3 = to_world.call(c)
			p.y = 0.0
			var x0 := p.x - h
			var x1 := p.x + h
			var z0 := p.z - h
			var z1 := p.z + h
			_quad(floor_st, Vector3(x0, top, z0), Vector3(x1, top, z0), Vector3(x1, top, z1), Vector3(x0, top, z1), Vector3.UP)
			_quad(wall_st, Vector3(x0, bot, z0), Vector3(x0, bot, z1), Vector3(x1, bot, z1), Vector3(x1, bot, z0), Vector3.DOWN)
			for d: Vector2i in DungeonGenerator.DIRS4:
				if not cells.has(c + d):
					_wall(wall_st, p, d, h, bot, top)


## A low rail along the `d` edge of a deck cell (a thin solid bar on the slab's lip).
static func _rail(st: SurfaceTool, p: Vector3, d: Vector2i, h: float, top: float) -> void:
	var dv := Vector3(d.x, 0, d.y)
	var side := Vector3(d.y, 0, d.x) * h
	var outer := p + dv * h
	var inner := p + dv * (h - RAIL_T)
	var y1 := top + RAIL_H
	# inner face, outer face, top
	_quad(st, inner - side + Vector3.UP * top, inner + side + Vector3.UP * top,
			inner + side + Vector3.UP * y1, inner - side + Vector3.UP * y1, -dv)
	_quad(st, outer - side + Vector3.UP * top, outer + side + Vector3.UP * top,
			outer + side + Vector3.UP * y1, outer - side + Vector3.UP * y1, dv)
	_quad(st, inner - side + Vector3.UP * y1, inner + side + Vector3.UP * y1,
			outer + side + Vector3.UP * y1, outer - side + Vector3.UP * y1, Vector3.UP)


## An outer wall from a to b (horizontal ends, any direction), y0 up to y1, facing nrm.
## Built rooms: a flat face. Caves: a flat face for collision only, and a bumpy one you
## see, pushed into the room by smooth noise (never out, so no seams at the floor), easing
## to flat at both ends so walls still meet cleanly at the corners.
const ROUGH_AMP := 0.18        # small enough that torches and decals on the wall stay in front
const ROUGH_ROW := 0.75
static func _outer(wall_st: SurfaceTool, coll_st: SurfaceTool, rough_st: SurfaceTool, cave: bool,
		a: Vector3, b: Vector3, y0: float, y1: float, nrm: Vector3) -> void:
	var a0 := Vector3(a.x, y0, a.z)
	var b0 := Vector3(b.x, y0, b.z)
	if not cave:
		_quad(wall_st, a0, b0, Vector3(b.x, y1, b.z), Vector3(a.x, y1, a.z), nrm)
		return
	_quad(coll_st, a0, b0, Vector3(b.x, y1, b.z), Vector3(a.x, y1, a.z), nrm)
	var cols := 3
	var rows := maxi(1, ceili((y1 - y0) / ROUGH_ROW))
	var grid: Array = []
	for r in rows + 1:
		var y := lerpf(y0, y1, float(r) / rows)
		var row: Array = []
		for k in cols + 1:
			var u := float(k) / cols
			var pt := a.lerp(b, u)
			pt.y = y
			var taper := sin(u * PI)
			var bump := (0.5 + 0.5 * sin(pt.x * 1.7 + pt.z * 2.3 + y * 1.1) * cos(pt.x * 0.9 - pt.z * 1.3 + y * 0.6)) * ROUGH_AMP * taper
			row.append(pt + nrm * bump)
		grid.append(row)
	for r in rows:
		for k in cols:
			var p00: Vector3 = grid[r][k]
			var p01: Vector3 = grid[r][k + 1]
			var p11: Vector3 = grid[r + 1][k + 1]
			var p10: Vector3 = grid[r + 1][k]
			var fn := (p01 - p00).cross(p10 - p00).normalized()
			if fn.dot(nrm) < 0.0:
				fn = -fn
			_quad(rough_st, p00, p01, p11, p10, fn)


## Visible steps over a stair cell (its collision is the smooth ramp under them):
## treads at the ramp's height mid-step, risers facing downhill, and side faces where
## the floor beside the stairs is lower.
const STEP_RISE := 0.25

static func _stairs(tread: SurfaceTool, riser: SurfaceTool, gen: DungeonGenerator, levels: Dictionary, ramps: Dictionary,
		c: Vector2i, p: Vector3, h: float, s: float) -> void:
	var r: Dictionary = ramps[c]
	var u2: Vector2i = r.u
	var lo: float = r.lo
	var hi: float = r.hi
	var n := maxi(2, roundi((hi - lo) / STEP_RISE))
	var U := Vector3(u2.x, 0, u2.y)
	var S := Vector3(u2.y, 0, u2.x)            # across the stairs
	var ys: Array[float] = []
	for k in n:
		ys.append(lo + (hi - lo) * (k + 0.5) / n)
	for k in n:
		var t0 := -h + 2.0 * h * k / n
		var t1 := -h + 2.0 * h * (k + 1) / n
		var y: float = ys[k]
		var a := p + U * t0 - S * h + Vector3.UP * y
		var b := p + U * t0 + S * h + Vector3.UP * y
		var c2 := p + U * t1 + S * h + Vector3.UP * y
		var d := p + U * t1 - S * h + Vector3.UP * y
		_quad_up(tread, a, b, c2, d)
	# risers at each step edge (the first and last meet the neighbours' heights)
	for k in n + 1:
		var t := -h + 2.0 * h * k / n
		var y0: float = lo if k == 0 else ys[k - 1]
		var y1: float = hi if k == n else ys[k]
		if y1 - y0 < 0.01:
			continue
		var e := p + U * t
		_quad(riser, e - S * h + Vector3.UP * y0, e + S * h + Vector3.UP * y0,
			e + S * h + Vector3.UP * y1, e - S * h + Vector3.UP * y1, -U)
	# sides: from the lower of (ramp line, neighbour floor) up to each tread
	for sd: float in [1.0, -1.0]:
		var side_d := Vector2i(roundi(S.x * sd), roundi(S.z * sd))
		var nb: Vector2i = c + side_d
		if not gen.cells.has(nb):
			continue
		if ramps.has(nb):
			var o: Dictionary = ramps[nb]
			if o.u == u2 and absf(float(o.lo) - lo) < 0.01 and absf(float(o.hi) - hi) < 0.01:
				continue
		var nh := SplitLevel.height_at(levels, ramps, nb, p + S * sd * (h * 2.0), p + S * sd * h, s)
		var nrm := S * sd
		for k in n:
			var y: float = ys[k]
			var bot := minf(nh, lo + (hi - lo) * float(k) / n)
			if y - bot < 0.01:
				continue
			var t0 := -h + 2.0 * h * k / n
			var t1 := -h + 2.0 * h * (k + 1) / n
			var e := p + S * sd * (h - 0.01)
			_quad(riser, e + U * t0 + Vector3.UP * bot, e + U * t1 + Vector3.UP * bot,
				e + U * t1 + Vector3.UP * y, e + U * t0 + Vector3.UP * y, nrm)


## Softer rooms: every inside corner where two outer walls meet gets a rounded cove
## (a quarter circle, half a cell across), and every wall corner jutting into the room
## gets a round pilaster over its edge.
const CORNER_PAIRS := [[Vector2i(1, 0), Vector2i(0, 1)], [Vector2i(0, 1), Vector2i(-1, 0)],
	[Vector2i(-1, 0), Vector2i(0, -1)], [Vector2i(0, -1), Vector2i(1, 0)]]

static func _soften_corners(st: SurfaceTool, gen: DungeonGenerator, own: Dictionary, levels: Dictionary, ramps: Dictionary,
		c: Vector2i, p: Vector3, h: float, s: float, height: float, cmin: float) -> void:
	for pr in CORNER_PAIRS:
		var d1: Vector2i = pr[0]
		var d2: Vector2i = pr[1]
		var D1 := Vector3(d1.x, 0, d1.y)
		var D2 := Vector3(d2.x, 0, d2.y)
		var v := p + (D1 + D2) * h
		if not gen.cells.has(c + d1) and not gen.cells.has(c + d2):
			_cove(st, v, D1, D2, h * 0.8, cmin - 0.05, height)
		elif own.has(c + d1) and own.has(c + d2) and not gen.cells.has(c + d1 + d2):
			var y0 := SplitLevel.height_at(levels, ramps, c, p, v, s)
			y0 = minf(y0, SplitLevel.height_at(levels, ramps, c + d1, p + D1 * s, v, s))
			y0 = minf(y0, SplitLevel.height_at(levels, ramps, c + d2, p + D2 * s, v, s))
			_cylinder(st, null, v, 0.32, y0 - 0.02, height, 8, false)


## A cove filling an inside corner: quarter-circle face from wall 1 to wall 2.
static func _cove(st: SurfaceTool, v: Vector3, D1: Vector3, D2: Vector3, r: float, y0: float, y1: float) -> void:
	var ctr := v - (D1 + D2) * r
	var seg := 4
	for k in seg:
		var a0 := PI * 0.5 * k / seg
		var a1 := PI * 0.5 * (k + 1) / seg
		var p0 := ctr + D1 * r * cos(a0) + D2 * r * sin(a0)
		var p1 := ctr + D1 * r * cos(a1) + D2 * r * sin(a1)
		var n0 := -(D1 * cos(a0) + D2 * sin(a0))           # faces into the room
		var n1 := -(D1 * cos(a1) + D2 * sin(a1))
		_quad_smooth(st, Vector3(p0.x, y0, p0.z), Vector3(p1.x, y0, p1.z), Vector3(p1.x, y1, p1.z), Vector3(p0.x, y1, p0.z), n0, n1, n1, n0)


## An upright cylinder (sides into `side`, optional top cap into `top`).
static func _cylinder(side: SurfaceTool, top: SurfaceTool, ctr: Vector3, r: float, y0: float, y1: float, seg: int, cap: bool) -> void:
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		var o0 := Vector3(cos(a0), 0, sin(a0))
		var o1 := Vector3(cos(a1), 0, sin(a1))
		var p0 := ctr + o0 * r
		var p1 := ctr + o1 * r
		# smooth: each edge's normal points straight out from the axis, so the facets blend
		_quad_smooth(side, Vector3(p0.x, y0, p0.z), Vector3(p1.x, y0, p1.z), Vector3(p1.x, y1, p1.z), Vector3(p0.x, y1, p0.z), o0, o1, o1, o0)
		if cap and top != null:
			_tri(top, Vector3(ctr.x, y1, ctr.z), Vector3(p0.x, y1, p0.z), Vector3(p1.x, y1, p1.z), Vector3.UP)


## Rounded corners on raised tiers and pits. A corner vertex V of flat cell c is
##  - convex: c is higher and the 3 cells round V are one lower level -> the corner of
##    c's top is rounded off, and the piece cut away is floored at the low level;
##  - concave: c is lower and the 3 cells round V are one higher level -> a cove fills
##    the corner of c up to the high level.
## Returns [cut_tops {cell: [[V, D1, D2], ...]}, edge_trims {Vector4i(cell, d): [V...]},
## pieces [{V, D1, D2, lo, hi, convex}]].
static func _round_corners(own: Dictionary, levels: Dictionary, ramps: Dictionary, pillars: Dictionary, to_world: Callable, h: float) -> Array:
	var cut_tops := {}
	var trims := {}
	var pieces: Array = []
	for c in own:
		if ramps.has(c) or pillars.has(c):
			continue
		var lc := float(levels.get(c, 0.0))
		for pr in CORNER_PAIRS:
			var d1: Vector2i = pr[0]
			var d2: Vector2i = pr[1]
			var ring: Array = [c + d1, c + d2, c + d1 + d2]
			var other := INF
			var ok := true
			for q in ring:
				if not own.has(q) or ramps.has(q) or pillars.has(q):
					ok = false
					break
				var lq := float(levels.get(q, 0.0))
				if other == INF:
					other = lq
				elif absf(lq - other) > 0.01:
					ok = false
					break
			if not ok or absf(lc - other) < 0.3:
				continue
			var p: Vector3 = to_world.call(c)
			var D1 := Vector3(d1.x, 0, d1.y)
			var D2 := Vector3(d2.x, 0, d2.y)
			var v := Vector3(p.x, 0, p.z) + (D1 + D2) * h
			var convex := lc > other
			pieces.append({"v": v, "d1": D1, "d2": D2, "lo": minf(lc, other), "hi": maxf(lc, other), "convex": convex})
			if convex:
				if not cut_tops.has(c):
					cut_tops[c] = []
				cut_tops[c].append([v, D1, D2])
				# the faces between c and its two lower neighbours are built from their side
				for e in [[c + d1, -d1], [c + d2, -d2]]:
					var cell: Vector2i = e[0]
					var dd: Vector2i = e[1]
					var key := Vector4i(cell.x, cell.y, dd.x, dd.y)
					if not trims.has(key):
						trims[key] = []
					trims[key].append(v)
			else:
				for dd in [d1, d2]:
					var key := Vector4i(c.x, c.y, dd.x, dd.y)
					if not trims.has(key):
						trims[key] = []
					trims[key].append(v)
	return [cut_tops, trims, pieces]


## Points of the rounding arc at vertex v (quarter circle, centre v - (D1 + D2) * r).
static func _arc(v: Vector3, D1: Vector3, D2: Vector3, r: float, seg: int = 4) -> Array[Vector3]:
	var ctr := v - (D1 + D2) * r
	var out: Array[Vector3] = []
	for k in seg + 1:
		var a := PI * 0.5 * k / seg
		out.append(ctr + D1 * r * cos(a) + D2 * r * sin(a))
	return out


## The curved face and the little floor piece of one rounded corner.
static func _round_piece(floor_st: SurfaceTool, wall_st: SurfaceTool, e: Dictionary, r: float) -> void:
	var v: Vector3 = e.v
	var D1: Vector3 = e.d1
	var D2: Vector3 = e.d2
	var lo: float = e.lo
	var hi: float = e.hi
	var convex: bool = e.convex
	var arc := _arc(v, D1, D2, r)
	var ctr := v - (D1 + D2) * r
	# floor between the arc and the corner: low ground (convex cut) or the raised fill (cove)
	var fy := lo if convex else hi
	for k in arc.size() - 1:
		_tri(floor_st, Vector3(v.x, fy, v.z), Vector3(arc[k].x, fy, arc[k].z), Vector3(arc[k + 1].x, fy, arc[k + 1].z), Vector3.UP)
	for k in arc.size() - 1:
		var a := arc[k]
		var b := arc[k + 1]
		var na := Vector3(a.x - ctr.x, 0, a.z - ctr.z).normalized()
		var nb := Vector3(b.x - ctr.x, 0, b.z - ctr.z).normalized()
		if not convex:
			na = -na
			nb = -nb
		_quad_smooth(wall_st, Vector3(a.x, lo, a.z), Vector3(b.x, lo, b.z), Vector3(b.x, hi, b.z), Vector3(a.x, hi, a.z), na, nb, nb, na)


## A cell's top with some corners rounded off: a fan round the centre.
static func _cut_top(st: SurfaceTool, p: Vector3, h: float, y: float, cuts: Array, r: float) -> void:
	var pts: Array[Vector3] = []
	var signs := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for sg in signs:
		var corner := Vector3(p.x + sg.x * h, y, p.z + sg.y * h)
		var cut: Array = []
		for cu in cuts:
			var cv: Vector3 = cu[0]
			if absf(cv.x - corner.x) < 0.01 and absf(cv.z - corner.z) < 0.01:
				cut = cu
		if cut.is_empty():
			pts.append(corner)
		else:
			for q in _arc(cut[0], cut[1], cut[2], r):
				pts.append(Vector3(q.x, y, q.z))
	var ctr := Vector3(p.x, y, p.z)
	pts.sort_custom(func(a, b): return atan2(a.z - ctr.z, a.x - ctr.x) < atan2(b.z - ctr.z, b.x - ctr.x))
	for k in pts.size():
		var a := pts[k]
		var b := pts[(k + 1) % pts.size()]
		_tri(st, ctr, a, b, Vector3.UP)


## A level quad facing up, whatever order its corners come in.
static func _quad_up(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_quad(st, a, b, c, d, Vector3.UP)


static func _edge_pts(p: Vector3, d: Vector2i, h: float) -> Array[Vector3]:
	var edge := p + Vector3(d.x, 0, d.y) * h
	var side := Vector3(d.y, 0, d.x) * h
	return [edge - side, edge + side]


## Where a neighbour in the same room has a higher floor along the shared edge, a
## face from our floor up to theirs (facing us). Handles ramps (sloped edges).
static func _cliff(st: SurfaceTool, levels: Dictionary, ramps: Dictionary, c: Vector2i, n: Vector2i, p: Vector3, d: Vector2i, h: float, s: float,
		trims: Array = [], r: float = 0.0) -> void:
	if not levels.has(c) and not ramps.has(c) and not levels.has(n) and not ramps.has(n):
		return
	var e := _edge_pts(p, d, h)
	# a rounded corner at an end of this edge: the straight face stops short of it
	for t in trims:
		for k in 2:
			if (e[k] - (t as Vector3)).length() < 0.01:
				e[k] = e[k] + (e[1 - k] - e[k]).normalized() * r
	var pn := p + Vector3(d.x, 0, d.y) * (h * 2.0)
	var ma := SplitLevel.height_at(levels, ramps, c, p, e[0], s)
	var mb := SplitLevel.height_at(levels, ramps, c, p, e[1], s)
	var na := SplitLevel.height_at(levels, ramps, n, pn, e[0], s)
	var nb := SplitLevel.height_at(levels, ramps, n, pn, e[1], s)
	if na <= ma + 0.01 and nb <= mb + 0.01:
		return
	var nrm := Vector3(-d.x, 0, -d.y)
	_quad(st, Vector3(e[0].x, ma, e[0].z), Vector3(e[1].x, mb, e[1].z),
		Vector3(e[1].x, maxf(nb, mb), e[1].z), Vector3(e[0].x, maxf(na, ma), e[0].z), nrm)


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## Wall on the `d` side of a cell centred at p, facing back into the room.
static func _wall(st: SurfaceTool, p: Vector3, d: Vector2i, h: float, y0: float, y1: float) -> void:
	var nrm := Vector3(-d.x, 0, -d.y)
	var edge := p + Vector3(d.x, 0, d.y) * h
	var side := Vector3(d.y, 0, d.x) * h       # along the wall
	_quad(st, edge - side + Vector3.UP * y0, edge + side + Vector3.UP * y0,
		edge + side + Vector3.UP * y1, edge - side + Vector3.UP * y1, nrm)


## The tile kit's walls lean in at the top (a bevel from 2.0 to 2.5 tile units,
## reaching half a cell inward), so a corridor's mouth is peaked, not square.
## Fill the triangles between that bevel and the square lintel above it, on each
## side where the corridor cell has a wall.
static func _doorway_corners(st: SurfaceTool, gen: DungeonGenerator, p: Vector3, c: Vector2i, d: Vector2i, h: float, s: float, dy: float = 0.0) -> void:
	var nrm := Vector3(-d.x, 0, -d.y)
	var edge := p + Vector3(d.x, 0, d.y) * h
	var side := Vector3(d.y, 0, d.x) * h
	var lat := Vector2i(d.y, d.x)
	var lo := 2.0 * s - 0.02 + dy
	var hi := LOW_CEILING + dy
	var n: Vector2i = c + d
	if not gen.cells.has(n + lat):      # wall on the +side half
		_tri(st, edge + side + Vector3.UP * lo, edge + side + Vector3.UP * hi, edge + Vector3.UP * hi, nrm)
	if not gen.cells.has(n - lat):      # wall on the -side half
		_tri(st, edge - side + Vector3.UP * lo, edge + Vector3.UP * hi, edge - side + Vector3.UP * hi, nrm)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	_tri(st, a, b, c, n)
	_tri(st, a, c, d, n)


## A quad with a normal per corner (curved surfaces: cylinders, rounded corners).
static func _quad_smooth(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3) -> void:
	var avg := (na + nb + nc + nd).normalized()
	for t in [[a, b, c, na, nb, nc], [a, c, d, na, nc, nd]]:
		var p0: Vector3 = t[0]
		var p1: Vector3 = t[1]
		var p2: Vector3 = t[2]
		var n0: Vector3 = t[3]
		var n1: Vector3 = t[4]
		var n2: Vector3 = t[5]
		if (p1 - p0).cross(p2 - p0).dot(avg) > 0.0:
			var tp := p1
			p1 = p2
			p2 = tp
			var tn := n1
			n1 = n2
			n2 = tn
		st.set_normal(n0)
		st.add_vertex(p0)
		st.set_normal(n1)
		st.add_vertex(p1)
		st.set_normal(n2)
		st.add_vertex(p2)


## One triangle, wound clockwise as seen from the side its normal points to (Godot's
## front face). Our materials draw both sides and flip the normal on back faces, so a
## triangle wound the other way would be lit as if it faced into the rock: that was the
## blotchy, banded lighting on walls, cliffs, coves and pillars.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	for v in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(v)


## Raised block (terrace, dais, step) with a darker lip, solid to the floor.
static func block(parent: Node3D, centre: Vector3, size: Vector3, mat: Material = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	parent.add_child(body)
	body.global_position = centre + Vector3.UP * size.y * 0.5
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat if mat else PropMesh.stone
	body.add_child(mi)
	var lip := BoxMesh.new()
	lip.size = Vector3(size.x + 0.08, 0.12, size.z + 0.08)
	var li := MeshInstance3D.new()
	li.mesh = lip
	li.material_override = PropMesh.stone_dark
	li.position = Vector3(0, size.y * 0.5 - 0.05, 0)
	body.add_child(li)
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	return body
