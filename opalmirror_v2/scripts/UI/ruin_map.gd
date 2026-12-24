extends Minimap
class_name RuinMap
## The map for floors built by the new generator (RuinGraph): drawn from the real room
## outlines and hallway curves, in the look of an old surveyor's sheet: aged vellum, sepia
## ink walls with a band of hatching outside them, steps ticked across the hallway stairs.
## - Fog of war: a room is inked in whole the moment you step into it, with the first few
##   metres of every hallway leaving it; hallways are inked around you as you walk them.
## - Corner view follows the player, north up; M opens the whole sheet.
## Symbols are ink marks, red or orange for what you fight and dark for what's good for you: you (red arrow), chests (a dark chest),
## the workbench (anvil), the merchant (a coin pouch), enemies (red dots), elites (an orange one in a ring), the exit
## mirror (a star, filled once awake) and the boss (a red horned skull). The boss, once its pit is open, and the awake mirror
## wait at the edge of the corner view, glowing and pointing the way.

const M_PER_PX := 0.5            # map scale: 2 pixels per metre
const PAD := 6                   # blank pixels round the edge of the sheet
const REVEAL_R := 7.0            # hallway revealed this far around you (m)
const STUB_R := 5.0              # hallway shown leading out of a revealed room (m)

const PAPER := Color(0.42, 0.36, 0.27)        # the sheet: aged vellum, blank where unexplored
const V_ROOM := Color(0.66, 0.59, 0.46)       # an explored floor, washed lighter
const V_ROOM_HI := Color(0.78, 0.71, 0.56)    # the room you're standing in
const V_HALL := Color(0.58, 0.51, 0.39)
const INK := Color(0.12, 0.08, 0.06)
const INK_SOFT := Color(0.2, 0.14, 0.1)
const SHEET_BG := Color(0.42, 0.36, 0.27, 0.93)
const IRON_OUT := Color(0.02, 0.018, 0.016)
const IRON := Color(0.24, 0.21, 0.19)
const IRON_HI := Color(0.42, 0.38, 0.33)
const STUD := Color(0.62, 0.5, 0.3)
## Ink marks (tools/textures/make_map_symbols.py).
const SYMBOLS := {"chest": preload("res://assets/ui/map/chest.png"), "bench": preload("res://assets/ui/map/bench.png"),
	"merchant": preload("res://assets/ui/map/merchant.png"), "mirror": preload("res://assets/ui/map/mirror.png"),
	"mirror_asleep": preload("res://assets/ui/map/mirror_asleep.png"), "enemy": preload("res://assets/ui/map/enemy.png"),
	"elite": preload("res://assets/ui/map/elite.png"), "boss": preload("res://assets/ui/map/boss.png")}
const M_PLAYER := Color(0.62, 0.1, 0.08)

var rg: RuinGraph
var _w := 0
var _h := 0
var _origin := Vector2.ZERO          # world xz at pixel (0, 0)
var _owner := PackedInt32Array()     # pixel -> space index, n + link index, or -1
var _seen_px := PackedByteArray()
var _tick := PackedByteArray()       # 1 where a stair step is ticked across a hallway
var _n := 0
var _last_pos := Vector3.INF
var _seen_lo := Vector2i(1 << 20, 1 << 20)
var _seen_hi := Vector2i(-1, -1)
# Painted incrementally: what each pixel is gets worked out once at setup, and only pixels
# that change are repainted (a full repaint of a big floor took 20-150 ms).
var _wallpx := PackedByteArray()     # 1: a floor pixel on the edge (inked as wall)
var _near := PackedInt32Array()      # outside pixels within 3 px of a wall pixel: that wall pixel (else -1)
var _room_px := {}                   # room index -> its pixel indices
var _pending: Array[int] = []        # pixels to repaint
var _pending_walls: Array[int] = []  # newly seen wall pixels (the hatching round them changes)
var _prev_room := -1
var show_hidden := false              # mark dozing and buried enemies too (HUD.show_hidden)
var _goal := -1                      # the room to head for (the boss pit, once its gates are open)


