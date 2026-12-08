class_name MapUi
extends Control
## What the map answers to the pointer (08e-company.js, 08f-incidents.js, 08g-business.js of the HTML version):
##  · a hover card (#coTip): a settlement (placeTip), the city couriers of a hub, a group of vehicles, a road
##    closure, a closed border or port, a weather / bandit / pirate zone (zoneTip);
##  · the card of a country or a settlement on the right (#insp, coInsp): facts, risk, firms, your hubs there,
##    the towns with «open a hub» / «upgrade»;
##  · the card of a trip next to its vehicle (#ucard, coCard), the camera follows the vehicle.
## Clicks: a vehicle → its trip card; a label or a town → the settlement card; elsewhere → the country card.

signal acted(res: Dictionary)
signal open_window(id: String)
signal ask(spec: Dictionary)      # a dialog of ModalLayer
signal reroute(j: Dictionary)     # «Змінити курс» in the trip card
signal net_dialog(kind: String, args: Dictionary)   # the alternative balance: the terminal's window

const D = preload("res://scripts/logistics/game_data.gd")
const W = preload("res://scripts/ui/windows.gd")
const TYPE_N := {"cap": "Столиця", "big": "Велике місто", "city": "Середнє місто", "town": "Мале місто", "vil": "Мале місто"}
const RISK_N := [["Низький", "good"], ["Помірний", "warn"], ["Високий", "bad"], ["Дуже високий", "bad"]]
const LP_N := {"road": "авто", "rail": "залізниця", "sea": "море", "air": "авіа"}

var map: MapView
var planner: Planner   # while it is open, the clicks place the points of the route
var netp: NetPlanner   # the alternative balance: «Створити маршрут», the clicks add its stops
var ruler: Ruler       # «Виміряти відстань»: the clicks put its points
var course: Course     # the same for a new course of a trip under way
var session: GameSession
var sim: Sim
var follow := false             # CO.follow: the camera follows the selected vehicle
var sel_c := -1                 # UI.sel: the country of the card
var sel_p := -1                 # UI.selP: the settlement of the card

var _tip: PanelContainer
var _tip_key := ""
var _insp: PanelContainer
var _insp_body: VBoxContainer
var _insp_title: Label
var _insp_sub: Label
var _insp_ic: Control
var _insp_scroll: ScrollContainer
var _card: PanelContainer
var _card_t := 0.0
var _land_n := {}
var _risk_q := []
var _risk_k := ""
var _rng := RandomNumberGenerator.new()
var _day := -1.0
var mv_v: Variant = null         # MV: the vehicle being re-based
var mv_ts: Array = []
var _mv_node: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = Ui.theme()
	# the hover card
	_tip = Ui.glass(Ui.GLASS_HI, Ui.LINE_HI)
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.visible = false
	add_child(_tip)
	# the card of a country / settlement
	_insp = Ui.glass()
	_insp.visible = false
	add_child(_insp)
	var col := Ui.vbox(0)
	_insp.add_child(col)
	_insp_title = Ui.label("", 19, Ui.FG, Ui.font("display", 600, .6))
	_insp_title.clip_text = true
	_insp_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_insp_sub = Ui.label("", 13, Ui.FG2)
	_insp_sub.clip_text = true
	_insp_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_insp_sub.mouse_filter = Control.MOUSE_FILTER_STOP
	_insp_sub.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_insp_sub.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: show_country(sel_c))
	_insp_ic = Control.new()
	_insp_ic.custom_minimum_size = Vector2(30, 20)
	_insp_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_insp_ic.draw.connect(_draw_insp_icon)
	var tt := Ui.vbox(2, [_insp_title, _insp_sub])
	tt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := Ui.hbox(10, [_insp_ic, tt, _xbtn(close_insp)])
	col.add_child(Ui.margin(head, 14, 14, 4, 10))
	var sep := ColorRect.new()
	sep.color = Ui.LINE
	sep.custom_minimum_size.y = 1
	col.add_child(sep)
	_insp_scroll = SmoothScroll.new()
	# no sideways scrolling: the card is as wide as what it shows (at least 330) and stands at the right edge,
	# so nothing is cut off on the right («Інфраструктура»: one width, _fit_insp)
	_insp_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_insp_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_insp_scroll)
	_insp_body = Ui.vbox(10)
	_insp_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var m := Ui.margin(_insp_body, 12)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_insp_scroll.add_child(m)
	# the trip card
	_card = Ui.glass()
	_card.visible = false
	_card.custom_minimum_size.x = 290
	add_child(_card)


func attach(s: GameSession, m: MapView) -> void:
	session = s
	sim = s.sim
	map = m
	_land_names()
	if not map.camera.clicked.is_connected(_on_click):
		map.camera.clicked.connect(_on_click)
		map.camera.dragged.connect(_on_drag)


static func _xbtn(cb: Callable) -> Button:
	return Ui.xbtn(cb)


## CO_LN: names of the continents and islands, the biggest first
func _land_names() -> void:
	_land_n = {}
	var cnt := {}
	var st := {}
	for p in sim.PL:
		cnt[p.land] = cnt.get(p.land, 0) + 1
		if not st.has(p.land):
			st[p.land] = {}
		st[p.land][p.cid] = 1
	var LN := ["Аркадія", "Борея", "Велесія", "Гелона", "Дарінія", "Етерра", "Зоряна", "Ілірія", "Корана", "Лютея", "Мірія", "Норвія"]
	var IS := ["Вітрів", "Чайок", "Скель", "Мусонів", "Рифів", "Туманів"]
	var R_ := func(n: int) -> String: return "" if n < 1 else " " + ["II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"][mini(8, n - 1)]
	var keys: Array = cnt.keys()
	keys.sort_custom(func(a, b): return cnt[a] > cnt[b] or (cnt[a] == cnt[b] and a < b))
	var k := 0
	var ki := 0
	for l in keys:
		if cnt[l] >= 8 or st[l].size() >= 2:
			_land_n[l] = LN[k % LN.size()] + R_.call(k / LN.size())
			k += 1
		else:
			_land_n[l] = "Острів " + IS[ki % 6] + R_.call(ki / 6)
			ki += 1


## riskLvl: the quartiles of coRisk over all countries, kept for a month
func _risk_lvl(cid: int) -> int:
	var key := "%d:%d" % [int(sim.day / 30), sim.CO.get("conf", []).size()]
	if _risk_k != key:
		var v := []
		for i in sim.states.size():
			v.append(sim.co_risk(i))
		v.sort()
		var q := func(f: float) -> float: return v[mini(v.size() - 1, int(floor(f * v.size())))]
		_risk_q = [q.call(.3), q.call(.65), q.call(.88)]
		_risk_k = key
	var r := sim.co_risk(cid)
	return 3 if r > _risk_q[2] else (2 if r > _risk_q[1] else (1 if r > _risk_q[0] else 0))


static func _fmt_pop(m: float) -> String:
	return ("%.2f млрд" % (m / 1000)) if m >= 1000 else (("%.0f млн" % m) if m >= 10 else ("%.1f млн" % m))


## dayDate: the date and hour of a moment of the game
func _day_date(t: float) -> String:
	var d: Dictionary = sim.date.duplicate()
	var n := int(floor(t) - sim.day)
	var dim := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	while n > 0:
		d.d += 1
		if d.d > dim[d.m]:
			d.d = 1
			d.m += 1
			if d.m > 11:
				d.m = 0
				d.y += 1
		n -= 1
	var h := int(floor(fposmod(t, 1.0) * 24))
	return "%d %s, %02d:00" % [d.d, Ui.MONTHS_FULL[d.m], h]


func _flag(cid: int, w: float = 18, h: float = 12) -> Control:
	return Flags.rect(sim.states[cid], w, h)


# ====================================================================== frame
func _process(_delta: float) -> void:
	Perf.begin("map_ui._process")
	_process_t(_delta)
	Perf.end("map_ui._process")


func _process_t(_delta: float) -> void:
	if sim == null:
		return
	if mv_v != null:
		_mv_node.queue_redraw()
	if prev_k != null:
		_pv_node.queue_redraw()
	_follow()
	_place_card()
	if _card.visible and Time.get_ticks_msec() - _card_t > 700:
		_build_card()
	if _insp.visible and sim.day != _day:
		_day = sim.day
		if _pol_panel.is_empty():
			_build_insp(true)
		else:   # «Держава»: the town's production or the deposit, not the logistics' card
			_build_pol()
	_hover()


func _over_ui() -> bool:
	var c := get_viewport().gui_get_hovered_control()
	return c != null


# ====================================================================== hover card
var no_hover := false   # the scripted trailer: no hover card wherever the pointer happens to be


func _hover() -> void:
	var mp := get_viewport().get_mouse_position()
	if road_on and sim != null and not _over_ui():
		_road_hover()
	# a vehicle under the pointer: a ring round it and the hand cursor — it can be clicked
	var vh: Variant = null
	if not (no_hover or _over_ui() or not visible or (planner != null and planner.on) or (ruler != null and ruler.on) or (course != null and course.on) or mv_v != null):
		var bd := 14.0
		for h in map.vehicles.hits:
			if h.has("j"):
				var d := Vector2(h.x, h.y).distance_to(mp)
				if d < bd:
					bd = d
					vh = h.j
	if not is_same(vh, map.vehicles.hover):
		map.vehicles.hover = vh
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if vh != null else Input.CURSOR_ARROW)
	if no_hover or _over_ui() or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or not visible:
		_show_tip("", null, mp)
		return
	if InfWorld.on(sim):   # «Інфраструктура»: the badge under the pointer grows and shows its name
		var ih: Variant = map.infl.hit(mp)
		var hv: Variant = {"kind": ih.kind, "id": int(ih.id)} if ih != null else null
		if hv != map.infl.hover:
			map.infl.hover = hv
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if ih != null else Input.CURSOR_ARROW)
		_show_tip("", null, mp)
		return
	if sim.CO.has("pol"):   # «Держава»: none of the logistics' cards (the world's towns are not on its map)
		var dh: Variant = map.deposits.hit(mp) if map.deposits != null else null
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if dh != null else Input.CURSOR_ARROW)
		_show_tip("", null, mp)
		return
	# incidents on the map
	var best: Variant = null
	var bd := 1e9
	for L in [map.inc_base, map.inc_top]:
		for h in L.hits:
			var d := Vector2(h.x, h.y).distance_to(mp)
			if d < h.r and d < bd:
				bd = d
				best = h
	if best != null:
		_show_tip("inc:%s:%d" % [best.kind, int(best.x * 7 + best.y)], func(): return _inc_tip(best), mp, 340)
		return
	if vh != null:   # the vehicle under the pointer comes first (a station under it waits)
		map.fuel.hot = -1
		_show_tip("", null, mp)
		return
	var fi: int = map.fuel.at(mp) if map.fuel.on_map() else -1   # a filling station (in the planner too: it is a stop to choose)
	if map.fuel.hot != fi:
		map.fuel.hot = fi
	if fi >= 0:
		_show_tip("fuel:%d:%d" % [fi, int(sim.co_now() * 4)], func(): return _fuel_tip(fi), mp, 290)
		return
	if (planner != null and planner.on) or (netp != null and netp.on) or (ruler != null and ruler.on) or (course != null and course.on) or mv_v != null:
		_show_tip("", null, mp)
		return
	var pid := map.towns.place_at(mp)
	if pid >= 0:
		_show_tip("pl:%d" % pid, func(): return _place_tip(sim.PL[pid]), mp)
		return
	var w: Variant = map.camera.pick_plane(mp)
	if w != null:
		var z: Variant = _zone_tip(w)
		if z != null:
			_show_tip("zone:" + z[0], func(): return z[1], mp, 340)
			return
	_show_tip("", null, mp)


var _tip_settle := 0


func _show_tip(key: String, build: Variant, mp: Vector2, width: float = 0) -> void:
	if key == "":
		_tip.visible = false
		_tip_key = ""
		return
	if key != _tip_key:
		_tip_key = key
		for c in _tip.get_children():
			if not (c is ColorRect):
				_tip.remove_child(c)
				c.queue_free()
		var content: Control = build.call()
		var m := Ui.margin(content, 12, 10)
		_tip.add_child(m)
		_tip.custom_minimum_size.x = width if width > 0 else 280
		# wrapped text knows its height only after a layout pass: show the card once its size has settled
		_tip.modulate.a = 0
		_tip_settle = 2
	_tip.visible = true
	if _tip_settle > 0:
		_tip_settle -= 1
		if _tip_settle == 0:
			_tip.modulate.a = 1
	_tip.size = _tip.get_combined_minimum_size()
	var w := _tip.size.x
	var h := _tip.size.y
	var x := mp.x + 18
	var y := mp.y - h / 2
	if x + w > size.x - 10:
		x = mp.x - w - 18
	y = clampf(y, 70, size.y - h - 10)
	_tip.position = Vector2(x, y)


static func _row_sp(a: Control, b: Control, gap: int = 14) -> HBoxContainer:
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return Ui.hbox(gap, [a, b])


static func _sep_top(c: Control, pad: int = 7) -> MarginContainer:
	var v := Ui.vbox(pad)
	var l := ColorRect.new()
	l.color = Ui.LINE
	l.custom_minimum_size.y = 1
	v.add_child(l)
	v.add_child(c)
	return Ui.margin(v, 0, pad - 2, 0, 0)


