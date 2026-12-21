extends Control
class_name BossBar
## A floor boss's name and health across the top of the screen, under the floor bar (HUD.show_boss), with a pip for
## each of its shell plates (a PlateShell): stone while whole, violet once broken, so the shell phase reads as a
## count-down. Fades in when the boss starts fighting and out when it dies. Drawn in whole pixels like FloorBar.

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
	var fs := Game.font_px(10)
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
		return
	var n := ps.plates
	var gap := 9
	var x0 := floorf((W - (n - 1) * gap) * 0.5)
	var py := by + BAR_H + 7
	for i in n:
		var c := C_BROKEN
		if ps.intact(i):
			c = C_STONE.lerp(C_FRAME, 1.0 - ps.plate_frac(i)) if ps.mode == PlateShell.Mode.SHELL else C_STONE
		var p := Vector2(x0 + i * gap, py)
		var pts := PackedVector2Array([p + Vector2(0, -3), p + Vector2(3, 0), p + Vector2(0, 3), p + Vector2(-3, 0)])
		draw_colored_polygon(pts, Color(0, 0, 0, 0.8))
		var pts2 := PackedVector2Array([p + Vector2(0, -2), p + Vector2(2, 0), p + Vector2(0, 2), p + Vector2(-2, 0)])
		draw_colored_polygon(pts2, c)
