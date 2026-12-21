extends SceneTree
## Splitting elites and their small copies (Drayton, Dec 21 2026: a toad sometimes left several dead toads, and
## the small copies died at full size). For each kind:
##  - one real swing that kills the elite leaves both copies alive (they appeared inside the strike and died with it);
##  - a copy stands on its own feet (it was sunk into the floor by the resize) at 0.62 size;
##  - killed, its body keeps that size to the end.
## (Not the Geodeback: its shell takes the test's one swing.)
## Then a toad killed in mid-leap falls to the floor instead of dying in the air.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/split_death_test.gd   (QA_KINDS=toad,wisp: only those)
var KINDS: Array = ["toad", "sentry", "scarab", "burrower", "puffer", "opalbuster", "lasher", "wisp"]
const SMALL := 0.62
var _f := 0
var _game = null
var _p = null
var _i := -1
var _step := ""
var _at := 0
var _e = null
var _m = null
var _fails := 0
var _bad := ""


func _physics_process(_d: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		if OS.get_environment("QA_KINDS") != "":
			KINDS = Array(OS.get_environment("QA_KINDS").split(","))
		_game.start_sandbox()
	if _f < 50:
		return false
	if _p == null:
		_p = get_first_node_in_group("Player")
		_p.health_component.god = true
	var k := _f - _at
	match _step:
		"":
			_clear()
			_i += 1
			if _i > KINDS.size():
				print("SPLIT DEATH %s" % ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
				quit(0 if _fails == 0 else 1)
				return true
			get_first_node_in_group("Dungeon").sandbox_spawn("toad" if _i == KINDS.size() else KINDS[_i],
					[] if _i == KINDS.size() else ["splitting"])
			_go("wait")
		"wait":
			if k == 10:
				_e = get_first_node_in_group("Enemy")
				_e.state_machine.process_mode = Node.PROCESS_MODE_DISABLED
				_e.stop()
				if _i == KINDS.size():
					_e.global_position.y += 1.5               # as if in mid-leap
					_m = _e.model
					_go("drop")
				else:
					_go("swing")
		"swing":
			if is_instance_valid(_e) and not _e.is_dead:
				_aim()
				_game.stats.damage = 1.0e5                  # anything the blade touches dies
				if k == 5:
					_p.melee.press()
				if k > 240:
					_check(false, "the swing never landed")
					_e.health_component.damage(Attack.new(1.0e6, null, 0.0))
				return false
			_go("strike")
		"strike":
			if k == 30:                                    # the strike is over by now
				_game.recalc()
			if k == 50:
				var alive := get_nodes_in_group("Enemy")
				_check(alive.size() == 2, "%d of 2 copies outlived the swing that killed the elite" % alive.size())
				if alive.is_empty():
					_step = ""
					return false
				_e = alive[0]
				_m = _e.model
				_check(is_equal_approx(_e.size, SMALL) and _near(_m.scale.x, SMALL, 0.1), "a copy is %.2f of full size" % _m.scale.x)
				_check(absf(_m.global_position.y - _e.global_position.y) < 0.1,
						"its feet are %.2f m off its own spot" % (_m.global_position.y - _e.global_position.y))
				_bad = ""
				_e.health_component.damage(Attack.new(1.0e6, null, 0.0))
				_go("die")
		"die":
			if is_instance_valid(_m) and k <= 720:
				if k > 2 and not _near(_m.scale.x, SMALL, 0.1):
					_bad = "%.2f after %.2f s" % [_m.scale.x, k / 60.0]
				return false
			_check(k <= 720, "the body is gone within 12 s")
			_check(_bad == "", "the dying copy's size: %s" % ("0.62 throughout" if _bad == "" else _bad))
			_step = ""
		"drop":
			if k == 1:
				_e.health_component.damage(Attack.new(1.0e6, null, 0.0))
			if k == 90:
				var q := PhysicsRayQueryParameters3D.create(_m.global_position + Vector3.UP * 0.5, _m.global_position + Vector3.DOWN * 6.0, 1)
				var hit: Dictionary = _m.get_world_3d().direct_space_state.intersect_ray(q)
				_check(not hit.is_empty() and absf(hit.position.y - _m.global_position.y) < 0.15, "killed in the air, it lies on the floor")
				_step = ""
	return false


func _go(s: String) -> void:
	_step = s
	_at = _f


func _near(a: float, b: float, d: float) -> bool:
	return absf(a - b) < d


## Stand in reach of it, looking at its middle.
func _aim() -> void:
	var away: Vector3 = _p.global_position - _e.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3.BACK
	_p.global_position = _e.global_position + away * (_e.body_radius + 0.9) + Vector3.UP
	_p.velocity = Vector3.ZERO
	var to: Vector3 = _e.center() - _p.camera.global_position
	(_p.get_node("Head") as Node3D).rotation.y = atan2(-to.x, -to.z)
	_p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())


func _clear() -> void:
	for n in get_nodes_in_group("Enemy"):
		n.remove_from_group("Enemy")
		n.queue_free()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
	print("  %s %s: %s" % ["ok  " if ok else "FAIL", "falling toad" if _i == KINDS.size() else KINDS[_i], what])
