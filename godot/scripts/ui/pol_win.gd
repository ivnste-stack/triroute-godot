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
		if picked != me and sim.CO.pol.has("ec"):
			hd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var pk: int = picked
			var on: bool = sim.CO.pol.ec.embargo.has(pk) or sim.CO.pol.ec.embargo.has(str(pk))
			hd = Ui.hbox(10, [hd, Windows._btn("Зняти ембарго" if on else "Ембарго", "sm", "lock", func(): w._do(PolEcon.act_embargo(sim, pk)))])
		cb.add_child(hd)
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
