extends RefCounted
## Commit and push for the in-game Claude console (claude_console.gd). Claude itself has no shell;
## the console runs git here, on a thread so the panel stays responsive.
##
## Only project text files are committed (scripts, scenes, resources, shaders, docs): never
## project.godot, .import files, .godot/ or the console's reports, which the editor rewrites on
## its own (see CLAUDE.md, "Generated files"). Pushes go only to the branch that is checked out,
## and never from main or playtest.

const COMMIT_EXT := ["gd", "uid", "tscn", "tres", "gdshader", "json", "cfg", "txt", "md", "py"]
const SKIP_PREFIX := [".godot/", ".claude_reports/", "builds/"]
const PROTECTED := ["main", "master", "playtest", "HEAD"]
## Files outside the project folder that are committed too, relative to the repository root.
## CLAUDE.md sits there, and Claude updates it alongside the code (Dec 20 2026: a note left behind
## by a console commit stayed as an uncommitted change).
const ROOT_FILES := ["CLAUDE.md"]
## Folders there whose text files are committed too: the per-system notes CLAUDE.md points to.
const ROOT_DIRS := ["notes/"]

var git := ""        # path to git.exe ("" = not found)
var root := ""       # the project folder (opalmirror_v2), absolute, with "/"


func _init(configured := "") -> void:
	root = ProjectSettings.globalize_path("res://")
	git = find_git(configured)


## Files to commit: changed, added or deleted text files in the project folder (plus
## ROOT_FILES and ROOT_DIRS), as paths relative to it. Returns {"files": [...], "skipped": [...], "error": ""}.
func pending() -> Dictionary:
	var top: Array = []
	for f in ROOT_FILES + ROOT_DIRS:
		top.append(":(top)" + f)
	var r := _git(["-c", "core.quotepath=false", "status", "--porcelain", "-uall", "--", "."] + top)
	if r.code != 0:
		return {"files": [], "skipped": [], "error": r.out}
	# porcelain paths are relative to the repository root; ours are relative to the project folder
	var prefix: String = _git(["rev-parse", "--show-prefix"]).out.strip_edges()
	var up := "../".repeat(prefix.count("/"))
	var files: Array = []
	var skipped: Array = []
	for line in r.out.split("\n"):
		if line.length() < 4:
			continue
		var p: String = line.substr(3).strip_edges().trim_prefix("\"").trim_suffix("\"")
		if " -> " in p:
			p = p.get_slice(" -> ", 1)
		if p in ROOT_FILES or _in_root_dirs(p):
			files.append(up + p)
			continue
		p = p.trim_prefix(prefix)
		if _committable(p):
			files.append(p)
		else:
			skipped.append(p)
	return {"files": files, "skipped": skipped, "error": ""}


static func _in_root_dirs(p: String) -> bool:
	for d in ROOT_DIRS:
		if p.begins_with(d) and p.get_extension() in COMMIT_EXT:
			return true
	return false


static func _committable(p: String) -> bool:
	if p == "project.godot" or p.ends_with(".import"):
		return false
	for s in SKIP_PREFIX:
		if p.begins_with(s):
			return false
	return p.get_extension() in COMMIT_EXT


func branch() -> String:
	var r := _git(["rev-parse", "--abbrev-ref", "HEAD"])
	return r.out.strip_edges() if r.code == 0 else ""


## The diff of files against the last commit. New files aren't in a diff: they're listed by name.
func diff(files: Array) -> String:
	var text: String = _git(["diff", "HEAD", "--"] + files).out
	var untracked: String = _git(["ls-files", "--others", "--exclude-standard", "--"] + files).out.strip_edges()
	if untracked != "":
		text += "\n# New files (read them):\n" + untracked + "\n"
	return text


