extends RefCounted
class_name JumpPuzzle
## The vault: each floor's treasure room is a tall shaft with a jump puzzle up to a
## chest at the top. The climb is a chain of "beats" - each one a single movement
## challenge - joined by as few plain hops as it takes to gain height:
##
##   everyone   chimney  two facing glowing walls; wall-jump between them to a ledge
##                       2.5-2.9 m up (the height gate, spread evenly up the shaft)
##              leap     a gap across the room only a dash-jump clears (1 stamina)
##              duct     a slide tunnel: a low ceiling over a crumbling floor - crouch-
##                       walking is too slow, sliding gets you through
##              pillar   a column between two ledges along a wall: air-strafe around it
##              drop     a long jump across the room to a ledge 2 m lower
##   Grappler   ring        a ledge 3-4 m up with a ring partway to zip from
##              ring_gap    a high ledge across the room with a ring over the gap
##              ring_track  the same, but the ring slides back and forth
##              pull        a high ledge with a ring on its side: hook it and it glides
##                          over to you, waits, and carries you back up
##   Guardian   sled     a ramp down to a gap: slide down it while blocking to surf it
##                       (no fall damage, fast enough to clear the gap without a dash)
##              turret   a row of narrow ledges with a turret at the end whose bolts
##                       knock you off unless you block; reflect one back into it (Mirror
##                       emblem) and it breaks, raising steps that skip ahead
##              crack    a cracked wall across the path: bash through it
##   Arcanist   boltjump a high perch in the open (no walls to kick off): bolt-jump up
##              rune     a high ledge across the room; shoot the rune above it and steps
##                       appear for a few seconds
##              grate    a grate across the path that only Blink gets through
##
## Gaps come from measured movement (tools/qa/reach_test.gd): a running jump clears
## 6.0 m, crouch-walking 5.4, a dash-jump 12.8, + air dash 14.0; a jump peaks 1.04 m up
## and you mantle ledges 0.9 m above your feet. From floor 3 some plain ledges crumble.
## Vault walls, ceiling and ledges are hook-proof: only rings catch a grapple.

const G := 9.8
const JUMP_VY := 4.6           # Player.JUMP_VELOCITY
const REF_V := 6.2             # Player.RUN_SPEED: hops are measured against a plain running jump
const MANTLE := 0.9            # Player.MANTLE_REACH
const JUMP_CLIMB := 1.94       # jump apex (1.04) + mantle: the most a plain jump climbs
const RUN_REACH := 6.0         # measured, same height
const DASH_REACH := 12.8       # measured: ground dash + jump
const HEADROOM := 3.0          # vertical clearance between overlapping platforms
const I0 := 1.35               # usual distance of a platform's centre from the walls
const SHAFT_DY := Vector2(2.5, 2.9)   # clean wall jumps on base gear reach ~3.2; jump + mantle 1.94
const SHAFT_GAP := 1.1          # half the space between the two plates (inner faces)
const CRUMBLE_GLOW := Color(1.0, 0.32, 0.18)
const RING_RANGE := 7.0          # Player.RING_RANGE: rings only catch from this close
const RING_COLOR := Color(0.45, 0.95, 1.0)
const RUNE_COLOR := Color(0.8, 0.55, 1.0)
const TURRET_COLOR := Color(1.0, 0.45, 0.3)
const SOLID_BELOW := 2.8       # platforms this low are solid to the floor; higher ones float
const BLINK := 7.0             # Spells.BLINK_DIST
const DUCT_LOW := 1.5          # duct ceiling above the floor (Player.LOW_H 1.3 fits, 2.3 doesn't)

const TECH_BEATS := ["leap", "duct", "pillar", "drop"]
const CLASS_BEATS := {
	"grappler": ["ring", "ring_gap", "ring_track", "pull"],
	"guardian": ["sled", "turret", "crack"],
	"arcanist": ["boltjump", "rune", "grate"],
}

var gen: DungeonGenerator
var room := -1
var s := 1.5
var to_world: Callable
var rng: RandomNumberGenerator
var cls := "guardian"
var floor_n := 1

## {p: Vector2 (x,z), top, half, inset, u, gate (beat name or ""), crumble, hidden (reveal idx or -1), pull (mover idx or -1)}
var plats: Array = []
var kicks: Array = []          # chimney plates {rect: Rect2 (x,z), y0, y1}
var blocks: Array = []         # {rect, y0, y1, kind: bar | post | pillar | crack | grate}
var ramps: Array = []          # {a: Vector3, b: Vector3, w, pts: Array[Vector3]}
var targets: Array = []        # {kind: rune | turret, pos: Vector3, aim: Vector3, reveal: int}
var reveals: Array = []        # {duration}
var movers: Array = []         # {mode: track | pull, a: Vector3, b: Vector3}
var rings: Array[Vector3] = []   # fixed hook rings
var gates: Array[String] = []    # chimneys placed (QA)
var beats: Array[String] = []    # every beat placed, in order (QA)
var height := 8.0
var ok := false
var chest := -1                # index of the chest ledge (shortcut steps are added after it)

var _r0 := Vector2.ZERO        # world (x,z) corners of the largest open rectangle in the room
var _r1 := Vector2.ZERO
var _doors: Array[Vector2] = []
var _dir := 1.0


## Is this room roomy enough for a vault? (its largest open rectangle, in cells)
static func room_fits(g: DungeonGenerator, i: int) -> bool:
	return room_score(g, i) > 0


## Bigger is better (0 = doesn't fit). Vaults go in the roomiest candidate.
static func room_score(g: DungeonGenerator, i: int) -> int:
	var jp := JumpPuzzle.new()
	jp.gen = g
	jp.room = i
	var r := jp._best_rect()
	if mini(r.size.x, r.size.y) < 6 or r.size.x * r.size.y < 48:
		return 0
	return mini(r.size.x, r.size.y) * 100 + r.size.x * r.size.y


