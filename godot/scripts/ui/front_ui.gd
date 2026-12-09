class_name FrontUi
extends Control
## «Фронт» (test): its own interface. The states at war at the top left, a thin bar of their strength at the
## top centre (a strip of each state's colour, as wide as its share of their land); the dock at the bottom centre (the upgrades on the left, the
## antimatter gem, a new crystal, the walls and the game's menu on the right) and a strip over it (the picked cell: its units
## and the share of them sent, or what a click does now); a card over the cell under the pointer. A click on an
## own cell with units (a crystal's) picks it, the next click on the land sends them there; or the crystal
## placed; raising walls, the left button held drags a wall along the sides of the cells.

const W = preload("res://scripts/ui/windows.gd")

signal toast(tone: String, t: String, d: String)
signal menu_requested
signal over(why: String)

var session: GameSession
var fr: Front
var map: MapView
var placing := false            # a crystal being placed
var walling := false            # walls being raised (the left button: main locks it from the camera)
var _wall_down := false
var _wall_last: Variant = null
var sel := -1                   # the picked cell (FrontLayer.sel)
var sel_g := -1                 # the picked army on its way (its id; FrontLayer.sel_g)
var _states: PanelContainer     # top left: the states at war
var _st_body: VBoxContainer
var _dock: PanelContainer       # bottom centre: the upgrades, the antimatter gem, a crystal and walls
var _dock_body: HBoxContainer
var _hint: PanelContainer       # over the dock: the picked cell, what a click does now
var _hint_body: HBoxContainer
var _gem: Gem
var _power: PowerBar            # top centre: the strength of every state at war (its share of their land)
var _truce: PanelContainer      # top centre under the bar: the seconds of the truce left
var _truce_n: Label
var _truce_track: Control
var _truce_bar: ColorRect
var _card: PanelContainer
var _card_t := -1
var _key := ""
var _t := 0.0
var _occ_ver := -1
var _occ_t := 0.0
var _over_said := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_states = Ui.glass()
	_states.position = Vector2(14, 14)
	_states.custom_minimum_size.x = 260
	_st_body = Ui.vbox(7)
	_states.add_child(Ui.margin(_st_body, 14, 12))
	add_child(_states)
	_power = PowerBar.new()
	add_child(_power)
	_truce = Ui.glass()
	_truce.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_truce.visible = false
	var tl := Ui.label("ПЕРЕМИР'Я · КОРДОНИ ЗАКРИТІ", 10, Ui.FG2, Ui.font("mono", 600))
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_truce_n = Ui.label("30", 26, Color.WHITE, Ui.font("display", 700))
	_truce_n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_truce_n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_truce_track = Control.new()
	_truce_track.custom_minimum_size = Vector2(0, 3)
	_truce_bar = ColorRect.new()
	_truce_bar.color = FrontLayer.PEACE_COL
	_truce_track.add_child(_truce_bar)
	_truce.add_child(Ui.margin(Ui.vbox(3, [tl, _truce_n, _truce_track]), 16, 8))
	add_child(_truce)
	_hint = Ui.glass()
	_hint_body = Ui.hbox(12)
	_hint.add_child(Ui.margin(_hint_body, 14, 8))
	add_child(_hint)
	_dock = Ui.glass()
	_dock_body = Ui.hbox(8)
	_dock.add_child(Ui.margin(_dock_body, 10, 7))
	add_child(_dock)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", Ui.box(Color(.035, .06, .09, .95), Ui.LINE_HI, 1, Vector4(12, 9, 12, 9)))
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	add_child(_card)


func start(s: GameSession, f: Front, m: MapView) -> void:
	session = s
	fr = f
	map = m
	placing = false
	walling = false
	sel = -1
	sel_g = -1
	_over_said = false
	_key = ""
	_occ_ver = -1
	visible = true
	map.front.fr = f
	if not map.camera.clicked.is_connected(_on_click):
		map.camera.clicked.connect(_on_click)
	colors()
	_rebuild()


