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
static var ctr_pick := ""      # «Контракти»: the clients shown ("" all, "ent", "city", "state")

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


## the numbers of a window: two in a row (the window is narrow)
func _stats(items: Array) -> Control:
	return _pw()._stats(items, 2)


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


## the rows of a table (after its head) lit under the pointer, a click on one does its action
func _link_rows(tb: Control, acts: Array) -> void:
	var rs := tb.get_children().slice(1)
	for i in mini(rs.size(), acts.size()):
		var r: PanelContainer = rs[i]
		var base: StyleBox = r.get_theme_stylebox("panel")
		var hv: StyleBoxFlat = (base as StyleBoxFlat).duplicate()
		hv.bg_color = Color(1, 1, 1, .06)
		_ignore(r)
		r.mouse_filter = Control.MOUSE_FILTER_STOP
		r.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		r.mouse_entered.connect(func(): r.add_theme_stylebox_override("panel", hv))
		r.mouse_exited.connect(func(): r.add_theme_stylebox_override("panel", base))
		var cb: Callable = acts[i]
		r.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			cb.call())


## a table that keeps the window's width: every line of text in a cell gives way (… at its end) and the wrapped
## ones take the column's width, so the columns stay in line
static func _tb(heads: Array, rows: Array, empty: String = "") -> VBoxContainer:
	for r in rows:
		for c in r:
			_fit(c)
	return W._table(heads, rows, empty)


## true when something in it gives way (then it takes the room its row has: in a row it expands)
static func _fit(c: Node) -> bool:
	if c is Label:
		if c.autowrap_mode == TextServer.AUTOWRAP_OFF:
			c.clip_text = true
			c.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		c.custom_minimum_size.x = 0
		return true
	if c is PanelContainer:   # a pill keeps its text whole
		return false
	var any := false
	for x in c.get_children():
		if x is Control and _fit(x):
			any = true
			if c is HBoxContainer:
				x.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return any


static func _ignore(c: Control) -> void:
	for x in c.get_children():
		if x is Control:
			# a box with a tooltip still shows it; the click goes on to the row
			x.mouse_filter = Control.MOUSE_FILTER_PASS if x.has_meta("tip") else Control.MOUSE_FILTER_IGNORE
			_ignore(x)


## an enterprise's state in its box; what holds it back only in the box's tooltip
static func _st_tip(e: Dictionary) -> Control:
	var p := InfCard._state_pill(e.st)
	var why := InfSim.why(e)
	if why != "":
		p.tooltip_text = why
		p.set_meta("tip", true)
		p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND   # as the row it is in
	return Ui.hbox(0, [p])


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
	body.add_child(_stats([
		_pw()._st("coins", "Каса", _usd(float(CO.cash)), "на розвиток мереж"),
		_pw()._st("factory", "Підприємства світу", Ui.grp(I.ents.size()), "працюють %s" % Ui.grp(int(n.ok))),
		_pw()._st("alert", "Потребують інфраструктури", Ui.grp(int(n.short) + int(n.stop) + int(n.off)), "дефіцит, зупинені й не підключені", "", "warn" if int(n.short) + int(n.stop) > 0 else ""),
		_pw()._st("users", "Населення світу", Ui.people(I.cities.reduce(func(a, c): return a + float(c.pop), 0.0)), "%d поселень" % I.cities.size())]))
	body.add_child(Ui.hint("Корпорація не володіє заводами: вона будує лінії, що з'єднують виробників зі споживачами. Хто отримав щось вашою лінією, платить за кожну одиницю й кожен кілометр: що далі й що цінніше, то більше. Лінія має пропускну здатність свого класу — перевантажена везе лише частину. Утримання ліній — %d%% їхньої вартості на рік. Ще один дохід — контракти." % roundi(InfSim.UPKEEP * 100), "bulb"))
	var fin: Dictionary = I.get("fin", {})
	var C := InfCtr.of(I)
	body.add_child(_stats([
		_pw()._st("chart", "Перевезення", "%s/добу" % _usd(float(fin.get("rev_d", 0.0))), "усього %s" % _usd(float(fin.get("tot_rev", 0.0))), "", "good" if float(fin.get("rev_d", 0.0)) > 0 else ""),
		_pw()._st("gear", "Утримання", "%s/добу" % _usd(float(fin.get("upk_d", 0.0))), "усього %s" % _usd(float(fin.get("tot_upk", 0.0)))),
		_pw()._st("briefcase", "Контракти", _usd(float(C.earned)), "виконано %d · зірвано %d" % [int(C.done), int(C.fail)]),
		_pw()._st("road", "Вкладено в мережі", _usd(float(I.get("spent_nets", 0.0))), "за весь час")]))
	body.add_child(W._sect("Ваші мережі"))
	var rows := []
	for kind in InfRoads.ORDER:
		var K: Array = InfRoads.KINDS[kind]
		var km := 0.0
		var cost := 0.0
		for ek in InfRoads.edges(I, kind):
			var v: PackedStringArray = String(ek).split(",")
			var sc := InfRoads.step_cost(sim, Vector2i(int(v[0]), int(v[1])), Vector2i(int(v[2]), int(v[3])), kind)
			km += float(sc[0])
			var c: Variant = InfRoads.edges(I, kind)[ek]
			cost += float(c) if typeof(c) == TYPE_FLOAT else float(sc[1])
		var rv: float = float(fin.get("rev", {}).get(kind, 0.0))
		var over := 0
		for ek in InfRoads.edges(I, kind):
			if float(InfFlow.fx(I, kind, String(ek))[0]) > 1.0:
				over += 1
		rows.append([Ui.hbox(8, [Ui.icon(K[4], 16, Color(K[3])), Ui.vbox(0, [Windows._b(K[1], 13), Ui.label(K[5], 11, Ui.MUTED)])]),
			Ui.num("%s км" % Ui.grp(roundi(km)), 12, Ui.FG2 if km > 0 else Ui.MUTED), Ui.num("%d" % over if over > 0 else "—", 12, Ui.BAD if over > 0 else Ui.MUTED),
			Ui.num("%s" % _usd(rv), 12, Ui.GOOD if rv > 0 else Ui.MUTED), Ui.num(_usd(cost * InfSim.UPKEEP / 365.0), 12, Ui.FG2)])
	body.add_child(_tb([["Мережа", 0, false], ["Довжина", 76, true], ["Перевант.", 66, true], ["Дохід/добу", 84, true], ["Утрим./добу", 84, true]], rows))
	body.add_child(Ui.hint("«Перевант.» — ділянки, де попит більший за пропускну здатність. Кожна лінія окремо — у вікні «Лінії».", "info"))


