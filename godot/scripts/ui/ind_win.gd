class_name IndWin
extends RefCounted
## «Альтернатива»: the windows of the world's industry (NetInd) — the exchange of long contracts (instead of
## one-off orders), the contracts under way in «Прийняті вантажі», «Промисловість» (the concerns, their plants
## in many countries and the flows between them: who supplies what to whom and who carries it).

const D = preload("res://scripts/logistics/game_data.gd")
const MODE_IC := {"road": "truck", "rail": "train", "sea": "ship", "air": "plane"}
const MODE_N := {"road": "Авто", "rail": "Залізниця", "sea": "Море", "air": "Авіа"}
## the exchange's tags, each in its own colour
const TAG := {"tender": "#ffd166", "once": "#ff8fab", "plan": "#5cc8f2", "dl": "#f1c453", "own": "#c08bff", "land": "#4fd1c5", "border": "#ffb347", "cold": "#8fd8ff", "again": "#5fd08a", "days": "#9fb3c8", "pair": "#7ee08a"}
const FILT := [["all", "Усі"], ["once", "Разові"], ["tender", "Тендери"], ["local", "Локальні"], ["intl", "Міжнародні"], ["multi", "Мультимодальні"], ["dang", "Небезпечні"]]

var w: Windows
var sim: Sim
var nw: NetWin


func _init(w_: Windows, nw_: NetWin = null) -> void:
	w = w_
	sim = w_.sim
	nw = nw_ if nw_ != null else NetWin.new(w_)


func _pl(pid: int) -> String:
	return sim.PL[pid].name


func _modes(ms: Array) -> HBoxContainer:
	var h := Ui.hbox(4)
	var seen := {}
	for m in ms:
		if seen.has(m):
			continue
		seen[m] = true
		var i := Ui.icon(MODE_IC.get(m, "truck"), 15, Ui.FG2)
		i.tooltip_text = MODE_N.get(m, m)
		h.add_child(i)
	return h


func _ctr_rev() -> Array:
	var I := NetInd.of(sim)
	var now := 0.0
	var last := 0.0
	var tpm := 0.0
	for C in I.ctr:
		now += float(C.m.rev)
		tpm += float(C.tpm)
		if C.hist.size():
			last += float(C.hist.back().rev)
	return [now, last, tpm]


