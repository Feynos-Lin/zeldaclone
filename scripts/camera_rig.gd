extends Node3D
## Over-the-shoulder camera: free look with the mouse or right stick, framing that keeps
## both fighters in view when locked on, wall collision, and shake.

const B = preload("res://scripts/build.gd")

var main
var player
var cam: Camera3D
var yaw := 0.0
var pitch := -0.18
var distance := 3.5
var focus := Vector3.ZERO
var recentering := false
var recenter_yaw := 0.0
var shake_time := 0.0
var shake_amt := 0.0
var zoom := 0.0
var manual := 0.0
var cur_dist := 3.5
var mouse := Vector2.ZERO
var flick := 0.0
var flick_wait := 0.0
var lock_k := 0.0
var sens := 1.0


func _ready() -> void:
	process_priority = 10
	cam = Camera3D.new()
	cam.fov = 58.0
	cam.near = 0.06
	cam.far = 260.0
	add_child(cam)
	cam.current = true


func snap() -> void:
	focus = player.global_position + Vector3(0, 1.5, 0)
	cur_dist = 1.0


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


func recenter(dir: Vector3) -> void:
	recenter_yaw = B.yaw_of(dir)
	recentering = true


func shake(a: float) -> void:
	shake_time = 0.28
	shake_amt = maxf(shake_amt, a)


## Pushes in for a finishing blow.
func punch(t: float) -> void:
	zoom = t


func _input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		mouse += e.relative


## -1 or 1 when the look stick or mouse is flicked sideways while locked on.
func take_flick() -> float:
	var f := flick
	flick = 0.0
	return f


## Runs for every drawn frame, after the hero has been put where this frame shows him.
func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	var locked: bool = player.has_target()
	flick_wait -= delta
	var turn := Input.get_axis("cam_left", "cam_right")
	var tilt := Input.get_axis("cam_up", "cam_down")
	var touch = main.touch
	var drag := mouse * 0.0024 * sens
	mouse = Vector2.ZERO
	if touch != null and touch.cam_drag != Vector2.ZERO:
		drag += touch.cam_drag * 0.012
		touch.cam_drag = Vector2.ZERO
	if locked:
		if flick_wait <= 0.0 and (absf(turn) > 0.75 or absf(drag.x) > 0.11):
			flick = signf(turn if absf(turn) > 0.75 else drag.x)
			flick_wait = 0.45
	elif absf(turn) > 0.05 or absf(tilt) > 0.05 or drag != Vector2.ZERO:
		yaw -= turn * absf(turn) * 2.9 * delta + drag.x
		pitch = clampf(pitch - tilt * absf(tilt) * 1.9 * delta - drag.y, -1.15, 0.55)
		manual = 1.6
		recentering = false
	manual = maxf(manual - delta, 0.0)
	lock_k = move_toward(lock_k, 1.0 if locked else 0.0, delta * 3.0)

	if locked:
		var to: Vector3 = player.target.global_position - player.model.global_position
		var flat := Vector2(to.x, to.z).length()
		if flat > 0.3:
			yaw = lerp_angle(yaw, B.yaw_of(Vector3(to.x, 0, to.z)), minf(1.0, 6.5 * delta))
		pitch = lerpf(pitch, clampf(-0.20 - 0.10 / maxf(flat * 0.4, 0.5) + float(player.target.size - 1.0) * 0.25, -0.5, 0.2), minf(1.0, 4.0 * delta))
	elif recentering:
		yaw = lerp_angle(yaw, recenter_yaw, minf(1.0, 10.0 * delta))
		pitch = lerpf(pitch, -0.18, minf(1.0, 6.0 * delta))
		if absf(angle_difference(yaw, recenter_yaw)) < 0.02:
			recentering = false
	elif manual <= 0.0 and player.state == "move" and main.controls.last_device != "keyboard":
		var v := Vector3(player.velocity.x, 0, player.velocity.z)
		if v.length() > 1.0 and absf(angle_difference(yaw, B.yaw_of(v))) < 1.9:
			yaw = lerp_angle(yaw, B.yaw_of(v), 0.8 * delta)

	zoom = maxf(zoom - delta, 0.0)
	var want: Vector3 = player.model.global_position + Vector3(0, 1.46, 0)
	var held := 1.0 - exp(-7.0 * delta)
	focus = Vector3(lerpf(focus.x, want.x, held), lerpf(focus.y, want.y, 1.0 - exp(-9.0 * delta)), lerpf(focus.z, want.z, held))
	var close := smoothstep(0.0, 0.4, zoom)
	var big: float = (float(player.target.size) - 1.0) if locked else 0.0
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var side := lerpf(0.42, 0.62, lock_k) * (1.0 - 0.3 * close)
	var dist := lerpf(3.55, 4.0 + big * 3.0, lock_k) - 1.1 * close - (0.9 if player.state == "aim" else 0.0)
	if main.interiors != null and main.interiors.inside >= 0:
		dist = minf(dist, 2.7)
	var pivot := focus + b.x * side + Vector3(0, 0.10 + big * 0.3, 0)
	var space := get_world_3d().direct_space_state
	var side_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(focus, pivot, 1))
	if not side_hit.is_empty():
		pivot = focus.lerp(side_hit.position, 0.7)
	var desired := pivot + b.z * dist
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pivot, desired + b.z * 0.25, 1))
	var allowed := dist
	if not hit.is_empty():
		allowed = maxf(pivot.distance_to(hit.position) - 0.25, 0.35)
	cur_dist = allowed if allowed < cur_dist else lerpf(cur_dist, allowed, minf(1.0, 5.0 * delta))
	var pos := pivot + b.z * cur_dist
	pos.y = maxf(pos.y, main.ground_y(pos) + 0.22)
	var off := Vector3.ZERO
	if shake_time > 0.0:
		shake_time -= delta
		var f := shake_amt * clampf(shake_time / 0.28, 0.0, 1.0)
		off = (b.x * randf_range(-1, 1) + b.y * randf_range(-1, 1)) * f * 0.35
		if shake_time <= 0.0:
			shake_amt = 0.0
	cam.global_position = pos + off
	cam.global_basis = b
	cam.fov = lerpf(58.0, 50.0, close) + (3.5 if player.sprinting else 0.0)
