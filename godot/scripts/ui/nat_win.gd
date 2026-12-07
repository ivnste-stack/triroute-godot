class_name NatWin
extends InfWin
## «Країна»: the windows of the government — «Уряд» (the budget, the taxes, the army, the people's mood, the
## goal), «Дипломатія» (every state: its character, the relations, the trade, the treaties and the sanctions;
## the picked one's card with what can be done to it), «Війни» (the army, the wars, the peace, the strikes) and
## «Рішення» (the cards that wait for the player).

static var pick := -1   # the state open in «Дипломатія»


func _init(w_: Windows) -> void:
	super(w_)


func _G() -> Dictionary:
	return InfGov.of(sim)


func _me() -> int:
	return InfGov.me(sim)


static func _sgn(x: float) -> String:
	return ("+" if x > 0 else "") + _usd(x)


func _rel_col(r: float) -> Color:
	return Ui.GOOD if r >= 30 else (Ui.BAD if r <= -30 else (Ui.WARN if r < 0 else Ui.FG2))


## what the player sees of another state's number: as it is (intelligence, an ally) or roughly
func _fog(c: int, v: float, fmt: Callable) -> String:
	if InfGov.known(sim, c):
		return fmt.call(v)
	var lo: float = v * .7
	var hi: float = v * 1.3
	return "≈ %s–%s" % [fmt.call(lo), fmt.call(hi)]


# ====================================================================== «Уряд»
func gov(body: VBoxContainer) -> void:
	var G := _G()
	var c0 := _me()
	var X := InfGov.S(sim, c0)
	var s: Dictionary = sim.states[c0]
	if not G.over.is_empty():
		body.add_child(Ui.hint("%s. %s" % [G.over.t, G.over.d], "crown" if G.over.win else "skull", Ui.GOOD if G.over.win else Ui.BAD))
	body.add_child(Ui.hbox(12, [Flags.rect(s, 54, 36), Ui.vbox(2, [W._b(String(s.get("full", s.name)), 17), Ui.label("Уряд держави · сценарій «%s»" % InfGov.SCEN[G.scen][0], 13, Ui.FG2)])]))
	var gs := InfGov.goal_state(sim)
	var gl := Ui.vbox(6, [Ui.hbox(8, [Ui.icon("target", 16, Ui.ACCENT), W._b("Мета: %s" % InfGov.GOALS[G.goal][0], 14), Ui.label(InfGov.GOALS[G.goal][1], 12, Ui.MUTED)]),
		Windows._meter(float(gs[0]), Ui.ACCENT), Ui.label(String(gs[1]), 12, Ui.FG2)])
	body.add_child(Windows._blk(gl))
	# the scenario's tasks on the way
	var tl := Ui.vbox(8)
	for T in InfGov.tasks(sim):
		var A: Array = InfGov.TASKS[T.id]
		var ts := InfGov.task_state(sim, T)
		var done: bool = bool(T.done)
		var nm := Ui.vbox(2, [W._b(String(A[0]), 13), Ui.label(String(A[1]), 11, Ui.MUTED)])
		nm.custom_minimum_size.x = 260
		var mt := Windows._meter(1.0 if done else float(ts[0]), Ui.GOOD if done else Ui.ACCENT)
		mt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pr := Ui.label("виконано" if done else String(ts[1]), 12, Ui.GOOD if done else Ui.FG2)
		pr.custom_minimum_size.x = 150
		tl.add_child(Ui.hbox(10, [Ui.icon("check" if done else String(A[2]), 16, Ui.GOOD if done else Ui.ACCENT), nm, mt, pr]))
	tl.add_child(Ui.label("За кожне завдання — %s до казни й довіра людей." % _usd(InfGov.task_pay(sim)), 11, Ui.MUTED))
	body.add_child(W._sect("Завдання сценарію"))
	body.add_child(Windows._blk(tl))
	var bal: float = float(X.rev_m) - float(X.exp_m)
	body.add_child(_stats([
		_pw()._st("coins", "Казна", _usd(InfGov.cash(sim, c0)), "борг: %s%% на місяць" % roundi(InfGov.DEBT_I * 100) if InfGov.cash(sim, c0) < 0 else "на мережі, армію й програми", "", "bad" if InfGov.cash(sim, c0) < 0 else ""),
		_pw()._st("chart", "Бюджет за місяць", _sgn(bal), "доходи %s · видатки %s" % [_usd(float(X.rev_m)), _usd(float(X.exp_m))], "", "good" if bal >= 0 else "bad"),
		_pw()._st("heart", "Стабільність", _pct(float(X.stab)), "нижче 30% — протести, нижче 12% — переворот", "", "good" if float(X.stab) >= .6 else ("bad" if float(X.stab) < .3 else "warn")),
		_pw()._st("shield", "Армія", "%s тис." % Ui._f(float(X.army), 1), "сила %d · постачання %s" % [roundi(InfGov.power(sim, c0)), _pct(InfGov.supply(sim, c0))]),
		_pw()._st("factory", "ВВП", "%s/добу" % _usd(InfGov.gdp_d(sim, c0)), "вартість усього, що виробляють ваші підприємства"),
		_pw()._st("users", "Населення", Ui.people(InfGov.pop(sim, c0)), "%s населення світу" % _pct(InfGov.pop_share(sim, c0)))]))
	body.add_child(W._sect("Бюджет"))
	var tax_o := []
	for t in [.10, .15, .20, .25, .30]:
		tax_o.append([t, "%d%%" % roundi(t * 100.0)])
	var soc_o := []
	for t in [0.0, .05, .10, .20]:
		soc_o.append([t, "%d%%" % roundi(t * 100.0)])
	var rows := Ui.vbox(10)
	rows.add_child(_ctl("Податок", "Частка вартості, яку виробляють підприємства, що йде до казни. Понад 15% — люди невдоволені.", Ui.seg(tax_o, snappedf(float(X.tax), .05), func(v):
		X.tax = float(v)
		w._do({}))))
	rows.add_child(_ctl("Соціальні програми", "Частка доходів на пенсії, лікарні, школи: піднімає стабільність.", Ui.seg(soc_o, snappedf(float(X.soc), .05), func(v):
		X.soc = float(v)
		w._do({}))))
	var army := Ui.hbox(8, [Ui.num("ціль %s тис." % Ui._f(float(X.army_t), 1), 14),
		W._btn("−5 тис.", "sm", "minus", func():
			X.army_t = maxf(0.0, float(X.army_t) - 5.0)
			w._do({})),
		W._btn("+5 тис.", "sm", "plus", func():
			X.army_t = float(X.army_t) + 5.0
			w._do({})),
		W._btn("Мобілізація" if not X.mob else "Демобілізація", "sm", "siren", func():
			X.mob = not X.mob
			w._do({}), InfWar.at_war_any(sim, c0) or X.mob, "Під час війни: армія росте вдвічі швидше, але люди невдоволені.")])
	rows.add_child(_ctl("Армія", "Утримання — %s на місяць за тисячу військових; новобранець коштує ще %d місяці утримання. Армія росте на 10%% на місяць." % [_usd(InfGov.ARMY_COST), int(InfGov.RECRUIT)], army))
	body.add_child(Windows._blk(rows))
	# the people's mood: what moves it
	body.add_child(W._sect("Настрої людей"))
	var lf := InfGov.life(sim, c0)
	var sanc_n: int = InfDip.sanctions_on(sim, c0).size()
	var mood := [
		["home", "Життя в містах", _pct(lf), _q_col(lf), "Як міста забезпечені водою, енергією, їжею й товарами: що більше ваших ліній, то краще.", lf],
		["coins", "Податок", _pct(float(X.tax)), Ui.BAD if float(X.tax) > InfGov.TAX0 else Ui.GOOD, "Понад 15% знижує стабільність."],
		["heart", "Соціальні програми", _pct(float(X.soc)), Ui.FG2],
		["swords", "Втома від війни", "%d" % roundi(float(X.weary)), Ui.BAD if float(X.weary) > 30 else Ui.FG2, "Росте під час війни й від втрат, спадає в мирі.", float(X.weary) / 100.0],
		["flag", "Окупована земля", _pct(InfWar.occupied_share(sim, c0)), Ui.BAD if InfWar.occupied_share(sim, c0) > 0 else Ui.FG2],
		["lock", "Санкції проти вас", "%d" % sanc_n, Ui.BAD if sanc_n > 0 else Ui.FG2]]
	var tr: Array = InfDip.trade_of(sim, c0)
	var trade := [
		["up", "Експорт", "%s/добу" % _usd(float(tr[0])), Ui.GOOD, "Що ваші підприємства продали за кордон лініями."],
		["down", "Імпорт", "%s/добу" % _usd(float(tr[1])), Ui.FG2],
		["scale", "Мита", "%s/міс." % _usd(float(X.tar_m)), Ui.FG2, "Мито на імпорт від держав без торговельної угоди — до вашої казни."],
		["road", "Тарифи ваших ліній", "%s/добу" % _usd(float(I.get("fin", {}).get("rev_d", 0.0))), Ui.GOOD, "За кожну одиницю й кілометр, що везуть ваші лінії."]]
	body.add_child(Windows._grid(2, [_pw()._list("Що впливає на стабільність", "heart", mood), _pw()._list("Гроші держави", "coins", trade)]))
	body.add_child(Ui.hint("Ваша держава багатшає разом з економікою: що більше підприємств працює, то більший податок. Будуйте лінії від міст до електростанцій, водогонів, шахт і заводів — вони запрацюють. Мережа, що перетинає кордон, — це торгівля: експорт, імпорт і мита.", "bulb"))


