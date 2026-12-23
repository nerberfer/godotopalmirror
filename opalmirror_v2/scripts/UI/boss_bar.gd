extends Control
class_name BossBar
## A floor boss's name and health across the top of the screen, under the floor bar (HUD.show_boss), with a short
## bar for each of its shell plates (a PlateShell): stone for what is left of it, magenta once broken, so you see the
## shell wear down and what its roll takes back. Fades in when the boss starts fighting and out when it dies. Drawn in whole pixels like FloorBar.

const W := 220
const BAR_H := 5
const TOP := 26                  # below the floor bar and its par track
const C_FRAME_BG := Color(0.06, 0.05, 0.09, 0.9)
const C_FRAME := Color(0.3, 0.27, 0.39)
const C_TEXT := Color(0.93, 0.9, 0.84)
const C_HEALTH := Color(0.78, 0.36, 0.95)
const C_LOST := Color(0.95, 0.85, 0.75)
const C_STONE := Color(0.62, 0.56, 0.5)
const C_BROKEN := Color(1.0, 0.45, 0.82)
const C_EXPOSED := Color(1.0, 0.77, 0.32)

var boss: Enemy = null
var _shown := 0.0
var _trail := 1.0                # the lost health shown fading behind the bar


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func show_boss(e: Enemy) -> void:
	if boss == e:
		return
	boss = e
	_trail = 1.0


func _process(delta: float) -> void:
	var alive := boss != null and is_instance_valid(boss) and not boss.is_dead
	_shown = move_toward(_shown, 1.0 if alive else 0.0, delta * (3.0 if alive else 0.8))
	if not alive and _shown <= 0.0:
		boss = null
	visible = _shown > 0.0
	if not visible:
		return
	if alive:
		_trail = move_toward(_trail, _frac(), delta * 0.35) if _trail > _frac() else _frac()
	var parent_w := get_parent_area_size().x
	size = Vector2(W, 30)
	position = Vector2(floorf((parent_w - W) * 0.5), TOP)
	modulate.a = _shown
	queue_redraw()


func _frac() -> float:
	if boss == null or not is_instance_valid(boss):
		return 0.0
	var hc := boss.health_component
	return clampf(hc.health / maxf(hc.MaxHealth, 1.0), 0.0, 1.0)


func _draw() -> void:
	var font := get_theme_font("font", "Label")
	var fs := Game.FONT_BODY
	var name_ := boss.display_name if boss != null and is_instance_valid(boss) else ""
	var tw := font.get_string_size(name_, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var ty := 9
	draw_string(font, Vector2(floorf((W - tw) * 0.5) + 1, ty + 1), name_, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.9))
	draw_string(font, Vector2(floorf((W - tw) * 0.5), ty), name_, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, C_TEXT)
	# the bar: frame, the health just lost (pale, draining), the health left
	var by := 12
	draw_rect(Rect2(0, by, W, BAR_H + 2), C_FRAME)
	draw_rect(Rect2(1, by + 1, W - 2, BAR_H), C_FRAME_BG)
	var inner := W - 2
	var exposed := boss != null and is_instance_valid(boss) and boss.exposed()
	draw_rect(Rect2(1, by + 1, roundf(inner * _trail), BAR_H), C_LOST)
	draw_rect(Rect2(1, by + 1, roundf(inner * _frac()), BAR_H), C_EXPOSED if exposed else C_HEALTH)
	# the plates: a little diamond each, stone while whole (dimmer as it wears), violet once broken
	var ps: PlateShell = boss.plate_shell if boss != null and is_instance_valid(boss) else null
	if ps == null:
		_draw_marks(by + BAR_H + 4)
		return
	var n := ps.plates
	var pw := 22                                   # each plate a short bar: stone for what is left of it, on magenta
	var gap := 3
	var x0 := floorf((W - (n * pw + (n - 1) * gap)) * 0.5)
	var py := by + BAR_H + 4
	for i in n:
		var x := x0 + i * (pw + gap)
		draw_rect(Rect2(x, py, pw, 4), Color(0, 0, 0, 0.8))
		draw_rect(Rect2(x + 1, py + 1, pw - 2, 2), C_BROKEN if not ps.intact(i) else C_BROKEN.darkened(0.55))
		draw_rect(Rect2(x + 1, py + 1, ceilf((pw - 2) * ps.plate_frac(i)), 2), C_STONE)


## The row under a boss without plates (Enemy.boss_marks): short bars filling up, or eyes that close.
func _draw_marks(y: int) -> void:
	if boss == null or not is_instance_valid(boss) or boss.boss_marks.is_empty():
		return
	var n := boss.boss_marks.size()
	var gap := 5 if boss.boss_mark_eyes else 3
	var pw := 13 if boss.boss_mark_eyes else mini(22, (W - (n - 1) * gap) / n)      # (many bars: narrower, to stay under the health)
	var x0 := floorf((W - (n * pw + (n - 1) * gap)) * 0.5)
	for i in n:
		var x := x0 + i * (pw + gap)
		var k := clampf(boss.boss_marks[i], 0.0, 1.0)
		if boss.boss_mark_eyes:
			_draw_eye(Vector2(x, y), k, boss.boss_mark_color)
			continue
		draw_rect(Rect2(x, y, pw, 4), Color(0, 0, 0, 0.8))
		draw_rect(Rect2(x + 1, y + 1, pw - 2, 2), boss.boss_mark_color.darkened(0.65))
		draw_rect(Rect2(x + 1, y + 1, roundf((pw - 2) * k), 2), boss.boss_mark_color)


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
