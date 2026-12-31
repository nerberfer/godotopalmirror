extends Control
## The HUD's top left corner (Drayton, Dec 23 2026, picked from the mockups in /mnt/project-files/hud-refresh/):
## your health as blood in a glass with "92 HP" on it in the headings' gold, XP as the ring round it with your level in
## the gem below, then your coins over the flask's key and its charges. The bronze between glass and ring turns rose as the blood
## shield fills (frosted with Winter Heart). Drawn at the world's pixel size.

const Art := preload("res://scripts/UI/hud_art.gd")
const COIN := preload("res://assets/ui/symbols/coin.tres")
const MID := Vector2(33, 33)          # the glass's middle
const R := 28.0                       # to the ring's outer edge
const SIDE := 66.0                    # where the coins and flasks start
const COIN_Y := 21.0                  # the middle of the coins' row
const FLASK_Y := 40.0                 # and of the flasks'
const COIN_SIZE := 10.5
const COIN_POP := 0.3                 # how much bigger the coin gets as one goes in
const FLASK_SIZE := 18.0
const NO_FLASK := ItemDB.PICTURE % "potion"
const MAX_FLASKS := 6                 # more charges than this: one flask and "7/8"
const TRAIL_WAIT := 0.35              # s before the health just lost starts to drain
const HEAL_SLOSH := 0.2               # the choppiest a heal makes the blood (a hit: up to 1)
const C_HEAL := Color(0.62, 1.0, 0.6)
const C_LEVEL := Color(0.4, 0.6, 0.66)
const ORB_SHADER := """
shader_type canvas_item;
uniform float r = 56.0;               // half pixels to the outer edge
uniform float health = 1.0;
uniform float trail = 1.0;            // the health just lost, pale above the blood
uniform vec2 dose = vec2(0.0);        // a raised flask: the health its next dose fills, from and to
uniform float dose_a = 0.0;
uniform float xp = 0.0;
uniform float shield = 0.0;           // blood shield
uniform float frost = 0.0;            // Winter Heart's on it
uniform float gold = 0.0;             // the XP ring glows: a level was just banked
uniform float slosh = 0.0;            // how choppy the blood is
const vec3 INK = vec3(0.055, 0.031, 0.031);
float turn(vec2 v) { return fract(atan(v.x, -v.y) / TAU); }
void fragment() {
	vec2 v = floor(UV * (2.0 * r + 1.0)) - r;
	float d = length(v);
	vec3 c;
	if (d > r + 0.3) { discard; }
	if (d > r - 1.2) { c = INK; }
	else if (d > r - 6.0) {
		vec3 lit = mix(vec3(0.41, 0.745, 0.91), vec3(1.0, 0.85, 0.4), gold);
		// from the level gem at the bottom, clockwise, back to it (0.035: the part of the ring behind the gem)
		c = turn(-v) < mix(0.035, 0.965, xp) ? lit * (1.0 + 0.18 * (-v.x - v.y) / (d * 1.5)) : vec3(0.133, 0.11, 0.157);
	} else if (d > r - 10.5) {
		float l = (-v.x - v.y) / (d * 1.5);
		vec3 hi = vec3(0.925, 0.769, 0.471), mid = vec3(0.627, 0.439, 0.227), lo = vec3(0.306, 0.196, 0.118);
		if (turn(v) < shield) {
			hi = vec3(1.0, 0.72, 0.82); mid = vec3(0.96, 0.3, 0.52); lo = vec3(0.6, 0.12, 0.32);
			float n = fract(sin(dot(v, vec2(12.99, 78.23))) * 43758.5);
			if (frost > 0.5 && n > 0.55) { hi = mid = lo = vec3(0.86, 0.95, 1.0); }
		}
		c = mix(mix(mid, hi, clamp(l, 0.0, 1.0)), lo, clamp(-l, 0.0, 1.0));
	} else if (d > r - 12.0) { c = INK; }
	else {
		float ir = r - 11.5;
		float level = 1.0 - (v.y + ir) / (2.0 * ir);
		float wave = (sin(v.x * 0.3 + TIME * 2.2) + 0.6 * sin(v.x * 0.17 - TIME * 3.1)) * (0.012 + 0.04 * slosh);
		wave *= smoothstep(0.0, 0.06, health) * smoothstep(1.0, 0.94, health);
		float top = health + wave;
		c = vec3(0.118, 0.047, 0.07);
		if (level < top) {
			c = mix(vec3(0.737, 0.149, 0.165), vec3(0.439, 0.063, 0.118), clamp((top - level) * 1.3, 0.0, 1.0));
			if (top - level < 0.045 && health < 0.999) { c = vec3(0.925, 0.361, 0.29); }
		} else if (level < trail + wave) {   // (rides the same waves, or it shows as a grey line in their dips)
			c = vec3(0.82, 0.66, 0.54);
		} else if (level < dose.y + wave) {
			// what a slow draught still has coming, the dose on top of it, and a line where you end up
			float k = level < dose.x + wave ? 0.3 : (dose.y + wave - level < 0.04 ? 1.0 : 0.6);
			c = mix(c, vec3(0.86, 0.3, 0.31), k * dose_a);
		}
		c *= 1.0 - clamp((d / ir - 0.6) * 0.9, 0.0, 0.4);
		if (length(v - vec2(-ir * 0.42, -ir * 0.48)) < 3.5) { c = mix(c, vec3(1.0, 0.9, 0.85), 0.6); }
	}
	COLOR = vec4(c, COLOR.a);
}
"""

