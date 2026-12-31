class_name HookOnly
extends RefCounted
## Attacks only the grappling hook gets you out of (Drayton, Dec 31 2026: "we need more attacks that can only be dodged with the
## grappling hook"): the Burrower's sinkhole, the Spore Puffer's spore flood, the Geodeback's quake. No run, dash, jump or slide
## clears them, so they come only when the hook can: you have one, it is back in time, and there is something to hook. One
## at a time, far apart, and nothing marks where to hook (Drayton: "i don't want indicators of where to grapple").

const APART := 14.0              # s between two of them, whoever they are from
const SPARE := 0.7               # s you have the hook ready for before it reaches you, at least
const RAYS := 16
const COLUMN := 2.5              # m further you see on both sides of something you can swing round
static var _last := -99.0


## `lead`: s until it reaches you. `swing`: it covers the floor, so you need something to hang from or go round.
static func fair(e: Enemy, lead: float, swing: bool) -> bool:
	var p := e.player
	if e.boss or p == null or not Game.stats.grapple or absf(Enemy._clock() - _last) < APART:
		return false
	if p.hook_charges < 1 and float(Game.stats.hook_cd) - p._hook_reload > lead - SPARE:
		return false
	return _hold(p, swing)


static func begin() -> void:
	_last = Enemy._clock()


static func _hold(p: Player, swing: bool) -> bool:
	var most := float(Game.stats.hook_range) * 0.9
	var eye: Vector3 = p.camera.global_position
	var space := p.get_world_3d().direct_space_state
	var out := func(dir: Vector3) -> float:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + dir * most, 1))
		return 999.0 if hit.is_empty() else eye.distance_to(hit.position)
	for i in 5:                                      # a roof
		var a := TAU * i / 4.0
		var d: float = out.call(Vector3.UP if i == 4 else Vector3(cos(a) * 0.55, 1.0, sin(a) * 0.55).normalized())
		if d < 900.0 and d > 2.5:
			return true
	var far := []
	for i in RAYS:
		var a := TAU * i / RAYS
		far.append(out.call(Vector3(cos(a), 0.0, sin(a))))
		if not swing and far[i] < 900.0 and far[i] > SinkHole.REACH:
			return true                              # anything outside the hole will do
	for i in RAYS:
		var d: float = far[i]
		if d < 900.0 and d > 2.0 and far[i - 1] > d + COLUMN and far[(i + 1) % RAYS] > d + COLUMN:
			return true
	return false


## The floor under you, or null.
static func floor_under(p: Player) -> Variant:
	var from := p.global_position
	var hit := p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 5.0, 1))
	return null if hit.is_empty() else hit.position
