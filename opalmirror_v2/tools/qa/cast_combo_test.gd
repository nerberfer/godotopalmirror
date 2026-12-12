extends SceneTree
## Arcanist: a spell cast mid-swing goes off and leaves the melee combo running (Drayton, Dec 2026:
## casting used to wait for the swing, which broke combos up).
## Usage: godot --headless --path . -s tools/qa/cast_combo_test.gd
var _f := 0
var _p = null
var _phase0 := ""
var _charges0 := 0

func _physics_process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		game.player_class = "arcanist"
		game.start_sandbox()
	elif _f == 60:
		_p = get_first_node_in_group("Player")
		_p.spell_charges = 3
		_p.melee.press()
	elif _f > 60 and _f < 140 and _p.melee.phase in ["wind", "strike"] and _phase0 == "":
		_phase0 = _p.melee.phase
		_charges0 = _p.spell_charges
		Input.action_press("block")
	elif _phase0 != "" and Input.is_action_pressed("block"):
		Input.action_release("block")
		var cast_ok: bool = _p.spell_charges < _charges0
		var still: bool = _p.melee.phase != ""
		print("CAST %s cast mid-swing (in %s): charges %d -> %d, combo still running: %s (%s)" % [
				"PASS" if cast_ok and still else "FAIL", _phase0, _charges0, _p.spell_charges, still, _p.melee.phase])
		quit(0)
	elif _f > 200:
		print("CAST FAIL never got a swing going")
		quit(1)
	return false
