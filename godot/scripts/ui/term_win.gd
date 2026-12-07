class_name TermWin
extends RefCounted
## The window of a terminal (a click on the terminal row of the town card): how full the warehouse is, the
## cargo that arrived there — its weight, where from and where to, its next step — and «Призначити рейс»: one of
## the player's runs (NetRoutes) and the vehicle that takes it, with what else goes along. The runs are laid
## here by hand: the stops one after another and what the vehicle does at each (loads, unloads, both, passes).

const D = preload("res://scripts/logistics/game_data.gd")
const MODE_IC := {"road": "truck", "rail": "train", "sea": "ship", "air": "plane"}
const MODE_N := {"road": "Авто", "rail": "Залізниця", "sea": "Море", "air": "Авіа"}
const ACT_O := [["both", "↑↓ Обидва"], ["load", "↑ Завантажити"], ["unload", "↓ Вивантажити"], ["pass", "→ Проїзд"]]

var w: Windows
var sim: Sim
## what stays open between the rebuilds: the consignment being assigned, its run and vehicle, the run edited
var s := {"cs": -1, "r": -1, "v": -2, "ed": null}
var redraw_cb := Callable()


func _init(w_: Windows) -> void:
	w = w_
	sim = w_.sim


func _pl(pid: int) -> String:
	return sim.PL[pid].name


func terminal(pid: int, done: Callable) -> Control:
	var box := Ui.vbox(12)
	box.custom_minimum_size.x = 760
	var rd := {}   # a lambda captures a local by value: the rebuild reaches itself through the dictionary
	rd.f = func():
		for ch in box.get_children():
			ch.queue_free()
		_fill(box, pid, done, rd.f)
	var redraw: Callable = rd.f
	redraw_cb = redraw
	redraw.call()
	return box


## the cargo in a terminal that a run can take from there now
func here(pid: int) -> Array:
	var L: Array = sim.CO.net.cs.filter(func(c): return int(c.at) == pid and int(c.run) < 0 and (c.st == "ready" or c.st == "proc"))
	L.sort_custom(func(a, b): return float(a.dl) < float(b.dl))
	return L


func _fill(box: VBoxContainer, pid: int, done: Callable, redraw: Callable) -> void:
	if sim.n_kind(pid) == "":
		box.add_child(Windows._note("Терміналу тут більше немає."))
		return
	box.add_child(_head(pid))
	if s.ed != null:
		box.add_child(_editor(pid, redraw))
		return
	var L := here(pid)
	var tons := 0.0
	for c in L:
		tons += float(c.k.tons)
	box.add_child(Windows._sect("Вантажі в терміналі · %d · %s т" % [L.size(), Ui.loc(tons)]))
	if L.is_empty():
		box.add_child(Ui.hint("Вантажів, що чекають на відправлення, немає. Вони надходять сюди з рейсів, які вивантажують у цьому терміналі, і від відправників поблизу.", "box", Ui.MUTED))
	for c in L:
		box.add_child(_cs_row(c, pid, redraw))
	var RS := NetRoutes.at(sim, pid)
	var sh := Ui.hbox(10, [Windows._sect("Рейси через термінал · %d" % RS.size()), Windows._btn("Новий рейс", "pri sm", "plus", func():
		s.ed = {"id": -1, "m": "road", "stops": [pid], "act": ["load"]}
		redraw.call())])
	sh.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(sh)
	if RS.is_empty():
		box.add_child(Ui.hint("Рейсів через цей термінал ще немає. Рейс — це зупинки по черзі й операція на кожній: завантаження, вивантаження або транзит.", "road", Ui.MUTED))
	for R in RS:
		box.add_child(_route_row(R, pid))


## the warehouse: stored of the capacity, the queue, the throughput, the free vehicles; the fill bar
func _head(pid: int) -> Control:
	var stored: float = sim.n_stored(pid)
	var cap: float = sim.n_cap(pid)
	var hub: bool = sim.n_kind(pid) == "hub"
	var fill := stored / cap if hub and cap > 0 else 0.0
	var col := Ui.BAD if fill > 1 else (Ui.WARN if fill > .85 else Ui.ACCENT)
	var q: float = sim.n_queue(pid)
	var idle: int = sim.net_idle_at(pid).size()
	var inb: float = sim.n_inbound(pid)
	var sk := Windows._stat("Склад", "%s / %s т" % [Ui.loc(stored), Ui.grp(cap)] if hub else "%s т" % Ui.loc(stored),
		"заповнено %d%%" % int(round(fill * 100)) if hub else "термінал партнера", "", "bad" if fill > 1 else "")
	if hub:   # how full: a bar under the figure
		sk.get_child(0).add_child(Windows._meter(minf(fill, 1.0), col))
	return Windows._grid(4, [sk,
		Windows._stat("Черга на обробку", Ui.days(q) if q > .05 else "немає"),
		Windows._stat("Пропускна здатність", "%s т/добу" % Ui.grp(sim.n_thr(pid)) if hub else "партнер"),
		Windows._stat("Вільна техніка", str(idle), "на підході %s т" % Ui.loc(inb) if inb > 0 else "")])


