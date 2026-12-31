extends State
## Circle at range. After closing, attack once or follow up once before backing off. The Sand Wave works
## from close in and from the circling range, where it takes turns with the burrow.
const NEAR := 6.0
const FAR := 9.0
const CLOSE := 3.25
const RETREAT_TIME := 1.8

var _last_attack := ""
var _follow_up := false
var _retreat := 0.0

func enter():
	enemy.play_anim("walk", 1.0)
	if _last_attack != "" and not _last_attack in ["Burrow", "Sinkhole"] and not _follow_up:
		_retreat = RETREAT_TIME

func process(delta: float):
	if not enemy.player_alive() or enemy.distance_to_player() > enemy.chase_distance * 1.6:
		_last_attack = ""
		_follow_up = false
		_retreat = 0.0
		emit_signal("Transitioned", self, "EnemyWander")
		return
	if enemy.is_on_wall() and _retreat > 0.0:
		_retreat = minf(_retreat, 0.4)
	var dist := enemy.distance_to_player()
	if _retreat > 0.0 and enemy.dragging() and dist <= CLOSE:
		_retreat = 0.0                           # you're on top of it: it fights instead of backing off
	if _retreat > 0.0:
		if enemy._hold_t <= 0.0:
			_retreat = 0.0 if dist >= NEAR else maxf(0.0, _retreat - delta)
		if _retreat > 0.0:
			return
	if _follow_up and dist > CLOSE:
		_follow_up = false
		_retreat = RETREAT_TIME
		return
	var allowed: Array[String] = ["Burrow", "SandWave", "Sinkhole"]
	if dist <= CLOSE:
		allowed.assign(["Bite", "SandWave", "Sinkhole"])
	if _follow_up:
		allowed.erase(_last_attack)
		allowed.erase("Sinkhole")
		if not _can_follow(allowed[0], dist):
			_follow_up = false
			_retreat = RETREAT_TIME
			return
	var attack := enemy.pick_ability(allowed)
	if attack.is_empty():
		return
	_follow_up = not _follow_up and not attack in ["Burrow", "Sinkhole"] and dist <= CLOSE and randf() < 0.5
	_last_attack = attack
	emit_signal("Transitioned", self, attack)

func _can_follow(next: String, dist: float) -> bool:
	var ability := get_parent().get_node(next) as EnemyAbility
	return ability.usable(dist, enemy.can_see_player())

func physics_process(_delta: float):
	if not enemy.player_alive() or enemy._hold_t > 0.0 or enemy.dragging() and dist_close():
		enemy.stop()
		return
	var dist := enemy.distance_to_player()
	var toward := enemy.direction_to_player()
	if _retreat > 0.0:
		enemy.move(-toward, enemy.run_speed)
	elif dist > FAR or (dist > CLOSE and dist < 3.5):
		enemy.move(enemy.path_direction_to_player(), enemy.run_speed)
	elif dist > CLOSE:
		enemy.move(toward.cross(Vector3.UP), enemy.walk_speed)
	else:
		enemy.stop()


func dist_close() -> bool:
	return enemy.distance_to_player() <= CLOSE
