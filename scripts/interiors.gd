extends Node3D
## Cottage interiors. Every village door leads to its own furnished room, built
## out of sight deep under the village. Walk into a door to go in; walk back
## out through it to leave. One house is Wenna's, sick in bed.

const B = preload("res://scripts/build.gd")
const NpcScript = preload("res://scripts/npc.gd")
const Carpentry = preload("res://scripts/carpentry.gd")
const Nature = preload("res://scripts/nature.gd")

const W := 11.0      # room width (x)
const D := 9.0       # room depth (z); the door is in the +Z wall
const H := 4.2
const DEPTH := -60.0
const SICK_HOUSE := 3
const SLOTS := [Vector3(-14, 0, -14), Vector3(0, 0, -14), Vector3(14, 0, -14), Vector3(-14, 0, 0),
	Vector3(14, 0, 0), Vector3(-14, 0, 14), Vector3(0, 0, 14), Vector3(14, 0, 14), Vector3(0, 0, 0)]

var main
var rooms: Array = []        # {origin, door_index}
var inside := -1             # room index the hero is in, -1 outdoors
var cooldown := 0.0
var fade: ColorRect
var fires: Array = []        # [OmniLight3D, base energy, flame mesh]
var rng := RandomNumberGenerator.new()


func build(doors: Array) -> void:
	rng.seed = 77
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(fade)
	for i in doors.size():
		var origin: Vector3 = SLOTS[i % SLOTS.size()] + Vector3(0, DEPTH, 0)
		var root := Node3D.new()
		root.position = origin
		add_child(root)
		build_room(root, i, doors[i])
		B.merge_children(root)
		rooms.append({"origin": origin, "door": i})


# ------------------------------------------------------------------ room building

## Something to bump into, with nothing to see.
func block(parent: Node3D, size: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	parent.add_child(body)


func at(x: float, y: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))


