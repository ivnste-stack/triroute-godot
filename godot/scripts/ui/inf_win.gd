class_name InfWin
extends RefCounted
## «Інфраструктура»: the windows of the mode, in the style of the others — «Корпорація» (the player's
## company and the networks it will build), «Економіка світу» (every resource's balance, the generator's
## checks), «Підприємства» (by class and state), «Міста», «Держави» (the picked one's card) and «Новини».

const W = preload("res://scripts/ui/windows.gd")
static var picked := -1        # the state open in «Держави»
static var cls_pick := -1      # the class shown in «Підприємства» (-1: all)
static var st_pick := "bad"    # «Підприємства»: "" all, "bad" those that do not run in full
static var res_cls := -1       # «Економіка світу»: the class of resources shown
static var city_pick := -1     # the settlement open in its window («Місто»)
static var mu: Node = null     # the map's interface: the network tool, the enterprises' cards

var w: Windows
var sim: Sim
var I: Dictionary


func _init(w_: Windows) -> void:
	w = w_
	sim = w_.sim
	I = InfWorld.of(sim)


static func _usd(x: float) -> String:
	var a := absf(x)
	if a >= 1e9:
		return "$%s млрд" % Ui._f(x / 1e9, 1)
	if a >= 1e6:
		return "$%s млн" % Ui._f(x / 1e6, 1)
	return "$%s" % Ui.grp(roundi(x))


static func _pct(x: float) -> String:
	return "%d%%" % roundi(x * 100.0)


static func _q_col(q: float) -> Color:
	return Ui.GOOD if q >= .9 else (Ui.WARN if q >= .5 else Ui.BAD)


func _pw() -> PolWin:
	return PolWin.new(w)


func _counts() -> Dictionary:
	var n := {"ok": 0, "short": 0, "stop": 0, "off": 0}
	for e in I.ents:
		n[e.st] = int(n[e.st]) + 1
	return n


func _clickable(c: Control, cb: Callable) -> Control:
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	c.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		cb.call())
	return c


func _flag_name(cid: int, size := 13) -> Control:
	var s: Dictionary = sim.states[cid]
	var fl := Flags.rect(s, 22, 15)
	fl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return Ui.hbox(7, [fl, Ui.label(s.name, size, Ui.FG)])