## Plans the puzzle for floor `f` and class `c`. Call build() later (after the room's walls exist).
func plan(g: DungeonGenerator, i: int, f: int, cell_to_world: Callable, scale: float, r: RandomNumberGenerator, c: String = "guardian") -> void:
	cls = c if CLASS_BEATS.has(c) else "guardian"
	floor_n = f
	gen = g
	room = i
	to_world = cell_to_world
	s = scale
	rng = r
	_find_rect()
	_find_doors()
	var t := clampf((f - 1) / 7.0, 0.0, 1.0)
	var target := minf(7.0 + 1.0 * (f - 1), 16.0)
	var n := _gate_count(f)
	for attempt in 30:
		if attempt == 15 and n > 0:
			n -= 1          # stubborn room: one chimney fewer
		if _try(t, target, n, attempt < 20):
			ok = true
			break
	if not ok:
		ok = _try(0.0, minf(target, 6.0), 0, false)
	var top := 4.0
	for p in plats:
		top = maxf(top, float(p.top))
	height = maxf(8.0, top + 4.2)
	if not ok:
		return
	_add_shortcuts()
	# crumbling ledges from floor 3: only plain hops, never the first or the chest
	if f >= 3:
		var chance := lerpf(0.15, 0.35, t)
		for k in range(1, chest):
			var q: Dictionary = plats[k]
			if q.gate == "" and plats[k + 1].gate == "" and q.hidden < 0 and q.pull < 0 \
					and float(q.top) > SOLID_BELOW and rng.randf() < chance:
				q.crumble = true


func _gate_count(f: int) -> int:
	if f <= 1:
		return 0
	if f == 2:
		return 1 if rng.randf() < 0.5 else 0
	if f < 6:
		return 1
	return 2


## How many class showpieces and movement-tech beats this floor wants.
func _deck() -> Array:
	var n_cls := 1 if floor_n <= 1 else (2 if floor_n <= 4 else 3)
	var n_tech := clampi(1 + floor_n / 3, 1, 4)
	var out: Array = []
	var pool: Array = CLASS_BEATS[cls].duplicate()
	pool.shuffle()
	for k in n_cls:
		out.append(pool[k % pool.size()])
	var tech: Array = TECH_BEATS.duplicate()
	tech.shuffle()
	for k in n_tech:
		out.append(tech[k % tech.size()])
	out.shuffle()
	return out


# ---------------- room geometry ----------------

func _find_rect() -> void:
	var best := _best_rect()
	var a: Vector3 = to_world.call(best.position)
	var c: Vector3 = to_world.call(best.end - Vector2i.ONE)
	_r0 = Vector2(a.x, a.z) - Vector2(s, s) * 0.5
	_r1 = Vector2(c.x, c.z) + Vector2(s, s) * 0.5


## Largest axis-aligned rectangle of the room's own cells (widest first, then biggest).
func _best_rect() -> Rect2i:
	var own: Dictionary = gen.room_cells[room]
	var b: Rect2i = gen.rooms[room]
	var w := b.size.x
	var h := b.size.y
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
				var p: Vector3 = to_world.call(c)
				_doors.append(Vector2(p.x, p.z))
				_doors.append(Vector2(p.x, p.z) - Vector2(d.x, d.y) * s)
				break


func _side_len() -> Vector2:
	return (_r1 - _r0) - Vector2(I0, I0) * 2.0


func _perimeter() -> float:
	var L := _side_len()
	return 2.0 * (L.x + L.y)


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


## The loop position nearest a point (so the route can carry on along the walls from it).
func _u_near(p: Vector2) -> float:
	var best := 0.0
	var bd := 1e9
	var u := 0.0
	var per := _perimeter()
	while u < per:
		var d: float = (_at(u, I0).p as Vector2).distance_to(p)
		if d < bd:
			bd = d
			best = u
		u += 0.25
	return best


## Distance from a point to the nearest room wall.
func _wall_dist(p: Vector2) -> float:
	return minf(minf(p.x - _r0.x, _r1.x - p.x), minf(p.y - _r0.y, _r1.y - p.y))


## Is the stretch of loop from u0 to u1 one straight wall (no corner)?
func _straight(u0: float, u1: float, inset: float) -> bool:
	var o: Vector2 = _at(u0, inset).out
	var k := 0.0
	while k <= 1.0:
		if _at(lerpf(u0, u1, k), inset).out != o:
			return false
		k += 0.125
	return true


static func _gap(pa: Vector2, ha: float, pb: Vector2, hb: float) -> float:
	var dx := maxf(0.0, absf(pa.x - pb.x) - ha - hb)
	var dz := maxf(0.0, absf(pa.y - pb.y) - ha - hb)
	return sqrt(dx * dx + dz * dz)


## How far a plain running jump carries you at speed v while landing dy higher.
static func _reach(dy: float, v: float) -> float:
	var disc := JUMP_VY * JUMP_VY - 2.0 * G * dy
	return v * (JUMP_VY + sqrt(maxf(disc, 0.0))) / G


## Max plain running jump: landing on top for small steps, catching the ledge with a mantle for big ones.
static func _plain_reach(dy: float) -> float:
	return _reach(dy if dy <= 0.85 else dy - 0.55, REF_V)


func _half(t: float) -> float:
	return lerpf(0.85, 0.5, t) + rng.randf_range(-0.06, 0.06)


func _add(p: Vector2, top: float, half: float, inset: float, u: float, gate: String) -> int:
	plats.append({"p": p, "top": top, "half": half, "inset": inset, "u": u, "gate": gate,
		"crumble": false, "hidden": -1, "pull": -1})
	return plats.size() - 1


## Is there room for a ledge here? (other ledges, plates, blocks, ramps, rings, doorways)
func _clear(p: Vector2, half: float, top: float, ignore: int) -> bool:
	for k in plats.size():
		if k == ignore:
			continue
		var q: Dictionary = plats[k]
		if _gap(p, half, q.p, q.half) < 0.5 and absf(top - q.top) < HEADROOM:
			return false
	var fp := Rect2(p - Vector2(half, half), Vector2(half, half) * 2.0).grow(0.3)
	for kk in kicks + blocks:
		var r: Rect2 = kk.rect
		if fp.intersects(r) and top > kk.y0 - 2.4 and top < kk.y1 + 0.3:
			return false
	for rm in ramps:
		for rp in rm.pts:
			if _gap(p, half, Vector2(rp.x, rp.z), rm.w * 0.5) < 0.4 and top > rp.y - 2.4 and top < rp.y + HEADROOM:
				return false
	var pts: Array = []
	pts.append_array(rings)
	pts.append_array(_mover_points())
	for rp in pts:
		if Vector2(rp.x, rp.z).distance_to(p) < half + 1.3 and rp.y > top - 1.0 and rp.y < top + 2.8:
			return false
	if top < 3.6:
		for d in _doors:
			if _gap(p, half, d, s * 0.5) < 0.25:
				return false
	if _wall_dist(p) < half + 0.05:
		return false
	return true