var health := 100.0
var max_health := 100.0
var level := 1
var coins := 0
var _coin_pop := 0.0                  # 1 as a coin goes in, back to 0
var charges := 0
var max_charges := 0
var _flask_full: Texture2D
var _flask_empty: Texture2D
var _flask_tint := Color.WHITE
var _key := ""
var _hp: Label
var _gold := 0.0
var _dose := 0.0                      # health the raised flask's next dose would give back
var _dose_on := false
var _dose_a := 0.0
var _trail := 1.0
var _wait := 0.0
var _slosh := 0.0
var _mat := ShaderMaterial.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	size = Vector2(200, 72)
	var sh := Shader.new()
	sh.code = ORB_SHADER
	_mat.shader = sh
	var orb := ColorRect.new()
	orb.material = _mat
	orb.size = Vector2.ONE * (R + 0.25) * 2.0
	orb.position = MID - orb.size * 0.5
	orb.show_behind_parent = true
	orb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(orb)


func _ready() -> void:
	_hp = Art.heading(Game.FONT_HEAD)
	add_child(_hp)
	get_viewport().size_changed.connect(queue_redraw)


func _frac() -> float:
	return clampf(health / maxf(max_health, 1.0), 0.0, 1.0)


func set_health(cur: float, mx: float) -> void:
	var was := _frac()
	health = cur
	max_health = mx
	var now := _frac()
	if now < was - 0.001:
		_trail = maxf(_trail, was)
		_wait = TRAIL_WAIT
		_slosh = minf(_slosh + (was - now) * 4.0, 1.0)
	elif now > was + 0.001:
		_slosh = maxf(_slosh, minf((now - was) * 4.0, HEAL_SLOSH))
	_mat.set_shader_parameter("health", now)
	queue_redraw()


## A raised flask: `dose` more health is what the next dose really gives (nothing past full), on top of
## `coming`, what a slow draught already drunk still has to give. 0, 0: no flask up, or nothing in it.
func set_dose(coming: float, dose: float) -> void:
	_dose_on = dose >= 0.5
	if not _dose_on:
		return                                    # (the last one fades out)
	if roundi(dose) != roundi(_dose):
		queue_redraw()
	_dose = dose
	var mx := maxf(max_health, 1.0)
	_mat.set_shader_parameter("dose", Vector2(health + coming, health + coming + dose) / mx)


func set_shield(k: float, frost: bool) -> void:
	_mat.set_shader_parameter("shield", k)
	_mat.set_shader_parameter("frost", 1.0 if frost else 0.0)


func set_xp(k: float, lv: int) -> void:
	level = lv
	_mat.set_shader_parameter("xp", clampf(k, 0.0, 1.0))
	queue_redraw()


## 0..1: how gold the XP ring and the level gem are (a level was just banked).
func set_gold(k: float) -> void:
	if is_equal_approx(k, _gold):
		return
	_gold = k
	_mat.set_shader_parameter("gold", k)
	queue_redraw()


func set_coins(n: int) -> void:
	if n > coins:
		_coin_pop = 1.0
	coins = n
	queue_redraw()


