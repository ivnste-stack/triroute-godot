extends Node
## The game: the main menu, a new game (size, difficulty, seed), the world generation, the choice of the
## headquarters, then the map with the interface (HUD, windows, dialogs). F9 — the checks (all tests, green/red).
## Command line (automatic screenshots): godot --path godot -- [--seed=777] [--shot=path.png] [--cam=x,z,dist]
##   [--company [--demo: a fleet with a dispatcher] [--hq=place id]] [--days=N] [--speed=0…3] [--select]
##   [--win=coJobs] [--pick: stop at the choice of the headquarters] [--menu: the main menu]
##   [--plan[=auto]: the planner for the first order] [--place=pid | --country=cid: the card on the right] [--mouse=x,y: hover] [--click=x,y]

const DIFF_N := [[0, "Навчальна"], [1, "Звичайна"], [2, "Жорстка"]]
const SIZE_N := [["s", "Мала"], ["m", "Середня"], ["l", "Велика"], ["xl", "Дуже велика"]]
const DEC_ICON := {"acc": ["alert", "bad"], "brk": ["gear", "warn"], "theft": ["skull", "bad"], "pir": ["skull", "bad"], "cxl": ["doc", "warn"],
	"strike": ["fist", "bad"], "thief": ["coins", "bad"], "raise": ["briefcase", "warn"]}

var map: MapView
var session: GameSession
var hud: Hud
var modals: ModalLayer
var win: WindowPanel
var wins: Windows
var toasts: Toasts
var map_ui: MapUi
var arc_ui: ArcadeUi   # «Аркада»: its own interface instead of the HUD
var front_ui: FrontUi   # «Фронт» (test): its own interface instead of the HUD
var tips: TipLayer
var perf_rec: PerfRecorder
var perf_panel: PerfPanel
var _bb: BackBufferCopy
var planner: Planner
var netp: NetPlanner
var ruler: Ruler   # «Виміряти відстань»
var studio: TrailerStudio   # «Студія трейлера» (the ` key, left of 1)
var tutorial: Tutorial
var course: Course
var menu: StartMenu
var _args := {}
var _ng := {"size": "m", "diff": 1, "seed": 0, "map": "gen", "roads": "fine", "base": "gen", "mode": "classic", "scen": "free", "goal": "econ", "players": Front.PLAYERS}
var editor: MapEditor = null   # the map editor, while it is open
var _edit := {}                # the map editor's edit of the world in play (saved with the game)
var _pending_edit := {}
var _loading: Control
var backdrop: MenuBackdrop
var legend: Legend
var _checks: PanelContainer
var _ui: CanvasLayer
var _size_key := "m"
var _pending: Variant = null     # a saved game waiting for its world


## the interface in CSS pixels, like the browser: the system scale (Windows display scaling), or the setting
## the frame limit: the monitor's rate by default (VSync), or a number, or none; quieter when nothing happens
## the window: maximised, a window of the chosen size (centred), borderless or exclusive full screen
func apply_window() -> void:
	if _args.has("shot") or DisplayServer.get_name() == "headless" or Clock.movie():
		return   # a screenshot, a test, or a recording (Movie Maker keeps the size it was given)
	var w := get_window()
	match String(Settings.get_value("window")):
		"window":
			w.mode = Window.MODE_WINDOWED
			var p := String(Settings.get_value("win_size")).split("x")
			var sz := Vector2i(int(p[0]), int(p[1])) if p.size() == 2 else Vector2i(1600, 900)
			var scr := DisplayServer.screen_get_usable_rect(w.current_screen)
			sz = sz.min(scr.size)
			w.size = sz
			w.position = scr.position + (scr.size - sz) / 2
		"borderless":
			w.mode = Window.MODE_FULLSCREEN
		"exclusive":
			w.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		_:
			w.mode = Window.MODE_MAXIMIZED


## VSync, the frame limit and the render resolution of the map
func apply_video() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if Settings.get_value("vsync") else DisplayServer.VSYNC_DISABLED)
	var f := int(Settings.get_value("fps"))
	_fps_cap = _paced_cap(f, bool(Settings.get_value("vsync")))
	Engine.max_fps = _fps_cap
	var vp := get_viewport()
	# no anti-aliasing of the picture: the map's shader smooths the edges of its own triangles, coasts and
	# borders (map.gdshader), the lines, towns and labels theirs
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	if map != null:
		map.set_glint(bool(Settings.get_value("glint")))
	# the map reads its textures at a fixed level of detail: anisotropic filtering changes nothing on it
	vp.anisotropic_filtering_level = Viewport.ANISOTROPY_4X
	VehicleLayer.trails = bool(Settings.get_value("trails"))
	apply_render_scale()


## the map's render resolution: a share of the window's real pixels (high 100 %, medium 85 %, low 75 %)
func apply_render_scale() -> void:
	var vp := get_viewport()
	var res := int(Settings.get_value("res"))
	var k := clampf(-res / 100.0, .5, 1.0) if res < 0 else 1.0
	vp.scaling_3d_scale = k
	# a smaller render is stretched by AMD FSR 1.0: sharper than plain bilinear
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if k < 1 else Viewport.SCALING_3D_MODE_BILINEAR
	_map_k = k
	if map != null:
		map.render_k = k



var _map_k := 1.0


## the frame limit that is actually set. With VSync a limit that does not divide the monitor's refresh rate
## shows every picture for one or two refreshes in turn (120 on a 144 Hz monitor: 7 and 14 ms by turns) —
## the motion of the map judders as if it were at 60. So with VSync the limit snaps to a whole part of the
## refresh rate (144, 72, 48…), the nearest to the chosen one; at the refresh rate itself VSync alone paces
## the frames (no limiter on top, it only adds unevenness)
func _paced_cap(f: int, vsync: bool) -> int:
	if f <= 0:
		return 0
	var hz := int(round(DisplayServer.screen_get_refresh_rate()))
	if not vsync or hz <= 0:
		return f
	var d := maxi(1, int(round(float(hz) / f)))
	return 0 if d == 1 else int(round(float(hz) / d))


## the map's resolution now (for the settings): the window's size × the render scale, without supersampling
func render_size() -> Vector2i:
	return Vector2i((Vector2(get_window().size) * _map_k).round())


var _fps_cap := 0
var _last_input := 0.0
var _focused := true


func _input(e: InputEvent) -> void:
	if e is InputEventMouse or e is InputEventKey:
		_last_input = Time.get_ticks_msec() / 1000.0
	if e is InputEventMouseButton and e.pressed:
		_focused = true   # a click in the window: it has the focus whatever the system said


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = true


## a 2D map does not need hundreds of frames when nothing moves: 15 in the background, 30 when the game is
## paused and the player has not touched anything for a few seconds, the chosen limit otherwise
func _pace_frames() -> void:
	# frames at the chosen limit always: on pause, with a still camera, in the background
	if Engine.max_fps != _fps_cap:
		Engine.max_fps = _fps_cap


func apply_ui_scale() -> void:
	Ui.set_blur(int(Settings.get_value("blur")))
	var sc := float(Settings.get_value("ui_scale"))
	if sc <= 0:
		sc = DisplayServer.screen_get_scale()
		if OS.get_name() == "Windows":
			sc = DisplayServer.screen_get_dpi() / 96.0
		sc = clampf(snappedf(sc, .25), 1.0, 3.0)
	if _args.has("scale"):
		sc = float(_args.scale)
	get_window().content_scale_factor = sc


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else ""
	I18n.setup(String(_args.get("lang", Settings.get_value("lang"))))   # the interface's language (test: --lang=en)
	if _args.has("preset"):   # test: a graphics preset for this run only
		for k in Settings.PRESETS[_args.preset]:
			Settings._values[k] = Settings.PRESETS[_args.preset][k]
	if _args.has("set"):   # test: settings for this run only, --set=res:-85,glint:false
		for kv in String(_args.set).split(","):
			var p := kv.split(":")
			var d: Variant = Settings.DEFAULTS.get(p[0])
			Settings._values[p[0]] = int(p[1]) if d is int else (float(p[1]) if d is float else (p[1] == "true" if d is bool else p[1]))
	apply_ui_scale()
	map = MapView.new()
	add_child(map)
	apply_window()
	apply_video()
	get_window().size_changed.connect(apply_render_scale)
	map.world_ready.connect(_on_world)
	_ui = CanvasLayer.new()
	_ui.layer = 5
	add_child(_ui)
	# the glass panels blur what is under them: copy the screen (map and overlays) before the interface
	_bb = BackBufferCopy.new()
	_bb.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT if Ui.blur else BackBufferCopy.COPY_MODE_DISABLED
	_ui.add_child(_bb)
	map_ui = MapUi.new()
	NetWin.mu = map_ui
	map_ui.visible = false
	map_ui.acted.connect(_on_act)
	map_ui.open_window.connect(func(id): if hud.open_window != id: _toggle_window(id))
	map_ui.ask.connect(func(spec): modals.push(spec))
	map_ui.net_dialog.connect(_net_dialog)
	map_ui.close_modals.connect(func(): modals.clear())
	_ui.add_child(map_ui)
	hud = Hud.new()
	hud.visible = false
	hud.window_requested.connect(_toggle_window)
	hud.menu_requested.connect(_game_menu)
	hud.mode_changed.connect(func(m): map.set_mode(m))
	_ui.add_child(hud)
	arc_ui = ArcadeUi.new()
	arc_ui.toast.connect(func(tone, t, d): toasts.push(tone, t, d))
	arc_ui.menu_requested.connect(_game_menu)
	arc_ui.over.connect(_arcade_over)
	_ui.add_child(arc_ui)
	front_ui = FrontUi.new()
	front_ui.toast.connect(func(tone, t, d): toasts.push(tone, t, d))
	front_ui.menu_requested.connect(_game_menu)
	front_ui.over.connect(_front_over)
	_ui.add_child(front_ui)
	# the legend of the map layer, over the bottom left corner
	legend = Legend.new()
	hud.add_child(legend)
	hud.mode_changed.connect(func(m): legend.mode = m)
	legend.toggled.connect(func(): map.apply_vis())
	# the compass over the bottom right corner: back to the standard view after Q / E
	var cmp := CompassButton.new()
	cmp.camera = map.camera
	cmp.anchor_left = 1
	cmp.anchor_right = 1
	cmp.anchor_top = 1
	cmp.anchor_bottom = 1
	cmp.offset_left = -14 - 44
	cmp.offset_right = -14
	cmp.offset_top = -84 - 44
	cmp.offset_bottom = -84
	hud.add_child(cmp)
	var gb := GlobeButton.new()   # the ball or the flat map, over the compass
	gb.anchor_left = 1
	gb.anchor_right = 1
	gb.anchor_top = 1
	gb.anchor_bottom = 1
	gb.offset_left = -14 - 44
	gb.offset_right = -14
	gb.offset_top = -84 - 44 - 52
	gb.offset_bottom = -84 - 52
	gb.pressed.connect(toggle_globe)
	hud.add_child(gb)
	Globe.on = bool(Settings.get_value("globe")) or _args.has("globe")   # --globe: the test of the ball
	win = WindowPanel.new()
	win.visible = false
	win.theme = Ui.theme()
	win.close_requested.connect(func(): _toggle_window(hud.open_window))
	_ui.add_child(win)
	toasts = Toasts.new()
	_ui.add_child(toasts)
	planner = Planner.new()
	planner.acted.connect(_on_act)
	planner.closed.connect(_planner_closed)
	_ui.add_child(planner)
	netp = NetPlanner.new()   # the alternative balance: «Створити маршрут» on the map
	netp.acted.connect(_on_act)
	netp.closed.connect(_planner_closed)
	_ui.add_child(netp)
	ruler = Ruler.new()
	ruler.acted.connect(_on_act)
	ruler.closed.connect(_planner_closed)
	_ui.add_child(ruler)
	course = Course.new()
	course.acted.connect(_on_act)
	course.closed.connect(func(): hud.set_planning(false))
	_ui.add_child(course)
	SaveSystem.provider = _autosave
	modals = ModalLayer.new()
	modals.theme = Ui.theme()
	modals.opened.connect(func(): if session != null: session.hold = true)
	modals.closed.connect(func(): if session != null: session.hold = false)
	_ui.add_child(modals)
	var ddl := Control.new()   # dropdown lists open here, over the windows and the dialogs
	ddl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ddl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ddl.theme = Ui.theme()
	_ui.add_child(ddl)
	Dropdown.layer = ddl
	_loading = _build_loading()
	_ui.add_child(_loading)
	backdrop = MenuBackdrop.new()
	backdrop.visible = false
	_ui.add_child(backdrop)
	_ui.move_child(backdrop, 0)
	perf_panel = PerfPanel.new()
	_ui.add_child(perf_panel)
	tips = TipLayer.new()
	_ui.add_child(tips)
	tutorial = Tutorial.new()   # the «Навчальна» difficulty: the manager's guide over everything
	tutorial.main = self
	_ui.add_child(tutorial)
	# F4: the performance record (user://perf/), read back to find what loads the game
	perf_rec = PerfRecorder.new()
	perf_rec.context = _perf_context
	perf_rec.viewports = func(): return {"lines": map._ov_vp, "towns": map._tw_vp} if map != null and map._ov_vp != null else {}
	perf_rec.state_changed.connect(func(on, p):
		toasts.push("good" if on else "", "Запис продуктивності" + (" почато" if on else " збережено"), ("F4 — зупинити. Файл: " if on else "Надішліть цей файл: ") + p))
	add_child(perf_rec)
	if _args.has("perf-rec"):
		perf_rec.start.call_deferred()
	if _args.has("f3"):
		perf_panel.toggle.call_deferred()
	_checks = PanelContainer.new()
	_checks.position = Vector2(80, 80)
	_checks.visible = false
	_ui.add_child(_checks)
	if not ClassDB.class_exists("TRWorldGen"):
		modals.push({"icon": "alert", "tone": "bad", "eyebrow": "Помилка", "title": "Нативний модуль не завантажився",
			"body": "Бібліотека [b]godot/bin/libtriroute[/b] не знайдена або не підходить до цієї системи. Натисни F9, щоб побачити перевірки.", "choices": []})
		return
	_ng.seed = int(_args.get("seed", str(randi() % 1000000000)))
	if _args.has("menugleam"):   # test: the menu's gleam held at a part of its way
		StartMenu.gleam_at = float(_args.menugleam)
	if _args.has("load"):
		_load_slot(_args.load)
	elif _args.has("editor"):   # test: the map editor at once (--editor=blank: on an empty ocean)
		_ng.map = "edit"
		_ng.base = "blank" if _args.editor == "blank" else "gen"
		_ng.size = String(_args.get("size", _ng.size))
		_create_world()
	elif _args.has("company") or _args.has("pick") or (_args.has("shot") and not _args.has("menu")):
		_create_world()
	else:
		_show_menu()
		if _args.has("newgame"):   # test: the new game dialog (--newgame=earth: the Earth chosen)
			_ng.map = _args.newgame if _args.newgame in ["earth", "edit"] else "gen"
			_new_game_dialog()
		if _args.has("shot"):
			for i in 12:
				await get_tree().process_frame
			if _args.has("wait"):
				await get_tree().create_timer(float(_args.wait)).timeout
			if _args.has("loadscr"):   # test: the loading screen alone (the world is not made), some seconds in
				menu.visible = false
				_loading.visible = true
				_load_t = float(_args.loadscr)
				for i in 4:
					await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_args.shot)
			get_tree().quit()


# ---------- the main menu and a new game ----------
func _show_menu() -> void:
	if menu == null:
		menu = StartMenu.new()
		menu.new_game.connect(_new_game_dialog)
		menu.settings.connect(_settings)
		menu.load_game.connect(func(): _slots(false))
		menu.quit.connect(func(): get_tree().quit())
		_ui.add_child(menu)
		_ui.move_child(menu, 0)
		_ui.move_child(backdrop, 0)
	menu.visible = true
	Music.menu()
	hud.visible = false
	win.visible = false


## the flags are drawn ahead, one a frame, so no window waits for them
func _warm_flags(sim: Sim) -> void:
	for st in sim.states:
		if session == null or session.sim != sim:
			return
		Flags.texture(st)
		await get_tree().process_frame


## the company's new name (the pencil in the Company window)
## the company's name and logo: once, right after the headquarters is chosen (a new game; done: then)
func _company_dialog(done: Callable = Callable()) -> void:
	var sim := session.sim
	var pick := {"logo": int(sim.CO.get("logo", 0)), "col": String(sim.CO.get("col", "#ffb347"))}
	var e := LineEdit.new()
	e.text = sim.CO.name
	e.max_length = 40
	e.custom_minimum_size = Vector2(360, 38)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.add_theme_font_size_override("font_size", 15)
	e.select_all_on_focus = true
	var big := Control.new()   # the logo as it will be
	big.custom_minimum_size = Vector2(72, 48)
	big.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	big.draw.connect(func(): Hud.paint_logo(big, sim, pick.logo, pick.col, e.text.strip_edges()))
	# the signs: one tile each, in the chosen colour
	var tiles := HFlowContainer.new()
	tiles.add_theme_constant_override("h_separation", 8)
	tiles.add_theme_constant_override("v_separation", 8)
	var redraw := func() -> void:
		big.queue_redraw()
		for t in tiles.get_children():
			t.queue_redraw()
	for i in Hud.LOGO_N.size():
		var t := Control.new()
		t.custom_minimum_size = Vector2(60, 40)
		t.tooltip_text = Hud.LOGO_N[i]
		t.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		t.draw.connect(func():
			Hud.paint_logo(t, sim, i, pick.col, e.text.strip_edges())
			if pick.logo == i:
				t.draw_rect(Rect2(Vector2(-3, -3), t.size + Vector2(6, 6)), Ui.ACCENT, false, 2))
		t.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			pick.logo = i
			redraw.call())
		tiles.add_child(t)
	var cols := HFlowContainer.new()
	cols.add_theme_constant_override("h_separation", 8)
	cols.add_theme_constant_override("v_separation", 8)
	for ch in Hud.LOGO_COLS:
		var sw := Control.new()
		sw.custom_minimum_size = Vector2(28, 28)
		sw.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var hx: String = ch
		sw.draw.connect(func():
			sw.draw_rect(Rect2(Vector2.ZERO, sw.size), Color(hx))
			sw.draw_rect(Rect2(Vector2.ZERO, sw.size), Ui.LINE_HI, false, 1)
			if pick.col == hx:
				sw.draw_rect(Rect2(Vector2(-3, -3), sw.size + Vector2(6, 6)), Ui.ACCENT, false, 2))
		sw.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			pick.col = hx
			redraw.call()
			for x in cols.get_children():
				x.queue_redraw())
		cols.add_child(sw)
	var ok := func() -> void:
		var n := e.text.strip_edges()
		if n == "":
			return
		modals.clear()
		sim.CO.name = n
		sim.CO.logo = pick.logo
		sim.CO.col = pick.col
		if session.arc == null and session.fr == null:   # the arcade has no windows
			_win_tick(true)
		if done.is_valid():
			done.call()
	e.text_submitted.connect(func(_t): ok.call())
	var save := Ui.btn("Почати", "pri", "check", ok)
	e.text_changed.connect(func(t):
		save.disabled = t.strip_edges() == ""
		redraw.call())
	var c := Ui.vbox(14, [Ui.note("Назву й лого бачитимуть у шапці, у вікні компанії та в збереженнях. Змінити їх потім не можна."), Ui.hbox(12, [big, e]),
		Ui.lbl("Лого"), tiles, Ui.lbl("Колір"), cols, Ui.hbox(10, [Ui.spacer(), save])])
	modals.push({"icon": "briefcase", "eyebrow": "Штаб: %s" % sim.PL[sim.CO.hq].name, "title": "Ваша компанія", "content": c, "width": 520})
	e.call_deferred("grab_focus")
	e.call_deferred("select_all")