func setup_ruin(graph: RuinGraph, exit_portal: Node3D, reveal_everything: bool) -> void:
	rg = graph
	portal = exit_portal
	_goal = -1
	_n = rg.spaces.size()
	var hw := RuinGraph.HALL_W * 0.5
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for sp in rg.spaces:
		for v: Vector2 in sp.poly:
			lo = lo.min(v)
			hi = hi.max(v)
	for l in rg.links:
		for p: Vector3 in l.path:
			lo = lo.min(Vector2(p.x, p.z) - Vector2(hw, hw))
			hi = hi.max(Vector2(p.x, p.z) + Vector2(hw, hw))
	_origin = lo - Vector2(PAD, PAD) * M_PER_PX
	_w = int(ceil((hi.x - lo.x) / M_PER_PX)) + PAD * 2
	_h = int(ceil((hi.y - lo.y) / M_PER_PX)) + PAD * 2
	_owner.resize(_w * _h)
	_owner.fill(-1)
	_seen_px.resize(_w * _h)
	_seen_px.fill(1 if reveal_everything else 0)
	_tick.resize(_w * _h)
	_tick.fill(0)
	# rooms: fill each outline
	for i in _n:
		var poly: PackedVector2Array = rg.spaces[i].poly
		var a := _pix(_bbox_lo(poly))
		var b := _pix(_bbox_hi(poly))
		for y in range(maxi(a.y, 0), mini(b.y + 1, _h)):
			for x in range(maxi(a.x, 0), mini(b.x + 1, _w)):
				if Geometry2D.is_point_in_polygon(_world(x, y), poly):
					_owner[y * _w + x] = i
	# hallways: every pixel within half the hall's width of its centre line
	for j in rg.links.size():
		var path: PackedVector3Array = rg.links[j].path
		for k in range(1, path.size()):
			var p0 := Vector2(path[k - 1].x, path[k - 1].z)
			var p1 := Vector2(path[k].x, path[k].z)
			var a := _pix(p0.min(p1) - Vector2(hw, hw))
			var b := _pix(p0.max(p1) + Vector2(hw, hw))
			for y in range(maxi(a.y, 0), mini(b.y + 1, _h)):
				for x in range(maxi(a.x, 0), mini(b.x + 1, _w)):
					var idx := y * _w + x
					if _owner[idx] != -1:
						continue
					var q := _world(x, y)
					if q.distance_to(Geometry2D.get_closest_point_to_segment(q, p0, p1)) <= hw:
						_owner[idx] = _n + j
		# stair steps: a tick across the hallway at the front of every other step
		for f in rg.links[j].get("flights", []):
			for st in range(0, int(f.steps), 2):
				var sd: float = f.s0 + st * f.run
				var at: Array = RuinBuilder._along(path, sd)
				var right := Vector2(at[1].z, -at[1].x)
				var c := Vector2(at[0].x, at[0].z)
				var t := -hw
				while t <= hw:
					var px := _pix(c + right * t)
					if px.x >= 0 and px.y >= 0 and px.x < _w and px.y < _h:
						_tick[px.y * _w + px.x] = 1
					t += M_PER_PX * 0.5
	_precompute()
	_img = Image.create(_w, _h, false, Image.FORMAT_RGBA8)
	for y in _h:                                         # blank vellum, once
		for x in _w:
			_img.set_pixel(x, y, PAPER.darkened(_grain(x, y) * 0.08))
	_pending.clear()
	_pending_walls.clear()
	if reveal_everything:
		for idx in _owner.size():
			if _owner[idx] >= 0:
				_pending.append(idx)
				if _wallpx[idx] == 1:
					_pending_walls.append(idx)
	_tex = ImageTexture.create_from_image(_img)
	_prev_room = -1
	_dirty = true
	_cur_room = -1
	_last_pos = Vector3.INF
	_seen_lo = Vector2i(0, 0) if reveal_everything else Vector2i(1 << 20, 1 << 20)
	_seen_hi = Vector2i(_w - 1, _h - 1) if reveal_everything else Vector2i(-1, -1)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_layout()


## Which pixels are wall edges, which outside pixels sit within 3 px of one (and which), and
## each room's pixels.
func _precompute() -> void:
	var n := _w * _h
	_wallpx.resize(n)
	_wallpx.fill(0)
	_near.resize(n)
	_near.fill(-1)
	_room_px.clear()
	var queue: Array[int] = []
	var dist := PackedByteArray()
	dist.resize(n)
	dist.fill(255)
	for idx in n:
		var own := _owner[idx]
		if own < 0:
			continue
		if own < _n:
			(_room_px.get_or_add(own, []) as Array).append(idx)
		var x := idx % _w
		var y := idx / _w
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx := x + d.x
			var ny := y + d.y
			if nx < 0 or ny < 0 or nx >= _w or ny >= _h or _owner[ny * _w + nx] == -1:
				_wallpx[idx] = 1
				_near[idx] = idx
				dist[idx] = 0
				queue.append(idx)
				break
	var qi := 0
	while qi < queue.size():                         # spread out 3 px over the rock round the walls
		var idx: int = queue[qi]
		qi += 1
		if dist[idx] >= 3:
			continue
		var x := idx % _w
		var y := idx / _w
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var nx := x + dx
				var ny := y + dy
				if nx < 0 or ny < 0 or nx >= _w or ny >= _h:
					continue
				var j := ny * _w + nx
				if _owner[j] == -1 and dist[j] == 255:
					dist[j] = dist[idx] + 1
					_near[j] = _near[idx]
					queue.append(j)


