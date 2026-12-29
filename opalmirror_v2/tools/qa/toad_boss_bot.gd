extends SceneTree
## A bot fights the Gulping Mossback in the sandbox's boss pit with real inputs: it slides under the tongue lash, jumps the claw, dashes
## out of the leaping bite's path, and swings into the gulp once it is Exposed. In between it hits on the beat. Prints what happens and
## when: fight length, hits taken, gulps won, combo.
## BOT_MISS=0.2: it fluffs that share of its dodges. BOT_GULP=0.7: the share of gulps it times right (else too early, or not at all).
## BOT_TIME: s before it gives up (default 200). BOT_SEED. BOT_HP: the boss's health. BOT_KEEP=1: the player's health is refilled.
## BOT_WEAPON=mace: a weapon to use. BOT_CLASS. BOT_LAZY=1: it only hits when the boss lies open.
## BOT_REACT: how late it clicks on the ring, s (0).
## BOT_PRY=mash or none: what it does in the jaws instead of keeping its combo.
## BOT_PUSH=1: it tries to walk out of the jaws.
## BOT_HITS=1: prints every hit it lands.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/toad_boss_bot.gd
## A video with sound (skip its first 2 s): xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 960x540 \
##   --fixed-fps 30 --write-movie /tmp/bot.avi -s tools/qa/toad_boss_bot.gd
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
var _bmax := 1.0
var _links := 0
var _plan := 0                 # this gulp: 0 right, 1 too early, 2 not at all
var _swung := false
var _had := [0, 0]               # the combo when it grabbed you: links, and hits as shown
var _smashes := 0
var _wedges := 0
var _won := 0
var _lost := 0
var _caught := 0.0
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
		_limit = _env("BOT_TIME", 200.0)
		_game.set_meta("ruin_seed", int(_env("BOT_SEED", 7)))
		_game.sandbox_theme = 2
		if OS.get_environment("BOT_CLASS") != "":
			_game.player_class = OS.get_environment("BOT_CLASS")
		_typical = Setup.begin(_game, "toad_boss", int(_env("BOT_SEED", 7)))
		if not _typical:
			_game.start_sandbox()
		return false
	if _f == 20 and not _typical:
		get_first_node_in_group("Dungeon").sandbox_boss_pit("toad_boss")
		return false
	if _f < 80:
		return false
	if _f == 80:
		_p = get_first_node_in_group("Player")
		_game.god = false
		Setup.arrive(_p)
		if OS.get_environment("BOT_WEAPON") != "":
			_game.equipped["head"] = load("res://scripts/Items/item_db.gd").make_item("head", OS.get_environment("BOT_WEAPON"), 1, 1)
			_game.recalc()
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
		_bmax = _ehp
		_e.state_machine.get_node("Gulp").over.connect(func(won: bool, missed: bool) -> void:
			_won += int(won)
			_lost += int(not won and not missed)
			_log("   gulp %s" % ("won" if won else ("took a wall" if missed else "lost"))))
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
	print("BOT  %.1f s, hits taken %d, gulps won %d lost %d, best streak %d, boss at %.0f%%, damage by state %s" % [_t, _took, _won, _lost, _best, 100.0 * _ehp / _bmax, str(_dealt)])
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
		if OS.get_environment("BOT_HITS") != "":
			_log("      %.1f damage, streak %d, %.1f m" % [_ehp - eh, _p.melee.streak, _e.distance_to_player()])
		_dealt[st] = snappedf(_dealt.get(st, 0.0) + _ehp - eh, 0.1)
	_ehp = eh
	if st == "Gulp":
		var g = _e.state_machine.current_state
		if g.phase == g.Phase.DART:
			_had = [int(_p.melee.streak), int(_p.melee._string_hits)]
		if g.smashes > _smashes:
			var now := [int(_p.melee.streak), int(_p.melee._string_hits)]
			var kept: bool = now[0] > _had[0] and now[1] > _had[1]
			_log("   smashed it: combo %s -> %s %s" % [_had, now, "KEPT" if kept else "BROKEN"])
		if g.hits != _wedges and g.hits > 0:
			_log("   wedge %d at %.2f m, combo %d" % [g.hits, _e.distance_to_player(), _p.melee.streak])
		_wedges = g.hits
		if g.phase == g.Phase.SPAT and g._t < 0.02:
			_log("   spat out after %d, %.2f s" % [g.hits, g._due])
		_smashes = g.smashes
	else:
		_smashes = 0
	_best = maxi(_best, int(_p.melee.streak))
	if int(_p.melee.streak) < _links:
		_log("   combo of %d over (%s%s)" % [_links, st, " " + str(_e.state_machine.current_state.phase) if st == "Gulp" else ""])
	_links = int(_p.melee.streak)
	if st != _say:
		_say = st
		_done = -1
		_log(st + (" twice" if (st == "Lash" and _e.state_machine.current_state._two) else "") + "  boss at %.0f dist %.1f streak %d" % [eh, _e.distance_to_player(), _p.melee.streak])


