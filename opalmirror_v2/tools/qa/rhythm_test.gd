extends SceneTree
## Each regular enemy's rhythm (Drayton, Dec 31 2026; notes/enemy-design.md, "Rhythms"): the follow-ups come, end, and never follow a
## blow that hurt you; rests are uneven; the Toad stands still first; a clip still reaches its blow as the wind-up ends.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/rhythm_test.gd
var _f := 0
var _bad := 0
var _g: Node
var _p
var _e
const AT := Vector3(0, 60, 0)


func _process(_dt: float) -> bool:
	_f += 1
	if _f == 3:
		_run()
	return false


func _check(what: String, ok: bool, info := "") -> void:
	_bad += 0 if ok else 1
	print("RHYTHM %s %s %s" % ["PASS" if ok else "FAIL", what, info])


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


## A fresh enemy `dist` m in front of you, on a bare floor above the arena, with nothing else about.
func _bring(kind: String, dist: float) -> void:
	for n in get_nodes_in_group("Enemy") + get_nodes_in_group("EnemyShot") + get_nodes_in_group("SporeWeb"):
		n.remove_from_group("Enemy")
		n.queue_free()
	await _ticks(3)
	_e = get_first_node_in_group("Dungeon").ENEMY_SCENES[kind].instantiate()
	_e.position = AT + Vector3(0, 0.1, -dist)
	get_first_node_in_group("Dungeon").entities.add_child(_e)
	_e.attack_timer = 1.0e6
	_e.turns.clear()
	_p.global_position = AT + Vector3(0, 1.0, 0)
	_p.velocity = Vector3.ZERO
	_p.health_component.MaxHealth = 1.0e6
	_p.health_component.health = 1.0e6
	_p.health_component.clear_invuln()
	await _ticks(5)


## The states it goes through from `state`, for `secs` s, and how often it telegraphs a blow. `each` (tick) moves you.
func _watch(state: String, secs: float, each := Callable()) -> Dictionary:
	_e.state_machine.transition_to(state)
	var out := {states = [state], winds = 1, gaps = [], hurt = false}
	var was: float = _e.winding
	var last := 0.0
	var hp: float = _p.health_component.health
	for i in int(secs * 60):
		await physics_frame
		if not is_instance_valid(_e):
			break
		if each.is_valid():
			each.call(i)
		var s := String(_e.state_machine.current_state.name)
		if s != out.states.back():
			out.states.append(s)
		if _e.winding > was + 0.2:
			out.winds += 1
			out.gaps.append(snappedf(i / 60.0 - last, 0.01))
			last = i / 60.0
		was = _e.winding
		out.hurt = out.hurt or _p.health_component.health < hp
	return out