# ====================================================================== the exchange
func board(body: VBoxContainer) -> void:
	var I := NetInd.of(sim)
	var rv := _ctr_rev()
	body.add_child(Windows._grid(3, [
		Windows._stat("Пропозицій", str(I.off.size()), "нові щодня, кожна діє 10–20 днів", Windows._tip("Біржа контрактів", "Пропозиції від концернів: потоки між їхніми заводами, які ще ніхто для вас не везе. Більше хабів — більше пропозицій поруч із ними.")),
		Windows._stat("Ваших контрактів", str(I.ctr.size()), "%s т на місяць" % Ui.grp(rv[2])),
		Windows._stat("Виручка контрактів", Ui.usd(rv[0]), "цього місяця · минулого %s" % Ui.usd(rv[1]))]))
	body.add_child(Ui.hint("[b]Контракти промисловості.[/b] Концерни мають заводи в різних країнах і на різних материках: руда йде на комбінат, сталь — на завод комплектуючих, двигуни — на автозавод, продукти — в розподільчі центри. Контракт — це потік: стільки тонн щомісяця на місяці й роки. Поставки з'являються у відправника за графіком, щойно ви прокладете під контракт рейс: зупинки по черзі й що робити на кожній. Техніка, закріплена за хабом («Керування хабом» → «Гараж»), їздить вашими рейсами сама. Разові вантажі — одна партія: взяли й відправили своїм рейсом. Тендери (з ліцензії «Вантажні перевезення»): подайте ставку, і контракт дістанеться тому, хто запросить найменше.", "factory"))
	var cty: int = NetWin.cty
	var twn: int = NetWin.town
	var L: Array = I.off.duplicate()
	if twn >= 0 and twn < sim.PL.size():   # a town picked on the map: what goes from it and to it
		var tc: int = int(sim.PL[twn].cid)
		var ab := Windows._btn("Уся країна", "sm", "flag", func(): if NetWin.mu != null: NetWin.mu.show_country(tc))
		var all := Windows._btn("Весь світ", "sm", "globe", func(): if NetWin.mu != null: NetWin.mu.close_insp())
		var hd := Ui.hbox(8, [Windows._sect("Вантажі міста " + sim.PL[twn].name), ab, all])
		hd.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(hd)
		L = L.filter(func(O): return int(O.from) == twn or int(O.to) == twn)
	elif cty >= 0 and cty < sim.states.size():
		var all := Windows._btn("Весь світ", "sm", "globe", func(): if NetWin.mu != null: NetWin.mu.close_insp())
		var hd := Ui.hbox(8, [Windows._sect("Контракти з країни " + sim.states[cty].name), all])
		hd.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(hd)
		L = L.filter(func(O): return sim.PL[O.from].cid == cty or sim.PL[O.to].cid == cty)
	else:
		body.add_child(Windows._sect("Біржа контрактів · весь світ"))
	var flt: String = w.st.get("ifilt", "all")
	var cnt := {}
	for f in FILT:
		cnt[f[0]] = 0
	var kk := {}
	for O in L:
		kk[O.id] = NetInd.kinds(sim, O)
		cnt.all += 1
		for f in kk[O.id]:
			if kk[O.id][f]:
				cnt[f] += 1
	body.add_child(Ui.seg(FILT.map(func(f): return [f[0], "%s · %d" % [f[1], cnt[f[0]]]]), flt, func(x):
		w.st.ifilt = x
		w.st.bmore = 0
		w._do({}), true))
	if flt != "all":
		L = L.filter(func(O): return kk[O.id].get(flt, false))
	if L.is_empty():
		if twn >= 0 and flt == "all":
			body.add_child(Windows._note("З цього міста й сюди зараз вантажів немає. Подивіться всю країну або весь світ."))
		else:
			body.add_child(Windows._note("Пропозицій поки немає — вони з'являються щодня." if cty < 0 and flt == "all" else "Таких пропозицій зараз немає. Оберіть іншу групу%s." % (" або «Весь світ»" if cty >= 0 else "")))
		return
	# first what the company may take now, near its hubs first
	var dd := {}
	var ok := {}
	for O in L:
		dd[O.id] = minf(sim._hub_d(sim.PL[O.from]), sim._hub_d(sim.PL[O.to]))
		ok[O.id] = NetInd.why(sim, O) == ""
	L.sort_custom(func(a, b): return (ok[a.id] and not ok[b.id]) or (ok[a.id] == ok[b.id] and float(dd[a.id]) < float(dd[b.id])))
	var n: int = maxi(w.st.bmore, 15)
	var v := Ui.vbox(8)
	for O in L.slice(0, n):
		await w._pause()
		v.add_child(offer_card(O))
	body.add_child(v)
	if L.size() > n:
		body.add_child(w._more(L.size() - n, "bmore"))


func _plants_line(C: Dictionary) -> String:
	var A: Dictionary = NetInd.plant(sim, int(C.a))
	var B: Dictionary = NetInd.plant(sim, int(C.b))
	var ca: String = NetInd.corp(sim, int(A.corp)).n
	var cb: String = NetInd.corp(sim, int(B.corp)).n
	if A.corp == B.corp:
		return "%s → %s · %s" % [NetInd.KIND[A.k].n, NetInd.KIND[B.k].n, ca]
	return "%s (%s) → %s (%s)" % [NetInd.KIND[A.k].n, ca, NetInd.KIND[B.k].n, cb]


