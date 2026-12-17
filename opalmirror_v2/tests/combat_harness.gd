extends Node
## Combat test harness (not part of the game).
## Boots the sandbox, places a dummy enemy (and optionally a wall) in front of the
## player, presses attack on a schedule and prints what happened. Pair it with
## Godot's movie writer to see the swing frame by frame:
##   godot --path . res://tests/combat_harness.tscn --write-movie /tmp/out/f.png -- open
## Scenarios (after `--`): open | wall_close | wall_behind | wall_side | crowd | idle

var scenario := "open"
var frame := 0
var player: Node
var enemies: Array = []
var log_lines: PackedStringArray = []
var presses: Array[int] = []
var hold_until := -1            # if set, the first press is held down until this frame
var end_frame := 200
const T0 := 180                 # wait for the floor title banner to fade first
var _last_state := ""
var actions: Array = []         # [frame, action, pressed] for movement tests
var at_frame := {}              # frame -> Callable, for one-off setup mid-test


func _ready() -> void:
	print("harness ready")
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		scenario = args[0]
	process_priority = -100
	# survive the scene change into the sandbox
	(func():
		var root := get_tree().root
		get_parent().remove_child(self)
		root.add_child(self)
		Game.sandbox_ruin = scenario.begins_with("ruin")     # every other test uses the old test hub
		Game.ruin_rooms = 6
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("kind="):
				Game.ruin_force_kind = arg.trim_prefix("kind=")
			if arg.begins_with("rooms="):
				Game.set_meta("ruin_rooms_test", int(arg.trim_prefix("rooms=")))
			if arg.begins_with("seed="):
				Game.set_meta("ruin_seed", int(arg.trim_prefix("seed=")))
			if arg == "nofog":
				Game.set_meta("fog_off", true)
			if arg.begins_with("chest="):
				Game.set_meta("chest_test_kind", arg.trim_prefix("chest="))
			if arg.begins_with("ruin="):
				Game.set_meta("ruin_level_test", int(arg.trim_prefix("ruin=")))
		if scenario.begins_with("floor"):
			# a real floor (not the sandbox): "floor3", "floor2shop"
			Game.dev_floor = int(scenario.trim_prefix("floor").trim_suffix("mapcost").trim_suffix("shop"))
			Game.start_run()
			Game.shop_here = scenario.ends_with("shop")
			return
		Game.start_sandbox()).call_deferred()


func _physics_process(_delta: float) -> void:
	frame += 1
	if frame == 30:
		_setup()
		for a in actions:
			a[0] = int(a[0]) + T0
		var shifted := {}
		for k in at_frame:
			shifted[int(k) + T0] = at_frame[k]
		at_frame = shifted
		for i in presses.size():
			presses[i] += T0
		if hold_until > 0:
			hold_until += T0
		end_frame += T0
	if player == null:
		return
	for a in actions:
		if frame == int(a[0]):
			if a[2]:
				Input.action_press(a[1])
			else:
				Input.action_release(a[1])
	if at_frame.has(frame):
		(at_frame[frame] as Callable).call()
	for p in presses:
		if frame == p:
			Input.action_press("attack")
		elif frame == p + 1 and hold_until < 0:
			Input.action_release("attack")
	if hold_until > 0 and frame == hold_until:
		Input.action_release("attack")
	var m = player.melee
	var state := "%s/%s/%s" % [m.phase, m.combo_step, m._shape_id]
	if state != _last_state and frame > 30:
		_last_state = state
		var parts2: PackedStringArray = []
		for e in enemies:
			if is_instance_valid(e):
				parts2.append("%.0f@%.2fm" % [e.health_component.health, Vector2(e.global_position.x - player.global_position.x, e.global_position.z - player.global_position.z).length()])
		print("f%d phase=%s step=%d shape=%s hp=[%s]" % [frame, m.phase, m.combo_step, m._shape_id, ", ".join(parts2)])
	if false:
		var vm = player.viewmodel
		var parts: PackedStringArray = []
		for e in enemies:
			if is_instance_valid(e):
				parts.append("%.0f" % e.health_component.health)
		print("f%d swinging=%s step=%s hp=[%s]" % [frame, vm.swinging, str(vm.get("combo_step")), ", ".join(parts)])
	if frame == end_frame:
		var fin: PackedStringArray = []
		for e in enemies:
			if is_instance_valid(e):
				fin.append("%.0f" % e.health_component.health)
		print("DONE ", scenario, " final hp=[", ", ".join(fin), "]")
		get_tree().quit()