func _mover_points() -> Array:
	var out: Array = []
	for m in movers:
		for k in 5:
			out.append((m.a as Vector3).lerp(m.b, k / 4.0))
	return out


## Is a jump from (p0, y0) to (p1, y1) free of ledges and blocks along the way?
## (a rough arc, ~1.2 m high in the middle; ignores the two end ledges)
func _path_clear(p0: Vector2, y0: float, p1: Vector2, y1: float, ignore: Array) -> bool:
	for i in range(1, 8):
		var k := i / 8.0
		var q := p0.lerp(p1, k)
		var y := lerpf(y0, y1, k) + 1.2 * sin(PI * k)
		for j in plats.size():
			if j in ignore:
				continue
			var pl: Dictionary = plats[j]
			if _gap(q, 0.5, pl.p, pl.half) < 0.2 and y > float(pl.top) - 2.6 and y < float(pl.top) + 0.4:
				return false
		for kk in kicks + blocks:
			var r: Rect2 = kk.rect
			if r.grow(0.5).has_point(q) and y > kk.y0 - 2.4 and y < kk.y1 + 0.2:
				return false
		for rm in ramps:
			for rp in rm.pts:
				if Vector2(rp.x, rp.z).distance_to(q) < rm.w * 0.5 + 0.5 and y > rp.y - 2.4 and y < rp.y + 0.3:
					return false
	return true


## A ledge somewhere around the room (any wall) `lo`-`hi` metres from `a` edge to edge,
## `dy` higher, with a clear flight from a to it. Returns {p, u, inset} or {}.
func _across(a: Dictionary, lo: float, hi: float, dy: float, hb: float) -> Dictionary:
	var cands: Array = []
	var per := _perimeter()
	var top: float = a.top + dy
	var ai: int = plats.size() - 1      # a is always the newest ledge
	for inset in [I0, I0 + 1.0]:
		var u := 0.0
		while u < per:
			var at := _at(u, inset)
			var g := _gap(a.p, a.half, at.p, hb)
			if g >= lo and g <= hi and _clear(at.p, hb, top, -1) \
					and _path_clear(a.p, a.top, at.p, top, [ai]):
				cands.append({"p": at.p, "u": u, "inset": inset})
			u += 0.4
	if cands.is_empty():
		return {}
	return cands[rng.randi_range(0, cands.size() - 1)]


# ---------------- the route ----------------

func _try(t: float, target: float, n_gates: int, strict: bool) -> bool:
	plats.clear()
	kicks.clear()
	blocks.clear()
	ramps.clear()
	targets.clear()
	reveals.clear()
	movers.clear()
	rings.clear()
	gates.clear()
	beats.clear()
	var L := _side_len()
	if L.x < 2.0 or L.y < 2.0:
		return false
	var per := _perimeter()
	_dir = 1.0 if rng.randf() < 0.5 else -1.0
	var gate_at: Array[float] = []
	for k in n_gates:
		gate_at.append(maxf(1.5, (target - 5.0) * (k + 1.0) / (n_gates + 1.0)))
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
	var deck := _deck()
	var wanted := deck.size()
	var hops_in_row := 0
	var steps := 0
	while true:
		var a: Dictionary = plats.back()
		var done: bool = a.top >= target and a.half >= 1.0 and a.gate == "" and a.hidden < 0 and a.pull < 0
		if done:
			break
		steps += 1
		if steps > 70:
			return false
		if not gate_at.is_empty() and a.top >= gate_at[0] and a.pull < 0 and _hop_shaft(a, t):
			gate_at.pop_front()
			gates.append("shaft")
			beats.append("chimney")
			hops_in_row = 0
			continue
		var did := false
		# beat to beat where we can; a plain hop between them only for height or room
		if a.top < target - 1.0 and not deck.is_empty() and (hops_in_row >= 1 or rng.randf() < 0.7):
			for name in deck.duplicate():
				if _beat(name, a, t):
					deck.erase(name)
					beats.append(name)
					did = true
					break
		if did:
			hops_in_row = 0
			continue
		var dy := rng.randf_range(lerpf(0.8, 1.1, t), lerpf(1.3, 1.75, t))
		var final_hop: bool = a.top + dy >= target
		if not _hop_basic(a, t, dy, final_hop):
			return false
		hops_in_row += 1
	if not gate_at.is_empty():
		return false
	# a vault that skipped most of its beats is just stairs: reroll (early attempts only)
	if strict and wanted - deck.size() < maxi(1, wanted - 1):
		return false
	chest = plats.size() - 1
	return true


func _beat(name: String, a: Dictionary, t: float) -> bool:
	match name:
		"leap": return _beat_leap(a, t)
		"duct": return _beat_duct(a, t)
		"pillar": return _beat_pillar(a, t)
		"drop": return _beat_drop(a, t)
		"ring": return _beat_ring(a, t)
		"ring_gap": return _beat_ring_gap(a, t, false)
		"ring_track": return _beat_ring_gap(a, t, true)
		"pull": return _beat_pull(a, t)
		"sled": return _beat_sled(a, t)
		"turret": return _beat_turret(a, t)
		"crack": return _beat_wall(a, t, "crack")
		"grate": return _beat_grate(a, t)
		"boltjump": return _beat_boltjump(a, t)
		"rune": return _beat_rune(a, t)
	return false


## Plain hop along the walls: a running jump at 78-93% of max reach (some need a dash).
func _hop_basic(a: Dictionary, t: float, dy: float, final_hop: bool) -> bool:
	var hb := 1.1 if final_hop else _half(t)
	var plain := _plain_reach(dy)
	var want: float
	var max_gap: float
	if not final_hop and t > 0.2 and rng.randf() < lerpf(0.1, 0.25, t):
		want = plain * rng.randf_range(1.15, 1.35)      # dash hop
		max_gap = want + 0.3
	else:
		max_gap = plain * 0.95
		want = minf(lerpf(0.75, 0.9, t) * plain * rng.randf_range(0.95, 1.0), max_gap)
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