## «Держава»: the new country's name and its flag (a few drawn, more on demand); then its first settlement
func _country_dialog() -> void:
	var sim := session.sim
	var me := int(sim.CO.pol.me)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var pal := ["#c8102e", "#ffffff", "#0b3d91", "#ffd100", "#1e8a3c", "#000000", "#ff7a00", "#6b2fa0", "#5cc8f2", "#8b5a2b"]
	var pick := {"flag": sim.states[me].flag}
	var e := LineEdit.new()
	e.text = sim.states[me].name
	e.max_length = 32
	e.custom_minimum_size = Vector2(300, 38)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.add_theme_font_size_override("font_size", 15)
	e.select_all_on_focus = true
	var big := Control.new()
	big.custom_minimum_size = Vector2(72, 48)
	big.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	var show_big := func() -> void:
		for c in big.get_children():
			c.queue_free()
		var f := Flags.rect({"flag": pick.flag}, 72, 48)
		big.add_child(f)
	var fill := func() -> void:
		for c in grid.get_children():
			c.queue_free()
		for i in 8:
			var cs := []
			while cs.size() < 4:
				var c: String = pal[rng.randi() % pal.size()]
				if not cs.has(c):
					cs.append(c)
			var f := {"cols": cs, "type": rng.randi() % 9, "emblem": rng.randi() % 4 - 1}
			var tile := Flags.rect({"flag": f}, 84, 56)
			var holder := PanelContainer.new()
			holder.add_theme_stylebox_override("panel", Ui.box(Color.TRANSPARENT, Ui.LINE, 1, Vector4(3, 3, 3, 3)))
			holder.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			holder.mouse_filter = Control.MOUSE_FILTER_STOP
			holder.add_child(tile)
			holder.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				pick.flag = f
				for h in grid.get_children():
					h.add_theme_stylebox_override("panel", Ui.box(Color.TRANSPARENT, Ui.LINE, 1, Vector4(3, 3, 3, 3)))
				holder.add_theme_stylebox_override("panel", Ui.box(Color.TRANSPARENT, Ui.ACCENT, 2, Vector4(3, 3, 3, 3)))
				show_big.call())
			grid.add_child(holder)
	fill.call()
	show_big.call()
	var ok := func() -> void:
		var n := e.text.strip_edges()
		if n == "":
			return
		modals.clear()
		sim.states[me].name = n
		sim.states[me].full = n
		sim.states[me].flag = pick.flag
		var tid := PolProd.first_town(sim, PolProd.random_name(sim, rng))
		_licence_view()
		var t: Variant = PolProd.town(sim, tid)
		if t != null:
			map_ui.show_pol_town(tid)
			map.camera.look_at_point(Vector2(t.x, t.z + .3), 4.0)
		toasts.push("good", "Державу %s засновано" % n, "Одне поселення, 100 людей. Відкрийте «Державу» → «Дерево розвитку».")
	e.text_submitted.connect(func(_t): ok.call())
	var go := Ui.btn("Заснувати державу", "pri", "check", ok)
	e.text_changed.connect(func(t): go.disabled = t.strip_edges() == "")
	var more := Ui.btn("Інші прапори", "", "refresh", func(): fill.call())
	var c := Ui.vbox(14, [Ui.note("Назва й прапор вашого народу. Ними вас знатиме світ."), Ui.hbox(12, [big, e]),
		Ui.lbl("Прапор"), grid, Ui.hbox(10, [more, Ui.spacer(), go])])
	modals.push({"icon": "flag", "eyebrow": "Нова держава", "title": "Ваша держава", "content": c, "width": 520})
	e.call_deferred("grab_focus")
	e.call_deferred("select_all")


func _new_game_dialog() -> void:
	if not _args.has("seed"):   # every new game a world of its own (the same one only when asked for by --seed)
		_ng.seed = randi() % 1000000000
	var c := Ui.vbox(12)
	c.add_child(Ui.note("Ви — засновник логістичної компанії. Від однієї вантажної машини до потягів, кораблів і літаків на всіх континентах."))
	var field := func(name: String, ctl: Control) -> Control:
		var l := Ui.lbl(name)
		l.custom_minimum_size.x = 130
		return Ui.hbox(12, [l, ctl])
	var size_row: Control = field.call("Розмір мапи", Ui.seg(SIZE_N, _ng.size, func(v): _ng.size = v))
	var earth_note := Ui.note("Справжня карта світу: 119 найбільших держав з реальними назвами, населенням і рівнем розвитку, Карликові країни приєднано до сусідів.", Ui.MUTED)
	var base_row: Control = field.call("Основа", Ui.seg([["gen", "Згенерований світ"], ["blank", "Порожній океан"]], _ng.base, func(v): _ng.base = v))
	var edit_note := Ui.note("Редактор: малюй сушу й кордони держав пензлем, став міста, прокладай дороги й залізниці. «Почати гру» — і компанія стартує на твоїй мапі.", Ui.MUTED)
	var map_vis := func() -> void:
		var e: bool = _ng.map == "earth"
		size_row.visible = not e
		earth_note.visible = e
		base_row.visible = _ng.map == "edit"
		edit_note.visible = _ng.map == "edit"
	c.add_child(field.call("Світ", Ui.seg([["gen", "Згенерований"], ["earth", "Земля"], ["edit", "Редактор мапи"]], _ng.map, func(v):
		_ng.map = v
		map_vis.call())))
	c.add_child(earth_note)
	c.add_child(edit_note)
	c.add_child(base_row)
	c.add_child(size_row)
	map_vis.call()
	c.add_child(field.call("Складність", Ui.seg(DIFF_N, _ng.diff, func(v): _ng.diff = v)))
	var mode_note := Ui.note("", Ui.MUTED)
	var mode_txt := func() -> void:
		mode_note.text = {"classic": "Класичний: замовлення з біржі — окремі рейси від міста до міста.",
			"mm": "Мультимодальний: на біржі немає поділу на авто, потяги, кораблі й літаки — кожне замовлення ви берете й самі будуєте маршрут з ділянок, обираючи для кожної вид транспорту й конкретну техніку.",
			"nat": "Країна: ви — уряд однієї держави й будівельник її мереж. Податки, армія й стабільність; дипломатія, торговельні угоди й блоки; торгівля йде вашими й чужими лініями — санкції й війни її зупиняють. Усі інші держави — боти з характерами: будують свої мережі, торгують, тиснуть і воюють.",
			"inf": "Інфраструктура: ви — міжнародна інфраструктурна корпорація. Світ живе власною економікою: шахти, заводи, електростанції, ферми й міста п'яти рівнів пов'язані ланцюжками ресурсів, держави торгують тим, чого їм бракує. Знаходьте дефіцити — їх усуватимуть ваші мережі: дороги й залізниці, ЛЕП, водопроводи, трубопроводи й зв'язок.",
			"front": "Фронт (тест): один материк і війна за нього. Кожен починає з однієї клітинки — великого кристала, що набирає військо й антиматерію. Перші 30 секунд — перемир'я: усі кордони закриті стінами, кожен розширюється на своїй землі. Далі армії-потоки захоплюють чуже, а за антиматерію — нові кристали, стіни й покращення. Суперники — боти.",
			"arcade": "Аркада: одна країна, столиця — головний хаб. Замовлення йдуть з міст у хаб і з хабу в місто призначення. Прокладайте маршрути, ставте на них машини й розширюйте хаби, щоб жодне місто не почервоніло від затримок. Міста приєднуються одне за одним, замовлень дедалі більше.",
			"alt": "Альтернативний баланс — логістика промисловості. Світ відкритий одразу, без ліцензій і дозволів. Концерни мають заводи в різних країнах і на різних материках, і всі виробництва пов'язані: руда йде на комбінат, сталь — на заводи комплектуючих, двигуни — на автозавод, продукти — в розподільні центри. Біржа пропонує не разові замовлення, а контракти на потік: стільки тонн щомісяця на 3 місяці — 3 роки, розрахунок щомісяця, штраф за недовіз, розірвати можна з неустойкою. Суть — налагодити логістику: техніка, закріплена за хабом, сама збирає вантажі по окрузі на склад і везе магістралями до наступного хабу, де їх підхоплює інший транспорт. Ручні рейси й лінії за розкладом лишаються."}.get(_ng.mode, "")
	var nat_box := Ui.vbox(10)
	var front_box := Ui.vbox(10)
	c.add_child(field.call("Режим", Ui.seg([["classic", "Класичний"], ["mm", "Мультимодальний (тест)"], ["alt", "Альтернативний баланс"], ["inf", "Інфраструктура"], ["nat", "Країна"], ["arcade", "Аркада"], ["front", "Фронт (тест)"]], _ng.mode, func(v):
		_ng.mode = v
		nat_box.visible = v == "nat"
		front_box.visible = v == "front"
		mode_txt.call())))
	mode_txt.call()
	c.add_child(mode_note)
	# «Країна»: the scenario and the goal
	var scen_note := Ui.note("", Ui.MUTED)
	var scen_txt := func() -> void: scen_note.text = String(InfGov.SCEN[_ng.scen][1])
	var so := []
	for k in InfGov.SCEN:
		so.append([k, InfGov.SCEN[k][0]])
	nat_box.add_child(field.call("Сценарій", Ui.seg(so, _ng.scen, func(v):
		_ng.scen = v
		scen_txt.call())))
	scen_txt.call()
	nat_box.add_child(scen_note)
	var go_ := []
	for k in InfGov.GOALS:
		go_.append([k, InfGov.GOALS[k][0]])
	var goal_note := Ui.note("", Ui.MUTED)
	var goal_txt := func() -> void: goal_note.text = String(InfGov.GOALS[_ng.goal][1])
	nat_box.add_child(field.call("Мета", Ui.seg(go_, _ng.goal, func(v):
		_ng.goal = v
		goal_txt.call())))
	goal_txt.call()
	nat_box.add_child(goal_note)
	nat_box.visible = _ng.mode == "nat"
	c.add_child(nat_box)
	# «Фронт»: how many states at war (the player's among them)
	var pl_l := Ui.num(str(_ng.players), 15)
	pl_l.custom_minimum_size.x = 28
	pl_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pl_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var pl_step := func(d: int) -> void:
		_ng.players = clampi(int(_ng.players) + d, 2, Front.PAL.size())
		pl_l.text = str(_ng.players)
	front_box.add_child(field.call("Гравців", Ui.hbox(8, [Ui.btn("", "sm", "minus", pl_step.bind(-1)), pl_l, Ui.btn("", "sm", "plus", pl_step.bind(1)),
		Ui.label("ви й боти, від 2 до 15", 12, Ui.MUTED)])))
	front_box.visible = _ng.mode == "front"
	c.add_child(front_box)
	var seed_l := Ui.num(str(_ng.seed), 14, Ui.MUTED)
	c.add_child(field.call("Зерно світу", Ui.hbox(12, [seed_l, Ui.btn("Інше", "sm", "dice", func():
		_ng.seed = randi() % 1000000000
		seed_l.text = str(_ng.seed))])))
	var go := Ui.btn("Створити світ", "pri", "globe", func():
		modals.clear()
		_ng.roads = "fine"   # every new world has the dense road net (a loaded game keeps its own)
		_edit = {}
		_create_world())
	go.custom_minimum_size.y = 44
	c.add_child(go)
	modals.push({"icon": "globe", "eyebrow": "Нова гра", "title": "Створити гру", "content": c, "close": true})


func _settings() -> void:
	var c := SettingsPanel.new()
	c.host = self
	modals.push({"icon": "gear", "eyebrow": "Гра", "title": "Налаштування", "content": c, "close": true, "width": 760})


func in_game() -> bool:
	return session != null and session.sim != null and (hud.visible or arc_ui.visible)


## the language changed: what is drawn by hand is drawn again (the Labels and Buttons translate themselves)
func retranslate() -> void:
	if map != null:
		map.towns._content = ""
		map.towns._wc = {}
		map.overlay.dirty()
	if win.visible:
		_win_tick(true)
	if hud != null:
		hud.queue_redraw()


## the fast progress of the settings (Sim.act_fast)
func fast_mode() -> void:
	if not in_game():
		return
	_on_act(session.sim.act_fast())
	_win_tick(true)


## the test sandbox (Sim.act_sandbox): the command-line tests only
func sandbox() -> void:
	if not in_game():
		return
	_on_act(session.sim.act_sandbox())
	map.company_colors()


func apply_blur() -> void:
	Ui.set_blur(int(Settings.get_value("blur")))
	_bb.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT if Ui.blur else BackBufferCopy.COPY_MODE_DISABLED


## a graphics preset: every setting it covers at once, applied
func apply_preset(name: String) -> void:
	Settings.apply_preset(name)
	apply_video()
	apply_blur()


func open_checks() -> void:
	modals.clear()
	_toggle_checks()


func _game_menu() -> void:
	modals.push({"icon": "shield", "eyebrow": "Пауза", "title": "Меню гри", "close": true, "width": 420, "choices": [
		{"t": "Продовжити", "center": true, "f": func(): pass},
		{"t": "Зберегти гру", "center": true, "disabled": session != null and (session.arc != null or session.fr != null), "f": func(): _slots(true)},
		{"t": "Завантажити гру", "center": true, "disabled": not SaveSystem.any(), "f": func(): _slots(false)},
		{"t": "Налаштування", "center": true, "f": _settings},
		{"t": "Головне меню", "center": true, "f": func():
			_end_game()
			_show_menu()},
		{"t": "Вихід", "center": true, "f": func(): get_tree().quit()}]})


## the stages the loading screen names while the world is made (the generation is one native call: the bar
## eases towards its end and the stages follow it)
## the stages named while a saved game's world is made again
const LOAD_STEPS_SAVE := ["Читання збереження", "Відтворення рельєфу й узбережжя", "Відновлення кордонів держав", "Відновлення міст і портів",
	"Відновлення доріг і залізниць", "Відновлення компанії й автопарку", "Запікання текстур мапи", "Компіляція шейдерів"]
const LOAD_STEPS := ["Ініціалізація генератора", "Генерація рельєфу й узбережжя", "Розподіл суші та моря", "Тріангуляція сітки клітинок",
	"Векторизація кордонів держав", "Розрахунок висот і гірських хребтів", "Прокладання автомагістралей", "Трасування залізничної мережі",
	"Розміщення портів і аеропортів", "Заснування міст і сіл", "Економіка держав і ресурси", "Побудова біржі вантажів",
	"Запікання текстур мапи", "Компіляція шейдерів"]
var _load_t := 0.0


## the loading screen: the floating pictures of the menu behind (MenuBackdrop), a thin bar without a frame,
## the stage of the generation under it
func _build_loading() -> Control:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	# a veil over the pictures: the light land would swallow the thin text
	var veil := ColorRect.new()
	veil.color = Color(3 / 255.0, 6 / 255.0, 10 / 255.0, .45)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(veil)
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(c)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(460, 4)
	bar.max_value = 1.0
	bar.step = 0.0
	bar.add_theme_stylebox_override("background", Ui.box(Color(1, 1, 1, .14)))
	bar.add_theme_stylebox_override("fill", Ui.box(Ui.ACCENT))
	bar.name = "bar"
	var title := Ui.label("ГЕНЕРАЦІЯ СВІТУ", 11, Ui.FG, Ui.font("mono", 600, 2.5))
	title.name = "title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var step := Ui.label("", 12, Ui.FG, Ui.font("mono", 500))
	step.name = "step"
	step.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.add_child(Ui.vbox(12, [title, bar, step]))
	return root


func _loading_step(delta: float) -> void:
	_load_t += delta
	# eases towards 96 % in about ten seconds; the world being ready hides the screen
	var p := 0.96 * (1.0 - exp(-_load_t / 3.2))
	var bar: ProgressBar = _loading.find_child("bar", true, false)
	bar.value = p
	var steps: Array = LOAD_STEPS_SAVE if _pending != null else LOAD_STEPS
	var i := mini(int(p / 0.96 * steps.size()), steps.size() - 1)
	var nd := 1 + int(_load_t * 3) % 3
	var dots := ".".repeat(nd) + " ".repeat(3 - nd)   # a steady width: the centred line does not wobble
	(_loading.find_child("step", true, false) as Label).text = steps[i] + dots


func _create_world() -> void:
	map.detach_session()
	if menu != null:
		menu.visible = false
	_load_tok += 1
	_loading.visible = true
	_load_t = 0.0
	# a new world is generated; a saved game's world is loaded (made again from its seed and edit)
	(_loading.find_child("title", true, false) as Label).text = "ЗАВАНТАЖЕННЯ СВІТУ" if _pending != null else "ГЕНЕРАЦІЯ СВІТУ"
	MapVis.clear()   # a new world: everything shown
	GameState.reset(_ng.seed)
	_size_key = _args.get("size", "earth" if _ng.map == "earth" else _ng.size)
	if _args.has("roads"):   # test: --roads=fine
		_ng.roads = String(_args.roads)
	map.generate(_ng.seed, _size_key, _ng.roads == "fine", _pending_edit, _ng.mode == "front" or _args.get("gmode", "") == "front")
	_pending_edit = {}


var _perf_t := 0.0
var _perf_n := 0


var _live_n := 0


func _process(delta: float) -> void:
	if _args.has("perf"):
		if _args.has("perfpan") and map != null and map.camera != null:   # the camera moving: what that costs
			map.camera.tx += sin(Time.get_ticks_msec() / 900.0) * delta * map.camera.dist * .08
			map.camera.tz += cos(Time.get_ticks_msec() / 1300.0) * delta * map.camera.dist * .05
		_perf_n += 1
		_perf_t += delta
		if _perf_t >= 2.0:
			RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
			print("PERF fps %.0f · trips %d · gpu %.1f ms · process %.2f ms · draw calls %d · %s" % [_perf_n / _perf_t, session.sim.CO.get("jobs", []).size() if session != null and session.sim != null else 0, RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()), Performance.get_monitor(Performance.TIME_PROCESS) * 1000,
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Perf.report(_perf_n)])
			_perf_t = 0
			_perf_n = 0
	_live_n += 1
	if map != null and map.camera != null:
		var fo := get_viewport().gui_get_focus_owner()
		if editor == null:   # the left button drags the map everywhere but in the editor's brushes and while a road is laid
			map.camera.left_locked = map_ui != null and map_ui.road_on and not InfWorld.on(session.sim)   # «Інфраструктура»: a click lays a line, a drag moves the map
			if front_ui != null and front_ui.visible and front_ui.walling:   # «Фронт»: the left button raises walls
				map.camera.left_locked = true
		map.camera.keys_on = ((hud != null and hud.visible) or (arc_ui != null and arc_ui.visible) or (front_ui != null and front_ui.visible) or editor != null) and not modals.is_open() and not (fo is LineEdit or fo is TextEdit)
	if _live_n % 6 == 0 and win.visible and session != null and session.sim != null:
		Windows.tick_trips(session.sim, get_tree())
	_pick_process()
	Perf.begin("main._process")
	_process_t(delta)
	Perf.end("main._process")


func _process_t(delta: float) -> void:
	_pace_frames()
	if _loading.visible:
		_loading_step(delta)
	if legend != null:
		legend.sim = session.sim if session != null else null
		legend.visible = legend.sim != null
		legend.mode = map.mode
	if backdrop != null:
		backdrop.visible = (menu != null and menu.visible) or _loading.visible
	if session != null and session.sim != null:
		# decisions of the game wait for the player
		var sim := session.sim
		if sim.CO.get("sandbox", false) and sim.CO.cash < 1e11:   # the test sandbox: money without a limit
			sim.CO.cash = 1e12
		if sim.auto_choice < 0 and sim.modals.size() and not modals.is_open():
			modals.push(_decision(sim.modals.pop_front()))
		if win.visible and _live_n % 10 == 0:
			# a trip ended or began between days: the windows that list trips are built again at once
			# (and the board as soon as a vehicle comes back free: its orders can be planned again)
			var idle := 0
			for v in sim.CO.veh:
				if v.st == "idle":
					idle += 1
			var sig := [sim.CO.jobs.size(), sim.CO.get("cdel", 0), sim.CO.veh.size(), idle, sim.CO.board.size()]
			# at most every 1.5 s: with dozens of trips something changes several times a second, and building
			# the exchange (a plan per order) or a fleet of hundreds each time cost 40–150 ms
			var now_ms := Time.get_ticks_msec()
			if sig != _win_sig and hud.open_window in ["coTrips", "coFleet", "coHome", "coJobs"] and now_ms - _win_sig_t >= 1500:
				_win_dirty = true   # built again in the background, like a new day (not cleared first)
				_win_sig = sig
				_win_sig_t = now_ms
			_win_tick()
		if InfGov.on(sim):
			_nat_tick(sim)
		if sim.alt():   # «Альтернативний баланс»: the board follows the country picked on the map
			var cty: int = map_ui.sel_c if map_ui.insp_open() else -1
			var twn: int = map_ui.sel_p if map_ui.insp_open() else -1
			if cty != NetWin.cty or twn != NetWin.town:
				NetWin.cty = cty
				NetWin.town = twn
				if cty >= 0:
					sim.net_fill_cty(cty)
					map_ui.refresh()
				if win.visible and hud.open_window == "coJobs":
					_win_tick(true)
					_restore_scroll(0)
		while sim.toasts.size():
			var t: Dictionary = sim.toasts.pop_front()
			toasts.push(t.tone, t.t, t.d)
		# #toasts moves left of the card on the right
		toasts.offset_right = -(map_ui.insp_width() + 28) if map_ui.insp_open() else -14
		toasts.offset_left = toasts.offset_right - 320


