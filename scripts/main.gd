extends Node3D
## Wrenmoor. Builds the world from code, runs the day, the quests, the dead and the
## Bellwarden, and keeps the save.

const B = preload("res://scripts/build.gd")
const Person = preload("res://scripts/person.gd")
const PlayerScript = preload("res://scripts/player.gd")
const FoeScript = preload("res://scripts/foe.gd")
const NpcScript = preload("res://scripts/npc.gd")
const PickupScript = preload("res://scripts/pickup.gd")
const CameraRigScript = preload("res://scripts/camera_rig.gd")
const HudScript = preload("res://scripts/hud.gd")
const TouchScript = preload("res://scripts/touch_controls.gd")
const SfxScript = preload("res://scripts/sfx.gd")
const MusicScript = preload("res://scripts/music.gd")
const InteriorsScript = preload("res://scripts/interiors.gd")
const VillageScript = preload("res://scripts/village_life.gd")
const WorldScript = preload("res://scripts/world.gd")
const ControlsScript = preload("res://scripts/controls.gd")
const PauseScript = preload("res://scripts/pause_menu.gd")
const GraphicsScript = preload("res://scripts/graphics.gd")
const WaystoneScript = preload("res://scripts/waystone.gd")
const RestScript = preload("res://scripts/rest_menu.gd")
const ArenaScript = preload("res://scripts/arena.gd")
const FxScript = preload("res://scripts/fx.gd")

const HOURS_PER_SEC := 1.0 / 50.0
const TOWN_SPAWN := Vector3(0, 0, 8)
const SAVE := "user://save.cfg"

# [hour, zenith, horizon, sun or moon colour, its strength, sky brightness, fog density]
const SKY_KEYS := [
	[0.0, Color(0.030, 0.050, 0.110), Color(0.085, 0.120, 0.190), Color(0.56, 0.68, 1.0), 1.25, 1.0, 0.012],
	[5.0, Color(0.030, 0.050, 0.110), Color(0.085, 0.120, 0.190), Color(0.56, 0.68, 1.0), 1.25, 1.0, 0.016],
	[6.3, Color(0.10, 0.15, 0.30), Color(0.75, 0.42, 0.28), Color(1.0, 0.62, 0.40), 1.6, 1.0, 0.018],
	[8.0, Color(0.16, 0.31, 0.62), Color(0.72, 0.74, 0.76), Color(1.0, 0.88, 0.74), 4.0, 1.0, 0.010],
	[12.0, Color(0.13, 0.28, 0.64), Color(0.60, 0.72, 0.86), Color(1.0, 0.95, 0.87), 5.0, 1.0, 0.005],
	[16.5, Color(0.17, 0.31, 0.52), Color(0.72, 0.72, 0.70), Color(1.0, 0.87, 0.70), 4.6, 1.0, 0.0065],
	[18.4, Color(0.17, 0.25, 0.38), Color(0.95, 0.62, 0.42), Color(1.0, 0.74, 0.50), 3.6, 1.0, 0.009],
	[19.3, Color(0.055, 0.080, 0.14), Color(0.36, 0.22, 0.18), Color(0.95, 0.52, 0.40), 0.9, 1.0, 0.013],
	[20.3, Color(0.030, 0.050, 0.110), Color(0.085, 0.120, 0.190), Color(0.56, 0.68, 1.0), 1.25, 1.0, 0.012],
	[24.0, Color(0.030, 0.050, 0.110), Color(0.085, 0.120, 0.190), Color(0.56, 0.68, 1.0), 1.25, 1.0, 0.012],
]
# Where the dead wait: [position, kind, asleep in the earth, only after dark]
const LAIRS := [
	[Vector3(-4, 0, 37), "dead1", false, false], [Vector3(-13, 0, 46), "dead3", false, false], [Vector3(-3.5, 0, 50.5), "dead1", true, false],
	[Vector3(-10.5, 0, 58), "dead1", false, false], [Vector3(-3, 0, 63.5), "dead2", false, false], [Vector3(4, 0, 71), "dead3", true, false], [Vector3(2.0, 0, 76.5), "dead1", false, false],
	[Vector3(12.5, 0, 82), "dead1", true, false], [Vector3(20, 0, 92), "dead3", false, false], [Vector3(4.6, 0, 97.5), "dead2", true, false], [Vector3(22, 0, 96), "dead1", true, false], [Vector3(-0.5, 0, 91), "dead1", true, false],
	[Vector3(-7.5, 0, 42), "dead1", true, true], [Vector3(-1, 0, 57), "dead3", true, true], [Vector3(9.5, 0, 86), "dead1", true, true], [Vector3(7, 0, 99), "dead3", true, true]]
