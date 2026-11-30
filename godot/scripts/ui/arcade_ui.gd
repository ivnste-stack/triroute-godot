class_name ArcadeUi
extends Control
## «Аркада»: the interface of the mode. On top the company, the money, the day's balance, what was delivered,
## the reputation, the towns by their level and the time; on the left the routes (with their vehicles) and the
## hubs; a card of the town under the pointer (its level of four, what waits, its firms); a route is drawn by
## clicking towns on the map. The map itself is MapView with only the country of the game lit (MapView.focus).

signal toast(tone: String, t: String, d: String)
signal menu_requested
signal over(why: String)

var session: GameSession
var arc: Arcade
var map: MapView

var _top: PanelContainer
var _kpi := {}               # name → Label
var _rep_bar: ColorRect
var _rep_bg: Control
var _speed_btns: Array = []
var _logo: Control
var _name: Label
var _panel: PanelContainer
var _body: VBoxContainer
var _card: PanelContainer
var _card_pid := -1
var _tab := "routes"
var _key := ""
var _t := 0.0
var drawing := false
var draft: Array = []
var sel_route := -1
var sel_town := -1
var _over_said := false
var force_hover := -1        # tests: the card of this town at a fixed point


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_top()
	_panel = Ui.glass()
	_panel.position = Vector2(14, 84)
	_panel.custom_minimum_size.x = 350
	_panel.size.x = 350
	var sc := SmoothScroll.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(350, 0)
	_body = Ui.vbox(10)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var mg := Ui.margin(_body, 16, 14)
	mg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(mg)
	_panel.add_child(sc)
	add_child(_panel)
	_card = PanelContainer.new()   # over the bright land: solid, not glass
	_card.add_theme_stylebox_override("panel", Ui.box(Color(.035, .06, .09, .95), Ui.LINE_HI))
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	_card.custom_minimum_size.x = 330
	add_child(_card)


## a new game: the arcade on the map, the camera over its country
func start(s: GameSession, a: Arcade, m: MapView) -> void:
	session = s
	arc = a
	map = m
	drawing = false
	draft = []
	sel_route = -1
	sel_town = -1
	_over_said = false
	_key = ""
	visible = true
	map.arc_lo.arc = a
	map.arc_hi.arc = a
	if not map.camera.clicked.is_connected(_on_click):
		map.camera.clicked.connect(_on_click)
	_sync_hubs()
	_fit_camera()
	_rebuild()


func stop() -> void:
	visible = false
	arc = null
	if map != null:
		map.arc_lo.arc = null
		map.arc_hi.arc = null
		map.arc_lo.draft = []
		map.arc_hi.draft = []
		if map.camera.clicked.is_connected(_on_click):
			map.camera.clicked.disconnect(_on_click)


func _fit_camera() -> void:
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for p in arc.sim.PL:
		if p.cid == arc.A.cid:
			lo = lo.min(Vector2(p.x, p.z))
			hi = hi.max(Vector2(p.x, p.z))
	var c := (lo + hi) / 2
	var span := maxf(hi.x - lo.x, (hi.y - lo.y) * 1.6)
	map.camera.look_at_point(Vector2(c.x - span * .12, c.y + .3), clampf(span * 1.25 + 2.5, 4.0, 16.0))


## the towns' name plates show the hubs of the arcade (TownLayer reads the company's)
func _sync_hubs() -> void:
	var CO: Dictionary = arc.sim.CO
	CO.hq = arc.A.hq
	CO.hubs = []
	for h in arc.A.hubs:
		CO.hubs.append({"pid": h, "lvl": arc.A.hubs[h].lvl, "share": .05, "mk": 0})


