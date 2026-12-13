extends SceneTree
## Exercise real Burrower states away from random room geometry.
var _frame := 0
var _failed := false
var p = null
var e = null
var m = null
var hp := 0.0

func check(label: String, ok: bool) -> void:
	print("BURROWER ", "PASS " if ok else "FAIL ", label)
	_failed = _failed or not ok

func _reset() -> void:
	p.global_position = Vector3(0, 101, -2)
	p.velocity = Vector3.ZERO
	p._set_low(false)
	p._dash_ago = 99.0
	p.health_component._invuln = 0.0
	hp = p.health_component.health
	m.cancel()
	m._last_move = ""
	m._counter_kind = ""
	e.global_position = Vector3(0, 100, 0)
	e._hold_t = 0.0
	e._hold_cd = 0.0
	e.attack_timer = 0.0

func _move(kind: String) -> void:
	if kind == "dash":
		p._dash_ago = 0.05
		p.health_component.grant_invuln(0.15)
	if kind == "slide":
		p._set_low(true)
	if kind != "":
		m.movement(kind)

func _bite(label: String, kind: String, end: Vector3, hit: bool, counter: String, outside := false) -> void:
	_reset()
	e.state_machine.transition_to("Bite")
	var bite = e.get_node("StateMachine/Bite")
	bite.process(0.86)
	if outside:
		p.global_position.x = 3.0
	_move(kind)
	p.global_position = e.global_position + Vector3.UP + end
	bite.process(0.35)
	check(label, (p.health_component.health < hp) == hit and m._counter_kind == counter)
	bite.process(0.5)

func _test_bite() -> void:
	_reset()
	e.state_machine.transition_to("Bite")
	check("1.2 s cue", is_equal_approx(e.winding, 1.2))
	var held := []
	for i in 6:
		held.append(e.beat_hold(1.0, 1.0))
	check("poise 5, interrupted", held == [true, true, true, true, true, false] and e.state_machine.current_state.name != "Bite")
	_bite("stand", "", Vector3.FORWARD * 2.0, true, "")
	_bite("dash into jaws", "dash", Vector3.FORWARD, true, "")
	_bite("dash through jaws", "dash", Vector3.BACK, true, "")
	_bite("dash aside", "dash", Vector3(2.0, 0, -1.0), false, "dash")
	_bite("dash back", "dash", Vector3.FORWARD * 3.5, false, "dash")
	_bite("slide underneath", "slide", Vector3.FORWARD, false, "slide")
	_bite("slide out", "slide", Vector3.FORWARD * 3.5, false, "slide")
	_bite("already safe", "dash", Vector3(4, 0, -2), false, "", true)
	_bite("walk away", "", Vector3.FORWARD * 3.5, false, "")

func _physics_process(_delta: float) -> bool:
	_frame += 1
	var game = root.get_node_or_null("Game")
	if _frame == 3:
		game.player_class = "guardian"
		game.start_sandbox()
	if _frame == 50:
		p = get_first_node_in_group("Player")
		m = p.melee
		game.god = false
		game.style_unlocks = 0
		p.health_component.MaxHealth = 10000.0
		p.health_component.health = 10000.0
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
		get_first_node_in_group("Dungeon").sandbox_spawn("burrower", [])
	if _frame == 55:
		e = get_first_node_in_group("Enemy")
		_test_bite()
		quit(1 if _failed else 0)
	return false