# ====================================================================== «Лінії»
## every line of the player's (cut at the towns, the enterprises and the forks): what it carries, its load, what
## it earns and costs; the overloaded first, then the most profitable
func lines(body: VBoxContainer) -> void:
	var L := []
	for kind in InfRoads.ORDER:
		for sg in InfFlow.segs(sim, I, kind):
			L.append([kind, sg, InfFlow.seg_info(sim, I, kind, sg)])
	L.sort_custom(func(a, b):
		var oa: bool = float(a[2].load) > 1.0
		var ob: bool = float(b[2].load) > 1.0
		if oa != ob:
			return oa
		return float(a[2].rev) - float(a[2].upk) > float(b[2].rev) - float(b[2].upk))
	var rev := 0.0
	var upk := 0.0
	var over := 0
	for x in L:
		rev += float(x[2].rev)
		upk += float(x[2].upk)
		if float(x[2].load) > 1.0:
			over += 1
	body.add_child(_stats([
		_pw()._st("road", "Ліній", "%d" % L.size(), "між містами, підприємствами й розвилками"),
		_pw()._st("alert", "Перевантажені", "%d" % over, "попит більший за пропускну здатність", "", "warn" if over > 0 else ""),
		_pw()._st("coins", "Дохід", "%s/добу" % _usd(rev), "за перевезене", "", "good" if rev > 0 else ""),
		_pw()._st("chart", "Прибуток", "%s/добу" % _usd(rev - upk), "після утримання %s/добу" % _usd(upk), "", "good" if rev > upk else ("bad" if rev < upk else ""))]))
	if L.is_empty():
		body.add_child(Ui.hint("Ліній ще немає. З'єднайте місто з найближчим виробником того, чого йому бракує (вікно міста, «Звідки взяти»): вода, енергія, їжа, будматеріали. Кожна лінія заробляє на тому, що везе.", "bulb"))
		return
	var rows := []
	var go := []
	for x in L.slice(0, 200):
		var kind: String = x[0]
		var inf: Dictionary = x[2]
		var K: Array = InfRoads.KINDS[kind]
		var ld: float = float(inf.load)
		var pr: float = float(inf.rev) - float(inf.upk)
		var ek: String = x[1].e[0]
		go.append(func(): w._do({"inf_line": [kind, ek]}))
		rows.append([Ui.hbox(8, [Ui.icon(K[4], 16, Color(K[3])), Ui.vbox(0, [Windows._b(inf.name, 13), Ui.label("%s · %s" % [InfFlow.CLS_N[kind][int(inf.cls)], "%d км" % roundi(float(inf.km))], 11, Ui.MUTED)])]),
			Ui.num(_pct(ld), 12, Ui.BAD if ld > 1.0 else (Ui.WARN if ld > .8 else (Ui.FG2 if ld > .01 else Ui.MUTED))),
			Ui.num(_usd(float(inf.rev)), 12, Ui.GOOD if float(inf.rev) > 0 else Ui.MUTED),
			Ui.num(_usd(pr), 12, Ui.GOOD if pr > 0 else Ui.BAD)])
	var tb := _tb([["Лінія", 0, false], ["Завант.", 60, true], ["Дохід/добу", 84, true], ["Прибуток", 84, true]], rows)
	_link_rows(tb, go)
	body.add_child(tb)
	body.add_child(Ui.hint("«Завант.» — попит на лінію відносно її пропускної здатності: понад 100% частина не доходить. Клік — картка лінії: що везе, для кого, підвищення класу.", "info"))


