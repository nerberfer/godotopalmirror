extends EnemyAbility
class_name AbBurrow
## DUNE BURROWER - Burrow. Sinks into the ground (it can't be hit while under), tunnels
## toward you as a moving plume of dust, then stops, rumbles, and bursts up under the
## spot where it stopped, launching anyone standing there. Keep moving once the dust
## stops: the eruption lands where it is, not where you are.

@export var tunnel_time: float = 1.6
@export var tunnel_speed: float = 6.5
@export var rumble_time: float = 0.6
@export var erupt_radius: float = 2.0
@export var launch_vy: float = 9.0

enum Phase { SINK, TUNNEL, RUMBLE, RISE }
var _phase := Phase.SINK
var _t := 0.0
var _dust := 0.0
var _layer := 0


func _init() -> void:
	dodged_by = ["dash", "slide"]

func enter():
	_phase = Phase.SINK
	_t = windup
	enemy.stop()
	enemy.play_attack_anim("burrow", windup, 2)
	enemy.telegraph(windup)

func process(delta: float):
	_t -= delta
	match _phase:
		Phase.SINK:
			if _t <= 0.0:
				_phase = Phase.TUNNEL
				_t = tunnel_time
				_go_under(true)
				enemy.play_anim("tunnel", 1.0, true)
		Phase.TUNNEL:
			enemy.strike_in = rumble_time + minf(_t, enemy.distance_to_player() / tunnel_speed)
			_dust -= delta
			if _dust <= 0.0:
				_dust = 0.12
				FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 0.6)
			if _t <= 0.0 or enemy.distance_to_player() < 0.8:
				_phase = Phase.RUMBLE
				_t = rumble_time
				enemy.play_anim("tunnel", 2.2)
		Phase.RUMBLE:
			enemy.strike_in = _t
			_dust -= delta
			if _dust <= 0.0:
				_dust = 0.08
				FX.dust_ring(enemy.get_parent(), enemy.floor_point(), erupt_radius * 0.8)
			if _t <= 0.0:
				_phase = Phase.RISE
				_t = 0.55
				_erupt()
		Phase.RISE:
			if _t <= 0.0:
				finish()

func physics_process(_delta: float):
	if _phase == Phase.TUNNEL:
		enemy.move(enemy.path_direction_to_player(), tunnel_speed)
	else:
		enemy.stop()

func _go_under(under: bool) -> void:
	if enemy._shadow:
		enemy._shadow.visible = not under
	enemy.unstoppable = under
	enemy.damage_taken_mult = 0.0 if under else 1.0
	if under:
		_layer = enemy.collision_layer
		enemy.collision_layer = 0
	elif _layer != 0:
		enemy.collision_layer = _layer

func _erupt() -> void:
	_go_under(false)
	enemy.play_anim("erupt", 1.0, true)
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), erupt_radius)
	FX.burst(enemy.get_parent(), enemy.floor_point() + Vector3.UP * 0.3, Color(0.55, 0.45, 0.32), 26, 5.0)
	if not enemy.player_alive():
		return
	var p: Player = enemy.player
	var d := Vector2(p.global_position.x - enemy.global_position.x, p.global_position.z - enemy.global_position.z).length()
	if d <= erupt_radius and absf(p.global_position.y - enemy.global_position.y) < 1.8:
		enemy.hit_player(damage_mult, 3.0)
		p.velocity.y = maxf(p.velocity.y, launch_vy)
	else:
		evade(d, erupt_radius)                       # dodged off the spot in time: a counter
	if enemy.distance_to_player() < 14.0:
		p.add_shake(0.35)

func exit():
	super.exit()
	_go_under(false)
