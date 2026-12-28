extends CompositorEffect
## Hardware ray tracing (desktop cards with ray queries). Before the main lighting pass, rays go out from every other
## pixel into a simplified copy of the world: the buildings, ground, rocks and trees as they are, people as a few
## rounded limbs. What comes back is the light bouncing off nearby things and how much open sky each spot sees.
## shaders/rays_trace.glsl traces and averages over time, rays_blur smooths, rays_up brings it to full size, and every
## material adds the result (shaders/rays.gdshaderinc).

const SEG := [["upperleg01.L", "lowerleg01.L", 0.062], ["upperleg01.R", "lowerleg01.R", 0.062], ["lowerleg01.L", "foot.L", 0.045], ["lowerleg01.R", "foot.R", 0.045],
	["upperarm01.L", "lowerarm01.L", 0.036], ["upperarm01.R", "lowerarm01.R", 0.036], ["lowerarm01.L", "wrist.L", 0.030], ["lowerarm01.R", "wrist.R", 0.030], ["root", "neck01", 0.105], ["neck03", "head", 0.075]]
const MAX := 4096
const NEAR := 75.0
const SBT := 1 << 32      # one entry at 0: ray queries never look at it, but the engine insists on something

var main
var rd: RenderingDevice
var out: Texture2DRD = null
var ready := false                    # there's a result for materials to read
var renew := RID()                    # a new result texture the materials don't know about yet
var trash: Array = []                 # [frame, textures] still being let go of
var rays := 1
var failed := ""
var built := false
var tris := 0

var verts := PackedByteArray()
var idx := PackedInt32Array()
var vcount := 0
var table := PackedByteArray()        # one entry per instance: colour, where its mesh starts, what kind of thing it is
var meshes := {}                      # mesh -> {blas, vbase, ibase}
var fixed: Array = []                 # RDAccelerationStructureInstance for everything that stays put
var spots: Array = []                 # centre and radius of each
var close: Array = []
var close_at := Vector3.INF
var limb_id := 0
var limb_blas := RID()
var limbs: Array = []
var limb_n := 0
var people: Array = []
var cols := {}
var tlas := RID()
var b_inst := RID()
var b_vert := RID()
var b_idx := RID()
var b_par := RID()
var keep: Array[RID] = []
var shaders := {}
var pipes := {}
var point := RID()
var tex: Array[RID] = []             # light A/B, surface A/B, work A/B, full-size result
var size := Vector2i.ZERO
var flip := 0
var frame := 0
var was_cam := Transform3D()
var was_proj := Vector2.ONE
var fresh := true
var params := PackedFloat32Array()   # sun, ambient and lamps, filled in by feed()
var lamp_n := 0
var pending: Array = []


static func supported() -> bool:
	var d := RenderingServer.get_rendering_device()
	return d != null and RenderingServer.get_current_rendering_method() == "forward_plus" and d.has_feature(RenderingDevice.SUPPORTS_RAY_QUERY)


func _init() -> void:
	effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_PRE_OPAQUE
	needs_normal_roughness = true
	enabled = false
	params.resize(12 + 96)


# ------------------------------------------------------------------ the copy of the world

func _average(t: Texture2D) -> Color:
	if t == null:
		return Color(0.5, 0.5, 0.5)
	if not cols.has(t):
		var im := t.get_image()
		if im == null or im.is_empty():
			return Color(0.5, 0.5, 0.5)
		if im.is_compressed():
			im.decompress()
		im.clear_mipmaps()
		im.convert(Image.FORMAT_RGBA8)
		im.resize(8, 8, Image.INTERPOLATE_TRILINEAR if im.get_width() < 64 else Image.INTERPOLATE_BILINEAR)
		var c := Vector3.ZERO
		var w := 0.0
		for y in 8:
			for x in 8:
				var q := im.get_pixel(x, y)
				var l := q.srgb_to_linear()
				c += Vector3(l.r, l.g, l.b) * q.a
				w += q.a
		c /= maxf(w, 0.01)
		cols[t] = Color(c.x, c.y, c.z)
	return cols[t]


