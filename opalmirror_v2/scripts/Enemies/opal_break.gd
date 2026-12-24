class_name OpalBreak
extends Node3D
## One of the Opalbuster boss's pillars coming apart (OpalPillar.shatter): the pieces of it (opal_pillar.glb's Chunk..) start
## where they stood. Smashed, they fly on the way he runs, the low ones first and fastest and the top toppling after; broken up
## quietly they drop where they are. They burn pink along the breaks, bounce, lie a moment and sink. Nothing here hits.

const STAY := 1.5                 # s before they shrink away
const GONE := 0.45
const FALL := 13.0

class Piece:
	var at: MeshInstance3D
	var v := Vector3.ZERO
	var spin := Vector3.ZERO
	var wait := 0.0
	var size := 0.4               # how high its middle lies
	var still := false

var _pieces: Array[Piece] = []
var _mat: ShaderMaterial
var _t := 0.0


static func of(pillar: Node3D, dir: Vector3) -> void:
	var b := OpalBreak.new()
	pillar.get_parent().add_child(b)
	b.global_transform = pillar.global_transform
	b._scatter(b.global_basis.inverse() * dir)


func _scatter(dir: Vector3) -> void:
	var hard := dir != Vector3.ZERO
	_mat = OpalPillar.crystal()
	for c: Array in OpalPillar.chunks():
		var p := Piece.new()
		p.at = OpalPillar.dressed(c[0], _mat)
		add_child(p.at)
		p.at.position = c[1]
		var up := (c[1] as Vector3).y / OpalPillar.HEIGHT                        # 0 foot .. 1 tip
		var out := Vector3(c[1].x, 0, c[1].z).normalized()
		if hard:
			p.wait = maxf(up - 0.35, 0.0) * 0.2                                 # its top hangs a moment, then comes down
			p.v = dir * lerpf(8.5, 2.2, up) * randf_range(0.75, 1.2) + out * randf_range(1.5, 3.4) + Vector3.UP * lerpf(3.6, 0.4, up)
			p.spin = Vector3(randf_range(-6, 6), randf_range(-3, 3), randf_range(-6, 6)) + Vector3.UP.cross(dir) * 4.0
		else:
			p.wait = randf_range(0.0, 0.18)
			p.v = out * randf_range(0.6, 1.6) + Vector3.UP * 0.6
			p.spin = Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))
		p.size = 0.3 + 0.12 * randf()
		_pieces.append(p)


func _process(delta: float) -> void:
	_t += delta
	_mat.set_shader_parameter("heat", maxf(1.0 - _t / 0.9, 0.0))
	for p in _pieces:
		if _t > STAY:
			p.at.scale = Vector3.ONE * maxf(1.0 - (_t - STAY) / GONE, 0.01)
		if p.still or _t < p.wait:
			continue
		p.v.y -= FALL * delta
		p.at.position += p.v * delta
		p.at.basis = Basis.from_euler(p.spin * delta) * p.at.basis
		if p.at.position.y < p.size and p.v.y < 0.0:
			p.at.position.y = p.size
			p.v = Vector3(p.v.x * 0.45, -p.v.y * 0.28, p.v.z * 0.45)
			p.spin *= 0.4
			if p.v.y > 1.2:
				FX.debris(get_parent(), p.at.global_position, OpalPillar.COLOR, 4, 2.0, 0.1, -10.0, 0.4)
			p.still = p.v.length() < 0.7
	if _t > STAY + GONE:
		queue_free()
