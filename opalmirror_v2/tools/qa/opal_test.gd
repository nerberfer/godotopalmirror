extends SceneTree
## The whole combo system from the start, and the opal chest for a floor with no health lost.
## Usage: godot --headless --path . -s tools/qa/opal_test.gd
##   unlocked:  a fresh run has every special strike and Encore (MeleeCombo primes them)
##   clean:     a new floor starts with the opal chest on
##   perfect:   a perfect block (no health lost) keeps it on
##   hurt:      losing health turns it off for the rest of the floor
##   next:      the next floor turns it back on
##   loot:      opal gold drops a legendary, opal silver an epic, opal bronze an uncommon or better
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
		_loot()
		_done()
		return true
	return false


## Open an opal clear chest of each tier and read the parts it drops.
func _loot() -> void:
	var chest_scene := load("res://scenes/world/chest.tscn")
	var want := {"gold": 4, "silver": 3, "bronze": 1}
	for tier in ["gold", "silver", "bronze"]:
		for trial in 6:                                  # rolls are random: the floor must hold every time
			var holder := Node3D.new()
			_p.get_parent().add_child(holder)
			var c = chest_scene.instantiate()
			c.tier = tier
			c.opal = true
			holder.add_child(c)
			c._open_clear_chest(Vector3.FORWARD)
			var best := -1
			for n in holder.get_children():
				var it = n.get("item")
				if it != null:
					best = maxi(best, int(it.rarity))
			holder.queue_free()
			if best < want[tier]:
				_check("opal %s loot" % tier, false, "best rarity %d < %d" % [best, want[tier]])
				return
		_check("opal %s loot" % tier, true, "always rarity >= %d" % want[tier])


func _done() -> void:
	var failed := false
	for r in _results:
		print("OPAL ", r)
		if String(r).begins_with("FAIL"):
			failed = true
	quit(1 if failed else 0)