# ====================================================================== «Корпорація»
func corp(body: VBoxContainer) -> void:
	var CO: Dictionary = sim.CO
	var hq: Dictionary = sim.PL[int(CO.hq)]
	body.add_child(Ui.hbox(12, [Ui.icon("org", 30, Ui.ACCENT), Ui.vbox(2, [W._b(CO.name, 17), Ui.label("Міжнародна інфраструктурна корпорація · штаб: %s, %s" % [hq.name, sim.states[int(hq.cid)].name], 13, Ui.FG2)])]))
	var n := _counts()
	body.add_child(_pw()._stats([
		_pw()._st("coins", "Каса", _usd(float(CO.cash)), "на розвиток мереж"),
		_pw()._st("factory", "Підприємства світу", Ui.grp(I.ents.size()), "працюють %s" % Ui.grp(int(n.ok))),
		_pw()._st("alert", "Потребують інфраструктури", Ui.grp(int(n.short) + int(n.stop) + int(n.off)), "дефіцит, зупинені й не підключені", "", "warn" if int(n.short) + int(n.stop) > 0 else ""),
		_pw()._st("users", "Населення світу", Ui.people(I.cities.reduce(func(a, c): return a + float(c.pop), 0.0)), "%d поселень" % I.cities.size())]))
	body.add_child(Ui.hint("Корпорація не володіє кожним заводом: вона будує й обслуговує мережі, що з'єднують підприємства, міста й держави, і заробляє на перевезенні, енергії, воді та зв'язку. Зараз світ живе власною економікою — вивчайте, де бракує ресурсів: там знадобляться ваші мережі.", "bulb"))
	body.add_child(W._sect("Мережі корпорації"))
	var rows := []
	for k in InfData.NET:
		var N: Array = InfData.NET[k]
		rows.append([Ui.hbox(8, [Ui.icon(N[4], 16, Ui.ACCENT), Ui.vbox(0, [Windows._b(N[0], 13), Ui.label(N[1], 11, Ui.MUTED)])]),
			Ui.label(N[2], 12, Ui.FG2), Ui.label(N[3], 12, Ui.FG2),
			Ui.label(", ".join(N[5].map(func(r): return InfData.rn(r).to_lower())), 12, Ui.FG2), Ui.label("Згодом", 12, Ui.MUTED)])
	body.add_child(W._table([["Мережа", 0, false], ["Пропускна здатність", 120, false], ["Масштаб", 150, false], ["Будується з", 210, false], ["", 70, true]], rows))
	body.add_child(W._sect("Звідки дохід"))
	var inc := [["truck", "Перевезення вантажів", "плата за тонно-кілометр від власника вантажу"], ["users", "Пасажири", "квитки на ваші лінії"],
		["warehouse", "Зберігання", "склади й логістичні хаби"], ["bolt", "Електроенергія", "тариф за МВт·год, переданий вашими ЛЕП"],
		["drop", "Вода", "тариф за м³ води з ваших водопроводів"], ["barrel", "Нафта й газ", "транспортування трубопроводами"],
		["antenna", "Зв'язок", "трафік ваших мереж"], ["recycle", "Відходи й каналізація", "прийом і очищення"],
		["building", "Будівельні контракти", "будівництво на замовлення держав і міст"]]
	var g := []
	for x in inc:
		g.append(Windows._blk(Ui.hbox(10, [Ui.icon(x[0], 18, Ui.ACCENT), Ui.vbox(2, [Windows._b(x[1], 13), Ui.label(x[2], 11, Ui.FG2)])])))
	body.add_child(W._grid(3, g))


# ====================================================================== «Економіка світу»
func econ(body: VBoxContainer) -> void:
	var out := 0.0
	var trade := 0.0
	for c in I.c:
		out += float(I.c[c].get("out_d", 0.0))
	for r in InfData.RES:
		if InfSim.tradeable(r):
			trade += float(InfSim.world_flow(I, r)[2]) * float(I.price[r])
	var n := _counts()
	body.add_child(_pw()._stats([
		_pw()._st("chart", "Світовий випуск", _usd(out), "на добу"),
		_pw()._st("globe", "Міжнародна торгівля", _usd(trade), "на добу між державами"),
		_pw()._st("factory", "Працюють на повну", "%s з %s" % [Ui.grp(int(n.ok)), Ui.grp(I.ents.size())], "підприємств"),
		_pw()._st("alert", "Зупинено", Ui.grp(int(n.stop) + int(n.off)), "дефіцит: %s" % Ui.grp(int(n.short)), "", "bad" if int(n.stop) + int(n.off) > 0 else "")]))
	# the classes to pick
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 6)
	fl.add_theme_constant_override("v_separation", 6)
	fl.add_child(Windows._btn("Усі ресурси", "pri sm" if res_cls < 0 else "sm", "box", func():
		res_cls = -1
		w._do({})))
	for i in InfData.CLS.size():
		var ci: int = i
		if not InfData.RES.values().any(func(x): return int(x[1]) == ci):
			continue
		fl.add_child(Windows._btn(InfData.CLS[i][0], "pri sm" if res_cls == i else "sm", InfData.CLS[i][2], func():
			res_cls = ci
			w._do({})))
	body.add_child(fl)
	body.add_child(W._sect("Баланс ресурсів · на добу"))
	var rows := []
	for r in InfData.RES:
		var R: Array = InfData.RES[r]
		if res_cls >= 0 and int(R[1]) != res_cls:
			continue
		var f := InfSim.world_flow(I, r)
		var st := 0.0
		for c in I.m:
			st += float(I.m[c].get(r, 0.0))
		var bal: float = float(f[0]) - float(f[1])
		var days := "—" if InfSim.is_flow(r) else ("%s дн" % Ui.grp(roundi(st / maxf(1.0, float(f[1])))))
		var pr: float = float(I.price.get(r, R[3]))
		var ch: float = pr / maxf(.01, float(R[3])) - 1.0
		rows.append([Ui.hbox(8, [Ui.icon(InfData.CLS[int(R[1])][2], 15, Color(InfData.CLS[int(R[1])][3])), Ui.label(R[0], 13, Ui.FG)]),
			Ui.num("%s %s" % [InfData.num(float(f[0])), R[2]], 13), Ui.num("%s %s" % [InfData.num(float(f[1])), R[2]], 13),
			Ui.num(("+" if bal >= 0 else "−") + InfData.num(absf(bal)), 13, Ui.GOOD if bal >= 0 else Ui.BAD), Ui.num(days, 13, Ui.FG2),
			Ui.num("—" if float(R[3]) <= 0 else ("$%s %s" % [InfData.num(pr), ("▲" if ch > .02 else ("▼" if ch < -.02 else ""))]), 13, Ui.BAD if ch > .02 else (Ui.GOOD if ch < -.02 else Ui.FG2))])
	body.add_child(W._table([["Ресурс", 0, false], ["Виробляється", 120, true], ["Споживається", 120, true], ["Баланс", 100, true], ["Запаси", 80, true], ["Ціна", 110, true]], rows))
	body.add_child(W._sect("Перевірки генератора світу"))
	var crow := []
	for x in InfWorld.check(sim):
		crow.append([Ui.hbox(8, [Ui.icon("check" if x[1] else "alert", 15, Ui.GOOD if x[1] else Ui.WARN), Ui.label(x[0], 13, Ui.FG)]), Ui.label(x[2], 12, Ui.FG2)])
	body.add_child(W._table([["Перевірка", 220, false], ["Результат", 0, false]], crow))


