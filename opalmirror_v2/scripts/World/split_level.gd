extends RefCounted
class_name SplitLevel
## Split-level rooms: one end of a room becomes a raised mezzanine or a sunken pit
## (1.5, 2.5 or 3.5 m up or down), joined to the main floor by ramps (usually one
## spanning the whole ledge; ~30 degrees, so deeper levels get longer ramps). Doorways and
## the cells in front of them stay on the main floor (corridors are at y = 0); a
## doorway inside the band gets a floor-level channel through it.
## 1.5 m ledges are mantle-able; higher ones are wall-jump territory.
##
## Output (per room): levels {cell: floor y} for raised / sunken cells, and
## ramps {cell: {"u": Vector2i uphill, "lo": y at the low edge, "hi": y at the high edge}}.

const LEVEL_STEP := 1.5
## How far up / down a band goes, and how often (deeper ones fall back to shallower
## if the room is too short for their longer ramps).
const STEPS := [[1.5, 0.55], [2.5, 0.25], [3.5, 0.2]]
const RAMP_RISE := 0.85        # max rise per 1.5 m cell (~30 degrees): ramp length = ceil(step / this)
const FULL_RAMP_CHANCE := 0.7  # the ramp spans the whole ledge; otherwise 1-2 ramps, 2-3 cells wide
var max_level := 0.0           # highest raised floor (the room's ceiling must clear it)

var levels: Dictionary = {}
var ramps: Dictionary = {}


## Picks a layout for room i (may leave it flat). Returns true if anything changed.
func plan(gen: DungeonGenerator, i: int, rng: RandomNumberGenerator) -> bool:
	levels.clear()
	ramps.clear()
	var own: Dictionary = gen.room_cells[i]
	var b: Rect2i = gen.rooms[i]
	var keep := _keep_flat(gen, own)
	max_level = 0.0
	var roll := rng.randf()
	var kinds: Array = []
	if roll < 0.35:
		return false
	elif roll < 0.7:
		kinds = [1.0]
	elif roll < 0.85:
		kinds = [-1.0]
	else:
		kinds = [1.0, -1.0]          # mezzanine at one end, pit at the other
	# the four ends of the room, shuffled
	var ends: Array = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	ends.shuffle()
	var used := Vector2i.ZERO
	for k in kinds:
		# the second band (if any) goes at the opposite end from the first
		var options: Array = ends if used == Vector2i.ZERO else [-used]
		var step := _pick_step(rng)
		var placed := false
		while not placed and step > 0.0:
			for e in options:
				if _try_band(own, b, keep, e, float(k) * step, rng):
					used = e
					placed = true
					if k > 0.0:
						max_level = maxf(max_level, step)
					break
			step = _smaller(step)
	return not levels.is_empty()


func _pick_step(rng: RandomNumberGenerator) -> float:
	var r := rng.randf()
	for st in STEPS:
		r -= float(st[1])
		if r <= 0.0:
			return float(st[0])
	return LEVEL_STEP


func _smaller(step: float) -> float:
	var out := 0.0
	for st in STEPS:
		if float(st[0]) < step - 0.01:
			out = maxf(out, float(st[0]))
	return out


## Doorway cells and the cell just inside each: must stay at floor level.
func _keep_flat(gen: DungeonGenerator, own: Dictionary) -> Dictionary:
	var keep := {}
	for c in own:
		for d in DungeonGenerator.DIRS4:
			var n: Vector2i = c + d
			if gen.cells.has(n) and not own.has(n):
				keep[c] = true
				keep[c - d] = true
				keep[c - d * 2] = true
	return keep


## A band along the end of the room that `into` points at (e.g. (1,0) = the +x end).
func _try_band(own: Dictionary, b: Rect2i, keep: Dictionary, into: Vector2i, y: float, rng: RandomNumberGenerator) -> bool:
	var length := b.size.x if into.x != 0 else b.size.y
	var ramp_len := ceili(absf(y) / RAMP_RISE)
	if length < ramp_len + 6:
		return false
	# at least 2 flat cells past the top / bottom of the ramp
	var depth := clampi(roundi(length * rng.randf_range(0.3, 0.45)), ramp_len + 2, length - 3)
	var band := {}
	for c in own:
		if levels.has(c):
			continue
		var t: int
		if into.x > 0: t = b.end.x - 1 - c.x
		elif into.x < 0: t = c.x - b.position.x
		elif into.y > 0: t = b.end.y - 1 - c.y
		else: t = c.y - b.position.y
		if t < depth:
			band[c] = true
	# a doorway inside the band: carve a floor-level channel from it to the main floor
	var carved := {}
	for c in band:
		if keep.has(c):
			var q: Vector2i = c
			while band.has(q):
				carved[q] = true
				q -= into
	if carved.size() > band.size() * 0.4:
		return false
	for c in carved:
		band.erase(c)
	if band.size() < 6:
		return false
	# ramps start at band cells that border the main floor, and run ramp_len cells into the band
	var starts: Array = []
	for c in band:
		var outside: Vector2i = c - into
		if own.has(outside) and not band.has(outside) and not levels.has(outside):
			var ok := true
			for k in ramp_len:
				var rc: Vector2i = c + into * k
				if not band.has(rc):
					ok = false
			if ok:
				starts.append(c)
	if starts.is_empty():
		return false
	var chosen: Array = []
	if rng.randf() < FULL_RAMP_CHANCE:
		chosen = starts.duplicate()               # one ramp the whole width of the ledge
	else:
		# 1-2 wide ramps (2-3 cells), grown sideways from a random start
		starts.shuffle()
		var side := Vector2i(into.y, into.x)
		var n_ramps := 1 if starts.size() < 7 else 2
		for c in starts:
			if n_ramps <= 0:
				break
			var clash := false
			for o in chosen:
				if absf(Vector2(o - c).dot(Vector2(side))) < 4.0:   # keep ramps apart
					clash = true
			if clash:
				continue
			var width := rng.randi_range(2, 3)
			var strip: Array = [c]
			for k in range(1, width):
				for cand in [c + side * k, c - side * k]:
					if strip.size() < width and starts.has(cand) and not strip.has(cand):
						strip.append(cand)
			chosen.append_array(strip)
			n_ramps -= 1
	for c in band:
		levels[c] = y
	for c in chosen:
		for k in ramp_len:
			var rc: Vector2i = c + into * k
			var a := y * float(k) / ramp_len           # height at the edge nearer the main floor
			var z := y * float(k + 1) / ramp_len       # ...and at the far edge
			levels.erase(rc)
			if y > 0.0:
				ramps[rc] = {"u": into, "lo": a, "hi": z}
			else:
				ramps[rc] = {"u": -into, "lo": z, "hi": a}
	return true


## Floor height at a world point inside cell c (centre p), for a room's layout.
static func height_at(levels: Dictionary, ramps: Dictionary, c: Vector2i, p: Vector3, q: Vector3, s: float) -> float:
	if ramps.has(c):
		var r: Dictionary = ramps[c]
		var u := Vector3(r.u.x, 0.0, r.u.y)
		var mid: float = (float(r.lo) + float(r.hi)) * 0.5
		return mid + (float(r.hi) - float(r.lo)) * u.dot(q - p) / s
	return float(levels.get(c, 0.0))