## placeTip: a settlement under the pointer
func _place_tip(p: Dictionary) -> Control:
	var h: Variant = sim.hub_at(p.id)
	var F: Array = sim.firms_of(p.id)
	var s: Dictionary = sim.node_spec(p)
	var v := Ui.vbox(2)
	v.add_child(_row_sp(W._b(p.name, 13), Ui.label("%s · %s" % [TYPE_N.get(p.type, "Поселення"), sim.states[p.cid].name], 12, Ui.FG2)))
	var pop := "Населення " + Ui.people(p.pop)
	if h != null:
		pop += " · [color=#f1c453]%s%s[/color]" % [sim.hub_lv(h.lvl), " · штаб" if p.id == sim.CO.hq else ""]
	v.add_child(Ui.rich(pop, 12))
	if sim.fst_at.has(p.node):   # the town's filling station
		var fi: int = sim.fst_at[p.node]
		v.add_child(W._icl("fuel", "АЗС «%s» · дизель $%.2f / л" % [GameData.FUEL_BRANDS[sim.fst[fi].br].n, sim.fst_price(fi)], Ui.FG2, 12))
	if p.get("rail") or p.get("port") != null or p.get("air"):
		var iv := Ui.vbox(3)
		if p.get("rail"):
			iv.add_child(W._icl("check", "залізнична станція", Ui.GOOD, 12))
		if p.get("port") != null:
			iv.add_child(W._icl("check", "порт%s%s" % [", рефконтейнери" if s.get("reefer") else "", ", балкери" if s.get("deep") else ""], Ui.GOOD, 12))
		if p.get("air"):
			iv.add_child(W._icl("check", "аеропорт%s" % (", важкі літаки" if s.get("heavy") else ""), Ui.GOOD, 12))
		v.add_child(_sep_top(iv))
	if sim.alt():   # the alternative balance: the warehouse here, the cargo waiting for a pick-up
		var nv := Ui.vbox(3)
		if h != null:
			nv.add_child(W._icl("building", "Склад %s / %s т · %s т/добу" % [Ui.loc(sim.n_stored(p.id)), Ui.grp(sim.n_cap(p.id)), Ui.grp(sim.n_thr(p.id))], Ui.FG2, 12))
		var wn := 0
		for c in sim.CO.net.cs:
			if c.at == p.id and c.st == "wait" and c.run < 0:
				wn += 1
		if wn:
			nv.add_child(W._icl("box", "Чекають забору: %d" % wn, Ui.WARN, 12))
		elif h == null and sim.n_kind(p.id) == "part":
			nv.add_child(W._icl("handshake", "Термінал партнерів: перевалка й зберігання за плату", Ui.FG2, 12))
		if nv.get_child_count():
			v.add_child(_sep_top(nv))
	if F.size():
		var fv := Ui.vbox(4, [Ui.lbl("Підприємства · %d" % F.size())])
		for f in F.slice(0, 3):
			fv.add_child(Ui.hbox(6, [Ui.icon(D.IND[f.ind].ic, 14, Ui.MUTED), Ui.label(f.n, 13), Ui.label(String(D.IND[f.ind].n).to_lower(), 12, Ui.FG2)]))
		if F.size() > 3:
			fv.add_child(Ui.label("і ще %d · клік — подробиці" % (F.size() - 3), 12, Ui.FG2))
		v.add_child(_sep_top(fv))
	return v


## the city couriers of a hub, or a group of vehicles on the streets
## the hover text of a road closure, a closed border or checkpoint, a closed port or airport
func _fuel_tip(i: int) -> Control:
	var f: Dictionary = sim.fst[i]
	var b: Dictionary = D.FUEL_BRANDS[f.br]
	var v := Ui.vbox(4)
	v.add_child(W._icl("fuel", "АЗС «%s»" % b.n, Color(b.c), 13))
	v.add_child(W._note(("біля %s · %s" % [f.nm, sim.cnm(f.cid)]) if f.cid >= 0 and f.cid < sim.states.size() else "біля %s" % f.nm, Ui.FG2, 12))
	var p: float = sim.fst_price(i)
	var avg: float = D.FUEL_PRICE.road * sim.CO.fuel * sim._fpk(f.cid)
	var d := roundi((p / avg - 1) * 100)
	v.add_child(_row_sp(Ui.label("Дизель", 12, Ui.FG2), Ui.num("%s / л" % ("$%.2f" % p), 13, Ui.FG)))
	v.add_child(W._note(("на %d%% дешевше за середню ціну в країні" % -d) if d < 0 else (("на %d%% дорожче за середню ціну в країні" % d) if d > 0 else "середня ціна в країні"), Ui.GOOD if d < 0 else (Ui.WARN if d > 0 else Ui.FG2), 12))
	if planner != null and planner.on or ruler != null and ruler.on:
		v.add_child(W._note("Клікніть, щоб додати заправку в маршрут: вантажівка заллє тут повний бак.", Ui.MUTED, 12))
	return v


func _inc_tip(h: Dictionary) -> Control:
	var v := Ui.vbox(4)
	var T_ := sim.co_now()
	match h.kind:
		"jam":
			var J: Dictionary = h.data
			var K: Dictionary = D.RCK[0]
			for x in D.RCK:
				if x.k == J.kind:
					K = x
			var pl: bool = J.t0 > T_
			v.add_child(W._icl(K.ic, "Плановий ремонт дороги" if J.kind == "repair" else K.n, Ui.FG, 13))
			v.get_child(0).get_child(0).modulate = Ui.MUTED if pl else (Ui.BAD if J.sev > 1 else Ui.WARN)
			v.get_child(0).get_child(1).add_theme_font_override("font", Ui.font("body", 600))
			if not pl:
				v.add_child(W._note(K.d, Ui.FG2, 12))
			if pl:
				v.add_child(Ui.rich("[b]Заплановано:[/b] з %s до %s (почнеться через %s). Поки що рух вільний." % [_day_date(J.t0), _day_date(J.until), Ui.days(J.t0 - T_)], 12))
			else:
				v.add_child(W._note("Дорогу перекрито%s · відкриють через %s. Техніка стоятиме тут до відкриття — прокладіть маршрут в об'їзд." % [(" до " + _day_date(J.until)) if J.kind == "repair" else "", Ui.days(maxf(0, J.until - T_))], Ui.FG2, 12))
		"cl":
			var cl: Dictionary = h.data
			var c: Dictionary = h.get("cp", cl)
			var ttl: String = "Пункт пропуску закрито" if cl.kind == "cp" else ("Кордон закрито" if cl.kind == "pair" else "%s закрила кордони" % sim.cnm(cl.a))
			v.add_child(W._icl("lock", ttl, Ui.BAD, 13))
			v.add_child(W._note("%s · %s → %s" % ["Залізничний перехід" if c.get("rail") else "Автомобільний пункт пропуску", sim.cnm(c.a), sim.cnm(c.b)], Ui.FG2, 12))
			v.add_child(_sep_top(Ui.rich("Причина: [b]%s[/b]" % cl.why, 13, Ui.FG)))
			v.add_child(W._note("Машини їдуть через сусідні пункти пропуску." if cl.kind == "cp" else ("Закриті всі переходи між цими країнами: лише об'їзд через інші держави." if cl.kind == "pair" else "Не можна в'їхати чи виїхати; порти й аеропорти теж закрито."), Ui.FG2, 12))
			v.add_child(_row_sp(Ui.label("Відкриття через", 12, Ui.FG2), Ui.num("≈ " + Ui.days(maxf(0, cl.until - T_)), 13, Ui.WARN)))
		"port":
			var d: Dictionary = h.data
			var sea: bool = d.what == "anchor"
			v.add_child(W._icl(d.what, "%s %s закрито" % ["Порт" if sea else "Аеропорт", d.place.name], Ui.BAD, 13))
			v.add_child(_sep_top(Ui.rich("Причина: [b]%s[/b]" % d.why, 13, Ui.FG)))
			v.add_child(W._note("Судна чекають на рейді, нові морські рейси звідси й сюди не відправляються." if sea else "Вильоти й посадки скасовано, нові авіарейси недоступні.", Ui.FG2, 12))
	return v


static func _wx_cl(K: Dictionary) -> String:
	var a := []
	var slow: Dictionary = K.get("slow", {})
	if K.get("road"):
		a.append("закрито дороги")
	elif slow.get("road"):
		a.append("сповільнено рух дорогами")
	if K.get("rail"):
		a.append("закрито залізницю")
	elif slow.get("rail"):
		a.append("сповільнено потяги")
	if K.get("sea"):
		a.append("закрито порти")
	if K.get("air"):
		a.append("закрито аеропорти")
	return ", ".join(a)


## zoneTip: weather, bandits, pirates under the pointer → [key, card] or null
func _zone_tip(w: Vector3) -> Variant:
	var CO := sim.CO
	var T := sim.co_now()
	if not TownLayer.in_play_at(sim, w.x, w.z):   # the dark part of the map tells nothing
		return null
	for i in CO.get("wx", []).size():
		var z: Dictionary = CO.wx[i]
		if Vector2(w.x - z.x, w.z - z.z).length() < z.r and TownLayer.in_play_at(sim, z.x, z.z):
			var K: Dictionary = D.WXK[z.k]
			var pl: bool = z.t0 > T
			var c: Array = String(K.col).split(",")
			var col := Color8(150, 160, 172) if pl else Color8(int(c[0]), int(c[1]), int(c[2]))
			var v := Ui.vbox(6, [Ui.hbox(8, [Ui.icon(K.ic, 16, col), W._b(K.n, 13), Ui.label(("біля " + z.near) if z.get("near") else "", 12, Ui.FG2)])])
			v.add_child(W._note("%s%s." % ["Прогноз синоптиків: негода ще не почалась, рух поки вільний. Коли почнеться: " if pl else "Зараз: ", _wx_cl(K)], Ui.FG2, 12))
			v.add_child(Ui.hbox(8, [Ui.label("Почнеться через" if pl else "Закінчиться через", 12, Ui.FG2), Ui.num("≈ " + Ui.days(maxf(0, (z.t0 if pl else z.until) - T)), 13, Ui.WARN)]))
			if pl:
				v.add_child(Ui.hbox(8, [Ui.label("Триватиме", 12, Ui.FG2), Ui.num("≈ " + Ui.days(z.until - z.t0), 13)]))
			return ["wx%d%s" % [i, pl], v]
	for i in CO.get("band", []).size():
		var z: Dictionary = CO.band[i]
		if Vector2(w.x - z.x, w.z - z.z).length() < z.r:
			var v := Ui.vbox(6, [Ui.hbox(8, [Ui.icon("skull", 16, Color("#ff8c3c")), W._b("Зона бандитів", 13), Ui.label(z.get("name", ""), 12, Ui.FG2)]),
				W._note("На дорогах діє банда: ризик пограбування вантажівок і потягів уп'ятеро вищий. Директор з безпеки знижує ризик.", Ui.FG2, 12),
				Ui.hbox(8, [Ui.label("Банду знешкодять через", 12, Ui.FG2), Ui.num("≈ " + Ui.days(maxf(0, z.until - T)), 13, Ui.WARN)])])
			return ["band%d" % i, v]
	for i in CO.get("pir", []).size():
		var z: Dictionary = CO.pir[i]
		if Vector2(w.x - z.x, w.z - z.z).length() < z.r:
			var v := Ui.vbox(6, [Ui.hbox(8, [Ui.icon("skull", 16, Ui.BAD), W._b("Зона піратства", 13), Ui.label(z.get("name", ""), 12, Ui.FG2)]),
				W._note("Судна в цих водах можуть захопити заради викупу. Директор з безпеки знижує ризик.", Ui.FG2, 12)])
			return ["pir%d" % i, v]
	return null


# ====================================================================== clicks
func _on_click(mp: Vector2) -> void:
	if sim == null or _over_ui():
		return
	if mv_v != null:
		_mv_click(mp)
		return
	if planner != null and planner.on:
		planner.click(mp)
		return
	if ruler != null and ruler.on:
		ruler.click(mp)
		return
	if netp != null and netp.on:
		netp.click(mp)
		return
	if course != null and course.on:
		course.click(mp)
		return
	if InfWorld.on(sim):   # «Інфраструктура»: an enterprise, a settlement, a state
		if road_on:   # laying a line: a click (not a drag — that moves the map) lays it there, or takes one down
			_road_press(mp, Input.is_key_pressed(KEY_SHIFT))
			_road_paint = false
			return
		var ih: Variant = map.infl.hit(mp)
		if ih != null:
			show_inf(ih.kind, int(ih.id))
			return
		if MapVis.inf_net != "":   # a line of the network on the map: its card
			var lq: Variant = _road_q(mp)
			if lq != null:
				var le := InfRoads.own_near(sim, InfWorld.of(sim), lq, MapVis.inf_net, .6)
				if le.size() and InfRoads.own_edge(InfWorld.of(sim), le[0], le[1], MapVis.inf_net):
					show_inf_line(MapVis.inf_net, PolProd._ek(le[0], le[1]))
					return
		var wq: Variant = map.camera.pick_plane(mp)
		var sk: int = map.state_at(wq) if wq != null else -1
		if sk >= 0:
			show_country(sk)
		else:
			close_insp()
		return
	if sim.CO.has("pol") and road_on:   # «Держава»: laying a road — the left button is the road tool's (_unhandled_input)
		return
	if sim.CO.has("pol") and map.deposits != null:   # «Держава»: a deposit or a plant under the pointer
		var dh: Variant = map.deposits.hit(mp)
		if dh != null:
			if dh.kind == "dep":
				show_pol_dep(int(dh.id))
			else:
				show_pol_town(int(dh.pid))
			return
		# the player's own land: a lattice node for a new town; another country's: its card
		var wp: Variant = map.camera.pick_plane(mp)
		if wp == null:
			return
		if PolProd.my_land(sim, wp.x, wp.z):
			show_pol_node(PolProd.node_at(sim, wp.x, wp.z))
			return
		var kk: int = map.state_at(wp)
		if kk >= 0:
			_pol_card(kk)
		else:
			close_insp()
		return
	# a vehicle
	# where the vehicles are now, not where they were drawn the frame before: at a high speed a moving
	# one is a few pixels further on and the click would miss it
	var jh: Variant = null
	var bd := 16.0
	var T := sim.co_now()
	for h in map.vehicles.hits:
		if h.has("j"):
			var j: Dictionary = h.j
			var e: float = T - j.t0
			var st := sim.co_job_state(j, minf(e, j.tl + j.hs + j.tm * .5) if j.get("hold", 0) > 0 else e)
			var pos := sim.co_pos_at(j, st.s)
			var w := Vector3(pos[0], sim.co_alt(j, st), pos[1])
			var sp := Vector2(h.x, h.y) if map.camera.behind(w) else map.camera.proj(w)
			var d := minf(sp.distance_to(mp), Vector2(h.x, h.y).distance_to(mp))
			if d < bd:
				bd = d
				jh = h
	if jh != null:
		select_job(jh.j)
		return
	var pid := map.towns.place_at(mp)
	if pid >= 0:
		show_place(pid)
		return
	# the nearest settlement within 16 px
	var best := -1
	var bdd := 16.0
	for p in sim.PL:
		var q: Variant = _screen(p.x, p.z)
		if q == null:
			continue
		var d: float = q.distance_to(mp)
		if d < bdd:
			bdd = d
			best = p.id
	if best >= 0:
		show_place(best)
		return
	var w: Variant = map.camera.pick_plane(mp)
	var k: int = map.state_at(w) if w != null else -1
	if k < 0:
		close_insp()
	else:
		show_country(k)


