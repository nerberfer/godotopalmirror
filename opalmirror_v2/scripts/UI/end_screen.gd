extends Control
## The end of a run (Drayton, Dec 22 2026): a death drains the world to blood red, the last mirror turns it gold. On
## the left what happened, the run's numbers and the menu; on the right the symbol the run's skill path drew.
## No class_name on purpose: the HUD preloads it.

const MenuArt := preload("res://scripts/UI/menu_art.gd")
const MenuList := preload("res://scripts/UI/menu_list.gd")
const PathSymbol := preload("res://scripts/UI/path_symbol.gd")
const RunLog := preload("res://scripts/Important/run_log.gd")
const RunLogScreen := preload("res://scripts/UI/run_log_screen.gd")
const Unlocks := preload("res://scripts/Important/unlocks.gd")
const OPAL := Color(0.62, 0.9, 1.0)
const DIED := {"saturation": 0.0, "tint": Color(0.95, 0.25, 0.21), "left": 0.9, "left_reach": 0.7, "right": 0.75, "right_reach": 0.55}
const WON := {"saturation": 0.25, "tint": Color(1.0, 0.78, 0.45), "left": 0.88, "left_reach": 0.7, "right": 0.75, "right_reach": 0.55}
const FADE := 0.7                 # s the world takes to turn; the words follow
const DRAW_TIME := 2.4            # s the symbol takes to draw itself

var list: MenuList
var see_run: Button
var again: Button
var pool: Button
var values := {}                  # what the numbers read, by name ("Level", "Kills"...)
var _back: ColorRect
var _front: Control
var _titles: Array[Label] = []
var _sub: Label
var _stats: GridContainer
var _combo: HBoxContainer
var _best: Label
var _symbol: PathSymbol
var _caption: Label
var _tw: Tween
var _goals: VBoxContainer         # what is next at the opal pool, and how far this run has brought it


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	_back = MenuArt.backdrop(DIED)
	add_child(_back)
	_front = Control.new()
	_front.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_front.mouse_filter = MOUSE_FILTER_IGNORE
	_back.add_child(_front)
	for i in 2:
		var t := MenuArt.title("", 34)
		_front.add_child(t)
		_titles.append(t)
	_sub = MenuArt.label("", 10)
	_front.add_child(_sub)
	_stats = GridContainer.new()
	_stats.columns = 4
	_stats.add_theme_constant_override("h_separation", 8)
	_stats.add_theme_constant_override("v_separation", 0)
	_stats.mouse_filter = MOUSE_FILTER_IGNORE
	_stats.position = Vector2(38, 98)
	_front.add_child(_stats)
	_combo = HBoxContainer.new()
	_combo.add_theme_constant_override("separation", 8)
	_combo.mouse_filter = MOUSE_FILTER_IGNORE
	_combo.position = Vector2(38, 130)
	_front.add_child(_combo)
	_best = MenuArt.label("", 8, MenuArt.C_DIM)
	_best.position = Vector2(38, 146)
	_front.add_child(_best)
	list = MenuList.new()
	list.position = Vector2(30, 164)
	_front.add_child(list)

	_symbol = PathSymbol.new()
	_symbol.anchor_left = 1.0
	_symbol.anchor_right = 1.0
	_symbol.anchor_top = 0.5
	_symbol.anchor_bottom = 0.5
	_symbol.offset_left = -202.0
	_symbol.offset_right = -26.0
	_symbol.offset_top = -98.0
	_symbol.offset_bottom = 78.0
	_front.add_child(_symbol)
	_caption = MenuArt.label("", 9, MenuArt.C_TEXT.darkened(0.08))
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.anchor_left = 1.0
	_caption.anchor_right = 1.0
	_caption.anchor_top = 0.5
	_caption.anchor_bottom = 0.5
	_caption.offset_left = -202.0
	_caption.offset_right = -26.0
	_caption.offset_top = 84.0
	_front.add_child(_caption)
	_goals = VBoxContainer.new()
	_goals.add_theme_constant_override("separation", -2)
	_goals.mouse_filter = MOUSE_FILTER_IGNORE
	_goals.anchor_left = 1.0
	_goals.anchor_right = 1.0
	_goals.anchor_top = 1.0
	_goals.anchor_bottom = 1.0
	_goals.offset_left = -270.0
	_goals.offset_right = -26.0
	_goals.offset_bottom = -4.0
	_goals.grow_vertical = GROW_DIRECTION_BEGIN
	_front.add_child(_goals)


func open(won: bool, killer: String = "") -> void:
	var ramp: Array = MenuArt.GOLD if won else MenuArt.BLOOD
	MenuArt.set_look(_back, WON if won else DIED)
	var words := ["The Mirror", "Is Behind You"] if won else ["You Died", ""]
	for i in 2:
		var t := _titles[i]
		t.text = words[i]
		t.add_theme_font_size_override("font_size", Game.font_px(25 if won else 38))
		t.position = Vector2(34 + i * 16, 8 + i * 28 if won else 12)
		t.reset_size()
		MenuArt.set_ramp(t.material, ramp)
	if won:
		_sub.text = "Run complete: all %d floors" % Game.floor_num
	else:
		_sub.text = ("Killed by %s" % killer) if killer != "" else "The mirror still waits below."
	_sub.position = Vector2(38, 74)
	_fill_stats()
	_best.text = ("Deepest: floor %d" % Game.best_floor + ("  ·  level %d" % Game.best_level if Game.tree_rules else "")) if Game.best_floor > 0 and not won else ""
	refresh()
	see_run.visible = not Game.sandbox
	list.show_row(list.rows.find_custom(func(r): return r.button == see_run), not Game.sandbox)
	var n := Game.skills.size()
	_symbol.visible = n > 0
	if n > 0:
		_symbol.show_symbol(RunLog.symbol_of(Game.tree, Game.skills))
	_caption.visible = n > 0
	_caption.text = "The path you took  ·  %d skill%s" % [n, "" if n == 1 else "s"]
	visible = true
	list.start()
	if Game.pool_due() and pool:                         # (what comes next)
		list.set_hot(list.rows.find_custom(func(r): return r.button == pool))
		Game.pad.select_control.call_deferred(pool)
	_animate(n > 0)