## «Країна»: the fronts on the map when they move, the end of the game once, a toast for a new card
var _nat_occ := -1
var _nat_cards := 0


func _nat_tick(sim: Sim) -> void:
	var G := InfGov.of(sim)
	if map.overlay != null and map.overlay._built and not map.overlay._layers.has("regions"):   # the regions' borders (again after the map is rebuilt)
		map.overlay.set_regions(InfReg.of(sim).segs)
	var key := int(G.wver) * 1000 + int(G.m)
	if key != _nat_occ:   # the fronts moved or a month passed: the occupation, the layer's colours
		if int(G.wver) != _nat_occ / 1000:
			map.set_occupation(InfGov.occ_bytes(sim), int(sim.world_d.sqw), int(sim.world_d.sqh))
		_nat_occ = key
		if String(map.mode).begins_with("n_"):
			map.company_colors()
	if G.cards.size() > _nat_cards:
		var cd: Dictionary = G.cards[-1]
		toasts.push("warn", String(cd.t), "Рішення чекає на вас — вікно «Рішення».")
	_nat_cards = G.cards.size()
	if not G.over.is_empty() and not G.get("over_shown", false):
		G.over_shown = true
		session.set_speed(0)
		sim.modals.append({"kind": "", "title": String(G.over.t), "body": String(G.over.d), "choices": [{"t": "Грати далі", "f": func(): pass}]})


## the loading screen goes a couple of frames after the world is made: the first frames of a new world (its
## layers, the game's first moment) are heavy, and they pass under the loading screen instead of as a stall
## on the map just shown
var _load_tok := 0


func _loading_off() -> void:
	_load_tok += 1
	var tok := _load_tok
	for i in 2:
		await get_tree().process_frame
	if tok == _load_tok:
		_loading.visible = false