const STONES := [["The Village Green", Vector3(-6.4, 0, 9.6), 2.4], ["The Hollow Trail", Vector3(-11.2, 0, 53.0), 1.4], ["The Old Graves", Vector3(14.6, 0, 86.4), -0.9]]

var ward_radius := 27.0
var world_builder
var controls
var pause_menu
var rest_menu
var graphics
var world: Node3D
var player
var cam_rig
var hud
var touch
var sfx
var music
var interiors
var arena
var fx
var ready_to_play := false
var transition_active := false
var doors: Array = []
var quest_state := 0         # Wenna's satchel: 0 not started, 1 looking, 2 found it, 3 returned
var pending_reward := false
var pending_call := Callable()
var quests := {"hens": 0, "archery": 0, "cull": 0, "shards": 0}
var village
var env: Environment
var world_env: WorldEnvironment
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
var lanterns: Array = []      # [light, energy, flicker]
var fires: Array = []
var window_mats: Array = []
var runes: Array = []
var lock_marker: MeshInstance3D
var time_of_day := 17.2
var day := 1
var shards := 0
var ash := 0                  # what the dead leave behind; spent at waystones, dropped when he falls
var lost_ash = null           # the pile waiting where he last fell
var kills := 0
var boss_dead := false
var stones: Array = []
var last_stone := 0
var danger := 0.0             # 0 at peace .. 1 enemies close and awake
var dialog_active := false
var dialog_npc = null
var dialog_lines: Array = []
var dialog_index := 0
var dialog_frame := 0
var dialog_cooldown := 0.0
var game_over_active := false
var game_over_frame := 0
var hitstop_time := 0.0
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = 1987
	var ui := CanvasLayer.new()
	add_child(ui)
	var theme := Theme.new()
	theme.default_font_size = 10
	var cover := ColorRect.new()
	cover.color = Color(0.015, 0.017, 0.015)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(cover)
	var word := Label.new()
	word.text = "WRENMOOR"
	word.add_theme_font_size_override("font_size", 22)
	word.add_theme_color_override("font_color", Color(0.62, 0.58, 0.48))
	word.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	word.grow_horizontal = Control.GROW_DIRECTION_BOTH
	cover.add_child(word)
	for i in 3:
		await get_tree().process_frame

	controls = ControlsScript.new()
	add_child(controls)
	graphics = GraphicsScript.new()
	graphics.main = self
	add_child(graphics)
	Person.detail = 1 if graphics.quality >= 2 and not graphics.mobile else 0
	graphics.apply_display()
	sfx = SfxScript.new()
	add_child(sfx)
	music = MusicScript.new()
	add_child(music)
	world = Node3D.new()
	add_child(world)
	fx = FxScript.new()
	fx.main = self
	add_child(fx)
	build_environment()
	await get_tree().process_frame
	world_builder = WorldScript.new()
	world_builder.build(self)
	await get_tree().process_frame
	spawn_npcs()

	player = PlayerScript.new()
	player.main = self
	player.position = TOWN_SPAWN + Vector3(0, 0, 4)
	world.add_child(player)
	cam_rig = CameraRigScript.new()
	cam_rig.main = self
	cam_rig.player = player
	add_child(cam_rig)
	player.cam_rig = cam_rig
	player.facing = Vector3(0, 0, 1)
	cam_rig.yaw = PI

	lock_marker = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.075, 0.075)
	lock_marker.mesh = q
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lm.no_depth_test = true
	lm.disable_fog = true
	lm.fixed_size = false
	lm.albedo_texture = fx.dot_texture()
	lm.albedo_color = Color(1.0, 0.96, 0.88, 0.95)
	lm.render_priority = 20
	lock_marker.material_override = lm
	lock_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lock_marker.visible = false
	world.add_child(lock_marker)

	hud = HudScript.new()
	hud.main = self
	hud.theme = theme
	ui.add_child(hud)
	touch = TouchScript.new()
	touch.theme = theme
	ui.add_child(touch)
	touch.resized.connect(touch.queue_redraw)
	rest_menu = RestScript.new()
	rest_menu.main = self
	rest_menu.theme = theme
	ui.add_child(rest_menu)
	pause_menu = PauseScript.new()
	pause_menu.main = self
	pause_menu.controls = controls
	pause_menu.theme = theme
	ui.add_child(pause_menu)
	ui.move_child(cover, -1)
	interiors = InteriorsScript.new()
	interiors.main = self
	add_child(interiors)
	interiors.build(doors)
	arena = ArenaScript.new()
	arena.main = self
	add_child(arena)
	arena.build()
	for i in STONES.size():
		var st = WaystoneScript.new()
		st.main = self
		st.index = i
		st.title = STONES[i][0]
		st.position = STONES[i][1]
		st.position.y = ground_y(st.position)
		st.rotation.y = STONES[i][2]
		world.add_child(st)
		stones.append(st)
	stones[0].found = true
	village = VillageScript.new()
	village.main = self
	add_child(village)
	village.build()
	load_game()
	if quest_state < 2:
		spawn_satchel()
	spawn_dead()
	cam_rig.snap()
	hud.set_hint(controls.hint_text())
	controls.device_changed.connect(func(_kind): hud.set_hint(controls.hint_text()))
	controls.message.connect(func(text): hud.toast(text))
	ready_to_play = true
	graphics.apply()
	graphics.apply_hdr()
	update_sky(0.0)
	if OS.has_environment("WREN_SMOKE"):     # the build checks that the finished game starts
		await get_tree().create_timer(2.0).timeout
		print("smoke ok")
		get_tree().quit()
		return
	grab_mouse()
	for i in 2:
		await get_tree().process_frame
	hud.title_time = 0.0
	var tw := create_tween()
	tw.tween_property(cover, "modulate:a", 0.0, 1.2)
	tw.tween_callback(cover.queue_free)


