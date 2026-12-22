extends Control
class_name SkillTreeView
## The skill tree's map (Game.tree; SkillScreen puts it on the level-up screen). Drayton, Dec 21 2026: hovering a
## node lights up the shortest way to it and a window says what the whole way gives and costs; a click learns it all.
## Every notable and keystone has its name beside it. Drag pans, the wheel (a controller's triggers) zooms.
## Drawn at screen resolution like the text, not as UI pixels: circles this small need it.

signal hovered(id: String)
signal picked(id: String)

const ZOOMS := [0.0, 0.27, 0.38, 0.55, 0.68, 0.84, 1.0]      # UI pixels per tree unit; 0: the whole tree fits
const START_ZOOM := 3
const NAMES_FROM := 0.45         # names beside the nodes from this zoom
const NAME_PX := 10
const HIDE_FROM := 30.0          # _name_spots: a name that would cover this much isn't drawn
const DRAG_FROM := 3.0           # px the mouse moves with the button down before it's a drag, not a click
const EDGE := 34.0               # a controller's pick is brought at least this far in from the edge
const TREE_R := 520.0
const C_BG := Color("110e1a")
const C_FILL := Color("1f1a2b")
const C_LINK := Color("3a3350")
const C_ON := Color("fff3d6")
const C_GOLD := Color("ffd966")
const C_ROAD_EDGE := Color("5a5070")
const C_ROAD_NAME := Color("cdbf9e")
const C_DIM := Color("a99fbd")
const C_GOOD := Color("8fe39a")
const C_SHORT := Color("ff7b6e")
const RADII := {"small": 4.5, "notable": 8.5, "key": 13.0, "wild": 15.0, "fusion": 14.0, "start": 17.0}
const MIN_RADII := {"small": 1.3, "notable": 2.4, "key": 3.6, "wild": 4.0, "fusion": 3.8, "start": 4.5}
const HIT := {"small": 7.0, "notable": 9.0, "key": 11.0, "wild": 11.0, "fusion": 11.0, "start": 0.0}
const POP_W := 158.0
const POP_CLEAR := 9.0           # px it keeps from the path (a keystone and its rings)
const POP_STEP := 8.0            # px between the spots it tries
const POP_WIDE := 228.0          # with the stats in two columns, when a path gives more than WIDE_FROM of them
const POP_WIDEST := 300.0
const WIDE_FROM := 5

var centre := Vector2(550, 550)  # the tree point in the middle of the view
var zoom := 0.55
var _step := START_ZOOM
var _opened = null               # the tree it was last shown for
var _hover := ""
var _path: Array = []            # what a click on the hovered node would learn
var _press := Vector2.INF        # where the button went down
var _dragging := false
var _names := {}                 # zoom step -> {node id: [offset in px of the text's left baseline, its width]}
var _names_of = null             # the tree those were laid out for

var pop_room := 0.0              # px right of the map that the window may cover (SkillScreen)
var _pop: Panel
var _pop_box: StyleBoxFlat
var _pop_text: RichTextLabel
var _pop_cost: Label
var _pop_have: Label
var _pop_after: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	process_mode = Node.PROCESS_MODE_ALWAYS       # the panel pauses the game


func _ready() -> void:
	_pop = Panel.new()
	_pop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pop.visible = false
	_pop_box = StyleBoxFlat.new()
	_pop_box.bg_color = Color("15101f")
	_pop_box.set_border_width_all(1)
	_pop.add_theme_stylebox_override("panel", _pop_box)
	add_child(_pop)
	_pop_text = RichTextLabel.new()
	_pop_text.bbcode_enabled = true
	_pop_text.scroll_active = false
	_pop_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pop_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pop_text.add_theme_font_size_override("normal_font_size", Game.font_px(8))
	_pop_text.add_theme_color_override("default_color", Color("e4deee"))
	_pop_text.add_theme_constant_override("line_separation", -1)
	_pop_text.add_theme_constant_override("table_v_separation", 0)
	_pop_text.add_theme_constant_override("table_h_separation", 8)
	_pop.add_child(_pop_text)
	_pop_cost = _pop_label(HORIZONTAL_ALIGNMENT_LEFT)
	_pop_have = _pop_label(HORIZONTAL_ALIGNMENT_RIGHT)
	_pop_after = _pop_label(HORIZONTAL_ALIGNMENT_LEFT)
	resized.connect(func():
		_apply_zoom()
		_clamp())


