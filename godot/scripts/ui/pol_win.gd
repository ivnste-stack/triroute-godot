class_name PolWin
extends RefCounted
## «Держава»: the windows of the economic-political mode, in the style of the others. «Держава» — the player's
## country: its picture, its resources and the split of its budget (five lines with sliders, the rest to the
## treasury); «Світ» — every state of the world, the strongest first, and the card of the one picked.

const D = preload("res://scripts/logistics/game_data.gd")
static var picked := -1   # the state open in «Світ»

var w: Windows
var sim: Sim


func _init(w_: Windows) -> void:
	w = w_
	sim = w_.sim


static func _bn(x: float) -> String:   # billions of dollars
	return "$%s млрд" % (Ui._f(x, 1) if x < 100 else Ui.grp(roundi(x)))


# ====================================================================== the player's country
func state(body: VBoxContainer) -> void:
	var cid: int = int(sim.CO.pol.me)
	body.add_child(_head(cid))
	_card(body, cid)
	body.add_child(Windows._sect("Державний бюджет"))
	body.add_child(_budget(cid))


func _head(cid: int) -> Control:
	var s: Dictionary = sim.states[cid]
	var fl := Flags.rect(s, 54, 36)
	fl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return Ui.hbox(12, [fl, Ui.vbox(2, [Windows._b(s.full, 17), Ui.label("%s · %s: %s" % [Polity.gov(sim, cid), s.title, s.leader], 13, Ui.FG2)])])


## the picture of a country: its numbers, what it lives by, its resources
func _card(body: VBoxContainer, cid: int) -> void:
	var S := Polity.of(sim, cid)
	var g: Dictionary = Polity.geo(sim)[cid]
	var tone := func(v: float, good: float, bad: float, up_good: bool) -> String:
		if up_good:
			return "good" if v >= good else ("bad" if v <= bad else "")
		return "good" if v <= good else ("bad" if v >= bad else "")
	body.add_child(Windows._grid(4, [
		Windows._stat("Населення", Ui.people(S.pop), "", ""),
		Windows._stat("Територія", "%s трикутників" % Ui.grp(g.tri), "острівна держава" if g.island else ("%d%% узбережжя" % int(g.coast * 100) if g.coast > .2 else ""), ""),
		Windows._stat("ВВП", _bn(S.gdp), "ріст %s%.1f%% на рік" % ["+" if S.growth >= 0 else "", S.growth], "", "good" if S.growth > 2 else ("bad" if S.growth < 0 else "")),
		Windows._stat("Державний бюджет", _bn(Polity.budget(S)), "на рік · податки %d%% ВВП" % int(S.tax * 100), ""),
		Windows._stat("Стабільність", "%d%%" % int(S.stab), "", Windows._tip("Стабільність", "Медицина й соціальні програми її піднімають, безробіття, корупція й перевитрата бюджету — опускають."), tone.call(S.stab, 65, 35, true)),
		Windows._stat("Корупція", "%d%%" % int(S.corr), "", Windows._tip("Корупція", "Освіта й стабільна держава її знижують."), tone.call(S.corr, 12, 35, false)),
		Windows._stat("Безробіття", "%.1f%%" % S.unemp, "", Windows._tip("Безробіття", "Інфраструктура створює робочі місця, соціальні програми підтримують."), tone.call(S.unemp, 5, 12, false)),
		Windows._stat("Політичний вплив", "%s очок" % Ui.grp(Polity.influence(S)), "", Windows._tip("Політичний вплив", "Вага держави у світі: економіка, армія, населення й стабільність."))]))
	var sp: Array = Polity.SPEC[S.spec]
	var mr: Dictionary = D.RES[int(S.main)]
	body.add_child(Windows._grid(4, [
		Windows._stat("Форма правління", Polity.gov(sim, cid), ""),
		Windows._stat("Спеціалізація", sp[0], ""),
		Windows._stat("Основний ресурс", mr.n, ""),
		Windows._stat("Скарбниця / борг", _bn(S.treasury), "борг %s" % _bn(S.debt), "", "bad" if S.debt > S.gdp else "")]))
	# the resources: what the land gives, and what it does not (trade and diplomacy for that)
	body.add_child(Windows._sect("Ресурси"))
	var rg := HFlowContainer.new()
	rg.add_theme_constant_override("h_separation", 8)
	rg.add_theme_constant_override("v_separation", 8)
	var missing := []
	for k in D.RES.size():
		var r: Dictionary = D.RES[k]
		var d: float = S.dep[k]
		if d <= 0:
			missing.append(r.n.to_lower())
		var lv := "немає" if d <= 0 else ("мало" if d < .5 else ("достатньо" if d < 1.3 else ("багато" if d < 2.5 else "дуже багато")))
		var col := Ui.MUTED if d <= 0 else (Ui.GOOD if d >= 1.3 else Ui.FG)
		var c := Ui.vbox(2, [Ui.hbox(6, [Ui.icon(r.ic, 15, col), Ui.label(r.n, 12, Ui.FG if d > 0 else Ui.MUTED)]), Ui.label(lv, 11, col)])
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Ui.box(Ui.GLASS_LO, Ui.ACCENT if k == int(S.main) else Ui.LINE, 1, Vector4(10, 8, 10, 8)))
		p.custom_minimum_size.x = 150
		p.tooltip_text = r.get("tip", "")
		p.add_child(c)
		rg.add_child(p)
	body.add_child(rg)
	if missing.size():
		body.add_child(Ui.hint("[b]Власних родовищ немає:[/b] %s. Ці ресурси доведеться купувати в інших держав — торгівля й дипломатія." % ", ".join(missing), "trade"))


## the split of the budget: a bar of the five lines and a slider each, the rest to the treasury
func _budget(cid: int) -> Control:
	var S := Polity.of(sim, cid)
	var bud := Polity.budget(S)
	var v := Ui.vbox(10)
	v.add_child(Ui.label("Державний бюджет / рік", 12, Ui.FG2))
	v.add_child(Ui.num(_bn(bud), 22))
	var bar := Control.new()
	bar.custom_minimum_size.y = 10
	bar.draw.connect(func():
		var x := 0.0
		var W := bar.size.x
		bar.draw_rect(Rect2(0, 0, W, 10), Color(1, 1, 1, .08))
		for L in Polity.LINES:
			var f: float = S.alloc[L[0]]
			bar.draw_rect(Rect2(x, 0, W * f, 10), Color(L[2]))
			x += W * f)
	v.add_child(bar)
	var left_v := Ui.num("", 18)
	var spent_v := Ui.num("", 18)
	var labs := {}
	var refresh := func() -> void:
		var sh := Polity.spent_share(S)
		left_v.text = ("+" if sh <= 1 else "−") + _bn(absf(bud * (1 - sh)))
		left_v.add_theme_color_override("font_color", Ui.GOOD if sh <= 1 else Ui.BAD)
		spent_v.text = "%d%%" % int(round(sh * 100))
		for k in labs:
			labs[k].text = "%d%%  %s" % [int(round(S.alloc[k] * 100)), _bn(bud * S.alloc[k])]
		bar.queue_redraw()
	for L in Polity.LINES:
		var key: String = L[0]
		var dot := ColorRect.new()
		dot.color = Color(L[2])
		dot.custom_minimum_size = Vector2(9, 9)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var nm := Ui.label(L[1], 13, Ui.FG)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var val := Ui.label("", 12, Ui.FG2, Ui.font("mono", 600))
		labs[key] = val
		var sl := HSlider.new()
		sl.min_value = 0
		sl.max_value = 60
		sl.step = 1
		sl.value = S.alloc[key] * 100
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.focus_mode = Control.FOCUS_NONE
		sl.value_changed.connect(func(x):
			S.alloc[key] = x / 100.0
			refresh.call())
		sl.drag_ended.connect(func(_c): w._do(Polity.act_alloc(sim, {key: sl.value / 100.0})))
		v.add_child(Ui.vbox(4, [Ui.hbox(8, [dot, nm, val]), sl]))
	refresh.call()
	v.add_child(Windows._card_rule())
	v.add_child(Windows._grid(2, [Ui.vbox(2, [Ui.label("Залишок бюджету", 12, Ui.FG2), left_v]), Ui.vbox(2, [Ui.label("Видатки", 12, Ui.FG2), spent_v])]))
	var rb := Windows._btn("Скинути розподіл", "", "refresh", func(): w._do(Polity.act_reset(sim)))
	rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(rb)
	v.add_child(Ui.hint("Оборона — армія. Медицина й соціальні програми — стабільність. Освіта та наука — технології, ріст і менша корупція. Інфраструктура — робочі місця й ріст ВВП. Що лишається — у скарбницю щомісяця, перевитрата — у борг.", "coins"))
	return Windows._blk(v)


