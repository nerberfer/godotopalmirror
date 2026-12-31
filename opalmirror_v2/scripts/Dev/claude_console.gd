extends CanvasLayer
## Autoload "ClaudeConsole": an in-game chat with Claude Code for reporting bugs mid-run.
## Dev only: it switches itself on only when the game runs from the Godot editor, and does
## nothing in exported builds. F2 opens it (the game pauses), Esc or F2 closes it.
##
## Two modes:
##   Ask  Claude can read the project and use the Jira connector, but cannot change files.
##   Fix  Claude can also edit files. When it finishes, changed scripts are compile-checked
##        and reloaded into the running game, and "Undo fix" puts the old files back.
## The first message after opening the console attaches a screenshot, the run state and
## recent errors. Setup and details: CLAUDE_CONSOLE.md.

const ClaudeProcess := preload("res://scripts/Dev/claude_process.gd")
const LiveReload := preload("res://scripts/Dev/live_reload.gd")
const GitPush := preload("res://scripts/Dev/git_push.gd")

const TOGGLE_KEY := KEY_F2
const CONFIG_PATH := "user://claude_console.cfg"
const REPORT_DIR := "res://.claude_reports"     # inside the project so Claude can Read it; git-ignored
const MAX_REPORTS := 20
## MCP names the Atlassian connector usually gets. Allowing a name that doesn't exist is harmless;
## the real one is learned from Claude's tool list (see _on_session_tools) and saved.
const JIRA_GUESSES := ["mcp__claude_ai_Atlassian", "mcp__claude_ai_Atlassian_Rovo", "mcp__atlassian", "mcp__Atlassian"]

const C_TEXT := Color(0.93, 0.9, 0.84)
const C_DIM := Color(0.62, 0.6, 0.66)
const C_ACCENT := Color(0.55, 0.9, 0.95)
const C_USER := Color(1.0, 0.82, 0.5)
const C_GOOD := Color(0.55, 0.95, 0.6)
const C_BAD := Color(1.0, 0.5, 0.45)
const C_PANEL := Color(0.06, 0.05, 0.09, 0.96)

var enabled := false
var mode := "ask"

var _claude: ClaudeProcess
var _reload: LiveReload
var _logger = null              # console_logger.gd (Godot 4.5+), recent output for reports
var _cfg := ConfigFile.new()
var _exe := ""

var _root: Control
var _log: RichTextLabel
var _entry: LineEdit
var _send_btn: Button
var _stop_btn: Button
var _ask_btn: Button
var _fix_btn: Button
var _attach: CheckBox
var _status: Label
var _floor_btn: Button
var _undo_btn: Button
var _push_btn: Button
var _pip: Control                 # claude_pip.gd: the indicator beside the floor bar
var _thumb: TextureRect          # the screenshot that goes with the next message
var _report_info: Label

var _was_paused := false
var _pad_closed := -100            # process frame the pad last closed the console
var _prev_mouse := Input.MOUSE_MODE_VISIBLE
var _shot: Image = null          # the game as it looked when the console opened
var _turn_mode := ""             # mode of the reply in progress
var _turn_text := ""             # Claude's text in the reply in progress
var _fix_before: Dictionary = {} # project snapshot taken before a Fix reply
var _fixes: Array = []           # [{before, changed}] newest last, for Undo
var _restart_after_turn := false
var _busy_since := 0             # Time.get_ticks_msec() when the reply in progress started
var _activity := "Thinking"      # what Claude is doing now, for the status line
var _git: GitPush = null         # commit & push (git_push.gd); made on first use
var _push_files: Array = []      # files the commit in progress will contain
var _push_branch := ""         # the branch announced for that commit: the push refuses any other (the checkout can change meanwhile)
var _push_thread: Thread = null  # runs commit, pull --rebase and push off the main thread
var _check_thread: Thread = null # finds and compile-checks a fix's changes off the main thread
const QUIET_WARN := 90           # seconds with no output before suggesting Stop


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	# "editor" is set when the game runs from the Godot editor (F5/F6), never in exports.
	enabled = OS.has_feature("editor") and DisplayServer.get_name() != "headless"
	if not enabled:
		set_process(false)
		set_process_input(false)
		return
	_cfg.load(CONFIG_PATH)
	if ClassDB.class_exists("Logger"):
		_logger = load("res://scripts/Dev/console_logger.gd").new()
		OS.add_logger(_logger)
	_reload = LiveReload.new()
	_claude = ClaudeProcess.new()
	_claude.text.connect(_on_text)
	_claude.tool.connect(_on_tool)
	_claude.turn_done.connect(_on_turn_done)
	_claude.failed.connect(_on_failed)
	_claude.session_tools.connect(func(names: Array):
		for n in names:
			_learn_mcp(str(n)))
	_build_ui()
	_set_mode("ask")
	_say_dim("Claude console. Ask mode reads the project and Jira but changes nothing. Fix mode can edit files; fixes reload into the game. F2 or Esc closes.")


