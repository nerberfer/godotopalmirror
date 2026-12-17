extends Logger
## Keeps the last lines of game output and errors for in-game bug reports (claude_console.gd).
## Godot calls these from any thread, so the buffer is behind a mutex.
## Only loaded on Godot 4.5+, where the Logger class exists.

const MAX_LINES := 150

var _lines: PackedStringArray = []
var _mutex := Mutex.new()


func _log_message(message: String, error: bool) -> void:
	_push(("[stderr] " if error else "") + message.strip_edges(false, true))


func _log_error(function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, error_type: int, script_backtraces: Array) -> void:
	var kind: String = ["ERROR", "WARNING", "SCRIPT ERROR", "SHADER ERROR"][clampi(error_type, 0, 3)]
	var text := "%s: %s\n    at: %s (%s:%d)" % [kind, rationale if rationale != "" else code, function, file, line]
	for bt in script_backtraces:
		if bt is ScriptBacktrace and not bt.is_empty():
			text += "\n" + bt.format(4)
	_push(text)


func _push(text: String) -> void:
	if text.strip_edges() == "":
		return
	_mutex.lock()
	_lines.append(text)
	if _lines.size() > MAX_LINES:
		_lines = _lines.slice(_lines.size() - MAX_LINES)
	_mutex.unlock()


func recent(max_chars: int) -> String:
	_mutex.lock()
	var out := "\n".join(_lines)
	_mutex.unlock()
	return out.right(max_chars) if out.length() > max_chars else out