# ====================================================================== «Контракти»
func contracts(body: VBoxContainer) -> void:
	var C := InfCtr.of(I)
	var T: Array = InfCtr.taken(I)
	var fin: Dictionary = I.get("fin", {})
	var net: float = float(fin.get("rev_d", 0.0)) - float(fin.get("upk_d", 0.0))
	var best := 0.0
	for c in C.rep:
		best = maxf(best, float(C.rep[c]))
	body.add_child(_stats([
		_pw()._st("briefcase", "У роботі", "%d з %d" % [T.size(), InfCtr.MAX], "пропозицій на дошці: %d" % InfCtr.offers(I).size()),
		_pw()._st("check", "Виконано", "%d" % int(C.done), "зірвано: %d" % int(C.fail), "", "bad" if int(C.fail) > int(C.done) else ""),
		_pw()._st("coins", "Зароблено", _usd(float(C.earned)), "штрафи: %s" % _usd(float(C.fines))),
		_pw()._st("chart", "Тарифи мереж", "%s/добу" % _usd(net), "дохід мінус утримання", "", "good" if net > 0 else "")]))
	body.add_child(Ui.hint("Підприємства, мери й уряди замовляють корпорації мережі. Візьміть контракт — з цієї миті йдуть його дні; виконаєте — отримаєте винагороду, і в тій державі вас цінуватимуть більше (наступні контракти там платять до +50%%). Не встигнете чи відмовитеся — штраф %d%% винагороди. Збудоване на замовлення лишається вашим: тарифи з нього — ваш прибуток." % roundi(InfCtr.FINE * 100), "briefcase"))
	if not T.is_empty():
		body.add_child(W._sect("У роботі"))
		for x in T:
			body.add_child(_ctr_card(x, true))
	body.add_child(W._sect("Пропозиції"))
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 6)
	for f in [["", "Усі", "briefcase"], ["ent", "Підприємства", "factory"], ["city", "Міста", "home"], ["state", "Держави", "flag"]]:
		var fk: String = f[0]
		fl.add_child(Windows._btn(f[1], "pri sm" if ctr_pick == fk else "sm", f[2], func():
			ctr_pick = fk
			w._do({})))
	body.add_child(fl)
	var O: Array = InfCtr.offers(I).filter(func(x): return ctr_pick == "" or InfCtr.KIND[x.k][0] == ctr_pick)
	O.sort_custom(func(a, b): return float(a.rew) > float(b.rew))
	if O.is_empty():
		body.add_child(Ui.label("Нових пропозицій немає — вони з'являються щокілька днів.", 13, Ui.FG2))
	for x in O:
		body.add_child(_ctr_card(x, false))
	var H: Array = C.list.filter(func(x): return x.st in ["done", "fail"])
	if not H.is_empty():
		body.add_child(W._sect("Нещодавно завершені"))
		var rows := []
		for i in range(H.size() - 1, maxi(-1, H.size() - 9), -1):
			var x: Dictionary = H[i]
			var ok: bool = x.st == "done"
			rows.append([Ui.label(x.t, 12, Ui.FG), Ui.label(x.who, 12, Ui.FG2), Ui.label("виконано" if ok else "зірвано", 12, Ui.GOOD if ok else Ui.BAD),
				Ui.num(("+" if ok else "−") + _usd(float(x.rew) if ok else float(x.rew) * InfCtr.FINE), 12, Ui.GOOD if ok else Ui.BAD)])
		body.add_child(_tb([["Контракт", 0, false], ["Замовник", 130, false], ["", 70, false], ["", 84, true]], rows))