# ================================================================ the top bar
func _build_top() -> void:
	_top = Ui.glass()
	_top.position = Vector2(14, 14)
	add_child(_top)
	var h := Ui.hbox(18)
	_top.add_child(Ui.margin(h, 14, 8))
	_logo = Control.new()
	_logo.custom_minimum_size = Vector2(46, 30)
	_logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_logo.draw.connect(func(): if arc != null: Hud.paint_logo(_logo, arc.sim))
	_name = Ui.label("", 15, Ui.FG, Ui.font("display", 700))
	h.add_child(Ui.hbox(10, [_logo, Ui.vbox(0, [_name, Ui.label("Аркада", 11, Ui.MUTED, Ui.font("mono", 600, 1.5))])]))
	for k in [["cash", "Гроші"], ["day", "За добу"], ["done", "Доставлено"]]:
		var v := Ui.num("—", 15)
		_kpi[k[0]] = v
		h.add_child(Ui.vbox(2, [Ui.label(k[1].to_upper(), 10, Ui.MUTED, Ui.font("mono", 600, 1.5)), v]))
	# the towns by their level: four coloured counts
	var lv := Ui.hbox(8)
	for i in 4:
		var n := Ui.num("0", 15, Arcade.LVL_C[i])
		n.tooltip_text = Arcade.LVL_N[i]
		n.mouse_filter = Control.MOUSE_FILTER_STOP
		_kpi["l%d" % i] = n
		lv.add_child(n)
	h.add_child(Ui.vbox(2, [Ui.label("МІСТА ЗА ЗАТРИМКОЮ", 10, Ui.MUTED, Ui.font("mono", 600, 1.5)), lv]))
	# the reputation: a bar
	_rep_bg = Control.new()
	_rep_bg.custom_minimum_size = Vector2(110, 8)
	_rep_bg.draw.connect(func():
		if arc == null:
			return
		var w := _rep_bg.size.x
		_rep_bg.draw_rect(Rect2(0, 0, w, 8), Color(1, 1, 1, .1))
		var r: float = arc.A.rep / 100.0
		_rep_bg.draw_rect(Rect2(0, 0, w * r, 8), Arcade.LVL_C[0] if r > .6 else (Arcade.LVL_C[1] if r > .35 else Arcade.LVL_C[3])))
	var rv := Ui.num("—", 15)
	_kpi.rep = rv
	h.add_child(Ui.vbox(2, [Ui.label("РЕПУТАЦІЯ", 10, Ui.MUTED, Ui.font("mono", 600, 1.5)), Ui.hbox(8, [rv, Ui.margin(_rep_bg, 0, 6, 0, 0)])]))
	var tv := Ui.num("—", 15)
	_kpi.time = tv
	h.add_child(Ui.vbox(2, [Ui.label("ЧАС", 10, Ui.MUTED, Ui.font("mono", 600, 1.5)), tv]))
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
	var A: Dictionary = arc.A
	_name.text = arc.sim.CO.name
	_kpi.cash.text = Ui.usd(A.cash)
	_kpi.cash.add_theme_color_override("font_color", Ui.BAD if A.cash < 0 else Ui.FG)
	var net: float = A.last.in - A.last.out
	_kpi.day.text = ("+" if net >= 0 else "−") + Ui.usd(absf(net))
	_kpi.day.add_theme_color_override("font_color", Ui.GOOD if net >= 0 else Ui.BAD)
	_kpi.done.text = Ui.grp(A.stat.done)
	var ls := [0, 0, 0, 0]
	for pid in A.towns:
		ls[arc.level(pid).l] += 1
	for i in 4:
		_kpi["l%d" % i].text = str(ls[i])
	_kpi.rep.text = "%d" % int(A.rep)
	var hh := int(fmod(A.t, 1.0) * 24)
	_kpi.time.text = "День %d · %02d:%02d" % [int(A.t) + 1, hh, int(fmod(A.t * 24, 1.0) * 60)]
	_rep_bg.queue_redraw()
	_logo.queue_redraw()
	for i in _speed_btns.size():
		var on: bool = session.speed == i
		_speed_btns[i].add_theme_stylebox_override("normal", Ui.box(Ui.ACCENT if on else Color.TRANSPARENT))
		_speed_btns[i].icon = Icons.tex(["pause", "play", "ff", "fff"][i], Ui.ACCENT_INK if on else Ui.FG, 16)


