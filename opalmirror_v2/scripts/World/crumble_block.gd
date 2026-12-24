extends Node
class_name CrumbleBlock
## One crumbling vault ledge (red glow underneath). Stand on it and it shakes for a
## moment, then drops away; it rebuilds a few seconds later.

const SHAKE := 0.55
const GONE := 3.5

var body: StaticBody3D
var band: MeshInstance3D
var top := 0.0
var half := 0.5

var _home := Vector3.ZERO
var _t := 0.0
var _state := 0            # 0 solid, 1 shaking, 2 gone


func _ready() -> void:
	_home = body.global_position


func _physics_process(delta: float) -> void:
	match _state:
		0:
			var p := get_tree().get_first_node_in_group("Player") as CharacterBody3D
			if p and p.is_on_floor():
				var feet := p.global_position.y - 1.0
				if absf(feet - top) < 0.2 and absf(p.global_position.x - _home.x) < half + 0.5 \
						and absf(p.global_position.z - _home.z) < half + 0.5:
					_state = 1
					_t = SHAKE
		1:
			_t -= delta
			var k := 1.0 - _t / SHAKE
			body.global_position = _home + Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)) * 0.05 * k
			if _t <= 0.0:
				_state = 2
				_t = GONE
				body.global_position = _home
				_set_solid(false)
				Sfx.play_at("crumble_block", _home)
				FX.debris(get_parent(), _home, Color(0.45, 0.4, 0.42), 18, 3.0)
		2:
			_t -= delta
			if _t <= 0.0:
				_state = 0
				_set_solid(true)


## Whole again at once (the hub's course, when you fall).
func mend() -> void:
	if _state != 0:
		_state = 0
		body.global_position = _home
		_set_solid(true)


func _set_solid(on: bool) -> void:
	for c in body.get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).set_deferred("disabled", not on)
		elif c is MeshInstance3D:
			(c as MeshInstance3D).visible = on
	band.visible = on
