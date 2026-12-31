extends AbBurrow
class_name AbSinkhole
## DUNE BURROWER - Sinkhole. It dives and the floor under you starts to run: a funnel that takes back every step, dash and jump
## (SinkHole), until it comes up through the middle. Hook anything outside and the rope gets you out, or hook the Burrower and
## pull it out of the sand. Drayton picked it, Dec 31 2026; when it may come is HookOnly's.

const CUE := preload("res://audio/sfx/enemy/sinkhole.wav")
const FORM := 0.5                # s it follows you as it opens
const DRAG := 2.3                # s it has you before it erupts
const JAWS := 2.6                # m from the middle it bites

var _hole: SinkHole


func _init() -> void:
	dodged_by = []
	alone = true
	committed = true
	erupt_radius = JAWS


func lands_in() -> float:
	return windup + FORM + DRAG


func usable(dist: float, sees: bool) -> bool:
	return super.usable(dist, sees) and HookOnly.fair(enemy, lands_in(), false)


func enter():
	super.enter()
	HookOnly.begin()
	enemy.telegraph(lands_in())
	play_cue(CUE)


func process(delta: float):
	_t -= delta
	match _phase:
		Phase.SINK:
			enemy.strike_in = _t + FORM + DRAG
			if _t <= 0.0:
				var at = HookOnly.floor_under(enemy.player) if enemy.player_alive() else null
				_go_under(true)
				if at == null:
					finish()
					return
				enemy._hold_t = 0.0
				enemy.play_anim("tunnel", 1.0, true)
				_hole = SinkHole.make(enemy.get_parent(), at, enemy.model.death_dust if enemy.model else SandWave.SAND)
				_phase = Phase.TUNNEL
				_t = FORM
				_follow()
		Phase.TUNNEL:
			enemy.strike_in = _t + DRAG
			_follow()
			if _t <= 0.0:
				_phase = Phase.RUMBLE
				_t = DRAG
				_hole.pulling = true
		Phase.RUMBLE:
			enemy.strike_in = _t
			if _t < RUMBLE:
				if _t + delta >= RUMBLE:
					Sfx.play_at("elder_rumble", enemy.floor_point(), 1.0)
				if not is_instance_valid(_trail):
					_trail = SandTrail.make(enemy.get_parent(), enemy.model.death_dust if enemy.model else SandWave.SAND)
				_trail.swell(enemy.floor_point(), 1.6, 1.0 - _t / RUMBLE)
			if enemy.player_alive() and enemy.distance_to_player() < SinkHole.REACH:
				enemy.player.add_shake(0.012 if _t > RUMBLE else 0.035)
			if _t <= 0.0:
				_phase = Phase.EXPOSED
				_t = STAY
				_hole.close()
				_erupt()
		Phase.EXPOSED:
			if _t <= 0.0:
				finish()


func physics_process(_delta: float):
	enemy.stop()


## Under you, and the Burrower under it.
func _follow() -> void:
	var at = HookOnly.floor_under(enemy.player) if enemy.player_alive() else null
	if at != null and absf(at.y - _hole.global_position.y) < 0.5:
		_hole.global_position = at
	enemy.global_position += _hole.global_position - enemy.floor_point()
	enemy.velocity = Vector3.ZERO
	enemy.reset_physics_interpolation()


func _spares(p: Player) -> bool:
	return p.on_rope()


func exit():
	super.exit()
	if is_instance_valid(_hole):
		_hole.close()
	_hole = null
