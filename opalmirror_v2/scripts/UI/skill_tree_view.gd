extends Control
class_name SkillTreeView
## The skill tree, drawn: your level in the centre, three paths growing out from it,
## each splitting into two arms that end in a capstone ability (the star nodes).
## Hover a node for details (hovered), click to learn it (picked).

signal hovered(id: String)
signal picked(id: String)

const SIZE := Vector2(262, 212)
const TRUNK_R := 27.0
const ARM_R := [50.0, 71.0, 93.0]       # arm nodes, the last is the capstone
const ARM_SPREAD := [14.0, 20.0, 26.0]  # degrees either side of the path
const LABEL_R := 110.0
const PATH_LABEL_R := 76.0
const ANGLES := {"might": -90.0, "vitality": 30.0, "agility": 150.0}
const HIT_R := 11.0
const C_LOCK_FILL := Color(0.12, 0.1, 0.17)
const C_LOCK_EDGE := Color(0.27, 0.24, 0.35)
const C_LINE_OFF := Color(0.2, 0.18, 0.27)
const C_GOLD := Color(1.0, 0.85, 0.4)
const C_ROOT := Color(0.55, 0.9, 0.95)

var _pos: Dictionary = {}      # node id -> position
var _hover := ""
var _t := 0.0


func _init() -> void:
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	process_mode = Node.PROCESS_MODE_ALWAYS    # the panel pauses the game
	_layout()


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_t += delta
		queue_redraw()        # the gold ring on learnable nodes pulses


func centre() -> Vector2:
	return Vector2(floorf(SIZE.x * 0.5), 108.0)


func _polar(ang: float, r: float) -> Vector2:
	return centre() + Vector2(cos(deg_to_rad(ang)), sin(deg_to_rad(ang))) * r


func _layout() -> void:
	_pos.clear()
	for pid: String in ANGLES:
		var ang: float = ANGLES[pid]
		_pos["%s.t" % pid] = _polar(ang, TRUNK_R)
		for a in 2:
			var sgn := -1.0 if a == 0 else 1.0
			for k in 3:
				_pos["%s.%d.%d" % [pid, a, k]] = _polar(ang + sgn * float(ARM_SPREAD[k]), float(ARM_R[k]))


func _path_of(id: String) -> Dictionary:
	return Game.SKILL_TREE[id.get_slice(".", 0)]


func _is_cap(id: String) -> bool:
	return id.ends_with(".2") and id.get_slice_count(".") == 3


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var id := _node_at((event as InputEventMouseMotion).position)
		if id != _hover:
			_hover = id
			hovered.emit(id)
			queue_redraw()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var id := _node_at(mb.position)
			if id != "":
				picked.emit(id)
				accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover != "":
		_hover = ""
		hovered.emit("")
		queue_redraw()


## Spots the controller's D-pad can select (Gamepad): every node, in local pixels.
func pad_targets() -> Array:
	var out: Array = []
	for id: String in _pos:
		out.append(Rect2(_pos[id] - Vector2(8, 8), Vector2(16, 16)))
	return out


func _node_at(p: Vector2) -> String:
	var best := ""
	var best_d := HIT_R
	for id: String in _pos:
		var d: float = p.distance_to(_pos[id])
		if d < best_d:
			best_d = d
			best = id
	return best


# ---------------- drawing ----------------
# Everything is drawn as whole pixels (small white sprites built from text grids and
# tinted, and lines stepped pixel by pixel) so the tree matches the pixel font.

const SWORD := ["...#...", "..###..", "..###..", "..###..", "..###..", "..###..", "..###..", "#######", "...#...", "...#...", "..###.."]
const HEART := [".###...###.", "#####.#####", "###########", "###########", ".#########.", "..#######..", "...#####...", "....###....", ".....#....."]
const CHEVRON := ["##...##....", ".##...##...", "..##...##..", "...##...##.", "....##...##", "...##...##.", "..##...##..", ".##...##...", "##...##...."]

var _tx: Dictionary = {}      # sprite name -> ImageTexture


