extends "res://tools/qa/combo_beat_test.gd"
## The combo beat (ComboGroove): runs combo_beat_test's "timed" and "mixed" bots and prints every
## tick and drum sound with its time, so the layers (kick and hats from the 2nd tick,
## bass from the 3rd, snare from the 4th), the in-key tick notes and the break while a move is primed can
## be read off. Usage: godot --headless --path . -s tools/qa/groove_test.gd
var _hooked := false
var _clock := 0.0

func _init() -> void:
	_scen = ["timed", "mixed"]

func _physics_process(delta: float) -> bool:
	_clock += delta
	var sfx := root.get_node_or_null("Sfx")
	if sfx and not _hooked:
		_hooked = true
		sfx.played.connect(func(n: String):
			if n.begins_with("groove_") or n.begins_with("combo_tick") or n.begins_with("combo_encore"):
				print("GROOVE %7.2f  %s%s" % [_clock, n, "  (primed)" if sfx.groove.primed else ""]))
	return super(delta)