# ---------- the world is ready: the headquarters ----------
func _on_world(w: Dictionary) -> void:
	_loading_off()
	if editor == null and _ng.map == "edit" and not w.has("edit") and _pending == null:
		_open_editor(w)
		return
	_edit = w.get("edit", {})
	if not _edit.is_empty() and _args.has("shot"):   # test: the edited world as the game got it
		print("TEST edited world: %d states, %d towns, %d roads, %d railways, %d checkpoints, own %s" % [w.states.size(), w.board.towns.size(), w.board.roads.size(),
			w.board.railways.size(), w.board.checkpoints.size(), PackedByteArray(w.own).hex_encode().md5_text()])
	if _args.has("colors"):   # test: the state colours of the HTML version, one #rrggbb per line
		var cols := []
		for l in FileAccess.get_file_as_string(_args.colors).split("\n", false):
			cols.append(Color(l.strip_edges()))
		map.set_colors(cols)
	if session != null:
		session.queue_free()
	session = GameSession.new()
	add_child(session)
	if _args.has("diff"):   # test: the difficulty (0 — «Навчальна», with the tutorial)
		_ng.diff = int(_args.diff)
	session.begin(map.generator(), GameState.world_seed, w.states, w.board, w, _ng.diff)
	if _ng.mode == "mm" or _args.get("gmode", "") == "mm":   # the multimodal mode (test): every order is built by hand
		session.sim.CO.mm = true
	if _ng.mode == "alt" or _args.get("gmode", "") == "alt":   # the alternative balance: the network of terminals (SimNet)
		session.alt = true
	if _ng.mode == "inf" or _args.get("gmode", "") == "inf":   # «Інфраструктура»: the world's economy, the player's networks
		session.alt = true
		session.inf = true
	if _ng.mode == "nat" or _args.get("gmode", "") == "nat":   # «Країна»: «Інфраструктура» played as a state among the bots
		session.alt = true
		session.inf = true
		session.nat = true
		session.nat_scen = String(_args.get("scen", _ng.scen))
		session.nat_goal = String(_args.get("goal", _ng.goal))
	if _ng.mode == "pol" or _args.get("gmode", "") == "pol":   # «Держава»: the alternative balance and the states' economy
		session.alt = true
		session.pol = true
	if _ng.mode == "arcade" or _args.get("gmode", "") == "arcade":   # «Аркада»: a puzzle of routes in one country
		session.arcade = true
	if _ng.mode == "front" or _args.get("gmode", "") == "front":   # «Фронт» (test): a war for the land, nothing else
		session.front = true
	hud.session = session
	var loaded := _pending != null
	if loaded:
		var d: Dictionary = _pending
		_pending = null
		session.sim.load_state(d.sim)
		session.sim.auto_choice = -1
		_play(session.sim.CO.hq, false, true)
		var hp: Dictionary = session.sim.PL[session.sim.CO.hq]
		map.camera.look_at_point(Vector2(hp.x, hp.z + .3), 6.0)
		map.company_colors()
		toasts.push("good", "Гру завантажено", "%s · %s" % [session.sim.CO.name, Ui.date_str(session.sim.date)])
	if loaded:
		if _args.has("win"):
			_toggle_window(_args.win)
	elif _args.has("company") and session.front:   # test: «Фронт» from the first country offered, its capital town
		var p: Dictionary = session.sim.PL[int(_args.get("hq", str(session.choices[0].id)))]
		_play_front(int(p.cid), PolProd.tri_at(session.sim, float(p.x), float(p.z)))
		var fr: Front = session.fr
		if _args.has("frsec"):   # --frsec=N: N seconds of the war, the player played by the bot too
			fr.auto_me = true
			for k in int(float(_args.frsec) / Front.TICK):
				fr.step(Front.TICK)
				if fr.over != "":
					break
			fr.auto_me = _args.has("frauto")
		if _args.has("frplace"):   # --frplace: a city being placed
			front_ui.placing = true
		if _args.has("frsel"):   # --frsel=x,y: the capital picked, the pointer there
			front_ui._select(int(fr.F[fr.me].cap))
			var v: PackedStringArray = String(_args.frsel).split(",")
			front_ui.force_hover = Vector2(float(v[0]), float(v[1]))
		if _args.has("frarmy"):   # --frarmy: the player's first army on its way picked (none: one sent)
			if not fr.groups.any(func(G): return int(G.f) == fr.me):
				var cp := int(fr.F[fr.me].cap)
				var tg := fr._bot_target(fr.me, cp)
				if tg >= 0:
					fr._addu(cp, 60.0)
					fr.act_send(fr.me, cp, fr.cen[tg], .5)
					for k in 30:
						fr.step(Front.TICK)
			for G in fr.groups:
				if int(G.f) == fr.me:
					front_ui._select_g(int(G.id))
					session.set_speed(0)   # it stays on its way for the shot
					break
		if _args.has("frdist"):   # --frdist=D: the camera this far over the great crystal
			var c: Vector2 = fr.cen[int(fr.F[fr.me].cap)]
			map.camera.look_at_point(Vector2(c.x, c.y + .1), float(_args.frdist))
	elif _args.has("company") and session.arcade:   # test: «Аркада» in the biggest country offered, a few days played
		var big: int = session.choices[0].id
		var bn := 0
		for ch in session.choices:
			var n: int = session.sim.PL.filter(func(p): return p.cid == session.sim.PL[ch.id].cid).size()
			if n > bn:
				bn = n
				big = ch.id
		_play_arcade(big)
		modals.clear()
		var a: Arcade = session.arc
		if _args.has("arcdays"):   # --arcdays=N: the player of the tests for N days
			var T: GDScript = load("res://tests/test_arcade.gd")
			T._play(a, float(_args.arcdays))
		if _args.has("arcdraw"):   # --arcdraw: a route being drawn
			arc_ui._draw_start(a.A.hq)
			arc_ui.draft.append(a.A.towns[1])
		if _args.has("archover"):   # --archover: the card of a town
			arc_ui.force_hover = a.A.towns[1]
	elif _args.has("company"):
		var hq := int(_args.get("hq", str(session.choices[0].id))) if _args.get("hq", "") != "center" else _central_choice()
		_play(hq, true)
		if session.pol and PolProd.of(session.sim).towns.is_empty():   # test: «Держава» skips the name and the flag
			PolProd.first_town(session.sim, "Перше")
			_licence_view()
		if _args.has("infdays") and InfWorld.on(session.sim):   # test: «Інфраструктура», N days of the world's economy
			for d in int(_args.infdays):
				session.sim.co_day_begin()
				if d % 30 == 29:
					InfSim.month(session.sim)
		if _args.has("natwar") and InfGov.on(session.sim):   # test: «Країна», a war with the first neighbour
			var sm := session.sim
			for c in InfGov.of(sm).st:
				if c != InfGov.me(sm) and InfWar.has_front(sm, InfGov.me(sm), c):
					InfWar.declare(sm, InfGov.me(sm), c)
					break
			for d in int(_args.natwar):
				sm.co_day_begin()
				if d % 30 == 29:
					InfSim.month(sm)
		if _args.has("natpick"):   # test: «Країна», a state's card in «Дипломатія» (-2: the strongest neighbour)
			NatWin.pick = int(_args.natpick)
			if NatWin.pick == -2:
				for c in InfGov.of(session.sim).st:
					if c != InfGov.me(session.sim) and InfWar.has_front(session.sim, InfGov.me(session.sim), c):
						NatWin.pick = c
						break
		if _args.has("infrig") and InfWorld.on(session.sim):   # test: an oil platform, a pipeline on the sea bottom to the shore
			var sm := session.sim
			var I := InfWorld.of(sm)
			var rig: Dictionary = I.ents.filter(func(e): return e.k == "oil_rig")[0]
			var ct: Dictionary = I.cities[int(rig.city)]
			InfRoads.act_run(sm, InfRoads.route(sm, InfRoads.city_node(sm, ct), InfRoads.ent_node(sm, rig), "oil"), "oil")
			for d in 5:
				sm.co_day_begin()
			map.camera.look_at_point(Vector2((rig.x + ct.x) / 2.0, (rig.z + ct.z) / 2.0), float(_args.infrig))
			map_ui.show_inf("ent", int(rig.id))
		if _args.has("infplay") and InfWorld.on(session.sim):   # test: a town joined to the nearest makers of what it needs (and their workers), 40 days on; the busiest line's card
			var sm := session.sim
			var I := InfWorld.of(sm)
			sm.CO.cash = 4e8
			var big: Array = I.cities.filter(func(c): return int(c.lvl) == 2)
			var ct: Dictionary = big[int(_args.infplay) % big.size()]
			var a := InfRoads.city_node(sm, ct)
			var done := {}
			for r in ct.nd:
				var nk := InfSim.net_of(r)
				if nk == "local":
					continue
				var best: Dictionary = {}
				var bd := INF
				for e in I.ents:
					if not e.get("in", false) and InfData.FAC[e.k].out.has(r):
						var d := Vector2(e.x - ct.x, e.z - ct.z).length()
						if d < bd:
							bd = d
							best = e
				if best.is_empty() or bd * InfWorld.KM_U > 250:
					continue
				var b := InfRoads.ent_node(sm, best)
				for k2 in [nk, "pass"]:
					if not done.has("%s|%s" % [b, k2]):
						done["%s|%s" % [b, k2]] = true
						InfRoads.act_run(sm, InfRoads.route(sm, a, b, k2), k2)
			for d in 40:
				sm.co_day_begin()
				if d % 30 == 29:
					sm.co_month()
			var top := ["", "", -1.0]
			for kind in InfRoads.ORDER:
				if kind == "pass":
					continue
				for sg in InfFlow.segs(sm, I, kind):
					var inf := InfFlow.seg_info(sm, I, kind, sg)
					if float(inf.rev) > float(top[2]):
						top = [kind, sg.e[0], float(inf.rev)]
			map.camera.look_at_point(Vector2(ct.x, ct.z + .1), float(_args.get("infzoom", 4)))
			if top[0] != "":
				MapVis.set_inf_net(String(top[0]))
				map_ui.show_inf_line(String(top[0]), String(top[1]))
		if _args.has("infroad") and InfWorld.on(session.sim):   # test: roads from a big town to the enterprises near it, the tool on
			var sm := session.sim
			var I := InfWorld.of(sm)
			var big: Array = I.cities.filter(func(c): return int(c.lvl) >= 2)
			big.sort_custom(func(a, b): return I.ents.filter(func(e): return not e.get("in", false) and int(e.city) == int(a.id)).size() > I.ents.filter(func(e): return not e.get("in", false) and int(e.city) == int(b.id)).size())
			var ct: Dictionary = big[0]
			var near: Array = I.ents.filter(func(e): return not e.get("in", false) and int(e.city) == int(ct.id) and Vector2(e.x - ct.x, e.z - ct.z).length() > .1)
			near.sort_custom(func(a, b): return Vector2(a.x - ct.x, a.z - ct.z).length() < Vector2(b.x - ct.x, b.z - ct.z).length())
			var a := InfRoads.city_node(sm, ct)
			for e in near.slice(0, mini(2, near.size())):   # a road, and a power line and the fibre along it
				for nk in ["road", "power", "gas", "net"]:
					InfRoads.act_run(sm, InfRoads.route(sm, a, InfRoads.ent_node(sm, e), nk), nk)
			for d in 10:
				sm.co_day_begin()
			map.camera.look_at_point(Vector2(ct.x, ct.z), float(_args.infroad))
			if near.size() > 2:
				map_ui.road_start(a, "gas")
				map_ui.road_hover_at(InfRoads.ent_node(sm, near[2]))
			if _args.has("infnet"):   # test: a network's layer, the tool off
				map_ui.road_stop()
				MapVis.set_inf_net(String(_args.infnet))
			if _args.has("infdel") and near.size():   # test: taking a line down — the stretch under the pointer
				map_ui.road_stop()
				var wn := InfRoads.route(sm, a, InfRoads.ent_node(sm, near[near.size() - 1]), "water")   # a water main of the player's to the farthest
				sm.CO.cash = float(sm.CO.cash) + 5e8
				print("TEST infdel: ", InfRoads.act_run(sm, wn, "water").get("cost", -1), " steps ", wn.size())
				map_ui.road_del = true
				map_ui.road_start(a, "water")
				map_ui.hover_pin = (Vector2(wn[wn.size() / 2]) + Vector2(wn[wn.size() / 2 - 1])) / 2.0
			if _args.has("infcity"):   # test: the settlement's window
				map_ui.road_stop()
				map_ui.show_inf("city", int(ct.id))
			if _args.has("infline"):   # test: a line's card (of the kind given), its network's layer
				map_ui.road_stop()
				var lk := String(_args.infline)
				var E := InfRoads.edges(I, lk)
				if E.size():
					MapVis.set_inf_net(lk)
					map_ui.show_inf_line(lk, String(E.keys()[0]))
			if _args.has("night"):   # test: deep night, the towns' lights
				Settings.set_value("daynight", true)
				map.night_hour = 23.0
		if _args.has("infctr") and InfWorld.on(session.sim):   # test: contracts taken (a line to order built), the window, a target on the map
			var sm := session.sim
			var I := InfWorld.of(sm)
			var built: Dictionary = {}
			for x in InfCtr.offers(I).duplicate():
				if InfCtr.taken(I).size() >= 3:
					break
				InfCtr.act_take(sm, int(x.id))
				if x.k == "link" and built.is_empty():
					var e: Dictionary = InfSim._ent(I, int(x.ent))
					InfRoads.act_run(sm, InfRoads.route(sm, InfRoads.city_node(sm, I.cities[int(e.city)]), InfRoads.ent_node(sm, e), x.net), x.net)
					built = e
			for d in 3:
				sm.co_day_begin()
			var t: Array = InfCtr.taken(I)
			if not t.is_empty() and t[0].has("ent"):
				var e: Dictionary = InfSim._ent(I, int(t[0].ent))
				map.camera.look_at_point(Vector2(e.x, e.z), float(_args.infctr))
				map_ui.show_inf("ent", int(e.id))
			elif not t.is_empty():
				var c: Dictionary = I.cities[int(t[0].city)]
				map.camera.look_at_point(Vector2(c.x, c.z), float(_args.infctr))
			if _args.has("ctrwin"):
				_toggle_window("infCtr")
		if _args.has("polmonths") and session.sim.CO.has("pol") and not InfWorld.on(session.sim):   # test: «Держава», a few months of the economy
			for i in int(_args.polmonths):
				PolDip.month(session.sim)
				PolEcon.month(session.sim)
				Polity.month(session.sim)
				PolWar.month(session.sim)
				PolTech.month(session.sim)
				PolEvents.month(session.sim)
			if _args.has("polwar"):   # test: a war on the weakest neighbour with no allies, a few months of it
				var sim := session.sim
				var me := int(sim.CO.pol.me)
				var nbs: Array = Array(Polity.geo(sim)[me].neighbors).filter(func(c): return PolWar._defenders(sim, me, c).is_empty())
				nbs.sort_custom(func(a, b): return PolWar.power(sim, a) < PolWar.power(sim, b))
				if nbs.size():
					for u in PolWar.army(sim, me).units:
						u.men *= 5.0
						u.eq *= 5.0
					PolEcon.me_ec(sim).stock.fuel += 1e5
					PolEcon.me_ec(sim).stock.food += 1e5
					PolWar.act_declare(sim, nbs[0], "claim")
					for i in int(_args.polwar):
						PolDip.month(sim)
						PolEcon.month(sim)
						Polity.month(sim)
						PolWar.month(sim)
				_licence_view()
			if _args.has("polprod"):   # test: lumberjacks, a road laid to the nearest forest and joined; a few days
				var sm := session.sim
				var me := int(sm.CO.pol.me)
				var P := PolProd.of(sm)
				var t: Dictionary = P.towns[0]
				PolTech.st(sm).pts = 200.0
				P.stock.wood = 200.0
				P.stock.stone = 60.0
				P.stock.clay = 60.0
				P.stock.rope = 20.0
				P.stock.tools = 10.0
				for id in ["1ind1", "1soc1", "1agr1", "1en1"]:
					PolTech.act_research(sm, id)
				PolProd.quick_build(sm, t.id, "woodcut")
				PolProd.quick_build(sm, t.id, "house")
				PolProd.quick_build(sm, t.id, "farm")
				for pair in [["woodcut", "wood"], ["farm", "soil"]]:
					var f: Variant = null
					for x in P.facs:
						if x.k == pair[0]:
							f = x
					var ds: Array = P.deps.filter(func(d): return d.cid == me and d.r == pair[1])
					ds.sort_custom(func(a, b): return Vector2(a.x - t.x, a.z - t.z).length() < Vector2(b.x - t.x, b.z - t.z).length())
					if f != null and ds.size():
						PolProd.act_run(sm, PolProd.lattice_path(sm, PolProd.town_rnode(t), PolProd.dep_node(sm, ds[0])))
						PolProd.act_link(sm, ds[0].id, f.id)
				for i in 20:
					PolProd.day(sm)
				if _args.polprod == "town":
					map_ui.show_pol_town(t.id)
				elif _args.polprod == "node":
					map_ui.show_pol_node(Vector2i(t.i + 5, t.j + 3))
				elif _args.polprod == "craft":
					map_ui.show_pol_town(t.id)
					var key := PolProd.build_key(t.id, "toolshop")
					PolProd.act_fill(sm, key, PolProd.FAC.toolshop.recipe, 0)
					PolProd.act_fill(sm, key, PolProd.FAC.toolshop.recipe, 2)
					map_ui._craft_build(t.id, "toolshop")
				elif _args.polprod == "craft9" or _args.polprod == "craft7":
					var f9: Dictionary = P.facs[0]
					f9.lvl = 7 if _args.polprod == "craft9" else 4
					P.stock.planks = 100.0
					map_ui._craft_upgrade(f9.id)
				elif _args.polprod == "road":
					var tn := PolProd.town_rnode(t)
					map_ui.road_start(tn)
					map_ui.road_to(tn + Vector2i(-6, -4))
					map_ui.road_hover_at(tn + Vector2i(-13, -9))
			if _args.has("poltree"):   # test: the window «Держава» with the tree of development open
				PolWin.tree_open = true
			if _args.has("dippick"):   # test: the treaties the picked state would sign
				PolWin.dpick = int(_args.dippick)
			if _args.has("bloc"):   # test: the player's own bloc with a vote open
				PolDip.act_create(session.sim, "Північна співдружність", "econ")
				var A: Dictionary = PolDip.ally_of(session.sim, int(session.sim.CO.pol.me))
				for c in session.sim.states.size():
					if PolDip.rel(session.sim, int(session.sim.CO.pol.me), c) > 20 and PolDip.ally_of(session.sim, c) == null and A.members.size() < 3:
						A.members.append(c)
				PolDip.act_vote_open(session.sim, A.id, "sanction", A.members[0] ^ 1)
		if _args.has("tier"):   # test: the company with this licence (what the map opens)
			session.sim.CO.tier = int(_args.tier)
			_licence_view()
		if _args.has("demo"):
			session.demo_fleet()
			map.company_colors()
		if _args.has("stress"):   # test: a big company — every vehicle, the dispatcher sends what it can
			sandbox()
			var CO: Dictionary = session.sim.CO
			if not CO.mgr.has("cto") and CO.cand.has("cto"):
				CO.mgr.cto = CO.cand.cto[0].duplicate()
			CO.auto = true
			if _args.has("hubs"):   # --hubs=N: a hub network of N cities (the biggest ones it may open)
				var sm := session.sim
				var ps: Array = sm.PL.filter(func(p): return sm.hub_at(p.id) == null and sm.co_scope(p))
				ps.sort_custom(func(a, b): return a.pop > b.pop)
				for p in ps.slice(0, maxi(0, int(_args.hubs) - CO.hubs.size())):
					CO.cash = maxf(CO.cash, sm.hub_cost(p) * 2)
					sm.act_hub(p.id, false)
		if _args.has("closecty"):   # test: the headquarters' country closes its borders (the red lines)
			var sm := session.sim
			sm.CO.cls.append({"id": sm.CO.uid, "kind": "cty", "a": sm.PL[sm.CO.hq].cid, "why": "Test", "until": sm.co_now() + 30})
			sm.CO.uid += 1
			sm.inc_changed()
			sm.inc_blk()
		if _args.has("fast"):   # test: the fast progress of the settings
			fast_mode()
		if _args.get("plan", "") == "mm":   # test: the orders stay on the board for the player
			session.sim.CO.auto = false
		if _args.has("days") and _args.has("netbot") and session.sim.alt():   # test: the network played by NetBot
			var sm := session.sim
			for d in int(_args.days):
				NetBot.policy(sm)
				for f in 8:
					sm.co_frame(f / 8.0)
				sm.co_day()
			if _args.netbot != "true":   # --netbot=N: a few more orders taken, the trips of today under way
				for i in int(_args.netbot):
					NetBot.policy(sm, false)
			map.company_colors()
		elif _args.has("days") and _args.has("indbot") and NetInd.on(session.sim):   # test: the industry contracts played by the bot
			var sm := session.sim
			for d in int(_args.days):
				if d % 5 == 0:
					NetInd.bot(sm)
				for f in 8:
					sm.co_frame(f / 8.0)
				sm.co_day()
			if _args.has("ionce"):   # --ionce: the one-offs on the exchange taken, waiting at their senders
				for O in NetInd.of(sm).off.filter(func(O): return O.get("once") and NetInd.why(sm, O) == "").slice(0, 2):
					NetInd.take(sm, int(O.id))
			map.company_colors()
		elif _args.has("days"):
			session.run_days(int(_args.days))
		if _args.has("vehx") and session.sim.CO.get("jobs", []).size():   # benchmark: the trips under way copied up to N, spread along their routes
			var sm := session.sim
			var js: Array = sm.CO.jobs.duplicate()
			var rng := RandomNumberGenerator.new()
			rng.seed = 7
			var i := 0
			while sm.CO.jobs.size() < int(_args.vehx):
				var j: Dictionary = js[i % js.size()].duplicate()
				j.t0 = float(j.t0) - rng.randf() * float(j.get("tot", j.tl)) * .9
				j.hold = 0
				sm.CO.jobs.append(j)
				i += 1
		if _args.has("rivals") and session.sim.alt():   # benchmark: the other carriers grown to N terminals in all
			var sm := session.sim
			var R := Mulberry.new(99)
			var cs: Array = sm.rivals()
			var i := 0
			while NetLayer._rival_n(sm) < int(_args.rivals) and i < 100000:
				sm._rival_grow(cs[i % cs.size()], R)
				i += 1
		if _args.has("cty") and session.sim.CO.hq != null:   # test: a country's card (--cty=hq: the headquarters')
			map_ui.show_country(int(session.sim.PL[session.sim.CO.hq].cid) if String(_args.cty) == "hq" else int(_args.cty))
		if _args.has("indplan") and NetInd.on(session.sim):   # test: a contract taken with no run laid yet; --ifilt=K: the exchange's group
			var sm := session.sim
			var av: Array = NetInd.of(sm).off.filter(func(O): return NetInd.why(sm, O) == "" and not O.get("once"))
			if av.size():
				NetInd.take(sm, int(av[0].id))
		if _args.has("ctrmap") and NetInd.on(session.sim) and NetInd.of(session.sim).ctr.size():   # test: a contract's route laid on the map
			var sm := session.sim
			var C0: Dictionary = NetInd.of(sm).ctr.back()
			var hq0: int = sm.CO.hq
			var wy: Array = ([C0.from] if int(C0.from) != hq0 else []) + [C0.to] + ([hq0] if int(C0.to) != hq0 else [])
			_net_dialog("route", {"a": hq0, "ctr": int(C0.id), "way": wy if String(_args.ctrmap) == "way" else []})
		if _args.has("ctrauto") and NetInd.on(session.sim) and NetInd.of(session.sim).ctr.size():   # test: a contract's vehicle on «Автоматичне відправлення»
			var sm := session.sim
			var C1: Dictionary = NetInd.of(sm).ctr[0]
			for R in NetRoutes.all(sm):
				if NetRoutes.chain(sm, int(C1.from), int(C1.to), [R]).size():
					R.ctr = int(C1.id)
					R.vid = int(sm.CO.veh[0].id)
			NetInd.set_auto(sm, int(C1.id), true)
		if _args.has("ifilt"):
			wins.st.ifilt = String(_args.ifilt)
		if _args.has("indshow") and NetInd.on(session.sim) and NetInd.of(session.sim).off.size():   # test: an offer's towns on the map
			var O0: Dictionary = NetInd.of(session.sim).off[int(_args.indshow)]
			map_ui.show_order({"id": -2000000 - int(O0.id), "from": O0.from, "to": O0.to, "ioff": int(O0.id)})
		if _args.has("natsite") and InfGov.on(session.sim):   # test: «Країна» lines being built (InfBuild), a few days on
			var sm := session.sim
			var I := InfWorld.of(sm)
			var k: String = String(_args.natsite)
			var c0 := InfGov.me(sm)
			var cts: Array = I.cities.filter(func(ct): return int(ct.cid) == c0)
			var laid := 0
			for i in range(1, cts.size()):
				var ns: Array = InfRoads.route(sm, InfRoads.city_node(sm, cts[0]), InfRoads.city_node(sm, cts[i]), k)
				if ns.size() >= 4 and InfRoads.check(sm, ns, k)[3] == "":
					InfRoads.act_run(sm, ns, k)
					laid += 1
					I.day = int(I.day) + 1   # the next is a project of its own
					if laid >= 3:
						break
			I.day = int(I.day) - laid
			MapVis.set_inf_net(k)
			session.run_days(int(_args.get("natdays", "12")))
			print("TEST natsite: %d projects of %s" % [InfBuild.of_state(sm, c0).size(), k])
		if _args.has("natbuild") and InfGov.on(session.sim):   # test: «Країна» from scratch — the player orders a few works, days on
			var sm := session.sim
			var I := InfWorld.of(sm)
			var c0 := InfGov.me(sm)
			var cts: Array = I.cities.filter(func(ct): return int(ct.cid) == c0)
			cts.sort_custom(func(a, b): return float(a.pop) > float(b.pop))
			InfWin.city_pick = int(cts[0].id)
			var res := [InfEnt.order(sm, c0, "solar", int(cts[0].id)), InfEnt.order(sm, c0, "pump", int(cts[0].id))]
			for k in ["grain_farm", "forestry", "stone_q"]:
				for d in I.deps:
					if InfEnt.err_dep(sm, c0, d, k) == "":
						res.append(InfEnt.order(sm, c0, k, -1, int(d.id)))
						break
			session.run_days(int(_args.get("natdays", "12")))
			if _args.natbuild == "grain":
				res.append(InfEnt.order(sm, c0, "grain_mill", int(cts[0].id)))
			print("TEST natbuild: ", res.map(func(r): return r.get("t", "")), " ents ", I.ents.filter(func(e): return int(e.cid) == c0).size())
			if _args.has("infzoom"):
				map.camera.look_at_point(Vector2(cts[0].x, cts[0].z + .1), float(_args.infzoom))
				map.camera.tx = map.camera.ttx
				map.camera.tz = map.camera.ttz
				map.camera.dist = map.camera.tdist
		if _args.has("maplayer"):   # test: the map's layer (--maplayer=res)
			hud.mode_changed.emit(String(_args.maplayer))
		session.set_speed(int(_args.get("speed", "0")))
		if _args.get("select", "") == "net" and session.sim.alt():   # test: the day goes on until a run of the network is on the road
			var sm := session.sim
			for f in 16:
				if sm.CO.jobs.any(func(x): return x.get("net") != null and x.vids.size()):
					break
				sm.co_frame(minf(.99, sm.co_now() - sm.day + 1 / 16.0))
		if _args.has("select") and session.sim.CO.jobs.size():
			var js: Array = session.sim.CO.jobs.filter(func(x): return not x.get("ret") and (String(_args.select) in ["", "true"] or x.mode == _args.select or (_args.select == "net" and x.get("net") != null and x.vids.size())))
			map_ui.select_job(js[0] if js.size() else session.sim.CO.jobs[0], true)
		if _args.has("plan"):
			if _args.plan == "road" and _args.has("sandbox"):   # test: plenty of vehicles and every licence first
				sandbox()
				for i in 3:
					session.sim.co_board_day()
			var ks: Array = session.sim.CO.board.filter(func(x): return session.sim.co_plan(x).ok)
			if _args.plan == "multi":   # test: a multi-drop flight, landings in the most urgent order
				ks = session.sim.CO.board.filter(func(x): return x.get("multi") != null)
				print("TEST multi orders on the board: %d of %d" % [ks.size(), session.sim.CO.board.size()])
			if _args.plan == "road":   # test: an order whose road crosses a toll motorway or a ban, its leg laid
				var sm := session.sim
				ks = ks.filter(func(x):
					if x.mode != "road" or x.get("legs"):
						return false
					var ri := sm.road_info(sm.co_route("road", x.from, x.to))
					return ri.toll > 0 or ri.ban > 0)
			if _args.plan == "fuel":   # test: a road order the tank does not last for (the longest road order otherwise)
				var sm := session.sim
				if _args.has("fuellow"):   # the truck stands in a town of no hub with little in its tank
					for v in sm.CO.veh:
						if GameData.TANK.has(v.t):
							for p in sm.PL:
								if p.cid == sm.PL[sm.CO.hq].cid and p.id != sm.CO.hq:
									v.loc = p.id
									break
							v.idle0 = sm.co_now()
							v.fl = sm.tank(v.t) * .2
				var rk := ks.filter(func(x): return x.mode == "road" and not x.get("legs"))
				var dry := rk.filter(func(x):
					var fr: Variant = sm.fuel_plan(x, sm.co_plan(x))
					return fr != null and fr.dry > 0)
				rk.sort_custom(func(a, b): return a.len > b.len)
				ks = dry if dry.size() else rk
			if _args.plan == "mm":   # test: the multimodal mode, a road leg straight to the end, its vehicle list open
				ks = session.sim.CO.board.filter(func(x): return not x.get("multi"))
				var sm0 := session.sim
				var hc: int = sm0.board.comp[sm0.PL[sm0.CO.hq].node]
				ks = ks.filter(func(x): return sm0.board.comp[sm0.PL[x.from].node] == hc and sm0.board.comp[sm0.PL[x.to].node] == hc)
				ks.sort_custom(func(a, b): return a.tons < b.tons)   # the lightest on the home land: a single truck takes it
			if ks.size():
				_plan(ks[0])
				if _args.plan == "mm":
					planner.mode = "road"
					planner.add(ks[0].to)
					planner._pick_leg = 0
					if _args.has("plango"):   # test: the first vehicle that holds the load carries the leg
						var c0: Dictionary = planner.sim.lp_calc(planner.LP).legs[0]
						for v in planner._leg_cands(c0):   # the first one that can really take it
							planner.LP.vehs[0] = v.id
							var C1: Dictionary = planner.sim.lp_calc(planner.LP)
							if planner.sim.lp_block(planner.LP, C1) == null:
								print("TEST mm: leg 0 by vehicle %d (%s at %s, %s), lead %.2f" % [v.id, v.t, session.sim.PL[v.loc].name, v.st, C1.legs[0].P.lead])
								break
							planner.LP.vehs.erase(0)
					planner._panel_build()
				if _args.plan == "auto":
					planner.auto_use()
				elif _args.plan == "dest":   # test: a click on the destination, as a player would
					planner.add(planner.LP.k.to)
				elif _args.plan == "multi":
					planner.order("urg")
				if _args.has("plango"):   # test: press «Відправити» a moment later
					get_tree().create_timer(1.0).timeout.connect(func():
						var t := Time.get_ticks_usec()
						planner.go()
						print("PERF plan go %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
						for j in session.sim.CO.jobs:
							if j.get("lp") and j.lp.plan.get("vehs") != null:
								print("TEST mm: job %s → %s by %s, lead %.2f" % [session.sim.PL[j.k.from].name, session.sim.PL[j.k.to].name, j.vids, j.lead]))
				elif _args.plan == "fuel":
					var sm := session.sim
					var k0: Dictionary = ks[0]
					planner.LP.pts = [k0.from, k0.to]
					planner.LP.modes = ["road"]
					if _args.has("fuelstop"):   # a stop at the station of the way nearest its middle
						var r: Dictionary = sm.co_route("road", k0.from, k0.to)
						var on := []
						for i in range(0, r.p.size(), 2):
							var nv := sm.node_at(r.p[i], r.p[i + 1])
							if sm.fst_at.has(nv) and nv != sm.PL[k0.from].node and nv != sm.PL[k0.to].node:
								on.append(sm.fst_at[nv])
						if on.size():
							var f: Dictionary = sm.fst[on[on.size() / 2]]
							planner.LP.pts = [k0.from, {"v": f.v, "x": f.x, "z": f.z}, k0.to]
							planner.LP.modes = ["road", "road"]
					if _args.has("fuel0"):   # and a full tank where the truck stands before it leaves
						planner.LP.fuel0 = true
					var A: Dictionary = sm.PL[k0.from]
					var B: Dictionary = sm.PL[k0.to]
					map.camera.look_at_point(Vector2((A.x + B.x) / 2, (A.z + B.z) / 2), clampf(Vector2(A.x - B.x, A.z - B.z).length() * .9, 3.5, 8.5))
					map.camera.tx = map.camera.ttx
					map.camera.tz = map.camera.ttz
					map.camera.dist = map.camera.tdist
					planner._panel_build()
				elif _args.plan == "road":
					planner.LP.pts = [ks[0].from, ks[0].to]
					planner.LP.modes = ["road"]
					if _args.has("av"):
						planner.LP.av = String(_args.av).replace("+", ",")
					planner._panel_build()
		if _args.has("reroute"):
			session.sim.CO.xp = 1e6
			var js: Array = session.sim.CO.jobs.filter(func(x): return session.sim.sr_ok(x) and x.mode == _args.reroute)
			if js.size():
				_reroute(js[0])
		if _args.has("place"):
			map_ui.show_place(session.sim.CO.hq if _args.place == "hq" else int(_args.place))
		if _args.has("country"):
			var cc := int(_args.country)
			if _args.country == "nb":   # test: the nearest foreign country (its card, the board filtered by it)
				var hp: Dictionary = session.sim.hq_p()
				var bd := 1e9
				for p in session.sim.PL:
					var dd := Vector2(p.x - hp.x, p.z - hp.z).length()
					if p.cid != hp.cid and p.land == hp.land and dd < bd:
						bd = dd
						cc = p.cid
			map_ui.show_country(cc)
		if _args.has("win"):
			_toggle_window(_args.win)
			if _args.has("countryhubs"):   # test: the cities of a country, from «Відкрити хаб у країні»
				wins.country_hubs.emit(session.sim.PL[session.sim.CO.hq].cid)
		if _args.has("netwait"):   # test: orders taken, their cargo waiting at the shippers' (the boxes on the map)
			var nb: Array = session.sim.CO.board.duplicate()
			nb.sort_custom(func(a, b): return a.id > b.id)   # the newest: the top of the board
			for k in nb.slice(0, int(_args.netwait)):
				session.sim.net_accept(k)
			if win.visible:
				_win_tick(true)
		if _args.has("netind"):   # test: the sea licence and permits, a board with refineries and shiploads
			var sm := session.sim
			sm.CO.tier = 6
			sm.CO.perm = {"adr": {"until": 1e9}, "imdg": {"until": 1e9}}
			sm.CO.board = []
			for i in 60:
				var k: Variant = sm.co_gen()
				if k != null and (k.get("sea") or k.get("refy")) and sm.CO.board.size() < 8:
					sm.CO.board.append(k)
			if win.visible:
				_win_tick(true)
		if _args.has("ctrdemo"):   # test: two good clients — one offers a contract, one has signed
			var sm := session.sim
			var ks: Array = sm.CO.board.filter(func(x): return x.get("fs"))
			for i in mini(2, ks.size()):
				var k: Dictionary = ks[i]
				var key := SimNet.firm_key(k.from, k.fs)
				sm._nets().firms[key] = {"n": k.fs, "at": k.from, "ok": 15, "late": 0, "off": -999.0, "lanes": {str(k.to): {"n": 15, "pay": k.pay * 15, "tons": k.tons * 15, "cg": {k.cg: 15}}},
					"need": 7, "rmin": 1.0, "good": 15, "dmg": 0}
				if i == 0:
					sm._offer(sm.ctr_terms(key))
				else:
					sm.act_ctr_ask(k.from, k.fs)
			if win.visible:
				_win_tick(true)
		if _args.has("netdlg"):   # test: a run dialog of the network (round / trunk / pick)
			var sm := session.sim
			if _args.has("netacc"):   # --netacc=N: N orders taken into the network first, some brought to the hub
				for k in sm.CO.board.slice(0, int(_args.netacc)):
					sm.net_accept(k)
				for c in sm.CO.net.cs.slice(0, 3 if _args.netdlg != "trunk" else 99):
					c.at = sm.CO.hq
					c.st = "ready"
			match String(_args.netdlg):
				"pick":
					var wt: Array = sm.CO.net.cs.filter(func(c): return c.st == "wait" and c.run < 0)
					if wt.size():   # as «Забрати» does: the route panel from the headquarters
						var c0: Dictionary = wt[0]
						_net_dialog("route", {"a": sm.CO.hq, "focus": c0.id})
				"manage":   # --gpick: «Гараж» with the list of vehicles to pin open
					_net_dialog("manage", {"a": sm.CO.hq, "pick": _args.has("gpick")})
				"term", "assign", "edit":   # the terminal's window: --netdlg=assign a run on, edit a run being laid
					var hq0: int = sm.CO.hq
					if NetInd.on(sm):   # a shipment of every contract now: cargo to show
						for C in NetInd.of(sm).ctr:
							C.next = sm.day
						NetInd.day(sm)
					var L: Array = sm.CO.net.cs.filter(func(c): return c.run < 0 and c.st != "done" and c.st != "move" and c.k.to != hq0)
					for c in L.slice(0, 4):
						c.at = hq0
						c.st = "ready"
					_net_dialog("term", {"a": hq0})
					if _args.netdlg != "term" and L.size():
						var c0: Dictionary = L[0]
						var nx: Variant = sm.net_next(c0)
						var to: int = int(nx.b) if nx != null and nx.m == "road" else int(c0.k.to)
						var R := {"id": -1, "m": "road", "stops": [hq0, to, hq0], "act": ["load", "both", "unload"]}
						if _args.netdlg == "assign":
							print("TEST term route: ", NetRoutes.save(sm, R))
							_tw.s.cs = c0.id
						else:
							_tw.s.ed = R
						_tw.redraw_cb.call()
				"trunk", "route":
					var ta := {"a": sm.CO.hq}
					if _args.has("netempty"):   # test: a route from the headquarters that only picks up on the way
						for c in sm.CO.net.cs:
							c.at = c.k.from
							c.st = "wait"
						sm.CO.net.cs = sm.CO.net.cs.filter(func(c): return c.at != sm.CO.hq)
						var wt: Array = sm.CO.net.cs.filter(func(c): return c.st == "wait")
						if wt.size():   # --netempty=pick: only where it is picked up
							ta.way = [wt[0].at] if String(_args.netempty) == "pick" else [wt[0].at, wt[0].k.to]
					if _args.has("netvat") and ta.has("way"):   # --netvat: the trucks stand where the cargo waits, the route goes on from there
						var c0: Variant = sm.CO.net.cs.filter(func(c): return c.at == ta.way[0])[0]
						for v in sm.CO.veh:
							if v.st == "idle":
								v.loc = c0.at
						ta.way = [c0.k.to]
						ta.focus = c0.id
					if _args.has("netfar"):   # --netfar: the free trucks stand in another town, not at the hub
						var w0: int = ta.way[0] if ta.has("way") else sm.CO.hq
						var far: Array = sm.PL.filter(func(p): return p.id != sm.CO.hq and not ta.get("way", []).has(p.id) and p.cid == sm.PL[sm.CO.hq].cid and sm.co_route("road", p.id, w0) != null)
						for v in sm.CO.veh:
							if far.size() and v.st == "idle":
								v.loc = far[0].id
					if _args.has("netway"):   # --netway=N: a truck and N stops the player put in
						sm.CO.veh.push_front({"id": sm.CO.uid, "t": "truck", "loc": sm.CO.hq, "st": "idle", "cond": 100.0, "km": 0.0})
						sm.CO.uid += 1
						sm.CO.staff.driver += 1
						var way := sm.net_way_auto(sm.CO.hq, [], "road", false)
						while way.size() < int(_args.netway):
							var cs: Array = sm.net_way_cands(sm.CO.hq, way, "road", false).filter(func(x): return x.to > 0)
							if cs.is_empty():
								break
							way = cs[0].way
						ta.way = way
						if _args.has("netvia") and way.size():   # --netvia: a road point aside of the first leg
							var A_: Dictionary = sm.PL[sm.CO.hq]
							var B_: Dictionary = sm.PL[way[0]]
							var k_ := float(_args.netvia) if _args.netvia != "true" else .35
							var mx: float = (A_.x + B_.x) / 2 + (B_.z - A_.z) * k_
							var mz: float = (A_.z + B_.z) / 2 - (B_.x - A_.x) * k_
							var Bd: Dictionary = sm.board
							var best := -1
							var bd := 1e9
							for v in Bd.bits.size():
								if Bd.bits[v] != 0:
									var px: float = -Bd.wx / 2 + (v % Bd.nx) * Bd.st
									var pz: float = -Bd.wz / 2 + (v / Bd.nx) * Bd.st
									var d := Vector2(px - mx, pz - mz).length()
									if d < bd:
										bd = d
										best = v
							ta.way = [{"v": best, "x": -Bd.wx / 2 + (best % Bd.nx) * Bd.st, "z": -Bd.wz / 2 + (best / Bd.nx) * Bd.st}] + way
						for c in sm.CO.net.cs:   # the order the panel was opened for, as from «Прийняті вантажі»
							if c.at == sm.CO.hq and c.run < 0 and way.has(c.k.to):
								ta.focus = c.id
								break
					if _args.has("netchain"):   # test: a route of two legs — to a hub between, then on to the cargo's town
						var h0: int = sm.CO.hq
						sm.CO.tier = maxi(sm.CO.tier, 4)   # abroad too: a station or an airport within reach
						var cg: Variant = null
						var T := -1
						for c in sm.CO.net.cs:
							var X: Dictionary = sm.PL[c.k.to]
							if X.id == h0:
								continue
							for p in sm.PL:
								if p.id != h0 and p.id != X.id and (p.rail or p.air) and sm.co_route("road", h0, p.id) != null:
									cg = c
									T = p.id
									break
							if cg != null:
								break
						if cg != null:
							if sm.n_kind(T) == "":
								sm.CO.hubs.append({"pid": T, "lvl": 1, "share": .04, "mk": 0})
							sm.CO.veh.push_front({"id": sm.CO.uid, "t": "truck", "loc": h0, "st": "idle", "cond": 100.0, "km": 0.0})
							sm.CO.uid += 1
							sm.CO.veh.push_back({"id": sm.CO.uid, "t": "truck", "loc": h0, "st": "idle", "cond": 100.0, "km": 0.0})
							sm.CO.uid += 1
							sm.CO.staff.driver += 2
							cg.at = h0
							cg.st = "wait"   # picked up here: the route takes it on to the hub between
							ta = {"a": h0, "way": [T], "focus": cg.id}
							_net_dialog("route", ta)
							await get_tree().process_frame
							var left := []
							for row in netp._C.get("rows", []):
								if not row.dest and row.off == netp._spec.stops.size() - 1:
									left.append(row.c.id)
							var m2 := "rail" if sm.PL[T].rail else "air"
							netp.st.nm = m2   # the next segment by another transport: a new leg from there
							for q in sm.PL:   # on by rail (or air) to a station (an airport)
								if sm.node_ok(m2, q) and q.id != T and sm.co_route(m2, T, q.id) != null:
									netp.st.seq.append(q.id)
									netp.st.mseq.append(m2)
									netp._sync()
									break
							netp.st.sel = int(_args.get("netsel", "-1"))   # --netsel=K: that leg open (all: the whole route)
							netp.st.all = String(_args.get("netsel", "")) == "all"
							netp._panel_build()
							print("TEST net chain: %s → %s → %s, left %d, legs %d, start %s" % [sm.PL[h0].name, sm.PL[T].name, sm.PL[cg.k.to].name, left.size(), netp._routed().size(), sm.PL[netp.st.a].name])
					else:
						_net_dialog(String(_args.netdlg), ta)
				_:
					_net_dialog("round", {"a": sm.CO.hq})
		if _args.has("thenedit"):   # test: from a running game back to a new world in the editor
			await get_tree().create_timer(1.0).timeout
			_end_game()
			_args.erase("company")
			_ng.map = "edit"
			_create_world()
			return
		if _args.has("save"):   # test: save into a slot
			var sd := _save_data()
			SaveSystem.write(_args.save, sd.data, sd.meta)
		map.camera.tx = map.camera.ttx   # no glide for a screenshot
		map.camera.tz = map.camera.ttz
		map.camera.dist = map.camera.tdist
	elif not (_args.has("shot") and not _args.has("pick")):
		_pick_hq()
		if _args.has("pickat") or _args.has("pickclick"):   # test: the world, then a state hovered or clicked
			modals.clear()
			map.camera.look_at_point(Vector2(0, .55), map.camera.world_size.x * 1.03)
			map.camera.tx = map.camera.ttx
			map.camera.tz = map.camera.ttz
			map.camera.dist = map.camera.tdist
			for i in 4:
				await get_tree().process_frame
			var c: PackedStringArray = String(_args.get("pickat", _args.get("pickclick"))).split(",")
			var at := Vector2(float(c[0]), float(c[1]))
			if _args.has("pickclick"):   # a real click: the press and the release go through the input, like a player's
				for pr in [true, false]:
					var ev := InputEventMouseButton.new()
					ev.button_index = MOUSE_BUTTON_LEFT
					ev.pressed = pr
					ev.position = at
					ev.global_position = at
					Input.parse_input_event(ev)
					await get_tree().process_frame
			else:
				Input.warp_mouse(at)
			for i in 6:
				await get_tree().process_frame
	if _args.has("winscroll") and win.visible:   # test: the open window scrolled down by so many pixels
		for i in 30:
			await get_tree().process_frame
		win.scroll.scroll_vertical = int(_args.winscroll)
		for i in 4:
			await get_tree().process_frame
	if _args.has("ruler") and session != null:   # test: the ruler from the headquarters through a road point to a town
		var sm := session.sim
		toggle_ruler()
		var H: Dictionary = sm.PL[sm.CO.hq]
		var far: Array = sm.PL.filter(func(p): return p.id != H.id and p.land == H.land and sm.co_route("road", H.id, p.id) != null and Vector2(p.x - H.x, p.z - H.z).length() > 2.0)
		if far.size():
			var B: Dictionary = far[0]
			var mx: float = (H.x + B.x) / 2 + .4
			var mz: float = (H.z + B.z) / 2 + .3
			var mid := -1
			var bd := 1e9
			for v in sm.board.bits.size():   # the road node nearest that point, as a click on the road takes it
				if sm.board.bits[v] != 0:
					var d := Vector2(-sm.board.wx / 2 + (v % sm.board.nx) * sm.board.st - mx, -sm.board.wz / 2 + (v / sm.board.nx) * sm.board.st - mz).length()
					if d < bd:
						bd = d
						mid = v
			ruler.pts = [H.id, {"v": mid, "x": -sm.board.wx / 2 + (mid % sm.board.nx) * sm.board.st, "z": -sm.board.wz / 2 + (mid / sm.board.nx) * sm.board.st}, B.id]
			ruler._panel_build()
			map.camera.look_at_point(Vector2((H.x + B.x) / 2, (H.z + B.z) / 2 + .3), 7.0)
			map.camera.tx = map.camera.ttx
			map.camera.tz = map.camera.ttz
			map.camera.dist = map.camera.tdist
			for i in 6:
				await get_tree().process_frame
	if _args.has("vhover") and session != null:   # test: the pointer on the first vehicle on the map
		for i in 6:
			await get_tree().process_frame
		for h in map.vehicles.hits:
			if h.has("j"):
				get_viewport().warp_mouse(Vector2(h.x, h.y))
				print("TEST vehicle hover at %d,%d" % [h.x, h.y])
				break
		for i in 4:
			await get_tree().process_frame
	if _args.has("globeflip"):   # test: the ball turned on or off in the game, as the button does
		map.set_globe(not Globe.on)
		for i in 4:
			await get_tree().process_frame
	if _args.has("roadstyle"):   # test: the look of the roads (MapOverlay.road_style)
		MapOverlay.road_style = int(_args.roadstyle)
		map.overlay.road_colors()
	if _args.has("night") and map != null:   # test: deep night (any mode)
		Settings.set_value("daynight", true)
		map.night_hour = 23.0
	if _args.has("cam"):
		var c: PackedStringArray = String(_args.cam).split(",")
		if c[0] == "hq" and session != null:   # --cam=hq,dist[,dx,dz]: the headquarters (and this far from it)
			var hp: Dictionary = session.sim.PL[session.sim.CO.hq]
			c = PackedStringArray([str(hp.x + (float(c[2]) if c.size() > 3 else 0.0)), str(hp.z + (float(c[3]) if c.size() > 3 else 0.0)), c[1]])
		elif c[0] == "town" and session != null and session.sim.CO.has("pol") and PolProd.of(session.sim).get("towns", []).size():   # --cam=town,dist: the first settlement («Держава»)
			var tw: Dictionary = PolProd.of(session.sim).towns[0]
			c = PackedStringArray([str(tw.x), str(tw.z), c[1]])
		map.camera.look_at_point(Vector2(float(c[0]), float(c[1])), float(c[2]))
		map.camera.tx = map.camera.ttx
		map.camera.tz = map.camera.ttz
		map.camera.dist = map.camera.tdist
	if _args.has("infcard") and session != null and InfWorld.on(session.sim):   # test («Інфраструктура»): --infcard=ent|city — a card near the headquarters
		var Ii := InfWorld.of(session.sim)
		var hc: int = int(session.sim.PL[session.sim.CO.hq].cid)
		if _args.infcard == "city":
			var cs: Array = Ii.cities.filter(func(ct): return int(ct.cid) == hc)
			cs.sort_custom(func(a, b): return float(a.pop) > float(b.pop))
			map_ui.show_inf("city", int(cs[0].id))
		else:
			var es: Array = Ii.ents.filter(func(e): return int(e.cid) == hc)
			es.sort_custom(func(a, b): return float(a.f) < float(b.f))
			map_ui.show_inf("ent", int(es[0].id))
	if _args.has("roaddrag") and session != null and session.sim.CO.has("pol"):   # test («Держава»): a road from the first settlement, a click and a drag along the lattice
		for i in 6:
			await get_tree().process_frame
		var sm2: Variant = session.sim
		var t2: Dictionary = PolProd.of(sm2).towns[0]
		var a2 := PolProd.town_rnode(t2)
		map_ui.road_start(a2)
		var scr := func(n: Vector2) -> Vector2:
			var c := PolProd.rnode_xz(sm2, Vector2i.ZERO) + n * PolProd.SQ / PolProd.RF
			return map.camera.proj(Vector3(c.x, 0, c.y))
		var e0: int = PolProd.of(sm2).edges.size()
		map_ui._road_press(scr.call(Vector2(a2) + Vector2(-5, 0)))   # a click to the left: the way there
		for k in 60:   # held, the pointer goes down and to the left
			map_ui._road_drag(scr.call(Vector2(a2) + Vector2(-5, 0) + Vector2(-k, k * 2) * .2))
		map_ui._road_paint = false
		print("TEST roaddrag: steps laid %d, end %s (from %s)" % [PolProd.of(sm2).edges.size() - e0, map_ui._road_at, a2])
		map_ui._road_show(Vector2(map_ui._road_at) + Vector2(7, 3))
		for i in 4:
			await get_tree().process_frame
	if _args.has("camwx") and session != null and session.sim.CO.get("wx", []).size():   # test: close up on a weather zone
		var wz: Dictionary = session.sim.CO.wx[0]
		if _args.has("wxk"):   # test: the zone of this kind (--wxk=fog)
			wz.k = String(_args.wxk)
		map.camera.look_at_point(Vector2(wz.x, wz.z), float(_args.camwx))
		map.camera.tx = map.camera.ttx
		map.camera.tz = map.camera.ttz
		map.camera.dist = map.camera.tdist
	if _args.has("decide") and session != null:   # test: an incident on the first trip of its mode until it asks a decision (--decide=brk|acc)
		var sim_ := session.sim
		sim_.auto_choice = -1
		var js: Array = sim_.CO.jobs.filter(func(x): return x.mode == "road" and not x.get("ret"))
		if js.size():
			for i in 60:
				if sim_.modals.size():
					break
				sim_.CO.mcd = 0
				sim_.co_incident(js[0], String(_args.decide))
		if sim_.modals.size():
			modals.push(_decision(sim_.modals.pop_front()))
		for i in 6:
			await get_tree().process_frame
	if _args.has("closecp") and session != null:   # test: the first border checkpoint closed, the camera on it (--closecp=dist)
		var sim_ := session.sim
		var c: Dictionary = sim_.board.checkpoints.filter(func(q): return not q.rail)[0]
		sim_.CO.cls.append({"id": sim_.CO.uid, "kind": "cp", "a": c.a, "b": c.b, "x": c.x, "z": c.z, "why": "тест", "until": sim_.day + 30})
		sim_.CO.uid += 1
		sim_.CO.clV = sim_.CO.get("clV", 0) + 1
		map.camera.look_at_point(Vector2(c.x, c.z), float(_args.closecp))
		map.camera.tx = map.camera.ttx
		map.camera.tz = map.camera.ttz
		map.camera.dist = map.camera.tdist
	if _args.has("sandbox") and session != null:   # test: the sandbox of the settings
		sandbox()
	if _args.has("hide"):   # test: kinds hidden from the legend, --hide=roads,rail
		for k in String(_args.hide).split(","):
			MapVis.toggle(k)
		map.apply_vis()
	if _args.has("yaw"):   # test: the camera turned
		map.camera.yaw = float(_args.yaw)
		map.camera.tyaw = map.camera.yaw
	if _args.has("hour"):   # test: the day and night at this hour (--hour=22)
		map.night_hour = float(_args.hour)
	if _args.has("trailer"):   # a scene of the trailer (scripts/trailer.gd, tools/trailer.sh)
		add_child(Trailer.new(self, String(_args.trailer)))
	if _args.has("story"):   # the scripted trailer (scripts/trailer_story.gd, tools/trailer_story.sh)
		add_child(TrailerStory.new(self))
	if _args.has("take"):   # a take of the trailer studio recorded by Movie Maker (with --load=trailer_<name>)
		studio = TrailerStudio.new(self)
		add_child(studio)
		studio.render_take(String(_args.take))
	if _args.has("studiokey"):   # test: the key left of 1 pressed as a player presses it
		for pr in [true, false]:
			var ev := InputEventKey.new()
			ev.physical_keycode = TrailerStudio.KEY
			ev.keycode = KEY_APOSTROPHE   # what the Ukrainian layout gives there
			ev.pressed = pr
			Input.parse_input_event(ev)
			await get_tree().process_frame
		for i in 3:
			await get_tree().process_frame
		print("TEST studio by its key: %s" % is_instance_valid(studio))
	if _args.has("studio"):   # test: the trailer studio open
		studio = TrailerStudio.new(self)
		add_child(studio)
		if _args.has("studioret"):   # test: the camera turned and close, then back to the standard view
			for c in [["yaw", 1.3], ["tyaw", 1.3], ["dist", 3.0], ["tdist", 3.0]]:
				map.camera.set(c[0], c[1])
			for i in 3:
				await get_tree().process_frame
			studio.opts.ret = 1.0
			var d0 := map.camera.dist
			studio.return_view()
			var t0 := Time.get_ticks_msec()
			while not studio._ret.is_empty() and Time.get_ticks_msec() - t0 < 20000:
				await get_tree().process_frame
			print("TEST studio return: yaw %.3f, dist %.2f → %.2f, at %.2f, %.2f" % [map.camera.yaw, d0, map.camera.dist, map.camera.tx, map.camera.tz])
		if _args.has("studioscroll"):   # test: the exchange open and scrolled slowly for a while
			studio.act("win", {"id": "coJobs"})
			for i in 20:
				await get_tree().process_frame
			studio.act("scroll", {"dir": 1, "spd": 300.0})
			var v0: int = win.scroll.scroll_vertical
			for i in int(_args.studioscroll):
				await get_tree().process_frame
			print("TEST studio scroll: %d → %d px, window %s, quiet: decisions answer themselves %s, toasts shown %s" % [v0, win.scroll.scroll_vertical, hud.open_window, session.sim.auto_choice == 0, toasts.visible])
		if _args.has("studiokeys"):   # test: two camera points, the glide between them; the interface hidden by its key
			var c := map.camera
			studio._put_cam(-3.0, 1.0, 9.0, 0.0)
			studio.add_key()
			studio._put_cam(2.0, -.5, 4.0, 4.4)   # turned right by more than half a turn
			studio.add_key()
			print("TEST studio keys' turn: %.2f → %.2f (the way it was turned)" % [studio.cam_keys[0][3], studio.cam_keys[1][3]])
			studio.opts.key_dur = 30.0
			studio.run_keys()
			var seen := []
			for f in 60:
				await get_tree().process_frame
				if f % 12 == 11:
					seen.append("t%.1f %.2f,%.2f d%.1f y%.2f" % [studio._play_t, c.tx, c.tz, c.dist, c.yaw])
			print("TEST studio keys: %d samples · %s" % [studio.path.size(), " → ".join(PackedStringArray(seen))])
			_key_action("hide_ui")
			var hidden := not _ui.visible
			_key_action("hide_ui")
			print("TEST hide ui: hidden %s, back %s" % [hidden, _ui.visible])
		if _args.has("subdemo"):   # test: subtitles' previews — a card drifting right, bare text still
			studio.sub.align = String(_args.get("subalign", "left"))   # --subalign=left|center|right
			studio.sub.anim = String(_args.get("subanim", "fade"))   # --subanim=fade|up|side|pop|wipe|type
			studio.preview_sub(studio.sub.duplicate())
			var it2: Dictionary = studio.sub.duplicate()
			it2.title = "ВАНТАЖІВКИ · ПОТЯГИ · КОРАБЛІ"
			it2.text = ""
			it2.box = false
			it2.drift = 0
			it2.color = "#f1c453"
			it2.size = 56
			it2.y = .18
			studio.preview_sub(it2)
			if _args.has("trips"):   # and trips all over the world, ×N per town
				var t0 := Time.get_ticks_msec()
				studio.act("trips", {"dens": int(_args.trips), "kinds": studio.opts.kinds.duplicate(), "seed": 7})
				print("TEST studio trips ×%s: %d trips in %d ms, %d towns" % [_args.trips, session.sim.CO.jobs.size(), Time.get_ticks_msec() - t0, session.sim.PL.size()])
				if _args.has("cleartrips"):
					studio.act("clear_trips", {})
					print("TEST studio trips cleared: %d left" % session.sim.CO.jobs.size())
			if _args.has("hubwave"):
				var h := studio._here()
				h.spd = 200.0
				studio.act("hubs", h)
			if _args.has("studioreset"):   # test: everything undone — the hubs, the trips, the events, the counters
				for i in 40:
					await get_tree().process_frame
				studio.act("storm", studio._here())
				studio.act("cnt", {"k": "cash", "to": -5.0, "dur": .1})
				for i in 5:
					await get_tree().process_frame
				var CO: Dictionary = session.sim.CO
				print("TEST studio before reset: hubs %d, trips %d, weather %d, counters %d" % [CO.hubs.size(), CO.jobs.size(), CO.wx.size(), hud.studio.size()])
				studio.reset_all()
				CO = session.sim.CO
				print("TEST studio after reset: hubs %d, trips %d, weather %d, counters %d" % [CO.hubs.size(), CO.jobs.size(), CO.wx.size(), hud.studio.size()])
		if _args.has("studiodemo"):   # test: a way recorded with some buttons, saved, played as a take
			for i in 5:
				await get_tree().process_frame
			studio.take_name = "demo"
			studio.toggle_rec()
			for f in 120:
				map.camera.ttx += .015
				map.camera.tdist *= .997
				map.camera.tyaw += .004
				if f == 20:
					studio.act("trips", {"n": 40, "kinds": studio.opts.kinds.duplicate()})
				if f == 40:
					studio.act("cnt", {"k": "cash", "to": -250000.0, "dur": 1.0})
				if f == 60:
					studio.act("storm", studio._here())
				await get_tree().process_frame
			studio.toggle_rec()
			studio.save_take()
			print("TEST studio: %d samples, %d buttons, %.2f s" % [studio.path.size(), studio.acts.size(), studio.path.back()[0]])
			studio.play(true)
			for i in int(_args.studiodemo):
				await get_tree().process_frame
			print("TEST studio take: panel %s, windows %s, hud cash %s" % [studio.panel.visible, map_ui.visible, str(hud.studio.get("cash"))])
	if _args.has("noui"):   # test: the map alone (the main menu's backgrounds)
		_ui.visible = false
	if _args.has("lf"):   # test: a grid level lit from the legend
		MapVis.set_lf(String(_args.lf))
		map.apply_vis()
	if _args.has("mode"):   # test: a map layer
		hud.mode_dd.value = String(_args.mode)
		hud.mode_dd._show_value()
		map.set_mode(String(_args.mode))
	if _args.has("shot"):
		for i in 12:
			await get_tree().process_frame
		if _args.has("wait"):   # test: seconds of play before the shot
			await get_tree().create_timer(float(_args.wait)).timeout
		if _args.has("settings"):   # test: the settings on a tab
			SettingsPanel.tab = String(_args.settings) if _args.settings != "" else "gfx"
			_settings()
			for i in 6:
				await get_tree().process_frame
		if _args.has("logo"):   # test: a logo of the company (--logo=N[,#colour])
			var lg: PackedStringArray = String(_args.logo).split(",")
			session.sim.CO.logo = int(lg[0])
			if lg.size() > 1:
				session.sim.CO.col = lg[1]
		if _args.has("rename"):   # test: the company's name dialog
			_company_dialog()
			for i in 6:
				await get_tree().process_frame
		if _args.has("gmenu"):   # test: the game menu
			_game_menu()
			for i in 6:
				await get_tree().process_frame
		if _args.has("showk"):   # test: the first order of the board on the map
			var ks: Array = session.sim.CO.board
			if ks.size():
				wins.st.prev = ks[0].id
				map_ui.show_order(ks[0])
				_win_tick(true)
			for i in 40:
				await get_tree().process_frame
		if _args.has("hdd"):   # test: the map layer list, opened
			hud.mode_dd.pressed.emit()
		if _args.has("mouse"):   # test: the hover card at a point of the screen
			var c: PackedStringArray = String(_args.mouse).split(",")
			get_viewport().warp_mouse(Vector2(float(c[0]), float(c[1])))
			for i in 4:
				await get_tree().process_frame
		if _args.has("toast"):   # test: a toast
			toasts.push("warn", "Немає ліцензії", "Залізниця: цей вид транспорту ще недоступний")
			toasts.push("good", "Рейс відправлено", "Вантажна машина: Річар → Сенвіль")
			for i in 20:
				await get_tree().process_frame
		if _args.has("dd"):   # test: the first dropdown of the open window, opened
			var ob: Array = win.body.find_children("*", "Dropdown", true, false)
			if ob.size():
				ob[0].pressed.emit()
				await get_tree().process_frame
				get_viewport().warp_mouse(ob[0].get_global_rect().position + Vector2(40, 56))
			for i in 6:
				await get_tree().process_frame
		if _args.has("alljobs"):   # test: select every trip in turn and time the frames
			for j in session.sim.CO.jobs.duplicate():
				var t1 := Time.get_ticks_usec()
				map_ui.select_job(j)
				var t2 := Time.get_ticks_usec()
				for i in 3:
					await get_tree().process_frame
				print("job %d %s ret=%s sel %.1f ms, 3 frames %.1f ms" % [j.id, j.mode, j.get("ret", false), (t2 - t1) / 1000.0, (Time.get_ticks_usec() - t2) / 1000.0])
		if _args.has("clickveh"):   # test: a click on the first vehicle on screen, then a few seconds of play
			for h in map.vehicles.hits:
				if h.has("j") and session.sim.co_job_state(h.j, session.sim.co_now() - h.j.t0).seg >= 0:
					print("click vehicle at ", h.x, ",", h.y)
					if _args.has("real"):
						get_viewport().warp_mouse(Vector2(h.x, h.y))
						await get_tree().process_frame
						var hp := Vector2(h.x, h.y)
						for h2 in map.vehicles.hits:
							if h2.has("j") and is_same(h2.j, h.j):
								hp = Vector2(h2.x, h2.y)
						get_viewport().warp_mouse(hp)
						for pr in [true, false]:
							var ev := InputEventMouseButton.new()
							ev.button_index = MOUSE_BUTTON_LEFT
							ev.pressed = pr
							ev.position = hp
							ev.global_position = ev.position
							Input.parse_input_event(ev)
							await get_tree().process_frame
					elif not _args.has("noclick"):
						map.camera.clicked.emit(Vector2(h.x, h.y))
					if _args.has("nofollow"):
						map_ui.follow = false
					break
			var t0 := Time.get_ticks_msec()
			for i in 120:
				await get_tree().process_frame
			print("120 frames in %d ms, card %s, follow %s" % [Time.get_ticks_msec() - t0, map_ui._card.visible, map_ui.follow])
			print(Perf.report(120))
		if _args.has("click"):   # test: a click on the map
			var c: PackedStringArray = String(_args.click).split(",")
			map.camera.clicked.emit(Vector2(float(c[0]), float(c[1])))
			for i in 4:
				await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_args.shot)
		get_tree().quit()


