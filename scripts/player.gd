extends CharacterBody3D
## The hero. Weighty, stamina-driven combat: light chains, a chargeable two-handed
## blow, a lunge out of dodges and sprints, side-steps while locked on and rolls
## otherwise, a shield whose first instant is a perfect guard, posture breaks that
## open enemies to a finishing stroke, health won back by striking at once, and a
## few draughts of medicine between waystones. Bow and bombs still work.

const B = preload("res://scripts/build.gd")
const Person = preload("res://scripts/person.gd")
const M = preload("res://scripts/moves.gd")
const Motion = preload("res://scripts/motion.gd")
const ArrowScript = preload("res://scripts/arrow.gd")
const BombScript = preload("res://scripts/bomb.gd")
const SWORD_MESH := "res://assets/items/sword_mesh.res"
const BOW_MESH := "res://assets/items/bow_mesh.res"

const JOG := 4.1
const SPRINT := 6.0
const GRAVITY := 22.0
const JUMP_SPEED := 5.4
const PERFECT := 0.20            # seconds after raising the shield that count as a perfect guard
const CHARGE_FULL := 0.95
const ROLL_TIME := 0.86
const STEP_TIME := 0.42

var main
var cam_rig
var body                          # Person
var model: Node3D                 # turns to face where he's facing
var sword_root: Node3D
var shield_node: Node3D
var bow_node: Node3D
var nock_arrow: Node3D
var flask: Node3D
var blade_mat: ShaderMaterial
var trail: MeshInstance3D
var trail_pts: Array = []

var items := ["bow", "bombs"]
var item_idx := 0
var arrows := 20
var bombs := 6
var max_arrows := 30
var max_bombs := 10
var sword_bonus := 0
var held_bomb = null
var aim_dir := Vector3(0, 0, -1)
var draw := 0.0

# levels bought with ash at waystones, plus charms from quests
var vigor := 0
var endurance := 0
var strength := 0
var charms := 0
var max_hp := 100.0
var hp := 100.0
var rally := 0.0                  # health that can still be won back
var rally_hold := 0.0
var max_stamina := 100.0
var stamina := 100.0
var stamina_wait := 0.0
var max_flasks := 3
var flasks := 3

var facing := Vector3(0, 0, -1)
var state := "move"               # move, attack, heavy (winding up), step, roll, hurt, broken, drink, aim, throw, finish, rest, dead
var state_time := 0.0
var p_was := Vector3.ZERO        # where he stood at the last two ticks, and how far between them this frame is
var p_now := Vector3.ZERO
var v_was := Vector3.ZERO
var frac := 1.0
var trail_on := false
var move: Dictionary = {}         # the attack being performed
var chain := 0
var chain_time := 0.0
var charge := 0.0
var struck := []
var queued := ""
var queued_time := 0.0
var invuln := 0.0
var knock := Vector3.ZERO
var roll_dir := Vector3.ZERO
var victim = null
var target = null
var shielding := false
var shield_time := 0.0
var shield_was := false
var parry_time := -1.0
var shield_amt := 0.0
var sprinting := false
var dodge_held := 0.0
var was_on_floor := true
var air_time := 0.0
var land_dip := 0.0
var gait                          # Motion
var turn_v := 0.0
var swung := false
var pose_v := PackedFloat32Array()
var speed_now := 0.0
var step_sound := 0
var pose := PackedFloat32Array()
var from_pose := PackedFloat32Array()
var fade := 1.0
var fade_time := 0.12
var breath := 0.0
var flash := 0.0
var healed := false
var tuck := 0.0


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	floor_snap_length = 0.35
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.72
	cs.shape = cap
	cs.position.y = 0.86
	add_child(cs)
	model = Node3D.new()
	add_child(model)
	body = Person.new()
	model.add_child(body)
	body.setup("hero", 0 if OS.has_feature("mobile") or OS.has_environment("WREN_LIGHT") else 1)
	gait = Motion.new(body)
	gait.style = {"slow": "walk", "mid": "stride", "fast": "run", "lean": 1.0, "still": 1.0, "swing": 0.42, "own": 0.75}
	pose.resize(Person.N)
	Person.stand(pose)
	from_pose = pose.duplicate()
	build_gear()
	recompute()
	hp = max_hp
	stamina = max_stamina


## Swaps between the full and light models when the Graphics setting changes.
func rebuild_body() -> void:
	body.queue_free()
	body = Person.new()
	model.add_child(body)
	body.setup("hero", 0 if OS.has_feature("mobile") or OS.has_environment("WREN_LIGHT") else 1)
	gait = Motion.new(body)
	gait.style = {"slow": "walk", "mid": "stride", "fast": "run", "lean": 1.0, "still": 1.0, "swing": 0.42, "own": 0.75}


func recompute() -> void:
	max_hp = 100.0 + vigor * 14.0 + charms * 20.0
	max_stamina = 100.0 + endurance * 9.0
	hp = minf(hp, max_hp)


func weapon_damage() -> float:
	return 20.0 + strength * 3.5 + sword_bonus * 6.0


# ------------------------------------------------------------------ gear