# ====================================================================== the world
func world(body: VBoxContainer) -> void:
	var me: int = int(sim.CO.pol.me)
	var ids := range(sim.states.size())
	ids.sort_custom(func(a, b): return Polity.influence(Polity.of(sim, a)) > Polity.influence(Polity.of(sim, b)))
	body.add_child(Ui.hint("Держави світу, найвпливовіші першими. Клік по рядку — картка держави. Жодна не має всіх ресурсів: кожна залежить від торгівлі.", "globe"))
	var rows := []
	for cid in ids:
		var S := Polity.of(sim, cid)
		var s: Dictionary = sim.states[cid]
		var fl := Flags.rect(s, 24, 16)
		fl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var nm := Ui.hbox(8, [fl, Ui.vbox(0, [Windows._b(s.name + (" · ви" if cid == me else ""), 13, Ui.ACCENT if cid == me else Ui.FG), Ui.label(Polity.gov(sim, cid), 11, Ui.MUTED)])])
		nm.mouse_filter = Control.MOUSE_FILTER_STOP
		nm.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var c: int = cid
		nm.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			picked = -1 if picked == c else c
			w._do({}))
		rows.append([nm, Ui.num(_bn(S.gdp), 13), Ui.num(Ui.people(S.pop), 13), Ui.num("%d%%" % int(S.stab), 13, Ui.GOOD if S.stab >= 65 else (Ui.BAD if S.stab < 35 else Ui.FG)),
			Ui.label(D.RES[int(S.main)].n, 12, Ui.FG2), Ui.num(Ui.grp(Polity.influence(S)), 13)])
	if picked >= 0 and picked < sim.states.size():
		body.add_child(Windows._sect(sim.states[picked].name))
		var cb := Ui.vbox(10)
		var hd := _head(picked)
		cb.add_child(hd)
		if picked != me and sim.CO.pol.has("ec"):   # what to do with it: talk, trade or fight
			var pk: int = picked
			var on: bool = sim.CO.pol.ec.embargo.has(pk) or sim.CO.pol.ec.embargo.has(str(pk))
			var rl := PolDip.rel(sim, me, pk) if sim.CO.pol.has("dip") else 0.0
			var info := Ui.label(("Відносини з вами: %+d · війна" if sim.CO.pol.has("war") and PolWar.at_war(sim, me, pk) != null else "Відносини з вами: %+d · мир") % int(rl), 12, Ui.GOOD if rl >= 30 else (Ui.BAD if rl <= -30 else Ui.FG2))
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cb.add_child(Ui.hbox(6, [info,
				Windows._btn("Дипломатія", "sm", "handshake", func():
					dpick = pk
					w.open_window("polDip")),
				Windows._btn("Війна", "sm", "swords", func():
					wpick = pk
					w.open_window("polWar")),
				Windows._btn("Зняти ембарго" if on else "Ембарго", "sm", "lock", func(): w._do(PolEcon.act_embargo(sim, pk)))]))
		_card(cb, picked)
		body.add_child(Windows._blk(cb, Ui.LINE_HI))
	body.add_child(Windows._sect("Держави · %d" % ids.size()))
	body.add_child(Windows._table([["Держава", 0, false], ["ВВП", 110, true], ["Населення", 90, true], ["Стабільність", 90, true], ["Основний ресурс", 150, false], ["Вплив", 70, true]], rows))


# ====================================================================== the economy
func economy(body: VBoxContainer) -> void:
	var E := PolEcon.me_ec(sim)
	var S := Polity.of(sim, int(sim.CO.pol.me))
	var ec: Dictionary = sim.CO.pol.ec
	# the transport: what the country moved of what it made
	var fr: float = E.get("freight", 0.0)
	var cp: float = E.cap
	body.add_child(Windows._grid(4, [
		Windows._stat("Підприємств", str(E.ents.size()), "працівників ≈ %s тис." % Ui.grp(roundi(E.get("jobs", 0.0)))),
		Windows._stat("Перевезено за місяць", "%s тис. т" % Ui.grp(roundi(minf(fr, cp))), "із %s тис. т вироблених" % Ui.grp(roundi(fr)), "", "bad" if fr > cp else ""),
		Windows._stat("Пропускна здатність", "%s тис. т" % Ui.grp(roundi(cp)), "дороги, залізниці й порти",
			Windows._tip("Пропускна здатність", "Скільки вантажів транспорт країни перевозить за місяць. Що понад неї — лишається на складах і не продається. Розширюється витратами на інфраструктуру.")),
		Windows._stat("Торговий баланс", ("+" if E.trade >= 0 else "−") + "$%s млн" % Ui.grp(roundi(absf(E.trade))), "за місяць", "", "good" if E.trade >= 0 else "bad")]))
	if fr > cp:
		body.add_child(Ui.hint("Транспорт не встигає: %s тис. т продукції лишилося на складах. Збільште витрати на інфраструктуру в бюджеті." % Ui.grp(roundi(fr - cp)), "truck", Ui.WARN))
	# the goods: made, used, bought, sold, in store, short
	body.add_child(Windows._sect("Баланс товарів за місяць"))
	var rows := []
	for g in PolEcon.ORDER:
		var G: Dictionary = PolEcon.GOODS[g]
		var b: Dictionary = E.bal.get(g, {})
		var sh: float = b.get("short", 0.0)
		var st: Control = Ui.pill("дефіцит %d%%" % int(sh * 100), "bad", "alert") if sh > .03 else (Ui.pill("надлишок", "good") if b.get("ex", 0.0) > 0 else Ui.label("", 11))
		rows.append([Ui.hbox(6, [Ui.icon(G.ic, 14, Ui.FG2), Ui.label(G.n, 12, Ui.FG)]), Ui.num(_q(b.get("made", 0.0)), 12), Ui.num(_q(b.get("use", 0.0)), 12),
			Ui.num(_q(b.get("im", 0.0)), 12), Ui.num(_q(b.get("ex", 0.0)), 12), Ui.num(_q(E.stock.get(g, 0.0)), 12), st])
	body.add_child(Windows._table([["Товар", 0, false], ["Вироблено", 80, true], ["Потреба", 80, true], ["Імпорт", 70, true], ["Експорт", 70, true], ["Склад", 80, true], ["", 110, false]], rows))
	body.add_child(Ui.label("Одиниці: тис. т (руда, вугілля, нафта, зерно, сталь, пальне, продукти, добрива), млн м³ газу, т урану й металів, ГВт·год, млн шт чипів, млн упаковок ліків, тис. шт техніки.", 11, Ui.MUTED))
	# the enterprises
	body.add_child(Windows._sect("Підприємства · %d" % E.ents.size()))
	var er := []
	for i in E.ents.size():
		var e: Dictionary = E.ents[i]
		var T: Dictionary = PolEcon.ENT[e.t]
		var cap := PolEcon.cap_of(sim, e)
		var ins := []
		for k in T.in:
			ins.append(PolEcon.GOODS[k].n.to_lower())
		var idx: int = i
		var bs := Ui.hbox(6, [Windows._btn("Рівень %d" % (e.lvl + 1), "sm", "up", func(): w._do(PolEcon.act_upgrade(sim, idx)), e.lvl < 10 and S.treasury >= PolEcon.build_cost(e.t) * .8,
			Windows._tip("Покращити", "$%.1f млрд зі скарбниці: потужність +1 рівень" % (PolEcon.build_cost(e.t) * .8)))])
		if e.wear > .15:
			bs.add_child(Windows._btn("Ремонт", "sm", "gear", func(): w._do(PolEcon.act_repair(sim, idx)), true, Windows._tip("Модернізація", "Знос %d%% знижує випуск. $%.2f млрд" % [int(e.wear * 100), PolEcon.build_cost(e.t) * e.lvl * .25 * e.wear])))
		er.append([Ui.vbox(0, [Ui.hbox(6, [Ui.icon(T.ic, 14, Ui.FG2), Windows._b(T.n, 12)]), Ui.label("%s · %s" % [T.br, ("з: %s" % ", ".join(ins)) if ins.size() else "видобуток"], 11, Ui.MUTED)]),
			Ui.num("%d" % e.lvl, 12), Ui.num("%s / %s" % [_q(e.made), _q(cap)], 12), Ui.num("%d%%" % int(e.wear * 100), 12, Ui.BAD if e.wear > .4 else Ui.FG2),
			Ui.num(("+" if e.profit >= 0 else "−") + "$%s млн" % Ui.grp(roundi(absf(e.profit))), 12, Ui.GOOD if e.profit >= 0 else Ui.BAD), bs])
	body.add_child(Windows._table([["Підприємство", 0, false], ["Рівень", 50, true], ["Випуск / потужність", 130, true], ["Знос", 50, true], ["Прибуток", 100, true], ["", 190, false]], er))
	# building
	body.add_child(Windows._sect("Побудувати"))
	body.add_child(Ui.hint("Підприємство заробляє лише на тому, що виробить і продасть: йому потрібні сировина, енергія й транспорт. Будівництво — зі скарбниці держави ($%.1f млрд зараз)." % S.treasury, "factory"))
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 6)
	fl.add_theme_constant_override("v_separation", 6)
	for t in PolEcon.ENT:
		var T: Dictionary = PolEcon.ENT[t]
		var raw: Variant = PolEcon.GOODS[T.out].get("raw")
		var ok: bool = raw == null or S.dep[Polity._ri(raw)] > 0
		var tt: String = t
		var b := Windows._btn("%s · $%.1f млрд" % [T.n, PolEcon.build_cost(t)], "sm", T.ic, func(): w._do(PolEcon.act_build(sim, tt)), ok and S.treasury >= PolEcon.build_cost(t),
			Windows._tip(T.n, "Виробляє: %s" % PolEcon.GOODS[T.out].n.to_lower() if ok else "Немає родовища"))
		fl.add_child(b)
	body.add_child(fl)