## «Де відкриємо перший хаб?»: five capitals from the poorest to the richest
## the start (08l-start.js): on every difficulty the player picks a state on the map; the headquarters
## opens in its capital. Hovering a state shows what starting there means, a click asks to confirm.
var _picking := false
var _pick_bar: Control = null
var _pick_tip: PanelContainer = null
var _pick_cid := -2
var _demand := {}


## the start's world-only parts, worked out a few frames into the choice of the country instead of on the click
## that starts the game: the world's plants («Альтернатива»), the flags of the states
func _pick_prewarm(sim: Sim) -> void:
	for i in 3:
		await get_tree().process_frame
	if session == null or session.sim != sim or not _picking:
		return
	if session.alt and not session.inf and not session.pol and not sim.has_meta("ind_world"):
		sim.set_meta("ind_world", NetInd.world(sim))
	_warm_flags(sim)


func _pick_hq() -> void:
	var sim := session.sim
	if session.inf and (not session.nat or session.nat_scen != "free" or _args.has("company")):   # «Інфраструктура»: no country to choose — the corporation works with the whole world at once («Країна»: the scenario picks it)
		_pick_done(int(sim.start_choices()[0].id))
		return
	_picking = true
	map.prewarm(sim)   # what the start needs of the world alone, in a worker while the player looks for a country
	_pick_prewarm(sim)
	_demand = {}
	if not map.camera.clicked.is_connected(_pick_click):
		map.camera.clicked.connect(_pick_click)
	var D_ := ["Навчальна складність", "Звичайна складність", "Жорстка складність"]
	if session.pol:   # «Держава»: a dark map with the borders only — a land to found a people on
		_pick_dark(true)
		modals.push({"icon": "globe", "eyebrow": "Держава", "title": "Оберіть територію",
			"body": "Темна мапа: лише кордони земель. Клікніть на територію — тут постане ваш народ: одне поселення на 100 людей. Далі — від хатин і стежок до сучасних технологій.",
			"hint": "[b]Велика[/b] територія — більше лісів, каменю й родючих ґрунтів. [b]Мала[/b] — швидше освоїти.",
			"choices": [{"t": "Обрати на мапі", "d": "Камера покаже весь світ", "f": func():
				var ws: Vector2 = map.camera.world_size
				map.camera.look_at_point(Vector2(0, .55), ws.x * 1.03)}]})
	elif session.nat:   # «Країна»: the state to govern
		modals.push({"icon": "globe", "eyebrow": "Країна", "title": "Оберіть свою державу",
			"body": "Клікніть на мапі на державу: ви станете її урядом і будівельником її мереж. Решта держав — боти з власними характерами.",
			"hint": "[b]Велика[/b] держава — більше міст і ресурсів, але й більше кордонів. [b]Мала[/b] — простіше втримати, але без союзників важко.",
			"choices": [{"t": "Обрати на мапі", "d": "Камера покаже весь світ", "f": func():
				var ws: Vector2 = map.camera.world_size
				map.camera.look_at_point(Vector2(0, .55), ws.x * 1.03)}]})
	elif session.front:   # «Фронт»: the capital placed on the land
		_front_dark(true)
		modals.push({"icon": "flag", "eyebrow": "Фронт · тест", "title": "Поставте столицю",
			"body": "Клікніть на суші: держава, на землі якої ви клікнете, стане вашою, а місце кліку — столицею. Вона щосекунди набирає військо й досвід. П'ять найближчих держав — боти, з якими ви воюєте; решта — нейтральна земля.",
			"hint": "Клік на чужу землю — [b]хвиля[/b] туди частиною армії. Перемагає той, у кого в клітинці більше військ. За досвід — [b]нові міста[/b] й [b]покращення[/b].",
			"choices": [{"t": "Обрати на мапі", "d": "Камера покаже весь світ", "f": func():
				var ws: Vector2 = map.camera.world_size
				map.camera.look_at_point(Vector2(0, .55), ws.x * 1.03)}]})
	elif session.arcade:   # «Аркада»: what the choice means there
		modals.push({"icon": "globe", "eyebrow": "Аркада", "title": "Оберіть країну",
			"body": "Клікніть на мапі на будь-яку державу. Решта світу згасне, її столиця стане головним хабом, а міста приєднуватимуться до мережі одне за одним.",
			"hint": "[b]Мала[/b] держава — коротка гра на кілька міст. [b]Велика[/b] — довга гонка: міст і замовлень дедалі більше.",
			"choices": [{"t": "Обрати на мапі", "d": "Камера покаже весь світ", "f": func():
				var ws: Vector2 = map.camera.world_size
				map.camera.look_at_point(Vector2(0, .55), ws.x * 1.03)}]})
	else:
		modals.push({"icon": "globe", "eyebrow": D_[clampi(sim.diff, 0, 2)], "title": "Оберіть країну старту",
			"body": ("У вас [b]%s[/b] і дві вантажні машини. Клікніть на мапі на будь-яку державу: штаб відкриється в її столиці. Наведіть на державу — покажемо, скільки в ній міст, який попит на перевезення й ризики." % Ui.usd(sim.CO.cash + Sim.NET_START_CASH[clampi(sim.diff, 0, 2)])) if session.alt else \
				("У вас [b]%s[/b] і одна вантажна машина. Клікніть на мапі на будь-яку державу: штаб відкриється в її столиці. Наведіть на державу — покажемо, скільки в ній міст, який попит на перевезення й ризики." % Ui.usd(sim.CO.cash)),
			"hint": "У [b]малій[/b] державі на 3–4 міста біржа на старті скромна: замовлень менше, поки компанія не вийде за кордон. У [b]великій[/b] — більше міст, довші рейси й більше пропозицій.",
			"choices": [{"t": "Обрати на мапі", "d": "Камера покаже весь світ", "f": func():
				var ws: Vector2 = map.camera.world_size
				map.camera.look_at_point(Vector2(0, .55), ws.x * 1.03)}]})
	_pick_bar = Ui.glass(Ui.GLASS_HI, Ui.LINE_HI)
	_pick_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pick_bar.add_child(Ui.margin(Ui.hbox(10, [Ui.icon("pin", 16, Ui.ACCENT), Ui.label("Клікніть на суші, щоб поставити столицю" if session.front else "Клікніть на територію для свого народу" if session.pol else ("Клікніть на державу, щоб грати в ній" if session.arcade or session.nat else "Клікніть на державу, щоб відкрити в ній штаб"), 13)]), 16, 10))
	_ui.add_child(_pick_bar)
	_pick_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pick_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 24)
	_pick_tip = Ui.glass(Ui.GLASS_HI, Ui.LINE_HI)
	_pick_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pick_tip.visible = false
	_pick_tip.custom_minimum_size.x = 300
	_ui.add_child(_pick_tip)


