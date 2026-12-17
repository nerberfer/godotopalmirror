extends SceneTree
## Renders combo moves pose by pose for checking swing paths, without playing the game:
## for each shape it walks the wind-up, strike and follow-through with the real easing and
## path code, and saves the weapon layer alone (transparent) per sample, plus one background.
## tools/qa/onion_sheet.py stacks them into one onion-skin image per move.
## QA_HEAD (default sickle), QA_SHAPES "fore,back" (default: the head's moveset), QA_OUT dir.
## Usage: xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 -s tools/qa/swing_onion.gd
const WIND := [0.0, 0.25, 0.5, 0.75, 1.0]
const STRIKE := [0.15, 0.3, 0.45, 0.6, 0.75, 0.9, 1.0]
const FOLLOW := [0.35, 0.7, 1.0]
var _f := 0
var _game: Node = null
var _p: Node = null
var _m = null
var _vm = null
var _jobs: Array = []        # [shape id, phase, k]
var _ids: Array = []
var _wait := 0
var _out := "/tmp/onion"


func _physics_process(_d: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_game.player_class = "grappler"
		_game.start_sandbox()
		return false
	if _f < 60:
		return false
	if _f == 60:
		_p = get_first_node_in_group("Player")
		_m = _p.melee
		_vm = _p.viewmodel
		_game.god = true
		var head := OS.get_environment("QA_HEAD") if OS.get_environment("QA_HEAD") != "" else "sickle"
		_game.equipped.head.type = head
		_game.recalc()
		_vm.rebuild()
		if OS.get_environment("QA_OUT") != "":
			_out = OS.get_environment("QA_OUT")
		DirAccess.make_dir_recursive_absolute(_out)
		if OS.get_environment("QA_SHAPES") != "":
			_ids = Array(OS.get_environment("QA_SHAPES").split(","))
		else:
			var ms: Dictionary = WeaponMovesets.MOVESETS[head]
			for st in ms.chain:
				_ids.append(st.shape)
			for key in ["dash", "slide", "air", "down"]:
				if ms.has(key):
					_ids.append(ms[key].shape)
		for id in _ids:
			for k in WIND:
				_jobs.append([id, "wind", k])
			for k in STRIKE:
				_jobs.append([id, "strike", k])
			for k in FOLLOW:
				_jobs.append([id, "follow", k])
		_jobs.append(["", "bg", 0.0])
		return false
	if _f < 75:
		return false
	if _wait > 0:
		_wait -= 1
		if _wait == 0:
			_save()
		return false
	if _jobs.is_empty():
		var f := FileAccess.open(_out + "/list.txt", FileAccess.WRITE)
		f.store_line(",".join(_ids))
		quit(0)
		return true
	var j: Array = _jobs[0]
	if j[1] == "bg":
		_vm.combo_end()
		_vm._w3d_rect.visible = false            # the background without the weapon
		_wait = 30
		return false
	var id: String = j[0]
	_m._shape = WeaponMovesets.SHAPES[id]
	_m._from_pose = _m._idle_pose()
	_m._strike_from = []
	_m._build_path()
	_vm.combo_begin()
	var k: float = j[2]
	match j[1]:
		"wind":
			var kk: float = _m._ease_in_out(k)
			_m._pose = _m._path_at(kk * _m._path_idx[0]) if not _m._path_pts.is_empty() else _m._lerp_pose(_m._from_pose, _m._shape.wind, kk)
		"strike":
			_m._pose = _m._strike_pose(_m._strike_k(k))
		"follow":
			var kk: float = _m._ease_out(k)
			_m._pose = _m._path_at(lerpf(_m._path_idx[1], _m._path_idx[2], kk)) if not _m._path_pts.is_empty() else _m._lerp_pose(_m._shape.strike, _m._shape.follow, kk)
	_m._apply_pose(0.0)
	_wait = 3
	return false


func _save() -> void:
	var j: Array = _jobs.pop_front()
	if j[1] == "bg":
		root.get_viewport().get_texture().get_image().save_png(_out + "/bg.png")
		return
	var img: Image = _vm._w3d.get_texture().get_image()
	img.save_png("%s/%s_%s_%03d.png" % [_out, j[0], j[1], int(j[2] * 100)])
