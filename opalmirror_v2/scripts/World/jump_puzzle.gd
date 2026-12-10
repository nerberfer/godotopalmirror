extends RefCounted
class_name JumpPuzzle
## The vault: each floor's treasure room is a tall shaft with a jump puzzle that
## spirals up its walls to a chest at the top.
##
## Everyone has the full move set (jump, mantle, dash, air dash, 2 wall jumps), so
## hops are sized from the real jump physics (see Player.gd):
##   basic  - a running jump at 78% of max distance on floor 1, ~93% deep down
##            (deeper: steps you have to mantle the end of).
##   dash   - from floor 2, some gaps are 15-40% longer than any plain jump: dash
##            first, or air dash mid-jump.
##   shaft  - the gate. Two facing walls (glowing plates) with the next ledge 2.5-2.9 m
##            up: zig-zag up them with wall jumps. A skill gate, not a gear check: clean
##            wall jumps on base gear get there, a plain jump + mantle doesn't.
## Floor 1 has no shaft, floor 2 sometimes, floor 3+ always, two from floor 7.
##
## GRAPPLER vaults: the walls, ceiling and ledges are hook-proof; only glowing
## hook rings catch. Some hops are "ring hops" (a ledge 3-4 m up with a ring to
## swing from), and the gate is a ring chain: two rings stacked so the second is
## out of reach from the ledge (RING_RANGE) - you need a second charge (Twin-Reel)
## or a very fast reload to chain them.
## From floor 3 some ledges crumble a moment after you land (they come back), and
## long falls hurt. A last check floods the layout as a player with the base kit
## and generous reach; if the chest is still reachable past a shaft, it's rerolled.

const G := 9.8
const JUMP_VY := 4.6           # Player.JUMP_VELOCITY
const REF_V := 6.2             # Player.RUN_SPEED: hops are measured against a plain running jump
const MANTLE := 0.9            # Player.MANTLE_REACH: ledges this far above your feet can be climbed
const BASE_VERT := 4.2         # most a base-kit player can climb in one go (high jump + 2 wall jumps, the 2nd weak, + mantle; generous)
const BASE_HORIZ := 16.0       # ...and how far they can get sideways (dash + jump + air dash, generous)
const HEADROOM := 3.0          # vertical clearance between overlapping platforms
const I0 := 1.35               # usual distance of a platform's centre from the walls
const SHAFT_DY := Vector2(2.5, 2.9)   # a skill gate: clean wall jumps on base gear reach ~3.2 (Wall runner ~4.0);
                                      # a plain (high) jump + mantle tops out ~2.25, so you can't skip the wall jumps
const NO_WALL_VERT := 2.3      # most anyone climbs without wall jumps (high jump + mantle): the shaft must not be bypassable
const SHAFT_GAP := 1.1          # half the space between the two plates (inner faces)
const CRUMBLE_GLOW := Color(1.0, 0.32, 0.18)
const RING_RANGE := 7.0          # Player.RING_RANGE: rings only catch from this close
const RING_EYE := 4.2            # generous: how high above a ledge you can fire from (jump + wall jumps)
const RING_LIFT := 4.2           # generous: how far above a ring one zip gets you (launch + wall jumps + mantle)
const RING_COLOR := Color(0.45, 0.95, 1.0)
const SOLID_BELOW := 2.8       # platforms this low are solid to the floor; higher ones float

var gen: DungeonGenerator
var room := -1
var s := 1.5
var to_world: Callable
var rng: RandomNumberGenerator

var plats: Array = []          # {p: Vector2 (x,z), top, half, inset, u, gate, crumble}
var kicks: Array = []          # {rect: Rect2 (x,z), y0, y1}
var gates: Array[String] = []
var rings: Array[Vector3] = []   # hook rings (grappler vaults)
var grapple_mode := false
var height := 8.0
var ok := false

var _r0 := Vector2.ZERO        # world (x,z) corners of the largest open rectangle in the room
var _r1 := Vector2.ZERO
var _doors: Array[Vector2] = []
var _dir := 1.0


## Is this room roomy enough for a vault? (its largest open rectangle, in cells)
static func room_fits(g: DungeonGenerator, i: int) -> bool:
	var jp := JumpPuzzle.new()
	jp.gen = g
	jp.room = i
	var r := jp._best_rect()
	return mini(r.size.x, r.size.y) >= 6 and r.size.x * r.size.y >= 48