func _sprite(key: String) -> ImageTexture:
	if _tx.is_empty():
		_build_sprites()
	return _tx[key]


func _grid_tex(rows: Array) -> ImageTexture:
	var w: int = String(rows[0]).length()
	var img := Image.create(w, rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		var row: String = rows[y]
		for x in w:
			if row[x] == "#":
				img.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(img)


## Pointy-topped pixel hexagon, k slope rows (width 4k+1). Returns [outline, fill] grids.
func _hex_grids(k: int, side: int) -> Array:
	var w := 4 * k + 1
	var h := 2 * k + 1 + side
	var c := 2 * k
	var spans: Array = []          # per row: [left, right] of the shape
	for r in h:
		var t := mini(r, h - 1 - r)
		if t < k:
			spans.append([c - 2 * t - 1 if t > 0 else c, c + 2 * t + 1 if t > 0 else c])
		else:
			spans.append([0, w - 1])
	var inside := func(x: int, y: int) -> bool:
		if y < 0 or y >= h:
			return false
		return x >= int(spans[y][0]) and x <= int(spans[y][1])
	return _edge_fill(w, h, inside)


func _edge_fill(w: int, h: int, inside: Callable) -> Array:
	var edge: Array = []
	var fill: Array = []
	for y in h:
		var e := ""
		var f := ""
		for x in w:
			var on: bool = inside.call(x, y)
			var border: bool = on and not (inside.call(x - 1, y) and inside.call(x + 1, y) and inside.call(x, y - 1) and inside.call(x, y + 1))
			e += "#" if border else "."
			f += "#" if on else "."
		edge.append(e)
		fill.append(f)
	return [edge, fill]


func _build_sprites() -> void:
	var g := _hex_grids(4, 8)            # node: 17 x 17
	_tx["hex_edge"] = _grid_tex(g[0])
	_tx["hex_fill"] = _grid_tex(g[1])
	_tx["ring"] = _grid_tex(_hex_grids(5, 10)[0])         # learnable / hovered: 21 x 21
	var rg := _hex_grids(6, 10)          # the root: 25 x 23
	_tx["root_edge"] = _grid_tex(rg[0])
	_tx["root_fill"] = _grid_tex(rg[1])
	# capstone: a round gem on a four-point star
	var gem := func(x: int, y: int) -> bool:
		var dx := x - 7
		var dy := y - 7
		return x >= 0 and y >= 0 and x < 15 and y < 15 and dx * dx + dy * dy <= 55
	var gg := _edge_fill(15, 15, gem)
	_tx["gem_edge"] = _grid_tex(gg[0])
	_tx["gem_fill"] = _grid_tex(gg[1])
	var ring := func(x: int, y: int) -> bool:
		var dx := x - 9
		var dy := y - 9
		return x >= 0 and y >= 0 and x < 19 and y < 19 and dx * dx + dy * dy <= 88
	_tx["gem_ring"] = _grid_tex(_edge_fill(19, 19, ring)[0])
	var star := func(x: int, y: int) -> bool:
		var dx := absi(x - 13)
		var dy := absi(y - 13)
		if x < 0 or y < 0 or x > 26 or y > 26:
			return false
		var lo := mini(dx, dy)
		var hi := maxi(dx, dy)
		return hi <= 13 and float(lo) <= float(13 - hi) / 3.5
	var sg := _edge_fill(27, 27, star)
	_tx["star_edge"] = _grid_tex(sg[0])
	_tx["star_fill"] = _grid_tex(sg[1])
	_tx["icon0"] = _grid_tex(SWORD)
	_tx["icon1"] = _grid_tex(HEART)
	_tx["icon2"] = _grid_tex(CHEVRON)


## Draw a sprite centred on p, snapped to whole pixels.
func _blit(key: String, p: Vector2, col: Color) -> void:
	var t := _sprite(key)
	var at := Vector2(floorf(p.x) - floorf(t.get_width() * 0.5), floorf(p.y) - floorf(t.get_height() * 0.5))
	draw_texture(t, at, col)


func _draw() -> void:
	var font := get_theme_font("font", "Label")
	var fs := Game.font_px(10)
	var c := centre()
	# branches first, so nodes sit on top
	for pid: String in ANGLES:
		var path: Dictionary = Game.SKILL_TREE[pid]
		var col: Color = path.color
		var tid := "%s.t" % pid
		_branch(c, _pos[tid], 0.08, col, Game.has_skill(tid))
		for a in 2:
			var prev: Vector2 = _pos[tid]
			var sgn := -1.0 if a == 0 else 1.0
			for k in 3:
				var id := "%s.%d.%d" % [pid, a, k]
				_branch(prev, _pos[id], 0.12 * sgn, col, Game.has_skill(id))
				prev = _pos[id]
	# path and arm names
	for pid: String in ANGLES:
		var path: Dictionary = Game.SKILL_TREE[pid]
		var ang: float = ANGLES[pid]
		_text(font, fs, _polar(ang, PATH_LABEL_R), path.name, path.color)
		var arms: Array = path.arms
		for a in 2:
			var sgn := -1.0 if a == 0 else 1.0
			_text(font, fs, _polar(ang + sgn * 35.0, LABEL_R), arms[a].name, Color(path.color).darkened(0.3))
	# nodes
	for id: String in _pos:
		_draw_node(id)
	# the root: your level
	_blit("root_fill", c, Color(0.16, 0.13, 0.24))
	_blit("root_edge", c, C_ROOT)
	_text(font, Game.font_px(8), c, "LV%d" % Game.level, C_ROOT)


func _text(font: Font, fs: int, at: Vector2, s: String, col: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var base := Vector2(floorf(at.x - w * 0.5), floorf(at.y + fs * 0.35))
	draw_string(font, base + Vector2.ONE, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.9))
	draw_string(font, base, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## A gently curved branch, stepped as whole pixels (2 wide once learned).
func _branch(a: Vector2, b: Vector2, bend: float, col: Color, lit: bool) -> void:
	var d := b - a
	var ctrl := (a + b) * 0.5 + Vector2(-d.y, d.x) * bend
	var steps := int(d.length() * 1.5) + 2
	var line_col: Color = col.darkened(0.15) if lit else C_LINE_OFF
	var size := 2.0 if lit else 1.0
	var last := Vector2(-999, -999)
	for i in steps + 1:
		var t := float(i) / steps
		var q := a.lerp(ctrl, t).lerp(ctrl.lerp(b, t), t)
		var px := Vector2(floorf(q.x), floorf(q.y))
		if px != last:
			draw_rect(Rect2(px - Vector2(floorf(size * 0.5), floorf(size * 0.5)), Vector2(size, size)), line_col)
			last = px


func _draw_node(id: String) -> void:
	var p: Vector2 = _pos[id]
	var path: Dictionary = _path_of(id)
	var col: Color = path.color
	var learned := Game.has_skill(id)
	var open := Game.can_take_skill(id)
	var can_buy := open and Game.skill_points > 0 and Game.can_spend()
	var hov := id == _hover
	var fill: Color = col.darkened(0.2) if learned else C_LOCK_FILL
	var edge: Color = col.lightened(0.15) if learned else (col if open else C_LOCK_EDGE)
	var icon_col: Color = Color(0.08, 0.06, 0.11) if learned else (col if open else Color(0.36, 0.33, 0.46))
	var blink := int(_t * 3.0) % 2 == 0      # stepped blink, not a smooth fade
	if _is_cap(id):
		_blit("star_fill", p, Color(0.1, 0.08, 0.15))
		_blit("star_edge", p, col if learned else col.darkened(0.5))
		if can_buy or hov:
			_blit("gem_ring", p, C_GOLD if (can_buy and blink) or hov else C_GOLD.darkened(0.4))
		_blit("gem_fill", p, fill)
		_blit("gem_edge", p, edge)
	else:
		if can_buy or hov:
			_blit("ring", p, Color.WHITE if hov else (C_GOLD if blink else C_GOLD.darkened(0.4)))
		_blit("hex_fill", p, fill)
		_blit("hex_edge", p, edge)
	_blit("icon%d" % int(path.icon), p, icon_col)
