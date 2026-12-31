extends EnemyAbility
class_name AbRingSaw
## CRYSTAL WISP - Ring saw (Drayton, Dec 20 2026). Its outer ring tips flat and is drawn back to its side, whirling
## faster (clip `ring_throw`, wisp_rig.py RING_THROW 1.2 s, hurried into the wind-up), and is flung at you at knee height: a
## WispRing that comes at you, flies on, hangs, and comes back through you on its way home. Jump it both times (a
## chained dodge: two counter links), or dash or slide out of its lane late. Committed: a hold or stagger can't stop
## the throw. While the ring is out the wisp hangs where it is with its cage broken open (the ring gone from round its
## eye); it waits for the ring to dock before it does anything else. Teaches the jump, next to the Sight lance (dash)
## and the Shard volley (slide).

const CUE := preload("res://audio/sfx/enemy/wisp_ring_charge.wav")
const PARTS := ["Ring0", "Shard0", "Shard2"]      # the outer ring and its riders (all under Spin0)

var _t := 0.0
var _thrown := false
var _ring: WispRing


func _init() -> void:
	dodged_by = ["jump"]
	committed = true
	windup = WIND_QUICK
	clip_windup = WIND_STD
	min_range = 3.0
	max_range = 10.0
	cooldown = 6.0
	weight = 1.0
	return_state = "EnemyKite"


func usable(dist: float, sees: bool) -> bool:
	return super.usable(dist, sees) and enemy.model != null and enemy.model.part("Spin0") != null \
		and enemy.model.part("Ring0").visible


func enter():
	_t = 0.0
	_thrown = false
	_ring = null
	enemy.stop()
	enemy.play_attack_anim("ring_throw", windup)
	enemy.telegraph(windup)
	play_cue(CUE, -4.0, CUE.get_length() - windup)


func process(delta: float):
	_t += delta
	if not _thrown:
		if not enemy.player_alive():
			finish()
			return
		if _t >= windup:
			_thrown = true
			_throw()
	elif not is_instance_valid(_ring):
		finish()


func physics_process(_delta: float):
	enemy.stop()
	if is_instance_valid(_ring) and enemy.player_alive():
		enemy.strike_in = _ring.eta(enemy.player)


func exit():
	if is_instance_valid(_ring):
		_ring.recall()                # knocked down or cut off: it comes home, harmless
	_ring = null
	super.exit()


func _throw() -> void:
	var spin: Node3D = enemy.model.part("Spin0")
	var look := Node3D.new()
	for nm in PARTS:
		var src: Node3D = enemy.model.part(nm)
		if src == null:
			continue
		var c := src.duplicate() as Node3D
		look.add_child(c)
		c.transform = src.transform
		c.visible = src.visible
		EnemyModel.detach_copy(c)
	_set_parts(false)
	_ring = WispRing.new()
	enemy.get_parent().add_child(_ring)
	var dir := enemy.direction_to_player()
	_ring.launch(enemy, spin, look, spin.global_position, dir, enemy.attack_damage * damage_mult)
	_ring.docked.connect(_set_parts.bind(true))
	enemy.play_anim("float", 1.0)
	enemy.lunge(0.25)


func _set_parts(on: bool) -> void:
	if enemy == null or enemy.model == null:
		return
	for nm in PARTS:
		var n: Node3D = enemy.model.part(nm)
		if n:
			n.visible = on