## a consignment: what, how much, from → to, the deadline, the next step; «Призначити рейс» opens its panel
func _cs_row(c: Dictionary, pid: int, redraw: Callable) -> PanelContainer:
	var k: Dictionary = c.k
	var cg: Dictionary = sim.cargo_i[k.cg]
	var left: float = float(c.dl) - sim.co_now()
	var head := Ui.hbox(8, [Windows._b(cg.n), Ui.num("%s т" % Ui.loc(k.tons), 14, Ui.ACCENT), Ui.spacer(), Ui.num(Ui.usd(k.pay), 14)])
	var way := Ui.hbox(6, [Ui.label("звідки", 12, Ui.MUTED), w._place(k.from, 13, false), Ui.label("→", 13), Ui.label("куди", 12, Ui.MUTED), w._place(k.to, 13)])
	var info := []
	if c.st == "proc":
		info.append("обробка ще %s" % Ui.days(maxf(0, float(c.rdy) - sim.co_now())))
	var nx: Variant = sim.net_next(c)
	if nx != null:
		info.append("далі: %s %s" % [MODE_N.get(nx.m, nx.m).to_lower(), _pl(nx.b)])
	info.append("[color=#%s]%s[/color]" % [NetWin._left_col(left).to_html(false), NetWin._left_s(left)])
	var mid := Ui.vbox(4, [head, way, Ui.rich(" · ".join(info), 12)])
	var open: bool = int(s.cs) == int(c.id)
	var cid: int = c.id
	var btn := Windows._btn("Сховати" if open else "Призначити рейс", "sm" if open else "pri sm", "close" if open else "road", func():
		s.cs = -1 if open else cid
		s.r = -1
		s.v = -2
		redraw.call())
	var v := Ui.vbox(10, [Ui.hbox(12, [Ui.icon(cg.ic, 20, Ui.ACCENT), mid, btn])])
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if open:
		v.add_child(Windows._card_rule())
		v.add_child(_assign(c, pid, redraw))
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.box(Ui.GLASS_LO, Ui.ACCENT if open else (Color(Ui.BAD, .5) if left < 0 else Ui.LINE), 1, Vector4(12, 10, 12, 10)))
	p.add_child(v)
	return p