func _exit_tree() -> void:
	if _claude:
		_claude.stop()
	if _push_thread:
		_push_thread.wait_to_finish()   # don't quit mid-push
	if _check_thread:
		_check_thread.wait_to_finish()


func _process(_delta: float) -> void:
	_claude.poll()
	if _working():
		_show_working()


## A reply is in progress, or its fix is still being checked.
func _working() -> bool:
	return _claude.busy or _check_thread != null


## While Claude works: an animated status line in the panel, and with the panel closed a small
## segment beside the floor bar (claude_pip.gd), so it's always clear whether it's still going.
func _show_working() -> void:
	var now := Time.get_ticks_msec()
	var secs := int((now - _busy_since) / 1000.0)
	var quiet := int((now - _claude.last_output_ms) / 1000.0) if _claude.busy else 0
	var line := "%s%s  %ds" % [_activity, ".".repeat(1 + int(now / 400.0) % 3), secs]
	var col := C_ACCENT
	if quiet >= QUIET_WARN:
		line = "No word from Claude for %ds. Press Stop if it seems stuck." % quiet
		col = C_BAD
	_status.text = line
	_status.add_theme_color_override("font_color", col)
	if _root.visible:
		_pip.set_state("")
	else:
		_pip.set_state("quiet" if quiet >= QUIET_WARN else "work", secs)


func _input(event: InputEvent) -> void:
	# (a few frames past a pad close too: B's real button and its "quit" action arrive
	# separately, and the second must not open the pause menu)
	var just_closed := Engine.get_process_frames() - _pad_closed <= 3
	if (_root.visible or just_closed) and _pad_event(event):
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k := event as InputEventKey
	if k.physical_keycode == TOGGLE_KEY:
		if _root.visible:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()
	elif _root.visible and k.physical_keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
	elif _root.visible and not _entry.has_focus():
		_entry.grab_focus()      # typing goes to the console, never to the paused game


## While the console is open the controller belongs to it: B or Start closes it, and no
## other pad button or pad-made action reaches the paused game underneath (Drayton, Dec 18
## 2026: Start or B opened the pause menu under the console, and closing one restored the
## other's pause and mouse state, leaving a frozen game with a cursor). A, X and the sticks
## still drive the cursor through Gamepad, which reads the pad directly.
func _pad_event(event: InputEvent) -> bool:
	var pad := event is InputEventJoypadButton or event is InputEventJoypadMotion \
			or event.device == Gamepad.CURSOR_DEVICE and not (event is InputEventMouse)
	if not pad:
		return false
	get_viewport().set_input_as_handled()
	var back: bool = event.is_action_pressed("quit") or (event is InputEventJoypadButton \
			and event.pressed and event.button_index in [JOY_BUTTON_B, JOY_BUTTON_START])
	if back and _root.visible:
		close()
		_pad_closed = Engine.get_process_frames()
	return true


# ---------------- open / close ----------------

func open() -> void:
	if _root.visible:
		return
	_shot = get_viewport().get_texture().get_image()   # before the panel covers the game
	_was_paused = get_tree().paused
	_prev_mouse = Input.mouse_mode
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_root.visible = true
	_pip.set_state("")
	_attach.button_pressed = true
	_show_report_preview()
	_entry.grab_focus()


func close() -> void:
	if not _root.visible:
		return
	_root.visible = false
	get_tree().paused = _was_paused
	Input.mouse_mode = _prev_mouse


# ---------------- sending ----------------

func _send() -> void:
	var t := _entry.text.strip_edges()
	if t == "":
		return
	if _claude.busy:
		_say_dim("Claude is still working on your last message. Wait for it, or press Stop.")
		return
	if _check_thread != null:
		_say_dim("Still checking the last fix. Send again in a moment.")
		return
	if not _ensure_claude():
		return
	_entry.clear()
	_say("[color=#%s]You:[/color] %s" % [C_USER.to_html(false), _esc(t)])
	var msg := "[In-game console, %s mode]\n%s" % [mode.to_upper(), t]
	if _attach.button_pressed:
		msg += "\n\n" + _make_report()
		_attach.button_pressed = false
	_turn_mode = mode
	_turn_text = ""
	if mode == "fix":
		_fix_before = _reload.snapshot()
	_claude.mode = mode
	msg = _fit_message(msg)
	if _claude.send(msg):
		_busy_since = Time.get_ticks_msec()
		_activity = "Thinking"
		_set_busy(true, "Thinking...")


