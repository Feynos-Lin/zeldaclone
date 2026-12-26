extends Node3D
## Photoreal look test: a cottage in a forest clearing at golden hour, for Godot 4.8 Forward+.
## Walk with WASD / left stick, look with the mouse / right stick, Shift to run, 1-8 jump to viewpoints,
## F1 toggles global illumination, F2 volumetric light, F3 temporal upscaling, Esc quits.
## PHOTO_OUT=<dir> renders the viewpoints to PNG and quits.

const SIZE := 90.0
var rng := RandomNumberGenerator.new()
var hills := FastNoiseLite.new()
var small := FastNoiseLite.new()
var cam: Camera3D
var env: Environment
var hud: Label
var yaw := 0.0
var pitch := 0.0
const HOUSE := Vector3(5.6, 0, -7.0)
const SUN := Vector3(0.70, -0.50, -0.52)
const VIEWS := {
	"clearing": [Vector3(0.9, 1.5, 6.4), Vector3(2.5, 1.9, -6.0), 58.0],
	"cottage": [Vector3(0.6, 1.6, -1.6), Vector3(5.2, 1.75, -6.2), 50.0],
	"forest": [Vector3(-3.2, 0.75, 1.0), Vector3(-11.0, 1.9, -13.0), 48.0],
	"people": [Vector3(0.1, 1.35, 4.7), Vector3(0.42, 0.98, 0.0), 40.0],
	"face_hero": [Vector3(0.72, 1.62, 1.55), Vector3(0.37, 1.57, 0.45), 30.0],
	"face_guard": [Vector3(-0.30, 1.70, 0.68), Vector3(-1.03, 1.61, -0.35), 28.0],
	"face_lady": [Vector3(1.20, 1.50, 1.08), Vector3(1.25, 1.40, -0.10), 28.0],
	"face_child": [Vector3(1.55, 1.22, 2.02), Vector3(1.85, 1.10, 1.00), 28.0],
}

func tex(n: String) -> Texture2D: return load("res://materials/%s" % n)

func pbr(n: String, scale: float, tri := false, bump := 1.0, moss := 0.0, tint := Vector3.ONE) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load("res://pbr.gdshader")
	m.set_shader_parameter("alb", tex(n + "_a.jpg")); m.set_shader_parameter("nrm", tex(n + "_n.png")); m.set_shader_parameter("orm", tex(n + "_r.png"))
	m.set_shader_parameter("scale", scale); m.set_shader_parameter("use_tri", tri); m.set_shader_parameter("bump", bump); m.set_shader_parameter("moss", moss); m.set_shader_parameter("tint", tint)
	return m

func leaf_mat(card: String, tint := Vector3.ONE, sway := 0.05) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load("res://leaf.gdshader")
	m.set_shader_parameter("alb", tex(card + ".png")); m.set_shader_parameter("nrm", tex(card + "_n.png")); m.set_shader_parameter("tint", tint); m.set_shader_parameter("sway", sway)
	return m

# ------------------------------------------------------------------ terrain
func path_x(z: float) -> float: return sin(z * 0.16) * 1.5 - 0.2
func path_d(x: float, z: float) -> float:
	var d := absf(x - path_x(z))
	if z < -2.0 and z > -5.5 and x > 0.0 and x < 6.2: d = minf(d, absf(z + 3.6 - (x - 3.0) * 0.12))   # spur to the door
	return d
func height(x: float, z: float) -> float:
	var h := hills.get_noise_2d(x, z) * 2.6 + small.get_noise_2d(x, z) * 0.22
	h += maxf(0.0, Vector2(x, z).length() - 13.0) * 0.07
	h += pow(maxf(0.0, Vector2(x, z).length() - 20.0), 1.35) * 0.11
	var d := path_d(x, z); h -= 0.13 * exp(-d * d * 1.1)
	var hd := maxf(absf(x - HOUSE.x) - 3.6, absf(z - HOUSE.z) - 3.2)
	return lerpf(0.02, h, smoothstep(0.0, 2.6, hd))

func build_ground() -> void:
	var n := 360; var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in n + 1:
		for i in n + 1:
			var x := (float(i) / n - 0.5) * SIZE; var z := (float(j) / n - 0.5) * SIZE
			var d := path_d(x, z) + small.get_noise_2d(x * 3.0, z * 3.0) * 0.5
			var pth := 1.0 - smoothstep(0.45, 1.15, d)
			var clear := 1.0 - smoothstep(7.0, 13.0, Vector2(x - 1.0, z).length() + hills.get_noise_2d(x * 4.0, z * 4.0) * 7.0)
			var turf := maxf(clear, 0.12) * (1.0 - pth)
			st.set_color(Color(maxf(1.0 - turf - pth, 0.0), turf, pth)); st.set_uv(Vector2(x, z))
			var e := 0.12
			st.set_normal(Vector3(height(x - e, z) - height(x + e, z), 2.0 * e, height(x, z - e) - height(x, z + e)).normalized())
			st.set_tangent(Plane(1, 0, 0, 1)); st.add_vertex(Vector3(x, height(x, z), z))
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			for k in [a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1]: st.add_index(k)
	var m := ShaderMaterial.new(); m.shader = load("res://ground.gdshader")
	var l := ["floor", "turf", "path"]
	for i in 3:
		m.set_shader_parameter("a%d" % i, tex(l[i] + "_a.jpg")); m.set_shader_parameter("n%d" % i, tex(l[i] + "_n.png")); m.set_shader_parameter("o%d" % i, tex(l[i] + "_r.png"))
	add_mesh(st.commit(), m)

func add_mesh(mesh: Mesh, m: Material, t := Transform3D(), parent: Node = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = m; mi.transform = t; mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC; parent.add_child(mi); return mi

func multi(mesh: Mesh, m: Material, xf: Array, shadows := true, gi := false, far := 0.0, cell := 0.0) -> void:
	if cell > 0.0:   # split into grid cells so off-screen ones are culled
		var cells := {}
		for t in xf:
			var k := Vector2i(int(floor(t.origin.x / cell)), int(floor(t.origin.z / cell)))
			if not cells.has(k): cells[k] = []
			cells[k].append(t)
		for k in cells: multi(mesh, m, cells[k], shadows, gi, far)
		return
	if xf.is_empty(): return
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = mesh; mm.instance_count = xf.size()
	for i in xf.size(): mm.set_instance_transform(i, xf[i])
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC if gi else GeometryInstance3D.GI_MODE_DISABLED
	if far > 0.0: mi.visibility_range_end = far
	add_child(mi)

func on_ground(x: float, z: float, s: float, tilt := 0.0) -> Transform3D:
	var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-tilt, tilt))
	return Transform3D(b.scaled(Vector3.ONE * s), Vector3(x, height(x, z), z))