## the run and the vehicle for a consignment, what the run does with it and what else goes along
func _assign(c: Dictionary, pid: int, redraw: Callable) -> Control:
	var v := Ui.vbox(10)
	var opts := NetRoutes.for_cs(sim, c)
	if opts.is_empty():
		var nx: Variant = sim.net_next(c)
		var to: int = int(nx.b) if nx != null else int(c.k.to)
		var m: String = String(nx.m) if nx != null and _mode_ok(String(nx.m)) else "road"
		v.add_child(Ui.hint("Жоден рейс не везе цей вантаж звідси. Спершу створіть рейс: зупинки по черзі й що робити на кожній. Рейс має вивантажувати його в %s або в терміналі ближче до %s." % [_pl(to), _pl(int(c.k.to))], "road", Ui.WARN))
		v.add_child(Windows._right([Windows._btn("Створити рейс", "pri sm", "plus", func():
			s.ed = {"id": -1, "m": m, "stops": [pid], "act": ["load"]}   # the stops: the player's own
			redraw.call())]))
		return v
	var cur: Dictionary = opts[0]
	for o in opts:
		if int(o.R.id) == int(s.r):
			cur = o
	s.r = int(cur.R.id)
	var R: Dictionary = cur.R
	var ropts := opts.map(func(o): return [int(o.R.id), "%s · вивантажить у %s" % [NetRoutes.name(sim, o.R), _pl(o.R.stops[o.off])], MODE_IC.get(o.R.m, "road")])
	var dd := Dropdown.make(ropts, s.r, func(x):
		s.r = x
		s.v = -2
		redraw.call())
	dd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(Ui.hbox(10, [Ui.lbl("Рейс"), dd]))
	var cars := []
	for x in sim.net_idle_at(pid, R.m):
		var T: Dictionary = D.VT[x.t]
		cars.append([int(x.id), "%s #%d · %s т · %s м³" % [T.n, x.id, Ui.loc(T.cap), Ui.grp(T.get("vol", 0))], T.ic])
	if sim.net_part_ok(R.m):
		cars.append([-1, "Партнер-перевізник", "handshake"])
	if cars.is_empty():
		v.add_child(Ui.hint("[b]Вільної техніки тут немає.[/b] Дочекайтеся, поки машина повернеться в %s, або купіть ще одну в «Автопарку». Партнери-перевізники — з ліцензії «%s»." % [_pl(pid), sim.lic_n(2 if R.m == "road" else 3)], "truck", Ui.WARN))
		return v
	if not cars.any(func(o): return int(o[0]) == int(s.v)):
		s.v = int(cars[0][0])
	var vd := Dropdown.make(cars, s.v, func(x):
		s.v = x
		redraw.call())
	vd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(Ui.hbox(10, [Ui.lbl("Хто везе"), vd]))
	var sp := NetRoutes.spec(sim, R, int(cur.i0), int(s.v), [c.id])
	v.add_child(_chain(R, int(cur.i0), int(sp.offs.get(c.id, -1)) + int(cur.i0) if sp.offs.has(c.id) else -1))
	var C: Dictionary = sim.net_calc(sp) if sp.stops.size() >= 2 else {"ok": false, "why": "Немає зупинок"}
	if C.has("rows") and C.rows.size():
		var lst := Ui.vbox(3)
		for row in C.rows:
			var x: Dictionary = row.c
			lst.add_child(Ui.rich("%s[b]%s[/b] · %s т · %s → %s%s" % ["▸ " if x.id == c.id else "   ", sim.cargo_i[x.k.cg].n, Ui.loc(x.k.tons), _pl(sp.stops[row.on]), _pl(sp.stops[row.off]),
				" · [color=#f1c453]запізнення %s[/color]" % Ui.days(row.late) if row.late > 0 else ""], 12))
		v.add_child(Ui.vbox(4, [Ui.lbl("У рейсі · %d · %s т" % [C.rows.size(), Ui.loc(C.tons)]), lst]))
		v.add_child(Windows._grid(4, [Windows._stat("Заповнення", "%d%%" % int(round(C.fill * 100)) if int(s.v) >= 0 else "—"),
			Windows._stat("Час", Ui.days(C.t)), Windows._stat("Витрати", Ui.usd(C.c)), Windows._stat("Оплата при доставці", Ui.usd(C.rev), "", "", "good")]))
	if not C.ok:
		v.add_child(Windows._note(String(C.why), Ui.BAD))
	elif not sp.offs.has(c.id):
		v.add_child(Windows._note("Цей вантаж не вміщається разом з іншими в рейсі.", Ui.BAD))
	var go := Windows._btn("Відправити рейс", "pri sm", "send", func():
		w._do(NetRoutes.go(sim, R, int(cur.i0), int(s.v), [c.id]))
		s.cs = -1
		redraw.call(), C.ok and sp.offs.has(c.id))
	v.add_child(Windows._right([go]))
	return v


## the stops of a run in a row with what it does at each: the start of this run and where the cargo gets off marked
func _chain(R: Dictionary, i0: int = 0, off: int = -1) -> HFlowContainer:
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 6)
	h.add_theme_constant_override("v_separation", 4)
	for i in R.stops.size():
		if i:
			h.add_child(Ui.icon(MODE_IC.get(R.m, "road"), 13, Ui.MUTED))
		var col := Ui.ACCENT if i == i0 and off >= 0 else (Ui.GOOD if i == off else (Ui.MUTED if i < i0 else Ui.FG))
		var t := "%s %s" % [_pl(R.stops[i]), NetRoutes.ACT_S.get(String(R.act[i]), "")]
		var l := Ui.label(t, 12, col, Ui.font("body", 600) if i == i0 or i == off else null)
		l.tooltip_text = _act_n(String(R.act[i]))
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		h.add_child(l)
	return h


static func _act_n(a: String) -> String:
	for x in NetRoutes.ACTS:
		if x[0] == a:
			return x[1]
	return ""


