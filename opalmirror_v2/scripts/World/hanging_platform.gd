extends AnimatableBody3D
class_name HangingPlatform
## A stone platform on four chains (the dune bowl). It gives a little under you and tips toward where you stand.

const RADIUS := 1.55             # PLATE in tools/kit/sandstone_build.py
const THICK := 0.34
const DIP := 0.07                # m it hangs lower with you on it
const TIP := 2.0                 # degrees, standing at its edge
const STIFF := 70.0
const DAMP := 5.0

var still := false               # it holds the chest: that doesn't move with it
var chains: Node3D               # they go up and down with it but never tip
var _home: Transform3D
var _y := 0.0
var _vy := 0.0
var _tip := Vector2.ZERO
var _vtip := Vector2.ZERO
var _on := false


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	sync_to_physics = false
	_home = global_transform
	var sh := CylinderShape3D.new()
	sh.radius = RADIUS
	sh.height = THICK
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.position.y = -THICK * 0.5
	add_child(cs)
	set_physics_process(not still)


func _physics_process(delta: float) -> void:
	var p = get_tree().get_first_node_in_group("Player")   # (untyped: checks build floors without the game running)
	var off: Vector3 = p.global_position - global_position if p != null else Vector3.INF
	var flat := Vector2(off.x, off.z)
	var on: bool = p != null and p.is_on_floor() and flat.length() < RADIUS + 0.3 and absf(off.y - p.FEET) < 0.4
	if on and not _on:
		_vy -= 0.45                          # you land on it
	_on = on
	if not on and absf(_y) + absf(_vy) + _tip.length() + _vtip.length() < 0.002:
		return                               # it hangs still
	_vy += ((-DIP if on else 0.0) - _y) * STIFF * delta - _vy * DAMP * delta
	_y += _vy * delta
	var want := flat / RADIUS * deg_to_rad(TIP) if on else Vector2.ZERO
	_vtip += (want - _tip) * STIFF * 0.6 * delta - _vtip * DAMP * 0.7 * delta
	_tip += _vtip * delta
	global_transform = Transform3D(Basis(Vector3.RIGHT, _tip.y) * Basis(Vector3.BACK, -_tip.x) * _home.basis, _home.origin + Vector3.UP * _y)
	chains.global_position = _home.origin + Vector3.UP * _y
