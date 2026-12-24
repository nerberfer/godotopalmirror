extends SceneTree
## A dash that dodges an attack gives back the stamina it cost (Drayton, Dec 23 2026), with real dashes (key presses).
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/dash_refund_test.gd
## Prints one PASS/FAIL line per case.
var game = null
var p = null
var _enemy = null                 # (loaded once the autoloads are up)
var _veil = null
var _fails := 0
var _begun := false


func _physics_process(_delta: float) -> bool:
	game = root.get_node_or_null("Game")
	if game != null and not _begun:
		_begun = true
		_run()
	return false


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _check(name: String, got: float, want: float) -> void:
	var ok := absf(got - want) < 0.01
	_fails += 0 if ok else 1
	print("DASHREFUND %s %s: stamina %+.2f (expected %+.2f)" % ["PASS" if ok else "FAIL", name, got, want])


## Dashes for real, 3 frames in; returns the stamina from before it.
func _dash() -> float:
	await _frames(70)                                # (the last one is over: cooldown, i-frames, the landing)
	p.melee.cancel()
	p.melee._last_move = ""
	p.health_component.clear_invuln()
	p.stamina = 2.0
	p._calm = -99.0                                  # (as in a fight: no regen between fights to add to it)
	Input.action_press("sprint")
	await _frames(3)
	Input.action_release("sprint")
	return 2.0


func _hit(dodges: Array) -> void:
	_enemy.strike_player(p, 5.0, p.get_parent(), 0.0, dodges)


func _run() -> void:
	await _frames(3)
	_enemy = load("res://scripts/Enemies/enemy.gd")
	_veil = load("res://scripts/Visual/dash_veil.gd")
	game.player_class = "guardian"
	game.start_sandbox()
	await _frames(50)
	p = get_first_node_in_group("Player")
	for n in get_nodes_in_group("Enemy"):
		n.remove_from_group("Enemy")
		n.queue_free()
	game.god = false
	p.health_component.MaxHealth = 1.0e6
	p.health_component.health = 1.0e6
	game.stats.stamina_regen = 0.0
	game.stats.quick_dash = false

	var was: float = await _dash()
	_check("a dash that dodges nothing costs 1", p.stamina - was, -1.0)
	was = await _dash()
	_hit(["dash"])
	_check("a dodge on contact", p.stamina - was, 0.0)
	_hit(["dash"])
	p.stamina -= 1.0
	_hit(["dash"])
	_check("more attacks in the same dash pay nothing more", p.stamina - was, -1.0)
	was = await _dash()
	p.melee.try_evade()
	_check("a dash out of the way", p.stamina - was, 0.0)
	was = await _dash()
	p.melee.movement("jump")
	_hit(["dash"])
	_check("a dash-jump, hit in the dash's i-frames", p.stamina - was, 0.0)
	was = await _dash()
	_hit(["jump"])
	_check("an attack a dash doesn't dodge", p.stamina - was, -1.0)
	was = await _dash()
	_veil.broke(p)
	_hit(["dash"])
	_check("a boss's curtain pays once", p.stamina - was, 0.0)
	game.stats.quick_dash = true
	was = await _dash()
	_check("Quick dash costs 0.7", p.stamina - was, -0.7)
	_hit(["dash"])
	_check("... and gives back 0.7", p.stamina - was, 0.0)
	game.stats.quick_dash = false
	await _frames(70)
	was = p.stamina
	p.melee.movement("slide")
	_hit(["dash", "slide"])
	_check("a slide dodge gives nothing", p.stamina - was, 0.0)
	print("DASHREFUND ", "ALL PASS" if _fails == 0 else "%d FAILED" % _fails)
	quit(1 if _fails > 0 else 0)
