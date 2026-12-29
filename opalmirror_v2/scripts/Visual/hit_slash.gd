extends Node2D
class_name HitSlash
## The hit mark on an enemy: a crescent slash where the blade met it, cut along the swing.
## It replaced the white hit flash and the blood/spark bursts (Drayton, Dec 15 2026).
##
## Forge to opal (Drayton, Dec 15 2026): it grows and hits harder as the string's running
## multiplier climbs (MeleeCombo._run_mult, the number the HUD shows). Colour: steel off the beat,
## then warm white, pale gold, gold, and from OPAL_FROM a saturated opal fire (cyan, violet,
## pink bands drifting along the blade and a tinted core, so it never reads as white; no dark
## outline, Drayton Dec 16 2026). Size and thickness grow with it; a glow from GLOW_FROM, a crossing cut from
## RING_FROM an impact ring bursting out of the cut, light streaks flying out from the opal tier
## and from FLARE_FROM a flare at the blade's tip (Drayton: one slash, other indicators instead of
## more cuts). With Game.flawless_timing (Dec 28 2026) opal is a Flawless hit's alone, at any multiplier, and the rest stop
## at gold. The hit grade scales it a
## little and a Flawless adds a glint; a Glance is plain steel whatever the multiplier; a finisher is a touch bigger and always rings.
##
## The shape follows the attack (Drayton, Dec 16 2026, from a mockup sheet): "slash" the crescent
## (sickle, spear finisher), "chop" a short deep wedge throwing chips (hatchet, spear falling cut),
## "stab" a puncture star (spear thrusts, war pick jab and finisher), "spike" a driven pin with
## cracks (war pick swings), "blunt" a shatter star (mace). WeaponMovesets.mark_for picks it.
## Colour, size, glow, rings, flare and streaks are the same for all of them.
##
## It is anchored in the world but drawn over it on the HUD's overlay (group "WorldTextLayer"),
## through a world-resolution pixel layer (_pixel_layer), so it always shows on top of the
## enemy, sprite or 3D model alike. It rides along with the enemy it was cut into.

const DRAW_TIME := 0.05          # the cut sweeps on from tail to tip
const HOLD := 0.22               # stays whole this long (past the hit-stop, shake and swing camera)
const LIFE := 0.5                # then it thins and fades
const TOWARD_AIM := 0.8          # how far the mark moves from the blade's contact toward where you look on the body
const INSET := 0.45              # kept within this fraction of the body's radius from its middle, side to side
const BAND := Vector2(0.3, 0.82) # and within this band of its height (Drayton: deeper in, not on the edge)
const EDGE := 0.1                # kept this fraction of the screen in from every edge
const PIXEL_SCALE := 2           # pixels per HUD pixel it is drawn at: the world's own (WorldView.RENDER_SCALE)
const MAX_SCREEN := 0.42         # never longer than this fraction of the screen height (point blank)

## Length in metres: SIZE_MIN at x1, SIZE_MAX at SIZE_TOP, a little more past it.
## Drayton, Dec 15 2026: scale up slowly, so colour and size take long strings to climb
## (the multiplier gains ~0.1 a link: gold ~x2.8 is about 18 links, opal x3.6 about 26).
const SIZE_MIN := 0.5
const SIZE_MAX := 1.3
const SIZE_TOP := 5.0
const GRADE_SCALE := [0.85, 1.0, 1.12]   # Glance, Solid, Flawless
const FINISHER_SCALE := 1.15

## Forge colours by multiplier (blended between rows), until the opal tier takes over.
const FORGE := [
	[1.12, Color(0.62, 0.64, 0.7)],    # off the beat and the first timed hit: steel
	[1.4, Color(1.0, 0.95, 0.86)],     # warm white
	[2.0, Color(1.0, 0.86, 0.5)],      # pale gold
	[2.8, Color(1.0, 0.7, 0.18)],      # gold
]
const OPAL_FROM := 3.6           # opal fire from here (a hard switch, so the new tier reads)
const OPAL_BANDS := [Color(0.18, 0.78, 1.0), Color(0.55, 0.38, 1.0), Color(1.0, 0.32, 0.74), Color(0.2, 0.95, 0.7)]
const GLOW_FROM := 2.2
const RING_FROM := 3.0           # an impact ring bursts out of the cut (a finisher always gets one)
const RING_TIME := 0.32
const FLARE_FROM := 4.5          # a flare at the blade's tip
const BLAZE_FROM := 5.5          # more streaks, brighter glow

