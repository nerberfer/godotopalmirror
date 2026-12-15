extends Node2D
class_name HitSlash
## The hit mark on an enemy: a crescent slash where the blade met it, cut along the swing.
## It replaced the white hit flash and the blood/spark bursts (Drayton, Dec 15 2026).
##
## Size says how well the hit was timed (off the beat smallest, then Glance, Clean, Flawless;
## a finisher is bigger again and crossed). Colour says how long the string is (the running
## streak): silver off the beat, then white, pale gold, gold, opal, and an opal shimmer
## (cyan to pink along the blade) on long strings.
##
## Like BloodSpray it is anchored in the world but drawn on the HUD's full-resolution overlay
## (group "WorldTextLayer"), so it stays crisp and always shows on top of the enemy, sprite
## or 3D model alike. It rides along with the enemy it was cut into.

const DRAW_TIME := 0.05          # the cut sweeps on from tail to tip
const HOLD := 0.22               # stays whole this long (past the hit-stop, shake and swing camera)
const LIFE := 0.5                # then it thins and fades
const TOWARD_AIM := 0.6          # how far the mark moves from the blade's contact toward where you look on the body
const EDGE := 0.1                # kept this fraction of the screen in from every edge
const MAX_SCREEN := 0.42         # never longer than this fraction of the screen height (point blank)

## Length in metres by timing: off the beat, Glance, Clean, Flawless.
const SIZE_OFFBEAT := 0.45
const SIZE_GRADE := [0.65, 0.9, 1.2]
const SIZE_FINISHER := 1.35      # a finisher's mark, times its grade's size

## Colour by streak (timed links in a row). A row applies from its count up.
const TIERS := [
	[0, Color(0.74, 0.74, 0.78)],    # off the beat: dull silver
	[1, Color(1.0, 0.97, 0.92)],     # white
	[2, Color(1.0, 0.91, 0.62)],     # pale gold
	[4, Color(1.0, 0.78, 0.26)],     # gold
	[6, Color(0.55, 0.9, 1.0)],      # opal
]
const SHIMMER_FROM := 9          # from here the blade shimmers opal cyan to pink
const C_SHIMMER_A := Color(0.55, 0.92, 1.0)
const C_SHIMMER_B := Color(1.0, 0.66, 0.9)

var _cam: Camera3D
var _anchor: Node3D
var _offset := Vector3.ZERO      # contact point relative to the anchor
var _pos := Vector3.ZERO
var _dir := Vector3.ZERO         # the blade's travel, in the world
var _len := 0.8
var _color := Color.WHITE
var _shimmer := false
var _flawless := false
var _finisher := false
var _bow := 1.0                  # which way the crescent bulges (random)
var _age := 0.0


## Colour for a streak count.
static func streak_color(streak: int) -> Color:
	var c: Color = TIERS[0][1]
	for t in TIERS:
		if streak >= int(t[0]):
			c = t[1]
	return c


## Length in metres for a hit's timing. grade: 0 Glance, 1 Clean, 2 Flawless; timed: on the beat.
static func size_for(timed: bool, grade: int, finisher: bool) -> float:
	var s: float = float(SIZE_GRADE[clampi(grade, 0, 2)]) if timed else SIZE_OFFBEAT
	return s * (SIZE_FINISHER if finisher and timed else 1.0)