## a run through the terminal: its towns, what it does at each, what it serves (a contract, its vehicle) and
## how much of the cargo waiting here it takes
func _route_row(R: Dictionary, pid: int) -> PanelContainer:
	var rid: int = R.id
	var n := 0
	for c in here(pid):
		if NetRoutes.for_cs(sim, c).any(func(o): return int(o.R.id) == rid):
			n += 1
	var head := Ui.hbox(8, [Windows._b(NetRoutes.name(sim, R)), Ui.label("%s · %s" % [MODE_N.get(R.m, ""), _stops_n(R.stops.size())], 12, Ui.MUTED)])
	var pills := HFlowContainer.new()
	pills.add_theme_constant_override("h_separation", 6)
	pills.add_theme_constant_override("v_separation", 6)
	if R.has("ctr"):
		var C := NetInd.ctr(sim, int(R.ctr)) if NetInd.on(sim) else {}
		if not C.is_empty():
			pills.add_child(Ui.pill("Контракт %s → %s" % [_pl(C.from), _pl(C.to)], "acc", "handshake"))
			if C.get("auto"):
				pills.add_child(Ui.pill("Автоматичне відправлення", "good", "check"))
	if R.has("vid"):
		var V: Variant = sim._veh(int(R.vid)) if sim.has_method("_veh") else null
		if V != null:
			pills.add_child(Ui.pill("%s #%d" % [D.VT[V.t].n, int(V.id)], "", D.VT[V.t].ic))
	if n:
		pills.add_child(Ui.pill("Забирає звідси: %d" % n, "good", "box"))
	var mid := Ui.vbox(6, [head, _chain(R, R.stops.find(pid))])
	if pills.get_child_count():
		mid.add_child(pills)
	return Windows._lrow(MODE_IC.get(R.m, "road"), mid, Control.new())


## «2 зупинки», «5 зупинок»
static func _stops_n(n: int) -> String:
	var t := "зупинок"
	if n % 10 == 1 and n % 100 != 11:
		t = "зупинка"
	elif n % 10 in [2, 3, 4] and not (n % 100 in [12, 13, 14]):
		t = "зупинки"
	return "%d %s" % [n, t]


## the kinds of transport a run can be laid with: the road; trains, ships and planes with their licences
func _mode_ok(m: String) -> bool:
	if m == "road":
		return true
	if sim.CO.has("ind"):
		return int(sim.CO.tier) >= int(NetInd.LIC_M.get(m, 9))
	return sim.net_multi_ok()


## the run editor: the kind of transport, the stops in turn with their actions, a stop added from the list
func _editor(pid: int, redraw: Callable) -> Control:
	var E: Dictionary = s.ed
	var v := Ui.vbox(10)
	v.add_child(Windows._sect("Новий рейс" if int(E.id) < 0 else "Зміна рейсу"))
	var ms := []
	for m in ["road", "rail", "sea", "air"]:
		if _mode_ok(m) and sim.node_ok(m, sim.PL[E.stops[0]]):
			ms.append([m, MODE_N[m]])
	if ms.size() > 1:
		v.add_child(Ui.hbox(10, [Ui.lbl("Транспорт"), Ui.seg(ms, E.m, func(m):
			E.m = m
			var keep := [0]
			for i in range(1, E.stops.size()):
				if sim.node_ok(m, sim.PL[E.stops[i]]):
					keep.append(i)
			E.stops = keep.map(func(i): return E.stops[i])
			E.act = keep.map(func(i): return E.act[i])
			redraw.call())]))
	else:
		v.add_child(Ui.hbox(10, [Ui.lbl("Транспорт"), Ui.pill(MODE_N[E.m], "", MODE_IC[E.m]), Windows._note("Залізниця, море й авіа — з їхніми ліцензіями", Ui.MUTED, 12)]))
	var lst := Ui.vbox(6)
	for i in E.stops.size():
		lst.add_child(_stop_row(E, i, redraw))
	v.add_child(lst)
	var add := _add_opts(E, pid)
	var row := Ui.hbox(8)
	if add.size():
		var dd := Dropdown.make(add, null, func(p):
			E.stops.append(p)
			E.act.append("both")
			redraw.call())
		dd.placeholder = "Додати зупинку"
		dd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(dd)
	if E.stops.size() > 1 and int(E.stops.back()) != int(E.stops[0]) and sim.co_route(E.m, E.stops.back(), E.stops[0]) != null:
		row.add_child(Windows._btn("Повернутися в %s" % _pl(E.stops[0]), "sm", "undo", func():
			E.stops.append(E.stops[0])
			E.act.append("unload")
			redraw.call()))
	v.add_child(row)
	var why := NetRoutes.check(sim, E)
	if why != "":
		v.add_child(Windows._note(why, Ui.WARN))
	else:
		var km := 0.0
		for i in range(1, E.stops.size()):
			km += float(sim.co_route(E.m, E.stops[i - 1], E.stops[i]).len)
		v.add_child(Windows._note("Рейс готовий · %s · %s" % [NetRoutes.name(sim, E), Ui.km(km)], Ui.GOOD))
	v.add_child(Windows._right([Windows._btn("Скасувати", "sm", "", func():
		s.ed = null
		redraw.call()), Windows._btn("Зберегти рейс", "pri sm", "check", func():
		var res := NetRoutes.save(sim, E)
		w._do(res)
		if res.get("tone", "") != "warn":
			s.ed = null
		redraw.call(), why == "")]))
	return v


