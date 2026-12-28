extends CharacterBody3D
## The dead of Hollow Cave. They stand or lie where they fell until something warm
## comes near, then circle, pick their moment and commit to slow, telegraphed blows.
## Each has health and posture: perfect guards and heavy hits wear posture down, and
## when it breaks they drop to a stagger, open to a finishing stroke.

const B = preload("res://scripts/build.gd")
const Person = preload("res://scripts/person.gd")
const Motion = preload("res://scripts/motion.gd")
const M = preload("res://scripts/moves.gd")
const GRAVITY := 22.0

var main
var kind := "dead1"
var radius := 0.32
var max_hp := 74.0
var hp := 74.0
var max_posture := 60.0
var posture := 0.0
var posture_wait := 0.0
var power := 1.0
var ash := 18
var attacks: Dictionary = M.DEAD_ATTACKS
var stance: Dictionary = M.DEAD_STANCE
var walk_speed := 0.95
var chase_speed := 1.75
var turn_rate := 3.2
var size := 1.0

var state := "idle"            # sleep, rise, idle, wander, chase, circle, attack, hurt, broken, held, dying
var state_time := 0.0
var home := Vector3.ZERO
var home_yaw := 0.0
var spot := Vector3.ZERO
var face := Vector3(0, 0, 1)
var att: Dictionary = {}
var att_name := ""
var att_hit := 0
var att_cd := 0.0
var circle_dir := 1.0
var circle_for := 0.0
var alert := false
var night_only := false
var body
var model: Node3D
var pose := PackedFloat32Array()
var from_pose := PackedFloat32Array()
var fade := 1.0
var fade_time := 0.15
var gait                          # Motion
var turn_v := 0.0
var speed_now := 0.0
var t := 0.0
var knock := Vector3.ZERO
var flash := 0.0
var groan_t := 0.0
var voice: AudioStreamPlayer3D
var shown := 0.0               # seconds the health bar stays up
var hurt_total := 0.0          # damage shown beside the bar
var limp := 0.0
var dead_t := 0.0
var fell_back := true
var p_was := Vector3.ZERO      # the last two ticks, for drawing smoothly between them
var p_now := Vector3.ZERO
var v_was := Vector3.ZERO
var owed := 0.0                # time since the body was last posed
var frac := 1.0


func _ready() -> void:
	add_to_group("zombies")
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	floor_snap_length = 0.4
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = 1.75 * size
	cs.shape = cap
	cs.position.y = 0.875 * size
	add_child(cs)
	model = Node3D.new()
	model.scale = Vector3.ONE * size
	add_child(model)
	body = Person.new()
	model.add_child(body)
	body.setup(kind, body_detail(), [Color(1, 1, 1), Color(0.82, 0.86, 0.95), Color(1.0, 0.9, 0.78), Color(0.75, 0.75, 0.7)].pick_random())
	gait = Motion.new(body)
	gait.style = walk_style()
	pose.resize(Person.N)
	Person.stand(pose)
	Person.set_pose(pose, stance)
	from_pose = pose.duplicate()
	voice = AudioStreamPlayer3D.new()
	voice.max_distance = 30.0
	voice.unit_size = 5.0
	voice.volume_db = -5.0
	voice.position.y = 1.5 * size
	add_child(voice)
	t = randf() * 20.0
	limp = randf_range(-0.12, 0.12)
	groan_t = randf_range(2.0, 8.0)
	home = position
	spot = home
	face = Vector3(-sin(home_yaw), 0, -cos(home_yaw))
	model.rotation.y = home_yaw
	setup_kind()
	hp = max_hp


func body_detail() -> int:
	return 0


func setup_kind() -> void:
	match kind:
		"dead2":      # the big one: slower to start, harder to stop
			max_hp = 120.0
			max_posture = 95.0
			power = 1.3
			ash = 34
			walk_speed = 0.8
			chase_speed = 1.5
		"dead3":      # thin and quick
			max_hp = 58.0
			max_posture = 42.0
			power = 0.85
			ash = 22
			walk_speed = 1.1
			chase_speed = 2.7
			turn_rate = 4.2


func is_alive() -> bool:
	return state != "dying"


func aim_point() -> Vector3:
	return global_position + Vector3(0, 1.15 * size, 0)


func hit_point(near: Vector3) -> Vector3:
	var c := global_position + Vector3(0, clampf(near.y - global_position.y, 0.5, 1.5 * size), 0)
	var d := near - c
	d.y = 0.0
	return c + (d.normalized() * radius * 0.8 if d.length() > 0.01 else Vector3.ZERO)


