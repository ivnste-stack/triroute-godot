class_name InfCard
extends RefCounted
## «Інфраструктура»: the cards on the right of the map — an enterprise (what it makes, its six needs and
## what holds it back, its stores) and a settlement (its level, people, how its needs are met and what the
## shortages do to it).

const W = preload("res://scripts/ui/windows.gd")


static func _pct(x: float) -> String:
	return "%d%%" % roundi(clampf(x, 0.0, 9.99) * 100.0)


static func _q_col(q: float) -> Color:
	return Ui.GOOD if q >= .9 else (Ui.WARN if q >= .5 else Ui.BAD)


## a row: icon, name, a meter, the value
static func _row(ic: String, name: String, q: float, val: String, tip: String = "", col: Variant = null) -> Control:
	var c: Color = col if col != null else _q_col(q)
	var nm := Ui.label(name, 13, Ui.FG2)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS   # a long name gives way: the card keeps its width
	nm.clip_text = true
	var m := W._meter(clampf(q, 0.0, 1.0), c, 70)
	m.size_flags_horizontal = Control.SIZE_SHRINK_END
	var v := Ui.num(val, 13, c)
	v.custom_minimum_size.x = 104   # one column for every value: the meters stand in one line, the values centred in it
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.clip_text = true
	var row := Ui.margin(Ui.hbox(9, [Ui.icon(ic, 15, Ui.MUTED), nm, m, v]), 0, 5, 0, 5)
	if tip != "":
		row.tooltip_text = tip
		row.mouse_filter = Control.MOUSE_FILTER_PASS
	return row


static func _state_pill(st: String) -> Control:
	var col := Color(InfData.STATE[st][1])
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.box(Color(col, .12), Color(col, .6), 1, Vector4(9, 4, 9, 4)))
	var d := Ui.hbox(6, [Ui.label("●", 11, col), Ui.label(InfData.STATE[st][0], 12, col, Ui.font("body", 600))])
	p.add_child(d)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return p


## a text in the state's box (the reason an enterprise stands or is short): wraps in a narrow column
static func _pill(t: String, col: Color) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.box(Color(col, .1), Color(col, .45), 1, Vector4(9, 4, 9, 4)))
	var l := Ui.label(t, 12, col)
	if t.length() > 30:   # a long one wraps
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 190
	p.add_child(l)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return p


static func _chip(ic: String, t: String, v: String, col: Color = Ui.FG) -> Control:
	var l := Ui.lbl(t)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true   # three in a row in a narrow card: a long caption gives way
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var c := Ui.vbox(2, [Ui.hbox(5, [Ui.icon(ic, 12, Ui.MUTED), l]), Ui.num(v, 15, col)])
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.custom_minimum_size.x = 60
	return c


static func _chips(items: Array) -> Control:
	var sp := PanelContainer.new()
	sp.add_theme_stylebox_override("panel", Ui.box(Ui.GLASS_LO, Ui.LINE, 1, Vector4(12, 9, 12, 9)))
	sp.add_child(Ui.hbox(10, items))
	return sp


