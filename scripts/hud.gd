extends Control
## Health, stamina, medicine, ash, item and ammo, enemy bars, prompts, dialog, banners, game over.

var main
var bars := 0.0
var bars_target := 0.0
var clock_label: Label
var shard_label: Label
var item_label: Label
var quest_label: Label
var title: Label
var subtitle: Label
var over_title: Label
var over_sub: Label
var hint: Label
var dialog_panel: Panel
var name_label: Label
var text_label: Label
var more_label: Label
var title_time := 0.0
var hint_time := 0.0
var chars_shown := 0.0
var last_blip := 0
var boss = null
var prompt: Label
var ash_shown := 0.0
var ash_gain := 0
var ash_time := 0.0
var hp_lag := 100.0
var hp_wait := 0.0
var boss_lag := 1.0
var banner_t := 99.0
var ash_label: Label
var flask_label: Label
var gain_label: Label
var boss_label: Label
var fps_label: Label
var toast_label: Label
var toast_time := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clock_label = make_label(self, 10, HORIZONTAL_ALIGNMENT_RIGHT)
	shard_label = make_label(self, 10)
	item_label = make_label(self, 10)
	quest_label = make_label(self, 9)
	quest_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.55))
	title = make_label(self, 30, HORIZONTAL_ALIGNMENT_CENTER)
	title.add_theme_color_override("font_color", Color(0.93, 0.9, 0.8))
	title.add_theme_constant_override("outline_size", 6)
	title.text = "WRENMOOR"
	prompt = make_label(self, 9, HORIZONTAL_ALIGNMENT_CENTER)
	ash_label = make_label(self, 10, HORIZONTAL_ALIGNMENT_RIGHT)
	gain_label = make_label(self, 8, HORIZONTAL_ALIGNMENT_RIGHT)
	gain_label.add_theme_color_override("font_color", Color(0.8, 0.95, 0.7))
	flask_label = make_label(self, 9)
	boss_label = make_label(self, 9)
	boss_label.text = "The Bellwarden"
	fps_label = make_label(self, 7, HORIZONTAL_ALIGNMENT_RIGHT)
	subtitle = make_label(self, 11, HORIZONTAL_ALIGNMENT_CENTER)
	subtitle.add_theme_color_override("font_color", Color(0.85, 0.72, 0.6))
	subtitle.text = "The pale moon rises"
	over_title = make_label(self, 34, HORIZONTAL_ALIGNMENT_CENTER)
	over_title.add_theme_color_override("font_color", Color(0.62, 0.10, 0.08))
	over_title.text = "YOU FELL"
	over_sub = make_label(self, 10, HORIZONTAL_ALIGNMENT_CENTER)
	over_title.visible = false
	over_sub.visible = false
	hint = make_label(self, 7, HORIZONTAL_ALIGNMENT_CENTER)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	hint.add_theme_color_override("font_color", Color(0.85, 0.85, 0.9))
	toast_label = make_label(self, 10, HORIZONTAL_ALIGNMENT_CENTER)
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.6))

	dialog_panel = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.022, 0.02, 0.84)
	sb.border_color = Color(0.55, 0.50, 0.38, 0.5)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(1)
	dialog_panel.add_theme_stylebox_override("panel", sb)
	dialog_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dialog_panel)
	name_label = make_label(dialog_panel, 9)
	name_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.45))
	text_label = make_label(dialog_panel, 10)
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	more_label = make_label(dialog_panel, 9)
	more_label.text = "»"
	dialog_panel.visible = false


