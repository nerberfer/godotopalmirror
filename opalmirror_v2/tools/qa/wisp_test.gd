extends SceneTree
## Crystal Wisp attacks (Drayton, Dec 20 2026: the Reliquary eye's Sight lance, Ring saw, Shard volley, Grounded and
## the Blink tell).
## Usage: godot --headless --path . -s tools/qa/wisp_test.gd
##   lance wind-up:   SightLance winds up WIND_STD, plays `sight`
##   lance lock:      the start of the sweep locks LOCK_LEFT before it fires (a hairline shows)
##   lance sweeps:    it opens to one side of you, so just after it fires you're not hit yet and strike_in counts to you
##   lance hit:       standing, the sweep reaches you and hits
##   lance dash:      dashing as the sweep reaches you: no damage, a dash counter
##   shard copy:      a shard still flying as the cage opens (Exposed) isn't lit red with it
##   ring thrown:     at the end of the wind-up the outer ring leaves the model and flies (committed)
##   ring jump:       jumping as it passes: no damage, a jump counter
##   ring return:     standing for its way back: it comes back through you and hits
##   ring docks:      it comes home and the model's ring shows again
##   volley shots:    three shards leave, one at a time, each gone from the ring
##   volley hit:      standing, the shards hit you
##   volley open:     then the cage opens: Exposed, and the shards grow back
##   volley crouch:   crouched, all three pass over you
##   grounded:        a hit from the air knocks it to the floor (not flying, on the floor), and it rises after
##   grounded ring:   knocked down while its ring is out: the ring comes home harmless
##   blink:           it folds away (hidden, not hittable), a glint marks the spot, and it comes back there
## Prints one PASS/FAIL line per check.
var _f := 0
var _game = null
var _p = null
var _m = null
var _e = null
var _results: Array = []
var _phase := 0
var _t := 0.0
var _hp0 := 0.0
var _flag := false
var _flag2 := false
var _ring = null
var _shots := 0
var _glint_at := Vector3.INF


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


func _done() -> void:
	Input.action_release("slide")
	for r in _results:
		print("WISP " + r)
	quit(1 if _results.any(func(r): return r.begins_with("FAIL")) else 0)


func _look_at_wisp() -> void:
	var to: Vector3 = _e.global_position - _p.global_position
	to.y = 0.0
	var hd := _p.get_node("Head") as Node3D
	hd.look_at(hd.global_position + to, Vector3.UP)
	hd.rotation.x = 0.0
	hd.rotation.z = 0.0


## Puts the wisp 7 m away on the open test floor (_arena), straight ahead along -Z.
func _place() -> void:
	_e.global_position = _p.global_position + Vector3.FORWARD * 7.0 + Vector3.UP * 0.3
	_e.velocity = Vector3.ZERO


## A flat, open floor far from the sandbox's random layout (pillars and walls block lances and rings).
const ARENA := Vector3(400.0, 40.0, 400.0)
func _arena() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	cs.shape = box
	body.add_child(cs)
	current_scene.add_child(body)
	body.global_position = ARENA


func _home() -> void:
	_p.global_position = ARENA + Vector3(0.0, 1.6, 10.0)
	_p.velocity = Vector3.ZERO


func _start(state: String) -> void:
	_home()
	_p.health_component.clear_invuln()
	_p.velocity = Vector3.ZERO
	_m._counter_kind = ""
	_place()
	_look_at_wisp()
	for ab in _e.state_machine.get_children():
		if "_cd" in ab:
			ab._cd = 0.0 if ab.name == "Grounded" else 999.0
	_e.attack_timer = 0.0
	_e.state_machine.transition_to(state)
	_hp0 = _p.health_component.health
	_t = 0.0
	_flag = false
	_flag2 = false


func _tap(action: String) -> void:
	Input.action_press(action)
	await process_frame
	await process_frame
	Input.action_release(action)


func _bolts() -> Array:
	return get_nodes_in_group("EnemyShot").filter(func(b): return is_instance_valid(b) and b.get_script() != null \
			and str(b.get_script().resource_path).ends_with("projectile.gd"))