func _setup() -> void:
	player = get_tree().get_first_node_in_group("Player")
	if player == null:
		print("no player")
		get_tree().quit(1)
		return
	player.health_component.god = true
	Sfx.played.connect(func(n): print("f%d sound %s" % [frame, n]))
	Game.force_equip("head", "hatchet", 1)
	Game.force_equip("haft", "wood", 1)
	# find an open direction: the longest clear ray around the player
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var best_yaw := 0.0
	var best_d := 0.0
	for i in 16:
		var yaw := TAU * i / 16.0
		var dir := Vector3(-sin(yaw), 0, -cos(yaw))
		var from: Vector3 = player.global_position
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 20.0, 1)
		var hit := space.intersect_ray(q)
		var d := 20.0 if hit.is_empty() else from.distance_to(hit.position)
		if d > best_d:
			best_d = d
			best_yaw = yaw
	player.head.rotation.y = best_yaw
	player.camera.rotation.x = deg_to_rad(-6)
	var fwd := Vector3(-sin(best_yaw), 0, -cos(best_yaw))
	var right := Vector3(cos(best_yaw), 0, -sin(best_yaw))
	print("open dir clear for %.1f m" % best_d)
	var base: Vector3 = player.global_position
	if scenario.begins_with("floor") and scenario.ends_with("mapcost"):
		var rg: RuinGraph = get_tree().get_first_node_in_group("Dungeon").ruin
		at_frame[10] = func():
			var mp = get_tree().get_first_node_in_group("HUD")._minimap
			print("MAP sheet %dx%d px" % [mp._w, mp._h])
			var t0 := Time.get_ticks_usec()
			mp._rebuild()
			print("MAP rebuild (start room seen) %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
			t0 = Time.get_ticks_usec()
			mp._reveal_around(Vector2(rg.links[0].path[3].x, rg.links[0].path[3].z), 7.0, true)
			mp._rebuild()
			print("MAP hallway step %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
			t0 = Time.get_ticks_usec()
			mp._reveal_room(rg.exit)
			mp._rebuild()
			print("MAP enter a room %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
			t0 = Time.get_ticks_usec()
			for i in rg.spaces.size():
				mp._reveal_room(i)
			for l in rg.links:
				for pt: Vector3 in l.path:
					mp._reveal_around(Vector2(pt.x, pt.z), 7.0, true)
			mp._rebuild()
			print("MAP reveal the whole floor at once %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
			mp._cur_room = rg.exit
			t0 = Time.get_ticks_usec()
			mp._rebuild()
			print("MAP change room highlight %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
		at_frame[12] = func(): get_tree().call_group("HUD", "_unhandled_input", _press("map"))
		at_frame[22] = func(): get_viewport().get_texture().get_image().save_png("/tmp/map_incremental.png")
		end_frame = 26
		return
	if scenario.begins_with("floor"):
		var dg = get_tree().get_first_node_in_group("Dungeon")
		var rg: RuinGraph = dg.ruin
		at_frame[20] = func():
			print("FLOOR ", Game.floor_num, " rooms=", rg.spaces.size(), " par=", dg._par, " required=", dg._required, " alive=", dg._enemies_alive)
			var pg = dg.ground_at(dg._portal.global_position.x, dg._portal.global_position.z, dg._portal.global_position.y + 1.0)
			print("  mirror y=%.2f ground=%.2f awake=%s room=%d" % [dg._portal.global_position.y, pg.y, dg._portal.awake, rg.exit])
			var off := 0
			for e in get_tree().get_nodes_in_group("Enemy"):
				var g = dg.ground_at(e.global_position.x, e.global_position.z, e.global_position.y + 1.0)
				if absf(e.global_position.y - g.y) > 0.6 and not e.flying:
					off += 1
			var idle := 0
			for e in get_tree().get_nodes_in_group("Enemy"):
				if e.process_mode == Node.PROCESS_MODE_DISABLED:
					idle += 1
			print("  enemies=", get_tree().get_nodes_in_group("Enemy").size(), " grounded-off=", off, " idle=", idle)
			var stc: Vector3 = rg.spaces[rg.start].center
			var cap := CapsuleShape3D.new()
			cap.radius = 0.45
			cap.height = 1.8
			var cq := PhysicsShapeQueryParameters3D.new()
			cq.shape = cap
			cq.transform = Transform3D(Basis(), player.global_position + Vector3.UP * 0.05)
			cq.exclude = [player.get_rid()]
			var stuck: bool = not player.get_world_3d().direct_space_state.intersect_shape(cq, 1).is_empty()
			print("  SPAWN start=%s off-centre=%.1f m  feet-above-floor=%.2f  stuck=%s  safe-spot=%s (start room floor %.1f m)" % [rg.spaces[rg.start].kind, Vector2(player.global_position.x - stc.x, player.global_position.z - stc.z).length(), player.global_position.y - 1.1 - stc.y, stuck, "recorded" if player._safe_pos != Vector3.ZERO else "NONE", stc.y])
			if dg.ruin_props:
				var rp: RuinProps = dg.ruin_props
				var per := {}
				for pp in rp.placed:
					if int(pp.room) >= 0 and not pp.get("pot", false):    # (bones; hallway props have no room)
						per[pp.room] = per.get(pp.room, 0) + 1
				var tiers := []
				for ri in rp.room_density:
					tiers.append("%d:%s=%d" % [ri, rp.room_density[ri], per.get(ri, 0)])
				var n_pots: int = rp.placed.filter(func(q): return q.get("pot", false)).size()
				var pot_sites := []
				for key in rp.room_pots:
					pot_sites.append("%s=%d" % [key, rp.room_pots[key]])
				var n_hall: int = rp.placed.filter(func(q): return q.has("hall")).size()
				var fdump := {"rooms": [], "ferns": [], "hubs": rp.growth_hubs}
				for ri in rp.growth:
					fdump.rooms.append({"i": ri, "kind": rg.spaces[ri].kind, "g": rp.growth[ri], "n": rp.room_ferns.get(ri, 0),
						"poly": Array(rg.spaces[ri].poly).map(func(v): return [v.x, v.y])})
				for pp in rp.placed:
					if pp.has("fern"):
						fdump.ferns.append([pp.xf.origin.x, pp.xf.origin.z, pp.fern])
				for l in rg.links:
					fdump.get_or_add("halls", []).append(Array(l.path).map(func(v): return [v.x, v.z]))
				var ff := FileAccess.open("/tmp/growth.json", FileAccess.WRITE)
				ff.store_string(JSON.stringify(fdump))
				ff.close()
				print("  GROWTH hubs %s  ferns by room %s" % [str(rp.growth_hubs), " ".join(rp.growth.keys().map(func(ri): return "%d:%.2f=%d" % [ri, rp.growth[ri], rp.room_ferns.get(ri, 0)]))])
				print("  PROPS %d placed (%d pots, %d in hallways), %d dropped by the check  bones by room %s  pots %s" % [rp.placed.size(), n_pots, n_hall, rp.dropped.size(), " ".join(tiers), " ".join(pot_sites)])
				# PROP_SHOT: a look at the room with the most bones, from standing height
				if OS.get_environment("PROP_SHOT") != "" and not per.is_empty():
					# PROP_SHOT=pots: the room with the most pots (one is then broken for a second shot)
					var want_pots := OS.get_environment("PROP_SHOT") == "pots"
					var want_bones := OS.get_environment("PROP_SHOT") == "bones"
					var want_ferns := OS.get_environment("PROP_SHOT") == "ferns"
					var count := {}
					for pp in rp.placed:
						if int(pp.room) >= 0 and (not want_pots or pp.get("pot", false)) and (not want_bones or not pp.get("pot", false)) and (want_ferns == pp.has("fern")):
							count[pp.room] = count.get(pp.room, 0) + 1
					if count.is_empty():
						count = per
					var best: int = count.keys()[0]
					for ri in count:
						if count[ri] > count[best]:
							best = ri
					var pts: Array = rp.placed.filter(func(q): return q.room == best and (not want_pots or q.get("pot", false)) and (not want_bones or not q.get("pot", false)) and (want_ferns == q.has("fern")))
					if want_ferns:
						pts.sort_custom(func(x, y): return x.r > y.r)
					var sc: Vector3 = rg.spaces[best].center
					var pspace: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
					var c: Vector3 = (pts[0].xf as Transform3D).origin
					var eye := c + Vector3.UP * 2.0
					for q in pts:                    # a bone seen from 2.5 m toward the room's middle, nothing between
						var o: Vector3 = (q.xf as Transform3D).origin
						var away := Vector3(sc.x - o.x, 0, sc.z - o.z)
						away = away.normalized() if away.length() > 0.3 else Vector3.BACK
						var e := o + away * (5.0 if want_ferns else 2.5) + Vector3.UP * (1.7 if want_ferns else 1.9)
						var rq := PhysicsRayQueryParameters3D.create(e, o + Vector3.UP * 0.05)
						rq.exclude = [player.get_rid()]
						if pspace.intersect_ray(rq).is_empty():
							c = o
							eye = e
							break
					at_frame[frame + 4] = func():
						player.global_position = eye - Vector3.UP * 0.8
						player.velocity = Vector3.ZERO
						var to: Vector3 = c - eye
						player.head.rotation.y = atan2(-to.x, -to.z)
						player.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
					at_frame[frame + 8] = func(): dg._ruin_lod_tick()   # (the room's detail shown before the shot)
					at_frame[frame + 14] = func(): get_viewport().get_texture().get_image().save_png("/tmp/props_room.png")
					if want_pots:
						at_frame[frame + 16] = func():
							var near: RuinPot = null
							for pot: RuinPot in rp.pots:
								if near == null or pot.global_position.distance_to(c) < near.global_position.distance_to(c):
									near = pot
							if near:
								near.shatter((c - eye).normalized() * 3.0)
						at_frame[frame + 26] = func(): get_viewport().get_texture().get_image().save_png("/tmp/props_room_b.png")
						at_frame[frame + 200] = func(): get_viewport().get_texture().get_image().save_png("/tmp/props_room_c.png")
					end_frame = maxi(end_frame, frame + (206 if OS.get_environment("PROP_SHOT") == "pots" else 20))
			for ch in get_tree().get_nodes_in_group("Chest"):
				var cp: Vector3 = ch.global_position
				var rule_room := ""
				for key in dg.ruin_builder.chest_spots:
					var rs: Vector3 = dg.ruin_builder.chest_spots[key]
					if Vector2(rs.x - cp.x, rs.z - cp.z).length() < 0.2:
						rule_room = "%s (%s)" % [key, rg.spaces[int(String(key).substr(1))].kind]
				print("  CHEST at %s: %s" % [str(cp.snapped(Vector3.ONE * 0.1)), ("by rule in " + rule_room) if rule_room != "" else "free spot"])
				if OS.get_environment("CHEST_SHOT") != "" and rule_room != "":
					var sp0: Dictionary = rg.spaces[int(rule_room.substr(1).get_slice(" ", 0))]
					var back: Vector3 = (Vector3(sp0.center.x, cp.y, sp0.center.z) - cp)
					back = back.normalized() if back.length() > 0.5 else Vector3.FORWARD
					at_frame[frame + 4] = func():
						player.global_position = cp + back * 5.0 + Vector3.UP * 2.6
						player.velocity = Vector3.ZERO
						var to: Vector3 = cp - player.global_position
						player.head.rotation.y = atan2(-to.x, -to.z)
						player.camera.rotation.x = atan2(to.y + 1.0, Vector2(to.x, to.z).length())
					at_frame[frame + 14] = func(): get_viewport().get_texture().get_image().save_png("/tmp/chest_rule.png")
					end_frame = maxi(end_frame, frame + (206 if OS.get_environment("PROP_SHOT") == "pots" else 20))
			var kinds := {}
			for n in dg.entities.get_children():
				var key: String = n.scene_file_path.get_file() if n.scene_file_path != "" else n.get_class() + (":" + n.get_script().get_path().get_file() if n.get_script() else "")
				if key.contains("chest") or key.contains("shard") or key.contains("potion") or key.contains("erchant") or key.contains("exit"):
					kinds[key] = kinds.get(key, 0) + 1
			print("  placed: ", kinds)
		var tour := []
		for l in rg.links:
			for k in range(0, l.path.size(), 2):
				tour.append(l.path[k])
		for i in rg.spaces.size():
			tour.append(rg.spaces[i].center)
		for t in tour.size():
			at_frame[100 + t] = func():
				player.global_position = tour[t] + Vector3.UP * 0.3
				player.velocity = Vector3.ZERO
		at_frame[101 + tour.size()] = func(): get_viewport().get_texture().get_image().save_png("/tmp/floor_corner2.png")
		at_frame[103 + tour.size()] = func(): get_tree().call_group("HUD", "_unhandled_input", _press("map"))
		at_frame[112 + tour.size()] = func(): get_viewport().get_texture().get_image().save_png("/tmp/floor_bigmap2.png")
		at_frame[30] = func(): get_viewport().get_texture().get_image().save_png("/tmp/floor_corner.png")
		at_frame[34] = func(): get_tree().call_group("HUD", "_unhandled_input", _press("map"))
		at_frame[44] = func(): get_viewport().get_texture().get_image().save_png("/tmp/floor_bigmap.png")
		at_frame[52] = func():
			for e in get_tree().get_nodes_in_group("Enemy"):
				if not e.is_dead:
					e.health_component.damage(Attack.new(1.0e9, null, 0.0))
		at_frame[90] = func():
			print("  after kills: kills=", dg._kills, " awake=", dg._portal.awake, " cleared=", dg._cleared, " alive_count=", dg._enemies_alive)
			for e in get_tree().get_nodes_in_group("Enemy"):
				if not e.is_dead:
					print("    still alive: ", e.name, " minion=", e.is_minion, " idle=", e.process_mode == Node.PROCESS_MODE_DISABLED)
			for ch in get_tree().get_nodes_in_group("Chest"):
				var g = dg.ground_at(ch.global_position.x, ch.global_position.z, ch.global_position.y + 1.0)
				print("  chest tier=", ch.get("tier"), " y=%.2f ground=%.2f" % [ch.global_position.y, g.y])
		end_frame = 120 + tour.size()
		return
	if scenario.begins_with("ruin"):
		# new generator: a screenshot from inside each space, looking at its first doorway,
		# then one from the middle of each hallway
		var dg = get_tree().get_first_node_in_group("Dungeon")
		var rg: RuinGraph = dg.ruin
		print("ruin spaces=", rg.spaces.size(), " links=", rg.links.size(), " start=", rg.start, " exit=", rg.exit)
		for i in rg.spaces.size():
			var sp: Dictionary = rg.spaces[i]
			print("  ", i, " ", sp.kind, " ", sp.purpose, " y=", sp.center.y, " doors=", sp.doors.size())
		var shots := []
		if scenario == "ruinspawn":
			# spawn checks: generated enemies, sandbox enemy + loot from a room that isn't at height 0
			var hi_room = rg.spaces[0]
			for sp in rg.spaces:
				if absf(sp.center.y) > absf(hi_room.center.y):
					hi_room = sp
			var start_pos := {}
			at_frame[12] = func():
				for e in get_tree().get_nodes_in_group("Enemy"):
					var near = rg.spaces[0]
					for sp in rg.spaces:
						if Vector2(sp.center.x - e.global_position.x, sp.center.z - e.global_position.z).length() < Vector2(near.center.x - e.global_position.x, near.center.z - e.global_position.z).length():
							near = sp
					start_pos[e] = [e.global_position, near.kind, near.center.y]
			at_frame[20] = func():
				player.global_position = hi_room.center + Vector3(0, 0.2, 0)
				player.velocity = Vector3.ZERO
			at_frame[50] = func():
				dg.sandbox_spawn("opalbuster", [])
				dg.sandbox_loot(4)
			at_frame[140] = func():
				print("room floor y=%.2f  player y=%.2f" % [hi_room.center.y, player.global_position.y])
				for e in get_tree().get_nodes_in_group("Enemy"):
					var below = dg.ground_at(e.global_position.x, e.global_position.z, e.global_position.y + 1.0)
					var sp0 = start_pos.get(e, [Vector3.ZERO, "?", 0.0])
					print("  enemy %s fly=%s y=%.2f ground=%.2f %s | spawned %s in %s (floor %.2f) moved %.1f m" % [e.get_script().get_path().get_file(), e.flying, e.global_position.y, below.y, "OK" if absf(e.global_position.y - below.y) < 0.6 or e.flying else "OFF", sp0[0], sp0[1], sp0[2], Vector2(e.global_position.x - sp0[0].x, e.global_position.z - sp0[0].z).length()])
				for d in get_tree().get_nodes_in_group("Pickup") + dg.entities.get_children().filter(func(n): return n.scene_file_path.contains("part_drop")):
					print("  drop y=%.2f" % d.global_position.y)
				print("  torches placed: ", dg.entities.get_children().filter(func(n): return n.scene_file_path.contains("torch")).size(), " requested: ", dg.ruin_builder.torches.size())
			end_frame = 160
			return
		if scenario == "ruinmapcost":
			# how long the minimap takes to redraw on a big floor (explored and fully revealed)
			at_frame[10] = func():
				var hud = get_tree().get_first_node_in_group("HUD")
				var mp = hud._minimap
				print("MAP sheet %dx%d px" % [mp._w, mp._h])
				var t0 := Time.get_ticks_usec()
				mp._rebuild()
				print("MAP rebuild (start room seen) %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
				mp._seen_px.fill(1)
				mp._seen_lo = Vector2i.ZERO
				mp._seen_hi = Vector2i(mp._w - 1, mp._h - 1)
				t0 = Time.get_ticks_usec()
				mp._rebuild()
				print("MAP rebuild (all seen) %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
				t0 = Time.get_ticks_usec()
				mp._reveal_room(rg.exit)
				print("MAP reveal room %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
			end_frame = 20
			return
		if scenario == "ruinfeel":
			_feel_course()
			return
		if scenario == "ruinbridge":
			# run at every gap in every broken chasm bridge and jump it (air dash over a double
			# gap): does the player land on the far side?
			var gaps := []
			for sp in rg.spaces:
				if sp.kind != "chasm" or not sp.has("bridge_gone"):
					continue
				var gone: Array = sp.bridge_gone
				var n_sp := gone.size()
				var pitch: float = float(sp.gap) / n_sp
				var ax := Vector3.RIGHT.rotated(Vector3.UP, -sp.angle)
				print("BRIDGE spans: ", gone.map(func(x): return "_" if x else "#"))
				var k := 0
				while k < n_sp:
					if gone[k]:
						var run := 0
						while k + run < n_sp and gone[k + run]:
							run += 1
						var edge: Vector3 = sp.center + ax * (-float(sp.gap) * 0.5 + k * pitch)
						gaps.append([edge, ax, run * pitch, run, sp.center.y])
						k += run
					else:
						k += 1
			print("BRIDGE gaps: ", gaps.size())
			at_frame[140] = func():                      # (no enemies wandering onto the bridge mid-test)
				for e in get_tree().get_nodes_in_group("Enemy"):
					e.queue_free()
			for gi in gaps.size():
				var t0f := 150 + gi * 160          # (after the level has settled)
				var st := {"jumped": -1}
				at_frame[t0f] = func():
					var gp: Array = gaps[gi]
					player.global_position = gp[0] - gp[1] * 3.5 + Vector3.UP * 1.2
					player.velocity = Vector3.ZERO
					player.head.rotation.y = atan2(-gp[1].x, -gp[1].z)
					Input.action_press("forward")
				for fr in range(t0f + 2, t0f + 120):
					at_frame[fr] = func():
						var gp: Array = gaps[gi]
						var u: float = (player.global_position - gp[0]).dot(gp[1])
						if OS.get_environment("BRIDGE_TRACE") != "" and (fr - t0f) % 6 == 0:
							print("   f%d u=%.2f y=%.2f vel=%s floor=%s fwd=%s pos=%s pm=%d hp=%s" % [fr - t0f, u, player.global_position.y - gp[4], str(player.velocity.snapped(Vector3.ONE * 0.1)), player.is_on_floor(), Input.is_action_pressed("forward"), str(player.global_position.snapped(Vector3.ONE * 0.1)), player.process_mode, str(player.health_component.health)])
							if fr - t0f == 60:
								var spc: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
								for h: float in [-0.8, -0.4, 0.0, 0.5]:
									for lat: float in [-0.3, 0.0, 0.3]:
										var o: Vector3 = player.global_position + Vector3.UP * h + gp[1].cross(Vector3.UP) * lat
										var q := PhysicsRayQueryParameters3D.create(o, o + gp[1] * 1.5, 0xFFFFFFFF)
										q.exclude = [player.get_rid()]
										var hit := spc.intersect_ray(q)
										if not hit.is_empty():
											var col: Node = hit.collider
											print("     hit h%.1f lat%.1f %s/%s layer %d normal %s dist %.2f" % [h, lat, col.get_parent().name, col.name, col.collision_layer if col is CollisionObject3D else -1, str(Vector3(hit.normal).snapped(Vector3.ONE * 0.01)), o.distance_to(hit.position)])
						if st.jumped >= 0 and not st.has("landed") and u > gp[2] + 0.5 and player.is_on_floor() and player.global_position.y > gp[4]:
							st["landed"] = true                  # across: stop before the next gap
							Input.action_release("forward")
						if st.jumped < 0 and u > -0.35:
							Input.action_press("jump")
							st.jumped = fr
						elif st.jumped >= 0 and fr == st.jumped + 1:
							Input.action_release("jump")
						elif st.jumped >= 0 and gp[3] >= 2 and fr == st.jumped + 14:
							Input.action_press("sprint")
						elif st.jumped >= 0 and gp[3] >= 2 and fr == st.jumped + 15:
							Input.action_release("sprint")
				at_frame[t0f + 150] = func():
					Input.action_release("forward")
					var gp: Array = gaps[gi]
					var u: float = (player.global_position - gp[0]).dot(gp[1])
					var ok: bool = (u > gp[2] or st.has("landed")) and (player.global_position.y > gp[4] or st.has("landed"))
					print("BRIDGE gap %d (%d span%s, %.1f m, %s): %s  (ended %.1f m past the edge, y %.1f)" % [gi, gp[3], "s" if gp[3] > 1 else "", gp[2], "jump + air dash" if gp[3] >= 2 else "running jump", "made it" if ok else "FELL", u, player.global_position.y - gp[4]])
			end_frame = 170 + gaps.size() * 160
			return
		if scenario == "ruinfog":
			# the ground fog by a torch, looking down at it: settled, after backing away through it
			# (the wake ahead of you), after a dash back, mid-swing, and refilled
			var tt: Array = dg.ruin_builder.torches[mini(int(OS.get_environment("FOG_TORCH") if OS.get_environment("FOG_TORCH") != "" else "0"), dg.ruin_builder.torches.size() - 1)]
			var on: Vector3 = tt[0]
			var out: Vector3 = tt[1]
			var side := out.cross(Vector3.UP)
			var snap := func(tag: String):
				get_viewport().get_texture().get_image().save_png("/tmp/fog_%s.png" % tag)
				var f: RuinFog = RuinFog.active
				if f:
					var im: Image = f._vp[1 - f._turn].get_texture().get_image()
					im.convert(Image.FORMAT_RGBAF)
					var dm := Image.create(im.get_width(), im.get_height(), false, Image.FORMAT_RGB8)
					for y in im.get_height():
						for x in im.get_width():
							var c := im.get_pixel(x, y)
							dm.set_pixel(x, y, Color(clampf(0.5 + c.r * 0.08, 0, 1), c.b, clampf(0.5 + c.g * 0.08, 0, 1)))
					dm.save_png("/tmp/fogsim_%s.png" % tag)
			at_frame[16] = func():
				for e in get_tree().get_nodes_in_group("Enemy"):
					e.queue_free()
				player.global_position = Vector3(on.x, player.global_position.y, on.z) + out * 2.5
				player.velocity = Vector3.ZERO
				player.head.rotation.y = atan2(-out.x, -out.z) + PI        # facing away from the torch, into the lit floor
				player.camera.rotation.x = -0.7
				if OS.get_environment("FOG_HALL") != "":             # or partway down a hallway, looking along it
					for l in dg.ruin.links:
						if l.has("path") and (l.path as PackedVector3Array).size() > 3 and not l.get("join", false):
							var pth: PackedVector3Array = l.path
							var m0: Vector3 = pth[pth.size() / 2 - 1]
							var m1: Vector3 = pth[pth.size() / 2]
							player.global_position = m0 + Vector3.UP * 1.05
							var dd: Vector3 = m1 - m0
							player.head.rotation.y = atan2(-dd.x, -dd.z) + PI
							player.camera.rotation.x = -0.35
							break
			at_frame[70] = func(): snap.call("a_still")
			at_frame[72] = func(): Input.action_press("back")
			at_frame[110] = func(): Input.action_release("back")
			at_frame[118] = func(): snap.call("b_walked")
			at_frame[124] = func():
				Input.action_press("back")
				Input.action_press("sprint")
			at_frame[127] = func(): Input.action_release("sprint")
			at_frame[136] = func(): Input.action_release("back")
			at_frame[142] = func(): snap.call("c_dashed")
			at_frame[150] = func(): Input.action_press("attack")
			at_frame[153] = func(): Input.action_release("attack")
			at_frame[166] = func(): snap.call("d_swing")
			at_frame[200] = func(): snap.call("d2_swing")
			at_frame[340] = func():
				snap.call("e_refilled")
				print("FOG blade sweeps through the fog: %d" % RuinFog.segments)
			end_frame = 350
			return
		if scenario == "ruinsink":
			# walk straight over fallen stones sunk low enough to step over (the walkable ones)
			var rb = dg.ruin_builder
			var spc: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
			var low := []
			var n_all := 0
			for d in rb.debris_log:
				if String(d[0]).begins_with("drum") or d[3]:
					continue
				n_all += 1
				var xf: Transform3D = d[1]
				var a: AABB = rb._mesh(String(d[0])).get_aabb()
				var top := -INF
				for k in 8:
					top = maxf(top, (xf * a.get_endpoint(k)).y)
				var q := PhysicsRayQueryParameters3D.create(xf.origin + Vector3(1.2, 1.0, 0), xf.origin + Vector3(1.2, -2.0, 0), 1)
				var h: Dictionary = spc.intersect_ray(q)
				if h.is_empty():
					continue
				if top - h.position.y < 0.3:
					low.append([xf.origin, h.position.y, top - h.position.y])
			print("SINK %d of %d loose stones are low enough to walk over" % [low.size(), n_all])
			at_frame[16] = func():
				for e in get_tree().get_nodes_in_group("Enemy"):
					e.queue_free()
			for k in mini(low.size(), 6):
				var t0f := 20 + k * 90
				var e: Array = low[k]
				at_frame[t0f] = func():
					player.global_position = Vector3(e[0].x - 2.5, e[1] + 1.05, e[0].z)
					player.velocity = Vector3.ZERO
					player.head.rotation.y = atan2(-1.0, 0.0)          # facing +x
					Input.action_press("forward")
				at_frame[t0f + 60] = func():
					Input.action_release("forward")
					var past: float = player.global_position.x - e[0].x
					print("SINK stone %d (top %.2f m): %s, %.1f m past it" % [k, e[2], "walked over" if past > 0.8 else "BLOCKED", past])
			end_frame = 40 + mini(low.size(), 6) * 90
			return
		if scenario == "ruinrubble":
			# look at each fallen heap and a few mounds, then climb every heap to its terrace
			var rb = dg.ruin_builder
			var n_heap: int = rb.rubble_routes.size()
			print("RUBBLE floor level %d, rooms %s, heaps %d, mounds %d" % [rb.ruin_base, str(rb.room_ruin), n_heap, rb.rubble_spots.size() - n_heap])
			var lamp := OmniLight3D.new()
			lamp.omni_range = 14.0
			lamp.light_energy = 1.2
			player.add_child(lamp)
			lamp.position = Vector3(0, 1.6, 0)
			var views := []
			for r in rb.rubble_routes:
				var foot: Vector3 = r[0]
				var out: Vector3 = r[1]
				views.append([foot + out * 5.0 + out.cross(Vector3.UP) * 2.5 + Vector3.UP * 0.2, foot + Vector3.UP * 1.6])
				views.append([foot - out * 2.5 + Vector3.UP * float(r[2]), foot + out * 4.0])          # from the terrace, down the gap
			for cs in rb.collapse_spots:
				var pf: Vector3 = cs[0]
				var inn: Vector3 = cs[1]
				var alg := inn.cross(Vector3.UP)
				views.append([pf + inn * 7.0 + alg * 4.0 + Vector3.UP * 0.4, pf + Vector3.UP * 2.0])
			for k in range(n_heap, mini(rb.rubble_spots.size(), n_heap + 3)):
				var sp: Vector3 = rb.rubble_spots[k]
				var dd := Vector3(1, 0, 0.6).normalized()
				views.append([sp + dd * 4.0 + Vector3.UP * 0.3, sp + Vector3.UP * 0.4])
			for i in views.size():
				var v: Array = views[i]
				at_frame[20 + i * 14] = func():
					player.global_position = v[0] + Vector3.UP * 1.0
					player.velocity = Vector3.ZERO
					dg._ruin_lod_tick()
					var to: Vector3 = v[1] - v[0] - Vector3.UP * 1.6
					player.head.rotation.y = atan2(-to.x, -to.z)
					player.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
				at_frame[32 + i * 14] = func(): get_viewport().get_texture().get_image().save_png("/tmp/rubble_%02d.png" % i)
			var t0 := 40 + views.size() * 14
			at_frame[t0 - 4] = func():                   # (no enemies in the way of the climbs)
				for e in get_tree().get_nodes_in_group("Enemy"):
					e.queue_free()
			for k in n_heap:
				var r: Array = rb.rubble_routes[k]
				var foot: Vector3 = r[0]
				var out: Vector3 = r[1]
				var h: float = r[2]
				var tk := t0 + k * 260
				at_frame[tk] = func():
					player.global_position = foot + out * 5.0 + Vector3.UP * 1.1
					player.velocity = Vector3.ZERO
					player.head.rotation.y = atan2(out.x, out.z)
					player.camera.rotation.x = 0.0
					Input.action_press("forward")
				for j in 8:
					at_frame[tk + 20 + j * 28] = func(): Input.action_press("jump")
					at_frame[tk + 24 + j * 28] = func(): Input.action_release("jump")
				at_frame[tk + 250] = func():
					Input.action_release("forward")
					var up: float = player.global_position.y - 1.0 - foot.y
					var past: float = -(player.global_position - foot).dot(out)
					var ok := up > h - 0.3 and past > 0.3
					print("RUBBLE climb %d %s: feet %.2f of %.1f m up, %.1f m past the edge" % [k, "ok" if ok else "FAILED", up, h, past])
			# and each fallen pier's heap, up onto its stump
			var t1: int = t0 + n_heap * 260
			for k in rb.collapse_spots.size():
				var cs: Array = rb.collapse_spots[k]
				var pf: Vector3 = cs[0]
				var inn: Vector3 = cs[1]
				var hh: float = cs[2]
				var tk: int = t1 + k * 260
				var st := {"top": false}
				at_frame[tk] = func():
					player.global_position = pf + inn * 5.0 + Vector3.UP * 1.1
					player.velocity = Vector3.ZERO
					player.head.rotation.y = atan2(inn.x, inn.z)
					player.camera.rotation.x = 0.0
					Input.action_press("forward")
					print("    stump %d at %s, into %s, player put at %s" % [k, str(pf.snapped(Vector3.ONE * 0.1)), str(inn.snapped(Vector3.ONE * 0.01)), str(player.global_position.snapped(Vector3.ONE * 0.1))])
				for j in 8:
					at_frame[tk + 20 + j * 28] = func():
						if not st.top:
							Input.action_press("jump")
					at_frame[tk + 24 + j * 28] = func(): Input.action_release("jump")
				for fr in range(tk + 22, tk + 236, 2):          # (as a player would: stop once on top of the stump)
					if not at_frame.has(fr):
						at_frame[fr] = func():
							var d0 := Vector2(player.global_position.x - pf.x, player.global_position.z - pf.z).length()
							if d0 < 0.45 and player.global_position.y - 1.0 - pf.y > hh - 0.4:
								Input.action_release("forward")
								st.top = true
								player.velocity.x = 0.0                  # (a player lets go and stops)
								player.velocity.z = 0.0
				at_frame[tk + 236] = func(): Input.action_release("forward")
				at_frame[tk + 250] = func():
					var up: float = player.global_position.y - 1.0 - pf.y
					var d := Vector2(player.global_position.x - pf.x, player.global_position.z - pf.z).length()
					var ok := up > hh - 0.35 and d < 1.0
					print("RUBBLE stump %d %s: feet %.2f of %.2f m up, %.2f m from its middle" % [k, "ok" if ok else "FAILED", up, hh, d])
					if not ok:
						var spc: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
						var fdir := -inn
						var feet: Vector3 = player.global_position + Vector3.DOWN * 1.0
						for hgt: float in [0.1, 0.5, 1.0, 1.5, 2.0]:
							var q := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * hgt, feet + Vector3.UP * hgt + fdir * 2.0, 1)
							q.exclude = [player.get_rid()]
							var hit: Dictionary = spc.intersect_ray(q)
							if not hit.is_empty():
								var col: Node = hit.collider
								var own = col.shape_owner_get_owner(col.shape_find_owner(hit.shape)) if col is CollisionObject3D else null
								print("    at +%.1f m: blocked %.2f m ahead by %s (%s) normal %s" % [hgt, feet.distance_to(hit.position) , String(own.name) if own else "?", str(own.shape.get_class()) if own else "", str(Vector3(hit.normal).snapped(Vector3.ONE * 0.01))])
				at_frame[tk + 252] = func(): get_viewport().get_texture().get_image().save_png("/tmp/stump_fail_%d.png" % k)
			end_frame = t1 + rb.collapse_spots.size() * 260 + 20
			return
		if scenario == "ruinclimb":
			var rb = dg.ruin_builder
			# walk the player up every hallway flight and every terrace stair (holding forward,
			# facing up the climb) and report any that stall before the top
			var tests := []
			for l in rg.links:
				for f in l.flights:
					var len_f: float = f.steps * f.run
					var lo_s: float = f.s0 if f.dir > 0 else f.s0 + len_f
					var hi_s: float = f.s0 + len_f if f.dir > 0 else f.s0
					var lo: Vector3 = RuinBuilder._along(l.path, lo_s - f.dir * 1.5)[0]
					var hi: Vector3 = RuinBuilder._along(l.path, hi_s + f.dir * 1.0)[0]
					tests.append(["hall %d-%d" % [l.a, l.b], lo, hi, l.path, lo_s - f.dir * 1.5, hi_s + f.dir * 1.0])
			for si in rg.spaces.size():
				var sp: Dictionary = rg.spaces[si]
				if sp.kind == "great":
					var ax := Vector3.RIGHT.rotated(Vector3.UP, -sp.angle)
					var ac := ax.cross(Vector3.UP)
					var split: float = sp.length * 0.5 - float(sp.tier_depth)
					var off: float = sp.width * 0.5 - float(sp.aisle)
					var vs := [-off + 3.6, off - 3.6] if String(sp.stairs) == "twin" else [0.0]
					for v in vs:
						if v in rb.stair_gaps.get("s%d" % si, []):
							print("CLIMB skip: great stair %d at %.1f is broken (a jump)" % [si, v])
							continue
						tests.append(["great stair", sp.center + ax * (split - 7.5) + ac * v, sp.center + ax * (split + 1.0) + ac * v + Vector3.UP * 3.0])
			print("CLIMB tests: ", tests.size())
			var t_i := [0]
			var res := []
			for k in tests.size():
				var t0f := 20 + k * 150
				at_frame[t0f] = func():
					var t: Array = tests[k]
					player.global_position = t[1] + Vector3.UP * 0.2
					player.velocity = Vector3.ZERO
					var to: Vector3 = t[2] - t[1]
					player.head.rotation.y = atan2(-to.x, -to.z)
					Input.action_press("forward")
				at_frame[t0f + 8] = func(): res.append(player.global_position.y)
				if tests[k].size() > 3:
					# steer along the hallway's curve as a player would (aim 1.5 m ahead on the path)
					for fr in range(t0f + 4, t0f + 136, 3):
						at_frame[fr] = func():
							var t: Array = tests[k]
							var pth: PackedVector3Array = t[3]
							var sa: float = t[4]
							var sb: float = t[5]
							var sgn := 1.0 if sb > sa else -1.0
							var best := sa
							var bd := INF
							var sv := sa
							while (sv - sb) * sgn <= 0.0:
								var q: Vector3 = RuinBuilder._along(pth, sv)[0]
								var dd := Vector2(q.x - player.global_position.x, q.z - player.global_position.z).length()
								if dd < bd:
									bd = dd
									best = sv
								sv += 0.25 * sgn
							var aim: Vector3 = RuinBuilder._along(pth, best + 1.5 * sgn)[0] - player.global_position
							if Vector2(aim.x, aim.z).length() > 0.2:
								player.head.rotation.y = atan2(-aim.x, -aim.z)
				at_frame[t0f + 140] = func():
					Input.action_release("forward")
					var t: Array = tests[k]
					var got: float = player.global_position.y - float(res[res.size() - 1])
					var need: float = t[2].y - t[1].y
					var reach := Vector2(player.global_position.x - t[2].x, player.global_position.z - t[2].z).length()
					var passed := Vector2(player.global_position.x - t[1].x, player.global_position.z - t[1].z).length() >= Vector2(t[2].x - t[1].x, t[2].z - t[1].z).length() - 0.5
					var ok := got >= need - 0.5 and passed            # (reaching the top or going on up the next flight)
					print("CLIMB %s %s: climbed %.1f of %.1f m, %.1f m short of the top%s" % [t[0], "ok" if ok else "STALLED", got, need, 0.0 if passed else reach, "" if ok else " at " + str(player.global_position.snapped(Vector3.ONE * 0.1))])
					if not ok:
						player.camera.rotation.x = deg_to_rad(-20)
						var fdir: Vector3 = -player.head.global_transform.basis.z
						fdir.y = 0.0
						fdir = fdir.normalized()
						var spc: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
						var feet: Vector3 = player.global_position + Vector3.DOWN * 0.9
						for h: float in [0.05, 0.25, 0.5, 1.0]:
							var q := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * h, feet + Vector3.UP * h + fdir * 1.2, 1)
							q.exclude = [player.get_rid()]
							var hit: Dictionary = spc.intersect_ray(q)
							if not hit.is_empty():
								var col: Node = hit.collider
								var shape_i: int = hit.shape
								var owner_node = col.shape_owner_get_owner(col.shape_find_owner(shape_i)) if col is CollisionObject3D else null
								print("    blocked at +%.2f m by %s/%s (%s) normal %s dist %.2f" % [h, col.get_parent().name, col.name, String(owner_node.name) if owner_node else "?", str(Vector3(hit.normal).snapped(Vector3.ONE * 0.01)), feet.distance_to(hit.position)])
								if h < 0.1 and owner_node is CollisionShape3D and owner_node.shape is ConcavePolygonShape3D:
									var fc: PackedVector3Array = owner_node.shape.get_faces()
									var xf: Transform3D = owner_node.global_transform
									var hp: Vector3 = hit.position
									for ti in range(0, fc.size(), 3):
										var va: Vector3 = xf * fc[ti]
										var vb: Vector3 = xf * fc[ti + 1]
										var vc: Vector3 = xf * fc[ti + 2]
										var cen := (va + vb + vc) / 3.0
										if cen.distance_to(hp) < 1.0:
											var nn := (vb - va).cross(vc - va).normalized()
											print("      tri ny=%.2f  %s %s %s" % [absf(nn.y), str(va.snapped(Vector3.ONE * 0.01)), str(vb.snapped(Vector3.ONE * 0.01)), str(vc.snapped(Vector3.ONE * 0.01))])
									var lk = null
									for l in rg.links:
										if "hall %d-%d" % [l.a, l.b] == String(tests[k][0]):
											lk = l
									if lk != null:
										for pp: Vector3 in lk.path:
											if Vector2(pp.x - hp.x, pp.z - hp.z).length() < 3.0:
												print("      path ", pp.snapped(Vector3.ONE * 0.01))
										print("      flights ", lk.flights)
						var dq := PhysicsRayQueryParameters3D.create(player.global_position, player.global_position + Vector3.DOWN * 3.0, 1)
						dq.exclude = [player.get_rid()]
						var dh: Dictionary = spc.intersect_ray(dq)
						if not dh.is_empty():
							print("    standing on %s/%s at y %.2f normal %s" % [dh.collider.get_parent().name, dh.collider.name, dh.position.y, str(Vector3(dh.normal).snapped(Vector3.ONE * 0.01))])
				at_frame[t0f + 145] = func():
					get_viewport().get_texture().get_image().save_png("/tmp/climb_%02d.png" % k)
			end_frame = 40 + tests.size() * 150
			return
		if scenario == "ruinperf":
			# rendering cost at a few spots (draw calls, objects, triangles, lights): start room,
			# a middle room, the exit room, each looking at its first doorway
			var spots := [rg.start, rg.spaces.size() / 2, rg.exit, rg.start]
			for k in spots.size():
				var sp: Dictionary = rg.spaces[spots[k]]
				var d: Vector3 = sp.doors[0].pos if not sp.doors.is_empty() else sp.center + Vector3.FORWARD
				if k == 3:                                   # straight down at the floor: almost nothing in view
					shots.append([sp.center, sp.center + Vector3(0.01, -5.0, 0)])
				else:
					shots.append([sp.center + (sp.center - d).normalized() * 3.0, d + Vector3.UP * 1.5])
			for k in spots.size():
				at_frame[29 + k * 12 - 1] = func():
					var lights := 0
					for n in dg.find_children("*", "OmniLight3D", true, false):
						if n.is_visible_in_tree():
							lights += 1
					print("PERF spot=%d draws=%d objects=%d tris=%d lights=%d" % [k,
						Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
						Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
						Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), lights])
		if scenario == "ruintorch":
			# close up on a few wall torches, in game lighting
			var n_t := 0
			for t in dg.ruin_builder.torches:
				if n_t >= 4:
					break
				var on: Vector3 = t[0]
				var out: Vector3 = t[1]
				var side := out.cross(Vector3.UP)
				shots.append([on + out * 2.0 + side * 0.8, on + Vector3.UP * (float(t[2]) - 0.35)])
				n_t += 1
		if scenario == "ruinreview":
			# one view of each new collapse (great halls, caverns): roof off, plain light, no fog
			dg.ruin_builder.roof.visible = false
			var sun := DirectionalLight3D.new()
			sun.light_energy = 1.2
			sun.rotation = Vector3(deg_to_rad(-55), deg_to_rad(30), 0)
			dg.add_child(sun)
			var we = dg.get_node_or_null("WorldEnvironment")
			if we:
				we.environment.fog_enabled = false
				we.environment.volumetric_fog_enabled = false
				we.environment.ambient_light_energy = 1.5
			for r in dg.ruin_builder.review_spots:
				print("REVIEW %02d %s" % [shots.size(), r[0]])
				shots.append([r[1], r[2]])
		if scenario == "ruingreat":
			# cut-away inspection: roof hidden, daylight, no fog, looking down from above
			var cut := OS.get_environment("NOCUT") == ""
			dg.ruin_builder.roof.visible = not cut
			var sun := DirectionalLight3D.new()
			sun.visible = cut
			sun.light_energy = 1.2
			sun.rotation = Vector3(deg_to_rad(-55), deg_to_rad(30), 0)
			dg.add_child(sun)
			var we = dg.get_node_or_null("WorldEnvironment")
			if we and cut:
				we.environment.fog_enabled = false
				we.environment.volumetric_fog_enabled = false
				we.environment.ambient_light_energy = 1.5
			var look_kind: String = Game.ruin_force_kind if Game.ruin_force_kind != "" else "great"
			for sp in rg.spaces:
				if sp.kind != look_kind:
					continue
				var ax := Vector3.RIGHT.rotated(Vector3.UP, -sp.angle)
				var ac := ax.cross(Vector3.UP)
				var c: Vector3 = sp.center
				var hl: float = sp.get("length", 20.0) * 0.5
				var hw: float = sp.get("width", 20.0) * 0.5
				shots.append([c - ax * (hl - 3.0) + ac * 2.0, c + ax * 4.0 + Vector3.UP * 1.0])            # down the room
				shots.append([c - ax * (hl - 6.0) + ac * (hw - 1.5), c + ax * 2.0 - ac * 2.0])             # from a side wall
				shots.append([c + ax * (hl - 3.0) - ac * 2.0, c - ax * 4.0 + Vector3.UP * 1.0])            # back the other way
				if look_kind == "nave":
					var e := float(sp.get("mezz", 0))
					print("NAVE mezz=%d doors=%s" % [int(e), str(sp.doors.map(func(d): return "%s%s" % [str(snapped((d.pos - c).dot(ax), 0.1)) + "/" + str(snapped((d.pos - c).dot(ac), 0.1)), " up" if d.get("upper", false) else ""]))])
					if e != 0.0 and OS.get_environment("UPDOOR") != "":
						shots.clear()
						for d in sp.doors:
							if d.get("upper", false) or OS.get_environment("UPDOOR") == "all":
								var nrm: Vector3 = d.normal
								shots.append([d.pos + nrm * 5.0 + Vector3.UP * 1.7, d.pos + Vector3.UP * 1.5])     # from the hallway
								shots.append([d.pos - nrm * 4.5 + Vector3.UP * 1.7, d.pos + Vector3.UP * 1.5])     # from the mezzanine
								shots.append([d.pos - nrm * 1.0 + (nrm.cross(Vector3.UP)) * 2.5 + Vector3.UP * 1.7, d.pos + nrm * 1.0 + Vector3.UP * 1.0])   # beside it, looking through
								shots.append([d.pos - nrm * 2.2 + Vector3.UP * 1.7, d.pos + Vector3.UP * 2.0])     # close, from inside
								if OS.get_environment("UPDOOR_ARCH") != "":
									shots.append([d.pos - nrm * 1.2 + Vector3.UP * 1.7, d.pos + Vector3.UP * 4.2])     # up at the arch, from just inside
									shots.append([d.pos - nrm * 0.6 + (nrm.cross(Vector3.UP)) * 1.0 + Vector3.UP * 1.0, d.pos - (nrm.cross(Vector3.UP)) * 1.0 + Vector3.UP * 3.6])   # across, up under it
					elif e != 0.0:
						shots.clear()
						shots.append([c - ax * e * (hl - 2.5) + Vector3.UP * 1.7, c + ax * e * hl + Vector3.UP * 4.0])     # toward the stair and its doors
						shots.append([c + ax * e * (hl - 3.0) + Vector3.UP * 5.6, c - ax * e * hl + Vector3.UP * 1.5])    # from the mezzanine back down
					shots.append([c - ac * (hw - 4.0) + Vector3.UP * 1.7, c + ac * hw + Vector3.UP * 2.5])              # at the side wall (alcoves)
				if look_kind == "pit":
					shots.clear()
					var ent = null
					for d in sp.doors:
						var nrm: Vector3 = d.normal
						shots.append([d.pos + nrm * 4.0 + Vector3.UP * 1.7, c + Vector3.UP * 3.0])                       # up a hallway to a doorway
						shots.append([d.pos - nrm * 0.6 + Vector3.UP * 1.7, c + Vector3.UP * 0.5])                       # in it, looking down
					for rt in dg.ruin_builder.pit_routes:
						var tops: Array = rt[1]
						var pier: Vector3 = rt[2]
						shots.append([c + (c - pier).normalized() * 4.0 + Vector3.UP * 1.7, (tops[2][0] as Vector3) + Vector3.UP * 0.5])   # from the floor at the climb
						shots.append([(tops[2][0] as Vector3) + Vector3.UP * 1.9, (tops[0][0] as Vector3) + Vector3.UP * 1.0])           # from platform 1 to the way out
					shots.append([c + Vector3.UP * (float(sp.height) - 2.0) + Vector3(0.5, 0, 0.5), c])                                     # from up under the dome
				if look_kind == "chasm":
					shots.append([c - ax * 10.5 + ac * 4.0 + Vector3.UP * 0.2, c + Vector3.DOWN * 6.0])     # at the edge, down into it
					shots.append([c - ax * 9.0 + ac * (hw - 1.2), c + ax * 6.0 + ac * (hw - 1.2)])         # along a gallery
					var g2: float = float(sp.gap) * 0.5
					for sd in sp.get("chasm_ledges", {}):                                                   # along each ledge path, from both ends
						for e: float in [-1.0, 1.0]:
							shots.append([c + ax * e * (g2 + 2.5) + ac * sd * (hw - 3.5) + Vector3.UP * 0.6, c - ax * e * (g2 * 0.1) + ac * sd * hw + Vector3.UP * 1.0])
						shots.append([c + ac * -sd * (hw - 3.0) + Vector3.UP * 0.5, c + ac * sd * hw + Vector3.UP * 1.5])                # straight across at it
				break
			for sp in rg.spaces:
				if sp.kind != "great" or look_kind != "great":
					continue
				var ax := Vector3.RIGHT.rotated(Vector3.UP, -sp.angle)
				var ac := ax.cross(Vector3.UP)
				var hl: float = sp.length * 0.5
				var split: float = hl - float(sp.tier_depth)
				var c: Vector3 = sp.center
				shots.append([c - ax * (hl - 2.5), c + ax * split + Vector3.UP * 3.0])                       # from the low end at the stair
				shots.append([c - ax * (hl - 3.0) + ac * 4.0, c + ax * 2.0 + Vector3.UP * 9.0])                # up into the vault
				shots.append([c + ax * (split + 4.0) + Vector3.UP * 3.0, c - ax * hl + Vector3.UP * 1.0])     # from the terrace, back down
				shots.append([c + ax * (split - 2.0) + ac * (float(sp.width) * 0.5 - 5.0), c + ax * (split - 2.0) + ac * float(sp.width) * 0.5 + Vector3.UP * 7.0])   # a window
		if scenario == "ruincave":
			# straight up at every nave's caved-in bay
			for sp in rg.spaces:
				if sp.kind != "nave":
					continue
				var ax := Vector3.RIGHT.rotated(Vector3.UP, -sp.angle)
				for sh0 in dg.ruin_builder.shafts:
					var top: Vector3 = sh0[0]
					if Vector2(top.x - sp.center.x, top.z - sp.center.z).length() < float(sp.radius):
						shots.append([Vector3(top.x, sp.center.y, top.z) - ax * 5.0, top + ax * 1.5])
		if scenario == "ruinceil":
			# no lamp: looking up past the room's own torches at every ceiling, then up a hallway
			for sp in rg.spaces:
				var d: Vector3 = sp.doors[0].pos if not sp.doors.is_empty() else sp.center + Vector3.FORWARD
				var inn: Vector3 = (sp.center - d).normalized()
				shots.append([sp.center - inn * float(sp.radius) * 0.3, sp.center + inn * float(sp.radius) * 0.6 + Vector3.UP * float(sp.height) * 0.8])
			for l in rg.links:
				if shots.size() >= 10:
					break
				var pth: PackedVector3Array = l.path
				shots.append([pth[pth.size() / 2 - 2], pth[pth.size() / 2 + 2] + Vector3.UP * 3.5])
		if scenario == "ruinvault":
			# straight up at each nave's vault from the middle, then at its outer walls (alcoves)
			for sp in rg.spaces:
				if sp.kind != "nave":
					continue
				var ax := Vector3.RIGHT.rotated(Vector3.UP, -sp.angle)
				var ac := ax.cross(Vector3.UP)
				shots.append([sp.center + ax * 2.0, sp.center + ax * 9.0 + Vector3.UP * 9.0])
				shots.append([sp.center + ac * 1.0, sp.center + ac * 6.0 + Vector3.UP * 7.0])
				for ins in sp.get("insets", []):
					var w := Vector3(ins[0].x, sp.center.y, ins[0].y)
					var inn: Vector3 = (sp.center - w).normalized()
					shots.append([w + inn * 5.0 + ax.cross(Vector3.UP) * 0.0, w + Vector3.UP * 2.0])
					break
		if scenario == "ruinarch":
			# look up at nave arcades from the aisle and the middle (lamp at camera, inspection only)
			var lamp2 := OmniLight3D.new()
			lamp2.omni_range = 22.0
			lamp2.light_energy = 3.0
			player.add_child(lamp2)
			lamp2.position = Vector3(0, 1.6, 0)
			for sp in rg.spaces:
				if sp.kind != "nave":
					continue
				var ax := Vector3.RIGHT.rotated(Vector3.UP, -sp.angle)
				var ac := ax.cross(Vector3.UP)
				shots.append([sp.center + ac * 1.0, sp.center + ac * 6.0 + ax * 2.1 + Vector3.UP * 4.0])
				shots.append([sp.center - ac * 1.0 + ax * 3.0, sp.center - ac * 6.0 + ax * 7.0 + Vector3.UP * 4.0])
		if scenario == "ruinlit":
			# close looks at cavern doorways and walls, with a lamp at the camera (inspection only)
			var lamp := OmniLight3D.new()
			lamp.omni_range = 18.0
			lamp.light_energy = 2.5
			player.add_child(lamp)
			lamp.position = Vector3(0, 1.6, 0)
			for sp in rg.spaces:
				if sp.kind != "cavern":
					continue
				for d in sp.doors:
					var n: Vector3 = d.normal
					var t := n.cross(Vector3.UP)
					shots.append([d.pos - n * 6.0, d.pos])
					shots.append([d.pos - n * 4.0 + t * 3.0, d.pos - t * 3.0])
		if scenario == "ruindoors":
			# built rooms' doorways from inside: the threshold and jamb bases, then the arch's top
			var lamp3 := OmniLight3D.new()
			lamp3.omni_range = 14.0
			lamp3.light_energy = 2.2
			player.add_child(lamp3)
			lamp3.position = Vector3(0, 1.6, 0)
			if OS.get_environment("JOIN_SHOTS") != "":
				for l in rg.links:                         # thick doorways, looking through from each side
					if not l.get("join", false) or shots.size() >= 8:
						continue
					var na: Vector3 = l.da.normal
					shots.append([Vector3(l.da.pos) - na * 7.0 + Vector3.UP * 1.7, Vector3(l.db.pos) + na * 6.0 + Vector3.UP * 1.4])
					var nb: Vector3 = l.db.normal
					shots.append([Vector3(l.db.pos) - nb * 4.0 + nb.cross(Vector3.UP) * 2.5 + Vector3.UP * 1.7, Vector3(l.db.pos) + Vector3.UP * 2.5])
			for sp in rg.spaces:
				if OS.get_environment("JOIN_SHOTS") != "":
					break
				if OS.get_environment("DOOR_WIDE") != "" and sp.kind == OS.get_environment("DOOR_WIDE"):
					for d in sp.doors:                    # the whole doorway and the wall over it
						shots.append([d.pos - Vector3(d.normal) * 7.0 + Vector3.UP * 1.6, d.pos + Vector3.UP * 3.5])
					continue
				if sp.kind == "cavern" or shots.size() >= 12 or OS.get_environment("DOOR_WIDE") != "":
					continue
				for d in sp.doors:
					var n: Vector3 = d.normal
					var t := n.cross(Vector3.UP)
					shots.append([d.pos - n * 2.6 + t * 1.6, d.pos + t * 1.7 - n * 0.3 + Vector3.UP * 0.3])
					shots.append([d.pos - n * 2.6 - t * 1.6, d.pos - t * 1.7 - n * 0.3 + Vector3.UP * 0.3])
					break
		if scenario == "ruinstairs":
			# each hallway flight from its foot looking up, and from its top looking down (with a lamp)
			var lamp2 := OmniLight3D.new()
			lamp2.omni_range = 14.0
			lamp2.light_energy = 2.0
			player.add_child(lamp2)
			lamp2.position = Vector3(0, 1.6, 0)
			var nfl := 0
			for l in rg.links:
				for f in l.flights:
					nfl += 1
					var len_f: float = f.steps * f.run
					var lo_s: float = f.s0 if f.dir > 0 else f.s0 + len_f
					var hi_s: float = f.s0 + len_f if f.dir > 0 else f.s0
					var lo: Vector3 = RuinBuilder._along(l.path, lo_s - f.dir * 2.5)[0]
					var hi: Vector3 = RuinBuilder._along(l.path, hi_s)[0]
					shots.append([lo, hi])
					if shots.size() < 12:
						shots.append([RuinBuilder._along(l.path, hi_s + f.dir * 1.5)[0] + Vector3.UP * 0.4, RuinBuilder._along(l.path, lo_s)[0]])
			print("  flights: ", nfl)
		for sp in ([] if scenario in ["ruinlit", "ruinarch", "ruinstairs", "ruindoors", "ruinvault", "ruinceil", "ruincave", "ruingreat", "ruintorch", "ruinperf", "ruinclimb", "ruinreview"] else rg.spaces):
			var d: Vector3 = sp.doors[0].pos if not sp.doors.is_empty() else sp.center + Vector3.FORWARD
			var from: Vector3 = sp.center + (sp.center - d).normalized() * float(sp.radius) * 0.45
			shots.append([from, d])
		for l in ([] if scenario in ["ruinlit", "ruinarch", "ruinstairs", "ruindoors", "ruinvault", "ruinceil", "ruincave", "ruingreat", "ruintorch", "ruinperf", "ruinreview"] else rg.links):
			var pth: PackedVector3Array = l.path
			shots.append([pth[pth.size() / 2 - 2], pth[pth.size() / 2 + 3]])
		for i in shots.size():
			var sh: Array = shots[i]
			at_frame[20 + i * 12] = func():
				player.global_position = sh[0] + Vector3(0, 0.1, 0)
				player.velocity = Vector3.ZERO
				var dgx = get_tree().get_first_node_in_group("Dungeon")
				if dgx and dgx.has_method("_ruin_lod_tick"):
					dgx._ruin_lod_tick()                     # (teleporting: refresh room detail at once)
				var to: Vector3 = sh[1] - sh[0]
				player.head.rotation.y = atan2(-to.x, -to.z)
				player.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length()) if scenario in ["ruinarch", "ruindoors", "ruinvault", "ruinceil", "ruincave", "ruingreat", "ruintorch", "ruinperf", "ruinreview"] else deg_to_rad(8)
			at_frame[29 + i * 12] = func(): get_viewport().get_texture().get_image().save_png("/tmp/ruin_%02d.png" % i)
		end_frame = 40 + shots.size() * 12
		return
	if scenario.begins_with("all:"):
		# every attack of one head: chain (held), then dash, slide, air and down openers
		Game.force_equip("head", scenario.substr(4), 1)
		_enemy(base + fwd * 2.2)
		presses = [40]
		hold_until = 40 + 200
		actions = [[260, "sprint", true], [261, "sprint", false], [263, "attack", true], [264, "attack", false],
			[330, "forward", true], [334, "slide", true], [340, "attack", true], [341, "attack", false],
			[380, "slide", false], [381, "forward", false],
			[420, "jump", true], [424, "attack", true], [425, "attack", false], [440, "jump", false],
			[520, "jump", true], [540, "jump", false]]
		at_frame = {521: func(): player.camera.rotation.x = deg_to_rad(-60),
			526: func(): Input.action_press("attack"), 527: func(): Input.action_release("attack"),
			600: func(): player.camera.rotation.x = deg_to_rad(-6)}
		end_frame = 640
		return
	match scenario:
		"open":
			_enemy(base + fwd * 1.9)
			presses = [40, 62, 84]
		"chain_slow":
			_enemy(base + fwd * 1.9)
			presses = [40, 110, 180]
			end_frame = 260
		"crowd":
			_enemy(base + fwd * 1.9 + right * 1.1)
			_enemy(base + fwd * 2.0)
			_enemy(base + fwd * 1.8 - right * 1.1)
			presses = [40, 62, 84]
		"wall_close":
			# a wall right in your face, no enemy: the swing should glance off it
			_wall(base + fwd * 0.9, best_yaw)
			presses = [40, 62]
		"wall_behind":
			# an enemy in reach with a wall just behind it: the enemy must take the hit
			_enemy(base + fwd * 1.7)
			_wall(base + fwd * 2.5, best_yaw)
			presses = [40, 62, 84]
		"wall_side":
			# a wall close on the right (where the chop starts), enemy dead ahead
			_wall(base + right * 0.75 + fwd * 0.6, best_yaw + PI * 0.5)
			_enemy(base + fwd * 1.9)
			presses = [40, 62, 84]
		"hold":
			# press once and keep holding: the full chain plays once, then stops
			_enemy(base + fwd * 1.9)
			presses = [40]
			hold_until = 40 + 150
			end_frame = 240
		"move":
			# walk, jump, dash, slide, then dash into a wall
			actions = [[20, "forward", true], [110, "jump", true], [111, "jump", false],
				[185, "sprint", true], [186, "sprint", false],
				[215, "slide", true], [265, "slide", false], [285, "forward", false],
				[331, "forward", true], [332, "sprint", true], [333, "sprint", false], [370, "forward", false]]
			at_frame = {320: func():
				_wall(player.global_position + _flat_fwd() * 2.6, player.head.rotation.y)}
			end_frame = 420
		"res":
			# the same view rendered at three world resolutions, one screenshot each
			_enemy(base + fwd * 3.0 + _right() * 0.6)
			end_frame = 120
			var sizes := [Vector2i(480, 270), Vector2i(640, 360), Vector2i(960, 540)]
			for i in sizes.size():
				var sz: Vector2i = sizes[i]
				at_frame[40 + i * 20] = func(): _set_res(sz)
				at_frame[50 + i * 20] = func():
					get_viewport().get_texture().get_image().save_png("/tmp/res_%dx%d.png" % [sz.x, sz.y])
		"shot":
			# one screenshot of the normal view, for checking the look
			_enemy(base + fwd * 3.0 + _right() * 0.6)
			at_frame[150] = func(): get_viewport().get_texture().get_image().save_png("/tmp/shot.png")
			end_frame = 160
		"hafts3d":
			# iron and crystal shafts on a short and a long head, one screenshot each
			_enemy(base + fwd * 3.0 + _right() * 0.6)
			var combos := [["hatchet", "iron"], ["hatchet", "crystal"], ["maul", "iron"], ["maul", "crystal"]]
			for i in combos.size():
				var c: Array = combos[i]
				at_frame[40 + i * 30] = func(): Game.force_equip("head", c[0], 1); Game.force_equip("haft", c[1], 1)
				at_frame[60 + i * 30] = func(): get_viewport().get_texture().get_image().save_png("/tmp/hf3d_%d.png" % i)
			end_frame = 40 + combos.size() * 30 + 10
		"heads3d":
			# every 3D head at rest, one screenshot each
			_enemy(base + fwd * 3.0 + _right() * 0.6)
			var hs := ["hatchet", "pick", "maul", "spear", "sickle"]
			for i in hs.size():
				var h: String = hs[i]
				at_frame[40 + i * 30] = func(): Game.force_equip("head", h, 1)
				at_frame[60 + i * 30] = func(): get_viewport().get_texture().get_image().save_png("/tmp/h3d_%s.png" % h)
			end_frame = 40 + hs.size() * 30 + 10
		"shots3d":
			# the hatchet at rest and through its held chain, a screenshot every few frames
			Game.force_equip("head", "hatchet", 1)
			_enemy(base + fwd * 2.2)
			presses = [100]
			hold_until = 100 + 120
			for i in 12:
				var f := 96 + i * 6
				at_frame[f] = func(): get_viewport().get_texture().get_image().save_png("/tmp/w3d_%02d.png" % i)
			end_frame = 180
		"mouse":
			# turn sensitivity check: the same mouse motion should turn you the same amount at any render size
			at_frame[20] = func():
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				var y0: float = player.head.rotation.y
				var ev := InputEventMouseMotion.new()
				ev.relative = Vector2(40, 0)
				Input.parse_input_event(ev)
				await get_tree().process_frame
				await get_tree().process_frame
				print("TURN %.5f" % (player.head.rotation.y - y0))
			end_frame = 40
		"maul":
			# a head without a combo keeps the old single swing
			Game.force_equip("head", "maul", 1)
			_enemy(base + fwd * 1.9)
			presses = [40, 62, 84]
		"idle":
			presses = []
			end_frame = 60


func _right() -> Vector3:
	var f := _flat_fwd()
	return Vector3(-f.z, 0.0, f.x)


func _set_res(sz: Vector2i) -> void:
	var vp := get_tree().current_scene.get_node("WorldView/WorldViewport") as SubViewport
	vp.size = sz
	player.viewmodel.scale = Vector2.ONE * (sz.x / 480.0)   # weapon poses are in 480x270 pixels


func _flat_fwd() -> Vector3:
	var f: Vector3 = -player.head.global_transform.basis.z
	f.y = 0.0
	return f.normalized()


func _enemy(pos: Vector3) -> void:
	var dungeon := get_tree().get_first_node_in_group("Dungeon")
	var e: Enemy = load("res://scenes/enemies/opalbuster.tscn").instantiate()
	dungeon.entities.add_child(e)
	e.global_position = pos + Vector3.UP * 0.05
	e.health_component.MaxHealth = 100000.0
	e.health_component.health = 100000.0
	e.attack_timer = 9999.0
	e.state_machine.process_mode = Node.PROCESS_MODE_DISABLED
	enemies.append(e)


func _wall(pos: Vector3, yaw: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 3.0, 0.3)
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	mesh.mesh = bm
	body.add_child(mesh)
	get_tree().current_scene.add_child(body)
	body.global_position = Vector3(pos.x, player.global_position.y, pos.z)
	body.rotation.y = yaw


func _press(action: String) -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	return ev



## A test course high above the level for movement feel: step up a low lip, dash up a
## higher one, stand just past an edge, drop off cleanly beyond it (also landing on one,
## and being pulled up when pushing back), slip past the corner of a lintel when jumping,
## and the landing shadow.
func _block(c: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	b.add_child(mi)
	get_tree().current_scene.add_child(b)
	b.global_position = c


func _feel_course() -> void:
	const Y := 200.0
	_block(Vector3(520, Y - 0.5, 0), Vector3(80, 1, 40))                  # ground, top at Y
	_block(Vector3(500, Y + 0.125, -9), Vector3(4, 0.25, 16))             # A: 0.25 m lip
	_block(Vector3(510, Y + 0.2, -9), Vector3(4, 0.4, 16))                # B/C: 0.4 m lip
	_block(Vector3(520, Y + 1.5, 0), Vector3(4, 3, 4))                    # D/E: a 3 m block, edges at z = +-2
	_block(Vector3(535.35 + 0.0, Y + 2.6 + 0.25, 0), Vector3(10, 0.5, 4)) # F: lintel, bottom 2.6 m up, edge at x = 530.35
	var st := {}
	var put := func(p: Vector3, yaw: float) -> void:
		player.global_position = p
		player.velocity = Vector3.ZERO
		player.head.rotation.y = yaw
	at_frame[0] = func():
		for e in get_tree().get_nodes_in_group("Enemy"):
			e.queue_free()
	# A: walk into a 0.25 m lip
	at_frame[10] = func():
		put.call(Vector3(500, Y + 1.0, 1.5), 0.0)
		Input.action_press("forward")
	at_frame[70] = func():
		Input.action_release("forward")
		print("FEEL A walk up a 0.25 m lip: feet at %+.2f m (want +0.25)" % (player.global_position.y - 1.0 - Y))
	# B: walk into a 0.4 m lip (should stop)
	at_frame[80] = func():
		put.call(Vector3(510, Y + 1.0, 1.5), 0.0)
		Input.action_press("forward")
	at_frame[140] = func():
		print("FEEL B walk into a 0.4 m lip: feet at %+.2f m (want +0.00: too high to walk)" % (player.global_position.y - 1.0 - Y))
		put.call(Vector3(510, Y + 1.0, 3.0), 0.0)
	# C: dash into it
	at_frame[150] = func():
		Input.action_press("sprint")
	at_frame[151] = func():
		Input.action_release("sprint")
	at_frame[200] = func():
		Input.action_release("forward")
		print("FEEL C dash into a 0.4 m lip: feet at %+.2f m (want +0.40)" % (player.global_position.y - 1.0 - Y))
	# D: standing 0.30 m past an edge: should stay put
	at_frame[210] = func():
		put.call(Vector3(520, Y + 3.0 + 1.0 + 0.02, 2.30), 0.0)
	at_frame[260] = func():
		print("FEEL D 0.30 m past an edge, no input: feet at %+.2f m (want +3.00, still standing), z %.2f" % [player.global_position.y - 1.0 - Y, player.global_position.z])
	# E: 0.42 m past the edge: should drop off cleanly and quickly
	at_frame[270] = func():
		put.call(Vector3(520, Y + 3.0 + 1.0 + 0.02, 2.42), 0.0)
		st["e0"] = frame
	for f in range(271, 330):
		at_frame[f] = func():
			if not st.has("e_off") and player.global_position.y - 1.0 - Y < 2.5:
				st["e_off"] = frame - int(st["e0"])
	at_frame[330] = func():
		print("FEEL E 0.42 m past an edge: dropped 0.5 m after %s frames (free fall takes about 19)" % str(st.get("e_off", "60+")))
	# E2: land on the edge from 1 m up, 0.40 m past it, no input
	at_frame[425] = func():
		put.call(Vector3(520, Y + 3.0 + 1.0 + 1.0, 2.40), 0.0)
		st["e2"] = frame
	for f in range(426, 500):
		at_frame[f] = func():
			if not st.has("e2_off") and player.global_position.y - 1.0 - Y < 2.4:
				st["e2_off"] = frame - int(st["e2"])
	at_frame[500] = func():
		print("FEEL E2 land on an edge 0.40 m past it: below the edge after %s frames; ended feet %+.2f m" % [str(st.get("e2_off", "75+")), player.global_position.y - 1.0 - Y])
	# E3: same, pushing back toward the ledge
	at_frame[510] = func():
		put.call(Vector3(520, Y + 3.0 + 1.0 + 1.0, 2.40), 0.0)
		Input.action_press("forward")
	at_frame[530] = func():
		Input.action_release("forward")
	at_frame[580] = func():
		print("FEEL E3 land on an edge 0.40 m past it, pushing toward it: feet %+.2f m (want +3.00: pulled up onto it)" % (player.global_position.y - 1.0 - Y))
	# F: jump with the lintel's corner 0.15 m into your head
	at_frame[590] = func():
		put.call(Vector3(530.0, Y + 1.0, 0.0), 0.0)
		st["top"] = 0.0
		st["mark"] = false
	at_frame[600] = func():
		Input.action_press("jump")
	for f in range(601, 670):
		at_frame[f] = func():
			if (frame - T0) % 8 == 0 and OS.has_environment("FEEL_TRACE"):
				print("   f%d x %.2f y %.2f vel %s floor %s ceil %s" % [frame - T0, player.global_position.x, player.global_position.y - 1.0 - Y, str(player.velocity.snapped(Vector3.ONE * 0.01)), player.is_on_floor(), player.is_on_ceiling()])
			st["top"] = maxf(float(st["top"]), player.global_position.y - 1.0 - Y)
			if player._land_mark != null and player._land_mark.visible:
				st["mark"] = true
	at_frame[630] = func():
		Input.action_release("jump")
	at_frame[670] = func():
		print("FEEL F jump under a lintel's corner: feet rose %.2f m (blocked would be about 0.30; clear about 1.0), now x %.2f" % [float(st["top"]), player.global_position.x])
		print("FEEL G landing mark shown while airborne: %s" % str(st["mark"]))
	# H: the void-fall safe spot is recorded in low rooms too (it used to need y above -1.5)
	at_frame[675] = func():
		var low: float = player.safe_min_y + 0.6
		_block(Vector3(600, low - 0.5, 0), Vector3(10, 1, 10))
		player._safe_pos = Vector3.ZERO
		put.call(Vector3(600, low + 1.02, 0), 0.0)
		st["low"] = low
	at_frame[720] = func():
		var sp: Vector3 = player._safe_pos
		print("FEEL H stood on ground at y %.1f (lowest room's floor %.1f): safe spot %s" % [float(st["low"]), player.safe_min_y + 1.5, ("recorded at y %.1f" % (sp.y - 1.0)) if sp != Vector3.ZERO else "NOT recorded"])
	# I: a look at the landing shadow in a real room, mid-jump, looking down
	at_frame[745] = func():
		var rg2: RuinGraph = get_tree().get_first_node_in_group("Dungeon").ruin
		var sp0: Dictionary = rg2.spaces[rg2.start]
		put.call(Vector3(sp0.center) + Vector3(2.5, 1.05, 2.5), 0.0)
		player.camera.rotation.x = -0.45
	at_frame[775] = func():
		Input.action_press("jump")
		Input.action_press("forward")
	at_frame[784] = func():
		get_viewport().get_texture().get_image().save_png("/tmp/feel_shadow.png")
	at_frame[792] = func():
		Input.action_release("jump")
		Input.action_release("forward")
	end_frame = 800
