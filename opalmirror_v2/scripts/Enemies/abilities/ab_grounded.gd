extends EnemyAbility
class_name AbGrounded
## CRYSTAL WISP - Grounded (Drayton, Dec 20 2026). A melee hit from the air (a jump or dash-jump strike, the air
## special: `Enemy.air_struck`, from `Player.deal_melee_hit`) knocks it out of the air: it drops, tumbles onto its
## side with a glassy clatter and lies dazed on the floor (clip `grounded`, wisp_rig.py GROUND_LEN 2.4 s, righting
## itself from GROUND_RIGHT 1.9 s), in reach and doing nothing: a string's opening. Then it floats back up. Knocked down
## over a chasm, it falls in and shatters. It can't be grounded again for REGROUND_CD after it rises. Teaches the air
## strikes: it hovers high, and over chasms out of reach of anything else. Not an attack: never picked, only entered.

const TIME := 2.4               # GROUND_LEN
const REGROUND_CD := 3.0
const PIT_DROP := 4.0           # fallen this far below where it was knocked: into a chasm

var _t := 0.0
var _from_y := 0.0
var _landed := false


func _init() -> void:
	needs_sight = false
	return_state = "EnemyKite"
	cooldown = REGROUND_CD


func usable(_dist: float, _sees: bool) -> bool:
	return false                    # never picked as an attack


func can_ground() -> bool:
	return _cd <= 0.0 and not enemy.is_dead and enemy.flying


func enter():
	_t = 0.0
	_landed = false
	_from_y = enemy.global_position.y
	enemy.flying = false
	enemy.stop()
	enemy.calm()
	enemy.play_anim("grounded", 1.0, true)
	FX.burst(enemy.get_parent(), enemy.center(), Color(1.0, 0.7, 0.9), 10, 3.0, 0.1)


func process(delta: float):
	_t += delta
	if not _landed and enemy.is_on_floor():
		_landed = true
		Sfx.play_at("wisp_grounded", enemy.global_position)
		FX.debris(enemy.get_parent(), enemy.global_position + Vector3.UP * 0.2, Color(0.85, 0.8, 0.95), 8, 2.0, 0.08, -9.0, 0.4)
		FX.dust_ring(enemy.get_parent(), enemy.global_position + Vector3.UP * 0.05, 1.0)
	if enemy.global_position.y < _from_y - PIT_DROP:
		enemy.health_component.damage(Attack.new(enemy.health_component.health + 1.0, enemy.player, 0.0))
		return
	if _t >= TIME:
		finish()


func physics_process(_delta: float):
	enemy.stop()


func exit():
	enemy.flying = true             # floats back up to its hover height
	super.exit()
