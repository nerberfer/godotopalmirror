class_name AbBackstep
extends EnemyAbility
## THE OPALBUSTER BOSS - he leaps back before a big attack, then goes straight into it, so you see the whole of him wind up: from
## arm's length his fists went up out of sight (Drayton, Dec 22 2026: his attacks "aren't very readable"). Far enough away
## already, he doesn't. Never hurts, and it stays inside the pit and off his pillars.

const TIME := 0.6                # opalbuster_rig.HOP_LEN
const AIR := [0.12, 0.44]
const NEAR := 5.4                # closer than this he leaps
const TO := 7.0                  # ...to about here
const PIT_ROOM := 11.5

var _t := 0.0
var _go := Vector3.ZERO
var _landed := false


func _init() -> void:
	committed = true
	needs_sight = false
	max_range = 60.0
	dodged_by = []


func enter():
	_t = 0.0
	_landed = false
	enemy.stop()
	var d := enemy.distance_to_player()
	_go = _way(TO - d) if d < NEAR else Vector3.ZERO
	if _go.length() < 0.8:
		_on.call_deferred()
		return
	enemy.play_anim("hop", 1.0, true)
	Sfx.play_at("opal_knuckle", enemy.floor_point(), 0.0, 0.8)
	FX.puffs(enemy.get_parent(), enemy.floor_point() + Vector3.UP * 0.2, AbRampage.STONE, 8, 2.0)


func physics_process(delta: float):
	if _go.length() < 0.8:
		enemy.stop()
		return
	_t += delta
	enemy.face_lock = enemy.direction_to_player().slide(Vector3.UP).normalized()
	enemy.strike_in = 99.0
	if _t >= AIR[0] and _t < AIR[1]:
		enemy.move(_go.normalized(), _go.length() / (AIR[1] - AIR[0]))
	else:
		enemy.stop()
	if not _landed and _t >= AIR[1]:
		_landed = true
		FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 1.2)
		Sfx.play_at("golem_stomp", enemy.floor_point(), -3.0, 1.0)
		if enemy.distance_to_player() < 9.0:
			enemy.player.add_shake(0.2)
	if _t >= TIME:
		_on()


func exit():
	enemy.face_lock = Vector3.ZERO
	super.exit()


## Straight into the attack he made room for.
func _on() -> void:
	if enemy.is_dead or enemy.state_machine.current_state != self:
		return
	if enemy._seq.is_empty() or not enemy.player_alive():
		finish()
		return
	emit_signal("Transitioned", self, String(enemy._seq.pop_front()))


## Where to: away from you if there is room, else round to the side with the most.
func _way(far: float) -> Vector3:
	var boss := enemy.get_node("Boss") as OpalBoss
	var away := -enemy.direction_to_player().slide(Vector3.UP).normalized()
	var best := Vector3.ZERO
	var most := 0.0
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5]:
		var dir := away.rotated(Vector3.UP, turn)
		var go := dir * far
		var room := (enemy.global_position + go - boss.middle).slide(Vector3.UP)
		if room.length() > PIT_ROOM:
			continue
		var q := PhysicsRayQueryParameters3D.create(enemy.global_position + Vector3.UP * 0.4, enemy.global_position + Vector3.UP * 0.4 + dir * (far + enemy.body_radius), 1)
		if not enemy.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			continue
		var gain := (enemy.global_position + go - enemy.player.global_position).slide(Vector3.UP).length() - absf(turn) * 0.4
		if gain > most:
			most = gain
			best = go
	return best