## The one colour a whole mesh bounces.
func colour_of(m: Material) -> Color:
	if m is StandardMaterial3D:
		var c: Color = m.albedo_color.srgb_to_linear()
		if m.albedo_texture:
			c *= _average(m.albedo_texture)
		return c
	if m is ShaderMaterial and m.shader:
		if m.shader.resource_path.ends_with("ground.gdshader"):
			return Color(0.075, 0.062, 0.038)
		var a = m.get_shader_parameter("alb")
		if a is Texture2D:
			var c := _average(a)
			var t = m.get_shader_parameter("tint")
			if t is Vector3:
				c = Color(c.r * t.x, c.g * t.y, c.b * t.z)
			return c
	return Color(0.12, 0.10, 0.08)


func add_mesh(m: Mesh) -> Dictionary:
	if meshes.has(m):
		return meshes[m]
	var v := PackedVector3Array()
	var ix := PackedInt32Array()
	for s in m.get_surface_count():
		if m is ArrayMesh and m.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var a := m.surface_get_arrays(s)
		var sv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var si = a[Mesh.ARRAY_INDEX]
		var at := v.size()
		if si == null or si.is_empty():
			si = PackedInt32Array(range(sv.size()))
		if at > 0:
			for i in si.size():
				si[i] += at
		v.append_array(sv)
		ix.append_array(si)
	var e := {}
	if v.size() >= 3 and ix.size() >= 3:
		var vb := v.to_byte_array()
		e = {"vbase": vcount, "ibase": idx.size(), "v": v.size(), "i": ix.size(), "vb": vb, "ib": ix.to_byte_array()}
		verts.append_array(vb)
		vcount += v.size()
		idx.append_array(ix)
		tris += ix.size() / 3
	meshes[m] = e
	return e


func add(m: Mesh, xf: Transform3D, c: Color, kind: int) -> void:
	var e := add_mesh(m)
	if e.is_empty() or pending.size() >= MAX - 700:
		return
	var id := entry(c, e, kind)
	var bb: AABB = xf * m.get_aabb()
	pending.append([m, xf, id, kind, bb.get_center(), bb.size.length() * 0.5])


func entry(c: Color, e: Dictionary, kind: int) -> int:
	var id := table.size() / 32
	table.append_array(PackedFloat32Array([c.r, c.g, c.b, 0.0]).to_byte_array())
	table.append_array(PackedInt32Array([e.get("vbase", 0), e.get("ibase", 0), kind, 0]).to_byte_array())
	return id


## Gathers everything that stands still. Called once, when ray tracing is first switched on.
func gather(world: Node, trees: Array) -> void:
	for n in world.find_children("*", "MeshInstance3D", true, false):
		if n.mesh == null or not n.is_visible_in_tree() or n.cast_shadow == 0 or moves(n):
			continue
		var bb: AABB = n.global_transform * n.get_aabb()
		if bb.size.length() < 0.35:
			continue
		var mt: Material = n.material_override if n.material_override else n.get_active_material(0)
		if mt is BaseMaterial3D and mt.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		add(n.mesh, n.global_transform, colour_of(mt), 0)
	for t in trees:             # [mesh, material, transforms, leaves]
		var c := colour_of(t[1])
		for x: Transform3D in t[2]:
			if t[3] or x.basis.get_scale().x > 0.45:
				add(t[0], x, c, 1 if t[3] else 0)
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 10
	ball.rings = 5
	limb_id = entry(Color(0.13, 0.10, 0.075), add_mesh(ball), 2)
	meshes["limb"] = meshes[ball]


func moves(n: Node) -> bool:
	while n != null and n != main:
		if n is CharacterBody3D or n is RigidBody3D or n.is_in_group("npcs") or n.is_in_group("animals") or n.is_in_group("player"):
			return true
		n = n.get_parent()
	return false


# ------------------------------------------------------------------ every frame