func _ensure_claude() -> bool:
	if _exe == "":
		_exe = ClaudeProcess.find_exe(str(_cfg.get_value("console", "claude_path", "")))
		if _exe == "":
			_say_bad("Claude Code isn't installed, or wasn't found. Install it, sign in once in a terminal (run: claude), then try again. If it's installed somewhere unusual, set claude_path in %s. See CLAUDE_CONSOLE.md." % ProjectSettings.globalize_path(CONFIG_PATH))
			return false
		_claude.exe = _exe
	var allow: Array = JIRA_GUESSES.duplicate()
	for p in _cfg.get_value("console", "mcp_allow", []):
		if not p in allow:
			allow.append(p)
	_claude.extra_allow = allow
	return true


func _stop() -> void:
	if not _claude.busy:
		return
	_claude.stop()
	_say_dim("Stopped.")
	_finish_turn({})


func _new_chat() -> void:
	if _check_thread != null:
		return
	_claude.stop()
	_claude.session_id = ""
	_log.clear()
	_set_busy(false)
	_say_dim("New conversation.")
	_attach.button_pressed = true


func _set_mode(m: String) -> void:
	if _working():
		_ask_btn.button_pressed = mode == "ask"
		_fix_btn.button_pressed = mode == "fix"
		return
	if m != mode and _claude.is_running():
		_claude.stop()      # the next message restarts it with --resume and the new tools
	mode = m
	_ask_btn.button_pressed = m == "ask"
	_fix_btn.button_pressed = m == "fix"
	_status.text = "Claude may edit files. Changed scripts reload into the game." if m == "fix" else "Claude reads the project and Jira. It changes nothing."
	_status.add_theme_color_override("font_color", C_BAD if m == "fix" else C_DIM)


# ---------------- Claude's replies ----------------

func _on_text(t: String) -> void:
	_turn_text += t + "\n"
	_say("[color=#%s]Claude:[/color] %s" % [C_ACCENT.to_html(false), _esc(t.strip_edges())])
	_activity = "Still working"


func _on_tool(tool_name: String, detail: String) -> void:
	_learn_mcp(tool_name)
	var verb: String = {"Read": "Reading", "Grep": "Searching", "Glob": "Listing", "Edit": "Editing", "Write": "Writing"}.get(tool_name, "")
	var shown := ("%s %s" % [verb, detail]) if verb != "" else ("Using %s %s" % [tool_name.get_slice("__", 2) if tool_name.begins_with("mcp__") else tool_name, detail])
	_say_dim("  - " + _esc(shown.strip_edges()))
	_activity = shown.strip_edges().left(40)


func _on_turn_done(d: Dictionary) -> void:
	if d.get("is_error", false) or str(d.get("subtype", "success")) != "success":
		var why := str(d.get("result", d.get("subtype", "error")))
		_say_bad("Claude Code reported an error: " + _esc(why))
		if "login" in why.to_lower() or "auth" in why.to_lower():
			_say_bad("Sign in once by running claude in a terminal, then try again.")
	_finish_turn(d)


func _on_failed(message: String) -> void:
	_say_bad(_esc(message))
	_finish_turn({})


func _finish_turn(d: Dictionary) -> void:
	var ok: bool = not d.is_empty() and not d.get("is_error", false) and str(d.get("subtype", "success")) == "success"
	var before := _fix_before
	_fix_before = {}
	if _turn_mode == "fix" and not before.is_empty():
		_apply_fix(before, ok)     # goes on to _end_turn once the fix is checked
	else:
		_end_turn(ok)


func _end_turn(ok: bool) -> void:
	_set_busy(false)
	_notify(ok)
	var hint := _turn_text.to_lower()
	if "reload: floor" in hint:
		_floor_btn.add_theme_color_override("font_color", C_GOOD)
		_say_dim("Claude suggests rebuilding the floor: press Reload floor.")
	elif "reload: restart" in hint:
		_say_dim("Claude says this fix needs a game restart (stop and press F5).")
	var commit_msg := _line_after(_turn_text, "COMMIT:")
	var was_commit := _turn_mode == "commit"
	_turn_mode = ""
	if was_commit:
		if ok and commit_msg != "":
			_start_push(commit_msg)
		else:
			_push_files = []
			_say_bad("Nothing was committed: Claude didn't write a commit message. Press Commit & push to try again.")
	elif ok and _line_after(_turn_text, "PUSH:") != "":
		_request_push.call_deferred()     # the person asked Claude to commit and push
	if _restart_after_turn:
		_restart_after_turn = false
		_claude.stop()      # picks up newly found Jira tools on the next message