## Chimney: A sits between two tall plates; the next ledge is just past the far end,
## SHAFT_DY higher. Climb by wall-jumping between the plates.
func _hop_shaft(a: Dictionary, t: float) -> bool:
	var room_half := minf(_r1.x - _r0.x, _r1.y - _r0.y) * 0.5
	if a.inset > I0 + 0.3 or a.half > SHAFT_GAP - 0.15 or I0 + SHAFT_GAP + 0.3 > room_half - 0.3:
		return false
	var out: Vector2 = _at(a.u, a.inset).out
	var hb := maxf(_half(t), 0.8)
	var ub: float = a.u + _dir * (a.half + 0.25 + hb)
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
	if not _clear(at.p, hb, top, plats.size() - 1):     # beside A and under 3 m up: that's the point
		return false
	for kick in new_kicks:
		for k in plats.size() - 1:
			var q: Dictionary = plats[k]
			var fp: Rect2 = Rect2(q.p - Vector2(q.half, q.half), Vector2(q.half, q.half) * 2.0).grow(0.3)
			if fp.intersects(kick.rect) and q.top > kick.y0 - 2.0 and q.top < kick.y1 + 0.3:
				return false
	kicks.append_array(new_kicks)
	_add(at.p, top, hb, a.inset, ub, "shaft")
	return true


# ---------------- movement tech (everyone) ----------------

## Leap: a ledge across the room that only a dash-jump reaches.
func _beat_leap(a: Dictionary, t: float) -> bool:
	var dy := rng.randf_range(-0.8, 0.3)
	var hb := maxf(_half(t), 0.7)
	var lo := _plain_reach(dy) + 1.6
	var c := _across(a, lo, minf(lo + 3.0, DASH_REACH - 2.2), dy, hb)
	if c.is_empty():
		return false
	_add(c.p, a.top + dy, hb, c.inset, c.u, "leap")
	return true


## Duct: from A, slide into a tunnel (low ceiling) whose floor crumbles, out onto C.
func _beat_duct(a: Dictionary, t: float) -> bool:
	var th := 1.3                     # tunnel ledge half-size: 2.6 m long
	var ch := maxf(_half(t), 0.8)
	var top: float = a.top
	var ut: float = a.u + _dir * (a.half + 0.2 + th)
	var uc: float = ut + _dir * (th + 0.2 + ch)
	if not _straight(a.u, uc + _dir * ch, a.inset):
		return false
	var tp: Vector2 = _at(ut, a.inset).p
	var cp: Vector2 = _at(uc, a.inset).p
	var ai := plats.size() - 1
	if not _clear(tp, th, top, ai) or not _clear(cp, ch, top, ai):
		return false
	var bar_rect := Rect2(tp - Vector2(th, th), Vector2(th, th) * 2.0).grow(0.05)
	var bar := {"rect": bar_rect, "y0": top + DUCT_LOW, "y1": top + DUCT_LOW + 1.8, "kind": "bar"}
	for k in plats.size():
		var q: Dictionary = plats[k]
		if k != ai and Rect2(q.p - Vector2(q.half, q.half), Vector2(q.half, q.half) * 2.0).grow(0.3).intersects(bar_rect) \
				and float(q.top) > bar.y0 - 2.4 and float(q.top) < bar.y1 + 0.3:
			return false
	var ti := _add(tp, top, th, a.inset, ut, "duct")
	plats[ti].crumble = true
	blocks.append(bar)
	_add(cp, top, ch, a.inset, uc, "duct")
	return true


## Pillar: the next ledge along the wall, with a column in the way - curve around it.
func _beat_pillar(a: Dictionary, t: float) -> bool:
	var dy := rng.randf_range(-0.2, 0.5)
	var hb := _half(t)
	var g := _plain_reach(dy) * rng.randf_range(0.72, 0.8)
	var ub: float = a.u + _dir * (a.half + g + hb)
	if not _straight(a.u, ub + _dir * hb, a.inset):
		return false
	var bp: Vector2 = _at(ub, a.inset).p
	var top: float = a.top + dy
	if not _clear(bp, hb, top, -1):
		return false
	var mid: Vector2 = _at(a.u + _dir * (a.half + g * 0.5), a.inset).p
	var ph := 0.6
	var pillar := {"rect": Rect2(mid - Vector2(ph, ph), Vector2(ph, ph) * 2.0),
		"y0": minf(a.top, top) - 2.0, "y1": maxf(a.top, top) + 2.8, "kind": "pillar"}
	for k in plats.size():
		var q: Dictionary = plats[k]
		if k != plats.size() - 1 and _gap(q.p, q.half, mid, ph) < 0.4 and float(q.top) > pillar.y0 - 2.4 and float(q.top) < pillar.y1 + 0.3:
			return false
	blocks.append(pillar)
	_add(bp, top, hb, a.inset, ub, "pillar")
	return true


## Drop: a long jump across the room to a ledge ~2 m lower.
func _beat_drop(a: Dictionary, t: float) -> bool:
	var dy := -rng.randf_range(1.6, 2.3)
	if a.top + dy < 1.2:
		return false
	var hb := _half(t)
	var r := _plain_reach(dy)
	var c := _across(a, r * 0.82, r * 0.92, dy, hb)
	if c.is_empty():
		return false
	_add(c.p, a.top + dy, hb, c.inset, c.u, "drop")
	return true


# ---------------- Grappler ----------------

## Closest you can get to a point while standing on (or jumping from) a ledge.
func _ring_dist(a: Dictionary, rp: Vector3, eye: float) -> float:
	var h := _gap(a.p, a.half, Vector2(rp.x, rp.z), 0.0)
	return Vector2(h, rp.y - (float(a.top) + eye)).length()


func _ring_clear(rp: Vector3) -> bool:
	for q in plats:
		var g := _gap(Vector2(rp.x, rp.z), 0.0, q.p, q.half)
		if g < 1.0 and rp.y > float(q.top) - 1.2 and rp.y < float(q.top) + 2.4:
			return false
	return true


## Ring: a ledge 3-4 m up along the wall with a ring partway there.
func _beat_ring(a: Dictionary, t: float) -> bool:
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


