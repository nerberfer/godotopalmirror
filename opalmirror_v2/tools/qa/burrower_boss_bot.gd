extends SceneTree
## A bot fights the Elder Burrower in the sandbox's boss pit with real inputs: it dodges each attack its own way (slide
## under a high scythe and the bite, jump a low one and the waves, dash or jump off the hunt's leaps), spends each
## counter, and hits on the beat in between. Prints what happens and when: fight length, hits taken, combo.
## BOT_MISS=0.2: it fluffs that share of its dodges. BOT_TIME: s before it gives up (default 150). BOT_SEED.
## BOT_PIT=1: in the first hunt it walks into the quicksand, to be held.
## BOT_HP: the boss's health. BOT_KEEP=1: the player's health is refilled.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/burrower_boss_bot.gd
## A video with sound (skip its first 2 s): xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 960x540 \
##   --fixed-fps 30 --write-movie /tmp/bot.avi -s tools/qa/burrower_boss_bot.gd
const Setup := preload("res://tools/qa/bot_setup.gd")     # BOT_GEAR, BOT_RULES, BOT_COMBO
var _typical := false
var _late := -0.03
var _f := 0
var _t := 0.0
var _game = null
var _p = null
var _e = null
var _held := {}                # action -> s left
var _done := -1                # the blow already answered
var _wave_done := {}
var _say := ""
var _pressed := false
var _step := -1
var _hp := 0.0
var _took := 0
var _best := 0
var _side := 1.0
var _miss := 0.0
var _end := -1.0
var _limit := 150.0
var _ehp := 0.0
var _mired := false
var _dealt := {}


func _env(n: String, def: float) -> float:
	return float(OS.get_environment(n)) if OS.get_environment(n) != "" else def


func _press(a: String, t: float) -> void:
	if not _held.has(a):
		Input.action_press(a)
	_held[a] = t


func _log(s: String) -> void:
	print("%6.2f  %s" % [_t, s])


