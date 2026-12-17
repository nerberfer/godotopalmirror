extends RefCounted
## One Claude Code process ("claude -p" in stream-json mode), driven over its stdin/stdout.
## Used by the in-game Claude console (claude_console.gd). Messages go in as JSON lines on
## stdin; replies, tool calls and the end of each turn come back as JSON lines on stdout.
## The process keeps running between messages. Changing mode (Ask / Fix) restarts it with
## --resume, so the conversation carries on with a different set of allowed tools.

signal text(t: String)                 # a piece of Claude's reply
signal tool(name: String, detail: String)  # Claude started using a tool
signal turn_done(result: Dictionary)   # the "result" line: end of one reply
signal failed(message: String)         # the process could not start, or died
signal session_started(id: String)
signal session_tools(names: Array)    # every tool Claude has this session (from the init line)

const SYSTEM_PROMPT_FILE := "tools/claude_console/system_prompt.md"

## Built-in tools for each mode: Ask can only read the project, Fix can also edit it.
## No shell in either mode. MCP tools (the Jira connector) are added by the console.
## Keep every argument free of spaces: on a Windows npm install the process runs through cmd.exe.
const ASK_TOOLS := ["Read", "Grep", "Glob"]
const FIX_TOOLS := ["Read", "Grep", "Glob", "Edit", "Write"]

var exe := ""                 # path to claude(.exe / .cmd)
var session_id := ""          # filled from the first "init" line; kept across restarts
var mode := "ask"             # "ask" or "fix"
var extra_allow: Array = []   # MCP tool names / server prefixes to allow (Jira)
var busy := false             # a reply is in progress
var last_output_ms := 0       # Time.get_ticks_msec() of the last line Claude Code wrote

const LOG_PATH := "user://claude_console.log"   # raw output, for troubleshooting
const LOG_MAX := 2_000_000
var _log: FileAccess = null

var _pipe: Dictionary = {}
var _out := PackedByteArray()
var _err := PackedByteArray()
var _err_text := ""


func is_running() -> bool:
	return not _pipe.is_empty() and OS.is_process_running(_pipe.pid)


func start() -> bool:
	stop()
	if exe == "":
		failed.emit("Claude Code was not found. See CLAUDE_CONSOLE.md (\"claude_path\").")
		return false
	var tools: Array = FIX_TOOLS if mode == "fix" else ASK_TOOLS
	var allow: Array = tools + extra_allow
	var args := PackedStringArray([
		"-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose",
		"--permission-mode", "dontAsk",
		"--tools", ",".join(tools),
		"--allowedTools", ",".join(allow),
		"--append-system-prompt-file", SYSTEM_PROMPT_FILE,
	])
	if session_id != "":
		args.append_array(["--resume", session_id])
	var path := exe
	var lower := exe.to_lower()
	if lower.ends_with(".cmd") or lower.ends_with(".bat"):
		# An npm install on Windows: claude.cmd only runs node on cli.js. Run that directly
		# when we can find it, which avoids cmd.exe's quoting rules; otherwise go through cmd.
		var cli := exe.get_base_dir().path_join("node_modules/@anthropic-ai/claude-code/cli.js")
		var node := _which("node")
		if FileAccess.file_exists(cli) and node != "":
			args.insert(0, cli)
			path = node
		else:
			args.insert(0, exe)
			args.insert(0, "/c")
			args.insert(0, "/d")
			path = "cmd.exe"
	_open_log()
	_write_log("== start %s %s" % [path, " ".join(args)])
	_pipe = OS.execute_with_pipe(path, args, false)
	if _pipe.is_empty():
		failed.emit("Could not start Claude Code at: " + exe)
		return false
	_out.clear()
	_err.clear()
	_err_text = ""
	return true


func stop() -> void:
	if _pipe.is_empty():
		return
	var pid: int = _pipe.pid
	if OS.is_process_running(pid):
		if OS.get_name() == "Windows":
			# kill the whole tree: with a .cmd install, pid is cmd.exe and claude is its child
			OS.execute("taskkill", ["/PID", str(pid), "/T", "/F"])
		else:
			OS.kill(pid)
	_pipe = {}
	busy = false
	_write_log("== stopped")


## Godot's stdin pipe on Windows holds 4096 bytes and is non-blocking, so a longer line is cut
## off. Keep each message line under this; the console puts longer messages in a file.
const MAX_LINE := 3500


func fits(message: String) -> bool:
	return _json_line(message).to_utf8_buffer().size() < MAX_LINE


static func _json_line(message: String) -> String:
	return JSON.stringify({
		"type": "user",
		"message": {"role": "user", "content": [{"type": "text", "text": message}]},
	})


## Sends one user message. Returns false if the process isn't running.
func send(message: String) -> bool:
	if not is_running() and not start():
		return false
	var line := _json_line(message)
	var f: FileAccess = _pipe.stdio
	_write_log(">> (%d bytes) %s" % [line.to_utf8_buffer().size() + 1, message.left(300).replace("\n", " / ")])
	if not f.store_buffer((line + "\n").to_utf8_buffer()):
		# On Windows the pipe is non-blocking with a 4 KB buffer: a write that doesn't fit is cut
		# off and Claude Code waits forever for the rest of the line. Start over instead.
		_write_log("!! the message didn't fit in the pipe to Claude Code")
		stop()
		failed.emit("The message couldn't be sent to Claude Code (it was too long). Try a shorter message.")
		return false
	f.flush()
	busy = true
	last_output_ms = Time.get_ticks_msec()
	return true


