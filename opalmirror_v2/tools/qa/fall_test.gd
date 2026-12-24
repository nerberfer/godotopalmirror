extends SceneTree
## Fall damage and the opal chest (Drayton, Dec 23 2026: hopping down stairs hurt; falls shouldn't cost the opal chest).
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/fall_test.gd
##   hop, dash_hop:  bunny hopping, and dash-jumping first, down a stair's ramp (20 cm down every 40) 8 m high: unhurt
##   drop_8:         stepping off 8 m: unhurt
##   drop_16:        16 m: unhurt while Player.FALL_DAMAGE is off; with it on it hurts, by less than a quarter of max health, and the opal chest stays
##   then an abyss keeps the opal chest and a hit loses it
## Prints the hardest landing (m/s) of each, and one PASS/FAIL line per check.
const O := Vector3(3000, 0, 3000)
const TOP := 8.0
var _f := 0
var _t := 0.0
var _game = null
var _p = null
var _todo := ["hop", "dash_hop", "drop_8", "drop_16"]
var _cur := ""
var _hardest := 0.0
var _landings := 0
var _air := true
var _h0 := 0.0
var _bad := false


func _check(what: String, ok: bool, info: String = "") -> void:
	_bad = _bad or not ok
	print("FALL %s %s %s" % ["PASS" if ok else "FAIL", what, info])


func _box(size: Vector3, xf: Transform3D) -> void:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	root.add_child(b)
	b.global_transform = xf


func _physics_process(delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_game.start_run_as("guardian")
	if _f < 60:
		return false
	if _f == 60:
		_p = get_first_node_in_group("Player")
		var run := TOP * 2.0
		var slope := atan(0.5)
		_box(Vector3(20, 1, 80), Transform3D(Basis(), O + Vector3(0, -0.5, 0)))
		_box(Vector3(6, TOP, 10), Transform3D(Basis(), O + Vector3(0, TOP * 0.5, 25)))
		var b := Basis(Vector3.RIGHT, -slope)
		_box(Vector3(6, 0.4, TOP / sin(slope)), Transform3D(b, O + Vector3(0, TOP * 0.5, 20 - run * 0.5) - b.y * 0.2))
		_next()
		return false
	_t += delta
	var fall: float = _p._fall_speed
	if _p.is_on_floor():
		if _air and _t > 0.1:
			_landings += 1
		_air = false
	else:
		_air = true
		_hardest = maxf(_hardest, fall)
	if _cur.ends_with("hop"):
		_press("forward", true)
		_press("sprint", _cur == "dash_hop" and _t > 0.5 and _t < 0.55)
		_press("jump", _t > 0.56 and _f % 2 == 0)
	if _t < (5.5 if _cur.ends_with("hop") else 2.5):
		return false
	var lost: float = _h0 - _p.health_component.health
	var info := "(hardest landing %.1f m/s, %d landings, lost %.0f%%)" % [_hardest, _landings, 100.0 * lost / _p.health_component.MaxHealth]
	var down: bool = _p.global_position.y < O.y + 2.5
	_check(_cur + " reached the bottom", down, str(_p.global_position - O))
	if _cur == "drop_16" and _p.FALL_DAMAGE:
		_check("a 16 m drop hurts a little", lost > 0.0 and lost < _p.health_component.MaxHealth * 0.25, info)
	else:
		_check(_cur + " is unhurt", lost == 0.0, info)
	_check("the opal chest stays on", _game.opal_on())
	if not _todo.is_empty():
		_next()
		return false
	_p._safe_pos = O + Vector3(0, 1, -10)
	var before: float = _p.health_component.health
	_p.void_out(0.15)
	_check("an abyss hurts and keeps the opal chest", _p.health_component.health < before and _game.opal_on())
	_p.health_component.clear_invuln()
	_p.health_component.damage(Attack.new(5.0, null, 0.0))
	_check("a hit still loses it", not _game.opal_on())
	quit(1 if _bad else 0)
	return true


func _next() -> void:
	for a in ["forward", "jump", "sprint"]:
		_press(a, false)
	_cur = _todo.pop_front()
	_t = 0.0
	_hardest = 0.0
	_landings = 0
	_air = true
	_p.health_component.clear_invuln()
	_p.health_component.heal(10000.0)
	_h0 = _p.health_component.health
	_p.stamina = _p._stamina_max()
	_p.velocity = Vector3.ZERO
	(_p.get_node("Head") as Node3D).rotation.y = 0.0     # look -z, down the stair
	_p.global_position = O + (Vector3(0, TOP + 1.05, 28) if _cur.ends_with("hop") else Vector3(7, 1.0 + float(_cur.trim_prefix("drop_")), -10))


func _press(a: String, on: bool) -> void:
	if on:
		Input.action_press(a)
	else:
		Input.action_release(a)
