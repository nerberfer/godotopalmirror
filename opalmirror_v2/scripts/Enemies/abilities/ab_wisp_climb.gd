extends AbWisp
class_name AbWispClimb
## UNBROKEN WISP - at the end of a chain it flies up out of your reach and leaves its rings hanging as the way to it (RingPath). Any
## strike of yours that lands while you are up there with it brings it down (WispBoss, AbWispCrash). In the first stage it does nothing
## meanwhile: this is your opening. From the second it throws rings back, and the answer to each is the move you need there anyway: low
## ones while you are on the floor by the low ring (the jump off it clears them), and an upright one as you hang before it, farther off:
## dash through that and you are at it. A hit drops you to the floor. Out of time, it calls its rings home, comes down and starts the next chain.
## The way turns once you have learnt it: straight at first, then bent at the low ring and the upright one (BEND, by stage).

const UP := 5.4                   # m it hovers
const TIME := [12.0, 10.0, 9.0]   # s, by stage
const BEND := [0.0, 35.0, 60.0]   # degrees
const LEGS := [5.5, 4.2, 4.6]     # m along the floor: you to the low one, low to upright, upright to the wisp
const BESIDE := 1.9               # m from its middle that you end
const FIGHTS := 1                 # the stage from which it throws rings back (2, the third, was hardly ever seen: a good build needs two crashes)
const APART := 6.0                # m from it that you hang then, out of a lunge's reach...
const HANG := 1.7                 # ...and s
const AFTER := 1.0                # s you hang beside it once you are through its ring...
const GO := 0.3                   # ...which takes you there in this
const WAIT := 0.3                 # s it winds up each
const KNOCK := 9.0                # m/s back a hit in the air sends you
const EVERY := 2.0                # s between low ones
const RIM := 1.8                  # m of floor left round all of it
const FLY := 11.0

var path: RingPath
var _to := Vector3.ZERO
var _next := -1.0                 # s until it throws
var _kind := 0
var _shot: RingShot
var _through := false
var _since := 0.0
var _beside := Vector3.ZERO


func enter():
	_t = 0.0
	enemy.strike_in = 99.0
	enemy.winding = 0.0
	path = null
	_shot = null
	_next = -1.0
	_through = false
	boss().hurt = false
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
	if _fights():
		path.hang = HANG
		path.took.connect(_on_took)
	enemy.get_parent().add_child(path)
	path.lay(boss(), spots, mid + back * (APART if _fights() else BESIDE) - Vector3.UP * 0.4)
	_beside = mid + back * BESIDE - Vector3.UP * 0.4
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
			for k in 24:
				var off := (k - 12) * TAU / 24.0
				var way: Vector3 = look.rotated(Vector3.UP, off)
				var pts := [from]
				for n in 3:
					if n > 0:
						way = way.rotated(Vector3.UP, deg_to_rad(turn) * side)
					pts.append(pts[n] + way * (LEGS[n] + (APART - BESIDE if n == 2 and _fights() else 0.0)))
				var over := 0.0
				if isle:
					for n in range(1, 4):
						over = maxf(over, (pts[n] - isle.global_position).slide(Vector3.UP).length() - (isle.radius() - RIM))
				var cost := absf(off) + over * 20.0
				if cost < least:
					least = cost
					best = pts
		if least < 1.2:
			break
	return best


func step(delta: float) -> void:
	enemy.strike_in = 99.0
	if path == null and enemy.player_alive():
		if not boss().coming():
			_rise()
		return
	if _fights() and enemy.player_alive() and path != null:
		_fight(delta)
	if not enemy.player_alive() or _t >= TIME[mini(boss().stage, 2)] and not _riding():
		finish()


func _fights() -> bool:
	return boss().stage >= FIGHTS


func _on_took(i: int) -> void:
	match i:
		RingPath.HIGH: _aim(RingShot.Kind.LOW, WAIT)
		RingPath.LOW: _next = -1.0
		RingPath.GATE:
			_through = false
			_aim(RingShot.Kind.GATE, 0.35)


func _aim(kind: int, wait: float) -> void:
	_kind = kind
	_next = wait
	enemy.play_attack_anim(AbWispRing.CLIPS[kind], wait)
	enemy.telegraph(wait)
	play_cue(AbWispRing.CUES[kind], -3.0, AbWispRing.CUE_LEN - wait)


func _fight(delta: float) -> void:
	var p := enemy.player
	if boss().hurt:
		boss().hurt = false
		_next = -1.0
		if not p.is_on_floor():                  # (out of reach of it, or a lunge would still bring it down)
			p.blow_away(to_you().normalized() * KNOCK, 0.45)
			p._hang_t = 0.0
	if is_instance_valid(_shot) and _shot._torn >= 0.0 and not _through:
		_through = true
		p.fling(_beside, GO, AFTER)
	if _next >= 0.0:
		_next -= delta
		enemy.strike_in = maxf(_next, 0.0) + RingShot.FLIGHT
		if _next < 0.0:
			_throw(p)
	elif path.next == 1 and p.is_on_floor() and _since > EVERY - WAIT:
		_aim(RingShot.Kind.LOW, WAIT)
	_since += delta


func _throw(p: Player) -> void:
	_since = 0.0
	_shot = RingShot.new()
	_shot.kind = _kind as RingShot.Kind
	_shot.damage = enemy.attack_damage * damage_mult
	_shot.shooter = enemy
	_shot.source_name = enemy.display_name
	_shot.from = enemy.center()
	_shot.floor_y = enemy.floor_point().y
	_shot.drop = 0.5
	if _kind == RingShot.Kind.GATE:              # (up there, where you hang)
		_shot.floor_y = p.global_position.y - Player.FEET - 0.3
	_shot.look = boss().ring_copy(_kind)
	enemy.get_parent().add_child(_shot)
	Sfx.play_at("ring_start", enemy.center())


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
	if is_instance_valid(_shot):
		_shot.fade()
	enemy.hover_height = boss().hover
