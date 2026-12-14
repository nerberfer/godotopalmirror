extends EnemyAbility
## Sand Sentry: charge in the eye, then release the full beam.
const ARC := preload("res://scripts/World/sand_arc.gd")
var _arc: ARC
var _eye: Sprite3D
var _left := 0.0
var _fired := false

func _init() -> void:
	dodged_by = ["slide"]
	windup = WIND_STD

func enter():
	enemy.stop()
	enemy.telegraph(windup)
	enemy.play_attack_anim("charge_fan", windup)
	_left = windup
	_fired = false
	_charge(0.0)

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
		ramp.colors = PackedColorArray([Color(1, 0.98, 0.76), Color(1, 0.58, 0.06, 0)])
		ramp.add_point(0.28, Color(1, 0.77, 0.19, 0.95))
		var halo := GradientTexture2D.new()
		halo.gradient = ramp
		halo.fill = GradientTexture2D.FILL_RADIAL
		halo.fill_from = Vector2(0.5, 0.5)
		halo.fill_to = Vector2(1.0, 0.5)
		halo.width = 32
		halo.height = 32
		_eye = Sprite3D.new()
		_eye.texture = halo
		_eye.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		enemy.sprite.add_child(_eye)
		enemy.health_component.died.connect(_eye.hide)
	# The eye is four texels above centre on all three charge_fan frames.
	_eye.position = Vector3.UP * 4.0 * enemy.sprite.pixel_size + enemy.direction_to_player() * 0.04
	_eye.pixel_size = lerpf(0.28, 0.92, progress) / 32.0
	_eye.modulate = Color(1, 1, 1, lerpf(0.35, 1.0, progress))
	_eye.show()