func free_at(x: float, z: float, pad: float) -> bool:
	return path_d(x, z) > pad and (absf(x - HOUSE.x) > 3.3 + pad * 0.4 or absf(z - HOUSE.z) > 2.8 + pad * 0.4)

# ------------------------------------------------------------------ trees
func tube(st: SurfaceTool, base: int, pts: Array, rad: Array, sides: int, flare := 0.0) -> int:
	var v := 0.0; var side := Vector3.RIGHT
	for i in pts.size():
		var dir: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		side = (side - dir * side.dot(dir)).normalized(); var up := dir.cross(side)
		if i > 0: v += (pts[i] as Vector3).distance_to(pts[i - 1])
		for k in sides + 1:
			var a := TAU * k / sides; var n := side * cos(a) + up * sin(a); var r: float = rad[i]
			if flare > 0.0:
				var low := exp(-(pts[i] as Vector3).y * 1.9)
				r *= 1.0 + flare * low * (0.7 + 0.8 * pow(absf(sin(a * 2.5 + 0.7)), 2.0)) + 0.05 * sin(a * 3.0 + v * 1.4)
			st.set_normal(n); st.set_tangent(Plane(-side * sin(a) + up * cos(a), 1.0)); st.set_uv(Vector2(float(k) / sides * maxf(1.0, roundf(rad[0] * 6.0)), v * 0.9)); st.add_vertex((pts[i] as Vector3) + n * r)
	for i in pts.size() - 1:
		for k in sides:
			var a := base + i * (sides + 1) + k; var b := a + sides + 1
			for q in [a, b, a + 1, a + 1, b, b + 1]: st.add_index(q)
	return base + pts.size() * (sides + 1)

func with_lods(am: ArrayMesh) -> ArrayMesh:
	var im := ImporterMesh.new(); im.add_surface(Mesh.PRIMITIVE_TRIANGLES, am.surface_get_arrays(0)); im.generate_lods(60.0, 25.0, []); return im.get_mesh()

func card(st: SurfaceTool, base: int, p: Vector3, dir: Vector3, up: Vector3, s: float, centre: Vector3, bend: float) -> int:
	var right := dir.cross(up).normalized(); up = right.cross(dir).normalized(); var g := rng.randf()
	for j in 3:
		var t := j * 0.5
		for i in 2:
			var q := p + dir * s * t + right * s * (i - 0.5) - up * bend * s * t * t
			st.set_normal((up * 0.55 + (q - centre).normalized()).normalized()); st.set_tangent(Plane(right, 1.0)); st.set_uv(Vector2(i, 1.0 - t))
			st.set_color(Color(g, clampf(0.35 + (q - centre).length() * 0.24, 0.3, 1.0), 0, t)); st.add_vertex(q)
	for j in 2:
		var a := base + j * 2
		for k in [a, a + 1, a + 2, a + 1, a + 3, a + 2]: st.add_index(k)
	return base + 6

func make_broadleaf(sd: int, H: float) -> Array:
	rng.seed = sd; var wood := SurfaceTool.new(); wood.begin(Mesh.PRIMITIVE_TRIANGLES); var lv := SurfaceTool.new(); lv.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wb := 0; var lb := 0; var stack := []
	stack.append([Vector3(0, -0.3, 0), Vector3(rng.randf_range(-0.06, 0.06), 1, rng.randf_range(-0.06, 0.06)).normalized(), H * 0.72, H * 0.027, 0])
	var centre := Vector3(0, H * 0.68, 0)
	while not stack.is_empty():
		var b: Array = stack.pop_back(); var p: Vector3 = b[0]; var d: Vector3 = b[1]; var L: float = b[2]; var r: float = b[3]; var lvl: int = b[4]
		var seg := [16, 8, 6, 4][lvl] as int; var pts := []; var rad := []; var dirs := []
		for i in seg + 1:
			pts.append(p); rad.append(r * (1.0 - 0.72 * i / seg)); dirs.append(d)
			d = (d + Vector3(rng.randfn(0, 1), rng.randfn(0, 1), rng.randfn(0, 1)) * [0.05, 0.13, 0.17, 0.2][lvl] + Vector3.UP * [0.02, 0.07, 0.03, -0.03][lvl]).normalized(); p += d * L / seg
		wb = tube(wood, wb, pts, rad, [18, 9, 6, 4][lvl], 0.75 if lvl == 0 else 0.0)
		if lvl < 3:
			var n := [15, 7, 4][lvl] as int; var az := rng.randf() * TAU
			for i in n:
				var t := lerpf([0.42, 0.25, 0.3][lvl], 0.99, (i + rng.randf() * 0.6) / n); var k := mini(int(t * seg), seg); az += 2.4 + rng.randf_range(-0.4, 0.4)
				var ax: Vector3 = dirs[k]; var s := ax.cross(Vector3(0.3, 0.2, 1)).normalized(); var o := (s * cos(az) + ax.cross(s) * sin(az)); var spread := [0.85, 0.75, 0.8][lvl] as float
				var nd := (ax * (1.0 - spread * 0.55) + o * spread).normalized()
				if lvl == 0: nd = (nd + Vector3.UP * lerpf(-0.05, 0.6, t)).normalized()
				stack.append([pts[k], nd, L * [0.5, 0.52, 0.55][lvl] * (1.15 - t * 0.55), rad[k] * [0.5, 0.55, 0.6][lvl], lvl + 1])
		if lvl >= 2:
			for i in (5 if lvl == 3 else 3):
				var k := mini(seg, 1 + int(seg * (i + rng.randf()) / 4.0)); var dd := ((dirs[k] as Vector3) + Vector3(rng.randfn(0, 0.6), rng.randfn(-0.05, 0.4), rng.randfn(0, 0.6))).normalized()
				lb = card(lv, lb, pts[k], dd, (Vector3.UP + Vector3(rng.randfn(0, 0.5), 0, rng.randfn(0, 0.5))).normalized(), rng.randf_range(0.65, 1.15), centre, rng.randf_range(0.05, 0.35))
	return [with_lods(wood.commit()), lv.commit()]

