extends AbSandSweep
class_name AbBossClaw
## GULPING MOSSBACK - claw swipe: one arm hauled up and back, then raked low across the floor in front of it. Jump it. Only for someone
## standing close (ToadBoss), from either side. It shuffles after you while the arm is up, so a step back won't clear it.
const STOP_AT := 2.0
const CUE := preload("res://audio/sfx/enemy/mossback_claw.wav")


func _init() -> void:
	super()
	committed = true
	max_range = 4.6
	cooldown = 0.0
	REACH = 5.2
	HALF_ANGLE = deg_to_rad(80.0)
	early_marker = true                  # (no floor sector is drawn under a 3D model; this makes it turn and follow you)
	cue_sound = ""


func enter():
	sweep_sign = -1.0 if randf() < 0.5 else 1.0
	cue_anim = "swipe" if sweep_sign < 0.0 else "swipe_l"
	super()
	play_cue(CUE, 0.0)


func _wind_up(_delta: float) -> void:
	enemy.face_lock = _dir
	if enemy.distance_to_player() > STOP_AT + 0.4:
		enemy.move(_dir, enemy.run_speed)
	else:
		enemy.stop()


func physics_process(_delta: float):
	if _locked:
		enemy.stop()
