extends StaticBody3D
## A villager or a signpost you can talk to with the action button.

const B = preload("res://scripts/build.gd")
const Person = preload("res://scripts/person.gd")
const Motion = preload("res://scripts/motion.gd")
const Carpentry = preload("res://scripts/carpentry.gd")

var main
var npc_name := ""
var lines: Array = []
var who := ""               # model name; empty for signs
var is_sign := false
var in_bed := false
var model: Node3D
var body = null
var gait = null                  # Motion
var base_yaw := 0.0
var t := 0.0
var talk_t := 0.0
var talk_amt := 0.0
var stomp_t := -1.0
var hand0 := {}
var look := 0.0
var cough_t := 3.0
var mouth := 0.0
var owed := 0.0


func _ready() -> void:
	add_to_group("npcs")
	collision_layer = 2
	collision_mask = 0
	t = randf() * 10.0
	model = Node3D.new()
	add_child(model)
	model.rotation.y = base_yaw
	var cs := CollisionShape3D.new()
	if is_sign:
		var sh := BoxShape3D.new()
		sh.size = Vector3(1.4, 1.8, 0.4)
		cs.shape = sh
		cs.position.y = 0.9
		add_child(cs)
		build_sign()
		return
	body = Person.new()
	model.add_child(body)
	body.setup(who, Person.detail)
	gait = Motion.new(body)
	if who == "guard":
		hand0 = body.rest_hand("L")
		body.fixed_hand["L"] = true
	if who == "tamsin":
		var bow := MeshInstance3D.new()
		bow.mesh = load("res://assets/items/bow_mesh.res")
		bow.material_override = B.item_mat(bow.mesh)
		bow.name = "Bow"
		add_child(bow)
	if not in_bed:
		var cap := CapsuleShape3D.new()
		cap.radius = 0.34
		cap.height = 1.7
		cs.shape = cap
		cs.position.y = 0.85
		add_child(cs)


func build_sign() -> void:
	var c := Carpentry.new(model)
	c.rng.seed = hash(npc_name)
	c.post(Vector3(0, 0, 0), 1.75, 0.14, 0.03)
	for i in 3:
		c.box("door", Vector3(1.25 - (i % 2) * 0.08, 0.205, 0.045), Transform3D(Basis(Vector3.BACK, c.rng.randf_range(-0.02, 0.02)), Vector3(0.02, 1.12 + i * 0.212, -0.10)), 0.02, 0.012)
	for r in 3:      # carved, darkened lettering
		var x := -0.48
		while x < 0.42:
			var w := c.rng.randf_range(0.03, 0.10)
			c.box("iron", Vector3(w, 0.022, 0.006), Transform3D(Basis(Vector3.BACK, c.rng.randf_range(-0.5, 0.5)), Vector3(x, 1.16 + r * 0.20, -0.125)), 0.0, 0.001)
			x += w + 0.03
	c.flush(model, Carpentry.mats())