## Marks the floor bar segment while the panel is closed; it stays until the panel opens.
func _notify(ok: bool) -> void:
	_pip.set_state("" if _root.visible else ("done" if ok else "error"))


func _apply_fix(before: Dictionary, ok: bool) -> void:
	_check(func() -> Dictionary: return LiveReload.diff(before, _reload.snapshot()),
		func(changed: Dictionary, errors: Dictionary):
			if not changed.is_empty():
				var old := {}
				for p in changed:
					if before.has(p):
						old[p] = before[p]
				_fixes.append({"before": old, "changed": changed})
				_report_reload(_reload.apply(changed, errors), "Fix")
			_end_turn(ok))


## Compile-checks changed files on a thread, so the game keeps running meanwhile (Drayton, Dec 24
## 2026: it froze for a couple of seconds as each fix went in). find_changes also runs on the thread
## and returns the files as LiveReload.diff does; then_apply gets them and the compile errors on the
## main thread. Everything that would start other work waits until then (_working).
func _check(find_changes: Callable, then_apply: Callable) -> void:
	_busy_since = Time.get_ticks_msec()
	_activity = "Checking the fix"
	_set_busy(true, "Checking the fix...")
	_stop_btn.disabled = true
	_check_thread = Thread.new()
	_check_thread.start(func():
		var changed: Dictionary = find_changes.call()
		_checked.call_deferred(changed, _reload.check_scripts(changed.keys()), then_apply))


func _checked(changed: Dictionary, errors: Dictionary, then_apply: Callable) -> void:
	_check_thread.wait_to_finish()
	_check_thread = null
	then_apply.call(changed, errors)


func _undo() -> void:
	if _fixes.is_empty() or _working():
		return
	var last: Dictionary = _fixes.pop_back()
	var undone := _reload.restore(last.before, last.changed)
	_check(func() -> Dictionary: return undone,
		func(changed: Dictionary, errors: Dictionary):
			_report_reload(_reload.apply(changed, errors), "Undo")
			_set_busy(false)
			_pip.set_state(""))
	if _claude.session_id != "":
		const NOTE := "[I undid your last fix: the files are back as they were.] "
		if not _entry.text.begins_with(NOTE):
			_say_dim("(Claude will be told about the undo with your next message.)")
			_entry.text = NOTE + _entry.text


# ---------------- commit & push ----------------
# Claude has no shell, so the console runs git itself (git_push.gd). Pressing Commit & push (or
# asking Claude to, which ends its reply with "PUSH: now") collects the changed project text
# files, saves their diff for Claude to read and asks it for a commit message ("COMMIT: ..."),
# then commits just those files, rebases onto the remote branch and pushes.

func _request_push() -> void:
	if _working() or _push_thread != null:
		return
	if not _ensure_claude():
		return
	if _git == null:
		_git = GitPush.new(str(_cfg.get_value("console", "git_path", "")))
	if _git.git == "":
		_say_bad("git wasn't found. Install GitHub Desktop or Git, or set git_path in %s." % ProjectSettings.globalize_path(CONFIG_PATH))
		return
	var p := _git.pending()
	if p.error != "":
		_say_bad("git status failed: " + _esc(str(p.error).strip_edges()))
		return
	if not p.skipped.is_empty():
		_say_dim("Left out (generated or not project text): %s" % _esc(", ".join(p.skipped.slice(0, 6)) + (" ..." if p.skipped.size() > 6 else "")))
	if p.files.is_empty():
		_say_dim("Nothing to commit: no changed scripts, scenes or other project text files.")
		return
	var b := _git.branch()
	if b in GitPush.PROTECTED:
		_say_bad("You're on '%s'. The console only pushes to your own branch: switch in GitHub Desktop first." % b)
		return
	_push_files = p.files
	_push_branch = b
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var dir := REPORT_DIR.path_join(stamp + "_commit")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	_prune_reports()
	var diff_path := dir.path_join("changes.diff")
	_write(diff_path, _git.diff(_push_files))
	_say("[color=#%s]Commit & push to %s:[/color] %s" % [C_USER.to_html(false), b, _esc(", ".join(_push_files))])
	var msg := "[In-game console, COMMIT]\nI'm committing and pushing these files to %s: %s\nTheir diff is in %s. Read it, then reply with one short sentence on what the commit holds and, as your last line, `COMMIT: <commit message>`." % [b, ", ".join(_push_files), diff_path.trim_prefix("res://")]
	_turn_mode = "commit"
	_turn_text = ""
	_claude.mode = mode
	msg = _fit_message(msg)
	if _claude.send(msg):
		_busy_since = Time.get_ticks_msec()
		_activity = "Writing the commit message"
		_set_busy(true, "Writing the commit message...")
	else:
		_turn_mode = ""
		_push_files = []


