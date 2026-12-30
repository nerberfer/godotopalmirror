extends SkeletonModifier3D
## Feet that don't skate (Drayton, Dec 29 2026). An enemy has one walk clip, straight ahead at one speed; this turns and
## stretches each step so it fits the way the body really travels: sideways, backwards, faster or slower, or round on
## the spot. A foot that is down is pinned to its spot on the floor until the clip lifts it. Only the limbs change, two
## bones each; the clip, how fast the enemy moves and what it hits are untouched. EnemyModel adds one when `gait` is set.

const EASE_V := 12.0              # per s: how fast the steps take up a new speed or direction
const LET_GO := 0.45              # m a pinned foot may be left behind before it gives up its spot
const RATE_LEAST := 0.55
const RATE_MOST := 2.2
const LIFT := 0.12                # model units more under a foot whose step is cut short

static var _mids := {}             # model -> the middle of each limb's stance, read off its walk once

var clip := ""                    # the walk clip
var limbs := {}                   # what touches the floor -> [upper bone, lower bone, where it touches in its own frame, when in the
								  # cycle it comes down (0..1), and if not as at rest, the way it bends]
var down := 0.5                   # how much of the cycle each is down for in the clip
var stride_most := 0.6            # m a foot can be carried back under it
var side_most := 1.0              # times that sideways, for short crossed legs
var clear := 0.0                  # model units a foot in the air keeps outside its hip (a frog's folded legs)
var loose := false                # its clip swings elbows and knees round freely (the Opalbuster's arms)
var pace := 1.6                   # m/s the clip walks at
var _l: Array[Limb] = []
var _length := 1.0
var _w := 0.0                     # how much of the walk is showing
var _v := Vector3.ZERO             # m/s, model space, eased
var _spin := 0.0                  # rad/s
var _p := 0.0
var _rate := 1.0
var _held := false
var _dt := 0.0


class Limb:
	var tip := -1
	var up := -1
	var low := -1
	var touch := Vector3.ZERO
	var mid := Vector3.ZERO       # the middle of its stance, model space
	var from := 0.0
	var bend := Vector3.UP        # the way its middle joint stands out at rest
	var pinned := false
	var free := false             # it gave up its spot: no pin again until its next step
	var spot := Vector3.ZERO      # world
	var off := Vector3.ZERO       # world: how far it is held from where its step would have it


func setup(ap: AnimationPlayer, key: String) -> void:
	var sk := get_skeleton()
	_length = ap.get_animation(clip).length
	var mids: Array = _mids.get(key, [])
	var read := mids.is_empty()
	if read:
		ap.play(clip)
	for i in limbs.size():
		var nm: String = limbs.keys()[i]
		var b: Array = limbs[nm]
		var l := Limb.new()
		l.tip = sk.find_bone(nm)
		l.up = sk.find_bone(b[0])
		l.low = sk.find_bone(b[1])
		l.touch = b[2]
		l.from = b[3]
		var hip := sk.get_bone_global_rest(l.up).origin
		var knee := sk.get_bone_global_rest(l.low).origin - hip
		var end := sk.get_bone_global_rest(l.tip)
		var line := ((end.origin if l.tip != l.low else end * l.touch) - hip).normalized()
		l.bend = (b[4] as Vector3).normalized() if b.size() > 4 \
				else ((knee - line * knee.dot(line)).normalized() - line * 0.3).normalized()
		if read:
			ap.seek(_length * fposmod(l.from + down * 0.5, 1.0), true)
			mids.append(sk.get_bone_global_pose(l.tip) * l.touch)
		l.mid = mids[i]
		_l.append(l)
	if read:
		ap.stop()
		_mids[key] = mids


## How fast to play the walk to travel at `v` (model space, m/s) while turning at `spin`: part of a change in speed
## goes into longer or shorter steps, part into quicker or slower ones.
func rate(v: Vector3, spin: float) -> float:
	var s := 0.0
	var size := get_skeleton().global_basis.get_scale().x
	for l in _l:
		s += (v + Vector3(l.mid.z, 0.0, -l.mid.x) * size * spin).length()
	return clampf(pow(s / _l.size() / pace, 0.65), RATE_LEAST, RATE_MOST)


## Once a frame (EnemyModel). `walking`: the walk is playing, at `rate`, `p` of the way round.
func step(delta: float, walking: bool, held: bool, v: Vector3, spin: float, r: float, p: float) -> void:
	_held = held
	_dt = 0.0 if held else delta
	if held:
		return
	_w = move_toward(_w, 1.0 if walking else 0.0, delta / (0.2 if walking else 0.15))
	var k := 1.0 - exp(-EASE_V * delta)
	if _w <= 0.0:
		k = 1.0
	_v = _v.lerp(v, k)
	_spin = lerpf(_spin, spin, k)
	_rate = r
	if walking:
		_p = p


