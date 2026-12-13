extends EnemyAbility
## Sand Sentry: the preview and the released beam use the same arc.
const ARC := preload("res://scripts/World/sand_arc.gd")
var _arc: ARC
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
	_arc = ARC.new()
	enemy.add_child(_arc)
	_arc.preview(enemy, 0.0)

func process(delta: float):
	_left -= delta
	if not _fired:
		if not enemy.player_alive():
			finish()
			return
		_arc.preview(enemy, clampf(1.0 - _left / windup, 0.0, 1.0))
		if _left <= 0.0:
			_fired = true
			_arc.reparent(enemy.get_parent())
			_arc.launch(enemy, damage_mult, dodged_by)
			enemy.lunge(0.2)
	elif _left <= -0.35:
		finish()

func physics_process(_delta: float):
	enemy.stop()
	if _fired and is_instance_valid(_arc) and enemy.player_alive():
		enemy.strike_in = _arc.eta(enemy.player)

func exit():
	if not _fired and is_instance_valid(_arc):
		_arc.queue_free()
	_arc = null
	super.exit()
