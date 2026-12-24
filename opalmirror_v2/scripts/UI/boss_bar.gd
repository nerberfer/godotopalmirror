extends Control
class_name BossBar
## A floor boss's name and health at the top of the screen, in place of the floor bar (HUD.show_boss), with a short
## bar for each of its shell plates (a PlateShell): stone for what is left of it, magenta once broken, so you see the
## shell wear down and what its roll takes back. Fades in when the boss starts fighting and out when it dies. Drawn like the rest of the HUD (hud_art.gd).

const Art := preload("res://scripts/UI/hud_art.gd")
const W := 200
const BAR_H := 6.0
const TOP := 3
const STEEL_MIN := 0.45
const C_STONE := Color(0.62, 0.56, 0.5)
const C_BROKEN := Color(1.0, 0.45, 0.82)
const C_EXPOSED := Color(1.0, 0.77, 0.32)

var boss: Enemy = null
var instead_of: Control          # the floor bar: faded out while this is up
var _name: Label
var _shown := 0.0
var _guard := 0.0                # how much of the steel is showing (Enemy.guarded)
var _trail := 1.0                # the lost health shown fading behind the bar


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _ready() -> void:
	_name = Art.heading(Game.FONT_HEAD)
	add_child(_name)


func show_boss(e: Enemy) -> void:
	if boss == e:
		return
	boss = e
	_trail = 1.0
	_guard = _guard_now()


func _process(delta: float) -> void:
	var alive := boss != null and is_instance_valid(boss) and not boss.is_dead
	_shown = move_toward(_shown, 1.0 if alive else 0.0, delta * (3.0 if alive else 0.8))
	if not alive and _shown <= 0.0:
		boss = null
	visible = _shown > 0.0
	instead_of.modulate.a = clampf(1.0 - _shown * 2.0, 0.0, 1.0)      # one is gone before the other comes
	if not visible:
		return
	if alive:
		_trail = move_toward(_trail, _frac(), delta * 0.35) if _trail > _frac() else _frac()
		_guard = move_toward(_guard, _guard_now(), delta * 4.0)
	var parent_w := get_parent_area_size().x
	size = Vector2(W, 30)
	position = Vector2(floorf((parent_w - W) * 0.5), TOP)
	modulate.a = clampf(_shown * 2.0 - 1.0, 0.0, 1.0)
	queue_redraw()


## 0 while your blows count in full; steel from STEEL_MIN up, so even one of the Wisp's rings shows.
func _guard_now() -> float:
	var g := boss.guarded()
	return lerpf(STEEL_MIN, 1.0, g) if g > 0.01 and not boss.fallen() else 0.0


func _frac() -> float:
	if boss == null or not is_instance_valid(boss):
		return 0.0
	var hc := boss.health_component
	return clampf(hc.health / maxf(hc.MaxHealth, 1.0), 0.0, 1.0)


func _draw() -> void:
	Art.shade(self, Rect2(-20, -TOP, W * 0.5 + 20, 38), 0.0, 0.6, true)
	Art.shade(self, Rect2(W * 0.5, -TOP, W * 0.5 + 20, 38), 0.6, 0.0, true)
	Art.set_heading(_name, boss.display_name if boss != null and is_instance_valid(boss) else "", W * 0.5, 11.0, 0.5)
	# the bar: the health left, then what was just lost (pale, draining)
	var by := 14.5
	var fallen := boss != null and is_instance_valid(boss) and boss.fallen()      # (not whenever it is Exposed: Drayton)
	Art.bar(self, Rect2(0, by, W, BAR_H), _frac(), _trail - _frac(), Art.EXPOSED if fallen else _ramp())
	if _guard > 0.0 and not fallen:
		Art.shield(self, Vector2(-9.0, by + BAR_H * 0.5), minf(_guard / STEEL_MIN, 1.0))
	# the plates: a little diamond each, stone while whole (dimmer as it wears), violet once broken
	var ps: PlateShell = boss.plate_shell if boss != null and is_instance_valid(boss) else null
	if ps == null:
		_draw_marks(int(by + BAR_H + 2.0))
		return
	var n := ps.plates
	var pw := 22                                   # each plate a short bar: stone for what is left of it, on magenta
	var gap := 3
	var x0 := floorf((W - (n * pw + (n - 1) * gap)) * 0.5)
	var py := by + BAR_H + 2.0
	for i in n:
		var x := x0 + i * (pw + gap)
		draw_rect(Rect2(x, py, pw, 4), Color(0, 0, 0, 0.8))
		draw_rect(Rect2(x + 1, py + 1, pw - 2, 2), C_BROKEN if not ps.intact(i) else C_BROKEN.darkened(0.55))
		draw_rect(Rect2(x + 1, py + 1, ceilf((pw - 2) * ps.plate_frac(i)), 2), C_STONE)


