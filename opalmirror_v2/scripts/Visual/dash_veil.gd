class_name DashVeil
## The one look of every attack you dash through (Drayton, Dec 22 2026: they "are a bit unintuitive. how can we resolve that
## visually across the board?"). A jump attack is a line on the floor, a slide attack a line at head height; a dash attack is
## a tall curtain from the floor to over your head, in its enemy's own colours. As it reaches you it cracks in front of
## you, in opal (the colour of your movement): break through here, now. It stays closed until you do (a slit that opened for
## you looked like "the attack opening up to miss you", Drayton). Dash through and it bursts open round you.
## One mesh, any shape: UV.x metres along the curtain, UV.y 0 at the floor to 1 at its top (dash_veil.gdshader).

const SHADER := preload("res://shaders/enemy/dash_veil.gdshader")
const TALL := 2.6
const OPAL := Color(0.62, 0.93, 1.0)
const CRACK_FROM := 0.75          # s before it reaches you that it starts to crack...
const CRACK_BY := 0.33            # ... and is cracked through: from here a dash gets you through (MeleeCombo.DODGE_TIME 0.35)
const SWEEPING := 0.3            # `along` for a curtain that swings in from the side, edge on: cracks all the way to its enemy
const TEAR := 0.14               # s for the hole to tear open


static func make(dark: Color, hot: Color, tall: float = TALL) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("dark", dark)
	m.set_shader_parameter("hot", hot)
	m.set_shader_parameter("tall", tall)
	return m


## One upright piece of it from floor point `a` to `b`, which lie `ua` and `ub` metres along it (its surface already begun).
static func piece(m: ImmediateMesh, a: Vector3, b: Vector3, ua: float, ub: float, tall: float = TALL) -> void:
	var up := Vector3.UP * tall
	for v: Array in [[a, ua, 0.0], [b, ub, 0.0], [a + up, ua, 1.0], [a + up, ua, 1.0], [b, ub, 0.0], [b + up, ub, 1.0]]:
		m.surface_set_uv(Vector2(v[1], v[2]))
		m.surface_add_vertex(v[0])


## `at`: metres along the curtain to where you are; `eta`: seconds until it reaches you.
static func follow(m: ShaderMaterial, at: float, eta: float) -> void:
	m.set_shader_parameter("you", at)
	m.set_shader_parameter("near", smoothstep(CRACK_FROM, CRACK_BY, eta))


## The hole you left, `since` seconds after you went through at `at`.
static func tear(m: ShaderMaterial, at: float, since: float) -> void:
	m.set_shader_parameter("torn_at", at)
	m.set_shader_parameter("torn", clampf(since / TEAR, 0.05, 1.0))


## Nobody meets a curtain without the one move that answers it...
static func spare_dash(p: Player) -> void:
	p.stamina = maxf(p.stamina, minf(Player.COST_DASH, p._stamina_max()))


## ... and a dash that broke through gives its stamina back (as off the Elder Burrower's leaps). Shards fly, it rings.
static func broke(p: Player) -> void:
	p.stamina = minf(p.stamina + Player.COST_DASH, p._stamina_max())
	var ahead := Vector3(p.velocity.x, 0.0, p.velocity.z).normalized() * 0.9
	FX.burst(p.get_parent(), p.global_position + ahead + Vector3.UP * 0.3, OPAL, 22, 5.0, 0.12)
	Sfx.play("ward_shatter", -5.0, 1.35)