## `item`: the equipped flask (null: none).
func set_flask(n: int, mx: int, item, key: String) -> void:
	charges = n
	max_charges = mx
	_key = key
	_flask_full = ItemDB.icon(item) if item != null else ItemDB.picture(NO_FLASK)
	_flask_empty = ItemDB.picture(ItemDB.icon_path(item).replace(".png", "_empty.png")) if item != null else ItemDB.picture(NO_FLASK)
	_flask_tint = ItemDB.RUST_TINT if item != null and item.get("rusted", false) else Color.WHITE
	queue_redraw()


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_trail = move_toward(_trail, _frac(), delta * 0.45) if _trail > _frac() else _frac()
	_slosh = move_toward(_slosh, 0.0, delta * 0.7)
	_mat.set_shader_parameter("trail", _trail)
	_mat.set_shader_parameter("slosh", _slosh)
	if _coin_pop > 0.0:
		_coin_pop = move_toward(_coin_pop, 0.0, delta * 4.5)
		queue_redraw()
	var a := move_toward(_dose_a, 1.0 if _dose_on else 0.0, delta * 7.0)
	if a != _dose_a:
		_dose_a = a
		_mat.set_shader_parameter("dose_a", a)
		queue_redraw()


func _draw() -> void:
	Art.set_heading(_hp, "%d HP" % ceili(health), MID.x, MID.y + 5.0, 0.5)
	if _dose_a > 0.0:
		Art.text(self, "+%d" % roundi(_dose), MID.x, MID.y + 16.0, Game.FONT_BODY, Color(C_HEAL, _dose_a), 0.5)
	for off: Vector2 in [Vector2(0, -24), Vector2(24, 0), Vector2(-24, 0)]:
		Art.gem(self, MID + off, 6, Art.C_GOLD)
	var g := MID + Vector2(0, 27)
	Art.gem(self, g, 14, C_LEVEL)
	if _gold > 0.0:
		Art.gem(self, g, 14, Color(0.72, 0.52, 0.2), true, _gold)
	Art.text(self, str(level), g.x, g.y + 4.5, Game.FONT_HEAD if level < 10 else Game.FONT_BODY, Art.C_TEXT, 0.5)
	# coins
	var cz := Vector2.ONE * COIN_SIZE
	var big := cz * (1.0 + COIN_POP * _coin_pop)
	draw_texture_rect(COIN, Rect2(Vector2(SIDE + cz.x * 0.5, COIN_Y) - big * 0.5, big), false)
	Art.text(self, str(coins), SIDE + cz.x + 3.0, COIN_Y + 4.5, Game.FONT_HEAD, Art.C_GOLD.lerp(Color(1.0, 0.97, 0.8), _coin_pop))
	# the flask's key, then one flask for each charge (Drayton, Dec 23 2026: the key sits next to the flasks)
	var kw := ceilf(Art.width(_key, Game.FONT_BODY)) + 6.0
	draw_rect(Rect2(SIDE, FLASK_Y - 6.0, kw, 12), Color(0.04, 0.03, 0.04, 0.7))
	draw_rect(Rect2(SIDE + 0.25, FLASK_Y - 5.75, kw - 0.5, 11.5), Color(Art.C_DIM, 0.7), false, 0.5)
	Art.text(self, _key, SIDE + 3.0, FLASK_Y + 4.0, Game.FONT_BODY, Art.C_DIM)
	var x := SIDE + kw + 1.0
	var step := FLASK_SIZE - 3.0
	if max_charges <= 0:
		_flask(x, ItemDB.picture(NO_FLASK), 0.35)
	elif max_charges > MAX_FLASKS:
		_flask(x, _flask_full if charges > 0 else _flask_empty, 1.0)
		Art.text(self, "%d/%d" % [charges, max_charges], x + step + 3.0, FLASK_Y + 4.5, Game.FONT_HEAD, Art.C_TEXT)
	else:
		for i in max_charges:
			_flask(x + i * step, _flask_full if i < charges else _flask_empty, 1.0 if i < charges else 0.55)


func _flask(x: float, tex: Texture2D, a: float) -> void:
	if tex:
		var sz := Vector2.ONE * FLASK_SIZE
		draw_texture_rect(tex, Rect2(Vector2(x, FLASK_Y - sz.y * 0.5), sz), false, Color(_flask_tint, a))
