extends SceneTree
## The kill glow (EnemyLooks.doomed, MeleeCombo.next_blow): what it says the next hit will do is what it does,
## swing after swing in a real combo, and a dash can take a kill away again (Drayton, Dec 24 2026).
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/kill_cue_test.gd
const SWINGS := 7
var _f := 0
var _t := 0.0
var _p
var _m
var _e
var _was := 0.0
var _known := false
var _pressed := false
var _said := 0.0
var _hp := 0.0
var _rows: Array = []            # [said, done]
var _said_crit := false
var _close_t := -1.0
var _bad := false
var _dead_t := -1.0
var _model: Node
var _word_t := 0.0
var _asked := false


func _check(what: String, ok: bool, more := "") -> void:
	_bad = _bad or not ok
	print("KILL %s %s  %s" % ["PASS" if ok else "FAIL", what, more])


func _physics_process(dt: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		game.player_class = "guardian"
		game.start_sandbox()
	if _f == 20:
		_p = get_first_node_in_group("Player")
		_m = _p.melee
		game.god = true
		game.stats.crit = 0.5
		var floor_body := StaticBody3D.new()         # open ground: a wall beside you makes swings glance off
		var box := CollisionShape3D.new()
		box.shape = BoxShape3D.new()
		box.shape.size = Vector3(40, 1, 40)
		floor_body.add_child(box)
		_p.get_parent().add_child(floor_body)
		floor_body.global_position = _p.global_position + Vector3.UP * 80.0
		_p.global_position = floor_body.global_position + Vector3.UP * 1.6
	if _f == 60:
		for n in get_nodes_in_group("Enemy"):
			n.queue_free()
		get_first_node_in_group("Dungeon").sandbox_spawn("sentry", [])
	if _f == 90:
		_e = get_first_node_in_group("Enemy")
		game.stats.crit = 0.5
		_e.make_dummy()
		_hp = _e.health_component.health
	if _f < 91:
		return false
	if _close_t >= 0.0:
		return _close(dt)
	_t += dt
	_e.global_position = _p.global_position + _fwd() * 2.0 + Vector3.DOWN * 0.95
	_e.velocity = Vector3.ZERO
	var hp: float = _e.health_component.health
	if hp < _hp - 0.01:
		_rows.append([_said, (_hp - hp) / (_m.GLANCE_DMG if _m._step_grade == 0 else (_m.FLAWLESS_DMG if _m._step_grade == 2 else 1.0)), _said_crit])   # (it is said for a Solid hit: a Glance does less, a Flawless more)
		_m._luck_next = 0.1 if _rows.size() % 2 == 1 else 0.9   # a crit every other swing, or a run of seven alike proves nothing
	_hp = hp                                         # (a dummy heals back up)
	# (said while the last swing is still recovering, before the click that starts the next one)
	if _m.phase in ["", "follow", "hold"] or _rows.is_empty():
		_said = _e.damage_from(_m.next_blow(_e))
		_said_crit = _m._luck_next < 0.5
	if _m.phase == "wind" and _m._t < _was:
		_pressed = false
	_was = _m._t if _m.phase == "wind" else 99.0
	_known = _m.phase in ["active", "follow"] and _m._contact_known
	if _m.phase == "":
		_m.press()
	elif _known and not _pressed and _m.beat_in() <= -0.03:
		_pressed = true
		_m.press()
	if _rows.size() >= SWINGS or _t > 14.0:
		var off := 0.0
		for r in _rows:
			off = maxf(off, absf(r[0] - r[1]) / r[1])
		_check("each hit does what was said", _rows.size() == SWINGS and off < 0.02, str(_rows.map(func(r): return [snappedf(r[0], 0.1), snappedf(r[1], 0.1)])))
		_check("...crits too, known before the click", _rows.any(func(r): return r[2]) and _rows.any(func(r): return not r[2]))
		game.stats.crit = 0.0
		_cue()
		_close_t = 0.0
	return false


## A swing from so close that it glances, on an enemy a clean hit would just kill.
func _close(dt: float) -> bool:
	_close_t += dt
	if _close_t <= dt:
		_e.shield_hits = 0
		_m.cancel()
		_m._physics_process(0.02)
		var clean: float = _e.damage_from(_m.next_blow(_e))
		_e.health_component.set_max(clean * 0.9, clean * 0.9)
		_e.dummy = false
	if _dead_t >= 0.0 or _e.is_dead:
		_dead_t = maxf(_dead_t, 0.0) + dt
		if _dead_t <= dt:
			_model = _e.model
			_check("a Glance kills what glowed", _m._step_grade == 0, "grade %d" % _m._step_grade)
			_check("...and its light bursts", _e.looks.burst and _glows() > 0, "%d pieces" % _glows())
		if _dead_t < 0.38:
			return false
		if _model != null:
			_check("...and is gone", _glows() == 0)
			_model = null
			get_first_node_in_group("Dungeon").sandbox_spawn("sentry", [])
			return false
		return _word(dt)
	if _close_t > 3.0:
		_check("a Glance kills what glowed", _e.is_dead and _m._step_grade == 0, "dead %s, grade %d" % [_e.is_dead, _m._step_grade])
		quit(1 if _bad else 0)
		return true
	_e.global_position = _p.global_position + _fwd() * (_e.body_radius + 0.35) + Vector3.DOWN * 0.95
	_e.velocity = Vector3.ZERO
	if _close_t > 0.3 and _m.phase == "":
		_m.press()
	return false


## It glowed as you clicked, and the swing that comes does a third of what it needs (a combo lost to a mistimed click, say).
func _word(dt: float) -> bool:
	_word_t += dt
	if _e == null or not is_instance_valid(_e) or _e.is_dead and _word_t < 1.2:
		for n in get_nodes_in_group("Enemy"):
			if not n.is_dead and not n.newborn():
				_e = n
				_e.state_machine.process_mode = Node.PROCESS_MODE_DISABLED
				_word_t = 2.0
		return false
	if _word_t < 2.0:
		return false
	_e.global_position = _p.global_position + _fwd() * 2.0 + Vector3.DOWN * 0.95
	_e.velocity = Vector3.ZERO
	if _word_t < 2.5:
		_m.cancel()
		return false
	if not _asked:
		_asked = true
		_e.health_component.set_max(1000.0, 1000.0)
		var does: float = _e.damage_from(_m.next_blow(_e))
		_e.health_component.set_max(does * 3.0, does * 3.0)
		_e.looks._doom = 1.0
		_m.press()
	if _e.is_dead or _word_t > 5.0:
		_check("a click on a glowing enemy kills it, however weak the swing turns out", _e.is_dead)
		quit(1 if _bad else 0)
		return true
	return false


func _glows() -> int:
	return _model.find_children("EnemyLookGlow*", "MeshInstance3D", true, false).size() if is_instance_valid(_model) else 0


func _fwd() -> Vector3:
	var fwd: Vector3 = -_p.get_node("Head").global_transform.basis.z
	fwd.y = 0.0
	return fwd.normalized()


## A plain swing would kill it and a dash strike wouldn't: it glows, and stops as you dash.
func _cue() -> void:
	_m.cancel()
	_m._new_chain()
	_m._ctx = ""
	_m.step_i = 0
	_m.streak = 1
	_m._missed = false
	_m.phase = "follow"
	_m._t = 0.0
	_m._step_hit = true
	_m._contact_known = true
	_m._contact = _m._clock
	_e.dummy = false
	var hc = _e.health_component
	var plain: float = _e.damage_from(_m.next_blow(_e))
	hc.health = plain * 1.05
	_check("a bit more than your next swing: no glow", not _e.looks.doomed())
	hc.health = plain * 0.95
	_check("a bit less: it glows", _e.looks.doomed())
	var keep := [_m._step, _m.streak, _m.step_i, _m._perfect]
	_m.next_blow(_e)
	_check("asking changes nothing", keep == [_m._step, _m.streak, _m.step_i, _m._perfect])
	_m.movement("dash")
	var dash: float = _e.damage_from(_m.next_blow(_e))
	hc.health = (plain + dash) * 0.5
	_check("dash, and the dash strike is what counts", dash < plain and not _e.looks.doomed(), "plain %.0f, dash %.0f" % [plain, dash])
	hc.set_max(1.0, 1.0)
	_m._aim_frame = -1
	_check("one hit kills it untouched: it glows while you aim at it", _e.looks.doomed())
	var at: Vector3 = _e.global_position
	_e.global_position = _p.global_position + _fwd().cross(Vector3.UP) * 2.0 + Vector3.DOWN * 0.95
	_m._aim_frame = -1
	_check("...and not beside you", not _e.looks.doomed())
	hc.set_max(1000.0, 1.0)
	_check("a hurt one does, wherever you look", _e.looks.doomed())
	_e.global_position = at
	_e.shield_hits = 2
	_check("never through an elite's glass", not _e.looks.doomed())
