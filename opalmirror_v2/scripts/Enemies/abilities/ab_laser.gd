extends EnemyAbility
## Sand Sentry: charge in the eye, then release the full beam.
const ARC := preload("res://scripts/World/sand_arc.gd")
const CUE := preload("res://audio/sfx/enemy/sentry_beam_charge.wav")
## Drayton, Dec 14 2026: the beam needed more wind-up than WIND_STD; 1.6 s, between STD and HEAVY.
const WIND_BEAM := 1.6
var _arc: ARC
var _eye: Sprite3D
var _left := 0.0
var _fired := false

func _init() -> void:
	dodged_by = ["slide"]
	windup = WIND_BEAM

func enter():
	enemy.stop()
	enemy.telegraph(windup)
	enemy.play_attack_anim("charge_fan", windup)
	_left = windup
	_fired = false
	_charge(0.0)
	play_cue(CUE)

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
			_arc = ARC.new()
			enemy.get_parent().add_child(_arc)
			_arc.launch(enemy, damage_mult, dodged_by)
			enemy.lunge(0.2)
	elif _left <= -0.35:
		finish()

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
		var ramp := Gradient.new()
		# hard pixel rings in the Sentry's bleeding reds (the 3D enemy style), not a soft orange glow
		ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
		ramp.colors = PackedColorArray([Color(1, 0.9, 0.8), Color(0.16, 0.03, 0.06, 0)])
		ramp.add_point(0.3, Color(1, 0.45, 0.3, 1))
		ramp.add_point(0.55, Color(0.78, 0.1, 0.1, 1))
		ramp.add_point(0.8, Color(0.16, 0.03, 0.06, 1))
		var halo := GradientTexture2D.new()
		halo.gradient = ramp
		halo.fill = GradientTexture2D.FILL_RADIAL
		halo.fill_from = Vector2(0.5, 0.5)
		halo.fill_to = Vector2(1.0, 0.5)
		halo.width = 12
		halo.height = 12
		_eye = Sprite3D.new()
		_eye.texture = halo
		_eye.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_eye.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		enemy.sprite.add_child(_eye)
		enemy.health_component.died.connect(_eye.hide)
	# The eye is four texels above centre on all three charge_fan frames.
	_eye.position = Vector3.UP * 4.0 * enemy.sprite.pixel_size + enemy.direction_to_player() * 0.04
	_eye.pixel_size = lerpf(0.28, 0.92, progress) / 12.0
	_eye.modulate = Color(1, 1, 1, lerpf(0.35, 1.0, progress))
	_eye.show()