static func _wrap(t: String, size: int = 12, col: Color = Ui.FG2) -> Label:
	var l := Ui.label(t, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 200
	return l


# ====================================================================== a line
## a line of the player's (a stretch between towns, enterprises and forks): its class, what it carries and for
## whom, its load, what it earns and costs; raising its class, taking it down
static func line(mu: Node, sim: Variant, kind: String, ek: String) -> bool:
	var I := InfWorld.of(sim)
	var si := InfFlow.seg_of(sim, I, kind, ek)
	if si < 0:
		return false
	var sg: Dictionary = InfFlow.segs(sim, I, kind)[si]
	var inf := InfFlow.seg_info(sim, I, kind, sg)
	var K: Array = InfRoads.KINDS[kind]
	var cl: int = int(inf.cls)
	mu._pol_head(inf.name, "%s · %s · %d км" % [K[0], InfFlow.CLS_N[kind][cl], roundi(float(inf.km))], K[4], Color(K[3]))
	var B: VBoxContainer = mu._insp_body
	var ld: float = float(inf.load)
	var lc: Color = Ui.BAD if ld > 1.0 else (Ui.WARN if ld > .8 else Ui.GOOD)
	var lt := "Перевантажена: попит %d%% пропускної здатності — частина не доходить" % roundi(ld * 100) if ld > 1.0 else ("Майже повна: %d%%" % roundi(ld * 100) if ld > .8 else ("Завантажена на %d%%" % roundi(ld * 100) if ld > .01 else "Нічого не везе"))
	B.add_child(_pill(lt, lc))
	var u: String = InfFlow.UNIT[kind]
	B.add_child(_chips([_chip("chart", "Везе/добу", "%s %s" % [InfData.num(float(inf.carried)), u]),
		_chip("scale", "Може", "%s %s" % [InfData.num(float(inf.cap)), u]),
		_chip("coins", "Дохід/добу", Ui.usd(float(inf.rev)), Ui.GOOD if float(inf.rev) > float(inf.upk) else Ui.FG)]))
	B.add_child(_row("gear", "Утримання", 0.0, "%s/добу" % Ui.usd(float(inf.upk)), "%d%% вартості лінії на рік" % roundi(InfSim.UPKEEP * 100), Ui.FG2))
	var pr: float = float(inf.rev) - float(inf.upk)
	B.add_child(_row("chart", "Прибуток", 0.0, "%s/добу" % Ui.usd(pr), "", Ui.GOOD if pr > 0 else Ui.BAD))
	if cl < 2:   # the next class: its capacity and what raising the whole line costs
		B.add_child(W._sect("Підвищити клас"))
		for c in range(cl + 1, 3):
			var cc: int = c
			var cost := InfRoads.raise_cost(sim, kind, sg.e, c)
			var b := W._btn("%s · до %s %s/добу · %s" % [InfFlow.CLS_N[kind][c], InfData.num(float(InfFlow.CAP[kind][c])), u, Ui.usd(cost)], "pri sm" if c == cl + 1 and ld > .8 else "sm", "up",
				func():
					mu.acted.emit(InfRoads.act_raise(sim, kind, sg.e, cc))
					mu._build_pol.call_deferred(), cost <= float(sim.CO.cash))
			b.tooltip_text = "Платите різницю між класами по всій довжині лінії" if cost <= float(sim.CO.cash) else "Бракує грошей"
			B.add_child(b)
	var fl := InfFlow.seg_flows(sim, I, kind, sg)
	B.add_child(W._sect("Що везе"))
	if fl.is_empty():
		B.add_child(_wrap("Поки нічого: на одному кінці має бути той, хто виробляє, на другому — той, кому це потрібно (місто чи підприємство).", 12, Ui.MUTED))
	for f in fl.slice(0, 8):
		var r: String = f[0]
		var nm := "Працівники" if r == "people" else InfData.rn(r)
		var ic: String = "users" if r == "people" else InfData.CLS[InfData.RES[r][1]][2]
		var l := Ui.label("%s → %s" % [f[1] if f[1] != "" else "?", f[2] if f[2] != "" else "?"], 11, Ui.MUTED)
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var nl := Ui.label(nm, 13, Ui.FG2)
		nl.clip_text = true
		nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var col := Ui.vbox(0, [nl, l])
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := Ui.num("%s %s" % [InfData.num(float(f[3])), u if r != "people" else "люд."], 13, Ui.FG)
		B.add_child(Ui.margin(Ui.hbox(9, [Ui.icon(ic, 15, Ui.MUTED), col, v]), 0, 3, 0, 3))
	B.add_child(Ui.hint("Платять ті, кому лінія довезла: за кожну одиницю й кожен кілометр. Перевантажена лінія везе лише частину — підвищте клас або прокладіть другу лінію в обхід.", "bulb"))
	return true


# ====================================================================== a deposit («Країна» from scratch)
static func dep(mu: Node, sim: Variant, id: int) -> bool:
	var I := InfWorld.of(sim)
	if id < 0 or id >= I.deps.size():
		return false
	var d: Dictionary = I.deps[id]
	var r: String = String(d.r)
	var c0 := InfGov.me(sim)
	mu._pol_head("Родовище: %s" % InfZone.name_of(r).to_lower(), "%s · %s" % [InfGov.nm(sim, int(d.cid)), InfReg.name_of(sim, InfReg.at(sim, float(d.x), float(d.z)))], String(InfData.DEP[r][1]), InfLayer.ICON)
	mu.map.infl.sel = {"kind": "dep", "id": id}
	var B: VBoxContainer = mu._insp_body
	var tw := InfEnt.dep_town(sim, d)
	var rich: float = float(d.rich)
	B.add_child(_chips([_chip(String(InfData.DEP[r][1]), "Багатство", "%d%%" % roundi(rich * 100), Ui.GOOD if rich >= 1.0 else (Ui.FG if rich >= .6 else Ui.WARN)),
		_chip("home", "Місто", I.cities[int(tw[0])].name if int(tw[0]) >= 0 else "—"),
		_chip("road", "Відстань", "%d км" % roundi(float(tw[1])) if int(tw[0]) >= 0 else "далеко")]))
	if int(d.cid) != c0:
		B.add_child(_wrap("Родовище іншої держави: розробляти його може лише вона.", 12, Ui.MUTED))
		return true
	B.add_child(W._sect("Що тут можна збудувати"))
	for k in InfEnt.types_dep(r):
		var F: Dictionary = InfData.FAC[k]
		var kk: String = k
		var err := InfEnt.err_dep(sim, c0, d, k)
		var r0: String = F.out.keys()[0]
		var made := float(F.out[r0]) * InfEnt.cap_of(k, 1) * clampf(rich, .3, 2.0)
		var nm := Ui.vbox(0, [Ui.label(F.n, 13, Ui.FG if err == "" else Ui.MUTED), Ui.label("%s %s/добу · %s · %d дн." % [InfData.num(made), InfData.unit(r0), Ui.usd(InfEnt.price(sim, k)), roundi(InfEnt.dur(sim, k))], 11, Ui.MUTED)])
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var act: Control
		if err == "":
			act = W._btn("Будувати", "pri sm", "crane", func():
				mu.acted.emit(InfEnt.order(sim, c0, kk, -1, id))
				mu._build_pol())
		else:
			act = _wrap(err, 11, Ui.MUTED)
			act.custom_minimum_size.x = 110
		B.add_child(Ui.margin(Ui.hbox(9, [Ui.icon(InfData.CLS[int(F.c)][2], 16, Color(InfData.CLS[int(F.c)][3])), nm, act]), 0, 4, 0, 4))
	B.add_child(Ui.hint("Підприємство на родовищі працює від найближчого міста: його люди їздять сюди, його ринок забирає видобуте. Що багатше родовище, то більше воно дає. Окремої лінії до міста не потрібно, але дорога до сусідніх міст розширить ринок.", "bulb"))
	return true


# ====================================================================== an enterprise
static func ent(mu: Node, sim: Variant, id: int) -> bool:
	var I := InfWorld.of(sim)
	var e: Dictionary = InfLayer.ent(I, id)
	if e.is_empty():
		return false
	var F: Dictionary = InfData.FAC[e.k]
	var cls: Array = InfData.CLS[int(e.c)]
	var ct: Dictionary = I.cities[int(e.city)]
	var where: String = ("у місті %s" if e.get("in", false) else "за містом %s") % ct.name
	if e.get("at", false):
		where = "на родовищі, працює від міста %s" % ct.name
	mu._pol_head(F.n, "%s · %s, %s" % [cls[0], where, sim.states[int(e.cid)].name], cls[2], InfLayer.ICON)
	var B: VBoxContainer = mu._insp_body
	var why := InfSim.why(e)
	var wl := _wrap(why) if why != "" else Control.new()
	wl.custom_minimum_size.x = 0
	wl.size_flags_horizontal = Control.SIZE_EXPAND_FILL   # the reason wraps by the state: the card keeps its width
	B.add_child(Ui.hbox(8, [_state_pill(e.st), wl]))
	if InfEnt.on(I):   # «Країна» from scratch: its level, and one up for the points of experience
		var l: int = int(e.get("lvl", 1))
		var u := InfEnt.up_of(e)
		var row := Ui.hbox(8, [Ui.icon("star", 15, Ui.WARN), Ui.label("Рівень %d з %d" % [l, InfEnt.MAX_LVL], 13, Ui.FG)])
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(sp)
		if u.size() and int(e.cid) == InfGov.me(sim):
			var eid: int = int(e.id)
			var c: int = int(e.cid)
			row.add_child(W._btn("Покращити · %d ★" % int(u[2]), "pri sm", "up", func():
				mu.acted.emit(InfEnt.order_up(sim, c, eid))
				mu._build_pol(), InfEnt.xp(sim, c) >= float(u[2]),
				"Рівень %d: потужність ×%.1f, обладнання краще. %d очок досвіду (є %d) і %s, %d дн." % [l + 1, float(InfEnt.LVL_CAP[l + 1]) / float(InfEnt.LVL_CAP[l]),
				int(u[2]), int(InfEnt.xp(sim, c)), Ui.usd(float(u[0]) * InfEnt.price_k(sim)), roundi(float(u[1]) * InfEnt.days_k(sim))]))
		B.add_child(row)
	if not e.get("in", false):   # the networks it needs, joined or not
		B.add_child(W._sect("Мережі"))
		var first := ""
		for q in InfRoads.needs(e):
			var K: Array = InfRoads.KINDS[q[0]]
			var ok: bool = q[2]
			if not ok and first == "":
				first = q[0]
			var nm := Ui.label("%s · %s" % [K[1], q[1]], 13, Ui.FG2)
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nm.clip_text = true   # a long one gives way to what the network gives: the card keeps its width
			nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			nm.tooltip_text = nm.text
			nm.mouse_filter = Control.MOUSE_FILTER_PASS
			var th: float = InfFlow.thr(I, q[0], InfSim.EN_ + int(e.id))
			var tail := ("з'єднано" if th >= .98 else "лінія перевантажена: %d%%" % roundi(th * 100)) if ok else ("власний генератор: 50%" if q[0] == "power" else ("власна свердловина: 50%" if q[0] == "water" else ("лише місцеві: %d%%" % roundi(float(e.get("wkl", .5)) * 100) if q[0] == "pass" else "немає")))
			B.add_child(Ui.margin(Ui.hbox(9, [Ui.icon(K[4], 15, Color(K[3])), nm, Ui.label(tail, 12, Ui.GOOD if ok else (Ui.WARN if q[0] in ["power", "water", "pass"] else Ui.BAD))]), 0, 3, 0, 3))
		B.add_child(_road_btn(mu, sim, InfRoads.ent_node(sim, e), "Прокласти мережу звідси", first))
		if float(e.get("toll", 0.0)) > 0:
			B.add_child(_wrap("Платить за перевезення вашими лініями: %s на добу." % Ui.usd(float(e.toll)), 12, Ui.GOOD))
	var lim: String = str(e.get("lim", ""))
	var lack: String = lim.trim_prefix("raw:") if lim.begins_with("raw:") else {"pw": "power", "wt": "water_t"}.get(lim, "")
	if lack != "" and InfData.RES.has(lack):
		B.add_child(W._sect("Звідки взяти: %s" % InfData.rn(lack).to_lower()))
		_sources(mu, I, B, e, lack)
	_ctrs(mu, I, InfCtr.about(I, "ent", int(e.id)))
	if F.has("d"):
		B.add_child(_wrap(F.d))
	# what it makes: the main output a day now and at full capacity
	var r0: String = F.out.keys()[0]
	var u: String = InfData.unit(r0)
	var now: float = float(F.out[r0]) * float(e.cap) * float(e.f)
	B.add_child(_chips([_chip(InfData.CLS[InfData.RES[r0][1]][2], InfData.rn(r0), "%s %s" % [InfData.num(now), u]),
		_chip("factory", "Потужність", "%s %s" % [InfData.num(float(F.out[r0]) * float(e.cap)), u]),
		_chip("chart", "Завантаження", _pct(float(e.f)), _q_col(float(e.f) / maxf(.01, float(e.get("load", 1.0)))))]))
	if F.out.size() > 1:
		var by := []
		for r in F.out:
			if r != r0:
				by.append("%s %s %s" % [InfData.rn(r).to_lower(), InfData.num(float(F.out[r]) * float(e.cap) * float(e.f)), InfData.unit(r)])
		B.add_child(_wrap("Також на добу: %s" % ", ".join(by)))
	# the six needs
	B.add_child(W._sect("Потреби підприємства"))
	var nd := InfSim.needs(sim, e)
	var names := {}
	for n in InfData.NEEDS:
		names[n[0]] = n
	for n in nd:
		if float(n[1]) < 0:
			continue
		var N: Array = names[n[0]]
		var tip := ""
		match n[0]:
			"raw":
				tip = "Запас сировини на складі: повний — на %d днів роботи." % int(InfSim.BUF)
			"pw":
				tip = "Яку частку потрібної електроенергії отримує країна."
			"wt":
				tip = "Яку частку потрібної води отримує країна."
			"wk":
				tip = "Фахівці галузі «%s», що живуть у місті. Решту привезе пасажирський маршрут з інших міст, або вони переїдуть сюди за роботою." % InfData.CLS[int(e.c)][0] if e.get("in", false) else "Фахівців галузі «%s» привозить пасажирський маршрут із міст. Без нього працюють лише місцеві — спершу половина потрібних, і вони щодня роз'їжджаються." % InfData.CLS[int(e.c)][0]
			"mc":
				tip = "Стан обладнання: промислова техніка відновлює його, без неї воно зношується."
			"tc":
				tip = "Сучасне виробництво працює гірше без інтернету."
		var label: String = N[1] if str(n[2]) == "" else "%s · %s" % [N[1], str(n[2]).to_lower()]
		B.add_child(_row(N[2], label, float(n[1]), _pct(float(n[1])), tip))
	# the stores of its inputs
	var ins := InfData.ins(e.k, int(e.v))
	var rows := []
	for r in ins:
		if InfSim.is_flow(r):
			continue
		var per: float = float(ins[r]) * float(e.cap)
		var days: float = float(e.inp.get(r, 0.0)) / maxf(.0001, per)
		rows.append(_row(InfData.CLS[InfData.RES[r][1]][2], InfData.rn(r), days / InfSim.BUF, "%.1f дн" % days,
			"%s на добу при повній потужності: %s %s" % [InfData.rn(r), InfData.num(per), InfData.unit(r)]))
	if rows.size():
		B.add_child(W._sect("Склад сировини"))
		for x in rows:
			B.add_child(x)
	var ft := []
	if F.get("wk", 0.0) > 0:
		ft.append("працівників: %s" % InfData.num(float(F.wk) * float(e.cap) / 1000.0))
	if F.get("pw", 0.0) > 0:
		ft.append("споживає %s МВт" % InfData.num(float(F.pw) * float(e.cap) / 1000.0))
	if F.has("alt"):
		ft.append("працює на %s" % ("основній сировині" if int(e.v) == 0 else "резервному паливі"))
	if ft.size():
		B.add_child(_wrap("При повній потужності: %s." % ", ".join(ft), 12, Ui.MUTED))
	return true


# ====================================================================== a settlement
static func city(mu: Node, sim: Variant, id: int) -> bool:
	var I := InfWorld.of(sim)
	if id < 0 or id >= I.cities.size():
		return false
	var ct: Dictionary = I.cities[id]
	var L: Array = InfData.LVL[int(ct.lvl)]
	var sub := "%s · %s" % [L[0], sim.states[int(ct.cid)].name]
	if I.has("gov"):   # «Країна»: its region (InfReg)
		var rn := InfReg.name_of(sim, InfReg.at(sim, float(ct.x), float(ct.z)))
		if rn != "":
			sub = "%s · %s · %s" % [L[0], rn, sim.states[int(ct.cid)].name]
	mu._pol_head(ct.name, sub, L[2], Ui.ACCENT)
	var B: VBoxContainer = mu._insp_body
	B.add_child(_state_pill(ct.get("st", "ok")))
	B.add_child(_road_btn(mu, sim, InfRoads.city_node(sim, ct), "Прокласти мережу з міста"))
	if float(ct.get("toll", 0.0)) > 0:
		B.add_child(_wrap("Платить за перевезення вашими лініями: %s на добу." % Ui.usd(float(ct.toll)), 12, Ui.GOOD))
	_ctrs(mu, I, InfCtr.of(I).list.filter(func(x): return x.st in ["offer", "taken"] and (x.get("city", -1) == id or x.get("city2", -1) == id)))
	var g: float = float(ct.get("grow", 0.0)) * 12.0
	B.add_child(_chips([_chip("users", "Населення", Ui.people(float(ct.pop))),
		_chip("chart", "Зміна за рік", "%s%.1f%%" % ["+" if g >= 0 else "−", absf(g) * 100.0], Ui.GOOD if g > 0 else (Ui.BAD if g < 0 else Ui.FG)),
		_chip("heart", "Здоров'я", _pct(float(ct.health)), _q_col(float(ct.health)))]))
	var nxt: int = int(ct.lvl) + 1
	if nxt < InfData.LVL.size():
		B.add_child(_wrap("Рівень «%s» — від %s жителів. Без ваших ліній місто має лише %d%% потреб від власних дрібних джерел і не росте. Що більше потреб привозять ваші лінії, то швидше воно росте." % [InfData.LVL[nxt][0], Ui.people(float(InfData.LVL[nxt][1])), roundi(InfSim.BASE * 100)], 12, Ui.MUTED))
	# the groups of needs and what their shortage does
	B.add_child(W._sect("Забезпечення"))
	var bad := []
	for gk in InfData.SHORT_N:
		if not ct.sat.has(gk):
			continue
		var q: float = float(ct.sat[gk])
		B.add_child(_row(_grp_ic(gk), InfData.SHORT_N[gk], q, _pct(q), InfData.SHORT[gk]))
		if q < .85:
			bad.append(gk)
	for gk in bad:
		B.add_child(Ui.hint("%s: %s." % [InfData.SHORT_N[gk], InfData.SHORT[gk].to_lower()], "alert", Ui.WARN if float(ct.sat[gk]) >= .6 else Ui.BAD))
	where_from(mu, I, B, ct)
	# every need, a day
	B.add_child(W._sect("Потреби на добу"))
	var nd: Dictionary = ct.get("nd", InfWorld.city_need(sim, ct))
	var got: Dictionary = ct.get("got", {})
	for r in nd:
		var opt: bool = int(ct.lvl) < int(InfData.NEED[r][1])
		var q: float = float(got.get(r, 1.0))
		var nm: String = InfData.rn(r) + (" (для розвитку)" if opt else "")
		B.add_child(_row(InfData.CLS[InfData.RES[r][1]][2], nm, q, "%s %s" % [InfData.num(float(nd[r])), InfData.unit(r)],
			"%s: отримує %s потреби" % [InfData.rn(r), _pct(q)], _q_col(q) if not opt else Ui.FG2))
	var out := []
	for r in InfData.OUT_CITY:
		out.append("%s %s %s" % [InfData.rn(r).to_lower(), InfData.num(float(InfData.OUT_CITY[r]) * float(ct.pop)), InfData.unit(r)])
	B.add_child(_wrap("Утворює на добу: %s. Що не переробили очисні та сортувальні — забруднює довкілля (зараз %s)." % [", ".join(out), _pct(float(ct.pol))], 12, Ui.MUTED))
	# the enterprises inside it (not on the map) and the ones around it
	var mine: Array = I.ents.filter(func(e): return int(e.city) == id)
	_ent_list(mu, B, "Підприємства в місті · %d", mine.filter(func(e): return e.get("in", false)))
	_ent_list(mu, B, "Підприємства поруч · %d", mine.filter(func(e): return not e.get("in", false)))
	return true


## where a settlement gets what it lacks most: the nearest who make it, joined to it or not (the card, «Місто»)
static func where_from(mu: Node, I: Dictionary, B: VBoxContainer, ct: Dictionary) -> void:
	var lacks := []
	var cg: Dictionary = ct.get("got", {})
	for r in ct.get("nd", {}):
		if int(ct.lvl) < int(InfData.NEED[r][1]) or InfSim.net_of(r) == "local" or float(cg.get(r, 1.0)) >= .9:
			continue
		lacks.append([float(cg.get(r, 1.0)), r])
	lacks.sort_custom(func(p, q): return p[0] < q[0])
	if lacks.is_empty():
		return
	B.add_child(W._sect("Звідки взяти"))
	B.add_child(_wrap("Найближчі виробники того, чого місту бракує найбільше. З'єднайте їх із містом мережею — місто отримає більше й почне рости.", 12, Ui.MUTED))
	for x in lacks.slice(0, 4):
		var r: String = x[1]
		var K: Array = InfRoads.KINDS.get(InfSim.net_of(r), InfRoads.KINDS.road)
		B.add_child(Ui.margin(Ui.hbox(6, [Ui.icon(K[4], 13, Color(K[3])), Ui.label("%s · %s, мережа «%s»" % [InfData.rn(r), _pct(float(x[0])), K[1]], 12, Ui.FG)]), 0, 6, 0, 0))
		_sources(mu, I, B, ct, r, 2)


## the nearest enterprises that make r for o (a settlement or an enterprise): how far, whether o's network of r's
## kind already joins them; a click shows one on the map
static func _sources(mu: Node, I: Dictionary, B: VBoxContainer, o: Dictionary, r: String, n: int = 3) -> void:
	var k := InfSim.kof(o, r)
	var L := []
	for e in I.ents:
		if e == o or not InfData.FAC[e.k].out.has(r) or (o.has("pop") and e.get("in", false) and int(e.city) == int(o.id)):
			continue   # (a settlement's own factories are already its)
		L.append([Vector2(float(e.x) - float(o.x), float(e.z) - float(o.z)).length() * InfWorld.KM_U, e])
	L.sort_custom(func(p, q): return p[0] < q[0])
	if L.is_empty():
		B.add_child(_wrap("Ніхто у світі цього не виробляє.", 12, Ui.MUTED))
		return
	for x in L.slice(0, n):
		var e: Dictionary = x[1]
		var joined: bool = k >= 0 and InfSim.kof(e, r) == k
		var nm := Ui.vbox(0, [Ui.label(InfData.FAC[e.k].n, 13, Ui.FG2), Ui.label(("у місті %s" if e.get("in", false) else "біля міста %s") % I.cities[int(e.city)].name, 11, Ui.MUTED)])
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tail := "з'єднано" if joined else ("стоїть" if e.st in ["off", "stop"] else "не з'єднано")
		var rt := Ui.vbox(0, [Ui.num("%s км" % Ui.grp(roundi(float(x[0]))), 12, Ui.FG2), Ui.label(tail, 11, Ui.GOOD if joined else (Ui.BAD if e.st in ["off", "stop"] else Ui.WARN))])
		rt.alignment = BoxContainer.ALIGNMENT_CENTER
		for c in rt.get_children():
			c.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var row := Ui.margin(Ui.hbox(9, [Ui.icon(InfData.CLS[int(e.c)][2], 15, Color(InfData.CLS[int(e.c)][3])), nm, rt]), 4, 3, 0, 3)
		row.tooltip_text = InfSim.why(e) if e.st != "ok" else "Працює"
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for c in [nm, rt]:
			InfWin._ignore(c)
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var eid: int = int(e.id)
		row.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			mu.acted.emit({"inf_ent": eid}))
		B.add_child(row)


