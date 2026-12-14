extends AbSlam
class_name AbToadSwipe
## TOAD LEAPER - Swipe (Drayton, Dec 13 2026). A swish (toad_swish) and a WIND_STD wind-up, then a
## low sweep in front of it (reach): jump over it. In the air as it passes, a jump just before
## (SHOCKWAVE.JUMP_WINDOW) is a counter. Dodged or missed, it skips back RETREAT m, so you close
## the gap with a dash strike or a grapple and keep moving.
const RETREAT := 4.5
const CLEAR_H := 0.3              # feet this far up as it passes clear the sweep
const SHOCKWAVE := preload("res://scripts/World/shockwave.gd")


func _init() -> void:
	super()
	dodged_by = ["jump"]
	windup = WIND_STD
	max_range = 2.6
	cooldown = 2.0
	weight = 3.0
	reach = 2.5
	anim = "swipe"


func process(delta: float):
	_t -= delta
	if not _struck and _t <= 0.0:
		_struck = true
		enemy.lunge(0.3)
		FX.dust_ring(enemy.get_parent(), enemy.floor_point() + enemy.direction_to_player() * 1.2, 0.8)
		var landed := false
		if enemy.player_alive() and enemy.distance_to_player() <= reach + 0.4:
			var p: Player = enemy.player
			var feet := p.global_position.y - Player.FEET
			if not p.is_on_floor() and feet - enemy.global_position.y > CLEAR_H:
				p.melee.try_dodge(["jump"], SHOCKWAVE.JUMP_WINDOW)   # over it: a counter if the jump was just before
			else:
				landed = true
				enemy.hit_player(damage_mult, 5.0)
		if not landed:
			_retreat()
	if _struck and _t <= -0.45:
		finish()


## A skip backwards, away from you (decays like a knockback: Enemy._knock).
func _retreat() -> void:
	if not enemy.player_alive():
		return
	var away := enemy.global_position - enemy.player.global_position
	away.y = 0.0
	if away.length() < 0.01:
		return
	enemy._knock = away.normalized() * RETREAT * 8.0
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 0.7)
	Sfx.play_at("toad_leap", enemy.global_position)