## «Держава»: the dark map of the choice (the borders only), or back to the colours of the states
func _pick_dark(on: bool) -> void:
	var off := {}
	if on:
		for k in ["hub", "v_road", "v_rail", "v_sea", "v_air", "mark", "fuel", "s_city", "s_town", "cp", "r2", "r3", "roads", "rail", "rails", "port", "air", "toll", "hban"]:
			off[k] = true
	MapVis.off = off
	MapVis.ver += 1
	map.apply_vis()
	if on:
		var cols := []
		for c in map.world.states:
			cols.append(Color(.17, .2, .23))
		map.set_colors(cols)


## «Держава»: what a land is like, without the resources (they are found once it is settled)
func _pick_land(cid: int) -> Control:
	var sim := session.sim
	var w: Dictionary = sim.world_d
	var area: float = float(w.countries[cid].area) if cid < w.countries.size() else 0.0
	var tri := maxi(1, roundi(area / (float(w.tri_s) * float(w.tri_s) / 2.0)))
	var nb: Array = w.countries[cid].get("neighbors", []) if cid < w.countries.size() else []
	var v := Ui.vbox(4)
	v.add_child(Windows._b(sim.states[cid].name, 15))
	v.add_child(Ui.label("Територія: %s трикутників" % Ui.grp(tri), 12, Ui.FG2))
	v.add_child(Ui.label(("Сусідів: %d" % nb.size()) if nb.size() else "Острів: сусідів немає", 12, Ui.FG2))
	return v


## the capital of a state (or its largest town)
func _pick_cap(cid: int) -> Variant:
	var best: Variant = null
	for p in session.sim.PL:
		if p.cid != cid:
			continue
		if p.type == "cap":
			return p
		if best == null or p.pop > best.pop:
			best = p
	return best


## coDemand: the freight demand of a state against the others (firms of its towns, their size, the wealth)
func _pick_demand(cid: int) -> Array:
	var sim := session.sim
	if _demand.is_empty():
		var v := []
		v.resize(sim.states.size())
		v.fill(0.0)
		for p in sim.PL:
			v[p.cid] += sim.firms_of(p.id).size() * sqrt(p.pop + .05)
		for c in v.size():
			v[c] *= .5 + sim.states[c].dev
		var srt := v.duplicate()
		srt.sort()
		_demand = {"v": v, "q": [srt[int(srt.size() / 3.0)], srt[int(srt.size() * 2 / 3.0)]]}
	var x: float = _demand.v[cid]
	return ["Високий", Ui.GOOD] if x >= _demand.q[1] else (["Середній", Ui.WARN] if x >= _demand.q[0] else ["Низький", Ui.BAD])


## how many orders the board holds at the start in a state (co_board_max with one hub there)
func _pick_offers(cid: int) -> int:
	var sim := session.sim
	var n := 0
	for p in sim.PL:
		if p.cid == cid:
			n += 1
	return maxi(3, int(JS.round_js((8 + 2) * JS.clamp_js(n / 12.0, .35, 1.4))))


func _pick_info(cid: int, p: Dictionary) -> Control:
	var sim := session.sim
	var n := 0
	for q in sim.PL:
		if q.cid == cid:
			n += 1
	var v := Ui.vbox(8)
	v.add_child(Ui.hbox(10, [Flags.rect(sim.states[cid], 24, 16), MapUi._left(Ui.label(sim.states[cid].name, 15, Ui.FG, Ui.font("body", 700))), Ui.spacer(), Ui.label("%d міст" % n, 12, Ui.MUTED)]))
	var kv := GridContainer.new()
	kv.columns = 2
	kv.add_theme_constant_override("h_separation", 14)
	kv.add_theme_constant_override("v_separation", 4)
	var dm := _pick_demand(cid)
	var rw := Windows._risk_w(sim.co_risk(cid))
	for r in [["Штаб у столиці", p.name, Ui.FG], ["Населення столиці", Ui.people(p.pop), Ui.FG], ["Біржа на старті", "до %d замовлень" % _pick_offers(cid), Ui.FG],
			["Попит на перевезення", dm[0], dm[1]], ["Ризик перевезень", rw[0], Windows._tone_col(rw[1])]]:
		var l := Ui.label(r[0], 13, Ui.FG2)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kv.add_child(l)
		var b := Ui.label(r[1], 13, r[2], Ui.font("body", 600))
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		kv.add_child(b)
	v.add_child(kv)
	return v


func _pick_process() -> void:
	if not _picking or _pick_tip == null:
		return
	var mp := get_viewport().get_mouse_position()
	var cid := -1
	if not modals.is_open() and get_viewport().gui_get_hovered_control() == null:
		var w: Variant = map.camera.pick_plane(mp)
		cid = map.state_at(w) if w != null else -1
	var p: Variant = _pick_cap(cid) if cid >= 0 else null
	if session.pol:
		map._mat.set_shader_parameter("hov", cid)
	if p == null:
		_pick_tip.visible = false
		_pick_cid = -2
		return
	if cid != _pick_cid:
		_pick_cid = cid
		for c in _pick_tip.get_children():
			if not (c is ColorRect):   # the glass background stays
				_pick_tip.remove_child(c)
				c.queue_free()
		var v := _pick_land(cid) if session.pol else _pick_info(cid, p)
		v.add_child(Ui.label("Клік — обрати цю територію" if session.pol else "Клік — відкрити штаб тут", 12, Ui.MUTED))
		_pick_tip.add_child(Ui.margin(v, 12, 10))
		_pick_tip.reset_size()
	_pick_tip.visible = true
	var vs := get_viewport().get_visible_rect().size
	var sz := _pick_tip.get_combined_minimum_size()
	var x := mp.x + 18 if mp.x + 18 + sz.x < vs.x - 10 else mp.x - sz.x - 18
	_pick_tip.position = Vector2(x, clampf(mp.y - sz.y / 2, 70, vs.y - sz.y - 10))


func _pick_click(mp: Vector2) -> void:
	if not _picking or modals.is_open():
		return
	var w: Variant = map.camera.pick_plane(mp)
	var cid: int = map.state_at(w) if w != null else -1
	if cid < 0:
		toasts.push("warn", "Тут немає держави", "Клікніть на сушу")
		return
	if session.front:   # «Фронт»: the capital on the triangle clicked
		var t := PolProd.tri_at(session.sim, w.x, w.z)
		if t < 0 or int(session.sim.world_d.sql[t]) != cid:
			toasts.push("warn", "Тут немає суші", "Клікніть на суші")
			return
		modals.push({"icon": "flag", "eyebrow": "Фронт", "title": "Столиця тут, %s?" % session.sim.states[cid].name,
			"choices": [{"t": "Поставити столицю", "d": "Війна почнеться одразу", "hl": true, "f": func():
				_picking = false
				for n in [_pick_bar, _pick_tip]:
					if n != null:
						n.queue_free()
				_pick_bar = null
				_pick_tip = null
				_play_front(cid, t)},
				{"t": "Обрати інше місце", "d": "Повернутися до мапи", "f": func(): pass}]})
		return
	var p: Variant = _pick_cap(cid)
	if p == null:
		toasts.push("warn", "У цій державі немає міст", "Оберіть іншу")
		return
	var pid: int = p.id
	if session.pol:
		modals.push({"icon": "flag", "eyebrow": "Територія", "title": "Заснувати тут свій народ?", "content": _pick_land(cid), "width": 440,
			"choices": [{"t": "Заснувати", "d": "Далі — назва й прапор держави", "hl": true, "f": func(): _pick_done(pid)},
				{"t": "Обрати іншу", "d": "Повернутися до мапи", "f": func(): pass}]})
		return
	modals.push({"icon": "building", "eyebrow": "Країна старту", "title": "%s, %s" % [p.name, session.sim.states[cid].name],
		"choices": [{"t": "Відкрити штаб тут", "d": "Компанія стартує в цій столиці", "hl": true, "f": func(): _pick_done(pid)},
			{"t": "Обрати іншу країну", "d": "Повернутися до мапи", "f": func(): pass}]})


var _tut_hold := false   # a new game: the tutorial waits for the company's name and logo


## the part of the world the licence opens lit, the rest dark like in the arcade: the country of the
## headquarters (its towns, roads and railways only), then its land, then — from the sea licence — the world
var _occ_ver := -1
var _zones_sim: Variant = null


