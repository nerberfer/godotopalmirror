extends Control
class_name StylePanel
## The style panel (right side, under the minimap): the last combo's score (total damage) big, its count
## and multiplier, and its Flawless hits. Nothing until a combo has landed a hit
## (Drayton, Dec 23 2026: no row of zeros while exploring). The opal chest shows on the floor bar's time line.
## The score is the combo timer too (Drayton, Dec 28 2026): the time left (MeleeCombo.time_left) fills its digits and drains out of
## them, and every hit fills them up. The longer a full timer is, the wilder it looks: gold, molten, burning, opal fire at 15 s.

const Art := preload("res://scripts/UI/hud_art.gd")
const FILL := preload("res://shaders/ui/score_fill.gdshader")
const FIRE := preload("res://shaders/ui/score_fire.gdshader")
const BASE := 17.0                # the score's baseline
const TALL := 17.0                # px its digits stand over it
const FIRE_ROOM := 44.0           # px over the baseline the fire can reach
const FLAMES := [0.0, 26.0, 30.0, 34.0, 38.0]     # px the fire stands at each STEP of combo (0, 5, 10, 15, 20: the longest timer)
const STEP := 5
const LOW := 3.0                  # s left from which the heart beats (and the music thins: MusicDirector.THIN)...
const BEATS := [3.0, 2.25, 1.6, 1.05, 0.6, 0.25]     # ...at these, closer and closer
const HEART_FROM := 3             # combo: a shorter one ends quietly

var hits := 0                     # its combo count
var mult := 1.0
var flawless := 0                 # Flawless hits in the last string
var score := 0.0                  # the last string's total damage (its score)...
var _shown := 0.0                 # ...as drawn: it counts up to it
var _score: Label
var _fill: ShaderMaterial
var _fire: ColorRect
var _clock := 0.0
var _level := 1.0                 # how full the digits are drawn
var _heat := 0.0
var _flames := 0.0
var _left := 0.0
var _step := 0
var _slosh := 0.0                 # 1 -> 0 after a hit filled it
var _gift := 0.0                  # 1 -> 0 after a Flawless hit made the timer longer: opal runs up through the digits
var _gifts := 0
var _flare := 0.0                 # 1 -> 0 after the fire stepped up, or Steady Hands saved the combo
var _beat := 0.0                  # 1 -> 0 after a heartbeat
var _lost := 0.0                  # 1 -> 0 after the combo was lost


func _ready() -> void:
	_fire = ColorRect.new()
	_fire.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fire.material = ShaderMaterial.new()
	_fire.material.shader = FIRE
	add_child(_fire)
	_score = Art.heading(Game.FONT_DISPLAY)
	_fill = ShaderMaterial.new()
	_fill.shader = FILL
	_score.material = _fill
	add_child(_score)


func _process(delta: float) -> void:
	if score < _shown:
		_shown = score                               # a new string: start again from 0
	else:
		_shown = move_toward(_shown, score, maxf(score - _shown, 30.0) * delta * 8.0)
	visible = hits > 0 or score > 0.0


## Once a frame, from the HUD.
func show_time(m: MeleeCombo, delta: float) -> void:
	if get_tree().paused:
		return
	_clock = fmod(_clock + delta, 600.0)
	_slosh = maxf(_slosh - delta * 2.2, 0.0)
	_flare = maxf(_flare - delta * 1.8, 0.0)
	_beat = maxf(_beat - delta * 3.5, 0.0)
	_lost = maxf(_lost - delta * 1.6, 0.0)
	_gift = maxf(_gift - delta * 1.4, 0.0)
	if m.flawless_count > _gifts and m.running():
		_gift = 1.0
	_gifts = m.flawless_count
	if not Game.combo_timer:
		_level = 1.0
		_heat = 0.0
		_flames = 0.0
	elif m.running():
		var full := m.timer_full()
		if m.time_left > _left + 0.1:
			_slosh = 1.0
		elif m.combo >= HEART_FROM:
			for b: float in BEATS:
				if _left > b and m.time_left <= b:
					_beat = 1.0
					Sfx.play("combo_heart", lerpf(0.0, -5.0, m.time_left / LOW))
		_left = m.time_left
		_level = lerpf(_level, _left / full, minf(delta * 16.0, 1.0))
		_heat = move_toward(_heat, (full - MeleeCombo.TIMER_BASE) / (MeleeCombo.TIMER_MAX - MeleeCombo.TIMER_BASE), delta * 1.5)
		_heat = minf(_heat, 1.0)
		var now := mini(m.combo / STEP, FLAMES.size() - 1)
		if now > _step:
			_flare = 1.0
		_step = now
		_flames = lerpf(_flames, FLAMES[_step] * (0.5 + 0.5 * _left / full) if _step > 0 else 0.0, minf(delta * 7.0, 1.0))
		_lost = 0.0
	else:                                            # it runs out of the digits, and the fire goes out
		_left = 0.0
		_step = 0
		_level = move_toward(_level, 0.0, delta * 3.0)
		_flames = move_toward(_flames, 0.0, delta * 90.0)
		if _lost <= 0.0 and _level <= 0.0:
			_heat = 0.0


func lost() -> void:
	_lost = 1.0


func saved() -> void:
	_flare = 1.0
	_slosh = 1.0


func _draw() -> void:
	var r := size.x
	Art.shade(self, Rect2(r - 116, -6, 122, 52), 0.0, 0.55)
	Art.set_heading(_score, str(roundi(_shown)), r, BASE + 3.0 * sin(PI * minf(_lost * 2.0, 1.0)) * float(_lost > 0.0) - 2.0 * _slosh * _slosh, 1.0)
	var foot := Game.ui_font.get_ascent(Game.FONT_DISPLAY)
	for pair: Array in [["top", foot - TALL], ["foot", foot], ["wide", _score.size.x], ["level", _level], ["heat", _heat], ["slosh", _slosh],
			["low", _beat], ["gift", _gift], ["clock", _clock]]:
		_fill.set_shader_parameter(pair[0], pair[1])
	_fire.visible = _flames > 1.0
	if _fire.visible:
		_fire.size = Vector2(roundf(_score.size.x) + 18.0, FIRE_ROOM)
		_fire.position = Vector2(roundf(r - _score.size.x) - 9.0, BASE + 1.0 - FIRE_ROOM)
		for pair: Array in [["size", _fire.size], ["height", _flames * (1.0 + 0.35 * _flare)], ["heat", _heat], ["flare", _flare], ["clock", _clock]]:
			_fire.material.set_shader_parameter(pair[0], pair[1])
	var x := Art.text(self, "×%.2f" % mult, r, 28.0, Game.FONT_BODY, Art.C_TEXT, 1.0)
	Art.text(self, "Combo x%d" % hits, x - 7.0, 28.0, Game.FONT_BODY, Art.C_DIM, 1.0)
	if flawless > 0:
		Art.text(self, "%d flawless" % flawless, r, 39.0, Game.FONT_SMALL, Art.C_GOLD, 1.0)
