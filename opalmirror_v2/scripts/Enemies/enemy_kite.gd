extends State
class_name EnemyKite
## Ranged enemies: hold a comfortable distance, strafe, and attack when one fits.

@export var min_range: float = 4.0
@export var max_range: float = 8.0
## Hovers in one tight bunch with the others of its kind between attacks, so that one rope can take them all (Drayton, Dec 31 2026).
@export var flock := false

const FLOCK_NEAR := 14.0         # m within which they find each other
const FLOCK_OUT := 1.25          # m from the one they gather on
const FLOCK_SLOW := 0.7          # it waits for them
const FLOCK_RUSH := 1.8          # and they hurry
const FLOCK_IN := 1.5            # m nearer than one alone it keeps: the others hang behind it

var _repath := 0.0
var _dir := Vector3.ZERO
var _strafe_sign := 1.0
var _strafe_t := 0.0
var _lead: Enemy = null
var _spot := Vector3.INF         # where it keeps, from the one that leads
var _leads := false

func enter():
	enemy.play_anim("float", 1.0)

func process(delta: float):
	if not enemy.player_alive():
		emit_signal("Transitioned", self, "EnemyWander")
		return
	var dist := enemy.distance_to_player()
	if dist > enemy.chase_distance * 1.6:
		emit_signal("Transitioned", self, "EnemyWander")
		return

	_strafe_t -= delta
	if _strafe_t <= 0.0:
		_strafe_t = randf_range(1.0, 2.5)
		_strafe_sign = -_strafe_sign

	_repath -= delta
	if _repath <= 0.0:
		_repath = 0.25
		var to_player := enemy.direction_to_player()
		if dist > max_range - (FLOCK_IN if _leads else 0.0):
			_dir = enemy.path_direction_to_player()
		elif dist < min_range:
			_dir = -to_player
		else:
			_dir = to_player.cross(Vector3.UP) * _strafe_sign
		_spot = _flock_spot() if flock else Vector3.INF
		var ability := enemy.pick_ability()
		if ability != "":
			emit_signal("Transitioned", self, ability)

func physics_process(_delta: float):
	if _spot != Vector3.INF and is_instance_valid(_lead):
		var to := _lead.global_position + _spot - enemy.global_position
		to.y = 0.0
		var keep: Vector3 = _lead.velocity * Vector3(1, 0, 1) + to * 3.0
		enemy.move(keep, minf(keep.length(), enemy.run_speed * FLOCK_RUSH))
		return
	enemy.move(_dir, enemy.run_speed * (FLOCK_SLOW if _leads else 1.0))
	if enemy.is_on_wall():
		_strafe_sign = -_strafe_sign


## The first of the pack that is hovering leads and moves as it would alone; the others keep at its shoulders. INF: it leads, or is alone.
func _flock_spot() -> Vector3:
	var pack: Array = []
	for node in enemy.get_tree().get_nodes_in_group("Enemy"):
		var e := node as Enemy
		if e == null or e.is_dead or e.scene_file_path != enemy.scene_file_path or e.global_position.distance_to(enemy.global_position) > FLOCK_NEAR:
			continue
		if e.state_machine.current_state is EnemyKite and not e.bound():
			pack.append(e)
	_leads = pack.size() > 1 and pack[0] == enemy
	var i := pack.find(enemy)
	if i < 1:
		return Vector3.INF
	_lead = pack[0]
	var q := PhysicsRayQueryParameters3D.create(enemy.center(), _lead.center(), 1)
	if not enemy.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		return Vector3.INF                               # (a wall between: fly on as if alone)
	var to := enemy.player.global_position - _lead.global_position
	to.y = 0.0
	return to.normalized().rotated(Vector3.UP, PI + PI / 6.0 * (1.0 if i % 2 == 0 else -1.0)) * FLOCK_OUT * (1.0 + (i - 1) / 2)
