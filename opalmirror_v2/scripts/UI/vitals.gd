extends Control
## The HUD's top left corner (Drayton, Dec 23 2026, picked from the mockups in /mnt/project-files/hud-refresh/):
## your health as blood in a glass with the number on it, XP as the ring round it with your level in the gem below,
## then the flask's charges, its key and your coins. The bronze between glass and ring turns rose as the blood
## shield fills (frosted with Winter Heart). Drawn at the world's pixel size.

const Art := preload("res://scripts/UI/hud_art.gd")
const COIN := preload("res://assets/ui/coin_icon.png")
const NO_FLASK := preload("res://assets/sprites/potion.png")
const MID := Vector2(29, 29)          # the glass's middle
const R := 24.0                       # to the ring's outer edge
const SIDE := 57.0                    # where the flasks and coins start
const FLASK := 15.0                   # a flask's size: 20 px art at 3/4, whole screen pixels at 1080p and 1440p
const FLASK_STEP := 13.0
const MAX_FLASKS := 6                 # more charges than this: one flask and "7/8"
const TRAIL_WAIT := 0.35              # s before the health just lost starts to drain
const C_LEVEL := Color(0.4, 0.6, 0.66)
const ORB_SHADER := """
shader_type canvas_item;
uniform float r = 48.0;               // half pixels to the outer edge
uniform float health = 1.0;
uniform float trail = 1.0;            // the health just lost, pale above the blood
uniform float xp = 0.0;
uniform float shield = 0.0;           // blood shield
uniform float frost = 0.0;            // Winter Heart's on it
uniform float gold = 0.0;             // the XP ring glows: a level waits at the mirror
uniform float slosh = 0.0;            // how choppy the blood is
const vec3 INK = vec3(0.055, 0.031, 0.031);
float turn(vec2 v) { return fract(atan(v.x, -v.y) / TAU); }
void fragment() {
	vec2 v = floor(UV * (2.0 * r + 1.0)) - r;
	float d = length(v);
	vec3 c;
	if (d > r + 0.3) { discard; }
	if (d > r - 1.2) { c = INK; }
	else if (d > r - 5.0) {
		vec3 lit = mix(vec3(0.41, 0.745, 0.91), vec3(1.0, 0.85, 0.4), gold);
		c = turn(v) < xp ? lit * (1.0 + 0.18 * (-v.x - v.y) / (d * 1.5)) : vec3(0.133, 0.11, 0.157);
	} else if (d > r - 9.0) {
		float l = (-v.x - v.y) / (d * 1.5);
		vec3 hi = vec3(0.925, 0.769, 0.471), mid = vec3(0.627, 0.439, 0.227), lo = vec3(0.306, 0.196, 0.118);
		if (turn(v) < shield) {
			hi = vec3(1.0, 0.72, 0.82); mid = vec3(0.96, 0.3, 0.52); lo = vec3(0.6, 0.12, 0.32);
			float n = fract(sin(dot(v, vec2(12.99, 78.23))) * 43758.5);
			if (frost > 0.5 && n > 0.55) { hi = mid = lo = vec3(0.86, 0.95, 1.0); }
		}
		c = mix(mix(mid, hi, clamp(l, 0.0, 1.0)), lo, clamp(-l, 0.0, 1.0));
	} else if (d > r - 10.5) { c = INK; }
	else {
		float ir = r - 10.0;
		float level = 1.0 - (v.y + ir) / (2.0 * ir);
		float wave = (sin(v.x * 0.3 + TIME * 2.2) + 0.6 * sin(v.x * 0.17 - TIME * 3.1)) * (0.012 + 0.04 * slosh);
		wave *= smoothstep(0.0, 0.06, health) * smoothstep(1.0, 0.94, health);
		float top = health + wave;
		c = vec3(0.118, 0.047, 0.07);
		if (level < top) {
			c = mix(vec3(0.737, 0.149, 0.165), vec3(0.439, 0.063, 0.118), clamp((top - level) * 1.3, 0.0, 1.0));
			if (top - level < 0.045 && health < 0.999) { c = vec3(0.925, 0.361, 0.29); }
		} else if (level < trail) { c = vec3(0.82, 0.66, 0.54); }
		c *= 1.0 - clamp((d / ir - 0.6) * 0.9, 0.0, 0.4);
		if (length(v - vec2(-ir * 0.42, -ir * 0.48)) < 3.0) { c = mix(c, vec3(1.0, 0.9, 0.85), 0.6); }
	}
	COLOR = vec4(c, COLOR.a);
}
"""