func enter(s: String, blend: float = 0.18) -> void:
	state = s
	state_time = 0.0
	from_pose = pose.duplicate()
	fade = 0.0
	fade_time = blend


# ------------------------------------------------------------------ thinking

## Posing a body costs more than moving it: near ones every drawn frame, far or unseen ones less often.
func pose_gap(d: float) -> float:
	if state == "sleep" and fade >= 1.0:
		return 0.5
	var cam := get_viewport().get_camera_3d()
	if d > 5.0 and cam and not cam.is_position_in_frustum(global_position + Vector3.UP * size) and not cam.is_position_in_frustum(global_position + Vector3.UP * 0.1):
		return 0.12
	return 0.0 if d < 16.0 else 0.03 if d < 28.0 else 0.08 if d < 50.0 else 0.3


func _process(delta: float) -> void:
	if body == null or main == null or main.player == null:
		return
	if global_position.distance_squared_to(p_now) > 1e-6:
		p_was = global_position
		p_now = global_position
	frac = clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	model.global_position = p_was.lerp(p_now, frac)
	owed += delta
	var d: float = global_position.distance_to(main.player.global_position)
	if state == "dying" and dead_t >= 2.2 or owed < pose_gap(d):
		return
	animate(owed, d)
	owed = 0.0


func _physics_process(delta: float) -> void:
	p_was = global_position
	v_was = velocity
	state_time += delta
	t += delta
	att_cd -= delta
	shown = maxf(shown - delta, 0.0)
	if shown <= 0.0:
		hurt_total = 0.0
	posture_wait -= delta
	if posture_wait <= 0.0 and state != "broken":
		posture = maxf(posture - delta * 9.0, 0.0)
	if flash > 0.0:
		flash -= delta
		if flash <= 0.0:
			body.set_glow(Color.BLACK, 0.0)
	if state == "dying":
		_dying(delta)
		return
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = -1.0
	var p = main.player
	var to: Vector3 = p.global_position - global_position
	var level := absf(to.y) < 3.5
	to.y = 0
	var d := to.length()
	var ok: bool = p.is_alive() and level and p.state != "rest" and not main.in_ward(p.global_position, -0.5) and not main.game_over_active
	think(p, to, d, ok, delta)
	velocity.x += knock.x
	velocity.z += knock.z
	knock = knock.move_toward(Vector3.ZERO, delta * 22.0)
	_ward(delta)
	if d < 60.0 or state != "idle":
		move_and_slide()
	p_now = global_position
	speed_now = lerpf(speed_now, Vector2(velocity.x, velocity.z).length(), minf(1.0, 10.0 * delta))
	groan_t -= delta
	if groan_t <= 0.0 and state != "sleep":
		groan_t = randf_range(5.0, 12.0) if not alert else randf_range(3.0, 7.0)
		if d < 26.0:
			say("groan")


func think(p, to: Vector3, d: float, ok: bool, delta: float) -> void:
	var sight := 15.0 if main.is_night() else 11.0
	if alert:
		sight += 12.0
	var sees: bool = ok and d < sight and (alert or d < 3.0 or face.dot(to / maxf(d, 0.01)) > -0.1 or p.sprinting and d < 9.0)
	match state:
		"sleep":
			still(delta)
			if ok and d < 6.5:
				enter("rise", 0.05)
				say("groan")
				main.sfx.play_at("dig", global_position)
		"rise":
			still(delta)
			if state_time > 2.4:
				alert = true
				enter("chase")
		"idle", "wander":
			if sees:
				alert = true
				say("groan", 1.2)
				enter("chase")
				return
			if state == "idle":
				still(delta)
				if state_time > 5.0 and d < 50.0 and randf() < delta * 0.25:
					var a := randf() * TAU
					spot = home + Vector3(cos(a), 0, sin(a)) * randf_range(1.0, 4.5)
					enter("wander")
			else:
				var w := spot - global_position
				w.y = 0
				if w.length() < 0.5 or state_time > 9.0:
					enter("idle")
				else:
					go(w.normalized(), walk_speed * 0.7, delta, 1.8)
		"chase":
			if not ok or d > sight + 6.0 or global_position.distance_to(home) > 34.0:
				alert = false
				spot = home
				enter("wander")
				return
			if att_cd <= 0.0 and pick_attack(p, d):
				return
			if d < 2.6 or att_cd > 0.0 and d < 4.0:
				circle_dir = 1.0 if randf() < 0.5 else -1.0
				circle_for = randf_range(0.7, 1.9)
				enter("circle")
				return
			go(steer(to / maxf(d, 0.01)), chase_speed, delta, turn_rate)
		"circle":
			if not ok:
				enter("chase")
				return
			var n := to / maxf(d, 0.01)
			var side := Vector3(-n.z, 0, n.x) * circle_dir
			var push := clampf((d - 2.7) * 0.8, -1.0, 1.0)
			var v := (side * 0.75 + n * push).normalized() * walk_speed
			velocity.x = move_toward(velocity.x, v.x, 8.0 * delta)
			velocity.z = move_toward(velocity.z, v.z, 8.0 * delta)
			turn_to(n, turn_rate, delta)
			if att_cd <= 0.0 and state_time > 0.25 and pick_attack(p, d):
				return
			if d > 5.0 or state_time > circle_for:
				enter("chase", 0.25)
		"attack":
			_attack(p, to, d, delta)
		"hurt":
			still(delta)
			if state_time > 0.42:
				enter("chase", 0.25)
		"broken":
			still(delta)
			if state_time > 3.2:
				posture = 0.0
				enter("chase", 0.4)
		"held":
			velocity.x = 0.0
			velocity.z = 0.0
			if state_time > 2.0:
				enter("chase")