func feed(lights: Array, sun: DirectionalLight3D, amb: Color, under: bool, cam: Vector3) -> void:
	if renew.is_valid():
		out = Texture2DRD.new()
		out.texture_rd_rid = renew
		renew = RID()
		RenderingServer.global_shader_parameter_set("rays_light", out)
		RenderingServer.global_shader_parameter_set("rays_on", 1.0)
		ready = true
		if not trash.is_empty():
			trash[-1][0] = frame
	var d := sun.global_basis.z
	var c := sun.light_color.srgb_to_linear() * (sun.light_energy if sun.visible else 0.0)
	var a := [d.x, d.y, d.z, float(rays), c.r, c.g, c.b, 26.0 if not under else 14.0, amb.r, amb.g, amb.b]
	for i in 11:
		params[i] = a[i]
	var near := []
	for l in lights:
		var o: Light3D = l[0]
		if o.is_visible_in_tree() and o.light_energy > 0.02:
			var q: float = o.global_position.distance_to(cam)
			if q < 24.0:
				near.append([q, o])
	near.sort_custom(func(x, y): return x[0] < y[0])
	lamp_n = mini(near.size(), 12)
	for i in lamp_n:
		var o: OmniLight3D = near[i][1]
		var p := o.global_position
		var e := o.light_color.srgb_to_linear() * o.light_energy
		var v := [p.x, p.y, p.z, o.omni_range]
		var w := [e.r, e.g, e.b, 0.0]
		for k in 4:
			params[12 + i * 4 + k] = v[k]
			params[60 + i * 4 + k] = w[k]
	limb_n = 0
	for b in people:
		if not is_instance_valid(b) or not b.is_visible_in_tree() or b.sk == null or b.global_position.distance_to(cam) > 18.0:
			continue
		var g: Transform3D = b.sk.global_transform
		var s := g.basis.get_scale().x
		for q in SEG:
			if not b.bi.has(q[0]) or not b.bi.has(q[1]):
				continue
			var p0: Vector3 = g * b.sk.get_bone_global_pose(b.bi[q[0]]).origin
			var p1: Vector3 = g * b.sk.get_bone_global_pose(b.bi[q[1]]).origin
			var along := p1 - p0
			var len := along.length()
			if len < 0.01:
				continue
			along /= len
			var x := along.cross(Vector3(0.31, 0.2, 0.93)).normalized()
			var r: float = q[2] * s
			var h := len * 0.56 + (r * 0.9 if q[2] > 0.07 else 0.0)
			var t := Transform3D(Basis(x * r, along * h, x.cross(along) * r), (p0 + p1) * 0.5 + (along * 0.06 * s if q[0] == "neck03" else Vector3.ZERO))
			if limb_n >= limbs.size():
				var ins := RDAccelerationStructureInstance.new()
				ins.id = limb_id
				ins.mask = 0xff
				ins.hit_sbt_range = SBT
				limbs.append(ins)
			limbs[limb_n].transform = t
			limb_n += 1


# ------------------------------------------------------------------ on the graphics side

func _shader(n: String) -> bool:
	var f: RDShaderFile = load("res://shaders/%s.glsl" % n)
	var sp := f.get_spirv()
	if sp.compile_error_compute != "":
		failed = sp.compile_error_compute
		return false
	shaders[n] = rd.shader_create_from_spirv(sp, n)
	if not (shaders[n] as RID).is_valid():
		failed = n + " would not load"
		return false
	pipes[n] = rd.compute_pipeline_create(shaders[n])
	return true