func _ctl(t: String, d: String, c: Control) -> Control:
	var dl := Ui.label(d, 11, Ui.MUTED)
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return Ui.vbox(4, [W._b(t, 13), dl, Ui.hbox(0, [c])])


# ====================================================================== «Ресурси країни»
static var res_f := "short"   # the balance shown: "short" the deficits, "surplus", "" all

## why the works stand, by the cause (InfSim's lim): the icon and what to do about it
const WHY := {
	"pw": ["bolt", "Збудуйте ЛЕП від електростанцій до міст, підвезіть станціям паливо або купіть струм у сусіда."],
	"wt": ["drop", "Проведіть водогін від водозабору чи очисної станції до міста."],
	"wk": ["users", "Потрібне пасажирське сполучення з містом, де є фахівці."],
	"raw": ["box", "Підвезіть сировину своїми лініями або купіть її за кордоном."],
	"conn": ["pin", "Проведіть до підприємства потрібну мережу від міста."],
	"mc": ["gear", "Обладнанню потрібні машини: дорога від машинобудівного заводу або імпорт."],
	"tc": ["antenna", "Проведіть зв'язок від дата-центру."],
	"hold": ["alert", "Страйк, аварія чи удар: підприємство стоїть, доки не мине причина."],
	"load": ["warehouse", "Продукцію нема кому продати: з'єднайте завод із покупцями чи з кордоном."]}


func res(body: VBoxContainer) -> void:
	var c0 := _me()
	var mine: Array = I.ents.filter(func(e): return int(e.cid) == c0)
	var ok: int = mine.filter(func(e): return e.st == "ok").size()
	# what does not work and why: the works by the cause, with what their standing costs a day
	var G := {}
	var loss := 0.0
	for e in mine:
		if e.st == "ok":
			continue
		var t := InfSim.why(e)
		if t == "":
			continue
		var l: String = str(e.get("lim", "")).split(":")[0]
		if l == "" or not WHY.has(l):
			l = "load"
		var F: Dictionary = InfData.FAC[e.k]
		var v := 0.0
		for r in F.out:
			v += float(F.out[r]) * float(e.cap) * maxf(0.0, 1.0 - float(e.f)) * float(I.price.get(r, 0.0))
		loss += v
		if not G.has(t):
			G[t] = {"l": l, "n": 0, "v": 0.0, "ids": []}
		G[t].n += 1
		G[t].v += v
		G[t].ids.append(int(e.id))
	var gl: Array = G.keys()
	gl.sort_custom(func(a, b): return float(G[a].v) > float(G[b].v))
	var sh := InfSim.shortages(sim, c0)
	body.add_child(_stats([
		_pw()._st("factory", "Працюють на повну", "%s з %s" % [Ui.grp(ok), Ui.grp(mine.size())], "ваших підприємств", "", "good" if ok * 2 >= mine.size() else "warn"),
		_pw()._st("alert", "Втрати від простоїв", "%s/добу" % _usd(loss), "вартість того, що підприємства не виробили", "", "bad" if loss > 0 else ""),
		_pw()._st("chart", "ВВП", "%s/добу" % _usd(InfGov.gdp_d(sim, c0)), "вартість усього, що виробляють ваші підприємства"),
		_pw()._st("down", "Найбільший дефіцит", InfData.rn(sh[0][0]) if sh.size() else "немає", "споживачі отримують %s потрібного" % _pct(float(sh[0][1])) if sh.size() else "міста й заводи забезпечені всім", "", "warn" if sh.size() else "good")]))
	body.add_child(W._sect("Що не працює і чому"))
	if not InfLayer.mark.is_empty():
		body.add_child(Ui.hbox(8, [Ui.label("На мапі позначено %d підприємств." % InfLayer.mark.size(), 12, Ui.FG2),
			W._btn("Прибрати позначки", "sm", "close", func():
				InfLayer.mark = []
				w._do({}))]))
	var rows := []
	for t in gl:
		var x: Dictionary = G[t]
		var why: Array = WHY[x.l]
		var lb := Ui.label(String(why[1]), 11, Ui.MUTED)
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var nm := Ui.vbox(0, [W._b(t, 13), lb])
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ids: Array = x.ids
		var tt: String = t
		rows.append([Ui.hbox(8, [Ui.icon(String(why[0]), 16, Ui.WARN), nm]), Ui.num(Ui.grp(int(x.n)), 13), Ui.num(_usd(float(x.v)), 13, Ui.BAD),
			W._btn("На мапі", "sm", "pin", func(): w._do({"inf_mark": ids, "why": tt}))])
	body.add_child(_tb([["Причина", 0, false], ["Підпр.", 46, true], ["Втрати/добу", 84, true], ["", 92, false]], rows,
		"Усі ваші підприємства працюють на повну."))
	# the balance of each resource in the state
	body.add_child(W._sect("Баланс ресурсів · на добу"))
	var fo := [["short", "Дефіцит"], ["surplus", "Надлишок"], ["", "Усі"]]
	body.add_child(Ui.hbox(0, [Ui.seg(fo, res_f, func(v):
		res_f = String(v)
		w._do({}))]))
	var bl := []
	for r in InfData.RES:
		var f := InfSim.flow(I, c0, r)
		if float(f[0]) <= 0 and float(f[1]) <= 0:
			continue
		var bal: float = float(f[0]) - float(f[1])
		if (res_f == "short" and bal >= -1e-6) or (res_f == "surplus" and bal <= 1e-6):
			continue
		bl.append([r, f, bal, absf(bal) * maxf(.01, float(I.price.get(r, 1.0)))])
	bl.sort_custom(func(a, b): return float(a[3]) > float(b[3]))
	var br := []
	for x in bl:
		var R: Array = InfData.RES[x[0]]
		var f: Array = x[1]
		var bal: float = x[2]
		br.append([Ui.hbox(8, [Ui.icon(InfData.CLS[int(R[1])][2], 15, Color(InfData.CLS[int(R[1])][3])), Ui.label(R[0], 13, Ui.FG)]),
			Ui.num(InfData.num(float(f[0])), 13), Ui.num(InfData.num(float(f[1])), 13),
			Ui.num(InfData.num(float(f[2])), 13, Ui.FG2), Ui.num(InfData.num(float(f[3])), 13, Ui.FG2),
			Ui.num(("+" if bal >= 0 else "−") + InfData.num(absf(bal)) + " " + String(R[2]), 13, Ui.GOOD if bal >= 0 else Ui.BAD)])
	body.add_child(_tb([["Ресурс", 0, false], ["Виробл.", 64, true], ["Спожив.", 64, true], ["Експорт", 60, true], ["Імпорт", 60, true], ["Баланс", 96, true]], br,
		"Немає ресурсів із дефіцитом." if res_f == "short" else ("Немає ресурсів із надлишком." if res_f == "surplus" else "")))
	body.add_child(Ui.hint("Дефіцит закривають лінії: від своїх шахт, станцій і заводів до міст або через кордон до сусіда, що має надлишок. Надлишок — це експорт: проведіть лінію до сусіда, і його покупці заплатять.", "bulb"))