# ====================================================================== «Підприємства»
func ents(body: VBoxContainer) -> void:
	var n := {}
	for e in I.ents:
		n[int(e.c)] = int(n.get(int(e.c), 0)) + 1
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 6)
	fl.add_theme_constant_override("v_separation", 6)
	fl.add_child(Windows._btn("Усі · %d" % I.ents.size(), "pri sm" if cls_pick < 0 else "sm", "factory", func():
		cls_pick = -1
		w._do({})))
	for i in InfData.CLS.size():
		if not n.has(i):
			continue
		var ci: int = i
		var b := Windows._btn("%s · %d" % [InfData.CLS[i][0], n[i]], "pri sm" if cls_pick == i else "sm", InfData.CLS[i][2], func():
			cls_pick = ci
			w._do({}), true, Windows._tip(InfData.CLS[i][0], InfData.CLS[i][1]))
		fl.add_child(b)
	body.add_child(fl)
	var sf := Ui.hbox(6)
	for x in [["bad", "Потребують уваги"], ["", "Усі стани"]]:
		var k: String = x[0]
		sf.add_child(Windows._btn(x[1], "pri sm" if st_pick == k else "sm", "alert" if k == "bad" else "factory", func():
			st_pick = k
			w._do({})))
	body.add_child(sf)
	var list: Array = I.ents.filter(func(e): return (cls_pick < 0 or int(e.c) == cls_pick) and (st_pick == "" or e.st != "ok"))
	list.sort_custom(func(a, b): return float(a.f) < float(b.f) if st_pick == "bad" else (str(a.k) < str(b.k)))
	var rows := []
	for e in list.slice(0, 120):
		var F: Dictionary = InfData.FAC[e.k]
		var cls: Array = InfData.CLS[int(e.c)]
		var eid: int = int(e.id)
		var nm := _clickable(Ui.hbox(8, [Ui.icon(cls[2], 16, Color(cls[3])), Ui.vbox(0, [Windows._b(F.n, 13), Ui.label(I.cities[int(e.city)].name, 11, Ui.MUTED)])]), func(): w._do({"inf_ent": eid}))
		var r0: String = F.out.keys()[0]
		rows.append([nm, _flag_name(int(e.cid), 12), Ui.num("%s %s" % [InfData.num(float(F.out[r0]) * float(e.cap) * float(e.f)), InfData.unit(r0)], 13),
			Ui.num(_pct(float(e.f)), 13, _q_col(float(e.f))), Ui.label("● " + InfData.STATE[e.st][0], 12, Color(InfData.STATE[e.st][1])), Ui.label(InfSim.why(e), 12, Ui.FG2)])
	body.add_child(W._sect("Підприємства · %s" % Ui.grp(list.size())))
	body.add_child(W._table([["Підприємство", 0, false], ["Держава", 130, false], ["Випуск на добу", 120, true], ["Завант.", 60, true], ["Стан", 110, false], ["Що заважає", 200, false]], rows,
		"Усі підприємства цього класу працюють на повну."))
	if list.size() > 120:
		body.add_child(Ui.label("Показано 120 з %s: оберіть клас, щоб звузити список." % Ui.grp(list.size()), 12, Ui.MUTED))


