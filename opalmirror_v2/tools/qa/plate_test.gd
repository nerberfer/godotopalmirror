extends SceneTree
## Geodeback plates (PlateShell): hits on an intact plate damage the plate, not the body; the plate facing you
## breaks once its toughness runs out (its mesh hides), then hits from that side reach the body in full, while
## hits from the far side are still stopped by the plate there. Each plate is several stones that crack off one by one
## as it wears down (Drayton, Dec 21 2026: "the shell should slowly crumble away"), each falling as a FallingPiece,
## and a hit on a plate drives it in (its bone moves) and back.
## Usage: godot --headless --path . -s tools/qa/plate_test.gd
var _f := 0
var _game = null
var _p = null
var _e = null
var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails += 1


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_game.start_sandbox()
		return false
	if _f == 50:
		_p = get_first_node_in_group("Player")
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
		get_first_node_in_group("Dungeon").sandbox_spawn("geodeback", [])
		return false
	if _f == 60:
		_e = get_first_node_in_group("Enemy")
		_e.set_physics_process(false)            # stand still: the test turns nothing
		_e.state_machine.set_process(false)
		_e.state_machine.set_physics_process(false)
		var ps = _e.plate_shell
		_check(ps != null, "the Geodeback has a PlateShell")
		if ps == null:
			return _end()
		_check(ps.plates == 8, "8 plates")
		var stones: Array = ps.stones(0)
		_check(stones.size() >= 3, "Plate0 is several stones (%d)" % stones.size())
		# stand in front of the model (Plate0 faces you)
		var fr: Transform3D = _e.model._model.global_transform
		_p.global_position = fr * Vector3(0, 0, 4.0)
		var front: int = ps.plate_toward(_p.global_position)
		_check(front == 0, "the plate facing the player in front is Plate0 (got %d)" % front)
		var behind: int = ps.plate_toward(fr * Vector3(0, 0, -4.0))
		_check(behind == 4, "the plate behind is Plate4 (got %d)" % behind)
		ps.intact(0)
		var hp0: float = _e.health_component.health
		var tough: float = ps.hp[0]
		var shown := func() -> int:
			var n := 0
			for st in stones:
				if st.visible:
					n += 1
			return n
		_check(shown.call() == stones.size(), "every stone shows on a whole plate")
		var falling0 := _count_pieces()
		var hit := Attack.new(tough * 0.6, _p, 0.0)
		_check(not _e.take_hit(hit), "a hit on an intact plate draws no blood")
		_check(hit.stone > 0.0, "the plate marks the hit as stone (for the shatter mark and the heavier stop)")
		_check(is_equal_approx(_e.health_component.health, hp0), "the body took no damage")
		_check(ps.intact(0), "the plate still holds after 60% of its toughness")
		var left: int = shown.call()
		_check(left > 0 and left < stones.size(), "some of its stones have cracked off, not all (%d of %d left)" % [left, stones.size()])
		_check(not stones[0].visible, "the edge stone (S0) went first")
		_check(_count_pieces() > falling0, "the stones that cracked off fall away as pieces")
		_check(ps._dent_v[0] > 0.0, "the hit drives the plate in")
		_e.take_hit(Attack.new(tough * 0.6, _p, 0.0))
		_check(not ps.intact(0), "the second hit breaks it")
		_check(shown.call() == 0, "the broken plate's stones are all gone")
		_check(is_equal_approx(_e.health_component.health, hp0), "breaking it still drew no blood")
		_check(_e.take_hit(Attack.new(10.0, _p, 0.0)), "a hit from the bare side draws blood")
		_check(_e.health_component.health < hp0 - 9.0, "and the body takes it in full")
		var hp1: float = _e.health_component.health
		_p.global_position = fr * Vector3(0, 0, -4.0)
		_check(not _e.take_hit(Attack.new(10.0, _p, 0.0)), "from behind, the back plate still stops a hit")
		_check(is_equal_approx(_e.health_component.health, hp1), "and the body takes nothing")
		# guarding: with the front bare and you in front, it turns a whole plate toward you, slowly
		_p.global_position = fr * Vector3(0, 0, 4.0)
		return false
	if _f == 68:
		var ps = _e.plate_shell
		var facing: int = ps.plate_toward(_p.global_position)
		_check(facing == 0, "an eighth of a second later it is still turning (plate facing you: %d)" % facing)
	if _f == 240:
		var ps = _e.plate_shell
		var facing: int = ps.plate_toward(_p.global_position)
		_check(ps.intact(facing) and facing != 0, "3 s later an intact plate faces you, not the bare one (got %d)" % facing)
		return _end()
	if _f > 300:
		_check(false, "the test finished")
		return _end()
	return false


func _count_pieces() -> int:
	var n := 0
	for c in _e.get_parent().get_children():
		if c is FallingPiece:
			n += 1
	return n


func _end() -> bool:
	print("PLATES %s" % ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(0)
	return true
