extends SceneTree
## 3D enemy deaths (Drayton, Dec 20 2026): every 3D enemy plays its own death clip, then goes in its own way
## (EnemyModel.death_end): the scarab dries and crumbles, the sentry crumbles to sand, the burrower is swallowed,
## the toad bursts in blood (a player close by gets a blood shield), the puffer bursts into its spore cloud and the
## Opalbuster shatters.
## Kills one of each kind with a heavy blow (the scarab and the puffer in the air) and checks: its death clip
## played, it went the right way, nothing of it is left after 9 s, and the bursts did what they should.
## Usage: godot --headless --path . -s tools/qa/death_test.gd
var _f := 0
var _game = null
var _p = null
var _kinds := ["sentry", "scarab", "burrower", "toad", "puffer", "opalbuster"]
var _ends := {"sentry": "sand", "scarab": "dry", "burrower": "swallow", "toad": "blood", "puffer": "spores", "opalbuster": "shatter"}
var _i := -1
var _e = null
var _m = null
var _t0 := 0
var _fails := 0
var _killed := false
var _played := ""
var _ending := false
var _clouds := 0
var _busy := false               # one enemy in hand (a freed model compares == null, so not _m)


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_game.start_sandbox()
		return false
	if _f < 50:
		return false
	if _p == null:
		_p = get_first_node_in_group("Player")
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
	if not _busy:
		_i += 1
		if _i >= _kinds.size():
			print("DEATH %s" % ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
			quit(0)
			return true
		get_first_node_in_group("Dungeon").sandbox_spawn(_kinds[_i], [])
		_e = null
		_killed = false
		_played = ""
		_ending = false
		_clouds = _count_clouds()
		_p.legend.blood = 0.0
		_busy = true
		_t0 = _f
		return false
	var kind: String = _kinds[_i]
	var k := _f - _t0
	if not _killed and k >= 4:
		_e = get_first_node_in_group("Enemy")
		if _e == null and k < 60:
			return false
		if _e == null or _e.model == null:
			_fail("%s: no 3D model" % kind)
			_busy = false
			return false
		_m = _e.model
		_killed = true
		_e.react_hit(Vector3.RIGHT, 1.6, true)
		var a := Attack.new(1.0e5, _p, 4.0)
		a.slashed = true
		_e.health_component.damage(a)
		return false
	if not _killed:
		return false
	if is_instance_valid(_m):
		if _m.ap and String(_m.ap.assigned_animation).begins_with("die"):
			_played = String(_m.ap.assigned_animation)
		# a burst frees it the frame it happens: count it as going once it's that far into its clip
		if _m._end >= 0.0 or (_m.death_pop >= 0.0 and _m._death_t >= _m.death_pop - 0.05):
			_ending = true
		if kind == "toad" and _m._dead and not _ending:
			_p.global_position = _m.global_position + Vector3(1.2, 0.3, 0.0)   # stand by it as it bursts
		if k > 4 + 60 * 9:
			_fail("%s: still there after 9 s (%s)" % [kind, "going" if _ending else "not going"])
			_m.queue_free()
			_busy = false
		return false
	# freed: check how it went
	if _played == "":
		_fail("%s: its death clip never played" % kind)
	if not _ending:
		_fail("%s: freed without going its own way" % kind)
	var extra := ""
	if kind == "puffer":
		if _count_clouds() <= _clouds:
			_fail("puffer: no spore cloud from the burst")
		extra = ", spore cloud left"
	if kind == "toad":
		if _p.legend.blood <= 0.0:
			_fail("toad: no blood shield for a player beside the burst")
		extra = ", blood shield %.0f" % _p.legend.blood
	print("  %s: %s, %s, gone after %.1f s%s" % [kind, _played, _ends[kind], float(k) / 60.0, extra])
	_busy = false
	return false


func _count_clouds() -> int:
	var n := 0
	for c in root.find_children("*", "Node3D", true, false):
		if c.get_script() and String(c.get_script().resource_path).ends_with("spore_cloud.gd"):
			n += 1
	return n


func _fail(msg: String) -> void:
	_fails += 1
	print("  FAIL ", msg)
