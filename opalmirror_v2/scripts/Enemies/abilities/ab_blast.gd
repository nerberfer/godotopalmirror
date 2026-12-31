extends EnemyAbility
class_name AbBlast
## Sand Sentry lifts and slams down. Only the travelling ring deals damage.
const CHARGE := preload("res://audio/sfx/enemy/sentry_ring_charge.wav")
const IMPACT := preload("res://audio/sfx/enemy/sentry_ring_slam.wav")
const WAVE := preload("res://scripts/World/shockwave.gd")
const SAND := Color(0.95, 0.71, 0.38)
const SHARD := preload("res://assets/models/fx/sentry_shard.glb")
const CRACK := Color(1.0, 0.25, 0.18)          # the sentry's bleeding red
const SPEED := 8.0
const REACH := 4.5
const SLAM := 0.16
@export var vent_time: float = 2.4

enum Phase { WINDUP, VENT }
var _phase := Phase.WINDUP
var _t := 0.0
var _body_sprite: QuadMesh
var _cue: AudioStreamPlayer3D
var _swirl := 0.0
var _wave: WAVE

func _init() -> void:
	dodged_by = ["jump"]
	windup = WIND_STD
	clip_windup = WIND_STD
	max_range = 3.5
	weight = 3.0
	damage_mult = 1.6

func enter():
	_phase = Phase.WINDUP
	_t = windup
	_swirl = 0.0
	_body_sprite = enemy.sprite.mesh as QuadMesh
	if _cue == null:
		_cue = AudioStreamPlayer3D.new()
		_cue.bus = &"SFX"
		_cue.max_distance = 40.0
		_cue.volume_db = -4.0
		enemy.add_child(_cue)
		enemy.health_component.died.connect(_cue.stop)
		_cue.position.y = 0.5
	_cue.stream = CHARGE
	_cue.pitch_scale = CHARGE.get_length() / windup
	_cue.play()
	enemy.stop()
	enemy.play_attack_anim("charge_fan", windup)
	enemy.telegraph(windup)

func process(delta: float):
	_t -= delta
	if _phase == Phase.VENT:
		if _t <= 0.0:
			finish()
		return
	var lift := smoothstep(0.0, windup - SLAM, windup - _t)
	_body_sprite.center_offset = Vector3.UP * (0.65 * lift * smoothstep(0.0, SLAM, _t))
	_swirl -= delta
	if _t > 0.0:
		if _swirl <= 0.0:
			_swirl = 0.15
			FX.dust_ring(enemy.get_parent(), enemy.floor_point(), enemy.body_radius + 1.0 - 0.6 * lift)
		return
	_phase = Phase.VENT
	enemy.winding = 0.0
	_t = vent_time
	var origin := enemy.floor_point()
	FX.dust_ring(enemy.get_parent(), origin, 1.0)
	_wave = WAVE.new()
	enemy.get_parent().add_child(_wave)
	_wave.setup(origin, SPEED, REACH, enemy.attack_damage * damage_mult, enemy)
	_wave.set_color(SAND)
	if enemy.has_node("Model"):
		_wave.use_shards(SHARD, CRACK)          # 3D style: a ring of the sentry's red stone bursting from the floor
	_cue.stop()
	_cue.stream = IMPACT
	_cue.pitch_scale = 1.0
	_cue.play()
	enemy.expose_weak(vent_time)
	enemy.play_anim("stunned", 1.0, true)
	enemy.calm(0.2)

func physics_process(_delta: float):
	enemy.stop()
	if _phase == Phase.VENT:
		enemy.strike_in = _wave.time_to_contact(enemy.player) if is_instance_valid(_wave) and enemy.player_alive() else 99.0

func exit():
	if _phase == Phase.WINDUP:
		_body_sprite.center_offset = Vector3.ZERO
		_cue.stop()
	super.exit()