func stop() -> void:
	visible = false
	fr = null
	if map != null:
		map.front.fr = null
		map.front.ghost = -1
		map.front.wall_e = -1
		map.front.sel = -1
		map.front.sel_g = -1
		map.front.aim = null
		map.front_off()
		if map.camera.clicked.is_connected(_on_click):
			map.camera.clicked.disconnect(_on_click)


## the states at war in their colours, the rest dark (each a little different, so their borders show)
func colors() -> void:
	var cols := []
	for f in fr.F:
		var k := (float((int(f.cid) * 7919) % 13) / 12.0 - .5) * .06
		cols.append(f.col if f.act and f.alive else (Color(f.col).darkened(.55) if f.act else Front.NEU_COL.lightened(k) if k > 0 else Front.NEU_COL.darkened(-k)))
	map.set_colors(cols)


# ================================================================ the panel
func _process(delta: float) -> void:
	if fr == null or not visible:
		return
	for e in fr.events:
		toast.emit(e.tone, e.t, e.d)
	fr.events = []
	if fr.over != "" and not _over_said:
		_over_said = true
		session.set_speed(0)
		colors()
		over.emit(fr.over)
	# the map: the land that changed hands, a few times a second
	_occ_t += delta
	if fr.ver != _occ_ver and _occ_t >= .045:
		_occ_t = 0.0
		_occ_ver = fr.ver
		map.set_front(fr.tex, fr.sw, fr.sh)
	_t += delta
	if _t >= .2:
		_t = 0.0
		_gem_paint()
		_power_feed()
		var k := _state_key()
		if k != _key:
			if k.get_slice("|", 0) != _key.get_slice("|", 0):
				colors()   # a state fell
			_key = k
			_rebuild()
	_place()
	if sel >= 0 and (fr.own[sel] != fr.me or (fr.u[sel] < 1 and fr.city_at(sel) == null)):   # lost, or empty
		_select(-1)
	if sel_g >= 0 and fr.group(sel_g) == null:   # there, or spent
		_select(-1)
	_hover()


func _state_key() -> String:
	var A: Dictionary = fr.F[fr.me]
	var alive := []
	for f in fr.F:
		if f.act:
			alive.append(int(f.alive))
	var parts := [placing, walling, int(A.xp), str(sel), _sel_n(), sel_g]
	for f in fr.F:
		if f.act:
			parts.append([int(f.n) / 5, int(fr.army(f)) / 10, f.cities.size()])
	return "%s|%s" % [str(alive), str(parts)]


func _rebuild() -> void:
	var A: Dictionary = fr.F[fr.me]
	_build_states()
	_build_hint(A)
	for c in _dock_body.get_children():
		_dock_body.remove_child(c)
		c.queue_free()
	var D := _dock_body
	for k in Front.UP:
		D.add_child(_up_tile(A, k))
	D.add_child(_vsep())
	_gem = Gem.new()
	D.add_child(_gem)
	_gem_paint()
	D.add_child(_vsep())
	var cc := fr.city_cost(A)
	D.add_child(_tile("building", "Кристал", "Скасувати" if placing else "%d антиматерії" % cc, placing, placing or float(A.xp) >= cc,
		"Новий малий кристал на своїй землі: виробляє юнітів і антиматерію, менше за великий.", func():
			var on := not placing
			_select(-1)
			placing = on
			walling = false
			if not placing:
				map.front.ghost = -1
			_key = ""))
	D.add_child(_tile("shield", "Стіна", "Досить" if walling else "%d за грань" % int(Front.WALL_COST), walling, walling or float(A.xp) >= Front.WALL_COST,
		"Світловий бар'єр на гранях клітинок: %d с не дає захопити клітинки за ним." % int(Front.WALL_T), func():
			var on := not walling
			_select(-1)
			walling = on
			placing = false
			map.front.ghost = -1
			_key = ""))
	D.add_child(_vsep())
	var mb := Button.new()
	mb.icon = Icons.tex("menu", Ui.FG, 20)
	mb.custom_minimum_size = Vector2(50, 0)
	mb.focus_mode = Control.FOCUS_NONE
	mb.tooltip_text = "Меню гри"
	mb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mb.add_theme_stylebox_override("normal", Ui.box(Color(1, 1, 1, .04), Ui.LINE, 1))
	mb.add_theme_stylebox_override("hover", Ui.box(Color(1, 1, 1, .09), Ui.ACCENT, 1))
	mb.add_theme_stylebox_override("pressed", Ui.box(Ui.ACCENT_SOFT, Ui.ACCENT, 1))
	mb.pressed.connect(func(): menu_requested.emit())
	D.add_child(mb)
	_dock.size = Vector2.ZERO
	_place()


