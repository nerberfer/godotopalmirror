extends SceneTree

var _frame := 0
var _hp_before := 0.0
var _failed := false
var _p = null
var _m = null
var _light = null
var _heavy = null

func _check(label: String, ok: bool) -> void:
	print("GRAPPLE ", "PASS " if ok else "FAIL ", label)
	_failed = _failed or not ok

func _reset() -> void:
	_p.release_grapple_for_strike()
	_p.velocity = Vector3.ZERO
	_p._surge_t = 0.0
	_p._dash_ago = 99.0
	_p._hook_miss = false
	_p._hook_point = _p.global_position + Vector3.FORWARD * 10.0
	_p._hook_enemy = null
	_p._hook_ring = false
	_p._hook_state = "fly"
	_p._hook_held = false
	_p._hook_press = 0.1
	_light._yank_t = 0.0
	_light.global_position = _p.global_position + Vector3.RIGHT * 20.0
	_heavy.global_position = _p.global_position + Vector3.RIGHT * 25.0
	_m.cancel()
	_m._counter_pending = false
	_m.streak = 0

func _check_strike(label: String) -> void:
	var stamina: float = _p.stamina
	var dashes: int = _p._air_dashes
	_m.press()
	_check(label, _m._ctx == "grapple" and _m._shape_id == "rip" and "Grapple" in _m._tags()
			and _p._hook_state == "" and _p._dash_t == 0.0 and _p._air_dashes == dashes
			and is_equal_approx(_p.stamina, stamina))

func _test() -> void:
	_reset()
	_p._hook_miss = true
	_p._hook_land()
	_p._dash_ago = 0.01
	_check("miss does not arm the grapple", not _m.armed)
	_reset()
	_p._hook_land()
	_check("wall anchor primes the strike", _p._hook_state == "zip" and _m.armed)
	_p.velocity = Vector3.FORWARD * 50.0
	_check_strike("wall strike drops rope and uses the grapple move")
	_check("wall strike carries forward momentum", _p._surge_v.dot(Vector3.FORWARD) >= 49.9)
	_reset()
	_light.global_position = _p.global_position + Vector3.FORWARD * 3.0 + Vector3.DOWN
	_p._hook_enemy = _light
	_p._hook_held = true
	_p._hook_land()
	_check("still holding: the rope is taut and a strike primed", _p._hook_state == "taut" and _light._yank_t <= 0.0 and _m.armed)
	_p._hook_press = _p.HOOK_HOLD
	_p._hook_choose()
	_check("held: the light enemy is pulled, strike primed", _p._hook_state == "hold" and _light._yank_t > 0.0 and _m.armed)
	_check_strike("light-enemy strike")
	_check("yank continues as you strike and surge stops short", _light._yank_t > 0.0 and _m._surge_dist > 0.0 and _m._surge_dist < 3.0)
	_reset()
	_heavy.global_position = _p.global_position + Vector3.FORWARD * 1.8 + Vector3.DOWN
	_p._hook_enemy = _heavy
	_p._hook_land()
	_check("heavy enemy pulls the player", _p._hook_state == "zip" and _p._zip_to_enemy)
	_p._zip_step(1.0 / 60.0)
	_check("heavy arrival keeps the follow-up", _p._hook_state == "" and _p.grapple_strike_ready())
	_check_strike("heavy-enemy arrival strike")
	_check_harpoon()
	_reset()
	_light.global_position = _p.global_position + Vector3.FORWARD * 8.0 + Vector3.DOWN
	_p._hook_enemy = _light
	_p._hook_land()
	_check("tapped: you fly to a light enemy too", _p._hook_state == "zip" and _p._zip_to_enemy and _light._yank_t <= 0.0)
	_reset()
	_heavy.global_position = _p.global_position + Vector3.FORWARD * 8.0 + Vector3.DOWN
	_p._hook_enemy = _heavy
	_p._hook_held = true
	_p._hook_press = _p.HOOK_HOLD
	_p._hook_land()
	_check("held: a heavy enemy lurches", _p._hook_state == "hold" and _heavy._yank_t > 0.0 and _heavy._yank_v < 10.0)
	_heavy._yank_t = 0.0
	_reset()
	var resist: float = _heavy.knockback_resist
	_heavy.knockback_resist = 1.0
	_heavy.global_position = _p.global_position + Vector3.FORWARD * 8.0 + Vector3.DOWN
	_p._hook_enemy = _heavy
	_p._hook_held = true
	_p._hook_press = _p.HOOK_HOLD
	_p._hook_land()
	_check("held: round a rooted enemy you go", _p._hook_state == "swing" and _heavy._yank_t <= 0.0)
	_heavy.knockback_resist = resist
	_reset()
	_p._hook_state = ""
	_m.press()
	_m.phase = "follow"
	_m._clock = _m._contact
	_m.streak = 2
	_p._hook_state = "fly"
	_p._hook_land()
	_check("on-beat grapple primes the next step", _m.armed and _m._armed_step == 1 and not _m._opener)
	_check_strike("on-beat grapple keeps the string")
	_check("timed grapple counts as its own move", _m._perfect and _m.step_i == 1 and _m.streak > 2 and _m._specials.has("grapple"))

