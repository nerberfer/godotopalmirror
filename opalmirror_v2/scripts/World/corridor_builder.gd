extends RefCounted
class_name CorridorBuilder
## Builds every corridor cell from plain geometry in the floor theme's textures
## (it used to be GridMap tiles, which only come at one height). Each cell has its
## own floor height (cell_y), so corridors can sit at a room's level and climb with
## stairs between rooms.
##
## Look matches the old tile kit: walls up to 3.0 m, then a bevel leaning half a cell
## in up to the 3.75 m ceiling (TallRoom's doorway corners fill against that bevel).
## Floors and walls go under `parent` (the NavigationRegion, so the navmesh bakes
## them); ceilings go on their own body under `ceil_parent`, so the navmesh never
## mistakes a ceiling's top for floor. Both collide on layer 1 (world).

const WALL_TOP := 3.0          # where the bevel starts
const CEIL := 3.75             # ceiling height over the floor (2.5 tile units * 1.5)
const BEVEL_IN := 0.75         # how far the bevel leans in (half a cell)


## cells: corridor cells to build. tall: cells belonging to rooms (TallRoom builds those).
## cell_y: floor height per cell (missing = 0). ramps: corridor stair cells
## {cell: {"u", "lo", "hi", "stairs"}} (same format as RoomLayout's).
static func build(parent: Node3D, ceil_parent: Node3D, gen: DungeonGenerator, cells: Array, tall: Dictionary,
		to_world: Callable, s: float, cell_y: Dictionary = {}, ramps: Dictionary = {}, ceil_y: Dictionary = {}) -> void:
	var floor_st := TallRoom._begin()
	var wall_st := TallRoom._begin()
	var ceil_st := TallRoom._begin()
	var coll_st := TallRoom._begin()
	var tread_st := TallRoom._begin()
	var riser_st := TallRoom._begin()
	var h := s * 0.5
	var own := {}
	for c in cells:
		own[c] = true
	for c: Vector2i in cells:
		var p: Vector3 = to_world.call(c)
		p.y = 0.0
		var fy := _floor_y(cell_y, ramps, c)
		var x0 := p.x - h
		var x1 := p.x + h
		var z0 := p.z - h
		var z1 := p.z + h
		# floor (a slope on stair cells, with visible steps over it)
		var corners: Array[Vector3] = [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)]
		for k in 4:
			var cv: Vector3 = corners[k]
			cv.y = SplitLevel.height_at(cell_y, ramps, c, p, cv, s)
			corners[k] = cv
		if ramps.has(c):
			TallRoom._quad(coll_st, corners[0], corners[1], corners[2], corners[3], Vector3.UP)
			TallRoom._stairs(tread_st, riser_st, gen, cell_y, ramps, c, p, h, s)
		else:
			TallRoom._quad(floor_st, corners[0], corners[1], corners[2], corners[3], Vector3.UP)
		# ceiling: above the cell's highest point
		var top := maxf(maxf(corners[0].y, corners[1].y), maxf(corners[2].y, corners[3].y)) + CEIL
		if ceil_y.has(c):
			top = float(ceil_y[c])          # a climbing corridor: one flat ceiling over the whole climb
		TallRoom._quad(ceil_st, Vector3(x0, top, z0), Vector3(x0, top, z1), Vector3(x1, top, z1), Vector3(x1, top, z0), Vector3.DOWN)
		for d: Vector2i in DungeonGenerator.DIRS4:
			var n: Vector2i = c + d
			if not gen.cells.has(n):
				_wall_bevel(wall_st, p, d, h, fy, top)
			elif own.has(n):
				var ny := _floor_y(cell_y, ramps, n)
				var ntop := ny + CEIL if not ramps.has(n) else maxf(float(ramps[n].lo), float(ramps[n].hi)) + CEIL
				if ceil_y.has(n):
					ntop = float(ceil_y[n])
				# a step between neighbouring corridor floors (stair sides are built by _stairs),
				# and between their ceilings
				if not ramps.has(c) and not ramps.has(n) and ny > fy + 0.01:
					TallRoom._wall(wall_st, p, d, h, fy, ny)
				if ntop > top + 0.01:
					TallRoom._wall(wall_st, p, d, h, top, ntop)
			# a room cell: TallRoom builds the doorway (lintel and corners)
	_commit(parent, [[floor_st, PropMesh.floor_stone, true], [wall_st, PropMesh.stone, true], [coll_st, null, true],
			[tread_st, PropMesh.floor_stone, false], [riser_st, PropMesh.stone, false]])
	_commit(ceil_parent, [[ceil_st, PropMesh.ceiling, true]])


static func _floor_y(cell_y: Dictionary, ramps: Dictionary, c: Vector2i) -> float:
	if ramps.has(c):
		return float(ramps[c].lo)
	return float(cell_y.get(c, 0.0))


## Outer wall of a corridor cell: straight up to WALL_TOP, then leaning in to the ceiling.
static func _wall_bevel(st: SurfaceTool, p: Vector3, d: Vector2i, h: float, fy: float, top: float) -> void:
	var nrm := Vector3(-d.x, 0, -d.y)
	var edge := p + Vector3(d.x, 0, d.y) * h
	var side := Vector3(d.y, 0, d.x) * h
	var y_bevel := top - (CEIL - WALL_TOP)
	TallRoom._quad(st, edge - side + Vector3.UP * fy, edge + side + Vector3.UP * fy,
			edge + side + Vector3.UP * y_bevel, edge - side + Vector3.UP * y_bevel, nrm)
	var inner := edge + nrm * BEVEL_IN
	var bn := (nrm + Vector3.DOWN).normalized()
	TallRoom._quad(st, edge - side + Vector3.UP * y_bevel, edge + side + Vector3.UP * y_bevel,
			inner + side + Vector3.UP * top, inner - side + Vector3.UP * top, bn)


## Meshes + one trimesh collider on a StaticBody (layer 1) under `parent`.
static func _commit(parent: Node3D, parts: Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	parent.add_child(body)
	var faces := PackedVector3Array()
	for part in parts:
		var mesh: ArrayMesh = (part[0] as SurfaceTool).commit()
		if mesh.get_surface_count() == 0:
			continue
		if part[1] != null:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = part[1]
			body.add_child(mi)
		if part[2]:
			faces.append_array(mesh.get_faces())
	if faces.is_empty():
		return body
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	return body