# ====================================================================== «Будівництво»
const BWHY := {"queue": ["У черзі", "чекає вільної бригади"], "cash": ["Бракує грошей", "на матеріали"],
	"mat": ["Бракує матеріалів", "імпорт вимкнено"], "winter": ["Зима", "земляні роботи повільніші"]}


func build(body: VBoxContainer) -> void:
	var c0 := _me()
	var X := InfGov.S(sim, c0)
	var mine := InfBuild.of_state(sim, c0)
	var G := _G()
	var s := InfSim.season(sim)
	var winter := s < -.2
	body.add_child(_stats([
		_pw()._st("crane", "Будується", "%d" % mine.size(), "одночасно працюють %d бригади" % InfBuild.CREWS),
		_pw()._st("box", "Матеріали цього місяця", _usd(float(X.get("bld_acc", 0.0))), "минулого: %s" % _usd(float(X.get("bld_m", 0.0)))),
		_pw()._st("down", "З них імпорт", _usd(float(X.get("bimp_acc", 0.0))), "куплено за кордоном на %d%% дорожче" % roundi((InfBuild.IMP_K - 1.0) * 100.0), "", "warn" if float(X.get("bimp_acc", 0.0)) > 0 else ""),
		_pw()._st("snow" if winter else "sun", "Сезон", "зима" if winter else ("літо" if s > .2 else "міжсезоння"),
			"дороги й водогони будуються до %d%% повільніше" % roundi(float(InfBuild.WINTER.road) * 100.0) if winter else "будівництво йде на повну швидкість", "", "warn" if winter else "")]))
	body.add_child(_ctl("Імпорт матеріалів", "Коли своїх матеріалів на ринках країни бракує — купувати за кордоном дорожче. Інакше будівництво чекає своїх.",
		Ui.seg([[true, "Купувати"], [false, "Чекати своїх"]], bool(G.get("bimp", true)), func(v):
			InfBuild.act_imp(sim, bool(v))
			w._do({}))))
	body.add_child(W._sect("Черга будівництва"))
	var rows := []
	for i in mine.size():
		var P: Dictionary = mine[i]
		var id: int = int(P.id)
		var kind: String = String(P.kind)
		var ent: bool = kind == "ent"   # a works or a town's building (InfEnt)
		var nm := Ui.vbox(0, [W._b(InfEnt.p_name(P), 13), Ui.label("%s%s" % [I.cities[int(P.city)].name, " · на родовищі" if int(P.get("dep", -1)) >= 0 else ""], 11, Ui.MUTED)]) if ent else \
			Ui.vbox(0, [W._b("%s · %s км" % [InfRoads.KINDS[kind][1], Ui._f(float(P.km), 0)], 13),
			Ui.label("клас «%s»%s" % [InfFlow.CLS_N[kind][int(P.cls)], ", підвищення" if (P.nw as Array).is_empty() else ""], 11, Ui.MUTED)])
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var mt := Windows._meter(float(P.prog), Ui.ACCENT)
		mt.custom_minimum_size.x = 70
		var why: String = String(P.get("why", ""))
		var et := InfBuild.eta(sim, P)
		var stl: Control
		if BWHY.has(why):
			stl = Ui.vbox(0, [Ui.label(String(BWHY[why][0]), 12, Ui.FG2 if why in ["queue", "winter"] else Ui.BAD), Ui.label(String(BWHY[why][1]), 10, Ui.MUTED)])
		else:
			stl = Ui.label("іде" if float(P.get("imp_d", 0.0)) <= 0 else "іде, з імпортом", 12, Ui.GOOD)
		rows.append([Ui.hbox(8, [Ui.icon(InfEnt.p_icon(P) if ent else String(InfRoads.KINDS[kind][4]), 15, Ui.ACCENT if ent else Color(InfRoads.KINDS[kind][3])), nm]),
			Ui.hbox(6, [mt, Ui.num(_pct(float(P.prog)), 12)]),
			Ui.num("%d дн." % ceili(et) if et >= 0 and why != "queue" else "—", 13, Ui.FG2), stl,
			Ui.hbox(4, [W._btn("", "sm", "up", func():
					InfBuild.act_move(sim, id, -1)
					w._do({}), i > 0, "Вище в черзі"),
				W._btn("Скасувати", "sm", "close", func(): w._do(InfBuild.act_cancel(sim, id)), true,
					"Повернеться %d%% вартості невиконаних робіт; куплені матеріали — ні." % roundi(InfBuild.REFUND * 100.0))])])
	body.add_child(_tb([["Проєкт", 0, false], ["Готово", 110, false], ["Лишилось", 66, true], ["Стан", 130, false], ["", 140, false]], rows,
		"Нічого не будується. Збудуйте підприємство (вікно міста чи клік на родовище) або прокладіть лінію на мапі (інструмент мереж): спершу це стане проєктом — бригади зведуть його за кілька тижнів."))
	# the materials the working sites want
	var md := InfBuild.mat_day(sim, c0)
	var mr := []
	for r in md:
		var a: Array = md[r]
		var days: float = float(a[1]) * InfBuild.DOM_SH / maxf(1e-9, float(a[0]))
		mr.append([Ui.label(InfData.rn(r), 13, Ui.FG), Ui.num("%s %s" % [InfData.num(float(a[0])), InfData.unit(r)], 13),
			Ui.num("%s %s" % [InfData.num(float(a[1])), InfData.unit(r)], 13, Ui.FG2), Ui.num(_usd(float(a[2])), 13),
			Ui.label("вистачає" if days >= 1.0 else ("частково, решта — імпорт" if bool(G.get("bimp", true)) else "бракує"), 12, Ui.GOOD if days >= 1.0 else Ui.WARN)])
	body.add_child(W._sect("Матеріали на добу"))
	body.add_child(_tb([["Матеріал", 0, false], ["Потрібно", 84, true], ["На ринках", 84, true], ["Ціна", 70, true], ["Свої", 170, false]], mr,
		"Бригади зараз нічого не потребують."))
	body.add_child(Ui.hint("Половина ціни лінії чи підприємства — роботи, їх платите одразу; друга половина — матеріали, вони купуються щодня за ціною дня. Свої металургійні й цементні заводи, підключені лініями, роблять будівництво дешевшим і незалежним від сусідів.", "bulb"))