func _pop_label(align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", Game.font_px(8))
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pop.add_child(l)
	return l


# ---------------- the view ----------------

## Show it: from your class's corner the first time in a run, then wherever you left it.
func open_at_you() -> void:
	if _opened != Game.tree:
		_opened = Game.tree
		centre = (Game.tree.nodes[Game.tree.start_id()].pos as Vector2).move_toward(Game.tree.CENTRE, 20.0)
		_step = START_ZOOM
	_hover = ""
	_apply_zoom()
	_clamp()
	refresh()


## Something was learned, or the points changed.
func refresh() -> void:
	_set_hover(_hover, true)


func to_px(at: Vector2) -> Vector2:
	return size * 0.5 + (at - centre) * zoom


func to_tree(px: Vector2) -> Vector2:
	return centre + (px - size * 0.5) / zoom


func _apply_zoom() -> void:
	zoom = maxf(float(ZOOMS[_step]), minf(size.x, size.y) / (TREE_R * 2.0))


## Keep some of the tree in view.
func _clamp() -> void:
	var room := Vector2(maxf(TREE_R + 20.0 - size.x * 0.5 / zoom, 0.0), maxf(TREE_R + 20.0 - size.y * 0.5 / zoom, 0.0))
	centre = centre.clamp(Vector2(550, 550) - room, Vector2(550, 550) + room)
	queue_redraw()


func _zoom_by(by: int, px: Vector2) -> void:
	var keep := to_tree(px)
	_step = clampi(_step + by, 0, ZOOMS.size() - 1)
	_apply_zoom()
	centre = keep - (px - size * 0.5) / zoom      # what's under the mouse stays under it
	_clamp()
	_fill_pop()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var m := event as InputEventMouseMotion
		if _press != Vector2.INF and (_dragging or m.position.distance_to(_press) > DRAG_FROM):
			if not _dragging:
				_dragging = true
				centre -= (m.position - _press) / zoom
				_set_hover("")
			else:
				centre -= m.relative / zoom
			_clamp()
			return
		_set_hover(_node_at(m.position))
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_zoom_by(1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1, mb.position)
					accept_event()
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE:
				if mb.pressed:
					_press = mb.position
					_dragging = false
				else:
					var clicked := _press != Vector2.INF and not _dragging and mb.button_index == MOUSE_BUTTON_LEFT
					_press = Vector2.INF
					_dragging = false
					if clicked:
						var id := _node_at(mb.position)
						if id != "":
							_set_hover(id)
							picked.emit(id)
				accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and not _dragging:
		_set_hover("")
	elif what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_press = Vector2.INF
		_dragging = false


func _node_at(px: Vector2) -> String:
	var best := ""
	var best_d := INF
	for id: String in Game.tree.nodes:
		var n: Dictionary = Game.tree.nodes[id]
		var d := px.distance_to(to_px(n.pos))
		if d <= maxf(HIT[n.kind], _radius(n) + 2.0) and d < best_d and n.kind != "start":
			best_d = d
			best = id
	return best


func _set_hover(id: String, force: bool = false) -> void:
	if id == _hover and not force:
		return
	_hover = id
	_path = Game.skill_path(id) if id != "" else []
	_fill_pop()
	hovered.emit(id)
	queue_redraw()
	if id != "" and Game.pad.active and not force:
		_bring_in.call_deferred(id)


## A controller's pick near the edge: slide the map so there's somewhere to go next, and keep the pick on it.
func _bring_in(id: String) -> void:
	if id != _hover or not is_visible_in_tree():
		return
	var at := to_px(Game.tree.nodes[id].pos)
	var want := at.clamp(Vector2(EDGE, EDGE), size - Vector2(EDGE, EDGE))
	if want.distance_to(at) < 0.5:
		return
	centre += (at - want) / zoom
	_clamp()
	_fill_pop()
	Game.pad._select(self, get_global_transform_with_canvas() * _pad_rect(id))


func _pad_rect(id: String) -> Rect2:
	return Rect2(to_px(Game.tree.nodes[id].pos) - Vector2(6, 6), Vector2(12, 12))


## Spots the controller's D-pad can select (Gamepad): the nodes in view, in local pixels.
func pad_targets() -> Array:
	var out: Array = []
	var inside := Rect2(Vector2.ZERO, size).grow(-2.0)
	for id: String in Game.tree.nodes:
		if Game.tree.nodes[id].kind != "start" and inside.has_point(to_px(Game.tree.nodes[id].pos)):
			out.append(_pad_rect(id))
	return out


# ---------------- the window beside the hovered node ----------------

func _bb(col: Color, text: String) -> String:
	return "[color=#%s]%s[/color]" % [col.to_html(false), text]


## Fill the window in. If it can't keep clear of the path at its usual width, try the others.
func _fill_pop() -> void:
	if _pop == null:
		return
	_pop.visible = _hover != ""
	if _hover == "":
		return
	var usual := POP_WIDE if Game.tree.stat_lines(_path, Game.road_mult(_path)).size() > WIDE_FROM else POP_W
	var best := usual
	var least := 1 << 30
	for w: float in [usual, POP_WIDE, POP_W, POP_WIDEST]:
		_lay_pop(w)
		var covers := _place_pop()
		if covers == 0:
			return
		if covers < least:
			least = covers
			best = w
	_lay_pop(best)
	_place_pop()


func _lay_pop(w: float) -> void:
	var t := Game.tree
	var n: Dictionary = t.nodes[_hover]
	var col := _color(n)
	var lines := PackedStringArray()
	lines.append("[font_size=%d]%s[/font_size]" % [Game.font_px(11), _bb(col, n.name)])
	var where: String = t.REGION_NAMES[n.region]
	for cid: String in t.CLASSES:
		if _hover in t.clusters[cid]:
			where = t.CLASSES[cid].name
	var kind: String = t.KIND_NAMES[n.kind]
	var learned := Game.has_skill(_hover)
	var way := "learned" if learned else ("next to what you have" if _path.size() == 1 else "shortest path: %d nodes" % _path.size())
	if n.kind == "fusion":
		where = "%s of %s and %s" % [where, _bb(t.COLORS[n.pair[0]], t.REGION_NAMES[n.pair[0]]), _bb(t.COLORS[n.pair[1]], t.REGION_NAMES[n.pair[1]])]
	lines.append(_bb(C_DIM, "%s · %s" % [("%s %s" % [where, kind]).strip_edges(), way]))
	if n.desc != n.name:
		lines.append(n.desc)
	var need := t.needs_text(_hover)
	if need != "":
		lines.append(_bb(C_SHORT, need))
	if _path.size() > 1:
		lines.append("[font_size=4] [/font_size]")
		lines.append(_bb(C_DIM, "The whole path gives you"))
		var stats: Array = t.stat_lines(_path, Game.road_mult(_path))
		if w > POP_W:
			var cells := ""
			for l: String in stats:
				cells += "[cell expand=1]%s[/cell]" % _bb(C_GOOD, l)
			lines.append("[table=2]%s[/table]" % cells)
		else:
			for l: String in stats:
				lines.append(_bb(C_GOOD, l))
		for id: String in _path:
			if id != _hover and t.nodes[id].perk != "":
				lines.append("%s: %s" % [_bb(_color(t.nodes[id]), t.nodes[id].name), t.nodes[id].desc])
	_pop_text.text = "\n".join(lines)
	_pop_text.position = Vector2(6, 3)
	_pop_text.size = Vector2(w - 12.0, 10.0)
	var h := _pop_text.get_content_height() + 3.0
	_pop_text.size.y = h
	h += 4.0
	var cost := _path.size()
	for l: Label in [_pop_cost, _pop_have, _pop_after]:
		l.visible = not learned
	if not learned:
		var short := cost - Game.skill_points
		_pop_cost.text = "Costs %d point%s" % [cost, "" if cost == 1 else "s"]
		_pop_cost.add_theme_color_override("font_color", C_SHORT if short > 0 else C_GOLD)
		_pop_have.text = "You have %d" % Game.skill_points
		if short > 0:
			_pop_after.text = "%d short" % short
		elif not Game.can_spend():
			_pop_after.text = "Points are spent at the mirror"
		else:
			_pop_after.text = "%d left after · click to learn%s" % [-short, " them all" if cost > 1 else ""]
		_pop_after.add_theme_color_override("font_color", C_SHORT if short > 0 else C_DIM)
		h += 3.0
		_pop_cost.position = Vector2(6, h)
		_pop_have.position = Vector2(6, h)
		_pop_after.position = Vector2(6, h + 11.0)
		for l: Label in [_pop_cost, _pop_have, _pop_after]:
			l.size = Vector2(w - 12.0, 12.0)
		h += 26.0
	_pop.size = Vector2(w, h)
	_pop_box.border_color = col


## The closest spot to the node that leaves the whole path in view (Drayton, Dec 21 2026: "the tooltip can obscure the
## path being selected"). It may reach over the column beside the map (`pop_room`) when the map has no such spot.
## Returns how many of the path's marks it is too close to (0: clear).
func _place_pop() -> int:
	var at := to_px(Game.tree.nodes[_hover].pos)
	var marks := _path_marks()
	var yours: Array = []                          # what you have already is better left in view too
	for id: String in Game.skills.keys() + [Game.tree.start_id()]:
		var q := to_px(Game.tree.nodes[id].pos)
		if Rect2(Vector2.ZERO, size).has_point(q):
			yours.append(q)
	var room := Vector2(maxf(size.x + pop_room - _pop.size.x - 3.0, 3.0), maxf(size.y - _pop.size.y - 3.0, 3.0))
	var best := Vector2(3, 3)
	var best_score := INF
	for i in ceili((room.x - 3.0) / POP_STEP) + 1:
		for j in ceili((room.y - 3.0) / POP_STEP) + 1:
			var spot := Vector2(minf(3.0 + i * POP_STEP, room.x), minf(3.0 + j * POP_STEP, room.y))
			var score := at.distance_to(at.clamp(spot, spot + _pop.size)) + maxf(spot.x + _pop.size.x - size.x, 0.0) * 0.5
			var box := Rect2(spot, _pop.size).grow(POP_CLEAR)
			for q: Vector2 in yours:
				if box.has_point(q):
					score += 12.0
			if score >= best_score:
				continue
			for q: Vector2 in marks:
				if box.has_point(q):
					score += 1000.0
					if score >= best_score:
						break
			if score < best_score:
				best_score = score
				best = spot
	_pop.global_position = global_position + best.round()
	return marks.filter(func(q): return Rect2(best, _pop.size).grow(POP_CLEAR).has_point(q)).size()


## Points along the path a click would take, from what you have to the hovered node, where they're in view.
func _path_marks() -> Array:
	var stops: Array = [to_px(Game.tree.nodes[_hover].pos)]
	if not _path.is_empty():
		stops = [to_px(Game.tree.nodes[_path_from()].pos)]
		for id: String in _path:
			stops.append(to_px(Game.tree.nodes[id].pos))
	var inside := Rect2(Vector2.ZERO, size)
	var out: Array = [stops[-1]]
	for i in range(1, stops.size()):
		var n := maxi(ceili((stops[i] as Vector2).distance_to(stops[i - 1]) / 6.0), 1)
		for k in n:
			var q := (stops[i - 1] as Vector2).lerp(stops[i], float(k) / n)
			if inside.has_point(q):
				out.append(q)
	return out


# ---------------- drawing ----------------

func _radius(n: Dictionary) -> float:
	return maxf(RADII[n.kind] * zoom, MIN_RADII[n.kind])


## A node's colour: another class's skills, which you can walk through but not use, are dim.
func _color(n: Dictionary) -> Color:
	var c: Color = Game.tree.COLORS[n.region]
	return c.darkened(0.45) if n.needs != "" and n.needs != Game.player_class else c


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_BG)
	var t := Game.tree
	if t == null:
		return
	var font := get_theme_font("font", "Label")
	var view := Rect2(Vector2.ZERO, size).grow(30.0)
	var start := t.start_id()
	for l: Array in t.links:
		var a := to_px(t.nodes[l[0]].pos)
		var b := to_px(t.nodes[l[1]].pos)
		if not view.intersects(Rect2(a, Vector2.ZERO).expand(b).grow(1.0)):
			continue
		var on: bool = (Game.has_skill(l[0]) or l[0] == start) and (Game.has_skill(l[1]) or l[1] == start)
		draw_line(a, b, C_ON if on else C_LINK, maxf((3.0 if on else 2.0) * zoom, 0.8 if on else 0.5))
	for i in _path.size():                         # the way to the hovered node
		var a := to_px(t.nodes[_path[i]].pos)
		var from := _path_from() if i == 0 else String(_path[i - 1])
		draw_line(to_px(t.nodes[from].pos), a, C_GOLD, maxf(4.5 * zoom, 1.3))
	for id: String in t.nodes:
		if view.has_point(to_px(t.nodes[id].pos)):
			_draw_node(font, id)
	if _hover != "":
		var n: Dictionary = t.nodes[_hover]
		draw_arc(to_px(n.pos), _radius(n) + maxf(7.0 * zoom, 2.5), 0.0, TAU, 40, Color.WHITE, 1.0)
	for l: Dictionary in t.labels:
		var c: Color = t.COLORS[l.region]
		var px := Game.font_px(10 if zoom >= 0.35 else 8)
		var text: String = l.text
		var dim: bool = l.region == "class" and not text.begins_with(t.CLASSES[t.player_class].name)
		_text(font, px, to_px(l.pos), text, c.darkened(0.4) if dim else c, l.dir.x)
	if zoom >= NAMES_FROM:
		var spots: Dictionary = _name_spots(font)
		for id: String in spots:
			var at := to_px(t.nodes[id].pos)
			if not view.has_point(at):
				continue
			var n: Dictionary = t.nodes[id]
			var c: Color = C_ROAD_NAME if n.region == "basic" else _color(n)
			_outlined(font, NAME_PX, at + spots[id], n.name, c)


