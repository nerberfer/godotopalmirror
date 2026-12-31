extends SceneTree
## Toad Leaper rework (Drayton, Dec 13 2026) and the two systems it needs.
## Usage: godot --headless --path . -s tools/qa/toad_test.gd
##   setup:     wind-ups, dodges, poise 3, a hidden throat weak spot
##   committed: a combo hold doesn't cut the tongue's wind-up; it does cut the swipe's
##   tongue:    a sideways lash level with your eyes: standing you're hit and pulled, a sidestep or a jump
##              doesn't clear it, sliding (crouched) under it is a counter
##   chain:     after the tongue it can go straight into a committed hop; without it the throat opens
##   swipe:     a marker from the start; a step back doesn't clear it; jumping it counters, then
##              it skips back; dashing out of the marker is an evade
##   hop:       its aim follows you until it jumps; walking away clears the first hop (no steering);
##              the quick pounce that follows turns with you, so walking away from that doesn't
##   chained:   a second dodge while a counter is ready restarts its window and adds a link
## Prints one PASS/FAIL line per check.
var _f := 0
var _game = null
var _p = null
var _m = null
var _e = null
var _results: Array = []
var _hop_t := 0
var _hp := 0.0
var _stepped := false
var _hop_done := false
var _hop1 := false
var _pounced := false
var _heard: Dictionary = {}


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


func _fwd() -> Vector3:
	var f := -(_p.get_node("Head") as Node3D).global_transform.basis.z
	f.y = 0.0
	return f.normalized()


func _place(dist: float) -> void:
	_e.global_position = _p.global_position + _fwd() * dist + Vector3.DOWN * 1.0
	_e.velocity = Vector3.ZERO


func _state() -> String:
	return String(_e.state_machine.current_state.name) if _e.state_machine.current_state else ""


## Run the tongue's wind-up (unless it has fired already) and its whole lash.
func _lash(tongue, wind := true) -> void:
	if wind:
		tongue.process(1.1)                          # wind-up over: it locks
		tongue.process(0.3)                          # and fires (toad_tongue sounds here)
	for i in 60:
		if tongue._phase != tongue.Phase.WHIP:
			break
		tongue.process(0.02)


