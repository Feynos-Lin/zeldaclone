extends "res://scripts/foe.gd"
## The Bellwarden: once the keeper of Wrenmoor's bell, now a giant in rusted plate who
## swings what's left of it. Phase two starts at half health: faster, longer chains,
## and the bell burns.

var bell: Node3D
var bell_mat: StandardMaterial3D
var bell_light: OmniLight3D
var phase2 := false
var awake := false
var ring: MeshInstance3D
var ring_t := -1.0
var ring_hit := false
var struck_ground := false
var arena := Vector3.ZERO
var arena_r := 16.0
var last := ""


func setup_kind() -> void:
	max_hp = 1150.0
	max_posture = 210.0
	power = 1.0
	ash = 900
	walk_speed = 1.35
	chase_speed = 2.3
	turn_rate = 2.4
	attacks = M.W_ATTACKS
	stance = M.W_STANCE
	state = "asleep"
	build_bell()


func body_detail() -> int:
	return Person.detail


func build_bell() -> void:
	bell = Node3D.new()
	add_child(bell)
	B.build_bell_maul(bell)
	bell_mat = bell.get_meta("bronze")
	bell_light = OmniLight3D.new()
	bell_light.light_color = Color(1.0, 0.5, 0.18)
	bell_light.omni_range = 7.0
	bell_light.light_energy = 0.0
	bell_light.position = Vector3(0, 0, -1.45)
	bell.add_child(bell_light)
	ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.93
	tm.outer_radius = 1.0
	tm.rings = 72
	tm.ring_segments = 8
	ring.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rm.albedo_color = Color(1.0, 0.55, 0.2, 0.7)
	ring.material_override = rm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.top_level = true
	ring.visible = false
	add_child(ring)


func _ward(_d: float) -> void:
	var o := global_position - arena
	o.y = 0
	if o.length() > arena_r - 1.2:
		var n := o.normalized()
		var v := velocity.dot(n)
		if v > 0.0:
			velocity -= n * v


func wake() -> void:
	awake = true
	enter("waking", 0.1)
	main.sfx.play("toll")
	main.music.boss(true)


func reset() -> void:
	hp = max_hp
	posture = 0.0
	phase2 = false
	awake = false
	ring_t = -1.0
	ring.visible = false
	position = home
	velocity = Vector3.ZERO
	enter("asleep", 0.01)


func tempo() -> float:
	return 1.18 if phase2 else 1.0


func think(p, to: Vector3, d: float, ok: bool, delta: float) -> void:
	_ring(p, delta)
	match state:
		"asleep":
			still(delta)
			return
		"waking":
			still(delta)
			turn_to(to / maxf(d, 0.01), 1.0, delta)
			if state_time > 4.0:
				att_cd = 0.4
				enter("chase", 0.3)
			return
		"change":
			still(delta)
			if state_time > 2.6:
				att_cd = 0.2
				enter("chase", 0.3)
			return
		"chase":
			if not p.is_alive():
				still(delta)
				return
			if att_cd <= 0.0 and pick_attack(p, d):
				return
			if d > 3.6:
				go(to / maxf(d, 0.01), chase_speed * (1.25 if phase2 else 1.0), delta, turn_rate)
			else:
				circle_dir = 1.0 if randf() < 0.5 else -1.0
				circle_for = randf_range(0.4, 1.2)
				enter("circle", 0.25)
			return
	super.think(p, to, d, p.is_alive(), delta)


func pick_attack(_p, d: float) -> bool:
	var opts := []
	for n in attacks:
		var a: Dictionary = attacks[n]
		if a.get("combo", false) or d > float(a.range) or d < float(a.get("min", 0.0)):
			continue
		if n == "toll" and (last == "toll" or hp > max_hp * 0.8):
			continue
		opts.append(n)
		if n != last:
			opts.append(n)
	if opts.is_empty():
		return false
	last = opts.pick_random()
	struck_ground = false
	start_attack(last)
	return true


func extra_attack(tm: float, _delta: float) -> void:
	if att.has("shock") and not struck_ground and tm >= float(att.shock):
		struck_ground = true
		impact(1.0)
	if att.has("ring") and not struck_ground and tm >= float(att.ring):
		struck_ground = true
		impact(1.4)
		main.sfx.play("toll", 1.1)
		ring_t = 0.0
		ring_hit = false