func _on_drag() -> void:
	if follow and map.vehicles.selected != null:
		follow = false
		acted.emit({"tone": "", "t": "Камера більше не стежить", "d": "Клікніть на транспорт ще раз, щоб стежити"})


func _screen(x: float, z: float) -> Variant:
	var cam: MapCamera = map.camera
	var p := Vector3(x, 0, z)
	if cam.behind(p):
		return null
	return cam.proj(p)


# ====================================================================== an order on the map (coShow, CO_PREV)
var prev_k: Variant = null       # the board order whose A and B pulse on the map
var _pv_node: Control
signal prev_gone


func show_order(k: Variant) -> void:
	prev_k = k
	if _pv_node == null:
		_pv_node = Control.new()
		_pv_node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_pv_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pv_node.draw.connect(_pv_draw)
		map.vehicles.get_parent().add_child(_pv_node)
	_pv_node.queue_redraw()
	if k == null:
		return
	var A: Dictionary = sim.PL[k.from]
	var B: Dictionary = sim.PL[k.to]
	var cam := map.camera
	cam.ttx = (A.x + B.x) / 2
	cam.ttz = (A.z + B.z) / 2 + .3
	cam.tdist = clampf(Vector2(A.x - B.x, A.z - B.z).length() * 1.5 + 3, 3, cam.world_size.x * 1.1)


func _pv_draw() -> void:
	if prev_k == null:
		return
	if prev_k.get("cs") != null:   # the alternative balance: a taken consignment — where it is, where it goes
		var c: Variant = sim._cs(prev_k.cs) if sim.alt() else null
		if c == null or c.at == c.k.to:
			prev_k = null
			prev_gone.emit()
			return
		planner._wave(_pv_node, sim.PL[c.at], Planner.DEP)
		planner._wave(_pv_node, sim.PL[c.k.to], Planner.ARR)
		return
	if prev_k.has("ioff") or prev_k.has("ictr"):   # «Альтернатива»: a contract on the exchange or under way
		var gone: bool = NetInd.offer(sim, int(prev_k.ioff)).is_empty() if prev_k.has("ioff") else NetInd.ctr(sim, int(prev_k.ictr)).is_empty()
		if gone:
			prev_k = null
			prev_gone.emit()
			return
	elif not sim.CO.board.any(func(x): return is_same(x, prev_k)):
		prev_k = null
		prev_gone.emit()
		return
	planner._wave(_pv_node, sim.PL[prev_k.from], Planner.DEP)
	planner._wave(_pv_node, sim.PL[prev_k.to], Planner.ARR)


# ====================================================================== re-basing a vehicle (08w-move.js)
func move_start(v: Dictionary) -> void:
	mv_v = v
	mv_ts = sim.mv_targets(v)
	if _mv_node == null:
		_mv_node = Control.new()
		_mv_node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_mv_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_mv_node.draw.connect(_mv_draw)
		map.vehicles.get_parent().add_child(_mv_node)
	acted.emit({"tone": "", "t": "%s: оберіть новий хаб" % D.VT[v.t].n, "d": "Клікніть на підсвічене місто. Esc — скасувати."})


func move_cancel(say: bool = true) -> void:
	if mv_v == null:
		return
	mv_v = null
	mv_ts = []
	_mv_node.queue_redraw()
	if say:
		acted.emit({"tone": "", "t": "Переміщення скасовано", "d": ""})


func _mv_click(mp: Vector2) -> void:
	if not sim.CO.veh.any(func(x): return is_same(x, mv_v)):
		move_cancel(false)
		return
	var best: Variant = null
	var bd := 26.0
	for t in mv_ts:
		var p: Dictionary = sim.PL[t.pid]
		var q: Variant = _screen(p.x, p.z)
		if q == null:
			continue
		var d: float = q.distance_to(mp)
		if d < bd:
			bd = d
			best = t
	if best == null:
		acted.emit({"tone": "warn", "t": "Оберіть хаб", "d": "Клікніть на підсвічене місто з хабом. Esc — скасувати."})
		return
	if best.why != "":
		acted.emit({"tone": "warn", "t": sim.PL[best.pid].name, "d": best.why})
		return
	var v: Dictionary = mv_v
	move_cancel(false)
	acted.emit(sim.act_move(v, best.pid))


func _unhandled_key_input(e: InputEvent) -> void:
	if road_on and e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:   # «Держава»: the road done
		get_viewport().set_input_as_handled()
		road_stop()
		return
	if road_on and e is InputEventKey and e.pressed and (e.keycode == KEY_BACKSPACE or (e.keycode == KEY_Z and e.ctrl_pressed)):   # the last step taken up
		get_viewport().set_input_as_handled()
		road_undo()
		return
	if mv_v != null and e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		move_cancel()