func _physics_process(delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		seed(int(_env("BOT_SEED", 7)))
		_miss = _env("BOT_MISS", 0.0)
		_limit = _env("BOT_TIME", 150.0)
		_game.set_meta("ruin_seed", int(_env("BOT_SEED", 7)))
		_game.sandbox_theme = 0
		_typical = Setup.begin(_game, "burrower_boss", int(_env("BOT_SEED", 7)))
		if not _typical:
			_game.start_sandbox()
		return false
	if _f == 20 and not _typical:
		get_first_node_in_group("Dungeon").sandbox_boss_pit("burrower_boss")
		return false
	if _f < 80:
		return false
	if _f == 80:
		_p = get_first_node_in_group("Player")
		_game.god = false
		Setup.arrive(_p)
		for n in get_nodes_in_group("Enemy"):
			if n.boss:
				_e = n
			else:
				n.queue_free()
		if _env("BOT_HP", 0.0) > 0.0:
			_e.health_component.MaxHealth = _env("BOT_HP", 0.0)
			_e.health_component.health = _e.health_component.MaxHealth
		_hp = _p.health_component.health
		_ehp = _e.health_component.health
		_log("boss health %.0f, player health %.0f" % [_ehp, _hp])
	_t += delta
	for a in _held.keys():
		_held[a] -= delta
		if _held[a] <= 0.0:
			Input.action_release(a)
			_held.erase(a)
	if _end >= 0.0:
		_end += delta
		if _end > 3.0:
			return _stop()
		return false
	if not is_instance_valid(_e) or _e.is_dead:
		_log("dead")
		_end = 0.0
		return false
	if _t > _limit or _p.health_component.health <= 0.0:
		_log("out of time" if _t > _limit else "the player died")
		return _stop()
	_watch()
	_play()
	return false


func _stop() -> bool:
	print("BOT  %.1f s, hits taken %d, best streak %d, damage by state %s" % [_t, _took, _best, str(_dealt)])
	quit(0)
	return true


func _watch() -> void:
	var st := String(_e.state_machine.current_state.name)
	var h: float = _p.health_component.health
	if h < _hp - 0.5:
		_took += 1
		_log("   HIT for %.0f (%s)" % [_hp - h, st])
	if OS.get_environment("BOT_KEEP") != "":
		_p.health_component.health = _p.health_component.MaxHealth
		h = _p.health_component.health
	_hp = h
	var eh: float = _e.health_component.health
	if eh < _ehp:
		_dealt[st] = snappedf(_dealt.get(st, 0.0) + _ehp - eh, 0.1)
	_ehp = eh
	_best = maxi(_best, int(_p.melee.streak))
	if st != _say:
		_say = st
		_done = -1
		_log(st + (" " + str(_e.state_machine.current_state._passes) if st == "Scythe" else "") + "  boss at %.0f dist %.1f streak %d" % [eh, _e.distance_to_player(), _p.melee.streak])


func _fluff() -> bool:
	return randf() < _miss


func _play() -> void:
	if String(_e.state_machine.current_state.name) == "EnemyWander":
		_press("right", 0.1)                                  # (a pillar between you: step out where it sees you)
	var m = _p.melee
	var st = _e.state_machine.current_state
	var dist: float = _e.distance_to_player()
	var look: Vector3 = _e.global_position
	var up := 1.4
	var in_hunt := String(st.name) == "Hunt"
	if in_hunt and _e.collision_layer == 0:
		look = st._at
		up = 0.6
	var to: Vector3 = look + Vector3.UP * up - _p.camera.global_position
	if Vector2(to.x, to.z).length() > 0.7:
		var head = _p.get_node("Head")
		head.global_rotation.y = lerp_angle(head.global_rotation.y, atan2(-to.x, -to.z), 0.2)
		_p.camera.rotation.x = lerpf(_p.camera.rotation.x, clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.7, 0.5), 0.2)
	# what is coming, when, and what answers it
	var due := 99.0
	var move := ""
	var blow := 0
	match String(st.name):
		"Scythe":
			due = _e.strike_in
			blow = st._judged
			if st.pending():
				move = "slide" if st._passes[st._judged] == "high" else "jump"
		"Bite":
			due = _e.strike_in
			move = "slide"
		"Hunt":
			due = _e.strike_in
			if st._sink > 0.0:
				in_hunt = false
			blow = st._n
			move = "dash"
	for w in _e.get_parent().get_children():
		if w.get_script() and String(w.get_script().resource_path).ends_with("/sand_wave.gd") and not _wave_done.has(w):
			var eta: float = w.eta(_p)
			if eta < due:
				due = eta
				move = "wave"
				if String(st.name) == "SandWave" and _done == st._sent - 1:
					_wave_done[w] = true                    # (jumped already, as it slammed)
				elif eta < 0.24:
					_wave_done[w] = true
					if not _fluff():
						_press("jump", 0.2)
	if String(st.name) == "SandWave" and st.pending() and _e.strike_in < due:
		due = _e.strike_in                                      # (up close a wave is on you as it slams)
		blow = st._sent
		move = "jump"
	if move != "" and move != "wave" and due > 0.01 and due < 90.0 and _done != blow:
		if move == "slide" and due < 0.55:
			_press("right" if _side > 0.0 else "left", 0.1)      # (a slide needs a run-up)
		if due < {"slide": 0.16, "jump": 0.24, "dash": 0.26}[move]:
			_done = blow
			_side = -_side
			if not _fluff():
				if move == "slide":
					_press("slide", 0.4)
				elif move == "jump":
					_press("jump", 0.25)
				else:
					_press("right" if _side > 0.0 else "left", 0.2)
					_press("sprint", 0.1)
	if _done == blow and move != "wave" and due < 0.05:
		due = 99.0                                              # (that one has gone by)
	if OS.get_environment("BOT_PIT") != "" and in_hunt and not _mired and not st._pits.is_empty():
		var pit: Node3D = st._pits[0]
		if _p._mire_t > 0.0:
			_mired = true
			_done = -1
			_log("   held by the quicksand, bite in %.2f s" % st._t)
		elif is_instance_valid(pit) and pit.global_position.distance_to(_p.global_position) > 1.2 and _p.is_on_floor():
			var way: Vector3 = _p.get_node("Head").global_transform.basis.inverse() * (pit.global_position - _p.global_position)
			_press("right" if way.x > 0.0 else "left", 0.03) if absf(way.x) > 0.3 else null
			_press("back" if way.z > 0.0 else "forward", 0.03) if absf(way.z) > 0.3 else null
	# close in and hit
	var there: bool = _e.collision_layer != 0
	var edge: float = dist - _e.body_radius
	if there and not in_hunt and edge > 1.7 and due > 0.6:
		_press("forward", 0.05)
	elif there and edge < 0.9 and due > 0.6:
		_press("back", 0.05)
	var busy: bool = due < 0.45 and due > 0.0
	if m.phase == "wind" and (int(m.step_i) != _step or m._t < 0.02):
		_step = int(m.step_i)
		_pressed = false
		_late = Setup.late()
	if not there or edge > 2.4 or busy:
		return
	if m.counter_ready():
		if not _held.has("slide") and _p.is_on_floor():
			m.press()
	elif m.phase == "" and not m.armed:
		m.press()
	elif m.phase in ["active", "follow", "hold"] and m._contact_known and not _pressed and m.beat_in() <= _late:
		_pressed = true
		m.press()