const RUN_LOOK := 1.9            # a Flawless mark looks at least like this multiplier, and RUN_STEP more for each in a row:
const RUN_STEP := 0.55           # a glow at once, a ring from the 2nd, a flare from the 5th

static var _glow_tex: Texture2D

var _cam: Camera3D
var _anchor: Node3D
var _offset := Vector3.ZERO      # contact point relative to the anchor
var _pos := Vector3.ZERO
var _dir := Vector3.ZERO         # the blade's travel, in the world
var _len := 0.8
var _mult := 1.0
var _color := Color.WHITE
var _opal := false
var _flawless := false
var _finisher := false
var _bow := 1.0                  # which way the crescent bulges (random)
var _style := "slash"
var _rng := RandomNumberGenerator.new()   # fixed per mark, so its jagged shapes don't flicker
var _seed := 0
var _age := 0.0


## Forge colour for a multiplier (below the opal tier).
static func forge_color(mult: float) -> Color:
	if mult <= float(FORGE[0][0]):
		return FORGE[0][1]
	for i in FORGE.size() - 1:
		var m1: float = FORGE[i + 1][0]
		if mult <= m1:
			var m0: float = FORGE[i][0]
			return (FORGE[i][1] as Color).lerp(FORGE[i + 1][1], (mult - m0) / (m1 - m0))
	return FORGE[FORGE.size() - 1][1]


## Length in metres for a multiplier and grade (0 Glance, 1 Solid, 2 Flawless).
static func size_for(mult: float, grade: int, finisher: bool) -> float:
	var t := clampf((mult - 1.0) / (SIZE_TOP - 1.0), 0.0, 1.0)
	var s := lerpf(SIZE_MIN, SIZE_MAX, t) + 0.15 * clampf(mult - SIZE_TOP, 0.0, 1.5) / 1.5
	return s * float(GRADE_SCALE[clampi(grade, 0, 2)]) * (FINISHER_SCALE if finisher else 1.0)


## enemy: what it was cut into (followed while alive). pos: contact point. dir: blade travel (world).
## info: "timed" (bool), "grade" (0-2), "finisher" (bool), "mult" (the running multiplier).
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
	var mult: float = maxf(float(info.get("mult", 1.0)), 1.0) if timed else 1.0
	var s := HitSlash.new()
	s._cam = cam
	s._anchor = enemy
	s._pos = pos
	s._offset = pos - enemy.global_position if enemy else Vector3.ZERO
	s._dir = dir if dir.length() > 0.01 else cam.global_transform.basis.x
	s._mult = mult
	s._len = size_for(mult, grade, fin)
	s._color = forge_color(mult)
	s._opal = mult >= OPAL_FROM
	s._flawless = timed and grade >= 2
	if Game.flawless_timing:
		# opal is Flawless and nothing else is (Drayton, Dec 28 2026); the more in a row, the more of its show
		var run := int(info.get("run", 0))
		s._opal = run > 0
		s._mult = maxf(mult, RUN_LOOK + RUN_STEP * run) if run > 0 else minf(mult, RING_FROM - 0.01)
	if grade == 0:
		# a Glance skids off (Drayton, Dec 17 2026): a plain steel mark with none of the streak's
		# colour, glow or rings, so it reads apart from a clean hit (Player adds the sparks)
		s._mult = 1.0
		s._color = forge_color(1.0)
		s._opal = false
	s._finisher = fin
	s._bow = -1.0 if randf() < 0.5 else 1.0
	s._style = str(info.get("style", "slash"))
	s._seed = randi()
	s.process_mode = Node.PROCESS_MODE_PAUSABLE
	_pixel_layer(layer).add_child(s)
	return s