func _process_modification_with_delta(_delta: float) -> void:
	if _w <= 0.0 or _l.is_empty():
		for l in _l:
			l.pinned = false
			l.off = Vector3.ZERO
		return
	var sk := get_skeleton()
	var gt := sk.global_transform
	var per := 1.0 / gt.basis.get_scale().x
	var cycle := _length / _rate                                 # s
	for l in _l:
		var tip := sk.get_bone_global_pose(l.tip)
		var was := tip * l.touch
		var v := _v * per + Vector3(l.mid.z, 0.0, -l.mid.x) * _spin
		# the faster it goes the shorter a foot is down for, as in a run: it can only reach so far
		var most := stride_most * lerpf(1.0, side_most, absf(v.normalized().x))
		var on_floor := clampf(most * per / maxf(v.length() * cycle, 0.001), 0.18, down)
		var u := fposmod(_p - l.from - (down - on_floor) * 0.5, 1.0)
		var half := v * on_floor * cycle * 0.5
		var go: Vector3
		var up := 0.0
		if u < on_floor:
			go = half * (1.0 - 2.0 * u / on_floor)
		else:
			# off the floor at the speed it was going, and down again at that speed
			var k := (u - on_floor) / (1.0 - on_floor)
			var m := -v * (1.0 - on_floor) * cycle
			go = half * (4.0 * k * k * k - 6.0 * k * k + 1.0) * -1.0 + m * (2.0 * k * k * k - 3.0 * k * k + k)
			up = LIFT * sin(PI * k) * (1.0 - on_floor / down)
		var to := was + Vector3(go.x, up, l.mid.z + go.z - was.z) * _w
		var world := gt * to
		if u < on_floor:
			if not l.pinned and not l.free:
				l.pinned = true
				l.spot = world + l.off
			if l.pinned:
				l.off = l.spot - world
				l.off.y = 0.0
				if l.off.length() > LET_GO:
					l.pinned = false
					l.free = true
					if l.off.length() > 1.0:          # it was put somewhere else
						l.off = Vector3.ZERO
		else:
			l.pinned = false
			l.free = false
		if not l.pinned and _dt > 0.0:
			l.off *= exp(-14.0 * _dt)
		to = gt.affine_inverse() * (world + l.off * _w)
		if clear > 0.0 and u >= on_floor:
			# in the air it swings round outside its hip: a leg folded right under it has nowhere to put the knee
			var out := signf(l.mid.x)
			var x := (tip.origin.x + to.x - was.x - sk.get_bone_global_pose(l.up).origin.x) * out
			to.y -= maxf(was.y - l.mid.y, 0.0) * 0.5 * (1.0 - clampf(v.normalized().z, 0.0, 1.0)) * _w     # and lower
			var short := smoothstep(0.0, 0.25, (u - on_floor) / (1.0 - on_floor)) * smoothstep(1.0, 0.75, (u - on_floor) / (1.0 - on_floor))
			to.x += maxf(clear - x, 0.0) * out * short * _w
		_reach(sk, l, tip, to - was)


## Bend the limb's two bones so its end moves by `d`, the joint between them keeping to the side it was on.
func _reach(sk: Skeleton3D, l: Limb, tip: Transform3D, d: Vector3) -> void:
	var up := sk.get_bone_global_pose(l.up)
	var low := sk.get_bone_global_pose(l.low)
	var ends := l.tip != l.low                 # a foot of its own, or just the lower bone's end
	var a := up.origin
	var b := low.origin
	var c := tip.origin if ends else tip * l.touch
	var l1 := a.distance_to(b)
	var l2 := b.distance_to(c)
	var c2 := c + d
	var way := (c2 - a).normalized()
	var far := clampf(a.distance_to(c2), absf(l1 - l2) + 0.02, maxf((l1 + l2) * 0.995, a.distance_to(c)))
	far = minf(far, l1 + l2 - 0.0001)
	c2 = a + way * far
	var along := (l1 * l1 - l2 * l2 + far * far) / (2.0 * far)
	var old_way := (c - a).normalized()
	var pole := (b - a) - old_way * (b - a).dot(old_way)
	if pole.length() < 0.001:
		pole = Vector3.UP
	# it bends the way it does at rest (carried over from the clip by the shortest turn, a knee flips over). With `loose`
	# joints, as far round from that as the clip has it
	var bend := (l.bend - old_way * l.bend.dot(old_way)).normalized()
	var bend2 := (l.bend - way * l.bend.dot(way)).normalized()
	pole = bend2.rotated(way, bend.signed_angle_to(pole, old_way)) if loose else bend2.rotated(way, bend.signed_angle_to(pole, old_way) * (1.0 - _w))
	var b2 := a + way * along + pole * sqrt(maxf(l1 * l1 - along * along, 0.0))
	var side := old_way.cross(b - a).normalized()
	var side2 := way.cross(pole).normalized()
	var r1 := _frame(b2 - a, side2) * _frame(b - a, side).transposed()
	var r2 := _frame(c2 - b2, side2) * _frame(c - b, side).transposed()
	sk.set_bone_global_pose(l.up, Transform3D(r1 * up.basis, a))
	sk.set_bone_global_pose(l.low, Transform3D(r2 * low.basis, b2))
	if ends:
		sk.set_bone_global_pose(l.tip, Transform3D(tip.basis, c2))


func _frame(along: Vector3, side: Vector3) -> Basis:
	var x := along.normalized()
	return Basis(x, side, x.cross(side))