func _start_push(message: String) -> void:
	var files := _push_files
	var branch := _push_branch
	_push_files = []
	_push_branch = ""
	_say_dim("Committing and pushing...")
	_push_btn.disabled = true
	_status.text = "Pushing to GitHub..."
	_status.add_theme_color_override("font_color", C_ACCENT)
	var g := _git
	_push_thread = Thread.new()
	_push_thread.start(func(): _push_done.call_deferred(g.commit_and_push(files, message, branch)))


func _push_done(r: Dictionary) -> void:
	_push_thread.wait_to_finish()
	_push_thread = null
	_push_btn.disabled = false
	_set_mode(mode)
	for line in r.log:
		if r.ok:
			_say("[color=#%s]%s[/color]" % [C_GOOD.to_html(false), _esc(str(line))])
		else:
			_say_bad(_esc(str(line)))
	_notify(r.ok)


## The text after the last line starting with tag ("" if there's none).
static func _line_after(text: String, tag: String) -> String:
	var found := ""
	for l in text.split("\n"):
		var s := l.strip_edges().trim_prefix("`").trim_suffix("`")
		if s.begins_with(tag):
			found = s.substr(tag.length()).strip_edges()
	return found


func _report_reload(r: Dictionary, what: String) -> void:
	if not r.errors.is_empty():
		for p in r.errors:
			_say_bad("%s not applied: %s doesn't compile.\n%s" % [what, str(p).get_file(), _esc(str(r.errors[p]))])
		_say_dim("Nothing was reloaded. Ask Claude to fix the error, or press Undo fix.")
		_entry.text = "The fix doesn't compile: " + str(r.errors.values()[0]).get_slice("\n", 0)
		return
	var names: Array = []
	for p in r.reloaded:
		names.append(str(p).get_file())
	if not names.is_empty():
		_say("[color=#%s]%s live: %s[/color]" % [C_GOOD.to_html(false), what, ", ".join(names)])
	if not r.needs_restart.is_empty():
		var own: Array = []
		for p in r.needs_restart:
			own.append(str(p).get_file())
		_say_dim("%s changed this console's own scripts (%s): stop the game and press F5 to get it." % [what, ", ".join(own)])
	if not r.needs_floor.is_empty():
		var files: Array = []
		for p in r.needs_floor:
			files.append(str(p).get_file())
		_say_dim("%s changed %s: press Reload floor to see it." % [what, ", ".join(files)])
		_floor_btn.add_theme_color_override("font_color", C_GOOD)


## Learns the real MCP server name of the Jira connector from Claude's tool list.
func _learn_mcp(tool_name: String) -> void:
	if not tool_name.begins_with("mcp__") or not "atlassian" in tool_name.to_lower():
		return
	var prefix := tool_name.left(tool_name.rfind("__"))
	var saved: Array = _cfg.get_value("console", "mcp_allow", [])
	if prefix in saved or prefix in JIRA_GUESSES:
		return
	saved.append(prefix)
	_cfg.set_value("console", "mcp_allow", saved)
	_cfg.save(CONFIG_PATH)
	_restart_after_turn = true
	_say_dim("Found the Jira connector as %s; it's allowed from your next message." % prefix)


func _replay_floor() -> void:
	var g = get_node_or_null("/root/Game")
	if g == null or not g.has_method("replay_floor") or get_tree().current_scene == null:
		return
	_floor_btn.remove_theme_color_override("font_color")
	close()
	g.replay_floor()


# ---------------- bug report ----------------