## enemy: what it was cut into (followed while alive). pos: contact point. dir: blade travel (world).
## info: "timed" (bool), "grade" (0-2), "finisher" (bool), "streak" (int).
static func spawn(from: Node3D, enemy: Node3D, pos: Vector3, dir: Vector3, info: Dictionary = {}) -> HitSlash:
	if not from.is_inside_tree():
		return null
	var layer := from.get_tree().get_first_node_in_group("WorldTextLayer") as Control
	var cam := from.get_viewport().get_camera_3d()
	if layer == null or cam == null:
		return null
	if enemy:
		pos = _visible_point(cam, enemy, pos)
	# none through walls (it draws on top of everything)
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, pos, 1)
	if not from.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		return null
	var timed: bool = info.get("timed", false)
	var grade: int = int(info.get("grade", 1))
	var fin: bool = info.get("finisher", false) and timed
	var streak: int = int(info.get("streak", 0)) if timed else 0
	var s := HitSlash.new()
	s._cam = cam
	s._anchor = enemy
	s._pos = pos
	s._offset = pos - enemy.global_position if enemy else Vector3.ZERO
	s._dir = dir if dir.length() > 0.01 else cam.global_transform.basis.x
	s._len = size_for(timed, grade, fin)
	s._color = streak_color(streak)
	s._shimmer = streak >= SHIMMER_FROM
	s._flawless = timed and grade >= 2
	s._finisher = fin
	s._bow = -1.0 if randf() < 0.5 else 1.0
	s.process_mode = Node.PROCESS_MODE_PAUSABLE
	layer.add_child(s)
	layer.move_child(s, 0)                       # under damage numbers
	return s


## Where on the body to draw it: the blade's contact point often lies on the enemy's edge, where
## the swing camera, the weapon's own motion and the screen edge hide it (Drayton). Pull it toward
## the spot on the body nearest the crosshair, where you are looking.
static func _visible_point(cam: Camera3D, enemy: Node3D, contact: Vector3) -> Vector3:
	var h := float(enemy.get("body_height")) if enemy.get("body_height") != null else 1.6
	var r := float(enemy.get("body_radius")) if enemy.get("body_radius") != null else 0.5
	var eye := cam.global_position
	var base := enemy.global_position
	var toward := eye - base
	toward.y = 0.0
	base += toward.normalized() * r * 0.7 if toward.length() > 0.01 else Vector3.ZERO
	var a := base + Vector3.UP * h * 0.25
	var b := base + Vector3.UP * h * 0.9
	# the point on the body's axis closest to the crosshair's ray
	var d := -cam.global_transform.basis.z
	var u := b - a
	var w := a - eye
	var uu := u.dot(u)
	var ud := u.dot(d)
	var den := uu - ud * ud
	var t := 0.5 if absf(den) < 1e-5 else clampf((ud * d.dot(w) - u.dot(w)) / den, 0.0, 1.0)
	return contact.lerp(a + u * t, TOWARD_AIM)


func _process(delta: float) -> void:
	if _cam == null or not is_instance_valid(_cam):
		queue_free()
		return
	_age += delta
	if _age >= LIFE:
		queue_free()
		return
	if _anchor != null and is_instance_valid(_anchor) and _anchor.is_inside_tree():
		_pos = _anchor.global_position + _offset
	queue_redraw()


## World point -> overlay pixels, plus pixels per metre at that depth. Empty if behind.
func _project(p: Vector3) -> Array:
	if _cam.is_position_behind(p):
		return []
	var sub := _cam.get_viewport().get_visible_rect().size
	var lay := get_viewport_rect().size
	var s := _cam.unproject_position(p) / sub * lay
	var depth := -(_cam.global_transform.affine_inverse() * p).z
	var focal := lay.y * 0.5 / tan(deg_to_rad(_cam.fov) * 0.5)
	return [s, focal / maxf(depth, 0.05)]