func _reset() -> void:
	_m.cancel()
	_m._last_move = ""
	_m._counter_kind = ""
	_m._counter_pending = false
	_p.health_component.clear_invuln()
	_p.velocity = Vector3.ZERO


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	var sfx := root.get_node_or_null("Sfx")
	if sfx != null and not sfx.played.is_connected(_on_sound):
		sfx.played.connect(_on_sound)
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
		_game.god = false
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
		get_first_node_in_group("Dungeon").sandbox_spawn("toad", [])
		var ground := StaticBody3D.new()             # its own flat floor: the sandbox's random walls and ledges blocked hits
		var box := CollisionShape3D.new()
		box.shape = BoxShape3D.new()
		box.shape.size = Vector3(80, 1, 80)
		ground.add_child(box)
		root.add_child(ground)
		ground.global_position = _p.global_position + Vector3.UP * 60.0
		_p.global_position = ground.global_position + Vector3.UP * 1.52
		return false
	if _f == 56:
		_e = get_first_node_in_group("Enemy")
		_p.set_physics_process(false)
		_e.health_component.MaxHealth = 1.0e4
		_e.health_component.heal(1.0e4)
		_place(4.0)
		var sm = _e.state_machine
		var tongue = sm.get_node("Tongue")
		var hop = sm.get_node("Hop")
		var swipe = sm.get_node("Swipe")
		_check("setup", is_equal_approx(tongue.windup, 1.2) and tongue.committed and tongue.dodged_by == ["slide"]
				and is_equal_approx(hop.windup, 1.2) and hop.dodged_by == ["jump", "dash"] and not hop.committed
				and is_equal_approx(swipe.windup, 1.2) and swipe.dodged_by == ["jump"]
				and is_equal_approx(_e.poise, 3.0) and not _e.exposed(),
				"tongue %.1f %s, hop %.1f %s, swipe %.1f %s, poise %.1f" % [tongue.windup, tongue.dodged_by, hop.windup,
				hop.dodged_by, swipe.windup, swipe.dodged_by, _e.poise])
		sm.transition_to("Tongue")
		return false
	if _f == 70:                                     # mid wind-up
		var held: bool = _e.beat_hold(1.0, 1.0)
		_check("a hold doesn't cut the committed tongue", held and _state() == "Tongue" and _e.strike_in < 50.0,
				"held %s state %s strike_in %.2f" % [held, _state(), _e.strike_in])
		_e._hold_t = 0.0
		_e.state_machine.transition_to("Swipe")
		return false
	if _f == 80:
		_e.beat_hold(1.0, 1.0)
		var kept: bool = _state() == "Swipe"
		_e.stagger(1.0, true)
		_check("a hold no longer cuts the swipe, a bash does", kept and _state() != "Swipe", "kept %s state %s" % [kept, _state()])
		_e._hard_stun = 0.0
		_e._stun = 0.0
		_e._stun_resist = 0.0
		_e._hold_t = 0.0
		_e._hold_cd = 0.0
		return false
	if _f == 90:
		# the tongue lashes across at head height: standing, you're caught and pulled
		_reset()
		_place(4.0)
		_e.state_machine.transition_to("Tongue")
		var tongue = _e.state_machine.get_node("Tongue")
		var hp0: float = _p.health_component.health
		_lash(tongue)
		_check("standing in the tongue's lash: hit and pulled", _p.health_component.health < hp0 and _p.velocity.length() > 3.0,
				"damage %.1f pull %.1f len %.1f" % [hp0 - _p.health_component.health, _p.velocity.length(), tongue._len])
		# a step to the side after it locks doesn't clear a sweep
		_reset()
		_place(4.0)
		tongue.exit()
		tongue.enter()
		hp0 = _p.health_component.health
		tongue.process(1.1)
		tongue.process(0.3)
		var side: Vector3 = _fwd().cross(Vector3.UP).normalized()
		_p.global_position += side * 2.4
		_lash(tongue, false)
		_check("a sidestep doesn't clear the lash", _p.health_component.health < hp0,
				"damage %.1f" % (hp0 - _p.health_component.health))
		_p.global_position -= side * 2.4
		# crouched (slid) under it, the slide just before: a counter, no damage
		_reset()
		_place(4.0)
		tongue.exit()
		tongue.enter()
		tongue.process(1.1)
		tongue.process(0.3)
		_p._set_low(true)
		_m.movement("slide")
		hp0 = _p.health_component.health
		_lash(tongue, false)
		_check("sliding under the tongue: a counter", _p.health_component.health == hp0 and _m._counter_kind == "slide" and _m.armed,
				"damage %.1f counter '%s'" % [hp0 - _p.health_component.health, _m._counter_kind])
		_p._set_low(false)
		# it is level with your eyes: a jump doesn't clear it (feet 1.1 m up), nor does a floor 0.6 m lower
		for case in [["a jump doesn't clear the tongue", 1.1], ["a lower floor doesn't clear the tongue", 0.0]]:
			_reset()
			_place(4.0)
			tongue.exit()
			tongue.enter()
			tongue.process(1.1)
			tongue.process(0.3)
			_p.global_position.y += case[1]
			if case[1] == 0.0:
				_e.global_position.y += 0.6
				tongue.origin_height = tongue.HEIGHT - 0.6     # what _track sets when you stand 0.6 m under it
			hp0 = _p.health_component.health
			_lash(tongue, false)
			_check(case[0], _p.health_component.health < hp0, "damage %.1f" % (hp0 - _p.health_component.health))
			_p.global_position.y -= case[1]
		# chained into the hop
		_reset()
		tongue.chain_chance = 1.0
		tongue.finish()
		var hop = _e.state_machine.get_node("Hop")
		_check("the tongue can chain into a committed hop", _state() == "Hop" and hop.committed and hop.chained,
				"state %s committed %s (arc clear %s)" % [_state(), hop.committed, hop._arc_clear()])
		_e.beat_hold(1.0, 1.0)
		_check("a hold doesn't cut the chained hop", _state() == "Hop", "state %s" % _state())
		_e._hold_t = 0.0
		_e._hold_cd = 0.0
		return false
	if _f == 100:
		# without the hop: the attack is over, and it isn't Exposed
		_e.state_machine.transition_to("EnemyChase")
		_e.close_weak()
		_e.state_machine.transition_to("Tongue")
		var tongue = _e.state_machine.get_node("Tongue")
		tongue.chain_chance = 0.0
		tongue.finish()
		_check("without the hop it is over, not Exposed", not _e.exposed() and _state() != "Hop", "exposed %s state %s" % [_e.exposed(), _state()])
		_e.close_weak()
		_swipe_cases()
		_reset()
		_place(5.0)
		_e.state_machine.transition_to("Hop")
		_hop_t = _f
		_hp = _p.health_component.health
		return false
	if _hop_t > 0 and _f == _hop_t + 6:
		var hop = _e.state_machine.get_node("Hop")
		var r0: Vector3 = hop._target
		_p.global_position += _side() * 2.0
		hop.process(0.0)
		var moved: float = hop._target.distance_to(r0)
		_check("the hop's aim follows you during the wind-up (no rune drawn)", moved > 1.5 and hop.get("_rune") == null, "moved %.2f" % moved)
		return false
	if _hop_t > 0 and _f > _hop_t + 6 and not _stepped:
		var hop = _e.state_machine.get_node("Hop")
		if hop._phase == hop.Phase.AIR and hop._air_t > 0.1:
			_stepped = true
			_p.global_position += _side() * 2.5          # walk away once it's in the air
		return false
	if _stepped and not _hop_done:
		var hop = _e.state_machine.get_node("Hop")
		if not _hop1 and hop._phase == hop.Phase.LAND and hop._stage == 1:
			_hop1 = true
			_check("walking away from the first hop clears it (it doesn't steer)", _p.health_component.health == _hp and hop._again,
					"damage %.1f, toad %.2f m from you" % [_hp - _p.health_component.health, _e.distance_to_player()])
			return false
		if not _pounced and hop._phase == hop.Phase.AIR and hop._stage == 2 and hop._air_t > 0.1:
			_pounced = true
			_p.global_position += _side() * 2.5          # walk away from the pounce too
			return false
		if _hop1 and (_state() != "Hop" or (hop._phase == hop.Phase.LAND and hop._stage == 2)):
			_hop_done = true
			_check("the pounce that follows turns with you: walking away doesn't save you", _pounced and _p.health_component.health < _hp,
					"damage %.1f, toad %.2f m from you" % [_hp - _p.health_component.health, _e.distance_to_player()])
			_chain_cases()
			_done()
			return true
		return false
	if _f > 600:
		_check("finished", false)
		_done()
		return true
	return false


