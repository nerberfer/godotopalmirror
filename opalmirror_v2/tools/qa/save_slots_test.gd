extends SceneTree
## The three save files: an old game's progress and run log become Save 1 (the old files untouched), saves are kept
## apart, wins and boss kills are counted (developer runs aren't), keys this version doesn't know survive, a deleted
## save is empty and leaves the others alone, an unreadable one is set aside. Then the title screen, by its buttons.
## Usage: godot --headless --path . -s tools/qa/save_slots_test.gd
## Under xvfb (--rendering-driver opengl3 --resolution 2560x1440) it saves pictures to QA_OUT (default /tmp/saves).
const SaveSlots := preload("res://scripts/Important/save_slots.gd")
const RunLog := preload("res://scripts/Important/run_log.gd")
const DIR := "user://saves_slots_test"
const OLD := "user://runs_old_test.json"
var _g
var _fail := false
var _started := false


func _check(name: String, ok: bool, info: String = "") -> void:
	print("SAVES %s %s %s" % ["PASS" if ok else "FAIL", name, info])
	_fail = _fail or not ok


func _process(_d: float) -> bool:
	_g = root.get_node_or_null("Game")
	if _g != null and not _started:
		_started = true
		_run()
	return false


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _wipe(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for d in DirAccess.get_directories_at(path):
		_wipe(path + "/" + d)
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path + "/" + f)
	DirAccess.remove_absolute(path)


