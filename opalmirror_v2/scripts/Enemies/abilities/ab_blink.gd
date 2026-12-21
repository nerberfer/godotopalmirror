extends EnemyAbility
class_name AbBlink
## CRYSTAL WISP - Blink (traversal). If you're up on a platform, below it, or out of its sight, it folds away and
## reappears a few metres from you at your level, with a clear line of fire.
## The tell (Drayton, Dec 20 2026): its eye shuts and its rings fold flat into it (clip `blink_out`, OUT), it is gone
## for GONE while a glint and a chime mark where it will come back (to your side or behind you when it can, so you
## learn to turn to the chime), then it unfolds there (clip `blink_in`, IN).

@export var min_height_gap := 0.8

const OUT := 0.35
const GONE := 0.5
const IN := 0.4
const GLINT_COL := Color(1.0, 0.8, 0.95)

enum Phase { OUT, GONE, IN }
var _phase := Phase.OUT
var _t := 0.0
var _to := Vector3.INF
var _layer := 0
var _glint: Sprite3D


func _init() -> void:
	min_range = 0.0
	max_range = 22.0
	cooldown = 4.0
	weight = 4.0
	windup = OUT
	needs_sight = false
	return_state = "EnemyKite"


func usable(dist: float, sees: bool) -> bool:
	return _cd <= 0.0 and dist <= max_range and enemy.player_alive() \
		and (absf(enemy.height_gap()) > min_height_gap or not sees)


func enter():
	_phase = Phase.OUT
	_t = 0.0
	enemy.stop()
	enemy.play_anim("blink_out", 1.0, true)
	Sfx.play_at("wisp_blink", enemy.center())
	if enemy.model == null:
		var tw := enemy.create_tween()
		tw.tween_property(enemy.sprite, "scale", Vector3(0.05, 1.4, 0.05) * enemy.size, OUT)


func process(delta: float):
	_t += delta
	match _phase:
		Phase.OUT:
			if _t >= OUT:
				_vanish()
		Phase.GONE:
			_pulse_glint()
			if _t >= OUT + GONE:
				_appear()
		Phase.IN:
			if _t >= OUT + GONE + IN:
				finish()


func physics_process(_delta: float):
	enemy.stop()


func exit():
	super()
	if is_instance_valid(_glint):
		_glint.queue_free()
	_glint = null
	if _phase == Phase.GONE:
		_appear()                       # cut off while away: come back now
	if enemy and enemy.sprite:
		enemy.sprite.scale = Vector3.ONE * enemy.size


func _vanish() -> void:
	_phase = Phase.GONE
	FX.burst(enemy.get_parent(), enemy.center(), Color(0.6, 0.9, 1.0), 10, 2.5, 0.12)
	_to = _spot()
	if _to == Vector3.INF:
		_to = enemy.global_position
	_layer = enemy.collision_layer
	enemy.collision_layer = 0
	enemy.sprite.visible = false             # (the model follows the sprite's visibility)
	_glint = Sprite3D.new()
	_glint.texture = _star()
	_glint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_glint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_glint.shaded = false
	_glint.no_depth_test = false
	_glint.modulate = GLINT_COL
	_glint.pixel_size = 0.04
	enemy.get_parent().add_child(_glint)
	_glint.global_position = _to + Vector3.UP * 0.9
	Sfx.play_at("wisp_glint", _glint.global_position)


func _pulse_glint() -> void:
	if not is_instance_valid(_glint):
		return
	var u := clampf((_t - OUT) / GONE, 0.0, 1.0)
	_glint.pixel_size = 0.02 + 0.05 * sin(u * PI) + 0.01 * sin(_t * 40.0)
	_glint.rotation.z = u * 0.8


func _appear() -> void:
	_phase = Phase.IN
	if is_instance_valid(_glint):
		_glint.queue_free()
	_glint = null
	enemy.global_position = _to
	enemy.collision_layer = _layer if _layer != 0 else enemy.collision_layer
	enemy.sprite.visible = true
	enemy.play_anim("blink_in", 1.0, true)
	FX.burst(enemy.get_parent(), enemy.center(), Color(0.6, 0.9, 1.0), 14, 3.0)
	if enemy.model == null:
		var tw := enemy.create_tween()
		tw.tween_property(enemy.sprite, "scale", Vector3.ONE * enemy.size, IN).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## A spot 3.5-6 m from you, in the open, that it can see you from; to your side or behind you if it finds one.
func _spot() -> Vector3:
	var space := enemy.get_world_3d().direct_space_state
	var p := enemy.player
	var p_eye := p.global_position + Vector3.UP * 0.5
	var look := -p.global_transform.basis.z
	if p.get("camera") is Node3D:
		look = -(p.camera as Node3D).global_transform.basis.z
	look.y = 0.0
	look = look.normalized()
	var fallback := Vector3.INF
	for attempt in 20:
		var a := randf() * TAU
		var r := randf_range(3.5, 6.0)
		var off := Vector3(cos(a), 0, sin(a))
		var spot := p_eye + off * r
		var sight := PhysicsRayQueryParameters3D.create(p_eye, spot, 1)
		if not space.intersect_ray(sight).is_empty():
			continue
		var down := PhysicsRayQueryParameters3D.create(spot, spot + Vector3.DOWN * 5.0, 1)
		var hit := space.intersect_ray(down)
		if hit.is_empty():
			continue
		var at := Vector3(spot.x, hit.position.y + enemy.hover_height, spot.z)
		if off.dot(look) < 0.2:
			return at                   # off to your side or behind you
		if fallback == Vector3.INF:
			fallback = at
	return fallback


## A small four-pointed star, drawn once.
static var _star_tex: ImageTexture
static func _star() -> ImageTexture:
	if _star_tex:
		return _star_tex
	var n := 15
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := n / 2
	for y in n:
		for x in n:
			var dx := absi(x - c)
			var dy := absi(y - c)
			var on := (dx == 0 and dy <= c) or (dy == 0 and dx <= c) or (dx <= 1 and dy <= 1)
			if (dx == 1 and dy <= c / 2) or (dy == 1 and dx <= c / 2):
				on = true
			if on:
				var a := 1.0 - 0.6 * float(maxi(dx, dy)) / float(c)
				img.set_pixel(x, y, Color(1, 1, 1, a))
	_star_tex = ImageTexture.create_from_image(img)
	return _star_tex
