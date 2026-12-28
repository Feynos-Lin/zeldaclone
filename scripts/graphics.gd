extends Node
## Display and graphics settings, applied live and remembered per device.
##
## Resolution: on desktop, standard resolutions up to 1440p in 16:9, 16:10, 4:3, 5:4 and
## 21:9, windowed or fullscreen; an aspect that doesn't match the monitor gets black bars.
## On Android the screen is fixed, so the setting picks the 3D render height.
##
## Quality: Low (sun shadows, light models), Medium (ambient occlusion, soft fog shafts),
## High (full-detail people, bounced light, reflections), Ultra (sharper bounced light and
## shadows, denser grass, further trees).
## Ray tracing (cards that support it): bounced light and sky shadow from real rays, instead of the approximations
## High and Ultra use (scripts/rays.gd).
## HDR: real highlights on an HDR screen. On Linux that needs the game to run under Wayland, so switching it on there
## writes user://override.cfg and takes a restart.
## Upscaling: renders fewer pixels and reconstructs the rest (FSR 2).

const SAVE_PATH := "user://settings.cfg"
const QUALITY_NAMES := ["Low", "Medium", "High", "Ultra"]
const UPSCALE_NAMES := ["Off", "Quality", "Balanced", "Performance"]
const UPSCALE := [1.0, 0.67, 0.59, 0.5]
const BASE_H := 240   # UI layout height; the HUD is drawn in this space and scaled up crisply

const DESKTOP_RES := [
	[0, 0, "Native"],
	[1280, 720, "16:9"], [1600, 900, "16:9"], [1920, 1080, "16:9"], [2560, 1440, "16:9"],
	[1280, 800, "16:10"], [1440, 900, "16:10"], [1680, 1050, "16:10"], [1920, 1200, "16:10"],
	[1024, 768, "4:3"], [1280, 960, "4:3"], [1600, 1200, "4:3"], [1920, 1440, "4:3"],
	[1280, 1024, "5:4"],
	[2560, 1080, "21:9"], [3440, 1440, "21:9"],
]
const MOBILE_RES := [[0, 0, "Native"], [0, 480, "480p"], [0, 720, "720p"], [0, 1080, "1080p"], [0, 1440, "1440p"]]

var main
var quality := 2
var upscale := 0
var res_index := 0
var fullscreen := false
var mobile := false
var advanced := true      # Forward+; false on phones and old graphics drivers
var show_fps := false
var rays := 0             # 0 off, 1 on, 2 more rays
var ray_fx = null         # scripts/rays.gd
var can_rays := false
var blank: Texture2D
var hdr := false
var hdr_level := 1
var skip := {}            # effects held off while the speed test times the rest
var testing := false
var report: Array = []

const RAY_NAMES := ["Off", "On", "High"]
const HDR_LEVELS := [["Dim", 140.0], ["Normal", 203.0], ["Bright", 280.0], ["Very bright", 380.0]]     # how bright plain white is, in nits
const OVERRIDE := "user://override.cfg"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mobile = OS.has_feature("android") or OS.has_feature("mobile") or OS.has_environment("WREN_LIGHT")
	advanced = RenderingServer.get_current_rendering_method() == "forward_plus"
	quality = 0 if mobile else (2 if advanced else 1)
	res_index = 2 if mobile else 0
	fullscreen = mobile
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK and int(cfg.get_value("graphics", "version", 1)) >= 2:
		quality = clampi(int(cfg.get_value("graphics", "quality", quality)), 0, 3)
		upscale = clampi(int(cfg.get_value("graphics", "upscale", 0)), 0, 3)
		res_index = clampi(int(cfg.get_value("graphics", "resolution", res_index)), 0, res_list().size() - 1)
		fullscreen = bool(cfg.get_value("graphics", "fullscreen", fullscreen))
		show_fps = bool(cfg.get_value("graphics", "fps", false))
		rays = clampi(int(cfg.get_value("graphics", "rays", 0)), 0, 2)
		hdr = bool(cfg.get_value("graphics", "hdr", false))
		hdr_level = clampi(int(cfg.get_value("graphics", "hdr_level", 1)), 0, 3)
	can_rays = advanced and not mobile and load("res://scripts/rays.gd").supported()
	if OS.has_environment("WREN_RAYS"):
		rays = int(OS.get_environment("WREN_RAYS"))
	if OS.has_environment("WREN_QUALITY"):
		quality = int(OS.get_environment("WREN_QUALITY"))
	if advanced:
		var im := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
		im.fill(Color(0, 0, 0, 1))
		blank = ImageTexture.create_from_image(im)
		RenderingServer.global_shader_parameter_set("rays_light", blank)
	get_viewport().size_changed.connect(_on_size_changed)


