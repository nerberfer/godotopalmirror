extends SceneTree
## Live toad AI: the player stands still at a few distances; log which attacks start and what lands.
## Usage: godot --headless --path . -s tools/qa/toad_live.gd
var _f := 0
var _game = null
var _p = null
var _e = null
var _last := ""
var _dist := [2.0, 5.0, 8.0]
var _di := 0
var _seg := 0
var _hp := 0.0


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_game.start_sandbox()
		return false
	if _f < 50:
		return false
	if _f == 50:
		_p = get_first_node_in_group("Player")
		_game.god = false
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		_hp = _p.health_component.health
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
		get_first_node_in_group("Dungeon").sandbox_spawn("toad", [])
		return false
	if _f == 56:
		_e = get_first_node_in_group("Enemy")
		_seg = _f
		print("--- dist %.0f" % _dist[_di])
	if _f < 56:
		return false
	# hold the player still at the test distance from the toad
	var away: Vector3 = _p.global_position - _e.global_position
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3.FORWARD
	if _f - _seg < 3:
		_p.global_position = _e.global_position + away.normalized() * _dist[_di] + Vector3.UP * 1.0
	_p.velocity.x = 0.0
	_p.velocity.z = 0.0
	var st := String(_e.state_machine.current_state.name)
	if st != _last:
		print("t %.1f d %.1f %s -> %s  sees %s" % [(_f - _seg) / 60.0, _e.distance_to_player(), _last, st, _e.can_see_player()])
		_last = st
	if _p.health_component.health < _hp:
		print("   hit %.1f (state %s)" % [_hp - _p.health_component.health, st])
		_hp = _p.health_component.health
	if _f - _seg > 60 * 15:
		_di += 1
		if _di >= _dist.size():
			quit(0)
			return true
		_seg = _f
		print("--- dist %.0f" % _dist[_di])
		_e.global_position = _p.global_position + Vector3.FORWARD * 0.0
		_p.global_position = _e.global_position + away.normalized() * _dist[_di]
	return false
