class_name FrontUi
extends Control
## «Фронт» (test): its own interface. The top bar (the particles, the antimatter, the land, the crystals, the
## time, the speed), the panel on the left (what is picked: a crystal and the share of its particles a swarm
## takes, or a swarm; a new crystal, the walls, the upgrades, the states at war), a card over the cell under
## the pointer. A click on the player's crystal or swarm picks it, the next click on the land sends it there;
## or the crystal placed; raising walls, the left button held drags a wall along the sides of the cells.

const W = preload("res://scripts/ui/windows.gd")

signal toast(tone: String, t: String, d: String)
signal menu_requested
signal over(why: String)

var session: GameSession
var fr: Front
var map: MapView
var frac := .5                  # the share of a city's units a troop takes
var placing := false            # a crystal being placed
var walling := false            # walls being raised (the left button: main locks it from the camera)
var _wall_down := false
var _wall_last: Variant = null
var sel := {}                   # what is picked (FrontLayer.sel)
var _top: PanelContainer
var _kpi := {}
var _speed_btns: Array = []
var _sw: ColorRect
var _name: Label
var _panel: PanelContainer
var _body: VBoxContainer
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
	_build_top()
	_panel = Ui.glass()
	_panel.position = Vector2(14, 84)
	_panel.custom_minimum_size.x = 320
	_body = Ui.vbox(10)
	_panel.add_child(Ui.margin(_body, 16, 14))
	add_child(_panel)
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
	sel = {}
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
		map.front.sel = {}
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


# ================================================================ the top bar
func _build_top() -> void:
	_top = Ui.glass()
	_top.position = Vector2(14, 14)
	add_child(_top)
	var h := Ui.hbox(18)
	_top.add_child(Ui.margin(h, 14, 8))
	_sw = ColorRect.new()
	_sw.custom_minimum_size = Vector2(14, 14)
	_sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_name = Ui.label("", 15, Ui.FG, Ui.font("display", 700))
	h.add_child(Ui.hbox(10, [_sw, Ui.vbox(0, [_name, Ui.label("ФРОНТ · ТЕСТ", 11, Ui.MUTED, Ui.font("mono", 600, 1.5))])]))
	for k in [["army", "Частинки"], ["xp", "Антиматерія"], ["land", "Територія"], ["cities", "Кристали"], ["time", "Час"]]:
		var v := Ui.num("—", 15)
		_kpi[k[0]] = v
		h.add_child(Ui.vbox(2, [Ui.label(k[1].to_upper(), 10, Ui.MUTED, Ui.font("mono", 600, 1.5)), v]))
	var sp := Ui.hbox(2)
	for i in 4:
		var b := Button.new()
		b.icon = Icons.tex(["pause", "play", "ff", "fff"][i], Ui.FG, 16)
		b.custom_minimum_size = Vector2(34, 30)
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.tooltip_text = ["Пауза", "Звичайна швидкість", "Швидше", "Найшвидше"][i]
		var n := i
		b.pressed.connect(func(): if session != null: session.set_speed(n))
		_speed_btns.append(b)
		sp.add_child(b)
	h.add_child(sp)
	var mb := Button.new()
	mb.icon = Icons.tex("menu", Ui.FG, 18)
	mb.custom_minimum_size = Vector2(34, 30)
	mb.focus_mode = Control.FOCUS_NONE
	mb.tooltip_text = "Меню гри"
	mb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mb.pressed.connect(func(): menu_requested.emit())
	h.add_child(mb)


func _refresh_top() -> void:
	var A: Dictionary = fr.F[fr.me]
	_name.text = A.name
	_sw.color = A.col
	_kpi.army.text = "%d · +%.1f/с" % [int(fr.army(A)), fr.ups(A)]
	_kpi.xp.text = "%d · +%.1f/с" % [int(A.xp), fr.xps(A)]
	_kpi.land.text = "%.1f%%" % (fr.share(A) * 100.0)
	_kpi.cities.text = str(A.cities.size())
	_kpi.time.text = "%02d:%02d" % [int(fr.t) / 60, int(fr.t) % 60]
	for i in _speed_btns.size():
		var on: bool = session.speed == i
		_speed_btns[i].add_theme_stylebox_override("normal", Ui.box(Ui.ACCENT if on else Color.TRANSPARENT))
		_speed_btns[i].icon = Icons.tex(["pause", "play", "ff", "fff"][i], Ui.ACCENT_INK if on else Ui.FG, 16)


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
		_refresh_top()
		var k := _state_key()
		if k != _key:
			if k.get_slice("|", 0) != _key.get_slice("|", 0):
				colors()   # a state fell
			_key = k
			_rebuild()
	if not sel.is_empty() and map.front.sel_pos() == null:   # the troop is gone, the city lost
		_select({})
	_hover()


func _state_key() -> String:
	var A: Dictionary = fr.F[fr.me]
	var alive := []
	for f in fr.F:
		if f.act:
			alive.append(int(f.alive))
	var parts := [placing, walling, frac, int(A.xp), str(sel), _sel_n()]
	for f in fr.F:
		if f.act:
			parts.append([int(f.n) / 5, int(fr.army(f)) / 10, f.cities.size()])
	return "%s|%s" % [str(alive), str(parts)]