## Plans the puzzle for floor `f`. Call build() later (after the room's walls exist).
func plan(g: DungeonGenerator, i: int, f: int, cell_to_world: Callable, scale: float, r: RandomNumberGenerator, grapple: bool = false) -> void:
	grapple_mode = grapple
	gen = g
	room = i
	to_world = cell_to_world
	s = scale
	rng = r
	_find_rect()
	_find_doors()
	var t := clampf((f - 1) / 7.0, 0.0, 1.0)
	var target := minf(6.0 + 1.2 * (f - 1), 16.0)
	var n := _gate_count(f)
	for attempt in 24:
		if attempt == 12 and n > 0:
			n -= 1          # stubborn room: one gate fewer
		if _try(t, target, n):
			ok = true
			break
	if not ok:
		ok = _try(0.0, minf(target, 6.0), 0)
	var top: float = plats.back().top if not plats.is_empty() else 4.0
	height = maxf(8.0, top + 4.2)
	# crumbling ledges from floor 3: never a gate's take-off or landing, the first or the chest
	if ok and f >= 3:
		var chance := lerpf(0.15, 0.4, t)
		for k in range(1, plats.size() - 1):
			var q: Dictionary = plats[k]
			if q.gate == "" and plats[k + 1].gate == "" and float(q.top) > SOLID_BELOW and rng.randf() < chance:
				q.crumble = true


func _gate_count(f: int) -> int:
	var n := 0
	if f == 2 and rng.randf() < 0.5:
		n = 1
	if f >= 3:
		n = 1
	if f >= 5:
		n = 1 + (1 if rng.randf() < 0.4 else 0)
	if f >= 7:
		n = 2
	return n


# ---------------- room geometry ----------------

## Largest axis-aligned rectangle of the room's own cells (widest first, then biggest).
func _find_rect() -> void:
	var best := _best_rect()
	var a: Vector3 = to_world.call(best.position)
	var c: Vector3 = to_world.call(best.end - Vector2i.ONE)
	_r0 = Vector2(a.x, a.z) - Vector2(s, s) * 0.5
	_r1 = Vector2(c.x, c.z) + Vector2(s, s) * 0.5


func _best_rect() -> Rect2i:
	var own: Dictionary = gen.room_cells[room]
	var b: Rect2i = gen.rooms[room]
	var w := b.size.x
	var h := b.size.y
	# prefix sums of "cell is in the room"
	var pre: Array = []
	for z in h + 1:
		var row: Array = []
		row.resize(w + 1)
		row.fill(0)
		pre.append(row)
	for z in h:
		for x in w:
			var v := 1 if own.has(b.position + Vector2i(x, z)) else 0
			pre[z + 1][x + 1] = v + pre[z][x + 1] + pre[z + 1][x] - pre[z][x]
	var best := Rect2i(b.position, Vector2i(1, 1))
	var best_score := -1.0
	for z0 in h:
		for x0 in w:
			for z1 in range(z0 + 1, h + 1):
				for x1 in range(x0 + 1, w + 1):
					var area := (x1 - x0) * (z1 - z0)
					var sum: int = pre[z1][x1] - pre[z0][x1] - pre[z1][x0] + pre[z0][x0]
					if sum != area:
						continue
					var score := mini(x1 - x0, z1 - z0) * 1000.0 + area
					if score > best_score:
						best_score = score
						best = Rect2i(b.position + Vector2i(x0, z0), Vector2i(x1 - x0, z1 - z0))
	return best


func _find_doors() -> void:
	_doors.clear()
	var own: Dictionary = gen.room_cells[room]
	for c in own:
		for d in DungeonGenerator.DIRS4:
			var n: Vector2i = c + d
			if gen.cells.has(n) and not own.has(n):
				# the doorway cell and the one in front of it stay walkable
				var p: Vector3 = to_world.call(c)
				_doors.append(Vector2(p.x, p.z))
				_doors.append(Vector2(p.x, p.z) - Vector2(d.x, d.y) * s)
				break


func _side_len() -> Vector2:
	return (_r1 - _r0) - Vector2(I0, I0) * 2.0


