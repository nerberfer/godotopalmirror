extends EnemyAbility
class_name AbBeach
## ELDER BURROWER - on its back: the last leap of the hunt overreached and it came right out of the ground and lies in a
## heap. Exposed for BurrowerBoss.lie_time(); then it rights itself, pours back into the floor and comes up under you to
## fight on. Never picked: AbHunt sends it here.
var lie_time := 3.0              # s it lies there, from when it is down

const OUT := 1.3                 # the beach clip (burrower_boss.py)
const LANDS := 0.75              # it is down, and can be hurt
const DIVE := 1.5
const UNDER := 0.95              # s into the dive most of it is gone
const LIE_RADIUS := 2.2          # the heap it lies in, for blasts and the like (strikes go by its body: Enemy.parts)
const CORE_RADIUS := 1.2         # what you walk into: the middle of the coil, and a ball for each length of body
const LIE_HEIGHT := 1.3

enum Phase { OUT, LIE, DIVE }
var phase := Phase.OUT
var _t := 0.0
var _down := false
var _shape: Shape3D
var _body: CollisionShape3D
var _was := {}
var _balls: Array[CollisionShape3D] = []
var _death_clip := ""


func usable(_dist: float, _sees: bool) -> bool:
	return false


func _boss() -> BurrowerBoss:
	return enemy.get_node("Boss") as BurrowerBoss


func enter():
	phase = Phase.OUT
	lie_time = _boss().lie_time()
	_t = 0.0
	_down = false
	enemy.stop()
	enemy.face_lock = enemy.direction_to_player()
	enemy.play_anim("beach", 1.0, true)
	Sfx.play_at("elder_beach", enemy.center(), 2.0)
	FX.debris(enemy.get_parent(), enemy.floor_point() + Vector3.UP * 0.4, SandWave.DUST, 40, 7.0, 0.22, -11.0, 0.9)
	FX.puffs(enemy.get_parent(), enemy.floor_point() + Vector3.UP * 0.5, SandWave.DUST, 14, 3.0, 0.5)


func process(delta: float):
	_t += delta
	enemy.strike_in = 99.0
	match phase:
		Phase.OUT:
			if not _down and _t >= LANDS:
				_land()
			if _down:
				_boss().run_down(lie_time - (_t - LANDS))
			if _t >= OUT:
				phase = Phase.LIE
				_t = 0.0
				enemy.play_anim("beached", 1.0, true)
		Phase.LIE:
			var left := lie_time - (OUT - LANDS) - _t
			_boss().run_down(left)
			if left <= 0.0:
				phase = Phase.DIVE
				_t = 0.0
				enemy.close_weak()
				enemy.play_anim("dive", 1.0, true)
				Sfx.play_at("elder_dive", enemy.center(), 0.0)
		Phase.DIVE:
			if _t >= UNDER:
				enemy.collision_layer = 0
			if _t >= DIVE:
				_boss().next_round()
				_boss().come_after(true)


## `more` s longer: a counter landed.
func extend(more: float) -> void:
	lie_time += more
	if _down:
		enemy.expose_fallen(lie_time - (_t - LANDS if phase == Phase.OUT else _t + OUT - LANDS))


func _land() -> void:
	_down = true
	enemy.expose_fallen(lie_time)
	# it is the heap that is hit now, not a neck
	_body = enemy.get_node("CollisionShape3D")
	_shape = _body.shape
	_was = {"r": enemy.body_radius, "h": enemy.body_height, "y": _body.position.y}
	var heap := CylinderShape3D.new()
	heap.radius = CORE_RADIUS
	heap.height = LIE_HEIGHT
	_body.shape = heap
	_body.position.y = LIE_HEIGHT * 0.5
	enemy.body_radius = LIE_RADIUS
	var pts := _boss().body_points()
	for i in range(0, pts.size(), 2):
		var c := CollisionShape3D.new()
		var ball := SphereShape3D.new()
		ball.radius = Enemy.PART_RADIUS
		c.shape = ball
		enemy.add_child(c)
		c.global_position = pts[i]
		_balls.append(c)
	enemy.body_height = LIE_HEIGHT
	if enemy.model:
		_death_clip = enemy.model.death_clip
		enemy.model.death_clip = "die_beached"
	var at := enemy.floor_point()
	FX.dust_ring(enemy.get_parent(), at, 3.0, SandWave.DUST)
	Sfx.play_at("golem_stomp", at + Vector3.UP * 0.4, 1.0, 0.8)
	if enemy.player_alive():
		enemy.player.add_shake(0.6)


func physics_process(_delta: float):
	enemy.stop()


func exit():
	super.exit()
	for c in _balls:
		c.queue_free()
	_balls.clear()
	enemy.close_weak()
	if _shape:
		_body.shape = _shape
		_body.position.y = _was.y
		enemy.body_radius = _was.r
		enemy.body_height = _was.h
		_shape = null
	if _death_clip != "" and enemy.model:
		enemy.model.death_clip = _death_clip
		_death_clip = ""
