extends SceneTree
## Starts a run and walks through every floor, printing per-floor counts. Errors show in stderr.
var _f := 0
var _next := 0
var _started := false
const WAIT := 150        # frames per floor (lets the dungeon build, bake nav, spawn)

func _process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if not _started and _f > 2:
		_started = true
		game.start_run_as(OS.get_environment("QA_CLASS") if OS.get_environment("QA_CLASS") != "" else "guardian")
		game.dev_run = true
		game.god = true
		_next = _f + WAIT
		return false
	if _started and _f >= _next:
		var enemies := get_nodes_in_group("Enemy").size()
		var chests := get_nodes_in_group("Chest").size()
		var player = get_first_node_in_group("Player")
		var dg = get_first_node_in_group("Dungeon")
		var vt := "none"
		if dg != null and dg.get("vault") != null:
			var v = dg.vault
			vt = "ok=%s try=%d skips=%d ledges=%d top=%.1f beats=%s" % [v.ok, v.tries, v._skip_count(), v.chest + 1, v.chest_position().y if not v.plats.is_empty() else 0.0, ",".join(v.beats)]
			if OS.get_environment("QA_WHY") != "":
				vt += " why=" + str(v.why)
		print("FLOOR %d  theme=%s  enemies=%d  chests=%d  player=%s  vault[%s]" % [game.floor_num, LevelTheme.THEMES[LevelTheme.for_floor(game.floor_num)].id, enemies, chests, "ok" if player else "MISSING", vt])
		if game.floor_num >= LevelTheme.LAST_FLOOR:
			quit(0)
			return true
		game.next_floor()
		_next = _f + WAIT
	return false