func grab_mouse() -> void:
	if not graphics.mobile and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## True while the hero shouldn't take orders.
func busy() -> bool:
	return dialog_active or game_over_active or transition_active or not ready_to_play or rest_menu.open


func ground_y(p: Vector3) -> float:
	if p.y < -30.0:
		return -60.0
	return world_builder.ground_y(p.x, p.z)


# ------------------------------------------------------------------ light and air

func build_environment() -> void:
	var we := WorldEnvironment.new()
	world_env = we
	env = Environment.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128 if not graphics.mobile else Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL if not graphics.mobile else Sky.PROCESS_MODE_AUTOMATIC
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.55
	env.tonemap_white = 8.0
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.2
	env.sdfgi_bounce_feedback = 0.5
	env.sdfgi_energy = 1.5
	env.ssao_radius = 0.7
	env.ssao_intensity = 1.6
	env.ssil_intensity = 1.0
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_length = 70.0
	env.volumetric_fog_albedo = Color(0.95, 0.94, 0.92)
	env.volumetric_fog_ambient_inject = 0.15
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.2
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.02
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_angular_distance = 0.6
	sun.shadow_enabled = true
	sun.directional_shadow_split_1 = 0.08
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.45
	sun.directional_shadow_blend_splits = true
	sun.light_volumetric_fog_energy = 0.9
	sun.light_indirect_energy = 1.2
	add_child(sun)


## A small living flame: glowing licks and sparks.
func add_fire(parent: Node, p: Vector3, s: float) -> Node3D:
	var f: Node3D = fx.fire(s)
	parent.add_child(f)
	f.position = p
	return f


func spawn_npcs() -> void:
	add_npc("Old Brannoc", Vector3(3.4, 0, 19.0), PI, "guard", [
		"Heading out? At this hour?",
		"Forty years I've stood this gate, and I've never seen the dead walk like they do now.",
		"Ever since the bell cracked, they've been crawling out of Hollow Cave, up the trail through the woods.",
		"The ward-stones hold them back from the village. Out in the trees, though... you're on your own.",
		"They hit like falling trees, so don't trade blows. Watch the shoulders. Raise your shield at the very last moment and you'll turn the blow aside and leave them reeling.",
		"Reel one badly enough and it drops its guard. That's when you finish it.",
		"And if you're hurt, hurt them right back. Quick. It's the only way I know to stay standing.",
	])
	add_npc("Grandmother Ysel", Vector3(8.0, 0, 3.6), 1.1, "lady", [
		"The moon has been wrong for three nights now. Pale as bone, and closer every evening.",
		"When it rises, the cave breathes out the dead.",
		"Somebody ought to find out what is waking them. Wrenmoor can't take many more nights like this.",
	])
	add_npc("Pip", Vector3(-1.2, 0, -1.6), 0.4, "child", [
		"Mom says I'm not allowed past the gate.",
		"Is that a real sword? And a bow?! And BOMBS?! Can I hold one? ...No? Okay.",
		"Do they really walk like this? *shuffle* *shuffle* Uuuurgh!",
		"Bring me back a bone shard sometime? Just one. I won't tell anybody.",
	])
	add_npc("Dorran the Trader", Vector3(10, 0, -9.0), PI, "dorran", [
		"Bone shards! Bring me the shards those things leave behind.",
		"Grind enough of them down and you get ward-dust. Get me enough, and maybe we seal that cave for good.",
	])
	add_npc("Farmer Hobb", Vector3(-15.8, 0, -3.6), -1.2, "hobb", [])
	add_npc("Tamsin the Hunter", Vector3(17.5, 0, -12.5), -2.4, "tamsin", [])
	add_sign("Signpost", Vector3(3.2, 0, 23.5), 0.0, [
		"WRENMOOR. North trail: Hollow Cave. West road: closed, tree down.",
		"Scratched underneath: THEY ONLY COME OUT AT NIGHT. MOSTLY.",
	])
	add_sign("Weathered sign", Vector3(14.5, 0, 90.0), 0.3, [
		"HOLLOW CAVE.",
		"The rest of the sign has been clawed away.",
		"Fresh scratches below it: THE KEEPER IS STILL DOWN THERE. HE STILL RINGS IT.",
	])