## a contract's card: what, for whom, how far, for how much; its buttons
func _ctr_card(x: Dictionary, mine: bool) -> Control:
	var K: Array = InfCtr.KIND[x.k]
	var v := Ui.vbox(6)
	var top := Ui.hbox(10, [Ui.icon(K[1], 20, Ui.ACCENT)])
	var title := W._b(x.t, 14)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # a long one wraps: the card keeps the window's width
	var who := Ui.label("%s · %s" % [K[2], x.who], 11, Ui.MUTED)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.clip_text = true
	who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var tt := Ui.vbox(2, [title, Ui.hbox(7, [Flags.rect(sim.states[int(x.cid)], 18, 12), who])])
	tt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(tt)
	top.add_child(Ui.vbox(0, [Ui.num(_usd(float(x.rew)), 15, Ui.GOOD), Ui.label("винагорода", 10, Ui.MUTED)]))
	v.add_child(top)
	var d := Ui.note(x.d)
	v.add_child(d)
	var info := []
	if mine:
		var left: int = int(x.due) - int(I.day)
		v.add_child(InfCard._row("target", x.get("pt", ""), float(x.get("p", 0.0)), _pct(minf(1.0, float(x.get("p", 0.0))))))
		if int(x.get("hold", 1)) > 1:
			info.append("утримується %d з %d днів" % [int(x.get("ok_d", 0)), int(x.hold)])
		info.append("залишилось %d дн." % left)
	else:
		info.append("строк %d дн." % int(x.days))
		info.append("пропозиція діє ще %d дн." % maxi(0, int(x.exp) - int(I.day)))
	if x.has("est"):
		info.append("будівництво ≈ %s" % _usd(float(x.est)))
	var il := InfCard._wrap(" · ".join(info), 11)
	il.custom_minimum_size.x = 0
	il.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := Ui.hbox(8, [il])
	var xid: int = int(x.id)
	if x.has("ent"):
		var eid: int = int(x.ent)
		row.add_child(Windows._btn("Показати", "sm", "target", func(): w._do({"inf_ent": eid})))
	elif x.has("city"):
		var cid: int = int(x.city)
		row.add_child(Windows._btn("Показати", "sm", "target", func(): w._do({"inf_city": cid})))
	if mine:
		row.add_child(Windows._btn("Відмовитися", "sm", "close", func(): w._do(InfCtr.act_drop(sim, xid)), true, "Штраф %s" % _usd(float(x.rew) * InfCtr.FINE)))
	else:
		var full: bool = InfCtr.taken(I).size() >= InfCtr.MAX
		row.add_child(Windows._btn("Взяти", "pri sm", "check", func(): w._do(InfCtr.act_take(sim, xid)), not full, "Одночасно — не більше %d контрактів" % InfCtr.MAX if full else ""))
	v.add_child(row)
	return Windows._blk(v, Ui.ACCENT if mine else Ui.LINE)