static func _q(x: float) -> String:
	return Ui.grp(roundi(x)) if absf(x) >= 10 else Ui._f(x, 1)


# ====================================================================== the world market
func market(body: VBoxContainer) -> void:
	var ec: Dictionary = sim.CO.pol.ec
	body.add_child(Ui.hint("Ціни формують попит і пропозиція всіх держав: дефіцит їх піднімає, надлишок опускає. Дорогий товар вигідно виробляти, дешевий — купувати.", "chart"))
	var rows := []
	for g in PolEcon.ORDER:
		var G: Dictionary = PolEcon.GOODS[g]
		var p: float = ec.price[g]
		var ch: float = p / ec.last[g] - 1.0
		var vs: float = p / G.p - 1.0
		var tops := []
		for cid in ec.st:
			var x: float = ec.st[cid].bal.get(g, {}).get("ex", 0.0)
			if x > 0:
				tops.append([x, int(cid)])
		tops.sort_custom(func(a, b): return a[0] > b[0])
		var gg: String = g
		var ban := Windows._toggle(ec.ban.get(g, false), func(): w._do(PolEcon.act_ban(sim, gg)), "Заборонити експорт: усе вироблене лишається в країні")
		ban.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		rows.append([Ui.hbox(6, [Ui.icon(G.ic, 14, Ui.FG2), Ui.label(G.n, 12, Ui.FG)]), Ui.num("$%s" % Ui._f(p, 2 if p < 10 else 1), 12),
			Ui.num("%s%d%%" % ["+" if ch >= 0 else "", int(round(ch * 100))], 12, Ui.BAD if ch > .05 else (Ui.GOOD if ch < -.05 else Ui.FG2)),
			Ui.num("%s%d%%" % ["+" if vs >= 0 else "", int(round(vs * 100))], 12, Ui.FG2),
			Ui.label(", ".join(tops.slice(0, 2).map(func(x): return sim.states[x[1]].name)), 11, Ui.MUTED), ban])
	body.add_child(Windows._sect("Ціни за одиницю"))
	body.add_child(Windows._table([["Товар", 0, false], ["Ціна, $ млн", 90, true], ["За місяць", 80, true], ["Від базової", 90, true], ["Головні експортери", 190, false], ["Без експорту", 90, false]], rows))
	# the trade policy
	body.add_child(Windows._sect("Торгова політика"))
	var tv := Ui.num("%d%%" % int(ec.tariff * 100), 15)
	var sl := HSlider.new()
	sl.min_value = 0
	sl.max_value = 50
	sl.step = 1
	sl.value = ec.tariff * 100
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.focus_mode = Control.FOCUS_NONE
	sl.value_changed.connect(func(x): tv.text = "%d%%" % int(x))
	sl.drag_ended.connect(func(_c): w._do(PolEcon.act_tariff(sim, sl.value / 100.0)))
	var tl := Ui.lbl("Імпортне мито")
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(Windows._blk(Ui.vbox(8, [Ui.hbox(8, [tl, tv]), sl, Ui.label("Мито — дохід скарбниці, але імпорт дорожчає й країна купує менше: дефіцит може зрости.", 12, Ui.FG2)])))
	var em: Array = ec.embargo.keys()
	body.add_child(Ui.label(("Ембарго: %s" % ", ".join(em.map(func(x): return sim.states[int(x)].name))) if em.size() else "Ембарго немає: вводиться в картці держави у вікні «Світ».", 12, Ui.FG2))


# ====================================================================== diplomacy
static var dpick := -1     # the state picked in «Дипломатія»
static var term := 24      # the term of a proposed treaty, months
static var bloc_name := ""
static var bloc_type := "econ"


func _flag_name(cid: int, size := 13) -> Control:
	var fl := Flags.rect(sim.states[cid], 24, 16)
	return Ui.hbox(8, [fl, Windows._b(sim.states[cid].name, size)])


## what a treaty holds: its delivery, its payments, its fee
func _terms(t: Dictionary) -> String:
	var me: int = int(sim.CO.pol.me)
	match t.kind:
		"energy", "resource":
			var G: Dictionary = PolEcon.GOODS[t.terms.g]
			return ("Отримуєте %s %s %s на місяць за $%s" if t.a == me else "Постачаєте %s %s %s на місяць за $%s") % [_q(t.terms.q), G.u, G.n.to_lower(), Ui._f(t.terms.p, 2)]
		"loan":
			return ("Виплачуєте %s на місяць" if t.a == me else "Отримуєте %s на місяць") % _bn(t.terms.pay)
	var f := PolDip.fee(sim, t.kind, t.a, t.b)
	return "Внесок %s на місяць" % _bn(f) if f > 0 else PolDip.KINDS[t.kind].d