## Out of the way of the pool, which opens over it.
func step_back(on: bool) -> void:
	_front.visible = not on


## Again after the opal pool was open over it: what is left to spend, and whether you can go on.
func refresh() -> void:
	list.show_row(list.rows.find_custom(func(r): return r.button == again), not Game.pool_due())      # (the pool comes first)
	if pool:
		var left := int(Game.progress.get("opal", 0))
		list.rows[list.rows.find_custom(func(r): return r.button == pool)].label.text = "Opal Pool  (%d)" % left
	for c in _goals.get_children():
		_goals.remove_child(c)
		c.queue_free()
	if Game.sandbox or Game.dev_run:
		return
	if not Game.tree_rules and not Game.all_open():     # (how near the next chest is)
		var cost: int = Unlocks.Chests.cheapest(Game.progress, Game.open_classes())
		var short := cost - int(Game.progress.get("opal", 0))
		if cost > 0:
			_goal("You can open an opal chest" if short <= 0 else "%d opal short of the next chest" % short, OPAL if short <= 0 else MenuArt.C_TEXT)
	var all := Game.missions_moved()
	var new: Array = all.filter(func(g): return g.ready).map(func(g): return Unlocks.gate_name(g.gate))
	if not new.is_empty():
		_goal("At the opal pool: " + ", ".join(new.slice(0, 3)), OPAL)
	all = all.filter(func(g): return not g.ready)
	if Game.tree_rules and not Unlocks.has(Game.progress, "skills") or all.is_empty():
		return
	var g: Dictionary = all[0]                          # the next one: the first this run moved, by its mission that is still to do
	var was: Array = Game.missions_were.get(g.gate, [])
	var on := {}
	for i in g.missions.size():
		var m: Dictionary = g.missions[i]
		if m.have < m.want and (on.is_empty() or i < was.size() and was[i].have < m.have):
			on = m
	_goal("Next, %s: %s%s" % [Unlocks.gate_name(g.gate), on.text, "  %d/%d" % [on.have, on.want] if on.want > 1 else ""], MenuArt.C_TEXT)


func _goal(text: String, c: Color) -> void:
	var l := MenuArt.label(text, Game.FONT_SMALL, c)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_goals.add_child(l)


func _fill_stats() -> void:
	for box: Container in [_stats, _combo]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	values = {"Floor": str(Game.floor_num), "Kills": str(Game.kills), "Level": str(Game.level), "Coins": str(Game.coins),
			"Time": RunLogScreen.clock(Game.run_time)}
	if not Game.tree_rules:
		values.erase("Level")
	if not Game.all_open() and not Game.sandbox:
		values["Opal"] = "+%d" % Game.opal_run
	for k: String in values:
		_stats.add_child(MenuArt.label(k, 9, MenuArt.C_DIM))
		var v := MenuArt.label(values[k], 9)
		v.custom_minimum_size.x = 46
		_stats.add_child(v)
	_fill_combo()


## "Best combo  x26  1234 damage  4th best": the run's longest combo, what it dealt, and its place among past runs.
func _fill_combo() -> void:
	var n := Game.best_links
	var place := Game.combo_place
	values["Best combo"] = "x%d" % n if n > 0 else "none"
	values["Combo damage"] = "%d damage" % roundi(Game.best_links_damage) if n > 0 else ""
	values["Combo place"] = "" if place == 0 else ("Your best yet!" if place == 1 else "%s best" % RunLogScreen.ordinal(place))
	_combo.add_child(MenuArt.label("Best combo", 9, MenuArt.C_DIM))
	for k: String in ["Best combo", "Combo damage", "Combo place"]:
		if values[k] != "":
			_combo.add_child(MenuArt.label(values[k], 9, RunLogScreen.C_GOLD if k == "Combo place" else MenuArt.C_TEXT))


## The world turns first, then the words, then the symbol draws itself.
func _animate(symbol: bool) -> void:
	if _tw:
		_tw.kill()
	var m := _back.material as ShaderMaterial
	m.set_shader_parameter("amount", 0.0)
	_front.modulate.a = 0.0
	_symbol.progress = 0.0
	_tw = create_tween()
	_tw.tween_method(func(v: float): m.set_shader_parameter("amount", v), 0.0, 1.0, FADE)
	_tw.parallel().tween_property(_front, "modulate:a", 1.0, FADE * 0.6).set_delay(FADE * 0.4)
	if symbol:
		_tw.tween_property(_symbol, "progress", 1.0, DRAW_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Previews: everything in place at once.
func finish() -> void:
	if _tw:
		_tw.custom_step(FADE + DRAW_TIME + 1.0)