# ====================================================================== «Торгівля»
static var tr_o := -1        # the new deal: the partner
static var tr_buy := true    # … the player buys
static var tr_r := ""        # … the resource
static var tr_qk := .8       # … the volume: this share of what the need (or the surplus) is
static var tr_m := 12        # … the months
static var tr_pk := 1.0      # … the price: this many times the market's


func trade(body: VBoxContainer) -> void:
	var c0 := _me()
	var I_ := I
	var tr: Array = InfDip.trade_of(sim, c0)
	var pts := InfTrade.points(sim)
	var open_n: int = pts.filter(func(p): return p.st == "open").size()
	var md := InfTrade.mine(sim)
	body.add_child(_stats([
		_pw()._st("up", "Експорт", "%s/добу" % _usd(float(tr[0])), "що ваші підприємства продали за кордон"),
		_pw()._st("down", "Імпорт", "%s/добу" % _usd(float(tr[1])), "що ваші міста й заводи купили за кордоном"),
		_pw()._st("doc", "Угоди на постачання", "%d" % md.size(), "стала ціна, обсяг на добу, пріоритет на лініях"),
		_pw()._st("flag", "Прикордонні пункти", "%d з %d відкрито" % [open_n, pts.size()], "де ваші й сусідські лінії перетинають кордон", "", "warn" if open_n < pts.size() else "")]))
	# the offers waiting
	var offers: Array = _G().cards.filter(func(x): return x.k == "deal")
	if not offers.is_empty():
		body.add_child(W._sect("Пропозиції"))
		for cd in offers:
			var id: int = int(cd.id)
			var btns := Ui.hbox(6, [W._btn("Підписати", "pri sm", "check", func(): w._do(InfOps.act_card(sim, id, 0))),
				W._btn("Відхилити", "sm", "close", func(): w._do(InfOps.act_card(sim, id, 1)))])
			var dl := Ui.label(String(cd.d), 12, Ui.FG2)
			dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			body.add_child(Windows._blk(Ui.vbox(6, [Ui.hbox(8, [Flags.rect(sim.states[int(cd.c)], 22, 15), W._b(String(cd.t), 14)]), dl, btns]), Ui.LINE_HI))
	# the deals
	body.add_child(W._sect("Угоди на постачання"))
	var rows := []
	for d in md:
		var sell: bool = int(d.s) == c0
		var o: int = int(d.b) if sell else int(d.s)
		var mk: float = float(I_.price.get(String(d.r), 0.0))
		var dv: float = float(d.got) / maxf(1e-9, float(d.q) * maxi(1, int(d.days)))
		var id: int = int(d.id)
		var nm := Ui.vbox(0, [W._b("%s %s" % ["Продаж:" if sell else "Купівля:", InfData.rn(String(d.r)).to_lower()], 13), _flag_name(o, 11)])
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.append([nm, Ui.num("%s %s" % [InfData.num(float(d.q)), InfData.unit(String(d.r))], 13),
			Ui.num(_usd(float(d.p)), 13, (Ui.GOOD if (float(d.p) > mk) == sell else Ui.BAD) if absf(float(d.p) - mk) > mk * .01 else Ui.FG2),
			Ui.num(_pct(dv) if int(d.days) > 0 else "—", 13, _q_col(dv / InfTrade.DUE) if int(d.days) > 0 else Ui.FG2),
			Ui.num("%d міс." % int(d.m), 13, Ui.FG2),
			W._btn("Розірвати", "sm", "close", func(): w._do(InfTrade.act_break(sim, id)), true,
				"Неустойка — %s: десята частина вартості решти угоди." % _usd(float(d.q) * float(d.p) * 30.0 * int(d.m) * InfTrade.BREAK))])
	body.add_child(_tb([["Угода", 0, false], ["На добу", 76, true], ["Ціна", 64, true], ["Поставлено", 66, true], ["Лишилось", 56, true], ["", 96, false]], rows,
		"Угод немає. Угода фіксує ціну й обсяг на місяці вперед, а її потоки йдуть лініями першими."))
	_deal_form(body, c0)
	# the border points
	body.add_child(W._sect("Прикордонні пункти"))
	var by := {}
	for p in pts:
		var o: int = int(p.b) if int(p.a) == c0 else int(p.a)
		if not by.has(o):
			by[o] = []
		by[o].append(p)
	var prow := []
	for o in by:
		var oo: int = o
		for p in by[o]:
			var L := InfTrade.point_load(sim, p)
			var st: String = String(p.st)
			var stc := Ui.label({"open": "відкрито", "wait": "чекає згоди", "shut": "закрито %s" % ("вами" if int(p.by) == c0 else "ними")}[st], 12,
				Ui.GOOD if st == "open" else (Ui.WARN if st == "wait" else Ui.BAD))
			var kind: String = String(p.kind)
			var btn: Control = W._btn("Закрити", "sm", "lock", func(): w._do(InfTrade.act_point(sim, oo, kind, false))) if st != "shut" else \
				W._btn("Відкрити", "sm", "check", func(): w._do(InfTrade.act_point(sim, oo, kind, true)), int(p.by) == c0)
			var nm := Ui.vbox(0, [_flag_name(o, 12), Ui.label(String(InfRoads.KINDS[kind][1]), 11, Ui.MUTED)])
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			prow.append([Ui.hbox(8, [Ui.icon(String(InfRoads.KINDS[kind][4]), 15, Color(InfRoads.KINDS[kind][3])), nm]),
				Ui.num("%s %s" % [InfData.num(float(L[0])), InfFlow.UNIT[kind]], 13), Ui.num(_pct(float(L[1])), 13, Ui.BAD if float(L[1]) > 1.0 else Ui.FG2), stc, btn])
	body.add_child(_tb([["Пункт", 0, false], ["Пропуск", 84, true], ["Завант.", 64, true], ["Стан", 110, false], ["", 92, false]], prow,
		"Ваші лінії ніде не перетинають кордон. Проведіть дорогу, ЛЕП чи трубу до сусіда — з'явиться пункт, і сусід вирішить, чи пускати."))
	_transit(body, c0)
	# the spot: what crosses beyond the deals
	var sp: Dictionary = _G().get("sp", {})
	var srows := []
	var sl := []
	for k in sp:
		var v: PackedStringArray = String(k).split("|")
		var ab: PackedStringArray = v[0].split(">")
		var a := int(ab[0])
		var b := int(ab[1])
		if (a != c0 and b != c0) or float(sp[k]) <= 0:
			continue
		sl.append([a, b, v[1], float(sp[k]), float(sp[k]) * float(I_.price.get(v[1], 0.0))])
	sl.sort_custom(func(x, y): return x[4] > y[4])
	for x in sl.slice(0, 14):
		var out: bool = int(x[0]) == c0
		srows.append([Ui.hbox(8, [Ui.icon("up" if out else "down", 14, Ui.GOOD if out else Ui.FG2), Ui.label(InfData.rn(x[2]), 13, Ui.FG)]),
			_flag_name(int(x[1]) if out else int(x[0]), 12), Ui.num("%s %s" % [InfData.num(float(x[3])), InfData.unit(x[2])], 13), Ui.num(_usd(float(x[4])), 13)])
	body.add_child(W._sect("Спот · за ринковою ціною, на добу"))
	body.add_child(_tb([["Ресурс", 0, false], ["Держава", 130, false], ["Обсяг", 84, true], ["Вартість", 76, true]], srows,
		"Через кордон поки нічого не йде поза угодами."))


