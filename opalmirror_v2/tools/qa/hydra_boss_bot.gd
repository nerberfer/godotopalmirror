extends SceneTree
## hydra_bot.gd fights the Thorn Hydra in the sandbox's boss pit: prints what happens and when, how long it took, the hits it took.
## BOT_MISS=0.2: the share of blows it answers with nothing. BOT_TIME (default 200 s), BOT_SEED, BOT_HP (share of the boss's health to start
## at), BOT_KEEP=1 (the player can't die), BOT_RIDE=0 (never takes the neck over the hedge), BOT_VINE=1 (hacks at the necks, not the heads), BOT_IDLE=1 (only dodges), BOT_STAGE.
## BOT_FORCE="X,B:1.2": only this phrase (blow:gap, AbHydra.PHRASES), over and over.
## Stills: BOT_SHOTS=<dir> with BOT_EVERY (frames, default 20), BOT_FROM, BOT_TO; BOT_CAM=9: from a camera of its own that far off.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/hydra_boss_bot.gd
## A film with sound: xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 960x540 --fixed-fps 30 \
##   --write-movie /tmp/bot.avi -s tools/qa/hydra_boss_bot.gd      (BOT_STEPS=2)
const Setup := preload("res://tools/qa/bot_setup.gd")     # BOT_GEAR, BOT_RULES, BOT_COMBO
var _typical := false
var _late := -0.03
var _f := 0
var _t := 0.0
var _game = null
var _p = null
var _e = null
var _bot = null
var _boss = null
var _hp := 0.0
var _ehp := 0.0
var _took := 0
var _best := 0
var _say := ""
var _modes := ""
var _end := -1.0
var _dealt := {}
var _by := {}
var _seen := {}
var _cam: Camera3D = null
var _shots := ""


func _env(n: String, def: float) -> float:
	return float(OS.get_environment(n)) if OS.get_environment(n) != "" else def


func _log(s: String) -> void:
	print("%6.2f  %s" % [_t, s])


func _physics_process(delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		Engine.max_physics_steps_per_frame = int(_env("BOT_STEPS", 8))
		seed(int(_env("BOT_SEED", 7)))
		_game.set_meta("ruin_seed", int(_env("BOT_SEED", 7)))
		_game.sandbox_theme = 2
		_typical = Setup.begin(_game, "hydra_boss", int(_env("BOT_SEED", 7)))
		if not _typical:
			_game.start_sandbox()
		_shots = OS.get_environment("BOT_SHOTS")
		if _shots != "":
			DirAccess.make_dir_recursive_absolute(_shots)
	if _f == 20 and not _typical:
		get_first_node_in_group("Dungeon").sandbox_boss_pit("hydra_boss")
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
		_boss = _e.get_node("Boss")
		_boss.stage = int(_env("BOT_STAGE", 0))
		_e.health_component.health = _e.health_component.MaxHealth * _env("BOT_HP", 1.0)
		_bot = load("res://tools/qa/hydra_bot.gd").new(_p, _e)
		_force()
		if OS.get_environment("BOT_FORCE") != "":
			_e.state_machine.transition_to("EnemyChase")
		_bot.miss = _env("BOT_MISS", 0.0)
		_bot.ride = _env("BOT_RIDE", 1.0) > 0.0
		_bot.vine = OS.get_environment("BOT_VINE") == "1"
		_bot.idle = _env("BOT_IDLE", 0.0) > 0.0
		_bot.log_to = _log
		if _env("BOT_CAM", 0.0) > 0.0:
			_cam = Camera3D.new()
			_cam.fov = 62.0
			_p.get_parent().add_child(_cam)
		_hp = _p.health_component.health
		_ehp = _e.health_component.health
		_log("boss health %.0f, player health %.0f" % [_ehp, _hp])
	_t += delta
	if _end >= 0.0:
		_bot.let_go()
		_end += delta
		_still()
		return _stop() if _end > _env("BOT_TAIL", 1.0) else false
	if not is_instance_valid(_e) or _e.is_dead:
		_log("dead")
		_end = 0.0
		return false
	if _t > _env("BOT_TIME", 200.0) or _p.health_component.health <= 0.0:
		_log("out of time" if _p.health_component.health > 0.0 else "the player died")
		return _stop()
	_force()
	_watch()
	_bot.tick(delta)
	_still()
	return false


func _force() -> void:
	var f := OS.get_environment("BOT_FORCE")
	if f == "" or String(_e.state_machine.current_state.name) == "Heads" and _f > 80:
		return
	var out := []
	for w in f.split(","):
		var kv := w.split(":")
		out.append([kv[0], float(kv[1]) if kv.size() > 1 else 1.2])
	_e.state_machine.get_node("Heads").force = out


func _still() -> void:
	if _cam and is_instance_valid(_e):
		_cam.make_current()
		var d: Vector3 = (_p.global_position - _e.global_position) * Vector3(1, 0, 1)
		_cam.global_position = _e.global_position + d.normalized().rotated(Vector3.UP, 0.75) * _env("BOT_CAM", 9.0) + Vector3.UP * 4.0
		_cam.look_at(_e.global_position + d * 0.35 + Vector3.UP * 1.2)
	if _shots == "":
		return
	var every := int(_env("BOT_EVERY", 20))
	var k := _f - 80
	var on := k >= int(_env("BOT_FROM", 0)) and k <= int(_env("BOT_TO", 100000))
	RenderingServer.render_loop_enabled = on and (k % every == 0 or k % every >= every - 2)
	if on and k % every == 0:
		RenderingServer.frame_post_draw.connect(func():
			root.get_texture().get_image().save_png("%s/%05d.png" % [_shots, k]), CONNECT_ONE_SHOT)


func _stop() -> bool:
	print("BOT  %.1f s, hits taken %d %s, best streak %d, damage by state %s" % [_t, _took, str(_by), _best, str(_dealt)])
	_bot.let_go()
	quit(0)
	return true


func _watch() -> void:
	var stn = _e.state_machine.current_state
	var st := String(stn.name)
	if st == "Heads":
		for b in stn.blows:
			if b.judged and not _seen.has(b):
				_seen[b] = true
				if b.hit:
					_by[b.kind] = _by.get(b.kind, 0) + 1
				if OS.get_environment("BOT_LOUD") != "":
					_log("   %s %s land %.2f clock %.2f  dist %.1f gap %.2f" % [b.kind, "HIT" if b.hit else "missed", b.land, stn._t, _e.distance_to_player(), _e.height_gap()])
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
	var modes := ""
	for i in 3:
		modes += ["idle", "busy", "STUCK", "free", "CUT", "grow"][_boss.mode[i]] + " "
	if _boss.riding > 0.0:
		modes += "RIDING"
	var cuts := modes.count("CUT") * 10 + modes.count("STUCK") + (100 if _boss.riding > 0.0 else 0)
	if st != _say or str(cuts) != _modes:
		_say = st
		_modes = str(cuts)
		var line := ""
		if st == "Heads" and stn._t < 0.05:
			for b in stn.blows:
				line += "%s@%.1f " % [b.kind, b.land]
		_log("%s stage %d [%s] boss %.0f dist %.1f streak %d %s" % [st, _boss.stage, modes, eh, _e.distance_to_player(), _p.melee.streak, line])
