extends RefCounted
## The three save files (Drayton, Dec 24 2026). Each is a folder, user://saves/save_N/, with progress.json (what the
## game remembers between runs) and runs.json (RunLog). Settings and keys belong to the player, not to a save, and
## stay in user://save.cfg. Read and written by Game (open_slot, _save_progress).
## progress.json is kept as the dictionary it was read as, so keys this version doesn't know survive.
## No class_name on purpose: Game and the title screen preload it.

const RunLog := preload("res://scripts/Important/run_log.gd")
const COUNT := 3
const VERSION := 1
const OLD_RUNS := "user://runs.json"      # the one log from before there were saves

static var dir := "user://saves"          # (tests use their own)


static func folder(i: int) -> String:
	return "%s/save_%d" % [dir, i]


static func runs_path(i: int) -> String:
	return folder(i) + "/runs.json"


## What save `i` (1 to COUNT) holds; {} when it is empty.
static func read(i: int) -> Dictionary:
	return _read_file(folder(i) + "/progress.json")


static func _read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var got = JSON.parse_string(FileAccess.get_file_as_string(path))
	if got is Dictionary:
		return got
	DirAccess.rename_absolute(path, path + ".broken")      # unreadable: set it aside rather than write over it
	return {}


static func write(i: int, data: Dictionary) -> bool:
	return _write_to(folder(i), data)


static func _write_to(where: String, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(where)
	var path := where + "/progress.json"
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		push_warning("Couldn't write the save: %s" % error_string(FileAccess.get_open_error()))
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return DirAccess.rename_absolute(path + ".new", path) == OK      # whole or not at all


## A new save. "wins": class -> runs won; "bosses": class -> {boss: times beaten}. Developer runs count for nothing.
static func fresh() -> Dictionary:
	var now := Time.get_datetime_string_from_system(false, true)
	return {"version": VERSION, "created": now, "played": now, "time": 0.0, "best_floor": 0, "best_level": 1,
			"runs": 0, "wins": {}, "bosses": {}}


static func wins(data: Dictionary) -> int:
	var n := 0
	for c in data.get("wins", {}).values():
		n += int(c)
	return n


static func add_boss(data: Dictionary, cls: String, boss: String) -> void:
	var by: Dictionary = data.get_or_add("bosses", {}).get_or_add(cls, {})
	by[boss] = int(by.get(boss, 0)) + 1


static func add_run(data: Dictionary, cls: String, won: bool) -> void:
	data["runs"] = int(data.get("runs", 0)) + 1
	if won:
		var w: Dictionary = data.get_or_add("wins", {})
		w[cls] = int(w.get(cls, 0)) + 1


## Empties a save. Its folder is kept as save_N_deleted until the next time that save is deleted.
static func erase(i: int) -> void:
	var gone := folder(i) + "_deleted"
	if DirAccess.dir_exists_absolute(gone):
		for f in DirAccess.get_files_at(gone):
			DirAccess.remove_absolute(gone + "/" + f)
		DirAccess.remove_absolute(gone)
	DirAccess.rename_absolute(folder(i), gone)


## The first start with saves: what was played before becomes Save 1. The old files are only copied, never changed.
static func bring_over(best_floor: int, best_level: int, old_runs: String = OLD_RUNS) -> void:
	if DirAccess.dir_exists_absolute(dir):
		return
	var has_runs := FileAccess.file_exists(old_runs)
	if best_floor <= 0 and not has_runs:
		return
	var data := fresh()
	data.best_floor = best_floor
	data.best_level = best_level
	var made := dir + "_new"
	DirAccess.make_dir_recursive_absolute(made + "/save_1")
	if has_runs:
		if DirAccess.copy_absolute(old_runs, made + "/save_1/runs.json") != OK:
			return                                          # (tried again next start)
		var log = JSON.parse_string(FileAccess.get_file_as_string(old_runs))
		var runs: Array = log.runs if log is Dictionary and log.get("runs") is Array else []
		for r in runs:
			if not r is Dictionary:
				continue
			data.created = r.get("date", data.created)     # newest first: ends on the oldest
			data.time += float(r.get("time", 0.0))
			if r.get("dev", false):
				continue
			var cls := String(r.get("class", "guardian"))
			add_run(data, cls, r.get("end", "") == "won")
			for b in r.get("bosses", []):
				add_boss(data, cls, String(b))
	if _write_to(made + "/save_1", data):
		DirAccess.rename_absolute(made, dir)