## From a class's start to the middle of its name: on the outer side, where no road runs.
func _start_name(font: Font, n: Dictionary) -> Vector2:
	var w := font.get_string_size(n.name, HORIZONTAL_ALIGNMENT_LEFT, -1, Game.font_px(9)).x
	var out := signf(n.pos.x - Game.tree.CENTRE.x) if absf(n.pos.x - Game.tree.CENTRE.x) > 1.0 else 0.0
	if out == 0.0:                                   # the top one: above its ring road, right of the way up
		return Vector2(_radius(n) * 0.6 + 4.0 + w * 0.5, -_radius(n) - 4.0)
	return Vector2(out * (_radius(n) + 4.0 * zoom + 5.0 + w * 0.5), 0.0)


## Where the way to the hovered node leaves what you have.
func _path_from() -> String:
	for n: String in Game.tree.near[_path[0]]:
		if Game.has_skill(n):
			return n
	return Game.tree.start_id()


func _draw_node(font: Font, id: String) -> void:
	var t := Game.tree
	var n: Dictionary = t.nodes[id]
	var p := to_px(n.pos)
	var r := _radius(n)
	var col := _color(n)
	var on := Game.has_skill(id)
	var way: bool = id in _path
	var edge: Color = C_ON if on else (C_GOLD if way else col)
	var fill: Color = col if on else (C_GOLD.darkened(0.7) if way else C_FILL)
	match n.kind:
		"small":
			if not on and not way:
				edge = C_ROAD_EDGE if n.region == "basic" else Color(col, 0.6)
			draw_circle(p, r, edge)
			draw_circle(p, maxf(r - maxf(1.5 * zoom, 0.45), 0.4), fill)
		"notable":
			draw_circle(p, r, edge)
			draw_circle(p, r - maxf(2.2 * zoom, 0.6), fill)
			draw_circle(p, r * 0.36, C_FILL if on else (C_GOLD if way else col))
		"key":
			draw_colored_polygon(_octagon(p, r), edge)
			draw_colored_polygon(_octagon(p, r - maxf(2.4 * zoom, 0.7)), fill)
			var d := r * 0.45
			draw_colored_polygon(PackedVector2Array([p + Vector2(d, 0), p + Vector2(0, d), p + Vector2(-d, 0), p + Vector2(0, -d)]),
					C_FILL if on else (C_GOLD if way else col))
		"wild":
			draw_colored_polygon(_star(p, r), edge)
			draw_colored_polygon(_star(p, r - maxf(3.0 * zoom, 0.9)), fill)
			draw_circle(p, r * 0.24, C_FILL if on else (C_GOLD if way else col))
		"fusion":                                  # half and half: the two statuses' colours
			var left: Color = t.COLORS[n.pair[0]]
			var right: Color = t.COLORS[n.pair[1]]
			draw_circle(p, r, edge if on or way else C_FILL)
			draw_circle(p, r - maxf(1.6 * zoom, 0.5), C_FILL)
			var thick := maxf(3.4 * zoom, 1.0)
			var at_r := r - (maxf(1.6 * zoom, 0.5) if on or way else 0.0) - thick * 0.5
			draw_arc(p, at_r, PI * 0.5, PI * 1.5, 20, left, thick)
			draw_arc(p, at_r, -PI * 0.5, PI * 0.5, 20, right, thick)
			if on:
				draw_circle(p, at_r - thick * 0.5, C_ON)
			draw_colored_polygon(_half(p, r * 0.42, true), left)
			draw_colored_polygon(_half(p, r * 0.42, false), right)
		"start":
			var mine := id == t.start_id()
			var c: Color = t.COLORS["class"] if mine else (t.COLORS["class"] as Color).darkened(0.55)
			draw_arc(p, r + 4.0 * zoom, 0.0, TAU, 40, Color(c, 0.5), maxf(1.5 * zoom, 0.5))
			draw_circle(p, r, c)
			draw_circle(p, r - maxf(3.0 * zoom, 0.9), Color("2a2a36"))
			if zoom >= NAMES_FROM:
				_text(font, Game.font_px(10), p, String(n.name).left(1), c, 0.0)
				_text(font, Game.font_px(9), p + _start_name(font, n), n.name, c, 0.0)
			return
	if n.rolled and zoom >= 0.35:                  # a dashed ring: rolled this run
		var rr := r + (4.0 if n.kind == "notable" else 5.0) * zoom
		for i in 10:
			draw_arc(p, rr, TAU * i / 10.0, TAU * (i + 0.5) / 10.0, 4, Color(1, 1, 1, 0.6), maxf(1.2 * zoom, 0.5))
	if not on and not way and t.open(id, Game.skills) and Game.skill_points > 0:
		draw_arc(p, r + maxf(2.5 * zoom, 1.0), 0.0, TAU, 28, C_GOLD, maxf(1.6 * zoom, 0.6))


