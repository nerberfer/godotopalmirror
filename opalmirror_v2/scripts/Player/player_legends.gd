class_name PlayerLegends
extends RefCounted
## The player's side of the legendary properties (ItemDB.LEGENDARY_PROPS) that aren't combo hits:
## the blood shield (filled by Siphon ticks, EnemyStatus; Crimson Edge reads it), ground trails (Ember Wake, Toxic Wake,
## Glacial Run; GroundZone), Cinder Step and Frostglide. MeleeCombo handles the hit-based ones.
## Never on taking a hit, never poise or holds.

const BLOOD_CAP := 0.25          # of max health
const BLOOD_FADE := 0.04         # of max health a second, after BLOOD_IDLE without healing
const BLOOD_IDLE := 3.0
const CRIMSON_MAX := 0.3
const CINDER_MULT := 1.5
const CINDER_TIME := 3.0
const CINDER_CD := 1.0
const CINDER_REACH := 1.4

var p: Player
var blood := 0.0
var _blood_idle := 0.0
var _trails: Array = []          # being laid: {"kind", "left", "t", "max_t", "life", "from", "power", "sliding"}
var _cinder := {}                # enemy id -> cooldown left
var _was_sliding := false


func _init(owner: Player) -> void:
	p = owner


# ---------------- blood shield ----------------

func blood_cap() -> float:
	return float(Game.stats.max_health) * ((1.0 if Game.perk("blood_pact") else BLOOD_CAP) + float(Game.stats.get("blood_cap", 0.0)))

func add_blood(n: float) -> void:
	if n <= 0.0:
		return
	var was := blood
	blood = minf(blood + n, blood_cap())
	_blood_idle = 0.0
	if blood > was + 0.5 and was <= 0.0:
		_spark(Color(0.9, 0.2, 0.3), 10)
	_hud()

## Small and out in front of your hands: at your own eyes the sparks drew red wedges over the whole screen.
func _spark(col: Color, n: int) -> void:
	FX.burst(p.get_parent(), p.global_position + p.fwd_point(1.1) + Vector3.DOWN * 0.25, col, n, 1.6, 0.05)

## Soaks what it can of an incoming hit; returns what gets through. Like Ward, a soaked hit isn't
## health lost, so the opal chest stays (Drayton).
func soak(dmg: float) -> float:
	if blood <= 0.0:
		return dmg
	var s := minf(blood, dmg)
	blood -= s
	_spark(Color(0.85, 0.15, 0.25), 8)
	_hud()
	if blood <= 0.0 and Game.perk("bursting_heart"):
		p.skill_fx.bursting_heart()
	return dmg - s

## Crimson Edge: up to +30% while the shield is up, by how full it is.
func crimson_mult() -> float:
	if not Game.has_prop("crimson_edge") or blood <= 0.0:
		return 1.0
	return 1.0 + CRIMSON_MAX * clampf(blood / maxf(blood_cap(), 1.0), 0.0, 1.0)

func _hud() -> void:
	p.get_tree().call_group("HUD", "set_blood", blood, blood_cap())


# ---------------- trails ----------------

## Start laying a GroundZone strip behind you: up to `length` m within `max_t` s; `sliding`: it ends with
## the slide. Different kinds can be laid at once (Ash Walker with Toxic Wake); the same kind starts over.
func start_trail(kind: String, length: float, life: float, max_t: float, power: float = 1.0, sliding: bool = false) -> void:
	_trails = _trails.filter(func(t): return t.kind != kind)
	_trails.append({"kind": kind, "left": length, "t": 0.0, "max_t": max_t, "life": life, "from": p.global_position,
			"power": power, "sliding": sliding})

func _trail_tick(delta: float) -> void:
	for t: Dictionary in _trails.duplicate():
		t.t += delta
		var pos := p.global_position
		var from: Vector3 = t.from
		var flat := Vector2(pos.x - from.x, pos.z - from.z)
		var ending: bool = t.t >= t.max_t or (t.sliding and not p._sliding)
		if flat.length() >= 1.0 or (ending and flat.length() > 0.2):
			var d := minf(flat.length(), t.left)
			var to := from + Vector3(flat.x, 0.0, flat.y).normalized() * d
			to.y = pos.y
			GroundZone.spawn(p.get_parent(), t.kind, from, to, t.life, 1.6 if t.kind == "frost" else 1.4, t.power)
			t.left -= d
			t.from = pos
		if ending or t.left <= 0.05:
			_trails.erase(t)


# ---------------- every frame ----------------

func tick(delta: float) -> void:
	if blood > 0.0:
		_blood_idle += delta
		if _blood_idle > BLOOD_IDLE:
			blood = maxf(blood - BLOOD_FADE * (0.5 if Game.perk("clotting") else 1.0) * float(Game.stats.max_health) * delta, 0.0)
			_hud()
	_trail_tick(delta)
	var sliding: bool = p._sliding
	if sliding and not _was_sliding and Game.has_prop("toxic_wake"):
		start_trail("toxic", 4.0, 3.0, 2.0, 1.0, true)
	_was_sliding = sliding
	for k in _cinder.keys():
		_cinder[k] = float(_cinder[k]) - delta
		if _cinder[k] <= 0.0:
			_cinder.erase(k)
	if Game.has_prop("cinder_step") and (p._dash_t > 0.0 or sliding):
		_cinder_step()


## Cinder Step: dashing or sliding through a burning enemy fans its flames.
func _cinder_step() -> void:
	for n in p.get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e == null or e.is_dead or not e.status.burning() or _cinder.has(e.get_instance_id()):
			continue
		# through it in 3D (Codex review, Dec 2026: a flat check fanned burning enemies on another floor):
		# your body centre near its body (centre line from feet to top), and no wall between you
		var foot := e.floor_point()
		var top := foot + Vector3.UP * e.body_height
		var me: Vector3 = p.global_position
		var near := Geometry3D.get_closest_point_to_segment(me, foot, top)
		if me.distance_to(near) > CINDER_REACH + e.body_radius:
			continue
		var q := PhysicsRayQueryParameters3D.create(me, e.center(), 1)
		if not p.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			continue
		_cinder[e.get_instance_id()] = CINDER_CD
		e.status.fan_burn(CINDER_MULT, CINDER_TIME)
		FX.burst(p.get_parent(), e.center(), Color(1.0, 0.55, 0.2), 14, 3.5, 0.12, 2.0, 0.5)
		Sfx.play_at("hit_flesh", e.center(), -8.0, 0.7)


## Frostglide: standing on frozen ground (a Glacial Run strip).
func on_frost() -> bool:
	return Game.has_prop("frostglide") and GroundZone.player_on(p.get_tree(), "frost", p.global_position)
