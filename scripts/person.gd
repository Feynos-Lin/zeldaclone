extends Node3D
## A realistic person on the shared 163-bone rig, posed by a compact set of numbers:
## pelvis, spine and head angles, where each hand and foot should be, and which way the
## weapon points. Arms and legs are solved with two-bone IK every frame, so feet stay
## planted and blades follow the hands. Pose numbers use the person's own directions:
## x to their right, y up, z forward, angles in radians (pitch forward, yaw right, roll right).

enum { PX, PY, PZ, PP, PW, PR, SP, SW, SR, HP, HW, HR, RX, RY, RZ, BX, BY, BZ, LX, LY, LZ, ER, EL,
	LFX, LFY, LFZ, LFP, LFW, RFX, RFY, RFZ, RFP, RFW, GR, GL, JAW, LBX, LBY, LBZ, TWO, TK, TY, TZ,
	QRX, QRY, QRZ, QLX, QLY, QLZ, N }       # Q: which way each elbow points (0 = work it out)
const KEYS := {"px": PX, "py": PY, "pz": PZ, "pp": PP, "pw": PW, "pr": PR, "sp": SP, "sw": SW, "sr": SR, "hp": HP, "hw": HW, "hr": HR,
	"rx": RX, "ry": RY, "rz": RZ, "bx": BX, "by": BY, "bz": BZ, "lx": LX, "ly": LY, "lz": LZ, "er": ER, "el": EL,
	"lfx": LFX, "lfy": LFY, "lfz": LFZ, "lfp": LFP, "lfw": LFW, "rfx": RFX, "rfy": RFY, "rfz": RFZ, "rfp": RFP, "rfw": RFW, "gr": GR, "gl": GL, "jaw": JAW,
	"lbx": LBX, "lby": LBY, "lbz": LBZ, "two": TWO, "tk": TK, "ty": TY, "tz": TZ}

const HAIR := {     # how much of the swing the tips take, and about how long it is
	"hero": [1.0, 0.10], "child": [0.45, 0.04], "dorran": [0.3, 0.035], "hobb": [0.25, 0.03], "tamsin": [0.9, 0.36], "wenna": [0.12, 0.3], "dead1": [1.1, 0.2], "dead3": [1.2, 0.3]}

static var _scenes := {}
static var _mats := {}
static var _kinds := {}
static var _tiles := {}
static var detail := 1        # 0 light models, 1 full models (set by the Graphics menu)

var who := ""
var holder: Node3D            # turned so the person faces -Z like everything else in the game
var sk: Skeleton3D
var pose := PackedFloat32Array()
var mats: Array = []          # every material on this person, for hit flashes and burning
var arm := 0.55               # shoulder to wrist
var k := 1.0                  # size relative to a 1.74 m adult
var bi := {}
var rg := {}                  # bone -> rest global Transform3D
var par := {}
var hand := {}                # per side: grip axis, finger direction, palm normal, palm centre (rest, character space)
var curl := []                # [bone index, rest local rotation, local axis, amount]
var grip_now := Vector2(-1, -1)
var toe_now := {}
var hair = null               # swinging hair, for those who have enough of it
var extra := {}               # bone -> Quaternion in character space, applied last (stamping spear, blinking)
var fixed_hand := {}           # side -> true: hand keeps its modelled angle (the guard's spear)
var arm_pole := {}             # side -> elbow direction in model space
var foot_ground := Vector2.ZERO  # ground height under each foot relative to the body


static func model_path(n: String, d: int) -> String:
	var full := "res://assets/people/full/%s.glb" % n
	var lite := "res://assets/people/lite/%s.glb" % n
	if d > 0 and ResourceLoader.exists(full):
		return full
	return lite if ResourceLoader.exists(lite) else full