## Ring gap: a ledge across the room, too high to jump to, with a ring hung over the gap.
## Zip at it and jump off the line to fly the rest. `moving`: the ring slides along a track.
func _beat_ring_gap(a: Dictionary, t: float, moving: bool) -> bool:
	var dy := rng.randf_range(2.5, 3.0)
	var hb := maxf(_half(t), 0.7)
	var c := _across(a, 7.0, 10.0, dy, hb)
	if c.is_empty():
		return false
	var top: float = a.top + dy
	var p0: Vector2 = a.p
	var p1: Vector2 = c.p
	var y := top + 1.6
	if moving:
		var e0 := p0.lerp(p1, 0.25)
		var e1 := p0.lerp(p1, 0.65)
		var r0 := Vector3(e0.x, y, e0.y)
		var r1 := Vector3(e1.x, y, e1.y)
		if _ring_dist(a, r0, 1.7) > RING_RANGE - 0.6 or not _ring_clear(r0) or not _ring_clear(r1):
			return false
		movers.append({"mode": "track", "a": r0, "b": r1})
	else:
		var m := p0.lerp(p1, 0.45)
		var rp := Vector3(m.x, y, m.y)
		if _ring_dist(a, rp, 1.7) > RING_RANGE - 0.6 or not _ring_clear(rp):
			return false
		rings.append(rp)
	_add(c.p, top, hb, c.inset, c.u, "ring_track" if moving else "ring_gap")
	return true


## Pull: a high ledge 4.5-6 m off with a ring on the near side. Hook it: it glides over,
## waits beside you, then glides home - ride it up.
func _beat_pull(a: Dictionary, t: float) -> bool:
	var dy := rng.randf_range(2.2, 2.6)
	var hb := 0.8
	var c := _across(a, 4.5, 6.0, dy, hb)
	if c.is_empty():
		return false
	var top: float = a.top + dy
	var dir: Vector2 = (c.p - a.p).normalized()
	var near: Vector2 = a.p + dir * (a.half + 0.15 + hb)
	var ai := plats.size() - 1
	# the ledge's path from home to beside A must be clear
	for k in 6:
		var q: Vector2 = c.p.lerp(near, k / 5.0)
		if not _clear(q, hb, lerpf(top, a.top, k / 5.0), ai):
			return false
	var ring_off := Vector3(-dir.x * (hb + 0.3), 1.3, -dir.y * (hb + 0.3))
	var home := Vector3(c.p.x, top, c.p.y)
	var rp := home + ring_off
	if _ring_dist(a, rp, 1.7) > RING_RANGE - 0.6:
		return false
	var bi := _add(c.p, top, hb, c.inset, c.u, "pull")
	plats[bi].pull = movers.size()
	movers.append({"mode": "pull", "a": home, "b": Vector3(near.x, a.top, near.y), "ring_off": ring_off, "plat": bi})
	return true


# ---------------- Guardian ----------------

## Sled: a ramp down from A along the wall, then a jump (anywhere across the room) that
## a run doesn't clear but a shield sled (or a dash) does.
func _beat_sled(a: Dictionary, t: float) -> bool:
	var drop := rng.randf_range(2.0, 2.6)
	if a.top - drop < 1.0:
		return false
	var length := drop / tan(deg_to_rad(rng.randf_range(24.0, 28.0)))
	var w := 1.6
	var u0: float = a.u + _dir * a.half
	var u1: float = u0 + _dir * length
	if not _straight(a.u, u1, a.inset):
		return false
	var s0: Vector2 = _at(u0, a.inset).p
	var s1: Vector2 = _at(u1, a.inset).p
	var bot: float = a.top - drop
	var pts: Array = []
	for k in 7:
		var q := s0.lerp(s1, k / 6.0)
		var y := lerpf(a.top, bot, k / 6.0)
		pts.append(Vector3(q.x, y, q.y))
		if k > 0 and not _clear(q, w * 0.5, y, plats.size() - 1):
			return false
	var hb := maxf(_half(t), 0.75)
	var dy := rng.randf_range(0.0, 0.3)
	# measured from the ramp's end, as if it were a ledge
	var lip := {"p": s1, "half": 0.0, "top": bot, "u": u1, "inset": a.inset}
	plats.append(lip)
	var c := _across(lip, RUN_REACH + 0.6, RUN_REACH + 1.2, dy, hb)
	plats.pop_back()
	if c.is_empty():
		return false
	ramps.append({"a": Vector3(s0.x, a.top, s0.y), "b": Vector3(s1.x, bot, s1.y), "w": w, "pts": pts})
	_add(c.p, bot + dy, hb, c.inset, c.u, "sled")
	return true


## Turret: three narrow ledges in a row along the wall, a turret at the far end firing
## back down the row.
func _beat_turret(a: Dictionary, t: float) -> bool:
	var nh := 0.5
	var u: float = a.u
	var prev: Dictionary = a
	var top: float = a.top + rng.randf_range(0.0, 0.4)
	var ids: Array = []
	var ai := plats.size() - 1
	var ps: Array = []
	for k in 3:
		var g := rng.randf_range(1.3, 1.9)
		u = prev.u + _dir * (prev.half + g + nh) if k > 0 else a.u + _dir * (a.half + g + nh)
		var at := _at(u, a.inset)
		ps.append({"p": at.p, "u": u})
		prev = {"u": u, "half": nh}
	var post_u: float = u + _dir * (nh + 1.4)
	if not _straight(a.u, post_u + _dir * 0.6, a.inset):
		return false
	for q in ps:
		if not _clear(q.p, nh, top, ai):
			return false
	var post_p: Vector2 = _at(post_u, a.inset).p
	var post := {"rect": Rect2(post_p - Vector2(0.4, 0.4), Vector2(0.8, 0.8)), "y0": top - 1.0, "y1": top + 1.0, "kind": "post"}
	for k in plats.size():
		var q: Dictionary = plats[k]
		if _gap(q.p, q.half, post_p, 0.4) < 0.4 and float(q.top) > post.y0 - 2.4 and float(q.top) < post.y1 + 0.3:
			return false
	for q in ps:
		ids.append(_add(q.p, top, nh, a.inset, q.u, "turret"))
	blocks.append(post)
	var aim2: Vector2 = (a.p - post_p).normalized()
	targets.append({"kind": "turret", "pos": Vector3(post_p.x, top + 1.35, post_p.y), "aim": Vector3(aim2.x, 0, aim2.y),
		"reveal": -1, "from": ids.back()})
	return true


