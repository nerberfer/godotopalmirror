extends SceneTree
## Grapple rope preview: starts a Grappler run, fires the hook a little below level and saves frames while it
## flies, bites and reels you in, to check the rope leaves the launcher's eye and how it moves.
## QA_RELEASE=1 lets go at frame 16, to see the hook reel back. QA_YAW: turn this many degrees first (e.g. 70 to face a wall). QA_OUT: a path prefix (default /tmp/rope_), frames saved as <prefix><frame>.png. Time runs at SLOW after firing.
## Run: xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 -s tools/qa/grapple_rope_shot.gd
const PITCH := 2.0                         # look this far down (deg) when firing
const SHOTS := [1, 4, 8, 14, 22, 40] 
const SLOW := 0.1                          # time scale after firing, so the short flight spans many frames      # frames after firing
var _f := 0
var _fire_at := -1


func _process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		game.dev_floor = 1
		game.start_run_as("grappler")
		game.god = true
		_fire_at = _f + 200
	var pl = get_first_node_in_group("Player")
	if pl == null or _fire_at < 0:
		return false
	if _f == _fire_at - 5:
		pl.camera.rotation.x = deg_to_rad(PITCH)
		pl.rotation.y += deg_to_rad(float(OS.get_environment("QA_YAW")) if OS.get_environment("QA_YAW") != "" else 0.0)
	if _f == _fire_at - 2:
		Engine.time_scale = SLOW
	if _f == _fire_at:
		pl._fire_hook()
	var n := _f - _fire_at
	if n == 16 and OS.get_environment("QA_RELEASE") != "":
		pl.release_grapple_for_strike()        # QA_RELEASE=1: let go mid-pull, the hook reels back
	if n in SHOTS:
		var img := root.get_texture().get_image()
		var pre := OS.get_environment("QA_OUT") if OS.get_environment("QA_OUT") != "" else "/tmp/rope_"
		img.save_png("%s%02d.png" % [pre, n])
		print("frame ", n, " state ", pl._hook_state)
	if n > SHOTS[-1]:
		quit(0)
	return false