func offer_card(O: Dictionary) -> PanelContainer:
	var A: Dictionary = sim.PL[O.from]
	var B: Dictionary = sim.PL[O.to]
	var cg: Dictionary = sim.cargo_i[O.cg]
	var one: float = float(O.tpm) * float(O.every) / 30.0 / maxf(1.0, float(O.n))
	var once: bool = O.get("once", false)
	if once:
		one = float(O.tons)
	var info := Ui.vbox(3)
	info.add_child(Ui.hbox(6, [w._place(O.from), Ui.label("→", 14), w._place(O.to)]))
	info.add_child(Windows._icl(cg.ic, "%s · %s т" % [NetInd.pname(O.p), Ui.loc(O.tons)] if once else "%s · партія %s т · %s т/міс · %d міс." % [NetInd.pname(O.p), Ui.loc(float(O.tpm) * float(O.every) / 30.0 / maxf(1.0, float(O.n))), Ui.grp(O.tpm), int(O.months)]))
	info.add_child(Windows._icl("factory", _plants_line(O), Ui.MUTED, 12))
	var P: Variant = sim.net_path(O.from, O.to, one, float(O.dl), one * float(O.rate))
	if P != null and P.legs.size():
		var wy := nw._way(P.legs)
		var ok: bool = P.t <= float(O.dl)
		wy.add_child(Ui.label("· поставка ≈ %s · витрати ≈ %s" % [Ui.days(P.t), Ui.usd(P.c)], 13, Ui.GOOD if ok and P.c < one * float(O.rate) * .7 else (Ui.WARN if ok else Ui.BAD)))
		wy.tooltip_text = Windows._tip("Шлях через вашу мережу", "Оцінка для однієї поставки, якщо везти її окремо, через ваші хаби й термінали партнерів. Разом з іншими вантажами в одному рейсі вона обійдеться дешевше.")
		info.add_child(wy)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rate := Ui.num(Ui.usd(float(O.pay)) if once else ("до %s/т" if O.get("tender") else "%s/т") % Ui.usd(float(O.rate)), 16)
	rate.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var mon := Ui.label("%s/т" % Ui.usd(float(O.pay) / maxf(.1, float(O.tons))) if once else "≈ %s/міс" % Ui.usd(float(O.rate) * float(O.tpm)), 13, Ui.FG2)
	mon.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var mi := Ui.icon(NetInd.KIND[NetInd.plant(sim, int(O.a)).k].ic, 18, Ui.ACCENT)
	mi.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var pills := HFlowContainer.new()
	pills.add_theme_constant_override("h_separation", 6)
	pills.add_theme_constant_override("v_separation", 6)
	if once:
		pills.add_child(Ui.pill("Разове перевезення", TAG.once, "box"))
	else:
		var sp := Ui.pill("Регулярні поставки: %s т кожні %d дн." % [Ui.loc(one * float(O.n), 1), int(O.every)], TAG.plan, "refresh")
		sp.tooltip_text = Windows._tip("Графік", "Кожні %d дн. у місті %s з'являється партія%s. На кожну — %s, щоб довезти." % [int(O.every), A.name, (" з %d вантажів" % int(O.n)) if int(O.n) > 1 else "", Ui.days(float(O.dl))])
		pills.add_child(sp)
	pills.add_child(Ui.pill("Термін доставки %d дн." % ceili(float(O.dl)), TAG.dl, "info"))
	if O.get("own"):
		var op := Ui.pill("Внутрішньогрупове перевезення", TAG.own, "org")
		op.tooltip_text = Windows._tip("Мережа одного концерну", "Концерн переміщує свої товари між власними заводами в різних країнах.")
		pills.add_child(op)
	if A.land != B.land:
		pills.add_child(Ui.pill("Міжконтинентальне перевезення", TAG.land, "globe"))
	elif A.cid != B.cid:
		pills.add_child(Ui.pill("Міжнародне перевезення", TAG.border, "flag"))
	if cg.get("reefer"):
		pills.add_child(Ui.pill("Температурний режим", TAG.cold, "snow"))
	var pseen := {}
	for m in O.ref:
		for id in sim.perm_need(cg, String(m)):
			if not pseen.has(id):
				pseen[id] = true
				pills.add_child(Ui.pill(sim.perm_i[id].n.split(":")[0], "good" if sim.perm_ok(id) else "bad", sim.perm_i[id].ic))
	if O.has("pair"):   # sized to the room left in the player's vehicle on a run that goes this way anyway
		var Pr: Dictionary = O.pair
		var pp := Ui.pill("Попутний вантаж", TAG.pair, "layers")
		pp.tooltip_text = Windows._tip("Попутний вантаж", "Йде в той самий бік, що й «%s → %s»%s. Поставка %s т поміститься в машину на %s т поруч із %s т того вантажу. Гак ≈ %d%% шляху." % [sim.PL[Pr.from].name, sim.PL[Pr.to].name, " (ваш контракт)" if Pr.ctr else "", Ui.loc(NetInd._one(O), 1), Ui.loc(float(Pr.cap), 0), Ui.loc(float(Pr.one), 1), roundi(float(Pr.det) * 100.0)])
		pills.add_child(pp)
		pills.move_child(pp, 0)
	if O.get("again"):
		pills.add_child(Ui.pill("Пролонгація контракту", TAG.again, "handshake"))
	if not O.get("tender"):
		pills.add_child(Ui.pill("Пропозиція дійсна %d дн." % maxi(1, ceili(float(O.exp) - sim.day)), TAG.days, "info"))
	var why := NetInd.why(sim, O)
	if why != "":
		pills.add_child(Ui.pill(why, "bad", "lock"))
	var oid: int = O.id
	var shw := w.show_btn(-2000000 - oid, {"id": -2000000 - oid, "from": O.from, "to": O.to, "ioff": oid})
	if O.get("tender"):   # a tender: the player's rate; the lowest one gets the contract when the bids close
		var tp := Ui.pill("Тендер · прийом заявок %d дн." % maxi(1, ceili(float(O.exp) - sim.day)), TAG.tender, "handshake")
		tp.tooltip_text = Windows._tip("Тендер", "Концерн віддасть контракт перевізнику з найнижчою ставкою. Учасників ≈ %d. Ставка не вища за %s/т; кращий рейтинг дає кілька відсотків переваги. Результат — коли закінчиться прийом заявок." % [int(O.bids), Ui.usd(float(O.ceil))])
		pills.add_child(tp)
		pills.move_child(tp, 0)
		var cur: float = float(O.get("bid", -1))
		var ks := []
		for k in NetInd.BID_K:
			ks.append([k, "%s/т" % Ui.usd(float(O.ceil) * k)])
		var sel: float = NetInd.BID_K[0]
		for k in NetInd.BID_K:
			if cur > 0 and absf(float(O.ceil) * k - cur) < .02:
				sel = k
		var pick := [sel]
		var sg := Ui.seg(ks, sel, func(x): pick[0] = x)
		var bb := Windows._btn("Змінити заявку" if cur > 0 else "Подати заявку", "pri sm", "doc", func(): w._do(NetInd.bid(sim, oid, float(pick[0]))), why == "",
			why if why != "" else Windows._tip("Подати заявку", "Ставка за тонну на %d міс., %s т/міс. Нижча ставка — більше шансів, менший заробіток." % [int(O.months), Ui.grp(O.tpm)]))
		var row := Ui.hbox(8, [Ui.spacer(), shw, Ui.lbl("Ставка"), sg, bb])
		if cur > 0:
			row.add_child(Ui.pill("Подано %s/т" % Ui.usd(cur), "good", "check"))
			row.move_child(row.get_child(row.get_child_count() - 1), 0)
		return Windows._blk(Ui.vbox(8, [Ui.hbox(10, [mi, info, Ui.vbox(2, [rate, mon])]), pills, Windows._card_rule(), row]), Color(TAG.tender) if cur > 0 else Ui.LINE)
	if once:
		var tk := Windows._btn("Взяти вантаж", "pri sm", "box", func(): w._do(NetInd.take(sim, oid)), why == "",
			why if why != "" else Windows._tip("Взяти вантаж", "%s т з міста %s до %s за %s. Вантаж чекатиме у відправника: заберіть його своїм рейсом і довезіть за %s." % [
				Ui.loc(O.tons), A.name, B.name, Ui.usd(float(O.pay)), Ui.days(float(O.dl))]))
		return Windows._blk(Ui.vbox(8, [Ui.hbox(10, [mi, info, Ui.vbox(2, [rate, mon])]), pills, Windows._card_rule(), Ui.hbox(8, [Ui.spacer(), shw, tk])]))
	var take := Windows._btn("Укласти контракт", "pri sm", "handshake", func(): w._do(NetInd.take(sim, oid)), why == "",
		why if why != "" else Windows._tip("Укласти контракт", "%s т на місяць з міста %s до %s протягом %d міс., %s за тонну. Оплата за кожну доставлену партію; якщо за місяць вчасно доставлено менше %d%%, штраф %d%% від ставки за недовезене. Три такі місяці — і концерн розриває контракт." % [
			Ui.grp(O.tpm), A.name, B.name, int(O.months), Ui.usd(float(O.rate)), roundi(NetInd.OK_SHARE * 100), roundi(NetInd.PEN * 100)]))
	return Windows._blk(Ui.vbox(8, [Ui.hbox(10, [mi, info, Ui.vbox(2, [rate, mon])]), pills, Windows._card_rule(), Ui.hbox(8, [Ui.spacer(), shw, take])]))