## Cracked wall (Guardian) between A and the next ledge along the wall: bash through.
func _beat_wall(a: Dictionary, t: float, kind: String) -> bool:
	var hb := maxf(_half(t), 0.75)
	var ub: float = a.u + _dir * (a.half + 0.35 + hb)
	if not _straight(a.u, ub + _dir * hb, a.inset):
		return false
	var at := _at(ub, a.inset)
	var top: float = a.top
	if not _clear(at.p, hb, top, plats.size() - 1):
		return false
	var seam: Vector2 = _at(a.u + _dir * (a.half + 0.175), a.inset).p
	var panel := _panel(seam, at.out, a, maxf(a.half, hb), kind)
	if panel.is_empty():
		return false
	blocks.append(panel)
	_add(at.p, top, hb, a.inset, ub, kind)
	return true


## A wall panel across the path at `seam`: from the room wall out past the ledges by 1.6 m,
## from below the ledge to 3.2 m above it.
func _panel(seam: Vector2, out: Vector2, a: Dictionary, half: float, kind: String) -> Dictionary:
	var tang := Vector2(absf(out.y), absf(out.x))
	var across := Vector2(absf(out.x), absf(out.y))
	var reach: float = a.inset + half + 1.6          # wall to past the outer edge
	var wall_pt: Vector2 = seam + out * a.inset
	var centre: Vector2 = wall_pt - out * reach * 0.5
	var size: Vector2 = tang * 0.35 + across * reach
	var r := Rect2(centre - size * 0.5, size)
	var y0: float = a.top - 0.8
	var y1: float = a.top + 3.2
	for k in plats.size() - 1:
		var q: Dictionary = plats[k]
		if Rect2(q.p - Vector2(q.half, q.half), Vector2(q.half, q.half) * 2.0).grow(0.3).intersects(r) \
				and float(q.top) > y0 - 2.4 and float(q.top) < y1 + 0.3:
			return {}
	return {"rect": r, "y0": y0, "y1": y1, "kind": kind}


# ---------------- Arcanist ----------------

## Grate (only Blink gets through) between A and a runway along the wall.
func _beat_grate(a: Dictionary, t: float) -> bool:
	var gap := 2.5
	var rh := 0.8
	var u1: float = a.u + _dir * (a.half + gap + rh)
	var u3: float = u1 + _dir * rh * 4.0
	if not _straight(a.u, u3 + _dir * (rh + 0.8), a.inset):
		return false
	var ai := plats.size() - 1
	var ps: Array = []
	for k in 3:
		var uu: float = u1 + _dir * rh * 2.0 * k
		var p: Vector2 = _at(uu, a.inset).p
		if not _clear(p, rh, a.top, ai):
			return false
		ps.append({"p": p, "u": uu})
	var out: Vector2 = _at(a.u, a.inset).out
	var seam: Vector2 = _at(a.u + _dir * (a.half + gap * 0.5), a.inset).p
	var panel := _panel(seam, out, a, rh, "grate")
	if panel.is_empty():
		return false
	blocks.append(panel)
	var top: float = a.top
	for q in ps:
		_add(q.p, top, rh, a.inset, q.u, "grate")
	# the runway is three ledges side by side; mark them so the hop after starts from the last
	return true


## Bolt jump: a perch out in the open (well away from every wall) 3.15-3.35 m up -
## higher than a jump and a wall kick get you; a bolt jump (or two) does.
func _beat_boltjump(a: Dictionary, t: float) -> bool:
	var hb := 0.7
	var dy := rng.randf_range(3.15, 3.35)
	var top: float = a.top + dy
	var cands: Array = []
	for k in 24:
		var ang := rng.randf() * TAU
		var d: float = rng.randf_range(0.8, 1.6) + a.half + hb
		var p: Vector2 = a.p + Vector2(cos(ang), sin(ang)) * d
		if _wall_dist(p) < 3.0 + hb:
			continue
		if _clear(p, hb, top, -1):
			cands.append(p)
	if cands.is_empty():
		return false
	var bp: Vector2 = cands[rng.randi_range(0, cands.size() - 1)]
	_add(bp, top, hb, I0 + 3.0, _u_near(bp), "boltjump")
	return true


## Rune: a ledge across the room 2.2-2.6 m up; a rune hangs above it. Shoot the rune and
## two steps appear in the gap for a few seconds.
func _beat_rune(a: Dictionary, t: float) -> bool:
	var dy := rng.randf_range(2.2, 2.6)
	var hb := 0.8
	var c := _across(a, 6.5, 9.0, dy, hb)
	if c.is_empty():
		return false
	var top: float = a.top + dy
	var sh := 0.6
	var steps: Array = []
	for k in [1, 2]:
		var p: Vector2 = a.p.lerp(c.p, k / 3.0)
		var y: float = a.top + dy * (k / 3.0) - 0.1
		if not _clear(p, sh, y, plats.size() - 1):
			return false
		steps.append({"p": p, "y": y})
	var rune := Vector3(c.p.x, top + 2.4, c.p.y)
	var ri := reveals.size()
	reveals.append({"duration": 5.0})
	for st in steps:
		var si := _add(st.p, st.y, sh, I0 + 2.0, _u_near(st.p), "rune")
		plats[si].hidden = ri
	var dir: Vector2 = (a.p - c.p).normalized()
	targets.append({"kind": "rune", "pos": rune, "aim": Vector3(dir.x, 0, dir.y), "reveal": ri})
	_add(c.p, top, hb, c.inset, c.u, "rune")
	return true


## After the route is planned: each turret's "reflect it back" reward - hidden steps from the
## end of its row up to a ledge 2.5-5 m higher further along, if one is close enough.
func _add_shortcuts() -> void:
	for tg in targets:
		if tg.kind != "turret":
			continue
		var from: Dictionary = plats[tg.from]
		for j in range(int(tg.from) + 2, plats.size()):
			var to: Dictionary = plats[j]
			var dy: float = float(to.top) - float(from.top)
			if dy < 2.5 or dy > 5.0 or to.hidden >= 0 or to.pull >= 0:
				continue
			var g := _gap(from.p, from.half, to.p, to.half)
			if g > 6.0 or g < 1.0:
				continue
			var n := 2 if dy > 3.4 else 1
			var ok2 := true
			var steps: Array = []
			for k in n:
				var f := (k + 1.0) / (n + 1.0)
				var p: Vector2 = from.p.lerp(to.p, f)
				var y: float = float(from.top) + dy * f
				if not _clear(p, 0.55, y, -1):
					ok2 = false
					break
				steps.append({"p": p, "y": y})
			if not ok2:
				continue
			var ri := reveals.size()
			reveals.append({"duration": 0.0})
			for st in steps:
				var si := _add(st.p, st.y, 0.55, I0, _u_near(st.p), "shortcut")
				plats[si].hidden = ri
			tg.reveal = ri
			break


