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
var _toast: Label

var _was_paused := false
var _prev_mouse := Input.MOUSE_MODE_VISIBLE
var _shot: Image = null          # the game as it looked when the console opened
var _turn_mode := ""             # mode of the reply in progress
var _turn_text := ""             # Claude's text in the reply in progress
var _fix_before: Dictionary = {} # project snapshot taken before a Fix reply
var _fixes: Array = []           # [{before, changed}] newest last, for Undo
var _restart_after_turn := false
var _busy_since := 0             # Time.get_ticks_msec() when the reply in progress started
var _activity := "Thinking"      # what Claude is doing now, for the status line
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


func _process(_delta: float) -> void:
	_claude.poll()
	if _claude.busy:
		_show_working()


## While Claude works: an animated status line in the panel, and the same line at the top of
## the screen when the panel is closed, so it's always clear whether it's still going.
func _show_working() -> void:
	var now := Time.get_ticks_msec()
	var secs := int((now - _busy_since) / 1000.0)
	var quiet := int((now - _claude.last_output_ms) / 1000.0)
	var line := "%s%s  %ds" % [_activity, ".".repeat(1 + int(now / 400.0) % 3), secs]
	var col := C_ACCENT
	if quiet >= QUIET_WARN:
		line = "No word from Claude for %ds. Press Stop if it seems stuck." % quiet
		col = C_BAD
	_status.text = line
	_status.add_theme_color_override("font_color", col)
	_toast.text = "Claude: %s   (F2)" % line
	_toast.add_theme_color_override("font_color", col)
	_toast.visible = not _root.visible


func _input(event: InputEvent) -> void:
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
	_toast.visible = false
	_attach.button_pressed = true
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
	_claude.stop()
	_claude.session_id = ""
	_log.clear()
	_set_busy(false)
	_say_dim("New conversation.")
	_attach.button_pressed = true


func _set_mode(m: String) -> void:
	if _claude.busy:
		_ask_btn.button_pressed = mode == "ask"
		_fix_btn.button_pressed = mode == "fix"
		return
	if m != mode and _claude.is_running():
		_claude.stop()      # the next message restarts it with --resume and the new tools
	mode = m
	_ask_btn.button_pressed = m == "ask"
	_fix_btn.button_pressed = m == "fix"
	_status.text = "Fix mode: Claude may edit files" if m == "fix" else "Ask mode: read-only"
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
	_set_busy(false)
	var ok: bool = not d.is_empty() and not d.get("is_error", false) and str(d.get("subtype", "success")) == "success"
	_notify("Claude replied (F2)" if ok else "Claude stopped with an error (F2)", C_GOOD if ok else C_BAD)
	if _turn_mode == "fix" and not _fix_before.is_empty():
		_apply_fix()
	_fix_before = {}
	var hint := _turn_text.to_lower()
	if "reload: floor" in hint:
		_floor_btn.add_theme_color_override("font_color", C_GOOD)
		_say_dim("Claude suggests rebuilding the floor: press Reload floor.")
	elif "reload: restart" in hint:
		_say_dim("Claude says this fix needs a game restart (stop and press F5).")
	_turn_mode = ""
	if _restart_after_turn:
		_restart_after_turn = false
		_claude.stop()      # picks up newly found Jira tools on the next message


## A note at the top of the screen while the panel is closed; it stays until the panel opens.
func _notify(text: String, col: Color) -> void:
	_toast.text = text
	_toast.add_theme_color_override("font_color", col)
	_toast.visible = not _root.visible


func _apply_fix() -> void:
	var changed := LiveReload.diff(_fix_before, _reload.snapshot())
	if changed.is_empty():
		return
	var before := {}
	for p in changed:
		if _fix_before.has(p):
			before[p] = _fix_before[p]
	_fixes.append({"before": before, "changed": changed})
	_undo_btn.disabled = false
	_report_reload(_reload.apply(changed), "Fix")


func _undo() -> void:
	if _fixes.is_empty() or _claude.busy:
		return
	var last: Dictionary = _fixes.pop_back()
	var undone := _reload.restore(last.before, last.changed)
	_undo_btn.disabled = _fixes.is_empty()
	_report_reload(_reload.apply(undone), "Undo")
	if _claude.session_id != "":
		const NOTE := "[I undid your last fix: the files are back as they were.] "
		if not _entry.text.begins_with(NOTE):
			_say_dim("(Claude will be told about the undo with your next message.)")
			_entry.text = NOTE + _entry.text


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
		s["abilities"] = (g.get("abilities") as Dictionary).keys() if g.get("abilities") is Dictionary else []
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
	if on:
		_status.text = status
	else:
		_set_mode(mode)


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0, 0, 0, 0.35)
	_root.add_child(shade)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.3
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 6
	panel.offset_top = 6
	panel.offset_right = -6
	panel.offset_bottom = -6
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_PANEL
	sb.border_color = Color(0.35, 0.3, 0.45)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	panel.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	box.add_child(head)
	var title := _label("CLAUDE", 12, C_ACCENT)
	head.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	_ask_btn = _button("Ask", func(): _set_mode("ask"))
	_ask_btn.toggle_mode = true
	_ask_btn.tooltip_text = "Claude can read the project and Jira, but can't change files"
	head.add_child(_ask_btn)
	_fix_btn = _button("Fix", func(): _set_mode("fix"))
	_fix_btn.toggle_mode = true
	_fix_btn.tooltip_text = "Claude may edit files; changed scripts reload into the game"
	head.add_child(_fix_btn)
	head.add_child(_button("New chat", _new_chat))
	head.add_child(_button("X", close))

	_status = _label("", 9, C_DIM)
	_status.clip_text = true
	box.add_child(_status)

	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.focus_mode = Control.FOCUS_NONE
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.add_theme_font_size_override("normal_font_size", Game.font_px(9))
	_log.add_theme_color_override("default_color", C_TEXT)
	box.add_child(_log)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 4)
	box.add_child(actions)
	_floor_btn = _button("Reload floor", _replay_floor)
	_floor_btn.tooltip_text = "Rebuild this floor with the same layout, keeping your run"
	actions.add_child(_floor_btn)
	_undo_btn = _button("Undo fix", _undo)
	_undo_btn.disabled = true
	actions.add_child(_undo_btn)
	_attach = CheckBox.new()
	_attach.text = "Attach report"
	_attach.tooltip_text = "Send a screenshot, the run state and recent errors with the next message"
	_attach.add_theme_font_size_override("font_size", Game.font_px(9))
	_attach.add_theme_color_override("font_color", C_DIM)
	_attach.focus_mode = Control.FOCUS_NONE
	actions.add_child(_attach)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	box.add_child(row)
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

	_toast = _label("", 9, C_ACCENT)
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.offset_top = 30          # under the floor bar
	var tb := StyleBoxFlat.new()
	tb.bg_color = Color(0.06, 0.05, 0.09, 0.85)
	tb.border_color = Color(0.35, 0.3, 0.45)
	tb.set_border_width_all(1)
	tb.set_content_margin_all(3)
	_toast.add_theme_stylebox_override("normal", tb)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.visible = false
	add_child(_toast)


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
