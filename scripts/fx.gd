extends Node3D
## Short-lived effects: blood, sparks, dust, fire and drifting motes.

var main
static var _dot: ImageTexture
static var _puff: ImageTexture
var mats := {}


static func dot_texture() -> ImageTexture:
	if _dot == null:
		var im := Image.create_empty(64, 64, true, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var r := Vector2(x - 31.5, y - 31.5).length() / 31.5
				im.set_pixel(x, y, Color(1, 1, 1, pow(clampf(1.0 - r, 0.0, 1.0), 1.5)))
		im.generate_mipmaps()
		_dot = ImageTexture.create_from_image(im)
	return _dot


static func puff_texture() -> ImageTexture:
	if _puff == null:
		var n := FastNoiseLite.new()
		n.frequency = 0.045
		var im := Image.create_empty(96, 96, true, Image.FORMAT_RGBA8)
		for y in 96:
			for x in 96:
				var r := Vector2(x - 47.5, y - 47.5).length() / 47.5
				var v := clampf(n.get_noise_2d(x, y) * 0.9 + 0.62, 0.0, 1.0)
				im.set_pixel(x, y, Color(1, 1, 1, clampf((1.0 - r) * 1.8, 0.0, 1.0) * v))
		im.generate_mipmaps()
		_puff = ImageTexture.create_from_image(im)
	return _puff


func mat(key: String, col: Color, tex: Texture2D, lit: bool, add: bool, energy := 0.0) -> StandardMaterial3D:
	if mats.has(key):
		return mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if lit else BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	m.albedo_texture = tex
	m.roughness = 1.0
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = energy
	mats[key] = m
	return m


func burst(p: Vector3, m: Material, n: int, life: float, size: Vector2, dir: Vector3, spread: float, vel: Vector2, grav: float, fade := true, damp := 0.0) -> CPUParticles3D:
	var c := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.material = m
	c.mesh = q
	c.amount = n
	c.one_shot = true
	c.explosiveness = 0.95
	c.lifetime = life
	c.direction = dir
	c.spread = spread
	c.initial_velocity_min = vel.x
	c.initial_velocity_max = vel.y
	c.gravity = Vector3(0, -grav, 0)
	c.scale_amount_min = size.x
	c.scale_amount_max = size.y
	c.damping_min = damp
	c.damping_max = damp
	c.angle_min = 0.0
	c.angle_max = 360.0
	if fade:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		c.color_ramp = g
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(c)
	c.global_position = p
	c.emitting = true
	get_tree().create_timer(life + 0.5).timeout.connect(c.queue_free)
	return c


## The dead bleed something close to tar; the hero bleeds red.
func blood(p: Vector3, dir: Vector3, amount: float, red: bool) -> void:
	var m := mat("blood" + str(red), Color(0.16, 0.012, 0.010, 0.95) if red else Color(0.045, 0.018, 0.016, 0.95), dot_texture(), true, false)
	burst(p, m, int(22 * amount), 0.55, Vector2(0.018, 0.055), (dir + Vector3.UP * 0.55).normalized(), 38.0, Vector2(1.2, 4.6), 11.0, false)
	var h := mat("bloodmist" + str(red), Color(0.12, 0.012, 0.010, 0.5) if red else Color(0.05, 0.03, 0.028, 0.5), puff_texture(), true, false)
	burst(p, h, int(5 * amount), 0.4, Vector2(0.22, 0.42), dir, 40.0, Vector2(0.3, 1.0), 0.5)


func spark(p: Vector3, big: bool) -> void:
	var m := mat("spark", Color(1.0, 0.72, 0.35) * 5.0, dot_texture(), false, true)
	burst(p, m, 34 if big else 14, 0.38 if big else 0.25, Vector2(0.012, 0.035), Vector3.UP, 85.0, Vector2(1.5, 6.5 if big else 4.0), 9.0)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.74, 0.4)
	l.light_energy = 5.0 if big else 1.8
	l.omni_range = 5.0
	add_child(l)
	l.global_position = p
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.18)
	tw.tween_callback(l.queue_free)


func dust(p: Vector3, s: float) -> void:
	var m := mat("dust", Color(0.34, 0.28, 0.21, 0.5), puff_texture(), true, false)
	burst(p + Vector3(0, 0.1, 0), m, int(8 + 8 * s), 1.1, Vector2(0.35, 0.8) * s, Vector3.UP, 80.0, Vector2(0.6, 2.4) * s, 0.4, true, 1.8)


func fire(s: float) -> Node3D:
	var root := Node3D.new()
	var flame := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.material = mat("fire", Color(1.0, 0.48, 0.14, 0.85) * 1.0, puff_texture(), false, true)
	flame.mesh = q
	flame.amount = 22
	flame.lifetime = 0.65
	flame.direction = Vector3.UP
	flame.spread = 14.0
	flame.initial_velocity_min = 0.5 * s
	flame.initial_velocity_max = 1.5 * s
	flame.gravity = Vector3(0, 1.4 * s, 0)
	flame.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flame.emission_sphere_radius = 0.10 * s
	flame.scale_amount_min = 0.30 * s
	flame.scale_amount_max = 0.62 * s
	flame.angle_max = 360.0
	var cv := Curve.new()
	cv.add_point(Vector2(0, 0.7))
	cv.add_point(Vector2(0.25, 1.0))
	cv.add_point(Vector2(1, 0.1))
	flame.scale_amount_curve = cv
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([Color(2.6, 1.9, 0.9, 0.9), Color(2.0, 0.8, 0.25, 0.7), Color(0.6, 0.08, 0.02, 0.0)])
	flame.color_ramp = g
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(flame)
	var em := CPUParticles3D.new()
	var q2 := QuadMesh.new()
	q2.material = mat("ember", Color(1.0, 0.5, 0.15) * 4.0, dot_texture(), false, true)
	em.mesh = q2
	em.amount = 6
	em.lifetime = 1.6
	em.direction = Vector3.UP
	em.spread = 25.0
	em.initial_velocity_min = 0.5
	em.initial_velocity_max = 1.3
	em.gravity = Vector3(0.2, 0.4, 0)
	em.scale_amount_min = 0.010
	em.scale_amount_max = 0.022
	em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(em)
	return root


## Slow-rising lights: waystones and lost ash.
func motes(col: Color, r: float, n: int) -> CPUParticles3D:
	var c := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.material = mat("mote" + col.to_html(), col * 3.0, dot_texture(), false, true)
	c.mesh = q
	c.amount = n
	c.lifetime = 2.8
	c.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	c.emission_sphere_radius = r
	c.direction = Vector3.UP
	c.spread = 20.0
	c.initial_velocity_min = 0.08
	c.initial_velocity_max = 0.30
	c.gravity = Vector3(0, 0.10, 0)
	c.scale_amount_min = 0.014
	c.scale_amount_max = 0.035
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	c.color_ramp = g
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return c