var health := 100.0
var max_health := 100.0
var level := 1
var coins := 0
var charges := 0
var max_charges := 0
var _flask_full: Texture2D
var _flask_empty: Texture2D
var _flask_tint := Color.WHITE
var _key := ""
var _gold := 0.0
var _trail := 1.0
var _wait := 0.0
var _slosh := 0.0
var _mat := ShaderMaterial.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	size = Vector2(170, 62)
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
	if absf(now - was) > 0.001:
		_slosh = clampf(_slosh + absf(now - was) * 4.0, 0.0, 1.0)
	_mat.set_shader_parameter("health", now)
	queue_redraw()


func set_shield(k: float, frost: bool) -> void:
	_mat.set_shader_parameter("shield", k)
	_mat.set_shader_parameter("frost", 1.0 if frost else 0.0)


func set_xp(k: float, lv: int) -> void:
	level = lv
	_mat.set_shader_parameter("xp", clampf(k, 0.0, 1.0))
	queue_redraw()


## 0..1: how gold the XP ring and the level gem are (a level waits at the mirror, or points to spend).
func set_gold(k: float) -> void:
	if is_equal_approx(k, _gold):
		return
	_gold = k
	_mat.set_shader_parameter("gold", k)
	queue_redraw()


func set_coins(n: int) -> void:
	coins = n
	queue_redraw()


## `item`: the equipped flask (null: none).
func set_flask(n: int, mx: int, item, key: String) -> void:
	charges = n
	max_charges = mx
	_key = key
	_flask_full = load(ItemDB.icon_path(item)) if item != null else NO_FLASK
	_flask_empty = load(ItemDB.icon_path(item).replace(".png", "_empty.png")) if item != null else NO_FLASK
	_flask_tint = ItemDB.RUST_TINT if item != null and item.get("rusted", false) else Color.WHITE
	queue_redraw()


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_trail = move_toward(_trail, _frac(), delta * 0.45) if _trail > _frac() else _frac()
	_slosh = move_toward(_slosh, 0.0, delta * 0.7)
	_mat.set_shader_parameter("trail", _trail)
	_mat.set_shader_parameter("slosh", _slosh)


func _draw() -> void:
	Art.text(self, str(ceili(health)), MID.x, MID.y + 5.0, Game.FONT_HEAD, Art.C_TEXT, 0.5)
	for off: Vector2 in [Vector2(0, -20.5), Vector2(20.5, 0), Vector2(-20.5, 0)]:
		Art.gem(self, MID + off, 5, Art.C_GOLD)
	var g := MID + Vector2(0, 23)
	Art.gem(self, g, 12, C_LEVEL)
	if _gold > 0.0:
		Art.gem(self, g, 12, Color(0.72, 0.52, 0.2), true, _gold)
	Art.text(self, str(level), g.x, g.y + 4.0, Game.FONT_BODY if level < 10 else Game.FONT_SMALL, Art.C_TEXT, 0.5)
	# the flask: one for each charge
	var x := SIDE - 2.0                          # (the art has empty columns at its sides)
	if max_charges <= 0:
		_flask(x, NO_FLASK, 0.35)
	elif max_charges > MAX_FLASKS:
		_flask(x, _flask_full if charges > 0 else _flask_empty, 1.0)
		Art.text(self, "%d/%d" % [charges, max_charges], x + FLASK + 2.0, 23.0, Game.FONT_BODY, Art.C_TEXT)
	else:
		for i in max_charges:
			_flask(x + i * FLASK_STEP, _flask_full if i < charges else _flask_empty, 1.0 if i < charges else 0.55)
	# its key, then the coins
	var kw := ceilf(Art.width(_key, Game.FONT_SMALL)) + 5.0
	draw_rect(Rect2(SIDE, 30, kw, 10), Color(0.04, 0.03, 0.04, 0.7))
	draw_rect(Rect2(SIDE + 0.25, 30.25, kw - 0.5, 9.5), Color(Art.C_DIM, 0.7), false, 0.5)
	Art.text(self, _key, SIDE + 2.5, 38.0, Game.FONT_SMALL, Art.C_DIM)
	draw_texture(COIN, Vector2(SIDE + kw + 5.0, 30.0))
	Art.text(self, str(coins), SIDE + kw + 17.0, 38.5, Game.FONT_BODY, Art.C_GOLD)


func _flask(x: float, tex: Texture2D, a: float) -> void:
	if tex:
		draw_texture_rect(tex, Rect2(x, 11.0, tex.get_width() * 0.75, tex.get_height() * 0.75), false, Color(_flask_tint, a))