func make_pine(sd: int, H: float) -> Array:
	rng.seed = sd; var wood := SurfaceTool.new(); wood.begin(Mesh.PRIMITIVE_TRIANGLES); var lv := SurfaceTool.new(); lv.begin(Mesh.PRIMITIVE_TRIANGLES); var wb := 0; var lb := 0
	var pts := []; var rad := []; var lean := Vector2(rng.randfn(0, 0.015), rng.randfn(0, 0.015))
	for i in 18: var t := i / 17.0; pts.append(Vector3(lean.x * t * t * H + rng.randfn(0, 0.02), H * t - 0.3, lean.y * t * t * H)); rad.append(H * 0.0165 * (1.0 - t * 0.93))
	wb = tube(wood, wb, pts, rad, 14, 0.5); var az := 0.0; var y := H * 0.2
	while y < H * 0.985:
		var t := y / H; var L := H * 0.2 * pow(1.0 - t, 0.75) + 0.25; az += 2.4 + rng.randf_range(-0.5, 0.5); var dead := t < 0.34 and rng.randf() < 0.75
		var o := Vector3(cos(az), lerpf(-0.18, 0.5, t), sin(az)).normalized(); var c: Vector3 = (pts[mini(int(t * 17), 17)] as Vector3) * Vector3(1, 0, 1) + Vector3(0, y - 0.3, 0); L *= rng.randf_range(0.7, 1.1)
		var bp := []; var br := []
		for i in 5: var q := i / 4.0; bp.append(c + o * L * q * (0.55 if dead else 1.0) + Vector3(0, -0.13 * L * q * q, 0)); br.append(0.05 * (1.0 - t * 0.7) * (1.0 - q * 0.8))
		wb = tube(wood, wb, bp, br, 5)
		if not dead:
			for i in 4:
				var q := 0.18 + i * 0.21; var s := L * (0.62 - q * 0.22) + 0.25
				for sd2 in [-1.0, 1.0, 0.0] if i == 3 else [-1.0, 1.0]:
					var dd := o.rotated(Vector3.UP, sd2 * rng.randf_range(0.55, 0.95)); lb = card(lv, lb, (bp[mini(int(q * 4.0 + 0.5), 4)] as Vector3), (dd + Vector3(0, rng.randf_range(-0.3, 0.05), 0)).normalized(), Vector3.UP + o * rng.randf_range(-0.3, 0.3), s, Vector3(c.x, y - 1.0, c.z), rng.randf_range(0.1, 0.35))
		y += rng.randf_range(0.1, 0.2) * (1.5 - t)
	return [with_lods(wood.commit()), lv.commit()]

func build_forest() -> void:
	var bark := pbr("bark", 0.6, false, 1.5, 0.75); var barkp := pbr("bark", 0.75, false, 1.3, 0.3, Vector3(1.1, 0.82, 0.66))
	var kinds := [make_broadleaf(11, 11.5), make_broadleaf(29, 14.0), make_broadleaf(47, 9.0), make_pine(5, 17.0), make_pine(8, 13.0)]
	var xf := [[], [], [], [], []]; rng.seed = 99; var placed := [Vector2(-5.3, -4.4), Vector2(-9.4, 1.0), Vector2(10.6, -1.2)]
	xf[1].append(on_ground(-5.3, -4.4, 1.0)); xf[0].append(on_ground(-9.4, 1.0, 0.95)); xf[0].append(on_ground(10.6, -1.2, 0.9))
	var tries := 0
	while placed.size() < 230 and tries < 9000:
		tries += 1; var x := rng.randf_range(-43, 43); var z := rng.randf_range(-43, 43); var r := Vector2(x - 1.0, z).length()
		if r < 10.5 or not free_at(x, z, 1.7): continue
		# leave a gap towards the sun so light reaches the path and the cottage front
		var sd := Vector2(-SUN.x, -SUN.z).normalized(); var rel := Vector2(x, z) - Vector2(1.6, -1.0); var along := rel.dot(sd)
		if along > 0.0 and along < 27.0 and absf(rel.cross(sd)) < 4.2 and rng.randf() < 0.93: continue
		var ok := true
		for q in placed: if (q as Vector2).distance_to(Vector2(x, z)) < 2.7: ok = false; break
		if not ok: continue
		placed.append(Vector2(x, z)); var k := rng.randi_range(0, 4) if hills.get_noise_2d(x * 2.0, z * 2.0) > -0.05 else rng.randi_range(3, 4); xf[k].append(on_ground(x, z, rng.randf_range(0.8, 1.2)))
	for k in 5:
		multi(kinds[k][0], bark if k < 3 else barkp, xf[k], true, true, 0.0, 16.0)
		multi(kinds[k][1], leaf_mat("leaves_card", [Vector3(1, 1, 1), Vector3(1.15, 1.02, 0.75), Vector3(1.5, 1.0, 0.45)][k] * 1.15, 0.05) if k < 3 else leaf_mat("pine_card", Vector3(1.1, 1.15, 1.0), 0.03), xf[k], true, false, 0.0, 16.0)

# ------------------------------------------------------------------ undergrowth
func make_tuft(sd: int, n: int, h: float, w: float, spread: float) -> ArrayMesh:
	rng.seed = sd; var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var b := 0
	for i in n:
		var a := rng.randf() * TAU; var o := Vector3(cos(a), 0, sin(a)); var p := o * rng.randf() * spread; var hh := h * rng.randf_range(0.45, 1.15); var lean := rng.randf_range(0.15, 0.75); var fa := rng.randf() * TAU; var side := Vector3(cos(fa), 0, sin(fa)); var g := rng.randf()
		for j in 5:
			var t := j / 4.0; var c := p + Vector3(0, hh * (t - lean * 0.35 * t * t), 0) + o * lean * hh * t * t; var ww := w * (1.0 - pow(t, 1.8)) + 0.0004
			for s in [-1.0, 1.0]: st.set_normal((side.cross(Vector3.UP) + side * s * 0.4).normalized()); st.set_uv(Vector2(s * 0.5 + 0.5, t)); st.set_color(Color(g, 0, 0)); st.add_vertex(c + side * ww * s)
		for j in 4:
			var q := b + j * 2
			for k in [q, q + 1, q + 2, q + 1, q + 3, q + 2]: st.add_index(k)
		b += 10
	return st.commit()