## The Harpoon strikes by itself when you arrive, but not when you jump off the reel or it runs out on the way.
func _check_harpoon() -> void:
	var stats: Dictionary = root.get_node("Game").stats
	var hook: String = stats.hook
	stats.hook = "harpoon"
	for how in ["jumped off", "ran out", "arrived"]:
		_reset()
		_heavy.global_position = _p.global_position + Vector3.FORWARD * (1.8 if how == "arrived" else 6.0) + Vector3.DOWN
		_p._hook_enemy = _heavy
		_p._hook_land()
		var hp: float = _heavy.health_component.health
		if how == "ran out":
			_p._hook_t = 0.0
		if how == "jumped off":
			_p._end_zip(Vector3.FORWARD, true, false)      # (a pressed key isn't seen until the next frame)
		else:
			_p._zip_step(1.0 / 60.0)
		var struck: bool = _heavy.health_component.health < hp
		_check("harpoon reel %s: %s" % [how, "strikes" if how == "arrived" else "no strike"],
				_p._hook_state == "" and struck == (how == "arrived") and _p.viewmodel.swinging == struck)
	stats.hook = hook


func _physics_process(_delta: float) -> bool:
	_frame += 1
	var game = root.get_node_or_null("Game")
	if _frame == 3:
		game.player_class = "grappler"
		game.start_sandbox()
	elif _frame == 50:
		_p = get_first_node_in_group("Player")
		_m = _p.melee
		_p.global_position = Vector3(0.0, 100.0, 0.0)
		_p.set_physics_process(false)
		for e in get_nodes_in_group("Enemy"):
			e.free()                             # (one near the origin could stop a surge short)
		_p.get_node("Head").rotation = Vector3.ZERO
		_p.camera.rotation = Vector3.ZERO
		_light = load("res://scenes/enemies/sand_scarab.tscn").instantiate()
		_heavy = load("res://scenes/enemies/dune_burrower.tscn").instantiate()
		_p.get_parent().add_child(_light)
		_p.get_parent().add_child(_heavy)
		_light.process_mode = Node.PROCESS_MODE_DISABLED
		_heavy.process_mode = Node.PROCESS_MODE_DISABLED
	elif _frame == 54:
		_test()
		_reset()
		_p._hook_state = ""
		var floor := StaticBody3D.new()
		var collider := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(20, 1, 20)
		collider.shape = box
		floor.add_child(collider)
		root.add_child(floor)
		floor.global_position = Vector3(0, 98.5, 0)
		_p.set_physics_process(true)
	elif _frame == 65:
		_heavy.global_position = Vector3(0.0, 99.0, -2.6)
		_p._hook_enemy = _heavy
		_p._hook_land()
		_p.hook_charges = 0
		_hp_before = _heavy.health_component.health
		Input.action_press("attack")
	elif _frame == 67:
		Input.action_release("attack")
	elif _frame == 100:
		_check("the strike gives the hook back", _p.hook_charges == 1)
		_check("attack input releases the grapple and lands the strike", _heavy.health_component.health < _hp_before and _p._hook_state == "")
		quit(1 if _failed else 0)
	elif _frame > 120:
		quit(1)
	return false