## Point on the loop around the room, `u` metres along it, pulled `inset` in from the walls.
## Returns {p: Vector2, out: Vector2 (towards the nearest wall)}.
func _at(u: float, inset: float) -> Dictionary:
	var L := _side_len()
	var per := 2.0 * (L.x + L.y)
	u = fposmod(u, per)
	var a := _r0 + Vector2(I0, I0)
	var p: Vector2
	var out: Vector2
	if u < L.x:
		p = a + Vector2(u, 0)
		out = Vector2(0, -1)
	elif u < L.x + L.y:
		p = Vector2(a.x + L.x, a.y + u - L.x)
		out = Vector2(1, 0)
	elif u < 2.0 * L.x + L.y:
		p = Vector2(a.x + L.x - (u - L.x - L.y), a.y + L.y)
		out = Vector2(0, 1)
	else:
		p = Vector2(a.x, a.y + L.y - (u - 2.0 * L.x - L.y))
		out = Vector2(-1, 0)
	p -= out * (inset - I0)
	p.x = clampf(p.x, _r0.x + inset, _r1.x - inset)
	p.y = clampf(p.y, _r0.y + inset, _r1.y - inset)
	return {"p": p, "out": out}


## Edge-to-edge distance between two square footprints.
static func _gap(pa: Vector2, ha: float, pb: Vector2, hb: float) -> float:
	var dx := maxf(0.0, absf(pa.x - pb.x) - ha - hb)
	var dz := maxf(0.0, absf(pa.y - pb.y) - ha - hb)
	return sqrt(dx * dx + dz * dz)


## How far a plain running jump carries you at speed v while landing dy higher.
static func _reach(dy: float, v: float) -> float:
	var disc := JUMP_VY * JUMP_VY - 2.0 * G * dy
	return v * (JUMP_VY + sqrt(maxf(disc, 0.0))) / G


## Max plain running jump: landing on top for small steps, catching the ledge
## (feet ~0.55 m under the top) with a mantle for the big ones.
static func _plain_reach(dy: float) -> float:
	return _reach(dy if dy <= 0.85 else dy - 0.55, REF_V)


# ---------------- generation ----------------

func _half(t: float) -> float:
	return lerpf(0.85, 0.45, t) + rng.randf_range(-0.06, 0.06)


func _try(t: float, target: float, n_gates: int) -> bool:
	plats.clear()
	kicks.clear()
	gates.clear()
	rings.clear()
	var L := _side_len()
	if L.x < 2.0 or L.y < 2.0:
		return false
	var per := 2.0 * (L.x + L.y)
	_dir = 1.0 if rng.randf() < 0.5 else -1.0
	# shafts go in at evenly spread heights
	var gate_at: Array[float] = []
	for k in n_gates:
		gate_at.append(maxf(1.0, (target - 6.0) * (k + 1.0) / (n_gates + 1.0)))
	# first platform
	var u := rng.randf() * per
	var first_top := rng.randf_range(0.7, 0.9)
	var placed := false
	for k in 40:
		var at := _at(u, I0)
		if _clear(at.p, 1.0, first_top, -1):
			_add(at.p, first_top, 1.0, I0, u, "")
			placed = true
			break
		u += _dir * 0.7
	if not placed:
		return false
	var steps := 0
	while plats.back().top < target or plats.back().half < 1.0:   # always end on a roomy chest platform
		steps += 1
		if steps > 60:
			return false
		var a: Dictionary = plats.back()
		var final_hop := false
		if not gate_at.is_empty() and a.top >= gate_at[0]:
			if grapple_mode and _hop_ring_chain(a, t):
				gate_at.pop_front()
				gates.append("rings")
				continue
			if not grapple_mode and _hop_shaft(a, t):
				gate_at.pop_front()
				gates.append("shaft")
				continue
		if grapple_mode and a.top < target - 2.0 and rng.randf() < 0.3 and _hop_ring(a, t):
			continue
		var dy_lo := lerpf(0.6, 0.8, t)
		var dy_hi := lerpf(0.9, 1.45, t)
		var dy := rng.randf_range(dy_lo, dy_hi)
		final_hop = a.top + dy >= target
		if not _hop_basic(a, t, dy, final_hop):
			return false
	if not gate_at.is_empty():
		return false      # couldn't fit every gate: reroll
	# the chest platform is roomy
	var last: Dictionary = plats.back()
	if last.half < 1.0:
		return false
	# with gates, the top mustn't be reachable without them (no wall jumps / one ring per airtime)
	if not gates.is_empty() and _base_can_reach_top():
		return false
	return true


