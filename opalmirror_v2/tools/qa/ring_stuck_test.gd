extends SceneTree
## The primed-move ring (MeleeCombo.ring_state "armed") must always run out on its own (Drayton, Dec 22 2026: the
## blue movement circle sometimes froze almost full on screen). A bot mashes attack, dash, jump, slide, block / cast
## at random at a test dummy; the ring's countdown must never stand still for over STILL s (STILL_KEPT while it is held). Then two direct checks: a counter
## held by a boss (keep_counter) says so ("kept") and runs out once let go, and blocking out of a swing drops a primed counter.
## Usage: godot --headless --fixed-fps 60 --path . -s tools/qa/ring_stuck_test.gd   (QA_CLASS=arcanist|guardian|grappler, QA_SEED, QA_SECS)
const STILL := 0.5
const STILL_KEPT := 4.0         # held for a queued click: as long as the slowest swing, but no longer
const ACTIONS := ["attack", "attack", "sprint", "jump", "slide", "block"]
var _f := 0
var _p = null
var _m = null
var _rng := RandomNumberGenerator.new()
var _k := -1.0
var _still := 0.0
var _was_kept := false
var _told := false
var _stuck := 0
var _seen := 0
var _hist: Array = []
var _busy := {}
var _home := Vector3.ZERO


func _physics_process(delta: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	var cls := OS.get_environment("QA_CLASS")
	if _f == 3:
		_rng.seed = int(OS.get_environment("QA_SEED")) if OS.get_environment("QA_SEED") != "" else 1
		game.player_class = cls if cls != "" else "arcanist"
		game.start_sandbox()
		return false
	if _f < 60:
		return false
	if _f == 60:
		_p = get_first_node_in_group("Player")
		_m = _p.melee
		game.god = true
		get_first_node_in_group("Dungeon").sandbox_spawn("dummy", [])
		_home = _p.global_position
		return false
	_p.stamina = 3.0
	_p.spell_charges = maxi(_p.spell_charges, 2)
	_p.health_component.health = _p.health_component.MaxHealth
	if _p.global_position.distance_to(_home) > 5.0:      # (kept by the dummy, and out of pits)
		_p.global_position = _home
	if _f % 120 == 0:
		var e = get_first_node_in_group("Enemy")
		if e != null:
			var fwd: Vector3 = -(_p.get_node("Head") as Node3D).global_transform.basis.z
			fwd.y = 0.0
			e.global_position = _p.global_position + fwd.normalized() * 1.7 + Vector3.DOWN * 0.95
	var secs := float(OS.get_environment("QA_SECS")) if OS.get_environment("QA_SECS") != "" else 240.0
	# 4 s of mashing, then 4 s hands off long enough for any ring to run out
	var t := fmod((_f - 60) / 60.0, 8.0)
	for a in _busy.keys():
		_busy[a] -= 1
		if _busy[a] <= 0:
			Input.action_release(a)
			_busy.erase(a)
	if t < 4.0 and _rng.randf() < 0.13:
		var a: String = ACTIONS[_rng.randi() % ACTIONS.size()]
		if not _busy.has(a):
			Input.action_press(a)
			_busy[a] = _rng.randi_range(2, 14)
			_hist.append("%.2f %s phase=%s" % [_f / 60.0, a, _m.phase])
			if _hist.size() > 10:
				_hist.pop_front()
	var r: Dictionary = _m.ring_state()
	var k := float(r.get("k", -1.0)) if r.get("mode", "") == "armed" else -1.0
	_seen += 1 if k >= 0.0 else 0
	var kept: bool = r.get("kept", false)
	_still = _still + delta if k >= 0.0 and is_equal_approx(k, _k) and kept == _was_kept else 0.0
	_was_kept = kept
	_k = k
	if _still == 0.0:
		_told = false
	if _still > (STILL_KEPT if kept else STILL) and not _told:
		_told = true
		_stuck += 1
		if _stuck <= 3:
			print("STUCK k=%.2f spell=%s armed=%s phase='%s' queued=%s move_chain=%s after:\n  %s" % [k, r.get("spell", false),
					_m.armed, _m.phase, _m._spell_swing_queued, _m._move_chain, "\n  ".join(_hist)])
	if OS.get_environment("QA_TRACE") != "" and _f % 600 == 0:
		print("t=%d pos=%s paused=%s alive=%s phase=%s armed=%s busy=%s flask=%s slide=%s" % [_f / 60, _p.global_position, paused, _p.alive, _m.phase, _m.armed, _busy, _p.get("_flask_up"), _p.get("sliding")])
	if (_f - 60) / 60.0 >= secs:
		print("RING %s %s: froze %d times (ring up for %d ticks)" % ["PASS" if _stuck == 0 and _seen > 0 else "FAIL", game.player_class, _stuck, _seen])
		var ok := _checks()
		quit(0 if _stuck == 0 and ok else 1)
	return false


func _checks() -> bool:
	for a in ACTIONS:
		Input.action_release(a)
	_m.cancel()
	_m._counter("", false)
	_m.keep_counter()
	_m._physics_process(1.0 / 60.0)
	var kept: bool = _m.ring_state().get("kept", false)
	for i in 90:
		_m._physics_process(1.0 / 60.0)
	var gone: bool = _m.ring_state().get("mode", "") == ""
	print("RING %s held counter: shown as held %s, runs out after %s" % ["PASS" if kept and gone else "FAIL", kept, gone])
	_m.press()
	_m.phase = "active"
	_m._counter("", false)
	_m.guard_cancel(0.2)
	_m._prime("dash", 0)
	var plain: bool = not _m._counter_pending
	print("RING %s a move after a guard cancel is no counter" % ["PASS" if plain else "FAIL"])
	_m.cancel()
	return kept and gone and plain