func diplomacy(body: VBoxContainer) -> void:
	var P: Dictionary = sim.CO.pol
	var me: int = int(P.me)
	var dip: Dictionary = P.dip
	var mine := PolDip.treaties_of(sim, me)
	var friends := 0
	var rivals := 0
	for c in sim.states.size():
		if c != me:
			var r := PolDip.rel(sim, me, c)
			friends += 1 if r >= 30 else 0
			rivals += 1 if r <= -30 else 0
	var tr := PolDip.trust(sim, me)
	body.add_child(Windows._grid(4, [
		Windows._stat("Довіра світу", "%d%%" % int(tr), "розірвано договорів: %d" % dip.broken, Windows._tip("Довіра світу", "Від неї залежить, чи погодяться інші держави на ваші пропозиції. Кожен розірваний договір її знижує для всіх, з часом вона повільно відновлюється."), "good" if tr >= 65 else ("bad" if tr < 40 else "")),
		Windows._stat("Чинних договорів", str(mine.size()), ""),
		Windows._stat("Дружні держави", str(friends), "відносини від +30"),
		Windows._stat("Суперники", str(rivals), "відносини до −30", "", "bad" if rivals > friends else "")]))
	# the offers from the world
	var offers: Array = dip.offers
	if offers.size():
		body.add_child(Windows._sect("Пропозиції · %d" % offers.size()))
		for o in offers:
			var K: Dictionary = PolDip.KINDS[o.kind]
			var id: int = o.id
			var tt: Dictionary = o.duplicate()
			tt.terms = o.terms.duplicate()
			if o.kind in ["energy", "resource"]:
				tt.terms.p = P.ec.price[o.terms.get("g", "energy")]
			if o.kind == "loan":
				tt.terms.pay = float(o.terms.amt) * (1.0 + .06 * o.months / 12.0) / o.months
			var txt := Ui.vbox(2, [Ui.hbox(8, [Ui.icon(K.ic, 16, Ui.ACCENT), Windows._b(K.n, 14), Ui.label("%d міс." % o.months, 12, Ui.FG2)]),
				_flag_name(o.from, 12), Ui.label(_terms(tt), 12, Ui.FG2)])
			if o.kind == "loan":
				txt.add_child(Ui.label(("Позика %s вам" if o.a == me else "Ви позичаєте %s") % _bn(o.terms.amt), 12, Ui.FG2))
			txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			body.add_child(Windows._blk(Ui.hbox(10, [txt, Windows._btn("Підписати", "pri sm", "check", func(): w._do(PolDip.act_offer(sim, id, true))),
				Windows._btn("Відхилити", "sm", "close", func(): w._do(PolDip.act_offer(sim, id, false)))]), Ui.LINE_HI))
	# the player's treaties
	body.add_child(Windows._sect("Ваші договори · %d" % mine.size()))
	var rows := []
	for t in mine:
		var K: Dictionary = PolDip.KINDS[t.kind]
		var other: int = t.b if t.a == me else t.a
		var tid: int = t.id
		rows.append([Ui.hbox(6, [Ui.icon(K.ic, 14, Ui.FG2), Windows._b(K.n, 12)]), _flag_name(other, 12), Ui.label(_terms(t), 11, Ui.FG2),
			Ui.num("ще %d міс." % maxi(0, int(t.until) - int(P.month)), 12),
			Windows._btn("Розірвати", "sm", "close", func(): w._do(PolDip.act_break(sim, tid)), true,
				Windows._tip("Розірвати договір", "Довіра світу впаде на %d, відносини з партнером — на %d." % [int(K.breach * .6), int(K.breach * 1.5)]))])
	body.add_child(Windows._table([["Договір", 0, false], ["Партнер", 150, false], ["Умови", 250, false], ["Термін", 80, true], ["", 110, false]], rows, "Договорів немає: запропонуйте їх державам нижче."))
	# the picked state: what it would sign
	if dpick >= 0 and dpick != me and dpick < sim.states.size():
		body.add_child(Windows._sect("Запропонувати: %s" % sim.states[dpick].name))
		body.add_child(_propose(dpick))
	# the relations with every state
	body.add_child(Windows._sect("Відносини"))
	body.add_child(Ui.hint("Відносини залежать від ідеологій, спільного кордону й договорів. Клік по рядку — запропонувати договір.", "handshake"))
	var ids := range(sim.states.size()).filter(func(c): return c != me)
	ids.sort_custom(func(a, b): return PolDip.rel(sim, me, a) > PolDip.rel(sim, me, b))
	var rr := []
	for c in ids:
		var r := PolDip.rel(sim, me, c)
		var nm := _flag_name(c, 12)
		nm.mouse_filter = Control.MOUSE_FILTER_STOP
		nm.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var cc: int = c
		nm.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			dpick = -1 if dpick == cc else cc
			w._do({}))
		var A: Variant = PolDip.ally_of(sim, c)
		var ks := PolDip.treaties_of(sim, c).filter(func(t): return t.a == me or t.b == me).map(func(t): return PolDip.KINDS[t.kind].n.to_lower())
		rr.append([nm, Ui.num("%+d" % int(r), 13, Ui.GOOD if r >= 30 else (Ui.BAD if r <= -30 else Ui.FG)), Ui.label(Polity.gov(sim, c), 11, Ui.FG2),
			Ui.label(A.name if A != null else "—", 11, Ui.FG2), Ui.label(", ".join(ks) if ks.size() else "—", 11, Ui.MUTED)])
	body.add_child(Windows._table([["Держава", 0, false], ["Відносини", 80, true], ["Форма правління", 170, false], ["Альянс", 150, false], ["Договори з вами", 220, false]], rr))


## the treaties the picked state could sign, with the chance it does
func _propose(cid: int) -> Control:
	var P: Dictionary = sim.CO.pol
	var v := Ui.vbox(10)
	v.add_child(_head(cid))
	var tl := Ui.lbl("Термін договору")
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var th := Ui.hbox(6, [tl])
	for m in [12, 24, 36, 60]:
		var mm: int = m
		th.add_child(Windows._btn("%d міс." % m, "pri sm" if term == m else "sm", "", func():
			term = mm
			w._do({})))
	v.add_child(th)
	# what it has over to sell: the resource contract takes its biggest surplus
	var E: Dictionary = P.ec.st.get(str(cid), {})
	var best := ""
	var bx := 0.0
	for g in PolEcon.ORDER:
		var x: float = E.get("bal", {}).get(g, {}).get("ex", 0.0)
		if g != "energy" and x > bx:
			bx = x
			best = g
	var ex_e: float = E.get("bal", {}).get("energy", {}).get("ex", 0.0)
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 6)
	fl.add_theme_constant_override("v_separation", 6)
	for k in PolDip.KIND_ORDER:
		var K: Dictionary = PolDip.KINDS[k]
		var terms := {}
		var extra := ""
		match k:
			"energy":
				terms = {"q": snappedf(ex_e * .5, .1)}
				extra = "%s %s на місяць" % [_q(terms.q), PolEcon.GOODS.energy.u]
			"resource":
				if best != "":
					terms = {"g": best, "q": snappedf(bx * .5, .1)}
					extra = "%s %s %s на місяць" % [_q(terms.q), PolEcon.GOODS[best].u, PolEcon.GOODS[best].n.to_lower()]
			"loan":
				terms = {"amt": snappedf(Polity.of(sim, int(P.me)).gdp * .02, .1)}
				extra = "Позика %s під 6%% річних" % _bn(terms.amt)
		var kk: String = k
		var ch := PolDip.chance(sim, int(P.me), cid, k, terms)
		var war: bool = K.get("war", false)
		var tip := Windows._tip(K.n, ("%s\n%s" % [K.d, extra]) if extra != "" else K.d)
		if war:
			tip = Windows._tip(K.n, "%s\n%s" % [K.d, "Укладається під час війни."])
		var b := Windows._btn("%s · %d%%" % [K.n, int(ch * 100)] if not war else K.n, "sm", K.ic, func(): w._do(PolDip.act_propose(sim, cid, kk, term, terms)),
			ch > 0 and not (k == "resource" and best == "") and not (k == "energy" and ex_e <= 0), tip)
		fl.add_child(b)
	v.add_child(fl)
	v.add_child(Ui.label("Відсоток — імовірність, що уряд погодиться: від відносин, довіри до вас і того, що він отримує.", 12, Ui.FG2))
	return Windows._blk(v, Ui.LINE_HI)


# ====================================================================== alliances
func _bloc_flag(A: Dictionary, wd := 36.0, ht := 24.0) -> Control:
	return Flags.rect({"flag": A.flag, "color": A.flag.cols[0]}, wd, ht)