func _add(p: Vector2, top: float, half: float, inset: float, u: float, gate: String) -> void:
	plats.append({"p": p, "top": top, "half": half, "inset": inset, "u": u, "gate": gate, "crumble": false})


## Free spot? (no other platform close by at a similar height, nothing in front of a doorway)
func _clear(p: Vector2, half: float, top: float, ignore: int) -> bool:
	for k in plats.size():
		if k == ignore:
			continue
		var q: Dictionary = plats[k]
		if _gap(p, half, q.p, q.half) < 0.5 and absf(top - q.top) < HEADROOM:
			return false
	for kk in kicks:
		var r: Rect2 = kk.rect
		var fp := Rect2(p - Vector2(half, half), Vector2(half, half) * 2.0).grow(0.3)
		if fp.intersects(r) and top > kk.y0 - 2.0 and top < kk.y1 + 0.3:
			return false
	for rp in rings:
		if Vector2(rp.x, rp.z).distance_to(p) < half + 1.3 and rp.y > top - 1.0 and rp.y < top + 2.8:
			return false
	if top < 3.6:
		for d in _doors:
			if _gap(p, half, d, s * 0.5) < 0.25:
				return false
	return true


func _hop_basic(a: Dictionary, t: float, dy: float, final_hop: bool) -> bool:
	var hb := 1.1 if final_hop else _half(t)
	var plain := _plain_reach(dy)
	var want: float
	var max_gap: float
	if not final_hop and t > 0.2 and rng.randf() < lerpf(0.2, 0.4, t):
		want = plain * rng.randf_range(1.15, 1.4)      # dash hop
		max_gap = want + 0.3
	else:
		max_gap = plain * 0.95
		want = minf(lerpf(0.78, 0.93, t) * plain * rng.randf_range(0.95, 1.0), max_gap)
	var top: float = a.top + dy
	for inset_try in [move_toward(a.inset, I0, 1.0), I0 + 1.0, I0 + 2.0]:
		var inset: float = inset_try
		if inset > minf(_r1.x - _r0.x, _r1.y - _r0.y) * 0.5 - hb:
			continue
		var u: float = a.u + _dir * (a.half + hb + want)
		for k in 80:
			var at := _at(u, inset)
			var g := _gap(a.p, a.half, at.p, hb)
			if g > max_gap:
				break
			if g >= want and _clear(at.p, hb, top, -1):
				_add(at.p, top, hb, inset, u, "")
				return true
			u += _dir * 0.15
	return false


## The gate: A sits between two tall plates; the next ledge (B) is just past the
## shaft's far end, SHAFT_DY higher. Climb by wall-jumping between the plates.
func _hop_shaft(a: Dictionary, t: float) -> bool:
	var room_half := minf(_r1.x - _r0.x, _r1.y - _r0.y) * 0.5
	if a.inset > I0 + 0.3 or a.half > SHAFT_GAP - 0.15 or I0 + SHAFT_GAP + 0.3 > room_half - 0.3:
		return false
	var out: Vector2 = _at(a.u, a.inset).out
	var hb := maxf(_half(t), 0.8)
	var ub: float = a.u + _dir * (a.half + 0.25 + hb)
	# both ends on the same straight wall (no corner in between)
	for probe in [a.u - _dir * (a.half + 0.5), ub + _dir * (hb + 0.3)]:
		if _at(probe, I0).out != out:
			return false
	var at := _at(ub, a.inset)
	var top: float = a.top + rng.randf_range(SHAFT_DY.x, SHAFT_DY.y)
	var tang := Vector2(absf(out.y), absf(out.x))
	var length: float = 2.0 * a.half + 0.4
	var new_kicks: Array = []
	for side in [1.0, -1.0]:
		var centre: Vector2 = a.p + out * (SHAFT_GAP + 0.15) * side
		var size := tang * length + Vector2(absf(out.x), absf(out.y)) * 0.3
		new_kicks.append({"rect": Rect2(centre - size * 0.5, size), "y0": a.top - 0.5, "y1": top + 0.6})
	if not _clear(at.p, hb, top, plats.size() - 1):     # it sits beside A, under 3 m up: that's the point
		return false
	# the plates mustn't crowd any platform but A
	for kick in new_kicks:
		for k in plats.size() - 1:
			var q: Dictionary = plats[k]
			var fp: Rect2 = Rect2(q.p - Vector2(q.half, q.half), Vector2(q.half, q.half) * 2.0).grow(0.3)
			if fp.intersects(kick.rect) and q.top > kick.y0 - 2.0 and q.top < kick.y1 + 0.3:
				return false
	kicks.append_array(new_kicks)
	_add(at.p, top, hb, a.inset, ub, "shaft")
	return true


