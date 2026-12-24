extends AnimatableBody3D
class_name HangingPlatform
## A stone platform on four chains (the dune bowl). It gives a little under you and tips toward where you stand.

const RADIUS := 1.55             # PLATE in tools/kit/sandstone_build.py
const THICK := 0.34
const DIP := 0.07                # m it hangs lower with you on it
const TIP := 2.0                 # degrees, standing at its edge
const STIFF := 70.0
const DAMP := 5.0
## It swings from the vault like a pendulum (Drayton, Dec 23 2026: "give these platforms some slight swing physics"):
## landing on it pushes it along your run, leaving it pushes it back.
const SWAY_KICK := 0.13          # of your sideways speed, landing or leaving ("it could swing even more": was 0.06)
const SWAY_MAX := 1.0            # m, the furthest it swings out (was 0.45)
const SWAY_DAMP := 0.25          # it settles in a few swings

var still := false               # it holds the chest: that doesn't move with it
var chains: Node3D               # they go up and down and swing with it but never tip
var hang := 0.0                  # m from its top up to the anchor in the vault (where it swings from)
var _sway := Vector2.ZERO        # m out from under the anchor (x, z)
var _vsway := Vector2.ZERO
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
	var v: Vector3 = p.velocity if p != null else Vector3.ZERO
	if on and not _on:
		_vy -= 0.45                          # you land on it
		_vsway += Vector2(v.x, v.z) * SWAY_KICK
	elif _on and not on and p != null and off.y > 0.0:
		_vsway -= Vector2(v.x, v.z) * SWAY_KICK   # you push off it
	_on = on
	if not on and absf(_y) + absf(_vy) + _tip.length() + _vtip.length() + _sway.length() + _vsway.length() < 0.002:
		return                               # it hangs still
	var arm := hang if hang > 1.0 else 6.0
	_vsway += -_sway * (9.8 / arm) * delta - _vsway * SWAY_DAMP * delta
	_sway += _vsway * delta
	if _sway.length() > SWAY_MAX:
		_sway = _sway.limit_length(SWAY_MAX)
		_vsway *= 0.5
	_vy += ((-DIP if on else 0.0) - _y) * STIFF * delta - _vy * DAMP * delta
	_y += _vy * delta
	var want := flat / RADIUS * deg_to_rad(TIP) if on else Vector2.ZERO
	_vtip += (want - _tip) * STIFF * 0.6 * delta - _vtip * DAMP * 0.7 * delta
	_tip += _vtip * delta
	# the swing: everything turns about the anchor, out by _sway at the platform
	var pivot := _home.origin + Vector3.UP * arm
	var swing := Basis(Vector3.RIGHT, -_sway.y / arm) * Basis(Vector3.BACK, _sway.x / arm)
	var at := pivot + swing * (Vector3.DOWN * (arm - _y))
	global_transform = Transform3D(swing * Basis(Vector3.RIGHT, _tip.y) * Basis(Vector3.BACK, -_tip.x) * _home.basis, at)
	chains.global_transform = Transform3D(swing, at)