func build_gear() -> void:
	sword_root = Node3D.new()
	sword_root.name = "Sword"
	add_child(sword_root)
	var sm: ArrayMesh = load(SWORD_MESH)
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	blade_mat = B.item_mat(sm)
	mi.material_override = blade_mat
	sword_root.add_child(mi)
	shield_node = Node3D.new()
	add_child(shield_node)
	B.build_buckler(shield_node)
	bow_node = Node3D.new()
	add_child(bow_node)
	var bm := MeshInstance3D.new()
	bm.mesh = load(BOW_MESH)
	bm.material_override = B.item_mat(bm.mesh)
	bow_node.add_child(bm)
	nock_arrow = Node3D.new()
	ArrowScript.make_mesh(nock_arrow)
	nock_arrow.visible = false
	add_child(nock_arrow)
	flask = Node3D.new()
	add_child(flask)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.08, 0.22, 0.10)
	glass.roughness = 0.08
	glass.metallic_specular = 0.8
	glass.emission_enabled = true
	glass.emission = Color(0.12, 0.45, 0.18)
	glass.emission_energy_multiplier = 0.35
	B.mesh(flask, B.cyl(0.026, 0.032, 0.085, 14), Vector3(0, 0, 0), glass)
	B.mesh(flask, B.cyl(0.011, 0.018, 0.045, 12), Vector3(0, 0.062, 0), glass)
	B.mesh(flask, B.cyl(0.012, 0.011, 0.018, 10), Vector3(0, 0.09, 0), B.paint_mat(Color(0.5, 0.36, 0.22), "leather"))
	flask.visible = false
	trail = MeshInstance3D.new()
	trail.mesh = ImmediateMesh.new()
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.vertex_color_use_as_albedo = true
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	tm.no_depth_test = false
	trail.material_override = tm
	trail.top_level = true
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trail)


func set_blade_glow(f: float) -> void:
	blade_mat.set_shader_parameter("glow", f)


## Everything he carries follows the hands that hold it.
func place_gear() -> void:
	var aiming := state == "aim"
	var both_free := held_bomb == null and not aiming
	var g: Transform3D = body.grip_xform("R")
	sword_root.visible = both_free and state != "throw"
	sword_root.global_transform = g
	shield_node.visible = both_free or held_bomb != null
	var fa: Transform3D = body.forearm_xform("L")
	var mb := model.global_basis.orthonormalized()
	var elbow: Vector3 = body.sk.global_transform * body.sk.get_bone_global_pose(body.bi["lowerarm01.L"]).origin
	var wrist: Vector3 = body.sk.global_transform * body.sk.get_bone_global_pose(body.bi["wrist.L"]).origin
	var along := (wrist - elbow).normalized()
	var rest_n := (-mb.x - along * (-mb.x).dot(along)).normalized()       # strapped flat along the outside of the arm
	var up_n := (-mb.z + Vector3.UP * 0.12 - mb.x * 0.05).normalized()
	var n := rest_n.slerp(up_n, shield_amt * 0.92).normalized()
	var x := (along - n * along.dot(n)).normalized()
	shield_node.global_transform = Transform3D(Basis(x, n, x.cross(n)), fa.origin + n * (0.075 + 0.03 * shield_amt))
	nock_arrow.visible = aiming and arrows > 0
	if aiming:
		var hand: Vector3 = body.grip_xform("L").origin
		var bb := Basis.looking_at(aim_dir, Vector3.UP) * Basis(Vector3.FORWARD, 0.12)
		bow_node.global_transform = Transform3D(bb, hand)
		nock_arrow.global_transform = Transform3D(bb, hand + bb.z * (0.3 + 0.18 * draw) + bb.x * 0.02)
	else:
		var sp: Transform3D = body.bone_xform("spine01")
		bow_node.global_transform = sp * Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, 0.55), Vector3(0.0, -0.10, 0.125))
	if held_bomb != null:
		held_bomb.global_position = g.origin + Vector3(0, 0.09, 0)
	flask.visible = state == "drink" and state_time > 0.15 and state_time < 1.35
	if flask.visible:
		var l: Transform3D = body.grip_xform("L")
		flask.global_transform = Transform3D(l.basis * Basis(Vector3.RIGHT, -PI * 0.5), l.origin)


func draw_trail(on: bool, delta: float) -> void:
	for t in trail_pts:
		t[2] -= delta * 7.0
	while not trail_pts.is_empty() and trail_pts[0][2] <= 0.0:
		trail_pts.pop_front()
	if on:
		var g := sword_root.global_transform
		trail_pts.append([g * Vector3(0, 0, -0.45), g * Vector3(0, 0, -1.0), 1.0])
	var im: ImmediateMesh = trail.mesh
	im.clear_surfaces()
	if trail_pts.size() < 2:
		return
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for t in trail_pts:
		im.surface_set_color(Color(0.8, 0.86, 1.0, 0.0))
		im.surface_add_vertex(t[0])
		im.surface_set_color(Color(0.8, 0.86, 1.0, 0.06 * t[2] * t[2]))
		im.surface_add_vertex(t[1])
	im.surface_end()


# ------------------------------------------------------------------ state plumbing

func is_alive() -> bool:
	return state != "dead"


func enter(s: String, blend: float = 0.12) -> void:
	state = s
	state_time = 0.0
	from_pose = pose.duplicate()
	fade = 0.0
	fade_time = maxf(blend, 0.01)
	if s != "move":
		shielding = false
		sprinting = false
	if s != "attack" and s != "finish":
		struck = []


func queue(a: String) -> void:
	queued = a
	queued_time = 0.35


func spend(x: float) -> void:
	stamina = maxf(stamina - x, 0.0 if x < 18.0 else -10.0)
	stamina_wait = 0.55


## The world ticks 60 times a second; the screen may not. Everything seen of him (body, gear, camera) is worked
## out afresh for every drawn frame, at the right moment between the last two ticks.
func _process(delta: float) -> void:
	if not is_inside_tree() or not body:
		return
	if global_position.distance_squared_to(p_now) > 1e-6:       # moved from outside: don't glide there
		p_was = global_position
		p_now = global_position
	frac = clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	model.global_position = p_was.lerp(p_now, frac)
	animate(delta)
	place_gear()
	draw_trail(trail_on, delta)


