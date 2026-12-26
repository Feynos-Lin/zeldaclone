extends Node3D
## Village animals: hens that peck and scatter, a dog that trots about and
## tags along after the hero, and cats that wander and sit in the sun.
## They don't need physics: they steer around anything solid with a short ray.

const B = preload("res://scripts/build.gd")

var main
var kind := "hen"             # hen, dog, cat
var loose := false            # one of Farmer Hobb's escaped hens
var home := Vector3.ZERO      # centre of where it likes to be
var home_r := 18.0            # how far it roams from home
var body: Node3D
var legs: Array = []
var torso: Node3D
var head: Node3D
var head_rest := Vector3.ZERO
var tail: Node3D
var target := Vector3.ZERO
var speed := 0.0
var pause_t := 0.0
var t := 0.0
var step := 0.0
var sound_t := 0.0
var follow_t := 0.0
var lean := 0.0


func _ready() -> void:
	add_to_group("animals")
	t = randf() * 10.0
	sound_t = randf_range(4.0, 12.0)
	build()
	pick_target()


# ------------------------------------------------------------------ models

static var mats := {}


static func surface(n: String) -> Material:
	if mats.has(n):
		return mats[n]
	if n == "strand":
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/fur.gdshader")
		mats[n] = sm
		return sm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = {"wet": 0.08, "horn": 0.55, "comb": 0.5}.get(n, 0.9)
	m.metallic_specular = 0.5 if n in ["wet", "horn", "comb"] else 0.15
	if n == "comb":
		m.subsurf_scatter_enabled = true
		m.subsurf_scatter_strength = 0.4
	mats[n] = m
	return m


