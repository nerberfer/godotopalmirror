extends SceneTree
## Ambush checker (built for KAN-27): trigger every great-room ambush on many seeded floors and flag ambushers that end up
## inside geometry or stranded high above the floor they were meant to land on.
## Ambushes exist only on the old grid floors (`Game.ruin_floors = false`); the ruin generator that normal runs use
## has none, so this forces the grid generator. Exits 1 on any problem, or if no ambusher was checked at all.
## Env: QA_FLOORS="3,6,9,12"  QA_SEEDS=20
var _f := 0
var _queue: Array = []
var _inst: Node = null
var _d: Node = null
var _phase := ""
var _wait := 0
var _spawned: Array = []      # [enemy, cell, room, over_deck]
var _rooms: Array = []
var _cur := {}
var problems := 0
var checked := 0
var by_reason := {}

func _process(_dt: float) -> bool:
	_f += 1
	if _f < 3:
		return false
	if _queue.is_empty() and _phase == "":
		var floors := (OS.get_environment("QA_FLOORS") if OS.get_environment("QA_FLOORS") != "" else "3,6,9,12").split(",")
		var seeds := int(OS.get_environment("QA_SEEDS")) if OS.get_environment("QA_SEEDS") != "" else 20
		for fl in floors:
			for s in seeds:
				_queue.append([int(fl), 1000 + s])
		_phase = "next"
	if _wait > 0:
		_wait -= 1
		return false
	match _phase:
		"next":
			if _inst:
				_inst.queue_free()
				_inst = null
				_wait = 2
				_phase = "load"
				return false
			_phase = "load"
		"load":
			if _queue.is_empty():
				print("AMBUSH SUMMARY: %d ambushers checked, %d problems  %s" % [checked, problems, str(by_reason)])
				if checked == 0:
					print("AMBUSH FAIL: no ambusher was checked, so nothing was covered")
				quit(1 if problems > 0 or checked == 0 else 0)
				return true
			_cur = {"floor": _queue[0][0], "seed": _queue[0][1]}
			_queue.pop_front()
			var game = root.get_node("Game")
			game.sandbox = false
			game.ruin_floors = false      # ambushes live in the grid generator's great rooms
			game.new_run()
			game.floor_num = _cur.floor
			game.dev_run = true
			game.god = true
			_inst = load("res://scenes/game_root.tscn").instantiate()
			_d = _inst.get_node("WorldView/WorldViewport/Dungeon")
			_d.debug_seed = _cur.seed
			root.add_child(_inst)
			current_scene = _inst
			_wait = 40
			_phase = "ambush"
		"ambush":
			_phase = "next"     # if anything below errors, move on rather than retry forever
			_rooms = _d._ambush_left.keys()
			_spawned.clear()
			for i in _rooms:
				var rc = _d.gen.room_cells[i]
				var cells: Array = rc.keys() if rc is Dictionary else rc
				var mid: Vector2i = cells[cells.size() / 2]
				_d.player.global_position = _d._top_of(mid) + Vector3.UP * 1.2
				var before := {}
				for e in get_nodes_in_group("Enemy"):
					before[e] = true
				_d._ambush(i)
				for e in get_nodes_in_group("Enemy"):
					if not before.has(e):
						var p3: Vector3i = _d.grid.local_to_map(_d.grid.to_local(e.global_position))
						var cell := Vector2i(p3.x, p3.z)
						_spawned.append([e, cell, i, _d.deck_level.has(cell), (_d._top_of(cell) as Vector3).y])
			# park the player far away so nobody is fighting
			_d.player.global_position = Vector3(0, -200, 0)
			_d.player.set_physics_process(false)
			_wait = 120
			_phase = "check"
		"check":
			var space: PhysicsDirectSpaceState3D = _d.get_world_3d().direct_space_state
			for rec in _spawned:
				var e = rec[0]
				if not is_instance_valid(e):
					continue
				checked += 1
				var reason := ""
				var shape := SphereShape3D.new()
				shape.radius = 0.25
				var q := PhysicsShapeQueryParameters3D.new()
				q.shape = shape
				q.collision_mask = 1
				q.exclude = [e.get_rid()]
				q.transform = Transform3D(Basis.IDENTITY, e.global_position + Vector3.UP * 0.9)
				if not space.intersect_shape(q, 1).is_empty():
					reason = "inside_geometry"
				var floor_y: float = rec[4]
				var hover: float = 2.8 if e.get("flying") else 0.6
				if reason == "" and e.global_position.y > floor_y + hover + 0.8:
					# what's overhead of the cell it was meant to land on? (ceiling or deck underside)
					var w: Vector3 = _d._top_of(rec[1])
					var up := PhysicsRayQueryParameters3D.create(w + Vector3.UP * 0.4, w + Vector3.UP * 40.0, 1)
					up.exclude = [e.get_rid()]
					var hit := space.intersect_ray(up)
					var lid: float = hit.position.y if not hit.is_empty() else 999.0
					reason = "above_ceiling_or_deck" if e.global_position.y >= lid - 0.3 else "landed_on_higher_ground"
				if reason != "":
					problems += 1
					by_reason[reason] = by_reason.get(reason, 0) + 1
					var lay = _d.splits.get(rec[2])
					print("AMBUSH floor=%d seed=%d room=%d kind=%s cell=%s over_deck=%s enemy=%s y=%.1f floor_y=%.1f -> %s" % [
						_cur.floor, _cur.seed, rec[2], lay.kind if lay else "?", str(rec[1]), str(rec[3]),
						str(e.get("display_name")), e.global_position.y, floor_y, reason])
			_phase = "next"
	return false
