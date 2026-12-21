extends SceneTree
## The whole combo system from the start, and the opal chest for a floor with no health lost.
## Usage: godot --headless --path . -s tools/qa/opal_test.gd
##   unlocked:  a fresh run has every special strike and Encore (MeleeCombo primes them)
##   clean:     a new floor starts with the opal chest on
##   perfect:   a perfect block (no health lost) keeps it on
##   hurt:      losing health turns it off for the rest of the floor
##   next:      the next floor turns it back on
## What an opal chest holds is in chest_test.gd.
## Prints one PASS/FAIL line per check.
var _f := 0
var _game = null
var _p = null
var _results: Array = []


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_game.start_run_as("guardian")
		return false
	if _f < 60:
		return false
	if _f == 60:
		_p = get_first_node_in_group("Player")
		var m = _p.melee
		var all: bool = _game.special_unlocked("dash") and _game.special_unlocked("air") \
				and _game.special_unlocked("slide") and _game.special_unlocked("encore")
		_check("a fresh run has every strike and Encore", all and m._move_special("dash") == "dash"
				and m._move_special("slide") == "slide", "dash='%s' slide='%s'" % [m._move_special("dash"), m._move_special("slide")])
		_check("a new floor starts with the opal chest on", _game.opal_on() and not _game.sandbox)
		_p.melee.perfect_block()                         # a perfect block loses no health
		_check("a perfect block keeps it on", _game.opal_on())
		_p.health_component.clear_invuln()
		_p.health_component.damage(Attack.new(5.0, null, 0.0))
		_check("losing health turns it off", not _game.opal_on())
		_p.health_component.clear_invuln()
		_p.health_component.heal(100.0)
		_check("healing doesn't bring it back", not _game.opal_on())
		_game.floor_hurt = false                         # (what next_floor does, without reloading)
		_check("the next floor turns it back on", _game.opal_on())
		_done()
		return true
	return false


func _done() -> void:
	var failed := false
	for r in _results:
		print("OPAL ", r)
		if String(r).begins_with("FAIL"):
			failed = true
	quit(1 if failed else 0)