## a square button with an icon only (its name shows under the pointer)
func _sq_btn(ic: String, tip: String, on: bool, cb: Callable) -> Button:
	var b := Windows._btn("", "pri sm" if on else "sm", ic, cb, true, tip)
	b.custom_minimum_size = Vector2(40, 38)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return b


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
	body.add_child(_stats([
		_pw()._st("chart", "Світовий випуск", _usd(out), "на добу"),
		_pw()._st("globe", "Міжнародна торгівля", _usd(trade), "на добу між державами"),
		_pw()._st("factory", "Працюють на повну", "%s з %s" % [Ui.grp(int(n.ok)), Ui.grp(I.ents.size())], "підприємств"),
		_pw()._st("alert", "Зупинено", Ui.grp(int(n.stop) + int(n.off)), "дефіцит: %s" % Ui.grp(int(n.short)), "", "bad" if int(n.stop) + int(n.off) > 0 else "")]))
	# the classes to pick: square icons in an even grid, the name in the tooltip
	var fl := GridContainer.new()
	fl.columns = 9
	fl.add_theme_constant_override("h_separation", 6)
	fl.add_theme_constant_override("v_separation", 6)
	fl.add_child(_sq_btn("box", "Усі ресурси", res_cls < 0, func():
		res_cls = -1
		w._do({})))
	for i in InfData.CLS.size():
		var ci: int = i
		if not InfData.RES.values().any(func(x): return int(x[1]) == ci):
			continue
		fl.add_child(_sq_btn(InfData.CLS[i][2], InfData.CLS[i][0], res_cls == i, func():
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
	body.add_child(_tb([["Ресурс", 0, false], ["Виробл.", 78, true], ["Спожив.", 78, true], ["Баланс", 62, true], ["Запаси", 50, true], ["Ціна", 74, true]], rows))


# ====================================================================== «Підприємства»
func ents(body: VBoxContainer) -> void:
	var n := {}
	for e in I.ents:
		n[int(e.c)] = int(n.get(int(e.c), 0)) + 1
	# the classes to pick: square icons in an even grid, the name and the count in the tooltip (as in «Економіка світу»)
	var fl := GridContainer.new()
	fl.columns = 9
	fl.add_theme_constant_override("h_separation", 6)
	fl.add_theme_constant_override("v_separation", 6)
	fl.add_child(_sq_btn("factory", "Усі підприємства · %s" % Ui.grp(I.ents.size()), cls_pick < 0, func():
		cls_pick = -1
		w._do({})))
	for i in InfData.CLS.size():
		if not n.has(i):
			continue
		var ci: int = i
		fl.add_child(_sq_btn(InfData.CLS[i][2], "%s · %s" % [InfData.CLS[i][0], Ui.grp(int(n[i]))], cls_pick == i, func():
			cls_pick = ci
			w._do({})))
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
	var go := []
	for e in list.slice(0, 120):
		var F: Dictionary = InfData.FAC[e.k]
		var cls: Array = InfData.CLS[int(e.c)]
		var eid: int = int(e.id)
		var fl_ := Flags.rect(sim.states[int(e.cid)], 16, 11)
		fl_.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var nv := Ui.vbox(0, [Windows._b(F.n, 13), Ui.hbox(5, [fl_, Ui.label("%s · %s" % [I.cities[int(e.city)].name, sim.states[int(e.cid)].name], 11, Ui.MUTED)])])
		nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var nm := Ui.hbox(8, [Ui.icon(cls[2], 16, Color(cls[3])), nv])
		var r0: String = F.out.keys()[0]
		var stc := _st_tip(e)
		rows.append([nm, Ui.num("%s %s" % [InfData.num(float(F.out[r0]) * float(e.cap) * float(e.f)), InfData.unit(r0)], 13),
			Ui.num(_pct(float(e.f)), 13, _q_col(float(e.f))), stc])
		go.append(func(): w._do({"inf_ent": eid}))
	body.add_child(W._sect("Підприємства · %s" % Ui.grp(list.size())))
	var tb := _tb([["Підприємство", 0, false], ["Випуск/добу", 92, true], ["Завант.", 54, true], ["Стан", 128, false, true]], rows,
		"Усі підприємства цього класу працюють на повну.")
	_link_rows(tb, go)
	body.add_child(tb)
	if list.size() > 120:
		body.add_child(Ui.label("Показано 120 з %s: оберіть клас, щоб звузити список." % Ui.grp(list.size()), 12, Ui.MUTED))


# ====================================================================== «Міста»
func cities(body: VBoxContainer) -> void:
	var list: Array = I.cities.duplicate()
	list.sort_custom(func(a, b): return float(a.pop) > float(b.pop))
	body.add_child(Ui.hint("Населені пункти світу, найбільші першими. Базові потреби — вода, їжа, енергія: їхній довгий дефіцит змушує людей виїжджати. Клік — картка міста.", "home"))
	var rows := []
	var go := []
	for ct in list.slice(0, 150):
		var id: int = int(ct.id)
		var fl_ := Flags.rect(sim.states[int(ct.cid)], 16, 11)
		fl_.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var nm := Ui.vbox(0, [Windows._b(ct.name, 13), Ui.hbox(5, [fl_, Ui.label("%s · %s" % [InfData.LVL[int(ct.lvl)][0], sim.states[int(ct.cid)].name], 11, Ui.MUTED)])])
		go.append(func(): w._do({"inf_city": id}))
		var cells := [nm, Ui.num(Ui.people(float(ct.pop)), 13)]
		for g in ["base", "energy", "life", "tech"]:
			var q: float = float(ct.sat.get(g, 1.0))
			cells.append(Ui.num("—" if not ct.sat.has(g) else _pct(q), 13, _q_col(q) if ct.sat.has(g) else Ui.MUTED))
		var gr: float = float(ct.get("grow", 0.0)) * 12.0
		cells.append(Ui.num("%s%.1f%%" % ["+" if gr >= 0 else "−", absf(gr) * 100.0], 13, Ui.GOOD if gr > 0 else (Ui.BAD if gr < 0 else Ui.FG2)))
		rows.append(cells)
	body.add_child(W._sect("Поселення · %d" % list.size()))
	var tb := _tb([["Місто", 0, false], ["Населення", 74, true], ["Базові", 46, true], ["Енерг.", 46, true], ["Товари", 46, true],
		["Техн.", 42, true], ["За рік", 52, true]], rows)
	_link_rows(tb, go)
	body.add_child(tb)


# ====================================================================== «Місто»: a settlement's window
func city(body: VBoxContainer) -> void:
	var id := city_pick
	if id < 0 or id >= I.cities.size():
		body.add_child(Ui.label("Оберіть місто на мапі.", 13, Ui.FG2))
		return
	var ct: Dictionary = I.cities[id]
	var L: Array = InfData.LVL[int(ct.lvl)]
	var tl := Ui.vbox(2, [W._b(ct.name, 17), Ui.hbox(8, [_flag_name(int(ct.cid), 13), Ui.label("· " + L[0], 13, Ui.FG2)])])
	if I.has("gov"):   # «Країна»: its region (InfReg), a line of its own
		var rn := InfReg.name_of(sim, InfReg.at(sim, float(ct.x), float(ct.z)))
		if rn != "":
			tl.add_child(Ui.label(rn, 12, Ui.MUTED))
	var head := Ui.hbox(12, [Ui.icon(L[2], 30, Ui.ACCENT), tl])
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	# the state and the button: one height, side by side
	var pill := InfCard._state_pill(ct.get("st", "ok"))
	var act := Ui.hbox(8, [pill])
	if mu != null:
		var n := InfRoads.city_node(sim, ct)
		act.add_child(Windows._btn("Прокласти мережу з міста", "pri sm", "road", func():
			w._do({"close_win": true})
			mu.road_start(n)))
	for c in act.get_children():
		c.size_flags_vertical = Control.SIZE_FILL
	act.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(act)
	body.add_child(head)
	var mine: Array = I.ents.filter(func(e): return int(e.city) == id)
	var inside: Array = mine.filter(func(e): return e.get("in", false))
	var near: Array = mine.filter(func(e): return not e.get("in", false))
	var g: float = float(ct.get("grow", 0.0)) * 12.0
	body.add_child(_stats([
		_pw()._st("users", "Населення", Ui.people(float(ct.pop)), L[0].to_lower()),
		_pw()._st("chart", "Зміна за рік", "%s%.1f%%" % ["+" if g >= 0 else "−", absf(g) * 100.0], "росте з вашими мережами", "", "good" if g > 0 else ("bad" if g < 0 else "")),
		_pw()._st("heart", "Здоров'я", _pct(float(ct.health)), "забруднення %s" % _pct(float(ct.pol)), "", "" if float(ct.health) >= .85 else "warn"),
		_pw()._st("factory", "Підприємства", "%d" % mine.size(), "у місті %d · поруч %d" % [inside.size(), near.size()])]))
	var nxt: int = int(ct.lvl) + 1
	if InfEnt.on(I) and InfGov.on(sim):   # «Країна» from scratch: what may be built here
		if int(ct.cid) == InfGov.me(sim):
			_build_in(body, ct)
	elif nxt < InfData.LVL.size():
		body.add_child(Ui.hint("Рівень «%s» — від %s жителів. Без ваших ліній власні дрібні джерела дають місту лише %d%% потреб — воно тримається, але не росте. Що більше потреб привозять ваші лінії, то швидше воно росте, а з ним і попит: лінії, що вистачали, згодом доведеться підвищувати." % [InfData.LVL[nxt][0], Ui.people(float(InfData.LVL[nxt][1])), roundi(InfSim.BASE * 100)], "bulb"))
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
	body.add_child(prov)   # one under the other: the window is narrow
	body.add_child(needs)
	InfCard.where_from(mu, I, body, ct)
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
			Ui.num(Ui.grp(roundi(dem)), 13, Ui.FG2), Ui.num(_pct(q) if dem >= 1.0 else "—", 13, _q_col(q) if dem >= 1.0 else Ui.MUTED)])
	if lrows.size():
		body.add_child(W._sect("Фахівці"))
		body.add_child(Ui.hint("Фахівці живуть у містах і працюють там, куди можуть доїхати: у своєму місті або в містах і на підприємствах, з'єднаних вашим пасажирським маршрутом. Щомісяця частина безробітних переїжджає туди, де їм бракує рук, — спершу у своїй державі, потім з інших.", "users"))
		body.add_child(_tb([["Галузь", 0, false], ["Живуть", 64, true], ["Місць", 64, true], ["Зайнят.", 64, true]], lrows))
	# its enterprises: inside the town (not on the map) and around it
	for part in [["Підприємства в місті · %d", inside], ["Підприємства поруч · %d", near]]:
		var list: Array = part[1]
		if list.is_empty():
			continue
		body.add_child(W._sect(part[0] % list.size()))
		var rows := []
		var go := []
		for e in list:
			var F: Dictionary = InfData.FAC[e.k]
			var cls: Array = InfData.CLS[int(e.c)]
			var eid: int = int(e.id)
			var nm := Ui.hbox(8, [Ui.icon(cls[2], 16, Color(cls[3])), Ui.vbox(0, [Windows._b(F.n, 13), Ui.label(cls[0], 11, Ui.MUTED)])])
			var stc := _st_tip(e)
			if InfEnt.on(I):   # from scratch: its level, and one up for the points of experience
				var u := InfEnt.up_of(e)
				var mine_: bool = int(e.cid) == InfGov.me(sim)
				var ub: Control = Ui.label("макс.", 12, Ui.MUTED)
				if u.size() and mine_:
					var ok: bool = InfEnt.xp(sim, int(e.cid)) >= float(u[2])
					ub = Windows._btn("%d ★" % int(u[2]), "sm", "up", func(): w._do(InfEnt.order_up(sim, int(e.cid), eid)), ok,
						"Покращити до рівня %d: %d очок досвіду й %s, %d дн. Потужність ×%.1f." % [int(e.get("lvl", 1)) + 1, int(u[2]), _usd(float(u[0]) * InfEnt.price_k(sim)), roundi(float(u[1]) * InfEnt.days_k(sim)),
						float(InfEnt.LVL_CAP[int(e.get("lvl", 1)) + 1]) / float(InfEnt.LVL_CAP[int(e.get("lvl", 1))])])
				rows.append([nm, Ui.num("%d" % int(e.get("lvl", 1)), 13), Ui.num(_pct(float(e.f)), 13, _q_col(float(e.f))), stc, ub])
				go.append(func(): w._do({"inf_ent": eid}))
				continue
			rows.append([nm, Ui.num(_pct(float(e.f)), 13, _q_col(float(e.f))), stc])
			go.append(func(): w._do({"inf_ent": eid}))
		if InfEnt.on(I):
			var tbl := _tb([["Підприємство", 0, false], ["Рів.", 34, true], ["Завант.", 56, true], ["Стан", 120, false, true], ["", 74, false]], rows)
			_link_rows(tbl, go)
			body.add_child(tbl)
			continue
		var tb := _tb([["Підприємство", 0, false], ["Завант.", 56, true], ["Стан", 128, false, true]], rows)
		_link_rows(tb, go)
		body.add_child(tb)