func _stop_row(E: Dictionary, i: int, redraw: Callable) -> PanelContainer:
	var p_: int = E.stops[i]
	var kind: String = sim.n_kind(p_)
	var tag := "термінал" if kind == "hub" else ("термінал партнера" if kind == "part" else "місто")
	var head := Ui.hbox(8, [Ui.num("%d" % (i + 1), 13, Ui.MUTED), w._place(p_, 13), Ui.label(tag, 12, Ui.ACCENT if kind != "" else Ui.MUTED)])
	if i:
		var r: Variant = sim.co_route(E.m, E.stops[i - 1], p_)
		if r != null:
			head.add_child(Ui.label("· " + Ui.km(r.len), 12, Ui.MUTED))
	head.add_child(Ui.spacer())
	var acts := ACT_O
	if i == 0:
		acts = ACT_O.filter(func(o): return o[0] != "pass")
	var sg := Ui.seg(acts, E.act[i], func(a):
		E.act[i] = a
		redraw.call())
	var btns := Ui.hbox(4)
	if i > 0:
		btns.add_child(Windows._btn("", "sm", "up", func():
			_swap(E, i, i - 1)
			redraw.call(), i > 1, "Вище"))
		btns.add_child(Windows._btn("", "sm", "down", func():
			_swap(E, i, i + 1)
			redraw.call(), i < E.stops.size() - 1, "Нижче"))
		btns.add_child(Windows._btn("", "sm", "close", func():
			E.stops.remove_at(i)
			E.act.remove_at(i)
			redraw.call(), true, "Прибрати зупинку"))
	else:
		btns.add_child(Ui.label("старт", 12, Ui.MUTED))
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.box(Ui.GLASS_LO, Ui.LINE, 1, Vector4(12, 8, 12, 8)))
	p.add_child(Ui.hbox(10, [head, sg, btns]))
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return p


static func _swap(E: Dictionary, a: int, b: int) -> void:
	var t: Variant = E.stops[a]
	E.stops[a] = E.stops[b]
	E.stops[b] = t
	t = E.act[a]
	E.act[a] = E.act[b]
	E.act[b] = t


## the towns a stop can be added at: own terminals, the towns where the company's cargo waits or goes, then the
## nearest towns to the last stop that this kind of transport reaches
func _add_opts(E: Dictionary, pid: int) -> Array:
	var last: int = E.stops.back()
	var L: Dictionary = sim.PL[last]
	var wait := {}
	var dest := {}
	for c in sim.CO.net.cs:
		if int(c.run) >= 0:
			continue
		if c.st == "wait":
			wait[int(c.at)] = float(wait.get(int(c.at), 0.0)) + float(c.k.tons)
		if int(c.at) == pid:
			dest[int(c.k.to)] = float(dest.get(int(c.k.to), 0.0)) + float(c.k.tons)
	var cand := []
	for P in sim.PL:
		var q: int = P.id
		if q == last or not sim.node_ok(E.m, P) or not sim.co_scope(P):
			continue
		var d := JS.hypot(P.x - L.x, P.z - L.z)
		var pr := 0
		var why := []
		if sim.n_kind(q) == "hub":
			pr = 3
			why.append("ваш термінал")
		if dest.has(q):
			pr = maxi(pr, 2)
			why.append("одержувач · %s т" % Ui.loc(dest[q]))
		if wait.has(q):
			pr = maxi(pr, 2)
			why.append("чекає %s т" % Ui.loc(wait[q]))
		cand.append([q, pr, d, why])
	cand.sort_custom(func(a, b): return a[1] > b[1] or (a[1] == b[1] and a[2] < b[2]))
	var out := []
	for x in cand.slice(0, 24):
		if sim.co_route(E.m, last, x[0]) == null:
			continue
		var nm: String = _pl(x[0])
		out.append([x[0], nm + (" · " + ", ".join(x[3]) if x[3].size() else ""), "building" if sim.n_kind(x[0]) == "hub" else "pin"])
	return out