func build_room(root: Node3D, idx: int, door: Dictionary) -> void:
	var c := Carpentry.new(root)
	var pc: Color = door.plaster
	var mats := Carpentry.mats(Vector3(pc.r, pc.g, pc.b) * 0.95)
	mats["floor"] = Nature.pbr("timber", 0.75, false, 1.3, 0.0, Vector3(0.95, 0.78, 0.60))
	var hw := W * 0.5
	var hd := D * 0.5
	block(root, Vector3(W + 1, 0.4, D + 1), Vector3(0, -0.2, 0))
	# floorboards, each cut and laid by hand
	var n := 22
	var pw := W / n
	for i in n:
		var z := -hd
		while z < hd - 0.05:
			var l := minf(rng.randf_range(2.0, 4.2), hd - z)
			c.box("floor", Vector3(pw - 0.008, 0.05, l - 0.006), at(-hw + (i + 0.5) * pw, -0.026 + rng.randf_range(-0.003, 0.003), z + l * 0.5), 0.004, 0.006)
			z += l
	# plastered walls on a stone footing, between timber posts
	for w in [[Vector3(W + 1, H, 0.4), Vector3(0, H * 0.5, -hd - 0.2)], [Vector3(0.4, H, D + 1), Vector3(-hw - 0.2, H * 0.5, 0)], [Vector3(0.4, H, D + 1), Vector3(hw + 0.2, H * 0.5, 0)],
			[Vector3(hw - 0.7, H, 0.4), Vector3(-(hw + 0.7) * 0.5, H * 0.5, hd + 0.2)], [Vector3(hw - 0.7, H, 0.4), Vector3((hw + 0.7) * 0.5, H * 0.5, hd + 0.2)], [Vector3(1.4, H - 2.3, 0.4), Vector3(0, 2.3 + (H - 2.3) * 0.5, hd + 0.2)], [Vector3(W + 1, 0.3, D + 1), Vector3(0, H + 0.15, 0)]]:
		block(root, w[0], w[1])
		c.box("plaster", w[0], Transform3D(Basis(), w[1]), 0.0, 0.01)
	c.box("stone", Vector3(W, 0.42, 0.10), at(0, 0.21, -hd + 0.04), 0.02, 0.03)
	for sx in [-1.0, 1.0]:
		c.box("stone", Vector3(0.10, 0.42, D), at(sx * (hw - 0.04), 0.21, 0), 0.02, 0.03)
		c.box("stone", Vector3(hw - 0.8, 0.42, 0.10), at(sx * (hw + 0.8) * 0.5, 0.21, hd - 0.04), 0.02, 0.03)
		c.box("timber", Vector3(0.16, 2.4, 0.5), at(sx * 0.78, 1.2, hd + 0.16), 0.012)
		c.box("timber", Vector3(0.10, 0.16, D), at(sx * (hw - 0.03), 1.28, 0), 0.015)
		for cz in [-hd + 0.12, -0.05, hd - 0.12]:
			c.box("timber", Vector3(0.24, H, 0.24), at(sx * (hw - 0.08), H * 0.5, cz), 0.03, 0.02)
		for cz in [-1.0, 1.0]:       # braces up to the tie beams
			c.beam(Vector3(sx * (hw - 0.1), H - 1.1, cz * (hd - 0.2)), Vector3(sx * (hw - 1.1), H - 0.2, cz * (hd - 0.2)), 0.15, 0.12)
	c.box("timber", Vector3(1.8, 0.2, 0.5), at(0, 2.42, hd + 0.16), 0.012)
	for k in 5:
		c.box("timber", Vector3(W, 0.26, 0.22), at(0, H - 0.15, -hd + 0.9 + k * 1.8), 0.035, 0.02)
	c.box("timber", Vector3(0.26, 0.24, D), at(0, H - 0.38, 0), 0.035, 0.02)
	# the doorway glows with daylight or moonlight, a rush mat in front of it
	var outside := B.glow(Color(0.85, 0.8, 0.65))
	main.window_mats.append(outside)
	B.mesh(root, B.box_mesh(Vector3(1.4, 2.3, 0.1)), Vector3(0, 1.15, hd + 0.42), outside)
	block(root, Vector3(1.4, 2.3, 0.2), Vector3(0, 1.15, hd + 0.55))
	cloth(root, Vector2(1.5, 0.9), Vector3(0, 0.012, hd - 0.65), Color(0.50, 0.42, 0.28), 0.006)
	# windows on the side walls
	var win := B.glow(Color(0.95, 0.8, 0.5))
	main.window_mats.append(win)
	for side in [-1.0, 1.0]:
		for wz in [-2.0, 1.7]:
			var x: float = side * (hw - 0.03)
			B.mesh(root, B.box_mesh(Vector3(0.05, 0.9, 0.8)), Vector3(side * (hw - 0.005), 2.05, wz), win)
			for e in [-1.0, 1.0]:
				c.box("timber", Vector3(0.12, 1.12, 0.09), at(x, 2.05, wz + e * 0.44), 0.008)
				c.box("timber", Vector3(0.12 if e > 0 else 0.24, 0.09, 1.06), at(x, 2.05 + e * 0.5, wz), 0.008)
			c.box("wood", Vector3(0.05, 0.03, 0.8), at(x, 2.05, wz), 0.0, 0.004)
			for e in [-0.14, 0.14]:
				c.box("wood", Vector3(0.05, 0.92, 0.03), at(x, 2.05, wz + e), 0.0, 0.004)
	fireplace(root, c, idx)
	# bed opposite the fireplace, table and stools, shelves, chest, barrels, rug
	var mirror := -1.0 if idx % 2 == 0 else 1.0
	var blanket_cols := [Color(0.50, 0.17, 0.14), Color(0.20, 0.30, 0.42), Color(0.27, 0.36, 0.22), Color(0.50, 0.38, 0.18)]
	var bed_pos := Vector3(-mirror * 3.6, 0, -hd + 1.6)
	if idx == SICK_HOUSE:
		bed_pos = Vector3(-mirror * 3.4, 0, -1.2)
	build_bed(root, c, bed_pos, blanket_cols[idx % blanket_cols.size()], idx == SICK_HOUSE)
	var table := Vector3(mirror * 0.8, 0, 0.6)
	block(root, Vector3(1.9, 0.8, 1.1), table + Vector3(0, 0.4, 0))
	for k in 5:
		c.box("door", Vector3(1.9 + rng.randf_range(-0.02, 0.02), 0.05, 0.212), at(table.x, 0.775, table.z - 0.43 + k * 0.215), 0.006, 0.008)
	for lx in [-0.78, 0.78]:
		for lz in [-0.40, 0.40]:
			c.box("wood", Vector3(0.095, 0.75, 0.095), at(table.x + lx, 0.375, table.z + lz), 0.015, 0.012)
		c.box("wood", Vector3(0.05, 0.10, 0.8), at(table.x + lx, 0.70, table.z), 0.006)
		c.box("wood", Vector3(0.05, 0.07, 0.8), at(table.x + lx, 0.20, table.z), 0.006)
	c.box("wood", Vector3(1.55, 0.07, 0.05), at(table.x, 0.20, table.z), 0.008)
	for sx in [-1.35, 1.35]:
		stool(root, c, table + Vector3(sx, 0, rng.randf_range(-0.15, 0.15)))
	var clay := B.paint_mat(Color(0.48, 0.32, 0.22), "skin")
	var glaze := B.paint_mat(Color(0.36, 0.33, 0.26), "skin")
	var t := table + Vector3(0, 0.80, 0)
	B.mesh(root, B.turned([[0.001, 0.0], [0.07, 0.0], [0.12, 0.03], [0.165, 0.085], [0.155, 0.085], [0.11, 0.035], [0.001, 0.02]], 36), t + Vector3(0.35, 0, 0.12), clay)
	B.mesh(root, B.turned([[0.001, 0.0], [0.06, 0.0], [0.095, 0.06], [0.10, 0.12], [0.065, 0.19], [0.05, 0.23], [0.062, 0.26], [0.054, 0.26], [0.042, 0.23], [0.001, 0.2]], 36), t + Vector3(0.68, 0, -0.18), glaze)
	var loaf := B.mesh(root, Nature.new().make_rock(3, 40), t + Vector3(-0.05, 0.05, 0.22), B.paint_mat(Color(0.62, 0.40, 0.20), "skin"))
	loaf.scale = Vector3(0.30, 0.13, 0.19)
	var wax := StandardMaterial3D.new()
	wax.albedo_color = Color(0.62, 0.56, 0.44)
	wax.subsurf_scatter_enabled = true
	wax.subsurf_scatter_strength = 0.4
	B.mesh(root, B.turned([[0.001, 0.0], [0.07, 0.0], [0.075, 0.015], [0.03, 0.014], [0.022, 0.05], [0.001, 0.05]], 24), t + Vector3(-0.5, 0, -0.15), B.paint_mat(Color(0.35, 0.33, 0.30), "metal"))
	B.mesh(root, B.cyl(0.017, 0.019, 0.15, 16), t + Vector3(-0.5, 0.12, -0.15), wax)
	var candle := B.mesh(root, B.sphere(0.010, 8, 6), t + Vector3(-0.5, 0.215, -0.15), B.glow(Color(5.0, 3.0, 1.1)))
	candle.scale = Vector3(1, 2.0, 1)
	candle.set_meta("keep", true)
	var rug_cols := [Color(0.42, 0.16, 0.12), Color(0.20, 0.27, 0.36), Color(0.42, 0.33, 0.18)]
	cloth(root, Vector2(3.2, 2.2), table + Vector3(0, 0.014, 0), rug_cols[idx % 3], 0.010)
	cloth(root, Vector2(2.9, 1.9), table + Vector3(0, 0.021, 0), (rug_cols[idx % 3] as Color).lerp(Color(0.6, 0.52, 0.38), 0.55), 0.010)
	cloth(root, Vector2(2.7, 1.7), table + Vector3(0, 0.028, 0), rug_cols[idx % 3], 0.010)
	# shelves with pots along the side wall by the door
	var shelf := Vector3(mirror * (hw - 0.35), 0, 3.15)
	block(root, Vector3(0.5, 2.2, 1.7), shelf + Vector3(0, 1.1, 0))
	for e in [-0.82, 0.82]:
		c.box("wood", Vector3(0.42, 2.2, 0.05), at(shelf.x, 1.1, shelf.z + e), 0.008)
	for row in 4:
		c.box("wood", Vector3(0.42, 0.04, 1.62), at(shelf.x, 0.30 + row * 0.55, shelf.z), 0.008)
		for k in 4:
			if rng.randf() < 0.2:
				continue
			var sc := rng.randf_range(0.75, 1.1)
			var pot := B.turned([[0.001, 0.0], [0.065, 0.0], [0.11, 0.09], [0.105, 0.18], [0.06, 0.25], [0.07, 0.285], [0.06, 0.285], [0.05, 0.25], [0.001, 0.2]] if k % 2 == 0 else [[0.001, 0.0], [0.08, 0.0], [0.14, 0.07], [0.15, 0.11], [0.14, 0.11], [0.08, 0.02], [0.001, 0.018]], 30)
			var pm := B.mesh(root, pot, Vector3(shelf.x + rng.randf_range(-0.04, 0.04), 0.32 + row * 0.55, shelf.z - 0.58 + k * 0.385), [clay, glaze][(row + k + idx) % 2])
			pm.scale = Vector3.ONE * sc
	# chest
	var chest := Vector3(-mirror * (hw - 0.6), 0, 2.9)
	block(root, Vector3(0.7, 0.7, 1.2), chest + Vector3(0, 0.35, 0))
	for k in 3:
		for e in [-0.32, 0.32]:
			c.box("door", Vector3(0.045, 0.155, 1.15), at(chest.x + e, 0.12 + k * 0.158, chest.z), 0.004, 0.006)
		for e in [-0.56, 0.56]:
			c.box("door", Vector3(0.62, 0.155, 0.04), at(chest.x, 0.12 + k * 0.158, chest.z + e), 0.004, 0.006)
	for k in 6:                      # a curved lid
		var a := lerpf(-1.15, 1.15, k / 5.0)
		c.box("door", Vector3(0.155, 0.035, 1.18), Transform3D(Basis(Vector3.BACK, -a), Vector3(chest.x + sin(a) * 0.35, 0.44 + cos(a) * 0.17 + 0.02, chest.z)), 0.003, 0.006)
	for e in [-0.38, 0.38]:
		for k in 6:
			var a := lerpf(-1.15, 1.15, k / 5.0)
			c.box("iron", Vector3(0.16, 0.012, 0.05), Transform3D(Basis(Vector3.BACK, -a), Vector3(chest.x + sin(a) * 0.36, 0.44 + cos(a) * 0.175 + 0.045, chest.z + e)), 0.0, 0.002)
		c.box("iron", Vector3(0.70, 0.40, 0.05), at(chest.x, 0.25, chest.z + e), 0.0, 0.003)
	for bz in [-hd + 2.0, -hd + 2.8]:
		var bp := Vector3(mirror * (hw - 0.55), 0, bz)
		B.solid_cylinder(root, 0.38, 0.95, bp)
		c.barrel(bp, 0.36, 0.95)
	# herbs drying from the rafters
	var herb := Nature.leaf_mat("fern_card", Vector3(0.9, 0.85, 0.6), 0.0)
	for k in 5:
		var hp := Vector3(rng.randf_range(-3.5, 3.5), H - 0.30, -hd + 0.9 + 1.8 * rng.randi_range(1, 3))
		B.mesh(root, B.cyl(0.006, 0.006, 0.2, 6), hp - Vector3(0, 0.08, 0), B.paint_mat(Color(0.5, 0.42, 0.28), "cloth"))
		for j in 7:
			var q := QuadMesh.new()
			q.size = Vector2(0.16, 0.42)
			q.center_offset = Vector3(0, 0.21, 0)
			B.mesh(root, q, hp - Vector3(0, 0.15, 0), herb, Vector3(180 + rng.randf_range(-16, 16), j * 51.0, 0))
	c.flush(root, mats)
	if idx == SICK_HOUSE:
		build_sickroom(root, bed_pos, mirror)