## the transit: the player's fees by network, what its lines take of the flows between others and what it pays
## for its own going through others' lines
func _transit(body: VBoxContainer, c0: int) -> void:
	body.add_child(W._sect("Транзит"))
	var T := InfTrade.transit_of(sim)
	var X := InfGov.S(sim, c0)
	body.add_child(_stats([
		_pw()._st("up", "Збори з транзиту", "%s/добу" % _usd(float(T[0])), "за минулий місяць: %s" % _usd(float(X.get("trn_m", 0.0))), "", "good" if float(T[0]) > 0 else ""),
		_pw()._st("down", "Ви платите за транзит", "%s/добу" % _usd(float(T[1])), "за минулий місяць: %s" % _usd(float(X.get("trc_m", 0.0))), "", "warn" if float(T[1]) > 0 else "")]))
	var fees := Ui.vbox(8)
	var opts := InfTrade.TF_OPTS.map(func(x): return [x, "%d%%" % roundi(x * 100.0)])
	for kind in InfTrade.KINDS:
		var k: String = kind
		var cur := InfTrade.tf_base(sim, c0, k)
		var nm := Ui.hbox(8, [Ui.icon(String(InfRoads.KINDS[k][4]), 15, Color(InfRoads.KINDS[k][3])), Ui.label(String(InfRoads.KINDS[k][1]), 13, Ui.FG)])
		nm.custom_minimum_size.x = 150
		fees.add_child(Ui.hbox(10, [nm, Ui.seg(opts, cur, func(v): w._do(InfTrade.act_tf(sim, k, float(v))))]))
	var dl := Ui.label("Збір — частка тарифу на кілометрах ваших ліній з потоків між двома іншими державами. Партнерам за торговельною угодою — половина, союзникам — нічого. Завеликий збір — і потоки підуть в обхід, а сусіди збудують свої лінії.", 11, Ui.MUTED)
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fees.add_child(dl)
	body.add_child(Windows._blk(fees))
	var rows := []
	var tt: Dictionary = T[2]
	var ks: Array = tt.keys()
	ks.sort_custom(func(a, b): return float(tt[a][1]) > float(tt[b][1]))
	for k in ks.slice(0, 12):
		var v: PackedStringArray = String(k).split("|")
		var o := int(v[0])
		var ab: PackedStringArray = v[1].split(">")
		var a := int(ab[0])
		var b := int(ab[1])
		var r: String = v[2]
		var mine_l: bool = o == c0
		var who := Ui.vbox(0, [Ui.hbox(4, [_flag_name(a, 11), Ui.label("→", 11, Ui.MUTED), _flag_name(b, 11)]),
			Ui.label(("вашими лініями" if mine_l else "лініями держави %s" % InfGov.nm(sim, o)), 11, Ui.MUTED)])
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.append([who, Ui.label(InfData.rn(r), 12, Ui.FG), Ui.num("%s %s" % [InfData.num(float(tt[k][0])), InfData.unit(r)], 13),
			Ui.num(("+" if mine_l else "−") + _usd(float(tt[k][1])), 13, Ui.GOOD if mine_l else Ui.BAD)])
	body.add_child(_tb([["Потік", 0, false], ["Ресурс", 110, false], ["На добу", 76, true], ["Збір", 72, true]], rows,
		"Транзитом через ваші лінії поки нічого не йде, і ви ні за що не платите сусідам."))
	if float(T[1]) > 0:
		body.add_child(Ui.hint("Ви платите за транзит: проведіть свою лінію до партнера в обхід (дорога, ЛЕП чи труба) або укладіть з транзитною державою торговельну угоду — збір зменшиться вдвічі, союз — скасує.", "bulb"))