# ====================================================================== «Міста»
func cities(body: VBoxContainer) -> void:
	var list: Array = I.cities.duplicate()
	list.sort_custom(func(a, b): return float(a.pop) > float(b.pop))
	body.add_child(Ui.hint("Міста й села світу, найбільші першими. Базові потреби — вода, їжа, енергія: їхній довгий дефіцит змушує людей виїжджати. Клік — картка міста.", "home"))
	var rows := []
	for ct in list.slice(0, 150):
		var id: int = int(ct.id)
		var nm := _clickable(Ui.vbox(0, [Windows._b(ct.name, 13), Ui.label(InfData.LVL[int(ct.lvl)][0], 11, Ui.MUTED)]), func(): w._do({"inf_city": id}))
		var cells := [nm, _flag_name(int(ct.cid), 12), Ui.num(Ui.people(float(ct.pop)), 13)]
		for g in ["base", "energy", "life", "tech"]:
			var q: float = float(ct.sat.get(g, 1.0))
			cells.append(Ui.num("—" if not ct.sat.has(g) else _pct(q), 13, _q_col(q) if ct.sat.has(g) else Ui.MUTED))
		var gr: float = float(ct.get("grow", 0.0)) * 12.0
		cells.append(Ui.num("%s%.1f%%" % ["+" if gr >= 0 else "−", absf(gr) * 100.0], 13, Ui.GOOD if gr > 0 else (Ui.BAD if gr < 0 else Ui.FG2)))
		rows.append(cells)
	body.add_child(W._sect("Поселення · %d" % list.size()))
	body.add_child(W._table([["Місто", 0, false], ["Держава", 130, false], ["Населення", 90, true], ["Базові", 64, true], ["Енергія", 64, true], ["Товари", 64, true],
		["Технології", 80, true], ["За рік", 70, true]], rows))


