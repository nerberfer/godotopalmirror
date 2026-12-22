extends "res://tools/qa/combo_beat_test.gd"
## The combo beat (ComboGroove): runs combo_beat_test's "timed" and "mixed" bots and prints every
## tick and drum sound with its time, so the layers (the ladder in COMBO_BEAT.md), the in-key tick
## notes and the clock's downbeats can be read off. Usage: godot --headless --path . -s tools/qa/groove_test.gd
var _hooked := false
var _clock := 0.0

func _init() -> void:
	_scen = ["timed", "mixed"]

func _physics_process(delta: float) -> bool:
	_clock += delta
	var sfx := root.get_node_or_null("Sfx")
	if sfx and not _hooked:
		_hooked = true
		var game := root.get_node_or_null("Game")
		if game and game.music_v2:                 # this test is for the classic combo beat (music 2.1 is the default)
			game.music_mode = "classic"
			sfx.switch_music()
		sfx.played.connect(func(n: String):
			if n.begins_with("groove_") or n.begins_with("combo_tick") or n.begins_with("combo_encore"):
				print("GROOVE %7.2f  %s%s" % [_clock, n, "  (primed)" if sfx.groove.primed else ""]))
	return super(delta)