## Is a ring position clear of every platform (no ring buried in a ledge)?
func _ring_clear(rp: Vector3) -> bool:
	for q in plats:
		var g := _gap(Vector2(rp.x, rp.z), 0.0, q.p, q.half)
		if g < 1.0 and rp.y > float(q.top) - 1.2 and rp.y < float(q.top) + 2.4:
			return false
	return true


## Closest you can get to a point while standing on (or jumping from) a ledge.
func _ring_dist(a: Dictionary, rp: Vector3, eye: float) -> float:
	var h := _gap(a.p, a.half, Vector2(rp.x, rp.z), 0.0)
	return Vector2(h, rp.y - (float(a.top) + eye)).length()


## Grappler: a ledge 3-4 m up with a ring partway there to zip through.
func _hop_ring(a: Dictionary, t: float) -> bool:
	var hb := _half(t)
	var dy := rng.randf_range(3.0, 4.0)
	var top: float = a.top + dy
	var want := rng.randf_range(2.5, 4.5)
	var u: float = a.u + _dir * (a.half + hb + want)
	for k in 50:
		var at := _at(u, a.inset)
		var g := _gap(a.p, a.half, at.p, hb)
		if g > want + 1.5:
			return false
		if g >= want and _clear(at.p, hb, top, -1):
			var p2: Vector2 = a.p.lerp(at.p, 0.45)
			var rp: Vector3 = Vector3(p2.x, top - 0.2, p2.y)
			if _ring_dist(a, rp, 1.7) <= RING_RANGE - 0.6 and _ring_clear(rp):
				rings.append(rp)
				_add(at.p, top, hb, a.inset, u, "ring")
				return true
		u += _dir * 0.2
	return false


## Grappler gate: two rings stacked; the upper one is out of reach from the ledge.
func _hop_ring_chain(a: Dictionary, t: float) -> bool:
	var hb := maxf(_half(t), 0.85)
	var u: float = a.u + _dir * (a.half + hb + rng.randf_range(2.0, 3.0))
	var at := _at(u, a.inset)
	var top: float = a.top + rng.randf_range(11.2, 11.8)
	if not _clear(at.p, hb, top, -1):
		return false
	var dir2: Vector2 = (at.p - a.p).normalized()
	var r1: Vector3 = Vector3(a.p.x, a.top + 5.8, a.p.y) + Vector3(dir2.x, 0, dir2.y) * (a.half + 0.6)
	var mid: Vector2 = a.p.lerp(at.p, 0.45)
	var r2: Vector3 = Vector3(mid.x, top + 0.2, mid.y)
	if _ring_dist(a, r1, 1.7) > RING_RANGE - 0.6:
		return false
	if _ring_dist(a, r2, RING_EYE) < RING_RANGE + 0.3:
		return false              # must NOT be reachable straight from the ledge
	if r1.distance_to(r2) > RING_RANGE - 0.8:
		return false
	if not _ring_clear(r1) or not _ring_clear(r2):
		return false
	rings.append(r1)
	rings.append(r2)
	_add(at.p, top, hb, a.inset, u, "rings")
	return true