# ---------------- building ----------------

## Chest spot: on top of the last platform.
func chest_position() -> Vector3:
	var last: Dictionary = plats[chest] if chest >= 0 else plats.back()
	return Vector3(last.p.x, last.top, last.p.y)


func build(parent: Node3D, glow: Color) -> void:
	var glow_mat := _emissive(glow, 1.4)
	var crumble_mat := _emissive(CRUMBLE_GLOW, 1.4)
	var rune_mat := _emissive(RUNE_COLOR, 1.8)
	var turret_mat := _emissive(TURRET_COLOR, 2.0)
	# reveal groups (rune steps, turret shortcuts)
	var reveal_nodes: Array = []
	for rv in reveals:
		var n := Node.new()
		n.set_script(preload("res://scripts/World/vault_reveal.gd"))
		n.set("duration", float(rv.duration))
		n.set("color", RUNE_COLOR if float(rv.duration) > 0.0 else TURRET_COLOR)
		reveal_nodes.append(n)
	# movers (moving rings, pull ledges)
	var mover_nodes: Array = []
	for m in movers:
		var mn := Node3D.new()
		mn.set_script(preload("res://scripts/World/vault_mover.gd"))
		mn.set("mode", m.mode)
		mn.set("a", m.a)
		mn.set("b", m.b)
		parent.add_child(mn)
		if m.mode == "track":
			var rb := _ring(mn, m.a)
			rb.position = Vector3.ZERO
		mover_nodes.append(mn)
	for p in plats:
		var half: float = p.half
		var c := Vector3(p.p.x, 0.0, p.p.y)
		var top: float = p.top
		if p.pull >= 0:
			_pull_ledge(mover_nodes[p.pull], movers[p.pull], half, glow_mat)
			continue
		var body: StaticBody3D
		if top <= SOLID_BELOW and p.hidden < 0:
			body = TallRoom.block(parent, c, Vector3(half * 2.0, top, half * 2.0))
		else:
			body = TallRoom.block(parent, c + Vector3.UP * (top - 0.45), Vector3(half * 2.0, 0.45, half * 2.0),
				PropMesh.stone_dark if p.crumble else null)
		body.add_to_group("NoHook")
		var mat: Material = crumble_mat if p.crumble else (rune_mat if p.hidden >= 0 and float(reveals[p.hidden].duration) > 0.0 \
			else (turret_mat if p.hidden >= 0 else glow_mat))
		var band := _glow_box(parent, c + Vector3.UP * (top - 0.2), Vector3(half * 2.0 + 0.05, 0.05, half * 2.0 + 0.05), mat)
		if p.hidden >= 0:
			band.reparent(body)
			reveal_nodes[p.hidden].get("bodies").append(body)
		if p.crumble:
			var cb := CrumbleBlock.new()
			cb.body = body
			cb.band = band
			cb.top = top
			cb.half = half
			parent.add_child(cb)
	for n in reveal_nodes:
		parent.add_child(n)
	for k in kicks:
		var r: Rect2 = k.rect
		var y0: float = k.y0
		var y1: float = k.y1
		var c := Vector3(r.get_center().x, y0, r.get_center().y)
		TallRoom.block(parent, c, Vector3(r.size.x, y1 - y0, r.size.y), PropMesh.stone_dark).add_to_group("NoHook")
		var flat := Vector3(r.size.x, 0.05, r.size.y) + Vector3(0.04, 0, 0.04)
		for yy in range(1, int((y1 - y0) / 0.7)):
			_glow_box(parent, c + Vector3.UP * (yy * 0.7), flat * Vector3(0.8 if r.size.x > r.size.y else 1.0, 1.0, 0.8 if r.size.y > r.size.x else 1.0), glow_mat)
	for b in blocks:
		_build_block(parent, b, glow_mat, turret_mat)
	for rm in ramps:
		_ramp(parent, rm.a, rm.b, rm.w, glow_mat)
	for tg in targets:
		_target(parent, tg, reveal_nodes[tg.reveal] if int(tg.reveal) >= 0 else null, rune_mat, turret_mat)
	for rp in rings:
		_ring(parent, rp)


func _build_block(parent: Node3D, b: Dictionary, glow_mat: Material, turret_mat: Material) -> void:
	var r: Rect2 = b.rect
	var y0: float = b.y0
	var y1: float = b.y1
	var c := Vector3(r.get_center().x, y0, r.get_center().y)
	var size := Vector3(r.size.x, y1 - y0, r.size.y)
	match String(b.kind):
		"crack":
			var body := StaticBody3D.new()
			body.set_script(preload("res://scripts/World/vault_target.gd"))
			body.set("kind", "crack")
			_box_body(parent, body, c + Vector3.UP * size.y * 0.5, size, PropMesh.stone, 1)
			# glowing cracks
			var crack_mat := _emissive(Color(1.0, 0.75, 0.4), 1.2)
			for k in 4:
				var bm := BoxMesh.new()
				bm.size = Vector3(size.x + 0.02, 0.06, size.z + 0.02) if size.x < size.z else Vector3(size.x + 0.02, 0.06, size.z + 0.02)
				var mi := MeshInstance3D.new()
				mi.mesh = bm
				mi.material_override = crack_mat
				mi.position = Vector3(0, -size.y * 0.5 + 0.9 + k * 0.6, 0)
				mi.rotation.x = randf_range(-0.4, 0.4) if size.x > size.z else 0.0
				mi.rotation.z = randf_range(-0.4, 0.4) if size.z > size.x else 0.0
				mi.scale = Vector3(0.6, 1, 0.6) if k % 2 == 0 else Vector3.ONE
				body.add_child(mi)
		"grate":
			var body := StaticBody3D.new()
			_box_body(parent, body, c + Vector3.UP * size.y * 0.5, size, null, 64)
			body.add_to_group("NoHook")
			# bars
			var long_x: bool = size.x > size.z
			var n := int((size.x if long_x else size.z) / 0.35)
			for k in n + 1:
				var bm := BoxMesh.new()
				bm.size = Vector3(0.07, size.y, 0.07)
				var mi := MeshInstance3D.new()
				mi.mesh = bm
				mi.material_override = PropMesh.iron
				var off := -0.5 * (size.x if long_x else size.z) + k * 0.35
				mi.position = Vector3(off, 0, 0) if long_x else Vector3(0, 0, off)
				body.add_child(mi)
			for yy in [-size.y * 0.5 + 0.1, 0.0, size.y * 0.5 - 0.1]:
				var bm2 := BoxMesh.new()
				bm2.size = Vector3(size.x, 0.08, size.z)
				var mi2 := MeshInstance3D.new()
				mi2.mesh = bm2
				mi2.material_override = _emissive(RUNE_COLOR, 0.8)
				mi2.position = Vector3(0, yy, 0)
				body.add_child(mi2)
		_:
			TallRoom.block(parent, c, size, PropMesh.stone_dark).add_to_group("NoHook")
			if b.kind == "bar":
				# glowing lip under the duct ceiling: "duck here"
				_glow_box(parent, c + Vector3(0, -0.03, 0), Vector3(size.x + 0.04, 0.05, size.z + 0.04), glow_mat)


