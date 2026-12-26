extends Node3D
## The bell chamber under Hollow Cave, where the Bellwarden kneels. Entered through the
## mist in the cave's mouth; the way out opens again only when one of you is finished.

const B = preload("res://scripts/build.gd")
const Nature = preload("res://scripts/nature.gd")
const Carpentry = preload("res://scripts/carpentry.gd")
const WardenScript = preload("res://scripts/warden.gd")

const GATE := Vector3(8, 0, 107.9)
const C := Vector3(120, -60, 0)
const R := 16.0

var main
var warden
var inside := false
var fighting := false
var mist: Array = []
var mist_mat: ShaderMaterial


func build() -> void:
	var n := Nature.new()
	var root := Node3D.new()
	root.position = C
	add_child(root)
	var rock := Nature.pbr("rock", 0.28, true, 1.5, 0.0, Vector3(0.62, 0.64, 0.68))
	# walls and vault: one rough skin, open nowhere but the tunnel to the south
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nz := FastNoiseLite.new()
	nz.seed = 6
	nz.frequency = 0.16
	var nu := 120
	var nv := 44
	for j in nv + 1:
		for i in nu + 1:
			var a := TAU * i / nu
			var e := (float(j) / nv) * PI * 0.5
			var o := Vector3(sin(a) * cos(e), sin(e) * 0.72, cos(a) * cos(e))
			var q := Vector3(sin(a), float(j) / nv * 2.0, cos(a)) * 9.0
			var bump := nz.get_noise_3dv(q) * 2.6 + absf(nz.get_noise_3dv(q * 2.7)) * 1.6
			var r := R + 1.3 + bump * clampf(0.35 + e, 0.35, 1.0)
			st.set_uv(Vector2(a * 5.0, e * 8.0))
			st.add_vertex(o * r + Vector3(0, -0.2, 0))
	for j in nv:
		for i in nu:
			var a := j * (nu + 1) + i
			for k in [a, a + 1, a + nu + 1, a + 1, a + nu + 2, a + nu + 1]:
				st.add_index(k)
	st.generate_normals()
	var wall := B.mesh(root, st.commit(), Vector3.ZERO, _two_sided(rock))
	wall.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# floor: broken flagstones over bare rock
	var floor_m := Nature.pbr("path", 0.4, true, 1.5, 0.0, Vector3(0.5, 0.5, 0.52))
	B.mesh(root, B.cyl(R + 5, R + 5, 0.2, 48), Vector3(0, -0.12, 0), floor_m)
	var c := Carpentry.new(root)
	c.rng.seed = 12
	for ring in range(1, 14):
		var cnt := ring * 6
		for i in cnt:
			if c.rng.randf() < 0.16 + ring * 0.026:
				continue
			var a := TAU * (i + 0.5 * (ring % 2)) / cnt
			var rr := ring * 1.02
			c.box("stone", Vector3(TAU * rr / cnt * 0.97, 0.16, 0.98), Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, c.rng.randf_range(-0.012, 0.012)), Vector3(sin(a) * rr, -0.063 + c.rng.randf_range(-0.012, 0.010), cos(a) * rr)), 0.02, 0.03)
	# the frame the bell hung from, split down the middle
	var f := Vector3(0, 0, -11.2)
	for s in [-1.0, 1.0]:
		c.beam(f + Vector3(s * 3.1, -0.1, 0.5), f + Vector3(s * 2.6, 6.4, 0), 0.42, 0.42, Vector3.BACK)
		c.beam(f + Vector3(s * 4.0, -0.1, -0.2), f + Vector3(s * 2.7, 4.4, 0), 0.28, 0.28, Vector3.BACK)
	c.beam(f + Vector3(-3.4, 6.2, 0), f + Vector3(-0.5, 6.0, 0.05), 0.46, 0.46)
	c.beam(f + Vector3(0.7, 5.5, 0.1), f + Vector3(3.3, 6.3, 0), 0.46, 0.46)
	for i in 5:
		c.box("iron", Vector3(0.10, 0.30, 0.05), Transform3D(Basis(Vector3.UP, (i % 2) * PI * 0.5), f + Vector3(-0.7, 5.5 - i * 0.26, 0.05)), 0.0, 0.02)
	# pillars, fallen and standing
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		var p := Vector3(sin(a), 0, cos(a)) * 13.6
		var h := c.rng.randf_range(1.0, 5.0) if i % 3 != 0 else 6.5
		var y := 0.0
		while y < h:
			c.box("stone", Vector3(1.05, 0.62, 1.05), Transform3D(Basis(Vector3.UP, a + c.rng.randf_range(-0.08, 0.08)), p + Vector3(c.rng.randf_range(-0.04, 0.04), y + 0.31, 0)), 0.05, 0.05)
			y += 0.63
	var M := Carpentry.mats()
	M["stone"] = Nature.pbr("stone", 0.42, false, 1.5, 0.0, Vector3(0.62, 0.64, 0.68))
	c.flush(root, M)
	var crag := [n.make_rock(51, 40, 0.03), n.make_rock(52, 40, 0.03)]
	for i in 34:
		var a := c.rng.randf() * TAU
		var rr := c.rng.randf_range(13.5, 17.0)
		var m := B.mesh(root, crag[i % 2], Vector3(sin(a) * rr, 0.05, cos(a) * rr), rock)
		m.scale = Vector3.ONE * c.rng.randf_range(0.5, 2.6)
		m.rotation = Vector3(c.rng.randf(), c.rng.randf() * TAU, c.rng.randf())
	# candles left by whoever still prays to it
	var wax := StandardMaterial3D.new()
	wax.albedo_color = Color(0.55, 0.49, 0.38)
	wax.roughness = 0.55
	for g in [Vector3(-3.6, 0, -10.0), Vector3(3.8, 0, -10.2), Vector3(-10.8, 0, -5.4), Vector3(11.2, 0, -4.6), Vector3(-11.4, 0, 5.2), Vector3(10.6, 0, 6.4)]:
		for i in 13:
			var h := c.rng.randf_range(0.06, 0.38)
			var q: Vector3 = g + Vector3(c.rng.randfn(0, 0.42), 0.01, c.rng.randfn(0, 0.30))
			B.mesh(root, B.cyl(0.024, 0.032, h, 12), q + Vector3(0, h * 0.5, 0), wax)
			var fl := B.mesh(root, B.sphere(0.012, 8, 6), q + Vector3(0, h + 0.022, 0), B.glow(Color(4.0, 2.2, 0.8)))
			fl.scale = Vector3(1, 1.9, 1)
		var l := OmniLight3D.new()
		l.position = g + Vector3(0, 0.8, 0) - g.normalized() * 0.6
		l.light_color = Color(1.0, 0.56, 0.24)
		l.omni_range = 13.0
		l.shadow_enabled = absf(g.z) > 9.0
		l.light_volumetric_fog_energy = 1.2
		root.add_child(l)
		main.fires.append([l, 2.3])
	# moonlight through the shaft the bell fell down
	var shaft := SpotLight3D.new()
	shaft.position = Vector3(1.5, 15.0, -1.0)
	shaft.rotation_degrees = Vector3(-88, 0, 0)
	shaft.light_color = Color(0.62, 0.74, 1.0)
	shaft.light_energy = 16.0
	shaft.spot_range = 24.0
	shaft.spot_angle = 24.0
	shaft.spot_angle_attenuation = 1.4
	shaft.shadow_enabled = true
	shaft.light_volumetric_fog_energy = 2.6
	root.add_child(shaft)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, 7.5, 0)
	fill.light_color = Color(0.45, 0.55, 0.8)
	fill.light_energy = 2.6
	fill.omni_range = 24.0
	fill.light_specular = 0.2
	root.add_child(fill)
	# collision: floor and a ring of wall
	var body := StaticBody3D.new()
	root.add_child(body)
	_box(body, Vector3(50, 1, 50), Transform3D(Basis(), Vector3(0, -0.5, 0)))
	for i in 28:
		var a := TAU * i / 28.0
		_box(body, Vector3(4.2, 14, 2), Transform3D(Basis(Vector3.UP, a), Vector3(sin(a), 0, cos(a)) * (R + 1.0) + Vector3(0, 7, 0)))
	_box(body, Vector3(50, 1, 50), Transform3D(Basis(), Vector3(0, 13, 0)))
	_box(body, Vector3(9, 6, 0.6), Transform3D(Basis(), C + Vector3(0, 3, R - 0.75)))   # keeps the camera on this side of the mist
	# mist: at the cave's mouth above, and across the way out below
	mist_mat = ShaderMaterial.new()
	mist_mat.shader = load("res://shaders/mist.gdshader")
	for m in [[GATE + Vector3(0, 2.0, 0.9), Vector2(7.6, 4.6)], [C + Vector3(0, 2.0, R - 1.4), Vector2(7.0, 4.6)]]:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = m[1]
		mi.mesh = q
		mi.material_override = mist_mat
		mi.position = m[0]
		mi.rotation.y = PI
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mist.append(mi)
	warden = WardenScript.new()
	warden.main = main
	warden.kind = "warden"
	warden.size = 1.36
	warden.radius = 0.55
	warden.arena = C
	warden.arena_r = R
	warden.position = C + Vector3(0, 0.05, -5.5)
	warden.home_yaw = PI
	main.world.add_child(warden)