# ====================================================================== the contracts under way
func contracts(body: VBoxContainer) -> void:
	var I := NetInd.of(sim)
	body.add_child(Windows._sect("Контракти · %d" % I.ctr.size()))
	if I.ctr.is_empty():
		body.add_child(Ui.hint("Контрактів ще немає. Візьміть перший на «Біржі контрактів»: невеликі потоки біля штабу якраз для перших вантажівок.", "handshake"))
		return
	for C in I.ctr:
		body.add_child(ctr_card(C))


func ctr_card(C: Dictionary) -> PanelContainer:
	var cg: Dictionary = sim.cargo_i[C.cg]
	var head := Ui.hbox(8, [Ui.icon(cg.ic, 18, Ui.ACCENT), Windows._b("%s · %s т/міс" % [NetInd.pname(C.p), Ui.grp(C.tpm)], 14), Ui.spacer(), Ui.num("%s/т" % Ui.usd(float(C.rate)), 14)])
	var lane := Ui.hbox(6, [w._place(C.from, 13), Ui.label("→", 13), w._place(C.to, 13), Ui.spacer(), _modes(C.ref)])
	var v := Ui.vbox(6, [head, lane, Windows._note(_plants_line(C), Ui.MUTED, 12)])
	# this month: shipped, delivered on time, late or lost
	var sent: float = float(C.m.sent)
	var ok: float = float(C.m.ok)
	var bad: float = float(C.m.bad)
	var done := ok + bad
	var sh := ok / done if done > 0 else 1.0
	var bar := ProgressBar.new()
	bar.min_value = 0
	bar.max_value = 1
	bar.value = sh
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(120, 8)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var col: Color = Ui.GOOD if sh >= NetInd.OK_SHARE else Ui.BAD
	bar.add_theme_stylebox_override("fill", Ui.box(col))
	bar.add_theme_stylebox_override("background", Ui.box(Ui.GLASS_LO))
	var mline := Windows._note("Цього місяця: відправлено %s т · вчасно %s т · із запізненням чи втрачено %s т" % [Ui.loc(sent, 1), Ui.loc(ok, 1), Ui.loc(bad, 1)], Ui.FG2, 12)
	if NetInd.live(C):
		v.add_child(Ui.hbox(10, [bar, Ui.label("%d%% вчасно" % roundi(sh * 100), 12, col), mline]))
	var cid: int = C.id
	var hb0 := _near_hub(int(C.from))
	if hb0 < 0:
		hb0 = int(sim.CO.hq)
	var mine: Array = NetRoutes.of_ctr(sim, cid)
	var plan := func() -> void:   # the route on the map: the vehicle and the towns clicked by the player
		var a: Dictionary = {"a": hb0, "ctr": cid}
		if mine.size():   # laid before: from its start, its towns, its vehicle
			var R0: Dictionary = mine[0]
			a = {"a": int(R0.stops[0]), "ctr": cid, "m": String(R0.m), "way": R0.stops.slice(1), "vid": int(R0.get("vid", -2))}
		w.net_dialog.emit("route", a)
	if not NetInd.live(C):   # taken, the route not laid yet: nothing ships
		var dl: float = maxf(0.0, float(C.plan_by) - sim.day)
		v.add_child(Ui.hint("[b]Потрібен маршрут.[/b] Оберіть машину й прокладіть на мапі маршрут через %s (забрати) і %s (доставити) — тоді поставки почнуться. Ще %s — інакше концерн віддасть контракт іншим." % [_pl(C.from), _pl(C.to), Ui.days(dl)],
			"road", Ui.WARN if dl > 3 else Ui.BAD))
		var bp := Ui.hbox(8, [w.show_btn(-3000000 - cid, {"id": -3000000 - cid, "from": C.from, "to": C.to, "ictr": cid}), Ui.spacer()])
		bp.add_child(Windows._btn("Прокласти маршрут", "pri sm", "road", plan, true,
			Windows._tip("Прокласти маршрут", "Маршрут на мапі зі старту %s: оберіть машину, клікайте %s, %s і куди повернутися. Збережіть — і контракт у роботі." % [_pl(hb0), _pl(C.from), _pl(C.to)])))
		v.add_child(Windows._card_rule())
		v.add_child(bp)
		return Windows._blk(v, Ui.WARN)
	var chn := NetRoutes.chain(sim, int(C.from), int(C.to))
	if chn.size():
		v.add_child(Windows._note("Рейси: " + " · ".join(chn.map(func(x): return NetRoutes.name(sim, x.R))), Ui.FG2, 12))
	else:
		v.add_child(Windows._note("Рейсу між цими містами більше немає: поставки чекатимуть у відправника", Ui.BAD, 12))
	var left: float = maxf(0.0, float(C.until) - sim.day)
	v.add_child(Windows._note("До кінця %s · наступна партія за %s · дедлайн партії %s · усього виручка %s%s · поганих місяців %d з %d" % [Ui.days(left), Ui.days(maxf(0, float(C.next) - sim.day)),
		Ui.days(float(C.dl)), Ui.usd(float(C.tot.rev)), (" · штрафи %s" % Ui.usd(float(C.tot.pen))) if float(C.tot.pen) > 0 else "", int(C.miss), NetInd.MISS_MAX],
		Ui.BAD if int(C.miss) >= 2 else Ui.MUTED, 12))
	var bs := Ui.hbox(8)
	bs.add_child(w.show_btn(-3000000 - cid, {"id": -3000000 - cid, "from": C.from, "to": C.to, "ictr": cid}))
	bs.add_child(Windows._btn("Змінити маршрут", "sm", "road", plan, true, "Маршрут контракту на мапі: машина й міста"))
	bs.add_child(Ui.spacer())
	var au: bool = C.get("auto", false)
	var vs := NetInd.ctr_vehs(sim, C)
	var ab := Windows._btn("Автоматичне відправлення", "pri sm" if au else "sm", "check", func(): w._do(NetInd.set_auto(sim, cid, not au)), au or vs.size() > 0,
		Windows._tip("Автоматичне відправлення", ("Увімкнено: %s їде маршрутом контракту, щойно надходить партія, і не береться за інші рейси, поки діє контракт. Клік — вимкнути." if au else \
			"%s поїде маршрутом контракту, щойно надійде партія, і не братиметься за інші рейси, поки діє контракт.") % ", ".join(vs.map(func(x): return "%s #%d" % [D.VT[x.t].n, x.id]))) if vs.size() or au \
			else "Спершу прокладіть маршрут контракту зі своєю машиною")
	bs.add_child(ab)
	var fine := NetInd.end_fine(C, sim.day)
	bs.add_child(Windows._btn("Розірвати · %s" % Ui.usd(fine), "sm", "close", func(): w._do(NetInd.end(sim, cid)), true, "Неустойка — за решту строку (до 3 місяців), рейтинг −0.2"))
	v.add_child(Windows._card_rule())
	v.add_child(bs)
	return Windows._blk(v, Ui.BAD if int(C.miss) >= 2 else Ui.LINE)


