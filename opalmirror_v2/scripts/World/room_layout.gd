extends RefCounted
class_name RoomLayout
## Room archetypes as a heightfield over a room's cells (1 cell = 1.5 m), joined by
## ramps and stairs, plus a route checker. Python twin: levelgen/layout.py (run over
## thousands of rooms: every walkable cell is reachable on foot from the doorways).
##
## Rules (agreed with the design doc):
##  - Every walkable cell connects to the doorways by walking (ramps / stairs), so
##    enemies can follow you everywhere you fight and nobody gets stuck.
##  - "Perches" (column tops, pillars in pits, small islands) are jump-only: no
##    enemies, no props, sometimes a reward on top. Base-kit hops reach the reward ones.
##  - Big raised / sunken areas get two ways on where they fit (a second ramp, or a
##    1.5 m edge you can mantle).
##  - Difficulty grows with depth (taller tiers, deeper pits, taller columns).
##
## Output: levels {cell: floor y}, ramps {cell: {"u", "lo", "hi", "stairs"}} (same
## format SplitLevel used, so TallRoom builds it), perch / fog / reward cell sets.

const DIRS4 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const RAMP_RISE := 0.85        # max rise per 1.5 m cell (~30 degrees)
const WALK_STEP := 0.3         # what enemies can step (navmesh agent_max_climb)
## Single step-ups between tiers, blocks and perches (KAN-17: was 1.5, which needed a mantle and
## broke a bunny hop). 0.9 m clears with a plain jump (apex 1.08 m) and some margin.
const STEP := 0.9
const HOP_UP := 1.6            # an easy hop (a jump and a mantle reach 3.1 m since Dec 23 2026; layouts keep to the old figure)
const HOP_GAP := 1             # cells of air a hop up may cross (level / down hops: one more)
const MIN_REGION := 8          # smaller terraces merge into a neighbour
const MIN_PIT := 16            # a sunken area must be at least this big (and 4 cells across)
const ABYSS := -10.0           # floor of a bottomless chasm (you void out well before it)
const WALL_UP := 3.6           # base kit: wall jumps up a face, kicking off something behind you
# ---- decks: walkways with open floor underneath (a second layer over the heightfield) ----
const DECK_H := 3.0            # deck top; its underside is DECK_THICK lower (2.7 m headroom)
const DECK_H2 := 6.0           # Grand Atrium's upper tier
const DECK_THICK := 0.3
const DECK_RISE := 1.0         # stairs up to a deck climb up to this much per 1.5 m cell
const RAIL_CHANCE := 0.0       # each straight run of open deck edge: low rail, or nothing (user: no rails)
const KINDS := ["column_forest", "sunken_arena", "split_hall", "terraced", "central_abyss",
	"pillar_gauntlet", "asym_pillars", "overlapping", "descending_pits", "ramp_playground",
	"floating_islands", "broken_bridge", "wall_run", "spiral", "mezzanine", "courtyard", "grand_atrium"]
## Names for menus (the sandbox's room picker).
const NAMES := {"column_forest": "Column Forest", "sunken_arena": "Sunken Arena", "split_hall": "Split-Level Hall",
	"terraced": "Terraced Cavern", "central_abyss": "Central Abyss", "pillar_gauntlet": "Pillar Gauntlet",
	"asym_pillars": "Asymmetric Pillars", "overlapping": "Overlapping Platforms", "descending_pits": "Descending Pits",
	"ramp_playground": "Ramp Playground", "floating_islands": "Floating Islands", "broken_bridge": "Broken Bridge",
	"wall_run": "Wall-Run Corridor", "spiral": "Spiral Ascent", "mezzanine": "Mezzanine Crossing",
	"courtyard": "Multi-Level Courtyard", "grand_atrium": "Grand Atrium", "vertical_shaft": "Vertical Shaft"}
## Archetypes made mostly of jump-only tops (fine if the walking floor stays level).
const PERCH_KINDS := ["spiral", "column_forest", "central_abyss", "pillar_gauntlet", "floating_islands", "broken_bridge",
	"overlapping", "asym_pillars", "wall_run"]
## Archetypes built from decks (walkways with open floor underneath).
const DECK_KINDS := ["mezzanine", "courtyard", "grand_atrium"]
## Archetypes that need a big room (the generator's "great" rooms get these).
const GREAT_KINDS := ["grand_atrium", "descending_pits", "broken_bridge", "courtyard", "floating_islands"]
## Archetypes with a chasm (no buttresses on them).
const VOID_KINDS := ["central_abyss", "floating_islands", "broken_bridge", "wall_run"]

var own: Dictionary = {}
var all_cells: Dictionary = {}
var rect := Rect2i()
var floor_num := 1
var rng: RandomNumberGenerator

var levels: Dictionary = {}
var ramps: Dictionary = {}
var perch: Dictionary = {}
var reward: Array = []
var fog: Dictionary = {}       # cells under volumetric fog (the abyss)
var void_cells: Dictionary = {} # bottomless: falling in costs health and puts you back
var round_cells: Dictionary = {} # single-cell pillars built round instead of square
var decks: Dictionary = {}     # cell -> deck top height (the floor underneath stays walkable)
var rails: Dictionary = {}     # Vector4i(cell, dir) -> true: a low rail on that deck edge
var posts: Dictionary = {}     # deck cells with a support post under them
var deck_ramps: Dictionary = {} # cell -> {"u", "lo", "hi"}: a flight of stairs in the air (open underneath)
var keep: Dictionary = {}
var kind := "flat"
var widths: Array = [3, 2]
var _pit: Dictionary = {}


func _init(gen: DungeonGenerator, i: int, fl: int, r: RandomNumberGenerator) -> void:
	own = gen.room_cells[i]
	all_cells = gen.cells
	rect = gen.rooms[i]
	floor_num = fl
	rng = r
	keep = _keep()


## Build archetype `k`. False (and a flat room) if it doesn't fit.
func build(k: String) -> bool:
	var ok := false
	match k:
		"column_forest": ok = _column_forest()
		"sunken_arena": ok = _sunken_arena()
		"split_hall": ok = _split_hall()
		"terraced": ok = _terraced()
		"central_abyss": ok = _central_abyss()
		"pillar_gauntlet": ok = _pillar_gauntlet()
		"asym_pillars": ok = _asym_pillars()
		"overlapping": ok = _overlapping()
		"descending_pits": ok = _descending_pits()
		"ramp_playground": ok = _ramp_playground()
		"floating_islands": ok = _floating_islands()
		"broken_bridge": ok = _broken_bridge()
		"wall_run": ok = _wall_run()
		"spiral": ok = _spiral()
		"mezzanine": ok = _mezzanine()
		"courtyard": ok = _courtyard()
		"grand_atrium": ok = _grand_atrium()
	if not ok or not _connect():
		_clear()
		return false
	if not PERCH_KINDS.has(k):
		# everything got levelled while joining it up: not this archetype after all
		var any_level := false
		for c in own:
			if not perch.has(c) and absf(h(c)) > 0.01:
				any_level = true
				break
		if not any_level:
			_clear()
			return false
	var nest := Vector2i(-9999, -9999)
	if DECK_KINDS.has(k):
		if not _decks_reachable():
			_clear()
			return false
		_place_rails()
		if k != "mezzanine":
			nest = _crows_nest()
	elif k == "sunken_arena":
		_add_routes(2 if _pit.size() < 40 else 3, 1, false)    # several ways down, on different sides
	elif k != "spiral":                # the spiral is the route (a second ramp would cut its landing)
		_add_routes(2, 8, true)
	if not VOID_KINDS.has(k) and not DECK_KINDS.has(k) and rng.randf() < 0.4:
		_buttresses()
	fog = void_cells.duplicate()
	var start: Vector2i = keep.keys()[0] if not keep.is_empty() else own.keys()[0]
	var reach := player_reach(start)
	var tops: Array = []
	for c in perch:
		if reach.has(c):
			tops.append(c)
	tops.sort_custom(func(a, b): return h(a) > h(b))
	reward = tops.slice(0, 2)
	if nest != Vector2i(-9999, -9999):
		reward = [nest]                # the walkway rooms' high cache: on the crow's nest
	for c in perch:
		if rng.randf() < 0.75:
			round_cells[c] = true          # most pillars round; TallRoom checks they stand alone
	return true


func _clear() -> void:
	levels.clear()
	ramps.clear()
	perch.clear()
	fog.clear()
	void_cells.clear()
	round_cells.clear()
	reward.clear()
	decks.clear()
	rails.clear()
	posts.clear()
	deck_ramps.clear()
	plats.clear()
	kind = "flat"


func max_walk() -> float:
	var m := 0.0
	for c in own:
		if not perch.has(c) and not void_cells.has(c):
			m = maxf(m, h(c))
	for c in decks:
		m = maxf(m, float(decks[c]))
	for c in deck_ramps:
		m = maxf(m, float(deck_ramps[c].hi))
	for pl in plats:
		m = maxf(m, float(pl.top))
	return m