## The model (tools/animals) faces +z; the game's animals face -z, so it sits in a turned holder.
func build() -> void:
	body = Node3D.new()
	add_child(body)
	var file := kind
	if kind == "hen":
		file = "hen_brown" if loose else ["hen_white", "hen_brown"][randi() % 2]
	var m: Node3D = load("res://assets/animals/%s.glb" % file).instantiate()
	m.rotation.y = PI
	m.scale = Vector3.ONE * randf_range(0.94, 1.06)
	body.add_child(m)
	torso = m.find_child("Body", true, false)
	head = m.find_child("Head", true, false)
	tail = m.find_child("Tail", true, false)
	for i in 4:
		var l := m.find_child("Leg%d" % i, true, false)
		if l:
			legs.append(l)
	for q in [head, tail]:     # they ride on the body
		if q:
			q.reparent(torso)
	head_rest = head.position
	var phone := OS.has_feature("mobile") or OS.has_environment("WREN_LIGHT")
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		for k in ["strand", "wet", "horn", "comb", "fur"]:
			if n.contains(k):
				mi.material_override = surface(k)
				break
		if n.contains("strand") and not n.contains("strand2"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 9.0 if phone else 28.0
		else:
			mi.visibility_range_end = 45.0 if phone else 90.0


# ------------------------------------------------------------------ behaviour

func pick_target() -> void:
	var a := randf() * TAU
	var r := sqrt(randf()) * home_r
	target = home + Vector3(sin(a) * r, 0, cos(a) * r)
	pause_t = 0.0


func blocked(dir: Vector3) -> bool:
	var from := global_position + Vector3(0, 0.3, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 0.9, 1)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _physics_process(delta: float) -> void:
	t += delta
	var pl = main.player
	var to_pl: Vector3 = pl.global_position - global_position
	to_pl.y = 0
	var d_pl := to_pl.length()
	var want_speed := 0.0
	var dir := Vector3.ZERO
	var near_hero: bool = d_pl < 30.0 and absf(pl.global_position.y - global_position.y) < 5.0

	if kind == "hen" and loose and near_hero and d_pl < 3.2:
		# flap away from the hero
		dir = -to_pl.normalized()
		want_speed = 3.9
		pause_t = 0.0
		if sound_t > 1.0:
			sound_t = 0.0
			main.sfx.play_at("cluck", global_position)
	elif kind == "dog" and near_hero and d_pl > 3.0 and d_pl < 9.0 and follow_t > 0.0:
		dir = to_pl.normalized()
		want_speed = 4.6 if d_pl > 5.0 else 2.4
	else:
		var to_t := target - global_position
		to_t.y = 0
		if pause_t > 0.0:
			pause_t -= delta
		elif to_t.length() < 0.4:
			pause_t = randf_range(1.0, 4.0) if kind != "cat" else randf_range(4.0, 12.0)
			pick_target()
		else:
			dir = to_t.normalized()
			want_speed = {"hen": 1.3, "dog": 2.2, "cat": 0.9}[kind] * (1.6 if loose else 1.0)
	if kind == "dog":
		follow_t -= delta
		if d_pl < 6.0 and near_hero and follow_t < -6.0:
			follow_t = randf_range(6.0, 12.0)   # he takes a liking to the hero for a while
	if dir != Vector3.ZERO and blocked(dir):
		# turn aside along the obstacle
		var side := dir.rotated(Vector3.UP, PI * 0.5 * (1.0 if randf() < 0.5 else -1.0))
		dir = side if not blocked(side) else -dir
		if not loose:
			pick_target()
	speed = move_toward(speed, want_speed, delta * 8.0)
	if dir != Vector3.ZERO and speed > 0.05:
		var p := global_position + dir * speed * delta
		# stay near home (pen hens stay inside the pen, everyone stays in the village)
		var off := p - home
		off.y = 0
		if off.length() > home_r + 0.5:
			p = home + off.normalized() * (home_r + 0.5) + Vector3(0, p.y - home.y, 0)
			pick_target()
		p.y = main.ground_y(p)
		global_position = p
		rotation.y = lerp_angle(rotation.y, B.yaw_of(dir), minf(1.0, 10.0 * delta))
	animate(delta)
	sound_t += delta
	if near_hero and d_pl < 12.0 and sound_t > 9.0 and randf() < delta * 0.25:
		sound_t = 0.0
		main.sfx.play_at({"hen": "cluck", "dog": "bark", "cat": "meow"}[kind], global_position)


func animate(delta: float) -> void:
	var moving := speed > 0.1
	step += delta * speed * {"hen": 11.0, "dog": 5.2, "cat": 8.0}[kind]
	var run := clampf(speed / 3.0, 0.45, 1.0)
	for i in legs.size():
		var leg: Node3D = legs[i]
		# four legs trot in diagonal pairs
		var ph := step + (PI if i in ([1] if legs.size() == 2 else [1, 2]) else 0.0)
		leg.rotation.x = lerpf(leg.rotation.x, sin(ph) * 0.62 * run if moving else 0.0, minf(1.0, 18.0 * delta))
	match kind:
		"hen":
			# peck at the ground while standing about, bob while walking
			var peck := 0.0
			if moving:
				head.position = head_rest + Vector3(0, 0, sin(step * 2.0) * 0.012)
				body.position.y = absf(sin(step)) * 0.012
				body.rotation.z = sin(step) * 0.05
			else:
				if fmod(t, 5.0) < 2.4:
					peck = clampf(sin(fmod(t, 5.0) * 1.31) * 1.8, 0.0, 1.0)
					peck = clampf(peck + sin(t * 15.0) * 0.10 * peck, 0.0, 1.05)
				head.rotation.y = sin(t * 0.9) * 0.5 * (1.0 - peck)
				body.rotation.z = 0.0
			lean = lerpf(lean, peck, minf(1.0, 9.0 * delta))
			torso.basis = Basis(Vector3.RIGHT, lean * 0.62)
			torso.position = Vector3(0, 0.17, 0) - torso.basis * Vector3(0, 0.17, 0)   # tips forward over the legs
			head.rotation.x = lean * 1.15
		"dog":
			tail.rotation.y = sin(t * (13.0 if follow_t > 0.0 else 5.0)) * (0.55 if follow_t > 0.0 else 0.25)
			head.rotation.x = sin(t * 1.3) * 0.07 if not moving else sin(step * 2.0) * 0.04
			head.rotation.y = sin(t * 0.6) * 0.35 * (0.0 if moving else 1.0)
			torso.position.y = absf(sin(step)) * 0.02 if moving else sin(t * 4.0) * 0.0015
		_:
			tail.rotation.z = sin(t * 1.5) * 0.35
			head.rotation.y = sin(t * 0.5) * 0.5 * (0.0 if moving else 1.0)
			lean = move_toward(lean, 1.0 if not moving and pause_t > 1.5 else 0.0, delta * 1.6)
			var e := smoothstep(0.0, 1.0, lean)
			body.position.y = -0.125 * e        # lies down with its paws tucked under
			for l: Node3D in legs:
				l.scale.y = lerpf(1.0, 0.45, e)
	# lie along the slope
	var f := -global_basis.z * 0.25
	var dy: float = main.ground_y(global_position + f) - main.ground_y(global_position - f)
	body.rotation.x = lerpf(body.rotation.x, atan2(dy, 0.5), minf(1.0, 6.0 * delta))


## Farmer Hobb's escaped hens can be grabbed when the hero gets close.
func catchable_by(p: Vector3) -> bool:
	var d := global_position - p
	d.y = 0
	return loose and d.length() < 1.4
