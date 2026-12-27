extends SceneTree
## A second movement ability while the ring is blue refills it and swaps the strike, never the same one twice in a row (Drayton, Dec 24 2026).
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/move_chain_test.gd
var _f := 0
var _bad := false
var _p
var _m
const LIVE := 720        # ticks
const REACT := 15        # ticks
var _swaps := 0
var _wait := 0
var _held := 0
var _low := 1.0
var _after := "dash"
var _dashes := 0
var _start := Vector3.ZERO
var _heard := {}         # sound -> times played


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
		root.get_node("Sfx").played.connect(func(n: String): _heard[n] = _heard.get(n, 0) + 1)
		_live_setup(game)
	if _f == 90:
		_on_beat()
		Input.action_press("forward")
	if _f >= 90 and _f < 90 + LIVE:
		_live()
	if _f == 90 + LIVE:
		for a in ["forward", "jump", "slide"]:
			Input.action_release(a)
		_check("jumping and sliding in turn keeps a combo %d s" % (LIVE / 60), _m.armed and _m.combo == 2 and _swaps >= 8, "%d swaps, ring lowest at %.2f" % [_swaps, _low])
	if _f == 95 + LIVE:
		_p.global_position = _start                  # (or it runs off the end of the floor)
		_p.velocity = Vector3.ZERO
		game.god = false                             # (god mode dashes for free)
		_on_beat()
		_p.stamina = 1.0
		_p._calm = 99.0
		_swaps = 0
		_wait = 0
		Input.action_press("forward")
	if _f >= 95 + LIVE and _f < 95 + LIVE * 2:
		_round()
	if _f == 95 + LIVE * 2:
		for a in ["forward", "jump", "slide", "sprint"]:
			Input.action_release(a)
		_check("from one bar, dash, jump, slide in turn between fights: %d s without waiting" % (LIVE / 60), _m.armed and _m.combo == 2 and _dashes >= 4,
				"%d dashes, %.2f stamina left" % [_dashes, _p.stamina])
		_p.stamina = 0.0
		_p._calm = 99.0
		_check("nothing after you: stamina at the rest rate, whatever your gear", is_equal_approx(_p.stamina_rate(), _p.REST_REGEN))
		_p.on_melee_landed()
		_check("in a fight: your own", is_equal_approx(_p.stamina_rate(), game.stats.stamina_regen), str(_p.stamina_rate()))
	if _f == 100 + LIVE * 2:
		_run(game)
		print("CHAIN ", "FAILED" if _bad else "OK")
		quit(1 if _bad else 0)
	return false


func _live_setup(game) -> void:
	game.god = true
	for n in get_nodes_in_group("Enemy"):
		n.queue_free()
	var floor_body := StaticBody3D.new()             # a long open floor to run along
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(300, 1, 600)
	floor_body.add_child(box)
	_p.get_parent().add_child(floor_body)
	floor_body.global_position = _p.global_position + Vector3.UP * 80.0
	_start = floor_body.global_position + Vector3(0.0, 1.6, 120.0)
	_p.global_position = _start


## Dash, jump, slide held before landing, and round again.
func _round() -> void:
	if _p._dash_t > 0.0:
		if _after == "dash":
			_dashes += 1                             # (it really went)
			Input.action_release("sprint")
		_after = "jump"
		return
	if Input.is_action_pressed("sprint"):
		return
	if _p._sliding:
		_held += 1
		if _held > 12:
			Input.action_release("slide")
			_wait = REACT
			_after = "dash"
		return
	_held = 0
	if not _p.is_on_floor():
		Input.action_release("jump")
		if _after == "slide" and _p.velocity.y < 0.0:
			Input.action_press("slide")
		return
	_wait -= 1
	if _wait > 0:
		return
	if _after == "jump":
		Input.action_press("jump")
		_after = "slide"
	elif _after == "dash" and _p.stamina >= 1.0:
		Input.action_press("sprint")


## Real keys: slide held before you land from a jump, a jump REACT after the slide.
func _live() -> void:
	if _m.armed:
		_low = minf(_low, 1.0 - _m._armed_t / _m._arm_time())
	if _p._sliding:
		_held += 1
		if _held == 1:
			_swaps += 1
		if _held > 12:
			Input.action_release("slide")
			_wait = REACT
		return
	_held = 0
	if not _p.is_on_floor():
		Input.action_release("jump")
		if _p.velocity.y < 0.0:
			Input.action_press("slide")
		return
	_wait -= 1
	if _wait <= 0 and not Input.is_action_pressed("jump"):
		_swaps += 1
		Input.action_press("jump")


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
	_heard.clear()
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
	_check("and refilling makes no sound of its own", _heard.is_empty(), str(_heard))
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