func build_undergrowth() -> void:
	var g := ShaderMaterial.new(); g.shader = load("res://blade.gdshader"); var tufts := [make_tuft(1, 26, 0.17, 0.0026, 0.11), make_tuft(2, 22, 0.27, 0.003, 0.09)]
	var xf := [[], []]; rng.seed = 7
	for i in 90000:
		var x := rng.randf_range(-15, 17); var z := rng.randf_range(-16, 15)
		var clear := 1.0 - smoothstep(6.0, 13.5, Vector2(x - 1.0, z).length() + hills.get_noise_2d(x * 4.0, z * 4.0) * 7.0)
		if rng.randf() > clear * 0.95 + 0.04 or path_d(x, z) + small.get_noise_2d(x * 3.0, z * 3.0) * 0.5 < rng.randf_range(0.65, 1.2) or not free_at(x, z, 0.0): continue
		xf[1 if small.get_noise_2d(x * 1.3 + 50.0, z * 1.3) > 0.14 else 0].append(on_ground(x, z, rng.randf_range(0.6, 1.25), 0.15))
	for k in 2: multi(tufts[k], g, xf[k], false, false, 26.0, 4.0)
	# ferns
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var b := 0; rng.seed = 3
	for i in 11:
		var a := TAU * i / 11.0 + rng.randf_range(-0.2, 0.2); var L := rng.randf_range(0.55, 0.85); var o := Vector3(cos(a), 0, sin(a)); var side := Vector3(-o.z, 0, o.x); var rise := rng.randf_range(0.75, 1.1)
		for j in 7:
			var t := j / 6.0; var c := o * L * t * (0.55 + 0.45 * t) + Vector3(0, L * (rise * t - 0.85 * t * t), 0)
			for s in [-1.0, 1.0]: st.set_normal((Vector3.UP + o * 0.4 * t + side * s * 0.15).normalized()); st.set_tangent(Plane(side, 1)); st.set_uv(Vector2(s * 0.5 + 0.5, 1.0 - t)); st.set_color(Color(rng.randf(), 0.45 + 0.55 * t, 0, t)); st.add_vertex(c + side * s * L * 0.31 + Vector3(0, -0.04 * L, 0))
		for j in 6:
			var q := b + j * 2
			for k in [q, q + 1, q + 2, q + 1, q + 3, q + 2]: st.add_index(k)
		b += 14
	var fx := []; rng.seed = 12
	for i in 5200:
		var x := rng.randf_range(-26, 26); var z := rng.randf_range(-28, 24); var r := Vector2(x - 1.0, z).length()
		if r > 7.2 and free_at(x, z, 1.25) and small.get_noise_2d(x * 0.8, z * 0.8 + 90.0) > 0.02: fx.append(on_ground(x, z, rng.randf_range(0.6, 1.35), 0.15))
	multi(st.commit(), leaf_mat("fern_card", Vector3(1.15, 1.1, 0.9), 0.02), fx, true, false, 45.0, 8.0)
	# loose rocks
	var rk := pbr("rock", 0.8, true, 1.2, 0.8); rng.seed = 21; var meshes := []
	for v in 3:
		var sm := SphereMesh.new(); sm.radius = 0.5; sm.height = 1.0; sm.radial_segments = 48; sm.rings = 26; var ar := sm.get_mesh_arrays(); var nz := FastNoiseLite.new(); nz.seed = v; nz.frequency = 1.1; nz.noise_type = FastNoiseLite.TYPE_CELLULAR; nz.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		var vs: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
		for i in vs.size(): vs[i] = vs[i] * (0.8 + 0.42 * nz.get_noise_3dv(vs[i] * 1.6) + 0.1 * small.get_noise_3dv(vs[i] * 9.0)) * Vector3(1.0, 0.72, 0.85)
		ar[Mesh.ARRAY_VERTEX] = vs; var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar); var s2 := SurfaceTool.new(); s2.create_from(am, 0); s2.generate_normals(); meshes.append(s2.commit())
	var rx := [[], [], []]
	for p in [Vector3(-2.7, 1.1, -1.4), Vector3(-3.3, 0.6, -0.9), Vector3(2.7, 0.55, 3.0), Vector3(-4.6, 1.5, -7.2), Vector3(9.3, 1.2, 1.6)]: rx[rng.randi() % 3].append(on_ground(p.x, p.z, p.y, 0.3))
	for i in 420:
		var x := rng.randf_range(-24, 24); var z := rng.randf_range(-24, 24); var big := rng.randf() < 0.08
		if free_at(x, z, 1.4 if big else 0.55) and (Vector2(x, z).length() > 6.0 or not big): rx[rng.randi() % 3].append(on_ground(x, z, rng.randf_range(0.5, 1.4) if big else rng.randf_range(0.06, 0.2), 0.5))
	for v in 3: multi(meshes[v], rk, rx[v], true, true)

# ------------------------------------------------------------------ cottage
var boxes := {}
func box(m: String, size: Vector3, xf: Transform3D, wob := 0.0, bev := 0.012) -> void:
	## Bevelled box with UVs in metres, grain (U) along its longest side; wob warps it like hewn wood.
	if not boxes.has(m): boxes[m] = SurfaceTool.new(); boxes[m].begin(Mesh.PRIMITIVE_TRIANGLES)
	var st: SurfaceTool = boxes[m]; var h := size * 0.5; var off := Vector2(rng.randf() * 9.0, rng.randf() * 9.0); var big := size.max_axis_index(); var ns := Vector3(rng.randf(), rng.randf(), rng.randf()) * 50.0
	var warp := func(p: Vector3) -> Vector3: return p + Vector3(small.get_noise_3dv(p * 1.4 + ns), small.get_noise_3dv(p * 1.4 + ns + Vector3(9, 0, 0)), small.get_noise_3dv(p * 1.4 + ns + Vector3(0, 9, 0))) * wob
	for ax in 3:
		for s in [-1.0, 1.0]:
			var n := Vector3.ZERO; n[ax] = s; var ua := (ax + 1) % 3; var va := (ax + 2) % 3
			if va == big: var tmp := ua; ua = va; va = tmp
			var U := Vector3.ZERO; U[ua] = 1.0; var V := Vector3.ZERO; V[va] = 1.0; var nu := maxi(1, int(size[ua] / 0.35)) if wob > 0.0 else 1
			var us := [-h[ua], -h[ua] + bev]
			for i in range(1, nu): us.append(lerpf(-h[ua] + bev, h[ua] - bev, float(i) / nu))
			us.append_array([h[ua] - bev, h[ua]]); var vs := [-h[va], -h[va] + bev, h[va] - bev, h[va]]
			for i in us.size() - 1:
				for j in 3:
					var c := []
					for q in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:
						var uu: float = us[q[0]]; var vv: float = vs[q[1]]; var eu := 1.0 if q[0] == 0 or q[0] == us.size() - 1 else 0.0; var ev := 1.0 if q[1] == 0 or q[1] == 3 else 0.0
						var p: Vector3 = U * uu + V * vv + n * h[ax]; p -= n * bev * 0.5 * maxf(eu, ev); var nn := (n * 1.4 + U * signf(uu) * eu + V * signf(vv) * ev).normalized()
						c.append([xf * (warp.call(p) as Vector3), (xf.basis * nn).normalized(), Vector2(uu, vv) + off])
					var flip: bool = U.cross(V).dot(n) > 0.0
					for q in ([0, 2, 1, 0, 3, 2] if flip else [0, 1, 2, 0, 2, 3]):
						st.set_normal(c[q][1]); st.set_tangent(Plane((xf.basis * U).normalized(), 1.0)); st.set_uv(c[q][2]); st.add_vertex(c[q][0])

