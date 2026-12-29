extends SceneTree
## How often enemies attack, for every mix in the fight deck: with the old combo holds and without (Game.enemy_holds;
## notes/enemy-design.md, "No holds"). A bot walks up to the nearest enemy, faces it and lands a hit a second on it that does no
## damage, so the numbers are the rhythm you fight in, not how long it takes. It never dodges and can't die.
##   every   s between attacks reaching you (average)      tight  share of them under 1 s after another enemy's
##   run     most attacks in a row less than 2.4 s apart   first  s of hitting before the first one comes
## Fails without holds when a group's attacks are often tight, or a fight goes quiet.
## Env: PACE_PART=1..3 (a third of the mixes each)  PACE_TIME=30 (s a mix)  PACE_ONLY=toad,lasher_toads
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/fight_pace_test.gd
const Deck := preload("res://scripts/World/fight_deck.gd")
const HIT := 1.0                 # s between the bot's hits
const BURST := 0.7               # s: hits of one enemy closer than this are one attack (a volley, a tongue and its pull)
const REACH := 2.4               # m it hits from
var _f := 0
var _bad := 0
var _g: Node
var _p


func _process(_dt: float) -> bool:
	_f += 1
	if _f == 3:
		_run()
	return false


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	_g = root.get_node("Game")
	var part := int(OS.get_environment("PACE_PART"))
	var only := OS.get_environment("PACE_ONLY")
	var secs := float(OS.get_environment("PACE_TIME")) if OS.get_environment("PACE_TIME") != "" else 30.0
	_g.practice_fight("dummy", 1, false, "guardian", "maul")
	await _ticks(40)
	var i := 0
	for biome: String in Deck.MIXES:
		for mix: Dictionary in Deck.MIXES[biome]:
			i += 1
			if only != "" and not mix.id in only.split(",") or part > 0 and i % 3 != part - 1:
				continue
			for holds in [true, false]:
				seed(hash([mix.id, 7]))
				_g.enemy_holds = holds
				await _fight(mix, holds, secs)
	print("PACE %s" % ("PASS" if _bad == 0 else "FAIL %d" % _bad))
	quit(1 if _bad else 0)


func _fight(mix: Dictionary, holds: bool, secs: float) -> void:
	_p = get_first_node_in_group("Player")
	for n in get_nodes_in_group("Enemy"):
		n.remove_from_group("Enemy")
		n.queue_free()
	for n in get_nodes_in_group("EnemyShot"):
		n.queue_free()
	await _ticks(20)
	_g.god = true
	var d = get_first_node_in_group("Dungeon")
	_p.global_position = Vector3(0, 1.1, 0)
	_p.velocity = Vector3.ZERO
	_p.health_component.MaxHealth = 1.0e6
	var foes: Array = []
	var at := 0
	var total := 0
	for g: Array in mix.groups:
		total += int(g[1])
	for g: Array in mix.groups:
		for k in int(g[1]):
			var e = d.ENEMY_SCENES[g[0]].instantiate()
			var a := TAU * at / total
			e.position = Vector3(cos(a), 0.0, sin(a)) * 6.0 + Vector3.UP * 0.1      # (before it is added: not on top of you)
			d.entities.add_child(e)
			at += 1
			d.register_enemy(e, false)
			foes.append(e)
	await _ticks(5)
	var lands: Array = []        # [s, who]
	var was := {}
	var winds := {}
	var first := -1.0
	var last_state := ""
	var hitting := -1.0
	var next := 0.0
	var head = _p.get_node("Head")
	for tick in int(secs * 60):
		await physics_frame
		_p.health_component.health = 1.0e6
		var t := tick / 60.0
		var near = null
		for e in foes:
			if not is_instance_valid(e) or e.is_dead:
				continue
			var id: int = e.get_instance_id()
			# an attack reaches you as its count runs out, or as it ends just short of that
			var s: float = e.strike_in
			var w: float = was.get(id, 99.0)
			# (or, a wave let go, it is on its way: it gets there when the count said)
			var flying: bool = s > 50.0 and w >= 0.15 and w < 1.5 and winds.get(id, 0.0) <= 0.0
			winds[id] = e.winding
			if w < 50.0 and w > 0.0 and (s <= 0.0 or s > 50.0 and w < 0.15 or flying) \
					and not lands.any(func(l): return l[1] == id and t - l[0] < BURST):
				lands.append([t + (w if flying else 0.0), id, e.state_machine.current_state.name])
				if OS.has_environment("PACE_LOG"):
					print("  %5.1f %s %s%s" % [t, e.display_name, lands.back()[2], "  tight" if lands.size() > 1 and t - lands[-2][0] < 1.0 and id != lands[-2][1] else ""])
				if first < 0.0 and hitting >= 0.0:
					first = t - hitting
			was[id] = s
			if near == null or e.global_position.distance_to(_p.global_position) < near.global_position.distance_to(_p.global_position):
				near = e
		if near == null:
			continue
		if OS.has_environment("PACE_LOG") and foes.size() == 1 and near.state_machine.current_state.name != last_state:
			last_state = near.state_machine.current_state.name
			print("  %5.1f -> %s at %.1f m" % [t, last_state, near.distance_to_player()])
		if OS.has_environment("PACE_WHY") and tick % 60 == 0:
			print("  %5.1f %s" % [t, foes.map(func(e): return [String(e.state_machine.current_state.name), snappedf(e.distance_to_player(), 0.1), snappedf(e.attack_timer, 0.1), snappedf(e.state_machine.current_state.get("_retreat") if e.state_machine.current_state.get("_retreat") != null else 0.0, 0.1)])])
		var to: Vector3 = near.global_position - _p.global_position
		to.y = 0.0
		if to.length() > 0.1:
			head.global_rotation.y = atan2(-to.x, -to.z)
		var gap: float = to.length() - near.body_radius
		var v: Vector3 = to.normalized() * (6.0 if gap > REACH else (-3.0 if gap < 1.0 else 0.0))
		_p.global_position += v / 60.0
		if gap <= REACH and t >= next:
			next = t + HIT
			if hitting < 0.0:
				hitting = t
			near.beat_hold(1.6, 1.0)
	lands.sort_custom(func(a, b): return a[0] < b[0])
	var tight := 0
	var run := 1
	var most := 0
	for k in range(1, lands.size()):
		var gap: float = lands[k][0] - lands[k - 1][0]
		if gap < 1.0 and lands[k][1] != lands[k - 1][1]:
			tight += 1
		run = run + 1 if gap < 2.4 else 1
		most = maxi(most, run)
	var every := secs / maxf(lands.size(), 1.0)
	var share := tight / maxf(lands.size(), 1.0)
	var bad := not holds and (share > 0.15 or every > 8.0)
	_bad += 1 if bad else 0
	print("PACE %-22s %-8s every %4.1f  tight %3.0f%%  run %2d  first %4.1f%s" % [mix.id, "holds" if holds else "no holds", every, share * 100, most, first, "  FAIL" if bad else ""])
