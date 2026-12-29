extends SceneTree
## The enemy's turn: combo hold, poise, breaking free, and dodge / block counters.
## Usage: godot --headless --path . -s tools/qa/counter_test.gd
##   hold:    three combo holds on an Opalbuster (poise 3) hold it and stop it picking an
##            attack; the fourth breaks it free (can't be held, attacks at once)
##   wind-up: a hold or an ordinary stagger during an attack's wind-up leaves it running; only an
##            interrupting stagger (shield bash, full hatchet charge) cuts it short
##   dodge:   an Opalbuster Slam (dodged by "dash") with a dash 0.2 s before it lands -> no
##            damage, a counter is primed, and the next click fires a timed counter step
##   free hold: a counter's hit holds an enemy that just broke free and refills its poise
##   wait:    an off-beat dash late in a step's recovery, with an attack about to land, doesn't end
##            the combo; dodging it counters into the next chain step
##   shot:    a bolt flying into you right after a dash passes through (no damage, counter)
##   breaker: an attack flagged as a breaker ends the string when it lands
##   wrong move: the same Slam with a jump instead -> you take the hit, no counter
##   cancel:  getting hit right after priming a counter (here: a perfect block) cancels it
##   fight:   a bot clicks on the beat against a real Opalbuster for 8 s (no god mode) and
##            reports the damage taken, how often the enemy started an attack, and broke free
## Prints one PASS/FAIL line per check.
var _f := 0
var _game = null
var _p = null
var _m = null
var _e = null
var _results: Array = []
var _fight_t := 0.0
var _dmg0 := 0.0
var _attacks := 0
var _breaks := 0
var _was_winding := false
var _was_cd := false
var _pressed := false
var _release := ""
var _wait_ret := true
var _shot_f := -1000
var _bolt = null


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


func _spawn(kind: String) -> void:
	for n in get_nodes_in_group("Enemy"):
		n.remove_from_group("Enemy")
		n.queue_free()
	get_first_node_in_group("Dungeon").sandbox_spawn(kind, [])


## Turns the player to where there is room to dash right and for an enemy in front: the sandbox puts you down at a random spot,
## and with a wall at your shoulder the dash stops against it, still under the Slam (about 1 run in 8 failed on that).
func _face_open() -> void:
	var head := _p.get_node("Head") as Node3D
	var best := -1.0
	var yaw := head.global_rotation.y
	for i in 16:
		var b := Basis(Vector3.UP, TAU * i / 16.0)
		var room := 0.0
		while room < 3.0 and not _p.test_move(_p.global_transform.translated(Vector3.UP * 0.05), b.x * (room + 0.25)):
			room += 0.25
		if _p.test_move(_p.global_transform.translated(Vector3.UP * 0.05), -b.z * 2.0):
			room *= 0.5
		if room > best:
			best = room
			yaw = TAU * i / 16.0
	head.global_rotation.y = yaw


## The enemy spawned last, placed 1.6 m in front of the player.
func _grab() -> Node:
	var e = get_first_node_in_group("Enemy")
	if e == null:
		return null
	var head := _p.get_node("Head") as Node3D
	var fwd := -head.global_transform.basis.z
	fwd.y = 0.0
	e.global_position = _p.global_position + fwd.normalized() * 1.6 + Vector3.DOWN * 0.95
	return e