func _licence_view() -> void:
	if session == null or session.sim == null or session.arc != null or session.fr != null:
		return
	var sim := session.sim
	var cids := {}
	var pol: bool = sim.CO.has("pol")
	var off := {}   # «Держава»: no company, and none of the world's towns and ways — the player builds its own
	if pol:   # «Держава», «Інфраструктура»: no company, and none of the world's ways — the player builds its own
		for k in ["hub", "v_road", "v_rail", "v_sea", "v_air", "mark", "fuel", "s_city", "s_town", "cp", "r2", "r3", "roads", "rail", "rails", "port", "air", "toll", "hban"]:
			off[k] = true
	if MapVis.off.size() != off.size():   # «Держава»: no company on the map
		MapVis.off = off
		MapVis.ver += 1
		map.apply_vis()
	if pol and sim.CO.pol.has("prod") and not is_same(_zones_sim, sim):   # «Держава»: the natural zones for the map's layer
		_zones_sim = sim
		map.set_zones(PolProd.zone_bytes(sim), int(sim.world_d.sqw), int(sim.world_d.sqh))
	if InfGov.on(sim) and InfWorld.of(sim).has("zoned") and not is_same(_zones_sim, sim):   # «Країна»: the resource zones
		_zones_sim = sim
		map.set_zones(InfZone.of(sim).z, int(sim.world_d.sqw), int(sim.world_d.sqh), InfZone.colors())
	map.inc_base.visible = not pol   # «Держава»: no road situations, weather or pirates on the map
	map.inc_top.visible = not pol
	if sim.CO.get("tier", 1) < 5 and not pol and not sim.alt():   # «Держава», «Альтернативний баланс»: the whole world open
		for p in sim.PL:
			if sim.co_scope(p):
				cids[p.cid] = true
	if NetInd.on(sim):   # the industry: the countries the company may not work in yet go dark, as the licence's map did
		for c in sim.states.size():
			if NetInd.cty_ok(sim, c):
				cids[c] = true
		if cids.size() == sim.states.size():
			cids = {}
	map.focus_set(cids)
	if sim.CO.has("pol") and sim.CO.pol.has("war") and int(sim.CO.pol.war.ver) != _occ_ver:   # «Держава»: the fronts moved
		_occ_ver = int(sim.CO.pol.war.ver)
		map.set_occupation(PolWar.occ_bytes(sim), int(sim.world_d.sqw), int(sim.world_d.sqh))


## «Аркада»: the country chosen — the rest of the world goes dark, the capital becomes the main hub, the name
## and the logo of the company, then the game
func _play_arcade(pid: int) -> void:
	var sim := session.sim
	sim.co_set_hq(pid)
	session.set_speed(0)
	session.paused_fr = GameSession.START_FR
	var a := Arcade.new()
	a.start(sim, pid)
	session.arc = a
	map.attach_session(session)
	map.fuel.session = null   # no filling stations in the arcade
	map.vehicles.session = null
	map.net.session = null
	map.overlay.set_marks([])
	map.focus(sim.PL[pid].cid)
	map_ui.visible = false
	hud.visible = false
	arc_ui.start(session, a, map)
	Music.game()
	_company_dialog(func(): toasts.push("", "Гра почалась", "Проведіть перший маршрут від хабу %s і поставте на нього машину" % sim.PL[pid].name))


## «Фронт»: only the land and the borders on the map (no towns, roads, railways, ports)
func _front_dark(on: bool) -> void:
	var off := {}
	if on:
		for k in ["hub", "v_road", "v_rail", "v_sea", "v_air", "mark", "fuel", "s_city", "s_town", "cp", "r2", "r3", "roads", "rail", "rails", "port", "air", "toll", "hban", "front"]:
			off[k] = true
	MapVis.off = off
	MapVis.ver += 1
	map.apply_vis()


## «Фронт» (test): the war begins — the player's state, its capital on triangle t
func _play_front(cid: int, t: int) -> void:
	var sim := session.sim
	session.set_speed(1)
	var f := Front.new()
	f.start(sim, cid, t, _ng.diff, int(_args.get("frpl", _ng.players)))
	session.fr = f
	_front_dark(true)
	map.focus(-1)
	map_ui.visible = false
	hud.visible = false
	front_ui.start(session, f, map)
	var c: Vector2 = f.cen[int(f.F[cid].cap)]
	map.camera.look_at_point(Vector2(c.x, c.y + .3), 9.0)
	Music.game()


func _front_over(why: String) -> void:
	var A: Dictionary = session.fr.F[session.fr.me]
	var c := Ui.vbox(10, [Ui.note("Усіх суперників розгромлено." if why == "win" else "Вашу державу розгромлено."),
		Ui.label("Час: %02d:%02d · захоплено трикутників: %d · втрачено: %d" % [int(session.fr.t) / 60, int(session.fr.t) % 60, int(A.took), int(A.lost)], 14, Ui.FG)])
	modals.push({"icon": "flag", "eyebrow": "Фронт", "title": "Перемога" if why == "win" else "Поразка", "content": c, "width": 520, "choices": [
		{"t": "Головне меню", "center": true, "f": func():
			_end_game()
			_show_menu()}]})


## the arcade is over: the reputation is gone, or the money
func _arcade_over(why: String) -> void:
	var A: Dictionary = session.arc.A
	var c := Ui.vbox(10, [Ui.note("Репутацію втрачено: замовники пішли до інших перевізників." if why == "rep" else "Гроші закінчились: компанія банкрут."),
		Ui.label("Днів: %d · доставлено: %s · зароблено: %s · міст у мережі: %d" % [int(A.t), Ui.grp(A.stat.done), Ui.usd(A.stat.earned), A.towns.size()], 14, Ui.FG)])
	modals.push({"icon": "flag", "eyebrow": "Аркада", "title": "Гру завершено", "content": c, "width": 520, "choices": [
		{"t": "Головне меню", "center": true, "f": func():
			_end_game()
			_show_menu()}]})


func _pick_done(pid: int) -> void:
	_picking = false
	for n in [_pick_bar, _pick_tip]:
		if n != null:
			n.queue_free()
	_pick_bar = null
	_pick_tip = null
	if session.arcade:
		_play_arcade(pid)
		return
	_tut_hold = true   # the tutorial starts once the company has its name
	if not session.inf and not session.pol:   # the company's start in this frame, the map and the panels in the next: two short frames, not one long stall
		var ss := session
		ss.choose_hq(pid, false)
		await get_tree().process_frame
		if session != ss:
			return
		_play(pid, false, false, true)
	else:
		_play(pid, false)
	_tut_hold = false
	if session.inf:   # «Інфраструктура»: the corporation's name, no tutorial of the logistics
		session.sim.CO.tut = -1
		tutorial.visible = false
	if session.pol:   # «Держава»: no company, no tutorial of the logistics — the country's name and flag, its first settlement
		session.sim.CO.tut = -1
		tutorial.visible = false
		_country_dialog()
		return
	_company_dialog(func():
		var CO: Dictionary = session.sim.CO
		if int(CO.get("tut", -1)) >= 0:
			tutorial.start(int(CO.tut)))
	var hp: Dictionary = session.sim.PL[pid]
	if session.inf:   # the whole world in view
		for i in 3:
			await get_tree().process_frame
		map.camera.look_at_point(Vector2(0, .55), map.camera.world_size.x * .8)
		return
	# the company's first frames are heavy (its board, the layers): the camera sets off after them, so the
	# glide to the headquarters starts smooth instead of with a jump
	for i in 3:
		await get_tree().process_frame
	map.camera.look_at_point(Vector2(hp.x, hp.z + .3), 6.0)


## started: choose_hq is done already (_pick_done, a frame before)
func _play(hq: int, auto_decisions: bool, loaded: bool = false, started: bool = false) -> void:
	if started:
		pass
	elif not loaded:
		session.choose_hq(hq, auto_decisions)
	else:   # the hour the game was saved at
		session.paused_fr = clampf(float(session.sim.CO.get("lastFr", 0.0)), 0, .999)
	session.set_speed(1 if session.inf and not loaded else 0)   # «Інфраструктура»: a new world runs at once
	map.attach_session(session)
	_licence_view()   # the countries in play: a changed set builds the roads and the marks of the part in play anew
	if map.marks_sim != session.sim:   # the set did not change: the toll motorways and bans of the whole world
		map.overlay.set_marks(session.sim.road_mark_segs() if session.sim.road_rules else [])
		map.marks_sim = session.sim
	session.day_passed.connect(func(_d): _licence_view())   # a licence bought, a test that changed it
	map.apply_vis()
	wins = Windows.new(session.sim)
	wins.acted.connect(_on_act)
	wins.open_win.connect(func(id): if hud.open_window != id: _toggle_window(id))
	wins.goto_place.connect(_goto_place)
	wins.pol_town.connect(func(id):
		var t: Variant = PolProd.town(session.sim, id)
		if t == null:
			return
		if win.visible:
			_toggle_window("")
		map_ui.show_pol_town(id)
		map.camera.look_at_point(Vector2(t.x, t.z + .3), 5.0))
	wins.select_job.connect(func(j): map_ui.select_job(j, true))
	map_ui.attach(session, map)
	map_ui.planner = planner
	planner.attach(session, map)
	netp.attach(session, map)
	map_ui.netp = netp
	ruler.attach(session, map)
	map_ui.ruler = ruler
	course.attach(session, map, planner)
	map_ui.course = course
	if not map_ui.reroute.is_connected(_reroute):
		map_ui.reroute.connect(_reroute)
	wins.plan_order.connect(_plan)
	wins.net_dialog.connect(_net_dialog)
	wins.country_hubs.connect(func(cid):   # «Відкрити хаб у країні»: its cities, to buy or rent a hub
		var sm := session.sim
		modals.push({"icon": "building", "eyebrow": "Відкрити хаб", "title": sm.states[cid].name, "close": true, "width": 760,
			"content": wins.country_hub_list(cid, func(): modals.clear())}))
	_warm_flags(session.sim)
	wins.show_order.connect(func(k): map_ui.show_order(k))   # the buttons flip themselves (Windows._show_flip)
	map_ui.prev_gone.connect(wins.show_clear)
	wins.move_vehicle.connect(func(v):
		if win.visible:
			_toggle_window("")
		map_ui.move_start(v))
	session.day_passed.connect(func(_d): _grade_check())
	_grade_check()
	# the tutorial: a new game on «Навчальна», or a saved one in the middle of it
	var CO: Dictionary = session.sim.CO
	if not loaded and session.sim.diff == 0 and not _args.has("notut") and not session.sim.CO.has("pol"):
		CO.tut = int(_args.get("tut", "0"))
	if int(CO.get("tut", -1)) >= 0 and not _tut_hold:
		tutorial.start(int(CO.tut))
	else:
		tutorial.visible = false
	if not session.speed_refused.is_connected(_speed_refused):
		session.speed_refused.connect(_speed_refused)
	map_ui.visible = true
	hud.visible = true
	Music.game()
	var p: Dictionary = session.sim.PL[hq]
	map.camera.look_at_point(Vector2(p.x, p.z + .3), 6.0)


## a decision of the game (Sim.co_modal) as a dialog
func _decision(spec: Dictionary) -> Dictionary:
	var ic: Array = DEC_ICON.get(spec.get("kind", ""), ["alert", "warn"])
	var ch := []
	for c in spec.choices:
		ch.append({"t": c.t, "d": c.get("d", ""), "f": c.f})
	return {"icon": ic[0], "tone": ic[1], "eyebrow": session.sim.CO.name, "title": spec.get("title", ""), "body": spec.get("body", ""), "choices": ch}


# ---------- windows ----------
const WIN_HEAD := {"natGov": ["crown", "Уряд"], "natRes": ["scale", "Ресурси країни"], "natTrade": ["trade", "Торгівля"], "natBuild": ["crane", "Будівництво"], "natDip": ["handshake", "Дипломатія"], "natWar": ["swords", "Війни"], "natCards": ["mail", "Рішення"], "infCorp": ["org", "Корпорація"], "infLines": ["road", "Лінії"], "infWorld": ["chart", "Економіка світу"], "infEnts": ["factory", "Підприємства"], "infCities": ["home", "Міста"],
	"infStates": ["flag", "Держави"], "infCity": ["home", "Місто"], "infCtr": ["briefcase", "Контракти"], "infNews": ["news", "Новини"], "polState": ["flag", "Держава"], "polWorld": ["org", "Світ"], "polEcon": ["factory", "Економіка"], "polMarket": ["chart", "Світовий ринок"], "polDip": ["handshake", "Дипломатія"], "polAlly": ["shield", "Альянси"], "polArmy": ["fist", "Армія"], "polWar": ["swords", "Війни"], "polTech": ["atom", "Технології"], "polNews": ["news", "Новини світу"], "polProd": ["gear", "Виробництво"], "coHome": ["briefcase", "Компанія"], "coJobs": ["box", "Біржа вантажів"], "coTrips": ["road", "Рейси в дорозі"], "coFleet": ["truck", "Автопарк"],
	"coNet": ["globe", "Мережа хабів"], "coStaff": ["users", "Персонал і менеджмент"], "coFin": ["coins", "Фінанси"], "news": ["news", "Стрічка новин"],
	"coCargo": ["check", "Прийняті вантажі"], "coInd": ["factory", "Промисловість"]}


func _toggle_window(id: String) -> void:
	if id == "ruler":   # not a window: the measuring tool on the map
		toggle_ruler()
		return
	if hud.open_window == id or id == "":
		hud.open_window = ""
		win.visible = false
		_tree_tick()
		return
	if ruler.on:   # a window and the ruler stand in the same place: the window takes it
		ruler.close("")
	hud.open_window = id
	var vs := get_viewport().get_visible_rect().size
	win.position = Vector2(78, 84)
	# the windows of the left rail: one width («Інфраструктура»: narrower, and what they show never widens them)
	var inf := session != null and InfWorld.on(session.sim)
	win.scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER if inf else ScrollContainer.SCROLL_MODE_DISABLED
	win.size = Vector2(minf(660.0 if inf and not id.begins_with("nat") else 760.0, vs.x - 460), vs.y - 170)
	win.custom_minimum_size = win.size
	win.visible = true
	_win_tick(true)


var _win_day := -1.0
var _win_sig: Array = []
var _win_sig_t := 0
var _win_building := false
var _win_dirty := false


## the content of the open window, built again every game day and after every action
func _win_tick(force: bool = false) -> void:
	var sim := session.sim
	if not force and ((sim.day == _win_day and not _win_dirty) or session.day_busy()):
		return   # nothing new, or the new day is still being worked out
	if not force and _win_day >= 0 and (win.scroll as SmoothScroll).busy():
		return   # later: the content does not change under the reader's hand
	# a new day: the window changes in small steps over a few frames; opening it or an action: at once
	var smooth := not force and _win_day >= 0 and hud.open_window == _win_id
	if smooth and _win_building:
		return   # the update before is still being built: this one comes after it
	_win_day = sim.day
	_win_dirty = false
	var id := hud.open_window
	var opened := id != _win_id   # another window: what the last one showed goes at once
	_win_id = id
	if smooth and _args.has("perf"):
		print("PERF day %.1f ms" % (Perf.acc.get("co_day", 0) / 1000.0))
	var h: Array = WIN_HEAD.get(id, ["info", id])
	if id == "coNet" and sim.alt():   # the alternative balance: the hubs are terminals
		h = ["globe", "Термінали"]
	if id == "coJobs" and sim.CO.has("ind"):   # «Альтернатива»: long contracts instead of one-off orders
		h = ["box", "Біржа контрактів"]
	if id == "coCargo" and sim.CO.has("ind"):
		h = ["check", "Контракти й вантажі"]
	var who: String = sim.states[int(sim.CO.pol.me)].name if sim.CO.has("pol") and not InfWorld.on(sim) else sim.CO.name   # «Держава»: the country, not the company
	win.set_head(h[0], "%s · %s" % [who, Ui.date_str(sim.date)], h[1])
	if smooth:
		await get_tree().process_frame   # not in the frame the day was computed in
		if hud.open_window != id:
			return
	var keep := win.scroll.scroll_vertical
	var t0 := Time.get_ticks_usec()
	Perf.begin("window.build")
	var off := VBoxContainer.new()
	if id == "news":
		for i in range(sim.news.size() - 1, maxi(-1, sim.news.size() - 60), -1):
			var n: Array = sim.news[i]
			var dot := ColorRect.new()
			dot.custom_minimum_size = Vector2(7, 7)
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			dot.color = {"good": Ui.GOOD, "bad": Ui.BAD, "warn": Ui.WARN}.get(n[0], Ui.ACCENT)
			var t := Ui.note(n[2])
			t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			off.add_child(Ui.hbox(10, [dot, t]))
		if sim.news.is_empty():
			off.add_child(Ui.note("Поки що новин немає.", Ui.MUTED))
	else:
		# every build goes over as many frames as it needs (a few ms each): the content shown stays until the new
		# one is ready; of builds that overlap, the latest is the one shown
		if opened:
			win.clear_body()
		_build_gen += 1
		var bg := _build_gen
		_win_building = smooth
		await wins.build(id, off, not opened)   # a window just opened: built whole in one frame, shown complete
		if bg == _build_gen:
			_win_building = false
		if bg != _build_gen or hud.open_window != id:   # a newer build, or the window closed or switched meanwhile
			Perf.end("window.build")
			off.free()
			return
	Perf.end("window.build")
	var t_build := Time.get_ticks_usec() - t0
	_swap_gen += 1
	if smooth:
		var gen := _swap_gen
		await get_tree().process_frame   # the build and the swap in different frames too
		if gen != _swap_gen:
			off.free()
			return
		_swap_t = Time.get_ticks_usec()
		await _swap(win.body, off, gen)
	else:
		win.clear_body()
		for ch in off.get_children():
			off.remove_child(ch)
			win.body.add_child(ch)
		if not force:
			_restore_scroll(keep)
	off.free()
	_tree_tick()
	get_viewport().update_mouse_cursor_state()   # the button under the pointer lights up again
	if _args.has("perf"):
		print("PERF window %s %s: build %.1f ms%s (plans %.1f) · until shown %.1f ms" % [id, "swapped" if smooth else "built", t_build / 1000.0,
			(" in %d frames, the longest %.1f ms" % [wins.slices, wins.slice_max / 1000.0]) if wins.slices > 1 else "", Perf.acc.get("co_plan", 0) / 1000.0, (Time.get_ticks_usec() - t0) / 1000.0])


var _win_id := ""
var tree_win: WindowPanel   # «Держава»: the tree of development, to the right of the window «Держава»


## the tree of development beside the window «Держава» while it is asked for
func _tree_tick() -> void:
	var on: bool = session != null and session.sim != null and session.sim.CO.has("pol") and hud.open_window == "polState" and PolWin.tree_open and win.visible
	if tree_win == null:
		if not on:
			return
		tree_win = WindowPanel.new()
		tree_win.theme = Ui.theme()
		tree_win.close_requested.connect(func():
			PolWin.tree_open = false
			_win_tick(true))
		win.get_parent().add_child(tree_win)
	tree_win.visible = on
	if not on:
		return
	var vs := get_viewport().get_visible_rect().size
	tree_win.position = Vector2(win.position.x + win.size.x + 10, win.position.y)
	tree_win.size = Vector2(clampf(vs.x - tree_win.position.x - 14, 420, 640), win.size.y)
	tree_win.custom_minimum_size = tree_win.size
	tree_win.set_head("atom", "%s · %s" % [session.sim.states[int(session.sim.CO.pol.me)].name, Ui.date_str(session.sim.date)], "Дерево розвитку")
	var keep := tree_win.scroll.scroll_vertical
	tree_win.clear_body()
	PolWin.new(wins).tree(tree_win.body)
	await get_tree().process_frame
	tree_win.scroll.scroll_vertical = keep


var _build_gen := 0
var _swap_gen := 0
var _swap_t := 0


## replaces the children of dst by those of src a few at a time (≈4 ms a frame); a big column of the same
## kind is swapped inside, so a long list never lands in one frame. A newer build (gen) stops an older one.
func _swap(dst: Container, src: Container, gen: int) -> void:
	var i := 0
	while src.get_child_count() > 0:
		if gen != _swap_gen or not is_instance_valid(dst):
			return
		var n: Node = src.get_child(0)
		src.remove_child(n)
		if i < dst.get_child_count():
			var o: Node = dst.get_child(i)
			if o is VBoxContainer and n is VBoxContainer and o.get_script() == null and n.get_script() == null and n.get_child_count() > 3:
				await _swap(o, n, gen)
				n.free()
				i += 1
				continue
			dst.remove_child(o)
			o.queue_free()
			dst.add_child(n)
			dst.move_child(n, i)
		else:
			dst.add_child(n)
		i += 1
		if Time.get_ticks_usec() - _swap_t > 4000:
			await get_tree().process_frame
			_swap_t = Time.get_ticks_usec()
	if gen != _swap_gen or not is_instance_valid(dst):
		return
	while dst.get_child_count() > i:
		var o: Node = dst.get_child(i)
		dst.remove_child(o)
		o.queue_free()