func _mv_draw() -> void:
	if mv_v == null:
		return
	var n := _mv_node
	var f := fmod(Clock.now() * .8, 1.0)
	var font := Ui.font("mono", 700)
	for t in mv_ts:
		var p: Dictionary = sim.PL[t.pid]
		var q: Variant = _screen(p.x, p.z)
		if q == null:
			continue
		var ok: bool = t.why == ""
		var col := Color8(92, 200, 242) if ok else Color8(150, 160, 172)
		if ok:
			n.draw_arc(q, 10 + f * 22, 0, TAU, 40, Color(col, 1 - f), 2, true)
		n.draw_circle(q, 8.75, Color("#0b1520"), true, -1.0, true)
		n.draw_circle(q, 8, col, true, -1.0, true)
		Icons.draw(n, "updown", q.x - 5, q.y, 10, Color("#0b1520"))
		var txt: String = p.name if ok else "%s · %s" % [p.name, t.why]
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 12
		var r := Rect2(q.x - tw / 2, q.y + 12, tw, 17)
		n.draw_rect(r, Color(8 / 255.0, 18 / 255.0, 28 / 255.0, .9))
		n.draw_rect(r, Color(col, .9), false, 1)
		n.draw_string(font, Vector2(q.x - tw / 2 + 6, q.y + 24.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)
	var vp: Dictionary = sim.PL[sim.mv_from(mv_v)]
	var s: Variant = _screen(vp.x, vp.z)
	if s != null:
		n.draw_circle(s, 5.75, Color("#0b1520"), true, -1.0, true)
		n.draw_circle(s, 5, Color("#ffb347"), true, -1.0, true)


# ====================================================================== the trip card
func select_job(j: Dictionary, fly: bool = false) -> void:
	map.vehicles.selected = j
	follow = true
	if fly:
		var st := sim.co_job_state(j, sim.day - j.t0)
		var q := sim.co_pos_at(j, st.s)
		map.camera.ttx = q[0]
		map.camera.ttz = q[1] + .3
		map.camera.tdist = minf(map.camera.tdist, 6)
	_build_card()


func ask_cancel(j: Dictionary) -> void:
	var c := sim.cancel_info(j)
	ask.emit({"icon": "alert", "tone": "warn", "eyebrow": "Скасування рейсу", "title": "Скасувати рейс №%d?" % j.id,
		"body": "Замовлення у вас уже %s. Замовник виставить штраф [b]%s[/b], рейтинг знизиться на [b]%.2f[/b]. Що довше вантаж у вас, то дорожче скасування." % [Ui.days(c.held), Ui.usd(c.fine), c.rat],
		"hint": "Техніка розвернеться й поїде до найближчого хабу.",
		"choices": [{"t": "Скасувати рейс", "d": "Штраф %s · рейтинг −%.2f" % [Ui.usd(c.fine), c.rat], "f": func():
			if is_same(map.vehicles.selected, j):
				close_card()
			acted.emit(sim.act_cancel(j))},
			{"t": "Продовжити рейс", "d": "Нічого не змінювати", "hl": 1, "f": func(): pass}]})


func close_card() -> void:
	map.vehicles.selected = null
	follow = false
	_card.visible = false


func _follow() -> void:
	var j: Variant = map.vehicles.selected
	if j == null:
		if _card.visible:
			_card.visible = false
		return
	if not sim.CO.jobs.any(func(x): return is_same(x, j)):
		var r: Variant = _net_run(j)
		if r != null:   # a run of the network between two legs: the next leg, or the card while it loads
			for x in sim.CO.jobs:
				if x.get("net") != null and x.net.run == r.id:
					map.vehicles.selected = x
					_build_card()
					return
			return
		close_card()
		return
	if follow:
		var T := sim.co_now()
		var st := sim.co_job_state(j, minf(T - j.t0, j.tl + j.hs + j.tm * .5) if j.get("hold", 0) > 0 else T - j.t0)
		var q := sim.co_pos_at(j, st.s)
		if q.size() >= 2 and is_finite(q[0]) and is_finite(q[1]):
			map.camera.ttx = q[0]
			map.camera.ttz = q[1]
		else:
			follow = false


func _net_run(j: Variant) -> Variant:
	if j == null or j.get("net") == null or not sim.alt():
		return null
	for r in sim.CO.net.runs:
		if r.id == j.net.run:
			return r
	return null


## placeUnitCard: next to its vehicle, on the side away from the screen edge
var _card_side := 1   # the trip card right (1) or left (-1) of its vehicle


func _place_card() -> void:
	if not _card.visible:
		return
	var j: Variant = map.vehicles.selected
	var ms := _card.get_combined_minimum_size()
	_card.size = ms
	for h in map.vehicles.hits:
		if h.has("j") and is_same(h.j, j):
			var w := _card.size.x
			var hh := _card.size.y
			# behind the vehicle, away from where it heads: the dashed route ahead stays in view; the side changes
			# only on a clear turn, not at every wobble of the road
			var dx: float = h.get("dx", 0.0)
			if dx > .35:
				_card_side = -1
			elif dx < -.35:
				_card_side = 1
			var lx: float = h.x + 22 if _card_side > 0 else h.x - w - 22
			if lx + w > size.x - 12:
				lx = h.x - w - 22
			elif lx < 12:
				lx = h.x + 22
			_card.position = Vector2(lx, clampf(h.y - hh / 2, 70, size.y - hh - 90))
			return


func _build_card() -> void:
	var j: Variant = map.vehicles.selected
	if j == null:
		return
	build_card_for(j)


## the card of a trip into _card (also used by the tests for every trip)
func build_card_for(j: Dictionary) -> void:
	_card_t = Time.get_ticks_msec()
	for c in _card.get_children():
		if not (c is ColorRect):
			_card.remove_child(c)
			c.queue_free()
	var T: Dictionary = D.VT[j.t]
	var ret: bool = j.get("ret", false)
	var cg: Dictionary = {"n": "Повернення в хаб", "val": 0} if ret else sim.cargo_i[j.k.cg]
	var run: Variant = _net_run(j)   # the alternative balance: the whole run, every stop
	var live: bool = sim.CO.jobs.any(func(x): return is_same(x, j))   # false: the run loads at a stop
	var ncs: Array = sim.CO.net.cs.filter(func(c): return c.run == run.id) if run != null else []
	var onb := 0.0
	var names := {}
	for c in ncs:
		names[sim.cargo_i[c.k.cg].n] = 1
		# on board: loaded and not yet off; on the empty run to the stop the vehicle loads at, what waits there
		# is not on board yet
		if c.st == "move" and not (live and c.get("on_i", -1) == run.i and sim.co_now() - j.t0 < j.get("tl", 0.0)):
			onb += c.k.tons
	if run != null:
		cg = {"n": names.keys()[0] if names.size() == 1 else "Збірні вантажі: %d" % ncs.size(), "val": 0}
	var back: bool = j.get("back", false)
	var A: Dictionary = sim.PL[j.k.to if back else j.k.from]
	var B: Dictionary = sim.PL[j.k.from if back else j.k.to]
	var e: float = sim.co_now() - j.t0
	var st := sim.co_job_state(j, e)
	var left := maxf(0, j.tot - e)
	var prog := clampf(e / j.tot, 0, 1)
	var late_by: float = sim.co_now() + left - j.dl
	var rows := []
	if ret:
		rows = [["Техніка", T.n], ["Рейс", "Порожній, повернення в хаб"], ["Відстань", Ui.km(j.len)], ["Етап", st.ph]]
	else:
		rows.append(["Техніка", "%s%s · %s т" % [T.n, (" ×%d" % j.n) if j.get("n", 1) > 1 else "", Ui.loc(T.cap)]])
		if run != null:
			var tons := 0.0
			for c in ncs:
				tons += c.k.tons
			rows.append(["Вантаж", "%s · %s т" % [cg.n, Ui.loc(tons)]])
		else:
			rows.append(["Вантаж", "%s · %s т" % [cg.n, Ui.loc(j.k.tons)]])
		if j.get("lp") and j.lp.plan.legs.size() > 1:
			var legs: Array = j.lp.plan.legs
			rows.append(["Маршрут", "ділянка %d з %d: %s" % [j.lp.i + 1, legs.size(), " → ".join(PackedStringArray(legs.map(func(L): return LP_N[L.m])))]])
		if j.k.get("fs"):
			rows.append(["Відправник", j.k.fs])
			rows.append(["Отримувач", j.k.ft])
		if run != null:
			var vs := 0.0
			var pay := 0.0
			for c in ncs:
				vs += c.k.tons * sim.cargo_i[c.k.cg].val
				pay += c.k.pay
			rows.append(["Вартість вантажу", Ui.usd(vs)])
			rows.append(["Оплата", Ui.usd(pay)])
		else:
			rows.append(["Вартість вантажу", Ui.usd(j.k.tons * cg.val)])
			rows.append(["Оплата", Ui.usd(j.k.pay)])
		rows.append(["Відстань", Ui.km(j.lead + j.len)])
		if j.get("hold", 0) > 0:
			rows.append(["Етап", "Захоплено піратами" if j.get("seized") else "Затримано", Ui.BAD])
		elif st.get("inc") != null:
			rows.append(["Етап", st.ph, Ui.BAD if SimIncidents.INC_RED.has(st.inc.k) else Ui.WARN])
		elif run != null and not live:
			rows.append(["Етап", ("Завантаження в %s" if run.vid >= 0 else "Чекає партнера в %s") % sim.PL[run.stops[run.i]].name])
		else:
			rows.append(["Етап", st.ph])
		rows.append(["Термін", "запізнення %.1f дн." % late_by, Ui.BAD] if late_by > .05 else ["Термін", "встигаємо", Ui.GOOD])
	if j.get("fuel") != null and not ret:   # the tank: the next stop at a station, or what is left at the end
		var nf: Variant = null
		for q in j.get("stops", []):
			if q.has("fuel") and not q.get("fh"):
				nf = q.fuel
				break
		if nf == null:
			rows.append(["Пальне", "у кінці ≈ %s л з %s" % [Ui.grp(roundi(j.fuel.fl1)), Ui.grp(roundi(j.fuel.cap))]])
		elif nf.kind == "fill":
			rows.append(["Заправка", sim.fst_name(nf.st)])
		else:
			rows.append(["Пальне", "скінчиться в дорозі: сервіс дозаправки", Ui.BAD])
	if j.get("dmg", 0) > .02:
		rows.append(["Пошкодження", "%.0f%%" % (j.dmg * 100), Ui.WARN])
	if j.get("lost"):
		rows.append(["Вантаж", "втрачено", Ui.BAD])
	if run != null and not live:
		rows.append(["Рушить через", Ui.days(maxf(0, run.t_dep - sim.co_now()))])
	else:
		rows.append(["Прибуття через", Ui.days(left)])
	# head
	var ic := PanelContainer.new()
	ic.custom_minimum_size = Vector2(40, 40)
	ic.add_theme_stylebox_override("panel", Ui.box(Ui.ACCENT))
	ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	ic.add_child(Ui.icon(T.ic, 22, Ui.ACCENT_INK))
	var tt := Ui.vbox(3, [Ui.lbl("%s · %s" % [sim.CO.name, D.MODE_N[j.mode]]), Ui.label("Рейс №%d" % j.id, 14, Ui.FG, Ui.font("display", 600)), Ui.label(cg.n, 13, Ui.FG2)])
	tt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := Ui.hbox(12, [ic, tt, _xbtn(close_card)])
	var col := Ui.vbox(0, [Ui.margin(head, 12, 12, 12, 10)])
	var sep := ColorRect.new()
	sep.color = Ui.LINE
	sep.custom_minimum_size.y = 1
	col.add_child(sep)
	var body := Ui.vbox(12)
	# the route
	var rt := PanelContainer.new()
	rt.add_theme_stylebox_override("panel", Ui.box(Ui.GLASS_LO, Ui.LINE, 1, Vector4(10, 10, 10, 10)))
	if run != null:   # every stop of the run: ↑ sent from (loading), ↓ delivered to (unloading), ← the start of an
		# empty run, the leg under way bright
		var sv := Ui.vbox(3)
		for i in run.stops.size():
			var pid: int = run.stops[i]
			var on: int = run.picks.get(i, []).size()
			var off: int = run.offn.get(i, 0)
			var mk := ("↑" if on else "") + ("↓" if off else "")
			if mk == "" and i == 0:
				mk = "←"   # it leaves from here empty
			var now_leg: bool = i == run.i or (live and i == run.i + 1)
			var ar := Ui.label(mk if mk != "" else "·", 14)   # the glyph of the board's arrows
			ar.custom_minimum_size.x = 26
			var nm := Ui.label(sim.PL[pid].name, 14, Ui.FG if now_leg else Ui.MUTED, Ui.font("body", 600) if now_leg else null)
			sv.add_child(Ui.hbox(6, [ar, _flag(sim.PL[pid].cid, 24, 16), nm]))
		rt.add_child(sv)
	else:
		# ↑ where it is sent from, ↓ where it is delivered (as on the run's card above)
		var a1 := Ui.label("↑", 14)
		a1.custom_minimum_size.x = 26
		var a2 := Ui.label("↓", 14)
		a2.custom_minimum_size.x = 26
		rt.add_child(Ui.vbox(3, [Ui.hbox(6, [a1, _flag(A.cid, 24, 16), Ui.label(A.name, 14)]), Ui.hbox(6, [a2, _flag(B.cid, 24, 16), Ui.label(B.name, 14)])]))
	body.add_child(rt)
	# the vehicle and its hold: empty on the way to the cargo, filling while it loads, full on the road,
	# emptying while it unloads
	var nv: int = j.get("n", 1)
	var load := 0.0
	var ltxt := ""
	if run != null:   # the hold as it is now: what is on board, the stops before it loaded and unloaded
		load = clampf(onb / maxf(.01, T.cap), 0, 1)
		ltxt = "%s т з %s т" % [Ui.loc(onb), Ui.loc(T.cap)]
	elif not ret:
		var lw: float = j.k.tons / maxf(.01, T.cap * nv)
		var lv: float = sim.k_vol(j.k) / maxf(.01, T.get("vol", 1e9) * nv) if T.get("vol", 0) else 0.0
		load = clampf(maxf(lw, lv), 0, 1)
		ltxt = "%s т з %s т%s" % [Ui.loc(j.k.tons), Ui.loc(T.cap * nv), (" · %s м³ з %s м³" % [Ui.loc(sim.k_vol(j.k)), Ui.loc(T.vol * nv)]) if T.get("vol", 0) else ""]
	var ph := 0.0
	var hs: float = j.get("hs", 0.0)
	var tl: float = j.get("tl", 0.0)
	if run != null:
		ph = 1.0   # the hold shows what is on board, between the stops too
	elif ret or e < tl:
		ph = 0.0
	elif hs > 0 and e < tl + hs:
		ph = (e - tl) / hs
	elif hs > 0 and e > j.tot - hs:
		ph = clampf((j.tot - e) / hs, 0, 1)
	else:
		ph = 1.0
	var vd := VehicleDiagram.make(j.t, load * ph)
	var vbox := Ui.vbox(4, [vd])
	if ltxt != "":
		var cap := Ui.label("Завантаження %d%% · %s%s" % [int(round(load * 100)), ltxt, (" · ×%d" % nv) if nv > 1 else ""], 12, Ui.FG2)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cap.custom_minimum_size.x = 240   # a wrapped label without a width is one letter wide for a frame
		vbox.add_child(cap)
	var vp := PanelContainer.new()
	vp.add_theme_stylebox_override("panel", Ui.box(Ui.GLASS_LO, Ui.LINE, 1, Vector4(10, 8, 10, 8)))
	vp.add_child(vbox)
	body.add_child(vp)
	var kv := GridContainer.new()
	kv.columns = 2
	kv.add_theme_constant_override("h_separation", 12)
	kv.add_theme_constant_override("v_separation", 6)
	for r in rows:
		var k := Ui.label(r[0], 13, Ui.FG2)
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kv.add_child(k)
		var vv := Ui.label(r[1], 12, r[2] if r.size() > 2 else Ui.FG, Ui.font("mono", 500))
		vv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if String(r[1]).length() > 26 and r[0] != "Вантаж":   # long phrases wrap; the cargo and its tons, numbers stay on one line
			vv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vv.custom_minimum_size.x = 150
		kv.add_child(vv)
	body.add_child(kv)
	if run != null and not live:
		prog = 1.0
	var pr := Ui.vbox(6, [_row_sp(Ui.lbl("Маршрут" if ret else "Маршрут · відкрити замовлення ›"), Ui.num("%d%%" % int(prog * 100), 12, Ui.MUTED) if live else Ui.label("", 12)),
		W._meter(prog, Ui.ACCENT, 0, (run != null and not live) or (j.get("hold", 0) <= 0 and (st.seg < 0 or st.get("inc") != null)))])
	if not ret:
		var op := HoverPanel.new()
		op.add_theme_stylebox_override("panel", Ui.box(Color.TRANSPARENT, Color.TRANSPARENT, 1, Vector4(8, 8, 8, 8)))
		op.add_child(pr)
		op.mouse_filter = Control.MOUSE_FILTER_STOP
		op.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		op.tooltip_text = "Відкрити в «Рейси в дорозі»"
		op.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT: open_window.emit("coTrips"))
		body.add_child(Ui.margin(op, -8, 2, -8, 0))
	else:
		body.add_child(pr)
	if j.get("ev", []).size():
		var evn := W._note("\n".join(j.ev.slice(-3)), Ui.FG2, 12)
		evn.custom_minimum_size.x = 260   # a width from the start: no one-letter column for a frame
		evn.custom_minimum_size.x = 266
		body.add_child(evn)
	# a new course (08r-multi.js): highlighted when danger lies ahead
	# the button stays for the whole way (only greyed while the course cannot change — at a stop, on a pause):
	# a button coming and going with the trip's state made the card jump
	if j.mode in ["sea", "road", "air"] and not ret and not back and not j.lost and not j.get("cons") and st.s < j.lead + j.len * .97:
		# always pressable (a button greyed and back with every stop of the trip flickered as the card renewed)
		var hz: Variant = sim.sr_hit(j) if sim.sr_ok(j) else null
		var rb := W._btn("Змінити курс" + (" — небезпека на шляху" if hz != null else ""), "pri sm" if hz != null else "sm", Planner.LP_T[j.mode], func():
			if sim.sr_ok(j):
				reroute.emit(j)
			else:
				acted.emit({"tone": "warn", "t": "Зараз курс не змінити", "d": "Техніка стоїть: завантаження, кордон чи затримка. Спробуйте за мить."}))
		rb.size_flags_horizontal = Control.SIZE_FILL
		body.add_child(rb)
	# cancel the trip (08v-cons.js coCancel): a dialog first
	if not ret:
		var ci := sim.cancel_info(j)
		var b := W._btn("Скасувати рейс · штраф " + Ui.usd(ci.fine), "sm", "close", func(): ask_cancel(j))
		b.size_flags_horizontal = Control.SIZE_FILL
		body.add_child(b)
	col.add_child(Ui.margin(body, 12))
	_card.add_child(col)
	_card.visible = true
	if is_inside_tree():
		get_viewport().update_mouse_cursor_state.call_deferred()
	_card.reset_size()


# ====================================================================== «Держава»: a settlement, a deposit, a new settlement
var _pol_panel := {}   # {kind: "town" | "dep" | "node", id | n}


## «Інфраструктура»: the card of an enterprise ("ent") or a settlement ("city")
func show_inf(kind: String, id: int) -> void:
	_pol_panel = {"kind": "inf_" + kind, "id": id}
	sel_c = -1   # the class's or the settlement's icon in the head, not a flag
	sel_p = -1
	map.infl.sel = {"kind": kind, "id": id}
	if kind == "city":   # a settlement: its window on the left, as a state's
		InfWin.mu = self
		InfWin.city_pick = id
		close_insp()
		map.infl.sel = {"kind": "city", "id": id}
		open_window.emit("infCity")
		acted.emit({})
		return
	if kind == "ent":   # a factory inside a town is not on the map: its town is ringed
		var e: Dictionary = InfLayer.ent(InfWorld.of(session.sim), id)
		if e.get("in", false) and not e.get("at", false):
			map.infl.sel = {"kind": "city", "id": int(e.city)}
	_build_pol()


## «Інфраструктура»: the card of a line of the player's (the stretch a side is on)
func show_inf_line(kind: String, ek: String) -> void:
	_pol_panel = {"kind": "inf_line", "net": kind, "ek": ek}
	sel_c = -1
	sel_p = -1
	map.infl.sel = {"kind": "line", "net": kind, "ek": ek, "id": -1}
	_build_pol()


func show_pol_town(pid: int) -> void:
	_pol_panel = {"kind": "town", "id": pid}
	_build_pol()


func show_pol_dep(id: int) -> void:
	_pol_panel = {"kind": "dep", "id": id}
	_build_pol()


func show_pol_node(n: Vector2i) -> void:
	_pol_panel = {"kind": "node", "n": n, "name": PolProd.random_name(sim, _rng)}
	_build_pol()


func _pol_head(title: String, sub: String, ic: String, col: Color) -> void:
	var vs := get_viewport_rect().size
	_insp.position = Vector2(vs.x - 14 - _insp_w(), 84)
	_insp.size = Vector2(_insp_w(), vs.y - 170)
	_insp.custom_minimum_size = _insp.size
	_insp_title.text = title.to_upper()
	_insp_sub.visible = sub != ""
	_insp_sub.text = sub
	for ch in _insp_ic.get_children():
		ch.queue_free()
	var i := Ui.icon(ic, 20, col)
	i.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_insp_ic.add_child(i)
	_insp_ic.queue_redraw()
	for ch in _insp_body.get_children():
		_insp_body.remove_child(ch)
		ch.queue_free()