## A body with one box collider (and an optional plain box mesh), on `layer`.
func _box_body(parent: Node3D, body: StaticBody3D, centre: Vector3, size: Vector3, mat: Material, layer: int) -> void:
	body.collision_layer = layer
	body.collision_mask = 0
	parent.add_child(body)
	body.global_position = centre
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	if mat != null:
		var bm := BoxMesh.new()
		bm.size = size
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = mat
		body.add_child(mi)


## A sloped slab from `a` (top, start) down to `b` (top, end).
func _ramp(parent: Node3D, a: Vector3, b: Vector3, w: float, glow_mat: Material) -> void:
	var along := (b - a).normalized()
	var side := along.cross(Vector3.UP).normalized()
	var up := side.cross(along).normalized()
	if up.y < 0.0:
		up = -up
		side = -side
	var length := a.distance_to(b) + 0.3
	var thick := 0.4
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_to_group("NoHook")
	parent.add_child(body)
	body.global_transform = Transform3D(Basis(side, up, along), (a + b) * 0.5 - up * thick * 0.5)
	var shape := BoxShape3D.new()
	shape.size = Vector3(w, thick, length)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	var bm := BoxMesh.new()
	bm.size = shape.size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = PropMesh.stone_dark
	body.add_child(mi)
	# glowing edges so the slope reads
	for sx in [-1.0, 1.0]:
		var em := BoxMesh.new()
		em.size = Vector3(0.06, 0.06, length)
		var e := MeshInstance3D.new()
		e.mesh = em
		e.material_override = glow_mat
		e.position = Vector3(sx * w * 0.5, thick * 0.5, 0)
		body.add_child(e)


func _pull_ledge(mn: Node3D, m: Dictionary, half: float, glow_mat: Material) -> void:
	var body := AnimatableBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_to_group("NoHook")
	mn.add_child(body)
	body.position = Vector3(0, -0.225, 0)
	var size := Vector3(half * 2.0, 0.45, half * 2.0)
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = PropMesh.stone
	body.add_child(mi)
	var band := BoxMesh.new()
	band.size = Vector3(half * 2.0 + 0.05, 0.05, half * 2.0 + 0.05)
	var bi := MeshInstance3D.new()
	bi.mesh = band
	bi.material_override = _emissive(RING_COLOR, 1.2)
	bi.position = Vector3(0, 0.025, 0)
	body.add_child(bi)
	var rb := _ring(mn, mn.global_position + m.ring_off)
	rb.position = m.ring_off
	rb.set_meta("pull", mn)


func _target(parent: Node3D, tg: Dictionary, reveal: Node, rune_mat: Material, turret_mat: Material) -> void:
	var body := StaticBody3D.new()
	body.set_script(preload("res://scripts/World/vault_target.gd"))
	body.set("kind", tg.kind)
	body.set("reveal", reveal)
	body.set("aim", tg.aim)
	body.add_to_group("NoHook")
	if tg.kind == "rune":
		body.set("color", RUNE_COLOR)
		_box_body(parent, body, tg.pos, Vector3(0.9, 0.9, 0.9), null, 1)
		var cm := CylinderMesh.new()
		cm.top_radius = 0.5
		cm.bottom_radius = 0.5
		cm.height = 0.08
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = rune_mat
		body.add_child(mi)
		mi.look_at(body.global_position + Vector3(tg.aim) + Vector3.UP * 0.001, Vector3.UP)
		mi.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		var light := OmniLight3D.new()
		light.light_color = RUNE_COLOR
		light.light_energy = 0.8
		light.omni_range = 4.0
		body.add_child(light)
	else:
		body.set("color", TURRET_COLOR)
		# tall collider: a reflected bolt aims a little above the turret
		_box_body(parent, body, tg.pos, Vector3(0.8, 2.4, 0.8), null, 1)
		(body.get_child(0) as CollisionShape3D).position = Vector3(0, 0.6, 0)
		var bm := BoxMesh.new()
		bm.size = Vector3(0.7, 0.7, 0.7)
		var box := MeshInstance3D.new()
		box.mesh = bm
		box.material_override = PropMesh.stone_dark
		body.add_child(box)
		var sm := SphereMesh.new()
		sm.radius = 0.18
		sm.height = 0.36
		var eye := MeshInstance3D.new()
		eye.mesh = sm
		eye.material_override = turret_mat
		eye.position = Vector3(tg.aim) * 0.36
		body.add_child(eye)
		var light := OmniLight3D.new()
		light.light_color = TURRET_COLOR
		light.light_energy = 0.6
		light.omni_range = 3.0
		body.add_child(light)


static func _emissive(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.05, 0.04, 0.05)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


## A glowing hook ring: the only thing a grapple catches in a vault.
static func _ring(parent: Node3D, pos: Vector3) -> StaticBody3D:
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
	mi.rotation.x = PI * 0.5
	body.add_child(mi)
	var light := OmniLight3D.new()
	light.light_color = RING_COLOR
	light.light_energy = 0.7
	light.omni_range = 3.5
	body.add_child(light)
	return body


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