func _restore_scroll(v: int) -> void:
	await get_tree().process_frame
	win.scroll.scroll_vertical = v


## the result of an action in a window: a toast (a dialog for a new licence), then the window again
func _on_act(res: Dictionary) -> void:
	if res.get("close_win", false):   # a window's button that works on the map (the network tool from «Місто»)
		_toggle_window("")
		return
	if res.has("inf_ent") or res.has("inf_city"):   # «Інфраструктура»: an enterprise or a settlement from a window, on the map
		var I := InfWorld.of(session.sim)
		var ent: bool = res.has("inf_ent")
		var id: int = int(res.inf_ent if ent else res.inf_city)
		var o: Dictionary = InfLayer.ent(I, id) if ent else (I.cities[id] if id >= 0 and id < I.cities.size() else {})
		if o.is_empty():
			return
		if win.visible and ent:
			_toggle_window("")
		map_ui.show_inf("ent" if ent else "city", id)
		map.camera.look_at_point(Vector2(o.x, o.z + .15), 3.0)
		return
	if res.has("inf_mark"):   # «Ресурси країни»: the works that stand for one cause, marked on the map
		InfLayer.mark = res.inf_mark
		var I := InfWorld.of(session.sim)
		var c: int = InfGov.me(session.sim)
		var cen: Vector2 = I.get("cen", {}).get(c, Vector2.ZERO)
		if win.visible:
			_toggle_window("")
		if cen != Vector2.ZERO:
			map.camera.look_at_point(cen, 7.0)
		toasts.push("", "Позначено на мапі: %d" % InfLayer.mark.size(), String(res.get("why", "")))
		return
	if res.has("inf_line"):   # «Інфраструктура»: a line from «Лінії»: its card, its network's layer, the map over it
		var L: Array = res.inf_line
		MapVis.set_inf_net(String(L[0]))
		map_ui.show_inf_line(String(L[0]), String(L[1]))
		var ab: Array = InfFlow.ends(String(L[1]))
		var p := (PolProd.rnode_xz(session.sim, ab[0]) + PolProd.rnode_xz(session.sim, ab[1])) / 2.0
		if win.visible:
			_toggle_window("")
		map.camera.look_at_point(p + Vector2(0, .1), 3.0)
		return
	if res.has("inf_state"):   # «Інфраструктура»: a state from «Держави»: its card there, the map over it
		var c: int = int(res.inf_state)
		InfWin.picked = c
		map._mat.set_shader_parameter("sel", c)
		var cen: Vector2 = InfWorld.of(session.sim).get("cen", {}).get(c, Vector2.ZERO)
		if cen != Vector2.ZERO:
			map.camera.look_at_point(cen, 7.0)
		_win_day = -1
		if win.visible:
			_win_tick(true)
			_restore_scroll(0)   # its card stands at the top
		return
	if res.get("lic"):
		_licence_view()
		modals.push({"icon": "doc", "tone": "good", "eyebrow": "Нова ліцензія", "title": res.t, "body": res.d, "close": true,
			"choices": [{"t": "Чудово", "f": func(): pass}]})
	elif res.get("t", "") != "":
		toasts.push(res.get("tone", ""), res.t, res.get("d", ""))
	_win_day = -1
	if win.visible:
		_win_tick()
	map_ui.refresh()


## the alternative balance: a run of the network (a round of a hub's area, a haul, a pick-up) in a dialog
var _tw: TermWin = null   # the terminal window open last (the test hooks)


func _net_dialog(kind: String, args: Dictionary) -> void:
	var sim := session.sim
	if kind == "route":   # the route on the map: the windows and the cards step aside
		modals.clear()
		if win.visible:
			_toggle_window("")
		map_ui.close_insp()
		map_ui.close_card()
		hud.set_planning(true)
		netp.open_net(args.a, args)
		return
	if kind == "term":   # a terminal: its cargo, «Призначити рейс», the runs laid by hand
		var tw := TermWin.new(wins)
		_tw = tw
		if args.has("ed"):   # «Прокласти рейс» of a contract: the editor open with its towns
			tw.s.ed = args.ed.duplicate(true)
		var th: Variant = sim.hub_at(args.a)
		modals.push({"icon": "building", "eyebrow": ((("Термінал · хаб %d рівня" % int(th.lvl)) if int(th.lvl) < 4 else "Термінал · логістичний хаб") if th != null else "Термінал партнера") + " · " + sim.n_code(args.a), "title": sim.PL[args.a].name, "close": true, "width": 840,
			"content": tw.terminal(args.a, func(): modals.clear())})
		return
	if kind == "manage":
		modals.push({"icon": "gear", "eyebrow": "Хаби · %s · %s" % [sim.PL[args.a].name, sim.n_code(args.a)], "title": "Керування хабом", "close": true, "width": 780,
			"content": NetWin.new(wins).manage(args.a, func(): modals.clear(), args.get("pick", false))})
		return
	var t: String = {"round": "Кільцевий рейс", "trunk": "Магістральний рейс", "pick": "Забрати вантаж"}.get(kind, "Рейс")
	var sub := ""
	if args.has("a"):
		sub = sim.PL[args.a].name
	elif args.has("cs"):
		var c: Variant = sim._cs(args.cs)
		if c != null:
			sub = sim.PL[c.at].name
	modals.push({"icon": {"round": "refresh", "trunk": "send", "pick": "truck"}.get(kind, "road"), "eyebrow": "Мережа терміналів · " + sub, "title": t, "close": true, "width": 780,
		"content": NetWin.new(wins).dialog(kind, args, func(): modals.clear())})


## ACT.lpPlan: the route planner over the map; the windows, the rail and the cards step aside
func _plan(k: Dictionary) -> void:
	map_ui.show_order(null)
	wins.st.prev = -1
	var why := planner.open(k)
	if why != "":
		toasts.push("warn", "Маршрут не прокласти", why)
		return
	if win.visible:
		_toggle_window("")
	map_ui.close_insp()
	map_ui.close_card()
	hud.set_planning(true)


## grBox: a new grade of experience — news and a toast (CO.grd remembers the last one)
func _grade_check() -> void:
	var sim := session.sim
	var g := sim.co_grade()
	if sim.CO.get("grd") == null:
		sim.CO.grd = g
	elif g > sim.CO.grd and not sim.CO.has("pol"):   # «Держава»: no grades of the company
		sim.CO.grd = g
		var q: Dictionary = GameData.GRADES[g]
		sim.co_news("good", "star", "%s отримала грейд «%s»" % [sim.CO.name, q.n])
		toasts.push("good", "Новий грейд: " + q.n, " · ".join(q.u))


## srOpen: a new course for a trip under way
func _reroute(j: Dictionary) -> void:
	if wins.gr_ok("reroute"):
		var why := course.open(j)
		if why != "":
			toasts.push("warn", "Курс змінити не можна", why)
			return
		if win.visible:
			_toggle_window("")
		map_ui.close_insp()
		map_ui.close_card()
		hud.set_planning(true)


## «Виміряти відстань» on or off (the rail's button, the key M); the windows and the route planners step aside
## the map as a ball or flat (the button over the compass, G); kept in the settings
func toggle_globe() -> void:
	Settings.set_value("globe", not Globe.on)
	map.set_globe(not Globe.on)


func toggle_ruler() -> void:
	if ruler.on:
		ruler.close("")
		return
	if planner.on or netp.on or course.on:
		return
	if win.visible:
		_toggle_window("")
	map_ui.close_card()
	map_ui.close_insp()
	ruler.open_ruler()
	hud.tool_on = "ruler"


func _planner_closed(reopen: String) -> void:
	hud.tool_on = ""
	hud.set_planning(false)
	if reopen != "" and hud.open_window != reopen:
		_toggle_window(reopen)


func _speed_refused(why: String) -> void:
	toasts.push("warn", "Час на паузі", why)


func _goto_place(pid: int) -> void:
	map_ui.fly(pid)


# ---------- saving ----------
## the game as a save: the world comes back from the seed and the size
func _save_data() -> Dictionary:
	session.finish_day()   # a day half done is not saved
	var sim := session.sim
	var data := {"v": 1, "seed": GameState.world_seed, "size": _size_key, "roads": _ng.roads, "diff": sim.diff, "sim": sim.save_state()}
	if not _edit.is_empty():   # a world of the map editor: made again from its edit
		data["edit"] = _edit
	return {"data": data,
		"meta": {"name": sim.states[int(sim.CO.pol.me)].full if sim.CO.has("pol") else sim.CO.name, "col": sim.CO.get("col", "#ffb347"), "logo": sim.CO.get("logo", 0), "date": Ui.date_str(sim.date),
			"mode": "Інфраструктура" if InfWorld.on(sim) else ("Держава" if sim.CO.has("pol") else "Логістична компанія"),
			"when": Time.get_datetime_string_from_system(false, true).substr(5, 11).replace("T", " ")}}


## autosave: not while planning, in a dialog or before the headquarters
func _autosave() -> Variant:
	if not Settings.get_value("autosave"):
		return {}
	if session == null or session.sim == null or not hud.visible or planner.on or netp.on or course.on or modals.is_open():
		return {}
	var s := _save_data()
	toasts.push("", "Автозбереження", s.meta.date)
	return s


func _slots(save: bool) -> void:
	var c := Ui.vbox(8)
	var slots: Array = ["1", "2", "3"] if save else SaveSystem.SLOTS.filter(func(i): return i != "auto" or not SaveSystem.meta(i).is_empty())
	for i in slots:
		var m := SaveSystem.meta(i)
		var sw := Control.new()   # the company's logo, or an empty tile
		sw.custom_minimum_size = Vector2(36, 24)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sw.draw.connect(func():
			if m.size():
				Hud.paint_logo(sw, null, int(m.get("logo", 0)), String(m.get("col", "#ffb347")), String(m.name))
			else:
				sw.draw_rect(Rect2(Vector2.ZERO, sw.size), Color(1, 1, 1, .06)))
		var t: String = ("Автозбереження · " if i == "auto" else "") + (m.name if m.size() else "Порожній слот " + i)
		var info := Ui.vbox(2, [Ui.label(t, 14, Ui.FG, Ui.font("body", 600)), Ui.note(("%s · %s · збережено %s" % [m.get("mode", ""), m.get("date", ""), m.get("when", "")]) if m.size() else "Немає збереження")])
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row := Ui.hbox(10, [sw, info])
		var slot: String = i
		if save:
			row.add_child(Ui.btn("Перезаписати" if m.size() else "Зберегти", "pri sm", "", func():
				var s := _save_data()
				if SaveSystem.write(slot, s.data, s.meta):
					toasts.push("good", "Гру збережено", "Слот %s · %s" % [slot, s.meta.date])
				else:
					toasts.push("bad", "Не вдалося зберегти", "Немає доступу до папки збережень")
				modals.clear()))
		else:
			var b := Ui.btn("Завантажити", "pri sm", "", func():
				modals.clear()
				_load_slot(slot))
			b.disabled = m.is_empty()
			row.add_child(b)
		if m.size():
			row.add_child(Ui.btn("", "sm", "trash", func():
				SaveSystem.remove(slot)
				modals.clear()
				_slots(save)))
		c.add_child(Ui.blk(row))
	if save:
		c.add_child(Ui.note("Світ відтворюється із зерна, тому збереження компактні. Файли лежать у папці користувача гри."))
	elif session != null:
		c.add_child(Ui.note("Поточний незбережений прогрес буде втрачено."))
	if slots.is_empty():
		c.add_child(Ui.note("Збережених ігор ще немає."))
	modals.push({"icon": "doc" if save else "refresh", "eyebrow": "Збереження" if save else "Завантаження", "title": "Зберегти гру" if save else "Завантажити гру", "content": c, "close": true})


# ---------- the map editor ----------
func _open_editor(w: Dictionary) -> void:
	backdrop.visible = false
	hud.visible = false   # nothing of a game over the editor
	map_ui.visible = false
	if win.visible:
		_toggle_window("")
	editor = MapEditor.new()
	editor.theme = Ui.theme()
	editor.toast = func(tone, t, d): toasts.push(tone, t, d)
	_ui.add_child(editor)
	_ui.move_child(editor, toasts.get_index())   # under the toasts and the dialogs
	editor.start(map, map.generator(), w, _ng.base == "blank")
	editor.finished.connect(_editor_done)
	editor.cancelled.connect(func():
		modals.push({"icon": "alert", "tone": "warn", "eyebrow": "Редактор мапи", "title": "Вийти без гри?", "body": "Зміни мапи не збережуться.", "close": true, "width": 420,
			"choices": [{"t": "Вийти в меню", "f": func():
				_close_editor()
				map.edit_end()
				_show_menu()}, {"t": "Лишитися", "f": func(): pass}]}))
	Music.menu()
	toasts.push("", "Редактор мапи", "Обери державу й малюй пензлем, або створи нову")
	if _args.has("edscript"):   # test: a scripted edit, then (--edscript=go) the game on it
		await get_tree().process_frame
		editor.test_script()
		if _args.edscript == "go":
			editor._finish()
		elif _args.edscript == "cancel":   # test: out of the editor with a brush in hand, then a generated world
			await get_tree().process_frame
			_close_editor()
			map.edit_end()
			_ng.map = "gen"
			_create_world()
			return
	if _args.has("shot") and editor != null and not _args.get("edscript", "") in ["go", "cancel"]:
		for i in 30:
			await get_tree().process_frame
		await get_tree().create_timer(float(_args.get("wait", "1.5"))).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_args.shot)
		get_tree().quit()


func _close_editor() -> void:
	if editor != null:
		editor.stop()
		editor.queue_free()
		editor = null


## «Почати гру»: the edited world is made (states, board, textures) and the game starts on it
func _editor_done(e: Dictionary) -> void:
	_close_editor()
	_load_tok += 1
	_loading.visible = true
	_load_t = 0.0
	map.build_edit(e)


func _end_game() -> void:
	if arc_ui.visible or (session != null and session.arc != null):
		arc_ui.stop()
		map.focus(-1)
		map.towns.sim = null
	if front_ui.visible or (session != null and (session.fr != null or session.front)):
		front_ui.stop()
		_front_dark(false)
		map.set_colors(map.world.states.map(func(st): return Color(st.color)))
	tutorial.visible = false
	tutorial.i = -1
	if planner.on:
		planner.close()
	if netp.on:
		netp.close()
	if ruler.on:
		ruler.close()
	if course.on:
		course.close()
	if map_ui.sim != null:
		map_ui.close_insp()
		map_ui.close_card()
		map_ui.move_cancel(false)
	map_ui.visible = false
	if win.visible:
		_toggle_window("")
	if session != null:
		session.queue_free()
		session = null


func _load_slot(slot: String) -> void:
	var d: Variant = SaveSystem.read(slot)
	if d == null or not d.has("sim"):
		toasts.push("bad", "Збереження не знайдено", "Слот порожній або пошкоджений")
		return
	_end_game()
	_pending = d
	_ng.seed = int(d.seed)
	_ng.size = d.get("size", "m")
	_ng.map = "earth" if _ng.size == "earth" else "gen"
	if _ng.size == "earth":
		_ng.size = "l"
	_ng.diff = int(d.get("diff", 1))
	_ng.roads = String(d.get("roads", "norm"))
	_pending_edit = d.get("edit", {})
	if not _pending_edit.is_empty():
		_ng.map = "edit"
	_args.erase("size")
	hud.visible = false
	_create_world()


# ---------- checks ----------
func _unhandled_key_input(e: InputEvent) -> void:
	if not (e is InputEventKey) or not e.pressed or e.echo:
		return
	var act := Keys.action_for(e)
	if act != "" and session != null and session.sim != null and hud.visible and not modals.is_open():
		get_viewport().set_input_as_handled()
		_key_action(act)
		return
	# the trailer studio (scripts/ui/trailer_studio.gd): the key left of 1, by its place (` on the English layout,
	# ' on the Ukrainian); not F8 — the Godot editor stops the running game on F8
	if e.physical_keycode == TrailerStudio.KEY:
		if session != null and session.sim != null and hud.visible and not is_instance_valid(studio):
			studio = TrailerStudio.new(self)
			add_child(studio)
		return
	match e.keycode:
		KEY_F9:
			_toggle_checks()
		KEY_F3:
			perf_panel.toggle()
		KEY_F4:
			perf_rec.toggle()
		KEY_ESCAPE:
			if planner.on or netp.on or ruler.on or course.on or map_ui.mv_v != null:
				return
			if win.visible:
				_toggle_window("")
			elif map_ui.insp_open():
				map_ui.close_insp()
			elif session != null and (hud.visible or arc_ui.visible) and not modals.is_open() and not arc_ui.drawing:
				_game_menu()


var _last_speed := 1


## --hq=center: the start offered nearest to the map's centre (the trailer's story opens on it)
func _central_choice() -> int:
	var best: int = session.choices[0].id
	var bd := 1e9
	for c in session.choices:
		var p: Dictionary = session.sim.PL[c.id]
		var d := Vector2(p.x, p.z - .6).length()
		if d < bd:
			bd = d
			best = c.id
	return best


## a bound key (Keys): time, map layers, windows, a screenshot
func _key_action(act: String) -> void:
	if session.speed > 0:
		_last_speed = session.speed
	match act:
		"pause":
			session.set_speed(0 if session.speed else _last_speed)
		"speed1", "speed2", "speed3":
			session.set_speed(int(act.right(1)))
		"slower":
			session.set_speed(maxi(0, session.speed - 1))
		"faster":
			session.set_speed(mini(3, session.speed + 1))
		"shot":
			_screenshot()
		"ruler":
			toggle_ruler()
		"globe":
			toggle_globe()
		"hide_ui":   # the whole interface away (and the windows closed) for a clean picture; the key again brings it back
			if _ui.visible:
				if win.visible:
					_toggle_window("")
				map_ui.close_card()
				map_ui.close_insp()
			_ui.visible = not _ui.visible
		_:
			if act.begins_with("lay_"):
				var m := act.substr(4)
				hud.mode_dd.value = m
				hud.mode_dd._show_value()
				map.set_mode(m)
			elif act.begins_with("w_"):
				_toggle_window(act.substr(2))


## F2: the screen into the screenshots folder of the game's data
func _screenshot() -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var f := "user://screenshots/triroute-%s.png" % Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var err := get_viewport().get_texture().get_image().save_png(f)
	if err == OK:
		toasts.push("good", "Скріншот збережено", ProjectSettings.globalize_path(f))
	else:
		toasts.push("bad", "Скріншот не збережено", "Помилка %d" % err)


## the state of the game for the performance record, once a second
func _perf_context() -> Dictionary:
	var c := {"screen": "menu" if menu != null and menu.visible else ("loading" if _loading.visible else "game")}
	if session != null and session.sim != null and hud.visible:
		var CO := session.sim.CO
		c.speed = session.speed
		c.day = int(session.sim.day)
		c.zoom = snappedf(map.camera.dist, .01)
		c.yaw = snappedf(map.camera.yaw, .01)
		c.layer = map.mode
		c.map = "%d/%s/%s" % [GameState.world_seed, _size_key, _ng.roads]   # seed / size / road net: to make the world again
		c.win = hud.open_window if hud.open_window != "" else "-"
		c.dialog = modals.is_open()
		c.trips = CO.jobs.size()
		c.veh = CO.veh.size()
		c.hubs = CO.hubs.size()
		c.board = CO.board.size()
		c.wx = CO.get("wx", []).size()
		c.sandbox = CO.get("sandbox", false)
	return c


func _toggle_checks() -> void:
	_checks.visible = not _checks.visible
	if not _checks.visible:
		return
	for c in _checks.get_children():
		c.queue_free()
	var g := Ui.glass()
	_checks.add_child(g)
	var out := RichTextLabel.new()
	out.bbcode_enabled = true
	out.fit_content = true
	out.custom_minimum_size = Vector2(760, 0)
	g.add_child(Ui.margin(out, 16))
	out.append_text("[color=#ffb347]Перевіряю… (генерація кількох світів займає кілька секунд)[/color]")
	await get_tree().process_frame
	await get_tree().process_frame
	var r := TestRunner.run_all()
	out.clear()
	for l in r.lines:
		var col := "#5fd08a" if l.begins_with("ok") else "#f0625f" if l.begins_with("FAIL") else "#ffb347"
		out.append_text("[color=%s]%s[/color]\n" % [col, l])
