class_name RuinBlocks
## Stretchable stone (2026-12-15): chamfered blocks of any size, built in code, for the
## movement space inside rooms (platforms, kick walls, slide slabs, spans), which is laid out
## by movement rules rather than the architecture's bay grid. The stone is the room's own,
## mapped by world triplanar like the walls, so a block of any size keeps the texture's scale.
## Shading goes in the vertex colours (the kit material uses them): tops pale, sides mid,
## undersides dark, so a top you can stand on always reads as one.
##
## Measured reach these are spaced to (tools/qa/reach_test.gd, 2026-12-15), same-height gaps:
##   running jump 6.0 m (5.8 m to be safe), slide jump 6.0 m, dash, slide, jump 10.0 m,
##   dash jump 12.8 m, dash jump + air dash 14.0 m, a slide off a 25-degree slab 3 m high
##   then a jump 8.9 m; a dash jump landed into a slide slides on 9.8 m before dropping
##   under run speed. Wall kicks: tools/qa/ledge_path_test.gd.

const CHAMFER := 0.035
const TOP := Color(1.0, 1.0, 1.0)
const SIDE := Color(0.78, 0.78, 0.78)
const UNDER := Color(0.55, 0.55, 0.55)


## Add a block to st (centred on xf's origin, size its full extents in xf's axes) and return
## its collision box: [BoxShape3D, Transform3D]. st must take colours and normals.
static func block(st: SurfaceTool, xf: Transform3D, size: Vector3) -> Array:
	if st.has_meta("works"):                                # (the waterworks: rough stones in its place)
		RuinWorks.heap(st.get_meta("works"), xf, size)
		var bare := BoxShape3D.new()
		bare.size = size
		return [bare, Transform3D(xf.basis.orthonormalized(), xf.origin)]
	var h := size * 0.5
	var c := Vector3(minf(CHAMFER, h.x * 0.5), minf(CHAMFER, h.y * 0.5), minf(CHAMFER, h.z * 0.5))
	var hi := h - c
	# a point on the chamfered shell: the inner box's corner (signs s), pushed out along one axis
	var pt := func(s: Vector3, axis: int) -> Vector3:
		var p := Vector3(s.x * hi.x, s.y * hi.y, s.z * hi.z)
		p[axis] += s[axis] * c[axis]
		return p
	var faces := []
	for a in 3:                                             # the six faces
		var b := (a + 1) % 3
		var d := (a + 2) % 3
		for sa in [-1.0, 1.0]:
			var q := []
			for sb_sd in [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]]:
				var s := Vector3.ZERO
				s[a] = sa
				s[b] = sb_sd[0]
				s[d] = sb_sd[1]
				q.append(pt.call(s, a))
			faces.append(q)
	for a in 3:                                             # the twelve edge chamfers
		var b := (a + 1) % 3
		var d := (a + 2) % 3
		for sa in [-1.0, 1.0]:
			for sb in [-1.0, 1.0]:
				var q := []
				for sd in [-1.0, 1.0]:
					var s := Vector3.ZERO
					s[a] = sa
					s[b] = sb
					s[d] = sd
					q.append(pt.call(s, a))
				for sd in [1.0, -1.0]:
					var s := Vector3.ZERO
					s[a] = sa
					s[b] = sb
					s[d] = sd
					q.append(pt.call(s, b))
				faces.append(q)
	for sx in [-1.0, 1.0]:                                  # the eight corners
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var s := Vector3(sx, sy, sz)
				faces.append([pt.call(s, 0), pt.call(s, 1), pt.call(s, 2)])
	var basis := xf.basis.orthonormalized()
	for q: Array in faces:
		var cen := Vector3.ZERO
		for p: Vector3 in q:
			cen += p
		cen /= q.size()
		var n: Vector3 = (q[1] - q[0]).cross(q[2] - q[0]).normalized()
		if n.dot(cen) < 0.0:                                # face out
			q.reverse()
			n = -n
		var wn: Vector3 = (basis * n).normalized()
		var col := TOP if wn.y > 0.7 else (UNDER if wn.y < -0.7 else SIDE)
		for t in range(1, q.size() - 1):
			for p: Vector3 in [q[0], q[t + 1], q[t]]:
				st.set_normal(wn)
				st.set_color(col)
				st.add_vertex(xf * p)
	var box := BoxShape3D.new()
	box.size = size
	return [box, Transform3D(basis, xf.origin)]


## A block standing on the ground: its top at `top`, its footprint centred on at (x, z),
## turned yaw about Y. Returns the collision box like block().
static func slab(st: SurfaceTool, at: Vector3, size: Vector3, top: float, yaw: float = 0.0) -> Array:
	var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, top - size.y * 0.5, at.z))
	return block(st, xf, size)


## A slab tilted down along its length (pitch in degrees), for sliding: `high` is the middle
## of its upper end's top edge, it runs `length` down along dir (horizontal) and is `width`
## across. Returns the collision box like block().
static func ramp(st: SurfaceTool, high: Vector3, dir: Vector3, length: float, width: float, pitch: float, thick: float = 0.6) -> Array:
	var d := Vector3(dir.x, 0, dir.z).normalized()
	var a := deg_to_rad(pitch)
	var down := (d * cos(a) - Vector3.UP * sin(a)).normalized()       # along the slab's top, downhill
	var across := Vector3.UP.cross(d).normalized()
	var up := down.cross(across).normalized()
	if up.y < 0.0:
		up = -up
		across = -across
	var basis := Basis(across, up, down)                              # (never mirrored: navigation wouldn't walk on it)
	var centre := high + down * length * 0.5 - up * thick * 0.5
	return block(st, Transform3D(basis, centre), Vector3(width, thick, length))