## A stone hearth on the back wall, open at the front, with logs and a flickering fire.
func fireplace(root: Node3D, c, idx: int) -> void:
	var hd := D * 0.5
	var fx := -2.6 if idx % 2 == 0 else 2.6
	block(root, Vector3(2.4, 2.4, 1.0), Vector3(fx, 1.2, -hd + 0.5))
	for e in [-0.93, 0.93]:
		c.box("stone", Vector3(0.54, 1.5, 1.0), at(fx + e, 0.75, -hd + 0.5), 0.03, 0.05)
	c.box("stone", Vector3(2.4, 0.95, 1.0), at(fx, 1.93, -hd + 0.5), 0.03, 0.05)
	c.box("stone", Vector3(2.7, 0.10, 1.65), at(fx, 0.02, -hd + 0.82), 0.02, 0.03)
	c.box("stone", Vector3(1.2, H - 2.3, 0.7), at(fx, 2.4 + (H - 2.4) * 0.5, -hd + 0.35), 0.03, 0.05)
	c.box("timber", Vector3(2.8, 0.20, 0.32), at(fx, 1.52, -hd + 1.0), 0.03, 0.02)
	c.box("timber", Vector3(2.7, 0.09, 1.16), at(fx, 2.44, -hd + 0.55), 0.015, 0.015)
	var soot := StandardMaterial3D.new()
	soot.albedo_color = Color(0.035, 0.03, 0.027)
	soot.roughness = 1.0
	B.mesh(root, B.box_mesh(Vector3(1.4, 1.5, 0.06)), Vector3(fx, 0.75, -hd + 0.10), soot)
	for e in [-0.66, 0.66]:
		B.mesh(root, B.box_mesh(Vector3(0.02, 1.5, 0.9)), Vector3(fx + e, 0.75, -hd + 0.5), soot)
	var bark := Nature.pbr("bark", 1.6, false, 1.5)
	var nat := Nature.new()
	for lk in 5:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		nat.tube(st, 0, [Vector3(-0.40, 0, 0), Vector3(-0.1, 0.02, 0.01), Vector3(0.2, 0.0, -0.01), Vector3(0.40, 0.015, 0)], [0.065, 0.07, 0.062, 0.058], 14)
		B.mesh(root, st.commit(), Vector3(fx + rng.randf_range(-0.08, 0.08), 0.14 + 0.09 * (lk / 2), -hd + 0.48 + (lk % 2) * 0.16), bark, Vector3(rng.randf() * 50.0, [18.0, -22.0, 8.0, -34.0, 30.0][lk], rng.randf_range(-6, 6)))
	var pot := B.mesh(root, B.turned([[0.001, 0.0], [0.10, 0.01], [0.17, 0.08], [0.185, 0.17], [0.15, 0.25], [0.165, 0.28], [0.15, 0.28], [0.135, 0.25], [0.001, 0.2]], 36), Vector3(fx, 0.72, -hd + 0.5), B.paint_mat(Color(0.12, 0.115, 0.11), "metal"))
	pot.set_meta("keep", true)
	B.mesh(root, B.cyl(0.008, 0.008, 0.6, 8), Vector3(fx, 1.28, -hd + 0.5), B.paint_mat(Color(0.12, 0.115, 0.11), "metal"))
	var flame: Node3D = main.add_fire(root, Vector3(fx, 0.26, -hd + 0.55), 0.62)
	var light := OmniLight3D.new()
	light.position = Vector3(fx, 0.75, -hd + 1.35)
	light.light_color = Color(1.0, 0.60, 0.30)
	light.omni_range = 11.0
	light.light_energy = 3.2
	light.light_size = 0.12
	light.shadow_enabled = true
	root.add_child(light)
	fires.append([light, 3.2, flame])
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, H - 1.0, 1.4)
	fill.light_color = Color(0.92, 0.86, 0.74)
	fill.omni_range = 12.0
	fill.light_energy = 1.0
	fill.light_specular = 0.2
	root.add_child(fill)


