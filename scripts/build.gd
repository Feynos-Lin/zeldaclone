extends RefCounted
## Helpers shared by everything built from code: primitives, photoreal materials,
## colliders, and the few props that characters carry.

static var _mats := {}
static var _item := {}

# surface texture, tiles per metre, average colour of the texture (linear), roughness, metallic
const SURF := {
	"cloth": ["", 6.5, Vector3.ZERO, 0.92, 0.0], "rope": ["thatch", 5.0, Vector3(0.115, 0.082, 0.039), 0.95, 0.0],
	"leather": ["timber", 0.9, Vector3(0.071, 0.043, 0.026), 0.8, 0.0], "hide": ["", 4.0, Vector3.ZERO, 0.6, 0.0],
	"stone": ["rock", 0.6, Vector3(0.126, 0.123, 0.104), 0.9, 0.0], "masonry": ["stone", 0.42, Vector3(0.138, 0.12, 0.092), 0.9, 0.0],
	"hair": ["thatch", 0.7, Vector3(0.115, 0.082, 0.039), 0.95, 0.0], "skin": ["plaster", 0.36, Vector3(0.474, 0.409, 0.301), 0.9, 0.0],
	"leaf": ["turf", 1.2, Vector3(0.035, 0.040, 0.009), 0.8, 0.0], "grass": ["turf", 0.42, Vector3(0.035, 0.040, 0.009), 0.9, 0.0],
	"metal": ["", 1.6, Vector3.ZERO, 0.45, 0.85], "fur": ["", 9.0, Vector3.ZERO, 0.95, 0.0]}