func _vsep() -> Control:
	var r := ColorRect.new()
	r.color = Ui.LINE
	r.custom_minimum_size = Vector2(1, 0)
	return r


## the states at war, the biggest first
func _build_states() -> void:
	for c in _st_body.get_children():
		_st_body.remove_child(c)
		c.queue_free()
	_st_body.add_child(Ui.label("ДЕРЖАВИ У ВІЙНІ", 11, Ui.MUTED, Ui.font("mono", 600, 1.5)))
	var L: Array = fr.F.filter(func(f): return f.act)
	L.sort_custom(func(a, b): return int(a.n) > int(b.n))
	for f in L:
		var sw := ColorRect.new()
		sw.custom_minimum_size = Vector2(10, 10)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sw.color = f.col if f.alive else Color(f.col).darkened(.55)
		var nm := Ui.label(String(f.name) + ("  (ви)" if int(f.cid) == fr.me else ""), 13, Ui.FG if f.alive else Ui.MUTED)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := Ui.num(("%.1f%% · %d" % [fr.share(f) * 100.0, int(fr.army(f))]) if f.alive else "розгромлено", 12, Ui.FG2 if f.alive else Ui.MUTED)
		_st_body.add_child(Ui.hbox(8, [sw, nm, v]))
	_states.size = Vector2.ZERO


## over the dock: the picked cell (how many go), or what a click does now
func _build_hint(A: Dictionary) -> void:
	for c in _hint_body.get_children():
		_hint_body.remove_child(c)
		c.queue_free()
	var H := _hint_body
	if sel_g >= 0:
		H.add_child(Ui.label("Армія", 14, Ui.FG, Ui.font("display", 700)))
		H.add_child(Ui.num("%d" % _sel_n(), 13, Ui.FG2))
		H.add_child(Ui.label("Клік на землю — уся армія змінить маршрут; Shift — половина, Ctrl — чверть піде окремо.", 13, Ui.ACCENT))
		H.add_child(Ui.btn("Скасувати", "sm", "", func(): _select(-1)))
	elif sel >= 0:
		var c: Variant = fr.city_at(sel)
		var t: String = ("Великий кристал" if c.cap else "Кристал") if c != null else "Клітинка"
		H.add_child(Ui.label(t, 14, Ui.FG, Ui.font("display", 700)))
		H.add_child(Ui.num(("%d / %d · +%.1f/с" % [int(fr.u[sel]), int(fr.c_max(A, c)), fr.c_ups(A, c)]) if c != null else "%d" % int(fr.u[sel]), 13, Ui.FG2))
		H.add_child(Ui.label("Клік на землю — підуть усі; Shift — половина, Ctrl — чверть.", 13, Ui.ACCENT))
		H.add_child(Ui.btn("Скасувати", "sm", "", func(): _select(-1)))
	elif placing:
		H.add_child(Ui.label("Клікніть на своїй землі — там виросте кристал. Esc — скасувати.", 13, Ui.ACCENT))
	elif walling:
		H.add_child(Ui.label("Затисніть ліву кнопку й ведіть уздовж граней клітинок. Мапу рухайте правою кнопкою.", 13, Ui.ACCENT))
	else:
		H.add_child(Ui.label("Клікніть на свій кристал або армію, потім — на землю, куди йти.", 13, Ui.FG2))
	_hint.size = Vector2.ZERO
	_truce_tick()