func _shot(what: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var out := OS.get_environment("QA_OUT") if OS.has_environment("QA_OUT") else "/tmp/saves"
	DirAccess.make_dir_recursive_absolute(out)
	await _wait(4)
	root.get_texture().get_image().save_png("%s/%s.png" % [out, what])


func _run() -> void:
	await _wait(3)
	_check("tests keep off the real saves", SaveSlots.dir == "user://saves_qa" and _g.slot == 0)
	_wipe(DIR)
	_wipe(DIR + "_new")
	SaveSlots.dir = DIR

	SaveSlots.bring_over(0, 1, "user://no_such_log.json")
	_check("nothing played before: no save is made", not DirAccess.dir_exists_absolute(DIR))
	var old := JSON.stringify({"version": 1, "runs": [
		{"date": "2026-12-23 20:00:00", "end": "won", "class": "guardian", "floor": 6, "time": 3000.0, "bosses": ["sentry_boss", "toad_boss"]},
		{"date": "2026-12-22 20:00:00", "end": "won", "dev": true, "class": "arcanist", "floor": 6, "time": 600.0, "bosses": ["opal_boss"]},
		{"date": "2026-12-21 20:00:00", "end": "died", "class": "guardian", "floor": 3, "time": 900.0, "bosses": ["sentry_boss"]}]})
	var f := FileAccess.open(OLD, FileAccess.WRITE)
	f.store_string(old)
	f.close()
	SaveSlots.bring_over(6, 13, OLD)
	var d := SaveSlots.read(1)
	_check("old progress is in Save 1", int(d.get("best_floor", 0)) == 6 and int(d.get("best_level", 0)) == 13 and int(d.runs) == 2 and SaveSlots.wins(d) == 1, str(d))
	_check("...with its boss kills, developer runs left out", int(d.bosses.guardian.sentry_boss) == 2 and not d.bosses.has("arcanist"))
	_check("...started on the first run's day", d.created == "2026-12-21 20:00:00")
	_check("the old log is untouched", FileAccess.get_file_as_string(OLD) == old)
	SaveSlots.bring_over(9, 20, OLD)
	_check("it only happens once", int(SaveSlots.read(1).best_floor) == 6 and SaveSlots.read(2).is_empty())

	change_scene_to_file("res://scenes/main_menu.tscn")
	await _wait(20)
	var m = current_scene
	_check("the title opens on the saves", m._saves.visible and _g.slot == 0)
	_check("Save 1 says what it holds", m._save_list.rows[0].info.text.begins_with("Floor 6  ·  2 runs  ·  1 win  ·  1 h 15 min"), m._save_list.rows[0].info.text)
	var hall = get_first_node_in_group("Hub")
	var pl = get_first_node_in_group("Player")
	_check("the hub is behind it, nobody playing", hall != null and pl.held and not _g.hub and not m._hud.visible and not pl.camera.current)
	await _shot("1_saves")
	m._save_list.rows[0].button.pressed.emit()
	_check("a pick hands over the hall that stands there, at once", get_first_node_in_group("Hub") == hall and current_scene == hall.get_viewport().get_parent().get_parent() and not pl.held)
	await _wait(30)
	await create_timer(1.6).timeout
	_check("...and the view ends in your eyes, the menu gone", not is_instance_valid(m) and pl.camera.current and pl.viewmodel.visible and pl.viewmodel.offset.y == 0.0 and pl.is_on_floor())
	_check("its pedestals are this save's", hall.figures.size() == 9 and hall.figures["toad_boss"].tag.text != "" and hall.figures["scarab_boss"].tag.text == "", hall.figures["toad_boss"].tag.text)
	_check("picking one starts in the hub", _g.slot == 1 and _g.best_floor == 6 and _g.hub and get_first_node_in_group("Hub") != null)
	_check("its past runs came along", RunLog.runs().size() == 3)
	await _shot("2_hub")
	var hud = get_first_node_in_group("HUD")
	hud._open_pause()
	await _wait(2)
	hud._pause_panel.list.rows[2].button.pressed.emit()
	await _wait(20)
	m = current_scene
	_check("Change Save leads back to the saves", _g.slot == 0 and not _g.hub and not paused and m._saves.visible)

	m._save_list.rows[1].button.pressed.emit()
	await _wait(30)
	await create_timer(1.0).timeout
	_check("...with empty pedestals", get_first_node_in_group("Hub").figures.values().all(func(s): return s.tag.text == ""))
	_check("an empty save starts fresh", _g.slot == 2 and _g.best_floor == 0 and RunLog.runs().is_empty() and not SaveSlots.read(2).is_empty())
	_g.progress["from_the_future"] = {"x": 1}
	_g.start_run_as("grappler")
	await _wait(30)
	_g.floor_num = 2
	_g.boss_beaten("toad_boss")
	_check("a boss kill is written at once", int(SaveSlots.read(2).bosses.grappler.toad_boss) == 1 and SaveSlots.read(2).met == ["toad_boss"])
	_g._record_best()
	_g._log_run("won")
	_g.to_menu()
	await _wait(20)
	m = current_scene
	d = SaveSlots.read(2)
	_check("a win counts, for its class", int(d.wins.grappler) == 1 and int(d.runs) == 1 and int(d.best_floor) == 2 and float(d.time) > 0.0)
	_check("keys from a newer version survive", d.has("from_the_future"))
	_check("the title closes the save", _g.slot == 0)
	_check("the other save is as it was", int(SaveSlots.read(1).best_floor) == 6 and int(SaveSlots.read(1).runs) == 2)

	m._save_list.set_hot(1)
	m._save_list.rows[1].del.pressed.emit()
	await _wait(2)
	_check("deleting asks first", m._save_list.rows[1].yes.visible and not SaveSlots.read(2).is_empty())
	await _shot("3_delete")
	m._save_list.rows[1].button.pressed.emit()
	_check("a click on the row while it asks does nothing", _g.slot == 0)
	m._save_list.rows[1].no.pressed.emit()
	_check("No keeps it", not SaveSlots.read(2).is_empty() and not m._save_list.asking())
	m._save_list.rows[1].del.pressed.emit()
	m._save_list.rows[1].yes.pressed.emit()
	_check("Yes empties it and only it", SaveSlots.read(2).is_empty() and m._save_list.rows[1].info.text == "New game" and not SaveSlots.read(1).is_empty())
	_check("its files are set aside", FileAccess.file_exists(DIR + "/save_2_deleted/progress.json"))

	SaveSlots.write(3, SaveSlots.fresh())
	f = FileAccess.open(DIR + "/save_3/progress.json", FileAccess.WRITE)
	f.store_string("{ broken")
	f.close()
	_check("an unreadable save is set aside", SaveSlots.read(3).is_empty() and FileAccess.file_exists(DIR + "/save_3/progress.json.broken"))
	_wipe(DIR)
	DirAccess.remove_absolute(OLD)
	print("SAVES ", "FAILED" if _fail else "OK")
	quit(1 if _fail else 0)