## One pixel, as it should look now.
func _paint(idx: int) -> void:
	var x := idx % _w
	var y := idx / _w
	var own := _owner[idx]
	var col: Color
	if own >= 0 and _seen_px[idx] == 1:
		if _wallpx[idx] == 1:
			col = INK
		else:
			col = V_ROOM_HI if own == _cur_room else (V_ROOM if own < _n else V_HALL)
			if own >= _n and _tick[idx] == 1:
				col = col.lerp(INK, 0.55)
			col = col.darkened(_grain(x, y) * 0.07)
	elif own == -1 and (x + y) % 3 == 0 and _near[idx] >= 0 and _seen_px[_near[idx]] == 1:
		col = INK_SOFT                                    # hatching just outside the walls (solid rock)
	else:
		col = PAPER.darkened(_grain(x, y) * 0.08)
	_img.set_pixel(x, y, col)


func _process(_delta: float) -> void:
	if rg == null:
		return
	var p := get_tree().get_first_node_in_group("Player") as Node3D
	if p == null:
		return
	var pos := p.global_position
	if _last_pos == Vector3.INF or Vector2(pos.x - _last_pos.x, pos.z - _last_pos.z).length() > 0.75:
		_last_pos = pos
		var px := _pix(Vector2(pos.x, pos.z))
		var own := _owner[px.y * _w + px.x] if px.x >= 0 and px.y >= 0 and px.x < _w and px.y < _h else -1
		var room := own if own >= 0 and own < _n else -1
		if room != _cur_room:
			_cur_room = room
			_dirty = true
			if room >= 0:
				_reveal_room(room)
		_reveal_around(Vector2(pos.x, pos.z), REVEAL_R, true)
	if _dirty:
		_rebuild()
	queue_redraw()


## Ink room i in and mark it as the place to go (the corner view keeps the mark at its edge while the room is out of view).
func set_goal(i: int) -> void:
	_goal = i
	_reveal_room(i)


## A whole room, plus the first few metres of each hallway at its doorways.
func _reveal_room(i: int) -> void:
	for idx in _room_px.get(i, []):
		if _seen_px[idx] == 0:
			_mark(idx)
	for d in rg.spaces[i].doors:
		_reveal_around(Vector2(d.pos.x, d.pos.z), STUB_R, true)


func _reveal_around(c: Vector2, r: float, halls_only: bool) -> void:
	var a := _pix(c - Vector2(r, r))
	var b := _pix(c + Vector2(r, r))
	for y in range(maxi(a.y, 0), mini(b.y + 1, _h)):
		for x in range(maxi(a.x, 0), mini(b.x + 1, _w)):
			var idx := y * _w + x
			var own := _owner[idx]
			if own < 0 or _seen_px[idx] == 1 or (halls_only and own < _n):
				continue
			if _world(x, y).distance_to(c) <= r:
				_mark(idx)


func _mark(idx: int) -> void:
	_seen_px[idx] = 1
	_pending.append(idx)
	if _wallpx[idx] == 1:
		_pending_walls.append(idx)
	var x := idx % _w
	var y := idx / _w
	_seen_lo = Vector2i(mini(_seen_lo.x, x), mini(_seen_lo.y, y))
	_seen_hi = Vector2i(maxi(_seen_hi.x, x), maxi(_seen_hi.y, y))
	_dirty = true


func _rebuild() -> void:
	_dirty = false
	if _cur_room != _prev_room:                          # the highlighted room changed: repaint both
		for r in [_prev_room, _cur_room]:
			for idx in _room_px.get(r, []):
				_pending.append(idx)
		_prev_room = _cur_room
	for idx in _pending:
		_paint(idx)
	for idx in _pending_walls:                           # the hatching round newly seen walls
		var x := idx % _w
		var y := idx / _w
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				var nx := x + dx
				var ny := y + dy
				if nx >= 0 and ny >= 0 and nx < _w and ny < _h and _owner[ny * _w + nx] == -1:
					_paint(ny * _w + nx)
	_pending.clear()
	_pending_walls.clear()
	if _tex == null:
		_tex = ImageTexture.create_from_image(_img)
	else:
		_tex.update(_img)


