extends SceneTree
## Not a pass/fail test: one picture from the first doorway and one from the far end of each kind of room on
## a real floor, without the HUD and with the enemies held still.
## QA_FLOOR (default 1), QA_SEED (the same floor every time; default 7), QA_KIND (only that kind; also makes sure
## the floor has one: nave, rotunda, cavern, great, chasm, pit; on Sandstone floors dune_bowl, fallen_arches, island, obelisk, crossing), QA_OUT (a folder, default /tmp/rooms).
## Usage: xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 960x540 -s tools/qa/room_shot.gd

const SETTLE := 14               # frames per picture (torches and room detail switch on)
var _f := 0
var _views: Array = []           # [room, from the far end]
var _out := "/tmp/rooms"
var _kind := ""


func _process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		var env := func(k: String, other: String) -> String: return OS.get_environment(k) if OS.get_environment(k) != "" else other
		_out = env.call("QA_OUT", _out)
		_kind = env.call("QA_KIND", "")
		DirAccess.make_dir_recursive_absolute(_out)
		game.dev_floor = int(env.call("QA_FLOOR", "1"))
		game.set_meta("ruin_seed", int(env.call("QA_SEED", "7")))
		game.ruin_force_kind = _kind
		game.start_run_as("guardian")
		game.god = true
	if _f < 90:
		return false
	var d = get_first_node_in_group("Dungeon")
	var pl = get_first_node_in_group("Player")
	if _f == 90:
		var hud = get_first_node_in_group("HUD")
		if hud._skill_panel.visible:
			hud._close_skills()              # (a dev run past floor 1 opens on the level-up screen)
		hud.visible = false
		for e in get_nodes_in_group("Enemy"):
			e.process_mode = Node.PROCESS_MODE_DISABLED
		pl.process_mode = Node.PROCESS_MODE_DISABLED
		var seen := {}
		for i in d.ruin.spaces.size():
			var k := String(d.ruin.spaces[i].kind)
			if seen.has(k) or (_kind != "" and k != _kind) or d.ruin.spaces[i].doors.is_empty():
				continue
			seen[k] = true
			_views.append([i, false])
			_views.append([i, true])
		if _views.is_empty():
			print("ROOM no room of kind '%s' on this floor" % _kind)
			quit(1)
	var n := (_f - 91) / SETTLE
	if _f < 91 or n >= _views.size():
		return _f >= 91
	var s: Dictionary = d.ruin.spaces[_views[n][0]]
	var far: bool = _views[n][1]
	if (_f - 91) % SETTLE == 0:
		var door: Dictionary = s.doors[0]
		var at := Vector3(door.pos) - Vector3(door.normal) * 1.6
		var look: Vector3 = Vector3(s.center) - at
		if far:
			at = _far_end(d, s, at)
			look = Vector3(door.pos) - at
		pl.global_position = at + Vector3.UP * 1.1
		pl.get_node("Head").rotation.y = atan2(-look.x, -look.z)
		pl.rotation.y = 0.0
		pl.camera.rotation.x = -0.05
	if (_f - 91) % SETTLE == SETTLE - 1:
		var path := "%s/%s_%s.png" % [_out, s.kind, "far" if far else "door"]
		root.get_texture().get_image().save_png(path)
		print("ROOM %d %s -> %s" % [_views[n][0], s.kind, path])
	return false


## The outline corner farthest from `from`, 2.5 m in from the wall, on whatever floor is there.
func _far_end(d, s: Dictionary, from: Vector3) -> Vector3:
	var best := Vector3(s.center)
	for v: Vector2 in s.poly:
		var p := Vector3(v.x, s.center.y, v.y)
		if p.distance_to(from) > best.distance_to(from):
			best = p
	var c: Vector3 = s.center
	best += (c - best).normalized() * 2.5
	var hit: Vector3 = d.ground_hit(best.x, best.z, c.y + maxf(float(s.get("tier_h", 0.0)), float(s.get("door_up", 0.0))) + 1.5, 8.0)
	return hit if hit != Vector3.INF else best
