extends RefCounted
## Timber-framed cottages, fences, posts and stonework: bevelled, slightly warped
## pieces with real-world texture scale, gathered into one mesh per material.

const Nature = preload("res://scripts/nature.gd")

var rng := RandomNumberGenerator.new()
var small := FastNoiseLite.new()
var world: Node3D
var straws: Array = []          # thatch wisps, drawn as grass
static var _mats := {}


func _init(w: Node3D) -> void:
	world = w
	small.frequency = 0.35
	small.seed = 9
	rng.seed = 41


static func mats(plaster_tint := Vector3.ONE) -> Dictionary:
	if _mats.is_empty():
		var iron := StandardMaterial3D.new()
		iron.albedo_color = Color(0.05, 0.048, 0.045)
		iron.metallic = 0.8
		iron.roughness = 0.55
		var flame := StandardMaterial3D.new()
		flame.emission_enabled = true
		flame.emission = Color(1.0, 0.6, 0.22)
		flame.emission_energy_multiplier = 14.0
		_mats = {"stone": Nature.pbr("stone", 0.42, false, 1.5, 0.35), "timber": Nature.pbr("timber", 0.7, false, 1.4), "door": Nature.pbr("timber", 0.9, false, 1.3, 0.0, Vector3(1.25, 1.0, 0.8)),
			"iron": iron, "flame": flame, "thatch": Nature.pbr("thatch", 0.62, false, 1.7, 0.55), "wood": Nature.pbr("timber", 0.8, false, 1.4, 0.15, Vector3(1.1, 0.95, 0.8))}
	var d := _mats.duplicate()
	d["plaster"] = Nature.pbr("plaster", 0.36, true, 1.1, 0.0, plaster_tint)
	return d


## Adds everything built since the last call to `parent`.
func flush(parent: Node3D, m: Dictionary, xf := Transform3D(), shadows := true) -> void:
	for k in boxes:
		var mi := MeshInstance3D.new()
		mi.mesh = boxes[k].commit()
		mi.material_override = m[k]
		mi.transform = xf
		mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		mi.set_meta("no_merge", true)
		if not shadows or k in ["glass", "flame"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
	boxes = {}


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


## A cottage W x D metres with its door in the +Z wall. Returns the door's x.
func cottage(house: Node3D, W: float, D: float, H: float, tint: Vector3, glass: Material, sd: int) -> float:
	rng.seed = sd; var I := Basis(); var hw := W * 0.5; var hd := D * 0.5
	# front wall (+Z) with door and window openings, the rest solid; the footing stops either side of the door
	var dx := -W * 0.225; var wx := W * 0.225
	for r in [[-hw - 0.12, dx - 0.60], [dx + 0.60, hw + 0.12]]:
		box("stone", Vector3(r[1] - r[0], 1.15, D + 0.24), Transform3D(I, Vector3((r[0] + r[1]) * 0.5, 0.12, 0)), 0.05, 0.03)
	box("stone", Vector3(1.3, 1.15, 0.5), Transform3D(I, Vector3(dx, 0.12, -hd + 0.13)), 0.05, 0.03)
	for r in [[-hw, dx - 0.56, 0.0, H], [dx + 0.56, wx - 0.62, 0.0, H], [wx + 0.62, hw, 0.0, H], [dx - 0.56, dx + 0.56, 2.22, H], [wx - 0.62, wx + 0.62, 0.0, 1.0], [wx - 0.62, wx + 0.62, 1.95, H]]:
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
	for x in [-hw + 0.1, dx - 0.66, dx + 0.66, 0.12, hw - 0.1]: beam(Vector3(x, 0.68 if absf(x - dx) > 0.7 else 0.04, hd), Vector3(x, H, hd), 0.2, 0.18)
	beam(Vector3(-hw, 0.78, hd), Vector3(dx - 0.72, 0.78, hd), 0.2, 0.18); beam(Vector3(dx + 0.72, 0.78, hd), Vector3(hw, 0.78, hd), 0.2, 0.18); beam(Vector3(-hw - 0.1, H - 0.05, hd), Vector3(hw + 0.1, H - 0.05, hd), 0.22, 0.2); beam(Vector3(dx - 0.80, 2.27, hd + 0.03), Vector3(dx + 0.80, 2.27, hd + 0.03), 0.20, 0.24); beam(Vector3(hw - 0.25, 0.9, hd), Vector3(hw - 0.98, H - 0.15, hd), 0.14, 0.15)
	# doorway: jambs and head, a worn stone threshold, a broad step, and a dim passage behind the door
	for e in [-1.0, 1.0]: box("timber", Vector3(0.07, 2.12, 0.26), Transform3D(I, Vector3(dx + e * 0.525, 1.12, hd - 0.11)), 0.006, 0.008)
	box("timber", Vector3(1.12, 0.07, 0.26), Transform3D(I, Vector3(dx, 2.185, hd - 0.11)), 0.006, 0.008)
	box("stone", Vector3(1.14, 0.24, 0.46), Transform3D(I, Vector3(dx, -0.04, hd - 0.06)), 0.02, 0.025)
	box("stone", Vector3(1.70, 0.22, 0.62), Transform3D(I, Vector3(dx, -0.075, hd + 0.44)), 0.04, 0.035)
	house.set_meta("door", Vector3(dx - 0.485, 0.095, hd - 0.13))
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
	var lp := Vector3(dx + 1.02, 1.86, hd + 0.3); beam(Vector3(lp.x, 2.12, hd), Vector3(lp.x, 2.12, hd + 0.42), 0.05, 0.05, Vector3.UP)
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]: box("iron", Vector3(0.012, 0.21, 0.012), Transform3D(I, lp + Vector3(s.x * 0.06, 0, s.y * 0.06)), 0.0, 0.002)
	box("iron", Vector3(0.16, 0.02, 0.16), Transform3D(I, lp + Vector3(0, 0.11, 0)), 0.0, 0.005); box("iron", Vector3(0.15, 0.02, 0.15), Transform3D(I, lp - Vector3(0, 0.11, 0)), 0.0, 0.005); box("flame", Vector3(0.05, 0.1, 0.05), Transform3D(I, lp - Vector3(0, 0.03, 0)), 0.0, 0.02)
	var m := mats(tint)
	m["glass"] = glass
	flush(house, m)
	house.set_meta("leaf", door_leaf(house, house.get_meta("door"), m))
	roof(house, W + 0.9, hd + 0.62, H - 0.42, H + 2.32 + (D - 4.6) * 0.35, m["thatch"], sd)
	house.set_meta("lamp", lp)
	house.set_meta("window", Vector3(wx, 1.4, hd + 0.5))
	return dx