func alliances(body: VBoxContainer) -> void:
	var P: Dictionary = sim.CO.pol
	var me: int = int(P.me)
	var A: Variant = PolDip.ally_of(sim, me)
	if A != null:
		_my_bloc(body, A)
	else:
		body.add_child(Windows._sect("Заснувати альянс"))
		var v := Ui.vbox(10)
		var e := LineEdit.new()
		e.placeholder_text = "Назва альянсу"
		e.text = bloc_name
		e.text_changed.connect(func(x): bloc_name = x)
		v.add_child(e)
		var th := HFlowContainer.new()
		th.add_theme_constant_override("h_separation", 6)
		for t in PolDip.ALLY_T:
			var tt: String = t
			th.add_child(Windows._btn(PolDip.ALLY_T[t], "pri sm" if bloc_type == t else "sm", "", func():
				bloc_type = tt
				w._do({})))
		v.add_child(th)
		v.add_child(Ui.label(_charter(bloc_type), 12, Ui.FG2))
		v.add_child(Windows._btn("Заснувати", "pri", "flag", func(): w._do(PolDip.act_create(sim, bloc_name, bloc_type))))
		body.add_child(Windows._blk(v))
	# the blocs of the world
	var rows := []
	for B in P.dip.allies:
		if A != null and B.id == A.id:
			continue
		var J := PolDip.joint(sim, B)
		var bid: int = B.id
		var asked: bool = B.votes.any(func(x): return x.subj == "join" and x.target == me)
		var act: Control = Ui.label("", 11)
		if A == null:
			act = Windows._btn("Заявка подана" if asked else "Подати заявку", "sm", "send", func(): w._do(PolDip.act_vote_open(sim, bid, "join", me)), not asked,
				Windows._tip("Вступ", "Члени альянсу проголосують за вас за своїми відносинами з вами."))
		rows.append([Ui.hbox(8, [_bloc_flag(B, 24, 16), Ui.vbox(0, [Windows._b(B.name, 12), Ui.label("лідер: %s" % sim.states[B.leader].name, 11, Ui.MUTED)])]),
			Ui.label(PolDip.ALLY_T[B.type], 12, Ui.FG2), Ui.num(str(B.members.size()), 12), Ui.num(_bn(J.gdp), 12), act])
	body.add_child(Windows._sect("Альянси світу · %d" % rows.size()))
	body.add_child(Windows._table([["Альянс", 0, false], ["Тип", 160, false], ["Членів", 60, true], ["Спільний ВВП", 110, true], ["", 140, false]], rows, "Інших альянсів поки немає."))
	body.add_child(Ui.hint("Слабші держави об'єднуються проти надто сильних: коли одна держава значно випереджає інших, її сусіди створюють військовий союз.", "shield"))


static func _charter(t: String) -> String:
	return {"mil": "Статут: взаємна оборона, спільні навчання, допомога військами.",
		"econ": "Статут: спільний ринок і внески до бюджету — ріст ВВП членів.",
		"sci": "Статут: спільні дослідження — технології членів ростуть швидше.",
		"energy": "Статут: енергетична безпека, спільні запаси палива.",
		"uni": "Статут: і оборона, і спільний ринок — ріст ВВП членів."}[t]


func _my_bloc(body: VBoxContainer, A: Dictionary) -> void:
	var me: int = int(sim.CO.pol.me)
	var J := PolDip.joint(sim, A)
	var head := Ui.hbox(12, [_bloc_flag(A, 54, 36), Ui.vbox(2, [Windows._b(A.name, 17), Ui.label("%s · лідер: %s" % [PolDip.ALLY_T[A.type], sim.states[A.leader].name], 13, Ui.FG2)])])
	head.get_child(1).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(Windows._btn("Вийти", "sm", "close", func(): w._do(PolDip.act_leave(sim)), true, Windows._tip("Вийти з альянсу", "Колишні союзники будуть ображені.")))
	body.add_child(head)
	body.add_child(Windows._grid(4, [
		Windows._stat("Членів", str(A.members.size()), ""),
		Windows._stat("Спільний ВВП", _bn(J.gdp), ""),
		Windows._stat("Спільний бюджет", _bn(A.budget), "внесок %d%% бюджету членів" % int(A.fee * 100)),
		Windows._stat("Військова міць", Ui.grp(roundi(J.mil)), "")]))
	body.add_child(Ui.label(_charter(A.type), 12, Ui.FG2))
	# the votes
	if A.votes.size():
		body.add_child(Windows._sect("Голосування · %d" % A.votes.size()))
		for i in A.votes.size():
			var v: Dictionary = A.votes[i]
			var my := "yes" if v.yes.has(me) else ("no" if v.no.has(me) else ("abst" if v.abst.has(me) else ""))
			var ii: int = i
			var aid: int = A.id
			var t := Ui.vbox(2, [Windows._b(PolDip.vote_name(sim, v), 13), Ui.label("за %d · проти %d · утрималися %d · рішення наступного місяця" % [v.yes.size(), v.no.size(), v.abst.size()], 12, Ui.FG2)])
			t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var row := Ui.hbox(6, [t])
			for k in [["yes", "За"], ["no", "Проти"], ["abst", "Утриматися"]]:
				var kk: String = k[0]
				row.add_child(Windows._btn(k[1], "pri sm" if my == kk else "sm", "", func(): w._do(PolDip.act_vote(sim, aid, ii, kk))))
			body.add_child(Windows._blk(row, Ui.LINE_HI))
	# the members
	body.add_child(Windows._sect("Члени · %d" % A.members.size()))
	var rows := []
	for m in A.members:
		var S := Polity.of(sim, m)
		var mm: int = m
		var aid: int = A.id
		rows.append([_flag_name(m, 12), Ui.num(_bn(S.gdp), 12), Ui.num(Ui.grp(roundi(S.mil)), 12),
			Ui.num("%+d" % int(PolDip.rel(sim, me, m)), 12) if m != me else Ui.label("ви", 12, Ui.ACCENT),
			Windows._btn("Виключити", "sm", "close", func(): w._do(PolDip.act_vote_open(sim, aid, "kick", mm))) if m != me else Ui.label("", 11)])
	body.add_child(Windows._table([["Держава", 0, false], ["ВВП", 100, true], ["Армія", 70, true], ["Відносини", 80, true], ["", 120, false]], rows))
	# invite or sanction: the states outside
	body.add_child(Windows._sect("Запросити або запровадити санкції"))
	var ids := range(sim.states.size()).filter(func(c): return not A.members.has(c))
	ids.sort_custom(func(a, b): return PolDip.rel(sim, me, a) > PolDip.rel(sim, me, b))
	var rr := []
	for c in ids:
		var cc: int = c
		var aid: int = A.id
		var in_b: Variant = PolDip.ally_of(sim, c)
		var san: bool = A.sanctions.has(c)
		rr.append([_flag_name(c, 12), Ui.num("%+d" % int(PolDip.rel(sim, me, c)), 12), Ui.label(in_b.name if in_b != null else "—", 11, Ui.FG2),
			Ui.hbox(6, [Windows._btn("Запросити", "sm", "send", func(): w._do(PolDip.act_vote_open(sim, aid, "join", cc)), in_b == null),
				Ui.pill("санкції", "bad") if san else Windows._btn("Санкції", "sm", "lock", func(): w._do(PolDip.act_vote_open(sim, aid, "sanction", cc)), true,
					Windows._tip("Санкції", "Якщо альянс проголосує «за», жоден член не торгуватиме з цією державою."))])])
	body.add_child(Windows._table([["Держава", 0, false], ["Відносини", 80, true], ["Альянс", 160, false], ["", 210, false]], rr))


# ====================================================================== the army
func _pct(x: float) -> String:
	return "%d%%" % int(round(x * 100))


