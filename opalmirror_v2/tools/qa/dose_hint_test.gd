extends SceneTree
## The health glass shows what a raised flask's next dose heals (Player.next_dose, Vitals.set_dose), and drinking gives
## exactly that: a plain flask, one that would overfill you, healing bonuses, the slow Troll Draught, and an empty one.
## With a window it also saves each state to QA_OUT (default /tmp/hud/dose).
##   godot --headless --path . --fixed-fps 60 -s tools/qa/dose_hint_test.gd
# [name, flask type, health share, healing bonus, doses]
const CASES := [["plain", "tonic", 0.25, 1.0, 3], ["overfill", "tonic", 0.85, 1.0, 3], ["bonus", "tonic", 0.25, 1.5, 3],
	["draught", "draught", 0.1, 1.0, 2], ["empty", "tonic", 0.25, 1.0, 0]]
var _f := 0
var _t := 0
var _k := -1
var _fails := 0
var _told := Vector2.ZERO
var _was := 0.0


func _check(what: String, ok: bool, info := "") -> void:
	print("  %s  %s  %s" % ["ok   " if ok else "FAIL ", what, info])
	if not ok:
		_fails += 1


func _shot(id: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var out := OS.get_environment("QA_OUT") if OS.get_environment("QA_OUT") != "" else "/tmp/hud/dose"
	DirAccess.make_dir_recursive_absolute(out)
	root.get_texture().get_image().save_png("%s/%s.png" % [out, id])


func _process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null or _f < 3:
		return false
	if _f == 3:
		game.dev_floor = 1
		game.start_run_as("guardian")
	if _f < 60:
		return false
	var hud = get_first_node_in_group("HUD")
	var p = get_first_node_in_group("Player")
	if _f == 60:
		game.skill_points = 0
		hud._close_skills()
		paused = false
		for e in get_nodes_in_group("Enemy"):
			e.queue_free()
	var hc = p.health_component
	var v = hud._vitals
	_t += 1
	if _k < 0 or _t > 70:
		_k += 1
		_t = 0
		if _k >= CASES.size():
			print("DOSE HINT " + ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
			quit(1 if _fails else 0)
			return true
		var n: Array = CASES[_k]
		game.equipped["flask"] = {"kind": "flask", "type": n[1], "rarity": 0, "level": 1, "affixes": []}
		game.recalc()
		game.potions = n[4]
		game.potions_changed.emit(game.potions)
		hc.heal_mult = n[3]
		hc.health = hc.MaxHealth * float(n[2])
		hc.health_changed.emit(hc.health, hc.MaxHealth)
		p._regen_t = 0.0
		p._flask_up = true
		return false
	var c: Array = CASES[_k]
	if _t == 30:
		_shot(c[0])
		if c[0] == "empty":
			_check("empty: nothing shown", not v._dose_on and v._dose_a == 0.0)
			return false
		_told = p.next_dose()
		_was = hc.health
		_check(c[0] + ": shown", v._dose_a == 1.0 and absf(v._dose - _told.y) < 0.01, "+%.1f of %.0f" % [_told.y, hc.MaxHealth])
		p._finish_drink()
		if c[0] == "draught":
			p._update_flask(0.0)
			_check("draught: the first dose shows as coming", absf(p.next_dose().x - _told.y) < 1.0, str(p.next_dose()))
			p._update_flask(p._regen_t)
		_check(c[0] + ": the dose gives that", absf(hc.health - _was - _told.y) < 0.5, "+%.1f" % (hc.health - _was))
	if _t == 32:
		p._flask_up = false
	if _t == 60:
		_check(c[0] + ": gone once lowered", v._dose_a == 0.0)
	return false
