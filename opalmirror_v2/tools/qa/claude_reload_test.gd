extends SceneTree
## The F2 console applying a fix: the game must keep drawing while the fix is compile-checked, a
## fix to a game script reloads live, one to the console's own scripts waits for a restart (it used
## to crash the game), a broken fix reloads nothing, and Undo puts every file back.
## Edits real scripts and restores them at the end; after a crash, check git status.
##   xvfb-run -a godot --path . --rendering-driver opengl3 -s res://tools/qa/claude_reload_test.gd

const GAME_SCRIPT := "res://scripts/Player/melee_combo.gd"
const OWN := ["res://scripts/Dev/claude_console.gd", "res://scripts/Dev/claude_process.gd", "res://scripts/Dev/live_reload.gd"]
const MAX_FRAME_MS := 1000      # the check itself takes 3 s or more

var _con: Node
var _orig := {}
var _f := 0
var _step := 0
var _last := 0
var _worst := 0
var _fails := 0


func _process(_d: float) -> bool:
	_f += 1
	var now := Time.get_ticks_msec()
	if _f == 1:
		change_scene_to_file("res://scenes/main_menu.tscn")
	if _f < 30:
		return false
	if _con == null:
		_con = root.get_node("ClaudeConsole")
		if not _con.enabled:
			print("FAIL: the console is off (needs a display: xvfb-run)")
			quit(1)
			return true
		for p in [GAME_SCRIPT] + OWN:
			_orig[p] = FileAccess.get_file_as_string(p)
		load(GAME_SCRIPT)
		_con.open()
	if _step > 0:
		_worst = maxi(_worst, now - _last)
	if _con._check_thread == null:
		_next()
	_last = Time.get_ticks_msec()
	return false


func _next() -> void:
	var chat: String = _con._log.get_parsed_text()
	match _step:
		0:
			_fix({GAME_SCRIPT: "\nvar qa_new_var := 1\n"})
		1:
			_expect("Fix live: melee_combo.gd" in chat, "a game script reloads live")
			var edits := {}
			for p in OWN:
				# a new variable at the top shifts everything, which is what crashed
				edits[p] = "\nvar qa_new_var := 1\n"
			_fix(edits)
		2:
			_expect("own scripts" in chat, "the console's own scripts wait for a restart")
			_fix({GAME_SCRIPT: "\nfunc qa_broken(:\n"})
		3:
			_expect("doesn't compile" in chat, "a broken fix isn't applied")
			_con._undo()
		4, 5:
			_con._undo()
		6:
			var same := true
			for p in _orig:
				same = same and FileAccess.get_file_as_string(p) == _orig[p]
			_expect(same, "Undo puts every file back")
			_expect("Undo live: melee_combo.gd" in chat, "Undo reloads")
			_expect(not _con._working() and not _con._send_btn.disabled, "the console is ready again")
			_expect(_worst < MAX_FRAME_MS, "no freeze (longest frame %d ms)" % _worst)
		_:
			for p in _orig:
				var f := FileAccess.open(p, FileAccess.WRITE)
				f.store_string(_orig[p])
				f.close()
			print("claude_reload_test: %s" % ("OK" if _fails == 0 else "%d FAILED" % _fails))
			quit(1 if _fails else 0)
	_step += 1


## What a Fix reply does: snapshot, Claude's edits, end of turn.
func _fix(edits: Dictionary) -> void:
	_con._turn_mode = "fix"
	_con._fix_before = _con._reload.snapshot()
	for p in edits:
		var src := FileAccess.get_file_as_string(p)
		var f := FileAccess.open(p, FileAccess.WRITE)
		var at := src.find("\nvar ")
		f.store_string(src.insert(at, edits[p]))
		f.close()
	_con._finish_turn({"subtype": "success"})


func _expect(ok: bool, what: String) -> void:
	print("%s: %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails += 1