func _octagon(p: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 8:
		out.append(p + Vector2.from_angle(TAU * (i + 0.5) / 8.0) * r)
	return out


## An eight-pointed star: a Wildcard.
func _star(p: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 16:
		out.append(p + Vector2.from_angle(TAU * i / 16.0 - PI * 0.5) * (r if i % 2 == 0 else r * 0.66))
	return out


## The left or right half of a disc.
func _half(p: Vector2, r: float, left: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 13:
		out.append(p + Vector2.from_angle((PI * 0.5 if left else -PI * 0.5) + PI * i / 12.0) * r)
	return out


## Text centred on `at`, or running left (-1) or right (1) from it.
func _text(font: Font, px: int, at: Vector2, s: String, col: Color, run: float = 0.0) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var x := at.x - w * 0.5 if run == 0.0 else (at.x if run > 0.0 else at.x - w)
	_outlined(font, px, Vector2(x, at.y + px * 0.32), s, col)


func _outlined(font: Font, px: int, base: Vector2, s: String, col: Color) -> void:
	draw_string_outline(font, base, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 3, C_BG)
	draw_string(font, base, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)


# ---------------- names beside the nodes ----------------

## {id: where the name's baseline starts, in px from the node}, for this zoom: the free spot round each notable and
## keystone that covers no node, road, title or other name (keystones choose first).
func _name_spots(font: Font) -> Dictionary:
	var t := Game.tree
	if _names_of != t:
		_names_of = t
		_names.clear()
	if _names.has(_step):
		return _names[_step]
	var boxes: Array = []        # big nodes and titles (dots: small nodes), in px round the tree's origin
	var dots: Array = []
	for id: String in t.nodes:
		var n: Dictionary = t.nodes[id]
		var r := _radius(n) + (4.0 * zoom + 1.0 if n.kind != "small" else 0.5)
		(dots if n.kind == "small" else boxes).append(Rect2((n.pos as Vector2) * zoom - Vector2(r, r), Vector2(r, r) * 2.0))
		if n.kind == "start":
			boxes.append(Rect2((n.pos as Vector2) * zoom + _start_name(font, n) - Vector2(24, 6), Vector2(48, 12)))
	for l: Dictionary in t.labels:
		var px := Game.font_px(10)
		var w := font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var at: Vector2 = l.pos * zoom
		at.x -= w * 0.5 if l.dir.x == 0.0 else (0.0 if l.dir.x > 0.0 else w)
		boxes.append(Rect2(at - Vector2(1, px * 0.5), Vector2(w + 2.0, px)))
	var ids: Array = t.nodes.keys().filter(func(id): return not t.nodes[id].kind in ["small", "start"])
	ids.sort_custom(func(a, b): return t.nodes[a].kind != "notable" and t.nodes[b].kind == "notable")
	var out := {}
	var named: Array = []
	for id: String in ids:
		var n: Dictionary = t.nodes[id]
		var at: Vector2 = n.pos * zoom
		var w := font.get_string_size(n.name, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_PX).x
		var r := _radius(n) + 4.0 * zoom + 3.0
		var reach := Rect2(at, Vector2.ZERO).grow(w + r + 14.0)
		var here: Array = boxes.filter(func(b): return reach.intersects(b))
		var small: Array = dots.filter(func(b): return reach.intersects(b))
		var roads: Array = []
		for l: Array in t.links:
			var a: Vector2 = t.nodes[l[0]].pos * zoom
			var b: Vector2 = t.nodes[l[1]].pos * zoom
			if reach.intersects(Rect2(a, Vector2.ZERO).expand(b).grow(0.5)):
				roads.append([a, b])
		var best := Rect2()
		var best_score := INF
		# beside it, under or over it, off a corner, then a line further out; [x, y of the text's middle, cost]
		for s: Array in [[r, 0.0, 0.0], [-r - w, 0.0, 0.0], [-w * 0.5, r + 4.0, 1.0], [-w * 0.5, -r - 4.0, 1.0],
				[r - 2.0, r - 1.0, 2.0], [r - 2.0, 1.0 - r, 2.0], [2.0 - r - w, r - 1.0, 2.0], [2.0 - r - w, 1.0 - r, 2.0],
				[-w * 0.25, r + 4.0, 2.0], [-w * 0.75, r + 4.0, 2.0], [-w * 0.25, -r - 4.0, 2.0], [-w * 0.75, -r - 4.0, 2.0],
				[-w * 0.5, r + 12.0, 5.0], [-w * 0.5, -r - 12.0, 5.0], [r + 6.0, r + 4.0, 5.0], [-r - 6.0 - w, r + 4.0, 5.0]]:
			var box := Rect2(at + Vector2(s[0] - 1.0, s[1] - 4.5), Vector2(w + 2.0, 9.0))
			var score: float = s[2]
			for b: Rect2 in here:
				if box.intersects(b):
					score += 12.0
			for b: Rect2 in small:
				if box.intersects(b):
					score += 6.0
			for b: Rect2 in named:
				if box.intersects(b):
					score += 40.0
			for seg: Array in roads:
				if _crosses(box, seg[0], seg[1]):
					score += 5.0
			if score < best_score:
				best_score = score
				best = box
		if best_score >= HIDE_FROM:            # no room at this zoom: zooming in shows it, and hovering names it
			continue
		named.append(best)
		out[id] = best.position + Vector2(1.0, 4.5 + NAME_PX * 0.32) - at
	_names[_step] = out
	return out


static func _crosses(box: Rect2, a: Vector2, b: Vector2) -> bool:
	for i in 9:
		if box.has_point(a.lerp(b, i / 8.0)):
			return true
	return false