func _build_pol() -> void:
	if str(_pol_panel.get("kind", "")).begins_with("inf_"):
		var ok: bool
		if _pol_panel.kind == "inf_line":
			ok = InfCard.line(self, sim, String(_pol_panel.net), String(_pol_panel.ek))
		else:
			match String(_pol_panel.kind):
				"inf_ent":
					ok = InfCard.ent(self, sim, int(_pol_panel.id))
				"inf_dep":
					ok = InfCard.dep(self, sim, int(_pol_panel.id))
				_:
					ok = InfCard.city(self, sim, int(_pol_panel.id))
		if not ok:
			close_insp()
			return
		_insp.visible = true
		_fit_insp.call_deferred()
		return
	var P := PolProd.of(sim)
	if P.is_empty() or _pol_panel.is_empty():
		return
	map.deposits.pick = _pol_panel.n if _pol_panel.kind == "node" else null
	if _pol_panel.kind == "town":
		_pol_town(int(_pol_panel.id), P)
	elif _pol_panel.kind == "node":
		_pol_node(_pol_panel.n, P)
	else:
		_pol_dep(int(_pol_panel.id), P)
	_insp.visible = true
	_fit_insp.call_deferred()
	get_viewport().update_mouse_cursor_state()


func _stores_row(P: Dictionary) -> Control:
	var chip := func(ic: String, t: String, v: String) -> Control:
		var c := Ui.vbox(2, [Ui.hbox(5, [Ui.icon(ic, 12, Ui.MUTED), Ui.lbl(t)]), Ui.num(v, 15)])
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return c
	var sp := PanelContainer.new()
	sp.add_theme_stylebox_override("panel", Ui.box(Ui.GLASS_LO, Ui.LINE, 1, Vector4(12, 9, 12, 9)))
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 8)
	var era: int = int(PolTech.st(sim).get("era", 1))
	for r in PolProd.RES:
		if int(PolProd.RES[r][2]) <= era or float(P.stock.get(r, 0.0)) > 0:
			g.add_child(chip.call(PolProd.RES[r][1], PolProd.RES[r][0], Ui.grp(roundi(float(P.stock.get(r, 0.0))))))
	sp.add_child(g)
	return sp


## a settlement: its people and houses, its buildings, the road from it, what can be built
func _pol_town(pid: int, P: Dictionary) -> void:
	var tp: Variant = PolProd.town(sim, pid)
	if tp == null:
		close_insp()
		return
	sel_p = -1
	sel_c = int(tp.cid)
	_pol_head(tp.name, "Поселення · %s" % sim.states[tp.cid].name, "house", Ui.ACCENT)
	var B := _insp_body
	B.add_child(_stores_row(P))
	var hs := PolProd.housing(sim, tp)
	var pv := Ui.vbox(4, [Ui.hbox(8, [Ui.icon("users", 14, Ui.MUTED), W._b("%s людей" % Ui.grp(roundi(tp.pop)), 14), Ui.spacer(), Ui.label("житло %s" % Ui.grp(roundi(hs)), 12, Ui.FG2)]),
		W._meter(float(tp.pop) / maxf(1.0, hs), Ui.WARN if float(tp.pop) >= hs - 1 else Ui.ACCENT)])
	B.add_child(pv)
	var rb := W._btn("Прокласти дорогу звідси", "", "road", func(): road_start(PolProd.town_rnode(tp)))
	rb.size_flags_horizontal = Control.SIZE_FILL
	B.add_child(rb)
	var here := PolProd.fac_at(sim, pid)
	B.add_child(W._sect("Будівлі · %d / %d" % [here.size(), PolProd.PER_TOWN]))
	for f in here:
		var F: Dictionary = PolProd.FAC[f.k]
		var cnt := {}
		for l in P.links:
			if l.fac == f.id:
				var rr: String = PolProd.dep(sim, int(l.dep)).r
				cnt[rr] = int(cnt.get(rr, 0)) + 1
		var ins := []
		for rr in cnt:
			ins.append(("%s ×%d" % [PolProd.RN[rr][0].to_lower(), cnt[rr]]) if cnt[rr] > 1 else PolProd.RN[rr][0].to_lower())
		var made := []
		for g in f.made:
			made.append("%s %s" % [Ui.grp(roundi(f.made[g])), PolProd.rname(g).to_lower()])
		var lines := [Ui.hbox(8, [Ui.icon(F.ic, 16, Ui.ACCENT), W._b("%s · рівень %d" % [F.n, f.lvl], 13)])]
		if F.in.size():
			lines.append(W._note(("Родовище: %s" % ", ".join(ins)) if ins.size() else "Не підключено: прокладіть дорогу до родовища (%s) і клікніть на нього" % ", ".join(F.in.map(func(r): return PolProd.RN[r][0].to_lower())), Ui.FG2 if ins.size() else Ui.WARN, 12))
		if F.has("house"):
			lines.append(W._note("Житло для %d людей" % (int(F.house) * f.lvl), Ui.FG2, 12))
		elif F.has("store"):
			lines.append(W._note("Комори: +%d кожного ресурсу" % (int(F.store) * f.lvl), Ui.FG2, 12))
		else:
			lines.append(W._note(("За місяць: %s" % ", ".join(made)) if made.size() else "Поки нічого не дає", Ui.GOOD if made.size() else Ui.MUTED, 12))
		var v := Ui.vbox(4, lines)
		var c := PolProd.upgrade_cells(f)
		var fid: int = f.id
		v.add_child(Ui.hbox(6, [W._btn("Крафт: рівень %d" % (f.lvl + 1), "sm", "up", func(): _craft_upgrade(fid), f.lvl < PolProd.MAX_LVL, W._tip("Покращити", PolProd.cells_text(c))),
			W._btn("Розібрати", "sm", "trash", func(): acted.emit(PolProd.act_demolish(sim, fid)))]))
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", Ui.box(Ui.GLASS_LO, Ui.LINE_HI, 1, Vector4(12, 10, 12, 10)))
		pc.add_child(v)
		B.add_child(pc)
	B.add_child(W._sect("Побудувати"))
	var era: int = int(PolTech.st(sim).get("era", 1))
	for k in PolProd.FAC_ORDER:
		var F: Dictionary = PolProd.FAC[k]
		if int(F.era) > era + 1:
			continue   # the eras beyond the next are not shown yet
		var why := PolProd.build_check(sim, pid, k)
		var kk: String = k
		var sub := "Крафт: %s" % PolProd.cells_text(F.recipe) if why == "" else why
		var txt := Ui.vbox(1, [W._b(F.n, 13, Ui.FG if why == "" else Ui.MUTED), W._note(F.d, Ui.MUTED, 11), W._note(sub, Ui.FG2 if why == "" else Ui.MUTED, 11)])
		txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var b := W._btn("Крафт", "sm", "gear" if why == "" else "lock", func(): _craft_build(pid, kk), why == "", W._tip(F.n, why if why != "" else "Відкрити крафт"))
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		B.add_child(Ui.hbox(10, [Ui.icon(F.ic, 16, Ui.ACCENT if why == "" else Ui.MUTED), txt, b]))
	_clip_labels(B)


# ---------------------------------------------------------------------- the craft window
signal close_modals


## the craft of a building, of its next level or of a new settlement: the cells, the arrow, the plate
func _craft(key: String, cells: Array, title: String, sub: String, ic: String, finish: Callable) -> void:
	var cv := CraftView.new(sim, key, cells, title, sub, ic)
	var P := PolProd.of(sim)
	var have := Ui.label("", 12, Ui.FG2)
	have.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var show_have := func() -> void:
		var parts := []
		var seen := {}
		for c in cells:
			if not seen.has(c[0]):
				seen[c[0]] = true
				parts.append("%s %d" % [PolProd.rname(c[0]), int(float(P.stock.get(c[0], 0.0)))])
		have.text = "У коморах: %s" % ", ".join(parts)
	show_have.call()
	cv.filled.connect(func(r):
		if r.get("t", "") != "":
			acted.emit(r)
		show_have.call()
		refresh())
	cv.done.connect(func():
		var r: Dictionary = finish.call()
		close_modals.emit()
		acted.emit(r))
	var n := cells.size()
	var c := Ui.vbox(14, [Ui.note("Клікніть на комірку, щоб покласти в неї ресурс із комор. Коли всі %d комірок заповнено, клікніть на табличку праворуч." % n), cv, have])
	ask.emit({"icon": "gear", "eyebrow": "Крафт", "title": title, "content": c, "close": true, "width": maxf(620.0, cv.custom_minimum_size.x + 60)})


func _craft_build(tid: int, k: String) -> void:
	var F: Dictionary = PolProd.FAC[k]
	_craft(PolProd.build_key(tid, k), F.recipe, F.n, "Рівень 1 · %s" % PolProd.town(sim, tid).name, F.ic, func(): return PolProd.act_build(sim, tid, k))


func _craft_upgrade(fid: int) -> void:
	var f: Variant = PolProd.fac(sim, fid)
	if f == null:
		return
	var F: Dictionary = PolProd.FAC[f.k]
	_craft(PolProd.upgrade_key(f), PolProd.upgrade_cells(f), F.n, "Рівень %d" % (int(f.lvl) + 1), F.ic, func(): return PolProd.act_upgrade(sim, fid))


## a deposit: what it is, how much is left, the road to it, the building it feeds or could feed
func _pol_dep(id: int, P: Dictionary) -> void:
	var d: Variant = PolProd.dep(sim, id)
	if d == null:
		return
	var rn: Array = PolProd.RN[d.r]
	sel_c = int(d.cid)
	sel_p = -1
	_pol_head(rn[0], "Родовище · %s" % sim.states[d.cid].name, rn[1], Color(rn[2]))
	var B := _insp_body
	var size_n: String = ["", "мале", "середнє", "велике"][clampi(int(d.size), 1, 3)]
	B.add_child(W._grid(2, [W._stat("Розмір", size_n, ""), W._stat("Запас", "%s од." % Ui.grp(roundi(d.left)), "")], 6))
	if not PolProd.mine(sim, d):
		B.add_child(W._note("Родовище на землі іншої держави.", Ui.FG2, 12))
		_clip_labels(B)
		return
	var dn := PolProd.dep_node(sim, d)
	var rb := W._btn("Прокласти дорогу звідси", "", "road", func(): road_start(dn))
	rb.size_flags_horizontal = Control.SIZE_FILL
	B.add_child(rb)
	if int(d.fac) >= 0:
		var f: Variant = PolProd.fac(sim, int(d.fac))
		B.add_child(W._sect("Підключено"))
		if f != null:
			B.add_child(W._note("%s у поселенні %s" % [PolProd.FAC[f.k].n, PolProd.town(sim, f.pid).name], Ui.GOOD, 13))
		B.add_child(W._btn("Від'єднати", "sm", "close", func(): acted.emit(PolProd.act_unlink(sim, id))))
		_clip_labels(B)
		return
	B.add_child(W._sect("Підключити"))
	var fs: Array = P.facs.filter(func(f): return PolProd.FAC[f.k].in.has(d.r))
	if fs.is_empty():
		var who: Array = PolProd.FAC_ORDER.filter(func(k): return PolProd.FAC[k].in.has(d.r)).map(func(k): return PolProd.FAC[k].n)
		B.add_child(W._note("Немає будівлі, що бере цей ресурс. Збудуйте в поселенні: %s." % ", ".join(who), Ui.WARN, 12))
	for f in fs:
		var path: Variant = PolProd.link_path(sim, d, f)
		var fid: int = f.id
		var tn: String = PolProd.town(sim, f.pid).name
		var txt := Ui.vbox(1, [W._b("%s · %s" % [PolProd.FAC[f.k].n, tn], 13), W._note(("дорогою ≈ %s км" % Ui.grp(roundi(path.len * sim.CO_DU * GameData.KM))) if path != null else "немає дороги до %s: прокладіть її" % tn, Ui.FG2 if path != null else Ui.BAD, 11)])
		txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var b := W._btn("Підключити", "sm", "road", func(): acted.emit(PolProd.act_link(sim, id, fid)), path != null and PolProd.link_check(sim, d, f) == "")
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		B.add_child(Ui.hbox(8, [txt, b]))
	_clip_labels(B)


## a point of the lattice on the player's land: a new settlement here (when the tree allows), or a road from it
func _pol_node(n: Vector2i, P: Dictionary) -> void:
	sel_c = int(sim.CO.pol.me)
	sel_p = -1
	_pol_head("Точка на сітці", sim.states[sim.CO.pol.me].name, "pin", Ui.ACCENT)
	var B := _insp_body
	var why := PolProd.found_check(sim, n)
	var fn := n * PolProd.RF   # the node on the roads' lattice
	var on_road: bool = PolProd.nbrs(sim, fn).any(func(o): return PolProd.has_edge(sim, fn, o))
	var rb := W._btn("Прокласти дорогу звідси", "", "road", func(): road_start(fn), on_road or P.towns.any(func(t): return t.i == n.x and t.j == n.y),
		W._tip("Дорога", "Дорогу продовжують від поселення, родовища або вже прокладеної дороги"))
	rb.size_flags_horizontal = Control.SIZE_FILL
	B.add_child(rb)
	B.add_child(W._sect("Нове поселення"))
	B.add_child(W._note("Сюди переселяться 30 людей з найбільшого поселення. Крафт: %s." % PolProd.cells_text(PolProd.TOWN_RECIPE), Ui.FG2, 12))
	var e := LineEdit.new()
	e.text = String(_pol_panel.name)
	e.text_changed.connect(func(x): _pol_panel.name = x)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var dice := W._btn("", "sm", "dice", func():
		_pol_panel.name = PolProd.random_name(sim, _rng)
		_build_pol(), true, W._tip("Випадкова назва", "З бази назв світу"))
	B.add_child(Ui.hbox(6, [e, dice]))
	if why != "":
		B.add_child(W._note(why, Ui.WARN, 12))
	var b := W._btn("Крафт поселення", "pri", "gear", func():
		var nm := String(_pol_panel.name)
		_craft("t:%d,%d" % [n.x, n.y], PolProd.TOWN_RECIPE, nm, "Нове поселення", "house", func():
			var r := PolProd.act_found(sim, n, nm)
			if r.has("town"):
				show_pol_town.call_deferred(int(r.town))
			return r), why == "")
	b.size_flags_horizontal = Control.SIZE_FILL
	B.add_child(b)
	_clip_labels(B)


