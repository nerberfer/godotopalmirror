extends EnemyAbility
class_name AbThicket
## THE THORN HYDRA - nearly dead, it raises its hedge (HydraBoss.want_hedge), once. It draws in, roars, any cut heads grow back,
## and thorns burst up in a ring round it; if you are standing there you are thrown clear first. The bulb gapes behind them,
## its heart in sight: AbHydra's Fang is the way over.

const DRAW := 1.1
const RISE := 1.6
var _t := 0.0
var _up := false
var boss: HydraBoss


func _init() -> void:
	committed = true
	needs_sight = false
	max_range = 60.0
	cooldown = 0.0
	weight = 1000.0              # as soon as it may


func usable(_dist: float, _sees: bool) -> bool:
	boss = enemy.get_node_or_null("Boss") as HydraBoss
	return boss != null and boss.want_hedge


func enter():
	_t = 0.0
	_up = false
	enemy.stop()
	boss.stage = 2                       # the longest phrases
	Sfx.play_at("hydra_roar", enemy.center(), 4.0)
	for h in 3:
		boss.regrow(h)


func process(delta: float):
	_t += delta
	enemy.strike_in = 99.0
	for h in 3:                                          # all three rear up and scream
		if boss.mode[h] in [HydraBoss.Mode.IDLE, HydraBoss.Mode.BUSY, HydraBoss.Mode.FREE]:
			boss.set_mode(h, HydraBoss.Mode.BUSY)
			var f := boss.facing().rotated(Vector3.UP, [-0.9, 0.9, 0.0][h])
			var u := smoothstep(0.0, DRAW, _t)
			boss.seek(h, enemy.floor_point() + f * (0.6 + 0.7 * u) + Vector3.UP * (2.4 + 1.1 * u),
					(f + Vector3.UP * (0.2 + 0.8 * u)).normalized(), u, 6.0, delta)
			boss.necks.aim[h] = boss.necks.aim[h].rotated(Vector3.UP, sin(_t * 31.0 + h) * 0.03 * u)
	if _t >= DRAW and not _up:
		_up = true
		if enemy.distance_to_player() < HydraHedge.R + 1.6:
			boss.push_out()
		boss.raise_hedge()
	if _t >= DRAW + RISE:
		finish()


func physics_process(_delta: float):
	enemy.stop()


func exit():
	if boss:
		for h in 3:
			if boss.mode[h] == HydraBoss.Mode.BUSY:
				boss.pull_free(h)
	super.exit()