func _near_hub(pid: int) -> int:
	var A: Dictionary = sim.PL[pid]
	var hb := -1
	var bd := 1e9
	for h in sim.CO.hubs:
		var q: Dictionary = sim.PL[h.pid]
		var d := JS.hypot(q.x - A.x, q.z - A.z)
		if q.land == A.land and d < bd:
			bd = d
			hb = h.pid
	return hb


# ====================================================================== «Промисловість»
func industry(body: VBoxContainer) -> void:
	var I := NetInd.of(sim)
	var served := 0
	for L in I.ln:
		if int(L.ctr) >= 0:
			served += 1
	var ew := 0.0
	for P in I.pl:
		ew += float(P.e)
	body.add_child(Windows._grid(3, [
		Windows._stat("Концернів", str(I.corp.size()), "заводів %d" % I.pl.filter(func(P): return P.k != "shop").size()),
		Windows._stat("Потоків між заводами", str(I.ln.size()), "ви везете %d" % served),
		Windows._stat("Завантаження заводів", "%d%%" % roundi(ew / maxf(1, I.pl.size()) * 100), "у середньому по світу", Windows._tip("Завантаження", "Завод працює настільки, наскільки отримує сировину. Потоки, які везуть інші, доходять на 75–100%; ваші — як ви доставляєте. Добре забезпечений завод росте, і його контракти більшають."))]))
	body.add_child(Ui.hint("Усі виробництва пов'язані: рудники й нафтопромисли → металургія й НПЗ → комплектуючі, двигуни, електроніка → автозаводи, меблі, ліки → розподільчі центри міст. Якщо завод недоотримує сировину, він працює менше, і менше відвантажує далі ланцюгом.", "layers"))
	var sel: int = w.st.get("icorp", -1)
	var opts := [[-1, "Усі концерни", "org"]]
	for C in I.corp:
		opts.append([int(C.id), C.n, "org"])
	body.add_child(Ui.hbox(10, [Ui.lbl("Концерн"), Dropdown.make(opts, sel, func(x):
		w.st.icorp = int(x)
		w._do({}), 30)]))
	for C in I.corp:
		if sel >= 0 and int(C.id) != sel:
			continue
		var ps: Array = I.pl.filter(func(P): return int(P.corp) == int(C.id) and P.k != "shop")
		var nshop: int = I.pl.filter(func(P): return int(P.corp) == int(C.id) and P.k == "shop").size()
		var lands := {}
		var ctys := {}
		for P in ps:
			lands[sim.PL[P.pid].land] = true
			ctys[sim.PL[P.pid].cid] = true
		var sw := ColorRect.new()
		sw.color = Color(C.col)
		sw.custom_minimum_size = Vector2(10, 10)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var rows := Ui.vbox(4, [Ui.hbox(8, [sw, Windows._b(C.n, 14), Windows._note("заводів %d · країн %d · материків %d" % [ps.size(), ctys.size(), lands.size()] + (" · постачає магазини %d міст" % nshop if nshop else ""), Ui.MUTED, 12)])])
		for P in ps:
			rows.add_child(_plant_row(P))
		body.add_child(Windows._blk(rows))
		if sel < 0 and body.get_child_count() > 40:
			break