# ---------------------------------------------------------------------- «Країна» from scratch: building in a town
static var b_cls := -1   # the class of works shown (-1: what the town lacks most, those it can have)


func _build_in(body: VBoxContainer, ct: Dictionary) -> void:
	var c: int = int(ct.cid)
	var lv := InfEnt.level(sim, c)
	var X := InfGov.S(sim, c)
	var nx: int = mini(lv + 1, InfEnt.XP_L.size() - 1)
	body.add_child(W._sect("Будівництво в місті"))
	body.add_child(_stats([
		_pw()._st("star", "Досвід", "рівень %d" % lv, "%d очок · до рівня %d: %d" % [int(InfEnt.xp(sim, c)), nx, maxi(0, int(InfEnt.XP_L[nx]) - int(X.get("xp_t", 0.0)))] if lv < InfEnt.XP_L.size() - 1 else "%d очок" % int(InfEnt.xp(sim, c))),
		_pw()._st("coins", "Казна", _usd(InfGov.cash(sim, c)), "половина ціни — одразу, решта — матеріали щодня")]))
	if InfEnt.boost_left(sim) > 0:
		body.add_child(Ui.hint("Перший рік: усе будується у 2,5 раза швидше й на 35%% дешевше — ще %d дн." % InfEnt.boost_left(sim), "bulb"))
	if String(ct.get("cap_b", "")) != "":
		body.add_child(Ui.hint("Місто впирається в межу свого рівня: щоб рости далі, йому потрібна будівля «%s»." % InfEnt.CITY_B[ct.cap_b].n, "alert"))
	# the town's own buildings
	var rows := []
	for b in InfEnt.CITY_B:
		var B: Dictionary = InfEnt.CITY_B[b]
		var bid: String = b
		var err := InfEnt.err_b(sim, c, ct, b)
		var have: bool = ct.get("bld", {}).has(b)
		var nm := Ui.hbox(8, [Ui.icon(String(B.ic), 16, Ui.GOOD if have else Ui.ACCENT), Ui.vbox(0, [Windows._b(String(B.n), 13), _wrap(String(B.d), 11)])])
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var act: Control
		if have:
			act = Ui.label("є", 12, Ui.GOOD)
		elif err != "":
			act = _why(err)
		else:
			act = Windows._btn("Будувати", "pri sm", "crane", func(): w._do(InfEnt.order_b(sim, c, int(ct.id), bid)), true)
		rows.append([nm, Ui.num(_usd(float(B.cost) * InfEnt.price_k(sim)), 12), Ui.num("%d дн." % roundi(float(B.days) * InfEnt.days_k(sim)), 12, Ui.FG2), act])
	body.add_child(_tb([["Будівля міста", 0, false], ["Ціна", 70, true], ["Строк", 54, true], ["", 110, false]], rows))
	# the works: what the town lacks first
	var opts := [[-1, "Чого бракує місту", "alert"]]
	for i in InfData.CLS.size():
		if i in [15]:
			continue
		opts.append([i, InfData.CLS[i][0], InfData.CLS[i][2]])
	body.add_child(Ui.hbox(10, [Ui.lbl("Підприємства"), Dropdown.make(opts, b_cls, func(v):
		b_cls = int(v)
		w._do({}), 30)]))
	var ks: Array = InfEnt.types_city()
	var got: Dictionary = ct.get("got", {})
	if b_cls < 0:   # the makers of what the town gets least of, and of what its works stand for
		var want := {}
		for r in ct.get("nd", {}):
			if float(got.get(r, 1.0)) < .9:
				want[r] = true
		for e in I.ents:
			if int(e.city) == int(ct.id) and str(e.get("lim", "")).begins_with("raw:"):
				want[str(e.lim).substr(4)] = true
		ks = ks.filter(func(k): return want.has(String(InfData.FAC[k].out.keys()[0])))
		ks = ks.filter(func(k): return InfEnt.tier(k) <= lv + 1)
	else:   # a class picked: all its works, those of later levels locked with the level they need
		ks = ks.filter(func(k): return int(InfData.FAC[k].c) == b_cls)
	ks.sort_custom(func(a, b): return InfEnt.tier(a) * 1e12 + InfEnt.cost_of(a) < InfEnt.tier(b) * 1e12 + InfEnt.cost_of(b))
	rows = []
	for k in ks:
		var F: Dictionary = InfData.FAC[k]
		var kk: String = k
		var err := InfEnt.err_city(sim, c, ct, k)
		var r0: String = F.out.keys()[0]
		var made := float(F.out[r0]) * InfEnt.cap_of(k, 1)
		var cls: Array = InfData.CLS[int(F.c)]
		var ins := []
		for r in InfData.ins(k, 0):
			if not InfSim.minor(k, r):
				ins.append(InfData.rn(r).to_lower())
		var sub_ := "%s %s %s/добу" % ["дає" if ins.is_empty() else "з: " + ", ".join(ins) + " → ", InfData.num(made), InfData.unit(r0)]
		var nm := Ui.hbox(8, [Ui.icon(cls[2], 16, Color(cls[3]) if err == "" else Ui.MUTED), Ui.vbox(0, [Windows._b(F.n, 13), _wrap(sub_, 11)])])
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var act: Control = _why(err) if err != "" else Windows._btn("Будувати", "pri sm", "crane", func(): w._do(InfEnt.order(sim, c, kk, int(ct.id))), true,
			"%s: %s, %d дн. Рівень 1 — %d%% звичайної потужності; далі покращуйте за досвід." % [F.n, _usd(InfEnt.price(sim, k)), roundi(InfEnt.dur(sim, k)), roundi(float(InfEnt.LVL_CAP[1]) * 100)])
		rows.append([nm, Ui.num(_usd(InfEnt.price(sim, k)), 12), Ui.num("%d дн." % roundi(InfEnt.dur(sim, k)), 12, Ui.FG2), act])
	body.add_child(_tb([["Підприємство", 0, false], ["Ціна", 70, true], ["Строк", 54, true], ["", 110, false]], rows,
		"Місту всього вистачає з того, що можна збудувати тут. Шахти, кар'єри, свердловини, ферми й лісгоспи будуються на родовищах — клікніть родовище на мапі."))
	body.add_child(Ui.hint("Шахти, ферми, лісгоспи й свердловини стоять на родовищах своїх зон (шар «Природні ресурси») і працюють від найближчого міста до %d км. Досвід держави росте з виробництва й будівництва: нові рівні відкривають складніші заводи, очки досвіду йдуть на покращення." % roundi(InfEnt.REACH), "bulb"))