## Drawn into a shared SubViewport at the world's pixel size (WorldView.RENDER_SCALE: 960x540 for
## the 480x270 HUD) and shown with nearest filtering, so the cut is pixelated like the 3D world
## around it instead of perfectly smooth (Drayton, Dec 16 2026). Sits under the damage numbers.
static func _pixel_layer(layer: Control) -> SubViewport:
	var box := layer.get_node_or_null("SlashPixels") as SubViewportContainer
	if box == null:
		box = SubViewportContainer.new()
		box.name = "SlashPixels"
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		box.stretch = true
		var vp := SubViewport.new()
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		box.add_child(vp)
		layer.add_child(box)
		layer.move_child(box, 0)
		var fit := func() -> void:
			box.scale = Vector2.ONE / PIXEL_SCALE
			box.size = layer.size * PIXEL_SCALE
			box.position = Vector2.ZERO
		layer.resized.connect(fit)
		fit.call()
	return box.get_child(0) as SubViewport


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
	var p := contact.lerp(a + u * t, TOWARD_AIM)
	# deeper into the body, not on its silhouette: limit the sideways offset from the body's
	# middle (as seen from the eye) and keep it within the middle band of its height
	var side := toward.normalized().cross(Vector3.UP) if toward.length() > 0.01 else Vector3.RIGHT
	var off := (p - base).dot(side)
	p += side * (clampf(off, -r * INSET, r * INSET) - off)
	p.y = clampf(p.y, enemy.global_position.y + h * BAND.x, enemy.global_position.y + h * BAND.y)
	return p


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
	var view := get_viewport_rect().size
	var len_px: float = minf(_len * float(pr[1]), view.y * MAX_SCREEN * (_len / 1.5))
	len_px = maxf(len_px, 14.0 * PIXEL_SCALE)
	var reveal := clampf(_age / DRAW_TIME, 0.0, 1.0)
	var k := clampf((_age - HOLD) / (LIFE - HOLD), 0.0, 1.0)   # 0 fresh .. 1 gone
	var thin := 1.0 - k * k * 0.85
	var alpha := 1.0 - k * k * k
	var grow := 1.0 + 0.08 * k
	var center: Vector2 = (pr[0] as Vector2).clamp(view * EDGE, view * (1.0 - EDGE))
	var t := clampf((_mult - 1.0) / (SIZE_TOP - 1.0), 0.0, 1.0)
	var width := len_px * (0.12 + 0.05 * t) * thin
	if _mult >= GLOW_FROM:
		_glow(center, ang, len_px, alpha, clampf((_mult - GLOW_FROM) / (BLAZE_FROM - GLOW_FROM), 0.15, 1.0))
	var tip_at := 0.46
	_rng.seed = _seed
	match _style:
		"chop":
			_chop(center, ang, len_px * grow, width, reveal, alpha)
			tip_at = 0.3
		"stab":
			_stab(center, ang, len_px * grow, width, reveal, alpha)
			tip_at = 0.0
		"spike":
			_spike(center, ang, len_px * grow, width, reveal, alpha)
			tip_at = 0.0
		"blunt":
			_blunt(center, ang, len_px * grow, reveal, alpha)
			tip_at = 0.0
		_:
			_slash(center, ang, len_px * grow, width, reveal, alpha)
	if (_finisher or _mult >= RING_FROM) and reveal >= 1.0:
		_ring(center, ang, len_px)
	if _mult >= FLARE_FROM and reveal >= 1.0:
		_flare(center + Vector2.from_angle(ang) * len_px * tip_at, len_px, alpha)
	if _opal and reveal >= 1.0:
		_streaks(center, len_px, alpha)
	if _flawless and reveal >= 1.0:
		_glint(center + Vector2.from_angle(ang) * len_px * 0.18, len_px, alpha * (1.0 - k))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## An impact ring bursting out of the cut, flattened along it, thinning as it grows.