## Flood the platforms as a player with the base move set (generously).
func _base_can_reach_top() -> bool:
	var reached := {}
	var queue: Array[int] = []
	var vert := BASE_VERT if grapple_mode else NO_WALL_VERT
	for k in plats.size():
		if plats[k].top <= vert:
			reached[k] = true
			queue.append(k)
	while not queue.is_empty():
		var i: int = queue.pop_back()
		var a: Dictionary = plats[i]
		for j in plats.size():
			if reached.has(j):
				continue
			var b: Dictionary = plats[j]
			var dy: float = b.top - a.top
			if dy > vert:
				continue
			if _gap(a.p, a.half, b.p, b.half) <= BASE_HORIZ:
				reached[j] = true
				queue.append(j)
		# grappler with one charge: one ring per airtime
		for rp in rings:
			if _ring_dist(a, rp, RING_EYE) > RING_RANGE:
				continue
			for j in plats.size():
				var b: Dictionary = plats[j]
				if not reached.has(j) and float(b.top) <= rp.y + RING_LIFT \
						and _gap(Vector2(rp.x, rp.z), 0.0, b.p, b.half) <= 8.0:
					reached[j] = true
					queue.append(j)
	return reached.has(plats.size() - 1)


# ---------------- building ----------------

## Chest spot: on top of the last platform.
func chest_position() -> Vector3:
	var last: Dictionary = plats.back()
	return Vector3(last.p.x, last.top, last.p.y)


func build(parent: Node3D, glow: Color) -> void:
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color(0.05, 0.04, 0.05)
	glow_mat.emission_enabled = true
	glow_mat.emission = glow
	glow_mat.emission_energy_multiplier = 1.4
	var crumble_mat := glow_mat.duplicate() as StandardMaterial3D
	crumble_mat.emission = CRUMBLE_GLOW
	for p in plats:
		var half: float = p.half
		var c := Vector3(p.p.x, 0.0, p.p.y)
		var top: float = p.top
		var body: StaticBody3D
		if top <= SOLID_BELOW:
			body = TallRoom.block(parent, c, Vector3(half * 2.0, top, half * 2.0))
		else:
			body = TallRoom.block(parent, c + Vector3.UP * (top - 0.45), Vector3(half * 2.0, 0.45, half * 2.0),
				PropMesh.stone_dark if p.crumble else null)
		body.add_to_group("NoHook")      # in the vault, only rings catch a grapple
		# a faint glowing band under the lip, so the next step reads in the dark (red: it crumbles)
		var band := _glow_box(parent, c + Vector3.UP * (top - 0.2), Vector3(half * 2.0 + 0.05, 0.05, half * 2.0 + 0.05),
			crumble_mat if p.crumble else glow_mat)
		if p.crumble:
			var cb := CrumbleBlock.new()
			cb.body = body
			cb.band = band
			cb.top = top
			cb.half = half
			parent.add_child(cb)
	for k in kicks:
		var r: Rect2 = k.rect
		var y0: float = k.y0
		var y1: float = k.y1
		var c := Vector3(r.get_center().x, y0, r.get_center().y)
		TallRoom.block(parent, c, Vector3(r.size.x, y1 - y0, r.size.y), PropMesh.stone_dark).add_to_group("NoHook")
		# glowing grooves on the plate: "wall-jump here"
		var flat := Vector3(r.size.x, 0.05, r.size.y) + Vector3(0.04, 0, 0.04)
		for yy in range(1, int((y1 - y0) / 0.7)):
			_glow_box(parent, c + Vector3.UP * (yy * 0.7), flat * Vector3(0.8 if r.size.x > r.size.y else 1.0, 1.0, 0.8 if r.size.y > r.size.x else 1.0), glow_mat)


	for rp in rings:
		_ring(parent, rp)


## A glowing hook ring: the only thing a grapple catches in a vault.
static func _ring(parent: Node3D, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 32          # its own layer: the hook ray sees it, nothing collides with it
	body.collision_mask = 0
	body.add_to_group("HookRing")
	parent.add_child(body)
	body.global_position = pos
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.6
	cs.shape = sph
	body.add_child(cs)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.3
	tm.outer_radius = 0.46
	tm.rings = 16
	tm.ring_segments = 6
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.35, 0.4)
	mat.emission_enabled = true
	mat.emission = RING_COLOR
	mat.emission_energy_multiplier = 1.6
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.material_override = mat
	mi.rotation.x = PI * 0.5           # stand it up
	body.add_child(mi)
	var light := OmniLight3D.new()
	light.light_color = RING_COLOR
	light.light_energy = 0.7
	light.omni_range = 3.5
	body.add_child(light)


static func _glow_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	return mi