## Saves a screenshot, the run state and recent output into REPORT_DIR and returns the text
## that goes into the message (file paths are relative to the project folder).
func _make_report() -> String:
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var dir := REPORT_DIR.path_join(stamp)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	_prune_reports()
	var lines: Array = ["Game report, captured when the console opened (the game is paused):"]
	if _shot:
		var img := _shot.duplicate() as Image
		if img.get_width() > 1280:
			img.resize(1280, int(1280.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_NEAREST)
		var shot_path := dir.path_join("screenshot.png")
		if img.save_png(shot_path) == OK:
			lines.append("- Screenshot: %s (use Read to look at it)" % shot_path.trim_prefix("res://"))
	var st := _run_state()
	var state := JSON.stringify(st, "  ")
	var out: String = _logger.recent(10000) if _logger else "(output capture needs Godot 4.5+)"
	_write(dir.path_join("state.json"), state)
	_write(dir.path_join("output.log"), out)
	# Only paths and a short summary go into the message: on Windows, Godot's stdin pipe to
	# Claude Code holds 4 KB and a longer write is cut off, so Claude never got the message.
	var summary := []
	for key in ["mode", "floor_num", "floor_seed", "floor_theme", "player_class", "health"]:
		if st.has(key):
			summary.append("%s %s" % [key, st[key]])
	lines.append("- Summary: " + ", ".join(summary))
	lines.append("- Run state (player, gear, nearest enemies): %s" % dir.path_join("state.json").trim_prefix("res://"))
	lines.append("- Recent output and errors, newest last: %s" % dir.path_join("output.log").trim_prefix("res://"))
	lines.append("Read those files when they help with my message.")
	return "\n".join(lines)


## Claude Code reads messages from a pipe that Godot can't write more than ~4 KB to at once on
## Windows. A longer message goes into a file under REPORT_DIR, and Claude is told to read it.
func _fit_message(msg: String) -> String:
	if _claude.fits(msg):
		return msg
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var dir := REPORT_DIR.path_join(stamp + "_message")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	_prune_reports()
	var path := dir.path_join("message.md")
	_write(path, msg)
	return "[In-game console, %s mode]\nMy message is long, so it's saved in %s. Read that file first and answer it as my message." % [mode.to_upper(), path.trim_prefix("res://")]


func _run_state() -> Dictionary:
	var s := {"godot": Engine.get_version_info().string}
	var scene := get_tree().current_scene
	s["scene"] = scene.scene_file_path if scene else ""
	var g = get_node_or_null("/root/Game")
	if g:
		s["mode"] = "sandbox" if g.get("sandbox") else "run"
		for key in ["floor_num", "floor_seed", "floor_theme", "player_class", "level", "health", "potions", "coins", "kills"]:
			s[key] = g.get(key)
		s["skills"] = (g.get("perks") as Dictionary).keys() if g.get("perks") is Dictionary else []
		s["boons"] = g.get("boons")
		var eq := {}
		var equipped = g.get("equipped")
		if equipped is Dictionary:
			for slot in equipped:
				eq[slot] = JSON.stringify(equipped[slot]).left(300) if equipped[slot] != null else null
		s["equipped"] = eq
	var player := get_tree().get_first_node_in_group("Player") as Node3D
	if player:
		var p := {"position": _v3(player.global_position), "facing_y_deg": snappedf(player.global_rotation_degrees.y, 0.1)}
		if player is CharacterBody3D:
			p["velocity"] = _v3(player.velocity)
			p["on_floor"] = player.is_on_floor()
		s["player"] = p
		var near: Array = []
		for e in get_tree().get_nodes_in_group("Enemy"):
			if e is Node3D:
				near.append([player.global_position.distance_to(e.global_position), e])
		near.sort_custom(func(a, b): return a[0] < b[0])
		var list: Array = []
		for pair in near.slice(0, 8):
			var e: Node3D = pair[1]
			var info := {"name": e.get("display_name"), "script": e.get_script().resource_path.get_file() if e.get_script() else "",
				"distance": snappedf(pair[0], 0.1), "position": _v3(e.global_position)}
			var hc = e.get("health_component")
			if hc is Object and hc.get("health") != null:
				info["health"] = snappedf(hc.get("health"), 0.1)
			if e.get("elite_traits"):
				info["elite_traits"] = e.get("elite_traits")
			if e.get("is_dead"):
				info["dead"] = true
			list.append(info)
		s["nearest_enemies"] = list
	s["fps"] = Engine.get_frames_per_second()
	return s


static func _v3(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


static func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(text)


func _prune_reports() -> void:
	var abs_dir := ProjectSettings.globalize_path(REPORT_DIR)
	if not FileAccess.file_exists(abs_dir.path_join(".gdignore")):
		_write(REPORT_DIR.path_join(".gdignore"), "")   # keep Godot from importing the screenshots
	var d := DirAccess.open(abs_dir)
	if d == null:
		return
	var dirs := Array(d.get_directories())
	dirs.sort()
	while dirs.size() > MAX_REPORTS:
		var old: String = abs_dir.path_join(dirs.pop_front())
		for f in DirAccess.get_files_at(old):
			DirAccess.remove_absolute(old.path_join(f))
		DirAccess.remove_absolute(old)


# ---------------- UI ----------------

func _say(bbcode: String) -> void:
	_log.append_text(bbcode + "\n")


func _say_dim(text: String) -> void:
	_say("[color=#%s]%s[/color]" % [C_DIM.to_html(false), text])


func _say_bad(text: String) -> void:
	_say("[color=#%s]%s[/color]" % [C_BAD.to_html(false), text])


static func _esc(t: String) -> String:
	return t.replace("[", "[lb]")


func _set_busy(on: bool, status := "") -> void:
	_send_btn.disabled = on
	_stop_btn.disabled = not on
	_ask_btn.disabled = on
	_fix_btn.disabled = on
	_undo_btn.disabled = on or _fixes.is_empty()
	_push_btn.disabled = on or _push_thread != null
	if on:
		_status.text = status
	else:
		_set_mode(mode)


## Bottom console (Drayton picked mockup B): a strip across the bottom of the screen with the
## chat on the left and, on the right, what goes with the next message (the screenshot, the
## report checkbox and a line saying what's in it) above Reload floor and Undo fix.
## Everything is explained in visible text: no hover tooltips.
func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.56
	panel.anchor_bottom = 1.0
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_PANEL
	sb.border_color = Color(0.35, 0.3, 0.45)
	sb.border_width_top = 1
	sb.set_content_margin_all(0)
	panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(panel)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 0)
	panel.add_child(cols)

	# ---- left: chat
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 0)
	cols.add_child(left)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	var head_bg := PanelContainer.new()
	var hb := StyleBoxFlat.new()
	hb.bg_color = Color(0, 0, 0, 0)
	hb.border_color = Color(0.2, 0.17, 0.27)
	hb.border_width_bottom = 1
	hb.content_margin_left = 6
	hb.content_margin_right = 2
	head_bg.add_theme_stylebox_override("panel", hb)
	head_bg.add_child(head)
	left.add_child(head_bg)
	head.add_child(_label("Claude", 10, C_ACCENT))
	_ask_btn = _tab("Ask", func(): _set_mode("ask"))
	head.add_child(_ask_btn)
	_fix_btn = _tab("Fix", func(): _set_mode("fix"))
	head.add_child(_fix_btn)
	var rule := ColorRect.new()          # sets the line below apart from the tabs
	rule.color = Color(0.3, 0.27, 0.39)
	rule.custom_minimum_size = Vector2(1, 9)
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(rule)
	# What the selected mode does, or what Claude is doing while it works. Plain text, not a
	# button: Drayton read the old per-tab labels ("read only") as clickable.
	_status = _label("", 7, C_DIM)
	_status.clip_text = true
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_status)
	head.add_child(_flat_button("New chat", _new_chat))
	head.add_child(_flat_button("X", close))

	var chat := MarginContainer.new()
	chat.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		chat.add_theme_constant_override("margin_" + side, 6 if side != "top" else 4)
	left.add_child(chat)
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.focus_mode = Control.FOCUS_NONE
	_log.add_theme_font_size_override("normal_font_size", Game.font_px(8))
	_log.add_theme_color_override("default_color", C_TEXT)
	chat.add_child(_log)

	var row_m := MarginContainer.new()
	for side in ["left", "right", "bottom"]:
		row_m.add_theme_constant_override("margin_" + side, 6)
	left.add_child(row_m)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row_m.add_child(row)
	_entry = LineEdit.new()
	_entry.placeholder_text = "Describe the bug, or ask something..."
	_entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entry.add_theme_font_size_override("font_size", Game.font_px(9))
	_entry.text_submitted.connect(func(_t): _send())
	row.add_child(_entry)
	_send_btn = _button("Send", _send)
	row.add_child(_send_btn)
	_stop_btn = _button("Stop", _stop)
	_stop_btn.disabled = true
	row.add_child(_stop_btn)

	# ---- right: the report that goes with the next message, and the floor tools
	var side_bg := PanelContainer.new()
	var sbs := StyleBoxFlat.new()
	sbs.bg_color = Color(0, 0, 0, 0)
	sbs.border_color = Color(0.2, 0.17, 0.27)
	sbs.border_width_left = 1
	sbs.set_content_margin_all(6)
	side_bg.add_theme_stylebox_override("panel", sbs)
	side_bg.custom_minimum_size.x = 118
	cols.add_child(side_bg)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 3)
	side_bg.add_child(side)
	side.add_child(_label("WITH NEXT MESSAGE", 7, C_DIM))
	_thumb = TextureRect.new()
	_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_thumb.custom_minimum_size = Vector2(105, 59)
	side.add_child(_thumb)
	_attach = CheckBox.new()
	_attach.text = "Send this report"
	_attach.add_theme_font_size_override("font_size", Game.font_px(8))
	_attach.add_theme_color_override("font_color", C_TEXT)
	_attach.focus_mode = Control.FOCUS_NONE
	_attach.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_attach.add_theme_constant_override("h_separation", 4)
	# every variant: the text is placed after the widest of them
	for icon in ["unchecked", "unchecked_disabled", "checked", "checked_disabled", "radio_unchecked", "radio_unchecked_disabled", "radio_checked", "radio_checked_disabled"]:
		_attach.add_theme_icon_override(icon, _box_tex(icon.trim_prefix("radio_").begins_with("checked")))
	_attach.toggled.connect(func(on: bool): _thumb.modulate.a = 1.0 if on else 0.3)
	side.add_child(_attach)
	_report_info = _label("", 7, C_DIM)
	_report_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_report_info.custom_minimum_size.x = 105
	side.add_child(_report_info)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(fill)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 3)
	side.add_child(tools)
	_floor_btn = _button("Reload floor", _replay_floor)
	_floor_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(_floor_btn)
	_undo_btn = _button("Undo fix", _undo)
	_undo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_undo_btn.disabled = true
	tools.add_child(_undo_btn)
	_push_btn = _button("Commit & push", _request_push)
	side.add_child(_push_btn)

	_pip = load("res://scripts/Dev/claude_pip.gd").new()
	add_child(_pip)


