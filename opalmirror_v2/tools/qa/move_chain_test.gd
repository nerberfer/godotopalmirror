extends SceneTree
## A second movement ability while the ring is blue refills it and swaps the strike, never the same one twice in a row (Drayton, Dec 24 2026).
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/move_chain_test.gd
var _f := 0
var _bad := false
var _p
var _m


func _physics_process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		game.player_class = "guardian"
		game.start_sandbox()
	if _f == 60:
		_p = get_first_node_in_group("Player")
		_m = _p.melee
		_run(game)
		print("CHAIN ", "FAILED" if _bad else "OK")
		quit(1 if _bad else 0)
	return false


func _check(what: String, ok: bool, more := "") -> void:
	_bad = _bad or not ok
	print("CHAIN %s %s  %s" % ["PASS" if ok else "FAIL", what, more])


## At the click moment of the second swing of a combo of 2.
func _on_beat() -> void:
	_m.cancel()
	_m._new_chain()
	_m._ctx = ""
	_m.step_i = 1
	_m.streak = 1
	_m.combo = 2
	_m._counted = true
	_m._string_hits = 2
	_m._missed = false
	_m.phase = "follow"
	_m._t = 0.0
	_m._contact_known = true
	_m._contact = _m._clock


func _run(game) -> void:
	var arm: float = _m._arm_time()
	_on_beat()
	_m.movement("dash")
	_check("a dash on the beat primes", _m.armed and not _m._opener and _m._armed_ctx == "dash", "%s %s" % [_m.armed, _m._armed_ctx])
	_m._armed_t = arm * 0.8
	_m.movement("dash")
	_check("the same one again doesn't refill it", is_equal_approx(_m._armed_t, arm * 0.8))
	_m.movement("slide")
	_check("a slide refills it and takes over", _m._armed_t == 0.0 and _m._armed_pick() == "slide", _m._armed_pick())
	_m._armed_t = arm * 0.8
	_m.movement("jump")
	_check("then a jump", _m._armed_t == 0.0 and _m._armed_pick() == "air", _m._armed_pick())
	_m._armed_t = arm * 0.8
	_m.movement("jump")
	_check("not two jumps in a row", is_equal_approx(_m._armed_t, arm * 0.8))
	var kept := true
	for k in ["slide", "jump", "slide", "dash", "slide", "jump"]:
		_m._armed_t = arm * 0.8
		_m.movement(k)
		kept = kept and _m._armed_t == 0.0
	_check("different ones, as long as you like", kept)
	_check("moving adds nothing to the combo", _m.combo == 2 and _m.live_count() == 2, str(_m.combo))
	_m.phase = ""
	_m.press()
	_check("the strike carries the combo on, as the last one", _m.phase == "wind" and _m._ctx == "air" and _m._perfect and _m.streak == 2 and _m.live_count() == 3,
			"%s %s streak %d count %d" % [_m.phase, _m._ctx, _m.streak, _m.live_count()])
	_on_beat()
	_m.movement("dash")
	_m._armed_t = arm * 0.8
	_m.movement("slide")
	_check("after a strike too", _m._armed_t == 0.0)
	# a counter stays a counter
	_on_beat()
	_m.movement("dash")
	_check("(a dodge)", _m.try_dodge(["dash"]) and _m._counter_pending)
	_m._armed_t = 1.0
	_m.movement("slide")
	_m.phase = ""
	_check("a counter is refilled and stays one", _m._armed_t == 0.0 and _m._counter_pending)
	_m.press()
	_check("...with the new strike, for 2 combo", _m._step_counter and _m._ctx == "slide" and _m._links == 2, "%s %d" % [_m._ctx, _m._links])
	# with no combo going it opens one, as before
	_m.cancel()
	_m._physics_process(0.02)
	_m.movement("dash")
	_m._armed_t = arm * 0.5
	_m.movement("jump")
	_check("an opener too", _m.armed and _m._opener and _m._armed_t == 0.0 and _m._armed_ctx == "air")
	_m.cancel()
	# the Arcanist's socket follows
	game.player_class = "arcanist"
	game.recalc()
	if game.stats.staff:
		_m._last_head = _m._head()
		_on_beat()
		_m.movement("dash")
		var a: String = _m.primed_spell_slot()
		_m.movement("slide")
		_check("the spell socket follows the last one", a == "dash" and _m.primed_spell_slot() == "slide", "%s %s" % [a, _m.primed_spell_slot()])