func army(body: VBoxContainer) -> void:
	var P: Dictionary = sim.CO.pol
	var me: int = int(P.me)
	var A := PolWar.army(sim, me)
	var S := Polity.of(sim, me)
	var men := PolWar.men_of(A)
	var eq := PolWar.eq_of(A)
	var tone := func(v: float, good: float, bad: float) -> String:
		return "good" if v >= good else ("bad" if v < bad else "")
	var exp := 0.0
	for u in A.units:
		exp += u.exp * u.men
	exp /= maxf(1.0, men)
	body.add_child(Windows._grid(4, [
		Windows._stat("Особовий склад", "%s тис." % Ui.grp(roundi(men)), "у резерві новобранців: %s тис." % Ui.grp(roundi(A.dmen))),
		Windows._stat("Техніка", Ui.grp(roundi(eq)), "%.1f на 1000 осіб · потрібно %d" % [eq / maxf(1.0, men), int(PolWar.EQ_PER)], "", tone.call(eq / maxf(1.0, men) / PolWar.EQ_PER, .9, .5)),
		Windows._stat("Військова сила", Ui.grp(roundi(PolWar.power(sim, me))), "", Windows._tip("Військова сила", "Не лише кількість: техніка та її стан, технології, досвід, мораль і постачання.")),
		Windows._stat("Оборонний бюджет", _bn(A.spent), "на місяць · утримання %s" % _bn(men * PolWar.UPK_MEN + eq * PolWar.UPK_EQ)),
		Windows._stat("Досвід", _pct(exp), "навчання до 45%, решта — у боях", "", tone.call(exp, .4, .15)),
		Windows._stat("Мораль", "%d%%" % int(A.morale), "", Windows._tip("Мораль", "Залежить від стабільності країни, постачання, втоми від війни й окупації."), tone.call(A.morale / 100.0, .6, .4)),
		Windows._stat("Постачання", _pct(A.supply), "пальне й продовольство", Windows._tip("Постачання", "Пальне й продукти зі складів країни, перевезені її транспортом. Дефіцит або перевантажений транспорт — армії бракує."), tone.call(A.supply, .9, .6)),
		Windows._stat("Стан техніки", _pct(A.cond), "", "", tone.call(A.cond, .8, .5))]))
	if A.weary > 5:
		body.add_child(Ui.hint("Втома від війни: %d%%. Вона знижує стабільність, ріст економіки й мораль армії." % int(A.weary), "alert", Ui.WARN))
	# the policy: mobilisation, what the money goes to
	body.add_child(Windows._sect("Комплектування"))
	var v := Ui.vbox(10)
	var ml := Ui.vbox(2, [Windows._b("Мобілізація", 14), Ui.label("Набір утричі швидший, а армія може вирости вп'ятеро. Ціна: ріст ВВП −0,8%, стабільність падає.", 12, Ui.FG2)])
	ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(Ui.hbox(10, [ml, Windows._toggle(A.mob, func(): w._do(PolWar.act_mob(sim)))]))
	v.add_child(Windows._card_rule())
	var fl := Ui.lbl("Пріоритет оборонного бюджету")
	fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fh := Ui.hbox(6, [fl])
	for f in PolWar.FOCUS:
		var ff: String = f
		fh.add_child(Windows._btn(PolWar.FOCUS_N[f], "pri sm" if A.focus == f else "sm", "", func(): w._do(PolWar.act_focus(sim, ff))))
	v.add_child(fh)
	var made: float = A.get("made", 0.0)
	var bought: float = A.get("bought", 0.0)
	v.add_child(Ui.label("Техніка за місяць: власне виробництво %d, закупівля за кордоном %d. Власна дешевша — для неї потрібне машинобудування." % [int(made), int(bought)], 12, Ui.FG2))
	v.add_child(Windows._card_rule())
	var al := Ui.vbox(2, [Windows._b("Автопоповнення", 14), Ui.label("Новобранці й нова техніка самі йдуть у наявні армії, першими — на фронт.", 12, Ui.FG2)])
	al.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(Ui.hbox(10, [al, Windows._toggle(A.auto, func(): w._do(PolWar.act_auto(sim)))]))
	v.add_child(Windows._btn("Сформувати армію з резерву (%s тис.)" % Ui.grp(roundi(A.dmen)), "", "plus", func(): w._do(PolWar.act_form(sim)), A.dmen >= 5.0))
	body.add_child(Windows._blk(v))
	# the formations
	var ws := PolWar.wars_of(sim, me)
	body.add_child(Windows._sect("Армії · %d" % A.units.size()))
	var rows := []
	for u in A.units:
		var uid: int = u.id
		var at: int = int(u.at)
		var where := "у резерві, обороняє країну"
		if at >= 0:
			var wr: Variant = PolWar.war(sim, at)
			if wr != null:
				where = "фронт: %s" % sim.states[wr.b if PolWar.side_of(wr, me) == "a" else wr.a].name
		var bs := Ui.hbox(6, [])
		for wr in ws:
			if wr.id != at:
				var wid: int = wr.id
				bs.add_child(Windows._btn("На фронт: %s" % sim.states[wr.b if PolWar.side_of(wr, me) == "a" else wr.a].name, "sm", "swords", func(): w._do(PolWar.act_send(sim, uid, wid))))
		if at >= 0:
			bs.add_child(Windows._btn("До резерву", "sm", "home", func(): w._do(PolWar.act_send(sim, uid, -1))))
		else:
			bs.add_child(Windows._btn("Розформувати", "sm", "close", func(): w._do(PolWar.act_disband(sim, uid))))
		rows.append([Ui.vbox(0, [Windows._b(u.name, 12), Ui.label(where, 11, Ui.ACCENT if at >= 0 else Ui.MUTED)]), Ui.num("%s тис." % Ui.grp(roundi(u.men)), 12), Ui.num(Ui.grp(roundi(u.eq)), 12),
			Ui.num(_pct(u.exp), 12), Ui.num(Ui.grp(roundi(PolWar.unit_power(sim, me, u))), 12), bs])
	body.add_child(Windows._table([["Армія", 0, false], ["Особовий склад", 100, true], ["Техніка", 70, true], ["Досвід", 60, true], ["Сила", 60, true], ["", 280, false]], rows, "Армій немає: сформуйте їх із резерву."))
	body.add_child(Ui.hint("Армії в резерві обороняють країну. Щоб наступати, відправте їх на фронт. Новобранці розбавляють досвід, бої його підвищують.", "shield"))


# ====================================================================== the wars
static var wpick := -1        # the state picked in «Війни» (to declare on)
static var wgoal := "claim"


func wars(body: VBoxContainer) -> void:
	var P: Dictionary = sim.CO.pol
	var me: int = int(P.me)
	var mine := PolWar.wars_of(sim, me)
	var calls: Array = P.war.wars.filter(func(x): return x.calls.has(me))
	for c in calls:
		var cid: int = c.id
		var t := Ui.vbox(2, [Windows._b("%s кличе на допомогу" % sim.states[c.b].name, 14), Ui.label("На неї напала держава %s. Відмова розірве ваш договір і знизить довіру світу." % sim.states[c.a].name, 12, Ui.FG2)])
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(Windows._blk(Ui.hbox(10, [t, Windows._btn("Вступити у війну", "pri sm", "swords", func(): w._do(PolWar.act_call(sim, cid, true))),
			Windows._btn("Відмовитися", "sm", "close", func(): w._do(PolWar.act_call(sim, cid, false)))]), Ui.WARN))
	body.add_child(Windows._sect("Ваші війни · %d" % mine.size()))
	if mine.is_empty():
		body.add_child(Ui.label("Країна живе в мирі.", 13, Ui.FG2))
	for x in mine:
		body.add_child(_war_card(x))
	# the declaration
	body.add_child(Windows._sect("Оголосити війну"))
	body.add_child(_declare())
	# the world's wars
	var rest: Array = P.war.wars.filter(func(x): return not mine.has(x))
	var rows := []
	for x in rest:
		rows.append([Ui.hbox(6, [_flag_name(x.a, 12), Ui.label("проти", 11, Ui.MUTED), _flag_name(x.b, 12)]), Ui.label(PolWar.GOALS[x.goal].n, 11, Ui.FG2),
			Ui.num("%d міс." % (int(P.month) - int(x.from)), 12), Ui.label("перемир'я" if x.status == "truce" else "бойові дії", 11, Ui.WARN if x.status == "truce" else Ui.BAD)])
	body.add_child(Windows._sect("Війни у світі · %d" % rest.size()))
	body.add_child(Windows._table([["Сторони", 0, false], ["Мета", 200, false], ["Триває", 80, true], ["Стан", 100, false]], rows, "Інших воєн немає."))


