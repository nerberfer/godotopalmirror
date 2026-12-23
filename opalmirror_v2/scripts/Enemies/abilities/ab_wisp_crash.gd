extends AbWisp
class_name AbWispCrash
## UNBROKEN WISP - all three rings stopped (WispBoss): nothing holds it up any more. It drops to the floor, its rings clattering down
## round it, and lies Exposed; all your damage gets through. Then it rises, the rings start one after another, and the next stage begins.
## Clips `crash` (it is down at DOWN), `down` and `rise` (wisp_boss_rig.py).

const DOWN := 0.6
const RISE := 1.5
const HURT := 0.04                # of its health, the fall
@export var open_time := 6.0

enum Phase { FALL, OPEN, RISE }
var phase := Phase.FALL
var _hover := 0.0
var _woke := 0


func enter():
	phase = Phase.FALL
	_t = 0.0
	_woke = 0
	_hover = enemy.hover_height
	boss().crashes += 1
	enemy.strike_in = 99.0
	enemy.winding = 0.0
	enemy.hide_mult = 1.0
	enemy.hover_height = 0.0
	stay_facing()
	enemy.play_anim("crash", 1.0, true)
	enemy.expose_fallen(DOWN + open_time)
	Sfx.play_at("wisp_crash", enemy.center(), 2.0)


func step(_delta: float) -> void:
	enemy.strike_in = 99.0
	match phase:
		Phase.FALL:
			if _t >= DOWN:
				phase = Phase.OPEN
				enemy.take_hit(Attack.new(enemy.health_component.MaxHealth * HURT, enemy.player, 0.0))
				if enemy.is_dead:
					return
				FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 2.2, Color(0.6, 0.5, 0.8))
				FX.debris(enemy.get_parent(), enemy.center(), Color(0.7, 0.5, 0.95), 26, 5.0, 0.12, -9.0, 0.8)
				enemy.play_anim("down", 1.0, true)
				if enemy.player_alive():
					enemy.player.add_shake(0.55)
		Phase.OPEN:
			if _t >= DOWN + open_time:
				phase = Phase.RISE
				_t = 0.0
				enemy.close_weak()
				enemy.hide_mult = 1.0 - 3.0 * WispBoss.SHARE
				enemy.hover_height = _hover
				enemy.play_anim("rise", 1.0, true)
				Sfx.play_at("wisp_rise", enemy.center())
		Phase.RISE:
			if _woke < 3 and _t > 0.4 + 0.3 * _woke:
				boss().wake(_woke)
				_woke += 1
			if _t >= RISE:
				finish()
				boss().next_stage()


func exit():
	super()
	enemy.face_lock = Vector3.ZERO
	enemy.close_weak()
	enemy.hover_height = _hover