func add_npc(n: String, p: Vector3, yaw: float, who: String, lines: Array) -> void:
	var npc = NpcScript.new()
	npc.main = self
	npc.npc_name = n
	npc.lines = lines
	npc.who = who
	npc.base_yaw = yaw
	npc.position = p
	world.add_child(npc)


func add_sign(n: String, p: Vector3, yaw: float, lines: Array) -> void:
	var npc = NpcScript.new()
	npc.main = self
	npc.npc_name = n
	npc.lines = lines
	npc.is_sign = true
	npc.base_yaw = yaw
	npc.position = p
	world.add_child(npc)


# ---------------------------------------------------------------- gameplay

func spawn_dead() -> void:
	for z in get_tree().get_nodes_in_group("zombies"):
		if z != arena.warden:
			z.remove_from_group("zombies")
			z.queue_free()
	for l in LAIRS:
		if l[3] and not is_night():
			continue
		spawn_foe(l[0], l[1], l[2])


func spawn_foe(p: Vector3, kind: String, asleep: bool):
	var z = FoeScript.new()
	z.main = self
	z.kind = kind
	z.position = Vector3(p.x, ground_y(Vector3(p.x, 0, p.z)) + 0.05, p.z)
	z.home_yaw = rng.randf() * TAU
	if asleep:
		z.state = "sleep"
	world.add_child(z)
	return z


func in_ward(p: Vector3, margin: float = 0.0) -> bool:
	return p.y > -30.0 and Vector2(p.x, p.z).length() < ward_radius + margin


func is_night() -> bool:
	return time_of_day >= 19.3 or time_of_day < 6.0


## No more than two of the dead press an attack at once.
func may_attack(who) -> bool:
	var n := 0
	for z in get_tree().get_nodes_in_group("zombies"):
		if z != who and z.is_alive() and z.state == "attack":
			n += 1
	return n < 2


func finishable(p: Vector3, facing: Vector3):
	for z in get_tree().get_nodes_in_group("zombies"):
		if not z.is_alive() or not z.finishable():
			continue
		var to: Vector3 = z.global_position - p
		to.y = 0
		if to.length() < 2.8 + z.radius and (to.length() < 0.6 or facing.dot(to.normalized()) > 0.35):
			return z
	return null


## Whoever is closest to where the camera is looking.
func best_target(p: Vector3, fwd: Vector3, radius: float):
	var best = null
	var score := 1e9
	for z in get_tree().get_nodes_in_group("zombies"):
		if not z.is_alive() or z.state in ["sleep", "asleep"]:
			continue
		var to: Vector3 = z.global_position - p
		if absf(to.y) > 5.0:
			continue
		to.y = 0
		var d := to.length()
		if d > radius:
			continue
		var s := d + fwd.angle_to(to.normalized()) * 5.0
		if s < score:
			score = s
			best = z
	return best


func side_target(p: Vector3, cur, yaw: float, dir: float):
	var best = null
	var score := 1e9
	var a0 := B.yaw_of((cur.global_position - p) * Vector3(1, 0, 1))
	for z in get_tree().get_nodes_in_group("zombies"):
		if z == cur or not z.is_alive() or z.state in ["sleep", "asleep"] or p.distance_to(z.global_position) > 18.0:
			continue
		var da := -angle_difference(a0, B.yaw_of((z.global_position - p) * Vector3(1, 0, 1))) * dir
		if da > 0.05 and da < 2.2 and da < score:
			score = da
			best = z
	return best


func nearest_zombie(p: Vector3, radius: float):
	var best = null
	var best_d := radius
	for z in get_tree().get_nodes_in_group("zombies"):
		if not z.is_alive():
			continue
		var d: float = p.distance_to(z.global_position)
		if d < best_d:
			best_d = d
			best = z
	return best


