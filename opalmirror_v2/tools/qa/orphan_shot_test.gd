extends SceneTree
## A bolt whose shooter dies (and is freed) mid-flight still flies and hits you without halting the
## game (KAN-32 and its follow-up: `shooter is Enemy` in projectile.gd, `o is Node` in
## HealthComponent.describe_attacker read the freed shooter).
## Usage: godot --headless --path . -s tools/qa/orphan_shot_test.gd
var _f := 0
var _p = null
var _hp0 := 0.0

func _physics_process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		game.player_class = "guardian"
		game.start_sandbox()
	elif _f == 50:
		_p = get_first_node_in_group("Player")
		game.god = false
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		_hp0 = _p.health_component.health
		get_first_node_in_group("Dungeon").sandbox_spawn("sentry", [])
	elif _f == 55:
		var e = get_first_node_in_group("Enemy")
		var fwd := -(_p.get_node("Head") as Node3D).global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var b = load("res://scenes/enemies/projectiles/sand_bolt.tscn").instantiate()
		_p.get_parent().add_child(b)
		b.global_position = _p.global_position + fwd * 3.0
		b.launch(-fwd * 8.0, 10.0, e)
		e.remove_from_group("Enemy")
		e.free()                                  # the shooter is gone; its bolt flies on
	elif _f == 110:
		var hit: bool = _p.health_component.health < _hp0
		print("ORPHAN %s bolt from a freed shooter hit you without an error (damage %.0f, last hit by '%s')" % [
				"PASS" if hit else "FAIL", _hp0 - _p.health_component.health, _p.health_component.last_hit_by])
		quit(0)
	return false