func make_label(parent: Node, fs: int, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("outline_size", 2)
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func set_hint(text: String) -> void:
	hint.text = text
	hint_time = 14.0


## Large words across the middle: a waystone found, the boss down.
func banner(big: String, small: String) -> void:
	title.text = big
	subtitle.text = small
	title.add_theme_font_size_override("font_size", 22)
	title_time = 0.0


func gained(n: int) -> void:
	ash_gain = n + (ash_gain if ash_time > 0.0 else 0)
	ash_time = 2.2


func toast(text: String) -> void:
	toast_label.text = text
	toast_time = 2.5 + text.length() * 0.03


func show_dialog(speaker: String, text: String) -> void:
	dialog_panel.visible = true
	name_label.text = speaker
	text_label.text = text
	chars_shown = 0.0
	text_label.visible_characters = 0
	last_blip = 0


func hide_dialog() -> void:
	dialog_panel.visible = false


func dialog_typing() -> bool:
	var vc := text_label.visible_characters
	return vc >= 0 and vc < text_label.get_total_character_count()


func finish_typing() -> void:
	chars_shown = float(text_label.get_total_character_count())
	text_label.visible_characters = -1


func show_game_over(on: bool, button: String, touch: bool) -> void:
	over_title.visible = on
	over_sub.visible = on
	over_sub.text = ("Tap %s to rise again" if touch else "Press %s to rise again") % button


func _process(delta: float) -> void:
	var vr := get_viewport_rect().size
	if size != vr:
		size = vr
	var w := size.x
	var h := size.y
	if main.player == null or not main.ready_to_play:
		return
	bars = move_toward(bars, 0.0, delta * 4.0)
	title_time += delta
	var pl = main.player
	clock_label.position = Vector2(w - 160, 4)
	clock_label.size = Vector2(154, 14)
	clock_label.text = main.clock_text()
	clock_label.modulate.a = 0.55
	ash_shown = lerpf(ash_shown, main.ash, minf(1.0, delta * 6.0)) if absf(ash_shown - main.ash) > 1.0 else float(main.ash)
	ash_time = maxf(ash_time - delta, 0.0)
	var low: float = 24.0 if not main.graphics.mobile else 214.0
	ash_label.position = Vector2(w - 86, h - low)
	ash_label.size = Vector2(66, 14)
	ash_label.text = str(int(round(ash_shown)))
	gain_label.position = Vector2(w - 86, h - low - 12)
	gain_label.size = Vector2(66, 12)
	gain_label.text = "+%d" % ash_gain
	gain_label.modulate.a = clampf(ash_time, 0.0, 1.0)
	flask_label.position = Vector2(27, h - 25) if not main.graphics.mobile else Vector2(27, 42)
	flask_label.text = str(pl.flasks)
	item_label.position = Vector2(64, h - 25) if not main.graphics.mobile else Vector2(64, 42)
	item_label.size = Vector2(90, 14)
	item_label.text = str(pl.item_count())
	shard_label.position = Vector2(102, h - 25) if not main.graphics.mobile else Vector2(102, 42)
	shard_label.size = Vector2(40, 14)
	shard_label.text = str(main.shards)
	shard_label.visible = main.shards > 0
	var qt: String = main.quest_text()
	quest_label.text = qt
	quest_label.position = Vector2(8, 32) if not main.graphics.mobile else Vector2(8, 60)
	quest_label.size = Vector2(minf(w * 0.5, 230), 60)
	quest_label.modulate.a = 0.75 * (1.0 - main.danger)
	fps_label.position = Vector2(w - 60, 16)
	fps_label.size = Vector2(54, 10)
	fps_label.text = "%d fps" % Engine.get_frames_per_second() if main.graphics.show_fps else ""
	hp_wait -= delta
	if pl.hp > hp_lag:
		hp_lag = pl.hp
	elif hp_wait <= 0.0:
		hp_lag = move_toward(hp_lag, pl.hp, delta * 60.0)
	boss_label.visible = boss != null and is_instance_valid(boss)
	if boss_label.visible:
		boss_label.position = Vector2(w * 0.5 - 130, h - 43)
		boss_lag = move_toward(boss_lag, boss.hp / boss.max_hp, delta * 0.12)
	else:
		boss_lag = 1.0
	var o: Dictionary = main.interactable(pl.global_position) if pl.state == "move" and not main.busy() else {}
	prompt.text = "%s   %s" % [main.controls.confirm_name(), o.text] if not o.is_empty() else ""
	prompt.position = Vector2(w * 0.5 - 100, h * 0.72)
	prompt.size = Vector2(200, 14)

	var title_a := clampf((4.2 - title_time) * 0.8, 0.0, 1.0) * clampf(title_time * 1.5 - 0.3, 0.0, 1.0)
	title.position = Vector2(0, h * 0.28)
	title.size = Vector2(w, 40)
	subtitle.position = Vector2(0, h * 0.28 + 38)
	subtitle.size = Vector2(w, 16)
	title.modulate.a = title_a
	subtitle.modulate.a = title_a

	over_title.position = Vector2(0, h * 0.35)
	over_title.size = Vector2(w, 30)
	over_sub.position = Vector2(0, h * 0.35 + 30)
	over_sub.size = Vector2(w, 14)

	hint_time = maxf(hint_time - delta, 0.0)
	hint.position = Vector2(w * 0.18, h - 84)
	hint.size = Vector2(w * 0.64, 40)
	hint.modulate.a = clampf(hint_time, 0.0, 1.0) * (0.0 if dialog_panel.visible or boss != null else 1.0)

	toast_time = maxf(toast_time - delta, 0.0)
	toast_label.position = Vector2(20, h * 0.6)
	toast_label.size = Vector2(w - 40, 30)
	toast_label.modulate.a = clampf(toast_time, 0.0, 1.0)

	var pw := minf(w - 40.0, 330.0)
	dialog_panel.size = Vector2(pw, 62)
	dialog_panel.position = Vector2((w - pw) * 0.5, h - 62 - 10 - 22.0 * bars)
	name_label.position = Vector2(8, 3)
	name_label.size = Vector2(pw - 16, 12)
	text_label.position = Vector2(8, 15)
	text_label.size = Vector2(pw - 16, 44)
	more_label.position = Vector2(pw - 14, 48)
	if dialog_panel.visible and dialog_typing():
		chars_shown += delta * 45.0
		text_label.visible_characters = int(chars_shown)
		if int(chars_shown) / 3 != last_blip:
			last_blip = int(chars_shown) / 3
			main.sfx.play("blip")
	more_label.visible = dialog_panel.visible and not dialog_typing() and int(title_time * 3.0) % 2 == 0

	queue_redraw()


func bar(o: Vector2, w: float, h: float, f: float, col: Color, lag := -1.0, lag_col := Color(0.8, 0.65, 0.3), back := Color(0.03, 0.03, 0.03, 0.72)) -> void:
	draw_rect(Rect2(o - Vector2(0.7, 0.7), Vector2(w + 1.4, h + 1.4)), Color(0.62, 0.56, 0.42, 0.45))
	draw_rect(Rect2(o, Vector2(w, h)), back)
	if lag > f:
		draw_rect(Rect2(o, Vector2(w * clampf(lag, 0.0, 1.0), h)), lag_col)
	draw_rect(Rect2(o, Vector2(w * clampf(f, 0.0, 1.0), h)), col)
	draw_rect(Rect2(o, Vector2(w * clampf(f, 0.0, 1.0), h * 0.35)), Color(1, 1, 1, 0.10))


func _draw() -> void:
	var w := size.x
	var h := size.y
	var p = main.player
	if p == null or not main.ready_to_play:
		return
	if main.game_over_active:
		draw_rect(Rect2(0, 0, w, h), Color(0.0, 0.0, 0.0, 0.72))
		return
	# hurt: the edges of sight darken red
	var bad: float = clampf(p.flash * 2.2, 0.0, 0.5) + clampf(0.28 - p.hp / p.max_hp, 0.0, 0.28) * 0.9
	if bad > 0.01:
		for i in 9:
			var q := i * 5.0
			var c := Color(0.30, 0.0, 0.0, bad * (1.0 - i / 9.0) * 0.32)
			draw_rect(Rect2(q, q, w - q * 2, h - q * 2), c, false, 5.0)
	# health, with what can still be won back in amber; stamina
	var hw: float = clampf(p.max_hp * 0.95, 80.0, w * 0.42)
	bar(Vector2(9, 9), hw, 5.0, p.hp / p.max_hp, Color(0.50, 0.075, 0.06), (p.hp + p.rally) / p.max_hp, Color(0.78, 0.50, 0.16))
	var sw: float = clampf(p.max_stamina * 0.80, 70.0, w * 0.40)
	bar(Vector2(9, 17.5), sw, 3.2, maxf(p.stamina, 0.0) / p.max_stamina, Color(0.34, 0.48, 0.25) if p.stamina > 18.0 else Color(0.55, 0.42, 0.16))
	if main.danger > 0.0 or p.shielding:
		pass
	# medicine, item, shards, ash
	var y: float = h - 18.0 if not main.graphics.mobile else 49.0
	draw_flask(Vector2(18, y), p.flasks > 0)
	draw_item_icon(Vector2(55, y), p.item_name())
	if main.shards > 0:
		var s := Vector2(95, y)
		draw_colored_polygon(PackedVector2Array([s + Vector2(-1, -6), s + Vector2(3, -1), s + Vector2(1, 6), s + Vector2(-3, 1)]), Color(0.86, 0.82, 0.70))
	var a := Vector2(w - 12, h - (17.0 if not main.graphics.mobile else 207.0))
	draw_circle(a, 4.2, Color(0.10, 0.10, 0.09, 0.8))
	draw_circle(a, 2.4, Color(0.72, 0.86, 0.62))
	draw_arc(a, 4.2, 0, TAU, 20, Color(0.72, 0.86, 0.62, 0.7), 0.7)
	draw_foes()
	if boss != null and is_instance_valid(boss):
		var bw := 260.0
		bar(Vector2((w - bw) * 0.5, h - 30), bw, 5.0, boss.hp / boss.max_hp, Color(0.50, 0.075, 0.06), boss_lag)
		var ps: float = boss.posture / boss.max_posture
		if ps > 0.02:
			var pw := bw * 0.7 * ps
			draw_rect(Rect2(w * 0.5 - pw * 0.5, h - 22.5, pw, 1.8), Color(0.90, 0.66, 0.25))


## Health and posture over any enemy lately fought.
func draw_foes() -> void:
	var cam: Camera3D = main.cam_rig.cam
	for z in get_tree().get_nodes_in_group("zombies"):
		if z == boss or z.shown <= 0.0 and z != main.player.target or not z.is_alive() and z.shown < 3.5:
			continue
		var top: Vector3 = z.global_position + Vector3(0, 1.98 * z.size, 0)
		if cam.is_position_behind(top) or cam.global_position.distance_to(top) > 26.0:
			continue
		var s := cam.unproject_position(top)
		var bw := 38.0
		bar(s - Vector2(bw * 0.5, 0), bw, 2.2, z.hp / z.max_hp, Color(0.52, 0.09, 0.07))
		var ps: float = z.posture / z.max_posture
		if ps > 0.03:
			var pw := bw * ps
			draw_rect(Rect2(s.x - pw * 0.5, s.y + 3.8, pw, 1.1), Color(0.92, 0.70, 0.30))
		if z.state == "broken":
			var r := 3.4 + sin(Time.get_ticks_msec() * 0.012) * 0.6
			var c: Vector2 = cam.unproject_position(z.aim_point())
			draw_arc(c, r + 1.5, 0, TAU, 20, Color(1.0, 0.35, 0.15, 0.9), 1.2)
			draw_circle(c, r * 0.5, Color(1.0, 0.45, 0.2, 0.9))
		if z.hurt_total > 0.0:
			draw_string(get_theme_default_font(), s + Vector2(bw * 0.5 + 3, 3), str(int(z.hurt_total)), HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color(0.92, 0.88, 0.78, clampf(z.shown, 0.0, 1.0)))


func draw_flask(c: Vector2, full: bool) -> void:
	draw_circle(c, 8.0, Color(0, 0, 0, 0.5))
	draw_arc(c, 8.0, 0, TAU, 24, Color(0.75, 0.68, 0.5, 0.5), 0.6)
	var g := Color(0.28, 0.62, 0.30) if full else Color(0.25, 0.27, 0.25)
	draw_circle(c + Vector2(0, 1.8), 3.4, g)
	draw_rect(Rect2(c + Vector2(-1.1, -4.6), Vector2(2.2, 4.0)), g)
	draw_rect(Rect2(c + Vector2(-1.6, -5.8), Vector2(3.2, 1.4)), Color(0.55, 0.40, 0.24))
	draw_circle(c + Vector2(-1.2, 0.9), 0.8, Color(1, 1, 1, 0.45))


func draw_item_icon(c: Vector2, kind: String) -> void:
	draw_circle(c, 8.0, Color(0, 0, 0, 0.5))
	draw_arc(c, 8.0, 0, TAU, 24, Color(0.75, 0.68, 0.5, 0.5), 0.6)
	if kind == "bow":
		draw_arc(c + Vector2(-2.5, 0), 5.5, -1.2, 1.2, 14, Color(0.62, 0.44, 0.26), 1.3)
		draw_line(c + Vector2(-2.5, 0) + Vector2(cos(-1.2), sin(-1.2)) * 5.5, c + Vector2(-2.5, 0) + Vector2(cos(1.2), sin(1.2)) * 5.5, Color(0.85, 0.82, 0.72), 0.5)
		draw_line(c + Vector2(-4, 0), c + Vector2(5, 0), Color(0.80, 0.80, 0.80), 0.7)
	else:
		draw_circle(c + Vector2(0, 1), 4.0, Color(0.09, 0.09, 0.10))
		draw_circle(c + Vector2(-1.3, -0.3), 0.9, Color(0.42, 0.42, 0.46))
		draw_line(c + Vector2(2, -2.5), c + Vector2(3.5, -5), Color(0.7, 0.58, 0.38), 0.8)
		draw_circle(c + Vector2(3.8, -5.4), 0.8, Color(1.0, 0.70, 0.28))