## the form of a new deal: the partner (a state the player's lines reach), buy or sell, the resource, the
## volume, the term and the price; the bot answers at once
func _deal_form(body: VBoxContainer, c0: int) -> void:
	var rc := InfTrade.reach(sim)
	body.add_child(W._sect("Нова угода"))
	if rc.is_empty():
		body.add_child(Ui.hint("Угоду можна укласти з державою, до якої ваші лінії доходять через відкритий прикордонний пункт.", "info"))
		return
	if not rc.has(tr_o):
		tr_o = rc.keys()[0]
	var po := []
	for o in rc:
		po.append([o, InfGov.nm(sim, o), "flag"])
	# the resources that the open kinds carry, with the side's need or surplus
	var ro := []
	var qv := {}
	for r in InfData.RES:
		if not InfSim.tradeable(r) or float(I.price.get(r, 0.0)) <= 0 or not rc[tr_o].has(InfSim.net_of(r)):
			continue
		var q: float = InfTrade.spot(sim, tr_o, c0, r) if tr_buy else InfTrade.spot(sim, c0, tr_o, r)
		if q > 1e-3:
			ro.append([r, InfData.rn(r), InfData.CLS[int(InfData.RES[r][1])][2]])
			qv[r] = q
	var rows := Ui.vbox(10)
	rows.add_child(_ctl("Партнер", "Держави, до яких ваші лінії доходять через відкритий пункт.", Dropdown.make(po, tr_o, func(v):
		tr_o = int(v)
		tr_r = ""
		w._do({}))))
	rows.add_child(_ctl("Що робимо", "", Ui.seg([[true, "Купуємо"], [false, "Продаємо"]], tr_buy, func(v):
		tr_buy = bool(v)
		tr_r = ""
		w._do({}))))
	if ro.is_empty():
		rows.add_child(Ui.label("Від них до вас лініями поки нічого не йде: угоду можна укласти на те, що вже перетинає кордон." if tr_buy else "Від вас до них лініями поки нічого не йде: угоду можна укласти на те, що вже перетинає кордон.", 12, Ui.MUTED))
		body.add_child(Windows._blk(rows))
		return
	if not qv.has(tr_r):
		tr_r = ro[0][0]
	var mk: float = float(I.price[tr_r])
	var q: float = InfTrade._round(float(qv[tr_r]) * tr_qk)
	var p: float = mk * tr_pk
	rows.add_child(_ctl("Ресурс", "", Dropdown.make(ro, tr_r, func(v):
		tr_r = String(v)
		w._do({}))))
	rows.add_child(_ctl("Обсяг", "Частка того, що вже йде лініями %s: %s %s на добу. Угода закріплює ціну й ставить ці потоки першими." % ["від них до вас" if tr_buy else "від вас до них", InfData.num(float(qv[tr_r])), InfData.unit(tr_r)],
		Ui.seg([[.25, "25%"], [.5, "50%"], [.8, "80%"]], tr_qk, func(v):
			tr_qk = float(v)
			w._do({}))))
	rows.add_child(_ctl("Строк", "", Ui.seg(InfTrade.MONTHS.map(func(m): return [m, "%d міс." % m]), tr_m, func(v):
		tr_m = int(v)
		w._do({}))))
	rows.add_child(_ctl("Ціна", "Ринкова — %s за %s. Вигідніша для вас ціна — менше шансів, що погодяться." % [_usd(mk), InfData.unit(tr_r)],
		Ui.seg([[.9, "−10%"], [.95, "−5%"], [1.0, "ринкова"], [1.05, "+5%"], [1.1, "+10%"]], tr_pk, func(v):
			tr_pk = float(v)
			w._do({}))))
	var j := InfTrade.judge(sim, tr_o, tr_o if tr_buy else c0, c0 if tr_buy else tr_o, tr_r, q, p)
	var o := tr_o
	var buy := tr_buy
	var r := tr_r
	var m := tr_m
	rows.add_child(Ui.hbox(10, [W._btn("Запропонувати", "pri", "send", func(): w._do(InfTrade.act_propose(sim, o, r, buy, q, p, m))),
		Ui.label("%s %s %s на добу по %s · %s" % ["Купити" if buy else "Продати", InfData.num(q), InfData.unit(r), _usd(p), "ймовірно погодяться" if j[0] else "відмовлять: " + String(j[1])], 12, Ui.GOOD if j[0] else Ui.WARN)]))
	body.add_child(Windows._blk(rows))


# ====================================================================== «Дипломатія»
func dip(body: VBoxContainer) -> void:
	var G := _G()
	var c0 := _me()
	if pick >= 0 and pick != c0 and G.st.has(pick):
		_dip_card(body, pick)
	# my bloc
	var b: Variant = InfDip.bloc_of(sim, c0)
	var bl := Ui.hbox(10)
	if b == null:
		bl.add_child(Ui.label("Ви не в блоці.", 13, Ui.FG2))
		bl.add_child(W._btn("Створити блок", "sm", "handshake", func(): w._do(InfDip.act_bloc_create(sim))))
	else:
		var names := []
		for c in b.mem:
			names.append(InfGov.nm(sim, int(c)))
		var lab := Ui.label("Блок «%s»%s: %s" % [b.name, " (ви — лідер)" if int(b.lead) == c0 else "", ", ".join(names)], 13, Ui.FG)
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bl.add_child(lab)
		bl.add_child(W._btn("Вийти", "sm", "close", func(): w._do(InfDip.act_bloc_leave(sim))))
	body.add_child(Windows._blk(bl))
	body.add_child(W._sect("Держави · %d" % (G.st.size() - 1)))
	var ids: Array = G.st.keys().filter(func(c): return c != c0 and InfGov.pop(sim, c) > 0)
	ids.sort_custom(func(a, b2): return InfDip.rel(sim, c0, a) > InfDip.rel(sim, c0, b2))
	var rows := []
	var go := []
	for c in ids:
		var cc: int = c
		var X := InfGov.S(sim, c)
		var r := InfDip.rel(sim, c0, c)
		var tags := []
		for t in InfDip.treaties_of(sim, c0):
			if int(t.a) == c or int(t.b) == c:
				tags.append(String(InfDip.TR[t.k][0]))
		if not InfDip.sanctions_by(sim, c0, c).is_empty():
			tags.append("ваші санкції")
		if not InfDip.sanctions_by(sim, c, c0).is_empty():
			tags.append("санкції проти вас")
		if InfWar.at_war(sim, c0, c):
			tags.append("ВІЙНА")
		var bb: Variant = InfDip.bloc_of(sim, c)
		go.append(func():
			pick = cc
			w._do({}))
		rows.append([Ui.vbox(0, [_flag_name(c), Ui.label("%s%s" % [InfGov.PERS[X.pers][0], (" · блок «%s»" % bb.name) if bb != null else ""], 11, Ui.MUTED)]),
			Ui.num("%+d" % roundi(r), 13, _rel_col(r)),
			Ui.num(_usd(InfDip.trade_with(sim, c0, c)), 12, Ui.FG2 if InfDip.trade_with(sim, c0, c) > 0 else Ui.MUTED),
			Ui.label(", ".join(tags) if tags.size() else "—", 11, Ui.BAD if InfWar.at_war(sim, c0, c) else Ui.FG2)])
	var tb := _tb([["Держава", 0, false], ["Відносини", 70, true], ["Торгівля/добу", 92, true], ["Між вами", 200, false]], rows)
	_link_rows(tb, go)
	body.add_child(tb)
	body.add_child(Ui.hint("Клік на державу — її картка: угоди, санкції, розвідка, війна. Торгівля йде лініями: мережа, що перетинає кордон, з'єднує ринки обох держав. Торговельна угода знімає мита й дозволяє будувати на землі партнера.", "info"))


