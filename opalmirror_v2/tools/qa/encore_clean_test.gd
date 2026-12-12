extends SceneTree
## Encore loops only a clean string (Drayton, Dec 2026): after a timed finisher, MeleeCombo._can_chain
## allows the loop only if every attack in the string landed (_string_clean); after a whiff the
## finisher ends the string.
## Usage: godot --headless --path . -s tools/qa/encore_clean_test.gd
var _f := 0

func _physics_process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		game.player_class = "guardian"
		game.start_sandbox()
	elif _f == 50:
		var m = get_first_node_in_group("Player").melee
		m.step_i = m._chain().size() - 1               # on the finisher
		m._perfect = true
		m._broken = false
		m._string_clean = true
		var clean: bool = m._can_chain()
		m._whiff()                                     # a strike earlier in the string hit nothing
		var dirty: bool = m._can_chain()
		print("ENCORE %s clean string can loop: %s, after a whiff: %s" % ["PASS" if clean and not dirty else "FAIL", clean, dirty])
		quit(0)
	return false