## Blood, turning to steel by how much of your damage it keeps out.
func _ramp() -> Array:
	var out := []
	for i in 3:
		out.append(Art.BLOOD[i].lerp(Art.STEEL[i], _guard))
	return out


## The row under a boss without plates (Enemy.boss_marks): short bars filling up, or eyes that close.
func _draw_marks(y: int) -> void:
	if boss == null or not is_instance_valid(boss) or boss.boss_marks.is_empty():
		return
	var n := boss.boss_marks.size()
	var gap := 5 if boss.boss_mark_eyes else 9 if boss.boss_mark_rings else 3
	var pw := 13 if boss.boss_mark_eyes or boss.boss_mark_rings else mini(22, (W - (n - 1) * gap) / n)      # (many bars: narrower, to stay under the health)
	var x0 := floorf((W - (n * pw + (n - 1) * gap)) * 0.5)
	for i in n:
		var x := x0 + i * (pw + gap)
		var k := clampf(boss.boss_marks[i], 0.0, 1.0)
		if boss.boss_mark_eyes:
			_draw_eye(Vector2(x, y), k, boss.boss_mark_color)
			continue
		if boss.boss_mark_rings:
			_draw_ring(Vector2(x, y + 1), i, Color.WHITE if i == boss.boss_mark_hot else C_STONE if k >= 1.0 else boss.boss_mark_color, k >= 1.0)
			continue
		draw_rect(Rect2(x, y, pw, 4), Color(0, 0, 0, 0.8))
		draw_rect(Rect2(x + 1, y + 1, pw - 2, 2), boss.boss_mark_color.darkened(0.65))
		draw_rect(Rect2(x + 1, y + 1, roundf((pw - 2) * k), 2), boss.boss_mark_color)


## One of the Wisp's rings, 13 x 9, round a speck of its body: hanging low, high, or upright. A stopped one is grey and broken open.
func _draw_ring(at: Vector2, which: int, col: Color, stopped: bool) -> void:
	var px: Array[Vector2] = []
	var mid := Vector2(6, 4)
	if which == 2:
		for i in 9:
			var d := Vector2(i - 4, 0)
			var h := roundf(sqrt(16.5 - d.x * d.x))
			for q: Vector2 in [Vector2(d.x, h), Vector2(d.x, -h), Vector2(h, d.x), Vector2(-h, d.x)]:
				if q not in px:
					px.append(q)
	else:
		var y := 3 if which == 0 else -3
		mid.y = 2.0 if which == 0 else 6.0
		for x in range(-6, 7):
			if absi(x) >= 4:
				px.append(Vector2(x, y + 4 - mid.y))
			else:
				px.append(Vector2(x, y + 3 - mid.y))
				px.append(Vector2(x, y + 5 - mid.y))
	if stopped:
		px = px.filter(func(q: Vector2) -> bool: return q.x < 1.0 or q.x > 3.0)
	px.append_array([Vector2.ZERO, Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT])
	for q in px:
		draw_rect(Rect2(at + mid + q - Vector2.ONE, Vector2(3, 3)), Color(0, 0, 0, 0.55))
	for q in px:
		draw_rect(Rect2(at + mid + q, Vector2.ONE), col)


## An almond 13 x 7: wide open (0), narrowed to a slit (part way), or a shut lid with its lashes (1).
func _draw_eye(at: Vector2, shut: float, col: Color) -> void:
	const HALF := [0, 1, 2, 2, 3, 3, 3, 3, 3, 2, 2, 1, 0]
	if shut >= 1.0:
		for x in 13:
			draw_rect(Rect2(at + Vector2(x, 3 + int(HALF[x]) / 2), Vector2(1, 1)), C_STONE)
		for x in [2, 6, 10]:
			draw_rect(Rect2(at + Vector2(x, 5), Vector2(1, 1)), C_STONE)
		return
	for x in 13:
		var h := mini(int(HALF[x]), 1 if shut > 0.0 else 3)
		draw_rect(Rect2(at + Vector2(x, 2 - h), Vector2(1, 2 * h + 3)), Color(0, 0, 0, 0.8))
		draw_rect(Rect2(at + Vector2(x, 3 - h), Vector2(1, 2 * h + 1)), C_EXPOSED if shut > 0.0 else col)
	draw_rect(Rect2(at + Vector2(5, 3 if shut > 0.0 else 2), Vector2(3, 1 if shut > 0.0 else 3)), Color(0.08, 0.0, 0.03))