## the truce's countdown: its seconds, a line shrinking with them, red-hot in its last five
func _truce_tick() -> void:
	_truce.visible = fr.peace()
	if not _truce.visible:
		return
	var left := fr.peace_left()
	var s := str(ceili(left))
	if _truce_n.text != s:
		_truce_n.text = s
	var hot := left < 5.0
	var pu := .5 + .5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * 1.5)
	_truce_n.add_theme_color_override("font_color", Color.WHITE.lerp(Color("#ffb070"), pu) if hot else Color.WHITE)
	_truce_bar.size = Vector2(_truce_track.size.x * left / Front.PEACE_T, 3)
	_truce_bar.color = Color("#ffb070") if hot else FrontLayer.PEACE_COL
	var ts := _truce.get_combined_minimum_size()
	ts.x = maxf(ts.x, 230.0)
	_truce.size = ts
	_truce.position = Vector2(roundf((get_viewport_rect().size.x - ts.x) * .5), 40)


## the dock and the hint at the bottom centre, the bar of strength at the top
func _place() -> void:
	var vs := get_viewport_rect().size
	var pw := clampf(vs.x * .32, 280.0, 620.0)
	_power.size = Vector2(pw, 12)
	_power.position = Vector2(roundf((vs.x - pw) * .5), 16)
	var ds := _dock.get_combined_minimum_size()
	_dock.size = ds
	_dock.position = Vector2(roundf((vs.x - ds.x) * .5), vs.y - ds.y - 14)
	var hs := _hint.get_combined_minimum_size()
	_hint.size = hs
	_hint.position = Vector2(roundf((vs.x - hs.x) * .5), _dock.position.y - hs.y - 8)


## the bar of strength: the states at war, the biggest first; their share of the land they hold together
func _power_feed() -> void:
	var L: Array = fr.F.filter(func(f): return f.act and f.alive)
	L.sort_custom(func(a, b): return int(a.n) > int(b.n))
	var tot := 0.0
	for f in L:
		tot += float(f.n)
	var parts := []
	var tip := []
	for f in L:
		var sh := float(f.n) / maxf(1.0, tot)
		parts.append([int(f.cid), f.col, sh, int(f.cid) == fr.me])
		tip.append("%s%s — %.0f%%" % [f.name, "  (ви)" if int(f.cid) == fr.me else "", sh * 100.0])
	_power.target(parts)
	_power.tooltip_text = "Сила держав у війні (частка їхньої спільної землі):\n" + "\n".join(tip)


func _gem_paint() -> void:
	if _gem == null or fr == null:
		return
	var A: Dictionary = fr.F[fr.me]
	_gem.xp = float(A.xp)
	_gem.rate = fr.xps(A)
	_gem.fill = clampf(float(A.xp) / maxf(1.0, fr.city_cost(A)), 0.0, 1.0)
	_gem.col = A.col
	_gem.tooltip_text = "Антиматерія: %d, +%.1f за секунду. Новий кристал — %d, стіна — %d за грань, покращення — від %d." % [int(A.xp), fr.xps(A), fr.city_cost(A), int(Front.WALL_COST), _cheapest_up(A)]
	_gem.queue_redraw()


func _cheapest_up(A: Dictionary) -> int:
	var m := 1 << 30
	for k in Front.UP:
		if int(A.up[k]) < Front.UP_MAX:
			m = mini(m, fr.up_cost(A, k))
	return m if m < 1 << 30 else 0


## the picked cell's or army's count (the strip follows it)
func _sel_n() -> int:
	if sel_g >= 0:
		var G: Variant = fr.group(sel_g)
		return int(round(float(G.n))) if G != null else -1
	return int(fr.u[sel]) if sel >= 0 else -1


## an army on its way picked: the next click on the land turns it there
func _select_g(id: int) -> void:
	_select(-1)
	sel_g = id
	map.front.sel_g = id
	placing = false
	walling = false
	map.front.ghost = -1
	_key = ""