func _ring(center: Vector2, ang: float, len_px: float) -> void:
	var t := clampf((_age - DRAW_TIME) / RING_TIME, 0.0, 1.0)
	if t >= 1.0:
		return
	var e := 1.0 - pow(1.0 - t, 3.0)
	var r := len_px * lerpf(0.25, 0.85, e)
	var c := _col(0.5, (1.0 - t) * 0.9)
	draw_set_transform(center, ang, Vector2(1.0, 0.5))
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, c, maxf(len_px * 0.05 * (1.0 - t), 1.5 * PIXEL_SCALE), false)


## A flare at the blade's tip: a bright point with long thin rays that spin out and fade.
func _flare(at: Vector2, len_px: float, alpha: float) -> void:
	var t := clampf((_age - DRAW_TIME) / (LIFE - DRAW_TIME), 0.0, 1.0)
	var a := alpha * (1.0 - t * 0.8)
	var r := len_px * 0.34 * (0.7 + 0.5 * (1.0 - pow(1.0 - minf(t * 3.0, 1.0), 2.0)))
	var c := _col(0.95, a)
	_glow_at(at, len_px * 0.22, Color(c.r, c.g, c.b, a * 0.6))
	draw_set_transform(at, 0.4 * _bow + t * 0.8, Vector2.ONE)
	for i in 4:
		var d := Vector2.from_angle(PI * 0.5 * i)
		var side := Vector2(-d.y, d.x) * r * 0.06
		draw_colored_polygon(PackedVector2Array([d * r, side, Vector2.ZERO, -side]), c)
		var d2 := Vector2.from_angle(PI * 0.5 * i + PI * 0.25)
		var side2 := Vector2(-d2.y, d2.x) * r * 0.04
		draw_colored_polygon(PackedVector2Array([d2 * r * 0.45, side2, Vector2.ZERO, -side2]), c)
	draw_circle(Vector2.ZERO, r * 0.1, Color(1.0, 1.0, 1.0, a))


func _glow_at(at: Vector2, r: float, c: Color) -> void:
	_make_glow()
	draw_set_transform(at, 0.0, Vector2.ONE)
	draw_texture_rect(_glow_tex, Rect2(-r, -r, r * 2.0, r * 2.0), false, c)


static func _make_glow() -> void:
	if _glow_tex != null:
		return
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	_glow_tex = ImageTexture.create_from_image(img)


## A soft glow behind the cut, in its colour, stretched along it.
func _glow(center: Vector2, ang: float, len_px: float, alpha: float, power: float) -> void:
	_make_glow()
	var c := _col(0.6, 1.0)
	c.a = alpha * lerpf(0.25, 0.55, power)
	var r := len_px * lerpf(0.4, 0.62, power)
	draw_set_transform(center, ang, Vector2(1.0, 0.55))
	draw_texture_rect(_glow_tex, Rect2(-r, -r, r * 2.0, r * 2.0), false, c)


## Light streaks flying out from the cut (the opal tier; more of them past BLAZE_FROM).
func _streaks(center: Vector2, len_px: float, alpha: float) -> void:
	var n := 12 if _mult >= BLAZE_FROM else 8
	var fly := clampf(_age / LIFE, 0.0, 1.0)
	draw_set_transform(center, 0.0, Vector2.ONE)
	for i in n:
		var a := TAU * float(i) / n + 0.2 * _bow
		var d := Vector2(cos(a), sin(a) * 0.8)
		var r1 := len_px * (0.5 + 0.45 * fly)
		var r2 := r1 + len_px * (0.18 + 0.06 * float(i % 2)) * (1.0 - fly * 0.6)
		draw_line(d * r1, d * r2, _col(float(i) / n, alpha * (1.0 - fly * 0.7)), maxf(len_px * 0.018, 1.5 * PIXEL_SCALE))