func setup(n: String, d: int = -1, tint: Color = Color.WHITE) -> void:
	who = n
	if d < 0:
		d = detail
	var path := model_path(n, d)
	if not _scenes.has(path):
		_scenes[path] = load(path)
	holder = Node3D.new()
	holder.rotation.y = PI
	add_child(holder)
	var inst: Node3D = (_scenes[path] as PackedScene).instantiate()
	holder.add_child(inst)
	sk = inst.find_children("*", "Skeleton3D", true, false)[0]
	for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		m.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		m.extra_cull_margin = 1.0
		# hair and brows are thousands of thin strands: simplifying them tears holes in them
		m.lod_bias = 1000.0 if String(m.name).to_lower().contains("hair") or String(m.name) in ["Brows", "Lashes", "Beard"] else (1.6 if n == "hero" else 1.0)
		for i in m.mesh.get_surface_count():
			var mt := material_for(m.mesh.surface_get_material(i).resource_name.get_slice(".", 0), n, d, tint)
			m.set_surface_override_material(i, mt)
			mats.append(mt)
			if mt is ShaderMaterial and m.mesh.get_surface_count() == 1 and String(m.name).begins_with("Lash"):
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if String(m.name) in ["Brows", "Lashes", "Eyes"]:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif m.lod_bias > 100.0:
			# hundreds of thousands of strands needn't be drawn again for every light: a thinned copy casts the shadow
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var sh: MeshInstance3D = m.duplicate()
			sh.name = "Shade"
			sh.lod_bias = 0.12
			sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			m.get_parent().add_child(sh)
			for i in m.mesh.get_surface_count():
				sh.set_surface_override_material(i, m.get_surface_override_material(i))
	add_to_group("bodies")
	_measure()
	pose.resize(N)
	stand(pose)
	apply(pose)
	var h: Array = HAIR.get(n, [])
	if not h.is_empty():
		hair = load("res://scripts/hair.gd").new(self, h[0], h[1])


func _process(delta: float) -> void:
	if hair and is_visible_in_tree():
		var cam := get_viewport().get_camera_3d()
		if cam and cam.global_position.distance_to(global_position) < 22.0:
			hair.update(delta)


# ------------------------------------------------------------------ materials

static func _tex(p: String) -> Texture2D:
	return load(p) if ResourceLoader.exists(p) else null