func nearest_npc(p: Vector3, radius: float):
	var best = null
	var best_d := radius
	for n in get_tree().get_nodes_in_group("npcs"):
		var d: float = p.distance_to(n.global_position)
		if d < best_d:
			best_d = d
			best = n
	return best


## The action button: talk, rest, enter the mist, or grab a hen. True if something happened.
func interact(p: Vector3) -> bool:
	if dialog_cooldown > 0.0:
		return false
	var o := interactable(p)
	if o.is_empty():
		return false
	(o.act as Callable).call()
	return true


func interactable(p: Vector3) -> Dictionary:
	if p.y < -30.0 and arena.holds(p):
		return arena.interactable(p)
	var npc = nearest_npc(p, 2.4)
	if npc != null:
		return {"text": "Read" if npc.is_sign else "Talk", "act": start_dialog.bind(npc)}
	for s in stones:
		if p.distance_to(s.global_position) < 2.2:
			return {"text": "Rest" if s.found else "Touch the waystone", "act": rest_at.bind(s)}
	var g: Dictionary = arena.interactable(p)
	if not g.is_empty():
		return g
	if village.hen_near(p):
		return {"text": "Grab the hen", "act": village.try_catch_hen.bind(p)}
	return {}


# ------------------------------------------------------------------ waystones, ash and saving

func rest_at(s) -> void:
	if danger > 0.5:
		hud.toast("Not while the dead are near.")
		return
	last_stone = s.index
	if not s.found:
		s.found = true
		sfx.play("toll", 1.9)
		hud.banner("WAYSTONE FOUND", s.title)
	player.facing = (s.global_position - player.global_position) * Vector3(1, 0, 1)
	player.facing = player.facing.normalized()
	player.rest()
	spawn_dead()
	if not boss_dead:
		arena.warden.reset()
	save_game()
	rest_menu.show_menu(s)


func level_cost() -> int:
	var n: int = player.vigor + player.endurance + player.strength
	return int(60.0 * pow(1.16, n) + n * 14)


func on_boss_killed() -> void:
	boss_dead = true
	music.boss(false)
	sfx.play("toll", 0.7)
	await get_tree().create_timer(2.2, true, false, true).timeout
	hud.banner("THE BELL IS SILENT", "The Bellwarden has fallen")
	player.charms += 1
	player.max_flasks += 1
	player.recompute()
	player.hp = player.max_hp
	player.flasks = player.max_flasks
	arena.open_way()
	save_game()


func save_game() -> void:
	var c := ConfigFile.new()
	for k in ["vigor", "endurance", "strength", "charms", "max_flasks", "sword_bonus", "max_arrows", "max_bombs", "arrows", "bombs"]:
		c.set_value("hero", k, player.get(k))
	for k in ["quest_state", "quests", "shards", "ash", "kills", "boss_dead", "last_stone", "day", "time_of_day"]:
		c.set_value("world", k, get(k))
	c.set_value("world", "found", stones.map(func(s): return s.found))
	c.set_value("world", "hens", village.hens_caught)
	c.set_value("world", "cull_start", village.cull_start)
	if lost_ash != null and is_instance_valid(lost_ash):
		c.set_value("world", "lost", [lost_ash.global_position, lost_ash.amount])
	c.save(SAVE)


func load_game() -> void:
	if OS.has_environment("WREN_FRESH"):
		return
	var c := ConfigFile.new()
	if c.load(SAVE) != OK:
		return
	for k in c.get_section_keys("hero"):
		player.set(k, c.get_value("hero", k))
	for k in ["quest_state", "quests", "shards", "ash", "kills", "boss_dead", "last_stone", "day", "time_of_day"]:
		set(k, c.get_value("world", k, get(k)))
	var f: Array = c.get_value("world", "found", [])
	for i in mini(f.size(), stones.size()):
		stones[i].found = f[i]
	village.hens_caught = c.get_value("world", "hens", 0)
	village.cull_start = c.get_value("world", "cull_start", 0)
	village.restore()
	player.recompute()
	player.hp = player.max_hp
	player.flasks = player.max_flasks
	player.stamina = player.max_stamina
	if boss_dead:
		arena.warden.remove_from_group("zombies")
		arena.warden.queue_free()
		arena.open_way()
	if c.has_section_key("world", "lost"):
		var l: Array = c.get_value("world", "lost")
		leave_ash(l[0], l[1])
	player.position = stand_by(stones[last_stone])
	player.facing = (stones[last_stone].global_position - player.position).normalized() * -1.0
	cam_rig.yaw = B.yaw_of(player.facing)


func new_game() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()


