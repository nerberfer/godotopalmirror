extends RefCounted
## Live reload for the in-game Claude console.
## Before Claude makes a fix, snapshot() keeps a copy of every text file in the project.
## Afterwards, diff() lists what Claude changed, check_scripts() compile-checks the changed
## scripts in a separate headless Godot, apply() reloads them into the running game, and
## restore() puts the old files back for an undo.
## check_scripts() takes seconds (it starts a whole Godot), so the console runs it and the
## snapshot on a thread; apply() touches live scripts and must run on the main thread.
##
## What reloads live:
##   .gd        reloaded in place; nodes keep their variables (new variables start at
##              their type's default, and _ready does not run again)
##   .gdshader  reloaded in place
## Anything else (.tscn, .tres, .json...) needs a floor rebuild (Game.replay_floor),
## which the console offers as a button.

const TEXT_EXT := ["gd", "tscn", "tres", "gdshader", "json", "cfg", "txt", "md"]
## The console's own scripts. They're running while a fix is applied (they're what applies it), and
## reloading a script that is running crashes Godot, so changes to them wait for a game restart.
const OWN_SCRIPTS := ["claude_console.gd", "claude_process.gd", "claude_pip.gd", "console_logger.gd",
	"git_push.gd", "live_reload.gd"]
const SKIP_DIRS := [".godot", ".git", ".claude_reports", "builds"]

var root := ""             # project folder on disk, ending with "/"


func _init() -> void:
	root = ProjectSettings.globalize_path("res://")


## Every text file in the project: res:// path -> contents (bytes).
func snapshot() -> Dictionary:
	var snap := {}
	_walk("res://", snap)
	return snap


func _walk(dir: String, snap: Dictionary) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	d.include_hidden = false
	for f in d.get_files():
		if f.get_extension() in TEXT_EXT:
			var p := dir.path_join(f)
			snap[p] = FileAccess.get_file_as_bytes(p)
	for sub in d.get_directories():
		if sub in SKIP_DIRS or sub.begins_with("."):
			continue
		_walk(dir.path_join(sub), snap)


## Files that differ between two snapshots: path -> "changed" / "added" / "removed".
static func diff(before: Dictionary, after: Dictionary) -> Dictionary:
	var out := {}
	for p in after:
		if not before.has(p):
			out[p] = "added"
		elif before[p] != after[p]:
			out[p] = "changed"
	for p in before:
		if not after.has(p):
			out[p] = "removed"
	return out


## Loads the changed scripts in a separate headless Godot (tools/claude_console/compile_check.gd),
## so a broken script never reaches the running game. Returns path -> error text for failures.
func check_scripts(paths: Array) -> Dictionary:
	var todo: Array = []
	for p in paths:
		if str(p).get_extension() == "gd" and FileAccess.file_exists(p):
			todo.append(p)
	if todo.is_empty():
		return {}
	var out: Array = []
	var args := ["--headless", "--path", root, "-s", "res://tools/claude_console/compile_check.gd", "--"] + todo
	var code := OS.execute(OS.get_executable_path(), args, out, true)
	if code == 0:
		return {}
	var log_text := str(out[0]) if not out.is_empty() else ""
	var bad := {}
	for p in todo:
		if ("COMPILE FAILED: " + str(p)) in log_text:
			bad[p] = _first_error(log_text, str(p).trim_prefix("res://"))
	if bad.is_empty():
		bad[todo[0]] = "compile check failed (exit %d)\n%s" % [code, log_text.strip_edges().right(300)]
	return bad


## The first error lines that mention this file.
static func _first_error(log_text: String, rel: String) -> String:
	var lines := log_text.split("\n")
	for i in lines.size():
		var s := lines[i].strip_edges()
		if (s.begins_with("SCRIPT ERROR") or s.begins_with("ERROR")) and i + 1 < lines.size() and rel in lines[i + 1]:
			return s + "\n" + lines[i + 1].strip_edges()
	return "see the Godot output for details"


static func is_own_script(path: String) -> bool:
	return path.get_base_dir() == "res://scripts/Dev" and path.get_file() in OWN_SCRIPTS


## Reloads changed scripts and shaders into the running game. `errors` is what check_scripts()
## found for them: with any, nothing is reloaded (a half-applied fix is worse than none).
## Returns {"reloaded": [...], "needs_floor": [...], "needs_restart": [...], "errors": {path: text}}.
func apply(changed: Dictionary, errors: Dictionary) -> Dictionary:
	var result := {"reloaded": [], "needs_floor": [], "needs_restart": [], "errors": errors.duplicate()}
	if not errors.is_empty():
		return result
	var scripts: Array = []
	for p in changed:
		var kind: String = changed[p]
		var ext := str(p).get_extension()
		if is_own_script(p):
			result.needs_restart.append(p)
		elif ext == "gd" and kind != "removed":
			scripts.append(p)
		elif ext == "gdshader" and kind == "changed":
			if ResourceLoader.has_cached(p):
				var sh := load(p) as Shader
				if sh:
					sh.code = FileAccess.get_file_as_string(p)
			result.reloaded.append(p)
		elif ext in ["tscn", "tres", "json"]:
			result.needs_floor.append(p)
	for p in scripts:
		if not ResourceLoader.has_cached(p):
			continue      # not loaded yet: the next load reads the new file
		var s := load(p) as GDScript
		if s == null:
			continue
		s.source_code = FileAccess.get_file_as_string(p)
		var err := s.reload(true)
		if err == OK:
			result.reloaded.append(p)
		else:
			result.errors[p] = "reload failed (error %d)" % err
	# scenes and resources: drop the cached copies so a floor rebuild loads the new files
	for p in result.needs_floor:
		if ResourceLoader.has_cached(p) and str(p).get_extension() != "json":
			ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_REPLACE)
	return result


## Writes the files in `before` back over what Claude changed. Returns the same kind of
## change list as diff(), for apply().
func restore(before: Dictionary, changed: Dictionary) -> Dictionary:
	var undone := {}
	for p in changed:
		match changed[p]:
			"added":
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
				undone[p] = "removed"
			_:
				var f := FileAccess.open(p, FileAccess.WRITE)
				if f:
					f.store_buffer(before[p])
					f.close()
				undone[p] = "changed"
	return undone