static func material_for(kind: String, n: String, d: int, tint: Color) -> Material:
	if _kinds.is_empty():
		_kinds = JSON.parse_string(FileAccess.get_file_as_string("res://assets/people/materials.json"))
	var key := "%s|%s|%d|%s" % [kind, n if kind in ["skin", "eye", "hair", "brow", "beard", "lash"] else n.left(4), d, tint.to_html()]
	var own := n.begins_with("dead") or n == "warden" or n == "hero" or kind == "hair"   # these flash and burn, so they need their own copies
	if not own and _mats.has(key):
		return _mats[key]
	var dir := "res://assets/people/%s/" % ("full" if d > 0 and ResourceLoader.exists("res://assets/people/full/%s_skin_a.jpg" % n) else "lite")
	var out: Material
	if kind in ["hair", "brow", "beard"]:
		var h := ShaderMaterial.new()
		h.shader = load("res://shaders/hair.gdshader")
		h.set_shader_parameter("alb", _tex("res://assets/people/tex/%s_%s.png" % [n, kind]))
		h.set_shader_parameter("shine", 1.0 if kind == "hair" else 0.25)
		out = h
	elif kind == "skin":
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/skin.gdshader")
		sm.set_shader_parameter("alb", _tex(dir + n + "_skin_a.jpg"))
		sm.set_shader_parameter("nrm", _tex(dir + n + "_skin_n.jpg"))
		sm.set_shader_parameter("rough_t", _tex(dir + n + "_skin_r.jpg"))
		sm.set_shader_parameter("pores", _tex("res://assets/people/tex/pores_n.jpg"))
		sm.set_shader_parameter("wear", _tex("res://assets/people/tex/wear.png"))
		var pale := 0.70 if n in ["lady", "wenna"] else 0.78
		sm.set_shader_parameter("tint", Color(pale, pale * 0.97, pale * 0.95))
		sm.set_shader_parameter("dirt", {"hero": 0.62, "guard": 0.55, "lady": 0.22, "child": 0.62, "tamsin": 0.40, "wenna": 0.12, "dorran": 0.85, "hobb": 0.70}.get(n, 0.95))
		out = sm
	elif kind not in ["eye", "lash"]:
		var fab: String = _kinds.get(kind, "linen")
		if _tiles.is_empty():
			_tiles = JSON.parse_string(FileAccess.get_file_as_string("res://assets/people/tiles.json"))
		var g := ShaderMaterial.new()
		g.shader = load("res://shaders/gear.gdshader")
		g.set_shader_parameter("alb", _tex("res://assets/people/tex/%s_a.jpg" % kind))
		g.set_shader_parameter("nrm", _tex("res://assets/people/tex/%s_n.jpg" % fab))
		g.set_shader_parameter("rme", _tex("res://assets/people/tex/%s_r.jpg" % fab))
		g.set_shader_parameter("wear", _tex("res://assets/people/tex/wear.png"))
		g.set_shader_parameter("crease", _tex("res://assets/people/tex/crease_n.png"))
		g.set_shader_parameter("tile", float(_tiles.get(kind, 0.15)))
		g.set_shader_parameter("kind", {"wool": 0, "linen": 0, "leather": 1, "steel": 2, "mail": 2, "rust": 2}.get(fab, 3))
		g.set_shader_parameter("tint", Color(0.84, 0.84, 0.84) * tint)
		g.set_shader_parameter("dirt", {"hero": 1.0, "guard": 0.75, "lady": 0.6, "child": 1.0, "wenna": 0.15}.get(n, 1.0))
		out = g
	else:
		var m := StandardMaterial3D.new()
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m.normal_enabled = true
		m.roughness = 1.0
		m.metallic = 1.0
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		match kind:
			"eye":
				m.albedo_texture = _tex("res://assets/people/tex/%s_eye_a.png" % n)
				m.normal_enabled = false
				m.albedo_color = Color(0.8, 0.8, 0.8)
				m.metallic = 0.0
				m.roughness = 0.08
				m.metallic_specular = 0.6
				m.clearcoat_enabled = true
				m.clearcoat = 1.0
				m.clearcoat_roughness = 0.03
				if n.begins_with("dead") or n == "warden":
					m.emission_enabled = true
					m.emission = Color(0.55, 0.75, 0.6) if n != "warden" else Color(1.0, 0.45, 0.1)
					m.emission_energy_multiplier = 0.25 if n != "warden" else 2.5
			"lash":
				m.albedo_texture = _tex("res://assets/people/tex/%s_lash.png" % n)
				m.normal_enabled = false
				m.metallic = 0.0
				m.roughness = 0.6
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
		out = m
	if not own:
		_mats[key] = out
	return out


## Brief white-hot flash or a slow burn-away tint on everything they wear.
func set_glow(c: Color, energy: float) -> void:
	for m in mats:
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("glow", c)
			(m as ShaderMaterial).set_shader_parameter("glow_amt", energy)


# ------------------------------------------------------------------ measuring the rig