func res_list() -> Array:
	return MOBILE_RES if mobile else DESKTOP_RES


func quality_name() -> String:
	return QUALITY_NAMES[quality]


func upscale_name() -> String:
	return UPSCALE_NAMES[upscale]


func resolution_name() -> String:
	var r: Array = res_list()[res_index]
	if mobile or r[0] == 0:
		return r[2]
	return "%d x %d (%s)" % [r[0], r[1], r[2]]


func display_name() -> String:
	return "Fullscreen" if fullscreen else "Windowed"


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("graphics", "version", 2)
	cfg.set_value("graphics", "quality", quality)
	cfg.set_value("graphics", "upscale", upscale)
	cfg.set_value("graphics", "resolution", res_index)
	cfg.set_value("graphics", "fullscreen", fullscreen)
	cfg.set_value("graphics", "fps", show_fps)
	cfg.set_value("graphics", "rays", rays)
	cfg.set_value("graphics", "hdr", hdr)
	cfg.set_value("graphics", "hdr_level", hdr_level)
	cfg.save(SAVE_PATH)


func cycle_quality(dir: int = 1) -> void:
	var top := 2 if mobile else 4
	quality = posmod(quality + dir, top)
	save()
	apply()


func cycle_upscale(dir: int = 1) -> void:
	upscale = posmod(upscale + dir, 4)
	save()
	apply()


func rays_name() -> String:
	if ray_fx != null and ray_fx.failed != "":
		return "Not working on this driver"
	return RAY_NAMES[rays]


func cycle_rays(dir: int = 1) -> void:
	rays = posmod(rays + dir, 3)
	save()
	apply()


## Hands this moment's light to the ray tracer.
func feed_rays(amb: Color, under: bool) -> void:
	if ray_fx == null or not ray_fx.enabled:
		return
	ray_fx.people = get_tree().get_nodes_in_group("bodies")
	ray_fx.rays = 1 if rays < 2 else 3
	ray_fx.feed(main.lanterns, main.sun, amb, under, main.cam_rig.cam.global_position)


## The engine's simple material can't take ray-traced light, so solid things that use it get a stand-in that can.
func _refit(n: Node) -> void:
	var made := {}
	var fit := func(m: Material) -> Material:
		if not (m is StandardMaterial3D) or m.transparency != 0 or m.emission_enabled or m.shading_mode == 0 or m.cull_mode != 0 or m.uv1_triplanar:
			return null
		if not made.has(m):
			var q := ShaderMaterial.new()
			q.shader = load("res://shaders/plain.gdshader")
			for k in [["col", m.albedo_color], ["alb", m.albedo_texture], ["rough", m.roughness], ["rough_t", m.roughness_texture], ["metal", m.metallic], ["spec", m.metallic_specular], ["painted", m.vertex_color_use_as_albedo], ["uv_s", m.uv1_scale]]:
				if k[1] != null:
					q.set_shader_parameter(k[0], k[1])
			if m.normal_enabled and m.normal_texture:
				q.set_shader_parameter("nrm", m.normal_texture)
				q.set_shader_parameter("bump", m.normal_scale)
			var ch := Vector4.ZERO
			if m.roughness_texture_channel < 4:
				ch[m.roughness_texture_channel] = 1.0
			else:
				ch = Vector4(0.33, 0.33, 0.33, 0.0)
			q.set_shader_parameter("rough_ch", ch)
			made[m] = q
		return made[m]
	for i: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if i.mesh == null:
			continue
		if i.material_override:
			var q = fit.call(i.material_override)
			if q:
				i.material_override = q
			continue
		for s in i.mesh.get_surface_count():
			var q = fit.call(i.get_active_material(s))
			if q:
				i.set_surface_override_material(s, q)


