extends SceneTree
## Vault mechanics check, in the sandbox movement range's open field.
##   QA_CLASS=guardian (default):
##     duct_slide  run at a low ceiling (1.5 m) and slide under it: gets through?
##     duct_walk   run at it without sliding: should be stopped
##     ramp_run    run down a 2.3 m ramp: speed at the bottom
##     ramp_slide  slide down it: speed at the bottom
##     ramp_sled   slide down it while blocking (shield sled): speed at the bottom
##   QA_CLASS=arcanist:
##     bolt_jump   jump, then fire Arcane Bolt straight down at the top: height gained
##     bolt_jump2  ... and a second bolt at the next top
## Usage: QA_CLASS=guardian godot --headless --path . -s tools/qa/vault_moves_test.gd
var _f := 0
var _d: Node = null
var _p: Node = null
var _game: Node = null
var _scen: Array = []
var _cur := ""
var _t := 0.0
var _phase := "boot"
var _x := 0.0
var _floor_y := 0.0
var _base: Vector3
var _vmax := 0.0
var _ymax := 0.0
var _bolts := 0
var _geo: Array = []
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
				_scen = ["bolt_jump", "bolt_jump2"] if _game.player_class == "arcanist" else ["duct_slide", "duct_walk", "ramp_run", "ramp_slide", "ramp_sled"]
				_game.start_sandbox()
			if _f == 40:
				_d = get_first_node_in_group("Dungeon")
				_p = get_first_node_in_group("Player")
				_d.sandbox_movement_range()
				_game.god = false
				_phase = "start"
		"start":
			if _scen.is_empty():
				quit(0)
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
			(_p.get_node("Head") as Node3D).rotation.y = 0.0     # look -z
			_p.camera.rotation.x = 0.0
			_t = 0.0
			_vmax = 0.0
			_bolts = 0
			if _cur.begins_with("ramp"):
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
				if _cur.begins_with("ramp"):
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
				"ramp_run", "ramp_slide", "ramp_sled":
					Input.action_press("forward")
					if pos.z < _base.z - 1.6 and _cur != "ramp_run":
						Input.action_press("slide")
						if _cur == "ramp_sled":
							Input.action_press("block")
					if pos.z > _base.z - 6.0:
						_vmax = Vector2(_p.velocity.x, _p.velocity.z).length()
					if pos.z < _base.z - 6.5 or _t > 4.0:
						print("VAULT %-11s speed at the bottom %.1f m/s (run speed 6.2)" % [_cur, _vmax])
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