func stool(root: Node3D, c, p: Vector3) -> void:
	B.solid_cylinder(root, 0.25, 0.5, p)
	B.mesh(root, B.turned([[0.001, 0.44], [0.19, 0.44], [0.205, 0.455], [0.205, 0.475], [0.19, 0.487], [0.001, 0.482]], 40), p, B.paint_mat(Color(0.42, 0.30, 0.20), "wood"))
	for k in 3:
		var a := TAU * k / 3.0 + 0.4
		c.beam(p + Vector3(sin(a) * 0.20, 0.0, cos(a) * 0.20), p + Vector3(sin(a) * 0.11, 0.45, cos(a) * 0.11), 0.045, 0.045)


## A woven piece lying flat: rugs and mats, with a slight ripple and a worn edge.
func cloth(root: Node3D, size: Vector2, p: Vector3, col: Color, ripple: float) -> void:
	drape(root, size, p, col, func(x: float, z: float) -> Vector3: return Vector3(x, (sin(x * 5.0 + z * 3.0) * 0.5 + 0.5) * ripple * 0.5, z + sin(x * 9.0) * 0.006), 0.004)


## Cloth laid over something: `f` says where each point of the sheet comes to rest.
func drape(root: Node3D, size: Vector2, p: Vector3, col: Color, f: Callable, wrinkle: float) -> MeshInstance3D:
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi() % 1000
	noise.frequency = 1.7
	noise.fractal_octaves = 3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := int(size.x / 0.03)
	var nz := int(size.y / 0.03)
	for j in nz + 1:
		for i in nx + 1:
			var x := (float(i) / nx - 0.5) * size.x
			var z := (float(j) / nz - 0.5) * size.y
			var q: Vector3 = f.call(x, z)
			q.y += (1.0 - absf(noise.get_noise_2d(x * 1.0 + z * 0.4, z * 0.45)) * 2.0) * wrinkle      # long soft folds
			st.set_uv(Vector2(x, z))
			st.add_vertex(q)
	for j in nz:
		for i in nx:
			var a := j * (nx + 1) + i
			for k in [a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1]:
				st.add_index(k)
	st.generate_normals()
	var m := B.paint_mat(col, "cloth").duplicate() as StandardMaterial3D
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return B.mesh(root, st.commit(), p, m)


