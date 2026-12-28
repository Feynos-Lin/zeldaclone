extends RefCounted
## Grows the forest: branching broadleaf trees, pines, grass, ferns and rocks, all from code.
## Every tree also has a light version for the distance.

var rng := RandomNumberGenerator.new()
var small := FastNoiseLite.new()
var far := false          # building the distant version
var shade := false        # building the stand-in that only casts the shadow of a near tree
var cards := 0


func _init() -> void:
	small.frequency = 0.35
	small.seed = 9


static func tex(n: String) -> Texture2D:
	return load("res://assets/materials/" + n)


static func pbr(n: String, scale: float, tri := false, bump := 1.0, moss := 0.0, tint := Vector3.ONE) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/pbr.gdshader")
	m.set_shader_parameter("alb", tex(n + "_a.jpg"))
	m.set_shader_parameter("nrm", tex(n + "_n.jpg"))
	m.set_shader_parameter("orm", tex(n + "_r.jpg"))
	m.set_shader_parameter("scale", scale)
	m.set_shader_parameter("use_tri", tri)
	m.set_shader_parameter("bump", bump)
	m.set_shader_parameter("moss", moss)
	m.set_shader_parameter("tint", tint)
	return m


static func leaf_mat(card_name: String, tint := Vector3.ONE, sway := 0.05) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/leaf.gdshader")
	m.set_shader_parameter("alb", tex(card_name + ".png"))
	m.set_shader_parameter("nrm", tex(card_name + "_n.jpg"))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("sway", sway)
	return m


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
	cards += 1
	if shade:
		if cards % 3 != 0:
			rng.randf()
			return base
		s *= 1.6
	elif far:
		if cards % 6 != 0:
			rng.randf()
			return base
		s *= 2.2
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


func make_broadleaf(sd: int, H: float, leaves := true) -> Array:
	cards = 0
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
		var tp := pts; var tr := rad
		if lvl >= 2:       # twigs are buried in leaves: every other point will do
			tp = [pts[0], pts[seg / 2], pts[seg]]; tr = [rad[0], rad[seg / 2], rad[seg]]
		if lvl < (2 if far else 3 if shade else 4): wb = tube(wood, wb, tp, tr, ([7, 4, 3, 3] if far or shade else [18, 8, 5, 3])[lvl], 0.75 if lvl == 0 else 0.0)
		if lvl < 3:
			var n := [15, 7, 4][lvl] as int; var az := rng.randf() * TAU
			for i in n:
				var t := lerpf([0.42, 0.25, 0.3][lvl], 0.99, (i + rng.randf() * 0.6) / n); var k := mini(int(t * seg), seg); az += 2.4 + rng.randf_range(-0.4, 0.4)
				var ax: Vector3 = dirs[k]; var s := ax.cross(Vector3(0.3, 0.2, 1)).normalized(); var o := (s * cos(az) + ax.cross(s) * sin(az)); var spread := [0.85, 0.75, 0.8][lvl] as float
				var nd := (ax * (1.0 - spread * 0.55) + o * spread).normalized()
				if lvl == 0: nd = (nd + Vector3.UP * lerpf(-0.05, 0.6, t)).normalized()
				stack.append([pts[k], nd, L * [0.5, 0.52, 0.55][lvl] * (1.15 - t * 0.55), rad[k] * [0.5, 0.55, 0.6][lvl], lvl + 1])
		if lvl >= 2 and leaves:
			for i in (5 if lvl == 3 else 3):
				var k := mini(seg, 1 + int(seg * (i + rng.randf()) / 4.0)); var dd := ((dirs[k] as Vector3) + Vector3(rng.randfn(0, 0.6), rng.randfn(-0.05, 0.4), rng.randfn(0, 0.6))).normalized()
				lb = card(lv, lb, pts[k], dd, (Vector3.UP + Vector3(rng.randfn(0, 0.5), 0, rng.randfn(0, 0.5))).normalized(), rng.randf_range(0.65, 1.15), centre, rng.randf_range(0.05, 0.35))
	return [with_lods(wood.commit()) if not far and not shade else wood.commit(), lv.commit() if leaves else null]


