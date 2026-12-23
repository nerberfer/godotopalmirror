extends SceneTree
## Vault mechanics check, in the sandbox movement range's open field.
##   QA_CLASS=guardian (default):
##     duct_slide  run at a low ceiling (1.5 m) and slide under it: gets through?
##     duct_walk   run at it without sliding: should be stopped
##     ramp_run    run down a 2.3 m ramp: speed at the bottom
##     ramp_slide  slide down it: speed at the bottom
##     ramp_sled   slide down it while blocking (shield sled): speed at the bottom
##     chimney     two plates 2.2 m apart (a vault chimney): kick between them, max height
##   QA_CLASS=arcanist:
##     bolt_jump   jump, then fire Arcane Bolt straight down at the top: height gained
##     bolt_jump2  ... and a second bolt at the next top
##     blink_floor / blink_open / blink_wall  Blink aimed at the floor 4 m ahead, straight
##                 ahead into open air, and up at a 4 m wall 3 m away: where you end up
## Usage: QA_CLASS=guardian godot --headless --path . -s tools/qa/vault_moves_test.gd
var _f := 0
var _d: Node = null
var _p: Node = null
var _game: Node = null
var _scen: Array = []
var _cur := ""
var _t := 0.0
var _entry_speed := 0.0
var _failed := false
var _phase := "boot"
var _x := 0.0
var _floor_y := 0.0
var _base: Vector3
var _vmax := 0.0
var _ymax := 0.0
var _bolts := 0
var _geo: Array = []
var _side := 1
var _next_kick := 0.0
var _kicks := 0
var _max_kicks := 9
var _from := Vector3.ZERO
const O := Vector3(3000, 0, 3000)

