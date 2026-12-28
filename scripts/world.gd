extends RefCounted
## The forest world: Wrenmoor's clearing inside its ring of ward-stones, timbered
## cottages, dense woods over rolling ground, a trail north to a rocky hill, and
## Hollow Cave at the top of it.

const B = preload("res://scripts/build.gd")
const Nature = preload("res://scripts/nature.gd")
const Carpentry = preload("res://scripts/carpentry.gd")

const TOWN_R := 22.0
const WARD_R := 27.0
const MIN_X := -46.0
const MAX_X := 46.0
const MIN_Z := -42.0
const MAX_Z := 114.0
const PATH_N := [Vector3(0, 0, 6), Vector3(0, 0, 24), Vector3(-5, 0, 38), Vector3(-7, 0, 52), Vector3(-1, 0, 66), Vector3(7, 0, 80), Vector3(8, 0, 96), Vector3(8, 0, 114)]
const PATH_W := [Vector3(-6, 0, -1), Vector3(-22, 0, -6), Vector3(-34, 0, -13), Vector3(-52, 0, -18)]
const CAVE_CLEARING := Vector3(8, 0, 95)
const CAVE_MOUTH := Vector3(8, 0, 109)
const LAYER_TREES := 4
const HOUSES := [     # angle, distance, width, depth, height, plaster tint
	[40.0, 15.0, 6.4, 5.0, 2.65, Vector3(1.05, 1.0, 0.92)], [88.0, 16.0, 7.0, 5.4, 2.75, Vector3(0.95, 0.92, 0.88)], [135.0, 15.5, 6.0, 4.8, 2.55, Vector3(1.1, 1.06, 1.0)],
	[180.0, 17.0, 8.0, 5.4, 2.9, Vector3(0.9, 0.86, 0.8)], [222.0, 15.5, 6.2, 5.0, 2.6, Vector3(1.0, 0.92, 0.82)], [302.0, 15.0, 6.0, 4.6, 2.55, Vector3(1.0, 1.0, 0.95)], [333.0, 16.5, 5.8, 4.6, 2.55, Vector3(1.08, 1.05, 0.98)]]

var main
var world: Node3D
var rng := RandomNumberGenerator.new()
var hills := FastNoiseLite.new()
var small := FastNoiseLite.new()
var nature: Nature
var carp: Carpentry
var tree_body: StaticBody3D
var tree_spots := []
var detail_nodes := []     # [node, full count]: grass and ferns, thinned by the Graphics setting
var near_nodes := []       # detailed trees; the light ones take over where these stop
var far_nodes := []
var shade_nodes := []      # simple stand-ins that cast the near trees' shadows
var ray_trees := []       # [mesh, material, transforms, is it leaves] for scripts/rays.gd
var lush := []             # thick grass close by
var turf_nodes := []       # thin grass for the middle distance; the thick kind stops at turf_nodes' start
var house_boxes := []      # [centre, half size, yaw] so nothing grows indoors
var light_build := false   # phones


func build(m) -> void:
	main = m
	world = m.world
	light_build = OS.has_feature("mobile") or OS.has_environment("WREN_LIGHT")
	rng.seed = 2024
	hills.frequency = 0.022
	hills.seed = 4
	small.frequency = 0.35
	small.seed = 9
	nature = Nature.new()
	carp = Carpentry.new(world)
	tree_body = StaticBody3D.new()
	tree_body.collision_layer = LAYER_TREES
	tree_body.collision_mask = 0
	world.add_child(tree_body)
	build_town()
	build_ward_ring()
	build_cave()
	build_ground()
	build_forest()
	build_undergrowth()
	build_bounds()


# ------------------------------------------------------------------ shape of the land

func dist_to_polyline(p: Vector3, pts: Array) -> float:
	var best := 1e9
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var ab: Vector3 = pts[i + 1] - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		best = minf(best, Vector2(p.x - (a.x + ab.x * t), p.z - (a.z + ab.z * t)).length())
	return best


func dist_to_path(p: Vector3) -> float:
	return minf(dist_to_polyline(p, PATH_N), dist_to_polyline(p, PATH_W))


func flat_len(p: Vector3) -> float:
	return Vector2(p.x, p.z).length()


func in_bounds(p: Vector3, margin: float = 0.0) -> bool:
	return p.x > MIN_X - margin and p.x < MAX_X + margin and p.z > MIN_Z - margin and p.z < MAX_Z + margin


## Height of the land. Level in the village and before the cave, rolling in between,
## with the trail worn into it, and steep hills past the edge of the map.
func height(x: float, z: float) -> float:
	var r := sqrt(x * x + z * z)
	var c := Vector2(x - CAVE_CLEARING.x, z - CAVE_CLEARING.z).length()
	var open := smoothstep(28.0, 40.0, r) * smoothstep(15.0, 27.0, c) * (1.0 - smoothstep(99.0, 104.0, z) * (1.0 - smoothstep(12.0, 20.0, absf(x - 8.0))))
	var h := (hills.get_noise_2d(x, z) * 3.4 + small.get_noise_2d(x * 0.5, z * 0.5) * 0.30) * open
	h += small.get_noise_2d(x, z) * 0.035 * (1.0 - open)
	var dx := maxf(maxf(MIN_X - 3.0 - x, x - MAX_X - 3.0), 0.0)
	var dz := maxf(maxf(MIN_Z - 3.0 - z, z - MAX_Z - 3.0), 0.0)
	var d := maxf(dx, dz)
	if d > 0.0:
		h += minf(d * d * 0.05 + d * 0.5, 16.0) + (sin(x * 0.21) * 1.4 + sin(z * 0.17 + 2.0) * 1.2) * clampf(d / 6.0, 0.0, 1.0)
	return h


const GX := -84
const GZ := -76
const GW := 169
const GD := 233
var grid := PackedFloat32Array()     # 1 m height grid: what you walk on is exactly what you see


func ground_y(x: float, z: float) -> float:
	var u := clampf(x - GX, 0.0, GW - 1.001)
	var v := clampf(z - GZ, 0.0, GD - 1.001)
	var i := int(u)
	var j := int(v)
	u -= i
	v -= j
	var a := grid[j * GW + i]
	var b := grid[j * GW + i + 1]
	var c := grid[(j + 1) * GW + i]
	var d := grid[(j + 1) * GW + i + 1]
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v)


func make_grid() -> void:
	grid.resize(GW * GD)
	for j in GD:
		for i in GW:
			grid[j * GW + i] = height(GX + i, GZ + j)


