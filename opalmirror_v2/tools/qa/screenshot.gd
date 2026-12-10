extends SceneTree
## Starts a run on QA_FLOOR, waits, saves a screenshot from the player's view.
var _f := 0
var _shot_at := -1
func _process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		game.dev_floor = int(OS.get_environment("QA_FLOOR")) if OS.get_environment("QA_FLOOR") != "" else 1
		game.start_run_as("guardian")
		game.god = true
		_shot_at = _f + 200
	if _f == _shot_at:
		var img := root.get_texture().get_image()
		img.save_png(OS.get_environment("QA_OUT") if OS.get_environment("QA_OUT") != "" else "/tmp/shot.png")
		print("saved ", img.get_size())
		quit(0)
	return false