# ================================================================ the panel
func _process(delta: float) -> void:
	if arc == null or not visible:
		return
	for e in arc.events:
		toast.emit(e.tone, e.t, e.d)
	arc.events = []
	if arc.A.over != "" and not _over_said:
		_over_said = true
		session.set_speed(0)
		over.emit(arc.A.over)
	_t += delta
	if _t >= .2:
		_t = 0.0
		_refresh_top()
		var k := _state_key()
		if k != _key:
			_key = k
			_rebuild()
	_panel.size.y = minf(_body.get_combined_minimum_size().y + 28, get_viewport_rect().size.y - 110)
	_hover()


## what the panel shows changes with these
func _state_key() -> String:
	var parts := [_tab, drawing, draft, sel_route, sel_town, int(arc.A.cash / 1000.0), arc.A.towns.size()]
	for r in arc.A.routes:
		parts.append([r.id, r.veh.size()])
	for h in arc.A.hubs:
		parts.append([h, arc.A.hubs[h].lvl])
	return str(parts)


func _rebuild() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	map.arc_lo.draft = draft
	map.arc_hi.draft = draft
	map.arc_lo.sel_route = sel_route
	_sync_hubs()
	var B := _body
	if drawing:
		_draft_panel(B)
		return
	if sel_town >= 0:
		_town_panel(B)
	B.add_child(Ui.seg([["routes", "Маршрути"], ["hubs", "Хаби"]], _tab, func(v):
		_tab = v
		_key = ""))
	if _tab == "routes":
		_routes_panel(B)
	else:
		_hubs_panel(B)


func _routes_panel(B: VBoxContainer) -> void:
	var nb := Ui.btn("Новий маршрут", "pri", "road", func(): _draw_start(-1))
	nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	B.add_child(nb)
	if arc.A.routes.is_empty():
		B.add_child(Ui.hint("[b]Почніть з маршруту.[/b] Замовлення йдуть з міста в хаб, а з хабу — в місто призначення. Проведіть маршрут від хабу через сусідні міста й поставте на нього машину: вона їздитиме по колу сама.", "road"))
		return
	var i := 0
	for r in arc.A.routes:
		i += 1
		B.add_child(_route_card(r, i))


