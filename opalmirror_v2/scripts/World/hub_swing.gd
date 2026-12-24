class_name HubSwing
extends SwingStone
## A great stone on a chain, swinging across the hub course's narrow walk. The three swing one after the other, timed so that
## a run started as the first one clears you takes you past all three without stopping. A hit throws you off the walk.

const LENGTH := 8.6

var _s := 0.0


func setup(s: float, b: RuinBuilder) -> void:
	_s = s
	length = LENGTH
	# (turned so that x is out across the walk)
	hang(b, RuinHub.at(s, 0.0, RuinHub.LOW + 1.05 + LENGTH), RuinHub.turn(s), (s - float(RuinHub.SWING[0])) / Player.RUN_SPEED)
