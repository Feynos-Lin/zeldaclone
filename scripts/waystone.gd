extends Node3D
## A waystone: a small shrine where the hero can rest. Resting refills his health and
## medicine, saves, lets him spend ash, and lets the dead climb back up.

const B = preload("res://scripts/build.gd")
const Nature = preload("res://scripts/nature.gd")
const Carpentry = preload("res://scripts/carpentry.gd")

var main
var index := 0
var title := ""
var found := false
var lit := 0.0
var light: OmniLight3D
var glow: StandardMaterial3D
var motes: CPUParticles3D


func _ready() -> void:
	var n := Nature.new()
	var stone := Nature.pbr("rock", 0.9, true, 1.2, 0.6, Vector3(1.1, 1.12, 1.15))
	var slab := B.mesh(self, n.make_rock(41, 40), Vector3(0, 0.02, 0), stone)
	slab.scale = Vector3(1.75, 0.36, 1.45)
	var pillar := B.mesh(self, n.make_rock(42, 48), Vector3(0, 0.86, -0.28), stone)
	pillar.scale = Vector3(0.82, 2.15, 0.56)
	glow = StandardMaterial3D.new()
	glow.albedo_color = Color(0.02, 0.05, 0.05)
	glow.emission_enabled = true
	glow.emission = Color(0.45, 0.95, 0.85)
	# a ring and three strokes cut into the face
	var strokes := []
	var ring := []
	for k in 41:
		ring.append(Vector2(0, 1.25) + Vector2(0.15, 0).rotated(TAU * k / 40.0))
	strokes.append(ring)
	for k in 3:
		var d := Vector2(0, 0.10).rotated((k - 1) * -0.28)
		strokes.append([Vector2((k - 1) * 0.07, 1.25) - d, Vector2((k - 1) * 0.07, 1.25) + d])
	B.etch(self, pillar, strokes, 0.017, glow)
	# offerings: candles in a shallow bowl
	var clay := B.paint_mat(Color(0.42, 0.28, 0.20), "skin")
	B.mesh(self, B.turned([[0.001, 0.0], [0.10, 0.004], [0.17, 0.035], [0.185, 0.06], [0.165, 0.055], [0.09, 0.02], [0.001, 0.018]], 32), Vector3(0.0, 0.19, 0.28), clay)
	var wax := StandardMaterial3D.new()
	wax.albedo_color = Color(0.62, 0.56, 0.44)
	wax.roughness = 0.5
	wax.subsurf_scatter_enabled = true
	wax.subsurf_scatter_strength = 0.4
	for c in [[-0.30, 0.17], [-0.40, 0.10], [0.34, 0.14], [0.42, 0.08], [0.26, 0.07]]:
		var h: float = c[1]
		var z := 0.18 + absf(c[0]) * 0.3
		B.mesh(self, B.cyl(0.021, 0.026, h, 14), Vector3(c[0], 0.17 + h * 0.5, z), wax)
		var f := B.mesh(self, B.sphere(0.011, 8, 6), Vector3(c[0], 0.19 + h, z), B.glow(Color(3.4, 2.0, 0.8)))
		f.scale = Vector3(1, 1.9, 1)
	light = OmniLight3D.new()
	light.position = Vector3(0, 1.0, 0.5)
	light.light_color = Color(0.75, 0.95, 0.80)
	light.omni_range = 6.0
	light.shadow_enabled = false
	light.light_volumetric_fog_energy = 2.0
	add_child(light)
	var cl := OmniLight3D.new()
	cl.position = Vector3(0, 0.55, 0.35)
	cl.light_color = Color(1.0, 0.62, 0.3)
	cl.omni_range = 3.0
	add_child(cl)
	main.lanterns.append([cl, 0.9, 0.12])
	motes = main.fx.motes(Color(0.6, 1.0, 0.85), 0.5, 14)
	motes.position = Vector3(0, 0.6, 0)
	add_child(motes)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.9, 1.8, 0.6)
	cs.shape = sh
	cs.position = Vector3(0, 0.9, -0.3)
	body.add_child(cs)
	add_child(body)


func _process(delta: float) -> void:
	lit = move_toward(lit, 1.0 if found else 0.12, delta * 0.8)
	var p := 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.0017 + index)
	glow.emission_energy_multiplier = 4.0 * lit * p
	light.light_energy = 0.9 * lit * p
	motes.emitting = found