static func _grain(x: int, y: int) -> float:
	return float(((x * 73856093) ^ (y * 19349663) ^ ((x * y) * 83492791)) & 255) / 255.0


## The explored part of the sheet, in map pixels, with a little blank vellum round it.
func _explored() -> Rect2:
	if _seen_hi.x < 0:
		return Rect2(Vector2.ZERO, Vector2.ONE)
	var lo := (Vector2(_seen_lo) - Vector2(5, 5)).max(Vector2.ZERO)
	var hi := (Vector2(_seen_hi) + Vector2(6, 6)).min(Vector2(_w, _h))
	return Rect2(lo, (hi - lo).max(Vector2.ONE))


## The full map's scale: a whole number up to 3 when it fits, below 1 when a big explored floor
## would otherwise run off screen.
func _full_scale(span: Vector2) -> float:
	var fit := minf((size.x - 40.0) / span.x, (size.y - 70.0) / span.y)      # (clear of the floor bar and the XP bar)
	return minf(floorf(fit), 3.0) if fit >= 1.0 else fit


## Where the full map's sheet sits on screen (its iron frame is drawn just outside this).
func _full_panel() -> Rect2:
	var span := _explored().size * _full_scale(_explored().size)
	return Rect2(((size - span) * 0.5).round() - Vector2(4, 4), span + Vector2(8, 8))


func _draw() -> void:
	if rg == null or _tex == null:
		return
	var p := get_tree().get_first_node_in_group("Player") as Node3D
	var ppx := _pxf(p.global_position) if p else Vector2.ZERO
	var k := 1.0
	var origin: Vector2
	var panel: Rect2
	if big:
		var part := _explored()
		k = _full_scale(part.size)
		origin = ((size - part.size * k) * 0.5 - part.position * k).round()
		panel = _full_panel()
		draw_rect(panel, SHEET_BG)
		draw_texture_rect_region(_tex, Rect2(origin + part.position * k, part.size * k), part)   # only the explored part
		_iron_frame(panel)
	else:
		panel = Rect2(Vector2.ZERO, size)
		draw_rect(panel, SHEET_BG)
		origin = (size * 0.5 - ppx).round()
		draw_texture_rect(_tex, Rect2(origin, Vector2(_tex.get_size()) * k), false)
	var s := 1.0 if big and k >= 2.0 else 0.5         # symbols: their pixels are the world's, half a UI pixel
	var t := Time.get_ticks_msec() * 0.001
	# enemies, only where you've explored
	for e in get_tree().get_nodes_in_group("Enemy"):
		var e3 := e as Node3D
		if e3 == null or not e3.is_inside_tree():
			continue
		var hc = e3.get("health_component")
		if hc and hc.get("dead"):
			continue
		if not _seen_at(e3.global_position) or (e3.get("asleep") == true and not show_hidden):
			continue
		var elite: bool = e3.get("elite_traits") is Array and not (e3.get("elite_traits") as Array).is_empty()
		_symbol("elite" if elite else "enemy", origin + _pxf(e3.global_position) * k, s)
	if show_hidden:
		for n in get_tree().get_nodes_in_group("Surprise"):
			if n.kind == "buried" and not n.sprung and _seen_at(n.global_position):
				_symbol("enemy", origin + _pxf(n.global_position) * k, s)
	# what waits for you, once you've seen it: gone from the map when it's spent
	for q: Array in [["Workbench", "bench", "used"], ["Merchant", "merchant", ""], ["Chest", "chest", "opened"]]:
		for n: Node3D in get_tree().get_nodes_in_group(q[0]):
			if _seen_at(n.global_position) and not (q[2] != "" and n.get(q[2])):
				_symbol(q[1], origin + _pxf(n.global_position) * k, s)
	# where to go: the boss pit once it's open, then the exit mirror. In the corner view it waits at the edge, pointing the way
	if portal and is_instance_valid(portal):
		var awake: bool = portal.get("awake") == true
		if awake or _seen_at(portal.global_position):
			_goal_symbol("mirror" if awake else "mirror_asleep", origin + _pxf(portal.global_position) * k, s, awake, Color(0.5, 0.9, 1.0), t)
	elif _goal >= 0:
		_goal_symbol("boss", origin + _pxf(rg.spaces[_goal].center) * k, s, true, Color(1.0, 0.72, 0.28), t)          # (gold: red ink is lost on a red glow)
	# you: a red-ink arrow pointing where you look
	if p:
		var at := origin + ppx * k
		var hd := p.get_node_or_null("Head") as Node3D
		var fwd := -(hd if hd else p).global_transform.basis.z
		var ang := atan2(fwd.z, fwd.x)
		var r := 5.0 if big else 4.0
		var pts := PackedVector2Array([at + Vector2.from_angle(ang) * r, at + Vector2.from_angle(ang + 2.45) * r * 0.85,
			at - Vector2.from_angle(ang) * r * 0.15, at + Vector2.from_angle(ang - 2.45) * r * 0.85])
		draw_colored_polygon(pts, M_PLAYER)
		pts.append(pts[0])
		draw_polyline(pts, INK, 1.0)
	if not big:
		_iron_frame(panel)
	else:
		var f := get_theme_default_font()
		var txt := "M to close"
		var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, Game.FONT_SMALL).x
		draw_string(f, Vector2(panel.get_center().x - tw * 0.5, panel.end.y + 12), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, Game.FONT_SMALL, IRON_HI)


