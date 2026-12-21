extends Node3D
class_name ThrownAmethyst
## The Opalbuster's thrown crystal (AbThrow): a small cluster of the glowing wall amethysts of the old cave floors
## (Drayton, Dec 21 2026: it was a flat sprite), faceted violet prisms (PropMesh.spike, PropMesh.crystal_mat 0)
## tumbling end over end as it flies. Where it lands it grows a CrystalPillar of the same crystal.

const SPIN := Vector3(9.0, 4.0, 2.5)     # rad/s about each axis
const SIZE := 1.8                        # the size it's heaved in both fists (opalbuster_rig HELD_SIZE, x its model_scale)


func _ready() -> void:
	var mat := PropMesh.crystal_mat(0)
	var main := MeshInstance3D.new()
	main.mesh = PropMesh.spike(6, 0.12, 0.11, 0.42, 0.16, 0.06)
	main.material_override = mat
	main.position.y = -0.3
	add_child(main)
	for i in 3:
		var h := randf_range(0.22, 0.34)
		var r := h * 0.2
		var m := MeshInstance3D.new()
		m.mesh = PropMesh.spike(6, r, r, h, r * 1.7, 0.06)
		m.material_override = mat
		var a := TAU * i / 3.0 + randf_range(-0.3, 0.3)
		m.position = Vector3(cos(a) * 0.08, -0.26, sin(a) * 0.08)
		m.rotation = Vector3(sin(a) * 0.6, randf() * TAU, -cos(a) * 0.6)
		add_child(m)
	rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	scale = Vector3.ONE * SIZE


func _process(delta: float) -> void:
	rotation += SPIN * delta