func _side() -> Vector3:
	return _fwd().cross(Vector3.UP).normalized()


func _move(kind: String) -> void:
	if kind == "dash":
		_p._dash_ago = 0.05
		_p.health_component.grant_dash_invuln(0.15)
	if kind == "slide":
		_p._set_low(true)
	_m.movement(kind)


## The swipe, driven by hand: the marker shows from the start; a step back can't clear it; jumping
## the edge is a counter (and it skips back); a dash out of the marker is a physical evade.
func _swipe_cases() -> void:
	var swipe = _e.state_machine.get_node("Swipe")
	for mode in ["stand", "step back", "jump", "dash out"]:
		_reset()
		_p._set_low(false)
		_place(1.5)
		_e._knock = Vector3.ZERO
		var hp0: float = _p.health_component.health
		_e.state_machine.transition_to("Swipe")
		swipe.process(0.3)
		if mode == "stand":
			_check("the swipe's marker shows during the wind-up", is_instance_valid(swipe._arc) and not swipe._locked)
		swipe.process(0.56)
		if mode == "step back":
			_p.global_position -= _fwd() * 6.2 * 0.35          # running straight back until it swings
		elif mode == "jump":
			_move("jump")
			_p.global_position.y += 0.7
		elif mode == "dash out":
			_move("dash")
			_p.global_position -= _fwd() * 3.5
		for k in 14:
			if _state() == "Swipe":
				swipe.process(0.1)
		var hit: bool = _p.health_component.health < hp0
		var want: String = {"jump": "jump", "dash out": "dash"}.get(mode, "")
		_check("swipe " + mode, hit == (want == "") and _m._counter_kind == want,
				"hit %s counter '%s' dist %.2f" % [hit, _m._counter_kind, _e.distance_to_player()])
		if mode == "jump":
			_check("after a dodged swipe it skips back", _e._knock.length() > 10.0, "knock %.1f" % _e._knock.length())
		_e.state_machine.transition_to("EnemyChase")


## Chained dodges: slide, then jump, then the counter.
func _chain_cases() -> void:
	_reset()
	_m._last_move = "slide"
	_m._last_move_ago = 0.0
	_m.try_dodge(["slide"])
	_m._armed_t = 1.0
	_m._last_move = "jump"
	_m._last_move_ago = 0.0
	var dodged: bool = _m.try_dodge(["jump"])
	_check("a second dodge restarts the counter's window", dodged and _m.armed and _m._armed_t == 0.0 and _m._chain_dodges == 1,
			"armed %s t %.2f chain %d" % [_m.armed, _m._armed_t, _m._chain_dodges])
	_m.streak = 2
	_m.press()
	_check("the counter adds a link for each dodge", _m.streak == 5 and _m._chain_dodges == 0,
			"streak %d (2 + timed 1 + two dodges)" % _m.streak)


func _on_sound(sname: String) -> void:
	if sname.begins_with("toad_"):
		_heard[sname] = true


func _done() -> void:
	_check("the tongue cracks as it fires and the first hop sounds as it leaves the ground",
			_heard.has("toad_tongue") and _heard.has("toad_spring"), str(_heard.keys()))
	var failed := false
	for r in _results:
		print("TOAD ", r)
		if String(r).begins_with("FAIL"):
			failed = true
	quit(1 if failed else 0)