func _measure() -> void:
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		bi[n] = i
	for n in bi:
		rg[n] = sk.get_bone_global_rest(bi[n])
		par[n] = sk.get_bone_parent(bi[n])
	arm = _p("upperarm01.R").distance_to(_p("lowerarm01.R")) + _p("lowerarm01.R").distance_to(_p("wrist.R"))
	k = arm / 0.53
	for s in ["L", "R"]:
		var w := _p("wrist." + s)
		var f := (_p("finger3-1." + s) - w).normalized()
		var across := (_p("finger2-1." + s) - _p("finger5-1." + s)).normalized()   # towards the thumb
		var sg := -1.0 if s == "L" else 1.0
		var palm := f.rotated(across, sg * PI * 0.5)
		palm = (palm - across * palm.dot(across)).normalized()
		var centre := w + (_p("finger3-1." + s) - w) * 0.86 + palm * 0.030 * k
		var grip := (across * 0.93 + f * 0.36).normalized()     # a hammer grip leans the blade forward a little
		hand[s] = {"f": f, "palm": palm, "grip": grip, "centre": centre, "wrist": w}
		for fi in range(1, 6):
			for seg in range(1, 4):
				var b := "finger%d-%d.%s" % [fi, seg, s]
				if not bi.has(b):
					continue
				var ax: Vector3 = across * sg if fi > 1 else (f * 0.8 + across * 0.2) * sg
				var amt: float = (1.12 if seg < 3 else 0.7) if fi > 1 else [0.35, 0.55, 0.5][seg - 1]
				var rot: Quaternion = (rg[b] as Transform3D).basis.get_rotation_quaternion()
				curl.append([bi[b], sk.get_bone_rest(bi[b]).basis.get_rotation_quaternion(), rot.inverse() * ax.normalized(), amt, s])


func _p(b: String) -> Vector3:
	return (rg[b] as Transform3D).origin


# ------------------------------------------------------------------ pose helpers

## Standing at ease.
static func stand(p: PackedFloat32Array) -> void:
	p.fill(0.0)
	set_pose(p, {"rx": 0.10, "ry": -0.50, "rz": 0.05, "bx": 0.12, "by": -0.55, "bz": 0.82, "lx": -0.10, "ly": -0.50, "lz": 0.05, "lbx": 0.0, "lby": -0.2, "lbz": 1.0,
		"rfx": 0.015, "lfx": -0.015, "gr": 0.35, "gl": 0.35, "ty": -0.98})


static func set_pose(p: PackedFloat32Array, d: Dictionary) -> void:
	for key in d:
		p[KEYS[key]] = d[key]


static func mix(a: PackedFloat32Array, b: PackedFloat32Array, t: float) -> PackedFloat32Array:
	var o := a.duplicate()
	for i in N:
		o[i] = a[i] + (b[i] - a[i]) * t
	return o


## Keyframes: [[time, {values}], ...]. Values carry over from key to key; motion eases through each one.
## Hips lead, the chest follows, then the arm, and the blade whips through last.
static func sample(keys: Array, base: PackedFloat32Array, t: float, chain := 1.0) -> PackedFloat32Array:
	var o := _sample(keys, base, t)
	if chain <= 0.0 or t <= 0.0:
		return o
	var a := _sample(keys, base, t + 0.045 * chain)
	for i in [PX, PZ, PP, PW, PR]:
		o[i] = a[i]
	a = _sample(keys, base, t + 0.022 * chain)
	for i in [SP, SW, SR, HW]:
		o[i] = a[i]
	a = _sample(keys, base, maxf(t - 0.014 * chain, 0.0))
	for i in [BX, BY, BZ]:
		o[i] = a[i]
	return o