func _dip_card(body: VBoxContainer, c: int) -> void:
	var c0 := _me()
	var X := InfGov.S(sim, c)
	var s: Dictionary = sim.states[c]
	var cb := Ui.vbox(10)
	var r := InfDip.rel(sim, c0, c)
	cb.add_child(Ui.hbox(12, [Flags.rect(s, 54, 36), Ui.vbox(2, [W._b(String(s.get("full", s.name)), 17),
		Ui.label("%s — %s" % [InfGov.PERS[X.pers][0], InfGov.PERS[X.pers][2]], 12, Ui.FG2)]),
		W._btn("Закрити", "sm", "close", func():
			pick = -1
			w._do({}))]))
	var kn := InfGov.known(sim, c)
	cb.add_child(_stats([
		_pw()._st("handshake", "Відносини", "%+d" % roundi(r), "довіра до вас: %d" % roundi(InfDip.trust(sim, c0)), "", "good" if r >= 30 else ("bad" if r <= -30 else "")),
		_pw()._st("trade", "Торгівля з вами", "%s/добу" % _usd(InfDip.trade_with(sim, c0, c)), "мито на ваш експорт: %d%%" % roundi(InfDip.duty(sim, c0, c) * 100.0)),
		_pw()._st("shield", "Армія", _fog(c, float(X.army), func(v): return "%s тис." % Ui._f(v, 0)), "сила %s" % _fog(c, InfGov.power(sim, c), func(v): return str(roundi(v))) + ("" if kn else " · потрібна розвідка")),
		_pw()._st("heart", "Стабільність", _fog(c, float(X.stab), func(v): return _pct(v)), "ВВП %s/добу" % _usd(InfGov.gdp_d(sim, c)))]))
	# the treaties
	var tl := Ui.vbox(6)
	for k in InfDip.TR_ORDER:
		var has := InfDip.has_tr(sim, c0, c, k)
		var row := Ui.hbox(8, [Ui.icon(InfDip.TR[k][1], 15, Ui.GOOD if has else Ui.MUTED), Ui.label(InfDip.TR[k][0], 13, Ui.FG if has else Ui.FG2)])
		row.tooltip_text = InfDip.TR[k][2]
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(sp)
		if has:
			var id := -1
			for t in InfDip.treaties_of(sim, c0):
				if t.k == k and (int(t.a) == c or int(t.b) == c):
					id = int(t.id)
			row.add_child(W._dng("Розірвати", func(): w._do(InfDip.act_break(sim, id))))
		else:
			var ch := InfDip.chance(sim, c0, c, k)
			var kk: String = k
			row.add_child(W._btn("Запропонувати · %d%%" % roundi(ch * 100.0), "sm", "send", func(): w._do(InfDip.act_propose(sim, c, kk)), ch > .02 and not InfWar.at_war(sim, c0, c)))
		tl.add_child(row)
	# the sanctions
	var sl := Ui.vbox(6)
	var mine := InfDip.sanctions_by(sim, c0, c)
	for x in mine:
		var id: int = int(x.id)
		sl.add_child(Ui.hbox(8, [Ui.icon("lock", 15, Ui.WARN), Ui.label(String(InfDip.SANC[x.k][0]) + (" · %s" % InfData.rn(String(x.r)).to_lower() if String(x.r) != "" else "") + (" · вторинні" if x.sec else ""), 13, Ui.FG), W._btn("Зняти", "sm", "check", func(): w._do(InfDip.act_lift(sim, id)))]))
	var theirs := InfDip.sanctions_by(sim, c, c0)
	for x in theirs:
		sl.add_child(Ui.hbox(8, [Ui.icon("alert", 15, Ui.BAD), Ui.label("Проти вас: %s%s" % [String(InfDip.SANC[x.k][0]).to_lower(), (" · %s" % InfData.rn(String(x.r)).to_lower()) if String(x.r) != "" else ""], 13, Ui.BAD)]))
	var ex := InfDip._main_export(sim, c)
	var sb := HFlowContainer.new()
	sb.add_theme_constant_override("h_separation", 6)
	sb.add_theme_constant_override("v_separation", 6)
	sb.add_child(W._btn("Ембарго", "sm", "lock", func(): w._do(InfDip.act_sanction(sim, c, "emb")), true, InfDip.SANC.emb[1]))
	sb.add_child(W._btn("Ембарго з вторинними", "sm", "lock", func(): w._do(InfDip.act_sanction(sim, c, "emb", "", true)), true, "Хто торгує з ними — псує відносини з вами, а сірий обхід через треті держави закрито."))
	if ex != "":
		sb.add_child(W._btn("Ембарго: %s" % InfData.rn(ex).to_lower(), "sm", "lock", func(): w._do(InfDip.act_sanction(sim, c, "res", ex)), true, "Заборона купувати в них їхній головний експорт."))
	sb.add_child(W._btn("Заборона транзиту", "sm", "road", func(): w._do(InfDip.act_sanction(sim, c, "transit")), true, InfDip.SANC.transit[1]))
	sb.add_child(W._btn("Заморозити активи", "sm", "coins", func(): w._do(InfDip.act_sanction(sim, c, "freeze")), true, InfDip.SANC.freeze[1]))
	sl.add_child(sb)
	cb.add_child(Windows._grid(2, [Windows._blk(Ui.vbox(6, [Ui.lbl("Угоди", Ui.FG2), tl])), Windows._blk(Ui.vbox(6, [Ui.lbl("Санкції", Ui.FG2), sl]))]))
	# pressure, aid, the bloc, war
	var ol := HFlowContainer.new()
	ol.add_theme_constant_override("h_separation", 6)
	ol.add_theme_constant_override("v_separation", 6)
	for k in InfOps.OPS:
		var kk: String = k
		ol.add_child(W._btn("%s · %s" % [InfOps.OPS[k][0], _usd(float(InfOps.OPS[k][3]))], "sm", InfOps.OPS[k][1], func(): w._do(InfOps.act_op(sim, kk, c)), InfGov.cash(sim, c0) >= float(InfOps.OPS[k][3]), "%s Шанс викриття: %d%%." % [InfOps.OPS[k][2], roundi(float(InfOps.OPS[k][4]) * 100.0)]))
	var aid: float = maxf(2e6, InfGov.revenue(sim, c) * .3)
	ol.add_child(W._btn("Допомога · %s" % _usd(aid), "sm", "heart", func(): w._do(InfDip.act_aid(sim, c, aid)), InfGov.cash(sim, c0) >= aid, "Гроші їхньому уряду: відносини покращуються."))
	var mb: Variant = InfDip.bloc_of(sim, c0)
	if mb != null and int(mb.lead) == c0 and not (mb.mem as Array).has(c):
		ol.add_child(W._btn("Запросити до блоку", "sm", "users", func(): w._do(InfDip.act_bloc_invite(sim, c))))
	if not InfWar.at_war(sim, c0, c):
		ol.add_child(W._dng("Оголосити війну", func(): w._do(InfWar.act_declare(sim, c))))
	cb.add_child(Windows._blk(Ui.vbox(6, [Ui.lbl("Тиск, допомога, війна", Ui.FG2), ol])))
	body.add_child(Windows._blk(cb, Ui.LINE_HI))