func _war_card(x: Dictionary) -> Control:
	var P: Dictionary = sim.CO.pol
	var me: int = int(P.me)
	var side := PolWar.side_of(x, me)
	var enemy: int = x.b if side == "a" else x.a
	var v := Ui.vbox(10)
	v.add_child(Ui.hbox(12, [Flags.rect(sim.states[enemy], 54, 36), Ui.vbox(2, [Windows._b("Війна з державою %s" % sim.states[enemy].name, 17),
		Ui.label(("%s · ми нападаємо · %d міс." if side == "a" else "%s · ми обороняємося · %d міс.") % [PolWar.GOALS[x.goal].n, int(P.month) - int(x.from)], 13, Ui.FG2)])]))
	if x.status == "truce":
		v.add_child(Ui.hint("Перемир'я до %d-го місяця гри: бої зупинено, можна домовитися про мир." % int(x.until), "flag"))
	var L: Dictionary = x.last
	var s := PolWar.score(sim, x) * (1.0 if side == "a" else -1.0)
	var ours := 0
	var theirs := 0
	for t in P.war.occ:
		var o := PolWar.owner(sim, int(t))
		var h: int = int(P.war.occ[t])
		if (x.sa if side == "a" else x.sb).has(o) and (x.sb if side == "a" else x.sa).has(h):
			ours += 1
		elif (x.sb if side == "a" else x.sa).has(o) and (x.sa if side == "a" else x.sb).has(h):
			theirs += 1
	var pw_m: float = L.get("pa" if side == "a" else "pb", 0.0)
	var pw_e: float = L.get("pb" if side == "a" else "pa", 0.0)
	v.add_child(Windows._grid(4, [
		Windows._stat("Рахунок війни", "%+d" % int(s), "від −100 до +100", Windows._tip("Рахунок війни", "Захоплені землі мети, перемоги й власні втрати. Від нього залежить, які умови миру приймуть."), "good" if s > 20 else ("bad" if s < -20 else "")),
		Windows._stat("Сила на фронті", "%s : %s" % [Ui.grp(roundi(pw_m)), Ui.grp(roundi(pw_e))], "ми : супротивник", "", "good" if pw_m > pw_e * 1.2 else ("bad" if pw_m < pw_e * .8 else "")),
		Windows._stat("Окуповано", "%d трикутників" % theirs, "наших у ворога: %d" % ours, "", "bad" if ours > theirs else ""),
		Windows._stat("Втрати", "%s тис." % Ui.grp(roundi(x.loss_a if side == "a" else x.loss_b)), "ворога: %s тис." % Ui.grp(roundi(x.loss_b if side == "a" else x.loss_a)))]))
	if L.size():
		var g: int = L.took if side == "a" else L.lost
		var l: int = L.lost if side == "a" else L.took
		v.add_child(Ui.label("Минулого місяця: фронт %d трикутників, зайнято %d, втрачено %d." % [int(L.front), g, l], 12, Ui.FG2))
	var sides := []
	for c in (x.sa if side == "a" else x.sb):
		if c != me:
			sides.append(sim.states[c].name)
	if sides.size():
		v.add_child(Ui.label("Союзники: %s" % ", ".join(sides), 12, Ui.FG2))
	if PolWar.power(sim, me, x.id) <= 0 and side == "a":
		v.add_child(Ui.hint("На цьому фронті немає ваших армій: відправте їх у вікні «Армія».", "alert", Ui.WARN))
	# a peace the enemy offers
	if not x.offer.is_empty():
		var wid: int = x.id
		var t := Ui.vbox(2, [Windows._b("%s пропонує мир" % sim.states[x.offer.from].name, 14), Ui.label(PolWar.TERMS[x.offer.terms], 12, Ui.FG2)])
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(Windows._blk(Ui.hbox(10, [t, Windows._btn("Прийняти", "pri sm", "check", func(): w._do(PolWar.act_offer(sim, wid, true))), Windows._btn("Відхилити", "sm", "close", func(): w._do(PolWar.act_offer(sim, wid, false)))]), Ui.LINE_HI))
	# the peace talks
	if me == x.a or me == x.b:
		var fl := HFlowContainer.new()
		fl.add_theme_constant_override("h_separation", 6)
		fl.add_theme_constant_override("v_separation", 6)
		for k in ["white", "goal", "rep", "truce", "yield"]:
			var ch := PolWar.peace_chance(sim, x, me, k)
			if ch <= 0:
				continue
			var kk: String = k
			var wid: int = x.id
			fl.add_child(Windows._btn("%s · %d%%" % [PolWar.TERMS[k], int(ch * 100)], "sm", "handshake", func(): w._do(PolWar.act_peace(sim, wid, kk))))
		v.add_child(Ui.lbl("Мирні переговори"))
		v.add_child(fl)
	return Windows._blk(v, Ui.BAD if x.status == "war" else Ui.WARN)


func _declare() -> Control:
	var me: int = int(sim.CO.pol.me)
	var v := Ui.vbox(10)
	# the neighbours first (a front), then the others, the least liked first
	var ids := range(sim.states.size()).filter(func(c): return c != me)
	var G := Polity.geo(sim)
	ids.sort_custom(func(a, b):
		var na: bool = PolWar.has_front(sim, me, a)
		var nb_: bool = PolWar.has_front(sim, me, b)
		return na and not nb_ or (na == nb_ and PolDip.rel(sim, me, a) < PolDip.rel(sim, me, b)))
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 6)
	fl.add_theme_constant_override("v_separation", 6)
	for c in ids.slice(0, 14):
		var cc: int = c
		var b := Windows._btn("%s %+d" % [sim.states[c].name, int(PolDip.rel(sim, me, c))], "pri sm" if wpick == c else "sm", "flag" if PolWar.has_front(sim, me, c) else "ship", func():
			wpick = -1 if wpick == cc else cc
			w._do({}))
		fl.add_child(b)
	v.add_child(Ui.label("Сусіди (є фронт) — першими, далі решта: з ними лише війна на морі, без окупації.", 12, Ui.FG2))
	v.add_child(fl)
	if wpick >= 0 and wpick != me:
		var gh := HFlowContainer.new()
		gh.add_theme_constant_override("h_separation", 6)
		for g in ["claim", "restore", "treaty", "bloc"]:
			var gg: String = g
			gh.add_child(Windows._btn(PolWar.GOALS[g].n, "pri sm" if wgoal == g else "sm", "", func():
				wgoal = gg
				w._do({})))
		v.add_child(Windows._card_rule())
		v.add_child(_head(wpick))
		v.add_child(Ui.lbl("Мета війни"))
		v.add_child(gh)
		v.add_child(Ui.label(PolWar.GOALS[wgoal].d, 12, Ui.FG2))
		var pv := PolWar.preview(sim, me, wpick, wgoal)
		var pm := PolWar.power(sim, me)
		var pe := PolWar.power(sim, wpick)
		var pa := 0.0
		for c in pv.allies:
			pa += PolWar.power(sim, c)
		v.add_child(Windows._grid(3, [
			Windows._stat("Наша сила", Ui.grp(roundi(pm)), ""),
			Windows._stat("Сила супротивника", Ui.grp(roundi(pe)), "", "", "bad" if pe > pm else ""),
			Windows._stat("Його союзники", Ui.grp(roundi(pa)), "%d держав можуть вступити" % pv.allies.size(), "", "bad" if pa > 0 else "")]))
		if pv.breaks.size():
			v.add_child(Ui.hint("Буде розірвано: %s. Довіра світу впаде." % ", ".join(pv.breaks.map(func(k): return PolDip.KINDS[k].n.to_lower())), "alert", Ui.WARN))
		if not pv.ok:
			v.add_child(Ui.hint(pv.why, "info", Ui.BAD))
		var pk: int = wpick
		var gl: String = wgoal
		v.add_child(Windows._btn("Оголосити війну", "pri", "swords", func(): w._do(PolWar.act_declare(sim, pk, gl)), pv.ok))
	return Windows._blk(v)