# ---------------------------------------------------------------------- the road, laid by hand
## On the roads' lattice (the map's triangles halved and halved again, so a deposit inside a triangle is a node
## of it): the pointer shows where the road is to go — the way to it along the triangles' sides is drawn from
## the road's end (green: it can be laid), a click lays it; held down, the button lays the road after the pointer.
## Shift + click on a node of the roads, a settlement or a deposit goes on from there; Backspace (or
## «Скасувати») takes the last piece up, its wood back.
var road_on := false
var _road_at := Vector2i.ZERO     # the end the road goes on from (a node of the fine lattice)
var _road_bar: Control = null
var _road_lab: Label = null
var _road_undo: Array = []        # {"e": [[a, b], …], "w": wood, "at": the end before} laid in this go, the last last
var _road_paint := false          # the left button held: the road follows the pointer
var _road_stroke: Array = []      # the nodes the held button has passed


## where the road being laid is drawn: «Інфраструктура»'s own layer, or the deposits' of «Держава»
func _rl() -> Control:
	return map.infl if InfWorld.on(sim) else map.deposits


func _r_has(a: Vector2i, b: Vector2i) -> bool:
	if InfWorld.on(sim):
		var I := InfWorld.of(sim)
		return InfRoads.has_edge(I, a, b, road_kind) or InfBuild.pending_ab(I, a, b, road_kind)
	return PolProd.has_edge(sim, a, b)


var _rw_key := ""
var _rw: Array = []


## the way from the end to b: «Інфраструктура» the cheapest (InfRoads.route)
func _r_way(b: Vector2i) -> Array:
	if not InfWorld.on(sim):
		return PolProd.way_to(sim, _road_at, b)
	var key := "%s|%s|%s|%d" % [_road_at, b, road_kind, int(InfWorld.of(sim).get("rver", 0))]
	if key != _rw_key:
		_rw_key = key
		_rw = InfRoads.route(sim, _road_at, b, road_kind)
		_rw_why = ""
		var st := InfRoads.way(sim, _road_at, b)
		if _rw != st:   # bent: say why when the straight way meets the sea
			for i in range(1, st.size()):
				if float(InfRoads.step_cost(sim, st[i - 1], st[i], road_kind)[1]) < 0:
					_rw_why = "в обхід моря"
					break
	return _rw


var _rw_why := ""   # why the way under the pointer is not straight


var _rc_key := ""
var _rc: Array = []


## [new steps, why not] of a run of nodes («Інфраструктура»: once for a way, not every frame)
func _r_check(ns: Array) -> Array:
	if InfWorld.on(sim):
		var key := "%s|%d|%d|%s|%d|%d" % [_rw_key, ns.size(), int(InfWorld.of(sim).get("rver", 0)), road_kind, int(float(sim.CO.cash)), road_cls]
		if key != _rc_key or ns != _rw:
			_rc_key = key
			var ck := InfRoads.check(sim, ns, road_kind, road_cls)
			_rc = [ck[0], ck[3], ck[1], ck[2]]
		return _rc
	var c := PolProd.run_check(sim, ns)
	return [c[0], c[2]]


var _road_hc := ""   # what the way under the pointer would cost
var road_kind := "road"   # «Інфраструктура»: the network being laid (InfRoads.KINDS)
var road_cls := 0         # … its class (InfFlow.CLS_N): what it carries a day, what it costs
var road_del := false     # «Інфраструктура»: taking the player's lines down instead of laying them
var _del_run: Array = []  # the stretch under the pointer that a click takes down


func road_start(n: Vector2i, kind: String = "") -> void:
	if kind != "":
		road_kind = kind
	if InfWorld.on(sim):
		MapVis.set_inf_net(road_kind)   # the layer of the network being laid, alone on the map
	road_on = true
	_road_at = n
	_road_undo = []
	_road_paint = false
	_rl().draft = [] if road_del else [n]
	_rl().draft_hover = []
	_del_run = []
	if _road_bar == null:
		_road_bar = Ui.glass(Ui.GLASS_HI, Ui.LINE_HI)
		add_child(_road_bar)
	for c in _road_bar.get_children():
		if not (c is ColorRect):
			c.queue_free()
	var lab := Ui.label("Наведи, куди вести дорогу, — клік прокладе її по сторонах трикутників; затисни й веди — піде за курсором.", 13)
	var lab2 := Ui.label("Shift + клік — продовжити з іншої точки дороги, поселення чи родовища. Карту рухай правою кнопкою.", 12, Ui.FG2)
	var ic := "road"
	var kinds: Control = Control.new()
	if InfWorld.on(sim):
		var K: Array = InfRoads.KINDS[road_kind]
		ic = K[4]
		lab = Ui.label("%s: наведи, куди вести, — клік прокладе по сторонах трикутників. Затисни ліву кнопку й тягни — рухається мапа." % K[0], 13)
		lab2 = Ui.label("Несе %s. Лінія до міста вмикає підприємство; між містами — об'єднує їхні мережі. Shift + клік — продовжити з іншої точки лінії, міста чи підприємства." % K[5], 12, Ui.FG2)
		if road_del:
			ic = "trash"
			lab = Ui.label("%s — розбирання: наведи на лінію, клік розбере її відрізок між містами, підприємствами чи розгалуженнями." % K[0], 13)
			lab2 = Ui.label("Лінія повертає %d%% вартості. Підприємства й міста, які вона живила, відключаться." % roundi(InfRoads.SALVAGE * 100), 12, Ui.FG2)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		for k in InfRoads.ORDER:
			var kk: String = k
			var b := W._btn(InfRoads.KINDS[k][1], "pri sm" if k == road_kind else "sm", InfRoads.KINDS[k][4], func(): _road_kind_set(kk))
			b.tooltip_text = "%s — несе %s. %s за км на рівнині, у горах дорожче." % [InfRoads.KINDS[k][0], InfRoads.KINDS[k][5], Ui.usd(float(InfRoads.KINDS[k][2]))]
			row.add_child(b)
		kinds = row
		if not road_del:   # the class: how much it carries a day; over a line of a lower class it raises it
			var crow := HBoxContainer.new()
			crow.add_theme_constant_override("separation", 4)
			crow.add_child(Ui.label("Клас:", 12, Ui.FG2))
			for c in 3:
				var cc: int = c
				var cb := W._btn("%s · %s %s/добу" % [InfFlow.CLS_N[road_kind][c], InfData.num(float(InfFlow.CAP[road_kind][c])), InfFlow.UNIT[road_kind]], "pri sm" if c == road_cls else "sm", "", func(): _road_cls_set(cc))
				cb.tooltip_text = "Пропускна здатність — %s %s на добу. Ціна — %s за км на рівнині. Прокладена поверх вашої лінії нижчого класу, підвищує її: платите різницю." % [InfData.num(float(InfFlow.CAP[road_kind][c])), InfFlow.UNIT[road_kind], Ui.usd(float(InfRoads.KINDS[road_kind][2]) * float(InfFlow.CLS_K[c]))]
				crow.add_child(cb)
			kinds = Ui.vbox(6, [row, crow])
	_road_hc = ""
	_road_lab = Ui.label("", 13, Ui.FG2)
	var undo := W._btn("Скасувати", "sm", "undo", func(): road_undo())
	var done := W._btn("Готово", "pri sm", "check", func(): road_stop())
	var tools: Array = [Ui.icon(ic, 16, Ui.ACCENT), Ui.vbox(2, [lab, lab2, _road_lab])]
	if InfWorld.on(sim):
		var del := W._btn("Будувати" if road_del else "Розібрати", "sm", "road" if road_del else "trash", func(): _road_del_set(not road_del))
		del.tooltip_text = "Повернутися до прокладання" if road_del else "Розібрати лінію цієї мережі (свою чи державну)"
		tools.append(del)
	if not road_del:
		tools.append(undo)
	tools.append(done)
	_road_bar.add_child(Ui.margin(Ui.vbox(8, [Ui.hbox(12, tools), kinds]), 14, 8))
	_road_note()
	_road_bar.reset_size()
	_road_bar.position = Vector2((get_viewport_rect().size.x - _road_bar.get_combined_minimum_size().x) / 2.0, 84)
	_road_bar.visible = true


func _road_cls_set(c: int) -> void:
	road_cls = c
	_rc_key = ""
	_road_kind_set(road_kind)


## laying or taking down
func _road_del_set(on: bool) -> void:
	road_del = on
	_road_kind_set(road_kind)


## another kind of network to lay, from the same point
func _road_kind_set(k: String) -> void:
	var at := _road_at
	var u := _road_undo
	road_start(at, k)
	_road_undo = u
	_road_note()


func _road_note() -> void:
	if _road_lab != null and sim != null and InfWorld.on(sim):
		var c := 0.0
		var n := 0
		for u in _road_undo:
			c += float(u.w)
			n += u.e.size()
		if road_del:
			_road_lab.text = "У касі %s" % Ui.usd(float(sim.CO.cash)) + (" · " + _road_hc if _road_hc != "" else "")
			return
		_road_lab.text = "Прокладено кроків: %d · витрачено %s · у касі %s" % [n, Ui.usd(c), Ui.usd(float(sim.CO.cash))] + (" · " + _road_hc if _road_hc != "" else "")
		return
	if _road_lab != null and sim != null:
		var w := 0.0
		var n := 0
		for u in _road_undo:
			w += float(u.w)
			n += u.e.size()
		_road_lab.text = "Прокладено кроків: %d · витрачено деревини: %s · є деревини: %d" % [n, str(snappedf(w, .1)), int(PolProd.of(sim).stock.wood)]


func road_stop() -> void:
	road_on = false
	road_del = false
	_del_run = []
	_road_paint = false
	_rl().draft = []
	_rl().draft_hover = []
	if _road_bar != null:
		_road_bar.visible = false
	refresh()


## the pointer on the roads' lattice (in its node units), null off the board
func _road_q(mp: Vector2) -> Variant:
	var wp: Variant = map.camera.pick_plane(mp)
	if wp == null:
		return null
	var a := PolProd.rnode_xz(sim, Vector2i.ZERO)
	var st := PolProd.SQ / PolProd.RF
	return Vector2((wp.x - a.x) / st, (wp.z - a.y) / st)


func road_hover_at(n: Vector2i) -> void:   # (tests) the way shown as if the pointer were at a node
	_road_show(Vector2(n))


## the way from the end to the node under the pointer, drawn green when it can be laid
func _road_show(q: Variant) -> void:
	if q == null:
		_rl().draft_hover = []
		return
	if road_del:
		_del_show(q)
		return
	var b := InfRoads.rnode_round(q) if InfWorld.on(sim) else PolProd.rnode_round(q)
	if b == _road_at:
		_rl().draft_hover = []
		return
	var ns := _r_way(b)
	_rl().draft_hover = ns
	var ck := _r_check(ns)
	_rl().draft_ok = ck[1] == "" or (ns.size() > 1 and int(ck[0]) == 0 and ck[1] == "Тут дорога вже є")
	if InfWorld.on(sim):
		var hc := ""
		if int(ck[0]) > 0:
			hc = "цей відрізок: %d км, %s" % [roundi(float(ck[2])), Ui.usd(float(ck[3]))]
			if ck[1] != "":
				hc += " — " + String(ck[1])
			elif _rw_why != "":
				hc += " — " + _rw_why
		elif ns.size() > 1 and ck[1] != "" and ck[1] != "Тут вона вже є":
			hc = String(ck[1])
		if hc != _road_hc:
			_road_hc = hc
			_road_note()


## the road from the end to b laid (along a road there already: just walked); false when it cannot be
func road_to(b: Vector2i) -> bool:
	if b == _road_at:
		return false
	var ns := _r_way(b)
	if ns.size() < 2:
		return false
	var new_e := []
	for i in range(1, ns.size()):
		if not _r_has(ns[i - 1], ns[i]):
			new_e.append([ns[i - 1], ns[i]])
	var inf := InfWorld.on(sim)
	if new_e.size() or (inf and int(InfRoads.check(sim, ns, road_kind, road_cls)[0]) > 0):   # new sides, or ones of a lower class raised
		var r: Dictionary = InfRoads.act_run(sim, ns, road_kind, road_cls) if inf else PolProd.act_run(sim, ns)
		if r.tone == "warn":
			acted.emit(r)
			return false
		_road_undo.append({"e": new_e, "w": float(r.get("cost" if inf else "wood", 0.0)), "at": _road_at, "k": road_kind, "new": r.get("new", []), "up": r.get("up", [])})
		if inf and r.t != "":
			acted.emit(r)
	_road_at = ns[ns.size() - 1]
	_rl().draft.append_array(ns.slice(1))
	_road_stroke.append_array(ns.slice(1))
	_road_note()
	return true


func road_undo() -> void:
	if _road_undo.is_empty():
		return
	var u: Dictionary = _road_undo.pop_back()
	if InfWorld.on(sim):
		InfRoads.act_undo(sim, String(u.get("k", "road")), u.get("new", []), u.get("up", []))
	else:
		for e in u.e:
			PolProd.act_unstep(sim, e[0], e[1], float(u.w) / u.e.size())
	_road_at = u.at
	_rl().draft = [u.at]
	_rl().draft_hover = []
	_road_note()
	acted.emit({})