func _route_card(r: Dictionary, n: int) -> Control:
	var col: Color = Arcade.ROUTE_C[r.col % Arcade.ROUTE_C.size()]
	var v := Ui.vbox(8)
	var names: Array = r.stops.map(func(p): return arc.sim.PL[p].name)
	var stripe := ColorRect.new()
	stripe.color = col
	stripe.custom_minimum_size = Vector2(4, 0)
	var title := Ui.label("Маршрут %d" % n, 14, Ui.FG, Ui.font("body", 600))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var del := Ui.xbtn(func():
		toast.emit("", "Маршрут видалено", "Машини продано за пів ціни")
		arc.act_del_route(r.id)
		if sel_route == r.id:
			sel_route = -1
		_key = "")
	del.tooltip_text = "Видалити маршрут і продати його машини"
	v.add_child(Ui.hbox(8, [title, del]))
	var way := Ui.label(" → ".join(names) + " ↺", 12, Ui.FG2)
	way.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(way)
	# the vehicles, and what waits for this route at its stops
	var cnt := {}
	var cap := 0
	for vid in r.veh:
		var x: Variant = arc.veh(vid)
		if x != null:
			cnt[x.t] = cnt.get(x.t, 0) + 1
			cap += Arcade.VT[x.t].cap
	var q := 0
	for pid in r.stops:
		for u in arc.waiting(pid):
			var nx := arc.next_of(u)
			if nx >= 0 and r.stops.has(nx):
				q += 1
	var vs := Ui.hbox(10)
	if cnt.is_empty():
		vs.add_child(Ui.label("Техніки немає — вантажі не їдуть", 12, Ui.WARN))
	for t in Arcade.VT_ORDER:
		if cnt.has(t):
			vs.add_child(Ui.hbox(4, [Ui.icon(Arcade.VT[t].ic, 15, col), Ui.label("%s ×%d" % [Arcade.VT[t].n, cnt[t]], 12, Ui.FG)]))
	v.add_child(vs)
	v.add_child(Ui.label("Чекають цього маршруту: %d · місткість техніки: %d" % [q, cap], 12, Ui.WARN if cap > 0 and q > cap * 2 else Ui.MUTED))
	var bs := HFlowContainer.new()
	bs.add_theme_constant_override("h_separation", 6)
	bs.add_theme_constant_override("v_separation", 6)
	for t in Arcade.VT_ORDER:
		var T: Dictionary = Arcade.VT[t]
		var tt: String = t
		var b := Ui.btn("+ %s" % Ui.usd(T.cost), "sm", T.ic, func(): _act(arc.act_buy(r.id, tt)))
		b.tooltip_text = "%s\nМісткість %d палет · %s" % [T.n, T.cap, "швидкий" if t == "van" else ("повільний, зате місткий" if t == "rtrain" else "золота середина")]
		b.disabled = arc.A.cash < T.cost
		bs.add_child(b)
	if r.veh.size():
		var sb := Ui.btn("Продати", "sm", "minus", func(): _act(arc.act_sell(r.veh.back())))
		sb.tooltip_text = "Продати останню машину маршруту за пів ціни"
		bs.add_child(sb)
	v.add_child(bs)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.box(Color(col, .1) if sel_route == r.id else Ui.GLASS_LO, Color(col, .7) if sel_route == r.id else Ui.LINE, 1, Vector4(12, 10, 12, 10)))
	p.add_child(Ui.hbox(10, [stripe, v]))
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	p.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		sel_route = -1 if sel_route == r.id else r.id
		_key = "")
	return p


func _hubs_panel(B: VBoxContainer) -> void:
	B.add_child(Ui.hint("Хаб — склад і точка перевантаження. Кожне місто звозить замовлення в найближчий хаб. Новий хаб: клікніть місто на мапі.", "building"))
	for pid in arc.A.hubs:
		var H: Dictionary = arc.hub_lv(pid)
		var l: int = arc.A.hubs[pid].lvl
		var v := Ui.vbox(6)
		var t := Ui.label("%s · %d рівень" % [arc.sim.PL[pid].name, l], 14, Ui.FG, Ui.font("body", 600))
		v.add_child(t)
		var st := arc.hub_store(pid)
		v.add_child(Ui.label("Склад %d / %d палет · доків %d · обробка %d палет/добу" % [st, H.cap, H.docks, H.rate], 12, Ui.BAD if st > H.cap else Ui.FG2))
		v.add_child(Ui.label("Машин на маршрутах хабу: %d / %d" % [arc.hub_veh(pid), H.veh], 12, Ui.WARN if arc.hub_veh(pid) >= H.veh else Ui.FG2))
		var c := arc.hub_cost(pid)
		if c > 0:
			var hp: int = pid
			var b := Ui.btn("Покращити до %d рівня · %s" % [l + 1, Ui.usd(c)], "sm", "up", func(): _act(arc.act_hub(hp)))
			b.disabled = arc.A.cash < c
			b.tooltip_text = "Склад %d палет, %d доків, обробка %d палет/добу, до %d машин" % [Arcade.HUB[l].cap, Arcade.HUB[l].docks, Arcade.HUB[l].rate, Arcade.HUB[l].veh]
			v.add_child(b)
		else:
			v.add_child(Ui.label("Найвищий рівень", 12, Ui.MUTED))
		B.add_child(Ui.blk(v))


