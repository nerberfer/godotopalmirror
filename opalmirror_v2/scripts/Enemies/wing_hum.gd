extends AudioStreamPlayer3D
## The Scarab's wings, heard all the time it flies (Drayton, Dec 21 2026: only its wind-up had a sound): a quiet loop that
## follows what the model is doing. It drops away under the dive's wind-up so that buzz stays the clear cue, screams in the
## dive, sputters while it is dazed, and stops when it dies. The clip names are scarab_rig.py's.

const LOOP := preload("res://audio/sfx/enemy/scarab_wings.wav")
## clip -> [pitch, volume dB]
const FLIGHT := {"fly": [1.0, -21.0], "dive_windup": [1.1, -30.0], "dive": [1.75, -15.0], "crash": [0.7, -19.0],
	"stunned": [0.72, -21.0], "rise": [1.3, -18.0],
	# the Scarab Sunroller's (scarab_boss_rig.py): under its cues, and silent on its feet or its back
	"ram_windup": [1.1, -30.0], "shear_windup": [1.2, -30.0], "slam_windup": [1.3, -28.0], "shear": [1.5, -15.0], "slam": [0.9, -24.0],
	"land": [0.6, -60.0], "stand": [0.6, -60.0], "roll": [0.6, -60.0], "serve": [0.6, -60.0], "bat": [0.6, -60.0], "flip": [0.6, -45.0],
	"flipped": [0.7, -34.0], "right": [0.7, -40.0]}
const STALL := 0.75              # s between its wings cutting out while dazed (half the rig's STUN loop)

## A bigger beetle's wings beat lower and carry further: x pitch, + dB.
@export var deep := 1.0
@export var loud := 0.0
var _own := 1.0                  # each scarab's own pitch, so a pack doesn't hum as one
var _t := 0.0


func _ready() -> void:
	var s := LOOP.duplicate() as AudioStreamWAV
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = int(s.get_length() * s.mix_rate)
	stream = s
	bus = &"SFX"
	max_distance = 16.0
	unit_size = 4.0
	volume_db = -40.0
	_own = randf_range(0.92, 1.09) * deep
	play(randf() * s.get_length())


func _process(delta: float) -> void:
	var enemy := get_parent()
	if enemy.is_dead or not enemy.is_physics_processing():     # (the title screen's scarabs have no physics: silent there)
		stop()
		set_process(false)
		return
	_t += delta
	var to: Array = FLIGHT.get(enemy._anim, FLIGHT["fly"])
	var pitch: float = to[0]
	var vol: float = to[1]
	if enemy._anim == "stunned":
		var out := maxf(0.0, sin(TAU * _t / STALL))
		pitch *= 1.0 - 0.3 * out
		vol -= 9.0 * out
	pitch_scale = lerpf(pitch_scale, pitch * _own, minf(delta * 12.0, 1.0))
	volume_db = lerpf(volume_db, vol + loud, minf(delta * 12.0, 1.0))
