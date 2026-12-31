extends AbSandSweep
class_name AbToadSwipe
## TOAD LEAPER - Swipe (Drayton, Dec 14 2026: the first version had no tell and a step back beat it).
## Its cue (toad_swish) plays as it's chosen. A moss-green half-disc (REACH 4 m) is drawn on the
## floor for the whole WIND_TOAD wind-up, turning with you while the toad creeps in to CREEP_TO m;
## it locks for the last MeleeCombo.DODGE_TIME, then a low edge (CLEAR_HEIGHT) sweeps right to left
## over SWEEP_TIME (the Burrower's sweeps the other way). From CREEP_TO m you can't walk 4 m clear
## in that time: jump over the passing edge (a counter), or dash/slide out of the marked area.
## Dodged or missed, it skips back RETREAT m, so you close the gap with a dash strike or grapple.
const RETREAT := 4.5
const CREEP_TO := 1.5

var _landed := false


func _init() -> void:
	super()
	dodged_by = ["jump"]
	windup = WIND_TOAD
	clip_windup = WIND_STD
	start_pitch = WIND_STD / WIND_TOAD
	max_range = 2.6
	cooldown = 2.0
	weight = 3.0
	REACH = 4.0
	sweep_sign = -1.0
	early_marker = true
	cue_sound = ""                       # toad_swish plays when it's chosen (Enemy.ABILITY_SOUNDS)
	cue_anim = "swipe"
	fill_col = Color(0.36, 0.72, 0.28, 0.16)
	rim_col = Color(0.62, 1.0, 0.45, 0.85)
	edge_col = Color(0.45, 0.85, 0.3, 0.9)
	edge_bright = Color(0.85, 1.0, 0.7, 1.0)
	dust_col = Color(0.3, 0.55, 0.2, 0.0)


func enter():
	_landed = false
	super()


## Creep in so the marker can't be walked out of once it locks.
func _wind_up(_delta: float) -> void:
	if enemy.distance_to_player() > CREEP_TO:
		enemy.move(enemy.direction_to_player(), enemy.run_speed)
	else:
		enemy.stop()


func physics_process(_delta: float):
	if _locked or enemy.distance_to_player() <= CREEP_TO:
		enemy.stop()


func _sweep(p: Player) -> void:
	if _inside(p.global_position) and enemy.can_see_player() and enemy.height_gap() < CLEAR_HEIGHT \
			and enemy.height_gap() > -1.0:
		_landed = Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, 5.0, [])
		return
	super(p)


func finish() -> void:
	super()
	if not _landed:
		_retreat()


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
