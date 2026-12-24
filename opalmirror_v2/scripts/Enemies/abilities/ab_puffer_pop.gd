extends AbPuffer
class_name AbPufferPop
## SPOREMOTHER - fed too many of her own spores (PufferBoss): she swells up tight, bursts and drops to the floor, a torn sack, Exposed. Then she
## fills herself again and the next stage of the fight begins.

const SWELL := 0.75               # the pop clip bursts here (spore_boss_rig.py)
const DOWN := 1.15                # and she is on the floor
@export var open_time := 6.0
const FILL := 1.3                 # the fill clip

enum Phase { SWELL, FALL, OPEN, FILL }
var phase := Phase.SWELL
var _hover := 0.0


func enter():
	phase = Phase.SWELL
	_t = 0.0
	_hover = enemy.hover_height
	boss().pops += 1
	enemy.strike_in = 99.0
	enemy.winding = 0.0
	stay_facing()                                    # she lies as she fell (Drayton: "when downed she shouldn't spin to face me")
	enemy.play_anim("pop", 1.0, true)
	Sfx.play_at("mother_swell", enemy.center(), 2.0)


func step(_delta: float) -> void:
	enemy.strike_in = 99.0
	match phase:
		Phase.SWELL:
			if _t >= SWELL:
				phase = Phase.FALL
				enemy.hover_height = 0.0
				enemy.expose_fallen(DOWN - SWELL + open_time)
				enemy.hide_mult = 1.0
				enemy.take_hit(Attack.new(enemy.health_component.MaxHealth * PufferBoss.BURST, enemy.player, 0.0))
				if enemy.is_dead:
					return
				boss().stuck.burst(enemy.get_parent())
				var at := enemy.center()
				FX.puffs(enemy.get_parent(), at, SporeWeb.COLOR, 44, 6.0, 0.35, -1.0, 1.0)
				FX.burst(enemy.get_parent(), at, Color(0.85, 1.0, 0.6), 20, 7.0, 0.12, -4.0, 0.5)
				Sfx.play_at("mother_pop", at, 4.0)
				if enemy.player_alive():
					enemy.player.add_shake(0.6)
		Phase.FALL:
			if _t >= DOWN:
				phase = Phase.OPEN
				FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 1.8, SporeWeb.COLOR.darkened(0.4))
				enemy.play_anim("popped", 1.0, true)
		Phase.OPEN:
			if _t >= DOWN + open_time:
				phase = Phase.FILL
				enemy.face_lock = Vector3.ZERO
				_t = 0.0
				enemy.close_weak()
				enemy.hide_mult = PufferBoss.HIDE
				enemy.play_anim("fill", 1.0, true)
				enemy.hover_height = _hover
				Sfx.play_at("mother_fill", enemy.center())
		Phase.FILL:
			if _t >= FILL:
				boss().next_stage()
				finish()


func exit():
	super()
	enemy.hide_mult = PufferBoss.HIDE
	enemy.face_lock = Vector3.ZERO
	enemy.close_weak()
	enemy.hover_height = _hover