## the town clicked: what it is and what can be done there
func _town_panel(B: VBoxContainer) -> void:
	var P: Dictionary = arc.sim.PL[sel_town]
	var v := Ui.vbox(8)
	var t := Ui.label(P.name, 15, Ui.FG, Ui.font("body", 600))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(Ui.hbox(8, [t, Ui.xbtn(func():
		sel_town = -1
		_key = "")]))
	var pid: int = sel_town
	if arc.A.towns.has(pid):
		var c := arc.hub_cost(pid)
		if arc.is_hub(pid):
			if c > 0:
				var b := Ui.btn("Покращити хаб · %s" % Ui.usd(c), "sm", "up", func(): _act(arc.act_hub(pid)))
				b.disabled = arc.A.cash < c
				v.add_child(b)
		else:
			var b := Ui.btn("Відкрити хаб · %s" % Ui.usd(c), "sm", "building", func(): _act(arc.act_hub(pid)))
			b.disabled = arc.A.cash < c
			b.tooltip_text = "Найближчі міста звозитимуть замовлення сюди, а не в далекий хаб"
			v.add_child(b)
		v.add_child(Ui.btn("Маршрут звідси", "sm", "road", func(): _draw_start(pid)))
	else:
		v.add_child(Ui.label("Ще не в мережі: місто приєднається пізніше", 12, Ui.MUTED))
	B.add_child(Ui.blk(v, Ui.LINE_HI))


# ================================================================ drawing a route
func _draw_start(first: int) -> void:
	drawing = true
	draft = [first] if first >= 0 else []
	sel_town = -1
	_key = ""


func _draw_end(ok: bool) -> void:
	if ok:
		var res := arc.act_route(draft)
		toast.emit(res.get("tone", ""), res.get("t", ""), res.get("d", ""))
		if res.has("rid"):
			sel_route = res.rid
			_tab = "routes"
	drawing = false
	draft = []
	map.arc_lo.draft_hover = -1
	map.arc_hi.draft_hover = -1
	_key = ""


func _draft_panel(B: VBoxContainer) -> void:
	B.add_child(Ui.label("Новий маршрут", 15, Ui.FG, Ui.font("body", 600)))
	B.add_child(Ui.hint("Клікайте міста по черзі. Маршрут замкнеться сам: з останнього міста машини їдуть назад до першого. Потрібен хоча б один хаб. Клік по останньому місту ще раз — прибрати його.", "road"))
	if draft.size():
		var names: Array = draft.map(func(p): return arc.sim.PL[p].name)
		var l := Ui.label(" → ".join(names) + (" ↺" if draft.size() > 1 else ""), 13, Ui.FG)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		B.add_child(l)
	if draft.size() >= 2 and not draft.any(func(p): return arc.is_hub(p)):
		B.add_child(Ui.hint("У маршруті немає хабу: замовлення не матимуть куди їхати.", "alert", Ui.WARN))
	var ok := Ui.btn("Готово", "pri", "check", func(): _draw_end(true))
	ok.disabled = draft.size() < 2
	B.add_child(Ui.hbox(8, [ok, Ui.btn("Скасувати", "", "", func(): _draw_end(false))]))


func _on_click(mp: Vector2) -> void:
	if arc == null or not visible:
		return
	var pid := map.arc_hi.town_at(mp)
	if drawing:
		if pid < 0:
			return
		if draft.size() and draft.back() == pid:
			draft.pop_back()
		elif draft.size() >= 2 and pid == draft[0]:
			_draw_end(true)
			return
		elif not draft.has(pid):
			draft.append(pid)
		_key = ""
		return
	if pid < 0:
		# a town not in the network yet (the grey dots)
		for p in arc.A.pool:
			var q: Variant = map.arc_hi._pt(p)
			if q != null and q.distance_to(mp) < 12:
				pid = p
				break
	sel_town = pid
	_key = ""


func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or not drawing or not (e is InputEventKey) or not e.pressed:
		return
	if e.keycode == KEY_ESCAPE:
		_draw_end(false)
		get_viewport().set_input_as_handled()
	elif e.keycode == KEY_Z and e.ctrl_pressed and draft.size():
		draft.pop_back()
		_key = ""
		get_viewport().set_input_as_handled()
	elif e.keycode == KEY_ENTER and draft.size() >= 2:
		_draw_end(true)
		get_viewport().set_input_as_handled()


