class_name OpalWave
extends Node3D
## The wave of crystal the Opalbuster boss's fist sends across the floor (AbDuel, PLOUGH): the Geodeback's jump ring
## (GeodeRing LOW), only the part of it before him. It outruns you, so backing off doesn't help: jump it.

const FROM := 2.0                 # m from him it starts
const REACH := 14.0
const SPEED := 13.0
const ARC := 1.05                 # rad each side
const CLEAR := 0.5                # m: feet this high are over it
const DEEP := 0.5                 # m it is thick

var enemy: Enemy
var damage := 10.0
var wait := 0.0                   # s until his fist gets round to the front
var r := FROM
var _look: GeodeRing
var _met := false


static func send(by: Enemy, at: Vector3, dir: Vector3, dmg: float, after: float) -> OpalWave:
	var w := OpalWave.new()
	w.enemy = by
	w.damage = dmg
	w.wait = after
	by.get_parent().add_child(w)
	w.global_position = at
	w.rotation.y = atan2(dir.x, dir.z)
	return w


## Seconds until it reaches this player where they are (99: it won't).
func eta(p: Player) -> float:
	var rel := to_local(p.global_position)
	if _met or absf(atan2(rel.x, rel.z)) > ARC or Vector2(rel.x, rel.z).length() > REACH:
		return 99.0
	return maxf(wait, 0.0) + maxf(Vector2(rel.x, rel.z).length() - r - DEEP, 0.0) / SPEED


func _ready() -> void:
	add_to_group("OpalWave")
	_look = GeodeRing.new()
	_look.arc = ARC
	_look.setup(GeodeRing.Kind.LOW, REACH, FROM)
	add_child(_look)
	_look.visible = false


func _physics_process(delta: float) -> void:
	wait -= delta
	if wait > 0.0:
		return
	if not _look.visible:
		_look.visible = true
		Sfx.play_at("crystal_eruption", global_position + global_basis.z * 2.0, 0.0, 1.1)
	r += SPEED * delta
	_look.show_at(minf(r, REACH))
	if r >= REACH + 0.5:
		queue_free()
		return
	if _met or not is_instance_valid(enemy) or not enemy.player_alive():
		return
	var p: Player = enemy.player
	var rel := to_local(p.global_position)
	var feet := rel.y - Player.FEET
	rel.y = 0.0
	if feet < -1.0 or feet > 2.5 or absf(atan2(rel.x, rel.z)) > ARC or absf(rel.length() - r) > DEEP + SPEED * delta * 0.5:
		return
	if feet >= CLEAR:
		if r > rel.length():
			_met = true
			p.melee.try_dodge(["jump"], 0.8)
		return
	_met = true
	if Enemy.strike_player(p, damage, enemy, 5.0, []):
		p.add_shake(0.3)