func _physics_process(delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_game.player_class = "guardian"
		_game.enemy_holds = true                 # (its hold checks are about the rules before Dec 28 2026; fight_pace_test has today's)
		_game.start_sandbox()
		return false
	if _f < 50:
		return false
	if _f == 50:
		_p = get_first_node_in_group("Player")
		_m = _p.melee
		_game.god = true
		_spawn("opalbuster")
		return false
	if _f == 55:
		_e = _grab()
		return false
	if _f == 60:
		# hold: poise 3 -> three holds, then it breaks free (the Opalbuster's own poise is 4: set 3 here)
		_e.poise = 3.0
		var held := [_e.beat_hold(1.0, 1.0), _e.beat_hold(1.0, 1.0), _e.beat_hold(1.0, 1.0)]
		_e.attack_timer = 0.0
		var picks_while_held: String = _e.pick_ability()
		var fourth: bool = _e.beat_hold(1.0, 1.0)
		_check("hold", held == [true, true, true] and picks_while_held == "" and not fourth \
				and not _e.is_held() and _e.attack_timer <= _e.BREAK_SHRUG and not _e.beat_hold(1.0, 1.0),   # (attacks right after its shrug)
				"held=%s pick_while_held='%s' fourth_held=%s" % [held, picks_while_held, fourth])
		_spawn("opalbuster")
		return false
	if _f == 65:
		_e = _grab()
		return false
	if _f == 70:
		# wind-up: start an attack, hold it halfway through the wind-up
		_e.attack_timer = 0.0
		var ab: String = ""
		for i in 20:
			ab = _e.pick_ability(["Slam", "Throw"] as Array[String])   # (the Rampage and Wrecker are committed)
			if ab != "":
				break
		if ab != "":
			_e.state_machine.transition_to(ab)
		return false
	if _f == 80:
		var winding: bool = _e.strike_in < 50.0
		var st = _e.state_machine.current_state
		_e.beat_hold(1.0, 1.0)
		var after_hold: bool = _e.state_machine.current_state == st and _e.strike_in < 50.0
		_e.stagger(0.8)
		var after_stagger: bool = _e.state_machine.current_state == st and _e.strike_in < 50.0 and not _e.is_stunned()
		_e.stagger(1.0, true)
		var cut: bool = _e.state_machine.current_state != st and _e.strike_in > 50.0
		_check("wind-up", winding and after_hold and after_stagger and cut,
				"was_winding=%s hold_keeps=%s stagger_keeps=%s interrupt_cuts=%s" % [winding, after_hold, after_stagger, cut])
		_e._hard_stun = 0.0
		_e._stun = 0.0
		_e._stun_resist = 0.0
		return false
	if _f == 90:
		# dodge: real Slam (wind-up 0.5 s), dash 0.2 s before it lands
		_face_open()
		_game.god = false
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		_p.health_component.clear_invuln()
		_m.streak = 1
		_e.global_position = _p.global_position + (-(_p.get_node("Head") as Node3D).global_transform.basis.z * Vector3(1, 0, 1)).normalized() * 1.6 + Vector3.DOWN * 0.95
		_e.get_node("StateMachine/Slam").windup = 0.5          # (its own is WIND_QUICK; the frames below expect 0.5)
		_e.state_machine.transition_to("Slam")
		_dmg0 = _p.health_component.health
		return false
	if _f == 108:                                        # 0.3 s into the 0.5 s wind-up, sideways out of its strip
		Input.action_press("right")
		Input.action_press("sprint")
		_release = "sprint"
		return false
	if _f == 110:
		Input.action_release(_release)
		Input.action_release("right")
		return false
	if _f == 130:
		_check("dodge (dash vs Slam)", _dmg0 - _p.health_component.health < 0.5 and _m._counter_t >= 0.0,
				"damage=%.0f counter_primed=%s" % [_dmg0 - _p.health_component.health, _m._counter_t >= 0.0])
		_m.press()
		return false
	if _f == 131:
		_check("dodge counter", _m._perfect and _m._step_counter,
				"phase=%s perfect=%s ctx=%s streak=%d" % [_m.phase, _m._perfect, _m._ctx, _m.streak])
		_m.cancel()
		return false
	if _f == 200:
		# wrong move: the same Slam, jump instead
		_p.health_component.clear_invuln()
		_e.global_position = _p.global_position + (-(_p.get_node("Head") as Node3D).global_transform.basis.z * Vector3(1, 0, 1)).normalized() * 1.6 + Vector3.DOWN * 0.95
		_e.attack_timer = 0.0
		_e.get_node("StateMachine/Slam")._cd = 0.0
		_e.get_node("StateMachine/Slam").windup = 0.5          # (its own is WIND_QUICK; the frames below expect 0.5)
		_e.state_machine.transition_to("Slam")
		_dmg0 = _p.health_component.health
		return false
	if _f == 218:
		Input.action_press("jump")
		_release = "jump"
		return false
	if _f == 220:
		Input.action_release(_release)
		return false
	if _f == 240:
		# the jump still primes a plain opener (untimed), but no counter
		_check("wrong move (jump vs Slam)", _dmg0 - _p.health_component.health > 0.5 and (not _m.armed or _m._opener),
				"damage=%.0f armed=%s opener=%s" % [_dmg0 - _p.health_component.health, _m.armed, _m._opener])
		_game.god = true
		return false
	if _f == 260:
		# cancel: prime a counter (a perfect block), then get hit
		_m.perfect_block()
		var primed: bool = _m.armed
		_m.player_hit()
		_check("counter cancelled by a hit", primed and not _m.armed, "primed=%s armed_after=%s" % [primed, _m.armed])
		return false
	if _f == 262:
		# free hold: break it free, then a counter's hit still holds it, with full poise again
		_spawn("opalbuster")
		return false
	if _f == 266:
		_e = _grab()
		for i in int(_e._poise_max()) + 1:              # one more hold than its poise: it breaks free
			_e.beat_hold(1.0, 1.0)
		var cd: bool = _e._hold_cd > 0.0
		var free: bool = _e.beat_hold(1.0, 1.0, true)
		var after: bool = _e.beat_hold(1.0, 1.0)
		_check("free hold", cd and free and after and _e._poise > 0.9, "broke_free=%s free=%s next=%s poise=%.1f" % [cd, free, after, _e._poise])
		_m.cancel()
		_m.press()
		return false
	if _f == 400 and _wait_ret:
		_wait_ret = false
		_check("dodge wait keeps the string", false, "never reached the recovery")
		_shot_f = _f + 5
	if _f > 266 and _f < 400 and _wait_ret:
		if _m.phase == "ret":
			_wait_ret = false
			var step: int = _m.step_i
			_e.strike_in = 0.3                       # an attack lands in 0.3 s
			_m.movement("dash")
			var kept: bool = _m.phase != ""
			var dodged: bool = _m.try_dodge(["dash"])
			_check("dodge wait keeps the string", kept and dodged and _m.armed and _m._armed_step == step + 1 and _m._counter_pending,
					"kept=%s dodged=%s armed=%s armed_step=%d step=%d" % [kept, dodged, _m.armed, _m._armed_step, step])
			_m.cancel()
			_e.strike_in = 99.0
			_shot_f = _f + 5
		return false
	if _f == _shot_f:
		# shot: a bolt fired at you from 3 m, dash just before it arrives
		_game.god = false
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		_p.health_component.clear_invuln()
		_dmg0 = _p.health_component.health
		_e.global_position += Vector3(0, -50, 0)       # out of the way
		var b = load("res://scenes/enemies/projectiles/sand_bolt.tscn").instantiate()
		_p.get_parent().add_child(b)
		var fwd := -(_p.get_node("Head") as Node3D).global_transform.basis.z
		b.global_position = _p.global_position + fwd * 2.5
		b.launch(-fwd * 9.0, 10.0, null)
		_m.movement("dash")                            # as the dash key would (no i-frames: only the dodge saves you)
		_bolt = b
		return false
	if _f == _shot_f + 30:
		_check("shot dodged through", _dmg0 - _p.health_component.health < 0.5 and _m._counter_t >= 0.0,
				"damage=%.0f counter=%s bolt_flying=%s" % [_dmg0 - _p.health_component.health, _m._counter_t >= 0.0, is_instance_valid(_bolt) and not _bolt._done])
		if is_instance_valid(_bolt):
			_bolt.queue_free()
		_m.cancel()
		# breaker: floor 3 ends the string, floor 1 doesn't
		_e = _grab()
		var slam = _e.get_node("StateMachine/Slam")
		slam.breaker = true
		_game.combo_timer = false                    # (with the timer any hit ends it: combo_timer_test.gd)
		var res := []
		for brk in [false, true]:
			slam.breaker = brk
			_m.streak = 4
			_e.state_machine.transition_to("Slam")
			_p.health_component.clear_invuln()
			_m._last_move = ""
			_e.hit_player(1.0)
			res.append(_m.streak)
		_game.combo_timer = true
		slam.breaker = false
		_check("breaker", res == [4, 0], "streak after a plain / breaker hit = %s" % [res])
		_game.god = true
		return false
	if _f == _shot_f + 40:
		# fight: real Opalbuster, no god mode, timed clicks
		_game.god = false
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		_dmg0 = _p.health_component.health
		_spawn("opalbuster")
		return false
	if _f == _shot_f + 45:
		_e = _grab()
		_e.health_component.MaxHealth = 1.0e7
		_e.health_component.heal(1.0e7)
		_fight_t = 0.0
		return false
	if _f > _shot_f + 45 and _shot_f > 0:
		_fight_t += delta
		var head := _p.get_node("Head") as Node3D
		var fwd := -head.global_transform.basis.z
		fwd.y = 0.0
		var spot: Vector3 = _p.global_position + fwd.normalized() * 1.6
		if Vector2(_e.global_position.x - spot.x, _e.global_position.z - spot.z).length() > 0.5:
			_e.global_position = Vector3(spot.x, _e.global_position.y, spot.z)   # keep it in reach
		var winding: bool = _e.strike_in < 50.0
		if winding and not _was_winding:
			_attacks += 1
		_was_winding = winding
		var cd: bool = _e._hold_cd > 0.0
		if cd and not _was_cd:
			_breaks += 1
		_was_cd = cd
		if _m.phase == "":
			_m.press()
			_pressed = true
		elif _m.phase == "wind":
			_pressed = false
		elif _m._contact_known and not _pressed and _m.beat_in() <= -0.05:
			_m.press()
			_pressed = true
		if _fight_t >= 8.0:
			print("FIGHT  8 s timed clicks vs Opalbuster: damage taken %.0f, enemy started %d attacks, broke free %d times, combo streak now %d" % [
					_dmg0 - _p.health_component.health, _attacks, _breaks, _m.streak])
			for r in _results:
				print("COUNTER " + r)
			quit(0)
	return false