func build_bed(root: Node3D, c, p: Vector3, blanket: Color, occupied: bool) -> void:
	block(root, Vector3(1.35, 0.6, 2.3), p + Vector3(0, 0.3, 0))
	for sx in [-0.65, 0.65]:
		c.box("wood", Vector3(0.10, 1.05, 0.10), at(p.x + sx, 0.525, p.z - 1.15), 0.012, 0.014)
		c.box("wood", Vector3(0.10, 0.72, 0.10), at(p.x + sx, 0.36, p.z + 1.15), 0.012, 0.014)
		c.box("wood", Vector3(0.05, 0.20, 2.25), at(p.x + sx, 0.36, p.z), 0.008)
	for k in 3:
		c.box("wood", Vector3(1.25, 0.15, 0.04), at(p.x, 0.52 + k * 0.17, p.z - 1.15), 0.006)
	c.box("wood", Vector3(1.25, 0.22, 0.04), at(p.x, 0.52, p.z + 1.15), 0.006)
	var linen := Color(0.60, 0.56, 0.46)
	# straw mattress under a sheet: rounded over the edges
	var over := func(x: float, z: float, hw: float, top: float, lump: Callable) -> Vector3:
		var o := maxf(0.0, absf(x) - hw)
		var ang := minf(o / 0.06, PI * 0.5)
		return Vector3(signf(x) * (minf(absf(x), hw) + 0.06 * sin(ang) + maxf(0.0, o - 0.095) * 0.06), top - 0.06 * (1.0 - cos(ang)) - maxf(0.0, o - 0.095) + float(lump.call(x, z)) * (1.0 - ang / (PI * 0.5)), z)
	var flat := func(_x: float, _z: float) -> float: return 0.0
	drape(root, Vector2(1.60, 2.20), p, linen, func(x: float, z: float) -> Vector3: return over.call(x, z, 0.54, 0.60 - 0.05 * smoothstep(1.0, 1.1, absf(z)), flat), 0.008)
	# blanket, folded back below the pillow; it rises over whoever lies under it
	var lump := func(x: float, z: float) -> float:
		if not occupied:
			return 0.0
		var along := smoothstep(-0.66, -0.45, z) * (1.0 - 0.38 * smoothstep(0.0, 0.7, z)) * (1.0 - smoothstep(0.62, 0.78, z) * 0.3)
		return 0.335 * along * exp(-pow(absf(x) / 0.32, 2.8))
	drape(root, Vector2(1.94, 1.52), p + Vector3(0, 0, 0.34), blanket, func(x: float, z: float) -> Vector3: return over.call(x, z, 0.56, 0.635, lump), 0.018)
	drape(root, Vector2(1.86, 0.26), p + Vector3(0, 0.016, -0.36), linen, func(x: float, z: float) -> Vector3: return over.call(x, z, 0.565, 0.64, func(xx: float, zz: float) -> float: return lump.call(xx, zz - 0.62)), 0.012)
	var pillow := SphereMesh.new()
	pillow.radius = 0.5
	pillow.height = 1.0
	pillow.radial_segments = 64
	pillow.rings = 32
	var arr := pillow.get_mesh_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in vs.size():       # squared off like a stuffed bag, dented in the middle
		var v := vs[i] * 2.0
		var g := Vector3(signf(v.x) * pow(absf(v.x), 0.55), v.y, signf(v.z) * pow(absf(v.z), 0.55))
		vs[i] = Vector3(g.x * 0.37, g.y * 0.085 * (1.0 - 0.35 * exp(-(v.x * v.x + v.z * v.z) * 4.0)) + sin(v.x * 7.0 + v.z * 3.0) * 0.004, g.z * 0.21)
	arr[Mesh.ARRAY_VERTEX] = vs
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var st := SurfaceTool.new()
	st.create_from(am, 0)
	st.generate_normals()
	B.mesh(root, st.commit(), p + Vector3(0, 0.67, -0.84), B.paint_mat(Color(0.64, 0.60, 0.50), "cloth"))