## the player's army on its way under the pointer (its id), -1 none
func _army_at(mp: Vector2) -> int:
	var best := -1
	var bd := 16.0 * map.front.dpr
	for G in fr.groups:
		if int(G.f) != fr.me:
			continue
		var w: Vector2 = fr.head(G, fr.alpha())
		var v := Vector3(w.x, 0, w.y)
		if map.camera.behind(v):
			continue
		var d := map.camera.proj(v).distance_to(mp)
		if d < bd:
			bd = d
			best = int(G.id)
	return best


func _select(k: int) -> void:
	sel = k
	map.front.sel = k
	sel_g = -1
	map.front.sel_g = -1
	if k >= 0:
		placing = false
		walling = false
		map.front.ghost = -1
	_key = ""


## a square button of the dock: an icon, a name, a line under it; lit while on
func _tile(ic: String, title: String, sub: String, on: bool, can: bool, tip: String, cb: Callable, pips := -1) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(118, 56)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if can else Control.CURSOR_ARROW
	var bg := Ui.ACCENT_SOFT if on else Color(1, 1, 1, .04)
	b.add_theme_stylebox_override("normal", Ui.box(bg, Ui.ACCENT if can or on else Ui.LINE, 2 if on else 1))
	b.add_theme_stylebox_override("hover", Ui.box(Color(1, 1, 1, .09) if not on else bg, Ui.ACCENT if can or on else Ui.LINE, 2 if on else 1))
	b.add_theme_stylebox_override("pressed", Ui.box(Ui.ACCENT_SOFT, Ui.ACCENT, 2))
	b.add_theme_stylebox_override("disabled", Ui.box(Color(1, 1, 1, .02), Ui.LINE, 1))
	b.disabled = not can
	b.tooltip_text = tip
	var ic_t := Ui.icon(ic, 15, Ui.ACCENT if can or on else Ui.MUTED)
	var top := Ui.hbox(5, [ic_t, Ui.label(title, 12, Ui.FG if can or on else Ui.FG2)])
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	var rows: Array = [top]
	if pips >= 0:
		var ph := Ui.hbox(3)
		ph.alignment = BoxContainer.ALIGNMENT_CENTER
		for i in Front.UP_MAX:
			var r := ColorRect.new()
			r.custom_minimum_size = Vector2(9, 3)
			r.color = Ui.ACCENT if i < pips else Color(1, 1, 1, .14)
			ph.add_child(r)
		rows.append(ph)
	rows.append(Ui.num(sub, 10, Ui.ACCENT if can or on else Ui.MUTED))
	var v := Ui.vbox(2, rows)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	for c in v.get_children():
		if c is Label:
			c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in v.find_children("*", "Control", true, false):
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(v)
	b.pressed.connect(cb)
	return b


func _up_tile(A: Dictionary, k: String) -> Control:
	var u: Array = Front.UP[k]
	var lv: int = int(A.up[k])
	var cost := fr.up_cost(A, k)
	var can: bool = lv < Front.UP_MAX and float(A.xp) >= cost
	return _tile(String(u[1]), String(u[0]), "найвищий" if lv >= Front.UP_MAX else "%d антиматерії" % cost, false, can,
		"%s: +%d%% за рівень. Зараз +%d%%, рівень %d з %d." % [u[0], roundi(float(u[2]) * 100), roundi(float(u[2]) * 100 * lv), lv, Front.UP_MAX],
		func(): _act(fr.act_up(fr.me, k)), lv)


func _act(r: Dictionary) -> void:
	if r.has("t"):
		toast.emit(String(r.get("tone", "")), String(r.t), String(r.get("d", "")))
	_key = ""


# ================================================================ the map
func _sq_at(mp: Vector2) -> int:
	var w: Variant = map.camera.pick_plane(mp)
	if w == null:
		return -1
	return fr.sq_at(w.x, w.z)


## raising walls: the button held, every side of a cell the pointer passes near gets one
func _unhandled_input(ev: InputEvent) -> void:
	if not visible or fr == null or not walling or fr.over != "":
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_wall_down = ev.pressed
		_wall_last = null
		if ev.pressed:
			_wall_to(ev.position)
		get_viewport().set_input_as_handled()
	elif ev is InputEventMouseMotion and _wall_down:
		_wall_to(ev.position)