# ====================================================================== «Війни»
func war(body: VBoxContainer) -> void:
	var G := _G()
	var c0 := _me()
	var X := InfGov.S(sim, c0)
	var dmg := 0
	for kind in G.dmg:
		for ek in G.dmg[kind]:
			if InfRoads.edges(I, kind).has(ek):
				dmg += 1
	body.add_child(_stats([
		_pw()._st("shield", "Армія", "%s тис." % Ui._f(float(X.army), 1), "ціль %s тис. · %s" % [Ui._f(float(X.army_t), 1), "мобілізація" if X.mob else "мирний час"]),
		_pw()._st("fist", "Сила", "%d" % roundi(InfGov.power(sim, c0)), "військові × оснащення × постачання × дух"),
		_pw()._st("fuel", "Постачання", _pct(InfGov.supply(sim, c0)), "пальне й їжа з ваших мереж", "", "good" if InfGov.supply(sim, c0) >= .8 else "warn"),
		_pw()._st("swords", "Втома від війни", "%d" % roundi(float(X.weary)), "окуповано %s вашої землі" % _pct(InfWar.occupied_share(sim, c0)), "", "bad" if float(X.weary) > 40 else ""),
		_pw()._st("alert", "Пошкоджені лінії", "%d" % dmg, "відновлюються самі за місяць-два", "", "bad" if dmg > 0 else "")]))
	if dmg > 0:
		body.add_child(Ui.hbox(8, [W._btn("Відремонтувати все зараз", "sm", "gear", func():
			var last := {}
			for kind in G.dmg.keys():
				for ek in G.dmg[kind].keys():
					if InfRoads.edges(I, kind).has(ek):
						last = InfWar.act_repair(sim, kind, String(ek))
			w._do(last))]))
	var mine := InfWar.wars_of(sim, c0)
	body.add_child(W._sect("Ваші війни · %d" % mine.size()))
	if mine.is_empty():
		body.add_child(Ui.label("Ви ні з ким не воюєте.", 13, Ui.FG2))
	for x in mine:
		body.add_child(_war_card(x, true))
	var other: Array = G.wars.filter(func(x): return not mine.has(x))
	body.add_child(W._sect("Війни у світі · %d" % other.size()))
	if other.is_empty():
		body.add_child(Ui.label("У світі мир.", 13, Ui.FG2))
	for x in other:
		body.add_child(_war_card(x, false))
	body.add_child(Ui.hint("Сила армії — військові, оснащення (розвиток держави), постачання пальним і їжею (ваші мережі до міст) і дух (стабільність). Щомісяця сильніший займає трикутники вздовж фронту; міста й підприємства на зайнятій землі працюють на окупанта. Удари по мережах зупиняють лінії й електростанції ворога на місяць-два.", "bulb"))


func _war_card(x: Dictionary, mine: bool) -> Control:
	var c0 := _me()
	var G := _G()
	var names := func(a: Array) -> String: return ", ".join(a.map(func(c): return InfGov.nm(sim, int(c))))
	var v := Ui.vbox(8)
	var last: Dictionary = x.last
	var my_a: bool = x.sa.has(c0)
	var r: float = float(last.get("r", .5))
	var my_r: float = (r if my_a else 1.0 - r) if mine else r
	v.add_child(Ui.hbox(10, [Ui.icon("swords", 18, Ui.BAD), W._b("%s  ⟷  %s" % [names.call(x.sa), names.call(x.sb)], 14)]))
	var held := 0
	var lost := 0
	for t in G.occ:
		var h: int = int(G.occ[t])
		var o := InfGov.owner(sim, int(t))
		if x.sa.has(h) and x.sb.has(o):
			held += 1
		elif x.sb.has(h) and x.sa.has(o):
			lost += 1
	var a_held: int = held if (not mine or my_a) else lost
	var b_held: int = lost if (not mine or my_a) else held
	v.add_child(Ui.label("Триває %d міс. · фронт %d трикутників · зайнято: %d / %d · перевага %s" % [int(G.m) - int(x.since), int(last.get("front", 0)), a_held, b_held, _pct(my_r)], 12, Ui.FG2))
	v.add_child(Windows._meter(my_r, Ui.GOOD if my_r >= .5 else Ui.BAD, 300))
	if mine:
		var foe: int = int(x.b) if my_a else int(x.a)
		var wid: int = int(x.id)
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 6)
		row.add_theme_constant_override("v_separation", 6)
		for k in [["power", "Удар по енергетиці", "bolt"], ["gas", "Удар по газопроводах", "flame"], ["oil", "Удар по нафті", "barrel"], ["road", "Удар по дорогах", "road"]]:
			var kk: String = k[0]
			row.add_child(W._btn("%s · %s" % [k[1], _usd(InfWar.STRIKE_COST)], "sm", k[2], func(): w._do(InfWar.act_strike(sim, foe, kk)), InfGov.cash(sim, c0) >= InfWar.STRIKE_COST))
		v.add_child(row)
		var pr := HFlowContainer.new()
		pr.add_theme_constant_override("h_separation", 6)
		pr.add_theme_constant_override("v_separation", 6)
		pr.add_child(W._btn("Білий мир", "sm", "handshake", func(): w._do(InfWar.act_peace(sim, wid, "white")), true, "Кордони як до війни: зайняте повертається."))
		pr.add_child(W._btn("Мир з анексією зайнятого", "sm", "flag", func(): w._do(InfWar.act_peace(sim, wid, "annex")), true, "Кожен залишає собі, що зайняв. Згодяться, лише якщо програють і втомилися."))
		pr.add_child(W._dng("Капітуляція", func(): w._do(InfWar.act_peace(sim, wid, "cede"))))
		v.add_child(pr)
	return Windows._blk(v, Ui.BAD if mine else Ui.LINE)


# ====================================================================== «Рішення»
func cards(body: VBoxContainer) -> void:
	var G := _G()
	if G.cards.is_empty():
		body.add_child(Ui.label("Рішень, що чекають на вас, немає.", 13, Ui.FG2))
		body.add_child(Ui.hint("Тут з'являються пропозиції угод від інших держав, прохання про допомогу, ультиматуми, біженці на кордоні, вимоги профспілок. Без відповіді за місяць приймається останній варіант.", "info"))
		return
	for cd in G.cards:
		var id: int = int(cd.id)
		var v := Ui.vbox(8)
		v.add_child(Ui.hbox(10, [Ui.icon("mail", 18, Ui.ACCENT), W._b(String(cd.t), 15)]))
		var d := Ui.label(String(cd.d), 13, Ui.FG2)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(d)
		v.add_child(Ui.label("Залишилось днів: %d" % maxi(0, int(cd.until) - int(I.day)), 11, Ui.MUTED))
		var row := Ui.hbox(8)
		for i in (cd.opts as Array).size():
			var ii: int = i
			row.add_child(W._btn(String(cd.opts[i][0]), "pri sm" if i == 0 else "sm", "check" if i == 0 else "close", func(): w._do(InfOps.act_card(sim, id, ii))))
		v.add_child(row)
		body.add_child(Windows._blk(v, Ui.LINE_HI))
