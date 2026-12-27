extends SceneTree
## With nothing moving, a room's lights must not redraw their shadows: 0 shadow triangles a frame. Anything that
## animates and casts (a flame, a spinning pickup, a shader with discard and TIME) fails it. QA_FLOOR, QA_SEED.

var _f := 0
var _vp: Viewport
var _first := 0
var _still := 0


func _initialize() -> void:
	RenderingServer.frame_post_draw.connect(_drawn)


func _drawn() -> void:
	if _vp == null:
		return
	var tris := RenderingServer.viewport_get_render_info(_vp.get_viewport_rid(),
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	_first = maxi(_first, tris)
	if _f > 105:
		_still = maxi(_still, tris)


func _process(_dt: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		RenderingServer.render_loop_enabled = false        # (no pictures while the floor builds: the cloud has no graphics card)
		game.dev_floor = _env("QA_FLOOR", 1)
		game.set_meta("ruin_seed", _env("QA_SEED", 7))
		game.ruin_force_kind = "great"
		game.start_run_as("guardian")
		game.god = true
	if _f == 90:
		_place()
	if _f < 115:
		return false
	print("shadow triangles: %d drawn once, %d a frame standing still" % [_first, _still])
	var ok := _first > 0 and _still == 0
	print("SHADOW COST: ", "OK" if ok else "FAIL")
	quit(0 if ok else 1)
	return true


## In the middle of the great hall, alone, on a tiny screen (the shadow work is the same).
func _place() -> void:
	var d = get_first_node_in_group("Dungeon")
	var pl = get_first_node_in_group("Player")
	for e in get_nodes_in_group("Enemy"):
		e.queue_free()
	for s in d.ruin.spaces:
		if String(s.kind) == "great":
			var c: Vector3 = s.center
			var h: Vector3 = d.ground_hit(c.x, c.z, c.y + 3.0, 9.0)
			pl.global_position = (h if h != Vector3.INF else c) + Vector3.UP * 1.1
	_vp = pl.camera.get_viewport()
	_vp.get_parent().size = Vector2(128, 72)
	_vp.positional_shadow_atlas_size = 512
	RenderingServer.render_loop_enabled = true


func _env(key: String, other: int) -> int:
	var v := OS.get_environment(key)
	return int(v) if v != "" else other