## Call every frame: reads whatever the process has written and emits signals.
func poll() -> void:
	if _pipe.is_empty():
		return
	_read_into(_pipe.stdio, _out)
	_read_into(_pipe.stderr, _err)
	while true:
		var i := _out.find(10)   # "\n"
		if i < 0:
			break
		var line := _out.slice(0, i).get_string_from_utf8()
		_out = _out.slice(i + 1)
		_handle(line)
		if _pipe.is_empty():
			return      # a handler stopped the process
	if not _err.is_empty():
		var e := _err.get_string_from_utf8()
		_write_log("stderr: " + e.strip_edges())
		_err_text += e
		_err.clear()
		if _err_text.length() > 4000:
			_err_text = _err_text.right(4000)
	if not OS.is_process_running(_pipe.pid):
		_write_log("== process exited (busy=%s)" % busy)
		var was_busy := busy
		_pipe = {}
		busy = false
		if was_busy:
			var why := _err_text.strip_edges()
			failed.emit("Claude Code stopped." + ("\n" + why if why != "" else ""))


func _read_into(f: FileAccess, buf: PackedByteArray) -> void:
	if f == null:
		return
	for k in 64:
		var n := f.get_length()
		var chunk := f.get_buffer(n if n > 0 else 4096)
		if chunk.is_empty():
			return
		buf.append_array(chunk)


func _handle(line: String) -> void:
	line = line.strip_edges()
	if line == "":
		return
	last_output_ms = Time.get_ticks_msec()
	_write_log("<< " + line.left(2000))
	if not line.begins_with("{"):
		return
	var d = JSON.parse_string(line)
	if typeof(d) != TYPE_DICTIONARY:
		return
	match str(d.get("type", "")):
		"system":
			if d.get("subtype", "") == "init" and d.get("tools") is Array:
				session_tools.emit(d.tools)
			if d.get("subtype", "") == "init" and d.has("session_id"):
				if session_id != d.session_id:
					session_id = d.session_id
					session_started.emit(session_id)
		"assistant":
			var msg: Dictionary = d.get("message", {})
			for block in msg.get("content", []):
				if typeof(block) != TYPE_DICTIONARY:
					continue
				match str(block.get("type", "")):
					"text":
						text.emit(str(block.get("text", "")))
					"tool_use":
						tool.emit(str(block.get("name", "")), _tool_detail(block.get("input", {})))
		"result":
			busy = false
			turn_done.emit(d)


func _open_log() -> void:
	if _log:
		return
	var exists := FileAccess.file_exists(LOG_PATH)
	_log = FileAccess.open(LOG_PATH, FileAccess.READ_WRITE if exists else FileAccess.WRITE)
	if _log and _log.get_length() > LOG_MAX:
		_log = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if _log:
		_log.seek_end()


func _write_log(text: String) -> void:
	if _log == null:
		return
	_log.store_line("[%s] %s" % [Time.get_time_string_from_system(), text])
	_log.flush()


static func _tool_detail(input) -> String:
	if typeof(input) != TYPE_DICTIONARY:
		return ""
	for key in ["file_path", "path", "pattern", "command", "jql", "issueIdOrKey", "summary"]:
		if input.has(key):
			return str(input[key]).get_file() if key in ["file_path", "path"] else str(input[key]).left(80)
	return ""


## Finds the claude executable: the console's saved setting, then the usual install places,
## then whatever "where"/"which" finds on PATH. Returns "" when nothing was found.
static func find_exe(configured: String) -> String:
	if configured != "" and FileAccess.file_exists(configured):
		return configured
	var env := OS.get_environment("CLAUDE_CONSOLE_CLAUDE_PATH")
	if env != "" and FileAccess.file_exists(env):
		return env
	var candidates: Array = []
	if OS.get_name() == "Windows":
		var home := OS.get_environment("USERPROFILE")
		var appdata := OS.get_environment("APPDATA")
		candidates = [home + "\\.local\\bin\\claude.exe", appdata + "\\npm\\claude.cmd"]
	else:
		var home := OS.get_environment("HOME")
		candidates = [home + "/.local/bin/claude", "/usr/local/bin/claude", "/opt/homebrew/bin/claude"]
	for c in candidates:
		if FileAccess.file_exists(c):
			return c
	return _which("claude")


## First match for a program on PATH ("" if none). On Windows, prefers .exe and .cmd files
## over the extensionless shims npm also puts there.
static func _which(program: String) -> String:
	var out: Array = []
	if OS.get_name() == "Windows":
		OS.execute("where", [program], out)
	else:
		OS.execute("which", [program], out)
	if out.is_empty():
		return ""
	for l in str(out[0]).split("\n"):
		var p := l.strip_edges()
		if p == "" or not FileAccess.file_exists(p):
			continue
		if OS.get_name() == "Windows" and p.get_extension() == "":
			if FileAccess.file_exists(p + ".cmd"):
				return p + ".cmd"
			continue
		return p
	return ""