## A plank door on its hinges, 0.97 by 2.05 m. It hangs from a node at the hinge, so it can swing.
func door_leaf(parent: Node3D, at: Vector3, m: Dictionary) -> Node3D:
	var root := Node3D.new(); root.position = at; parent.add_child(root)
	var keep := boxes; boxes = {}; var I := Basis(); var x := 0.0; var ws := [0.20, 0.175, 0.215, 0.18, 0.20]
	for w: float in ws:
		box("door", Vector3(w - 0.005, 2.05, 0.048), Transform3D(I, Vector3(x + w * 0.5, 1.025, rng.randf_range(-0.002, 0.002))), 0.003, 0.007); x += w
	for y in [0.30, 1.02, 1.76]: box("door", Vector3(0.90, 0.13, 0.034), Transform3D(I, Vector3(0.485, y, -0.041)), 0.004, 0.008)      # ledges on the inside
	for y in [0.32, 1.74]:           # long strap hinges, narrowing to a point, nailed through
		for i in 6: box("iron", Vector3(0.137, lerpf(0.062, 0.030, i / 5.0), 0.009), Transform3D(I, Vector3(0.045 + i * 0.132, y, 0.0285)), 0.0, 0.002)
		box("iron", Vector3(0.05, 0.05, 0.009), Transform3D(Basis(Vector3.BACK, PI * 0.25), Vector3(0.795, y, 0.0285)), 0.0, 0.002)
		box("iron", Vector3(0.030, 0.115, 0.030), Transform3D(I, Vector3(-0.012, y, 0.026)), 0.0, 0.008)
		for i in 5: box("iron", Vector3(0.018, 0.018, 0.012), Transform3D(Basis(Vector3.BACK, 0.6), Vector3(0.06 + i * 0.165, y, 0.035)), 0.0, 0.004)
	for y in [0.98, 1.10]:
		for i in 5: box("iron", Vector3(0.014, 0.014, 0.008), Transform3D(Basis(Vector3.BACK, 0.4), Vector3(0.10 + i * 0.19, y - 0.02, 0.027)), 0.0, 0.003)
	box("iron", Vector3(0.075, 0.19, 0.008), Transform3D(I, Vector3(0.885, 1.02, 0.028)), 0.0, 0.003); box("iron", Vector3(0.03, 0.03, 0.035), Transform3D(I, Vector3(0.885, 1.065, 0.042)), 0.0, 0.007)
	var ring := MeshInstance3D.new(); var t := TorusMesh.new(); t.inner_radius = 0.034; t.outer_radius = 0.047; ring.mesh = t; ring.material_override = m["iron"]
	ring.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5 - 0.12), Vector3(0.885, 1.022, 0.053)); root.add_child(ring)
	flush(root, m); boxes = keep
	return root


