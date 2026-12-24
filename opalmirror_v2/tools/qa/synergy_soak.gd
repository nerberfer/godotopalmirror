extends SceneTree
## Live soak for the synergy effects: a bot fights waves of real enemies (AI on) in the sandbox
## with a theme's F1 effects switched on, and reports damage, kills, Fusions, freezes, zones and
## errors. SOAK_THEME=none|all|burn|poison|chill|charge|crit|blood (default all), SOAK_TIME s,
## SOAK_TREE=1 with every skill tree notable and keystone on, SOAK_CLASS (default guardian).
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/synergy_soak.gd
var _f := 0
var _game
var _p
var _d
var _t := 0.0
var _hp := {}
var _dmg := 0.0
var _kills := 0
var _waves := 0
var _react := {}
var _cd_was := {}
var _frozen_f := 0
var _zones_max := 0
var _blood_max := 0.0
var _release := ""
var _click_in := -1
var _pressed := false
var _last_step := -1
var _move_i := 0
var _encores := 0
var _maxstreak := 0
var _hurt := 0.0
var _hp_was := 0.0
var _theme := "all"
var _len := 45.0
const WAVE := ["scarab", "scarab", "scarab", "sentry", "burrower", "toad"]
const MOVES := ["sprint", "jump", "slide"]


func _enable(th: String) -> void:
	var fx = {"props": {}, "affix": {}}
	if th != "none":
		for id in load("res://scripts/Items/item_db.gd").LEGENDARY_PROPS:
			var pr = load("res://scripts/Items/item_db.gd").LEGENDARY_PROPS[id]
			if th == "all" or pr.theme == th:
				fx.props[id] = 1.0
		var db = load("res://scripts/Items/item_db.gd")
		for id in db.AFFIX_THEMES:
			if th == "all" or db.AFFIX_THEMES[id][0] == th:
				if db.COMBO_AFFIXES.has(id):
					fx.affix[id] = float(db.COMBO_AFFIXES[id].max)
				elif db.AFFIXES.has(id):
					fx.affix[id] = float(db.AFFIXES[id][2])
	_game.dev_effects = fx
	_game.recalc()


var _home := Vector3.ZERO
var _place_in := -1
func _spawn_wave() -> void:
	_waves += 1
	if _home == Vector3.ZERO:
		_home = _p.global_position
	_p.global_position = _home
	for k in WAVE:
		_d.sandbox_spawn(k, [])
	_place_in = 2