func impact(f: float) -> void:
	var g := bell.global_transform * Vector3(0, 0, -1.5)
	g.y = main.ground_y(g)
	main.dust(g, 1.6 * f)
	main.sfx.play_at("boom", g, 0.7)
	main.cam_rig.shake(0.35 * f)
	main.controls.rumble(0.6, 1.0, 0.3)


func done_attacking() -> void:
	if att.has("next") and (phase2 or randf() < 0.55):
		start_attack(att.next)
		return
	if phase2 and att_name == "back" and randf() < 0.5:
		struck_ground = false
		start_attack("smash")
		return
	att_cd = randf_range(0.5, 1.5) if phase2 else randf_range(1.1, 2.3)
	enter("chase", 0.3)


func _ring(p, delta: float) -> void:
	if ring_t < 0.0:
		return
	ring_t += delta
	var r := 1.0 + ring_t * 9.5
	ring.visible = true
	ring.global_position = Vector3(global_position.x, global_position.y + 0.35, global_position.z)
	ring.scale = Vector3(r, 1.0, r)
	(ring.material_override as StandardMaterial3D).albedo_color.a = clampf(1.2 - ring_t * 0.75, 0.0, 0.8)
	var to: Vector3 = p.global_position - global_position
	to.y = 0
	if not ring_hit and absf(to.length() - r) < 0.55 and p.global_position.y - global_position.y < 0.45:
		var res: String = p.take_damage(34.0, to, 60.0)
		if res != "miss":
			ring_hit = true
	if ring_t > 1.7:
		ring_t = -1.0
		ring.visible = false


func flinches(stagger: float) -> bool:
	return false


func recoil(_to: Vector3) -> void:
	att_cd = 0.9
	enter("hurt", 0.06)


func take_hit(dmg: float, dir: Vector3, stagger: float = 14.0) -> String:
	if state == "asleep":
		return "none"
	var r := super.take_hit(dmg, dir, stagger)
	knock = Vector3.ZERO
	if is_alive() and not phase2 and hp < max_hp * 0.5 and state != "broken":
		change()
	return r


func take_finish(dmg: float, dir: Vector3) -> void:
	super.take_finish(minf(dmg, max_hp * 0.16), dir)
	knock = Vector3.ZERO
	if is_alive() and not phase2 and hp < max_hp * 0.5:
		change()


func change() -> void:
	phase2 = true
	posture = 0.0
	enter("change", 0.3)
	main.sfx.play("toll", 0.8)
	bell_mat.emission_enabled = true
	bell_mat.emission = Color(1.0, 0.36, 0.08)
	bell_mat.emission_energy_multiplier = 1.6
	bell_light.light_energy = 3.0


func die(dir: Vector3) -> void:
	super.die(dir)
	bell_light.light_energy = 0.0
	ring.visible = false
	main.on_boss_killed()


func _keys(p: PackedFloat32Array) -> PackedFloat32Array:
	match state:
		"asleep": return Person.sample(M.W_WAKE, p, 0.0)
		"waking": return Person.sample(M.W_WAKE, p, seen_time())
		"change": return Person.sample([[0.0, {}], [0.7, {"sp": 0.55, "py": -0.24, "hp": 0.4}], [1.3, {"sp": -0.30, "hp": -0.45, "py": -0.03, "ry": 0.10, "rz": 0.20, "by": 0.95, "bx": 0.2, "bz": 0.2, "jaw": 0.5}], [2.0, {"sp": -0.34}], [2.6, M.W_BACK]], p, seen_time())
		"broken": return Person.sample([[0.0, {}], [0.3, {"sp": -0.2, "py": -0.12}], [0.8, {"py": -0.43, "sp": 0.55, "hp": 0.5, "lfz": 0.26, "rfz": -0.42, "rfp": 1.1, "rx": -0.12, "ry": -0.20, "rz": 0.34, "bx": 0.0, "by": -1.0, "bz": 0.05}], [3.0, {"sp": 0.6}]], p, seen_time())
		"held": return Person.sample([[0.0, {"py": -0.43, "sp": 0.55, "hp": 0.5, "lfz": 0.26, "rfz": -0.42, "rfp": 1.1, "rx": -0.12, "ry": -0.20, "rz": 0.34, "bx": 0.0, "by": -1.0, "bz": 0.05}]], p, 0.0)
	return super._keys(p)


func after_pose() -> void:
	bell.global_transform = body.grip_xform("R")


func walk_style() -> Dictionary:      # heavy, upright, sure of himself
	return {"slow": "stern", "mid": "stern", "fast": "stern", "lean": 0.8, "still": 1.2}