## Wenna's room: a stool with a basin and a cold cup beside her bed.
func build_sickroom(root: Node3D, bed: Vector3, mirror: float) -> void:
	var c := Carpentry.new(root)
	var p := bed + Vector3(mirror * 1.1, 0, -0.5)
	stool(root, c, p)
	c.flush(root, Carpentry.mats())
	B.mesh(root, B.turned([[0.001, 0.0], [0.08, 0.0], [0.13, 0.03], [0.17, 0.09], [0.16, 0.09], [0.12, 0.035], [0.001, 0.02]], 40), p + Vector3(0, 0.485, 0), B.paint_mat(Color(0.48, 0.47, 0.45), "metal"))
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.05, 0.06, 0.06)
	water.roughness = 0.05
	B.mesh(root, B.cyl(0.145, 0.145, 0.004, 40), p + Vector3(0, 0.548, 0), water)
	var npc = NpcScript.new()
	npc.main = main
	npc.npc_name = "Wenna"
	npc.who = "wenna"
	npc.in_bed = true
	npc.lines = []
	npc.base_yaw = PI
	npc.position = root.position + bed + Vector3(0, 0.0, 0.15)
	main.world.add_child(npc)


# ------------------------------------------------------------------ doors

func _physics_process(delta: float) -> void:
	cooldown = maxf(cooldown - delta, 0.0)
	for f in fires:
		var l: OmniLight3D = f[0]
		l.light_energy = f[1] * randf_range(0.88, 1.08) if inside >= 0 else 0.0
		l.visible = inside >= 0
		(f[2] as Node3D).visible = inside >= 0
	var p = main.player
	if cooldown > 0.0 or main.transition_active or p.state != "move" or not p.is_alive():
		return
	var v := Vector3(p.velocity.x, 0, p.velocity.z)
	if p.global_position.y < -30.0 and inside < 0:
		return
	if inside < 0:
		for i in main.doors.size():
			var dd: Dictionary = main.doors[i]
			var to: Vector3 = dd.pos - p.global_position
			to.y = 0
			if to.length() < 0.9 and v.dot(-(dd.out as Vector3)) > 1.2:
				go_inside(i)
				return
	else:
		var o: Vector3 = rooms[inside].origin
		var local: Vector3 = p.global_position - o
		if local.z > D * 0.5 - 0.55 and absf(local.x) < 0.9 and v.z > 1.0:
			go_outside()