## The screenshot and a line on what the report holds, shown when the console opens.
func _show_report_preview() -> void:
	_thumb.texture = ImageTexture.create_from_image(_shot) if _shot else null
	_thumb.modulate.a = 1.0 if _attach.button_pressed else 0.3
	var bits: Array = []
	var g = get_node_or_null("/root/Game")
	if g and get_tree().current_scene:
		if g.get("sandbox"):
			bits.append("Test floor")
		elif g.get("floor_num") != null:
			bits.append("Floor %s" % g.get("floor_num"))
		if g.get("floor_seed") != null and int(g.get("floor_seed")) >= 0:
			bits.append("seed %s" % g.get("floor_seed"))
	_report_info.text = "Screenshot, run state and the last errors." + ((" " + ", ".join(bits) + ".") if not bits.is_empty() else "")


## The report checkbox's box, in whole pixels like the HUD.
func _box_tex(on: bool) -> ImageTexture:
	var img := Image.create(7, 7, false, Image.FORMAT_RGBA8)
	for y in 7:
		for x in 7:
			if x == 0 or y == 0 or x == 6 or y == 6:
				img.set_pixel(x, y, C_DIM)
			elif on and x >= 2 and x <= 4 and y >= 2 and y <= 4:
				img.set_pixel(x, y, C_ACCENT)
	return ImageTexture.create_from_image(img)


