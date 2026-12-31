extends EnemyAbility
class_name AbTipped
## GEODEBACK - tipped onto its back by a pull on the grapple as it rolls (Enemy.snatch; Drayton, Dec 31 2026, enemies that ask for
## the hook). It goes over (the boss's clips), slides your way, lies Exposed with its shell open for LIE s, then rights itself.
## Not an attack: never picked, only entered.

const LIE := 1.6

var _t := 0.0
var _phase := 0                  # 0 going over, 1 on its back, 2 righting itself
var _landed := false
var _was_mode: PlateShell.Mode = PlateShell.Mode.ARMOUR
var _death_clip := ""


func _init() -> void:
	needs_sight = false
	cooldown = 0.0


func usable(_dist: float, _sees: bool) -> bool:
	return false


func enter():
	_t = 0.0
	_phase = 0
	_landed = false
	enemy.stop()
	enemy.calm()
	enemy.play_anim("flip", 1.0, true)
	if enemy.plate_shell:
		_was_mode = enemy.plate_shell.mode
	_death_clip = String(enemy.model.get("death_clip")) if enemy.model else ""


func process(delta: float):
	_t += delta
	if _phase == 0:
		if not _landed and _t >= AbShellPhase.FLIP_LAND:
			_landed = true
			_thud(1.0)
			enemy.expose_weak(AbShellPhase.FLIP_LEN - AbShellPhase.FLIP_LAND + LIE)
			if enemy.plate_shell:
				enemy.plate_shell.mode = PlateShell.Mode.OPEN
			if enemy.model:
				enemy.model.set("death_clip", "die_flipped")
		if _t >= AbShellPhase.FLIP_LEN:
			_go(1, "flipped")
	elif _phase == 1:
		if _t >= LIE:
			_go(2, "right")
			_landed = false
			_shut()
	else:
		if not _landed and _t >= AbShellPhase.RIGHT_LAND:
			_landed = true
			_thud(0.7)
		if _t >= AbShellPhase.RIGHT_LEN:
			finish()


func physics_process(_delta: float):
	enemy.stop()


func exit():
	_shut()
	super()


func _go(phase: int, clip: String) -> void:
	_phase = phase
	_t = 0.0
	enemy.play_anim(clip, 1.0, true)


func _shut() -> void:
	if enemy.is_dead:
		return
	if enemy.plate_shell:
		enemy.plate_shell.mode = _was_mode
	if enemy.model and _death_clip != "":
		enemy.model.set("death_clip", _death_clip)


func _thud(k: float) -> void:
	var at := enemy.floor_point()
	FX.dust_ring(enemy.get_parent(), at, 1.8 * k)
	Sfx.play_at("golem_stomp", at + Vector3.UP * 0.5, 0.0, 0.95)
	if enemy.player_alive() and enemy.distance_to_player() < 12.0:
		enemy.player.add_shake(0.4 * k)