## Doors open inwards, quick at first and slowing against the hinge.
func swing(leaf: Node3D, to: float, time: float, wait := 0.0) -> void:
	var tw := create_tween()
	tw.tween_interval(maxf(wait, 0.001))
	tw.tween_property(leaf, "rotation:y", to, time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if to > 0.1 else Tween.EASE_IN)


func go_inside(i: int) -> void:
	var o: Vector3 = rooms[i].origin
	main.transition_active = true
	swing(main.doors[i].leaf, 1.45, 0.55)
	await get_tree().create_timer(0.34).timeout
	await transition(o + Vector3(0, 0.05, D * 0.5 - 1.3), Vector3(0, 0, -1), func(): inside = i)
	main.music.indoors = true


func go_outside() -> void:
	var dd: Dictionary = main.doors[rooms[inside].door]
	main.music.indoors = false
	await transition(dd.pos + (dd.out as Vector3) * 1.0 + Vector3(0, 0.05, 0), dd.out, func():
		inside = -1
		(dd.leaf as Node3D).rotation.y = 1.45
		swing(dd.leaf, 0.0, 0.8, 0.35))


func transition(pos: Vector3, face: Vector3, between := Callable()) -> void:
	main.transition_active = true
	main.sfx.play("door")
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.22)
	await tw.finished
	if between.is_valid():
		between.call()
	var p = main.player
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.facing = face.normalized()
	p.target = null
	main.cam_rig.yaw = B.yaw_of(face)
	main.cam_rig.pitch = -0.16
	main.cam_rig.snap()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var tw2 := create_tween()
	tw2.tween_property(fade, "color:a", 0.0, 0.3)
	await tw2.finished
	cooldown = 0.6
	main.transition_active = false


func is_inside() -> bool:
	return inside >= 0
