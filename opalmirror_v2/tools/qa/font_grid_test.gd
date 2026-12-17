extends SceneTree
## Check the actual theme font on either side of the former 1080p threshold.
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game = root.get_node("Game")
	var label := Label.new()
	root.add_child(label)
	var failed := false
	for size in [Vector2i(1920, 1080), Vector2i(1823, 1025), Vector2i(2560, 1440), Vector2i(3840, 2160), Vector2i(1920, 1080)]:
		root.size = size
		await process_frame
		await process_frame
		var font := label.get_theme_font("font") as FontFile
		var s := root.get_final_transform().x.x
		var ok: bool = root.size == size and font != null and font == game.ui_font and is_equal_approx(font.oversampling, s) and absf(s - size.y / 270.0) < 0.01
		print("FONT ", "PASS" if ok else "FAIL", " ", root.size, " scale=", s, " oversampling=", game.ui_font.oversampling)
		failed = failed or not ok
	quit(1 if failed else 0)
