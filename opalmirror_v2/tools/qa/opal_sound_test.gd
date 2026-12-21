extends SceneTree
## The Opalbuster's body and voice sounds (Dec 21 2026, make_opal_sfx.py; Drayton: the old sounds made it cartoonish).
## Usage: xvfb-run -a godot --path . -s tools/qa/opal_sound_test.gd
##   walk:   chasing you on its knuckle-walk, its feet (opal_step) and fists (opal_knuckle) sound in turn, each about
##           twice a cycle, and none of them dips the music (they aren't cues)
##   growl:  now and then while it hunts you (opal_growl)
##   hurt:   a hit plays its own voice (opal_hurt), not enemy_hurt, and not again within HURT_GAP
##   throw:  the Crystal Toss has a wind-up cue now (opal_throw_cue on its cue player)
##   death:  opal_death, not enemy_death
## Prints one PASS/FAIL line per check.
var _f := 0
var _game = null
var _p = null
var _e = null
var _heard: Array = []
var _results: Array = []


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_game.player_class = "guardian"
		_game.start_sandbox()
	if _f == 50:
		_main()
	return false


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _count(name: String) -> int:
	return _heard.count(name)


func _main() -> void:
	_p = get_first_node_in_group("Player")
	_game.god = true
	for n in get_nodes_in_group("Enemy"):
		n.remove_from_group("Enemy")
		n.queue_free()
	get_first_node_in_group("Dungeon").sandbox_spawn("opalbuster", [])
	await _frames(6)
	_e = get_first_node_in_group("Enemy")
	_p.set_physics_process(false)
	# a bare floor far below the level, so it walks straight at you
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	cs.shape = box
	b.add_child(cs)
	_e.get_parent().add_child(b)
	b.global_position = Vector3(0.0, -100.5, 0.0)
	_p.global_position = Vector3(0.0, -99.0, 0.0)
	_e.global_position = Vector3(0.0, -100.0, 14.0)
	var sfx = root.get_node("Sfx")
	sfx.played.connect(func(n): _heard.append(n))

	# walk: 3 s of chasing, no attacks
	_e.state_machine.transition_to("EnemyChase")
	_e._growl_t = 99.0
	var cyc := 0.0
	for i in 180:
		_e.attack_timer = 5.0
		await physics_frame
		if _e.model and _e.model.ap and String(_e.model.ap.current_animation) == "walk":
			cyc += (1.0 / 60.0) * _e.model.ap.speed_scale / _e.model.ap.current_animation_length
		if _p.global_position.distance_to(_e.global_position) < 5.0:
			_e.global_position = Vector3(0.0, -100.0, 14.0)
	var steps := _count("opal_step")
	var knuckles := _count("opal_knuckle")
	_check("walk: feet and fists sound in turn", cyc > 1.0 and absf(steps - 2.0 * cyc) <= 2.5 and absf(knuckles - 2.0 * cyc) <= 2.5,
			"cycles %.1f steps %d knuckles %d" % [cyc, steps, knuckles])
	_check("walk: footfalls aren't cues", not sfx._enemy_cue("opal_step") and not sfx._enemy_cue("opal_knuckle")
			and not sfx._enemy_cue("opal_growl") and sfx._enemy_cue("opal_crash"))

	# growl
	_e._growl_t = 0.0
	_e.state_machine.transition_to("EnemyChase")
	await _frames(3)
	_check("growl while it hunts you", _count("opal_growl") == 1, "growls %d" % _count("opal_growl"))

	# hurt
	_heard.clear()
	_e.health_component.MaxHealth = 1.0e4
	_e.health_component.heal(1.0e4)
	_e.take_hit(Attack.new(5.0, _p, 0.0))
	_e.take_hit(Attack.new(5.0, _p, 0.0))
	await _frames(2)
	var first := _count("opal_hurt")
	await _frames(int(_e.HURT_GAP * 60.0) + 4)
	_e.take_hit(Attack.new(5.0, _p, 0.0))
	await _frames(2)
	_check("hurt: its own voice, not twice within HURT_GAP", first == 1 and _count("opal_hurt") == 2 and _count("enemy_hurt") == 0,
			"first %d total %d generic %d" % [first, _count("opal_hurt"), _count("enemy_hurt")])

	# throw cue
	var th = _e.state_machine.get_node("Throw")
	_e.global_position = _p.global_position + Vector3(0.0, -1.0, 8.0)
	_e.state_machine.transition_to("Throw")
	await _frames(3)
	var cp = th._cue_player
	_check("throw: a wind-up cue", cp != null and cp.playing and String(cp.stream.resource_path).ends_with("opal_throw_cue.wav"),
			"%s" % (cp.stream.resource_path if cp and cp.stream else "none"))

	# death
	_heard.clear()
	_e.take_hit(Attack.new(1.0e5, _p, 0.0))
	await _frames(3)
	_check("death: its own death cry", _count("opal_death") == 1 and _count("enemy_death") == 0,
			"%s" % [_heard])
	for r in _results:
		print("OPALSND ", r)
	quit()