func _rebuild() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	var A: Dictionary = fr.F[fr.me]
	var B := _body
	_sel_panel(A)
	B.add_child(W._sect("Кристали й стіни"))
	var cc := fr.city_cost(A)
	var cb := Ui.btn(("Скасувати" if placing else "Новий кристал · %d антиматерії" % cc), "" if placing else "pri", "" if placing else "building", func():
		var on := not placing
		_select({})
		placing = on
		walling = false
		if not placing:
			map.front.ghost = -1
		_key = "")
	cb.disabled = not placing and float(A.xp) < cc
	cb.size_flags_horizontal = Control.SIZE_FILL
	B.add_child(cb)
	B.add_child(Ui.note("Клікніть на своїй землі: малий кристал виробляє частинки й антиматерію, менше за великий." if placing else "Великий кристал дає %.0f частинок і %.0f антиматерії на секунду, малий — %.0f і %.2f." % [Front.CAP_UPS, Front.CAP_XP, Front.CITY_UPS, Front.CITY_XP], Ui.MUTED))
	var wb := Ui.btn(("Досить стін" if walling else "Зводити стіни · %d за грань" % int(Front.WALL_COST)), "" if walling else "pri", "" if walling else "shield", func():
		var on := not walling
		_select({})
		walling = on
		placing = false
		map.front.ghost = -1
		_key = "")
	wb.disabled = not walling and float(A.xp) < Front.WALL_COST
	wb.size_flags_horizontal = Control.SIZE_FILL
	B.add_child(wb)
	if walling:
		B.add_child(Ui.note("Затисніть ліву кнопку й ведіть уздовж граней клітинок біля своєї землі. Стіна %d с не дає захопити клітинки за нею. Мапу рухайте правою кнопкою." % int(Front.WALL_T), Ui.MUTED))
	B.add_child(W._sect("Покращення"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for k in Front.UP:
		grid.add_child(_up_tile(A, k))
	B.add_child(grid)
	B.add_child(W._sect("Держави у війні"))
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
		B.add_child(Ui.hbox(8, [sw, nm, v]))
	_panel.size = Vector2(320, 0)


## what is picked: a city (its units, how many a troop takes) or a troop; nothing — how to pick
func _sel_panel(A: Dictionary) -> void:
	var B := _body
	if sel.is_empty():
		B.add_child(W._sect("Частинки"))
		B.add_child(Ui.note("Клікніть на свій кристал або рій, потім — на землю, куди летіти. Рій захоплює клітинки навколо себе одну за одною і летить далі лише над захопленими.", Ui.MUTED))
		var L := []
		for i in A.cities.size():
			var c: Dictionary = A.cities[i]
			var n: int = i
			L.append(Ui.btn(("Великий кристал · %d" % int(c.n)) if c.cap else ("Кристал %d · %d" % [i, int(c.n)]), "sm", "", func(): _select({"k": "city", "i": n})))
		var mine: Array = fr.troops.filter(func(q): return q.f == fr.me)
		for q in mine.slice(0, 6):
			var id: int = q.id
			L.append(Ui.btn("Рій · %d" % int(ceil(q.n)), "sm", "", func(): _select({"k": "troop", "id": id})))
		var fl := HFlowContainer.new()
		fl.add_theme_constant_override("h_separation", 6)
		fl.add_theme_constant_override("v_separation", 6)
		for b in L:
			fl.add_child(b)
		B.add_child(fl)
		return
	if sel.k == "city":
		var c: Dictionary = A.cities[int(sel.i)]
		B.add_child(W._sect("Великий кристал" if c.cap else "Кристал"))
		B.add_child(Ui.label("У кристалі %d із %d частинок · +%.1f/с" % [int(c.n), int(fr.c_max(A, c)), fr.c_ups(A, c)], 13, Ui.FG))
		B.add_child(Ui.note("Скільки частинок випустити:", Ui.MUTED))
		var pick := func(v) -> void:
			frac = v
			_key = ""
		B.add_child(Ui.seg([[.25, "25%"], [.5, "50%"], [.75, "75%"], [1.0, "100%"]], frac, pick, true))
		B.add_child(Ui.label("Рій: %d частинок. Клікніть на землю — він полетить туди." % int(floorf(float(c.n) * frac)), 12, Ui.FG2))
	else:
		var q: Variant = fr.troop(int(sel.id))
		B.add_child(W._sect("Рій"))
		var st := "У бою" if q.fight else ("Тримає землю" if q.idle else "Летить")
		B.add_child(Ui.label("%d частинок · %s" % [int(ceil(q.n)), st], 13, Ui.FG))
		B.add_child(Ui.note("Клікніть на землю — рій полетить туди.", Ui.MUTED))
	var cb := Ui.btn("Скасувати вибір", "sm", "", func(): _select({}))
	B.add_child(cb)


## the picked one's count (the panel follows it)
func _sel_n() -> int:
	if sel.is_empty() or map.front.sel_pos() == null:
		return -1
	if sel.k == "city":
		return int(fr.F[fr.me].cities[int(sel.i)].n) / 5
	return int(fr.troop(int(sel.id)).n)


func _select(s: Dictionary) -> void:
	sel = s
	map.front.sel = s
	if not s.is_empty():
		placing = false
		walling = false
		map.front.ghost = -1
	_key = ""


func _up_tile(A: Dictionary, k: String) -> Control:
	var u: Array = Front.UP[k]
	var lv: int = int(A.up[k])
	var cost := fr.up_cost(A, k)
	var can: bool = lv < Front.UP_MAX and float(A.xp) >= cost
	var b := Button.new()
	b.custom_minimum_size = Vector2(136, 70)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if can else Control.CURSOR_ARROW
	b.add_theme_stylebox_override("normal", Ui.box(Color(1, 1, 1, .04), Ui.ACCENT if can else Ui.LINE, 1, Vector4(10, 8, 10, 8)))
	b.add_theme_stylebox_override("hover", Ui.box(Color(1, 1, 1, .08), Ui.ACCENT if can else Ui.LINE, 1, Vector4(10, 8, 10, 8)))
	b.add_theme_stylebox_override("disabled", Ui.box(Color(1, 1, 1, .02), Ui.LINE, 1, Vector4(10, 8, 10, 8)))
	b.disabled = not can
	b.tooltip_text = "%s: +%d%% за рівень. Зараз +%d%%." % [u[0], roundi(float(u[2]) * 100), roundi(float(u[2]) * 100 * lv)]
	var v := Ui.vbox(3, [Ui.hbox(6, [Ui.icon(String(u[1]), 15, Ui.ACCENT if can else Ui.MUTED), Ui.label(String(u[0]), 13, Ui.FG)]),
		Ui.label("Рівень %d / %d" % [lv, Front.UP_MAX], 11, Ui.FG2),
		Ui.num("найвищий" if lv >= Front.UP_MAX else "%d антиматерії" % cost, 11, Ui.ACCENT if can else Ui.MUTED)])
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in v.get_children():
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 10
	v.offset_top = 8
	b.add_child(v)
	b.pressed.connect(func():
		_act(fr.act_up(fr.me, k)))
	return b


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
	if placing:
		var x := _sq_at(mp)
		if x < 0 or fr.own[x] < 0:
			return
		var r := fr.act_city(fr.me, x)
		_act(r)
		if r.get("ok", false):
			placing = false
			map.front.ghost = -1
		return
	var hit := map.front.pick(mp)
	if not hit.is_empty():   # the player's city or troop: picked (again: let go)
		_select({} if str(hit) == str(sel) else hit)
		return
	if sel.is_empty():
		return
	var w: Variant = map.camera.pick_plane(mp)
	if w == null:
		return
	var to := Vector2(w.x, w.z)
	var r: Dictionary
	if sel.k == "city":
		r = fr.act_city_send(fr.me, int(sel.i), to, frac)
	else:
		r = fr.act_move(int(sel.id), to)
	if not r.get("ok", false):
		_act(r)
		return
	_select({})


func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or fr == null or not (e is InputEventKey) or not e.pressed:
		return
	if e.keycode == KEY_ESCAPE and (placing or walling or not sel.is_empty()):
		placing = false
		walling = false
		map.front.ghost = -1
		_select({})
		get_viewport().set_input_as_handled()
	elif e.keycode >= KEY_1 and e.keycode <= KEY_4:   # 1–4: a quarter … all of a city's units
		frac = (e.keycode - KEY_1 + 1) * .25
		_key = ""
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
	map.front.aim = fr.cen[x] if x >= 0 and not sel.is_empty() else null
	if x >= 0 and not sel.is_empty():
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
			Ui.label("Опір: %.1f" % (fr.g[x] * fr.dfn(fr.own[x])), 12, Ui.FG2)]
		if fr.shielded(x):
			lines.append(Ui.label("За стіною: не захопити", 12, Ui.ACCENT))
		if fr.by[x] >= 0:
			lines.append(Ui.label("Захоплює %s: %d%%" % [("ваш рій" if fr.by[x] == fr.me else String(fr.F[fr.by[x]].name)), int(fr.prog[x] * 100)], 12, Ui.WARN))
		if placing:
			var why := fr.city_why(fr.me, x)
			lines.append(Ui.label("Тут можна виростити кристал" if why == "" else why, 12, Ui.GOOD if why == "" else Ui.BAD))
		elif walling:
			var why := fr.wall_why(fr.me, map.front.wall_e)
			lines.append(Ui.label("Тут можна звести стіну" if why == "" else why, 12, Ui.GOOD if why == "" else Ui.BAD))
		elif not sel.is_empty():
			lines.append(Ui.label("Клік — рій полетить сюди", 12, Ui.ACCENT))
		_card.add_child(Ui.vbox(3, lines))
	_card.visible = true
	var vs := get_viewport_rect().size
	var cs := _card.get_combined_minimum_size()
	_card.size = cs
	var px := mp.x + 24
	if px + cs.x > vs.x - 10:
		px = mp.x - 24 - cs.x
	_card.position = Vector2(px, clampf(mp.y + 16, 10, vs.y - cs.y - 10))