func roof(house: Node3D, L: float, run: float, eave: float, ridge: float, mat: Material, seed_v: int) -> void:
	var n1 := FastNoiseLite.new(); n1.frequency = 0.9; n1.seed = seed_v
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
	st.generate_normals(); st.generate_tangents(); var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.material_override = mat; mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC; mi.set_meta("no_merge", true); house.add_child(mi)
	# loose straw along the eaves, gable ends and ridge
	var ht := house.transform; var xf := straws; rng.seed = seed_v + 1
	for i in 2600:
		var side := 1.0 if rng.randf() < 0.65 else -1.0; var x := rng.randf_range(-L * 0.5, L * 0.5); var p: Vector3 = prof.call(0.5 + side * rng.randf_range(0.418, 0.462)); var dn := Vector3(rng.randfn(0, 0.14), -0.72, side * 0.7).normalized(); var sd := dn.cross(Vector3.RIGHT).normalized()
		xf.append(ht * Transform3D(Basis(sd.cross(dn), dn, sd).scaled(Vector3.ONE * rng.randf_range(0.6, 1.1)), Vector3(x, p.y - 0.02, p.x - side * 0.05)))
	for i in 1500:   # surface wisps
		var side := 1.0 if rng.randf() < 0.7 else -1.0; var t := rng.randf_range(0.02, 0.41); var x := rng.randf_range(-L * 0.49, L * 0.49); var p: Vector3 = prof.call(0.5 + side * t); var dn := Vector3(rng.randfn(0, 0.12), -0.6, side * 0.72).normalized(); var sd := dn.cross(Vector3.RIGHT).normalized()
		xf.append(ht * Transform3D(Basis(sd.cross(dn), dn, sd).scaled(Vector3(0.7, rng.randf_range(0.5, 1.0), 0.35)), Vector3(x, p.y - 0.01, p.x)))


func post(p: Vector3, h: float, w := 0.13, lean := 0.05) -> void:
	box("timber", Vector3(w, h, w * 0.92), Transform3D(Basis(Vector3(0, 0, 1), rng.randf_range(-lean, lean)) * Basis(Vector3.RIGHT, rng.randf_range(-lean, lean)), p + Vector3(0, h * 0.5 - 0.12, 0)), 0.04, 0.014)


## Split-rail fence along a line of points.
func fence(pts: Array, gap := 1.3, h := 1.05) -> void:
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var n := maxi(1, roundi(a.distance_to(b) / gap))
		var side := (b - a).normalized().cross(Vector3.UP)
		for j in n + (1 if i == pts.size() - 2 else 0):
			post(a.lerp(b, float(j) / n), h, 0.12, 0.06)
		for j in n:
			var p := a.lerp(b, float(j) / n)
			var q := a.lerp(b, float(j + 1) / n)
			for y in [0.36, 0.74]:
				beam(p + Vector3(0, y * h + rng.randf_range(-0.04, 0.04), 0) + side * 0.06, q + Vector3(0, y * h + rng.randf_range(-0.04, 0.04), 0) + side * 0.06, 0.09, 0.05, side)


func crate(p: Vector3, s: float, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	for i in 4:
		var y := (i + 0.5) / 4.0 * s
		for a in 4:
			var r := b * Basis(Vector3.UP, a * PI * 0.5)
			box("door", Vector3(s * 0.96, s / 4.0 - 0.012, 0.03), Transform3D(r, p + r * Vector3(0, y, s * 0.48)), 0.0, 0.006)
	for a in 4:
		var r := b * Basis(Vector3.UP, a * PI * 0.5)
		box("timber", Vector3(0.075, s, 0.075), Transform3D(r, p + r * Vector3(s * 0.47, s * 0.5, s * 0.47)), 0.01, 0.01)
	for i in 4:
		box("door", Vector3(s, 0.03, s / 4.0 - 0.012), Transform3D(b, p + b * Vector3(0, s, ((i + 0.5) / 4.0 - 0.5) * s)), 0.0, 0.006)


## Stave barrel with iron hoops.
func barrel(p: Vector3, r: float, h: float) -> void:
	var n := 14
	for i in n:
		var a := TAU * i / n
		for k in 3:
			var t0 := k / 3.0
			var t1 := (k + 1) / 3.0
			var r0 := r * (0.86 + 0.16 * sin(t0 * PI))
			var r1 := r * (0.86 + 0.16 * sin(t1 * PI))
			var o := Vector3(sin(a), 0, cos(a))
			var pa := p + o * r0 + Vector3(0, t0 * h, 0)
			var pb := p + o * r1 + Vector3(0, t1 * h, 0)
			var y := (pb - pa).normalized()
			var x := y.cross(o).normalized()
			box("door", Vector3(TAU * r / n * 0.98, pa.distance_to(pb) + 0.004, 0.028), Transform3D(Basis(x, y, x.cross(y)), (pa + pb) * 0.5), 0.0, 0.004)
		for y in [0.10, 0.34, 0.66, 0.90]:
			var rr := r * (0.86 + 0.16 * sin(y * PI)) + 0.017
			box("iron", Vector3(TAU * rr / n * 1.03, 0.045, 0.008), Transform3D(Basis(Vector3.UP, a), p + Vector3(sin(a) * rr, y * h, cos(a) * rr)), 0.0, 0.002)
	for i in 5:
		var w := r * 1.55 / 5.0
		var xx := (i - 2) * w
		box("door", Vector3(w * 0.97, 0.03, 2.0 * sqrt(maxf(0.01, pow(r * 0.84, 2) - xx * xx))), Transform3D(Basis(), p + Vector3(xx, h * 0.955, 0)), 0.0, 0.004)
