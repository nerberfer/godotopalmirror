extends EnemyAbility
class_name AbBeach
## ELDER BURROWER - beached: the last counter drags it right out of the ground and it comes down in a heap on its back.
## Exposed, every blow in full, for `lie_time`; then it rights itself, pours back into the floor and the hunt is on
## (AbHunt). Never picked: BurrowerBoss sends it here.
@export var lie_time := 6.0

const OUT := 1.3                 # the beach clip (burrower_boss.py)
const LANDS := 0.75              # it is down, and can be hurt
const DIVE := 1.5
const UNDER := 0.95              # s into the dive most of it is gone
const LIE_RADIUS := 1.75         # the heap it lies in
const LIE_HEIGHT := 1.3

enum Phase { OUT, LIE, DIVE }
var phase := Phase.OUT
var _t := 0.0
var _down := false
var _shape: Shape3D
var _body: CollisionShape3D
var _was := {}
var _death_clip := ""


func usable(_dist: float, _sees: bool) -> bool:
	return false


func _boss() -> BurrowerBoss:
	return enemy.get_node("Boss") as BurrowerBoss


func enter():
	phase = Phase.OUT
	_t = 0.0
	_down = false
	enemy.stop()
	_boss().rooted = false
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
			if _t >= OUT:
				phase = Phase.LIE
				_t = 0.0
				enemy.play_anim("beached", 1.0, true)
		Phase.LIE:
			if _t >= lie_time:
				phase = Phase.DIVE
				_t = 0.0
				enemy.close_weak()
				_boss().open = false
				enemy.play_anim("dive", 1.0, true)
				Sfx.play_at("elder_dive", enemy.center(), 0.0)
		Phase.DIVE:
			if _t >= UNDER:
				enemy.collision_layer = 0
			if _t >= DIVE:
				emit_signal("Transitioned", self, "Hunt")


func _land() -> void:
	_down = true
	_boss().open = true
	enemy.expose(OUT - LANDS + lie_time, true)
	# it is the heap that is hit now, not a neck
	_body = enemy.get_node("CollisionShape3D")
	_shape = _body.shape
	_was = {"r": enemy.body_radius, "h": enemy.body_height, "y": _body.position.y}
	var heap := CylinderShape3D.new()
	heap.radius = LIE_RADIUS
	heap.height = LIE_HEIGHT
	_body.shape = heap
	_body.position.y = LIE_HEIGHT * 0.5
	enemy.body_radius = LIE_RADIUS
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
	enemy.close_weak()
	_boss().open = false
	if _shape:
		_body.shape = _shape
		_body.position.y = _was.y
		enemy.body_radius = _was.r
		enemy.body_height = _was.h
		_shape = null
	if _death_clip != "" and enemy.model:
		enemy.model.death_clip = _death_clip
		_death_clip = ""
