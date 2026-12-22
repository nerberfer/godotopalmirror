extends Control
## The symbol a run's skill tree path draws: every learned node and the roads between them, fitted to this control.
## `data` comes from RunLog.symbol_of. `progress` 0 to 1 draws it from the class's start outwards.
## No class_name on purpose: the screens preload it.

const SkillTree := preload("res://scripts/Important/skill_tree.gd")
const C_CORE := Color("fff8ea")
const C_RIM := Color("8fdcf2")
const FILL := 0.9               # the shape's share of the ring round it
const MIN_REACH := 70.0          # tree units: a path of two or three nodes isn't blown up past this
const DOTS := {"small": 1.0, "notable": 1.9, "key": 2.9, "wild": 2.7, "fusion": 2.9, "start": 2.4}

var data: Dictionary = {}
var progress := 1.0:
	set(v):
		progress = v
		queue_redraw()

var _depth: Array = []           # steps from the start, per node
var _deepest := 1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_symbol(d: Dictionary) -> void:
	data = d
	_depth.clear()
	_deepest = 1.0
	var n: int = d.get("nodes", []).size()
	var near: Array = []
	for i in n:
		near.append([])
		_depth.append(-1)
	for l: Array in d.get("links", []):
		near[int(l[0])].append(int(l[1]))
		near[int(l[1])].append(int(l[0]))
	if n > 0:
		_depth[0] = 0
		var queue: Array = [0]
		while not queue.is_empty():
			var i: int = queue.pop_front()
			for k: int in near[i]:
				if _depth[k] < 0:
					_depth[k] = _depth[i] + 1
					queue.append(k)
		_deepest = maxf(_depth.max(), 1.0)
	queue_redraw()


## How far along something `depth` steps out is (0 not yet, 1 there).
func _shown(depth: float) -> float:
	return clampf(progress * (_deepest + 1.0) - depth, 0.0, 1.0)


func _draw() -> void:
	var nodes: Array = data.get("nodes", [])
	var mid := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 1.0
	if r < 4.0:
		return
	var thin := maxf(r * 0.008, 0.4)
	draw_arc(mid, r, -PI * 0.5, -PI * 0.5 + TAU * clampf(progress * 2.0, 0.0, 1.0), 96, Color(C_RIM, 0.45), thin, true)
	draw_arc(mid, r * 0.955, 0.0, TAU, 96, Color(C_RIM, 0.16 * progress), thin, true)
	if nodes.is_empty():
		return
	var box := Rect2(_at(nodes[0]), Vector2.ZERO)
	for n: Array in nodes:
		box = box.expand(_at(n))
	var from := box.get_center()
	var reach := MIN_REACH
	for n: Array in nodes:
		reach = maxf(reach, from.distance_to(_at(n)))
	var k := r * FILL / reach
	var w := clampf(k * 4.0, r * 0.012, r * 0.04)         # line width
	var cut: Array = []                                    # [from, to, colour from, colour to]
	for l: Array in data.get("links", []):
		var a := int(l[0])
		var b := int(l[1])
		if _depth[a] > _depth[b]:
			var t := a
			a = b
			b = t
		var on := _shown(_depth[a])
		if on > 0.0:
			var pa := mid + (_at(nodes[a]) - from) * k
			var pb := mid + (_at(nodes[b]) - from) * k
			cut.append([pa, pa.lerp(pb, on), _color(nodes[a]), _color(nodes[b])])
	# a glow, the coloured line, then a bright core
	for pass_: Array in [[6.0, 0.07], [3.4, 0.14], [1.0, 1.0]]:
		for c: Array in cut:
			draw_polyline_colors([c[0], (c[0] + c[1]) * 0.5, c[1]], [Color(c[2], pass_[1]), Color((c[2] as Color).lerp(c[3], 0.5), pass_[1]),
					Color(c[3], pass_[1])], w * pass_[0], true)
	for c: Array in cut:
		draw_line(c[0], c[1], Color(C_CORE, 0.8), w * 0.35, true)
	for i in nodes.size():
		var on := _shown(_depth[i] - 0.4)
		if on > 0.0:
			_mark(mid + (_at(nodes[i]) - from) * k, String(nodes[i][2]), _color(nodes[i]), w * on)


func _mark(p: Vector2, kind: String, col: Color, w: float) -> void:
	var r: float = w * float(DOTS.get(kind, 1.0))
	if kind != "small":
		draw_circle(p, r * 1.9, Color(col, 0.14), true, -1.0, true)
	match kind:
		"small":
			draw_circle(p, r, col, true, -1.0, true)
			draw_circle(p, r * 0.5, C_CORE, true, -1.0, true)
		"notable":
			_diamond(p, r * 1.25, col)
			_diamond(p, r * 0.6, C_CORE)
		"start":
			draw_circle(p, r, SkillTree.COLORS["class"], true, -1.0, true)
			draw_circle(p, r * 0.6, Color("15101f"), true, -1.0, true)
			draw_circle(p, r * 0.25, C_CORE, true, -1.0, true)
		_:                                               # keystones, Wildcards and Fusions: an eight-pointed star
			var pts := PackedVector2Array()
			for i in 16:
				pts.append(p + Vector2.from_angle(TAU * i / 16.0 - PI * 0.5) * r * (1.25 if i % 4 == 0 else (0.95 if i % 2 == 0 else 0.62)))
			draw_colored_polygon(pts, col)
			_diamond(p, r * 0.5, C_CORE)


func _diamond(p: Vector2, r: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)]), col)


static func _at(n: Array) -> Vector2:
	return Vector2(float(n[0]), float(n[1]))


static func _color(n: Array) -> Color:
	return SkillTree.COLORS.get(String(n[3]), Color.WHITE)