func stand_by(s) -> Vector3:
	var p: Vector3 = s.global_position + s.global_basis.z * 1.5
	p.y = ground_y(p) + 0.05
	return p


func leave_ash(p: Vector3, n: int) -> void:
	if lost_ash != null and is_instance_valid(lost_ash):
		lost_ash.queue_free()
	lost_ash = PickupScript.new()
	lost_ash.main = self
	lost_ash.kind = "ash"
	lost_ash.amount = n
	lost_ash.position = p
	world.add_child(lost_ash)


# ------------------------------------------------------------------ side quest: Wenna's satchel

const SATCHEL_SPOT := Vector3(2.5, 0, 101.0)   # by the graves in front of Hollow Cave


func spawn_satchel() -> void:
	var pk = PickupScript.new()
	pk.main = self
	pk.kind = "satchel"
	pk.position = SATCHEL_SPOT
	world.add_child(pk)


func wenna_lines() -> Array:
	match quest_state:
		0:
			quest_state = 1
			return [
				"*cough* ...Oh. A visitor. Forgive me, I can barely lift my head.",
				"I was gathering feverfew by the old graves when they came crawling out of Hollow Cave. Dozens of them.",
				"I ran. I didn't stop running until I reached the ward-stones... and somewhere back there I dropped my satchel.",
				"My medicine is in it. A little green bottle, wrapped in cloth. Without it this fever will only get worse.",
				"It must still be lying out by the graves near the cave mouth. Please... if you're going out there anyway...",
			]
		1:
			return [
				"*cough cough* ...The satchel. Brown leather, with a strap mended in red.",
				"By the graves in front of Hollow Cave. Be careful. They gather there after dark.",
			]
		2:
			pending_reward = true
			quest_state = 3
			return [
				"Is that... my satchel? You actually went out there for it?",
				"*sip* ...Oh, that's bitter. That's how you know it works.",
				"I can already breathe easier. I'll be on my feet in a day or two.",
				"Here. My grandmother sewed this charm. She said it gives the heart a little more room. I think you need it more than I do.",
			]
	return [
		"Look at me, sitting up already. That medicine is a wonder.",
		"When I'm well I'll go back for the feverfew. In daylight. With you, maybe.",
	]


func quest_text() -> String:
	var lines: Array = []
	match quest_state:
		1:
			lines.append("Find Wenna's satchel by the graves near Hollow Cave")
		2:
			lines.append("Bring the satchel back to Wenna")
	if village != null:
		lines.append_array(village.quest_lines())
	return "\n".join(lines)


func give_wenna_reward() -> void:
	pending_reward = false
	player.charms += 1
	player.recompute()
	player.hp = player.max_hp
	player.arrows = mini(player.arrows + 10, player.max_arrows)
	sfx.play("heart")
	sfx.play("charged")
	hud.toast("Heart charm! Your health has grown.")


func start_dialog(npc) -> void:
	dialog_active = true
	dialog_npc = npc
	dialog_lines = npc.lines.duplicate()
	if npc.npc_name == "Dorran the Trader" and shards > 0:
		dialog_lines.append("You've got %d shard%s on you. Keep them coming." % [shards, "" if shards == 1 else "s"])
	if npc.npc_name == "Pip" and shards > 0:
		dialog_lines = ["Whoa! Is that a real bone shard?!", "...I'm gonna pretend I didn't see that. Mom would freak."]
	if boss_dead and npc.npc_name in ["Grandmother Ysel", "Pip"]:
		dialog_lines = ["Listen. ...Nothing. Three nights I have lain awake to that bell, and tonight there is nothing.", "Whatever you did down there, child, sleep well for once."] if npc.npc_name == "Grandmother Ysel" else ["You FOUGHT it?! With THAT sword?!", "...Was it big? How big? Bigger than the well?"]
	if npc.npc_name == "Wenna":
		dialog_lines = wenna_lines()
	var vl: Array = village.lines_for(npc)
	if not vl.is_empty():
		dialog_lines = vl
	dialog_index = 0
	dialog_frame = Engine.get_process_frames()
	hud.show_dialog(npc.npc_name, dialog_lines[0])
	player.facing = ((npc.global_position - player.global_position) * Vector3(1, 0, 1)).normalized()


func advance_dialog() -> void:
	if hud.dialog_typing():
		hud.finish_typing()
		return
	dialog_index += 1
	if dialog_index >= dialog_lines.size():
		dialog_active = false
		dialog_npc = null
		dialog_cooldown = 0.4
		if pending_reward:
			give_wenna_reward()
		if pending_call.is_valid():
			var c := pending_call
			pending_call = Callable()
			c.call()
		elif quest_state == 1 and dialog_lines.size() == 5:
			hud.toast("Side quest: Wenna's Satchel")
		hud.hide_dialog()
	else:
		hud.show_dialog(hud.name_label.text, dialog_lines[dialog_index])