func _physics_process(delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	match _phase:
		"boot":
			if _f == 3:
				var c := OS.get_environment("QA_CLASS")
				_game.player_class = c if c != "" else "guardian"
				_scen = ["bolt_jump", "bolt_jump2", "blink_floor", "blink_open", "blink_wall"] if _game.player_class == "arcanist" else ["duct_slide", "duct_walk", "ramp_run", "ramp_slide", "ramp_sled", "stairs_slide", "chimney"]
				_game.start_sandbox()
			if _f == 40:
				_d = get_first_node_in_group("Dungeon")
				_p = get_first_node_in_group("Player")
				_d.sandbox_movement_range()
				_game.god = false
				if _game.player_class == "arcanist":
					var items = load("res://scripts/Items/item_db.gd")
					_game.equipped.scroll1 = items.make_item("scroll", "blink", 0, 1)
					_game.recalc()
				_phase = "start"
		"start":
			if _scen.is_empty():
				quit(1 if _failed else 0)
				return true
			for g in _geo:
				if is_instance_valid(g):
					g.queue_free()
			_geo.clear()
			_cur = _scen.pop_front()
			_release_all()
			if _cur != "duct_walk":
				_x += 12.0          # (both duct runs use the same clear lane)
			_base = O + Vector3(-60.0 + _x, 0, -40)
			_p.velocity = Vector3.ZERO
			_p.stamina = _p._stamina_max()
			if _p.get("spell_charges") != null:
				_p.spell_charges = int(_game.stats.spell_charges)
			(_p.get_node("Head") as Node3D).rotation.y = 0.0     # look -z
			_p.camera.rotation.x = 0.0
			_t = 0.0
			_vmax = 0.0
			_entry_speed = 0.0
			_bolts = 0
			if _cur.begins_with("ramp") or _cur == "stairs_slide":
				# a 3x3 block 2.3 m tall, a ramp from its edge down 2.3 m over 4.5 m toward -z
				_geo.append(load("res://scripts/World/tall_room.gd").block(_d, _base + Vector3(0, 0, 0), Vector3(3, 2.3, 3)))
				_p.global_position = _base + Vector3(0, 2.3 + 1.05, 1.0)
			else:
				_p.global_position = _base + Vector3(0, 1.2, 0)
			_phase = "settle"
		"settle":
			_t += delta
			if _t > 0.4 and _p.is_on_floor() and absf(_p.velocity.y) < 0.1:
				_floor_y = _p.global_position.y - 1.0
				if _cur.begins_with("duct"):
					# ceiling block 1.5 m above the floor, 2.6 m deep, starting 6 m ahead
					_geo.append(load("res://scripts/World/tall_room.gd").block(_d, Vector3(_base.x, _floor_y + 1.5, _base.z - 7.3), Vector3(2.6, 1.8, 2.6)))
				if _cur == "chimney":
					var tr = load("res://scripts/World/tall_room.gd")
					for sx in [-1.25, 1.25]:
						_geo.append(tr.block(_d, Vector3(_base.x + sx, _floor_y, _base.z), Vector3(0.3, 6.0, 1.8)))
					_side = 1
					_next_kick = 0.0
					_kicks = 0
					_max_kicks = int(OS.get_environment("QA_KICKS")) if OS.get_environment("QA_KICKS") != "" else 9
				if _cur == "blink_wall":
					_geo.append(load("res://scripts/World/tall_room.gd").block(_d, Vector3(_base.x, _floor_y, _base.z - 3.5), Vector3(4.0, 4.0, 1.0)))
				if _cur == "stairs_slide":
					var tr = load("res://scripts/World/tall_room.gd")
					for tread in range(9):
						_geo.append(tr.block(_d, Vector3(_base.x, 0.0, _base.z - 1.75 - tread * 0.5), Vector3(3, 2.05 - tread * 0.23, 0.5)))
				elif _cur.begins_with("ramp"):
					var jp = load("res://scripts/World/jump_puzzle.gd").new()
					var before := _d.get_child_count()
					jp._ramp(_d, Vector3(_base.x, _floor_y, _base.z - 1.5), Vector3(_base.x, _floor_y - 2.3, _base.z - 1.5 - 4.5), 1.6, StandardMaterial3D.new())
					for k in range(before, _d.get_child_count()):
						_geo.append(_d.get_child(k))
				_ymax = _p.global_position.y
				_t = 0.0
				_phase = "run"
		"run":
			_t += delta
			var pos: Vector3 = _p.global_position
			_ymax = maxf(_ymax, pos.y)
			match _cur:
				"duct_slide", "duct_walk":
					Input.action_press("forward")
					if _cur == "duct_slide" and pos.z < _base.z - 4.4:
						Input.action_press("slide")
					if _t > 3.0:
						var through: bool = pos.z < _base.z - 8.8
						print("VAULT %-11s %s (reached %.1f m, ceiling spans 6.0-8.6 m)" % [_cur, "THROUGH" if through else "stopped", _base.z - pos.z])
						_phase = "start"
				"ramp_run", "ramp_slide", "ramp_sled", "stairs_slide":
					Input.action_press("forward")
					if pos.z < _base.z - 0.7 and _cur != "ramp_run":
						if _entry_speed == 0.0:
							_entry_speed = Vector2(_p.velocity.x, _p.velocity.z).length()
						Input.action_press("slide")
						if _cur == "ramp_sled":
							Input.action_press("block")
					if pos.z > _base.z - 6.0:
						_vmax = Vector2(_p.velocity.x, _p.velocity.z).length()
					if pos.z < _base.z - 5.8 or _t > 4.0:
						print("VAULT %-11s speed at the bottom %.1f m/s (run speed 6.2)" % [_cur, _vmax])
						if _cur in ["ramp_slide", "stairs_slide"]:
							var ok: bool = _p._sliding and _vmax > _entry_speed + 1.0 and _t < 4.0
							print("VAULT ", "PASS " if ok else "FAIL ", _cur, " remains sliding and gains speed (", _entry_speed, " -> ", _vmax, ")")
							_failed = _failed or not ok
						_phase = "start"
				"chimney":
					Input.action_press("right" if _side > 0 else "left")
					Input.action_release("left" if _side > 0 else "right")
					var touching: bool = _p._wall_normal() != Vector3.ZERO and not _p.is_on_floor()
					Input.action_release("jump")
					if _t < 0.1 or (_t > 0.2 and touching and _t >= _next_kick and _p.velocity.y < 0.6 and _kicks < _max_kicks):
						Input.action_press("jump")
						_next_kick = _t + 0.15
						if _t > 0.2:
							_side = -_side
							_kicks += 1
					if _t > 2.5:
						print("VAULT %-11s %d kicks, feet peaked %.2f m up (+ %.1f mantle = %.2f; chimney ledges are 3.4-3.6)" % [_cur, _kicks, _ymax - 1.0 - _floor_y, _p.MANTLE_REACH, _ymax - 1.0 - _floor_y + _p.MANTLE_REACH])
						_phase = "start"
				"blink_floor", "blink_open", "blink_wall":
					if _t > 0.2 and _bolts == 0:
						_p.camera.rotation.x = {"blink_floor": -0.4, "blink_open": 0.0, "blink_wall": 0.4}[_cur]
						_p.spell_idx = (_game.stats.spells as Array).find("blink")
						Input.action_press("block")
						_bolts = 1
						_from = pos
					elif _bolts == 1 and _t > 0.3:
						Input.action_release("block")
						var d: Vector3 = pos - _from
						print("VAULT %-11s moved %.1f m ahead, %+.1f m up" % [_cur, -d.z, d.y])
						_bolts = 2
					if _t > 0.8:
						_phase = "start"
				"bolt_jump", "bolt_jump2":
					if _t < 0.1:
						Input.action_press("jump")
					var want := 1 if _cur == "bolt_jump" else 2
					if _t > 0.15 and _bolts < want and _p.velocity.y < 0.3 and not _p.is_on_floor():
						_p.camera.rotation.x = -1.5
						_p.spell_idx = (_game.stats.spells as Array).find("arcane")
						Input.action_press("block")
						_bolts += 1
					else:
						Input.action_release("block")
					if _t > 2.5:
						print("VAULT %-11s apex %.2f m above the floor (plain jump 1.04), charges left %d" % [_cur, _ymax - 1.0 - _floor_y, int(_p.spell_charges)])
						_phase = "start"
	return false

func _release_all() -> void:
	for a in ["forward", "back", "left", "right", "jump", "sprint", "slide", "block"]:
		Input.action_release(a)