func max_top() -> float:
	var m := 0.0
	for c in own:
		m = maxf(m, h(c))
	for c in decks:
		m = maxf(m, float(decks[c]))
	return m


# ---------------- basics ----------------

## Doorway cells and the two cells inside each, plus a cell to either side: floor
## level, never blocked (nothing built crowds a doorway, raised or not).
func _keep() -> Dictionary:
	var out := {}
	for c in own:
		for d in DIRS4:
			var n: Vector2i = c + d
			if all_cells.has(n) and not own.has(n):
				var side := Vector2i(d.y, d.x)
				for k in 3:
					for o in [-1, 0, 1]:
						var q: Vector2i = c - d * k + side * o
						if own.has(q):
							out[q] = true
	return out


func h(c: Vector2i) -> float:
	if ramps.has(c):
		var r: Dictionary = ramps[c]
		return (float(r.lo) + float(r.hi)) * 0.5
	return float(levels.get(c, 0.0))


func _lv(c: Vector2i) -> float:
	return float(levels.get(c, 0.0))


## [height at the edge of c facing d, is that edge level?]
func edge_h(c: Vector2i, d: Vector2i) -> Array:
	if ramps.has(c):
		var r: Dictionary = ramps[c]
		var u: Vector2i = r.u
		if d == u:
			return [float(r.hi), true]
		if d == -u:
			return [float(r.lo), true]
		return [(float(r.lo) + float(r.hi)) * 0.5, false]
	return [_lv(c), true]


func _flat(c: Vector2i) -> bool:
	return own.has(c) and not ramps.has(c) and not void_cells.has(c)


func _set_level(c: Vector2i, v: float) -> void:
	if absf(v) < 0.01 and not perch.has(c):
		levels.erase(c)
	else:
		levels[c] = v


## Steps (4-dir) from each cell to the nearest cell outside the room.
func _wall_dist() -> Dictionary:
	var dist := {}
	var front: Array = []
	for c in own:
		for d in DIRS4:
			if not own.has(c + d):
				dist[c] = 0
				front.append(c)
				break
	while not front.is_empty():
		var nxt: Array = []
		for c in front:
			for d in DIRS4:
				var n: Vector2i = c + d
				if own.has(n) and not dist.has(n):
					dist[n] = int(dist[c]) + 1
					nxt.append(n)
		front = nxt
	return dist


