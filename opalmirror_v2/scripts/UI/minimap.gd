extends Control
class_name Minimap
## Fog-of-war map.
## - Rooms are revealed whole the moment you step into them, together with the
##   first few cells of every corridor leaving them (so you can see the exits).
## - Corridors are revealed around you as you walk them.
## - Corner view follows the player, north up. Press M for the full map.
## Markers: you (arrow), the exit mirror once its room is seen, unopened chests.

const PX := 3                # image pixels per cell
const CORNER := Vector2(86, 86)
const STUB := 3              # corridor cells shown leading out of a revealed room

const C_ROOM := Color(0.24, 0.21, 0.3)
const C_ROOM_HI := Color(0.36, 0.31, 0.42)   # the room you're standing in
const C_CORR := Color(0.17, 0.155, 0.21)
const C_WALL := Color(0.74, 0.69, 0.82)
const C_SHADOW := Color(0.0, 0.0, 0.0, 0.55)
const C_BG := Color(0.035, 0.03, 0.055, 0.82)
const C_FRAME_OUT := Color(0.02, 0.015, 0.03)
const C_FRAME := Color(0.46, 0.4, 0.56)
const C_FRAME_HI := Color(0.72, 0.66, 0.82)
const C_PLAYER := Color(1.0, 0.93, 0.6)
const C_EXIT := Color(0.55, 0.92, 0.98)
const C_CHEST := Color(1.0, 0.76, 0.3)
const C_ENEMY := Color(0.95, 0.3, 0.26)
const C_ELITE := Color(1.0, 0.55, 0.2)
const C_OUTLINE := Color(0.02, 0.015, 0.03)

var gen: DungeonGenerator
var grid: GridMap
var portal: Node3D
var big := false

var _seen := {}          # cell -> true
var _room_of := {}       # cell -> room index
var _room_seen := {}     # room index -> true
var _stubs := {}         # room index -> corridor cells near it
var _last := Vector2i(-9999, -9999)
var _cur_room := -1
var _img: Image
var _tex: ImageTexture
var _lo := Vector2i.ZERO     # cell that maps to image pixel (PX, PX)
var _dirty := true
var _walls: Array[Vector2i] = []
const SHADOW_DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1)]


func setup(g: DungeonGenerator, gm: GridMap, exit_portal: Node3D, reveal_everything: bool) -> void:
	gen = g
	grid = gm
	portal = exit_portal
	_seen.clear()
	_room_of.clear()
	_room_seen.clear()
	_stubs.clear()
	_last = Vector2i(-9999, -9999)
	for i in gen.rooms.size():
		for c in gen.room_cells[i]:
			_room_of[c] = i
		_stubs[i] = _corridor_stub(i)
	if reveal_everything:
		for c in gen.cells:
			_seen[c] = true
	_cur_room = -1
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := Vector2i(-(1 << 20), -(1 << 20))
	for c in gen.cells:
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	if gen.cells.is_empty():
		lo = Vector2i.ZERO
		hi = Vector2i.ZERO
	_lo = lo
	var dims := (hi - lo + Vector2i(3, 3)) * PX
	_img = Image.create(dims.x, dims.y, false, Image.FORMAT_RGBA8)
	_tex = null
	_dirty = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_layout()


## Corridor cells within STUB steps of a room (BFS through corridors only).
func _corridor_stub(i: int) -> Array:
	var out: Array = []
	var dist := {}
	var queue: Array = []
	for c in gen.room_cells[i]:
		for d in DungeonGenerator.DIRS4:
			var n: Vector2i = c + d
			if gen.corridor_cells.has(n) and not dist.has(n):
				dist[n] = 1
				queue.append(n)
	var qi := 0
	while qi < queue.size():
		var c: Vector2i = queue[qi]
		qi += 1
		out.append(c)
		if dist[c] >= STUB:
			continue
		for d in DungeonGenerator.DIRS4:
			var n: Vector2i = c + d
			if gen.corridor_cells.has(n) and not dist.has(n):
				dist[n] = dist[c] + 1
				queue.append(n)
	return out


func toggle_big() -> void:
	big = not big
	if big:
		Sfx.play("map_open")
	_layout()


func _layout() -> void:
	if big:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		offset_left = 0
		offset_top = 0
		offset_right = 0
		offset_bottom = 0
	else:
		set_anchors_preset(Control.PRESET_TOP_RIGHT)
		offset_left = -CORNER.x - 6
		offset_right = -6
		offset_top = 22
		offset_bottom = 22 + CORNER.y
	queue_redraw()


func _process(_delta: float) -> void:
	if gen == null or grid == null:
		return
	var p := get_tree().get_first_node_in_group("Player") as Node3D
	if p == null:
		return
	var c := _cell_of(p.global_position)
	if c != _last:
		_last = c
		_reveal_at(c)
		var room: int = _room_of.get(c, -1)
		if room != _cur_room:
			_cur_room = room
			_dirty = true
	if _dirty:
		_rebuild()
	queue_redraw()


