extends SceneTree
## Sandbox test dummy: spawns one, hits it hard a few times, and checks it is still alive,
## hasn't moved and hasn't attacked (its AI is off). Prints one PASS/FAIL line.
## Usage: godot --headless --path . -s tools/qa/dummy_test.gd
var _f := 0
var _e: Node3D = null
var _pos := Vector3.ZERO
var _p: Node = null

func _physics_process(_delta: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		game.player_class = "guardian"
		game.start_sandbox()
	if _f == 50:
		_p = get_first_node_in_group("Player")
		game.god = false                  # so an attack from the dummy would show as lost health
		for n in get_nodes_in_group("Enemy"):
			n.queue_free()
		get_first_node_in_group("Dungeon").sandbox_spawn("dummy", [])
	if _f == 80:
		_e = get_first_node_in_group("Enemy") as Node3D
		_pos = _e.global_position
	if _f >= 90 and _f <= 150 and _f % 10 == 0 and _e:
		_e.health_component.damage(Attack.new(1.0e6, _p, 8.0))   # far more than an Opalbuster's health
	if _f == 400:
		var ok: bool = _e != null and is_instance_valid(_e) and not _e.is_dead
		var moved: float = _e.global_position.distance_to(_pos) if ok else -1.0
		var hp: float = _e.health_component.health if ok else 0.0
		var pd: float = _p.health_component.health
		var pmax: float = _p.health_component.MaxHealth
		ok = ok and moved < 0.3 and pd >= pmax
		print("DUMMY %s alive=%s moved=%.2f hp=%.0f player_hp=%.0f/%.0f" % ["PASS" if ok else "FAIL",
				_e != null and is_instance_valid(_e) and not _e.is_dead, moved, hp, pd, pmax])
		quit(0)
	return false