func on_ground(x: float, z: float, s: float, tilt := 0.0) -> Transform3D:
	var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-tilt, tilt))
	return Transform3D(b.scaled(Vector3.ONE * s), Vector3(x, ground_y(x, z), z))


## How grassy (1) or shaded leaf-litter (0) a spot is.
func openness(x: float, z: float) -> float:
	var r := sqrt(x * x + z * z)
	var n := hills.get_noise_2d(x * 4.0, z * 4.0)
	var town := 1.0 - smoothstep(23.0, 31.0, r + n * 7.0)
	var cave := (1.0 - smoothstep(9.0, 16.0, Vector2(x - 8.0, z - 95.0).length() + n * 6.0)) * 0.45
	var glade := smoothstep(0.18, 0.42, hills.get_noise_2d(x * 2.3 + 300.0, z * 2.3)) * 0.7
	return maxf(maxf(town, cave), glade)


func path_wear(x: float, z: float) -> float:
	var p := Vector3(x, 0, z)
	var d := dist_to_path(p) + small.get_noise_2d(x * 3.0, z * 3.0) * 0.55
	var w := 1.0 - smoothstep(0.75, 1.7, d)
	var sq := sqrt(x * x + z * z)
	w = maxf(w, (1.0 - smoothstep(5.0, 9.0, sq + small.get_noise_2d(x * 1.2, z * 1.2) * 4.0)) * 0.95)      # trodden village square
	for h in house_boxes:       # worn earth at every doorstep and around the walls
		var o: Vector3 = h[0]
		var q := Vector2(x - o.x, z - o.z).rotated(h[2])
		var e := maxf(absf(q.x) - h[1].x, absf(q.y) - h[1].y)
		w = maxf(w, 1.0 - smoothstep(0.1, 1.0, e))
	w = maxf(w, (1.0 - smoothstep(3.0, 9.0, Vector2(x - 8.0, z - 100.0).length())) * 0.7)
	return w


func build_ground() -> void:
	make_grid()
	var step := 1.0 if light_build else 0.5
	var nx := int((GW - 1) / step)
	var nz := int((GD - 1) / step)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var cs := PackedColorArray()
	var ts := PackedFloat32Array()
	var ix := PackedInt32Array()
	for j in nz + 1:
		for i in nx + 1:
			var x := GX + i * step
			var z := GZ + j * step
			var inside := x > MIN_X - 8.0 and x < MAX_X + 8.0 and z > MIN_Z - 8.0 and z < MAX_Z + 8.0
			var pth := path_wear(x, z) if inside else 0.0
			if z > 104.0:
				pth = maxf(pth, smoothstep(104.0, 109.0, z) * (1.0 - smoothstep(122.0, 130.0, z)))
			var turf := (maxf(openness(x, z), 0.12) if inside else 0.15) * (1.0 - pth)
			vs.append(Vector3(x, ground_y(x, z), z))
			ns.append(Vector3(ground_y(x - 0.6, z) - ground_y(x + 0.6, z), 1.2, ground_y(x, z - 0.6) - ground_y(x, z + 0.6)).normalized())
			cs.append(Color(maxf(1.0 - turf - pth, 0.0), turf, pth))
			ts.append_array([1.0, 0.0, 0.0, 1.0])
	for j in nz:
		for i in nx:
			var a := j * (nx + 1) + i
			ix.append_array([a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1])
	var ar := []
	ar.resize(Mesh.ARRAY_MAX)
	ar[Mesh.ARRAY_VERTEX] = vs
	ar[Mesh.ARRAY_NORMAL] = ns
	ar[Mesh.ARRAY_COLOR] = cs
	ar[Mesh.ARRAY_TANGENT] = ts
	ar[Mesh.ARRAY_INDEX] = ix
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ground.gdshader")
	var l := ["floor", "turf", "path"]
	for i in 3:
		m.set_shader_parameter("a%d" % i, Nature.tex(l[i] + "_a.jpg"))
		m.set_shader_parameter("n%d" % i, Nature.tex(l[i] + "_n.jpg"))
		m.set_shader_parameter("o%d" % i, Nature.tex(l[i] + "_r.jpg"))
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = m
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	world.add_child(mi)

	var body := StaticBody3D.new()
	var cs3 := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = GW
	hm.map_depth = GD
	hm.map_data = grid
	cs3.shape = hm
	body.position = Vector3(GX + (GW - 1) * 0.5, 0, GZ + (GD - 1) * 0.5)
	body.add_child(cs3)
	world.add_child(body)


func build_bounds() -> void:
	var walls := StaticBody3D.new()      # invisible edges of the woods (the camera passes through them)
	walls.collision_layer = LAYER_TREES
	walls.collision_mask = 0
	world.add_child(walls)
	for w in [
		[Vector3(2, 20, MAX_Z - MIN_Z + 10), Vector3(MIN_X - 1, 5, (MIN_Z + MAX_Z) * 0.5)],
		[Vector3(2, 20, MAX_Z - MIN_Z + 10), Vector3(MAX_X + 1, 5, (MIN_Z + MAX_Z) * 0.5)],
		[Vector3(MAX_X - MIN_X + 10, 20, 2), Vector3(0, 5, MIN_Z - 1)]]:
		add_box(walls, w[0], Transform3D(Basis(), w[1]))


