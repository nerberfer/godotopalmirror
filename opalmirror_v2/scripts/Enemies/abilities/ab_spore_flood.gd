extends EnemyAbility
class_name AbSporeFlood
## SPORE PUFFER - Spore flood. It swells up while a haze seeps over the floor, then the whole room round you floods to head height
## with thick spores (SporeFlood). A jump drops back into them, so swing over them until they drain, or stay up on the
## Puffer. Killing it drains them. Drayton picked it, Dec 31 2026; when it may come is HookOnly's.

const CUE := preload("res://audio/sfx/enemy/spore_flood.wav")
const SEEP_AT := 1.0             # s before the surge the haze shows
const AFTER := 0.8

var _t := 0.0
var _flood: SporeFlood
var _done := false


func _init() -> void:
	dodged_by = []
	alone = true
	committed = true


func usable(dist: float, sees: bool) -> bool:
	return super.usable(dist, sees) and HookOnly.fair(enemy, windup, true)


func enter():
	_t = windup
	_done = false
	_flood = null
	HookOnly.begin()
	enemy.stop()
	enemy.play_attack_anim("charge_spore", windup)
	enemy.telegraph(windup)
	play_cue(CUE)


func process(delta: float):
	_t -= delta
	if _flood == null and not _done and _t <= SEEP_AT and enemy.player_alive():
		var at = HookOnly.floor_under(enemy.player)
		if at != null:
			_flood = SporeFlood.new()
			enemy.get_parent().add_child(_flood)
			_flood.setup(enemy, at, enemy.attack_damage * damage_mult)
	if not _done and _t <= 0.0:
		_done = true
		enemy.strike_in = 99.0
		Sfx.play_at("spore_puff", enemy.center(), 3.0, 0.6)
		if is_instance_valid(_flood):
			_flood.surge()
	if _done and _t <= -AFTER:
		finish()


func physics_process(_delta: float):
	enemy.stop()


func exit():
	super.exit()
	if not _done and is_instance_valid(_flood):
		_flood.drain()