func still(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 9.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 9.0 * delta)


func go(dir: Vector3, spd: float, delta: float, rate: float) -> void:
	turn_to(dir, rate, delta)
	var ahead := maxf(face.dot(dir), 0.15)
	velocity.x = move_toward(velocity.x, face.x * spd * ahead, 7.0 * delta)
	velocity.z = move_toward(velocity.z, face.z * spd * ahead, 7.0 * delta)


func turn_to(dir: Vector3, rate: float, delta: float) -> void:
	if dir.length() < 0.05:
		return
	var y := rotate_toward(B.yaw_of(face), B.yaw_of(dir), rate * delta)
	face = Vector3(-sin(y), 0, -cos(y))


## Lean away from the others so they don't pile onto one spot, and round trees.
func steer(dir: Vector3) -> Vector3:
	var push := Vector3.ZERO
	for z in get_tree().get_nodes_in_group("zombies"):
		if z == self or not z.is_alive():
			continue
		var o: Vector3 = global_position - z.global_position
		o.y = 0
		if o.length() < 1.6 and o.length() > 0.01:
			push += o.normalized() * (1.6 - o.length())
	if get_slide_collision_count() > 0 and is_on_wall():
		var n := get_wall_normal()
		push += Vector3(-n.z, 0, n.x) * (1.0 if Vector3(-n.z, 0, n.x).dot(dir) >= 0.0 else -1.0) * 1.2
	return (dir + push * 0.9).normalized()


func _ward(_delta: float) -> void:
	var flat := Vector2(global_position.x, global_position.z)     # ward-stones keep the dead out of Wrenmoor
	if global_position.y > -10.0 and flat.length() < main.ward_radius + 0.8 and flat.length() > 0.01:
		var out := Vector3(flat.x, 0, flat.y).normalized()
		var v := velocity.x * out.x + velocity.z * out.z
		if v < 1.2:
			velocity.x += out.x * (1.2 - v)
			velocity.z += out.z * (1.2 - v)


# ------------------------------------------------------------------ attacking

func pick_attack(_p, d: float) -> bool:
	if not main.may_attack(self):
		return false
	var opts := []
	for n in attacks:
		var a: Dictionary = attacks[n]
		if a.get("combo", false):
			continue
		if d <= float(a.range) * (0.6 + 0.4 * size) and d >= float(a.get("min", 0.0)):
			opts.append(n)
	if opts.is_empty():
		return false
	start_attack(opts.pick_random())
	return true


func start_attack(n: String) -> void:
	att_name = n
	att = attacks[n]
	att_hit = 0
	enter("attack", 0.2)
	if randf() < 0.6:
		say("groan", 1.3)


func tempo() -> float:       # attack speed
	return 1.0