static func _sample(keys: Array, base: PackedFloat32Array, t: float) -> PackedFloat32Array:
	var full := []
	var cur := base.duplicate()
	for key in keys:
		cur = cur.duplicate()
		set_pose(cur, key[1])
		full.append(cur)
	if t <= keys[0][0]:
		return full[0]
	for i in range(1, keys.size()):
		if t <= keys[i][0]:
			var u: float = (t - keys[i - 1][0]) / maxf(keys[i][0] - keys[i - 1][0], 1e-4)
			var a: PackedFloat32Array = full[i - 1]
			var b: PackedFloat32Array = full[i]
			var z: PackedFloat32Array = full[maxi(i - 2, 0)]
			var y: PackedFloat32Array = full[mini(i + 1, full.size() - 1)]
			var dt: float = keys[i][0] - keys[i - 1][0]
			var d0: float = maxf(keys[i][0] - keys[maxi(i - 2, 0)][0], 1e-4)
			var d1: float = maxf(keys[mini(i + 1, keys.size() - 1)][0] - keys[i - 1][0], 1e-4)
			var o := a.duplicate()
			var u2 := u * u
			var u3 := u2 * u
			for q in N:
				if a[q] == b[q] and z[q] == a[q] and y[q] == b[q]:
					continue
				# slopes shaped like a speeding, then settling, limb; flat where the value turns round
				var m0 := (b[q] - z[q]) / d0 * dt if i > 1 and (a[q] - z[q]) * (b[q] - a[q]) > 0.0 else 0.0
				var m1 := (y[q] - a[q]) / d1 * dt if i < keys.size() - 1 and (b[q] - a[q]) * (y[q] - b[q]) > 0.0 else 0.0
				o[q] = (2.0 * u3 - 3.0 * u2 + 1.0) * a[q] + (u3 - 2.0 * u2 + u) * m0 + (3.0 * u2 - 2.0 * u3) * b[q] + (u3 - u2) * m1
			return o
	return full[-1]


# ------------------------------------------------------------------ solving

func _basis(pitch: float, yaw: float, roll: float) -> Basis:
	return Basis(Vector3.UP, -yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)


func _set_global(n: String, r: Quaternion) -> void:
	var pi: int = par[n]
	var pr := sk.get_bone_global_pose(pi).basis.get_rotation_quaternion() if pi >= 0 else Quaternion.IDENTITY
	sk.set_bone_pose_rotation(bi[n], pr.inverse() * r)


func _turn(n: String, r: Quaternion) -> void:   # rotate relative to the parent, axes in character space at rest
	var g: Quaternion = (rg[n] as Transform3D).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(bi[n], sk.get_bone_rest(bi[n]).basis.get_rotation_quaternion() * (g.inverse() * r * g))


static func _frame(d: Vector3, h: Vector3) -> Basis:
	h = (h - d * h.dot(d))
	h = h.normalized() if h.length() > 1e-4 else d.cross(Vector3.UP).normalized()
	return Basis(h, d, h.cross(d))


## Two-bone limb: returns [upper delta, lower delta] rotations from rest.
func _limb(a: String, b: String, c: String, from: Vector3, to: Vector3, pole: Vector3, rest_pole: Vector3) -> Array:
	var u := _p(b) - _p(a)
	var l := _p(c) - _p(b)
	var lu := u.length()
	var ll := l.length()
	var d := to - from
	var dist := clampf(d.length(), absf(lu - ll) + 0.02, (lu + ll) * 0.9985)
	var dn := d.normalized()
	var ca := clampf((lu * lu + dist * dist - ll * ll) / (2.0 * lu * dist), -1.0, 1.0)
	var pl := pole - dn * pole.dot(dn)
	pl = pl.normalized() if pl.length() > 1e-4 else Vector3.BACK
	var knee := from + dn * lu * ca + pl * lu * sqrt(maxf(0.0, 1.0 - ca * ca))
	var end := from + dn * dist
	var h := dn.cross(pl).normalized()            # hinge
	var ac := (_p(c) - _p(a)).normalized()
	var bent := u - ac * u.dot(ac)
	if bent.length() > 0.045 * k:
		rest_pole = bent
	var h0 := ac.cross(rest_pole).normalized()
	var ru := _frame((knee - from).normalized(), h) * _frame(u.normalized(), h0).transposed()
	var rl := _frame((end - knee).normalized(), h) * _frame(l.normalized(), h0).transposed()
	return [ru.get_rotation_quaternion(), rl.get_rotation_quaternion(), end]