func _draw() -> void:
	var pr := _project(_pos)
	var tip := _project(_pos + _dir * 0.3)
	if pr.is_empty() or tip.is_empty():
		return
	var along := (tip[0] as Vector2) - (pr[0] as Vector2)
	if along.length() < 0.5:
		along = Vector2.RIGHT
	var ang := along.angle()
	var len_px: float = minf(_len * float(pr[1]), get_viewport_rect().size.y * MAX_SCREEN * (_len / 1.4))
	len_px = maxf(len_px, 14.0)
	var reveal := clampf(_age / DRAW_TIME, 0.0, 1.0)
	var k := clampf((_age - HOLD) / (LIFE - HOLD), 0.0, 1.0)   # 0 fresh .. 1 gone
	var thin := 1.0 - k * k * 0.85
	var alpha := 1.0 - k * k * k
	var grow := 1.0 + 0.08 * k
	var view := get_viewport_rect().size
	var center: Vector2 = (pr[0] as Vector2).clamp(view * EDGE, view * (1.0 - EDGE))
	_slash(center, ang, len_px * grow, len_px * 0.14 * thin, reveal, alpha)
	if _finisher:
		# a finisher crosses it with a second cut
		var r2 := clampf((_age - DRAW_TIME * 0.6) / DRAW_TIME, 0.0, 1.0)
		if r2 > 0.0:
			_slash(center, ang + deg_to_rad(-70.0) * _bow, len_px * 0.8 * grow, len_px * 0.1 * thin, r2, alpha)
	if _flawless and reveal >= 1.0:
		_glint(center + Vector2.from_angle(ang) * len_px * 0.18, len_px, alpha * (1.0 - k))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## One crescent: tail at -half, tip at +half along `ang`, drawn on up to `reveal` (0-1).
func _slash(center: Vector2, ang: float, length: float, width: float, reveal: float, alpha: float) -> void:
	draw_set_transform(center, ang, Vector2.ONE)
	var n := 18
	var top := PackedVector2Array()
	var bot := PackedVector2Array()
	var us: Array = []
	for i in n + 1:
		var u := float(i) / n * reveal
		var x := (u - 0.5) * length
		var y := -_bow * length * 0.16 * (1.0 - pow(2.0 * u - 1.0, 2.0))
		# thick toward the leading end, a fine tail, a sharp tip
		var w := width * pow(sin(PI * u), 0.7) * (0.35 + 0.65 * u)
		top.append(Vector2(x, y - w))
		bot.append(Vector2(x, y + w * 0.55))
		us.append(u)
	var shadow := _outline(top, bot, width * 0.22)
	draw_colored_polygon(shadow, Color(0.03, 0.02, 0.05, 0.5 * alpha))
	var body := PackedVector2Array(top)
	var cols := PackedColorArray()
	for u in us:
		cols.append(_col(u, alpha))
	for i in range(n, -1, -1):
		body.append(bot[i])
		cols.append(_col(us[i], alpha))
	draw_polygon(body, cols)
	# white-hot core along the cut
	var core := PackedVector2Array()
	for i in n + 1:
		core.append(top[i].lerp(bot[i], 0.45))
	for i in range(n, -1, -1):
		core.append(top[i].lerp(bot[i], 0.8))
	draw_colored_polygon(core, Color(1.0, 1.0, 0.97, 0.9 * alpha))


func _col(u: float, alpha: float) -> Color:
	var c := C_SHIMMER_A.lerp(C_SHIMMER_B, u) if _shimmer else _color
	return Color(c.r, c.g, c.b, alpha)


## The slash's outline, pushed out by `pad`, for a dark edge that reads on bright sand.
func _outline(top: PackedVector2Array, bot: PackedVector2Array, pad: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := top.size()
	for i in n:
		out.append(top[i] + Vector2(0, -pad))
	out.append(top[n - 1] + Vector2(pad, 0))
	for i in range(n - 1, -1, -1):
		out.append(bot[i] + Vector2(0, pad))
	out.append(top[0] + Vector2(-pad, 0))
	return out


## A four-point glint for a Flawless hit.
func _glint(at: Vector2, length: float, alpha: float) -> void:
	var r := length * 0.2
	var w := r * 0.16
	draw_set_transform(at, PI * 0.25, Vector2.ONE)
	var c := Color(1.0, 1.0, 0.95, alpha)
	for rot in [0.0, PI * 0.5]:
		var d := Vector2.from_angle(rot)
		var s := Vector2(-d.y, d.x)
		draw_colored_polygon(PackedVector2Array([d * r, s * w, -d * r, -s * w]), c)