func _physics_process(delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_game.player_class = "guardian"
		_game.start_sandbox()
		return false
	if _f < 50:
		return false
	if _f == 50:
		_p = get_first_node_in_group("Player")
		_m = _p.melee
		_game.god = false
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		_p.health_component.clear_invuln()
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
		get_first_node_in_group("Dungeon").sandbox_spawn("wisp", [])
		_arena()
		_home()
		return false
	if _f == 56:
		_e = get_nodes_in_group("Enemy")[0]
		_e.health_component.MaxHealth = 1.0e4
		_e.health_component.heal(1.0e4)
		for nm in ["SightLance", "RingSaw", "ShardVolley"]:
			var a = _e.get_node("StateMachine/" + nm)
			_check(nm + " winds up quick", is_equal_approx(a.windup, 0.9), "%.2f" % a.windup)
			a.windup = 1.2                       # (the checks below are timed to the pace the clips were made at)
		_start("SightLance")
		var ab = _e.get_node("StateMachine/SightLance")
		_check("lance wind-up", absf(_e.winding - 1.2) < 0.05 and _e._anim == "sight", "winding=%.2f anim=%s" % [_e.winding, _e._anim])
		_phase = 1
		return false
	if _phase == 0:
		return false
	if not is_instance_valid(_e):
		_check("wisp alive", false, "freed mid-test")
		_done()
		return false
	_t += delta
	var lance = _e.get_node("StateMachine/SightLance")
	match _phase:
		1:   # the lance: stand in it
			if not _flag and _t > 0.95:
				_flag = true
				_check("lance lock", lance._locked and is_instance_valid(lance._line), "locked=%s" % lance._locked)
			if not _flag2 and _t > 1.3:
				_flag2 = true
				_check("lance sweeps", lance._fired and _hp0 - _p.health_component.health < 0.5 and _e.strike_in > 0.2,
						"fired=%s took %.1f strike_in=%.2f" % [lance._fired, _hp0 - _p.health_component.health, _e.strike_in])
			if _t > 2.8:
				_check("lance hit", _hp0 - _p.health_component.health > 0.5, "took %.1f" % (_hp0 - _p.health_component.health))
				_phase = 2
				_t = 0.0
		2:
			if _t > 1.0:
				_start("SightLance")
				_phase = 3
		3:   # dash through it just before it fires
			if not _flag and lance._fired and _e.strike_in < 0.12:
				_flag = true
				_tap("sprint")
			if not _flag2 and lance._fired:
				_flag2 = true
			if _t > 2.8:
				_check("lance dash", _hp0 - _p.health_component.health < 0.5 and _m._counter_kind == "dash",
						"took %.1f counter=%s" % [_hp0 - _p.health_component.health, _m._counter_kind])
				_phase = 4
				_t = 0.0
		4:
			if _t > 1.2:
				_start("RingSaw")
				_phase = 5
		5:   # the ring: thrown at the end of the wind-up; jump it going out
			_look_at_wisp()
			if _ring == null and _t > 1.25:
				var rings := get_nodes_in_group("EnemyShot").filter(func(r): return is_instance_valid(r) and r.has_method("recall"))
				_ring = rings[0] if rings.size() else null
				var shown: bool = _e.model.part("Ring0").visible
				_check("ring thrown", _ring != null and not shown and _e.get_node("StateMachine/RingSaw").committed,
						"ring=%s model ring shown=%s" % [_ring, shown])
				if _ring == null:
					_done()
					return false
			if _ring != null and is_instance_valid(_ring) and not _flag and _ring._phase == 0 \
					and _ring.eta(_p) < 0.3:
				_flag = true
				_tap("jump")
			if _flag and not _flag2 and is_instance_valid(_ring) and _ring._passed:
				_flag2 = true
				_check("ring jump", _hp0 - _p.health_component.health < 0.5 and _m._counter_kind == "jump",
						"took %.1f counter=%s" % [_hp0 - _p.health_component.health, _m._counter_kind])
				_hp0 = _p.health_component.health
				_p.health_component.clear_invuln()
			if _flag2 and (not is_instance_valid(_ring) or _ring._phase == 3):
				_check("ring return", _hp0 - _p.health_component.health > 0.5, "took %.1f on its way back" % (_hp0 - _p.health_component.health))
				_phase = 6
				_t = 0.0
			elif _t > 8.0:
				_check("ring jump", false, "timed out (flag %s passed %s)" % [_flag, _ring._passed if is_instance_valid(_ring) else "gone"])
				_done()
		6:
			if not is_instance_valid(_ring) or _t > 4.0:
				_check("ring docks", not is_instance_valid(_ring) and _e.model.part("Ring0").visible and _e.state_machine.current_state.name == "EnemyKite",
						"ring out=%s shown=%s state=%s" % [is_instance_valid(_ring), _e.model.part("Ring0").visible, _e.state_machine.current_state.name])
				_ring = null
				_phase = 7
				_t = 0.0
		7:
			if _t > 1.0:
				_start("ShardVolley")
				_shots = 0
				_phase = 8
		8:   # the volley, standing
			_look_at_wisp()
			var ab = _e.get_node("StateMachine/ShardVolley")
			if not _flag and _t > 1.25:
				_flag = true
				_check("volley shots (first)", ab._shot == 1 and _e.model.part("Shard0").scale.x < 0.1 and _e.model.part("Shard1").scale.x > 0.9,
						"shot %d, shard0 %.2f shard1 %.2f" % [ab._shot, _e.model.part("Shard0").scale.x, _e.model.part("Shard1").scale.x])
			if not _flag2 and _t > 2.1:
				_flag2 = true
				_check("volley shots (all)", ab._shot == 3, "shot %d" % ab._shot)
			if _t > 2.42 and _t - delta <= 2.42:
				var bad := 0
				var copies := 0
				for b in get_nodes_in_group("EnemyShot"):
					for mi in b.find_children("*", "MeshInstance3D", true, false):
						copies += 1
						if String(mi.name).begins_with("EnemyLookExposed"):
							bad += 1
				_check("shard copy", _e.exposed() and copies > 0 and bad == 0, "exposed=%s meshes=%d lit red=%d" % [_e.exposed(), copies, bad])
			if _t > 2.7 and _t - delta <= 2.7:
				_check("volley hit", _hp0 - _p.health_component.health > 0.5, "took %.1f" % (_hp0 - _p.health_component.health))
				_check("volley open", _e.exposed() and _e._anim == "open", "exposed=%s anim=%s" % [_e.exposed(), _e._anim])
			if _t > 5.5:
				var full := true
				for nm in ["Shard0", "Shard1", "Shard2"]:
					full = full and _e.model.part(nm).scale.x > 0.99
				_check("volley regrow", full and _e.state_machine.current_state.name != "ShardVolley", "state=%s" % _e.state_machine.current_state.name)
				_phase = 9
				_t = 0.0
		9:
			if _t > 0.5:
				_start("ShardVolley")
				Input.action_press("slide")
				_phase = 10
		10:  # the volley, crouched
			_look_at_wisp()
			if _t > 2.6:
				Input.action_release("slide")
				_check("volley crouch", _hp0 - _p.health_component.health < 0.5, "took %.1f" % (_hp0 - _p.health_component.health))
				_phase = 11
				_t = 0.0
		11:
			if _t > 3.5:
				_start("EnemyKite")
				_e.global_position = _p.global_position + (_e.global_position - _p.global_position).normalized() * 2.0
				_e.global_position.y = _p.global_position.y + 0.3
				_p.global_position += Vector3.UP * 1.2       # in the air
				_p.velocity = Vector3.ZERO
				_phase = 30
		30:  # (a physics step later, the player knows it's off the floor)
			_p.deal_melee_hit(_e)
			_check("grounded (knocked)", _e.state_machine.current_state.name == "Grounded" and not _e.flying,
					"state=%s flying=%s air=%s" % [_e.state_machine.current_state.name, _e.flying, not _p.is_on_floor()])
			_phase = 12
			_t = 0.0
		12:
			if not _flag and _t > 1.2:
				_flag = true
				_check("grounded (on the floor)", _e.is_on_floor() and _e._anim == "grounded", "on floor=%s anim=%s" % [_e.is_on_floor(), _e._anim])
			if _t > 2.8:
				_check("grounded (rises)", _e.flying and _e.state_machine.current_state.name != "Grounded", "state=%s" % _e.state_machine.current_state.name)
				_phase = 13
				_t = 0.0
		13:
			if _t > 3.5:
				_start("RingSaw")
				_phase = 14
		14:  # knocked down while the ring is out
			if not _flag and _t > 1.4:
				_flag = true
				var rings := get_nodes_in_group("EnemyShot").filter(func(r): return is_instance_valid(r) and r.has_method("recall"))
				_ring = rings[0] if rings.size() else null
				_p.global_position += Vector3.UP * 1.2
			if _flag and not _flag2 and _t > 1.45:
				_flag2 = true
				_p.deal_melee_hit(_e)
				_hp0 = _p.health_component.health
				_check("grounded ring (knocked)", _e.state_machine.current_state.name == "Grounded", "state=%s" % _e.state_machine.current_state.name)
			if _flag2 and _t > 4.5:
				_check("grounded ring", not is_instance_valid(_ring) and _e.model.part("Ring0").visible and _hp0 - _p.health_component.health < 0.5,
						"ring out=%s shown=%s took %.1f" % [is_instance_valid(_ring), _e.model.part("Ring0").visible, _hp0 - _p.health_component.health])
				_phase = 15
				_t = 0.0
		15:
			if _t > 1.0:
				_start("Traverse")
				_phase = 16
		16:  # the blink
			var ab = _e.get_node("StateMachine/Traverse")
			if not _flag and _t > 0.55:
				_flag = true
				_glint_at = ab._to
				_check("blink (gone)", not _e.model.visible and _e.collision_layer == 0 and is_instance_valid(ab._glint),
						"model shown=%s layer=%d glint=%s" % [_e.model.visible, _e.collision_layer, is_instance_valid(ab._glint)])
			if _t > 1.4:
				var d: float = Vector2(_e.global_position.x - _p.global_position.x, _e.global_position.z - _p.global_position.z).length()
				_check("blink (back)", _e.model.visible and _e.collision_layer != 0 and _e.global_position.distance_to(_glint_at) < 1.0 and d > 3.0 and d < 6.6,
						"shown=%s layer=%d off glint %.2f m, %.1f m from you" % [_e.model.visible, _e.collision_layer, _e.global_position.distance_to(_glint_at), d])
				_done()
	if _f > 56 + 60 * 60:
		_check("finished", false, "timed out in phase %d" % _phase)
		_done()
	return false