func apply(p: PackedFloat32Array) -> void:
	var F := func(x: float, y: float, z: float) -> Vector3: return Vector3(-x, y, z)     # own directions -> model space
	# trunk
	var rootq := _basis(p[PP], p[PW], p[PR])
	var root_rest: Transform3D = rg["root"]
	var off := Vector3(-p[PX], p[PY], p[PZ]) * k
	sk.set_bone_pose_rotation(bi["root"], (rootq.get_rotation_quaternion() * root_rest.basis.get_rotation_quaternion()))
	sk.set_bone_pose_position(bi["root"], root_rest.origin + off)
	var part := _basis(p[SP] / 5.0, p[SW] / 5.0, p[SR] / 5.0).get_rotation_quaternion()
	for n in ["spine05", "spine04", "spine03", "spine02", "spine01"]:
		_turn(n, part)
	var hq := _basis(p[HP] / 3.0, p[HW] / 3.0, p[HR] / 3.0).get_rotation_quaternion()
	for n in ["neck01", "neck03", "head"]:
		_turn(n, hq)
	if bi.has("jaw"):
		_turn("jaw", Quaternion(Vector3.RIGHT, p[JAW]))
	# arms: shoulders shrug with the reach, then the arm is solved
	var yawq := Basis(Vector3.UP, -(p[PW] + p[SW]))
	var tk: float = clampf(p[TK], 0.0, 1.0)      # 1: limbs move with the pelvis (rolling, falling, lying)
	if tk > 0.0:
		yawq = Basis(yawq.get_rotation_quaternion().slerp((rootq * _basis(p[SP], p[SW], p[SR])).get_rotation_quaternion(), tk))
	var grip_r := Vector3.ZERO                   # where the right fist holds, and along what, for a two-handed grip
	var axis_r := Vector3.ZERO
	for s in ["R", "L"]:
		var i := RX if s == "R" else LX
		var side := -1.0 if s == "R" else 1.0     # model space x
		var h := Vector3(p[i], p[i + 1], p[i + 2])
		var lift := clampf((h.y + 0.05) * 0.8, 0.0, 0.45)
		var fwd := clampf(h.z * 0.45, -0.15, 0.30)
		_turn("clavicle." + s, Quaternion(Vector3.BACK, side * lift * 0.55) * Quaternion(Vector3.UP, -side * fwd))
		_turn("shoulder01." + s, Quaternion(Vector3.BACK, side * lift * 0.45))
		var sh := sk.get_bone_global_pose(bi["upperarm01." + s]).origin
		var tgt := sh + yawq * (F.call(h.x, h.y, h.z) as Vector3) * k
		if s == "L" and p[TWO] > 0.0:
			var hold := grip_r - axis_r * 0.13 * k - Vector3(0, 0, 0)
			var bk: Vector3 = (hold - sh).normalized() * 0.07 * k
			tgt = tgt.lerp(hold - bk, clampf(p[TWO], 0.0, 1.0))
		var el := p[ER] if s == "R" else p[EL]
		var pole := Vector3(side * 0.55, -0.55, -0.75)
		pole = pole.rotated(Vector3(0, 0, 1), side * el)
		var qi := QRX if s == "R" else QLX
		var qv: Vector3 = F.call(p[qi], p[qi + 1], p[qi + 2])
		pole = pole.normalized() * (1.0 - minf(qv.length(), 1.0)) + qv
		pole = yawq * (arm_pole[s] if arm_pole.has(s) else pole)
		var r := _limb("upperarm01." + s, "lowerarm01." + s, "wrist." + s, sh, tgt, pole, Vector3(side * 0.15, 0.0, -1.0))
		_set_global("upperarm01." + s, (r[0] as Quaternion) * (rg["upperarm01." + s] as Transform3D).basis.get_rotation_quaternion())
		# hand: lay the grip along the wanted direction, keeping the fingers in line with the forearm
		var hd: Dictionary = hand[s]
		var fore: Vector3 = (r[1] as Quaternion) * (_p("wrist." + s) - _p("lowerarm01." + s)).normalized()
		var bi0 := BX if s == "R" else LBX
		var bd: Vector3 = (yawq * (F.call(p[bi0], p[bi0 + 1], p[bi0 + 2]) as Vector3))
		var free: Quaternion = r[1]
		var hq2 := free
		if bd.length() > 0.01:
			bd = bd.normalized()
			var want := _frame(bd, fore + (bd * 0.001)) * _frame(hd.grip, hd.f).transposed()
			hq2 = want.get_rotation_quaternion()
			# wrists only bend so far
			var fd: Vector3 = hq2 * (hd.f as Vector3)
			var bend := fore.angle_to(fd)
			if bend > 0.75:
				var ax := fd.cross(fore)
				if ax.length() > 1e-4:
					hq2 = Quaternion(ax.normalized(), bend - 0.75) * hq2
		if s == "L" and p[TWO] > 0.5:
			var want2 := _frame(axis_r, fore + axis_r * 0.001) * _frame(hd.grip, hd.f).transposed()
			hq2 = want2.get_rotation_quaternion()
		if fixed_hand.has(s):
			hq2 = Quaternion.IDENTITY
		var g := (p[GR] if s == "R" else p[GL])
		var use := smoothstep(0.35, 0.8, g)
		hq2 = free.slerp(hq2, use) if not fixed_hand.has(s) else hq2
		# share the forearm's twist along its length
		var rel := hq2 * free.inverse()
		var tw := 2.0 * atan2(Vector3(rel.x, rel.y, rel.z).dot(fore), rel.w)
		tw = wrapf(tw, -PI, PI)
		_set_global("lowerarm01." + s, Quaternion(fore, tw * 0.25) * free * (rg["lowerarm01." + s] as Transform3D).basis.get_rotation_quaternion())
		_set_global("lowerarm02." + s, Quaternion(fore, tw * 0.65) * free * (rg["lowerarm02." + s] as Transform3D).basis.get_rotation_quaternion())
		_set_global("wrist." + s, hq2 * (rg["wrist." + s] as Transform3D).basis.get_rotation_quaternion())
		if s == "R":
			grip_r = (r[2] as Vector3) + hq2 * ((hd.centre as Vector3) - (hd.wrist as Vector3))
			axis_r = hq2 * (hd.grip as Vector3)
	# legs
	for s in ["R", "L"]:
		var i := RFX if s == "R" else LFX
		var side := -1.0 if s == "R" else 1.0
		var hip := sk.get_bone_global_pose(bi["upperleg01." + s]).origin
		var rest := _p("foot." + s)
		var pitch: float = p[i + 3]
		var fy: float = p[i + 4]
		var gy: float = foot_ground.x if s == "L" else foot_ground.y
		var tgt := rest + Vector3(-p[i], p[i + 1], p[i + 2]) * k + Vector3(0, gy, 0)
		# rolling onto the toes lifts the ankle; onto the heel, a little
		tgt += Vector3(0, maxf(sin(pitch), 0.0) * 0.075 + maxf(-sin(pitch), 0.0) * 0.02, sin(pitch) * -0.02) * k
		var pole := Basis(Vector3.UP, -(p[PW] * 0.5 + fy * 0.7)) * Vector3(side * 0.10, 0.0, 1.0)
		if tk > 0.0:
			var leg := (_p("lowerleg01." + s) - _p("upperleg01." + s)).length() + (_p("foot." + s) - _p("lowerleg01." + s)).length()
			tgt = tgt.lerp(hip + rootq * (Vector3(side * 0.03, p[TY], p[TZ]) * leg), tk)
			pole = pole.lerp(rootq * Vector3(side * 0.12, 0, 1), tk)
		var r := _limb("upperleg01." + s, "lowerleg01." + s, "foot." + s, hip, tgt, pole, Vector3(side * 0.05, 0.0, 1.0))
		_set_global("upperleg01." + s, (r[0] as Quaternion) * (rg["upperleg01." + s] as Transform3D).basis.get_rotation_quaternion())
		_set_global("lowerleg01." + s, (r[1] as Quaternion) * (rg["lowerleg01." + s] as Transform3D).basis.get_rotation_quaternion())
		var fq := (Basis(Vector3.UP, -fy) * Basis(Vector3.RIGHT, pitch)).get_rotation_quaternion()
		if tk > 0.0:
			fq = fq.slerp((r[1] as Quaternion) * Quaternion(Vector3.RIGHT, 0.5), tk)
		_set_global("foot." + s, fq * (rg["foot." + s] as Transform3D).basis.get_rotation_quaternion())
		var bend_t := clampf(pitch, 0.0, 0.85) * (1.0 - smoothstep(0.03, 0.12, p[i + 1])) * (1.0 - tk)
		if absf(bend_t - float(toe_now.get(s, 0.0))) > 0.004:
			toe_now[s] = bend_t
			for tn in range(1, 6):
				var tb := "toe%d-1.%s" % [tn, s]
				if bi.has(tb):
					_turn(tb, Quaternion(Vector3.RIGHT, -bend_t))
	var gn := Vector2(p[GL], p[GR])
	if gn.distance_to(grip_now) > 0.01:
		grip_now = gn
		for c in curl:
			sk.set_bone_pose_rotation(c[0], (c[1] as Quaternion) * Quaternion(c[2], (c[3] as float) * (p[GL] if c[4] == "L" else p[GR])))
	for n in extra:
		if bi.has(n):
			_turn(n, extra[n])


