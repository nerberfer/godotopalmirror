class_name RuinRigging
extends RefCounted
## What rooms offer the grappling hook (Drayton, Dec 31 2026: "rooms that ask for it", with more enemies on ledges and across gaps
## and more to swing from).
##   bowls   every hanging fire bowl holds a hook, wherever you hit it (BOWL_GRIP); great and chasm halls, whose vaults are out of
##           reach, get more of them, low over the fight and over the drop. Their fire is a picture only: no light to pay for.
##   stands  a block of stone in the fight, or a lone pier in a chasm beside its bridge, with an enemy that can't walk on top
##           (Dungeon._roost). Everyone can get up there: a block takes a jump and a mantle, a pier a running jump off the bridge.
## Its own random numbers, so floors keep the layout they had.

const BOWL_GRIP := 1.0           # m round a bowl the hook catches it
const HANG := 8.6                # m over the lower floor the extra bowls hang
const APART := 5.0               # m from any other bowl or platform
const BLOCK := 3.4               # m wide, a block to stand on
const BLOCK_UP := 2.4
const BLOCK_ROOM := 1.4          # m kept free round it, so enemies get by
const BLOCK_CHANCE := {"great": 0.8, "cavern": 0.6, "chasm": 0.6}
const PIER := 3.8
const PIER_OUT := 6.6            # m off the bridge's middle: 3.1 m of air from its rail
const PIER_CHANCE := 0.75


static func room(b: RuinBuilder, s: Dictionary) -> void:
	if not b.heights:
		return
	var r := RandomNumberGenerator.new()
	r.seed = hash([b.g.rng.seed, b._group, "rigging"])
	if String(s.kind) in ["great", "chasm"]:
		_bowls(b, s, r)
	if b.mine:
		return                                         # (nobody rooted lives down there)
	if s.kind == "chasm" and not b.g.walkable and r.randf() < PIER_CHANCE:
		_pier(b, s, r)
	if r.randf() < float(BLOCK_CHANCE.get(String(s.kind), 0.0)):
		_block_in(b, s, r)


static func _dirs(s: Dictionary) -> Array:
	var ax := Vector3.RIGHT.rotated(Vector3.UP, -float(s.angle))
	return [ax, ax.cross(Vector3.UP)]


static func _bowls(b: RuinBuilder, s: Dictionary, r: RandomNumberGenerator) -> void:
	var c: Vector3 = s.center
	var ax: Vector3 = _dirs(s)[0]
	var ac: Vector3 = _dirs(s)[1]
	var spring := float(s.height) * 0.62
	var L: float = s.length
	var W: float = s.width
	var spots := []
	if s.kind == "chasm":
		var gh := float(s.gap) * 0.5
		spots = [[-gh * 0.62, 5.6], [gh * 0.62, 5.6], [-gh * 0.62, -5.6], [gh * 0.62, -5.6], [-gh - 6.0, 0.0], [gh + 6.0, 0.0]]
	else:
		for u: float in [-0.34, -0.06, 0.2]:
			for v: float in [-0.2, 0.2]:
				spots.append([L * u, W * v])
	var taken: Array = s.get("platforms", []).duplicate()
	for f in b.braziers:
		if f[2] == b._group:
			taken.append(f[0])
	for q: Array in spots:
		var p: Vector3 = c + ax * (float(q[0]) + r.randf_range(-0.8, 0.8)) + ac * float(q[1])
		if taken.any(func(t: Vector3) -> bool: return Vector2(t.x - p.x, t.z - p.z).length() < APART) or RuinHeights.under_hole(b, p):
			continue
		var roof := spring + RuinHeights.hall_y(W, float(q[1]))
		var drop := roof - HANG - r.randf_range(0.0, 1.0)
		if drop < 2.0:
			continue
		taken.append(p)
		RuinHeights.hang(b, p + Vector3.UP * roof, drop, "bowl")
		var y := p.y + roof - ceilf(drop)
		var fire := Sprite3D.new()
		fire.texture = RuinBuilder.FLAME_TEX
		fire.modulate = b.theme.flame
		fire.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		fire.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		fire.pixel_size = 0.03
		fire.shaded = false
		b.props.add_child(fire)
		fire.global_position = Vector3(p.x, y - 0.75, p.z)
		b.details.get_or_add(b._group, []).append(fire)
		grip(b, Vector3(p.x, y - 0.9, p.z))