func _process(delta: float) -> void:
	if is_sign or main == null or body == null:
		return
	t += delta
	var p = main.player
	var d: float = global_position.distance_to(p.global_position)
	owed += delta
	var cam := get_viewport().get_camera_3d()
	var seen: bool = cam == null or cam.is_position_in_frustum(global_position + Vector3.UP * 1.5) or cam.is_position_in_frustum(global_position + Vector3.UP * 0.3)
	if d > 45.0 or owed < (0.0 if d < 4.0 else 0.15 if not seen else 0.03 if d < 14.0 else 0.08):
		return
	delta = minf(owed, 0.2)
	owed = 0.0
	var talking: bool = main.dialog_active and main.dialog_npc == self
	talk_t = talk_t + delta if talking else 0.0
	talk_amt = move_toward(talk_amt, 1.0 if talking else 0.0, delta * 2.5)
	var speaking: bool = talking and main.hud.dialog_typing()
	mouth = lerpf(mouth, (0.045 + 0.055 * sin(t * 19.0) * sin(t * 7.3)) if speaking else 0.0, minf(1.0, 18.0 * delta))
	if in_bed:
		_in_bed(delta, talking)
		return
	var to: Vector3 = p.global_position - global_position
	var want := base_yaw
	if talking:
		want = B.yaw_of(Vector3(to.x, 0, to.z))
	model.rotation.y = rotate_toward(model.rotation.y, want, delta * minf(2.6, absf(angle_difference(model.rotation.y, want)) * 3.5 + 0.15))
	# eyes and head follow the hero when he's near
	var aim := 0.0
	if d < 6.0:
		aim = clampf(-angle_difference(model.rotation.y, B.yaw_of(Vector3(to.x, 0, to.z))), -1.0, 1.0)
		if absf(angle_difference(model.rotation.y, B.yaw_of(Vector3(to.x, 0, to.z)))) > 1.9:
			aim = 0.0
	look = lerpf(look, aim, 4.0 * delta)
	var q := PackedFloat32Array()
	q.resize(Person.N)
	Person.stand(q)
	Person.set_pose(q, {"sp": 0.02, "hw": look + sin(t * 0.37) * 0.08 * (1.0 - absf(look)), "hp": sin(t * 0.6) * 0.03, "lfx": -0.03, "rfx": 0.03, "lfw": -0.12, "rfw": 0.14, "ry": -0.495, "ly": -0.495, "jaw": mouth})
	var g := talk_amt * (0.5 + 0.5 * sin(talk_t * 1.7 - 1.3))
	var g2 := talk_amt * maxf(0.0, sin(talk_t * 1.1 + 0.6))
	match who:
		"guard":
			_guard(q, talking, delta)
		"lady":
			q[Person.SP] += 0.16
			q[Person.HP] -= 0.10
			Person.set_pose(q, {"rx": lerpf(-0.06, 0.02, g), "ry": lerpf(-0.44, -0.27, g), "rz": lerpf(0.16, 0.33, g), "lx": 0.06, "ly": -0.44, "lz": 0.16})
			q[Person.HP] += sin(talk_t * 3.1) * 0.05 * talk_amt
		"child":
			var hop := absf(sin(t * (5.5 if talking else 1.7))) * (0.035 if talking else 0.006)
			q[Person.PY] += hop - 0.02
			q[Person.PW] += sin(t * 1.3) * 0.12
			var w := clampf(talk_t * 2.5, 0.0, 1.0) * talk_amt
			Person.set_pose(q, {"rx": lerpf(0.12, 0.22, w) + sin(t * 9.0) * 0.07 * w, "ry": lerpf(-0.48, 0.36, w), "rz": lerpf(0.02, 0.12, w), "lz": -0.06 + sin(t * 1.3) * 0.08})
			q[Person.HR] += sin(t * 2.0) * 0.06
		"dorran":      # arms folded, opening one hand to make his point
			Person.set_pose(q, {"rx": lerpf(-0.20, 0.10, g), "ry": lerpf(-0.24, -0.20, g), "rz": lerpf(0.24, 0.36, g), "er": 0.35, "lx": 0.24, "ly": -0.29, "lz": 0.21, "el": 0.35})
		"hobb":        # thumbs at his belt
			Person.set_pose(q, {"rx": lerpf(0.00, 0.16, g2), "ry": lerpf(-0.42, -0.16, g2), "rz": lerpf(0.12, 0.34, g2), "er": 0.6, "lx": 0.0, "ly": -0.42, "lz": 0.12, "el": 0.6, "gr": 0.6, "gl": 0.7})
		"tamsin":      # weight on one hip
			q[Person.PX] += 0.045
			q[Person.PR] += 0.07
			q[Person.SR] -= 0.09
			q[Person.LFZ] += 0.10
			q[Person.LFW] -= 0.25
			Person.set_pose(q, {"lx": -0.13, "ly": -0.36, "lz": 0.02, "el": 0.9, "gl": 0.8, "rx": lerpf(0.10, 0.12, g), "ry": lerpf(-0.49, -0.24, g), "rz": lerpf(0.05, 0.34, g)})
	if who != "guard":
		gait.stand(q, {"child": 1.5, "lady": 0.8}.get(who, 1.0), delta)
		gait.plant(q, 2, delta, 0.34)
	var bl := 0.45 if fposmod(t, 3.7) < 0.11 else 0.11
	body.extra["orbicularis03.L"] = Quaternion(Vector3.RIGHT, bl)
	body.extra["orbicularis03.R"] = Quaternion(Vector3.RIGHT, bl)
	body.apply(q)
	if who == "tamsin":
		var sp: Transform3D = body.bone_xform("spine01")
		(get_node("Bow") as Node3D).global_transform = sp * Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, 0.55), Vector3(0.0, -0.10, 0.17))