func _physics_process(delta: float) -> void:
	p_was = global_position
	v_was = velocity
	state_time += delta
	invuln = maxf(invuln - delta, 0.0)
	queued_time -= delta
	chain_time -= delta
	flash = maxf(flash - delta, 0.0)
	if queued_time <= 0.0:
		queued = ""
	var on_floor := is_on_floor()
	if on_floor:
		if not was_on_floor and air_time > 0.15:
			main.sfx.play("land", 0.9 + randf() * 0.2)
			land_dip = minf(air_time * 0.35, 0.22)
		velocity.y = -1.0
		air_time = 0.0
	else:
		velocity.y -= GRAVITY * delta
		air_time += delta
	was_on_floor = on_floor

	var frozen: bool = main.busy()
	var input_vec := Vector2.ZERO
	if not frozen:
		input_vec = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := cam_relative(input_vec)
	update_target(frozen)
	if not frozen:
		read_buttons(delta)
	else:
		shielding = false
		sprinting = false
		dodge_held = 0.0

	match state:
		"move": state_move(dir, frozen, delta)
		"attack": state_attack(dir, delta)
		"heavy": state_heavy(dir, delta)
		"step", "roll": state_dodge(dir)
		"hurt": state_hurt()
		"broken": state_broken()
		"drink": state_drink(dir)
		"aim": state_aim(dir, delta, frozen)
		"throw": state_throw()
		"finish": state_finish(delta)
		"rest", "dead":
			velocity.x = 0.0
			velocity.z = 0.0

	# stamina and the chance to win back a blow
	stamina_wait -= delta
	if stamina_wait <= 0.0 and state in ["move", "drink", "aim", "rest"] and not sprinting:
		stamina = minf(stamina + delta * (24.0 if shielding else 48.0), max_stamina)
	rally_hold -= delta
	if rally_hold <= 0.0:
		rally = maxf(rally - delta * 14.0, 0.0)

	move_and_slide()
	p_now = global_position
	trail_on = state in ["attack", "finish"] and not move.is_empty() and state_time > float(move.hit[0]) - 0.05 and state_time < float(move.hit[1]) + 0.05


func cam_relative(v: Vector2) -> Vector3:
	if v == Vector2.ZERO:
		return Vector3.ZERO
	var yaw: float = cam_rig.yaw
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var d := right * v.x + fwd * (-v.y)
	return d.normalized() if d.length() > 1.0 else d


func has_target() -> bool:
	return target != null and is_instance_valid(target) and target.is_alive()


func to_target() -> Vector3:
	var to: Vector3 = target.global_position - global_position
	to.y = 0
	return to


func turn_to(dir: Vector3, rate: float, delta: float) -> void:
	dir.y = 0
	if dir.length() < 0.05:
		return
	var a := B.yaw_of(facing)
	var b := B.yaw_of(dir.normalized())
	var y := rotate_toward(a, b, rate * delta)
	facing = Vector3(-sin(y), 0, -cos(y))


func update_target(frozen: bool) -> void:
	if target != null and (not is_instance_valid(target) or not target.is_alive() or global_position.distance_to(target.global_position) > 24.0):
		target = main.nearest_zombie(global_position, 9.0)
	if frozen or state == "dead":
		return
	if Input.is_action_just_pressed("target"):
		if target != null:
			target = null
		else:
			target = main.best_target(global_position, cam_rig.forward(), 18.0)
			if target == null:
				cam_rig.recenter(facing)
			else:
				main.sfx.play("lock")
	elif has_target():
		var flick: float = cam_rig.take_flick()
		if flick != 0.0:
			var other = main.side_target(global_position, target, cam_rig.yaw, flick)
			if other != null:
				target = other
				main.sfx.play("lock", 1.2)


# ------------------------------------------------------------------ input

func read_buttons(delta: float) -> void:
	var held := Input.is_action_pressed("dodge")
	if Input.is_action_just_pressed("dodge"):
		dodge_held = 0.0001
	elif held and dodge_held > 0.0:
		dodge_held += delta
	if Input.is_action_just_released("dodge"):
		if dodge_held > 0.0 and dodge_held < 0.24:
			queue("dodge")
		dodge_held = 0.0
	sprinting = held and dodge_held >= 0.24 and state == "move" and stamina > 0.0 and is_on_floor()
	if Input.is_action_just_pressed("heavy"):
		queue("heavy")
	elif Input.is_action_just_pressed("attack"):
		queue("heavy" if Input.is_action_pressed("heavy_mod") else "attack")
	if Input.is_action_just_pressed("heal"):
		queue("heal")


## Takes the waiting input if the hero is free to act on it.
func act(dir: Vector3) -> bool:
	if queued == "" or stamina <= 0.0 and queued != "heal":
		return false
	var a := queued
	match a:
		"attack":
			queued = ""
			if held_bomb != null:
				enter("throw", 0.08)
				return true
			var v = main.finishable(global_position, facing)
			if v != null:
				start_finish(v)
				return true
			if state in ["step", "roll"] or sprinting or speed_now > 4.6:
				start_attack(M.THRUST)
			else:
				if chain_time <= 0.0:
					chain = 0
				start_attack(M.LIGHT[chain])
				chain = (chain + 1) % M.LIGHT.size()
			return true
		"heavy":
			queued = ""
			if held_bomb != null:
				return false
			charge = 0.0
			enter("heavy", 0.16)
			move = M.HEAVY
			return true
		"dodge":
			queued = ""
			if held_bomb != null:
				drop_bomb()
			start_dodge(dir)
			return true
		"heal":
			queued = ""
			if flasks <= 0:
				main.hud.toast("The bottle is empty. Rest at a waystone.")
				main.sfx.play("blip", 0.6)
				return false
			if held_bomb != null:
				return false
			healed = false
			enter("drink", 0.15)
			return true
	return false


# ------------------------------------------------------------------ moving about

