extends SceneTree
## How much an average run's gear does to a boss in one opening: it lies still, Exposed and unarmoured, for BENCH_FOR s (default 7)
## and you run in from 5 m and swing. For bosses whose fight is openings (Sentry: health / this = cycles). Prints the damage.
## BENCH_BOSS=sentry_boss. BOT_GEAR (default guardian), BOT_COMBO, BOT_SLOP: bot_setup.gd. BOT_SEED.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/boss_opening_bench.gd
const Setup := preload("res://tools/qa/bot_setup.gd")
var _f := 0
var _t := 0.0
var _p = null
var _e = null
var _late := -0.03
var _pressed := false
var _step := -1
var _full := 0.0


func _env(n: String, def: String) -> String:
	return OS.get_environment(n) if OS.get_environment(n) != "" else def


func _physics_process(delta: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	var roll := int(_env("BOT_SEED", "7"))
	if _f == 3:
		OS.set_environment("BOT_GEAR", _env("BOT_GEAR", "guardian"))
		Setup.begin(game, _env("BENCH_BOSS", "sentry_boss"), roll)
	if _f < 90:
		return false
	if _f == 90:
		_p = get_first_node_in_group("Player")
		for n in get_nodes_in_group("Enemy"):
			if n.boss:
				_e = n
		_full = _e.health_component.MaxHealth
		_e.health_component.set_max(1.0e6, 1.0e6)
		_e.state_machine.process_mode = Node.PROCESS_MODE_DISABLED
		if _e.has_node("Boss"):
			_e.get_node("Boss").process_mode = Node.PROCESS_MODE_DISABLED
		if _e.has_node("Eyes"):
			_e.get_node("Eyes").process_mode = Node.PROCESS_MODE_DISABLED
		_e.hide_mult = 1.0
		if _e.plate_shell:
			_e.plate_shell.mode = 3                                  # (OPEN)
		var away: Vector3 = _p.global_position - _e.global_position
		away.y = 0.0
		_p.global_position = _e.global_position + away.normalized() * 5.0 + Vector3.UP * 0.6
	if _f == 120:
		Setup.arrive(_p)
		_e.expose_fallen(float(_env("BENCH_FOR", "7")))
	if _f < 120:
		return false
	_t += delta
	_e.velocity = Vector3.ZERO
	_p.health_component.health = _p.health_component.MaxHealth
	var to: Vector3 = _e.center() - _p.camera.global_position
	(_p.get_node("Head") as Node3D).global_rotation.y = atan2(-to.x, -to.z)
	_p.camera.rotation.x = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.9, 0.6)
	if _e.distance_to_player() - _e.body_radius > 1.7:
		Input.action_press("forward")
	else:
		Input.action_release("forward")
		var m = _p.melee
		if m.phase == "wind" and (int(m.step_i) != _step or m._t < 0.02):
			_step = int(m.step_i)
			_pressed = false
			_late = Setup.late()
		if m.phase == "" and not m.armed:
			m.press()
		elif m.phase in ["active", "follow", "hold"] and m._contact_known and not _pressed and m.beat_in() <= _late:
			_pressed = true
			m.press()
	if _t >= float(_env("BENCH_FOR", "7")):
		var did: float = 1.0e6 - _e.health_component.health
		print("OPENING %s seed %d: %.0f of %.0f health (%.1f openings), combo %d" % [_env("BENCH_BOSS", "sentry_boss"), roll, did, _full, _full / maxf(did, 1.0), _p.melee.combo])
		quit(0)
		return true
	return false
