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
	if OS.has_environment("WREN_QUALITY"):
		quality = int(OS.get_environment("WREN_QUALITY"))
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
	e.sdfgi_enabled = advanced and quality >= 2
	e.sdfgi_cascades = 6 if quality == 3 else 4
	e.ssao_enabled = advanced and quality >= 1
	e.ssil_enabled = advanced and quality >= 2
	e.ssr_enabled = advanced and quality >= 2
	e.volumetric_fog_enabled = advanced and quality >= 1
	e.fog_enabled = not e.volumetric_fog_enabled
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
	if advanced:
		RenderingServer.gi_set_use_half_resolution(quality < 3)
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