func state_move(dir: Vector3, frozen: bool, delta: float) -> void:
	var want_shield := not frozen and Input.is_action_pressed("shield") and held_bomb == null and is_on_floor()
	if want_shield and not shield_was:
		shield_time = 0.0
	shield_was = want_shield
	shielding = want_shield and not sprinting
	shield_time += delta
	parry_time -= delta
	var locked := has_target()
	var top := JOG
	if sprinting and dir.length() > 0.3:
		top = SPRINT
		stamina -= 13.0 * delta
		stamina_wait = 0.4
		if stamina <= 0.0:
			dodge_held = 0.0
	elif shielding:
		top = 1.9
	elif locked:
		top = 2.9
	if parry_time > 0.0:
		top *= 0.3
	if held_bomb != null:
		top = minf(top, 3.0)
	if locked and not sprinting and dir.dot(facing) < -0.3:
		top = minf(top, 2.1)       # nobody runs backwards
	var want := dir * top
	if not locked and is_on_floor() and dir.length() > 0.1:
		# he runs where he's facing and has to come round, so turns are arcs and a turn-about costs a beat
		want = facing * top * dir.length() * clampf(facing.dot(dir.normalized()) * 1.15 + 0.10, 0.12, 1.0)
	# it takes a step or two to get going and to pull up
	var acc := (13.0 if want.length() > 0.1 else 14.0) if is_on_floor() else 6.0
	velocity.x = move_toward(velocity.x, want.x, acc * delta)
	velocity.z = move_toward(velocity.z, want.z, acc * delta)
	if locked and not sprinting:
		turn_to(to_target(), 11.0, delta)
	elif dir.length() > 0.1:
		turn_to(dir, lerpf(8.5, 5.2, clampf(speed_now / SPRINT, 0.0, 1.0)), delta)
	if frozen:
		queued = ""
		return
	if act(dir):
		return
	var grounded := is_on_floor() or air_time < 0.1
	if Input.is_action_just_pressed("action") and main.interact(global_position):
		velocity.x = 0.0
		velocity.z = 0.0
		return
	if Input.is_action_just_pressed("jump") and grounded and held_bomb == null and not shielding and main.dialog_cooldown <= 0.0 and stamina > 0.0:
		velocity.y = JUMP_SPEED
		air_time = 0.1
		was_on_floor = false
		spend(10.0)
		main.sfx.play("jump")
		return
	if Input.is_action_just_pressed("item_next") and held_bomb == null:
		item_idx = (item_idx + 1) % items.size()
		main.sfx.play("blip")
	if Input.is_action_just_pressed("item"):
		use_item()


# ------------------------------------------------------------------ swordplay

func start_attack(m: Dictionary) -> void:
	move = m
	struck = []
	enter("attack", 0.13)
	charge = 0.0
	spend(m.cost)
	if has_target() and to_target().length() < 6.0:
		facing = to_target().normalized()
	swung = false


func root_motion(delta: float) -> void:
	var v := 0.0
	for s in move.step:
		if state_time >= s[0] and state_time < s[1]:
			v = float(s[2]) / (float(s[1]) - float(s[0]))
	if has_target():
		var gap: float = to_target().length() - 0.55 - float(target.radius)
		v = minf(v, maxf(gap, 0.0) / maxf(delta, 0.001) * 0.35)
	velocity.x = facing.x * v
	velocity.z = facing.z * v


func state_attack(dir: Vector3, delta: float) -> void:
	root_motion(delta)
	if not swung and state_time > float(move.hit[0]) - 0.06:
		swung = true
		main.sfx.play("swing", randf_range(0.86, 1.0))
	if state_time < float(move.hit[0]) - 0.04:      # can still aim during the wind-up
		if has_target():
			turn_to(to_target(), 7.0, delta)
		elif dir.length() > 0.2:
			turn_to(dir, 5.0, delta)
	if state_time >= float(move.hit[0]) and state_time <= float(move.hit[1]):
		sweep(1.0 + charge * 0.75)
	if state_time >= float(move.cancel):
		chain_time = 0.55
		if act(dir):
			return
		if Input.is_action_pressed("shield") or dir.length() > 0.5 and state_time > float(move.end) - 0.12:
			enter("move", 0.18)
			return
	if state_time >= float(move.end):
		enter("move", 0.2)