func add_box(body: Node3D, size: Vector3, t: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.transform = t
	body.add_child(cs)


func add_collider_cyl(p: Vector3, radius: float, h: float, body: StaticBody3D = null) -> void:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = h
	cs.shape = sh
	cs.position = p + Vector3(0, h * 0.5, 0)
	(body if body != null else tree_body).add_child(cs)


## Instanced copies in grid cells, so whatever is off screen or far away is skipped.
func multi(mesh: Mesh, m: Material, xf: Array, cell: float, shadows: bool, begin: float, end: float, list = null, gi := false) -> void:
	var cells := {}
	for t in xf:
		var k := Vector2i(floori(t.origin.x / cell), floori(t.origin.z / cell))
		if not cells.has(k):
			cells[k] = []
		cells[k].append(t)
	for k in cells:
		var a: Array = cells[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = a.size()
		var o := Vector3((k.x + 0.5) * cell, 0, (k.y + 0.5) * cell)      # centred, so distances are measured from the cell
		for i in a.size():
			var t: Transform3D = a[i]
			t.origin -= o
			mm.set_instance_transform(i, t)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.position = o
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC if gi else GeometryInstance3D.GI_MODE_DISABLED
		mi.visibility_range_begin = begin
		mi.visibility_range_end = end
		world.add_child(mi)
		if list != null:
			list.append([mi, a.size()])


# ------------------------------------------------------------------ trees

func build_forest() -> void:
	var kinds := []
	for spec in [[0, 11, 11.5], [0, 29, 14.0], [0, 47, 9.0], [1, 5, 17.0], [1, 8, 13.0]]:
		var pair := []
		for f in 3:
			nature.far = f == 1 or light_build
			nature.shade = f == 2 and not light_build
			pair.append(nature.make_broadleaf(spec[1], spec[2]) if spec[0] == 0 else nature.make_pine(spec[1], spec[2]))
		kinds.append(pair)
	nature.far = false
	nature.shade = false
	var xf := [[], [], [], [], []]
	var step := 4.6
	var z := MIN_Z - 14.0
	while z < MAX_Z + 34.0:
		var x := MIN_X - 14.0
		while x < MAX_X + 14.0:
			var p := Vector3(x + rng.randf_range(-1.8, 1.8), 0, z + rng.randf_range(-1.8, 1.8))
			x += step
			var td := flat_len(p)
			if td < WARD_R + 2.5 + rng.randf_range(0.0, 3.0) or dist_to_path(p) < 2.7:
				continue
			if p.distance_to(CAVE_CLEARING) < 13.0 or (p.z > 98.0 and absf(p.x - CAVE_MOUTH.x) < 14.0):
				continue
			if p.z > MAX_Z - 3.0 and p.z < 127.0:
				continue
			if openness(p.x, p.z) > 0.55 and rng.randf() < 0.75:
				continue
			var k := rng.randi_range(0, 4) if hills.get_noise_2d(p.x * 2.0, p.z * 2.0) > -0.05 else rng.randi_range(3, 4)
			var s := rng.randf_range(0.82, 1.22)
			var t := on_ground(p.x, p.z, s)
			xf[k].append(t)
			tree_spots.append(t.origin)
			if in_bounds(p, 1.0):
				add_collider_cyl(t.origin - Vector3(0, 0.5, 0), [0.40, 0.46, 0.33, 0.36, 0.30][k] * s, 4.0)
		z += step
	# old oaks in the village: the great tree in the square and a few on its edge
	xf[1].append(Transform3D(Basis().scaled(Vector3.ONE * 1.15), Vector3(-3, 0, -4)))
	add_collider_cyl(Vector3(-3, 0, -4), 0.62, 5.0)
	for a in [35.0, 150.0, 205.0, 280.0]:
		var r := deg_to_rad(a)
		var p := Vector3(sin(r) * 24.5, 0, cos(r) * 24.5)
		xf[0].append(on_ground(p.x, p.z, 1.0))
		add_collider_cyl(p, 0.42, 5.0)
	var bark := Nature.pbr("bark", 0.6, false, 1.5, 0.75)
	var barkp := Nature.pbr("bark", 0.75, false, 1.3, 0.3, Vector3(1.1, 0.82, 0.66))
	for k in 5:
		var lm := Nature.leaf_mat("leaves_card", [Vector3(1, 1, 1), Vector3(1.15, 1.02, 0.75), Vector3(1.5, 1.0, 0.45)][k] * 1.15, 0.05) if k < 3 else Nature.leaf_mat("pine_card", Vector3(1.1, 1.15, 1.0), 0.03)
		var cell := 14.0
		multi(kinds[k][0][0], bark if k < 3 else barkp, xf[k], cell, light_build, 0.0, 34.0, near_nodes, true)
		multi(kinds[k][0][1], lm, xf[k], cell, light_build, 0.0, 34.0, near_nodes)
		if not light_build:
			var first := shade_nodes.size()
			multi(kinds[k][2][0], bark if k < 3 else barkp, xf[k], cell, true, 0.0, 34.0, shade_nodes)
			multi(kinds[k][2][1], lm, xf[k], cell, true, 0.0, 34.0, shade_nodes)
			for i in range(first, shade_nodes.size()):
				shade_nodes[i][0].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			ray_trees.append([kinds[k][1][0], bark if k < 3 else barkp, xf[k], false])
			ray_trees.append([kinds[k][1][1], lm, xf[k], true])
		multi(kinds[k][1][0], bark if k < 3 else barkp, xf[k], cell, true, 34.0, 150.0, far_nodes)
		multi(kinds[k][1][1], lm, xf[k], cell, true, 34.0, 150.0, far_nodes)
	# bare, dead trees in front of the cave
	var dead := nature.make_broadleaf(71, 8.0, false)
	var dx := []
	for d in [Vector3(-9, 0, 4), Vector3(17, 0, 2), Vector3(-6, 0, 11), Vector3(14.5, 0, 8)]:
		var p: Vector3 = CAVE_CLEARING + d
		dx.append(on_ground(p.x, p.z, rng.randf_range(0.85, 1.1)))
		add_collider_cyl(p, 0.28, 4.0)
	multi(dead[0], Nature.pbr("bark", 0.6, false, 1.5, 0.1, Vector3(0.9, 0.88, 0.85)), dx, 40.0, true, 0.0, 110.0)


# ------------------------------------------------------------------ undergrowth

func indoors(x: float, z: float, pad: float) -> bool:
	for h in house_boxes:
		var o: Vector3 = h[0]
		var q := Vector2(x - o.x, z - o.z).rotated(h[2])
		if absf(q.x) < h[1].x + pad and absf(q.y) < h[1].y + pad:
			return true
	return false


func build_undergrowth() -> void:
	var g := ShaderMaterial.new()
	g.shader = load("res://shaders/blade.gdshader")
	var tufts := [nature.make_tuft(1, 26, 0.17, 0.0026, 0.11), nature.make_tuft(2, 22, 0.27, 0.003, 0.09)] if not light_build else [nature.make_tuft(1, 9, 0.20, 0.006, 0.16), nature.make_tuft(2, 9, 0.30, 0.006, 0.15)]
	var xf := [[], []]
	rng.seed = 7
	# grass grows thickest where the camera spends its time: the village, the trail's edges, the cave clearing
	var tries := 210000 if not light_build else 30000
	for i in tries:
		var x: float
		var z: float
		var pick := rng.randf()
		if pick < 0.60:
			var a := rng.randf() * TAU
			var r := sqrt(rng.randf()) * 32.0
			x = sin(a) * r
			z = cos(a) * r
		elif pick < 0.85:
			var s := rng.randi_range(1, PATH_N.size() - 2)
			var c: Vector3 = (PATH_N[s] as Vector3).lerp(PATH_N[s + 1], rng.randf())
			x = c.x + rng.randfn(0.0, 3.6)
			z = c.z + rng.randfn(0.0, 2.0)
		else:
			x = rng.randf_range(MIN_X, MAX_X)
			z = rng.randf_range(MIN_Z, MAX_Z - 8.0)
		if rng.randf() > openness(x, z) * 0.95 + (0.10 if pick > 0.6 else 0.04):
			continue
		if path_wear(x, z) > rng.randf_range(0.05, 0.45) or indoors(x, z, 0.12):
			continue
		xf[1 if small.get_noise_2d(x * 1.3 + 50.0, z * 1.3) > 0.14 else 0].append(on_ground(x, z, rng.randf_range(0.6, 1.25), 0.15))
	for k in 2:
		if light_build:
			multi(tufts[k], g, xf[k], 5.0, false, 0.0, 28.0, detail_nodes)
		else:
			multi(tufts[k], g, xf[k], 6.0, false, 0.0, 11.0, lush)
			multi(nature.make_tuft(k + 1, 11, [0.18, 0.28][k], [0.0060, 0.0068][k], [0.11, 0.10][k], 2), g, xf[k], 6.0, false, 11.0, 28.0, turf_nodes)
	# ferns
	var fx := []
	rng.seed = 12
	for i in (9000 if not light_build else 2500):
		var x := rng.randf_range(MIN_X - 4, MAX_X + 4)
		var z := rng.randf_range(MIN_Z - 4, MAX_Z - 6)
		if flat_len(Vector3(x, 0, z)) < WARD_R - 1.0 or Vector2(x - 8, z - 95).length() < 12.0 or dist_to_path(Vector3(x, 0, z)) < 1.7:
			continue
		if small.get_noise_2d(x * 0.8, z * 0.8 + 90.0) > -0.02:
			fx.append(on_ground(x, z, rng.randf_range(0.6, 1.4), 0.15))
	multi(nature.make_fern(), Nature.leaf_mat("fern_card", Vector3(1.15, 1.1, 0.9), 0.02), fx, 10.0, not light_build, 0.0, 46.0, detail_nodes)
	# loose thatch
	var straw := ShaderMaterial.new()
	straw.shader = load("res://shaders/blade.gdshader")
	for q in [["root", Vector3(0.10, 0.072, 0.035)], ["tip", Vector3(0.30, 0.225, 0.115)], ["dry", Vector3(0.38, 0.3, 0.17)], ["sway", 0.004]]:
		straw.set_shader_parameter(q[0], q[1])
	if not light_build:
		multi(nature.make_tuft(77, 14, 0.24, 0.0024, 0.05, 2), straw, carp.straws, 12.0, false, 0.0, 40.0, detail_nodes)
	# rocks: mossy boulders in the woods, pebbles by the trail
	rng.seed = 21
	var rk := Nature.pbr("rock", 0.8, true, 1.2, 0.8)
	var rx := [[], [], []]
	for i in 900:
		var x := rng.randf_range(MIN_X, MAX_X)
		var z := rng.randf_range(MIN_Z, MAX_Z - 8)
		var p := Vector3(x, 0, z)
		var big := i % 14 == 0
		if indoors(x, z, 0.5) or dist_to_path(p) < (2.6 if big else 1.1) or (big and (flat_len(p) < WARD_R + 1.0 or p.distance_to(CAVE_CLEARING) < 10.0)):
			continue
		var s := rng.randf_range(0.7, 2.0) if big else rng.randf_range(0.06, 0.24)
		var t := on_ground(x, z, s, 0.5)
		rx[rng.randi() % 3].append(t)
		if s > 1.0:
			add_collider_cyl(t.origin - Vector3(0, 0.5, 0), s * 0.44, s * 0.5 + 0.5)
	for v in 3:
		var rock := nature.make_rock(v, 48 if not light_build else 20)
		multi(rock, rk, rx[v], 24.0, true, 0.0, 90.0, null, true)
		ray_trees.append([nature.make_rock(v, 16), rk, rx[v], false])


# ------------------------------------------------------------------ village

func lamp(p: Vector3, energy: float, r: float, flicker: float, shadow := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = p
	l.light_color = Color(1.0, 0.58, 0.25)
	l.omni_range = r
	l.light_size = 0.05
	l.light_volumetric_fog_energy = 0.5
	l.shadow_enabled = shadow
	l.distance_fade_enabled = true
	l.distance_fade_begin = 38.0
	l.distance_fade_length = 8.0
	l.distance_fade_shadow = 14.0     # lamps cast shadows only when you stand near them
	world.add_child(l)
	main.lanterns.append([l, energy, flicker])
	return l


## Iron-framed lantern hanging at p.
func lantern_box(p: Vector3) -> void:
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		carp.box("iron", Vector3(0.014, 0.25, 0.014), Transform3D(Basis(), p + Vector3(s.x * 0.075, 0, s.y * 0.075)), 0.0, 0.002)
	carp.box("iron", Vector3(0.20, 0.022, 0.20), Transform3D(Basis(), p + Vector3(0, 0.135, 0)), 0.0, 0.006)
	carp.box("iron", Vector3(0.11, 0.05, 0.11), Transform3D(Basis(), p + Vector3(0, 0.165, 0)), 0.0, 0.01)
	carp.box("iron", Vector3(0.18, 0.022, 0.18), Transform3D(Basis(), p - Vector3(0, 0.13, 0)), 0.0, 0.006)
	carp.box("flame", Vector3(0.05, 0.11, 0.05), Transform3D(Basis(), p - Vector3(0, 0.045, 0)), 0.0, 0.02)


func add_lantern(p: Vector3, toward: Vector3) -> void:
	B.solid_cylinder(world, 0.12, 2.8, p)
	carp.post(p, 2.95, 0.15, 0.02)
	var d := (toward - p) * Vector3(1, 0, 1)
	d = d.normalized()
	carp.beam(p + Vector3(0, 2.66, 0) - d * 0.12, p + Vector3(0, 2.66, 0) + d * 0.62, 0.08, 0.08, Vector3.UP)
	carp.beam(p + Vector3(0, 2.25, 0) + d * 0.04, p + Vector3(0, 2.62, 0) + d * 0.38, 0.06, 0.06, Vector3.UP)
	var q := p + d * 0.52 + Vector3(0, 2.36, 0)
	carp.box("iron", Vector3(0.012, 0.14, 0.012), Transform3D(Basis(), q + Vector3(0, 0.24, 0)), 0.0, 0.002)
	lantern_box(q)
	lamp(q, 2.4, 9.0, 0.05)


func build_town() -> void:
	for i in HOUSES.size():
		var h: Array = HOUSES[i]
		var a := deg_to_rad(float(h[0]))
		build_cottage(Vector3(sin(a) * h[1], 0, cos(a) * h[1]), h[2], h[3], h[4], h[5], 41 + i * 7)
	var M := Carpentry.mats()
	# bench around the great tree
	for i in 8:
		var a := TAU * i / 8.0
		var o := Vector3(sin(a), 0, cos(a))
		var c := Vector3(-3, 0, -4)
		for r in [0.92, 1.10, 1.28]:
			carp.box("door", Vector3(r * 0.80, 0.045, 0.165), Transform3D(Basis(Vector3.UP, a), c + o * r + Vector3(0, 0.46, 0)), 0.01, 0.01)
		var a2 := a + TAU / 16.0
		carp.box("timber", Vector3(0.10, 0.46, 0.10), Transform3D(Basis(Vector3.UP, a2), c + Vector3(sin(a2), 0, cos(a2)) * 1.12 + Vector3(0, 0.22, 0)), 0.02, 0.012)
	add_collider_cyl(Vector3(-3, 0, -4), 1.35, 0.5)
	# the well
	var well := Vector3(6, 0, 2)
	B.solid_cylinder(world, 1.12, 1.0, well)
	for ring in 4:
		for i in 13:
			var a := TAU * (i + 0.5 * (ring % 2)) / 13.0
			carp.box("stone", Vector3(0.50, 0.215, 0.30), Transform3D(Basis(Vector3.UP, a), well + Vector3(sin(a), 0, cos(a)) * 0.93 + Vector3(0, 0.09 + ring * 0.215, 0)), 0.05, 0.03)
	for i in 11:
		var a := TAU * i / 11.0
		carp.box("stone", Vector3(0.60, 0.11, 0.40), Transform3D(Basis(Vector3.UP, a), well + Vector3(sin(a), 0, cos(a)) * 0.94 + Vector3(0, 0.88, 0)), 0.04, 0.03)
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.01, 0.014, 0.016)
	water.roughness = 0.04
	water.metallic_specular = 0.8
	B.mesh(world, B.cyl(0.8, 0.8, 0.02, 28), well + Vector3(0, 0.50, 0), water)
	for s in [-1.0, 1.0]:
		carp.box("timber", Vector3(0.15, 2.3, 0.15), Transform3D(Basis(), well + Vector3(s * 1.0, 1.15, 0)), 0.03, 0.016)
		for e in [-1.0, 1.0]:
			carp.beam(well + Vector3(s * 1.0, 1.75, 0), well + Vector3(s * 1.0, 2.2, e * 0.42), 0.08, 0.08, Vector3(s, 0, 0))
			carp.beam(well + Vector3(s * 1.18, 1.98, e * 0.78), well + Vector3(s * 1.18, 2.72, 0), 0.10, 0.07, Vector3(s, 0, 0))
	carp.beam(well + Vector3(-1.25, 1.55, 0), well + Vector3(1.35, 1.55, 0), 0.13, 0.13)
	carp.box("iron", Vector3(0.03, 0.30, 0.03), Transform3D(Basis(), well + Vector3(1.35, 1.42, 0)), 0.0, 0.006)
	var rope := B.paint_mat(Color(0.72, 0.6, 0.4), "rope")
	B.mesh(world, B.cyl(0.10, 0.10, 0.5, 14), well + Vector3(0, 1.55, 0), rope, Vector3(0, 0, 90))
	B.mesh(world, B.cyl(0.012, 0.012, 0.62, 8), well + Vector3(0.1, 1.24, 0.09), rope)
	var wr := Node3D.new()
	wr.position = well
	world.add_child(wr)
	carp.roof(wr, 2.75, 0.98, 1.86, 2.62, M["thatch"], 77)
	carp.barrel(well + Vector3(0.1, 0.92, 0.09), 0.13, 0.24)
	# market stall
	var stall := Vector3(10, 0, -7.5)
	var sb := StaticBody3D.new()
	world.add_child(sb)
	add_box(sb, Vector3(3.2, 1.0, 1.3), Transform3D(Basis(), stall + Vector3(0, 0.5, 0)))
	for i in 5:
		carp.box("door", Vector3(3.25, 0.045, 0.25), Transform3D(Basis(), stall + Vector3(0, 0.95, -0.52 + i * 0.26)), 0.01, 0.01)
	for sx in [-1.45, 1.45]:
		for sz in [-0.55, 0.55]:
			carp.box("timber", Vector3(0.11, 0.95, 0.11), Transform3D(Basis(), stall + Vector3(sx, 0.47, sz)), 0.02, 0.012)
		carp.post(stall + Vector3(sx, 0, 0.62), 2.75, 0.12, 0.015)
		carp.post(stall + Vector3(sx, 0, -0.85), 2.25, 0.12, 0.015)
		carp.beam(stall + Vector3(sx, 2.58, 0.72), stall + Vector3(sx, 2.05, -1.05), 0.08, 0.08, Vector3(1, 0, 0))
	carp.beam(stall + Vector3(-1.55, 2.60, 0.66), stall + Vector3(1.55, 2.60, 0.66), 0.08, 0.08)
	build_awning(stall + Vector3(0, 2.64, 0.70), 3.3, 1.95)
	rng.seed = 5
	var fruit := [Color(0.62, 0.10, 0.06), Color(0.72, 0.36, 0.06), Color(0.32, 0.42, 0.12), Color(0.35, 0.13, 0.26)]
	for b in 4:
		var bp := stall + Vector3(-1.1 + b * 0.73, 0.98, -0.05)
		carp.crate(bp + Vector3(0, -0.02, 0), 0.24, rng.randf_range(-0.1, 0.1))
		var fm := B.mat(fruit[b])
		fm.roughness = 0.35
		for f in 14:
			var fr := rng.randf_range(0.036, 0.046)
			B.mesh(world, B.sphere(fr, 16, 10), bp + Vector3(rng.randf_range(-0.09, 0.09), 0.235 + rng.randf_range(0.0, 0.06), rng.randf_range(-0.09, 0.09)), fm)
	# garden plots
	for g in [[Vector3(-12, 0, 9), 0.5], [Vector3(13, 0, 10), -0.6]]:
		build_garden(g[0], g[1])
	# crates, barrels, a haystack
	for c in [Vector3(12.3, 0, -9.2), Vector3(12.9, 0, -8.0), Vector3(-9.5, 0, -11), Vector3(4, 0, 13.5)]:
		var yaw := rng.randf_range(0.0, 0.7)
		carp.crate(c, 0.86, yaw)
		add_box(sb, Vector3(0.88, 0.9, 0.88), Transform3D(Basis(Vector3.UP, yaw), c + Vector3(0, 0.45, 0)))
	for b in [Vector3(-10.4, 0, -10.2), Vector3(9.4, 0, 12.4), Vector3(-14, 0, -2)]:
		B.solid_cylinder(world, 0.42, 1.0, b)
		carp.barrel(b, 0.42, 1.0)
	var hay := B.mesh(world, nature.make_rock(5, 40), Vector3(-15, 0.55, -6.5), M["thatch"])
	hay.scale = Vector3(2.5, 1.9, 2.3)
	hay.material_override = Nature.pbr("thatch", 0.7, true, 1.6, 0.0, Vector3(1.6, 1.45, 1.1))
	add_collider_cyl(Vector3(-15, 0, -6.5), 1.1, 1.4)
	for l in [[Vector3(-2.6, 0, 20.5), Vector3(0, 0, 20.5)], [Vector3(2.6, 0, 20.5), Vector3(0, 0, 20.5)], [Vector3(0, 0, -11), Vector3(0, 0, 0)], [Vector3(-9, 0, 4), Vector3(0, 0, 3)], [Vector3(10, 0, 4), Vector3(0, 0, 4)]]:
		add_lantern(l[0], l[1])
	# fences where the gardens meet the woods, and either side of the way out
	carp.fence([Vector3(-3.0, 0, 21.2), Vector3(-7.5, 0, 22.6), Vector3(-12.0, 0, 21.4)])
	carp.fence([Vector3(5.2, 0, 21.8), Vector3(8.0, 0, 22.4), Vector3(12.5, 0, 20.8)])
	for f in [[Vector3(-3.0, 0, 21.2), Vector3(-7.5, 0, 22.6)], [Vector3(-7.5, 0, 22.6), Vector3(-12.0, 0, 21.4)], [Vector3(5.2, 0, 21.8), Vector3(8.0, 0, 22.4)], [Vector3(8.0, 0, 22.4), Vector3(12.5, 0, 20.8)]]:
		var a: Vector3 = f[0]
		var c: Vector3 = f[1]
		add_box(sb, Vector3(0.2, 1.2, a.distance_to(c)), Transform3D(Basis.looking_at(c - a), (a + c) * 0.5 + Vector3(0, 0.6, 0)))
	carp.flush(world, M)


## Striped cloth sagging between the stall's poles.
func build_awning(p: Vector3, w: float, d: float) -> void:
	for i in 6:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := 14
		for j in n + 1:
			for e in 5:
				var u := (i + e / 4.0) / 6.0
				var v := float(j) / n
				var sag := -0.10 * sin(v * PI) - 0.035 * absf(sin(u * PI * 3.0)) * sin(v * PI)
				var hang := -0.20 * maxf(0.0, v - 0.90) * 10.0 * (0.8 + 0.2 * sin(u * 37.0))
				st.set_uv(Vector2(u * w, v * d))
				st.add_vertex(p + Vector3((u - 0.5) * w, -0.55 * v + sag + hang, -d * minf(v, 0.93)))
		for j in n:
			for e in 4:
				var a := j * 5 + e
				for q in [a, a + 5, a + 1, a + 1, a + 5, a + 6]:
					st.add_index(q)
		st.generate_normals()
		var m: StandardMaterial3D = B.paint_mat(Color(0.62, 0.20, 0.15) if i % 2 == 0 else Color(0.80, 0.74, 0.62), "cloth").duplicate()
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.backlight_enabled = true
		m.backlight = m.albedo_color * 0.5
		B.mesh(world, st.commit(), Vector3.ZERO, m)


func build_cottage(p: Vector3, w: float, d: float, h: float, tint: Vector3, sd: int) -> void:
	var root := Node3D.new()
	root.position = p
	root.rotation.y = atan2(-p.x, -p.z)
	world.add_child(root)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.25, 0.13, 0.05)
	glass.roughness = 0.12
	glass.emission_enabled = true
	glass.emission = Color(1.0, 0.5, 0.17)
	glass.emission_energy_multiplier = 1.5
	glass.normal_enabled = true
	glass.normal_texture = Nature.tex("plaster_n.jpg")
	main.window_mats.append(glass)
	var dx := carp.cottage(root, w, d, h, tint, glass, sd)
	var body := StaticBody3D.new()
	root.add_child(body)
	add_box(body, Vector3(w + 0.1, 6.0, d + 0.1), Transform3D(Basis(), Vector3(0, 3.0, 0)))
	house_boxes.append([p, Vector2(w * 0.5, d * 0.5), root.rotation.y])
	main.doors.append({"pos": root.transform * Vector3(dx, 0, d * 0.5 + 0.55), "out": root.basis.z.normalized(), "plaster": Color(0.86, 0.80, 0.68), "leaf": root.get_meta("leaf")})
	# what you glimpse as it opens: a dim passage lit by the hearth
	var hall := StandardMaterial3D.new()
	hall.albedo_color = Color(0.05, 0.035, 0.025)
	hall.emission_enabled = true
	hall.emission = Color(0.20, 0.085, 0.03)
	hall.emission_energy_multiplier = 0.5
	B.mesh(root, B.box_mesh(Vector3(1.3, 2.3, 0.05)), Vector3(dx, 1.15, d * 0.5 - 1.15), hall)
	for e in [-1.0, 1.0]:
		B.mesh(root, B.box_mesh(Vector3(0.05, 2.3, 1.0)), Vector3(dx + e * 0.60, 1.15, d * 0.5 - 0.72), hall)
	B.mesh(root, B.box_mesh(Vector3(1.3, 0.05, 1.0)), Vector3(dx, 2.28, d * 0.5 - 0.72), hall)
	B.mesh(root, B.box_mesh(Vector3(1.3, 0.05, 1.0)), Vector3(dx, 0.06, d * 0.5 - 0.72), hall)
	lamp(root.transform * ((root.get_meta("lamp") as Vector3) + Vector3(0, 0, 0.06)), 1.7, 5.0, 0.06, not light_build)
	lamp(root.transform * (root.get_meta("window") as Vector3), 0.9, 4.0, 0.03)


func build_garden(p: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var T := Transform3D(b, p)
	carp.fence([T * Vector3(-2.3, 0, -1.7), T * Vector3(2.3, 0, -1.7), T * Vector3(2.3, 0, 1.7), T * Vector3(-2.3, 0, 1.7), T * Vector3(-2.3, 0, -1.7)], 1.15, 0.95)
	var soil := Nature.pbr("path", 0.6, true, 1.6, 0.0, Vector3(0.42, 0.36, 0.32))
	var leaf := StandardMaterial3D.new()
	leaf.albedo_color = Color(0.20, 0.33, 0.12)
	leaf.roughness = 0.55
	leaf.backlight_enabled = true
	leaf.backlight = Color(0.12, 0.2, 0.05)
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cab := cabbage()
	var xs := []
	for i in 3:
		var row := B.mesh(world, nature.make_rock(i + 3, 32), T * Vector3(0, 0.0, -0.95 + i * 0.95), soil)
		row.basis = b * Basis.from_scale(Vector3(4.2, 0.34, 0.66))
		for k in 5:
			xs.append(Transform3D((b * Basis(Vector3.UP, rng.randf() * TAU)).scaled(Vector3.ONE * rng.randf_range(0.75, 1.1)), T * Vector3(-1.6 + k * 0.8, 0.10, -0.95 + i * 0.95)))
	multi(cab, leaf, xs, 30.0, true, 0.0, 45.0)
	var body := StaticBody3D.new()
	world.add_child(body)
	add_box(body, Vector3(4.7, 1.0, 3.5), Transform3D(b, p + Vector3(0, 0.5, 0)))
	house_boxes.append([p, Vector2(2.2, 1.6), yaw])


## Overlapping cupped leaves around a tight heart.
func cabbage() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := 0
	for ring in 4:
		var n := 5 + ring
		for i in n:
			var a := TAU * i / n + ring * 0.7
			var L := 0.10 + ring * 0.045
			var rise := 1.25 - ring * 0.33
			var o := Vector3(sin(a), 0, cos(a))
			var side := Vector3(o.z, 0, -o.x)
			for v in 6:
				for u in 5:
					var t := v / 5.0
					var s := u / 4.0 - 0.5
					var wd := L * 1.5 * sin(clampf(t * 0.9 + 0.12, 0, 1) * PI) * (1.0 + 0.0)
					var c := o * (0.015 + L * (t * cos(rise * (1.0 - t * 0.55)))) + Vector3(0, 0.02 + L * sin(rise) * t, 0)
					st.set_uv(Vector2(u / 4.0, t))
					st.add_vertex(c + side * s * wd + Vector3(0, absf(s) * wd * 0.35 + sin(s * 22.0 + t * 9.0) * 0.006 * t, 0) - o * s * s * wd * 0.5)
			for v in 5:
				for u in 4:
					var q := base + v * 5 + u
					for k in [q, q + 5, q + 1, q + 1, q + 5, q + 6]:
						st.add_index(k)
			base += 30
	st.generate_normals()
	return st.commit()


func build_ward_ring() -> void:
	var stone := Nature.pbr("rock", 0.9, true, 1.2, 0.7, Vector3(1.15, 1.18, 1.2))
	var rune := StandardMaterial3D.new()
	rune.albedo_color = Color(0.02, 0.05, 0.06)
	rune.emission_enabled = true
	rune.emission = Color(0.30, 0.85, 1.0)
	rune.emission_energy_multiplier = 2.2
	main.runes.append(rune)
	var meshes := [nature.make_rock(11, 40), nature.make_rock(12, 40), nature.make_rock(13, 40)]
	rng.seed = 31
	var a := 0.0
	while a < 360.0:
		var r := deg_to_rad(a)
		var p := Vector3(sin(r) * WARD_R, 0, cos(r) * WARD_R)
		a += 12.0
		if dist_to_path(p) < 2.6:
			continue
		var s := rng.randf_range(0.9, 1.2)
		var root := Node3D.new()
		root.position = p
		root.rotation = Vector3(rng.randf_range(-0.05, 0.05), atan2(-p.x, -p.z), rng.randf_range(-0.07, 0.07))
		world.add_child(root)
		var m := B.mesh(root, meshes[rng.randi() % 3], Vector3(0, 0.62 * s, 0), stone)
		m.scale = Vector3(0.72, 2.5 * s, 0.52)
		m.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		# three carved strokes, glowing faintly
		var strokes := []
		for k in 3:
			var c := Vector2([0.0, -0.07, 0.07][k], (1.0 + [0.0, 0.10, -0.08][k]) * s)
			var d := Vector2(0, [0.17, 0.08, 0.07][k]).rotated(deg_to_rad([0.0, 38.0, -42.0][k]))
			strokes.append([c - d, c + d])
		B.etch(root, m, strokes, 0.018, rune)
		add_collider_cyl(p, 0.42, 1.7)


# ------------------------------------------------------------------ cave

func build_cave() -> void:
	var rock := Nature.pbr("rock", 0.30, true, 1.6, 0.6, Vector3(0.40, 0.41, 0.43))
	var crag := []
	for v in 4:
		crag.append(nature.make_rock(20 + v, 150 if not light_build else 44, 0.045))
	var mouth := CAVE_MOUTH
	rng.seed = 33
	var boulders := [
		[Vector3(-9.6, 2.0, 4.0), Vector3(15, 17, 13)], [Vector3(9.6, 2.0, 4.0), Vector3(15, 17, 13)], [Vector3(0, 11.0, 7.5), Vector3(24, 15, 14)],
		[Vector3(-19, 2, 5), Vector3(20, 20, 16)], [Vector3(19, 2, 5), Vector3(20, 20, 16)], [Vector3(-32, 3, 6), Vector3(24, 24, 18)], [Vector3(32, 3, 6), Vector3(24, 24, 18)],
		[Vector3(-47, 3, 7), Vector3(25, 25, 19)], [Vector3(46, 3, 7), Vector3(25, 25, 19)], [Vector3(-60, 3, 8), Vector3(26, 25, 20)], [Vector3(0, 15, 17), Vector3(36, 24, 20)],
		[Vector3(-24, 13, 17), Vector3(34, 24, 20)], [Vector3(24, 13, 17), Vector3(34, 24, 20)], [Vector3(-50, 12, 19), Vector3(34, 24, 20)], [Vector3(50, 12, 19), Vector3(34, 24, 20)],
		[Vector3(-4.6, 0.3, -0.6), Vector3(3.6, 4.6, 3.2)], [Vector3(4.8, 0.3, -0.8), Vector3(3.8, 4.2, 3.2)], [Vector3(-7.6, 0.0, -2.2), Vector3(3.0, 2.6, 2.6)], [Vector3(8.2, 0.0, -1.8), Vector3(3.4, 2.8, 2.6)]]
	for b in boulders:
		var m := B.mesh(world, crag[rng.randi() % 4], mouth + b[0], rock)
		m.scale = b[1]
		m.rotation.y = rng.randf_range(-0.6, 0.6) + (PI if rng.randf() < 0.5 else 0.0)
		m.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	for k in 9:      # broken stones round the arch
		var a := lerpf(-1.45, 1.45, k / 8.0)
		var m2 := B.mesh(world, crag[k % 4], mouth + Vector3(sin(a) * 3.5, cos(a) * 3.3 + 0.7, 0.9 + rng.randf_range(-0.2, 0.3)), rock)
		m2.scale = Vector3(2.0, 2.5, 2.8) * rng.randf_range(0.85, 1.2)
		m2.rotation = Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, -a)
	# the throat of the cave, narrowing into blackness behind the mist
	var throat := SurfaceTool.new()
	throat.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 13:
		for i in 25:
			var u := i / 24.0
			var a := lerpf(-1.75, 1.75, u)
			var z := j * 0.75
			var r := 3.3 - z * 0.10 + small.get_noise_3d(a * 3.0, z * 1.4, 0.0) * 1.1
			throat.add_vertex(mouth + Vector3(sin(a) * r, maxf(cos(a) * r + 0.7, -0.1), 0.3 + z))
	for j in 12:
		for i in 24:
			var q := j * 25 + i
			for k in [q, q + 25, q + 1, q + 1, q + 25, q + 26]:
				throat.add_index(k)
	throat.generate_normals()
	var tm := Nature.pbr("rock", 0.5, true, 1.4, 0.0, Vector3(0.7, 0.7, 0.72))
	B.mesh(world, throat.commit(), Vector3.ZERO, tm)
	var dark := B.glow(Color(0.0, 0.0, 0.0))
	B.mesh(world, B.box_mesh(Vector3(8, 6, 0.2)), mouth + Vector3(0, 2.5, 8.6), dark)
	var hill := StaticBody3D.new()
	hill.collision_layer = LAYER_TREES | 1
	world.add_child(hill)
	for c in [[Vector3(60, 16, 14), Vector3(-30 - 3.2 + mouth.x, 6, mouth.z + 7)], [Vector3(60, 16, 14), Vector3(30 + 3.2 + mouth.x, 6, mouth.z + 7)], [Vector3(8, 12, 2), Vector3(mouth.x, 6, mouth.z + 6.5)]]:
		add_box(hill, c[0], Transform3D(Basis(), c[1]))
	# torches
	for tx in [-3.9, 3.9]:
		var p := mouth + Vector3(tx, 0, -2.4)
		add_collider_cyl(p, 0.15, 2.2)
		carp.post(p, 2.25, 0.12, 0.03)
		for i in 6:
			var a := TAU * i / 6.0
			carp.box("iron", Vector3(0.02, 0.26, 0.02), Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.35), p + Vector3(sin(a) * 0.11, 2.24, cos(a) * 0.11)), 0.0, 0.003)
		main.add_fire(world, p + Vector3(0, 2.32, 0), 0.5)
		lamp(p + Vector3(0, 2.6, -0.1), 3.4, 11.0, 0.30, not light_build)
	# graves
	for g in [Vector3(-3, 0, -6), Vector3(-1, 0, -3.5), Vector3(-4.5, 0, -1), Vector3(14, 0, -4), Vector3(15.5, 0, -1.5), Vector3(12.5, 0, -8), Vector3(-7, 0, -4.5), Vector3(11.5, 0, 3.5)]:
		var gp: Vector3 = CAVE_CLEARING + g
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.16, 0.16), rng.randf_range(-0.35, 0.35), rng.randf_range(-0.12, 0.12)))
		var hh := rng.randf_range(0.75, 1.05)
		carp.box("grave", Vector3(0.66, hh, 0.15), Transform3D(b, gp + b * Vector3(0, hh * 0.42, 0)), 0.05, 0.04)
		for q in 3:
			carp.box("grave", Vector3(0.60 - q * 0.17, 0.075, 0.145), Transform3D(b, gp + b * Vector3(0, hh * 0.92 + 0.03 + q * 0.07, 0)), 0.03, 0.03)
		var mound := B.mesh(world, nature.make_rock(rng.randi() % 9, 32), gp + Vector3(0, -0.02, -0.95), Nature.pbr("path", 0.6, true, 1.6, 0.0, Vector3(0.6, 0.52, 0.46)))
		mound.scale = Vector3(0.95, 0.62, 1.9)
	var gm := Carpentry.mats()
	gm["grave"] = Nature.pbr("rock", 1.1, true, 1.2, 0.7, Vector3(0.95, 0.97, 1.0))
	carp.flush(world, gm)
	var bone := StandardMaterial3D.new()
	bone.albedo_color = Color(0.56, 0.52, 0.42)
	bone.roughness = 0.75
	for i in 22:
		var p := CAVE_CLEARING + Vector3(rng.randf_range(-6, 8), 0, rng.randf_range(2, 12))
		var L := rng.randf_range(0.22, 0.42)
		var bn := B.turned([[0.001, 0.0], [0.028, 0.012], [0.030, 0.03], [0.014, 0.07], [0.012, L * 0.5], [0.014, L - 0.07], [0.030, L - 0.03], [0.026, L - 0.01], [0.001, L]], 12)
		B.mesh(world, bn, p + Vector3(0, 0.03, 0), bone, Vector3(88, rng.randf() * 360.0, 0))
	# a fallen trunk closes the old west road
	var lp := Vector3(-40, 0.0, -15.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	var rad := []
	for i in 14:
		var t := i / 13.0
		pts.append(Vector3(lerpf(-5.0, 5.0, t), 0.45 + sin(t * 5.0) * 0.08, sin(t * 2.0) * 0.3))
		rad.append(lerpf(0.55, 0.36, t))
	nature.tube(st, 0, pts, rad, 20)
	var trunk := B.mesh(world, st.commit(), lp + Vector3(0, height(lp.x, lp.z), 0), Nature.pbr("bark", 0.6, false, 1.5, 0.9), Vector3(0, 70, 0))
	trunk.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	var lb := StaticBody3D.new()
	world.add_child(lb)
	add_box(lb, Vector3(10.0, 1.6, 1.1), Transform3D(Basis(Vector3.UP, deg_to_rad(70)), lp + Vector3(0, 0.6 + height(lp.x, lp.z), 0)))
