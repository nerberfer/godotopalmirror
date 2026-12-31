extends SceneTree
## "If equipped" leaves nothing out (Drayton, Dec 30 2026: a Twin-Reel Gauntlet's second charge read "No change"). For each
## class, tries every plain, named and cursed part over the starting kit and over an empty slot: each stat it changes must
## have a line of its own or be in QUIET, and a chest card must say something about it.
##   godot --headless --path . -s tools/qa/compare_test.gd      (QA_LIST=1 prints every part's lines)

## Stats that need no line, and why.
const QUIET := {
	"armor": "shown as damage taken", "head": "a name", "haft": "a name", "gem": "a name", "style": "a name", "gem_color": "a look",
	"knockback": "not shown on any item", "dmg_taken": "the curse's lines",
	"hook": "its ability line", "glove": "its ability line", "hook_launch": "its ability line", "emblem": "its ability line", "guard_cost": "its ability line",
	"spells": "the scroll's ability line", "movement_spells": "the scroll's ability line, the staff's socket line", "grapple": "its piece", "shield": "its piece", "staff": "its piece",
	"dash_cooldown": "the move's line", "quick_dash": "the move's line", "high_jump": "the move's line", "long_slide": "the move's line", "double_jump": "the move's line",
	"sgem": "status lines", "sgems": "status lines", "sgem_amt": "status lines", "hgem": "status lines", "hgems": "status lines", "hgem_amt": "status lines",
	"mgem": "status lines", "mgems": "status lines", "mgem_amt": "status lines", "ogem_power": "status lines",
	"poison_dps": "status lines", "siphon_dps": "status lines", "props": "the part's line", "curses": "the curse's lines", "combo": "bonus lines",
	"dmg_scale": "damage", "tree_power": "damage", "spell_base": "damage"}

var _f := 0


func _physics_process(_d: float) -> bool:
	_f += 1
	if _f < 3:
		return false
	var g = root.get_node("Game")
	var db = load("res://scripts/Items/item_db.gd")
	var fx = load("res://scripts/Items/part_fx.gd")
	var scr = load("res://scripts/UI/chest_screen.gd").new()
	var strip := RegEx.create_from_string("\\[img.*?\\[/img\\]|\\[[^\\]]*\\]")
	var fails := {}
	var tried := 0
	for cls in ["guardian", "grappler", "arcanist"]:
		g.player_class = cls
		for slot: String in db.SLOT_DEFS:
			var kind: String = db.SLOT_DEFS[slot].kind
			var off: String = {"face": "guardian", "rim": "guardian", "emblem": "guardian", "hook": "grappler", "chain": "grappler", "glove": "grappler", "staff": "arcanist", "scroll": "arcanist"}.get(kind, cls)
			if off != cls:
				continue
			var items: Array = db.table_for(kind).keys().map(func(t): return fx.plain(kind, t, 1))
			for id in fx.PARTS:
				if fx.PARTS[id][0] == kind:
					items.append(fx.make(id, 1))
			for b in fx.CURSED:
				if load("res://scripts/Items/curses.gd").BOONS[b].kind == kind:
					items.append(fx.cursed(b, 1))
			for bare in [false, true]:
				g.equipped = db.starting_kit(cls)
				if bare:
					if slot in ["head", "haft", "face", "hook", "staff"]:
						continue
					g.equipped[slot] = null
				g.recalc()
				for it in items:
					tried += 1
					var after: Dictionary = g.equipped.duplicate()
					after[slot] = it
					var a: Dictionary = db.compute_stats(g.equipped, g.boons)
					var b: Dictionary = db.compute_stats(after, g.boons)
					var lines: Array = db.compare_bb_lines(it, g.equipped, g.boons, slot)
					var text := strip.sub("\n".join(lines), "", true)
					var label := "%s %s%s" % [slot, db.item_name(it), " (empty slot)" if bare else ""]
					var changed: Array = b.keys().filter(func(k): return str(a.get(k)) != str(b[k]))
					for k in changed:
						if QUIET.has(k) or (db._NEEDS.has(k) and not a.get(db._NEEDS[k])):
							continue
						# the one-stat change must make a line
						var one := a.duplicate()
						one[k] = b[k]
						if db.compare_lines(a, one)[0].contains("No change"):
							fails["%s has no line" % k] = label
					if text.contains("No change") and not changed.is_empty() and str(g.equipped.get(slot, {}).get("type") if g.equipped.get(slot) else "") != it.type:
						fails["%s: No change" % label] = str(changed)
					var card: String = scr._summary(it, slot)
					var head: String = strip.sub(scr._headline(it, after), "", true)
					if card == db.KIND_NAMES[kind] and head == "" and not changed.is_empty():
						fails["%s: the card says nothing" % label] = str(changed)
					if OS.get_environment("QA_LIST") != "":
						print("%s %s | %s | %s | %s" % [cls, label, card, head, text.replace("\n", "; ")])
	scr.free()
	for k in fails:
		print("COMPARE FAIL ", k, "  ", fails[k])
	print("COMPARE %s: %d parts tried, %d problems" % ["PASS" if fails.is_empty() else "FAIL", tried, fails.size()])
	quit(0 if fails.is_empty() else 1)
	return true