# ====================================================================== «Місто»: a settlement's window
func city(body: VBoxContainer) -> void:
	var id := city_pick
	if id < 0 or id >= I.cities.size():
		body.add_child(Ui.label("Оберіть місто на мапі.", 13, Ui.FG2))
		return
	var ct: Dictionary = I.cities[id]
	var L: Array = InfData.LVL[int(ct.lvl)]
	var head := Ui.hbox(12, [Ui.icon(L[2], 30, Ui.ACCENT), Ui.vbox(2, [W._b(ct.name, 17), Ui.hbox(8, [_flag_name(int(ct.cid), 13), Ui.label("· " + L[0], 13, Ui.FG2)])])])
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	head.add_child(InfCard._state_pill(ct.get("st", "ok")))
	if mu != null:
		var n := InfRoads.city_node(sim, ct)
		head.add_child(Windows._btn("Прокласти мережу з міста", "pri sm", "road", func():
			w._do({"close_win": true})
			mu.road_start(n)))
	body.add_child(head)
	var mine: Array = I.ents.filter(func(e): return int(e.city) == id)
	var inside: Array = mine.filter(func(e): return e.get("in", false))
	var near: Array = mine.filter(func(e): return not e.get("in", false))
	var g: float = float(ct.get("grow", 0.0)) * 12.0
	body.add_child(_pw()._stats([
		_pw()._st("users", "Населення", Ui.people(float(ct.pop)), L[0].to_lower()),
		_pw()._st("chart", "Зміна за рік", "%s%.1f%%" % ["+" if g >= 0 else "−", absf(g) * 100.0], "росте, коли забезпечене всім базовим", "", "good" if g > 0 else ("bad" if g < 0 else "")),
		_pw()._st("heart", "Здоров'я", _pct(float(ct.health)), "забруднення %s" % _pct(float(ct.pol)), "", "" if float(ct.health) >= .85 else "warn"),
		_pw()._st("factory", "Підприємства", "%d" % mine.size(), "у місті %d · поруч %d" % [inside.size(), near.size()])]))
	var nxt: int = int(ct.lvl) + 1
	if nxt < InfData.LVL.size():
		body.add_child(Ui.hint("Рівень «%s» — від %s жителів. Без ваших мереж старі мережі й торгівля дають місту близько %d%% потреб; ваші дороги, ЛЕП, водогони й трубопроводи підіймають забезпеченість до повної." % [InfData.LVL[nxt][0], Ui.people(float(InfData.LVL[nxt][1])), roundi(InfSim.BASE * 100)], "bulb"))
	# the provision and the needs side by side
	var prov := Ui.vbox(2)
	prov.add_child(W._sect("Забезпечення"))
	for gk in InfData.SHORT_N:
		if ct.sat.has(gk):
			var q: float = float(ct.sat[gk])
			prov.add_child(InfCard._row(InfCard._grp_ic(gk), InfData.SHORT_N[gk], q, _pct(q), InfData.SHORT[gk]))
	var needs := Ui.vbox(2)
	needs.add_child(W._sect("Потреби на добу"))
	var nd: Dictionary = ct.get("nd", InfWorld.city_need(sim, ct))
	var got: Dictionary = ct.get("got", {})
	for r in nd:
		var opt: bool = int(ct.lvl) < int(InfData.NEED[r][1])
		var q: float = float(got.get(r, 1.0))
		needs.add_child(InfCard._row(InfData.CLS[InfData.RES[r][1]][2], InfData.rn(r) + (" (для розвитку)" if opt else ""), q,
			"%s %s" % [InfData.num(float(nd[r])), InfData.unit(r)], "%s: отримує %s потреби" % [InfData.rn(r), _pct(q)], _q_col(q) if not opt else Ui.FG2))
	prov.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	needs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(Ui.hbox(24, [prov, needs]))
	# its specialists: who lives here and how many work for them there are in its passenger group
	var SD: Array = I.get("wk_sd", [{}, {}])
	var kq := InfSim.kp(I, ct)
	var lrows := []
	for cl in InfData.CLS.size():
		var have: float = float(ct.get("lab", {}).get(cl, 0.0))
		var sup: float = float(SD[0].get(kq, {}).get(cl, 0.0))
		var dem: float = float(SD[1].get(kq, {}).get(cl, 0.0))
		if have < 1.0 and dem < 1.0:
			continue
		var q: float = clampf(sup / maxf(1.0, dem), 0.0, 1.0) if dem >= 1.0 else 1.0
		var C: Array = InfData.CLS[cl]
		lrows.append([Ui.hbox(8, [Ui.icon(C[2], 16, Color(C[3])), Ui.label(C[0], 13, Ui.FG)]), Ui.num(Ui.grp(roundi(have)), 13),
			Ui.num(Ui.grp(roundi(dem)), 13, Ui.FG2), Ui.num(_pct(q) if dem >= 1.0 else "—", 13, _q_col(q) if dem >= 1.0 else Ui.MUTED),
			Ui.label("безробітні переїдуть туди, де є робота" if sup > dem * 1.05 + 1.0 else ("бракує — приїдуть з інших міст" if dem > sup + 1.0 else ""), 12, Ui.FG2)])
	if lrows.size():
		body.add_child(W._sect("Фахівці"))
		body.add_child(Ui.hint("Фахівці живуть у містах і працюють там, куди можуть доїхати: у своєму місті або в містах і на підприємствах, з'єднаних вашим пасажирським маршрутом. Щомісяця частина безробітних переїжджає туди, де їм бракує рук, — спершу у своїй державі, потім з інших.", "users"))
		body.add_child(W._table([["Галузь", 0, false], ["Живуть тут", 100, true], ["Робочих місць", 110, true], ["Зайнятість", 90, true], ["", 250, false]], lrows))
	# its enterprises: inside the town (not on the map) and around it
	for part in [["Підприємства в місті · %d", inside], ["Підприємства поруч · %d", near]]:
		var list: Array = part[1]
		if list.is_empty():
			continue
		body.add_child(W._sect(part[0] % list.size()))
		var rows := []
		for e in list:
			var F: Dictionary = InfData.FAC[e.k]
			var cls: Array = InfData.CLS[int(e.c)]
			var eid: int = int(e.id)
			var nm := _clickable(Ui.hbox(8, [Ui.icon(cls[2], 16, Color(cls[3])), Ui.vbox(0, [Windows._b(F.n, 13), Ui.label(cls[0], 11, Ui.MUTED)])]), func(): w._do({"inf_ent": eid}))
			rows.append([nm, Ui.num(_pct(float(e.f)), 13, _q_col(float(e.f))), Ui.label(InfData.STATE[e.st][0], 12, Color(InfData.STATE[e.st][1])), Ui.label(InfSim.why(e), 12, Ui.FG2)])
		body.add_child(W._table([["Підприємство", 0, false], ["Завантаження", 100, true], ["Стан", 110, false], ["Чому", 250, false]], rows))


