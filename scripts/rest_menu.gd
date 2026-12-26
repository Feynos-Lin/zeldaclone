extends Control
## What you can do while resting: grow stronger with ash, wait for night or day, travel, or get up.

var main
var open := false
var stone
var page := "rest"
var sel := 0
var rows: Array = []
var opened := 0
var rects: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func show_menu(s) -> void:
	stone = s
	open = true
	visible = true
	page = "rest"
	sel = 0
	opened = Engine.get_process_frames()
	build()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if not main.graphics.mobile else Input.mouse_mode


func close() -> void:
	open = false
	visible = false
	main.dialog_cooldown = 0.3
	main.player.enter("move", 0.6)
	main.save_game()
	main.grab_mouse()


func build() -> void:
	var p = main.player
	rows = []
	match page:
		"rest":
			rows = [["Grow stronger", "level"], ["Wait until %s" % ("morning" if main.is_night() else "nightfall"), "wait"]]
			if main.stones.filter(func(s): return s.found and s != stone).size() > 0:
				rows.append(["Travel", "travel"])
			rows.append(["Get up", "close"])
		"level":
			var c: int = main.level_cost()
			rows = [["Vigor  %d   health %d > %d" % [p.vigor, p.max_hp, p.max_hp + 14], "vigor"], ["Endurance  %d   stamina %d > %d" % [p.endurance, p.max_stamina, p.max_stamina + 9], "endurance"],
				["Strength  %d   damage %.1f > %.1f" % [p.strength, p.weapon_damage(), p.weapon_damage() + 3.5], "strength"], ["Back", "back"]]
		"travel":
			for s in main.stones:
				if s.found and s != stone:
					rows.append([s.title, s])
			rows.append(["Back", "back"])
	sel = clampi(sel, 0, rows.size() - 1)


func choose() -> void:
	var a = rows[sel][1]
	main.sfx.play("blip")
	if a is Node:
		var s = a
		stone = s
		main.last_stone = s.index
		page = "rest"
		sel = 0
		await main.interiors.transition(main.stand_by(s), -s.global_basis.z)
		main.player.enter("rest", 0.2)
		build()
		return
	match a:
		"level", "travel":
			page = a
			sel = 0
		"back":
			page = "rest"
			sel = 0
		"close":
			close()
			return
		"wait":
			main.time_of_day = 20.5 if not main.is_night() else 7.5
			if main.time_of_day < 12.0:
				main.day += 1
			main.spawn_dead()
			main.sfx.play("heart", 0.7)
		"vigor", "endurance", "strength":
			var c: int = main.level_cost()
			if main.ash < c:
				main.hud.toast("You need %d ash." % c)
				main.sfx.play("blip", 0.6)
			else:
				main.ash -= c
				main.player.set(a, main.player.get(a) + 1)
				main.player.recompute()
				main.player.hp = main.player.max_hp
				main.player.stamina = main.player.max_stamina
				main.sfx.play("charged")
	build()


func _process(_delta: float) -> void:
	if not open:
		return
	size = get_viewport_rect().size
	queue_redraw()
	if Engine.get_process_frames() <= opened + 2 or main.transition_active:
		return
	if Input.is_action_just_pressed("move_forward"):
		sel = posmod(sel - 1, rows.size())
		main.sfx.play("blip")
	if Input.is_action_just_pressed("move_back"):
		sel = posmod(sel + 1, rows.size())
		main.sfx.play("blip")
	if Input.is_action_just_pressed("dodge"):
		if page == "rest":
			close()
		else:
			page = "rest"
			sel = 0
			build()
	elif Input.is_action_just_pressed("action") or Input.is_action_just_pressed("jump"):
		choose()


func _input(e: InputEvent) -> void:
	if not open or Engine.get_process_frames() <= opened + 6:
		return
	if e is InputEventMouseMotion:
		for i in rects.size():
			if rects[i].has_point(e.position):
				sel = i
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT or e is InputEventScreenTouch and e.pressed:
		for i in rects.size():
			if rects[i].has_point(e.position):
				sel = i
				get_viewport().set_input_as_handled()
				choose()
				return


func _draw() -> void:
	var f := get_theme_default_font()
	var w := 214.0
	var h := 46.0 + rows.size() * 18.0
	var o := Vector2(20, (size.y - h) * 0.5)
	draw_rect(Rect2(o, Vector2(w, h)), Color(0.02, 0.022, 0.02, 0.82))
	draw_rect(Rect2(o, Vector2(w, 0.6)), Color(0.75, 0.68, 0.5, 0.6))
	draw_rect(Rect2(o + Vector2(0, h), Vector2(w, 0.6)), Color(0.75, 0.68, 0.5, 0.6))
	draw_string(f, o + Vector2(12, 17), stone.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.86, 0.80, 0.64))
	var sub := "Ash  %d" % main.ash
	if page == "level":
		sub += "     next  %d" % main.level_cost()
	draw_string(f, o + Vector2(12, 30), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.62, 0.62, 0.58))
	rects = []
	for i in rows.size():
		var r := Rect2(o + Vector2(6, 38 + i * 18), Vector2(w - 12, 17))
		rects.append(r)
		if i == sel:
			draw_rect(r, Color(0.75, 0.68, 0.5, 0.16))
		draw_string(f, r.position + Vector2(8, 12), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.95, 0.92, 0.82) if i == sel else Color(0.68, 0.67, 0.62))
