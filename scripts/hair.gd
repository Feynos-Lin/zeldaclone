extends RefCounted
## Hair that swings. Twelve damped springs hang in a ring around the head; each is a lock's tip that
## lags behind when the head moves, falls towards the ground when it tilts, and stirs in the wind.
## shaders/hair.gdshader bends every strand by the springs next to it.

const N := 12
const STEP := 1.0 / 120.0

var body                    # Person
var mats: Array = []
var amount := 1.0
var tip := []               # world positions
var vel := []
var rest := []              # in the head's own space
var was: Transform3D
var t := randf() * 100.0
var ready := false


func _init(b, hang: float, reach: float) -> void:
	body = b
	amount = hang
	for i in N:
		var a := (float(i) / N - 0.5) * TAU
		rest.append(Vector3(sin(a) * 0.105, -0.01, cos(a) * 0.115) * b.k)
		tip.append(Vector3.ZERO)
		vel.append(Vector3.ZERO)
	for m in b.mats:
		if m is ShaderMaterial and (m as ShaderMaterial).get_shader_parameter("shine") == 1.0:
			mats.append(m)
			m.set_shader_parameter("hang", hang)
			m.set_shader_parameter("reach", reach)


func update(delta: float) -> void:
	if mats.is_empty() or delta <= 0.0:
		return
	var sk: Skeleton3D = body.sk
	var bone := sk.get_bone_global_pose(body.bi["head"])
	var q: Quaternion = bone.basis.get_rotation_quaternion() * (body.rg["head"] as Transform3D).basis.get_rotation_quaternion().inverse()
	var local := Transform3D(Basis(q), bone.origin + q * Vector3(0, 0.09 * body.k, 0))       # middle of the skull, in skeleton space
	var world := sk.global_transform * local
	if not ready or (tip[0] as Vector3).distance_to(world * (rest[0] as Vector3)) > 1.0:       # just appeared, or stepped through a door
		ready = true
		was = world
		for i in N:
			tip[i] = world * (rest[i] as Vector3)
			vel[i] = Vector3.ZERO
	t += delta
	var gust := maxf(0.0, sin(t * 0.37) * 0.6 + sin(t * 0.83 + 1.0) * 0.5)
	var wind := Vector3(0.7, 0.05, 0.5) * (0.25 + gust * 0.9)
	# at rest gravity is already in the haircut, so only the change as the head tips over counts
	var g := Vector3.DOWN * 9.8 - world.basis.orthonormalized() * (Vector3.DOWN * 9.8)
	var steps := clampi(roundi(delta / STEP), 1, 8)
	var h := delta / steps if delta < 0.08 else STEP
	for s in steps:
		var u := float(s + 1) / steps
		for i in N:
			var h0 := was * (rest[i] as Vector3)
			var h1 := world * (rest[i] as Vector3)
			var home := h0.lerp(h1, u)
			var pace := (h1 - h0) / delta                 # most of the air travels along with him; the rest drags
			var d: Vector3 = (tip[i] as Vector3) - home
			var flutter := Vector3(sin(t * 5.1 + i * 1.7), sin(t * 6.3 + i * 2.9) * 0.4, sin(t * 4.3 + i * 2.3)) * (0.15 + gust * 0.5)
			var a: Vector3 = d * -210.0 - ((vel[i] as Vector3) - pace * 0.90) * 9.0 + g * 0.40 + wind + flutter
			vel[i] = (vel[i] as Vector3) + a * h
			tip[i] = (tip[i] as Vector3) + (vel[i] as Vector3) * h
			d = (tip[i] as Vector3) - home
			if d.length() > 0.075:
				tip[i] = home + d.normalized() * 0.075
				vel[i] = (vel[i] as Vector3) * 0.8
	was = world
	var inv := sk.global_transform.basis.inverse()
	var out := PackedVector3Array()
	for i in N:
		out.append(inv * ((tip[i] as Vector3) - world * (rest[i] as Vector3)))
	var hi := local.affine_inverse()
	for m: ShaderMaterial in mats:
		m.set_shader_parameter("sway", out)
		m.set_shader_parameter("head_inv", hi)