static func _ent_list(mu: Node, B: VBoxContainer, head: String, list: Array) -> void:
	if list.is_empty():
		return
	B.add_child(W._sect(head % list.size()))
	for e in list.slice(0, 16):
		var F: Dictionary = InfData.FAC[e.k]
		var nm := Ui.label(F.n, 13, Ui.FG2)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var st := Ui.label(InfData.STATE[e.st][0], 12, Color(InfData.STATE[e.st][1]))
		var row := Ui.margin(Ui.hbox(9, [Ui.icon(InfData.CLS[int(e.c)][2], 15, Ui.MUTED), nm, st]), 0, 4, 0, 4)
		row.tooltip_text = InfSim.why(e)
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var eid: int = int(e.id)
		row.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			mu.show_inf("ent", eid))
		B.add_child(row)


## the road tool, from a settlement or an enterprise out of town
## the contracts about it: what is asked, for how much; the window of the contracts
static func _ctrs(mu: Node, I: Dictionary, L: Array) -> void:
	if L.is_empty():
		return
	var B: VBoxContainer = mu._insp_body
	B.add_child(W._sect("Контракти"))
	for x in L:
		var nm := Ui.label(x.t, 12, Ui.FG2)
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var st: String = ("у роботі · %d%%" % roundi(minf(1.0, float(x.get("p", 0.0))) * 100)) if x.st == "taken" else "пропозиція"
		B.add_child(Ui.margin(Ui.hbox(9, [Ui.icon("briefcase", 15, Color("#f5c84b") if x.st == "taken" else Ui.MUTED), nm,
			Ui.vbox(0, [Ui.num(Ui.usd(float(x.rew)), 12, Ui.GOOD), Ui.label(st, 10, Ui.MUTED)])]), 0, 3, 0, 3))
	B.add_child(Ui.hbox(0, [W._btn("Усі контракти", "sm", "briefcase", func(): mu.open_window.emit("infCtr"))]))


static func _road_btn(mu: Node, sim: Variant, n: Vector2i, t: String, kind: String = "") -> Control:
	var b: Control = W._btn(t, "pri sm", "road", func(): mu.road_start(n, kind))
	b.tooltip_text = "Дороги, ЛЕП, водогони, газо- й нафтопроводи, оптоволокно. Лінія від міста до підприємства вмикає його; між містами — об'єднує їхні мережі."
	return Ui.hbox(0, [b])


static func _grp_ic(g: String) -> String:
	return {"base": "drop", "energy": "bolt", "health": "heart", "fuel": "fuel", "build": "building", "life": "shirt", "tech": "cpu", "waste": "recycle"}.get(g, "info")
