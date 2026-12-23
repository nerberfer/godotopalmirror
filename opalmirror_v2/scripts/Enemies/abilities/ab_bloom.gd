extends EnemyAbility
class_name AbBloom
## THE THORN HYDRA - its bulb open (HydraBoss hands over to this; never picked). All three heads off, or you came over the
## hedge on its own neck: the petals fall back from the heart, which is Exposed, and nothing attacks. Spend the combo you
## built. Then the petals close with a heave that throws you clear (no damage) and the heads grow back.

const FALL := 0.7                # the petals falling open
const TIME := 7.0
const RIDE_TIME := 6.0           # after the flight
const SHUT := 1.0                # closing: they rise round you, then the heave
const GROW := 1.5                # the heads growing back, before anything else happens

enum Phase { OPEN, SHUT, GROW }
var _phase := Phase.OPEN
var _t := 0.0
var _len := 0.0
var _ride := false
var boss: HydraBoss


func _init() -> void:
	committed = true
	needs_sight = false


func usable(_dist: float, _sees: bool) -> bool:
	return false


func enter():
	boss = enemy.get_node("Boss") as HydraBoss
	_ride = boss.rode
	_phase = Phase.OPEN
	_t = 0.0
	_len = HydraBoss.RIDE_TIME + RIDE_TIME if _ride else FALL + TIME
	enemy.stop()
	enemy.expose_fallen(_len)
	enemy.play_anim(enemy.idle_anim)
	boss.open_petals(1.0)
	if boss.hedge and not _ride:
		boss.hedge.bow()
	Sfx.play_at("hydra_bloom", enemy.center(), 3.0)
	if not _ride and enemy.player_alive():
		enemy.player.melee.carry_counter()       # the string you cut them with carries on to the heart
		enemy.player.add_shake(0.3)


func process(delta: float):
	_t += delta
	enemy.strike_in = 99.0
	match _phase:
		Phase.OPEN:
			if not _ride and _t < 2.5 and enemy.player_alive() and enemy.distance_to_player() > 3.2:
				enemy.player.melee.keep_counter()
			if _t >= _len:
				_phase = Phase.SHUT
				_t = 0.0
				enemy.close_weak()
				boss.open_petals(0.35)
				Sfx.play_at("hydra_shut", enemy.center(), 1.0)
		Phase.SHUT:
			if enemy.model:
				(enemy.model as EnemyModel).raise = -0.12 * smoothstep(0.0, 0.8, _t)
			if _t >= SHUT:
				_phase = Phase.GROW
				_t = 0.0
				boss.open_petals(0.0)
				boss.push_out()
				if enemy.model:
					(enemy.model as EnemyModel).press(-6.0)
				if not _ride or boss.heads_left() == 0:
					boss.stage = mini(boss.stage + 1, 2)
					for h in 3:
						boss.regrow(h)
		Phase.GROW:
			if enemy.model:
				(enemy.model as EnemyModel).raise = move_toward((enemy.model as EnemyModel).raise, 0.0, delta)
			if _t >= GROW:
				finish()


func physics_process(_delta: float):
	enemy.stop()


func exit():
	super.exit()
	enemy.close_weak()
	if enemy.model:
		(enemy.model as EnemyModel).raise = 0.0
	if boss:
		boss.open_petals(0.0)
		if boss.hedge:
			boss.hedge.stand()