func make_pine(sd: int, H: float) -> Array:
	cards = 0
	rng.seed = sd; var wood := SurfaceTool.new(); wood.begin(Mesh.PRIMITIVE_TRIANGLES); var lv := SurfaceTool.new(); lv.begin(Mesh.PRIMITIVE_TRIANGLES); var wb := 0; var lb := 0
	var pts := []; var rad := []; var lean := Vector2(rng.randfn(0, 0.015), rng.randfn(0, 0.015))
	for i in 18: var t := i / 17.0; pts.append(Vector3(lean.x * t * t * H + rng.randfn(0, 0.02), H * t - 0.3, lean.y * t * t * H)); rad.append(H * 0.0165 * (1.0 - t * 0.93))
	wb = tube(wood, wb, pts, rad, 14 if not far and not shade else 6, 0.5); var az := 0.0; var y := H * 0.2
	while y < H * 0.985:
		var t := y / H; var L := H * 0.2 * pow(1.0 - t, 0.75) + 0.25; az += 2.4 + rng.randf_range(-0.5, 0.5); var dead := t < 0.34 and rng.randf() < 0.75
		var o := Vector3(cos(az), lerpf(-0.18, 0.5, t), sin(az)).normalized(); var c: Vector3 = (pts[mini(int(t * 17), 17)] as Vector3) * Vector3(1, 0, 1) + Vector3(0, y - 0.3, 0); L *= rng.randf_range(0.7, 1.1)
		var bp := []; var br := []
		for i in 5: var q := i / 4.0; bp.append(c + o * L * q * (0.55 if dead else 1.0) + Vector3(0, -0.13 * L * q * q, 0)); br.append(0.05 * (1.0 - t * 0.7) * (1.0 - q * 0.8))
		if not far: wb = tube(wood, wb, bp, br, 5 if not shade else 3)
		if not dead:
			for i in 4:
				var q := 0.18 + i * 0.21; var s := L * (0.62 - q * 0.22) + 0.25
				for sd2 in [-1.0, 1.0, 0.0] if i == 3 else [-1.0, 1.0]:
					var dd := o.rotated(Vector3.UP, sd2 * rng.randf_range(0.55, 0.95)); lb = card(lv, lb, (bp[mini(int(q * 4.0 + 0.5), 4)] as Vector3), (dd + Vector3(0, rng.randf_range(-0.3, 0.05), 0)).normalized(), Vector3.UP + o * rng.randf_range(-0.3, 0.3), s, Vector3(c.x, y - 1.0, c.z), rng.randf_range(0.1, 0.35))
		y += rng.randf_range(0.1, 0.2) * (1.5 - t)
	return [with_lods(wood.commit()) if not far and not shade else wood.commit(), lv.commit()]


func make_tuft(sd: int, n: int, h: float, w: float, spread: float, seg := 4) -> ArrayMesh:
	rng.seed = sd; var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var b := 0
	for i in n:
		var a := rng.randf() * TAU; var o := Vector3(cos(a), 0, sin(a)); var p := o * rng.randf() * spread; var hh := h * rng.randf_range(0.45, 1.15); var lean := rng.randf_range(0.15, 0.75); var fa := rng.randf() * TAU; var side := Vector3(cos(fa), 0, sin(fa)); var g := rng.randf()
		for j in seg + 1:
			var t := j / float(seg); var c := p + Vector3(0, hh * (t - lean * 0.35 * t * t), 0) + o * lean * hh * t * t; var ww := w * (1.0 - pow(t, 1.8)) + 0.0004
			for s in [-1.0, 1.0]: st.set_normal((side.cross(Vector3.UP) + side * s * 0.4).normalized()); st.set_uv(Vector2(s * 0.5 + 0.5, t)); st.set_color(Color(g, 0, 0)); st.add_vertex(c + side * ww * s)
		for j in seg:
			var q := b + j * 2
			for k in [q, q + 1, q + 2, q + 1, q + 3, q + 2]: st.add_index(k)
		b += seg * 2 + 2
	return st.commit()


func make_fern() -> ArrayMesh:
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
	return st.commit()


## Boulders: a ball split along random planes, its edges worn round, then roughened.
## `seg` sets the detail; `strata` adds the horizontal ledges of a cliff.
func make_rock(v: int, seg := 48, strata := 0.0) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = v * 77 + 5
	var pn := PackedVector3Array()
	var pd := PackedFloat32Array()
	for i in 17:
		var a := i * 2.399963 + r.randf_range(-0.5, 0.5)
		var y := 1.0 - 2.0 * (i + 0.5) / 17.0 + r.randf_range(-0.12, 0.12)
		var q := sqrt(maxf(0.0, 1.0 - y * y))
		pn.append(Vector3(cos(a) * q, y, sin(a) * q).normalized())
		pd.append(r.randf_range(0.36, 0.49))
	var rough := FastNoiseLite.new()
	rough.seed = v
	rough.frequency = 2.2
	rough.fractal_octaves = 5
	rough.fractal_gain = 0.55
	var crack := FastNoiseLite.new()
	crack.seed = v + 100
	crack.frequency = 2.6
	crack.noise_type = FastNoiseLite.TYPE_CELLULAR
	crack.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = seg
	sm.rings = seg / 2
	var ar := sm.get_mesh_arrays()
	var vs: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	for i in vs.size():
		var d := vs[i].normalized()
		var acc := 0.0
		for j in pn.size():
			var c := d.dot(pn[j])
			if c > 0.05:
				acc += pow(c / pd[j], 14.0)         # soft minimum of the distances to each face
		var rad := pow(acc, -1.0 / 14.0)
		var p := d * rad
		rad += rough.get_noise_3dv(p) * (0.055 if strata == 0.0 else 0.10) - clampf(0.10 + crack.get_noise_3dv(p) * 0.10, 0.0, 0.1) * (0.35 if strata == 0.0 else 0.75)
		if strata > 0.0:   # upright splits down the face
			rad -= (1.0 - smoothstep(0.0, 0.09, absf(rough.get_noise_3d(p.x * 1.6 + 7.0, p.y * 0.35, p.z * 1.6)))) * 0.035
		if strata > 0.0:
			var st := fposmod(p.y * 7.0 + rough.get_noise_3dv(p * 0.6) * 2.0, 1.0)
			rad += (smoothstep(0.0, 0.7, st) - smoothstep(0.85, 1.0, st)) * strata * (1.0 - absf(d.y))
		vs[i] = d * rad
	# meet exactly at the seam
	ar[Mesh.ARRAY_VERTEX] = vs
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	st2.set_smooth_group(0)
	var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
	for i in ix:
		st2.add_vertex(vs[i])
	st2.index()
	st2.generate_normals()
	return with_lods(st2.commit()) if seg > 30 else st2.commit()
