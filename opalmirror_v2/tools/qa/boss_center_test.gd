extends SceneTree
## The Unblinking Sentry stands in the exact middle of its pit (Dungeon.CENTERED_BOSSES), on its floor, with nothing solid
## where it stands, on a run of different pits, and is still there after a while.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/boss_center_test.gd -- from=1 floors=6
var _f := 0
var _fails := 0
var _from := 1
var _floors := 6
var _n := 0


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails += 1


func _physics_process(_delta: float) -> bool:
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	_f += 1
	if _f == 3:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("from="):
				_from = int(a.get_slice("=", 1))
			elif a.begins_with("floors="):
				_floors = int(a.get_slice("=", 1))
		game.sandbox_ruin = true
		game.set_meta("ruin_seed", _from + _n)
		game.start_sandbox()
		game.god = true
	if _f == 60:
		get_first_node_in_group("Dungeon").sandbox_boss_pit("sentry_boss")
	if _f == 120:
		var d = get_first_node_in_group("Dungeon")
		var sp: Dictionary = d.ruin.spaces[d.ruin.exit]
		var e = d._pit_boss
		var c: Vector3 = sp.center
		var off := Vector2(e.global_position.x - c.x, e.global_position.z - c.z).length()
		var near := 99.0
		var far := 0.0
		for i in sp.poly.size():
			var a: Vector2 = sp.poly[i]
			var b: Vector2 = sp.poly[(i + 1) % sp.poly.size()]
			var w := Geometry2D.get_closest_point_to_segment(Vector2(e.global_position.x, e.global_position.z), a, b).distance_to(Vector2(e.global_position.x, e.global_position.z))
			near = minf(near, w)
			far = maxf(far, w)
		var body := CylinderShape3D.new()
		body.radius = 1.6                      # (its foot, fallen stones and all)
		body.height = 3.0
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = body
		q.transform.origin = c + Vector3.UP * 1.8
		q.collision_mask = 1
		var hits: Array = e.get_world_3d().direct_space_state.intersect_shape(q, 4)
		_check(off < 0.05 and far - near < 0.1 and absf(e.global_position.y - c.y) < 0.2 and hits.is_empty(),
			"pit %d: %.2f m off centre, walls %.1f to %.1f m away, %.2f m up, %d things in its way" % [_from + _n, off, near, far, e.global_position.y - c.y, hits.size()])
		_n += 1
		_f = 2
		if _n >= _floors:
			print("RESULT: ", "PASS" if _fails == 0 else "%d FAILED" % _fails)
			quit(_fails)
			return true
	return false