func _exit_tree() -> void:
	if ray_fx != null:
		RenderingServer.global_shader_parameter_set("rays_on", 0.0)
		RenderingServer.global_shader_parameter_set("rays_light", blank)
		if is_instance_valid(main) and main.world_env:
			main.world_env.compositor = null
		if ray_fx.out:
			ray_fx.out.texture_rd_rid = RID()
		RenderingServer.call_on_render_thread(ray_fx.release)
		ray_fx = null


func _set_rays(on: bool) -> bool:
	if on and ray_fx == null and main.world_builder != null and main.ready_to_play:
		ray_fx = load("res://scripts/rays.gd").new()
		ray_fx.main = main
		ray_fx.gather(main, main.world_builder.ray_trees)
		_refit(main)
		var c := Compositor.new()
		c.compositor_effects = [ray_fx] as Array[CompositorEffect]
		main.world_env.compositor = c
	on = on and ray_fx != null and ray_fx.failed == ""
	if ray_fx != null:
		ray_fx.enabled = on
	RenderingServer.global_shader_parameter_set("rays_on", 1.0 if on and ray_fx.ready else 0.0)
	return on


# ------------------------------------------------------------------ HDR

## "" when HDR can simply be switched; otherwise what stands in the way.
func hdr_block() -> String:
	if mobile or not RenderingServer.get_rendering_device():
		return "not available"
	if DisplayServer.has_feature(DisplayServer.FEATURE_HDR_OUTPUT) and DisplayServer.window_is_hdr_output_supported():
		return ""
	if DisplayServer.get_name() == "X11" and OS.get_environment("WAYLAND_DISPLAY") != "":
		return "restart"
	return "screen is not in HDR mode"


func hdr_name() -> String:
	var b := hdr_block()
	if b == "":
		return "On" if hdr else "Off"
	if b == "restart":
		return "On after a restart" if hdr else "Off"
	return "Off (%s)" % b


func toggle_hdr() -> String:
	var b := hdr_block()
	if b != "" and b != "restart" and not hdr:
		return "Switch HDR on in your system's display settings first, then come back here."
	hdr = not hdr
	save()
	if OS.get_name() == "Linux":
		var f := ConfigFile.new()
		f.load(OVERRIDE)
		f.set_value("display", "display_server/driver.linuxbsd", "wayland" if hdr else "x11")
		f.save(OVERRIDE)
	apply_hdr()
	return "Quit and start the game again to see it in HDR." if b == "restart" and hdr else ""


func cycle_hdr_level(dir: int = 1) -> void:
	hdr_level = posmod(hdr_level + dir, HDR_LEVELS.size())
	save()
	apply_hdr()


func apply_hdr() -> void:
	var on := hdr and hdr_block() == ""
	get_viewport().use_hdr_2d = on
	if DisplayServer.has_feature(DisplayServer.FEATURE_HDR_OUTPUT):
		get_window().hdr_output_requested = on
		if on:
			DisplayServer.window_set_hdr_output_reference_luminance(HDR_LEVELS[hdr_level][1])


# ------------------------------------------------------------------ speed test

