extends AbWisp
class_name AbWispClimb
## UNBROKEN WISP - at the end of a chain it flies up out of your reach and leaves its rings hanging as the way to it (RingPath). Any
## strike of yours that lands while you are up there with it brings it down (WispBoss, AbWispCrash). It does nothing meanwhile: this is
## your opening. Out of time, it calls its rings home, comes down and starts the next chain.
## The way turns once you have learnt it: straight at first, then bent at the low ring and the upright one (BEND, by stage).

const UP := 5.4                   # m it hovers
const TIME := [12.0, 10.0, 9.0]   # s, by stage
const BEND := [0.0, 35.0, 60.0]   # degrees
const START := [3.0, 1.6]         # m from you to the first ring
const LEGS := [5.5, 4.2, 4.6]     # m along the floor: high to low, low to upright, upright to the wisp
const BESIDE := 1.9               # m from its middle that you end
const RIM := 1.8                  # m of floor left round all of it
const FLY := 11.0

var path: RingPath
var _to := Vector3.ZERO


func enter():
	_t = 0.0
	enemy.strike_in = 99.0
	enemy.winding = 0.0
	path = null
	_to = enemy.global_position
	enemy.play_anim("float")


## Once its last ring has gone by you.
func _rise() -> void:
	_t = 0.0
	enemy.hover_height = UP
	Sfx.play_at("wisp_rise", enemy.center())
	var spots := _plan()
	_to = spots[3]
	var mid := Vector3(_to.x, enemy.floor_point().y + UP + enemy.center().y - enemy.global_position.y, _to.z)
	var back: Vector3 = (spots[2] - spots[3]).normalized()
	path = RingPath.new()
	enemy.get_parent().add_child(path)
	path.lay(boss(), spots, mid + back * BESIDE - Vector3.UP * 0.4)
	boss().hang(path)


## The four points of the way on the floor, all of it over the island and as near ahead of you as it can be.
func _plan() -> Array:
	var p := enemy.player
	var floor_y := enemy.floor_point().y
	var from := Vector3(p.global_position.x, floor_y, p.global_position.z)
	var look: Vector3 = -p.camera.global_basis.z
	look.y = 0.0
	look = look.normalized() if look.length() > 0.05 else enemy.direction_to_player() * -1.0
	var isle := BossIsland.of(enemy)
	var bend: float = BEND[mini(boss().stage, 2)]
	var hand := 1.0 if randf() < 0.5 else -1.0
	var best := []
	var least := INF
	for turn: float in [bend, 35.0, 60.0, 85.0]:
		for side: float in [hand, -hand]:
			for start: float in START:
				for k in 24:
					var off := (k - 12) * TAU / 24.0
					var way: Vector3 = look.rotated(Vector3.UP, off)
					var pts := [from + way * start]
					for n in 3:
						if n > 0:
							way = way.rotated(Vector3.UP, deg_to_rad(turn) * side)
						pts.append(pts[n] + way * LEGS[n])
					var over := 0.0
					if isle:
						for q: Vector3 in pts:
							over = maxf(over, (q - isle.global_position).slide(Vector3.UP).length() - (isle.radius() - RIM))
					var cost := absf(off) + over * 20.0
					if cost < least:
						least = cost
						best = pts
		if least < 1.2:
			break
	return best


func step(_delta: float) -> void:
	enemy.strike_in = 99.0
	if path == null and enemy.player_alive():
		if not boss().coming():
			_rise()
		return
	if not enemy.player_alive() or _t >= TIME[mini(boss().stage, 2)] and not _riding():
		finish()


## Never taken away from under you.
func _riding() -> bool:
	return is_instance_valid(path) and path.next > 1 and _t < TIME[mini(boss().stage, 2)] + 4.0 or boss().aloft()


func physics_process(_delta: float):
	var way := _to - enemy.global_position
	way.y = 0.0
	if way.length() > 0.15:
		enemy.move(way, minf(way.length() * 3.0, FLY))
	else:
		enemy.stop()


func exit():
	super()
	if is_instance_valid(path):
		path.fade()
	enemy.hover_height = boss().hover