## One crescent: tail at -half, tip at +half along `ang`, drawn on up to `reveal` (0-1).
func _slash(center: Vector2, ang: float, length: float, width: float, reveal: float, alpha: float, bow: float = 1.0) -> void:
	draw_set_transform(center, ang, Vector2.ONE)
	var n := 18
	var top := PackedVector2Array()
	var bot := PackedVector2Array()
	var us: Array = []
	for i in n + 1:
		var u := float(i) / n * reveal
		var x := (u - 0.5) * length
		var y := -_bow * bow * length * 0.16 * (1.0 - pow(2.0 * u - 1.0, 2.0))
		# thick toward the leading end, a fine tail, a sharp tip
		var w := width * pow(sin(PI * u), 0.7) * (0.35 + 0.65 * u)
		top.append(Vector2(x, y - w))
		bot.append(Vector2(x, y + w * 0.55))
		us.append(u)
	var body := PackedVector2Array(top)
	var cols := PackedColorArray()
	for u in us:
		cols.append(_col(u, alpha))
	for i in range(n, -1, -1):
		body.append(bot[i])
		cols.append(_col(us[i], alpha))
	draw_polygon(body, cols)
	# a hot core along the cut: white on forge colours; on opal a light tint of the band
	# under it, so the opal tier never reads as a white slash (Drayton)
	var core := PackedVector2Array()
	var ccols := PackedColorArray()
	for i in n + 1:
		core.append(top[i].lerp(bot[i], 0.45))
		ccols.append(_core(us[i], alpha))
	for i in range(n, -1, -1):
		core.append(top[i].lerp(bot[i], 0.8))
		ccols.append(_core(us[i], alpha))
	draw_polygon(core, ccols)


## Chop: a short, deep wedge, fat at the bite (leading) end, with a notch where the bit sank in,
## and chips knocked off ahead of it.
func _chop(center: Vector2, ang: float, length: float, width: float, reveal: float, alpha: float) -> void:
	draw_set_transform(center, ang, Vector2.ONE)
	var l := length * 0.36 * lerpf(0.4, 1.0, reveal)
	var w := width * 1.15
	var body := PackedVector2Array([Vector2(-l, 0), Vector2(l * 0.3, -w), Vector2(l, -w * 0.7),
			Vector2(l * 0.82, 0), Vector2(l, w * 0.7), Vector2(l * 0.3, w)])
	var us := [0.0, 0.55, 1.0, 0.85, 1.0, 0.55]
	var cols := PackedColorArray()
	for u in us:
		cols.append(_col(u, alpha))
	draw_polygon(body, cols)
	var core := PackedVector2Array([Vector2(-l * 0.6, 0), Vector2(l * 0.35, -w * 0.45),
			Vector2(l * 0.68, 0), Vector2(l * 0.35, w * 0.45)])
	draw_polygon(core, PackedColorArray([_core(0.1, alpha), _core(0.5, alpha), _core(0.8, alpha), _core(0.5, alpha)]))
	if reveal < 1.0:
		return
	var fly := clampf((_age - DRAW_TIME) / (LIFE - DRAW_TIME), 0.0, 1.0)
	var n := mini(3 + int(_mult), 8)
	var q := maxf(length * 0.025, 1.0 * PIXEL_SCALE)
	for i in n:
		var a := _rng.randf_range(-1.1, 1.1)
		var r := l * _rng.randf_range(1.1, 1.4) + length * 0.25 * fly
		var p := Vector2.from_angle(a) * r + Vector2(0, length * 0.15 * fly * fly)   # they drop as they fly
		draw_rect(Rect2(p - Vector2(q, q), Vector2(q, q) * 2.0), _col(float(i) / n, alpha * (1.0 - fly * 0.6)))


## Stab: a puncture star: a needle along the thrust, a short cross, four thin rays and a hot pin.
func _stab(center: Vector2, ang: float, length: float, width: float, reveal: float, alpha: float) -> void:
	var pop := 1.0 - pow(1.0 - reveal, 2.0)
	var l := length * 0.46 * lerpf(0.5, 1.0, pop)
	var w := width * 0.9
	draw_set_transform(center, ang - 0.6, Vector2.ONE)
	draw_polygon(PackedVector2Array([Vector2(-l * 0.45, 0), Vector2(0, -w), Vector2(l, 0), Vector2(0, w)]),
			PackedColorArray([_col(0.0, alpha), _col(0.3, alpha), _col(0.6, alpha), _col(0.3, alpha)]))
	draw_polygon(PackedVector2Array([Vector2(0, -l * 0.45), Vector2(w * 0.8, 0), Vector2(0, l * 0.45), Vector2(-w * 0.8, 0)]),
			PackedColorArray([_col(0.75, alpha), _col(0.6, alpha), _col(0.75, alpha), _col(0.9, alpha)]))
	var lw := maxf(length * 0.012, 1.0 * PIXEL_SCALE)
	for i in 4:
		var d := Vector2.from_angle(PI * 0.25 + PI * 0.5 * i)
		draw_line(d * w * 1.6, d * l * 0.42, _col(0.25 * i, alpha), lw)
	draw_circle(Vector2.ZERO, maxf(w * 0.7, 1.5 * PIXEL_SCALE), _core(0.5, alpha))


