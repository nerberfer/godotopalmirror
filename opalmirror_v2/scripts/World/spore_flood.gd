class_name SporeFlood
extends Node3D
## The Spore Puffer's flood (AbSporeFlood): a haze seeps over the floor, then thick spores surge up to head height round you, stay,
## and drain. They hurt while your feet are in them, so a jump comes down into them again; swinging keeps you over them.

const REACH := 15.0
const DEPTH := 1.6
const SEEP := 0.14                # m deep as a warning
const RISE := 0.45
const STAND := 2.1
const DRAIN := 0.7
const IN := 0.3                   # feet this far under the top are in them
const TICK := 0.45
const LAYERS := 6
const COLOR := Color(0.55, 0.85, 0.35)

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 thick : source_color = vec3(0.25, 0.42, 0.13);
uniform vec3 bright : source_color = vec3(0.62, 0.88, 0.34);
uniform float depth = 0.0;
uniform float up = 1.0;            // which sheet: its share of the depth
uniform float shown = 0.0;
varying vec2 at;
varying float edge;
float h1(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) {
	vec2 g = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(g), h1(g + vec2(1, 0)), f.x), mix(h1(g + vec2(0, 1)), h1(g + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	edge = COLOR.a;
	at = VERTEX.xz;
	VERTEX.y += 0.04 + depth * up * mix(0.35, 1.0, edge) + 0.12 * depth * up * sin(at.x * 1.1 + TIME * 1.7) * sin(at.y * 0.9 - TIME * 1.3);
}
void fragment() {
	vec2 p = floor(at * 14.0) / 14.0;
	float n = n2(p * 0.8 + vec2(TIME * 0.35, up * 7.0)) * 0.6 + n2(p * 2.3 - vec2(up * 3.0, TIME * 0.5)) * 0.4;
	float v = clamp((n - mix(0.12, 0.34, up)) * 2.6, 0.0, 1.0);
	v = floor(v * 5.0 + 0.5) / 5.0;
	ALBEDO = mix(thick, bright, clamp(up * 0.5 + (v - 0.5) * 0.45, 0.0, 1.0)) * 0.6;
	ALPHA = clamp(v * 0.5 * edge * shown, 0.0, 1.0);
}
"""
static var _shader: Shader

var source: Enemy
var _damage := 5.0
var _floor: FloorSpread
var _mats: Array[ShaderMaterial] = []
var _light: OmniLight3D
var _t := 0.0
var _up := false                  # it has surged
var _tick := 0.0
var _puff := 0.0
var _depth := 0.0
var _leaving := false


func setup(from: Enemy, at: Vector3, dmg: float) -> void:
	source = from
	_damage = dmg
	global_position = at
	_floor = FloorSpread.new(get_world_3d().direct_space_state, at, REACH)


func surge() -> void:
	_floor.spread(9999)
	if _mats.is_empty():
		_build()
	_up = true
	_t = 0.0
	FX.puffs(get_parent(), global_position + Vector3.UP * 0.4, COLOR, 24, 3.5)


## It drains from here (the Puffer died, or was torn out of it).
func drain() -> void:
	_leaving = true


func _process(delta: float) -> void:
	_t += delta
	if _mats.is_empty():
		return
	if not is_instance_valid(source) or source.is_dead or _up and _t > RISE + STAND:
		_leaving = true
	if _leaving:
		_depth = move_toward(_depth, 0.0, delta * DEPTH / DRAIN)
		if _depth <= 0.0:
			queue_free()
			return
	elif _up:
		_depth = maxf(_depth, DEPTH * smoothstep(0.0, RISE, _t))
	else:
		_depth = move_toward(_depth, SEEP, delta * SEEP / 0.5)
	for m in _mats:
		m.set_shader_parameter("depth", _depth)
		m.set_shader_parameter("shown", clampf(_depth / SEEP, 0.0, 1.0) * (1.0 if _up else 0.6))
	_light.light_energy = 1.3 * _depth / DEPTH
	_puff -= delta
	if _up and not _leaving and _puff <= 0.0:
		_puff = 0.1
		var at: Vector3 = _floor.cells.values().pick_random()
		FX.puffs(get_parent(), at + Vector3.UP * _depth, COLOR, 3, 0.7)


func _physics_process(delta: float) -> void:
	if _mats.is_empty():
		if _floor and _floor.spread(60):
			_build()
		return
	_tick -= delta
	if not _up:
		return
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p == null or not p.alive:
		return
	var off := p.global_position - global_position
	if Vector2(off.x, off.z).length() < REACH + 6.0 and not _leaving:
		p.over_floor(DEPTH)                           # (from the start, and before you swing in over it)
	var over := _floor.over(p.global_position + Vector3.DOWN * Player.FEET)
	if _depth < 0.6:
		return
	if over < _depth - IN and over > -1.0 and _tick <= 0.0:
		_tick = TICK
		Enemy.strike_player(p, _damage, source if is_instance_valid(source) else self, 0.0, [])


static func skin() -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	return m


## One sheet over the floor it found, LAYERS of them standing in the depth.
func _build() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var index := {}
	var count := 0
	for c: Vector2i in _floor.cells:
		var ids := []
		for k: Vector2i in [c, c + Vector2i(1, 0), c + Vector2i(0, 1), c + Vector2i(1, 1)]:      # its corners
			if not index.has(k):
				var y := 0.0
				var n := 0
				for o: Vector2i in [k, k - Vector2i(1, 0), k - Vector2i(0, 1), k - Vector2i(1, 1)]:
					if _floor.cells.has(o):
						y += (_floor.cells[o] as Vector3).y
						n += 1
				var at := Vector2(k) - Vector2(0.5, 0.5)
				st.set_color(Color(1, 1, 1, 1.0 - smoothstep(REACH - 3.0, REACH, at.length())))
				st.add_vertex(Vector3(at.x * FloorSpread.CELL, y / n - _floor.origin.y, at.y * FloorSpread.CELL))
				index[k] = count
				count += 1
			ids.append(index[k])
		for i: int in [0, 1, 2, 2, 1, 3]:
			st.add_index(ids[i])
	var sheet := st.commit()
	for i in LAYERS:
		var m := skin()
		m.render_priority = i                          # (bottom to top: you look down on them)
		m.set_shader_parameter("up", float(i + 1) / LAYERS)
		_mats.append(m)
		var mi := MeshInstance3D.new()
		mi.mesh = sheet
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-REACH - 1, -8, -REACH - 1), Vector3(REACH * 2 + 2, 18, REACH * 2 + 2))
		add_child(mi)
	_light = OmniLight3D.new()
	_light.light_color = COLOR
	_light.light_energy = 0.0
	_light.omni_range = 9.0
	_light.position.y = 2.2
	add_child(_light)
