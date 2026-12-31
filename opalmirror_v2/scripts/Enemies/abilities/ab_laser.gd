extends EnemyAbility
## Sand Sentry: charge in the eye, then release the full beam.
const ARC := preload("res://scripts/World/sand_arc.gd")
const CUE := preload("res://audio/sfx/enemy/sentry_beam_charge.wav")
## Drayton, Dec 14 2026: the beam needed more wind-up than WIND_STD; 1.6 s, between STD and HEAVY.
const WIND_BEAM := 1.6            # (what its clip and cue are made for; the Sentry winds up slower since Dec 31 2026)
const GLINT_W := 40
var _arc: ARC
var _eye: Sprite3D
var _left := 0.0
var _fired := false

func _init() -> void:
	dodged_by = ["slide"]
	windup = WIND_BEAM
	clip_windup = WIND_BEAM

func enter():
	enemy.stop()
	enemy.telegraph(windup)
	enemy.play_attack_anim("charge_fan", windup)
	_left = windup
	_fired = false
	_charge(0.0)
	fit_cue(CUE, windup)

func process(delta: float):
	_left -= delta
	if not _fired:
		if not enemy.player_alive():
			finish()
			return
		if _left > 0.0:
			_charge(1.0 - _left / windup)
		else:
			_fired = true
			_eye.hide()
			Sfx.play_at("sentry_gaze", _eye_point())
			_arc = ARC.new()
			enemy.get_parent().add_child(_arc)
			_arc.launch(enemy, damage_mult, dodged_by)
			enemy.lunge(0.2)
	elif _left <= -0.35:
		finish()

func lands_in() -> float:
	return windup + enemy.distance_to_player() / ARC.SPEED

func physics_process(_delta: float):
	enemy.stop()
	if _fired and is_instance_valid(_arc) and enemy.player_alive():
		enemy.strike_in = _arc.eta(enemy.player)

func exit():
	if is_instance_valid(_eye):
		_eye.hide()
	_arc = null
	super.exit()

func _charge(progress: float) -> void:
	if _eye == null:
		_eye = Sprite3D.new()
		_eye.texture = _glint()
		_eye.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_eye.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		enemy.sprite.add_child(_eye)
		enemy.health_component.died.connect(_eye.hide)
	_eye.global_position = _eye_point() + enemy.direction_to_player() * 0.6      # clear of the block folded over it
	# light forced out between the shut lids: a thin slit, wider and wider, that flutters as it nears
	var flutter := 1.0 + 0.12 * progress * sin(progress * 90.0)
	_eye.pixel_size = lerpf(0.35, 1.5, progress * progress) * flutter / GLINT_W
	_eye.modulate = Color(1, 1, 1, lerpf(0.35, 1.0, progress))
	_eye.show()


## The top eye, where the light gathers and the arc breaks away from.
func _eye_point() -> Vector3:
	return enemy.model.part_point("Eye0", enemy.center()) if enemy.model else enemy.center()


## A flat pixel glint in the Sentry's bleeding reds: long spikes left and right, short ones up and down, a white-hot middle.
static func _glint() -> ImageTexture:
	var img := Image.create(GLINT_W, 20, false, Image.FORMAT_RGBA8)
	var cols := [Color(1, 0.93, 0.82), Color(1, 0.5, 0.32), Color(0.84, 0.12, 0.1), Color(0.3, 0.04, 0.07)]
	for y in 20:
		for x in GLINT_W:
			var u := absf(x + 0.5 - GLINT_W * 0.5) / (GLINT_W * 0.5)
			var v := absf(y + 0.5 - 10.0) / 10.0
			var d := sqrt(u) * 0.62 + sqrt(v) * 0.75
			var k := 0 if d < 0.38 else 1 if d < 0.5 else 2 if d < 0.62 else 3 if d < 0.7 else -1
			if k >= 0:
				img.set_pixel(x, y, cols[k])
	return ImageTexture.create_from_image(img)