func _attack(p, to: Vector3, d: float, delta: float) -> void:
	var tm := state_time * tempo()
	var v := 0.0
	for s in att.step:
		if tm >= s[0] and tm < s[1]:
			v = float(s[2]) / (float(s[1]) - float(s[0])) * tempo()
	v = minf(v, maxf(d - radius - 0.55, 0.0) / maxf(delta, 0.001) * 0.3)
	velocity.x = face.x * v
	velocity.z = face.z * v
	var first: float = att.hit[0]
	if tm < first - 0.10:             # tracks through the wind-up, then commits
		turn_to(to / maxf(d, 0.01), turn_rate * 0.8, delta)
	for i in 2:
		var w = att.hit if i == 0 else att.get("hit2")
		if w == null:
			continue
		if i == 1 and tm > float(att.hit[1]) + 0.05 and tm < float(w[0]) - 0.1:
			turn_to(to / maxf(d, 0.01), turn_rate * 0.8, delta)
		if att_hit == i and tm >= float(w[0]) - 0.02 and tm - delta * tempo() < float(w[0]) - 0.02:
			main.sfx.play_at("swipe", global_position, 1.0 / sqrt(size))
		if att_hit == i and tm >= float(w[0]) and tm <= float(w[1]):
			if d - radius < float(att.reach) * (0.5 + 0.5 * size) and (d < 0.4 or face.angle_to(to / d) < float(att.arc)):
				att_hit = i + 1
				_connect(p, to)
				if state != "attack":
					return
		if att_hit == i and tm > float(w[1]):
			att_hit = i + 1
	extra_attack(tm, delta)
	if tm >= float(att.end):
		done_attacking()


func extra_attack(_tm: float, _delta: float) -> void:
	pass


func done_attacking() -> void:
	att_cd = randf_range(0.7, 2.2)
	enter("chase", 0.25)


func _connect(p, to: Vector3) -> void:
	var r: String = p.take_damage(float(att.dmg) * power, to if to.length() > 0.05 else face, float(att.guard))
	match r:
		"parry":
			posture += 34.0
			posture_wait = 3.0
			shown = 4.0
			if posture >= max_posture:
				break_posture()
			else:
				recoil(to)
		"block":
			posture += 4.0
			posture_wait = 2.0


func recoil(to: Vector3) -> void:
	knock = -to.normalized() * 2.2
	att_cd = 1.1
	enter("hurt", 0.05)


# ------------------------------------------------------------------ taking hits

func take_hit(dmg: float, dir: Vector3, stagger: float = 14.0) -> String:
	if state == "dying":
		return "none"
	if state == "sleep":
		enter("rise", 0.05)
	alert = true
	hp -= dmg
	shown = 5.0
	hurt_total += dmg
	flash = 0.05
	body.set_glow(Color(1.0, 0.75, 0.6), 0.035)
	main.sfx.play_at("hit", global_position, randf_range(0.9, 1.1))
	knock = dir.normalized() * clampf(stagger * 0.16, 0.5, 4.5) / size
	posture += stagger
	posture_wait = 3.0
	if hp <= 0.0:
		die(dir)
	elif posture >= max_posture and state != "broken":
		break_posture()
	elif state != "broken" and state != "rise" and flinches(stagger):
		att_cd = maxf(att_cd, 0.5)
		enter("hurt", 0.04)
	return "hit"


## Light hits don't interrupt a blow already on its way.
func flinches(stagger: float) -> bool:
	if state == "attack" and state_time * tempo() > float(att.hit[0]) - 0.28 and state_time * tempo() < float(att.hit[1]):
		return stagger > 30.0
	return stagger > max_posture * 0.16


func break_posture() -> void:
	posture = max_posture
	knock *= 0.35
	enter("broken", 0.08)
	main.sfx.play_at("break", global_position)
	main.hitstop(0.10)
	main.spark(global_position + Vector3(0, 1.3 * size, 0), true)


func finishable() -> bool:
	return state == "broken"


func held_for_finish() -> void:
	enter("held", 0.1)
	face = (main.player.global_position - global_position) * Vector3(1, 0, 1)
	face = face.normalized() if face.length() > 0.01 else Vector3.BACK


func take_finish(dmg: float, dir: Vector3) -> void:
	hp -= dmg
	shown = 5.0
	hurt_total += dmg
	posture = 0.0
	knock = dir * 3.0
	if hp <= 0.0:
		die(dir)
	else:
		enter("hurt", 0.05)


func die(dir: Vector3) -> void:
	hp = 0.0
	fell_back = face.dot(dir) < 0.2
	enter("dying", 0.08)
	velocity = dir.normalized() * 1.0
	velocity.y = 0.0
	collision_layer = 0
	collision_mask = 1 | 4
	say("die")
	main.on_zombie_killed(self)


func _dying(delta: float) -> void:
	dead_t += delta
	velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)
	velocity.y = velocity.y - GRAVITY * delta if not is_on_floor() else -1.0
	if dead_t < 1.6:
		move_and_slide()
	p_now = global_position
	if dead_t > 5.0:
		position.y -= delta * 0.16
	if dead_t > 8.5:
		queue_free()


func say(what: String, pitch: float = 1.0) -> void:
	if voice.playing and what != "die":
		return
	voice.stream = main.sfx.get_stream(what)
	voice.pitch_scale = randf_range(0.85, 1.12) * pitch / size
	voice.play()


# ------------------------------------------------------------------ animation