func _wall_to(mp: Vector2) -> void:
	var w: Variant = map.camera.pick_plane(mp)
	if w == null:
		return
	var b := Vector2(w.x, w.z)
	var a: Vector2 = b if _wall_last == null else _wall_last
	_wall_last = b
	var n := maxi(1, int(ceil(a.distance_to(b) / .02)))
	for k in n + 1:
		var e := fr.edge_at(a.lerp(b, float(k) / n))
		if e < 0 or (fr.walls.has(e) and int(fr.walls[e].f) == fr.me):
			continue
		var why := fr.wall_why(fr.me, e)
		if why == "Бракує антиматерії":
			_act({"tone": "warn", "t": "Стіни більше не буде", "d": why})
			_wall_down = false
			return
		if why == "":
			fr.act_wall(fr.me, e)
	_key = ""


func _on_click(mp: Vector2) -> void:
	if fr == null or not visible or fr.over != "":
		return
	var x := _sq_at(mp)
	if placing:
		if x < 0:
			return
		var r := fr.act_city(fr.me, x)
		_act(r)
		if r.get("ok", false):
			placing = false
			map.front.ghost = -1
		return
	var g := _army_at(mp)
	if g >= 0:   # an army on its way: picked (again: let go)
		if g == sel_g:
			_select(-1)
		else:
			_select_g(g)
		return
	if x < 0:
		return
	if sel_g >= 0:   # the picked army turned there
		var w0: Variant = map.camera.pick_plane(mp)
		var r0 := fr.act_move(fr.me, sel_g, Vector2(w0.x, w0.z), _mod_frac())
		if not r0.get("ok", false):
			_act(r0)
			return
		_select(-1)
		return
	var mine: bool = fr.own[x] == fr.me and (fr.u[x] >= 1 or fr.city_at(x) != null)
	if sel < 0 or x == sel or (mine and fr.city_at(x) != null):   # an own cell with units, a crystal: picked
		_select(-1 if x == sel or not mine else x)
		return
	var w: Variant = map.camera.pick_plane(mp)
	var r := fr.act_send(fr.me, sel, Vector2(w.x, w.z), _mod_frac())
	if not r.get("ok", false):
		_act(r)
		return
	_select(-1)


## how many of the picked units go: a plain click — all, with Shift — half, with Ctrl — a quarter
func _mod_frac() -> float:
	if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META):
		return .25
	if Input.is_key_pressed(KEY_SHIFT):
		return .5
	return 1.0


func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or fr == null or not (e is InputEventKey) or not e.pressed:
		return
	if e.keycode == KEY_ESCAPE and (placing or walling or sel >= 0 or sel_g >= 0):
		placing = false
		walling = false
		map.front.ghost = -1
		_select(-1)
		get_viewport().set_input_as_handled()


var force_hover := Vector2(-1, -1)   # tests: the pointer here