func _cell_of(pos: Vector3) -> Vector2i:
	var m := grid.local_to_map(grid.to_local(pos))
	return Vector2i(m.x, m.z)


func _cell_f(pos: Vector3) -> Vector2:
	var lp := grid.to_local(pos)
	return Vector2(lp.x / grid.cell_size.x, lp.z / grid.cell_size.z)


func _reveal_at(c: Vector2i) -> void:
	if _room_of.has(c):
		var i: int = _room_of[c]
		if not _room_seen.has(i):
			_room_seen[i] = true
			_dirty = true
			for rc in gen.room_cells[i]:
				_seen[rc] = true
			for sc in _stubs[i]:
				_seen[sc] = true
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var n := c + Vector2i(dx, dz)
			if gen.cells.has(n) and not _seen.has(n):
				_seen[n] = true
				_dirty = true


## Paints every seen cell into a small image: floor, then a crisp 1px wall wherever
## floor meets rock (concave corners filled), then a soft shadow just outside it.
func _rebuild() -> void:
	_dirty = false
	_img.fill(Color(0, 0, 0, 0))
	var w := _img.get_width()
	var h := _img.get_height()
	for c in _seen:
		var col: Color = C_CORR
		if _room_of.has(c):
			col = C_ROOM_HI if _room_of[c] == _cur_room else C_ROOM
		var o: Vector2i = (c - _lo + Vector2i.ONE) * PX
		_img.fill_rect(Rect2i(o, Vector2i(PX, PX)), col)
	_walls.clear()
	for c in _seen:
		var o: Vector2i = (c - _lo + Vector2i.ONE) * PX
		var n := not gen.cells.has(c + Vector2i(0, -1))
		var sth := not gen.cells.has(c + Vector2i(0, 1))
		var we := not gen.cells.has(c + Vector2i(-1, 0))
		var ea := not gen.cells.has(c + Vector2i(1, 0))
		if n:
			_wall(o, Vector2i(PX, 1))
		if sth:
			_wall(o + Vector2i(0, PX - 1), Vector2i(PX, 1))
		if we:
			_wall(o, Vector2i(1, PX))
		if ea:
			_wall(o + Vector2i(PX - 1, 0), Vector2i(1, PX))
		# inner corners: both sides open but the diagonal is rock
		if not n and not we and not gen.cells.has(c + Vector2i(-1, -1)):
			_wall(o, Vector2i.ONE)
		if not n and not ea and not gen.cells.has(c + Vector2i(1, -1)):
			_wall(o + Vector2i(PX - 1, 0), Vector2i.ONE)
		if not sth and not we and not gen.cells.has(c + Vector2i(-1, 1)):
			_wall(o + Vector2i(0, PX - 1), Vector2i.ONE)
		if not sth and not ea and not gen.cells.has(c + Vector2i(1, 1)):
			_wall(o + Vector2i(PX - 1, PX - 1), Vector2i.ONE)
	# shadow ring around the walls so the map reads against anything behind it
	for wp in _walls:
		for d in SHADOW_DIRS:
			var q: Vector2i = wp + d
			if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and _img.get_pixelv(q).a == 0.0:
				_img.set_pixelv(q, C_SHADOW)
	if _tex == null:
		_tex = ImageTexture.create_from_image(_img)
	else:
		_tex.update(_img)


func _wall(o: Vector2i, sz: Vector2i) -> void:
	_img.fill_rect(Rect2i(o, sz), C_WALL)
	for y in sz.y:
		for x in sz.x:
			_walls.append(o + Vector2i(x, y))


## Screen position (in map pixels before scaling) of a world point.
func _px_of(pos: Vector3) -> Vector2:
	return (_cell_f(pos) - Vector2(_lo) + Vector2.ONE) * PX