func animate(delta: float, d: float) -> void:
	var dy := wrapf(B.yaw_of(face) - model.rotation.y, -PI, PI)
	turn_v += (dy * 100.0 - turn_v * 20.0) * minf(delta, 0.04)
	model.rotation.y = wrapf(model.rotation.y + turn_v * delta, -PI, PI)
	var p := PackedFloat32Array()
	p.resize(Person.N)
	Person.stand(p)
	Person.set_pose(p, stance)
	pose_state(p, delta)
	p = _keys(p)
	if state != "dying" and state != "sleep":
		p[Person.SP] += sin(t * 1.3) * 0.02
		p[Person.SR] += sin(t * 0.7) * 0.03
		p[Person.HR] += sin(t * 0.53) * 0.10 + limp
		p[Person.HW] += sin(t * 0.37) * 0.08
	fade = minf(1.0, fade + delta / fade_time)
	var e := fade * fade * (3.0 - 2.0 * fade)
	pose = Person.mix(from_pose, p, e) if fade < 1.0 else p
	var mode := 2
	if state in ["dying", "rise", "sleep", "held"] or not is_on_floor() and velocity.y < -2.0:
		mode = 0
	elif state in WALKING and gait.weight > 0.35:
		mode = 1
	gait.heft(pose, 0.85 if state in WALKING or state in ["hurt", "broken"] else 0.0, delta)
	gait.plant(pose, mode, delta, 0.36 if state in WALKING else 0.20)
	if state != "dying" and d < 30.0:
		var b := model.global_basis.orthonormalized()
		var at := model.global_position
		var y := at.y
		var l: Vector3 = at + b * Vector3(-0.12 + pose[Person.LFX], 0, -pose[Person.LFZ]) * size
		var r: Vector3 = at + b * Vector3(0.12 + pose[Person.RFX], 0, -pose[Person.RFZ]) * size
		body.foot_ground = Vector2(clampf(main.ground_y(l) - y, -0.25, 0.25), clampf(main.ground_y(r) - y, -0.25, 0.25)) / size
	else:
		body.foot_ground = Vector2.ZERO
	body.apply(pose)
	after_pose()


func after_pose() -> void:
	pass


func pose_state(p: PackedFloat32Array, delta: float) -> void:
	if state in WALKING:
		var v := model.global_basis.orthonormalized().inverse() * Vector3(v_was.x, 0, v_was.z).lerp(Vector3(velocity.x, 0, velocity.z), frac) / size
		gait.stand(p, 1.0 - gait.weight, delta)
		gait.travel(p, Vector2(v.x, -v.z), delta, 0.35)


const WALKING := ["idle", "wander", "chase", "circle"]


## The dead walk like people who are badly hurt: dragging a leg, stiff and aching, or limping.
func walk_style() -> Dictionary:
	var s: String = ["drag", "limp", "hurt"].pick_random()
	return {"slow": s, "mid": "jog", "fast": "run", "lean": 0.7, "still": 2.2}


## state_time at the moment being drawn.
func seen_time() -> float:
	return maxf(0.0, state_time - (1.0 - frac) / Engine.physics_ticks_per_second)


func _keys(p: PackedFloat32Array) -> PackedFloat32Array:
	match state:
		"attack":
			if not att.has("clip"):
				return Person.sample(att.keys, p, seen_time() * tempo())
			var r: float = att.rate
			var o := Motion.action(att.clip, p, seen_time() * tempo() * r, (float(att.end) - 0.45) * r, (float(att.end) + 0.10) * r)
			o[Person.TWO] = p[Person.TWO]
			o[Person.JAW] = p[Person.JAW]
			if p[Person.TWO] < 0.5:        # the dead do it hunched and slack
				o[Person.SP] += 0.20
				o[Person.HP] -= 0.12
				o[Person.SR] += 0.06
				o[Person.GR] = 0.45
				o[Person.GL] = 0.45
				o[Person.BX] = 0.0
				o[Person.BY] = 0.0
				o[Person.BZ] = 0.0
			return o
		"hurt": return Person.sample(M.HURT, p, seen_time())
		"broken": return Person.sample(M.BROKEN, p, minf(seen_time(), 1.6) if seen_time() < 1.6 else 1.1 + absf(fposmod(seen_time(), 1.0) - 0.5))
		"held": return Person.sample(M.BROKEN, p, 1.1)
		"rise": return Person.sample(M.RISE, p, seen_time())
		"sleep": return Person.sample(M.RISE, p, 0.0)
		"dying": return Person.sample(M.FALL_BACK if fell_back else M.DEATH, p, seen_time())
	return p
