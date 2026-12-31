extends EnemyAbility
class_name AbLeap
## OPALBUSTER - Great Leap (traversal). When you're up on a platform (or it is and
## you're below), it crouches, then hurls itself in a high arc to land beside you,
## cracking the ground. Being close to the landing hurts; watch for the crouch.

@export var min_height_gap := 0.8
@export var land_radius := 2.2
@export var apex := 1.6

enum Phase { WINDUP, AIR, LAND }
var _phase := Phase.WINDUP
var _t := 0.0
var _air_t := 0.0

func _init() -> void:
	dodged_by = ["dash", "slide"]
	min_range = 0.0
	max_range = 14.0
	cooldown = 3.5
	weight = 4.0
	windup = 0.65
	damage_mult = 1.1
	needs_sight = false

## Leaps up to decks (3 m) count; the vault puzzle (higher) doesn't. "Leap points" are
## wherever the arc is clear: nothing overhead (so not from under a walkway) and a clear
## line to where you stand. Otherwise it walks round by the stairs.
const MAX_GAP := 3.4

func usable(dist: float, _sees: bool) -> bool:
	return _cd <= 0.0 and dist <= max_range and enemy.player_alive() and absf(enemy.height_gap()) > min_height_gap \
			and enemy.height_gap() < MAX_GAP and _arc_clear()


func _arc_clear() -> bool:
	var space := enemy.get_world_3d().direct_space_state
	var from := enemy.global_position + Vector3.UP * 0.5
	var up := from + Vector3.UP * (apex + maxf(enemy.height_gap(), 0.0) + 0.8)
	var q := PhysicsRayQueryParameters3D.create(from, up, 1)
	if not space.intersect_ray(q).is_empty():
		return false               # a deck or ceiling right overhead
	var target := enemy.player.global_position + Vector3.UP * 0.3
	q = PhysicsRayQueryParameters3D.create(up, target, 1)
	return space.intersect_ray(q).is_empty()

func enter():
	_phase = Phase.WINDUP
	_t = windup
	enemy.stop()
	enemy.play_attack_anim("charge_windup", windup, 2)
	enemy.telegraph(windup)

## Snatched out of the air.
func hook_open() -> bool:
	return _phase == Phase.AIR

func process(delta: float):
	_t -= delta
	if _phase == Phase.WINDUP and _t <= 0.0:
		_launch()
	elif _phase == Phase.LAND and _t <= 0.0:
		finish()

func physics_process(delta: float):
	if _phase != Phase.AIR:
		enemy.stop()
		return
	_air_t += delta
	enemy.velocity.y -= Enemy.GRAVITY * delta
	# lands when it comes down (Enemy.strike_in): time to fall back to the player's floor
	var drop := enemy.global_position.y - (enemy.player.global_position.y - 1.0) if enemy.player_alive() else 0.0
	var vy := enemy.velocity.y
	enemy.strike_in = (vy + sqrt(maxf(vy * vy + 2.0 * Enemy.GRAVITY * drop, 0.0))) / Enemy.GRAVITY
	if (_air_t > 0.2 and enemy.is_on_floor()) or _air_t > 3.0:
		_land()

func _launch() -> void:
	_phase = Phase.AIR
	_air_t = 0.0
	# land a step short of the player, on whatever they're standing on
	var feet := enemy.player.global_position + Vector3.DOWN * 1.0
	var target := feet - enemy.direction_to_player() * 0.9
	enemy.kinematic = true
	enemy.unstoppable = true
	enemy.velocity = enemy.ballistic_velocity(target, apex)
	enemy.play_anim("charge", 1.0, true)
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 0.8)

func _land() -> void:
	_phase = Phase.LAND
	_t = 0.45
	enemy.kinematic = false
	enemy.velocity = Vector3.ZERO
	enemy.unstoppable = false
	enemy.play_anim("land" if enemy.anims.has("land") else "stunned", 1.0, true)
	FX.dust_ring(enemy.get_parent(), enemy.global_position, land_radius)
	if enemy.player_alive():
		var d := enemy.global_position.distance_to(enemy.player.global_position + Vector3.DOWN)
		if d < land_radius:
			enemy.hit_player(damage_mult, 6.0)
		else:
			evade(d, land_radius)                    # dodged clear of the landing in time: a counter
		if d < 12.0:
			enemy.player.add_shake(0.6)

func exit():
	super()
	enemy.kinematic = false