func _run() -> void:
	_g = root.get_node("Game")
	_g.practice_fight("dummy", 1, false, "guardian", "maul")
	await _ticks(40)
	_p = get_first_node_in_group("Player")
	_g.floor_num = 3
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(80, 1, 80)
	body.collision_layer = 1
	body.add_child(shape)
	root.add_child(body)
	body.global_position = AT + Vector3.DOWN * 0.5
	_p.set_physics_process(false)

	# uneven rests
	await _bring("burrower", 6.0)
	var rests: Array = range(300).map(func(_i): return snappedf(_e.next_rest(), 0.01))
	var kinds := {}
	var repeats := 0
	for i in rests.size():
		kinds[rests[i]] = kinds.get(rests[i], 0) + 1
		repeats += 1 if i > 0 and rests[i] == rests[i - 1] and rests[i] != 1.2 else 0
	_check("rests are short, middling and long, no short or long twice running", kinds.size() == 3 and repeats == 0, str(kinds))
	_e.health_component.health = _e.health_component.MaxHealth * 0.4
	rests = range(300).map(func(_i): return _e.next_rest())
	_check("hurt: never long", rests.max() < 1.0, "longest %.2f" % rests.max())

	# Burrower: bite, then a faster one, if the first missed
	for hit in [false, true]:
		await _bring("burrower", 2.0 if hit else 4.2)
		_e.get_node("StateMachine/Bite").twice = 1.0
		var r: Dictionary = await _watch("Bite", 2.0)
		_check("Burrower: %s" % ("a bite that hurts ends there" if hit else "bites twice, the second faster"), r.winds == (1 if hit else 2) and (r.hurt or not hit), str(r))

	# Scarab: dives twice if you got out of the way
	for hit in [false, true]:
		await _bring("scarab", 6.0)
		var dive = _e.get_node("StateMachine/Dive")
		dive.twice = 1.0
		var phases := []
		var r: Dictionary = await _watch("Dive", 6.0, func(_i):
			if phases.is_empty() or phases.back() != dive._phase:
				phases.append(dive._phase)
			if dive._phase == 1 and not hit:
				_p.global_position += _p.global_transform.basis.x * 0.2)
		_check("Scarab: %s" % ("a dive that hurts ends there" if hit else "dives twice, then crashes"), phases == ([0, 1, 2, 3] if hit else [0, 1, 4, 0, 1, 2, 3]) and r.hurt == hit, "%s %s" % [phases, r])

	# Vine Lasher: a third sweep
	for hit in [false, true]:
		await _bring("lasher", 4.0 if hit else 9.0)
		var whip = _e.get_node("StateMachine/Whip")
		whip.thrice = 1.0
		var r: Dictionary = await _watch("Whip", 7.0)
		_check("Vine Lasher: %s" % ("no third sweep once it hurt you" if hit else "a third sweep, then the bite"), whip._third == (not hit) and r.states.size() > 1 and r.hurt == hit, str(r))

	# Spore Puffer: the pod after the web
	await _bring("puffer", 8.0)
	_e.get_node("StateMachine/Web").then_spore = 1.0
	var r: Dictionary = await _watch("Web", 5.0)
	_check("Spore Puffer: a quick pod after the web", r.states.slice(0, 2) == ["Web", "Spore"], str(r))

	# Geodeback: slow stomp, fast roll
	await _bring("geodeback", 5.0)
	_e.get_node("StateMachine/Stomp").then_roll = 1.0
	_p.health_component.god = true
	r = await _watch("Stomp", 6.5)
	_check("Geodeback: rolls after the stomp", r.states.slice(0, 3) == ["Stomp", "ShellSpin", "EnemyChase"], str(r))

	# Opalbuster: a fourth blow, then the reel
	for hit in [false, true]:
		await _bring("opalbuster", 3.0)
		_p.health_component.god = not hit
		_e.get_node("StateMachine/Rampage").fourth = 1.0
		r = await _watch("Rampage", 8.0)
		var want := ["Rampage", "EnemyChase"] if hit else ["Rampage", "Slam", "Rampage", "EnemyChase"]
		_check("Opalbuster: %s" % ("three blows and the reel if one hurt you" if hit else "a fourth blow, then the reel"), r.states.slice(0, want.size()) == want, str(r))
	_p.health_component.god = true

	# Wisp: two attacks right after each other, then a long rest
	await _bring("wisp", 6.0)
	_check("Crystal Wisp: flurries of two, then a long rest", _e.next_rest() < 0.5 and _e.next_rest() > 2.5 and _e.next_rest() < 0.5)

	# Toad: still first
	await _bring("toad", 6.0)
	_e.attack_timer = 0.0
	var stood := 0
	var moved := 0.0
	var at := Vector3.ZERO
	for i in 600:
		await physics_frame
		if _e.still():
			if stood == 6:
				at = _e.global_position
			stood += 1
			moved = maxf(moved, _e.global_position.distance_to(at)) if stood > 6 else 0.0
		elif stood > 0:
			break
	_check("Toad: stands still, then strikes", stood >= 17 and moved < 0.1 and _e.winding > 0.8, "still %.2f s, moved %.2f m, then %s winding %.2f" % [stood / 60.0, moved, _e.state_machine.current_state.name, _e.winding])

	# clips: at the blow, whatever the wind-up
	for c in [["sentry", "Bolt"], ["sentry", "Laser"], ["sentry", "Shockwave"], ["toad", "Swipe"], ["toad", "Tongue"], ["geodeback", "Stomp"], ["geodeback", "Eruption"], ["wisp", "SightLance"], ["wisp", "RingSaw"], ["wisp", "ShardVolley"]]:
		await _bring(c[0], 3.2)
		_e.state_machine.transition_to(c[1])
		await _ticks(1)
		var slowest := 9.0
		var ap: AnimationPlayer = _e.model.ap
		var want := 0.0
		for i in int(_e.state_machine.current_state.windup * 60) - 1:
			await process_frame
			slowest = minf(slowest, ap.speed_scale)
			want = _e.model.strike_at.get(ap.current_animation, 0.0)
			if _e.winding <= 0.02:
				break
		_check("%s %s: its clip is at the blow" % c, absf(ap.current_animation_position - want) < 0.07 and slowest > 0.2, "%s %.2f of %.2f, slowest %.2f" % [ap.current_animation, ap.current_animation_position, want, slowest])

	print("RHYTHM %s" % ("ALL PASS" if _bad == 0 else "FAIL %d" % _bad))
	quit(1 if _bad else 0)