## Commits files with message, brings in the remote branch (rebase) and pushes. Blocking: run it
## on a thread. Returns {"ok": bool, "log": [lines]}. `expected` is the branch the console announced
## before Claude wrote the message: if the checkout has moved since (GitHub Desktop switched branch),
## nothing is committed. The branch is checked again before the rebase and the push, and the push
## names the branch's own ref, so a checkout that changes mid-way never sends this commit elsewhere.
func commit_and_push(files: Array, message: String, expected: String = "") -> Dictionary:
	var lines: Array = []
	var b := branch()
	if b in PROTECTED or b == "" or b == "HEAD":
		return {"ok": false, "log": ["Not pushing from branch '%s'. Switch to your own branch first (GitHub Desktop)." % b]}
	if expected != "" and b != expected:
		return {"ok": false, "log": ["The checkout changed from '%s' to '%s' while the commit message was written, so nothing was committed. Commit & push again." % [expected, b]]}
	var r := _git(["add", "-A", "--"] + files)
	if r.code != 0:
		return {"ok": false, "log": ["git add failed: " + r.out]}
	# (from a file: on Windows OS.execute doesn't escape quotes inside an argument, so a message with
	# "quotes" in it split into stray pathspecs and the commit failed; Dec 23 2026)
	var msg_path := OS.get_user_data_dir().path_join("commit_msg.txt")
	var f := FileAccess.open(msg_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "log": ["Couldn't write the commit message to %s." % msg_path]}
	f.store_string(message)
	f.close()
	r = _git(["commit", "-F", msg_path, "--"] + files)
	if r.code != 0:
		return {"ok": false, "log": ["git commit failed: " + r.out]}
	lines.append("Committed on %s: %s" % [b, message.get_slice("\n", 0)])
	if branch() != b:
		lines.append("The checkout changed away from %s during the commit, so nothing was pushed. The commit is saved on %s; push it from GitHub Desktop." % [b, b])
		return {"ok": false, "log": lines}
	r = _git(["pull", "--rebase", "--autostash", "origin", b])
	if r.code != 0:
		_git(["rebase", "--abort"])
		lines.append("Couldn't bring in the latest %s from GitHub (it clashes with this commit), so nothing was pushed. The commit is saved locally; sort it out in GitHub Desktop.\n%s" % [b, r.out.strip_edges()])
		return {"ok": false, "log": lines}
	if branch() != b:
		lines.append("The checkout changed away from %s before the push, so nothing was pushed. The commit is saved on %s; push it from GitHub Desktop." % [b, b])
		return {"ok": false, "log": lines}
	r = _git(["push", "origin", "refs/heads/%s:refs/heads/%s" % [b, b]])
	if r.code != 0:
		lines.append("Push failed (the commit is saved locally; push it from GitHub Desktop):\n" + r.out.strip_edges())
		return {"ok": false, "log": lines}
	lines.append("Pushed to origin/%s." % b)
	return {"ok": true, "log": lines}


func _git(args: Array) -> Dictionary:
	var out: Array = []
	var code := OS.execute(git, PackedStringArray(["-C", root] + args), out, true)
	return {"code": code, "out": str(out[0]) if not out.is_empty() else ""}


## git from the console's settings, then PATH, then Git for Windows, then the copy GitHub Desktop
## ships with (Drayton's PC has only that one).
static func find_git(configured: String) -> String:
	if configured != "" and FileAccess.file_exists(configured):
		return configured
	var out: Array = []
	if OS.get_name() == "Windows":
		OS.execute("where", ["git"], out)
	else:
		OS.execute("which", ["git"], out)
	if not out.is_empty():
		for l in str(out[0]).split("\n"):
			var p := l.strip_edges()
			if p != "" and FileAccess.file_exists(p):
				return p
	if OS.get_name() != "Windows":
		return ""
	for p in ["C:/Program Files/Git/cmd/git.exe", "C:/Program Files (x86)/Git/cmd/git.exe"]:
		if FileAccess.file_exists(p):
			return p
	var desktop := OS.get_environment("LOCALAPPDATA").replace("\\", "/") + "/GitHubDesktop"
	var apps: Array = []
	for d in DirAccess.get_directories_at(desktop):
		if d.begins_with("app-"):
			apps.append(d)
	apps.sort_custom(func(a, b): return a.naturalnocasecmp_to(b) > 0)   # newest first
	for d in apps:
		var p: String = desktop.path_join(d).path_join("resources/app/git/cmd/git.exe")
		if FileAccess.file_exists(p):
			return p
	return ""