## a node to go on from: on a road, a settlement or a deposit of the player's
func _road_can_start(n: Vector2i) -> bool:
	if InfWorld.on(sim):
		var I := InfWorld.of(sim)
		if I.cities.any(func(ct): return InfRoads.city_node(sim, ct) == n):
			return true
		if I.ents.any(func(e): return not e.get("in", false) and InfRoads.ent_node(sim, e) == n):
			return true
		return InfRoads.on_net(I, sim, n, road_kind)
	var P := PolProd.of(sim)
	if P.towns.any(func(t): return PolProd.town_rnode(t) == n):
		return true
	if P.deps.any(func(d): return PolProd.mine(sim, d) and PolProd.dep_node(sim, d) == n):
		return true
	for o in PolProd.nbrs(sim, n):
		if PolProd.has_edge(sim, n, o):
			return true
	return false


## the stretch of the player's line under the pointer, red: what a click takes down
func _del_show(q: Vector2) -> void:
	var I := InfWorld.of(sim)
	var e := InfRoads.own_near(sim, I, q, road_kind)
	_del_run = InfRoads.stretch(sim, I, e[0], e[1], road_kind) if e.size() else []
	_rl().draft_hover = _del_run
	_rl().draft_ok = false
	var hc := ""
	if _del_run.size() > 1:
		var km := 0.0
		for i in range(1, _del_run.size()):
			km += float(InfRoads.step_cost(sim, _del_run[i - 1], _del_run[i], road_kind)[0])
		hc = "розібрати %d км — повернеться %s" % [roundi(km), Ui.usd(InfRoads.salvage(I, _del_run, road_kind))]
	if hc != _road_hc:
		_road_hc = hc
		_road_note()


func _road_press(mp: Vector2, shift: bool = false) -> void:
	var q: Variant = _road_q(mp)
	if q == null:
		return
	if road_del:
		_del_show(q)
		if _del_run.size() > 1:
			acted.emit(InfRoads.act_demolish(sim, _del_run, road_kind))
			_del_run = []
			_rl().draft_hover = []
			_road_hc = ""
			_road_note()
		return
	var b := InfRoads.rnode_round(q) if InfWorld.on(sim) else PolProd.rnode_round(q)
	if shift:
		if _road_can_start(b):
			_road_at = b
			_rl().draft = [b]
			_rl().draft_hover = []
		else:
			acted.emit({"tone": "warn", "t": "Звідси дорогу не продовжити", "d": "Shift + клік — на лінії цієї мережі, місті чи підприємстві" if InfWorld.on(sim) else "Shift + клік — на дорозі, поселенні або родовищі"})
		return
	_road_stroke = [_road_at]
	if road_to(b):
		acted.emit({})
	_road_paint = true
	_road_show(q)


## the steps a held button takes: from a corner to a corner (a square's side or its whole diagonal, through the
## centre — a turn in a square's middle is the clicks' to make), from a centre to a corner
func _road_drag_steps() -> Array:
	var n := _road_at
	if n.x % 2 != 0:
		return PolProd.nbrs(sim, n)
	return [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i(2, 2), Vector2i(-2, 2), Vector2i(2, -2), Vector2i(-2, -2)].map(func(o): return n + o)


## held down: the road follows the pointer a side (or half a diagonal) at a time — of the end's neighbours the
## one in the pointer's direction, laid once the pointer has gone past the most of the way to it; never back
## over the nodes this stroke has passed (a shaking hand makes no spikes)
func _road_drag(mp: Vector2) -> void:
	var q: Variant = _road_q(mp)
	if q == null:
		return
	for _i in 8:
		var v: Vector2 = q - Vector2(_road_at)
		if v.length() < .4:
			break
		var best: Variant = null
		var bc := -2.0
		for n in _road_drag_steps():
			var c := v.normalized().dot((Vector2(n) - Vector2(_road_at)).normalized())
			if c > bc:
				bc = c
				best = n
		if best == null or _road_stroke.has(best) or _road_stroke.has((best + _road_at) / 2):
			break
		var dv := Vector2(best) - Vector2(_road_at)
		if v.dot(dv.normalized()) < dv.length() * .6:
			break
		if not road_to(best):
			_road_paint = false
			break
		acted.emit({})
	_road_show(q)


func _unhandled_input(e: InputEvent) -> void:
	if not road_on or sim == null or InfWorld.on(sim):   # «Інфраструктура»: the left button drags the map, a click lays (_on_click)
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		if e.pressed:
			_road_press(e.position, e.shift_pressed)
		else:
			_road_paint = false
	elif e is InputEventMouseMotion and _road_paint:
		_road_drag(e.position)


var hover_pin: Variant = null   # (tests) the point of the lattice the pointer is held at


func _road_hover() -> void:
	if not road_on or _road_paint:
		return
	_road_show(hover_pin if hover_pin != null else _road_q(get_viewport().get_mouse_position()))


# ====================================================================== the card of a country / settlement
func show_country(k: int) -> void:
	if InfWorld.on(sim):   # «Інфраструктура»: the state's card in «Держави»
		InfWin.picked = k
		map._mat.set_shader_parameter("sel", k)
		open_window.emit("infStates")
		acted.emit({})
		return
	if sim.CO.has("pol"):   # «Держава»: the state's card in «Світ», not the logistics' inspector
		_pol_card(k)
		return
	sel_c = k
	sel_p = -1
	_build_insp()


func show_place(pid: int) -> void:
	if InfWorld.on(sim):   # «Інфраструктура»: the settlement's card
		var I := InfWorld.of(sim)
		for ct in I.cities:
			if int(ct.pl) == pid:
				show_inf("city", int(ct.id))
				return
		return
	if sim.CO.has("pol"):   # a town of the player's country: its production; another's: the state's card
		if int(sim.PL[pid].cid) == int(sim.CO.pol.me):
			show_pol_town(pid)
		else:
			_pol_card(int(sim.PL[pid].cid))
		return
	sel_p = pid
	sel_c = sim.PL[pid].cid
	_build_insp()


func _pol_card(cid: int) -> void:
	PolWin.picked = cid
	map._mat.set_shader_parameter("sel", cid)
	open_window.emit("polWorld")
	acted.emit({})


func close_insp() -> void:
	_pol_panel = {}
	if map != null and map.infl != null:
		map.infl.sel = null
	if map != null and map.deposits != null:
		map.deposits.pick = null
	sel_c = -1
	sel_p = -1
	_insp.visible = false
	map._mat.set_shader_parameter("sel", -1)


func insp_open() -> bool:
	return _insp.visible


func refresh() -> void:
	if _insp.visible and not _pol_panel.is_empty():
		_build_pol()
	elif _insp.visible:
		_build_insp(true)
	if _card.visible:
		_build_card()


func _draw_insp_icon() -> void:
	if sel_p >= 0 or sel_c < 0:
		return
	Flags.draw(_insp_ic, sim.states[sel_c], Rect2(Vector2.ZERO, _insp_ic.size), Ui.LINE_HI)


func _build_insp(keep: bool = false) -> void:
	if sel_c < 0:
		return
	if not _pol_panel.is_empty():
		_build_pol()
		return
	_day = sim.day
	var scroll := _insp_scroll.scroll_vertical
	var CO := sim.CO
	var k := sel_c
	var c: Dictionary = sim.states[k]
	var sp: Variant = sim.PL[sel_p] if sel_p >= 0 and sim.PL[sel_p].cid == k else null
	map._mat.set_shader_parameter("sel", k)
	var vs := get_viewport_rect().size
	_insp.position = Vector2(vs.x - 14 - _insp_w(), 84)
	_insp.size = Vector2(_insp_w(), vs.y - 170)
	_insp.custom_minimum_size = _insp.size
	_insp_title.text = String(sp.name if sp != null else c.name).to_upper()
	_insp_sub.visible = sp != null
	if sp != null:
		_insp_sub.text = "%s · %s ›" % [TYPE_N.get(sp.type, ""), c.name]
	# the icon of the head: the flag (a swatch of the country colour) or a building
	for ch in _insp_ic.get_children():
		ch.queue_free()
	if sp != null:
		var ic := Ui.icon("house" if sp.type == "vil" else ("pin" if sp.type == "town" else "building"), 20, Ui.ACCENT)
		ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_insp_ic.add_child(ic)
	_insp_ic.queue_redraw()
	for ch in _insp_body.get_children():
		_insp_body.remove_child(ch)
		ch.queue_free()
	var B := _insp_body
	# conflicts, pirates
	var conf: Array = CO.get("conf", []).filter(func(x): return x.a == k or x.b == k)
	if conf.size():
		B.add_child(_red_hint("swords", "[b]Прикордонний конфлікт[/b] з %s. Перевезення ризиковані, але гуманітарні вантажі оплачуються щедро." % ", ".join(conf.map(func(x): return sim.states[x.b if x.a == k else x.a].name))))
	if CO.get("pir", []).any(func(z): return z.get("cid", -1) == k):
		B.add_child(_red_hint("skull", "Біля узбережжя діють [b]пірати[/b]. Директор з безпеки знижує ризик."))
	# the facts
	var pls: Array
	if sp != null:
		pls = sim.PL.duplicate()
		pls.sort_custom(func(a, b): return Vector2(a.x - sp.x, a.z - sp.z).length() < Vector2(b.x - sp.x, b.z - sp.z).length())
		pls = pls.slice(0, 10)
	else:
		var O := {"cap": 0, "big": 1, "city": 2, "town": 3}
		pls = sim.PL.filter(func(p): return p.cid == k)
		pls.sort_custom(func(a, b): return O.get(a.type, 4) < O.get(b.type, 4) or (O.get(a.type, 4) == O.get(b.type, 4) and a.pop > b.pop))
	var rw: Array = RISK_N[_risk_lvl(k)]
	var kv := GridContainer.new()
	kv.columns = 2
	kv.add_theme_constant_override("h_separation", 12)
	kv.add_theme_constant_override("v_separation", 6)
	var facts := [["Материк", _land_n.get(pls[0].land, "—") if pls.size() else "—", Ui.FG, ""],
		["Населення", _fmt_pop(c.pop), Ui.FG, ""],
		["Ризик перевезень", rw[0], W._tone_col(rw[1]), W._tip("Ризик", "Ймовірність крадіжок і затримок на кордонах.")]]
	for f in facts:
		var l := Ui.label(f[0], 13, Ui.FG2)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if f[3] != "":
			l.tooltip_text = f[3]
			l.mouse_filter = Control.MOUSE_FILTER_STOP
		kv.add_child(l)
		var v := Ui.num(f[1], 13, f[2]) if f[0] != "Материк" and f[0] != "Ризик перевезень" else W._b(f[1], 13, f[2])
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		kv.add_child(v)
	B.add_child(W._blk(kv))
	if sim.alt() and CO.tier >= 1:
		_wp_sect(B, k)
	if sp != null:
		_biz_insp(B, sp)
	# your hubs here
	var hs: Array = CO.hubs.filter(func(h): return sim.PL[h.pid].cid == k)
	if hs.size():
		B.add_child(W._sect("Ваша мережа тут"))
		for h in hs:
			var q: Dictionary = sim.PL[h.pid]
			var hq: bool = h.pid == CO.hq
			var pid: int = q.id
			var nveh: int = CO.veh.filter(func(v): return v.loc == pid).size()
			var row := W._lrow("star" if hq else "building", Ui.vbox(2, [W._b(("Штаб · " if hq else "") + sim.hub_lv(h.lvl), 14), W._note("%s · %d од. техніки" % [q.name, nveh])]), Control.new())
			row.tooltip_text = "Клік — показати на мапі"
			row.add_theme_stylebox_override("panel", Ui.box(Color(1, 179 / 255.0, 71 / 255.0, .07), Color(1, 179 / 255.0, 71 / 255.0, .45), 1, Vector4(12, 10, 12, 10)))
			row.get_child(0).get_child(0).texture = Icons.tex("star" if hq else "building", Ui.WARN, 18)
			row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			row.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: fly(pid))
			B.add_child(row)
			if sim.alt():   # the alternative balance: the terminal of this hub — as tall as the hub's plate, how full it is
				var fill: float = sim.n_stored(pid) / maxf(1.0, sim.n_cap(pid))
				var qd: float = sim.n_queue(pid)
				var tv := Ui.vbox(4, [Ui.hbox(6, [W._b("Термінал", 14), Ui.spacer(), Ui.num("%s / %s т" % [Ui.loc(sim.n_stored(pid)), Ui.grp(sim.n_cap(pid))], 12, Ui.FG2)]),
					W._meter(fill, Ui.BAD if fill > .9 else (Ui.WARN if fill > .65 else Ui.ACCENT)),
					W._note("черга %s · %s т/добу" % [Ui.days(qd) if qd > .05 else "немає", Ui.grp(sim.n_thr(pid))], Ui.MUTED, 12)])
				var tr := W._lrow("building", tv, Control.new())
				tr.tooltip_text = "Клік — вантажі в терміналі й рейси"
				tr.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
				tr.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: net_dialog.emit("term", {"a": pid}))
				W._pass_clicks(tr)
				B.add_child(tr)
	# the settlements
	B.add_child(W._sect("Поруч" if sp != null else "Міста й села"))
	for p in pls:
		B.add_child(_place_row(p))
	_clip_labels(B)
	if keep:
		_restore(scroll)
	_insp.visible = true
	_fit_insp.call_deferred()
	get_tree().process_frame.connect(_fit_insp, CONNECT_ONE_SHOT)   # again once wrapped text has its size
	get_viewport().update_mouse_cursor_state()


