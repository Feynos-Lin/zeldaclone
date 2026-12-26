extends Node3D
## Things lying about: bone shards, arrows and bombs from the fallen, a lost satchel,
## and the hero's own ash where he last died.

const B = preload("res://scripts/build.gd")
const ArrowScript = preload("res://scripts/arrow.gd")

var main
var kind := "shard"
var amount := 0
var t := 0.0
var life := 25.0
var vel := Vector3.ZERO
var gfx: Node3D


func _ready() -> void:
	gfx = Node3D.new()
	add_child(gfx)
	if kind == "ash":
		var pile := B.mesh(gfx, B.sphere(0.12, 20, 10), Vector3(0, 0.0, 0), B.mat(Color(0.20, 0.20, 0.19)))
		pile.scale = Vector3(1.6, 0.35, 1.4)
		var m = main.fx.motes(Color(0.85, 1.0, 0.75), 0.35, 26)
		gfx.add_child(m)
		m.position.y = 0.2
		var gl := OmniLight3D.new()
		gl.light_color = Color(0.8, 1.0, 0.7)
		gl.light_energy = 1.1
		gl.omni_range = 4.0
		gl.position.y = 0.6
		gfx.add_child(gl)
		life = INF
	elif kind == "arrows":
		for i in 3:
			var a := Node3D.new()
			a.position = Vector3((i - 1) * 0.06, 0, 0)
			a.rotation = Vector3(-PI * 0.5, 0, (i - 1) * 0.15)
			a.scale = Vector3.ONE * 0.8
			gfx.add_child(a)
			ArrowScript.make_mesh(a)
	elif kind == "satchel":
		# brown leather bag with a flap and a strap mended in red, glinting so it can be found
		var leather := B.paint_mat(Color(0.45, 0.3, 0.18), "hide", 41)
		var bag := B.mesh(gfx, B.sphere(1.0, 10, 6), Vector3.ZERO, leather)
		bag.scale = Vector3(0.24, 0.18, 0.13)
		B.mesh(gfx, B.box_mesh(Vector3(0.36, 0.14, 0.04)), Vector3(0, 0.08, 0.11), leather, Vector3(-20, 0, 0))
		B.mesh(gfx, B.cyl(0.015, 0.015, 0.5, 5), Vector3(0, 0.22, 0), B.paint_mat(Color(0.7, 0.18, 0.15), "cloth"), Vector3(0, 0, 90))
		B.mesh(gfx, B.sphere(0.05, 6, 3), Vector3(0.12, 0.25, 0.05), B.glow(Color(1.0, 0.95, 0.6)))
		var glint := OmniLight3D.new()
		glint.light_color = Color(1.0, 0.9, 0.6)
		glint.light_energy = 1.2
		glint.omni_range = 3.0
		glint.position = Vector3(0, 0.4, 0)
		gfx.add_child(glint)
		life = INF
	elif kind == "bombs":
		var dark := B.mat(Color(0.12, 0.12, 0.14))
		B.mesh(gfx, B.sphere(0.14, 10, 6), Vector3.ZERO, dark)
		B.mesh(gfx, B.cyl(0.05, 0.05, 0.05, 8), Vector3(0.05, 0.14, 0), dark)
		B.mesh(gfx, B.cyl(0.012, 0.012, 0.08, 5), Vector3(0.07, 0.2, 0), B.mat(Color(0.75, 0.6, 0.4)))
	else:
		var bone := B.mat(Color(0.80, 0.76, 0.62))
		bone.emission_enabled = true
		bone.emission = Color(0.6, 0.55, 0.35)
		bone.emission_energy_multiplier = 0.25
		for i in 3:
			B.mesh(gfx, B.prism(Vector3(0.022, 0.15 - i * 0.03, 0.012)), Vector3((i - 1) * 0.022, -0.02 * i, 0.01 * i), bone, Vector3(0, i * 70.0, (i - 1) * 24.0))
	B.blob_shadow(self, 0.18)
	vel = Vector3.ZERO if kind in ["satchel", "ash"] else Vector3(randf_range(-1.5, 1.5), 4.0, randf_range(-1.5, 1.5))


func _process(delta: float) -> void:
	t += delta
	life -= delta
	# Small pop out of the body, then hover.
	if vel != Vector3.ZERO:
		vel.y -= 14.0 * delta
		var p := position + vel * delta
		var gy: float = main.ground_y(p)
		if p.y <= gy and vel.y < 0.0:
			p.y = gy
			vel = Vector3.ZERO
		position = p
	if kind != "ash":
		gfx.position.y = 0.30 + sin(t * 2.0) * 0.03
		gfx.rotation.y += delta * 0.8
	if life < 5.0:
		gfx.visible = int(life * 8.0) % 2 == 0
	if life <= 0.0:
		queue_free()
		return
	var pl = main.player
	if pl.is_alive() and t > 0.4:
		var d: Vector3 = pl.global_position - global_position
		d.y = 0
		if d.length() < 1.1 and absf(pl.global_position.y - global_position.y) < 3.0:
			main.collect(kind, amount)
			queue_free()