func _build() -> void:
	for n in ["rays_trace", "rays_blur", "rays_up"]:
		if not _shader(n):
			enabled = false
			return
	var st := RDSamplerState.new()
	st.min_filter = RenderingDevice.SAMPLER_FILTER_NEAREST
	st.mag_filter = RenderingDevice.SAMPLER_FILTER_NEAREST
	point = rd.sampler_create(st)
	b_vert = rd.storage_buffer_create(verts.size(), verts)
	var ib := idx.to_byte_array()
	b_idx = rd.storage_buffer_create(ib.size(), ib)
	b_inst = rd.storage_buffer_create(table.size(), table)
	b_par = rd.uniform_buffer_create(64 * 2 + 16 * 6 + 16 * 24)
	var flags := RenderingDevice.BUFFER_CREATION_DEVICE_ADDRESS_BIT | RenderingDevice.BUFFER_CREATION_ACCELERATION_STRUCTURE_BUILD_INPUT_READ_ONLY_BIT
	for m in meshes:
		var e: Dictionary = meshes[m]
		if e.is_empty() or e.has("blas"):
			continue
		var g := RDAccelerationStructureGeometry.new()
		g.vertex_buffer = rd.vertex_buffer_create(e.vb.size(), e.vb, flags)
		g.vertex_count = e.v
		g.vertex_stride = 12
		g.vertex_format = RenderingDevice.DATA_FORMAT_R32G32B32_SFLOAT
		g.index_buffer = rd.index_buffer_create(e.i, RenderingDevice.INDEX_BUFFER_FORMAT_UINT32, e.ib, false, flags)
		g.index_count = e.i
		e.erase("vb")
		e.erase("ib")
		keep.append(g.vertex_buffer)
		keep.append(g.index_buffer)
		var solid := true
		for p in pending:
			if p[0] is Mesh and p[0] == m and p[3] == 1:
				solid = false
				break
		g.flags = RenderingDevice.ACCELERATION_STRUCTURE_GEOMETRY_OPAQUE_BIT if solid else RenderingDevice.ACCELERATION_STRUCTURE_GEOMETRY_NO_DUPLICATE_ANY_HIT_INVOCATION_BIT
		e["blas"] = rd.blas_create([g] as Array[RDAccelerationStructureGeometry], RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT)
		if not (e.blas as RID).is_valid():
			failed = "the ray structures could not be made"
			enabled = false
			return
		rd.blas_build(e.blas)
	for p in pending:
		var i := RDAccelerationStructureInstance.new()
		i.blas = meshes[p[0]].blas
		i.transform = p[1]
		i.id = p[2]
		i.mask = 0xff
		i.hit_sbt_range = SBT
		i.flags = RenderingDevice.ACCELERATION_STRUCTURE_INSTANCE_TRIANGLE_FACING_CULL_DISABLE_BIT
		fixed.append(i)
		spots.append([p[4], p[5]])
	limb_blas = meshes["limb"].blas
	tlas = rd.tlas_create(MAX, RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_BUILD_BIT)
	pending.clear()
	verts.clear()
	idx.clear()
	built = true


func _textures(s: Vector2i) -> void:
	var old := tex.duplicate()
	size = s
	tex.clear()
	for i in 7:
		var f := RDTextureFormat.new()
		f.width = s.x if i == 6 else (s.x + 1) / 2
		f.height = s.y if i == 6 else (s.y + 1) / 2
		f.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
		f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
		var t := rd.texture_create(f, RDTextureView.new())
		rd.texture_clear(t, Color(0, 0, 0, 1 if i == 6 else 0), 0, 1, 0, 1)
		tex.append(t)
	renew = tex[6]
	if not old.is_empty():
		trash.append([frame, old])
	fresh = true


func _u(type: int, at: int, ids: Array) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = type
	u.binding = at
	for i in ids:
		u.add_id(i)
	return u


func _tex(at: int, t: RID) -> RDUniform:
	return _u(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, at, [point, t])


func _img(at: int, t: RID) -> RDUniform:
	return _u(RenderingDevice.UNIFORM_TYPE_IMAGE, at, [t])


func _view(a: PackedFloat32Array, t: Transform3D) -> void:
	var b := t.basis
	a.append_array([b.x.x, b.x.y, b.x.z, 0.0, b.y.x, b.y.y, b.y.z, 0.0, b.z.x, b.z.y, b.z.z, 0.0, t.origin.x, t.origin.y, t.origin.z, 1.0])


func _pass(list: int, n: String, set_u: Array, push: PackedByteArray, s: Vector2i) -> void:
	rd.compute_list_bind_compute_pipeline(list, pipes[n])
	rd.compute_list_bind_uniform_set(list, UniformSetCacheRD.get_cache(shaders[n], 0, set_u), 0)
	if not push.is_empty():
		rd.compute_list_set_push_constant(list, push, push.size())
	rd.compute_list_dispatch(list, (s.x + 7) / 8, (s.y + 7) / 8, 1)


