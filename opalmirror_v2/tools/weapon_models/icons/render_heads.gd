extends SceneTree
## Renders each weapon head model (assets/models/weapons/head_*.glb) side-on with an
## orthographic camera on a transparent background, to /tmp/head_render_<type>.png (512 px).
## make_icons.py then pixelates them into the inventory icons (assets/weapons/head_<type>.png).
## Usage: xvfb-run -a -s "-screen 0 640x360x24" godot --path . -s tools/weapon_models/icons/render_heads.gd
const TYPES := ["hatchet", "maul", "sickle", "spear", "pick"]
## Same as Weapon3D.HEAD_SCALE (copied: a -s script can't load classes that need the Game autoload).
const HEAD_SCALE := {"sickle": Vector3(1.45, 1.0, 2.4)}
var _vp: SubViewport
var _cam: Camera3D
var _holder: Node3D
var _i := 0
var _f := 0

func _initialize() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(512, 512)
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1, 1, 1)
	e.ambient_light_energy = 0.55
	env.environment = e
	_vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, -30, 0)
	sun.light_energy = 1.3
	_vp.add_child(sun)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_vp.add_child(_cam)
	_holder = Node3D.new()
	_vp.add_child(_holder)


func _process(_d: float) -> bool:
	_f += 1
	if _i >= TYPES.size():
		quit(0)
		return false
	if _f == 1:
		for c in _holder.get_children():
			c.queue_free()
		var t: String = TYPES[_i]
		var head: Node3D = (load("res://assets/models/weapons/head_%s.glb" % t) as PackedScene).instantiate()
		head.scale = HEAD_SCALE.get(t, Vector3.ONE)
		_holder.add_child(head)
		for mi in head.find_children("*", "MeshInstance3D", true, false):
			var src := (mi as MeshInstance3D).mesh.surface_get_material(0)
			if src is StandardMaterial3D:
				var m := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
				(mi as MeshInstance3D).material_override = m
	if _f == 3:
		# frame the head: its AABB, seen from the side (+Z), long axis up
		var box := AABB()
		var first := true
		for mi in _holder.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
			box = b if first else box.merge(b)
			first = false
		var c := box.get_center()
		_cam.size = maxf(box.size.x, box.size.y) * 1.08
		_cam.position = c + Vector3(0, 0, 2.0)
		_cam.look_at(c, Vector3.UP)
	if _f == 6:
		_vp.get_texture().get_image().save_png("/tmp/head_render_%s.png" % TYPES[_i])
		_i += 1
		_f = 0
	return false