func _act(res: Dictionary) -> void:
	if res.is_empty():
		return
	toast.emit(res.get("tone", ""), res.get("t", ""), res.get("d", ""))
	_sync_hubs()
	_key = ""


# ================================================================ the town under the pointer
func _hover() -> void:
	var mp := get_viewport().get_mouse_position()
	var pid := -1
	if force_hover >= 0:
		pid = force_hover
		var fq: Variant = map.arc_hi._pt(pid)
		if fq != null:
			mp = fq
	elif get_viewport().gui_get_hovered_control() == null:
		pid = map.arc_hi.town_at(mp)
	map.arc_hi.hover = pid
	if drawing:
		map.arc_lo.draft_hover = pid if draft.size() else -1
		map.arc_hi.draft_hover = map.arc_lo.draft_hover
	if pid < 0:
		_card.visible = false
		_card_pid = -1
		return
	if pid != _card_pid or int(arc.A.t * 50) != int(_card.get_meta("t", -1)):
		_card_pid = pid
		_card.set_meta("t", int(arc.A.t * 50))
		_fill_card(pid)
	_card.visible = true
	var vs := get_viewport_rect().size
	var cs := _card.get_combined_minimum_size()
	_card.size = cs
	var x := mp.x + 30
	if x + cs.x > vs.x - 10:
		x = mp.x - 30 - cs.x
	_card.position = Vector2(x, clampf(mp.y - cs.y / 2, 10, vs.y - cs.y - 10))


func _fill_card(pid: int) -> void:
	for c in _card.get_children():
		_card.remove_child(c)
		c.queue_free()
	var P: Dictionary = arc.sim.PL[pid]
	var L := arc.level(pid)
	var v := Ui.vbox(8)
	var sub := ("Хаб %d рівня" % arc.A.hubs[pid].lvl) if arc.is_hub(pid) else ("Обслуговує хаб %s" % arc.sim.PL[arc.hub_of(pid)].name)
	v.add_child(Ui.vbox(2, [Ui.label(P.name, 15, Ui.FG, Ui.font("body", 600)), Ui.label(sub, 12, Ui.MUTED)]))
	# the level: four steps, the one now lit
	var sc := Ui.hbox(3)
	for i in 4:
		var r := ColorRect.new()
		r.custom_minimum_size = Vector2(60, 6 if i != L.l else 10)
		r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.color = Arcade.LVL_C[i] if i == L.l else Color(Arcade.LVL_C[i], .25)
		sc.add_child(r)
	v.add_child(sc)
	v.add_child(Ui.label(Arcade.LVL_N[L.l], 13, Arcade.LVL_C[L.l], Ui.font("body", 600)))
	v.add_child(Ui.label("Чекають відправки: %d · їдуть сюди: %d" % [L.out, L.in], 12, Ui.FG2))
	v.add_child(Ui.label("Замовлень на добу ≈ %.0f" % arc.rate(pid), 12, Ui.FG2))
	var served: bool = arc.A.routes.any(func(r): return r.stops.has(pid))
	if not served:
		v.add_child(Ui.label("Жоден маршрут сюди не заїжджає", 12, Ui.WARN))
	# the firms of the town: what its orders are
	var F: Array = arc.sim.firms_of(pid)
	if F.size():
		v.add_child(Ui.label("ПІДПРИЄМСТВА", 10, Ui.MUTED, Ui.font("mono", 600, 1.5)))
		for f in F.slice(0, 7):
			var I: Dictionary = GameData.IND.get(f.ind, {"n": "", "ic": "factory"})
			var n := Ui.label("%s · %s" % [f.n, I.n], 12, Ui.FG2)
			n.clip_text = true
			n.custom_minimum_size.x = 280
			v.add_child(Ui.hbox(6, [Ui.icon(I.ic, 14, Ui.FG2), n]))
	_card.add_child(Ui.margin(v, 14, 12))