## Times the picture as it is, then again with one thing at a time left out. What each saves is what it costs.
func speed_test() -> void:
	if testing:
		return
	testing = true
	report = ["Testing..."]
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var sync := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var full: Array = await _time(vp)
	var out: Array = []
	var size := Vector2i(get_viewport().scaling_3d_scale * Vector2(DisplayServer.window_get_size()))
	out.append("%s, %d x %d drawn" % [quality_name(), size.x, size.y] + (", rays " + rays_name().to_lower() if can_rays else ""))
	out.append(RenderingServer.get_video_adapter_name().left(44))
	out.append("Whole frame %.1f ms (%d fps)   graphics card %.1f   processor %.1f" % [full[0], roundi(1000.0 / maxf(full[0], 0.01)), full[1], full[2]])
	out.append("%.1f million triangles, %d draw calls" % [Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	var parts := [["Ray tracing", "rays", rays > 0 and can_rays], ["Bounced light", "sdfgi", main.env.sdfgi_enabled], ["Corner shading", "ssao", main.env.ssao_enabled], ["Close bounced light", "ssil", main.env.ssil_enabled], ["Reflections", "ssr", main.env.ssr_enabled], ["Fog", "fog", main.env.volumetric_fog_enabled], ["Sun and shadows", "sun", main.sun.visible], ["Grass", "grass", true], ["Trees", "trees", true], ["Lamps", "lamps", true], ["People", "people", true]]
	for q in parts:
		if not q[2]:
			continue
		report = ["Testing...  " + q[0]]
		skip = {q[1]: true}
		apply()
		_hide(q[1], false)
		var r: Array = await _time(vp)
		out.append("%s  %.2f ms" % [q[0], maxf(full[1] - r[1], 0.0)])
		_hide(q[1], true)
	skip = {}
	apply()
	DisplayServer.window_set_vsync_mode(sync)
	RenderingServer.viewport_set_measure_render_time(vp, false)
	report = out
	var f := FileAccess.open("user://speedtest.txt", FileAccess.WRITE)
	if f:
		f.store_string("\n".join(out) + "\n")
	testing = false


func _hide(what: String, show: bool) -> void:
	var w = main.world_builder
	var l: Array = {"grass": w.detail_nodes + w.lush + w.turf_nodes, "trees": w.near_nodes + w.far_nodes + w.shade_nodes, "lamps": main.lanterns, "people": get_tree().get_nodes_in_group("bodies").map(func(b): return [b]), "sun": [[main.sun]]}.get(what, [])
	for n in l:
		n[0].visible = show


func _time(vp: RID) -> Array:
	for i in (20 if not OS.has_environment("WREN_SHOT") else 7):
		await get_tree().process_frame
	var a := 0.0
	var g := 0.0
	var c := 0.0
	var n := 45 if not OS.has_environment("WREN_SHOT") else 6
	var t := Time.get_ticks_usec()
	for i in n:
		await get_tree().process_frame
		g += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		c += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu() + Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	a = (Time.get_ticks_usec() - t) / 1000.0
	return [a / n, g / n, c / n]


func cycle_resolution(dir: int = 1) -> void:
	res_index = posmod(res_index + dir, res_list().size())
	save()
	apply_display()


func toggle_fps() -> void:
	show_fps = not show_fps
	save()


func toggle_fullscreen() -> void:
	if mobile:
		return
	fullscreen = not fullscreen
	save()
	apply_display()


## Window mode, window size and aspect handling, then the 3D render scale.
func apply_display() -> void:
	var win := get_window()
	var r: Array = res_list()[res_index]
	var want := Vector2i(int(r[0]), int(r[1]))
	if not mobile and DisplayServer.get_name() != "headless" and not OS.has_environment("WREN_SHOT"):
		var screen := DisplayServer.screen_get_size()
		if fullscreen:
			if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		else:
			if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			if want.x > 0:
				var size := want
				var usable := DisplayServer.screen_get_usable_rect().size
				if usable.x > 0 and (size.x > usable.x or size.y > usable.y):
					var k := minf(float(usable.x) / size.x, float(usable.y) / size.y)
					size = Vector2i(int(size.x * k), int(size.y * k))
				DisplayServer.window_set_size(size)
				DisplayServer.window_set_position(DisplayServer.screen_get_position() + (screen - size) / 2)
	if not mobile and fullscreen and want.x > 0:
		win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		win.content_scale_size = Vector2i(int(round(BASE_H * float(want.x) / float(want.y))), BASE_H)
	else:
		win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		win.content_scale_size = Vector2i(426, BASE_H)
	apply()
	apply_hdr()


func _on_size_changed() -> void:
	apply()


## Effects and the 3D render scale (safe to call any time).
func apply() -> void:
	var vp := get_viewport()
	var win_size := Vector2(DisplayServer.window_get_size())
	var shown_h := win_size.y
	var win := get_window()
	if win.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_KEEP:
		var aspect := float(win.content_scale_size.x) / float(win.content_scale_size.y)
		shown_h = minf(win_size.y, win_size.x / aspect)
	var r: Array = res_list()[res_index]
	var target_h: float = float(r[1]) if r[1] > 0 else shown_h
	var scale := clampf(target_h / maxf(shown_h, 1.0), 0.25, 2.0 if not mobile else 1.0)
	var up := upscale > 0 and advanced
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if up else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = minf(scale * float(UPSCALE[upscale] if up else 1.0), 1.0 if up else 2.0)
	vp.use_taa = advanced and not up and quality >= 1
	vp.msaa_3d = Viewport.MSAA_2X if not advanced and quality >= 1 else Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if not advanced and quality == 0 else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.mesh_lod_threshold = [5.0, 2.0, 1.0, 0.6][quality] if not mobile else [9.0, 5.0, 3.0, 2.0][quality]
	if main == null or main.env == null:
		return
	var e: Environment = main.env
	var s: DirectionalLight3D = main.sun
	var rt := _set_rays(can_rays and rays > 0 and not skip.has("rays"))
	var held := rt or skip.has("rays")
	e.sdfgi_enabled = advanced and quality >= 2 and not held and not skip.has("sdfgi")
	e.sdfgi_cascades = 6 if quality == 3 else 4
	e.ssao_enabled = advanced and quality >= 1 and not held and not skip.has("ssao")
	e.ssil_enabled = advanced and quality >= 3 and not held and not skip.has("ssil")
	e.ssr_enabled = advanced and quality >= 3 and not skip.has("ssr")
	e.volumetric_fog_enabled = advanced and quality >= 1 and not skip.has("fog")
	e.fog_enabled = not e.volumetric_fog_enabled and not skip.has("fog")
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_depth_begin = 12.0
	e.fog_depth_end = 95.0
	e.fog_depth_curve = 1.4
	e.fog_density = 0.85
	e.fog_sky_affect = 0.0
	e.glow_enabled = quality >= 1 or not mobile
	s.directional_shadow_mode = [DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS][quality]
	s.directional_shadow_max_distance = [18.0, 34.0, 55.0, 80.0][quality]
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 8192, 8192][quality] if not mobile else [1024, 2048, 2048, 4096][quality], quality < 3)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][quality])
	for l in main.lanterns:
		l[0].distance_fade_shadow = [6.0, 8.0, 10.0, 16.0][quality]
	if advanced:
		RenderingServer.gi_set_use_half_resolution(quality < 3)
		RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM if quality < 3 else RenderingServer.ENV_SSAO_QUALITY_HIGH, quality < 3, 0.5, 2, 50, 300)
		RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_MEDIUM, true, 0.5, 4, 50, 300)
		RenderingServer.sub_surface_scattering_set_quality([RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_DISABLED, RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_LOW, RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_MEDIUM, RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_HIGH][quality])
	var w = main.world_builder
	if w != null:
		var grass: float = [0.35, 0.6, 0.85, 1.0][quality]
		var reach: float = [14.0, 20.0, 26.0, 34.0][quality]
		for n in w.detail_nodes:
			n[0].multimesh.visible_instance_count = int(ceilf(n[1] * grass))
			n[0].visibility_range_end = reach
		var lush: float = [5.0, 8.0, 11.0, 17.0][quality]
		for n in w.lush:
			n[0].multimesh.visible_instance_count = int(ceilf(n[1] * grass))
			n[0].visibility_range_end = lush
		for n in w.turf_nodes:
			n[0].multimesh.visible_instance_count = int(ceilf(n[1] * grass))
			n[0].visibility_range_begin = lush
			n[0].visibility_range_end = reach
		var near: float = [14.0, 24.0, 34.0, 48.0][quality]
		for n in w.shade_nodes:
			n[0].visibility_range_end = near
		for n in w.near_nodes:
			n[0].visibility_range_end = near
		for n in w.far_nodes:
			n[0].visibility_range_begin = near
			n[0].visibility_range_end = [80.0, 120.0, 160.0, 220.0][quality]