func on_zombie_killed(z) -> void:
	kills += 1
	ash += z.ash
	hud.gained(z.ash)
	sfx.play("ash")
	if z == arena.warden:
		return
	var p: Vector3 = z.global_position
	if randf() < 0.55:
		drop(p, "shard")
	if randf() < 0.22 + (0.3 if player.arrows < 6 else 0.0):
		drop(p, "arrows")
	if randf() < 0.12 + (0.2 if player.bombs < 2 else 0.0):
		drop(p, "bombs")


func drop(p: Vector3, kind: String) -> void:
	var pk = PickupScript.new()
	pk.main = self
	pk.kind = kind
	pk.position = p + Vector3(0, 0.6, 0)
	world.add_child(pk)


func collect(kind: String, amount: int = 0) -> void:
	match kind:
		"satchel":
			quest_state = 2
			sfx.play("heart")
			hud.toast("You found Wenna's satchel! There's a little green bottle inside.")
		"arrows":
			player.arrows = mini(player.arrows + 5, player.max_arrows)
			sfx.play("shard", 0.8)
		"bombs":
			player.bombs = mini(player.bombs + 2, player.max_bombs)
			sfx.play("shard", 0.7)
		"ash":
			ash += amount
			lost_ash = null
			sfx.play("toll", 1.6)
			hud.banner("ASH RECOVERED", "")
		_:
			shards += 1
			sfx.play("shard")
			if shards == 1:
				hud.toast("Bone Shard! Dorran the trader wants these.")


func spawn_flash(p: Vector3) -> void:
	fx.spark(p, false)


func blood(p: Vector3, dir: Vector3, amount: float = 1.0, red: bool = false) -> void:
	fx.blood(p, dir, amount, red)


func spark(p: Vector3, big: bool = false) -> void:
	fx.spark(p, big)


func dust(p: Vector3, s: float) -> void:
	fx.dust(p, s)


func hitstop(t: float) -> void:
	hitstop_time = t
	Engine.time_scale = 0.05


func on_player_died() -> void:
	sfx.play("gameover")
	music.boss(false)
	if ash > 0:
		var p: Vector3 = player.global_position
		if arena.holds(p):
			p = arena.GATE + Vector3(0, 0, -2.0)
			p.y = ground_y(p)
		leave_ash(p, ash)
		ash = 0
	await get_tree().create_timer(2.0, true, false, true).timeout
	game_over_active = true
	game_over_frame = Engine.get_process_frames()
	hud.show_game_over(true, controls.confirm_name(), controls.last_device == "touch")


func respawn() -> void:
	game_over_active = false
	hud.show_game_over(false, controls.confirm_name(), controls.last_device == "touch")
	var s = stones[last_stone]
	player.respawn(stand_by(s))
	player.facing = s.global_basis.z
	interiors.inside = -1
	arena.leave()
	music.indoors = false
	if not boss_dead:
		arena.warden.reset()
	spawn_dead()
	cam_rig.yaw = B.yaw_of(player.facing)
	cam_rig.snap()
	save_game()


func clock_text() -> String:
	var h := int(time_of_day)
	var m := int((time_of_day - h) * 60.0) / 10 * 10
	var ampm := "AM" if h < 12 else "PM"
	var h12 := h % 12
	if h12 == 0:
		h12 = 12
	return "Day %d · %d:%02d %s" % [day, h12, m, ampm]


func _process(delta: float) -> void:
	if not ready_to_play:
		return
	if hitstop_time > 0.0:
		hitstop_time -= delta / maxf(Engine.time_scale, 0.01)
		if hitstop_time <= 0.0:
			Engine.time_scale = 1.0
	if not game_over_active and not dialog_active:
		time_of_day += delta * HOURS_PER_SEC
		if time_of_day >= 24.0:
			time_of_day -= 24.0
			day += 1
	update_sky(delta)
	dialog_cooldown = maxf(dialog_cooldown - delta, 0.0)
	if dialog_active and Engine.get_process_frames() != dialog_frame:
		if Input.is_action_just_pressed("action") or Input.is_action_just_pressed("attack") or Input.is_action_just_pressed("jump"):
			advance_dialog()
	if game_over_active and Engine.get_process_frames() > game_over_frame + 20:
		if Input.is_action_just_pressed("action") or Input.is_action_just_pressed("jump") or Input.is_action_just_pressed("attack"):
			respawn()
	if Input.is_action_just_pressed("fullscreen"):
		graphics.toggle_fullscreen()

	var near := 0.0
	for z in get_tree().get_nodes_in_group("zombies"):
		if z.is_alive() and z.alert and z.global_position.distance_to(player.global_position) < 13.0:
			near = 1.0
	if arena.fighting:
		near = 1.0
	danger = move_toward(danger, near, delta * (3.0 if near > 0.0 else 0.6))
	lock_marker.visible = player.has_target()
	if lock_marker.visible:
		lock_marker.global_position = player.target.aim_point()