func _fluff() -> bool:
	return randf() < _miss


func _play() -> void:
	var m = _p.melee
	var st = _e.state_machine.current_state
	var nm := String(st.name)
	var dist: float = _e.distance_to_player()
	var to: Vector3 = _e.global_position + Vector3.UP * 1.4 - _p.camera.global_position
	if Vector2(to.x, to.z).length() > 0.7:
		var head = _p.get_node("Head")
		head.global_rotation.y = lerp_angle(head.global_rotation.y, atan2(-to.x, -to.z), 0.2)
		_p.camera.rotation.x = lerpf(_p.camera.rotation.x, clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.7, 0.5), 0.2)
	if nm == "Gulp" and st.phase in [st.Phase.STARE, st.Phase.DART, st.Phase.REEL]:
		_gulp(m, st)
		return
	_swung = false
	# what is coming, when, and what answers it
	var due := 99.0
	var move := ""
	var blow := 0
	match nm:
		"Lash":
			due = _e.strike_in
			blow = 1 if st._t - st.windup > st.OUT + st.SWEEP else 0
			move = "slide"
		"Claw":
			due = _e.strike_in
			move = "jump"
		"Lunge":
			due = _e.strike_in
			move = "dash"
	if move != "" and due > 0.01 and due < 90.0 and _done != blow:
		if move == "slide" and due < 0.55:
			_press("right" if _side > 0.0 else "left", 0.1)      # (a slide needs a run-up)
		if due < {"slide": 0.2, "jump": 0.24, "dash": 0.3}[move]:
			_done = blow
			_side = -_side
			if not _fluff():
				if move == "slide":
					_press("slide", 0.45)
				elif move == "jump":
					_press("jump", 0.25)
				else:
					_press("right" if _side > 0.0 else "left", 0.25)
					_press("sprint", 0.1)
	if _done == blow and due < 0.05:
		due = 99.0                                              # (that one has gone by)
	# close in and hit
	var edge: float = dist - _e.body_radius
	if edge > 1.7 and due > 0.6 and not (nm == "Gulp" and st.phase in [st.Phase.HOP, st.Phase.AGAIN]):
		_press("forward", 0.05)
	elif edge < 0.7 and due > 0.6:
		_press("back", 0.05)
	if nm == "Gulp" and st.phase == st.Phase.PRY and OS.get_environment("BOT_PUSH") != "" and _held.is_empty():
		_press(["back", "left", "right"][randi() % 3], 0.3)      # tries to walk out of its jaws
	if nm == "Gulp" and st.phase == st.Phase.PRY and OS.get_environment("BOT_PRY") != "":
		if OS.get_environment("BOT_PRY") == "mash" and Engine.get_process_frames() % 8 == 0:
			m.press()
		return                                                  # (none: it stands there)
	if m.phase == "wind" and (int(m.step_i) != _step or m._t < 0.02):
		_step = int(m.step_i)
		_pressed = false
		_late = Setup.late()
	elif not m.phase in ["wind", "active", "follow", "hold"]:
		_pressed = false                                        # (a counter has no wind-up to clear it)
	if edge > 2.4 or (due < 0.45 and due > 0.0) or (OS.get_environment("BOT_LAZY") != "" and not _e.exposed()):
		return
	if m.counter_ready():
		if not _held.has("slide") and _p.is_on_floor():
			m.press()
	elif m.phase == "" and not m.armed:
		m.press()
	elif m.phase in ["active", "follow", "hold"] and m._contact_known and not _pressed and m.beat_in() <= _late:
		_pressed = true
		m.press()


func _gulp(m, st) -> void:
	if st.phase == st.Phase.STARE and st._t < 0.03:
		_swung = false
		_plan = 0 if randf() < _env("BOT_GULP", 1.0) else 1 + randi() % 2
		return
	if st.phase == st.Phase.DART:
		_caught = _t
	if _swung or _plan == 2:
		return
	if (_plan == 0 and st.phase == st.Phase.REEL and st._t > st.ON_BEAT + _env("BOT_REACT", 0.0)) or (_plan == 1 and st.phase == st.Phase.STARE and st._t > st._wait - 0.1):
		_swung = true
		_log("   swings at %.2f m, %.2f s after it caught me, exposed %s, reach %.2f, %.1f m/s" % [_e.distance_to_player(), _t - _caught, st._open, st._reach, st._speed])
		m.press()