func _symbol(id: String, at: Vector2, s: float) -> void:
	var tex := _icon(id)
	var r := tex.get_size() * s
	draw_texture_rect(tex, Rect2(((at - r * 0.5) / s).round() * s, r), false)


## A symbol to head for: it glows, and off the corner view it stops at the edge with a point toward where it is.
func _goal_symbol(id: String, at: Vector2, s: float, glow: bool, col: Color, t: float) -> void:
	var half := _icon(id).get_size() * s * 0.5
	var spot := at
	if not big:
		var gap := Vector2.ONE * (maxf(half.x, half.y) + 8.0)
		spot = at.clamp(gap, size - gap)
	if glow:
		var pulse := 0.5 + 0.5 * sin(t * 4.0)
		for i in 3:
			draw_circle(spot, half.y + 1.0 + i * 1.5 + pulse, Color(col, 0.22))
	if spot.distance_to(at) > 1.0:
		var dir := (at - spot).normalized()
		var tip := spot + dir * (half.length() + 4.0)
		var side := dir.orthogonal()
		for g: Array in [[1.0, INK], [0.0, col]]:
			var o: float = g[0]
			draw_colored_polygon(PackedVector2Array([tip + dir * o * 1.5, tip - dir * (3.0 + o) + side * (2.5 + o * 1.5), tip - dir * (3.0 + o) - side * (2.5 + o * 1.5)]), g[1])
	_symbol(id, spot, s)


static func _icon(id: String) -> Texture2D:
	return SYMBOLS[id]


## A dark iron frame with brass studs at the corners and midpoints.
func _iron_frame(r: Rect2) -> void:
	draw_rect(r.grow(2), IRON_OUT, false, 1.0)
	draw_rect(r.grow(1), IRON, false, 1.0)
	draw_rect(r, IRON, false, 1.0)
	draw_rect(r.grow(-1), IRON_HI.darkened(0.3), false, 1.0)
	for c in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end,
			Vector2(r.get_center().x, r.position.y), Vector2(r.get_center().x, r.end.y)]:
		draw_rect(Rect2(c - Vector2(2, 2), Vector2(4, 4)), IRON_OUT)
		draw_rect(Rect2(c - Vector2(1, 1), Vector2(2, 2)), STUD)


func _seen_at(pos: Vector3) -> bool:
	var px := _pix(Vector2(pos.x, pos.z))
	if px.x < 0 or px.y < 0 or px.x >= _w or px.y >= _h:
		return false
	return _seen_px[px.y * _w + px.x] == 1


func _pix(w: Vector2) -> Vector2i:
	return Vector2i(floori((w.x - _origin.x) / M_PER_PX), floori((w.y - _origin.y) / M_PER_PX))


func _pxf(pos: Vector3) -> Vector2:
	return Vector2((pos.x - _origin.x) / M_PER_PX, (pos.z - _origin.y) / M_PER_PX)


func _world(x: int, y: int) -> Vector2:
	return _origin + (Vector2(x, y) + Vector2(0.5, 0.5)) * M_PER_PX


static func _bbox_lo(poly: PackedVector2Array) -> Vector2:
	var lo := Vector2(1e9, 1e9)
	for v in poly:
		lo = lo.min(v)
	return lo


static func _bbox_hi(poly: PackedVector2Array) -> Vector2:
	var hi := Vector2(-1e9, -1e9)
	for v in poly:
		hi = hi.max(v)
	return hi