func beam(a: Vector3, b: Vector3, w: float, d: float, face := Vector3.BACK) -> void:
	var x := (b - a).normalized(); var z := (face - x * face.dot(x)).normalized(); box("timber", Vector3(a.distance_to(b), w, d), Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5), 0.05, 0.016)

func build_cottage() -> void:
	rng.seed = 41; var I := Basis(); var W := 6.0; var D := 4.6; var H := 2.55; var hw := W * 0.5; var hd := D * 0.5
	box("stone", Vector3(W + 0.24, 1.15, D + 0.24), Transform3D(I, Vector3(0, 0.12, 0)), 0.05, 0.03)
	# front wall (+Z) with door and window openings, the rest solid
	var dx := -1.35; var wx := 1.35
	for r in [[-hw, dx - 0.5, 0.0, H], [dx + 0.5, wx - 0.62, 0.0, H], [wx + 0.62, hw, 0.0, H], [dx - 0.5, dx + 0.5, 2.02, H], [wx - 0.62, wx + 0.62, 0.0, 1.0], [wx - 0.62, wx + 0.62, 1.95, H]]:
		box("plaster", Vector3(r[1] - r[0], r[3] - r[2], 0.3), Transform3D(I, Vector3((r[0] + r[1]) * 0.5, (r[2] + r[3]) * 0.5, hd - 0.15)), 0.0, 0.001)
	box("plaster", Vector3(W, H, 0.3), Transform3D(I, Vector3(0, H * 0.5, -hd + 0.15)))
	for s in [-1.0, 1.0]:
		box("plaster", Vector3(0.3, H, D), Transform3D(I, Vector3(s * (hw - 0.15), H * 0.5, 0)))
		# gable triangle, stepped thinly
		for i in 14: box("plaster", Vector3(0.26, 0.16, D * (1.0 - (i + 0.5) / 14.0)), Transform3D(I, Vector3(s * (hw - 0.15), H + 0.08 + i * 0.158, 0)), 0.0, 0.001)
		for z in [-hd + 0.1, 0.0, hd - 0.1]: beam(Vector3(s * (hw + 0.0), 0.68, z), Vector3(s * (hw + 0.0), H + (0.0 if z != 0.0 else 2.0), z), 0.2, 0.17, Vector3(s, 0, 0))
		for y in [0.78, H - 0.05]: beam(Vector3(s * hw, y, -hd), Vector3(s * hw, y, hd), 0.2, 0.18, Vector3(s, 0, 0))
		beam(Vector3(s * hw, 0.85, hd - 0.2), Vector3(s * hw, H - 0.1, 0.15), 0.15, 0.15, Vector3(s, 0, 0)); beam(Vector3(s * hw, 0.85, -hd + 0.2), Vector3(s * hw, H - 0.1, -0.15), 0.15, 0.15, Vector3(s, 0, 0))
		for e in [-1.0, 1.0]: beam(Vector3(s * (hw + 0.32), H - 0.3, e * (hd + 0.42)), Vector3(s * (hw + 0.32), H + 2.18, 0), 0.2, 0.08, Vector3(s, 0, 0))
	for x in [-hw + 0.1, dx - 0.6, dx + 0.6, 0.35, hw - 0.1]: beam(Vector3(x, 0.68 if absf(x - dx) > 0.7 else 0.0, hd), Vector3(x, H, hd), 0.2, 0.18)
	beam(Vector3(-hw, 0.78, hd), Vector3(dx - 0.6, 0.78, hd), 0.2, 0.18); beam(Vector3(dx + 0.6, 0.78, hd), Vector3(hw, 0.78, hd), 0.2, 0.18); beam(Vector3(-hw - 0.1, H - 0.05, hd), Vector3(hw + 0.1, H - 0.05, hd), 0.22, 0.2); beam(Vector3(dx - 0.62, 2.1, hd + 0.02), Vector3(dx + 0.62, 2.1, hd + 0.02), 0.18, 0.2); beam(Vector3(hw - 0.25, 0.9, hd), Vector3(hw - 0.98, H - 0.15, hd), 0.14, 0.15)
	# door: planks, iron straps, handle, step
	for i in 6: box("door", Vector3(0.158, 1.98, 0.055), Transform3D(I, Vector3(dx - 0.415 + i * 0.166, 1.02, hd - 0.13 + rng.randf_range(-0.004, 0.004))), 0.0, 0.01)
	for y in [0.45, 1.6]: box("iron", Vector3(0.84, 0.055, 0.012), Transform3D(I, Vector3(dx - 0.05, y, hd - 0.095)), 0.0, 0.004)
	box("iron", Vector3(0.03, 0.17, 0.045), Transform3D(I, Vector3(dx + 0.36, 1.03, hd - 0.075)), 0.0, 0.008); box("stone", Vector3(1.35, 0.2, 0.62), Transform3D(I, Vector3(dx, -0.02, hd + 0.33)), 0.05, 0.03)
	# window: frame, mullions, lit glass, shutters, sill
	for s in [-1.0, 1.0]:
		beam(Vector3(wx + s * 0.6, 0.98, hd + 0.01), Vector3(wx + s * 0.6, 1.98, hd + 0.01), 0.1, 0.16)
		for i in 3: box("door", Vector3(0.17, 1.0, 0.035), Transform3D(Basis(Vector3.UP, -s * 0.12), Vector3(wx + s * (0.76 + i * 0.178), 1.47, hd + 0.13)), 0.0, 0.008)
		for y in [1.15, 1.8]: box("door", Vector3(0.52, 0.08, 0.03), Transform3D(Basis(Vector3.UP, -s * 0.12), Vector3(wx + s * 0.935, y, hd + 0.165)), 0.0, 0.006)
	beam(Vector3(wx - 0.66, 1.97, hd + 0.01), Vector3(wx + 0.66, 1.97, hd + 0.01), 0.1, 0.17); beam(Vector3(wx - 0.74, 0.97, hd + 0.05), Vector3(wx + 0.74, 0.97, hd + 0.05), 0.08, 0.28)
	for x in [-0.2, 0.2]: box("door", Vector3(0.035, 0.95, 0.04), Transform3D(I, Vector3(wx + x, 1.47, hd - 0.09)), 0.0, 0.006)
	for y in [1.3, 1.63]: box("door", Vector3(1.15, 0.035, 0.04), Transform3D(I, Vector3(wx, y, hd - 0.09)), 0.0, 0.006)
	box("glass", Vector3(1.2, 0.98, 0.01), Transform3D(I, Vector3(wx, 1.47, hd - 0.11)), 0.0, 0.001)
	box("stone", Vector3(0.95, 5.6, 0.85), Transform3D(I, Vector3(hw - 0.9, 2.8, -0.75)), 0.07, 0.04); box("stone", Vector3(1.12, 0.2, 1.02), Transform3D(I, Vector3(hw - 0.9, 5.5, -0.75)), 0.05, 0.04)
	# lantern by the door
	var lp := Vector3(dx + 0.95, 1.86, hd + 0.3); beam(Vector3(lp.x, 2.12, hd), Vector3(lp.x, 2.12, hd + 0.42), 0.05, 0.05, Vector3.UP)
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]: box("iron", Vector3(0.012, 0.21, 0.012), Transform3D(I, lp + Vector3(s.x * 0.06, 0, s.y * 0.06)), 0.0, 0.002)
	box("iron", Vector3(0.16, 0.02, 0.16), Transform3D(I, lp + Vector3(0, 0.11, 0)), 0.0, 0.005); box("iron", Vector3(0.15, 0.02, 0.15), Transform3D(I, lp - Vector3(0, 0.11, 0)), 0.0, 0.005); box("flame", Vector3(0.05, 0.1, 0.05), Transform3D(I, lp - Vector3(0, 0.03, 0)), 0.0, 0.02)
	var house := Node3D.new(); house.position = HOUSE; add_child(house)
	var glass := StandardMaterial3D.new(); glass.albedo_color = Color(0.25, 0.13, 0.05); glass.roughness = 0.12; glass.emission_enabled = true; glass.emission = Color(1.0, 0.5, 0.17); glass.emission_energy_multiplier = 1.5; glass.normal_enabled = true; glass.normal_texture = tex("plaster_n.png")
	var flame := StandardMaterial3D.new(); flame.emission_enabled = true; flame.emission = Color(1.0, 0.6, 0.22); flame.emission_energy_multiplier = 14.0
	var iron := StandardMaterial3D.new(); iron.albedo_color = Color(0.05, 0.048, 0.045); iron.metallic = 0.8; iron.roughness = 0.55
	var mats := {"stone": pbr("stone", 0.42, false, 1.5, 0.35), "plaster": pbr("plaster", 0.36, true, 1.1), "timber": pbr("timber", 0.7, false, 1.4), "door": pbr("timber", 0.9, false, 1.3, 0.0, Vector3(1.25, 1.0, 0.8)), "iron": iron, "glass": glass, "flame": flame}
	for k in boxes: add_mesh(boxes[k].commit(), mats[k], Transform3D(), house)
	for l in [[lp, 1.6, 5.0], [Vector3(wx, 1.4, hd + 0.5), 0.9, 4.0]]:
		var o := OmniLight3D.new(); o.position = l[0] + Vector3(0, 0, 0.06); o.light_color = Color(1.0, 0.58, 0.25); o.light_energy = l[1]; o.omni_range = l[2]; o.shadow_enabled = l[0] == lp; o.light_size = 0.04; o.light_volumetric_fog_energy = 1.5; house.add_child(o)
	build_roof(house, W + 0.9, hd + 0.62, H - 0.42, H + 2.32)