func _physics_process(delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_theme = OS.get_environment("SOAK_THEME") if OS.get_environment("SOAK_THEME") != "" else "all"
		if OS.get_environment("SOAK_TIME") != "":
			_len = float(OS.get_environment("SOAK_TIME"))
		_game.player_class = OS.get_environment("SOAK_CLASS") if OS.has_environment("SOAK_CLASS") else "guardian"
		_game.start_sandbox()
		return false
	if _f < 60:
		return false
	if _f == 60:
		_p = get_first_node_in_group("Player")
		_d = get_first_node_in_group("Dungeon")
		_enable(_theme)
		if OS.get_environment("SOAK_TREE") == "1":
			var tree = load("res://scripts/Important/skill_tree.gd")
			var all: Array = tree.ENCORE_NOTABLES + tree.WILDCARDS + tree.FUSIONS.values()
			for group in [tree.STATUS, tree.CLASSES, tree.MOVES]:
				for k in group:
					all += group[k].notables + group[k]["keys"]
			for w in all:
				_game.perks[w[0].to_lower().replace(" ", "_").replace("'", "")] = true
		_hp_was = _p.health_component.health
		_spawn_wave()
		return false
	_t += delta
	var m = _p.melee
	if _place_in > 0:
		_place_in -= 1
		if _place_in == 0:
			_place()
	# player health: count damage taken, then refill (no god mode, so hits and blood soak are real)
	var hc = _p.health_component
	if hc.health < _hp_was:
		_hurt += _hp_was - hc.health
	if hc.health < hc.MaxHealth * 0.3:
		hc.heal(hc.MaxHealth)
	_hp_was = hc.health
	if _p.legend != null:
		_blood_max = maxf(_blood_max, float(_p.legend.blood))
	# enemies: damage, kills, Fusions, freezes
	var live: Array = []
	for e in get_nodes_in_group("Enemy"):
		if not is_instance_valid(e) or e.is_dead:
			if _hp.has(e):
				_kills += 1
				_hp.erase(e)
			continue
		live.append(e)
		var h: float = e.health_component.health
		if _hp.has(e) and h < _hp[e]:
			_dmg += _hp[e] - h
		_hp[e] = h
		var st = e.status
		if st.freeze_t > 0.0:
			_frozen_f += 1
		var was: Dictionary = _cd_was.get(e, {})
		for r in st._said:
			if float(st._said[r]) > float(was.get(r, 0.0)) + 0.01:
				_react[r] = int(_react.get(r, 0)) + 1
		_cd_was[e] = st._said.duplicate()
	for e in _hp.keys():
		if not is_instance_valid(e):
			_kills += 1
			_hp.erase(e)
	if live.is_empty() and _t > 1.0:
		_spawn_wave()
	_zones_max = maxi(_zones_max, _count_zones())
	_maxstreak = maxi(_maxstreak, int(m.streak))
	_encores = maxi(_encores, int(m._encores))
	# bot: face and approach the nearest enemy, timed clicks, a move on every second beat
	if _release != "":
		Input.action_release(_release)
		_release = ""
	var target: Node3D = null
	var best := 1e9
	var space = _p.get_world_3d().direct_space_state
	var eye: Vector3 = _p.get_node("Head").global_position
	for e in live:
		var dd: float = (e.global_position - _p.global_position).length()
		var q = PhysicsRayQueryParameters3D.create(eye, e.center())
		q.exclude = [_p.get_rid()]
		var hit = space.intersect_ray(q)
		if not hit.is_empty() and hit.collider != e and not (hit.collider as Node).is_in_group("Enemy"):
			dd += 30.0                      # behind a wall: only if nothing else is in sight
		if dd < best:
			best = dd
			target = e
	if target != null:
		var to: Vector3 = target.global_position - _p.global_position
		_p.rotation.y = atan2(-to.x, -to.z)
		var head = _p.get_node("Head")
		head.rotation.x = clampf(atan2(target.center().y - head.global_position.y, Vector2(to.x, to.z).length()), -0.12, 0.4)
		if (best > 2.6 and _f % 30 == 0) or (OS.get_environment("SOAK_PIN") != "" and best > 2.0 and not m.phase in ["active"]):   # pull the target back in front (toads keep away, scarabs dive past)
			var fwd: Vector3 = -_p.global_transform.basis.z
			fwd.y = 0.0
			target.global_position = _p.global_position + fwd.normalized() * 1.7 + Vector3.DOWN * 0.3
		if best > 2.2 or _f % 240 < 20:     # step in now and then so a wall corner doesn't pin the bot
			Input.action_press("forward")
		else:
			Input.action_release("forward")
	if OS.get_environment("SOAK_DEBUG") != "" and _f % 60 == 0:
		print("t %.0f live %d best %.1f phase %s step %d streak %d pos %s" % [_t, live.size(), best, m.phase, m.step_i, m.streak, _p.global_position])
	if _click_in > 0:
		_click_in -= 1
		if _click_in == 0:
			m.press()
			_click_in = -1
	if m.phase == "" and not m.armed and _click_in < 0 and target != null and best < 3.0:
		m.press()
	elif m.phase in ["active", "follow", "hold"] and m._contact_known and not _pressed and m.beat_in() <= -0.05:
		_pressed = true
		if (int(m.step_i) % 2 == 1 or m._is_last()) and m.streak > 0:
			_release = MOVES[_move_i % 3]
			_move_i += 1
			Input.action_press("forward")
			Input.action_press(_release)
			_click_in = 9
		else:
			m.press()
	if m.phase == "wind" and (int(m.step_i) != _last_step or m._t < 0.02):
		_last_step = int(m.step_i)
		_pressed = false
	if _t >= _len:
		var rx: Array = []
		for r in _react:
			rx.append("%s %d" % [r, _react[r]])
		print("SOAK %-6s dmg %6.0f (%.0f/s)  kills %2d  waves %d  hurt %4.0f  streak max %d  encores %d  frozen %.1fs  zones max %d  blood max %.0f  fusions: %s" % [
			_theme, _dmg, _dmg / _len, _kills, _waves, _hurt, _maxstreak, _encores, _frozen_f / 60.0, _zones_max, _blood_max, ", ".join(rx)])
		quit(0)
		return true
	return false


func _count_zones() -> int:
	var n := 0
	for c in _p.get_parent().get_children():
		if c.get_script() != null and String(c.get_script().resource_path).ends_with("ground_zone.gd"):
			n += 1
	return n


## Put the wave where the bot can see it: open directions round the start spot, 4-7 m out.
func _place() -> void:
	var space = _p.get_world_3d().direct_space_state
	var eye: Vector3 = _home + Vector3.UP * 0.6
	var open: Array = []
	for i in 16:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0)
		var q = PhysicsRayQueryParameters3D.create(eye, eye + dir * 8.0)
		q.exclude = [_p.get_rid()]
		if space.intersect_ray(q).is_empty():
			open.append(dir)
	if open.is_empty():
		return
	var i := 0
	for e in get_nodes_in_group("Enemy"):
		if is_instance_valid(e) and not e.is_dead:
			var dir: Vector3 = open[i % open.size()]
			e.global_position = _home + dir * (4.0 + (i % 3)) + Vector3.UP * 0.2
			i += 1