## A plain matte surface.
static func mat(color: Color, _tex: Texture2D = null, _s: float = 0.25, unshaded: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color.darkened(0.25) if not unshaded else color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if unshaded else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.roughness = 0.8
	m.metallic_specular = 0.35
	return m


## Real surface textures tinted towards a wanted colour. World scale, so any size of box works.
static func paint_mat(base: Color, kind: String = "cloth", _seed: int = 7) -> StandardMaterial3D:
	var key := kind + base.to_html()
	if _mats.has(key):
		return _mats[key]
	var d: Array = SURF.get(kind, SURF.cloth)
	var m := StandardMaterial3D.new()
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * float(d[1])
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = d[3]
	m.metallic = d[4]
	m.metallic_specular = 0.35 if d[4] < 0.5 else 0.5
	var want := base.srgb_to_linear() * 0.62       # painted colours were far brighter than real cloth, wood and stone
	m.normal_enabled = true
	if d[0] != "":
		var t: String = d[0]
		m.albedo_texture = load("res://assets/materials/%s_a.jpg" % t)
		m.normal_texture = load("res://assets/materials/%s_n.jpg" % t)
		m.roughness_texture = load("res://assets/materials/%s_r.jpg" % t)
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.roughness = 1.0
		var a: Vector3 = d[2]
		# mostly the texture's own colour, nudged towards the one asked for
		var c := Color(lerpf(1.0, want.r / a.x, 0.45), lerpf(1.0, want.g / a.y, 0.45), lerpf(1.0, want.b / a.z, 0.45))
		m.albedo_color = Color(clampf(c.r, 0.2, 2.2), clampf(c.g, 0.2, 2.2), clampf(c.b, 0.2, 2.2)).linear_to_srgb()
	else:
		var f := "wool" if kind in ["cloth", "fur"] else ("leather" if kind == "hide" else "steel")
		m.normal_texture = load("res://assets/people/tex/%s_n.jpg" % f)
		if kind == "metal":
			m.roughness_texture = load("res://assets/people/tex/steel_r.jpg")
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			m.roughness = 1.2
		m.albedo_color = want.linear_to_srgb()
	_mats[key] = m
	return m


## The hero's own weapons keep their painted colours but take light like steel, wood and leather.
static func item_mat(mesh_res: Mesh) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/item.gdshader")
	var src := mesh_res.surface_get_material(0) as ShaderMaterial
	if src != null:
		m.set_shader_parameter("front_tex", src.get_shader_parameter("front_tex"))
	m.set_shader_parameter("wear", load("res://assets/people/tex/wear.png"))
	m.set_shader_parameter("grain", load("res://assets/people/tex/steel_n.jpg"))
	return m


static func blob_shadow(_parent: Node3D, _radius: float = 0.45) -> void:
	pass      # real shadows now


## A turned solid: profile is [[radius, height], ...] from bottom to top.
static func turned(profile: Array, segs: int = 40, wob: float = 0.0) -> ArrayMesh:
	var rings := []
	for r in profile:
		rings.append([r[1], r[0], r[0] * (1.0 + wob)])
	return loft(rings, segs)


## Round wooden shield, face along +Y: planks, a steel rim, a domed boss and rivets.
static func build_buckler(root: Node3D) -> void:
	var wood := paint_mat(Color(0.50, 0.33, 0.19), "leather")
	var steel := paint_mat(Color(0.50, 0.48, 0.45), "metal")
	var R := 0.225
	mesh(root, turned([[0.001, -0.020], [R, -0.034], [R + 0.004, -0.028], [R, -0.018], [R * 0.75, -0.004], [R * 0.45, 0.006], [0.001, 0.010]], 48), Vector3.ZERO, wood)
	var rim := TorusMesh.new()
	rim.inner_radius = R - 0.012
	rim.outer_radius = R + 0.012
	rim.rings = 56
	rim.ring_segments = 10
	mesh(root, rim, Vector3(0, -0.024, 0), steel)
	mesh(root, turned([[0.078, -0.002], [0.072, 0.006], [0.062, 0.012], [0.056, 0.024], [0.040, 0.040], [0.018, 0.048], [0.001, 0.050]], 32), Vector3.ZERO, steel)
	for i in 12:
		var a := TAU * i / 12.0
		mesh(root, sphere(0.008, 10, 6), Vector3(sin(a) * (R - 0.028), -0.012, cos(a) * (R - 0.028)), steel)
	for s in [-1.0, 1.0]:
		mesh(root, box_mesh(Vector3(R * 1.86, 0.006, 0.030)), Vector3(0, -0.006, s * 0.105), steel, Vector3(s * 7.0, 0, 0))


## The Bellwarden's weapon: an iron-bound haft with a cracked bronze bell for a head. Lies along -Z.
static func build_bell_maul(root: Node3D) -> void:
	var wood := paint_mat(Color(0.30, 0.20, 0.13), "leather")
	var iron := paint_mat(Color(0.30, 0.28, 0.27), "metal")
	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color(0.36, 0.27, 0.13)
	bronze.metallic = 0.9
	bronze.uv1_triplanar = true
	bronze.uv1_scale = Vector3.ONE * 1.1
	bronze.normal_enabled = true
	bronze.normal_texture = load("res://assets/people/tex/rust_n.jpg")
	bronze.roughness_texture = load("res://assets/people/tex/rust_r.jpg")
	bronze.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	root.set_meta("bronze", bronze)
	mesh(root, cyl(0.030, 0.034, 1.95, 16), Vector3(0, 0, -0.55), wood, Vector3(-90, 0, 0))
	for z in [0.40, 0.12, -0.20, -1.02, -1.20]:
		mesh(root, cyl(0.040, 0.040, 0.05, 18), Vector3(0, 0, z), iron, Vector3(-90, 0, 0))
	# the bell hangs crosswise from the end of the haft, mouth to one side
	var b := turned([[0.30, 0.0], [0.315, 0.015], [0.305, 0.05], [0.265, 0.13], [0.225, 0.24], [0.205, 0.36], [0.185, 0.44], [0.12, 0.49], [0.05, 0.505], [0.001, 0.507]], 56)
	var bell := mesh(root, b, Vector3(0.0, -0.20, -1.42), bronze)
	var inner := mesh(root, turned([[0.001, 0.44], [0.10, 0.43], [0.165, 0.36], [0.19, 0.22], [0.24, 0.10], [0.285, 0.012]], 40), Vector3(0.0, -0.20, -1.42), paint_mat(Color(0.10, 0.09, 0.08), "metal"))
	(inner.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	for y in [0.055, 0.115, 0.395]:
		var r: float = {0.055: 0.300, 0.115: 0.272, 0.395: 0.199}[y]
		var t := TorusMesh.new()
		t.inner_radius = r - 0.010
		t.outer_radius = r + 0.010
		t.rings = 48
		t.ring_segments = 8
		mesh(root, t, bell.position + Vector3(0, y, 0), bronze)
	# iron straps, and the crack that started all this
	for s in [-1.0, 1.0]:
		mesh(root, box_mesh(Vector3(0.05, 0.64, 0.014)), bell.position + Vector3(0, 0.22, s * 0.245), iron, Vector3(s * 11.0, 0, 0))
	var glow_m := glow(Color(1.0, 0.42, 0.12) * 1.6)
	var pts := [Vector2(0.0, 0.0), Vector2(0.018, 0.07), Vector2(-0.012, 0.14), Vector2(0.014, 0.21), Vector2(0.0, 0.29)]
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var c: Vector2 = pts[i + 1]
		var mid := (a + c) * 0.5
		var rr := lerpf(0.312, 0.212, mid.y / 0.29)
		var seg := mesh(root, box_mesh(Vector3(0.010 - i * 0.0018, a.distance_to(c) + 0.006, 0.02)), bell.position + Vector3(rr - 0.004, mid.y, mid.x), glow_m, Vector3(0, 90, 0))
		seg.rotation = Vector3(0, PI * 0.5, 0) + Vector3(0, 0, 0)
		seg.rotate_object_local(Vector3.BACK, (c.x - a.x) * 9.0)

static func glow(color: Color) -> StandardMaterial3D:
	return mat(color, null, 0.25, true)


static func mesh(parent: Node, m: Mesh, pos: Vector3, material: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material
	mi.position = pos
	mi.rotation_degrees = rot_deg
	var unlit := material is BaseMaterial3D and ((material as BaseMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or (material as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if unlit else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


static func box_mesh(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func cyl(top: float, bottom: float, height: float, segs: int = 6) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = segs
	c.rings = 0
	return c


static func sphere(radius: float, segs: int = 6, rings: int = 4) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = segs
	s.rings = rings
	return s


static func prism(size: Vector3) -> PrismMesh:
	var p := PrismMesh.new()
	p.size = size
	return p


static func solid_box(parent: Node, size: Vector3, pos: Vector3, material: Material, rot_y: float = 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation_degrees.y = rot_y
	parent.add_child(body)
	mesh(body, box_mesh(size), Vector3.ZERO, material)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	return body


static func solid_cylinder(parent: Node, radius: float, height: float, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	parent.add_child(body)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = height
	cs.shape = sh
	cs.position.y = height * 0.5
	body.add_child(cs)
	return body


## Sweeps a smooth closed shape through elliptical cross-sections.
## rings: [y, radius_x, radius_z, (z offset)] listed bottom to top.
## UV u = 0.5 is the front (-Z); v = 0 is the top ring.
static func loft(rings: Array, segs: int = 10, uv_by_height: bool = false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := rings.size()
	var y0: float = float(rings[0][0])
	var y1: float = float(rings[n - 1][0])
	for i in n:
		var r: Array = rings[i]
		var cz: float = r[3] if r.size() > 3 else 0.0
		var v := 1.0 - float(i) / float(n - 1)
		if uv_by_height:
			v = (y1 - float(r[0])) / maxf(y1 - y0, 0.001)
		for s in segs + 1:
			var a := -PI + TAU * float(s) / float(segs)
			st.set_uv(Vector2(float(s) / float(segs), v))
			st.add_vertex(Vector3(sin(a) * float(r[1]), float(r[0]), -cos(a) * float(r[2]) + cz))
	for i in n - 1:
		for s in segs:
			var a0 := i * (segs + 1) + s
			var b0 := a0 + segs + 1
			st.add_index(a0)
			st.add_index(a0 + 1)
			st.add_index(b0)
			st.add_index(a0 + 1)
			st.add_index(b0 + 1)
			st.add_index(b0)
	st.generate_normals()
	return st.commit()


static func capsule(radius: float, height: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = maxf(height, radius * 2.0)
	c.radial_segments = 8
	c.rings = 3
	return c


static func yaw_of(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


## Merges sibling meshes that share a material under each joint of a character,
## so detailed models stay cheap: one draw per material per moving part.
static func merge_children(root: Node) -> void:
	var nodes: Array = [root]
	var i := 0
	while i < nodes.size():
		var n: Node = nodes[i]
		i += 1
		var groups := {}
		for ch in n.get_children():
			if ch is MeshInstance3D and ch.get_child_count() == 0 and ch.material_override != null and not ch.has_meta("keep"):
				if not groups.has(ch.material_override):
					groups[ch.material_override] = []
				groups[ch.material_override].append(ch)
			elif ch is Node3D:
				nodes.append(ch)
		for key in groups:
			var list: Array = groups[key]
			if list.size() < 2:
				continue
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for mi in list:
				st.append_from(mi.mesh, 0, mi.transform)
			var merged := MeshInstance3D.new()
			merged.mesh = st.commit()
			merged.material_override = key
			merged.cast_shadow = list[0].cast_shadow
			n.add_child(merged)
			for mi in list:
				n.remove_child(mi)
				mi.free()


## Cuts glowing lines into the front (+z) of a stone: each stroke is a list of points in the
## parent's x/y plane, laid onto the stone's real surface so they follow its bumps.
static func etch(parent: Node3D, stone: MeshInstance3D, strokes: Array, width: float, material: Material) -> void:
	var tri := stone.mesh.generate_triangle_mesh()
	var xf := Transform3D(Basis.from_euler(stone.rotation) * Basis.from_scale(stone.scale), stone.position)
	var inv := xf.affine_inverse()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := 0
	for s in strokes:
		var pts: Array = []
		for i in s.size() - 1:
			var n := maxi(1, int((s[i + 1] - s[i]).length() / 0.02))
			for k in n:
				pts.append((s[i] as Vector2).lerp(s[i + 1], float(k) / n))
		pts.append(s[-1])
		var row := 0
		for i in pts.size():
			var d: Vector2 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized().orthogonal() * width * 0.5
			for q in [pts[i] - d, pts[i] + d]:
				var a := inv * Vector3(q.x, q.y, 4.0)
				var b := inv * Vector3(q.x, q.y, -4.0)
				var hit := tri.intersect_segment(a, b)
				var p := Vector3(q.x, q.y, stone.position.z)
				if not hit.is_empty():
					p = xf * (hit["position"] as Vector3)
				st.set_normal(Vector3(0, 0, 1))
				st.add_vertex(p + Vector3(0, 0, 0.006))
			if i > 0:
				for k in [row - 2, row - 1, row, row, row - 1, row + 1]:
					st.add_index(base + k)
			row += 2
		base += row
	var mi := mesh(parent, st.commit(), Vector3.ZERO, material)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if material is BaseMaterial3D:
		(material as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