func build_roof(house: Node3D, L: float, run: float, eave: float, ridge: float) -> void:
	var n1 := FastNoiseLite.new(); n1.frequency = 0.9; n1.seed = 5
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); st.set_smooth_group(0); var nu := 110; var nv := 90
	# one skin from under the front eave, over the ridge, to under the back eave
	var prof := func(t: float) -> Vector3:   # returns (z, y, v metres)
		var s := (t - 0.5) * 2.0; var a := absf(s); var e := clampf((a - 0.86) / 0.14, 0.0, 1.0); var k := minf(a / 0.86, 1.0)
		var z := run * k; var y := lerpf(ridge, eave, k) + 0.34 - 0.16 * k * k + 0.05 * exp(-pow(k * 7.0, 2.0))
		var ang := e * PI; z += sin(ang) * 0.13 - (e * 0.5 if e > 0.5 else 0.0) * 0.4; y -= (1.0 - cos(ang)) * 0.17
		return Vector3(z * signf(s), y, a * 3.6 * signf(s))
	for j in nv + 1:
		for i in nu + 1:
			var x := (float(i) / nu - 0.5) * L; var p: Vector3 = prof.call(float(j) / nv); var ex := smoothstep(L * 0.5 - 0.16, L * 0.5, absf(x))
			var q := Vector3(x, p.y - ex * ex * 0.16, p.x) + Vector3(0, n1.get_noise_2d(x * 1.6, p.z * 2.2) * 0.09 + n1.get_noise_2d(x * 14.0, p.z * 2.0) * 0.035 - 0.05 * pow(sin(x * 0.9 / L * PI + 1.57), 2.0), 0)
			st.set_uv(Vector2(x, p.z)); st.add_vertex(q)
	for j in nv:
		for i in nu:
			var a := j * (nu + 1) + i
			for k in [a, a + 1, a + nu + 1, a + 1, a + nu + 2, a + nu + 1]: st.add_index(k)
	st.generate_normals(); st.generate_tangents(); var m := pbr("thatch", 0.62, false, 1.7, 0.55); add_mesh(st.commit(), m, Transform3D(), house)
	# loose straw along the eaves, gable ends and ridge
	var straw := ShaderMaterial.new(); straw.shader = load("res://blade.gdshader"); straw.set_shader_parameter("root", Vector3(0.10, 0.072, 0.035)); straw.set_shader_parameter("tip", Vector3(0.30, 0.225, 0.115)); straw.set_shader_parameter("dry", Vector3(0.38, 0.3, 0.17)); straw.set_shader_parameter("sway", 0.004)
	var tuft := make_tuft(77, 16, 0.24, 0.0022, 0.05); var xf := []; rng.seed = 6
	for i in 4200:
		var side := 1.0 if rng.randf() < 0.65 else -1.0; var x := rng.randf_range(-L * 0.5, L * 0.5); var p: Vector3 = prof.call(0.5 + side * rng.randf_range(0.418, 0.462)); var dn := Vector3(rng.randfn(0, 0.14), -0.72, side * 0.7).normalized(); var sd := dn.cross(Vector3.RIGHT).normalized()
		xf.append(Transform3D(Basis(sd.cross(dn), dn, sd).scaled(Vector3.ONE * rng.randf_range(0.6, 1.1)), HOUSE + Vector3(x, p.y - 0.02, p.x - side * 0.05)))
	for i in 3000:   # surface wisps
		var side := 1.0 if rng.randf() < 0.7 else -1.0; var t := rng.randf_range(0.02, 0.41); var x := rng.randf_range(-L * 0.49, L * 0.49); var p: Vector3 = prof.call(0.5 + side * t); var dn := Vector3(rng.randfn(0, 0.12), -0.6, side * 0.72).normalized(); var sd := dn.cross(Vector3.RIGHT).normalized()
		xf.append(Transform3D(Basis(sd.cross(dn), dn, sd).scaled(Vector3(0.7, rng.randf_range(0.5, 1.0), 0.35)), HOUSE + Vector3(x, p.y - 0.01, p.x)))
	multi(tuft, straw, xf, true)