func update_sky(delta: float) -> void:
	var h := time_of_day
	var a: Array = SKY_KEYS[0]
	var b: Array = SKY_KEYS[1]
	for i in SKY_KEYS.size() - 1:
		if h >= SKY_KEYS[i][0] and h <= SKY_KEYS[i + 1][0]:
			a = SKY_KEYS[i]
			b = SKY_KEYS[i + 1]
			break
	var t := clampf((h - a[0]) / maxf(b[0] - a[0], 0.001), 0.0, 1.0)
	var top := (a[1] as Color).lerp(b[1], t)
	var hor := (a[2] as Color).lerp(b[2], t)
	var col := (a[3] as Color).lerp(b[3], t)
	var power: float = lerpf(a[4], b[4], t)
	var under: bool = (interiors != null and interiors.inside >= 0) or (arena != null and arena.inside)
	var night := smoothstep(18.8, 20.2, h) if h > 12.0 else 1.0 - smoothstep(5.2, 6.6, h)
	# the sun crosses from east to west behind the village; at night the pale moon hangs over the cave
	var s := clampf((h - 6.0) / 13.6, 0.0, 1.0)
	var az := lerpf(-1.25, 1.15, s)
	var el := 0.10 + sin(s * PI) * 0.80
	var sun_dir := Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))        # towards the sun
	var ms := fposmod(h - 18.5, 24.0) / 12.5
	var moon_dir := Vector3(0.42 - ms * 0.5, 0.75 + sin(clampf(ms, 0.0, 1.0) * PI) * 0.45, 0.70).normalized()
	var dir := sun_dir if night < 0.5 else moon_dir
	sun.basis = Basis.looking_at(-dir, Vector3.UP)
	sun.light_color = col
	sun.light_energy = power * absf(night * 2.0 - 1.0) if not under else 0.0
	sun.visible = not under
	sky_mat.set_shader_parameter("top", top)
	sky_mat.set_shader_parameter("horizon", hor)
	sky_mat.set_shader_parameter("sun_dir", sun_dir)
	sky_mat.set_shader_parameter("sun_col", Color(col.r, col.g, col.b) * (1.0 - night))
	sky_mat.set_shader_parameter("moon_dir", moon_dir)
	sky_mat.set_shader_parameter("night", night)
	sky_mat.set_shader_parameter("energy", 1.0 if not under else 0.0)
	env.volumetric_fog_density = lerpf(a[6], b[6], t) if not under else (0.035 if arena.inside else 0.004)
	env.volumetric_fog_ambient_inject = 0.15 if not under else 0.0
	env.fog_light_color = hor.lerp(top, 0.35)
	env.fog_light_energy = 0.8 if not under else 0.02
	env.ambient_light_energy = 1.0 + (night * 0.9 if not under else 0.0)
	env.ambient_light_sky_contribution = 0.62 if not under else 0.0   # the rest is light bounced off bark and leaves
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY if not under else Environment.AMBIENT_SOURCE_COLOR
	var day_fill := (Color(0.52, 0.50, 0.38) * clampf(power / 4.0, 0.35, 1.0)).lerp(Color(0.30, 0.42, 0.66), night)
	var fill: Color = day_fill if not under else (Color(0.30, 0.235, 0.17) if not arena.inside else Color(0.30, 0.36, 0.46))
	env.ambient_light_color = fill
	graphics.feed_rays(top.srgb_to_linear().lerp(hor.srgb_to_linear(), 0.5) * env.ambient_light_energy if not under else fill.srgb_to_linear() * env.ambient_light_energy, under)
	env.tonemap_exposure = (1.55 + night * 0.45) if not under else (2.1 if not arena.inside else 1.9)
	for l in lanterns:
		var light: OmniLight3D = l[0]
		light.light_energy = l[1] * (0.45 + 0.55 * night) * (1.0 + randf_range(-l[2], l[2]))
	for wm in window_mats:
		if wm.emission_enabled:
			wm.emission_energy_multiplier = lerpf(0.7, 2.4, night)
	for r in runes:
		r.emission_energy_multiplier = lerpf(0.35, 2.6, night) * (0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.0013))
