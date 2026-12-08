class_name FrontUi
extends Control
## «Фронт» (test): its own interface. The top bar (the army, the experience, the land, the cities, the time, the
## speed), the panel on the left (the share of the army a wave takes, a new city, the upgrades, the states at
## war), a card over the triangle under the pointer. A click on the map: a wave there, or the city placed.

const W = preload("res://scripts/ui/windows.gd")

signal toast(tone: String, t: String, d: String)
signal menu_requested
signal over(why: String)

var session: GameSession
var fr: Front
var map: MapView
var frac := .5                  # the share of the army a wave takes
var placing := false            # a city being placed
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
		map.front.hover = -1
		map.occupation_off()
		if map.camera.clicked.is_connected(_on_click):
			map.camera.clicked.disconnect(_on_click)


## the states at war in their colours, the rest dark
func colors() -> void:
	var cols := []
	for f in fr.F:
		cols.append(f.col if f.act and f.alive else (Color(f.col).darkened(.55) if f.act else Front.NEU_COL))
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
	for k in [["army", "Армія"], ["xp", "Досвід"], ["land", "Територія"], ["cities", "Міста"], ["time", "Час"]]:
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
	_kpi.army.text = "%d / %d · +%.1f/с" % [int(A.pool), int(fr.cap_of(A)), fr.ups(A)]
	_kpi.xp.text = "%d · +%.1f/с" % [int(A.xp), fr.xps(A)]
	_kpi.land.text = "%.1f%%" % (fr.share(A) * 100.0)
	_kpi.cities.text = str(A.cities.size() + (1 if A.alive else 0))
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
	if fr.ver != _occ_ver and _occ_t >= .08:
		_occ_t = 0.0
		_occ_ver = fr.ver
		map.set_occupation_fast(fr.occ, int(fr.sim.world_d.sqw), int(fr.sim.world_d.sqh))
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
	_hover()


func _state_key() -> String:
	var A: Dictionary = fr.F[fr.me]
	var alive := []
	for f in fr.F:
		if f.act:
			alive.append(int(f.alive))
	var parts := [placing, frac, int(A.xp), int(A.pool) / 10]
	for f in fr.F:
		if f.act:
			parts.append([int(f.n) / 5, int(f.pool) / 10, f.cities.size()])
	return "%s|%s" % [str(alive), str(parts)]


func _rebuild() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	var A: Dictionary = fr.F[fr.me]
	var B := _body
	B.add_child(W._sect("Наступ"))
	B.add_child(Ui.note("Клік на чужу землю — хвиля туди. На свою — підкріплення гарнізонів навколо.", Ui.MUTED))
	var pick := func(v) -> void:
		frac = v
		_key = ""
	B.add_child(Ui.seg([[.25, "25%"], [.5, "50%"], [.75, "75%"], [1.0, "100%"]], frac, pick, true))
	B.add_child(Ui.label("Хвиля: %d військ" % int(float(A.pool) * frac), 12, Ui.FG2))
	B.add_child(W._sect("Місто"))
	var cc := fr.city_cost(A)
	var cb := Ui.btn(("Скасувати" if placing else "Нове місто · %d досвіду" % cc), "" if placing else "pri", "" if placing else "building", func():
		placing = not placing
		if not placing:
			map.front.ghost = -1
		_key = "")
	cb.disabled = not placing and float(A.xp) < cc
	cb.size_flags_horizontal = Control.SIZE_FILL
	B.add_child(cb)
	B.add_child(Ui.note("Клікніть на своїй землі: місто набирає військо й досвід, менше за столицю." if placing else "Столиця дає %.0f військ і %.0f досвіду на секунду, місто — %.0f і %.2f." % [Front.CAP_UPS, Front.CAP_XP, Front.CITY_UPS, Front.CITY_XP], Ui.MUTED))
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
		var v := Ui.num(("%.1f%% · %d" % [fr.share(f) * 100.0, int(f.pool)]) if f.alive else "розгромлено", 12, Ui.FG2 if f.alive else Ui.MUTED)
		B.add_child(Ui.hbox(8, [sw, nm, v]))
	_panel.size = Vector2(320, 0)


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
		Ui.num("найвищий" if lv >= Front.UP_MAX else "%d досвіду" % cost, 11, Ui.ACCENT if can else Ui.MUTED)])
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
func _tri_at(mp: Vector2) -> int:
	var w: Variant = map.camera.pick_plane(mp)
	if w == null:
		return -1
	return fr.tri_at(w.x, w.z)


func _on_click(mp: Vector2) -> void:
	if fr == null or not visible or fr.over != "":
		return
	var x := _tri_at(mp)
	if x < 0 or fr.own[x] < 0:
		return
	if placing:
		var r := fr.act_city(fr.me, x)
		_act(r)
		if r.get("ok", false):
			placing = false
			map.front.ghost = -1
		return
	var r := fr.act_send(fr.me, x, frac)
	if not r.get("ok", false):
		_act(r)
	_key = ""


func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or fr == null or not (e is InputEventKey) or not e.pressed:
		return
	if e.keycode == KEY_ESCAPE and placing:
		placing = false
		map.front.ghost = -1
		_key = ""
		get_viewport().set_input_as_handled()
	elif e.keycode >= KEY_1 and e.keycode <= KEY_4:   # 1–4: a quarter … all of the army
		frac = (e.keycode - KEY_1 + 1) * .25
		_key = ""
		get_viewport().set_input_as_handled()


var force_hover := Vector2(-1, -1)   # tests: the pointer here


func _hover() -> void:
	var mp := get_viewport().get_mouse_position() if force_hover.x < 0 else force_hover
	var x := -1
	if force_hover.x >= 0 or get_viewport().gui_get_hovered_control() == null:
		x = _tri_at(mp)
	if x >= 0 and fr.own[x] < 0:
		x = -1
	map.front.hover = x
	map.front.ghost = x if placing else -1
	map.front.ghost_ok = placing and x >= 0 and fr.city_why(fr.me, x) == ""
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
			Ui.label("Гарнізон: %.1f" % (fr.g[x] * fr.dfn(fr.own[x])), 12, Ui.FG2)]
		if placing:
			var why := fr.city_why(fr.me, x)
			lines.append(Ui.label("Тут можна збудувати місто" if why == "" else why, 12, Ui.GOOD if why == "" else Ui.BAD))
		elif fr.own[x] != fr.me:
			var need: float = fr.g[x] * fr.dfn(fr.own[x]) / fr.atk(fr.me) + Front.LEAVE
			lines.append(Ui.label("Щоб узяти: %.1f · хвиля %d" % [need, int(float(fr.F[fr.me].pool) * frac)], 12, Ui.FG2))
		_card.add_child(Ui.vbox(3, lines))
	_card.visible = true
	var vs := get_viewport_rect().size
	var cs := _card.get_combined_minimum_size()
	_card.size = cs
	var px := mp.x + 24
	if px + cs.x > vs.x - 10:
		px = mp.x - 24 - cs.x
	_card.position = Vector2(px, clampf(mp.y + 16, 10, vs.y - cs.y - 10))