func build_fence() -> void:
	boxes = {}; rng.seed = 8; var prev := Vector3.ZERO
	for i in 8:
		var z := 4.6 - i * 1.35; var x := path_x(z) - 1.95; var p := Vector3(x, height(x, z), z)
		box("timber", Vector3(0.13, 1.25, 0.12), Transform3D(Basis(Vector3(0, 0, 1), rng.randf_range(-0.07, 0.07)), p + Vector3(0, 0.45, 0)), 0.05, 0.015)
		if i > 0 and i != 5:
			for y in [0.42, 0.82]: beam(prev + Vector3(0.07, y + rng.randf_range(-0.05, 0.05), 0), p + Vector3(0.07, y + rng.randf_range(-0.05, 0.05), 0), 0.09, 0.05, Vector3.RIGHT)
		prev = p
	add_mesh(boxes["timber"].commit(), pbr("timber", 0.8, false, 1.4, 0.6, Vector3(1.25, 1.25, 1.2)))

const PEOPLE := {   # name: [x, z, turn (degrees, 0 faces the camera path)]
	"hero": [0.35, 0.45, 4.0], "guard": [-1.05, -0.35, 22.0], "lady": [1.25, -0.10, -20.0], "child": [1.85, 1.00, -34.0],
}
var bodies: Array[Skeleton3D] = []
var age := 0.0

func build_people() -> void:
	for n: String in PEOPLE:
		if not ResourceLoader.exists("res://people/%s.glb" % n): continue
		var q: Array = PEOPLE[n]; var p: Node3D = (load("res://people/%s.glb" % n) as PackedScene).instantiate(); p.name = n
		p.position = Vector3(q[0], height(q[0], q[1]) - 0.004, q[1]); p.rotation_degrees.y = q[2]; add_child(p)
		for m: MeshInstance3D in p.find_children("*", "MeshInstance3D", true, false):
			m.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC; m.extra_cull_margin = 0.5
			for i in m.mesh.get_surface_count(): m.set_surface_override_material(i, person_mat(m.mesh.surface_get_material(i), n))
		bodies.append(p.find_children("*", "Skeleton3D", true, false)[0])

func person_mat(src: BaseMaterial3D, who: String) -> Material:
	var n := src.resource_name.get_slice(".", 0)
	if n == "hair" or n == "brow":
		var h := ShaderMaterial.new(); h.shader = load("res://hair.gdshader"); h.set_shader_parameter("alb", src.albedo_texture); h.set_shader_parameter("shine", 1.0 if n == "hair" else 0.2); return h
	var m: StandardMaterial3D = src.duplicate(); m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	match n:
		"skin": m.albedo_color = Color(0.86, 0.84, 0.83) * (0.80 if who == "lady" else 1.0); m.albedo_color.a = 1.0; m.subsurf_scatter_enabled = true; m.subsurf_scatter_strength = 0.22; m.subsurf_scatter_skin_mode = true; m.metallic_specular = 0.42
		"eye": m.albedo_color = Color(0.8, 0.8, 0.8); m.roughness = 0.08; m.metallic_specular = 0.6; m.clearcoat_enabled = true; m.clearcoat = 1.0; m.clearcoat_roughness = 0.03
		"lash": m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"steel", "mail", "gold", "leather", "boots", "soles", "glove", "wood", "shieldwood", "rope": pass
		_: m.albedo_color = Color(0.80, 0.80, 0.80); m.rim_enabled = true; m.rim = 0.10; m.rim_tint = 0.9; m.metallic_specular = 0.25   # wool and linen fuzz
	return m

func turn(s: Skeleton3D, bone: String, axis: Vector3, a: float) -> void:
	var i := s.find_bone(bone)
	if i < 0: return
	var g := s.get_bone_global_rest(i).basis.orthonormalized(); var ax := (g.inverse() * axis).normalized()   # axis given in body space
	s.set_bone_pose_rotation(i, s.get_bone_rest(i).basis.get_rotation_quaternion() * Quaternion(ax, a))

func idle(t: float) -> void:   # quiet standing: breathing, small weight shifts, glances
	for k in bodies.size():
		var s := bodies[k]; var u := t * (0.9 + 0.13 * k) + k * 2.1; var br := sin(u * 1.5)
		turn(s, "spine03", Vector3.RIGHT, -0.010 * br); turn(s, "spine02", Vector3.RIGHT, -0.008 * br); turn(s, "spine05", Vector3.BACK, 0.010 * sin(u * 0.37))
		turn(s, "clavicle.L", Vector3.BACK, 0.012 * br); turn(s, "clavicle.R", Vector3.BACK, -0.012 * br)
		turn(s, "neck02", Vector3.UP, 0.12 * sin(u * 0.31) * sin(u * 0.17 + 1.0)); turn(s, "head", Vector3.RIGHT, 0.03 * sin(u * 0.43 + 0.6))

