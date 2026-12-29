extends RefCounted
## Past runs (Drayton, Dec 22 2026): every finished run is kept in user://runs.json, newest first, with the symbol
## its skill tree path drew. Written by Game._log_run, read by RunLogScreen. What an entry shows is stored as it
## read at the time (names, colours, tooltips), so later changes to items or skills never break an old run.
## No class_name on purpose: Game preloads it.

const VERSION := 1
const KEEP := 200                # the oldest runs past this many are dropped

static var path := "user://runs.json"


static func runs() -> Array:
	if not FileAccess.file_exists(path):
		return []
	var got = JSON.parse_string(FileAccess.get_file_as_string(path))
	if got is Dictionary and got.get("runs") is Array:
		return got.runs.filter(func(r): return r is Dictionary)
	DirAccess.rename_absolute(path, path + ".broken")      # unreadable: set it aside rather than write over it
	return []


static func add(run: Dictionary) -> void:
	var all := runs()
	all.push_front(run)
	if all.size() > KEEP:
		all.resize(KEEP)
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		push_warning("Couldn't save the run log: %s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify({"version": VERSION, "runs": all}))
	f.close()
	DirAccess.rename_absolute(path + ".new", path)         # whole or not at all


## Where a run's best combo would stand among the logged ones, by count, then by damage (1 = the best); 0 without a
## combo or a run to compare with. Developer runs don't count. Runs from before a combo's own damage was kept go by the
## most damage any of their combos dealt.
static func combo_place(links: int, damage: float) -> int:
	var others := runs().filter(func(r): return not r.get("dev", false))
	if links <= 0 or others.is_empty():
		return 0
	return 1 + others.filter(func(r):
		var n := int(r.get("best_links", 0))
		return n > links or n == links and float(r.get("best_links_damage", r.get("best_string", 0))) > damage).size()


## The shape of what was learned: {"nodes": [[x, y, kind, region]..] with the class's start first, "links": [[a, b]..]}
## (a, b: places in "nodes").
static func symbol_of(tree, skills: Dictionary) -> Dictionary:
	var ids: Array = [tree.start_id()]
	ids.append_array(skills.keys())
	for s: String in tree.starts.values():             # another class's start the way went through: a plain dot
		if s != ids[0] and tree.near[s].filter(func(n): return skills.has(n)).size() > 1:
			ids.append(s)
	var at := {}
	var nodes: Array = []
	for id: String in ids:
		var n: Dictionary = tree.nodes[id]
		at[id] = nodes.size()
		nodes.append([snappedf(n.pos.x, 0.1), snappedf(n.pos.y, 0.1), "small" if n.kind == "start" and id != ids[0] else n.kind, n.region])
	var links: Array = []
	for l: Array in tree.links:
		if at.has(l[0]) and at.has(l[1]):
			links.append([at[l[0]], at[l[1]]])
	return {"nodes": nodes, "links": links}