func _hover() -> void:
	var mp := get_viewport().get_mouse_position() if force_hover.x < 0 else force_hover
	var x := -1
	if force_hover.x >= 0 or get_viewport().gui_get_hovered_control() == null:
		x = _sq_at(mp)
	if x >= 0 and fr.own[x] < 0:
		x = -1
	map.front.ghost = x if placing else -1
	var picked := sel >= 0 or sel_g >= 0
	map.front.aim = fr.cen[x] if x >= 0 and picked else null
	if x >= 0 and picked:
		var w: Variant = map.camera.pick_plane(mp)
		map.front.aim = Vector2(w.x, w.z) if w != null else fr.cen[x]
	map.front.aim_ok = x >= 0
	map.front.ghost_ok = placing and x >= 0 and fr.city_why(fr.me, x) == ""
	map.front.wall_e = -1
	if walling and x >= 0:
		var w: Variant = map.camera.pick_plane(mp)
		if w != null:
			map.front.wall_e = fr.edge_at(Vector2(w.x, w.z))
			map.front.wall_ok = fr.wall_why(fr.me, map.front.wall_e) == ""
	if x < 0:
		_card.visible = false
		_card_t = -1
		return
	if x != _card_t or int(fr.t * 5) != int(_card.get_meta("t", -1)):
		_card_t = x
		_card.set_meta("t", int(fr.t * 5))
		for c in _card.get_children():
			_card.remove_child(c)
			c.queue_free()
		var o: Dictionary = fr.F[fr.own[x]]
		var who: String = ("Ваша земля" if int(o.cid) == fr.me else String(o.name)) if o.act else "%s · нейтральна" % o.name
		var sw := ColorRect.new()
		sw.custom_minimum_size = Vector2(10, 10)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sw.color = o.col
		var lines := [Ui.hbox(8, [sw, Ui.label(who, 13, Ui.FG, Ui.font("display", 700))]),
			Ui.label("Юнітів: %d · опір: %.1f" % [int(fr.u[x]), fr.base(x) * fr.dfn(fr.own[x])], 12, Ui.FG2)]
		if fr.shielded(x):
			lines.append(Ui.label("За стіною: не захопити", 12, Ui.ACCENT))
		elif fr.peace() and fr.reg[x] != fr.me and fr.own[x] != fr.me:
			lines.append(Ui.label("Перемир'я: кордон закритий", 12, Ui.ACCENT))
		if fr.by[x] >= 0:
			lines.append(Ui.label("Захоплює %s: %d%%" % [("ваші юніти" if fr.by[x] == fr.me else String(fr.F[fr.by[x]].name)), int(fr.prog[x] * 100)], 12, Ui.WARN))
		if placing:
			var why := fr.city_why(fr.me, x)
			lines.append(Ui.label("Тут можна виростити кристал" if why == "" else why, 12, Ui.GOOD if why == "" else Ui.BAD))
		elif walling:
			var why := fr.wall_why(fr.me, map.front.wall_e)
			lines.append(Ui.label("Тут можна звести стіну" if why == "" else why, 12, Ui.GOOD if why == "" else Ui.BAD))
		elif sel_g >= 0:
			lines.append(Ui.label("Клік — армія піде сюди", 12, Ui.ACCENT))
		elif sel >= 0 and x != sel:
			lines.append(Ui.label("Клік — армія піде сюди", 12, Ui.ACCENT))
		elif sel < 0 and fr.own[x] == fr.me and fr.u[x] >= 1:
			lines.append(Ui.label("Клік — вибрати цю армію", 12, Ui.ACCENT))
		_card.add_child(Ui.vbox(3, lines))
	_card.visible = true
	var vs := get_viewport_rect().size
	var cs := _card.get_combined_minimum_size()
	_card.size = cs
	var px := mp.x + 24
	if px + cs.x > vs.x - 10:
		px = mp.x - 24 - cs.x
	_card.position = Vector2(px, clampf(mp.y + 16, 10, vs.y - cs.y - 10))



