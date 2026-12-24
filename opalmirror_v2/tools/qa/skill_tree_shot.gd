extends SceneTree
## Screenshots of the skill tree's screen: the level-up screen with 7 points and a keystone hovered, then level 10 with
## a movement branch and two status branches learned (from the class's start, and the whole tree).
## Then a path too long for the points, the same path lighting up, and one marked to be undone.
## Usage: xvfb-run -a godot --path . --resolution 2560x1440 --rendering-driver opengl3 -s tools/qa/skill_tree_shot.gd
## QA_CLASS=guardian|grappler|arcanist, QA_SEED=n, QA_OUT=dir (default /tmp/skill_tree).
var _f := 0
var _shot := 0
var _lit_at := 0


func _process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	var cls := OS.get_environment("QA_CLASS") if OS.has_environment("QA_CLASS") else "guardian"
	if _f == 3:
		game.start_run_as(cls)
	if _f < 40:
		return false
	var hud = get_first_node_in_group("HUD")
	var view = hud._skill_panel.view
	match _f:
		40:
			var out := OS.get_environment("QA_OUT")
			DirAccess.make_dir_recursive_absolute(out if out != "" else "/tmp/skill_tree")
			game.new_tree(int(OS.get_environment("QA_SEED")) if OS.has_environment("QA_SEED") else 7)
			game.mirror_from = 1
			game.level = 3
			game.skill_points = 7
			hud.show_level_screen()
			game.take_skill(game.tree.clusters[cls][0])
			hud._skill_panel.refresh()
		44: _hover(view, game.tree.clusters[cls][-1])
		48: _save("level3")
		50:
			hud._close_skills()
			game.level = 10
			game.mirror_from = 9
			game.skill_points = 63
			hud.show_level_screen()
			for key in [game.tree.move_spots[1], game.tree.sockets[0], game.tree.sockets[5]]:
				for id in game.tree.clusters[key]:
					game.take_skill(id)
			hud._skill_panel.refresh()
			view.centre = game.tree.CENTRE
			view._clamp()
			_hover(view, "")
		56:
			_save("level10")
			view._zoom_by(-9, view.size * 0.5)
			_hover(view, game.tree.clusters[game.tree.sockets[2]][-1])
		60:
			_save("whole")
			game.skill_points = 0
			hud._skill_panel.refresh()
		63:
			_save("spent")
			game.new_tree(game.tree.run_seed)
			view._step = view.START_ZOOM + 1
			view._opened = null
			game.skill_points = 5
			hud.show_level_screen()
			_hover(view, game.tree.clusters[cls][-1])
		66:
			_save("too_far")
			game.skill_points = 20
			hud._on_skill_picked(game.tree.clusters[cls][-1])
			_hover(view, "")
	if _f > 66 and view.waiting() == 0 and _lit_at == 0:
		_lit_at = _f
		_save("lit")
		_hover(view, game.tree.clusters[cls][-1])
	elif _f > 66 and _lit_at == 0 and view.waiting() == 2:
		_save("lighting")
	elif _lit_at > 0 and _f == _lit_at + 4:
		_save("undo")
		quit()
	return false


func _hover(view, id: String) -> void:
	view._set_hover(id)


func _save(what: String) -> void:
	var out := OS.get_environment("QA_OUT")
	root.get_texture().get_image().save_png("%s/%s.png" % [out if out != "" else "/tmp/skill_tree", what])
