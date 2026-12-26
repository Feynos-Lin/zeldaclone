extends Node3D
## A lit bomb: held over the hero's head, thrown, bouncing and rolling, then a
## blast that hurts every zombie nearby (and the hero, if he's too close).

const B = preload("res://scripts/build.gd")
const MESH_PATH := "res://assets/items/bomb_mesh.res"
const FUSE := 3.4
const BLAST_R := 3.4

var main
var held := true
var vel := Vector3.ZERO
var fuse := FUSE
var radius := 0.16
var fuse_tip := Vector3(0.1, 0.3, 0.0)
var mat: ShaderMaterial
var spark: MeshInstance3D
var on_ground := false


func _ready() -> void:
	var mesh: ArrayMesh = load(MESH_PATH)
	var rig: Dictionary = mesh.get_meta("rig", {})
	radius = rig.get("radius", 0.16)
	var ft: Array = rig.get("fuse_tip", [0.1, 0.3, 0.0])
	fuse_tip = Vector3(ft[0], ft[1], ft[2])
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mat = B.item_mat(mesh)
	mi.material_override = mat
	add_child(mi)
	spark = B.mesh(self, B.sphere(0.035, 6, 3), fuse_tip, B.glow(Color(1.0, 0.75, 0.3)))
	spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func throw(v: Vector3) -> void:
	held = false
	vel = v


func _physics_process(delta: float) -> void:
	fuse -= delta
	# fizzing spark, and the bomb flashes faster as the fuse burns down
	var rate := lerpf(4.0, 22.0, 1.0 - clampf(fuse / FUSE, 0.0, 1.0))
	spark.scale = Vector3.ONE * randf_range(0.6, 1.4)
	mat.set_shader_parameter("glow", 0.6 * maxf(0.0, sin(Time.get_ticks_msec() * 0.001 * rate)) if fuse < FUSE * 0.6 else 0.0)
	if fuse <= 0.0:
		explode()
		return
	if held:
		return
	vel.y -= 20.0 * delta
	var from := global_position
	var to := from + vel * delta
	var q := PhysicsRayQueryParameters3D.create(from, to + vel.normalized() * radius, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var n: Vector3 = hit.normal
		vel = vel.bounce(n) * 0.4
		if n.y > 0.6:
			vel.x *= 0.7
			vel.z *= 0.7
			if absf(vel.y) < 1.0:
				vel.y = 0.0
				on_ground = true
		to = hit.position + n * radius
	var gy: float = main.ground_y(to)
	if to.y < gy + radius:
		to.y = gy + radius
		if vel.y < 0.0:
			vel.y = -vel.y * 0.35 if vel.y < -1.5 else 0.0
		vel.x *= 0.92
		vel.z *= 0.92
	global_position = to
	if Vector2(vel.x, vel.z).length() > 0.05:
		rotate(Vector3(vel.z, 0, -vel.x).normalized(), Vector2(vel.x, vel.z).length() * delta / radius)


func explode() -> void:
	var p := global_position
	main.sfx.play_at("boom", p)
	var pl = main.player
	var dist_pl: float = pl.global_position.distance_to(p)
	main.cam_rig.shake(clampf(0.6 - dist_pl * 0.04, 0.12, 0.6))
	main.controls.rumble(0.8, 1.0, 0.35 if dist_pl < 8.0 else 0.15)
	for z in get_tree().get_nodes_in_group("zombies"):
		if not z.is_alive():
			continue
		var to: Vector3 = z.global_position - p
		if absf(to.y) > 4.0:
			continue
		to.y = 0
		if to.length() < BLAST_R:
			z.take_hit(lerpf(75.0, 38.0, to.length() / BLAST_R), to.normalized() if to.length() > 0.05 else Vector3.FORWARD, 55.0)
	if dist_pl < BLAST_R * 0.75 and pl.is_alive():
		var d: Vector3 = pl.global_position - p
		d.y = 0
		pl.take_damage(38.0, d if d.length() > 0.05 else Vector3.BACK, 40.0)
	if held and pl.held_bomb == self:
		pl.held_bomb = null
	_fireball(p)
	queue_free()


func _fireball(p: Vector3) -> void:
	main.dust(p, 2.2)
	main.spark(p + Vector3(0, 0.3, 0), true)
	var f: Node3D = main.fx.fire(2.6)
	main.fx.add_child(f)
	f.global_position = p + Vector3(0, 0.2, 0)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.28)
	light.light_energy = 22.0
	light.omni_range = 13.0
	f.add_child(light)
	light.position.y = 0.8
	var tw := f.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.45)
	tw.tween_callback(func():
		for c in f.get_children():
			if c is CPUParticles3D:
				c.emitting = false)
	tw.tween_interval(1.8)
	tw.tween_callback(f.queue_free)