# ====================================================================== «Держави»
func states(body: VBoxContainer) -> void:
	var ids := range(sim.states.size())
	ids = ids.filter(func(c): return I.cities.any(func(ct): return int(ct.cid) == c))
	var pop := {}
	for ct in I.cities:
		pop[int(ct.cid)] = float(pop.get(int(ct.cid), 0.0)) + float(ct.pop)
	ids.sort_custom(func(a, b): return float(I.c[a].get("out_d", 0.0)) > float(I.c[b].get("out_d", 0.0)))
	if picked >= 0 and picked < sim.states.size():
		_state_card(body, picked)
	body.add_child(W._sect("Держави · %d" % ids.size()))
	var rows := []
	for c in ids:
		var cc: int = c
		var S := Polity.of(sim, c)
		var nm := _clickable(Ui.vbox(0, [_flag_name(c), Ui.label(Polity.SPEC[S.spec][0], 11, Ui.MUTED)]), func():
			picked = -1 if picked == cc else cc
			w._do({}))
		var cells := [nm, Ui.num(Ui.people(float(pop.get(c, 0.0))), 13), Ui.num(_usd(float(I.c[c].get("out_d", 0.0))), 13)]
		for r in ["power", "water_p", "heat"]:
			var q := InfSim.ratio(I, c, r)
			cells.append(Ui.num(_pct(q), 13, _q_col(q)))
		cells.append(Ui.num("%d%%" % roundi(float(I.c[c].tariff) * 100.0), 13, Ui.FG2))
		rows.append(cells)
	body.add_child(W._table([["Держава", 0, false], ["Населення", 90, true], ["Випуск на добу", 120, true], ["Енергія", 64, true], ["Вода", 64, true], ["Тепло", 64, true], ["Мито", 56, true]], rows))


