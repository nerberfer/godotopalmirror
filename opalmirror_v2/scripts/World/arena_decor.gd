class_name ArenaDecor
extends HubDecor
## What makes the practice arena a fighting pit (Drayton, Dec 24 2026: "let's work on the visuals of the arena"): rings and blades
## laid in its floor, long banners from the gallery, racks of old arms, two barred gates the beasts came through, candles by
## what you use. Nothing here is used, and nothing stands out into the fight.

const GATE := Vector2(3.4, 3.5)


func _ready() -> void:
	_rng.seed = 11
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE * 25.0
	_mesh(quad, _shaded("res://shaders/world/arena_floor.gdshader"), Transform3D(Basis(), Vector3(0, 0.012, 0)))
	for deg: float in [0.0, 180.0]:
		_gate(deg)
	for deg: float in [30.0, 150.0]:
		_armoury(RuinHub.round_at(deg, 1.0), RuinArena.FACE)
	for deg: float in [30.0, 60.0, 90.0, 120.0, 150.0, 210.0, 240.0, 270.0, 300.0, 330.0]:
		var o := RuinHub.round_at(deg, 1.0)
		var along := Vector3.UP.cross(o)
		if deg in [60.0, 90.0, 120.0]:                  # (one tall one behind each of the things you use)
			_cloth(o * (RuinArena.FACE - 0.14) + Vector3.UP * 4.4, -o, Vector2(2.4, 3.7), DEEP if deg == 90.0 else BLOOD, 0)
			continue
		for sd: float in [-1.0, 1.0]:
			_cloth(o * (RuinArena.FACE - 0.14) + along * sd * (3.0 if deg in [30.0, 150.0] else 1.7) + Vector3.UP * 4.4, -o, Vector2(1.3, 3.0), BLOOD, 0)
	for c: Array in [[113.0, 12.9, 7], [127.5, 12.9, 6], [53.0, 12.9, 6], [67.0, 12.9, 7], [82.0, 13.9, 5], [98.0, 13.9, 5]]:
		_candles(RuinHub.round_at(c[0], c[1]), c[2])


## A doorway walled up in the dark, its portcullis down for good.
func _gate(deg: float) -> void:
	var o := RuinHub.round_at(deg, 1.0)
	var foot := o * (RuinArena.FACE - 0.05)
	var hole := QuadMesh.new()
	hole.size = GATE
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color(0.015, 0.01, 0.012)
	_mesh(hole, black, Transform3D(Basis(Vector3.UP.cross(-o), Vector3.UP, -o), foot + Vector3.UP * GATE.y * 0.5))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x := Vector3.UP.cross(o)
	var on := Basis(x, Vector3.UP, x.cross(Vector3.UP))
	for sd: float in [-1.0, 1.0]:
		for k in 5:
			RuinBlocks.block(st, Transform3D(on, foot + x * sd * (GATE.x * 0.5 + 0.2 + _rng.randf_range(-0.03, 0.03)) + Vector3.UP * (0.35 + k * 0.71) - o * 0.16), Vector3(0.56, 0.68, 0.5))
	for k in 6:
		RuinBlocks.block(st, Transform3D(on, foot + x * (k - 2.5) * 0.76 + Vector3.UP * (GATE.y + 0.16) - o * 0.18), Vector3(0.73, 0.62, 0.55))
	_mesh(st.commit(), builder._mat("block", builder.g.spaces[0].wall_tex), Transform3D())
	var iron := builder._iron_kit_mat()
	for k in 8:
		var bar := BoxMesh.new()
		bar.size = Vector3(0.11, GATE.y, 0.11)
		_mesh(bar, iron, Transform3D(on, foot + x * (k - 3.5) * 0.44 + Vector3.UP * GATE.y * 0.5 - o * 0.14))
	for y: float in [0.6, 1.5, 2.4, 3.2]:
		var strap := BoxMesh.new()
		strap.size = Vector3(GATE.x, 0.13, 0.05)
		_mesh(strap, iron, Transform3D(on, foot + Vector3.UP * y - o * 0.21))