func _render_callback(_type: int, data: RenderData) -> void:
	if failed != "":
		return
	if rd == null:
		rd = RenderingServer.get_rendering_device()
	if not built:
		_build()
		if not built:
			return
	var bufs := data.get_render_scene_buffers() as RenderSceneBuffersRD
	var scene := data.get_render_scene_data()
	if bufs == null or scene == null or bufs.get_internal_size().x < 16:
		return
	if bufs.get_internal_size() != size:
		_textures(bufs.get_internal_size())
	if not trash.is_empty() and frame > trash[0][0] + 8 and not renew.is_valid():
		for t in trash.pop_front()[1]:
			rd.free_rid(t)
	var cam := scene.get_cam_transform()
	var proj := scene.get_cam_projection()
	if cam.origin.distance_to(close_at) > 6.0:
		close_at = cam.origin
		close.clear()
		for i in fixed.size():
			if (spots[i][0] as Vector3).distance_to(cam.origin) - float(spots[i][1]) < NEAR:
				close.append(fixed[i])
	var all: Array[RDAccelerationStructureInstance] = []
	all.assign(close)
	for i in limb_n:
		limbs[i].blas = limb_blas
		all.append(limbs[i])
	if all.size() > MAX:
		all.resize(MAX)
	rd.tlas_build(tlas, all)
	var half := Vector2i((size.x + 1) / 2, (size.y + 1) / 2)
	var p00 := Vector2(proj.x.x, proj.y.y)
	var zn := proj.get_z_near()
	var zf := proj.get_z_far()
	var a := PackedFloat32Array()
	_view(a, cam)
	_view(a, was_cam.affine_inverse())
	a.append_array([p00.x, p00.y, zn, zf, was_proj.x, was_proj.y, 0.0, 0.0])
	a.append_array(params.slice(0, 11))
	a.append(float(frame % 4096))
	var par := a.to_byte_array()
	par.append_array(PackedInt32Array([lamp_n, 1 if fresh or cam.origin.distance_to(was_cam.origin) > 4.0 else 0, size.x, size.y]).to_byte_array())
	par.append_array(params.slice(12, 108).to_byte_array())
	rd.buffer_update(b_par, 0, par.size(), par)
	var depth := bufs.get_depth_texture()
	var normal := bufs.get_texture("forward_clustered", "normal_roughness")
	var now := flip
	var old := 1 - flip
	var list := rd.compute_list_begin()
	_pass(list, "rays_trace", [_u(RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE, 0, [tlas]), _u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 1, [b_inst]), _u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 2, [b_vert]), _u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 3, [b_idx]),
		_tex(4, depth), _tex(5, normal), _tex(6, tex[old]), _tex(7, tex[2 + old]), _img(8, tex[now]), _img(9, tex[2 + now]), _u(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 10, [b_par])], PackedByteArray(), half)
	var src := tex[now]
	for i in 3:
		var dst := tex[4 + i % 2]
		_pass(list, "rays_blur", [_tex(0, src), _tex(1, tex[2 + now]), _img(2, dst)], PackedInt32Array([1 << i, 0, 0, 0]).to_byte_array(), half)
		src = dst
	var pc := PackedInt32Array([1]).to_byte_array()
	pc.append_array(PackedFloat32Array([zn, zf, 0.0]).to_byte_array())
	_pass(list, "rays_up", [_tex(0, src), _tex(1, tex[2 + now]), _img(2, tex[6]), _tex(3, depth)], pc, size)
	rd.compute_list_end()
	flip = old
	was_cam = cam
	was_proj = p00
	fresh = false
	frame += 1


## Lets go of everything on the graphics card. Runs on the render thread.
func release() -> void:
	enabled = false
	if rd == null:
		return
	failed = "closed"
	var all: Array = [tlas]
	for m in meshes:
		if not (m is String) and meshes[m].has("blas"):
			all.append(meshes[m].blas)
	all.append_array(keep + tex)
	for t in trash:
		all.append_array(t[1])
	all.append_array([b_inst, b_vert, b_idx, b_par, point])
	all.append_array(shaders.values())
	for r: RID in all:
		if r.is_valid():
			rd.free_rid(r)