func _draw() -> void:
	if gen == null or _tex == null:
		return
	var p := get_tree().get_first_node_in_group("Player") as Node3D
	var ppx := _px_of(p.global_position) if p else Vector2.ZERO
	var k := 1.0                 # integer scale for the map image
	var origin: Vector2          # where image pixel (0, 0) lands
	var panel: Rect2
	if big:
		# fit the seen part of the map
		var lo := Vector2(1e9, 1e9)
		var hi := Vector2(-1e9, -1e9)
		for c in _seen:
			var o := Vector2((c - _lo + Vector2i.ONE) * PX)
			lo = lo.min(o)
			hi = hi.max(o + Vector2(PX, PX))
		if _seen.is_empty():
			lo = Vector2.ZERO
			hi = Vector2(PX, PX)
		var span := hi - lo
		# integer scale when it fits; a big explored map shrinks below 1 instead of running off screen
		var fit := minf((size.x - 40.0) / span.x, (size.y - 50.0) / span.y)
		k = minf(floorf(fit), 3.0) if fit >= 1.0 else fit
		origin = ((size - span * k) * 0.5 - lo * k).round()
		panel = Rect2(origin + lo * k - Vector2(8, 8), span * k + Vector2(16, 16))
		_frame(panel, false)      # outline only: the game stays visible around the map (KAN-20)
	else:
		panel = Rect2(Vector2.ZERO, size)
		draw_rect(panel, C_BG)
		origin = (size * 0.5 - ppx).round()
	draw_texture_rect(_tex, Rect2(origin, Vector2(_tex.get_size()) * k), false)

	# chests
	for ch in get_tree().get_nodes_in_group("Chest"):
		if ch.get("opened"):
			continue
		if _seen.has(_cell_of(ch.global_position)):
			var at := (origin + _px_of(ch.global_position) * k).round()
			draw_rect(Rect2(at - Vector2(2, 2), Vector2(4, 4)), C_OUTLINE)
			draw_rect(Rect2(at - Vector2(1, 1), Vector2(2, 2)), C_CHEST)
	# living enemies, live positions, but only in parts of the map you've explored
	for e in get_tree().get_nodes_in_group("Enemy"):
		var e3 := e as Node3D
		if e3 == null or not e3.is_inside_tree():
			continue
		var hc = e3.get("health_component")
		if hc and hc.get("dead"):
			continue
		if not _seen.has(_cell_of(e3.global_position)):
			continue
		var at := (origin + _px_of(e3.global_position) * k).round()
		var elite: bool = not (e3.get("elite_traits") as Array).is_empty() if e3.get("elite_traits") is Array else false
		var r := (2.0 if big else 1.5) + (1.0 if elite else 0.0)
		draw_rect(Rect2(at - Vector2(r + 1, r + 1), Vector2(r * 2 + 2, r * 2 + 2)), C_OUTLINE)
		draw_rect(Rect2(at - Vector2(r, r), Vector2(r * 2, r * 2)), C_ELITE if elite else C_ENEMY)
	# exit mirror
	if portal and is_instance_valid(portal) and _seen.has(_cell_of(portal.global_position)):
		var at := (origin + _px_of(portal.global_position) * k).round()
		var col := C_EXIT if portal.get("awake") else C_EXIT.darkened(0.45)
		var s := 4.0 if big else 3.0
		var pulse := 1.0 + (0.25 * sin(Time.get_ticks_msec() * 0.006) if portal.get("awake") else 0.0)
		_diamond(at, s * pulse + 1.0, C_OUTLINE)
		_diamond(at, s * pulse, col)
	# player arrow, pointing where you look
	if p:
		var at := origin + ppx * k
		var hd := p.get_node_or_null("Head") as Node3D
		var fwd := -(hd if hd else p).global_transform.basis.z
		var ang := atan2(fwd.z, fwd.x)
		var s := 5.0 if big else 4.0
		var tip := at + Vector2.from_angle(ang) * s
		var l := at + Vector2.from_angle(ang + 2.45) * s * 0.85
		var r := at + Vector2.from_angle(ang - 2.45) * s * 0.85
		var back := at - Vector2.from_angle(ang) * s * 0.15
		var pts := PackedVector2Array([tip, l, back, r])
		draw_colored_polygon(pts, C_PLAYER)
		pts.append(tip)
		draw_polyline(pts, C_OUTLINE, 1.0)
	if not big:
		_frame(panel, false)


func _diamond(at: Vector2, s: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([at + Vector2(0, -s), at + Vector2(s, 0), at + Vector2(0, s), at + Vector2(-s, 0)]), col)


## Bevelled pixel frame: dark outline, coloured band, light inner edge, notched corners.
func _frame(r: Rect2, filled: bool) -> void:
	if filled:
		draw_rect(r, C_BG)
	draw_rect(r.grow(1), C_FRAME_OUT, false, 1.0)
	draw_rect(r, C_FRAME, false, 1.0)
	draw_rect(r.grow(-1), C_FRAME_HI.darkened(0.35), false, 1.0)
	# corner studs
	for cpt in [r.position, Vector2(r.end.x - 3, r.position.y), Vector2(r.position.x, r.end.y - 3), r.end - Vector2(3, 3)]:
		draw_rect(Rect2(cpt, Vector2(3, 3)), C_FRAME_HI)
	if filled:
		var f := get_theme_default_font()
		var txt := "MAP  -  M to close"
		var fs := Game.FONT_SMALL
		var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(r.get_center().x - tw * 0.5, r.end.y + 12), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, C_FRAME_HI)