## «Альтернативний баланс»: the permit to work in the country, and the board with its orders
func _wp_sect(B: VBoxContainer, k: int) -> void:
	var CO := sim.CO
	B.add_child(W._sect("Дозвіл на роботу"))
	if CO.hq != null and sim.PL[CO.hq].cid == k:
		B.add_child(W._icl("check", "Ваша країна: працюєте без дозволу", Ui.GOOD))
	elif sim.wp_ok(k):
		B.add_child(W._icl("check", "Дозвіл є: замовлення звідси й сюди, хаби тут", Ui.GOOD))
	elif sim.wp_wait(k):
		B.add_child(W._icl("doc", "Документи на розгляді: ще %s" % Ui.days(maxf(0, CO.wp[str(k)].d - sim.day)), Ui.WARN))
	elif CO.has("ind") and CO.tier < NetInd.LIC_INTL:   # the industry: abroad only with the international licence
		B.add_child(W._icl("lock", "Потрібна ліцензія «%s»" % GameData.LIC[NetInd.LIC_INTL].n, Ui.MUTED))
		B.add_child(W._note("З нею можна укладати угоди з іншими країнами: дозвіл на роботу відкриває контракти звідси й сюди та хаби тут."))
	else:
		var c := sim.wp_cost(k)
		B.add_child(W._note("Без дозволу не можна брати замовлення, що починаються або закінчуються тут, і відкривати хаби. Транзитом проїжджати можна."))
		var why := "Поки триває конфлікт, дозволи тут не видають." if sim.in_conf(k) else ("Бракує грошей." if CO.cash < c else "Реєстрація, місцевий агент і застава. Оформлення триває %s." % Ui.days(sim.wp_days(k)))
		var b := W._btn("Оформити дозвіл · %s · %s" % [Ui.usd(c), Ui.days(sim.wp_days(k))], "pri sm", "doc", func(): acted.emit(sim.act_wp(k)),
			CO.cash >= c and not sim.in_conf(k), W._tip("Дозвіл на роботу", why))
		b.size_flags_horizontal = Control.SIZE_FILL
		B.add_child(b)
	if NetInd.on(sim) and sel_p >= 0:   # a town: the offers from it and to it, the best few right here
		_town_offers(B, sel_p)
		_town_rivals(B, sel_p)
		return
	var n: int = CO.board.filter(func(x): return not x.get("taken") and sim.PL[x.from].cid == k).size()
	if NetInd.on(sim):
		n = NetInd.of(sim).off.filter(func(O): return sim.PL[O.from].cid == k or sim.PL[O.to].cid == k).size()
	var jb := W._btn(("Біржа: контракти країни" if NetInd.on(sim) else "Біржа: замовлення звідси") + (" · %d" % n if n else ""), "sm", "box", func(): open_window.emit("coJobs"))
	jb.size_flags_horizontal = Control.SIZE_FILL
	B.add_child(jb)


## the town's card: the other carriers with a terminal here, in their colours on the map
func _town_rivals(B: VBoxContainer, pid: int) -> void:
	var L: Array = sim.rivals_at(pid)
	if L.is_empty():
		return
	B.add_child(W._sect("Конкуренти тут"))
	for c in L:
		var nm := Ui.vbox(1, [W._b(String(c.n), 13), W._note("Термінал · ще в %d містах" % (c.pts.size() - 1), Ui.MUTED, 12)])
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		B.add_child(Ui.hbox(8, [Ui.icon("warehouse", 15, Color(String(c.col))), nm]))


## the town's card: «Вантажі тут» — the offers of the exchange from this town and to it (the ones the company may
## take first), a click on one or on the button opens the exchange with only them
func _town_offers(B: VBoxContainer, pid: int) -> void:
	B.add_child(W._sect("Вантажі тут"))
	var L: Array = NetInd.of(sim).off.filter(func(O): return int(O.from) == pid or int(O.to) == pid)
	if L.is_empty():
		B.add_child(W._note("З цього міста й сюди зараз вантажів немає.", Ui.MUTED))
		var cb := W._btn("Біржа: уся країна", "sm", "box", func(): show_country(int(sim.PL[pid].cid)))
		cb.size_flags_horizontal = Control.SIZE_FILL
		B.add_child(cb)
		return
	var ok := {}
	for O in L:
		ok[O.id] = NetInd.why(sim, O) == ""
	L.sort_custom(func(a, b): return (ok[a.id] and not ok[b.id]) or (ok[a.id] == ok[b.id] and int(a.from) == pid and int(b.from) != pid))
	var rows := Ui.vbox(4)
	for O in L.slice(0, 4):
		var cg: Dictionary = sim.cargo_i[O.cg]
		var once: bool = O.get("once", false)
		var one: float = float(O.tons) if once else float(O.tpm) * float(O.every) / 30.0 / maxf(1.0, float(O.n))
		var out: bool = int(O.from) == pid
		var other: String = sim.PL[int(O.to) if out else int(O.from)].name
		var nm := Ui.vbox(1, [Ui.label(("%s · %s т" if once else "%s · по %s т") % [NetInd.pname(O.p), Ui.loc(one)], 13, Ui.FG if ok[O.id] else Ui.MUTED),
			Ui.label(("→ %s" if out else "← з %s") % other + (" · разове" if once else (" · тендер" if O.get("tender") else " · контракт")), 12, Ui.MUTED)])
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pay := Ui.num(Ui.usd(float(O.pay)) if once else "%s/т" % Ui.usd(float(O.rate)), 12, Ui.FG if ok[O.id] else Ui.MUTED)
		var r := Ui.hbox(8, [Ui.icon(cg.ic, 15, Ui.ACCENT if ok[O.id] else Ui.MUTED), nm, pay])
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", Ui.box(Ui.GLASS_LO, Ui.LINE, 1, Vector4(8, 5, 8, 5)))
		pc.add_child(r)
		pc.mouse_filter = Control.MOUSE_FILTER_STOP
		pc.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		pc.tooltip_text = NetInd.why(sim, O) if not ok[O.id] else "Відкрити на біржі"
		pc.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: open_window.emit("coJobs"))
		rows.add_child(pc)
	B.add_child(rows)
	var jb := W._btn("Біржа: вантажі міста · %d" % L.size(), "pri sm", "box", func(): open_window.emit("coJobs"))
	jb.size_flags_horizontal = Control.SIZE_FILL
	B.add_child(jb)


## #insp: 330 wide at the right edge, never past the screen
## the card keeps its width: a line of text in a column gives way (… at its end) instead of pushing the
## card off the screen (long names, a row with a button)
static func _clip_labels(n: Node) -> void:
	for c in n.get_children():
		if c is Label and n is VBoxContainer and c.autowrap_mode == TextServer.AUTOWRAP_OFF:
			c.clip_text = true
			c.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		elif c is Control:
			_clip_labels(c)


## the card on the right: one width always (what is too long wraps or gives way, never widens it)
func _fit_insp() -> void:
	var vs := get_viewport_rect().size
	var inf := sim != null and InfWorld.on(sim)
	# «Інфраструктура»: the cards of the enterprises keep one width (the content never widens them)
	_insp_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER if inf else ScrollContainer.SCROLL_MODE_DISABLED
	_insp.custom_minimum_size = Vector2(_insp_w(), vs.y - 170)
	_insp.size = Vector2(_insp_w() if inf else maxf(330, _insp.get_combined_minimum_size().x), vs.y - 170)
	_insp.position = Vector2(vs.x - 14 - _insp.size.x, 84)


func _insp_w() -> float:
	return 360.0 if sim != null and InfWorld.on(sim) else 330.0


## how much of the right side the card takes (the toasts move left of it)
func insp_width() -> float:
	return _insp.size.x if _insp.visible else 0.0


func _restore(v: int) -> void:
	await get_tree().process_frame
	_insp_scroll.scroll_vertical = v


static func _left(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return c


static func _red_hint(ic: String, text: String) -> PanelContainer:
	var h := Ui.hint(text, ic)
	h.add_theme_stylebox_override("panel", Ui.box(Color(Ui.BAD, .07), Color(Ui.BAD, .4), 1, Vector4(12, 10, 12, 10)))
	return h


## bizInsp: the infrastructure and the firms of a settlement
func _biz_insp(B: VBoxContainer, p: Dictionary) -> void:
	var s: Dictionary = sim.node_spec(p)
	var rows := []
	var y := func(ok: bool, t: String) -> Control: return W._icl("check" if ok else "close", t, Ui.GOOD if ok else Ui.MUTED, 13)
	if p.get("port") != null:
		rows.append(_flow([W._icl("anchor", "Порт", Ui.FG, 13), y.call(s.get("reefer", false), "рефконтейнери"), y.call(s.get("deep", false), "глибоководний причал (балкери)")]))
	if p.get("air"):
		rows.append(_flow([W._icl("plane", "Аеропорт", Ui.FG, 13), y.call(true, "вантажні літаки"), y.call(s.get("heavy", false), "важкі авіавантажники")]))
	if p.get("rail"):
		rows.append(_flow([W._icl("train", "Залізнична станція", Ui.FG, 13)]))
	if rows.size():
		B.add_child(W._sect("Інфраструктура"))
		B.add_child(W._blk(Ui.vbox(6, rows)))
	B.add_child(W._sect("Підприємства"))
	var fv := Ui.vbox(6)
	for f in sim.firms_of(p.id).slice(0, 9):
		fv.add_child(W._tt(f.n, D.IND[f.ind].n, D.IND[f.ind].ic, Ui.MUTED))
	B.add_child(fv)


static func _flow(items: Array) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 12)
	f.add_theme_constant_override("v_separation", 4)
	for i in items:
		f.add_child(i)
	return f


## a settlement without a hub: buy one (the full price) or rent one (a deposit, then a monthly rent, up to
## level 2), one under the other
func _hub_btns(p: Dictionary) -> Control:
	var CO := sim.CO
	var pid: int = p.id
	var buy := sim.hub_cost(p)
	var dep := sim.hub_rent_deposit(p)
	var rent_m := sim.hub_rent_m({"pid": pid, "lvl": 1, "rent": 1})
	var b1 := W._btn("Купити " + Ui.usd(buy), "pri sm" if CO.cash >= buy else "sm", "plus", func(): acted.emit(sim.act_hub(pid, false)), CO.cash >= buy,
		W._tip("Купити хаб", "Власний хаб 1 рівня в цьому місті за %s. Без щомісячної оренди, розширюється до «Логістичного хабу»." % Ui.usd(buy)))
	var b2 := W._btn("Оренда " + Ui.usd(dep), "sm", "doc", func(): acted.emit(sim.act_hub(pid, true)), CO.cash >= dep,
		W._tip("Орендувати хаб", "Застава %s, далі ≈ %s/міс. Дешевий старт без великої покупки, але оренда дорожча за утримання власного. Розширити можна лише до 2 рівня." % [Ui.usd(dep), Ui.usd(rent_m)]))
	for b in [b1, b2]:
		b.size_flags_horizontal = Control.SIZE_FILL
	return Ui.vbox(4, [b1, b2])


func _place_row(p: Dictionary) -> PanelContainer:
	var CO := sim.CO
	var h: Variant = sim.hub_at(p.id)
	var can := sim.co_scope(p)
	var cost := sim.hub_cost(p)   # the upgrade is priced on the full price, as act_hub_up
	var pid: int = p.id
	var ic: String = ("star" if pid == CO.hq else "building") if h != null else ("crown" if p.type == "cap" else "pin")
	var nm := W._b(p.name, 14)
	nm.mouse_filter = Control.MOUSE_FILTER_STOP
	nm.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	nm.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: fly(pid))
	var sub := Ui.hbox(4, [Ui.label(Ui.people(p.pop), 13, Ui.FG2)])
	for x in [["air", "plane"], ["port", "anchor"], ["rail", "train"]]:
		if (p.get(x[0]) != null and x[0] == "port") or (x[0] != "port" and p.get(x[0])):
			sub.add_child(Ui.icon(x[1], 13, Ui.FG2))
	if h != null:
		sub.add_child(Ui.label(" · ", 13, Ui.FG2))
		sub.add_child(Ui.label(sim.hub_lv(h.lvl), 13, Ui.WARN))
	var right: Control
	if h != null:
		if h.lvl < 4:
			right = W._btn(Ui.usd(cost * D.HUB_UP[h.lvl]), "sm", "up", func(): acted.emit(sim.act_hub_up(pid)))
		else:
			right = Ui.pill(sim.hub_lv(4), "good")
	elif can and not sim.wp_ok(p.cid):
		right = Ui.pill("", "", "lock")
		right.tooltip_text = W._tip("Потрібен дозвіл", "Хаб тут — після дозволу на роботу в країні: розділ «Дозвіл на роботу» вище.")
		right.mouse_filter = Control.MOUSE_FILTER_STOP
	elif can:
		right = _hub_btns(p)
	else:
		right = Ui.pill("", "", "lock")
		right.tooltip_text = W._tip("Недоступно", "Потрібна ліцензія «Міжміська доставка»." if CO.tier < 1 else ("Хаби за кордоном — з ліцензією «Міжнародні перевезення»." if CO.tier < 3 else "Інші материки — з ліцензією «Морський перевізник»."))
		right.mouse_filter = Control.MOUSE_FILTER_STOP
	var row := W._lrow(ic, Ui.vbox(2, [nm, sub]), right)
	row.get_child(0).get_child(0).texture = Icons.tex(ic, Ui.WARN if h != null else Ui.MUTED, 18)
	return row


## coFly: the camera to a settlement
func fly(pid: int) -> void:
	var p: Dictionary = sim.PL[pid]
	follow = false
	map.camera.ttx = p.x
	map.camera.ttz = p.z + .12
	map.camera.tdist = minf(map.camera.tdist, 2.4)



## a panel that draws its hover itself, from where the pointer is: rebuilt under the pointer, it shows it at once
class HoverPanel extends PanelContainer:
	var _hot := false

	func _process(_d: float) -> void:
		var h := get_global_rect().has_point(get_global_mouse_position()) and is_visible_in_tree()
		if h != _hot:
			_hot = h
			queue_redraw()

	func _draw() -> void:
		if _hot:
			var sb := Ui.box(Color(4 / 255.0, 9 / 255.0, 14 / 255.0, .55), Ui.LINE, 1)
			sb.draw(get_canvas_item(), Rect2(Vector2.ZERO, size))