static func _cheb(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


func _near_keep(r: int) -> Dictionary:
	var out := {}
	for k in keep:
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				out[k + Vector2i(dx, dy)] = true
	return out


# ---------------- graphs ----------------

## Can anyone (enemies included) walk from a to its neighbour b = a + d?
func walk_ok(a: Vector2i, b: Vector2i, d: Vector2i) -> bool:
	if perch.has(a) or perch.has(b) or void_cells.has(a) or void_cells.has(b):
		return false
	var ea := edge_h(a, d)
	var eb := edge_h(b, -d)
	return ea[1] and eb[1] and absf(float(ea[0]) - float(eb[0])) <= WALK_STEP


## [components (Array of Dictionary), cell -> component index]
func walk_components() -> Array:
	var comp := {}
	var comps: Array = []
	for c in own:
		if comp.has(c) or perch.has(c) or void_cells.has(c):
			continue
		var k := comps.size()
		comp[c] = k
		var members := {c: true}
		var stack: Array = [c]
		while not stack.is_empty():
			var a: Vector2i = stack.pop_back()
			for d in DIRS4:
				var b: Vector2i = a + d
				if own.has(b) and not comp.has(b) and walk_ok(a, b, d):
					comp[b] = k
					members[b] = true
					stack.append(b)
		comps.append(members)
	return [comps, comp]


## Cells the base kit reaches from `start`: walk, hop up <= HOP_UP over at most
## HOP_GAP cells of air (level / down hops: one cell more), drop down anywhere.
func player_reach(start: Vector2i) -> Dictionary:
	var seen := {start: true}
	var stack: Array = [start]
	while not stack.is_empty():
		var a: Vector2i = stack.pop_back()
		var ha := h(a)
		for d in DIRS4:
			for k in range(1, HOP_GAP + 3):
				var b: Vector2i = a + d * k
				if not own.has(b):
					break
				if seen.has(b) or void_cells.has(b):
					continue
				var ok := false
				if k == 1 and walk_ok(a, b, d):
					ok = true
				else:
					var hb := h(b)
					var mid_ok := true
					for j in range(1, k):
						if h(a + d * j) >= minf(ha, hb) - 0.4:
							mid_ok = false
					var rise := hb - ha
					ok = mid_ok and not ramps.has(b) and (rise <= HOP_UP if k <= HOP_GAP + 1 else rise <= 0.3)
				if not ok and k == 1 and not ramps.has(b):
					# wall jump: up the face of b, kicking off something solid behind you
					var rise_w := h(b) - ha
					var back: Vector2i = a - d
					var behind := not own.has(back) or h(back) >= h(b) - 0.5
					ok = rise_w > 0.3 and rise_w <= WALL_UP and behind
				if ok:
					seen[b] = true
					stack.append(b)
	return seen


# ---------------- ramps / stairs ----------------

func _ramp_len(dh: float) -> int:
	return maxi(1, ceili(absf(dh) / RAMP_RISE - 0.000001))


## A ramp `width` cells wide starting next to flat cell a and running along v into
## the flat region in front of a, rising / falling to its height. Ramp cells and the
## landing must be flat, level with each other, not doorways, not perches.
## Returns the ramp cells (empty = doesn't fit).
func _try_strip(a: Vector2i, v: Vector2i, width: int, stairs: bool, commit: bool) -> Array:
	var first: Vector2i = a + v
	if not _flat(first) or perch.has(first) or perch.has(a):
		return []
	var hr := _lv(first)
	var ea := edge_h(a, v)
	var ha: float = ea[0]
	var dh := hr - ha
	if absf(dh) < 0.01 or not ea[1]:
		return []
	var L := _ramp_len(dh)
	var side := Vector2i(v.y, v.x)
	var cells: Array = []
	for w in width:
		var off := 0
		if width > 1:
			off = ((w + 1) / 2) * (1 if w % 2 == 1 else -1)
		var base: Vector2i = a + side * off
		if not _flat(base) or perch.has(base) or absf(_lv(base) - ha) > 0.01:
			return []
		for k in range(1, L + 2):            # L ramp cells + the landing
			var q: Vector2i = base + v * k
			if not _flat(q) or perch.has(q) or keep.has(q) or absf(_lv(q) - hr) > 0.01:
				return []
			if k <= L:
				cells.append([q, k])
	if commit:
		for e in cells:
			var q: Vector2i = e[0]
			var k: int = e[1]
			var near := ha + dh * float(k - 1) / L     # height at the edge nearer a
			var far := ha + dh * float(k) / L
			levels.erase(q)
			if dh > 0.0:
				ramps[q] = {"u": v, "lo": near, "hi": far, "stairs": stairs}
			else:
				ramps[q] = {"u": -v, "lo": far, "hi": near, "stairs": stairs}
	return cells


func _strip_cands(frm: Dictionary, to: Dictionary) -> Array:
	var out: Array = []
	for a in frm:
		for v in DIRS4:
			if to.has(a + v):
				out.append([a, v])
	return out


## Join two walk regions with the widest ramp / stairs that fits (either way round),
## at least 5 cells from any cell in `avoid`.
func _place_link(frm: Dictionary, to: Dictionary, avoid: Array, ws: Array) -> bool:
	var cands := _strip_cands(frm, to) + _strip_cands(to, frm)
	cands.shuffle()
	var stairs := rng.randf() < 0.5
	for width in ws:
		for cv in cands:
			var a: Vector2i = cv[0]
			if not avoid.is_empty():
				var far := true
				for o in avoid:
					if absi(a.x - o.x) + absi(a.y - o.y) < 5:
						far = false
						break
				if not far:
					continue
			if not _try_strip(a, cv[1], width, stairs, false).is_empty():
				_try_strip(a, cv[1], width, stairs, true)
				return true
	return false


# ---------------- connectivity ----------------

## Every walkable cell reachable on foot from the doorways. Regions that can't be
## joined become perches (small, no doorway) or get levelled to a neighbour.
func _connect() -> bool:
	for attempt in 60:
		var wc := walk_components()
		var comps: Array = wc[0]
		var comp: Dictionary = wc[1]
		if comps.size() <= 1:
			return true
		var main_k := 0
		if not keep.is_empty():
			main_k = int(comp[keep.keys()[0]])
		else:
			for k in comps.size():
				if comps[k].size() > comps[main_k].size():
					main_k = k
		var main: Dictionary = comps[main_k]
		var others: Array = []
		for k in comps.size():
			if k != main_k:
				others.append(comps[k])
		others.sort_custom(func(a, b): return a.size() > b.size())
		var linked := false
		for oc in others:
			if _place_link(main, oc, [], widths):
				linked = true
				break
		if linked:
			continue
		var cc: Dictionary = others[0]
		var has_door := false
		var door_c := Vector2i.ZERO
		for c in cc:
			if keep.has(c):
				has_door = true
				door_c = c
				break
		if has_door:
			# a doorway pocket we can't ramp to: bring the main region it touches most to its height
			var hk := _lv(door_c)
			var best: Dictionary = {}
			var best_n := 0
			for rg in regions():
				var reg: Dictionary = rg[1]
				var in_main := false
				var door := false
				for c in reg:
					if keep.has(c):
						door = true
					if main.has(c):
						in_main = true
				if door or not in_main:
					continue
				var n := 0
				for c in reg:
					for d in DIRS4:
						if cc.has(c + d):
							n += 1
				if n > best_n:
					best = reg
					best_n = n
			if best.is_empty():
				return false
			for c in best:
				_set_level(c, hk)
			continue
		if cc.size() <= 6:
			for c in cc:
				perch[c] = true              # an island you can't walk to: jump-only
			continue
		# level it with the walk region it touches most
		var touch := {}
		for c in cc:
			for d in DIRS4:
				var n: Vector2i = c + d
				if main.has(n) and not ramps.has(n):
					var lv := _lv(n)
					touch[lv] = int(touch.get(lv, 0)) + 1
		var hgt := 0.0
		var most := -1
		for lv in touch:
			if int(touch[lv]) > most:
				most = int(touch[lv])
				hgt = float(lv)
		for c in cc:
			if not ramps.has(c):
				_set_level(c, hgt)
	return false


## Flat same-height regions (no ramps, no perches): [[height, {cells}], ...]
func regions() -> Array:
	var seen := {}
	var out: Array = []
	for c in own:
		if seen.has(c) or ramps.has(c) or perch.has(c) or void_cells.has(c):
			continue
		var hc := _lv(c)
		var reg := {c: true}
		seen[c] = true
		var stack: Array = [c]
		while not stack.is_empty():
			var a: Vector2i = stack.pop_back()
			for d in DIRS4:
				var b: Vector2i = a + d
				if own.has(b) and not seen.has(b) and not ramps.has(b) and not perch.has(b) and not void_cells.has(b) and absf(_lv(b) - hc) < 0.01:
					seen[b] = true
					reg[b] = true
					stack.append(b)
		out.append([hc, reg])
	return out


## Separate ways onto a region: ramp strips touching it (+1 for a mantle-able edge).
func routes_into(reg: Dictionary, hc: float, count_mantle: bool) -> int:
	var strips := {}
	var mantle := false
	for c in reg:
		for d in DIRS4:
			var n: Vector2i = c + d
			if ramps.has(n):
				strips[_strip_id(n)] = true
			elif own.has(n) and not reg.has(n) and not perch.has(n) and not void_cells.has(n):
				var hn: float = edge_h(n, -d)[0]
				var dh := absf(hc - hn)
				if dh > 0.3 and dh <= HOP_UP:
					mantle = true
	return strips.size() + (1 if mantle and count_mantle else 0)


## Ramp cells that touch share an id (one strip).
func _strip_id(c: Vector2i) -> Vector2i:
	var seen := {c: true}
	var stack: Array = [c]
	var best := c
	while not stack.is_empty():
		var a: Vector2i = stack.pop_back()
		if a.x < best.x or (a.x == best.x and a.y < best.y):
			best = a
		for d in DIRS4:
			var b: Vector2i = a + d
			if ramps.has(b) and not seen.has(b):
				seen[b] = true
				stack.append(b)
	return best


## Big raised / sunken regions get more ways on, away from the first one. Anything
## that would split the walk graph is undone.
func _add_routes(want: int, min_size: int, count_mantle: bool) -> void:
	for pass_i in 4:
		var changed := false
		for rg in regions():
			var hc: float = rg[0]
			var reg: Dictionary = rg[1]
			if absf(hc) < 0.01 or reg.size() < min_size:
				continue
			if routes_into(reg, hc, count_mantle) >= want:
				continue
			var ramp_cells: Array = []
			var others := {}
			for c in reg:
				for d in DIRS4:
					var n: Vector2i = c + d
					if ramps.has(n):
						ramp_cells.append(n)
					elif own.has(n) and not reg.has(n) and not perch.has(n) and not void_cells.has(n):
						others[n] = true
			var saved_l := levels.duplicate()
			var saved_r := ramps.duplicate()
			if _place_link(others, reg, ramp_cells, widths + [1]):
				if (walk_components()[0] as Array).size() == 1:
					changed = true
				else:
					levels = saved_l
					ramps = saved_r
		if not changed:
			break


# ---------------- archetypes ----------------

## Column Forest: open floor with scattered columns of mixed heights. Short ones are
## hop-able steps, tall ones wall-jump surfaces; a few chains of columns let you climb
## to a tall top (a reward up there).
func _column_forest() -> bool:
	kind = "column_forest"
	var wd := _wall_dist()
	var nk := _near_keep(1)
	var spots: Array = []
	for c in own:
		if int(wd[c]) >= 1 and not nk.has(c):
			spots.append(c)
	spots.shuffle()
	var cols: Array = []
	for c in spots:
		var ok := true
		for o in cols:
			if _cheb(c, o) < 4:            # 3 open cells (4.5 m) between columns
				ok = false
				break
		if ok:
			cols.append(c)
	if cols.size() < 3:
		return false
	var tall_cap := 4.5 + minf(floor_num, 6) * 0.25
	for c in cols:
		var r := rng.randf()
		var hgt := STEP
		if r >= 0.65:
			hgt = [4.5, 5.0, 5.5, 6.0][rng.randi_range(0, 3)]
		elif r >= 0.3:
			hgt = [2.5, 3.0][rng.randi_range(0, 1)]
		levels[c] = minf(hgt, tall_cap)
		perch[c] = true
	_column_chains(cols)
	return true


## A stepping column 2 cells away and 1.5 m lower (and another below that...), so a
## tall top can be reached hopping top to top.
func _column_chains(cols: Array) -> void:
	var tall: Array = []
	for c in cols:
		if _lv(c) >= 4.0:
			tall.append(c)
	tall.shuffle()
	for t in tall.slice(0, 2):
		var cur: Vector2i = t
		while _lv(cur) > HOP_UP + 0.01:
			var want := _lv(cur) - STEP
			var placed := Vector2i(-9999, -9999)
			var dirs: Array = DIRS4.duplicate()
			dirs.shuffle()
			for d in dirs:
				var n: Vector2i = cur + d * 2
				if not own.has(n) or keep.has(n) or not _flat(n) or perch.has(cur + d):
					continue
				if perch.has(n):
					if absf(_lv(n) - want) < 0.6:
						placed = n
						break
					continue
				var clear := true
				for o in perch:
					if o != cur and _cheb(n, o) < 2:
						clear = false
						break
				if clear:
					levels[n] = want
					perch[n] = true
					placed = n
					break
			if placed == Vector2i(-9999, -9999):
				break
			cur = placed


## Sunken Arena: a broad pit ringed by a walkway, several ramps / stairs down, and a
## few pillars in the pit (tops at the rim or above) to hop across on.
func _sunken_arena() -> bool:
	kind = "sunken_arena"
	var wd := _wall_dist()
	var rim := 2 if mini(rect.size.x, rect.size.y) < 14 else 3
	widths = [2]
	var nk := _near_keep(1)
	var cand := {}
	for c in own:
		if int(wd[c]) >= rim and not nk.has(c):
			cand[c] = true
	var pit := _largest_rect(cand, 4)      # rectangular: reads as built, not eroded
	if pit.size() < 16:
		return false
	var lo := Vector2i(99999, 99999)
	var hi := Vector2i(-99999, -99999)
	for c in pit:
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	if hi.x - lo.x < 3 or hi.y - lo.y < 3:
		return false
	var opts: Array = [STEP] if floor_num <= 1 else ([STEP, 2.5] if floor_num <= 3 else [2.5, 3.5])
	var depth: float = opts[rng.randi_range(0, opts.size() - 1)]
	if pit.size() < 36:
		depth = minf(depth, 2.5)       # small pits: shorter ramps
	var span := mini(hi.x - lo.x, hi.y - lo.y) + 1
	while depth > 1.5 and _ramp_len(depth) + 2 > span:
		depth -= 1.0                   # the ramp down (and its landing) must fit in the pit
	for c in pit:
		levels[c] = -depth
	var inner: Array = []
	for c in pit:
		var ok := true
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				if not pit.has(c + Vector2i(dx, dy)):
					ok = false
		if ok:
			inner.append(c)
	inner.shuffle()
	var placed: Array = []
	for c in inner:
		if placed.size() >= 3:
			break
		var clear := true
		for o in placed:
			if _cheb(c, o) < 3:
				clear = false
		if clear:
			levels[c] = ([0.0, 0.0, STEP][rng.randi_range(0, 2)]) if depth > 1.5 else STEP
			perch[c] = true
			placed.append(c)
	_pit = pit
	return true


## Split-Level Hall: the room cut into 2-3 bands along its length. Bands with a
## doorway stay at floor level; the others step up or down (1.5 m, deeper: 2.5 m).
func _split_hall() -> bool:
	kind = "split_hall"
	var along_x := rect.size.x >= rect.size.y
	var length := rect.size.x if along_x else rect.size.y
	if length < 9:
		return false
	var n := 3 if length >= 13 and rng.randf() < 0.7 else 2
	var cuts: Array = []
	var pool: Array = range(3, length - 2)
	if pool.size() < n - 1:
		return false
	pool.shuffle()
	cuts = pool.slice(0, n - 1)
	cuts.sort()
	var edges: Array = [0] + cuts + [length]
	for k in range(1, edges.size()):
		if int(edges[k]) - int(edges[k - 1]) < 3:
			return false
	var band_of := {}
	for c in own:
		var t: int = (c.x - rect.position.x) if along_x else (c.y - rect.position.y)
		var b := 0
		for cut in cuts:
			if t >= int(cut):
				b += 1
		band_of[c] = b
	var doors := {}
	for c in keep:
		doors[band_of[c]] = true
	var steps: Array = [STEP] if floor_num <= 1 else [STEP, STEP, 2.5]
	var hs: Array = []
	for b in n:
		if doors.has(b):
			hs.append(0.0)
		else:
			var prev: float = hs[hs.size() - 1] if not hs.is_empty() else 0.0
			var s: float = float(steps[rng.randi_range(0, steps.size() - 1)]) * (1.0 if rng.randf() < 0.67 else -1.0)
			hs.append(prev + s if absf(prev + s) <= 3.0 else prev - s)
	var any_raised := false
	for v in hs:
		if absf(float(v)) > 0.01:
			any_raised = true
	if not any_raised:
		return false
	for c in own:
		var v: float = hs[band_of[c]]
		if absf(v) > 0.01 and not keep.has(c):
			levels[c] = v
	return true


## Terraced Cavern: broad, uneven terraces from smoothed noise (deeper floors add a
## higher tier), specks merged away, then everything linked by ramps and stairs.
func _terraced() -> bool:
	kind = "terraced"
	var sp := 4
	var gw := rect.size.x / sp + 2
	var gh := rect.size.y / sp + 2
	var noise: Array = []
	for j in gh:
		var row: Array = []
		for i in gw:
			row.append(rng.randf())
		noise.append(row)
	var tiers: Array = [-STEP, 0.0, STEP] if floor_num <= 2 else [-STEP, 0.0, STEP, 3.0]
	var nk := _near_keep(1)
	for c in own:
		var fx := float(c.x - rect.position.x) / sp
		var fy := float(c.y - rect.position.y) / sp
		var i := int(fx)
		var j := int(fy)
		var tx := fx - i
		var ty := fy - j
		var a: float = lerpf(noise[j][i], noise[j][i + 1], tx)
		var b: float = lerpf(noise[j + 1][i], noise[j + 1][i + 1], tx)
		var v := lerpf(a, b, ty)
		var t: float = tiers[mini(tiers.size() - 1, int(v * tiers.size()))]
		if nk.has(c):
			t = 0.0
		if absf(t) > 0.01:
			levels[c] = t
	for pass_i in 3:
		for rg in regions():
			var reg: Dictionary = rg[1]
			if reg.size() >= MIN_REGION:
				continue
			var door := false
			for c in reg:
				if keep.has(c):
					door = true
			if door:
				continue
			var cnt := {}
			for c in reg:
				for d in DIRS4:
					var nb: Vector2i = c + d
					if own.has(nb) and not reg.has(nb):
						var lv := _lv(nb)
						cnt[lv] = int(cnt.get(lv, 0)) + 1
			var best := 0.0
			var most := -1
			for lv in cnt:
				if int(cnt[lv]) > most:
					most = int(cnt[lv])
					best = float(lv)
			for c in reg:
				_set_level(c, best)
	# sunken areas only where they read as a real pit: big and at least 4 cells across
	for rg in regions():
		if float(rg[0]) < -0.01:
			var reg: Dictionary = rg[1]
			var bb := _bbox(reg)
			if reg.size() < MIN_PIT or bb.size.x < 4 or bb.size.y < 4:
				for c in reg:
					levels.erase(c)
	for c in levels:
		if absf(float(levels[c])) > 0.01:
			return true
	return false


## Cell bounds of a set, as a Rect2i (size = cells across).
static func _bbox(cells: Dictionary) -> Rect2i:
	var lo := Vector2i(99999, 99999)
	var hi := Vector2i(-99999, -99999)
	for c in cells:
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	return Rect2i(lo, hi - lo + Vector2i.ONE)


## The biggest axis-aligned rectangle inside `cells`, both sides >= min_side.
static func _largest_rect(cells: Dictionary, min_side: int) -> Dictionary:
	if cells.is_empty():
		return {}
	var bb := _bbox(cells)
	var best_a := 0
	var best := Rect2i()
	for ya in range(bb.position.y, bb.end.y):
		for xa in range(bb.position.x, bb.end.x):
			if not cells.has(Vector2i(xa, ya)):
				continue
			var wmax := 0
			while cells.has(Vector2i(xa + wmax, ya)):
				wmax += 1
			var yb := ya
			while cells.has(Vector2i(xa, yb)) and wmax >= min_side:
				var w := 0
				while w < wmax and cells.has(Vector2i(xa + w, yb)):
					w += 1
				wmax = w
				var hgt := yb - ya + 1
				if wmax >= min_side and hgt >= min_side and wmax * hgt > best_a:
					best_a = wmax * hgt
					best = Rect2i(xa, ya, wmax, hgt)
				yb += 1
	var out := {}
	for j in best.size.y:
		for i in best.size.x:
			out[best.position + Vector2i(i, j)] = true
	return out


## Central Abyss: a bottomless chasm in the middle with a walkway round it, bridges
## across (on deeper floors one is broken: a jump), and islands to hop to. Falling in
## costs health and puts you back where you last stood.
func _central_abyss() -> bool:
	kind = "central_abyss"
	var wd := _wall_dist()
	var nk := _near_keep(1)
	var cand := {}
	for c in own:
		if int(wd[c]) >= 2 and not nk.has(c):
			cand[c] = true
	var pit := _largest_rect(cand, 5)
	if pit.size() < 25:
		return false
	var bb := _bbox(pit)
	var x0 := bb.position.x
	var y0 := bb.position.y
	var x1 := bb.end.x - 1
	var y1 := bb.end.y - 1
	for c in pit:
		void_cells[c] = true
		levels[c] = ABYSS
	# bridges: 2 cells wide through the middle, the long way; a cross on big pits
	var bridges: Array = []
	var wide := x1 - x0 >= y1 - y0
	var mx := (x0 + x1) / 2
	var my := (y0 + y1) / 2
	var horiz: Array = []
	var vert: Array = []
	for x in range(x0, x1 + 1):
		for y in [my, my + 1]:
			if pit.has(Vector2i(x, y)):
				horiz.append(Vector2i(x, y))
	for y in range(y0, y1 + 1):
		for x in [mx, mx + 1]:
			if pit.has(Vector2i(x, y)):
				vert.append(Vector2i(x, y))
	# a bridge only where it leaves a broad pit (3+ cells) on both sides; otherwise
	# the chasm stays one big pit in the middle and the walkway goes round it
	var span_x := x1 - x0 + 1
	var span_y := y1 - y0 + 1
	var first: Array = horiz if wide else vert
	var first_ok := (span_y if wide else span_x) >= 8
	var second_ok := (span_x if wide else span_y) >= 8
	if first_ok and rng.randf() < 0.75:
		bridges.append(first)
		if second_ok and rng.randf() < 0.5:
			bridges.append(vert if wide else horiz)
	for br in bridges:
		for c in br:
			void_cells.erase(c)
			levels.erase(c)
	# deeper floors: break the first bridge with a 1-2 cell gap to jump
	if not bridges.is_empty() and floor_num >= 2 and rng.randf() < 0.6:
		var br: Array = bridges[0]
		var along_x := br == horiz
		var mid := mx if along_x else my
		var gap := 2 if floor_num >= 4 else 1
		for c in br:
			var v: int = c.x if along_x else c.y
			if v >= mid and v < mid + gap:
				void_cells[c] = true
				levels[c] = ABYSS
	# islands: single pillars a hop from a bridge or the walkway
	var isl: Array = []
	for c in void_cells:
		var ok := true
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				if not void_cells.has(c + Vector2i(dx, dy)):
					ok = false
		if ok:
			isl.append(c)
	isl.shuffle()
	var placed: Array = []
	for c in isl:
		if placed.size() >= 3:
			break
		var clear := true
		for o in placed:
			if _cheb(c, o) < 3:
				clear = false
		if not clear:
			continue
		var near := false
		for d in DIRS4:
			for k in [2, 3]:
				var n: Vector2i = c + d * k
				if own.has(n) and not void_cells.has(n):
					near = true
		if not near:
			continue
		void_cells.erase(c)
		levels[c] = [0.0, 0.0, STEP][rng.randi_range(0, 2)]
		perch[c] = true
		placed.append(c)
	return true


func _largest(cells: Dictionary) -> Dictionary:
	var best := {}
	var seen := {}
	for c in cells:
		if seen.has(c):
			continue
		var comp := {c: true}
		seen[c] = true
		var stack: Array = [c]
		while not stack.is_empty():
			var a: Vector2i = stack.pop_back()
			for d in DIRS4:
				var b: Vector2i = a + d
				if cells.has(b) and not seen.has(b):
					seen[b] = true
					comp[b] = true
					stack.append(b)
		if comp.size() > best.size():
			best = comp
	return best


# ---------------- more archetypes ----------------

func _free(c: Vector2i, nk: Dictionary) -> bool:
	return own.has(c) and not nk.has(c) and not perch.has(c) and _flat(c)


func _block(cells: Array, hgt: float) -> void:
	for c in cells:
		levels[c] = hgt
		perch[c] = true


func _near_any(cells: Array, others: Dictionary, dist: int, skip: Array = []) -> bool:
	for q in cells:
		for o in others:
			if not skip.has(o) and _cheb(q, o) < dist:
				return true
	return false


## Long room: a run of pillars down the middle, low and high in turn (hop along the
## tops), with taller pillars staggered either side to wall-jump between.
func _pillar_gauntlet() -> bool:
	kind = "pillar_gauntlet"
	var along_x := rect.size.x >= rect.size.y
	var L := rect.size.x if along_x else rect.size.y
	var W := rect.size.y if along_x else rect.size.x
	if L < 12 or L < W * 1.15:
		return false
	var nk := _near_keep(1)
	var mid := W / 2
	var hi: Array = [3.0] if floor_num <= 2 else [3.0, 4.5]
	var run: Array = []
	for t in range(2, L - 2, 2):
		var c := _gcell(along_x, t, mid)
		if _free(c, nk):
			run.append(c)
	if run.size() < 4:
		return false
	for k in run.size():
		_block([run[k]], STEP if k % 2 == 0 else float(hi[rng.randi_range(0, hi.size() - 1)]))
	for t in range(3, L - 3, 4):
		for side in [[mid - 3, 0], [mid + 3, 2]]:
			var c := _gcell(along_x, t + int(side[1]), int(side[0]))
			var lone := true
			for d in DIRS4:
				if perch.has(c + d):
					lone = false
			if _free(c, nk) and lone:
				_block([c], [4.5, 5.0, 5.5][rng.randi_range(0, 2)])
	return true


func _gcell(along_x: bool, t: int, u: int) -> Vector2i:
	return rect.position + (Vector2i(t, u) if along_x else Vector2i(u, t))


## Irregular columns: 1x1, 2x1 and 2x2 of mixed heights, unevenly spread.
func _asym_pillars() -> bool:
	kind = "asym_pillars"
	var wd := _wall_dist()
	var nk := _near_keep(1)
	var spots: Array = []
	for c in own:
		if int(wd[c]) >= 1 and not nk.has(c):
			spots.append(c)
	spots.shuffle()
	var shapes := [[Vector2i(0, 0)], [Vector2i(0, 0), Vector2i(1, 0)], [Vector2i(0, 0), Vector2i(0, 1)],
		[Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]]
	var heights := [STEP, STEP, 3.0, 4.5, 5.5]
	var placed := 0
	var want := maxi(3, own.size() / 30)
	for c in spots:
		if placed >= want:
			break
		var shape: Array = shapes[rng.randi_range(0, shapes.size() - 1)]
		var cells: Array = []
		var ok := true
		for o in shape:
			var q: Vector2i = c + o
			if not _free(q, nk) or int(wd.get(q, 0)) < 1:
				ok = false
			cells.append(q)
		if not ok or _near_any(cells, perch, 3):
			continue
		_block(cells, heights[rng.randi_range(0, heights.size() - 1)])
		placed += 1
	return placed >= 2


## Blocks of different heights (2x2) stepping up in chains, 1 cell of air apart: hop
## from block to block up to the top one.
func _overlapping() -> bool:
	kind = "overlapping"
	var wd := _wall_dist()
	var nk := _near_keep(2)
	var all_c: Array = own.keys()
	var chains := 0
	for attempt in 30:
		if chains >= 2:
			break
		var cur: Vector2i = all_c[rng.randi_range(0, all_c.size() - 1)]
		var d: Vector2i = DIRS4[rng.randi_range(0, 3)]
		var side := Vector2i(d.y, d.x)
		var hgt := STEP
		var built: Array = []
		for step in 4:
			var cells: Array = [cur, cur + side, cur + d, cur + d + side]
			var ok := true
			for q in cells:
				if not _free(q, nk) or int(wd.get(q, 0)) < 1:
					ok = false
			if not ok or _near_any(cells, perch, 2, built):
				break
			_block(cells, hgt)
			built += cells
			hgt += STEP
			cur = cur + d * 3
		if built.size() >= 8:
			chains += 1
		else:
			for q in built:
				perch.erase(q)
				levels.erase(q)
	return chains >= 1


## Nested pits stepping down: an outer pit, a deeper one inside it (a third on deep
## floors), linked by stairs, with a pillar standing in the deepest.
func _descending_pits() -> bool:
	kind = "descending_pits"
	var wd := _wall_dist()
	var nk := _near_keep(1)
	var cand := {}
	for c in own:
		if int(wd[c]) >= 2 and not nk.has(c):
			cand[c] = true
	var outer := _largest_rect(cand, 7)
	if outer.size() < 49:
		return false
	var lvls: Array = [-STEP, -3.0]
	if floor_num >= 4:
		lvls.append(-4.0)
	var cur := outer
	var last := outer
	for k in lvls.size():
		for c in cur:
			levels[c] = lvls[k]
		last = cur
		if k == lvls.size() - 1:
			break
		var inner := {}
		for c in cur:
			var ok := true
			for dx in range(-2, 3):
				for dy in range(-2, 3):
					if not cur.has(c + Vector2i(dx, dy)):
						ok = false
			if ok:
				inner[c] = true
		inner = _largest_rect(inner, 4)
		if inner.size() < 16:
			break
		cur = inner
	var bb := _bbox(last)
	var mid := bb.position + bb.size / 2
	var lone := last.has(mid)
	for d in DIRS4:
		if not last.has(mid + d):
			lone = false
	if lone:
		_block([mid], _lv(mid) + 3.0)
	_pit = outer
	return true


## Broad raised decks (up to 6x6) with wide ramps up from several sides.
func _ramp_playground() -> bool:
	kind = "ramp_playground"
	widths = [4, 3, 2]
	var wd := _wall_dist()
	var nk := _near_keep(2)
	var cand := {}
	for c in own:
		if int(wd[c]) >= 1 and not nk.has(c):
			cand[c] = true
	var made := 0
	var hs: Array = [STEP, 3.0] if floor_num >= 2 else [STEP]
	for hgt in hs:
		var free := {}
		for c in cand:
			if not levels.has(c):
				free[c] = true
		var deck := _largest_rect(free, 4)
		if deck.size() < 16:
			break
		var bb := _bbox(deck)
		var x0 := bb.position.x + rng.randi_range(0, maxi(0, bb.size.x - 6))
		var y0 := bb.position.y + rng.randi_range(0, maxi(0, bb.size.y - 6))
		var placed: Array = []
		for c in deck:
			if c.x >= x0 and c.x < x0 + 6 and c.y >= y0 and c.y < y0 + 6:
				levels[c] = hgt
				placed.append(c)
		for c in placed:
			for dx in range(-2, 3):
				for dy in range(-2, 3):
					cand.erase(c + Vector2i(dx, dy))
		made += 1
	return made >= 1


## A chasm filling most of the room, islands (2x2 and 1x1) to hop across, and a
## walkway round the edge.
func _floating_islands() -> bool:
	if floor_num < 2:
		return false
	kind = "floating_islands"
	var wd := _wall_dist()
	var nk := _near_keep(1)
	var cand := {}
	for c in own:
		if int(wd[c]) >= 2 and not nk.has(c):
			cand[c] = true
	var pit := _largest_rect(cand, 6)
	if pit.size() < 36:
		return false
	for c in pit:
		void_cells[c] = true
		levels[c] = ABYSS
	var cells: Array = pit.keys()
	cells.shuffle()
	var isl := {}
	for c in cells:
		var big := rng.randf() < 0.6
		var blk: Array = [c, c + Vector2i(1, 0), c + Vector2i(0, 1), c + Vector2i(1, 1)] if big else [c]
		var ok := true
		for q in blk:
			if not void_cells.has(q):
				ok = false
				break
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					if not pit.has(q + Vector2i(dx, dy)):
						ok = false
		if not ok or _near_any(blk, isl, 3):
			continue
		for q in blk:
			void_cells.erase(q)
			isl[q] = true
		_block(blk, [0.0, 0.0, STEP][rng.randi_range(0, 2)])
	return isl.size() >= 4


## A chasm across the room splits it in two: one bridge you can walk (it hugs a wall;
## enemies use it) and, where there's room, a broken bridge out in the open to jump.
func _broken_bridge() -> bool:
	if floor_num < 2:
		return false
	kind = "broken_bridge"
	var along_x := rect.size.x >= rect.size.y
	var L := rect.size.x if along_x else rect.size.y
	if L < 12:
		return false
	var nk := _near_keep(2)
	var width := 4 if L < 16 else 5
	var band := L / 2 - width / 2
	var chasm := {}
	for c in own:
		var t: int = (c.x - rect.position.x) if along_x else (c.y - rect.position.y)
		if t >= band and t < band + width:
			if nk.has(c):
				return false
			chasm[c] = true
	var us := {}
	for c in chasm:
		us[(c.y - rect.position.y) if along_x else (c.x - rect.position.x)] = true
	var ul: Array = us.keys()
	ul.sort()
	if ul.size() < 8:
		return false
	for c in chasm:
		void_cells[c] = true
		levels[c] = ABYSS
	var u0: int = ul[0]
	var u1: int = ul[ul.size() - 1]
	var walk_u: int
	var broken_u: int
	if rng.randf() < 0.5:
		walk_u = u0
		broken_u = (u0 + 2 + u1 + 1) / 2 - 1
		if u1 - (broken_u + 1) < 3:
			broken_u = -999
	else:
		walk_u = u1 - 1
		broken_u = (u0 + u1 - 1) / 2 - 1
		if broken_u - u0 < 3:
			broken_u = -999
	var gap := 2 if floor_num >= 4 else 1
	var mid_t := band + width / 2
	for c in chasm:
		var u: int = (c.y - rect.position.y) if along_x else (c.x - rect.position.x)
		var t: int = (c.x - rect.position.x) if along_x else (c.y - rect.position.y)
		if (u >= walk_u and u < walk_u + 2) or (u >= broken_u and u < broken_u + 2 and not (t >= mid_t and t < mid_t + gap)):
			void_cells.erase(c)
			levels.erase(c)
	return true


## A long, narrow room: tall buttresses jut from both long walls in turn, so you can
## wall-jump from one to the next.
func _wall_run() -> bool:
	kind = "wall_run"
	var along_x := rect.size.x >= rect.size.y
	var L := rect.size.x if along_x else rect.size.y
	var W := rect.size.y if along_x else rect.size.x
	if L < 12 or W > 10 or W < 6:
		return false
	var nk := _near_keep(1)
	for t in range(2, L - 2, 3):
		for side in 2:
			var tt := t + side
			for k in W:
				var u := k if side == 0 else W - 1 - k     # first room cell from that wall
				var c := _gcell(along_x, tt, u)
				if own.has(c):
					if _free(c, nk) and rng.randf() < 0.8:
						_block([c], [4.5, 5.0, 6.0][rng.randi_range(0, 2)])
					break
	return perch.size() >= 4


## Shaped walls: here and there a block juts from the wall (a buttress), tall enough to
## wall-jump off. Never where it would cut a walkway.
func _buttresses() -> void:
	var wd := _wall_dist()
	var nk := _near_keep(1)
	var edge: Array = []
	for c in own:
		if int(wd[c]) == 0 and _free(c, nk) and not levels.has(c):
			edge.append(c)
	edge.shuffle()
	for c in edge.slice(0, maxi(2, edge.size() / 8)):
		if _near_any([c], perch, 3):
			continue
		var by_ramp := false
		for d in DIRS4:
			if ramps.has(c + d):
				by_ramp = true
		if by_ramp:
			continue
		var before := (walk_components()[0] as Array).size()
		_block([c], _lv(c) + [3.0, 4.5][rng.randi_range(0, 1)])
		if (walk_components()[0] as Array).size() != before:
			perch.erase(c)
			levels.erase(c)


## Spiral Ascent: stairs winding up three sides of a central pillar to a landing 3 m up
## (solid underneath); the pillar's top is a hop above the landing.
func _spiral() -> bool:
	kind = "spiral"
	var nk := _near_keep(1)
	var cs := 2 if mini(rect.size.x, rect.size.y) < 12 else 3     # core size
	var span := cs + 4                                            # core + a 2-wide ring
	var c0 := rect.position + (rect.size - Vector2i(span, span)) / 2
	var found := false
	var b := Vector2i.ZERO
	for ox in range(-2, 3):
		for oy in range(-2, 3):
			var bb := c0 + Vector2i(ox, oy)
			var ok := true
			for i in span:
				for j in span:
					var c := bb + Vector2i(i, j)
					if not own.has(c) or nk.has(c):
						ok = false
					for d in DIRS4:
						if not own.has(c + d):
							ok = false
			if ok:
				b = bb
				found = true
				break
		if found:
			break
	if not found:
		return false
	var top := 3.0
	var n := cs
	var corners := [_sblk(b, 0, 0, 2, 2), _sblk(b, 2 + n, 0, 2, 2), _sblk(b, 2 + n, 2 + n, 2, 2), _sblk(b, 0, 2 + n, 2, 2)]
	var sides := [[_sblk(b, 2, 0, n, 2), Vector2i(1, 0)], [_sblk(b, 2 + n, 2, 2, n), Vector2i(0, 1)],
		[_sblk(b, 2, 2 + n, n, 2), Vector2i(-1, 0)], [_sblk(b, 0, 2, 2, n), Vector2i(0, -1)]]
	var rise := top / 3.0
	var hgt := 0.0
	for k in 4:
		for c in corners[k]:
			if hgt > 0.01:
				levels[c] = hgt
		var cells: Array = sides[k][0]
		var u: Vector2i = sides[k][1]
		if k == 3:
			for c in cells:
				levels[c] = top
			break
		for c in cells:
			var t := 0
			if u.x == 1:
				t = c.x - b.x - 2
			elif u.y == 1:
				t = c.y - b.y - 2
			elif u.x == -1:
				t = b.x + 2 + n - 1 - c.x
			else:
				t = b.y + 2 + n - 1 - c.y
			levels.erase(c)
			ramps[c] = {"u": u, "lo": hgt + rise * t / n, "hi": hgt + rise * (t + 1) / n, "stairs": true}
		hgt += rise
	for c in corners[3]:
		levels[c] = top
	_block(_sblk(b, 2, 2, n, n), top + STEP)
	return true


func _sblk(b: Vector2i, i0: int, j0: int, wi: int, hj: int) -> Array:
	var out: Array = []
	for i in range(i0, i0 + wi):
		for j in range(j0, j0 + hj):
			out.append(b + Vector2i(i, j))
	return out


# ---------------- decks (phase 4: walkways with open space underneath) ----------------
# A deck is a slab DECK_H up, over floor that stays walkable (2.7 m headroom: every
# enemy fits under). Stairs (ordinary ramp cells, up to DECK_RISE per cell) climb to
# its ends. The floor graph sees stairs as dead ends hanging off the floor; the decks
# are their own layer, checked by _decks_reachable. Dropping off any open edge is
# always fine. Ranged enemies like to start up here (dungeon.gd), and melee ones can
# leap up where nothing is overhead (AbLeap).

## The room's biggest rectangle clear of doorways, as [rect, along_x, length, width].
func _deck_rect(min_side: int) -> Array:
	var free := {}
	for c in own:
		if not keep.has(c) and _flat(c) and not perch.has(c):
			free[c] = true
	var rc := _largest_rect(free, min_side)
	if rc.is_empty():
		return []
	var r := _bbox(rc)
	var along_x := r.size.x >= r.size.y
	if r.size.x == r.size.y:
		along_x = rng.randf() < 0.5
	return [r, along_x, r.size.x if along_x else r.size.y, r.size.y if along_x else r.size.x]


## Cell t along / j across a rect.
static func _rc(r: Rect2i, along_x: bool, t: int, j: int) -> Vector2i:
	return r.position + (Vector2i(t, j) if along_x else Vector2i(j, t))


func _deck_free(c: Vector2i) -> bool:
	return own.has(c) and not keep.has(c) and _flat(c) and not perch.has(c) and not decks.has(c)


func _stair_steps(top: float = DECK_H) -> int:
	return ceili(top / DECK_RISE - 0.0001)


## Stairs `width` wide from foot row t_foot (floor) rising along u (towards the deck),
## n rows. Returns false (and changes nothing) if a cell isn't free.
func _deck_stairs(r: Rect2i, along_x: bool, t_first: int, step: int, j0: int, width: int, top: float = DECK_H) -> bool:
	var n := _stair_steps(top)
	var cells: Array = []
	for k in n:
		for j in range(j0, j0 + width):
			var c := _rc(r, along_x, t_first + step * k, j)
			if not _deck_free(c):
				return false
			cells.append([c, k])
	var foot := _rc(r, along_x, t_first - step, j0)
	if not own.has(foot) or ramps.has(foot) or perch.has(foot) or void_cells.has(foot):
		return false
	var u: Vector2i = (Vector2i(step, 0) if along_x else Vector2i(0, step))
	for e in cells:
		var k: int = e[1]
		ramps[e[0]] = {"u": u, "lo": top * k / n, "hi": top * (k + 1) / n, "stairs": true}
	return true


func _put_deck(r: Rect2i, along_x: bool, t0: int, t1: int, j0: int, j1: int, top: float = DECK_H) -> bool:
	var cells: Array = []
	for t in range(t0, t1 + 1):
		for j in range(j0, j1 + 1):
			var c := _rc(r, along_x, t, j)
			if not _deck_free(c) and not decks.has(c):
				return false
			cells.append(c)
	for c in cells:
		decks[c] = top
	return true


## Support posts under the deck's outer edge, sparse (not next to stairs).
func _place_posts() -> void:
	for c in decks:
		var outer := false
		for d in DIRS4:
			if own.has(c + d) and not decks.has(c + d) and not ramps.has(c + d):
				outer = true
		if outer and (c.x + c.y) % 4 == 0 and (c.x - c.y) % 4 == 0:
			posts[c] = true          # sparse: easy to run through underneath


## Mezzanine Crossing: a walkway two cells wide along the room, DECK_H up, with
## stairs at one or both ends. Fight under it, over it, drop off it.
func _mezzanine() -> bool:
	kind = "mezzanine"
	var dr := _deck_rect(5)
	if dr.is_empty():
		return false
	var r: Rect2i = dr[0]
	var ax: bool = dr[1]
	var L: int = dr[2]
	var W: int = dr[3]
	var n := _stair_steps()
	var two := L >= 2 * (n + 1) + 3
	if not two and L < n + 1 + 4:
		return false
	var j0 := clampi((W - 2) / 2 + rng.randi_range(-1, 1), 1, W - 3)
	if not _deck_stairs(r, ax, 1, 1, j0, 2):
		_clear()
		return false
	var t1 := L - 2 - n if two else L - 1
	if two and not _deck_stairs(r, ax, L - 2, -1, j0, 2):
		_clear()
		return false
	if not _put_deck(r, ax, n + 1, t1, j0, j0 + 1):
		_clear()
		return false
	if not two:
		# carry the walkway on past the rectangle to the wall (or as far as it can go)
		var t := L
		while _deck_free(_rc(r, ax, t, j0)) and _deck_free(_rc(r, ax, t, j0 + 1)):
			decks[_rc(r, ax, t, j0)] = DECK_H
			decks[_rc(r, ax, t, j0 + 1)] = DECK_H
			t += 1
	_place_posts()
	return true


## Multi-Level Courtyard: balconies along two opposite sides, DECK_H up, joined by a
## bridge across the open courtyard; each balcony has its own stairs (at opposite ends).
func _courtyard() -> bool:
	kind = "courtyard"
	var dr := _deck_rect(8)
	if dr.is_empty():
		return false
	var r: Rect2i = dr[0]
	var ax: bool = dr[1]
	var L: int = dr[2]
	var W: int = dr[3]
	var n := _stair_steps()
	if L < 2 * n + 4 or W < 8:
		return false
	# balcony A on rows 0-1: stairs at the near end; balcony B on rows W-2..W-1: far end
	if not _deck_stairs(r, ax, 1, 1, 0, 2) or not _deck_stairs(r, ax, L - 2, -1, W - 2, 2):
		_clear()
		return false
	if not _put_deck(r, ax, n + 1, L - 1, 0, 1) or not _put_deck(r, ax, 0, L - 2 - n, W - 2, W - 1):
		_clear()
		return false
	# the bridge, somewhere both balconies reach
	var lo := n + 1
	var hi := L - 3 - n
	var tm := clampi(L / 2 - 1 + rng.randi_range(-1, 1), lo, hi)
	if not _put_deck(r, ax, tm, tm + 1, 2, W - 3):
		_clear()
		return false
	_place_posts()
	return true


## Grand Atrium (great rooms): two tiers. Balconies 3 m up along the long sides, each
## with its own stairs; above the open middle, an upper tier 6 m up (landings at both
## ends joined by a bridge down the room), reached by two long flights from the floor.
func _grand_atrium() -> bool:
	kind = "grand_atrium"
	var dr := _deck_rect(10)
	if dr.is_empty():
		return false
	var r: Rect2i = dr[0]
	var ax: bool = dr[1]
	var L: int = dr[2]
	var W: int = dr[3]
	var n1 := _stair_steps(DECK_H)
	var n2 := _stair_steps(DECK_H2)
	if L < n2 + 8 or W < 10:
		return false
	# lower tier: balcony A (rows 0-1, stairs at the near end), B (rows W-2..W-1, far end)
	if not _deck_stairs(r, ax, 1, 1, 0, 2) or not _deck_stairs(r, ax, L - 2, -1, W - 2, 2):
		_clear()
		return false
	if not _put_deck(r, ax, n1 + 1, L - 1, 0, 1) or not _put_deck(r, ax, 0, L - 2 - n1, W - 2, W - 1):
		_clear()
		return false
	# upper tier: landings across both ends, a bridge between them
	if not _put_deck(r, ax, 0, 1, 2, W - 3, DECK_H2) or not _put_deck(r, ax, L - 2, L - 1, 2, W - 3, DECK_H2):
		_clear()
		return false
	var jm := clampi(W / 2 - 1 + rng.randi_range(-1, 1), 4, W - 6)
	if not _put_deck(r, ax, 2, L - 3, jm, jm + 1, DECK_H2):
		_clear()
		return false
	# two long flights up to it from the floor, one to each landing
	if not _deck_stairs(r, ax, L - 2 - n2, 1, 2, 2, DECK_H2) or not _deck_stairs(r, ax, 1 + n2, -1, W - 4, 2, DECK_H2):
		_clear()
		return false
	_place_posts()
	return true


# ---------------- raised doorways (rooms at different heights) ----------------

## A corridor arriving dh above this room's floor: its doorway cells (`cells`, the keep
## cells in front of that door) become a landing at dh. With stairs down into the
## room if they fit (and jump_only is false); otherwise a chain of 1.5 m step blocks
## to mantle up. False if neither fits (the caller makes the corridor climb instead).
func add_landing(cells: Array, dh: float, jump_only: bool) -> bool:
	for c: Vector2i in cells:
		if not own.has(c) or ramps.has(c) or perch.has(c) or void_cells.has(c) or absf(_lv(c)) > 0.01:
			return false
	var saved_levels := levels.duplicate()
	for c: Vector2i in cells:
		levels[c] = dh
	var land := {}
	for c in cells:
		land[c] = true
	var floor_cells := {}
	for c: Vector2i in own:
		if not land.has(c) and _flat(c) and not perch.has(c) and absf(_lv(c)) < 0.01:
			floor_cells[c] = true
	if not jump_only and _place_link(land, floor_cells, [], [2, 1]):
		return true
	if dh <= HOP_UP:
		return true                     # a mantle up: no help needed
	# step blocks: STEP apart, leading away from the landing's front
	for c: Vector2i in cells:
		for d: Vector2i in DIRS4:
			if not floor_cells.has(c + d):
				continue
			var chain: Array = []
			var k := 1
			var ok := true
			while dh - STEP * k > 0.01:
				var q: Vector2i = c + d * k
				if not floor_cells.has(q) or keep.has(q):
					ok = false
					break
				chain.append([q, dh - STEP * k])
				k += 1
			if ok and floor_cells.has(c + d * k):
				for e in chain:
					levels[e[0]] = e[1]
					perch[e[0]] = true
				return true
	levels = saved_levels
	return false


## A pillar standing beside the highest deck, 1.5 m above it: mantle up from the deck for
## the room's high cache. Vector2i(-9999, -9999) if nowhere fits.
func _crows_nest() -> Vector2i:
	var top := 0.0
	for c in decks:
		top = maxf(top, float(decks[c]))
	var cands: Array = []
	var nk := _near_keep(1)
	for c: Vector2i in decks:
		if absf(float(decks[c]) - top) > 0.01:
			continue
		for d: Vector2i in DIRS4:
			var n: Vector2i = c + d
			if _deck_free(n) and absf(h(n)) < 0.01 and not nk.has(n):
				cands.append(n)
	if cands.is_empty():
		return Vector2i(-9999, -9999)
	var nest: Vector2i = cands[rng.randi_range(0, cands.size() - 1)]
	levels[nest] = top + STEP
	perch[nest] = true
	return nest


## Every deck cell connects (across decks) to the top of a stair.
func _decks_reachable() -> bool:
	if decks.is_empty():
		return false
	var seen := {}
	var stack: Array = []
	for c in ramps:
		var rp: Dictionary = ramps[c]
		var top: Vector2i = c + (rp.u as Vector2i)
		if decks.has(top) and absf(float(rp.hi) - float(decks[top])) < 0.01 and not seen.has(top):
			seen[top] = true
			stack.append(top)
	while not stack.is_empty():
		var a: Vector2i = stack.pop_back()
		for d in DIRS4:
			var b: Vector2i = a + d
			if decks.has(b) and not seen.has(b) and absf(float(decks[b]) - float(decks[a])) < 0.01:
				seen[b] = true
				stack.append(b)
	return seen.size() == decks.size()


## Low rails on some open deck edges: each straight run gets one or nothing
## (RAIL_CHANCE), so some edges are safe and some you can just step off.
func _place_rails() -> void:
	var runs := {}
	for c: Vector2i in decks:
		for d: Vector2i in DIRS4:
			var nb: Vector2i = c + d
			if not own.has(nb) or (decks.has(nb) and absf(float(decks[nb]) - float(decks[c])) < 0.01):
				continue            # a wall, or more deck at this height
			if ramps.has(nb) and (ramps[nb].u as Vector2i) == -d:
				continue            # the top of its stairs
			var line := c.y if d.y != 0 else c.x
			var key := Vector3i(d.x, d.y, line)
			if not runs.has(key):
				runs[key] = rng.randf() < RAIL_CHANCE
			if runs[key]:
				rails[Vector4i(c.x, c.y, d.x, d.y)] = true


# ---------------- Vertical Shaft ----------------
# A tall, narrow room you enter at the bottom and leave from a doorway high on the wall
# (18-30 m up). The way up is a spiral of floating platforms round the walls, one cell
# of air between each and SHAFT_RISE_MAX at most above the last: a chain of hops you
# can climb with the base kit (and drop back down). Platforms near the floor keep clear
# of the floor doorways; the last one is the high doorway's landing.

const SHAFT_RISE_MAX := 1.4    # one hop up (base kit: 1.6 with a mantle)
const SHAFT_CLEAR := 4.5       # a platform over the way in must be at least this high
const PLAT_THICK := 0.45
var plats: Array = []          # [{"cells": [Vector2i], "top": float}] floating platforms (stack freely)
var _shaft_ledge: Array = []   # corner cells that join the way-in ledge

## doors: [{"cells": the keep strip in front of a door (mouth first), "dh": its height}]:
## one floor doorway (the way in) and one high one (the way out). The bottom is a
## bottomless abyss: only a ledge at the way in, so you can't just drop down past the
## platforms (falling voids you out back onto the last one you stood on).
func build_shaft(doors: Array) -> bool:
	kind = "vertical_shaft"
	if doors.size() != 2:
		return false
	var top: Dictionary = doors[0] if float(doors[0].dh) > float(doors[1].dh) else doors[1]
	var entry: Dictionary = doors[1] if top == doors[0] else doors[0]
	if float(top.dh) < 3.0 or float(entry.dh) > 0.01:
		return false
	var slots := _ring_slots()
	var n := slots.size()
	if n < 10:
		return false
	var t := _slot_of(slots, top.cells[0])
	var b := _slot_of(slots, entry.cells[0])
	if t < 0 or b < 0 or t == b:
		return false
	var top_h := float(top.dh)
	var best: Array = []
	var best_dir := 0
	for dir in [1, -1]:
		var plan := _shaft_plats(slots, b, t, dir, top_h)
		if not plan.is_empty() and (best.is_empty() or plan.size() < best.size()):
			best = plan
			best_dir = dir
	if best.is_empty():
		return false
	plats = _shaft_plats(slots, b, t, best_dir, top_h)     # again, so its ledge corners are the ones kept
	for c: Vector2i in top.cells:
		if not (plats.back().cells as Array).has(c):
			(plats.back().cells as Array).append(c)
	# the abyss: everything but the ledge at the way in (its strip, a cell wider each side,
	# and the ring slot it opens onto)
	var ledge := {}
	for c: Vector2i in entry.cells:
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				if own.has(c + Vector2i(dx, dy)):
					ledge[c + Vector2i(dx, dy)] = true
	for c: Vector2i in slots[b].cells:
		ledge[c] = true
	for c: Vector2i in _shaft_ledge:
		ledge[c] = true
	for c: Vector2i in own:
		if not ledge.has(c):
			void_cells[c] = true
			levels[c] = ABYSS
	fog = void_cells.duplicate()
	return true


func _slot_of(slots: Array, c: Vector2i) -> int:
	for k in slots.size():
		if (slots[k].cells as Array).has(c):
			return k
	return -1


## Platforms from the way in (slot b, the ledge) round the ring (direction dir) to the
## way out (slot t), going round extra times if needed so no hop is higher than
## SHAFT_RISE_MAX: each platform a little higher than the last with one slot of air
## between (a corner is never the gap: too wide to hop). The last is the high landing.
func _shaft_plats(slots: Array, b: int, t: int, dir: int, top_h: float) -> Array:
	var n := slots.size()
	var dist := posmod((t - b) * dir, n)
	for laps in 4:
		var total := dist + laps * n
		var m := maxi(ceili(top_h / SHAFT_RISE_MAX - 0.0001), ceili(total / 4.5))
		if float(total) / m < 2.0:
			continue
		var rise := top_h / m
		var out: Array = []
		var extra_ledge: Array = []
		var cur := 0
		var ok := true
		for j in range(1, m + 1):
			var g := cur + 1
			while slots[posmod(b + dir * g, n)].u == Vector2i.ZERO and g < total:
				# a corner joins what you're standing on (the ledge, or the last platform)
				var cc: Array = slots[posmod(b + dir * g, n)].cells
				if out.is_empty():
					extra_ledge.append_array(cc)
				else:
					(out.back().cells as Array).append_array(cc)
				g += 1
			var e := total if j == m else maxi(g + 1, roundi(float(j) * total / m))
			if e > total or (j < m and e >= total):
				ok = false
				break
			var cells: Array = []
			for q in range(g + 1, e + 1):
				cells.append_array(slots[posmod(b + dir * q, n)].cells)
			var h := rise * j
			# low platforms keep clear of the way in
			if h < SHAFT_CLEAR:
				for q in range(g + 1, e + 1):
					if absi(posmod(b + dir * q, n) - b) <= 1:
						ok = false
			out.append({"cells": cells, "top": h})
			cur = e
		if ok and cur == total:
			_shaft_ledge = extra_ledge
			return out
	return []


## The two-cell band round the room's walls, in order round the room: straight slots
## (two cells across the band, "u" = the way round) and 2x2 corner slots (u = 0).
func _ring_slots() -> Array:
	var r := rect
	var x0 := r.position.x
	var y0 := r.position.y
	var x1 := r.end.x - 1
	var y1 := r.end.y - 1
	var out: Array = []
	var add_slot := func(cells: Array, u: Vector2i) -> void:
		var have: Array = []
		for c in cells:
			if own.has(c):
				have.append(c)          # (a rectangle's corner cell is shaved off)
		if have.size() >= 2:
			out.append({"cells": have, "u": u})
	for x in range(x0 + 2, x1 - 1):
		add_slot.call([Vector2i(x, y0), Vector2i(x, y0 + 1)], Vector2i(1, 0))
	add_slot.call([Vector2i(x1 - 1, y0), Vector2i(x1, y0), Vector2i(x1 - 1, y0 + 1), Vector2i(x1, y0 + 1)], Vector2i.ZERO)
	for y in range(y0 + 2, y1 - 1):
		add_slot.call([Vector2i(x1, y), Vector2i(x1 - 1, y)], Vector2i(0, 1))
	add_slot.call([Vector2i(x1 - 1, y1 - 1), Vector2i(x1, y1 - 1), Vector2i(x1 - 1, y1), Vector2i(x1, y1)], Vector2i.ZERO)
	for x in range(x1 - 2, x0 + 1, -1):
		add_slot.call([Vector2i(x, y1), Vector2i(x, y1 - 1)], Vector2i(-1, 0))
	add_slot.call([Vector2i(x0, y1 - 1), Vector2i(x0 + 1, y1 - 1), Vector2i(x0, y1), Vector2i(x0 + 1, y1)], Vector2i.ZERO)
	for y in range(y1 - 2, y0 + 1, -1):
		add_slot.call([Vector2i(x0, y), Vector2i(x0 + 1, y)], Vector2i(0, -1))
	add_slot.call([Vector2i(x0, y0), Vector2i(x0 + 1, y0), Vector2i(x0, y0 + 1), Vector2i(x0 + 1, y0 + 1)], Vector2i.ZERO)
	return out
