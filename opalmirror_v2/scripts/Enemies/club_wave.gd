class_name ClubWave
extends Node3D
## The crystal the Opalbuster's low sweep tears out of the floor behind its club (AbRampage LOW): the pieces of the boss's
## wave (OpalWave, GeodeRing LOW), but running round with the club instead of out from it. Knee high all the way out to the
## blow's reach: jump it. Only the look: AbRampage owns the timing and the hit, and tells it where the club is.

const NEAR := 1.3                 # m from its middle to the first piece
const ROW := 0.55                 # m from one row to the next
const GAP := 0.5                  # m between the pieces of a row
const RISE := 0.07                # s to come up...
const STAY := 0.28
const SINK := 0.25                # ... and to go again

var _pieces: Array = []           # [bearing from the way it faces, transform, piece name, s it has been up (-1: not yet)]
var _sets := {}                   # piece name -> MultiMesh


## `half`: rad each side of `dir`, `reach`: m from `at`, the floor under it.
static func start(parent: Node, at: Vector3, dir: Vector3, half: float, reach: float) -> ClubWave:
	var w := ClubWave.new()
	w._plan(half, reach)
	parent.add_child(w)
	w.global_position = at
	w.rotation.y = atan2(dir.x, dir.z)
	return w


func _plan(half: float, reach: float) -> void:
	var count := {}
	var r := NEAR
	while r < reach:
		var n := maxi(int(2.0 * half * r / GAP), 3)
		for i in n:
			var b := ((i + 0.5 + randf_range(-0.3, 0.3)) / n * 2.0 - 1.0) * half
			var crystal := randf() < 0.6
			var nm: String = ["PointA", "PointB"].pick_random() if crystal else ["SlabA", "SlabB", "SlabC"].pick_random()
			var out := Vector3(sin(b), 0.0, cos(b))
			var side := Vector3.UP.cross(out)
			var turn := Basis(side, randf_range(0.15, 0.6)) * Basis(Vector3.UP, randf_range(-0.5, 0.5)) * Basis(side, Vector3.UP, out)
			_pieces.append([b, Transform3D(turn.scaled_local(Vector3.ONE * randf_range(0.5, 0.72)), out * r), nm, -1.0])
			count[nm] = int(count.get(nm, 0)) + 1
		r += ROW
	var meshes := GeodeRing.meshes_of(GeodeRing.PIECES)
	for nm: String in count:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[nm]
		mm.instance_count = count[nm]
		mm.visible_instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.custom_aabb = AABB(Vector3(-reach - 1, -1, -reach - 1), Vector3(2 * reach + 2, 3, 2 * reach + 2))
		add_child(mi)
		_sets[nm] = mm


## The club went from bearing `a` to `b`, `at` the floor under its owner now: what it passed over comes up.
func pass_over(a: float, b: float, at: Vector3) -> void:
	var moved := to_local(at)
	for q: Array in _pieces:
		if q[3] < 0.0 and q[0] >= minf(a, b) and q[0] <= maxf(a, b):
			q[3] = 0.0
			q[1] = (q[1] as Transform3D).translated(moved)


func _process(delta: float) -> void:
	var used := {}
	for q: Array in _pieces:
		if q[3] < 0.0:
			continue
		q[3] += delta
		var h := smoothstep(0.0, RISE, q[3]) * (1.0 - smoothstep(RISE + STAY, RISE + STAY + SINK, q[3]))
		if h <= 0.02:
			continue
		var xf: Transform3D = q[1]
		xf.origin.y -= xf.basis.get_scale().y * 0.95 * (1.0 - h)          # pushed up whole, out of the floor
		var i := int(used.get(q[2], 0))
		(_sets[q[2]] as MultiMesh).set_instance_transform(i, xf)
		used[q[2]] = i + 1
	for nm: String in _sets:
		(_sets[nm] as MultiMesh).visible_instance_count = int(used.get(nm, 0))