func _state_card(body: VBoxContainer, cid: int) -> void:
	var s: Dictionary = sim.states[cid]
	var S := Polity.of(sim, cid)
	var cb := Ui.vbox(10)
	cb.add_child(_pw()._head(cid))
	var made := []
	var bought := []
	for r in InfData.RES:
		if not InfSim.tradeable(r):
			continue
		var f := InfSim.flow(I, cid, r)
		if float(f[2]) * float(I.price[r]) > 2e5:
			made.append([r, float(f[2]) * float(I.price[r])])
		if float(f[3]) * float(I.price[r]) > 2e5:
			bought.append([r, float(f[3]) * float(I.price[r])])
	made.sort_custom(func(a, b): return a[1] > b[1])
	bought.sort_custom(func(a, b): return a[1] > b[1])
	var nents: Array = I.ents.filter(func(e): return int(e.cid) == cid)
	var bad: int = nents.filter(func(e): return e.st != "ok").size()
	cb.add_child(_pw()._stats([
		_pw()._st("factory", "Підприємства", Ui.grp(nents.size()), "з них потребують уваги: %d" % bad, "", "warn" if bad > 0 else ""),
		_pw()._st("chart", "Випуск", _usd(float(I.c[cid].get("out_d", 0.0))), "на добу"),
		_pw()._st("globe", "Експорт", _usd(made.reduce(func(a, x): return a + float(x[1]), 0.0)), "на добу"),
		_pw()._st("box", "Імпорт", _usd(bought.reduce(func(a, x): return a + float(x[1]), 0.0)), "мито %d%%" % roundi(float(I.c[cid].tariff) * 100.0))]))
	var sh := InfSim.shortages(sim, cid)
	var srows := []
	for x in sh.slice(0, 8):
		srows.append([InfData.CLS[InfData.RES[x[0]][1]][2], InfData.rn(x[0]), _pct(float(x[1])), _q_col(float(x[1])), "", float(x[1])])
	var left := _pw()._list("Дефіцити", "alert", srows) if srows.size() else Windows._blk(Ui.label("Держава забезпечена всім, що потрібно її містам.", 13, Ui.GOOD))
	var erows := []
	for x in made.slice(0, 4):
		erows.append([InfData.CLS[InfData.RES[x[0]][1]][2], "Експорт: " + InfData.rn(x[0]).to_lower(), _usd(float(x[1])), Ui.GOOD])
	for x in bought.slice(0, 4):
		erows.append([InfData.CLS[InfData.RES[x[0]][1]][2], "Імпорт: " + InfData.rn(x[0]).to_lower(), _usd(float(x[1])), Ui.FG2])
	var right := _pw()._list("Торгівля · на добу", "globe", erows) if erows.size() else Windows._blk(Ui.label("Держава майже не торгує.", 13, Ui.FG2))
	cb.add_child(W._grid(2, [left, right]))
	body.add_child(Windows._blk(cb, Ui.LINE_HI))


# ====================================================================== «Новини»
func news(body: VBoxContainer) -> void:
	var items: Array = I.get("news", [])
	if items.is_empty():
		body.add_child(Ui.label("Новин поки немає: світ живе, і новини з'являтимуться щомісяця.", 13, Ui.FG2))
		return
	var last := ""
	for x in items.slice(0, 80):
		if x.date != last:
			body.add_child(Windows._sect(x.date))
			last = x.date
		var col := Ui.BAD if x.k == "bad" else (Ui.GOOD if x.k == "up" else (Ui.WARN if x.k == "down" else Ui.ACCENT))
		var t := Ui.label(x.t, 14, Ui.FG)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ic := Ui.icon({"bad": "alert", "up": "chart", "down": "users"}.get(x.k, "news"), 18, col)
		ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var v := Ui.vbox(2, [t])
		if int(x.c) >= 0:
			v.add_child(Ui.label(sim.states[int(x.c)].name, 12, Ui.FG2))
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(Windows._blk(Ui.hbox(12, [ic, v])))
