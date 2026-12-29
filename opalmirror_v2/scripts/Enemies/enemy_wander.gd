extends State
class_name EnemyWander
## Idle shuffling until the player comes close and is visible.

## State to switch to once the player is spotted.
@export var alert_state: String = "EnemyChase"

## A boss wakes only once you're down on its floor (the Geodeback in its pit), not as you look in from above.
const BOSS_WAKE_GAP := 2.5

var wander_direction: Vector3
var wander_time: float = 0.0
var _look_timer := 0.0

func randomize_variables():
	wander_time = randf_range(1.5, 4)
	if randi_range(0, 3) != 1:
		wander_direction = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	else:
		wander_direction = Vector3.ZERO

func enter():
	enemy.provoked = false
	randomize_variables()
	enemy.play_anim(enemy.idle_anim, 0.6)

## A boss's bar comes up as it wakes, whatever it wakes into: struck from close up, the Unblinking Sentry goes straight
## to its gust and may never chase you (the bar used to be shown by EnemyChase, so that whole fight had none).
func exit():
	if enemy.boss:
		enemy.get_tree().call_group("HUD", "show_boss", enemy)

func process(delta: float):
	wander_time -= delta
	if wander_time < 0.0:
		randomize_variables()

	# Only check line of sight a few times a second (raycasts aren't free).
	_look_timer -= delta
	if _look_timer <= 0.0:
		_look_timer = 0.25
		if enemy.player_alive() and enemy.distance_to_player() < enemy.chase_distance and enemy.can_see_player() \
				and (not enemy.boss or absf(enemy.height_gap()) < BOSS_WAKE_GAP):
			emit_signal("Transitioned", self, alert_state)

func physics_process(_delta: float):
	if enemy.boss:
		enemy.stop()                     # a boss waits where it is
		return
	enemy.move(wander_direction, enemy.walk_speed)
	# bumped into a wall? pick a new direction
	if enemy.is_on_wall():
		randomize_variables()