## Something the hook catches and nothing else touches (its layer: 32, as the vaults' rings).
static func grip(b: RuinBuilder, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 32
	body.collision_mask = 0
	body.add_to_group("SwingBowl")
	var ball := SphereShape3D.new()
	ball.radius = BOWL_GRIP
	var cs := CollisionShape3D.new()
	cs.shape = ball
	body.add_child(cs)
	b.props.add_child(body)
	body.global_position = at


## A lone pier standing in the drop beside a whole part of the bridge, on the side without platforms.
static func _pier(b: RuinBuilder, s: Dictionary, r: RandomNumberGenerator) -> void:
	var c: Vector3 = s.center
	var ax: Vector3 = _dirs(s)[0]
	var ac: Vector3 = _dirs(s)[1]
	var hung: Array = s.get("platforms", [])
	var ledges: Dictionary = s.get("chasm_ledges", {})
	var side := 1.0 if r.randf() < 0.5 else -1.0
	if not hung.is_empty():
		side = -signf((hung[0] - c).dot(ac))
	elif ledges.has(side):
		side = -side
	if ledges.has(side):
		return
	var u := r.randf_range(-3.5, 3.5)
	if s.broken:                                       # (beside the span at either bank, which is always whole)
		u = (float(s.gap) * 0.5 - r.randf_range(4.5, 5.5)) * (1.0 if u > 0.0 else -1.0)
	var at: Vector3 = c + ax * u + ac * side * PIER_OUT
	_stack(b, at + Vector3.DOWN * 28.0, 28.4, PIER, float(s.angle), r)
	_roost(b, at + Vector3.UP * 0.4)


static func _block_in(b: RuinBuilder, s: Dictionary, r: RandomNumberGenerator) -> void:
	var c: Vector3 = s.center
	var ax: Vector3 = _dirs(s)[0]
	var ac: Vector3 = _dirs(s)[1]
	var half := Vector2(float(s.get("length", float(s.radius) * 2.0)), float(s.get("width", float(s.radius) * 2.0))) * 0.5
	for k in 80:
		var u := r.randf_range(-half.x, half.x)
		var v := r.randf_range(-half.y, half.y)
		if s.kind == "chasm" and absf(u) < float(s.gap) * 0.5 + BLOCK * 0.7 + BLOCK_ROOM:
			continue
		if s.kind == "great" and u > half.x - float(s.tier_depth) - BLOCK * 0.7 - 5.0:       # (the lower floor, clear of the stairs' foot)
			continue
		var p := c + ax * u + ac * v
		if not b._spot(p, BLOCK * 0.71 + BLOCK_ROOM):
			continue
		_stack(b, p, BLOCK_UP, BLOCK, float(s.angle) + r.randf_range(-0.2, 0.2), r)
		b._claim(p, BLOCK * 0.71 + 0.6)
		b.nospawn.append([Vector2(p.x, p.z), BLOCK * 0.71 + 0.8])
		_roost(b, p + Vector3.UP * BLOCK_UP)
		return


static func _roost(b: RuinBuilder, top: Vector3) -> void:
	b.roosts.get_or_add(b._group, []).append(top)


## Courses of big blocks from `foot`, `up` high, under a wider slab.
static func _stack(b: RuinBuilder, foot: Vector3, up: float, wide: float, yaw: float, r: RandomNumberGenerator) -> void:
	var st := b._s("mass")
	var end := up - 0.36
	var y := 0.0
	var k := 0
	while y < end - 0.05:
		var h := minf(r.randf_range(0.75, 1.1), end - y)
		if end - y - h < 0.4:
			h = end - y
		var turn := Basis(Vector3.UP, -yaw + r.randf_range(-0.02, 0.02) + (PI * 0.5 if k % 2 else 0.0))
		for sd: float in [-1.0, 1.0]:                    # two long stones a course, each laid across the one below
			var w := wide * 0.5 - 0.16
			RuinBlocks.block(st, Transform3D(turn, foot + turn.x * sd * w * 0.5 + Vector3.UP * (y + h * 0.5)), Vector3(w - 0.015, h - 0.012, wide - 0.3 - r.randf_range(0.0, 0.08)))
		y += h
		k += 1
	var top := Basis(Vector3.UP, -yaw)
	RuinBlocks.block(st, Transform3D(top, foot + Vector3.UP * (end + 0.18)), Vector3(wide, 0.36, wide))
	var box := BoxShape3D.new()
	box.size = Vector3(wide, up, wide)
	b._bodies.append([box, Transform3D(top, foot + Vector3.UP * up * 0.5), "stand"])