# ====================================================================== the technologies
func _wrap(text: String, size: int, col: Color) -> Label:
	var l := Ui.label(text, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 100
	return l


func tech(body: VBoxContainer) -> void:
	var me: int = int(sim.CO.pol.me)
	var R := PolTech.of(sim, me)
	var S := Polity.of(sim, me)
	var pts := PolTech.points(sim, me)
	var cur: String = R.cur
	var eta := "—"
	if cur != "":
		eta = "≈ %d міс." % int(ceil(maxf(0.0, PolTech.T[cur].cost - R.prog) / maxf(.1, pts)))
	body.add_child(Windows._grid(4, [
		Windows._stat("Очки досліджень", "%.1f" % pts, "на місяць", Windows._tip("Очки досліджень", "Від видатків на освіту й науку, технологічного рівня, договорів про наукову співпрацю й наукового альянсу.")),
		Windows._stat("Досліджується", PolTech.T[cur].n if cur != "" else "нічого", eta, "", "" if cur != "" else "bad"),
		Windows._stat("Досліджено", "%d з %d" % [R.done.size(), PolTech.T.size()], ""),
		Windows._stat("Технологічний рівень", "%d" % int(S.tech), "кожна технологія +2")]))
	if cur != "":
		var c: Dictionary = PolTech.T[cur]
		body.add_child(Windows._blk(Ui.vbox(6, [Ui.hbox(8, [Ui.icon(PolTech.BR[c.br][1], 16, Ui.ACCENT), Windows._b(c.n, 14)]),
			Windows._meter(minf(1.0, R.prog / c.cost)), Ui.label("%d / %d очок · %s" % [int(R.prog), int(c.cost), PolTech.effects(cur)], 12, Ui.FG2)]), Ui.ACCENT))
	else:
		body.add_child(Ui.hint("Оберіть технологію: очки без дослідження накопичуються лише до 60.", "atom", Ui.WARN))
	for br in PolTech.BR_ORDER:
		body.add_child(Windows._sect(PolTech.BR[br][0]))
		body.add_child(_tech_row(br, R))
	body.add_child(Ui.hint("Наведіть на ромб — що дає технологія й що для неї потрібно. Клік по відкритій — почати дослідження.", "info"))


## a branch: its five technologies as diamonds on a line, the done part of the line lit
func _tech_row(br: String, R: Dictionary) -> Control:
	var ids := PolTech.T.keys().filter(func(id): return PolTech.T[id].br == br)
	ids.sort_custom(func(a, b): return PolTech.T[a].tier < PolTech.T[b].tier)
	var row := Control.new()
	row.custom_minimum_size.y = 112
	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.add_theme_constant_override("separation", 0)
	row.add_child(hb)
	var dias := []
	for id in ids:
		var cell := Ui.vbox(6)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.alignment = BoxContainer.ALIGNMENT_BEGIN
		var d := _diamond(id, R)
		d.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cell.add_child(d)
		dias.append(d)
		var cap := Ui.label(PolTech.T[id].n, 11, Ui.FG if R.done.has(id) or PolTech.available(sim, int(sim.CO.pol.me), id) else Ui.MUTED)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cap.custom_minimum_size.x = 80
		cell.add_child(cap)
		hb.add_child(cell)
	# the line between the diamonds, under them: lit where the one before is done
	row.draw.connect(func():
		for i in dias.size() - 1:
			var a: Control = dias[i]
			var b: Control = dias[i + 1]
			var pa := a.get_global_rect().get_center() - row.get_global_rect().position
			var pb := b.get_global_rect().get_center() - row.get_global_rect().position
			var r := a.size.x / 2.0
			var on: bool = R.done.has(ids[i])
			var col := Ui.GOOD if on and R.done.has(ids[i + 1]) else (Ui.ACCENT if on else Ui.LINE_HI)
			row.draw_line(pa + Vector2(r, 0), pb - Vector2(r, 0), col, 2.0 if on else 1.5, true))
	hb.sort_children.connect(func(): row.queue_redraw())
	return row


func _diamond(id: String, R: Dictionary) -> Control:
	var me: int = int(sim.CO.pol.me)
	var t: Dictionary = PolTech.T[id]
	var done: bool = R.done.has(id)
	var now: bool = R.cur == id
	var open := PolTech.available(sim, me, id)
	var d := Control.new()
	d.custom_minimum_size = Vector2(60, 60)
	d.mouse_filter = Control.MOUSE_FILTER_STOP
	# the tooltip: what it gives, what it costs, what it needs
	var lines := ["Рівень %d · %d очок" % [t.tier, t.cost], PolTech.effects(id).replace(" · ", "\n")]
	if done:
		lines.append("Досліджено")
	elif now:
		lines.append("Досліджується: %d / %d очок" % [int(R.prog), int(t.cost)])
	elif open:
		lines.append("Клік — почати дослідження")
	else:
		var need := []
		for q in t.req:
			if not R.done.has(q):
				need.append(PolTech.T[q].n)
		lines.append("Потрібно: %s" % ", ".join(need))
	d.tooltip_text = Windows._tip(t.n, "\n".join(lines))
	if open and not now:
		d.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		d.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			w._do(PolTech.act_research(sim, id)))
	var hover := [false]
	d.mouse_entered.connect(func():
		hover[0] = true
		d.queue_redraw())
	d.mouse_exited.connect(func():
		hover[0] = false
		d.queue_redraw())
	var edge := Ui.GOOD if done else (Ui.ACCENT if now else (Ui.LINE_HI if open else Ui.LINE))
	var fill := Color(Ui.GOOD, .16) if done else (Color(Ui.ACCENT, .12) if now else (Color(1, 1, 1, .05) if open else Color(0, 0, 0, .3)))
	var icol := Ui.GOOD if done else (Ui.ACCENT if now else (Ui.FG if open else Ui.MUTED))
	d.draw.connect(func():
		var c := d.size / 2.0
		var r := minf(d.size.x, d.size.y) / 2.0 - 2.0
		var poly := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
		var f: Color = fill
		if hover[0] and (open or done or now):
			f = Color(f, f.a + .1)
		d.draw_colored_polygon(poly, f)
		if now:   # the progress fills the diamond from below
			var k := clampf(R.prog / float(t.cost), 0.0, 1.0)
			var cut := c.y + r - 2.0 * r * k
			for part in Geometry2D.intersect_polygons(poly, PackedVector2Array([Vector2(0, cut), Vector2(d.size.x, cut), Vector2(d.size.x, d.size.y), Vector2(0, d.size.y)])):
				d.draw_colored_polygon(part, Color(Ui.ACCENT, .32))
		var loop := poly.duplicate()
		loop.append(poly[0])
		d.draw_polyline(loop, Color(edge, 1.0) if hover[0] else edge, 2.0 if now or hover[0] else 1.5, true)
		var s := 24.0
		d.draw_texture_rect(Icons.tex(t.get("ic", "atom"), icol, s, 1.7), Rect2(c - Vector2(s, s) / 2.0, Vector2(s, s)), false))
	return d


# ====================================================================== the world's news
static var ncat := ""    # the category shown ("" all)


func news(body: VBoxContainer) -> void:
	var P: Dictionary = sim.CO.pol
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 6)
	fl.add_theme_constant_override("v_separation", 6)
	fl.add_child(Windows._btn("Усі", "pri sm" if ncat == "" else "sm", "news", func():
		ncat = ""
		w._do({})))
	for c in PolEvents.CATS:
		var cc: String = c
		fl.add_child(Windows._btn(PolEvents.CATS[c][0], "pri sm" if ncat == c else "sm", PolEvents.CATS[c][1], func():
			ncat = cc
			w._do({})))
	body.add_child(fl)
	var items: Array = P.get("feed", []).filter(func(x): return ncat == "" or x.cat == ncat)
	if items.is_empty():
		body.add_child(Ui.label("Новин поки немає: світ живе, і новини з'являтимуться щомісяця.", 13, Ui.FG2))
		return
	var last := ""
	var shown := 0
	for i in range(items.size() - 1, -1, -1):
		var x: Dictionary = items[i]
		var day := Ui.date_str(x.date)
		if day != last:
			body.add_child(Windows._sect(day))
			last = day
		var col := Ui.BAD if x.tone == "bad" else (Ui.GOOD if x.tone == "good" else (Ui.WARN if x.tone == "warn" else Ui.ACCENT))
		var txt := Ui.vbox(2, [Ui.lbl(PolEvents.CATS.get(x.cat, ["", ""])[0], col), _wrap(x.t, 14, Ui.FG)])
		if x.s != "":
			txt.add_child(_wrap(x.s, 12, Ui.FG2))
		txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ic := Ui.icon(x.ic, 18, col)
		ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		body.add_child(Windows._blk(Ui.hbox(12, [ic, txt])))
		shown += 1
		if shown >= 80:
			break