## Spike: a short driven streak ending in a pin, with jagged cracks spreading out of the point.
func _spike(center: Vector2, ang: float, length: float, width: float, reveal: float, alpha: float) -> void:
	draw_set_transform(center, ang, Vector2.ONE)
	var l := length * 0.28
	var w := width * 0.8
	draw_polygon(PackedVector2Array([Vector2(-l, -w * 0.3), Vector2(0, -w), Vector2(w * 0.6, 0), Vector2(0, w), Vector2(-l, w * 0.3)]),
			PackedColorArray([_col(0.0, alpha * 0.7), _col(0.5, alpha), _col(0.7, alpha), _col(0.5, alpha), _col(0.0, alpha * 0.7)]))
	var n := mini(4 + int(_mult), 9)
	var grow := clampf(reveal * 1.4 - 0.2, 0.0, 1.0)
	var lw := maxf(length * 0.02, 1.0 * PIXEL_SCALE)
	for i in n:
		var a := _rng.randf_range(-2.4, 2.4)   # mostly forward, away from where it came from
		var p := Vector2.ZERO
		for j in 3:
			a += _rng.randf_range(-0.5, 0.5)
			var q := p + Vector2.from_angle(a) * length * _rng.randf_range(0.07, 0.12) * grow
			draw_line(p, q, _col(float(i) / n, alpha), lw)
			p = q
	draw_circle(Vector2.ZERO, maxf(w * 0.8, 1.5 * PIXEL_SCALE), _core(0.5, alpha))


## Blunt: an uneven shatter star, squashed along the blow, punching out with a small overshoot.
func _blunt(center: Vector2, ang: float, length: float, reveal: float, alpha: float) -> void:
	var pop := reveal * (1.0 + 0.25 * sin(PI * reveal))
	var r0 := length * 0.36 * pop
	draw_set_transform(center, ang, Vector2(1.0, 0.72))
	var n := 9
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in n * 2:
		var a := PI * i / n + _rng.randf_range(-0.12, 0.12)
		var r := r0 * (_rng.randf_range(0.85, 1.15) if i % 2 == 0 else _rng.randf_range(0.3, 0.42))
		pts.append(Vector2.from_angle(a) * r)
		cols.append(_col(float(i) / (n * 2), alpha))
	draw_polygon(pts, cols)
	var inner := PackedVector2Array()
	var icols := PackedColorArray()
	for i in pts.size():
		inner.append(pts[i] * 0.45)
		icols.append(_core(float(i) / pts.size(), alpha))
	draw_polygon(inner, icols)


func _col(u: float, alpha: float) -> Color:
	var c := _color
	if _opal:
		# bands of opal fire drifting along the blade
		var x := fposmod(u * 2.2 + _age * 2.5, float(OPAL_BANDS.size()))
		var i := int(x)
		c = (OPAL_BANDS[i] as Color).lerp(OPAL_BANDS[(i + 1) % OPAL_BANDS.size()], smoothstep(0.0, 1.0, x - i))
	return Color(c.r, c.g, c.b, alpha)


func _core(u: float, alpha: float) -> Color:
	if not _opal:
		return Color(1.0, 1.0, 0.97, 0.9 * alpha)
	var c := _col(u, 1.0).lerp(Color.WHITE, 0.4)
	return Color(c.r, c.g, c.b, 0.95 * alpha)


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