## the antimatter: a crystal that fills up towards the next small crystal, the amount in it, the rate under it
class Gem extends Control:
	var xp := 0.0
	var rate := 0.0
	var fill := 0.0
	var col := Color.WHITE

	func _init() -> void:
		custom_minimum_size = Vector2(112, 56)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _draw() -> void:
		var c := Vector2(size.x * .5, 21)
		var r := 20.0
		var dia := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
		var ac := Ui.ACCENT
		var t := Time.get_ticks_msec() / 1000.0
		if fill >= 1.0:   # enough for a crystal: it glows
			var g := .5 + .5 * sin(t * 3.0)
			for i in 4:
				var rr := r + 4.0 + i * 3.0
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -rr), c + Vector2(rr, 0), c + Vector2(0, rr), c + Vector2(-rr, 0)]), Color(ac, (.06 + .05 * g) * (1.0 - i * .22)))
		draw_colored_polygon(dia, Color(.02, .05, .08, .9))
		if fill > 0.0:   # the antimatter in it, from the bottom up
			var y := c.y + r - 2.0 * r * fill
			var cut := PackedVector2Array([Vector2(c.x - r - 1, y), Vector2(c.x + r + 1, y), Vector2(c.x + r + 1, c.y + r + 1), Vector2(c.x - r - 1, c.y + r + 1)])
			for poly in Geometry2D.intersect_polygons(dia, cut):
				draw_colored_polygon(poly, Color(ac, .55))
				var top := []
				for p in poly:
					if absf(p.y - y) < .01:
						top.append(p)
				if top.size() == 2 and fill < 1.0:   # the surface, a little wave of light
					draw_line(top[0], top[1], Color(1, 1, 1, .55 + .2 * sin(t * 4.0)), 1.5, true)
		# the facets
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(-r, 0), c]), Color(1, 1, 1, .1))
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c]), Color(1, 1, 1, .04))
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, r), c + Vector2(r, 0), c]), Color(0, 0, 0, .12))
		var rim := dia.duplicate()
		rim.append(dia[0])
		draw_polyline(rim, ac.lightened(.3), 2.0, true)
		draw_line(c + Vector2(0, -r), c + Vector2(0, r), Color(1, 1, 1, .12), 1.0, true)
		draw_line(c + Vector2(-r, 0), c + Vector2(r, 0), Color(1, 1, 1, .12), 1.0, true)
		var f := Ui.font("display", 700)
		var s := str(int(xp))
		var fs := 15 if s.length() < 4 else 12
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var p := Vector2(c.x - w.x * .5, c.y + fs * .36)
		for o in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
			draw_string(f, p + o, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, .7))
		draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		var m := Ui.font("mono", 600, 1.0)
		var s2 := "АНТИМАТЕРІЯ +%.1f/с" % rate
		var w2 := m.get_string_size(s2, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
		draw_string(m, Vector2(c.x - w2.x * .5, size.y - 1), s2, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Ui.FG2)

	func _process(_d: float) -> void:
		if fill > 0.0:
			queue_redraw()



## a thin bar: a strip for each state in its colour, as wide as its share; the widths glide to new shares; the
## player's strip outlined and lit
class PowerBar extends Control:
	var parts: Array = []   # [cid, colour, share (shown), mine]
	var want := {}          # cid → its share now

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func target(p: Array) -> void:
		var old := {}
		for e in parts:
			old[e[0]] = e[2]
		parts = []
		want = {}
		for e in p:
			want[e[0]] = e[2]
			parts.append([e[0], e[1], old.get(e[0], e[2]), e[3]])

	func _process(dt: float) -> void:
		var k := 1.0 - exp(-dt * 4.0)
		var moved := false
		for e in parts:
			var w: float = want.get(e[0], 0.0)
			if absf(e[2] - w) > .0005:
				e[2] = lerpf(e[2], w, k)
				moved = true
		if moved or Engine.get_process_frames() % 10 == 0:
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r.grow(3), Color(0.02, 0.04, 0.06, .78), true)
		draw_rect(r.grow(3), Color(1, 1, 1, .12), false, 1.0)
		var tot := 0.0
		for e in parts:
			tot += e[2]
		var x := 0.0
		var mine := Rect2()
		var t := Time.get_ticks_msec() / 1000.0
		for e in parts:
			var w: float = size.x * e[2] / maxf(.0001, tot)
			var seg := Rect2(Vector2(x, 0), Vector2(w, size.y))
			var col: Color = e[1]
			draw_rect(seg, col, true)
			draw_rect(Rect2(seg.position, Vector2(w, size.y * .4)), Color(1, 1, 1, .18), true)   # a sheen on top
			if x > 0:
				draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0, 0, 0, .55), 1.0)
			if e[3]:
				mine = seg
			x += w
		if mine.size.x > 0:
			var g := .6 + .4 * sin(t * 3.0)
			draw_rect(mine.grow(1.5), Color(1, 1, 1, .7 + .3 * g), false, 2.0)
			draw_colored_polygon(PackedVector2Array([Vector2(mine.get_center().x - 5, size.y + 4), Vector2(mine.get_center().x + 5, size.y + 4), Vector2(mine.get_center().x, size.y + 9)]), Color.WHITE)