## Winding up the two-handed blow: held at the top while the button is down.
func state_heavy(dir: Vector3, delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
	if has_target():
		turn_to(to_target(), 5.0, delta)
	elif dir.length() > 0.2:
		turn_to(dir, 3.0, delta)
	var held := Input.is_action_pressed("heavy") or Input.is_action_pressed("attack") and Input.is_action_pressed("heavy_mod")
	var top: float = move.hold
	if state_time > 0.12 and queued == "dodge":
		act(dir)
		set_blade_glow(0.0)
		return
	if state_time >= top:
		charge = clampf((state_time - top) / CHARGE_FULL, 0.0, 1.0)
		if charge >= 1.0 and state_time - delta - top < CHARGE_FULL:
			main.sfx.play("charged")
			main.controls.rumble(0.2, 0.3, 0.12)
		set_blade_glow(charge * (0.35 + 0.15 * sin(state_time * 26.0)))
		if not held or state_time > top + CHARGE_FULL + 1.2:
			var c := charge
			move = M.HEAVY
			state = "attack"
			state_time = top
			struck = []
			charge = c
			spend(M.HEAVY.cost)
			set_blade_glow(0.0)
			main.sfx.play("spin", 0.85)


func sweep(mult: float) -> void:
	var landed := false
	for z in get_tree().get_nodes_in_group("zombies"):
		if struck.has(z) or not z.is_alive():
			continue
		var to: Vector3 = z.global_position - global_position
		if absf(to.y) > 2.2:
			continue
		to.y = 0
		var d := to.length() - float(z.radius)
		if d > float(move.reach) - 0.35:
			continue
		if d > 0.15 and facing.angle_to(to.normalized()) > float(move.arc):
			continue
		struck.append(z)
		var dmg: float = weapon_damage() * float(move.dmg) * mult
		var res: String = z.take_hit(dmg, to.normalized() if to.length() > 0.05 else facing, 14.0 * float(move.poise) * mult)
		main.blood(z.hit_point(sword_root.global_transform * Vector3(0, 0, -0.7)), facing, 1.0 if move.dmg < 1.5 else 1.8)
		win_back(dmg * 0.55)
		landed = true
		if res == "armour":
			main.spark(z.hit_point(sword_root.global_transform * Vector3(0, 0, -0.7)))
	if landed:
		var big: bool = float(move.dmg) > 1.3
		main.hitstop(0.09 if big else 0.055)
		main.cam_rig.shake(0.10 if big else 0.05)
		main.controls.rumble(0.4, 0.55 if big else 0.2, 0.12)


func win_back(x: float) -> void:
	if rally <= 0.0:
		return
	var g := minf(x, rally)
	rally -= g
	hp = minf(hp + g, max_hp)


func start_finish(v) -> void:
	victim = v
	move = M.FINISH
	enter("finish", 0.08)
	invuln = 1.6
	var to: Vector3 = v.global_position - global_position
	to.y = 0
	facing = to.normalized() if to.length() > 0.05 else facing
	v.held_for_finish()
	main.sfx.play("draw", 0.7)
	main.cam_rig.punch(0.9)


func state_finish(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	if is_instance_valid(victim) and state_time < 0.4:
		var want: Vector3 = victim.global_position - facing * (1.15 + float(victim.radius))
		want.y = global_position.y
		global_position = global_position.lerp(want, minf(1.0, 14.0 * delta))
	if struck.is_empty() and state_time >= float(move.hit[0]):
		struck.append(victim)
		if is_instance_valid(victim):
			victim.take_finish(weapon_damage() * float(move.dmg), facing)
			main.blood(victim.global_position + Vector3(0, 1.15, 0), facing, 3.0)
		hp = minf(hp + max_hp * 0.10 + rally, max_hp)
		rally = 0.0
		main.hitstop(0.14)
		main.cam_rig.shake(0.22)
		main.controls.rumble(0.7, 0.9, 0.25)
		main.sfx.play("hit", 0.6)
	if state_time >= float(move.end):
		enter("move", 0.2)


# ------------------------------------------------------------------ dodging

func start_dodge(dir: Vector3) -> void:
	var locked := has_target()
	var back := dir.length() < 0.2
	roll_dir = (-facing if back else dir.normalized())
	if locked and state != "step" or back:
		enter("step", 0.06)
		spend(16.0)
	else:
		facing = roll_dir
		enter("roll", 0.07)
		spend(21.0)
	main.sfx.play("roll")


func state_dodge(dir: Vector3) -> void:
	var roll := state == "roll"
	var T := ROLL_TIME if roll else STEP_TIME
	var t := state_time / T
	var dist := 4.4 if roll else 3.3
	var v := dist / T * (maxf(0.0, 1.0 - t) * 1.9 if not roll else maxf(0.12, 1.55 - t * 1.15))
	velocity.x = roll_dir.x * v
	velocity.z = roll_dir.z * v
	if not roll and has_target():
		turn_to(to_target(), 12.0, get_physics_process_delta_time())
	if t > (0.72 if roll else 0.60) and queued in ["attack", "dodge", "heavy"] and act(dir):
		return
	if t >= 1.0:
		enter("move", 0.14)


func dodging() -> bool:
	return state == "roll" and state_time > 0.03 and state_time < 0.46 or state == "step" and state_time > 0.02 and state_time < 0.28


# ------------------------------------------------------------------ being hit

## Returns "miss", "hit", "block" or "parry". `guard` is what a block costs in stamina.
func take_damage(amount: float, push_dir: Vector3, guard: float = 25.0, blockable: bool = true) -> String:
	if state == "dead" or state == "rest" or invuln > 0.0 or dodging():
		return "miss"
	var from := -push_dir
	from.y = 0
	from = from.normalized() if from.length() > 0.01 else facing
	if blockable and state == "move" and shielding and facing.dot(from) > 0.15:
		var spot: Vector3 = shield_node.global_position + facing * 0.1
		if shield_time <= PERFECT:
			parry_time = 0.36
			stamina = minf(stamina + 14.0, max_stamina)
			main.sfx.play("parry")
			main.spark(spot, true)
			main.hitstop(0.11)
			main.cam_rig.shake(0.12)
			main.controls.rumble(0.7, 0.4, 0.14)
			return "parry"
		stamina -= guard
		stamina_wait = 0.9
		hurt_for(amount * 0.22, true)
		velocity.x = -from.x * 2.6
		velocity.z = -from.z * 2.6
		main.sfx.play("block")
		main.spark(spot)
		main.cam_rig.shake(0.10)
		main.controls.rumble(0.35, 0.35, 0.14)
		if hp <= 0.0:
			die()
		elif stamina <= 0.0:
			stamina = 0.0
			enter("broken", 0.08)
			main.sfx.play("break")
		return "block"
	if held_bomb != null:
		drop_bomb()
	hurt_for(amount, false)
	flash = 0.3
	main.sfx.play("hurt")
	main.cam_rig.shake(0.28)
	main.controls.rumble(0.5, 0.7, 0.3)
	main.blood(global_position + Vector3(0, 1.2, 0), -from, 0.8, true)
	set_blade_glow(0.0)
	if hp <= 0.0:
		die()
		return "hit"
	knock = -from * (3.2 + amount * 0.05)
	enter("hurt", 0.05)
	invuln = 0.55
	return "hit"


func hurt_for(x: float, soft: bool) -> void:
	hp = maxf(hp - x, 0.0)
	rally = x if soft else x * 0.8           # strike back quickly to win most of it back
	rally = minf(rally + 0.0, max_hp - hp)
	rally_hold = 1.6


func state_hurt() -> void:
	var k := maxf(0.0, 1.0 - state_time / 0.35)
	velocity.x = knock.x * k
	velocity.z = knock.z * k
	if state_time > 0.26 and queued == "dodge" and act(Vector3.ZERO):
		return
	if state_time >= 0.44:
		enter("move", 0.18)


func state_broken() -> void:
	var k := maxf(0.0, 1.0 - state_time / 0.3)
	velocity.x = -facing.x * 2.4 * k
	velocity.z = -facing.z * 2.4 * k
	if state_time >= 1.25:
		stamina = max_stamina * 0.4
		enter("move", 0.3)


func die() -> void:
	hp = 0.0
	rally = 0.0
	target = null
	enter("dead", 0.1)
	main.on_player_died()


# ------------------------------------------------------------------ healing and resting

func state_drink(dir: Vector3) -> void:
	velocity.x = dir.x * 1.1
	velocity.z = dir.z * 1.1
	if not healed and state_time > 0.95:
		healed = true
		flasks -= 1
		hp = minf(hp + max_hp * 0.42, max_hp)
		rally = 0.0
		main.sfx.play("heart")
	if state_time > 1.15 and queued == "dodge" and act(dir):
		return
	if state_time >= 1.4:
		enter("move", 0.2)


func heal(amount: float) -> void:
	hp = minf(hp + amount, max_hp)


func rest() -> void:
	enter("rest", 0.5)
	target = null
	hp = max_hp
	stamina = max_stamina
	rally = 0.0
	flasks = max_flasks
	arrows = maxi(arrows, 15)
	bombs = maxi(bombs, 4)


func respawn(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	recompute()
	hp = max_hp
	stamina = max_stamina
	flasks = max_flasks
	rally = 0.0
	enter("move", 0.01)
	invuln = 1.0
	target = null
	if held_bomb != null:
		held_bomb.queue_free()
		held_bomb = null
	arrows = maxi(arrows, 15)
	bombs = maxi(bombs, 4)


# ------------------------------------------------------------------ bow and bombs

func item_name() -> String:
	return items[item_idx]


func item_count() -> int:
	return arrows if item_name() == "bow" else bombs


func use_item() -> void:
	if held_bomb != null:
		enter("throw", 0.08)
		return
	if item_name() == "bow":
		if arrows <= 0:
			main.hud.toast("Out of arrows.")
			main.sfx.play("blip", 0.7)
			return
		enter("aim", 0.18)
		draw = 0.0
		aim_dir = facing
		main.sfx.play("draw")
	else:
		if bombs <= 0:
			main.hud.toast("Out of bombs.")
			main.sfx.play("blip", 0.7)
			return
		bombs -= 1
		held_bomb = BombScript.new()
		held_bomb.main = main
		main.world.add_child(held_bomb)
		held_bomb.global_position = global_position + Vector3(0, 1.6, 0)
		main.sfx.play("fuse")


func state_aim(dir: Vector3, delta: float, frozen: bool) -> void:
	velocity.x = dir.x * 1.5
	velocity.z = dir.z * 1.5
	var from := global_position + Vector3(0, 1.45, 0)
	var spd := lerpf(18.0, 36.0, draw)
	if has_target():
		turn_to(to_target(), 10.0, delta)
		var to_t: Vector3 = target.aim_point() - from
		var tt := to_t.length() / spd
		aim_dir = (to_t + Vector3(0, 4.5 * tt * tt, 0)).normalized()
	else:
		var f: Vector3 = cam_rig.forward()
		turn_to(f, 10.0, delta)
		aim_dir = (facing + Vector3(0, clampf(cam_rig.pitch * -0.0 + 0.05 + (cam_rig.pitch + 0.25) * 0.6, -0.3, 0.6), 0)).normalized()
	draw = minf(1.0, draw + delta * 1.7)
	if frozen or queued == "dodge":
		enter("move", 0.15)
		return
	if not Input.is_action_pressed("item"):
		if draw > 0.25:
			fire_arrow(spd)
		enter("move", 0.2)


func fire_arrow(spd: float) -> void:
	arrows -= 1
	var a = ArrowScript.new()
	a.main = main
	a.vel = aim_dir * spd
	a.damage = lerpf(9.0, 26.0, draw) + strength * 1.0
	main.world.add_child(a)
	a.global_position = nock_arrow.global_position - aim_dir * 0.1
	main.sfx.play("bowshot")
	main.controls.rumble(0.2, 0.0, 0.08)


func state_throw() -> void:
	velocity.x *= 0.9
	velocity.z *= 0.9
	if has_target():
		facing = to_target().normalized()
	if held_bomb != null and state_time > 0.20:
		var b = held_bomb
		held_bomb = null
		var f := 8.0
		if has_target():
			f = clampf(to_target().length() * 1.35, 3.0, 11.0)
		b.throw(facing * f + Vector3.UP * 4.0)
		main.sfx.play("swing", 0.8)
	if state_time > 0.5:
		enter("move", 0.15)


func drop_bomb() -> void:
	var b = held_bomb
	held_bomb = null
	b.throw(facing * 1.2 + Vector3.UP * 1.0)


# ------------------------------------------------------------------ animation

func animate(delta: float) -> void:
	var yaw := B.yaw_of(facing)
	turn_model(yaw, delta)
	breath += delta * (1.0 + (1.0 - stamina / max_stamina) * 1.6)
	var p := PackedFloat32Array()
	p.resize(Person.N)
	Person.stand(p)
	var st := maxf(0.0, state_time - (1.0 - frac) / Engine.physics_ticks_per_second)      # where this drawn frame falls between two ticks
	var hv := Vector3(v_was.x, 0, v_was.z).lerp(Vector3(velocity.x, 0, velocity.z), frac)
	speed_now = lerpf(speed_now, hv.length(), minf(1.0, 14.0 * delta))
	var lv := model.global_basis.orthonormalized().inverse() * hv
	var local := Vector2(lv.x, -lv.z)
	var run := smoothstep(2.3, 3.9, speed_now)
	var fight: bool = has_target() or main.danger > 0.0
	match state:
		"move", "drink", "aim", "throw":
			Person.set_pose(p, M.CARRY)
			var guard_up := clampf(main.danger if not has_target() else 1.0, 0.0, 1.0) if fight and not sprinting else 0.0
			if guard_up > 0.0:
				p = Person.mix(p, _posed(p, M.STANCE), guard_up * (1.0 - run * 0.55))
			if is_on_floor() or air_time < 0.1:
				gait.stand(p, (1.0 - gait.weight) * 0.8, delta)
				var going: float = gait.weight * smoothstep(1.2, 3.0, speed_now) * (1.0 - guard_up * 0.6)
				if going > 0.0:
					p = Person.mix(p, _posed(p, M.RUN), going)
				var free := 1.0 - 0.55 * guard_up * (1.0 - run * 0.5)
				# arms swing with the stride; the blade rides with the hand instead of hanging still beside it
				var pump := lerpf(0.45, 0.95, run) * (1.0 - guard_up * 0.55) * (1.0 - shield_amt)
				var was_z := p[Person.RZ]
				gait.travel(p, local.normalized() * speed_now, delta, free, clampf((speed_now - 4.5) / 1.1, 0.0, 1.0), pump)
				var sway := (p[Person.RZ] - was_z) * 1.1 * going
				var by := p[Person.BY]
				var bz := p[Person.BZ]
				p[Person.BY] = by * cos(sway) + bz * sin(sway)
				p[Person.BZ] = bz * cos(sway) - by * sin(sway)
				if gait.landed > 0:
					main.sfx.play_at("step", global_position, randf_range(0.85, 1.15))
			shield_amt = move_toward(shield_amt, 1.0 if shielding else 0.0, delta * 11.0)
			if shield_amt > 0.0:
				var q := _posed(p, M.BLOCK)
				for i in range(Person.LFX, Person.RFW + 1):
					q[i] = p[i]
				p = Person.mix(p, q, shield_amt * shield_amt * (3.0 - 2.0 * shield_amt))
			if parry_time > 0.0:
				p = Person.sample(M.PARRY, p, 0.42 - parry_time)
			if state == "drink":
				var q := Person.sample(M.DRINK, p, st)
				p = q
			elif state == "aim":
				pose_aim(p)
			elif state == "throw" or held_bomb != null:
				var w2 := smoothstep(0.10, 0.26, st) if state == "throw" else 0.0
				Person.set_pose(p, {"rx": lerpf(0.24, -0.05, w2), "ry": lerpf(0.10, 0.12, w2), "rz": lerpf(-0.10, 0.50, w2), "er": 0.6, "sw": lerpf(0.5, -0.4, w2), "hw": lerpf(-0.5, 0.3, w2), "gr": 0.6, "bx": 0.0, "by": 0.0, "bz": 0.0})
			if not is_on_floor() and air_time > 0.08:
				tuck = move_toward(tuck, 1.0, delta * 7.0)
			else:
				tuck = move_toward(tuck, 0.0, delta * 8.0)
			if tuck > 0.0:
				p[Person.LFY] += 0.26 * tuck
				p[Person.LFZ] += 0.16 * tuck
				p[Person.LFP] += 0.4 * tuck
				p[Person.RFY] += 0.12 * tuck
				p[Person.RFZ] -= 0.16 * tuck
				p[Person.RFP] += 0.8 * tuck
				p[Person.LX] -= 0.12 * tuck
				p[Person.LY] += 0.16 * tuck
				p[Person.SP] += 0.12 * tuck
		"heavy":
			Person.set_pose(p, M.STANCE)
			p = Motion.action("heavy", p, minf(st, move.hold), 9.0, 10.0)
			p[Person.TWO] = smoothstep(0.05, 0.35, st)
			if charge > 0.0:
				p[Person.RX] += randf_range(-0.004, 0.004) * charge
				p[Person.RY] += randf_range(-0.004, 0.004) * charge
				p[Person.PY] -= 0.02 * charge
		"attack", "finish":
			Person.set_pose(p, M.STANCE)
			if move.has("clip"):
				p = Motion.action(move.clip, p, st, move.cancel, float(move.end) + 0.12)
				if move.get("two", false):
					p[Person.TWO] = smoothstep(0.0, 0.22, st) * (1.0 - smoothstep(float(move.cancel) - 0.05, move.end, st)) if move.name != "heavy" else 1.0 - smoothstep(float(move.cancel) - 0.05, move.end, st)
			else:
				p = Person.sample(move.keys, p, st)
		"step":
			Person.set_pose(p, M.STANCE)
			pose_step(p, st / STEP_TIME)
		"roll":
			Person.set_pose(p, M.CARRY)
			p = Motion.action("roll", p, st, ROLL_TIME - 0.16, ROLL_TIME + 0.10)
		"hurt":
			Person.set_pose(p, M.STANCE)
			p = Person.sample(M.HURT, p, st)
		"broken":
			Person.set_pose(p, M.STANCE)
			p = Person.sample(M.BROKEN, p, st)
		"rest":
			Person.set_pose(p, M.SIT)
		"dead":
			Person.set_pose(p, M.STANCE)
			p = Person.sample(M.DEATH, p, st)
	if state not in ["move", "drink", "aim", "throw"]:
		shield_amt = move_toward(shield_amt, 0.0, delta * 8.0)
		tuck = 0.0
	# breath, landing, looking
	if state != "dead":
		var br := sin(breath * 2.1)
		var tired := 1.0 - stamina / max_stamina
		var calm := 1.0 if state in ["move", "rest", "drink"] else 0.4
		p[Person.SP] -= br * (0.014 + 0.026 * tired) * calm
		p[Person.HP] += br * (0.010 + 0.016 * tired) * calm
		p[Person.RY] += br * (0.007 + 0.010 * tired) * calm
		p[Person.LY] += br * (0.007 + 0.010 * tired) * calm
		p[Person.PY] += br * (0.002 + 0.004 * tired) * calm
		land_dip = move_toward(land_dip, 0.0, delta * 0.7)
		p[Person.PY] -= land_dip
		p[Person.SP] += land_dip * 1.2
	fade = minf(1.0, fade + delta / fade_time)
	var e := fade * fade * (3.0 - 2.0 * fade)
	var before := pose
	if fade < 1.0:
		if pose_v.size() == from_pose.size():     # whatever was moving keeps moving for a moment as it blends away
			for i in from_pose.size():
				from_pose[i] += pose_v[i] * delta
				pose_v[i] *= exp(-12.0 * delta)
		pose = Person.mix(from_pose, p, e)
	else:
		pose = p
		if before.size() == pose.size():
			pose_v.resize(pose.size())
			for i in pose.size():
				pose_v[i] = clampf((pose[i] - before[i]) / maxf(delta, 0.004), -5.0, 5.0)
	var weighty: bool = state in ["move", "drink", "aim", "throw", "hurt", "broken"] and tuck < 0.5
	gait.heft(pose, 0.9 if weighty else 0.0, delta)
	var mode := 2
	if state in ["roll", "dead", "rest", "step"] or not is_on_floor() and air_time > 0.08:
		mode = 0
	elif state in ["move", "drink", "aim", "throw"] and gait.weight > 0.35:
		mode = 1
	gait.plant(pose, mode, delta, 0.27 if state in ["move", "drink", "aim", "throw", "rest"] else 0.17)
	feet_on_ground()
	body.extra["orbicularis03.L"] = Quaternion(Vector3.RIGHT, _blink())
	body.extra["orbicularis03.R"] = Quaternion(Vector3.RIGHT, _blink())
	body.apply(pose)


## Turns the body with some weight behind it: speeds up into the turn and settles out of it.
func turn_model(yaw: float, delta: float) -> void:
	var stiff := 15.0 if state in ["move", "drink", "aim", "throw"] else 24.0
	var d := wrapf(yaw - model.rotation.y, -PI, PI)
	turn_v += (d * stiff * stiff - turn_v * 2.0 * stiff) * minf(delta, 0.03)
	model.rotation.y = wrapf(model.rotation.y + turn_v * delta, -PI, PI)


func _blink() -> float:
	var t := fposmod(breath * 0.9, 4.1)
	return 0.45 if t < 0.12 else 0.13 + 0.03 * sin(breath * 0.31)


func _posed(p: PackedFloat32Array, d: Dictionary) -> PackedFloat32Array:
	var q := p.duplicate()
	Person.set_pose(q, d)
	return q


## The ground isn't flat: lift each foot to where the earth is under it.
func feet_on_ground() -> void:
	if state in ["roll", "dead"] or not is_on_floor():
		body.foot_ground = Vector2.ZERO
		return
	var b := model.global_basis.orthonormalized()
	var at := model.global_position
	var y := at.y
	var l: Vector3 = at + b * Vector3(-0.12 + pose[Person.LFX], 0, -pose[Person.LFZ])
	var r: Vector3 = at + b * Vector3(0.12 + pose[Person.RFX], 0, -pose[Person.RFZ])
	body.foot_ground = body.foot_ground.lerp(Vector2(clampf(main.ground_y(l) - y, -0.25, 0.25), clampf(main.ground_y(r) - y, -0.25, 0.25)), 0.35)


func pose_aim(p: PackedFloat32Array) -> void:
	var up := aim_dir.y
	Person.set_pose(p, {"sw": 0.75, "pw": 0.45, "hw": -1.15, "lx": -0.47, "ly": 0.02 + up * 0.5, "lz": 0.19, "gl": 1.0, "lbx": 0.0, "lby": 1.0, "lbz": 0.0, "el": 0.3,
		"rx": lerpf(-0.42, -0.15, draw), "ry": 0.06 + up * 0.12, "rz": lerpf(0.26, 0.12, draw), "bx": 0.0, "by": 0.0, "bz": 0.0, "er": 1.1, "gr": 0.75, "sp": 0.02})


func pose_step(p: PackedFloat32Array, t: float) -> void:
	var b := model.global_basis.orthonormalized()
	var d := b.inverse() * roll_dir
	var x := d.x
	var z := -d.z
	var hop := sin(clampf(t * 1.25, 0.0, 1.0) * PI)
	var lean := sin(clampf(t * 1.1, 0.0, 1.0) * PI)
	p[Person.PY] -= 0.16 * lean
	p[Person.PR] += x * 0.20 * lean
	p[Person.SR] += x * 0.14 * lean
	p[Person.PP] += z * 0.22 * lean
	p[Person.SP] += 0.16 * lean
	p[Person.PX] += x * 0.10 * lean
	p[Person.PZ] += z * 0.10 * lean
	# drive off the trailing foot, land on the leading one
	var lead := x > 0.0 if absf(x) > absf(z) else false
	var a := Person.RFX if lead else Person.LFX
	var c := Person.LFX if lead else Person.RFX
	p[a] += x * 0.30 * hop
	p[a + 1] += 0.10 * hop
	p[a + 2] += z * 0.30 * hop
	p[c] -= x * 0.26 * lean
	p[c + 1] += 0.05 * maxf(0.0, sin(t * PI * 2.0 - 1.2))
	p[c + 2] -= z * 0.26 * lean
	p[c + 3] += 0.7 * lean * maxf(z, 0.3)