func _two_sided(m: ShaderMaterial) -> ShaderMaterial:
	return m


func _box(b: StaticBody3D, s: Vector3, t: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = s
	cs.shape = sh
	cs.transform = t
	b.add_child(cs)


func holds(p: Vector3) -> bool:
	return p.y < -30.0 and Vector2(p.x - C.x, p.z - C.z).length() < R + 6.0


func interactable(p: Vector3) -> Dictionary:
	if holds(p):
		if not fighting and p.distance_to(C + Vector3(0, 0, R - 1.8)) < 2.4:
			return {"text": "Leave", "act": go_out}
	elif Vector2(p.x - GATE.x, p.z - GATE.z).length() < 2.8:
		return {"text": "Enter the mist", "act": go_in}
	return {}


func go_in() -> void:
	await main.interiors.transition(C + Vector3(0, 0.05, R - 7.0), Vector3(0, 0, -1), func(): inside = true)
	main.music.indoors = true
	if not main.boss_dead:
		await get_tree().create_timer(0.8).timeout
		if inside and main.player.is_alive():
			fighting = true
			warden.wake()
			main.hud.boss = warden
			main.save_game()


func go_out() -> void:
	await main.interiors.transition(GATE + Vector3(0, 0.1, -1.6), Vector3(0, 0, -1), func(): leave())


func leave() -> void:
	inside = false
	fighting = false
	main.music.indoors = false
	main.hud.boss = null


func open_way() -> void:
	fighting = false
	main.hud.boss = null
	mist_mat.set_shader_parameter("strength", 0.35)


func _process(_delta: float) -> void:
	for f in main.fires:
		(f[0] as OmniLight3D).light_energy = float(f[1]) * randf_range(0.88, 1.08) * (1.0 if inside else 0.0)