## Old Brannoc drives home what he's saying with the butt of his spear.
func _guard(q: PackedFloat32Array, talking: bool, delta: float) -> void:
	var lift := 0.0
	if talking and stomp_t < 0.0:
		stomp_t = 0.0
	if stomp_t >= 0.0:
		var before := stomp_t
		stomp_t += delta
		if stomp_t < 0.40:
			var e := stomp_t / 0.40
			lift = 1.0 - (1.0 - e) * (1.0 - e)
		elif stomp_t < 0.62:
			lift = 1.0
		elif stomp_t < 0.70:
			var e2 := (stomp_t - 0.62) / 0.08
			lift = 1.0 - e2 * e2
		if before < 0.70 and stomp_t >= 0.70:
			var b: Vector3 = model.global_transform * Vector3(-0.45, 0.02, -0.35)
			main.sfx.play_at("stomp", b)
			main.dust(b, 0.35)
		if stomp_t >= 1.6:
			stomp_t = 0.0 if talking else -1.0
	Person.set_pose(q, hand0)
	q[Person.PX] = 0.0
	q[Person.PR] = 0.0
	q[Person.SR] = 0.0
	q[Person.PW] = 0.0
	q[Person.SP] = 0.02
	q[Person.LY] += lift * 0.13
	q[Person.GL] = 0.0
	q[Person.GR] = 0.55
	q[Person.HP] += 0.05 * lift
	Person.set_pose(q, {"rx": 0.14, "ry": -0.48, "rz": 0.02})


## Wenna, feverish: shallow breaths, a cough now and then, turning her head to whoever sits with her.
func _in_bed(delta: float, talking: bool) -> void:
	cough_t -= delta
	var jerk := 0.0
	if cough_t < 0.5:
		jerk = sin(clampf(cough_t / 0.5, 0.0, 1.0) * PI)
	if cough_t <= 0.0:
		cough_t = randf_range(4.0, 7.0) if main.quest_state < 3 else randf_range(14.0, 20.0)
		if global_position.distance_to(main.player.global_position) < 9.0:
			main.sfx.play_at("cough", global_position + Vector3(0, 0.8, 0))
	var q := PackedFloat32Array()
	q.resize(Person.N)
	Person.stand(q)
	var br := sin(t * 2.4) * 0.012
	Person.set_pose(q, {"py": -0.30, "pp": -PI * 0.5 + 0.02, "tk": 1.0, "ty": -0.96, "tz": 0.05, "sp": 0.16 + br + jerk * 0.16, "hp": 0.22 + jerk * 0.2 + 0.12 * talk_amt, "hw": lerpf(sin(t * 0.3) * 0.2, 0.75, talk_amt),
		"rx": -0.10, "ry": -0.40, "rz": 0.20, "lx": 0.06, "ly": -0.41, "lz": 0.21, "er": 0.5, "el": 0.5, "jaw": mouth + 0.02 + jerk * 0.15})
	body.extra["orbicularis03.L"] = Quaternion(Vector3.RIGHT, 0.12 if talking else (0.45 if fposmod(t, 9.0) < 5.0 else 0.15))
	body.extra["orbicularis03.R"] = body.extra["orbicularis03.L"]
	body.apply(q)