## Ask / Fix: flat tabs, underlined when selected.
func _tab(text: String, on_press: Callable) -> Button:
	var b := _flat_button(text, on_press)
	b.toggle_mode = true
	b.add_theme_font_size_override("font_size", Game.font_px(9))
	var on := StyleBoxFlat.new()
	on.bg_color = Color(0, 0, 0, 0)
	on.border_color = C_ACCENT
	on.border_width_bottom = 2
	on.set_content_margin_all(3)
	b.add_theme_stylebox_override("pressed", on)
	b.add_theme_stylebox_override("hover_pressed", on)
	b.add_theme_color_override("font_pressed_color", C_TEXT)
	b.add_theme_color_override("font_hover_pressed_color", C_TEXT)
	return b


## A borderless text button (header actions and tabs).
func _flat_button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", Game.font_px(8))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.set_content_margin_all(3)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.2, 0.3, 0.36, 0.5)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("disabled", normal)
	b.add_theme_color_override("font_color", C_DIM)
	b.add_theme_color_override("font_hover_color", C_TEXT)
	b.pressed.connect(on_press)
	return b


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", Game.font_px(size))
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", Game.font_px(9))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.14, 0.12, 0.2)
	normal.border_color = Color(0.3, 0.28, 0.4)
	normal.set_border_width_all(1)
	normal.set_content_margin_all(3)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.2, 0.3, 0.36)
	hover.border_color = C_ACCENT
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_pressed_color", C_ACCENT)
	b.pressed.connect(on_press)
	return b