## Where a hand rests in the modelled pose, as pose numbers.
func rest_hand(s: String) -> Dictionary:
	var v := (_p("wrist." + s) - _p("upperarm01." + s)) / k
	var c := s.to_lower()
	var a := _p("upperarm01." + s)
	var ac := (_p("wrist." + s) - a).normalized()
	var e := _p("lowerarm01." + s) - a
	arm_pole[s] = (e - ac * e.dot(ac)).normalized()
	return {c + "x": -v.x, c + "y": v.y, c + "z": v.z}


# ------------------------------------------------------------------ attachments

## World transform for something held in a fist: -Z runs out of the thumb side (the blade), +Y away from the palm.
func grip_xform(s: String) -> Transform3D:
	var hd: Dictionary = hand[s]
	var w := sk.get_bone_global_pose(bi["wrist." + s])
	var d := w.basis.get_rotation_quaternion() * (rg["wrist." + s] as Transform3D).basis.get_rotation_quaternion().inverse()
	var pos: Vector3 = w.origin + d * ((hd.centre as Vector3) - (hd.wrist as Vector3))
	var b := Basis.looking_at(d * (hd.grip as Vector3), d * -(hd.f as Vector3))
	var g := sk.global_transform
	return Transform3D((g.basis.orthonormalized() * b), g * pos)


## World transform of a bone, with its rest rotation removed (so axes match the person's own, -Z forward).
func bone_xform(n: String) -> Transform3D:
	var t := sk.get_bone_global_pose(bi[n])
	var d := t.basis.get_rotation_quaternion() * (rg[n] as Transform3D).basis.get_rotation_quaternion().inverse()
	var g := sk.global_transform
	return Transform3D(g.basis.orthonormalized() * Basis(d) * Basis(Vector3.UP, PI), g * t.origin)


## Shield strapped to the left forearm: face outward along the back of the arm.
func forearm_xform(s: String) -> Transform3D:
	var a := sk.get_bone_global_pose(bi["lowerarm01." + s]).origin
	var b := sk.get_bone_global_pose(bi["wrist." + s]).origin
	var g := sk.global_transform
	return Transform3D(g.basis.orthonormalized(), g * a.lerp(b, 0.5))