func _plant_row(P: Dictionary) -> Control:
	var K: Dictionary = NetInd.KIND[P.k]
	var e: float = float(P.e)
	var outs := []
	for p in K.out:
		outs.append(NetInd.pname(p).to_lower())
	var ins := []
	var mine := 0
	for L in NetInd.links_of(sim, P):
		if int(L.b) == int(P.id):
			ins.append(NetInd.pname(L.p).to_lower())
		if int(L.ctr) >= 0:
			mine += 1
	var uniq := {}
	for x in ins:
		uniq[x] = true
	var sub := ("робить: " + ", ".join(outs)) if outs.size() else "приймає товари для міста"
	if uniq.size():
		sub += " · потребує: " + ", ".join(uniq.keys())
	if mine:
		sub += " · ваших контрактів: %d" % mine
	var nm := Ui.vbox(1, [Ui.hbox(6, [Windows._b(K.n, 13), w._place(P.pid, 13, false)]), Windows._note(sub, Ui.MUTED, 12)])
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col: Color = Ui.GOOD if e >= .9 else (Ui.WARN if e >= .6 else Ui.BAD)
	var r := Ui.num("%d%%" % roundi(e * 100), 13, col)
	r.tooltip_text = "Завантаження заводу · розмір ×%.2f" % float(P.sz)
	return Ui.hbox(10, [Ui.icon(K.ic, 16, Ui.FG2), nm, r])