func build_light() -> void:
	var sun := DirectionalLight3D.new(); sun.basis = Basis.looking_at(SUN); sun.light_color = Color(1.0, 0.85, 0.66); sun.light_energy = 4.4; sun.light_angular_distance = 0.6; sun.shadow_enabled = true; sun.directional_shadow_max_distance = 48.0; sun.directional_shadow_split_1 = 0.08; sun.directional_shadow_split_2 = 0.2; sun.directional_shadow_split_3 = 0.45; sun.directional_shadow_blend_splits = true; sun.light_volumetric_fog_energy = 1.7; sun.light_indirect_energy = 1.3; add_child(sun)
	env = Environment.new(); env.background_mode = Environment.BG_SKY; var sm := PhysicalSkyMaterial.new(); sm.turbidity = 7.0; sm.energy_multiplier = 4.0; sm.ground_color = Color(0.1, 0.08, 0.05); env.sky = Sky.new(); env.sky.sky_material = sm
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.ambient_light_energy = 1.0; env.ambient_light_sky_contribution = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_AGX; env.tonemap_exposure = 1.55; env.tonemap_white = 8.0
	env.sdfgi_enabled = true; env.sdfgi_use_occlusion = true; env.sdfgi_cascades = 4; env.sdfgi_min_cell_size = 0.2; env.sdfgi_bounce_feedback = 0.5; env.sdfgi_energy = 1.6
	env.ssao_enabled = true; env.ssao_radius = 0.7; env.ssao_intensity = 1.6; env.ssil_enabled = true; env.ssil_intensity = 1.0
	env.volumetric_fog_enabled = true; env.volumetric_fog_density = 0.012; env.volumetric_fog_anisotropy = 0.72; env.volumetric_fog_length = 60.0; env.volumetric_fog_albedo = Color(0.95, 0.93, 0.9); env.volumetric_fog_ambient_inject = 0.12
	env.glow_enabled = true; env.glow_intensity = 0.5; env.glow_bloom = 0.03; env.glow_hdr_threshold = 1.2; env.ssr_enabled = true
	env.adjustment_enabled = true; env.adjustment_contrast = 1.06; env.adjustment_saturation = 1.08
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)

# ------------------------------------------------------------------ run
func _ready() -> void:
	hills.frequency = 0.022; hills.seed = 4; small.frequency = 0.35; small.seed = 9
	build_light(); build_ground(); build_forest(); build_undergrowth(); build_cottage(); build_fence(); build_people(); idle(0.0)
	cam = Camera3D.new(); cam.near = 0.05; cam.far = 220.0; add_child(cam); cam.current = true
	get_viewport().mesh_lod_threshold = 1.0
	if OS.has_environment("PHOTO_OUT"): shots(); return
	hud = Label.new(); hud.position = Vector2(16, 12); hud.add_theme_color_override("font_outline_color", Color.BLACK); hud.add_theme_constant_override("outline_size", 5); add_child(hud)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED; view("clearing")

func view(k: String) -> void:
	var v: Array = VIEWS[k]; var p: Vector3 = v[0]; var t: Vector3 = v[1]; p.y += height(p.x, p.z); t.y += height(t.x, t.z); cam.position = p; cam.look_at(t); cam.fov = v[2]; yaw = cam.rotation.y; pitch = cam.rotation.x
	var a := CameraAttributesPractical.new(); a.dof_blur_far_enabled = true; var close := k.begins_with("face"); var grp := k == "people"
	a.dof_blur_far_distance = 1.7 if close else (6.5 if grp else 16.0); a.dof_blur_far_transition = 2.5 if close else (5.0 if grp else 25.0); a.dof_blur_amount = 0.10 if close else (0.06 if grp else 0.03); cam.attributes = a

func shots() -> void:
	var list := OS.get_environment("PHOTO_VIEWS").split(",", false)
	if list.is_empty(): list = PackedStringArray(VIEWS.keys())
	for k in list:
		view(k)
		for i in (int(OS.get_environment("PHOTO_FRAMES")) if OS.has_environment("PHOTO_FRAMES") else 30): await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("PHOTO_OUT").path_join(k + ".png")); print("shot ", k, " tris ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit()

func _input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and hud: yaw -= e.relative.x * 0.0022; pitch = clampf(pitch - e.relative.y * 0.0022, -1.4, 1.4)
	if e is InputEventKey and e.pressed and not e.echo and hud:
		match e.keycode:
			KEY_ESCAPE: get_tree().quit()
			KEY_1: view("clearing")
			KEY_2: view("cottage")
			KEY_3: view("forest")
			KEY_4: view("people")
			KEY_5: view("face_hero")
			KEY_6: view("face_guard")
			KEY_7: view("face_lady")
			KEY_8: view("face_child")
			KEY_F1: env.sdfgi_enabled = not env.sdfgi_enabled
			KEY_F2: env.volumetric_fog_enabled = not env.volumetric_fog_enabled
			KEY_F3: 
				var vp := get_viewport(); var on := vp.scaling_3d_mode != Viewport.SCALING_3D_MODE_FSR2; vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if on else Viewport.SCALING_3D_MODE_BILINEAR; vp.scaling_3d_scale = 0.67 if on else 1.0; vp.use_taa = not on

func _process(dt: float) -> void:
	if hud == null: return
	yaw -= Input.get_joy_axis(0, JOY_AXIS_RIGHT_X) * dt * 2.2 * float(absf(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)) > 0.15); pitch = clampf(pitch - Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y) * dt * 1.6 * float(absf(Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)) > 0.15), -1.4, 1.4)
	cam.rotation = Vector3(pitch, yaw, 0)
	var m := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	var j := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if j.length() > 0.2: m += j
	if m.length() > 0.0:
		var p := cam.position + (Basis(Vector3.UP, yaw) * Vector3(m.x, 0, m.y)).limit_length(1.0) * dt * (5.5 if Input.is_physical_key_pressed(KEY_SHIFT) or Input.is_joy_button_pressed(0, JOY_BUTTON_LEFT_STICK) else 2.2)
		p.x = clampf(p.x, -38, 38); p.z = clampf(p.z, -38, 38); p.y = lerpf(p.y, height(p.x, p.z) + 1.6, minf(1.0, dt * 8.0)); cam.position = p
	age += dt; idle(age)
	hud.text = "%d fps   %s   1-8 views · F1 bounce light %s · F2 light shafts %s · F3 FSR2 upscaling %s · Esc quit" % [Engine.get_frames_per_second(), RenderingServer.get_video_adapter_name(), "on" if env.sdfgi_enabled else "off", "on" if env.volumetric_fog_enabled else "off", "on" if get_viewport().scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2 else "off"]
