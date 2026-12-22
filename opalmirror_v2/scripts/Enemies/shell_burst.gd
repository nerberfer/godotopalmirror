extends Node3D
class_name ShellBurst
## The Elder Geodeback's shell-phase rings (AbShellPhase; Drayton, Dec 20 2026: more varied attacks in that stage,
## telegraphed so the string can be kept up). Each expands from the shell along the floor like the Stomp's ring, but
## asks for a different move:
##   HIGH  a halo of its crystals and slivers of shell whirling out at head height (HIGH_Y, the Toad tongue's and Vine whip's line):
##         slide or crouch under it for the counter; standing you're cut.
##   WALL  a curtain of light (DashVeil) standing on crystals, too tall to jump: dash through it for the
##         counter (`Enemy.strike_player(.., ["dash"])`). Its wind-up is the wall itself (Drayton, Dec 21 2026: the dash
##         one "needs a visual rework plus a better windup since it is currently ring on the floor"): `hold` keeps it
##         standing round the shell while AbShellPhase drives it up out of the floor (`rise`), `release` sends it out.
## (The low ring, jump it, is a Shockwave.) What they look like is GeodeRing's. One contact check as the ring passes you, like Shockwave.

enum Kind { HIGH, WALL }

const THICKNESS := 0.4
const WHIRL := 7.0                # m/s the halo's shards fly round it
const HIGH_Y := 1.6               # the halo's line over the floor
const WALL_H := 2.4               # the spikes' height: no jump clears it
const FLOOR_BELOW := -1.2         # (Shockwave's levels: below this you're on a lower floor, above AIR_TOP a higher one)
const AIR_TOP := 3.0
var kind := Kind.HIGH
var speed := 9.0
var max_radius := 11.0
var damage := 10.0
var source: Node3D = null
var _r := 0.3
var _hit := false
var look: GeodeRing = null       # HIGH: the wind-up can hand over the halo it was showing (set it before adding this)
var held := false                 # WALL: standing round the shell, not moving or hitting yet
var rise := 1.0                   # how far up out of the floor it stands (0 .. 1)
var _show_from := 0.0             # drawn no smaller than this (where it stood while held)

var _origin := Vector3.ZERO


## Call before adding it to the tree.
func setup(origin: Vector3, k: Kind, spd: float, rng: float, dmg: float, src: Node3D) -> void:
	_origin = origin
	kind = k
	speed = spd
	max_radius = rng
	damage = dmg
	source = src


func _ready() -> void:
	global_position = _origin + Vector3.UP * 0.05
	if look:
		look.reparent(self, false)
		look.position = Vector3.ZERO
		_update()           # (without one it is made at its first radius: `hold` or the first step)


## Stand at radius r, `up` (0 .. 1) of the way out of the floor (call after adding it to the tree).
func hold(r: float, up: float) -> void:
	held = true
	_show_from = r
	_r = r
	rise = up
	_update()


## Let go: it runs out from `from` (its hit starts there; it is drawn from where it stood).
func release(from: float) -> void:
	held = false
	rise = 1.0
	_r = from
	_update()


func _physics_process(delta: float) -> void:
	if held:
		return
	_r += speed * delta
	if look:
		look.spin += delta * WHIRL / maxf(_r, 1.0)      # (as fast along the ring however wide it is)
	if _r >= max_radius:
		queue_free()
		return
	_update()
	if _hit:
		return
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p == null or not p.alive:
		return
	var flat := Vector3(p.global_position.x - global_position.x, 0, p.global_position.z - global_position.z)
	var feet := (p.global_position.y - 1.0) - global_position.y
	if absf(flat.length() - _r) >= THICKNESS + 0.35 or feet <= FLOOR_BELOW or feet >= AIR_TOP:
		return
	_hit = true
	if kind == Kind.WALL:
		if feet < WALL_H:
			if not Enemy.strike_player(p, damage, self, 8.0, ["dash"]):     # dashed through it on time: a counter
				look.tear(p.global_position)
				DashVeil.broke(p)
		return
	var body := p.get_node("CollisionShape3D") as CollisionShape3D
	var half := (body.shape as CapsuleShape3D).height * 0.5
	var line := global_position.y + HIGH_Y
	if body.global_position.y + half < line - 0.05:
		p.melee.try_dodge(["slide"])                              # slid or crouched under it on time: a counter
	elif body.global_position.y - half > line + 0.1:
		pass                                                      # over it
	else:
		Enemy.strike_player(p, damage, self, 7.0, [])


func _update() -> void:
	var r := maxf(_r, _show_from)
	if look == null:
		look = GeodeRing.new()
		look.setup(GeodeRing.Kind.HIGH if kind == Kind.HIGH else GeodeRing.Kind.WALL, max_radius, r)
		add_child(look)
	if kind == Kind.WALL and not held:
		var p := get_tree().get_first_node_in_group("Player") as Player
		look.eta = time_to_contact(p) if p else 99.0
		if p and look.eta < DashVeil.CRACK_FROM:
			DashVeil.spare_dash(p)
	if held:
		look.show_held(r, rise)
	else:
		look.show_at(r)


func time_to_contact(player: Node3D) -> float:
	var offset := player.global_position - global_position
	var dist := Vector2(offset.x, offset.z).length() - THICKNESS - 0.35
	var feet := (player.global_position.y - 1.0) - global_position.y
	if feet <= FLOOR_BELOW or feet >= AIR_TOP:
		return 99.0
	if _hit or dist >= max_radius or dist + 2.0 * (THICKNESS + 0.35) < _r:
		return 99.0
	return maxf(0.0, dist - _r) / speed