static func _why(t: String) -> Label:
	var l := Ui.label(t, 11, Ui.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 110
	return l


static func _wrap(t: String, fs: int) -> Label:
	var l := Ui.label(t, fs, Ui.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 160
	return l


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
	var go := []
	for c in ids:
		var cc: int = c
		var S := Polity.of(sim, c)
		var nm := Ui.vbox(0, [_flag_name(c), Ui.label(Polity.SPEC[S.spec][0], 11, Ui.MUTED)])
		go.append(func(): w._do({"inf_state": cc}))   # the whole row: the state's card and the map over it
		var cells := [nm, Ui.num(Ui.people(float(pop.get(c, 0.0))), 13), Ui.num(_usd(float(I.c[c].get("out_d", 0.0))), 13)]
		for r in ["power", "water_p", "heat"]:
			var q := InfSim.ratio(I, c, r)
			cells.append(Ui.num(_pct(q), 13, _q_col(q)))
		cells.append(Ui.num("%d%%" % roundi(float(I.c[c].tariff) * 100.0), 13, Ui.FG2))
		rows.append(cells)
	var tb := _tb([["Держава", 0, false], ["Населення", 74, true], ["Випуск/добу", 84, true], ["Енерг.", 46, true], ["Вода", 42, true], ["Тепло", 44, true], ["Мито", 40, true]], rows)
	_link_rows(tb, go)
	body.add_child(tb)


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
	cb.add_child(_stats([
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
