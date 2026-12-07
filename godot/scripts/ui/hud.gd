class_name Hud
extends Control
## The always-visible interface of the HTML version in company mode (02-body.html + coHUD / buildHUD):
## top — the menu button, the company card (logo, name, licence, headquarters), the KPIs; left — the rail of
## windows; bottom — the time controls, date and clock, trips, fuel and parts prices, this month's revenue,
## the news ticker.

signal window_requested(id: String)
signal menu_requested
signal mode_changed(mode: String)

const RAIL := [["natGov", "crown", "Уряд", "Ваша держава: казна, бюджет, податки, армія, настрої людей і мета.", "nat"],
	["natRes", "scale", "Ресурси країни", "Що ваша держава виробляє й споживає, чого бракує, що не працює і чому.", "nat"],
	["natBuild", "crane", "Будівництво", "Черга будівництва ліній: скільки днів лишилось, яких матеріалів бракує, свої чи імпортні.", "nat"],
	["natTrade", "trade", "Торгівля", "Прикордонні пункти, угоди на постачання за сталою ціною, пропозиції сусідів і спотова торгівля.", "nat"],
	["natDip", "handshake", "Дипломатія", "Усі держави: відносини, торгівля, угоди, санкції, блоки, розвідка й тиск.", "nat"],
	["natWar", "swords", "Війни", "Армія, фронти, окупація, удари по мережах ворога й мир.", "nat"],
	["natCards", "mail", "Рішення", "Пропозиції, прохання й ультиматуми, що чекають вашої відповіді.", "nat"],
	["infCorp", "org", "Корпорація", "Ваша інфраструктурна корпорація: каса, мережі, які вона будуватиме, і звідки дохід.", "inf"],
	["infLines", "road", "Лінії", "Ваші лінії: що кожна везе, наскільки завантажена, скільки заробляє й коштує.", "inf"],
	["infWorld", "chart", "Економіка світу", "Баланс кожного ресурсу у світі: скільки виробляється й споживається, запаси й ціни.", "inf"],
	["infEnts", "factory", "Підприємства", "Підприємства світу за класами: що вони виробляють і чого їм бракує.", "inf"],
	["infCities", "home", "Міста", "Міста й села: населення, рівень і забезпечення потреб.", "inf"],
	["infStates", "flag", "Держави", "Держави світу: випуск, енергія, вода, тепло, торгівля й дефіцити.", "inf"],
	["infCtr", "briefcase", "Контракти", "Замовлення підприємств, міст і держав: що збудувати чи забезпечити — і скільки за це заплатять.", "inf"],
	["infNews", "news", "Новини", "Що відбувається в економіці світу: міста ростуть і скорочуються, люди виїжджають.", "inf"],
	["polState", "flag", "Держава", "Ваша країна: показники, ресурси й розподіл державного бюджету.", "pol"],
	["polWorld", "org", "Світ", "Усі держави світу: економіка, стабільність, ресурси й вплив.", "pol"],
	["polEcon", "factory", "Економіка", "Підприємства, виробничі ланцюжки, баланс товарів і пропускна здатність транспорту.", "pol"],
	["polProd", "gear", "Виробництво", "Заводи в містах, родовища й лінії від них до заводів, деревина й камінь для будівництва.", "pol"],
	["polMarket", "chart", "Світовий ринок", "Ціни на товари, експортери, мита, заборона експорту й ембарго.", "pol"],
	["polDip", "handshake", "Дипломатія", "Відносини, довіра, договори з термінами й умовами, пропозиції інших держав.", "pol"],
	["polAlly", "shield", "Альянси", "Блоки держав: статут, спільний бюджет, голосування, санкції.", "pol"],
	["polArmy", "fist", "Армія", "Армії, комплектування й мобілізація, техніка, досвід, мораль і постачання.", "pol"],
	["polWar", "swords", "Війни", "Фронти, окупація, втома від війни, мирні переговори й оголошення війни.", "pol"],
	["polTech", "atom", "Технології", "Дерево розвитку: промисловість, енергетика, військова справа, логістика, суспільство.", "pol"],
	["polNews", "news", "Новини світу", "Війни, економіка, дипломатія, технології, суспільство й природа: що відбувається у світі.", "pol"],
	["coHome", "briefcase", "Компанія", "Огляд, рейтинг, ліцензії, досягнення і поради."],
	["coJobs", "box", "Біржа вантажів", "Замовлення від підприємств, прокладання маршрутів, автодиспетчеризація, тендери."],
	["coCargo", "check", "Прийняті вантажі", "Альтернативний баланс: де кожен прийнятий вантаж і куди йому далі — забрати, відправити.", "alt"],
	["coInd", "factory", "Промисловість", "Концерни, їхні заводи в різних країнах і потоки між ними: хто що кому постачає й хто це везе.", "ind"],
	["coTrips", "road", "Рейси в дорозі", "Техніка в рейсах, ділянки маршрутів, повернення в хаби, останні доставки."],
	["coFleet", "truck", "Автопарк", "Купівля, продаж і ремонт техніки."],
	["coNet", "globe", "Мережа хабів", "Ваші хаби та їхні рівні, країни й міста для нових хабів."],
	["coStaff", "users", "Персонал і менеджмент", "Водії, машиністи, моряки й пілоти з кандидатів, зарплати, моральний дух, менеджери."],
	["coFin", "coins", "Фінанси", "Прибутки й витрати, кредити, рейтинг компаній світу."],
	["|"],
	["ruler", "ruler", "Виміряти відстань", "Точки на мапі (міста чи будь-яке місце на дорозі): відстань по дорогах, час і пальне для обраної техніки."],
	["news", "news", "Стрічка новин", "Що відбувається у світі."]]
const POL_RAIL := ["polState", "polProd", "polWorld", "polNews"]   # «Держава» from nothing: the rest opens in later eras
const SPEED := [["pause", "Пауза (пробіл)"], ["play", "Звичайна швидкість"], ["ff", "Швидко"], ["fff", "Дуже швидко"]]

var session: GameSession
var open_window := ""
var tool_on := ""   # a tool on the map shown as on in the rail (the ruler)

var _name: Label
var _sub: Label
var _logo: Control
var _kpis: HBoxContainer
var _kpi_vals: Array = []
var _rail_btns := {}
var _rail: Control
var _grade: Control
var _grade_box: Control
var _grade_key := ""
var _refresh_t := 0.0
var studio := {}   # the trailer studio's numbers shown instead of the company's: cash, rating, del, lic
var _badges := {}
var _top_co: Control             # the company's bar (the logistics modes)
var _top_pol: Control            # «Держава»: the state's bar instead
var _pol_flag: Control
var _pol_name: Label
var _pol_sub: Label
var _pol_vals: Array = []
var _pol_key := ""
var _mode_cell: Control          # the map layers of the logistics modes
var _mode_cell_pol: Control      # «Держава»: only the political and the routes
var _mode_cell_inf: Control      # «Інфраструктура»: the political, the resources and a layer for each network
var _inf_dd: Dropdown
var _inf_base := "pol"           # the map's own layer when no network is shown
var _pol_on := false
var _inf_on := false
var _top_inf: Control            # «Інфраструктура»: the corporation's bar
var _inf_name: Label
var _inf_sub: Label
var _inf_vals: Array = []
var _inf_lbls: Array = []        # the top cells' names: «Країна» names them its own way
var _inf_cells: Array = []
var _inf_nat := false
var _price_lbl: Label
var _price_cell: Control          # «Держава»: the prices that moved most
var _prices: HBoxContainer
var _price_key := ""
var _speed_btns: Array = []
var mode_dd: Dropdown
var _cells := {}
var _ticker: HBoxContainer       # the news one after another, twice in a row (a seamless loop)
var _ticker_clip: Control
var _ticker_x := 0.0
var _ticker_last: Variant = null # the newest news already in the line
var _ticker_sim: Variant = null
const TICKER_N := 8              # how many of the latest news run
const TICKER_SPEED := 48.0       # px a second


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = Ui.theme()
	_build_top()
	_build_rail()
	_build_bar()


# ---------- top ----------
func _build_top() -> void:
	var top := Ui.hbox(8)
	top.position = Vector2(14, 14)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	_top_co = top
	_build_pol_top()
	_build_inf_top()
	# #yearBox.grbox: the badge of the grade of experience, 30 px in a 62 px box, the ladder in the tooltip
	var menu: TipPanel = Ui.glass(Ui.GLASS, Ui.LINE, TipPanel.new())
	menu.tip_builder = _grade_tip_ui
	menu.tooltip_text = "Грейд"   # the content comes from _grade_tip_ui
	menu.custom_minimum_size = Vector2(62, 0)
	_grade = Control.new()
	_grade.custom_minimum_size = Vector2(30, 30)
	_grade.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_grade.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_grade.mouse_filter = Control.MOUSE_FILTER_IGNORE   # the panel shows the tooltip
	_grade.draw.connect(func(): if session != null and session.sim != null: paint_grade(_grade, session.sim.co_grade(), 30))
	menu.add_child(_grade)
	_grade_box = menu
	top.add_child(menu)
	# the company card
	var who := Ui.glass()
	_logo = Control.new()
	_logo.custom_minimum_size = Vector2(46, 30)
	_logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER   # .who img: 46×30, not the height of the row
	_logo.draw.connect(_draw_logo)
	_name = Ui.label("—", 14, Ui.FG, Ui.font("display", 600, .6))
	_sub = Ui.label("—", 12, Ui.MUTED)
	who.add_child(Ui.margin(Ui.hbox(12, [_logo, Ui.vbox(3, [_name, _sub])]), 8, 8, 14, 8))
	top.add_child(who)
	# KPIs
	var kp := Ui.glass()
	_kpis = Ui.hbox(0)
	kp.add_child(_kpis)
	top.add_child(kp)
	for k in ["Гроші", "Прибуток / міс", "Рейтинг", "Доставлено", "Техніка", "Хаби", "Персонал", "Ліцензія"]:
		var cell := PanelContainer.new()
		cell.add_theme_stylebox_override("panel", _cell_box(k != "Ліцензія"))
		cell.custom_minimum_size.x = 84
		var v := Ui.hbox(4, [Ui.num("—", 15)])
		cell.add_child(Ui.vbox(5, [Ui.lbl(k), v]))
		cell.mouse_filter = Control.MOUSE_FILTER_PASS
		_kpis.add_child(cell)
		_kpi_vals.append(v)


## «Держава»: the state's card (flag, name, form of government, leader) and its numbers
func _build_pol_top() -> void:
	var top := Ui.hbox(8)
	top.position = Vector2(14, 14)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.visible = false
	add_child(top)
	_top_pol = top
	var who := Ui.glass()
	_pol_flag = Control.new()
	_pol_flag.custom_minimum_size = Vector2(46, 30)
	_pol_flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pol_name = Ui.label("—", 14, Ui.FG, Ui.font("display", 600, .6))
	_pol_sub = Ui.label("—", 12, Ui.MUTED)
	who.add_child(Ui.margin(Ui.hbox(12, [_pol_flag, Ui.vbox(3, [_pol_name, _pol_sub])]), 8, 8, 14, 8))
	who.tooltip_text = "Держава\nВаша країна: показники, ресурси й розподіл бюджету — у вікні «Держава»."
	who.mouse_filter = Control.MOUSE_FILTER_STOP
	who.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	who.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		window_requested.emit("polState"))
	top.add_child(who)
	var kp := Ui.glass()
	var row := Ui.hbox(0)
	kp.add_child(row)
	top.add_child(kp)
	var names := ["Населення", "Їжа", "Деревина", "Камінь", "Очки розвитку", "Епоха"]
	for i in names.size():
		var cell := PanelContainer.new()
		cell.add_theme_stylebox_override("panel", _cell_box(i < names.size() - 1))
		cell.custom_minimum_size.x = 84
		var v := Ui.hbox(4, [Ui.num("—", 15)])
		cell.add_child(Ui.vbox(5, [Ui.lbl(names[i]), v]))
		cell.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(cell)
		_pol_vals.append(v)


## «Інфраструктура»: the corporation and the world's economy in numbers
func _build_inf_top() -> void:
	var top := Ui.hbox(8)
	top.position = Vector2(14, 14)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.visible = false
	add_child(top)
	_top_inf = top
	var who := Ui.glass()
	_inf_name = Ui.label("—", 14, Ui.FG, Ui.font("display", 600, .6))
	_inf_sub = Ui.label("—", 12, Ui.MUTED)
	var ic := Ui.icon("org", 26, Ui.ACCENT)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	who.add_child(Ui.margin(Ui.hbox(12, [ic, Ui.vbox(3, [_inf_name, _inf_sub])]), 10, 8, 14, 8))
	who.tooltip_text = "Корпорація\nВаша інфраструктурна корпорація: каса, мережі й дохід — у вікні «Корпорація»."
	who.mouse_filter = Control.MOUSE_FILTER_STOP
	who.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	who.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		window_requested.emit("natGov" if InfGov.on(session.sim) else "infCorp"))
	top.add_child(who)
	var kp := Ui.glass()
	var row := Ui.hbox(0)
	kp.add_child(row)
	top.add_child(kp)
	var names := [["Каса", "Гроші корпорації на будівництво мереж."], ["Дохід", "Тарифи з ваших мереж за добу мінус їх утримання."],
		["Контракти", "Контракти у роботі з можливих одночасно; поруч — скільки пропозицій на дошці."], ["Працюють", "Підприємства світу, що працюють на повну."],
		["Дефіцит", "Підприємства, яким бракує сировини, енергії, води чи людей."], ["Зупинено", "Підприємства, що стоять: до них не доходить сировина, енергія чи вода."],
		["Не підключено", "Підприємства за містом, до яких не веде ні державна, ні ваша мережа: вони не працюють."], ["Населення", "Населення всіх міст і сіл світу."], ["Випуск світу", "Вартість усього, що світ виробляє за добу."]]
	for i in names.size():
		var cell := PanelContainer.new()
		cell.add_theme_stylebox_override("panel", _cell_box(i < names.size() - 1))
		cell.custom_minimum_size.x = 84
		var v := Ui.hbox(4, [Ui.num("—", 15)])
		var nl := Ui.lbl(names[i][0])
		cell.add_child(Ui.vbox(5, [nl, v]))
		cell.tooltip_text = "%s\n%s" % names[i]
		cell.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(cell)
		_inf_vals.append(v)
		_inf_lbls.append(nl)
		_inf_cells.append([cell, names[i]])


const NAT_TOP := [["Казна", "Гроші держави на мережі, армію й програми."], ["Бюджет", "Доходи держави за минулий місяць мінус видатки."],
	["Стабільність", "Настрої людей: нижче 30% — протести, нижче 12% — переворот."], ["Армія", "Військові, тисяч; поруч — сила."],
	["Війни", "Війни, у яких ви берете участь."], ["Санкції", "Санкції проти вас; поруч — ваші проти інших."],
	["Рішення", "Рішення, що чекають на вас."], ["Населення", "Населення вашої держави."], ["Мета", "Наскільки ви близько до мети."]]


## «Країна»: the dropdown's layers and the top's names follow the mode
func _nat_switch(nat: bool) -> void:
	_inf_nat = nat
	for i in _inf_cells.size():
		var nm: Array = NAT_TOP[i] if nat else _inf_cells[i][1]
		_inf_lbls[i].text = nm[0]
		_inf_cells[i][0].tooltip_text = "%s\n%s" % nm
	var io := [["pol", "Політична", "mapIc"]]
	if nat:
		io += [["res", "Природні ресурси", "tree"], ["n_rel", "Відносини з вами", "handshake"], ["n_trade", "Торгівля з вами", "trade"], ["n_def", "Дефіцити держав", "alert"],
			["n_sanc", "Санкції", "lock"], ["n_war", "Війни й союзи", "swords"]]
	for k in InfRoads.ORDER:
		io.append(["net:" + k, InfRoads.KINDS[k][1], InfRoads.KINDS[k][4]])
	_inf_dd.options = io


func _nat_refresh() -> void:
	var sim := session.sim
	var G := InfGov.of(sim)
	var c0 := InfGov.me(sim)
	var X := InfGov.S(sim, c0)
	_inf_name.text = String(sim.states[c0].get("full", sim.states[c0].name))
	_inf_sub.text = "Ваша держава · %s" % InfGov.GOALS[G.goal][0]
	var cash := InfGov.cash(sim, c0)
	_put(_inf_vals[0], [[Ui.usd(cash), Ui.BAD if cash < 0 else Ui.FG]])
	var bal: float = float(X.rev_m) - float(X.exp_m)
	_put(_inf_vals[1], [[Ui.usd(bal, true), Ui.GOOD if bal > 0 else (Ui.BAD if bal < 0 else Ui.FG)], ["/міс.", Ui.MUTED, 11]])
	var stb: float = float(X.stab)
	_put(_inf_vals[2], [["%d%%" % roundi(stb * 100.0), Ui.GOOD if stb >= .6 else (Ui.BAD if stb < .3 else Ui.WARN)]])
	_put(_inf_vals[3], [["%s тис." % Ui._f(float(X.army), 0)], ["сила %d" % roundi(InfGov.power(sim, c0)), Ui.MUTED, 11]])
	var nw := InfWar.wars_of(sim, c0).size()
	_put(_inf_vals[4], [[str(nw), Ui.BAD if nw > 0 else Ui.FG]])
	var son := InfDip.sanctions_on(sim, c0).size()
	var sby := 0
	for x in G.sanc:
		if int(x.by) == c0:
			sby += 1
	_put(_inf_vals[5], [[str(son), Ui.BAD if son > 0 else Ui.FG], ["ваших %d" % sby, Ui.MUTED, 11]])
	_put(_inf_vals[6], [[str(G.cards.size()), Ui.WARN if G.cards.size() > 0 else Ui.FG]])
	_badge("natCards", G.cards.size())
	_badge("natWar", nw)
	_put(_inf_vals[7], [[Ui.people(InfGov.pop(sim, c0))]])
	var gs := InfGov.goal_state(sim)
	_put(_inf_vals[8], [["%d%%" % roundi(float(gs[0]) * 100.0), Ui.ACCENT]])


func _inf_refresh() -> void:
	var sim := session.sim
	var I := InfWorld.of(sim)
	if InfGov.on(sim) != _inf_nat:
		_nat_switch(InfGov.on(sim))
	if _inf_nat:
		_nat_refresh()
		return
	_inf_name.text = sim.CO.name
	_inf_sub.text = "Міжнародна інфраструктурна корпорація"
	var n := {"ok": 0, "short": 0, "stop": 0, "off": 0}
	for e in I.ents:
		n[e.st] = int(n[e.st]) + 1
	var pop := 0.0
	for ct in I.cities:
		pop += float(ct.pop)
	var out := 0.0
	for c in I.c:
		out += float(I.c[c].get("out_d", 0.0))
	_put(_inf_vals[0], [[Ui.usd(float(sim.CO.cash))]])
	var fin: Dictionary = I.get("fin", {})
	var net: float = float(fin.get("rev_d", 0.0)) - float(fin.get("upk_d", 0.0))
	_put(_inf_vals[1], [[Ui.usd(net, true), Ui.GOOD if net > 0 else (Ui.BAD if net < 0 else Ui.FG)], ["/добу", Ui.MUTED, 11]])
	_put(_inf_vals[2], [["%d/%d" % [InfCtr.taken(I).size(), InfCtr.MAX]], ["%d нових" % InfCtr.offers(I).size(), Ui.MUTED, 11]])
	_badge("infCtr", InfCtr.taken(I).size())
	_put(_inf_vals[3], [[Ui.grp(int(n.ok)), Ui.GOOD]])
	_put(_inf_vals[4], [[Ui.grp(int(n.short)), Ui.WARN if int(n.short) > 0 else Ui.FG]])
	_put(_inf_vals[5], [[Ui.grp(int(n.stop)), Ui.BAD if int(n.stop) > 0 else Ui.FG]])
	_put(_inf_vals[6], [[Ui.grp(int(n.off)), Color(InfData.STATE.off[1])]])
	_put(_inf_vals[7], [[Ui.people(pop)]])
	_put(_inf_vals[8], [["$%s млн" % Ui._f(out / 1e6, 0)], ["/добу", Ui.MUTED, 11]])


## «Інфраструктура»: the three resources whose world price is furthest from the usual, all in the tooltip
## a layer picked: a network (on the political map) or the map's own
func _inf_layer(v: String) -> void:
	if v.begins_with("net:"):
		MapVis.set_inf_net(v.substr(4))
		_inf_mode("net")
		return
	MapVis.set_inf_net("")
	_inf_base = v
	_inf_mode(v)


var _inf_map := "pol"   # the map's mode as last set from here


func _inf_mode(m: String) -> void:
	if m != _inf_map:
		_inf_map = m
		mode_changed.emit(m)


## the picker shows the network switched on elsewhere (laying one)
func _inf_layer_sync() -> void:
	var want := ("net:" + MapVis.inf_net) if MapVis.inf_net != "" else _inf_base
	if _inf_dd.value != want:
		_inf_dd.value = want
		_inf_dd._show_value()
		_inf_mode("net" if MapVis.inf_net != "" else _inf_base)


func _inf_prices_refresh() -> void:
	var I := InfWorld.of(session.sim)
	var key := "%d" % (int(I.get("ver", 0)) / 30)
	if key == _price_key:
		return
	_price_key = key
	for c in _prices.get_children():
		c.queue_free()
	var ch := {}
	for r in InfData.RES:
		if float(InfData.RES[r][3]) > 0 and not InfSim.is_flow(r):
			ch[r] = float(I.price[r]) / float(InfData.RES[r][3]) - 1.0
	var rs: Array = ch.keys()
	rs.sort_custom(func(a, b): return absf(ch[a]) > absf(ch[b]))
	var lines := []
	for r in rs.slice(0, 14):
		lines.append("%s  %s%d%%  $%s" % [InfData.rn(r), "+" if ch[r] >= 0 else "−", int(round(absf(ch[r]) * 100)), InfData.num(float(I.price[r]))])
	for r in rs.slice(0, 3):
		var c: float = ch[r]
		var col := Ui.BAD if c > .005 else (Ui.GOOD if c < -.005 else Ui.FG2)
		_prices.add_child(Ui.hbox(5, [Ui.icon(InfData.CLS[InfData.RES[r][1]][2], 14, Ui.FG2), Ui.label(InfData.rn(r), 13, Ui.FG),
			Ui.num("%s%d%%" % ["▲" if c > .005 else ("▼" if c < -.005 else "±"), int(round(absf(c) * 100))], 14, col)]))
	_price_cell.tooltip_text = "Світові ціни щодо звичайних\n%s" % "\n".join(lines)


func _pol_refresh() -> void:
	var sim := session.sim
	var me: int = int(sim.CO.pol.me)
	var st: Dictionary = sim.states[me]
	var key := "%d|%s|%s" % [me, st.name, hash(st.flag)]
	if key != _pol_key:
		_pol_key = key
		for c in _pol_flag.get_children():
			c.queue_free()
		var f := Flags.rect(st, 46, 30)
		_pol_flag.add_child(f)
		_pol_name.text = st.full
		_pol_sub.text = "Ваш народ"
	# the people and the stores of the settlements (and what a day adds to them), the points, the era
	var P := PolProd.of(sim)
	var T := PolTech.st(sim)
	var era: int = int(T.get("era", 1))
	var fl: Dictionary = P.get("flow", {})
	var pop := PolProd.population(sim)
	var goal: int = PolTech.ERA_GOAL[era - 1]
	_put(_pol_vals[0], [[Ui.grp(roundi(pop))], ["/ %s" % Ui.grp(goal), Ui.MUTED, 11]])
	for i in 3:
		var r: String = ["food", "wood", "stone"][i]
		var f: float = float(fl.get(r, 0.0)) * 30.0
		_put(_pol_vals[1 + i], [[Ui.grp(roundi(float(P.get("stock", {}).get(r, 0.0))))], ["%s%s/міс" % ["+" if f >= 0 else "−", Ui.grp(roundi(absf(f)))], Ui.GOOD if f > 0 else (Ui.BAD if f < 0 else Ui.MUTED), 11]])
	_put(_pol_vals[4], [[Ui.grp(roundi(float(T.get("pts", 0.0))))], ["+%s/міс" % Ui.grp(roundi(PolTech.points(sim, me))), Ui.MUTED, 11]])
	_put(_pol_vals[5], [[PolTech.ERA_R[era - 1]], [PolTech.ERA_N[era - 1], Ui.MUTED, 11]])


## the right border of a cell (border-right: 1px solid var(--line))
func _cell_box(right: bool, pad: Vector4 = Vector4(12, 8, 12, 8)) -> StyleBoxFlat:
	var s := Ui.box(Color.TRANSPARENT, Color.TRANSPARENT, 0, pad)
	if right:
		s.border_color = Ui.LINE
		s.border_width_right = 1
	return s


## grBadge: a shield in the colour of the grade; a dot, chevrons, or a star with chevrons
static func paint_grade(c: CanvasItem, g: int, sz: float, at: Vector2 = Vector2.ZERO) -> void:
	var col := Color(GameData.GRADES[g].col)
	var k := sz / 32.0
	var P := func(x: float, y: float) -> Vector2: return at + Vector2(x, y) * k
	# M16 2.5 27 6.5v8.6c0 7-4.7 12.2-11 14.4C9.7 27.3 5 22.1 5 15.1V6.5z
	var sh := PackedVector2Array([P.call(16, 2.5), P.call(27, 6.5), P.call(27, 15.1)])
	for i in range(1, 9):
		var t := i / 8.0
		sh.append(P.call(27 - 11 * t, 15.1 + 14.4 * sin(t * PI / 2)))
	for i in range(1, 9):
		var t := i / 8.0
		sh.append(P.call(16 - 11 * t, 29.5 - 14.4 * (1 - cos(t * PI / 2))))
	sh.append(P.call(5, 6.5))
	c.draw_colored_polygon(sh, Color(col, 0x22 / 255.0))
	sh.append(sh[0])
	c.draw_polyline(sh, col, 1.8 * k, true)
	var chev := func(y: float) -> void:
		c.draw_polyline(PackedVector2Array([P.call(10, y), P.call(16, y - 3.4), P.call(22, y)]), col, 2.2 * k, true)
	if g == 0:
		c.draw_circle(P.call(16, 15.5), 2.6 * k, col, true, -1.0, true)
	elif g < 4:
		for i in g:
			chev.call(20 - i * 4.4)
	else:
		var st := PackedVector2Array()
		for i in 10:
			var a := -PI / 2 + i * PI / 5
			var r := 4.4 if i % 2 == 0 else 1.9
			st.append(P.call(16 + cos(a) * r, 10.9 + sin(a) * r))
		c.draw_colored_polygon(st, col)
		for i in g - 4:
			chev.call(21.5 - i * 3.6)


## grTip: the grade in its colour, the experience to the next one with a bar, the ladder of grades with their
## badges (what the next one opens under it) and how experience is earned
func _grade_tip_ui() -> Control:
	if session == null or session.sim == null:
		return null
	var sim := session.sim
	var g := sim.co_grade()
	var x := int(floor(sim.CO.get("xp", 0)))
	var G0: Dictionary = GameData.GRADES[g]
	var gc := Color(G0.col)
	var nx: Variant = GameData.GRADES[g + 1] if g + 1 < GameData.GRADES.size() else null
	var v := Ui.vbox(4)
	v.custom_minimum_size.x = 330
	v.add_child(Ui.label("Грейд: " + G0.n, 13, gc, Ui.font("body", 600)))
	v.add_child(Ui.label("Досвід %s%s" % [Ui.grp(x), (" · до «%s» ще %s" % [nx.n, Ui.grp(nx.xp - x)]) if nx != null else " · найвищий грейд"], 12, Ui.FG2))
	var pct := 1.0 if nx == null else clampf(float(x - G0.xp) / maxf(1, nx.xp - G0.xp), 0, 1)
	var bar := ColorRect.new()
	bar.color = Color(1, 1, 1, .08)
	bar.custom_minimum_size = Vector2(0, 6)
	var fill := ColorRect.new()
	fill.color = gc
	fill.anchor_bottom = 1
	fill.anchor_right = pct
	bar.add_child(fill)
	v.add_child(Ui.margin(bar, 0, 2, 0, 4))
	for i in GameData.GRADES.size():
		var q: Dictionary = GameData.GRADES[i]
		var badge := Control.new()
		badge.custom_minimum_size = Vector2(16, 16)
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var gi: int = i
		badge.draw.connect(func(): paint_grade(badge, gi, 16))
		var nm := Ui.label(q.n, 13, Color(q.col) if i == g else Ui.FG, Ui.font("body", 600))
		var xp := Ui.label(Ui.grp(q.xp), 12, Ui.FG2)
		var row := Ui.hbox(8, [badge, nm, Ui.spacer(), xp])
		row.modulate.a = 1.0 if i <= g else .55
		v.add_child(row)
		if i == g + 1:
			var u := Ui.label(" · ".join(q.u), 11, Ui.FG2)
			u.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(Ui.margin(u, 24, 0, 0, 2))
	var f := Ui.label("Досвід дають успішні доставки: за маршрут, прокладений вручну, — повний, за маршрут диспетчера-логіста — 8%.", 11, Ui.FG2)
	f.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(Ui.margin(f, 0, 4, 0, 0))
	return v


## coLogo: the company colour, a darker wedge, a sign and the initials
func _draw_logo() -> void:
	paint_logo(_logo, session.sim if session != null else null)


## the company's colours to choose from (CO.col) and the signs of its logo (CO.logo)
const LOGO_COLS := ["#ffb347", "#ffd84a", "#5fd08a", "#4fd1c5", "#5cc8f2", "#7d8cff", "#c08bff", "#ff6b6b", "#e8edf2"]
const LOGO_N := ["Стрілка", "Шеврони", "Глобус", "Мережа", "Швидкість", "Монограма", "Крило"]


## the first letters of the first two words of a name
static func initials(nm: String) -> String:
	var ini := ""
	for part in nm.split(" ", false):
		ini += part.left(1)
	return ini.left(2).to_upper()


## the logo on a control: the company's own, or (style, colour, name given) one to choose from
static func paint_logo(c: Control, sim: Variant, style: int = -1, colh: String = "", nm: String = "") -> void:
	var w := c.size.x
	var h := c.size.y
	var col := Color(colh) if colh != "" else (Color(sim.CO.get("col", "#ffb347")) if sim != null else Ui.WARM)
	var st: int = style if style >= 0 else (int(sim.CO.get("logo", 0)) if sim != null else 0)
	var k := Vector2(w / 96.0, h / 64.0)
	var ink := Color("#0b1520")
	var shade := Color(0, 0, 0, .18)
	var ini := initials(nm if nm != "" else String(sim.CO.name)) if sim != null or nm != "" else ""
	var f := Ui.font("body", 700)
	var P := func(pts: Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for q in pts:
			out.append(q * k)
		return out
	# the initials: at a point (left) or centred on x (cx); y is the baseline
	var text := func(x: float, y: float, sz: float, centre: bool = false) -> void:
		if ini == "":
			return
		var fs := maxi(1, int(sz * k.y))
		var px := x * k.x
		if centre:
			px -= f.get_string_size(ini, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x / 2
		c.draw_string(f, Vector2(px, y * k.y), ini, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	c.draw_rect(Rect2(0, 0, w, h), col)
	match st:
		1:   # two chevrons, forward
			c.draw_colored_polygon(P.call([Vector2(0, 64), Vector2(0, 40), Vector2(96, 40), Vector2(96, 64)]), shade)
			c.draw_polyline(P.call([Vector2(14, 14), Vector2(30, 32), Vector2(14, 50)]), ink, 6 * k.x, true)
			c.draw_polyline(P.call([Vector2(32, 14), Vector2(48, 32), Vector2(32, 50)]), ink, 6 * k.x, true)
			text.call(56, 39, 18)
		2:   # a globe: a ring, the equator and a meridian
			c.draw_colored_polygon(P.call([Vector2(48, 0), Vector2(96, 0), Vector2(96, 64), Vector2(70, 64)]), shade)
			var ring := []
			var mer := []
			for i in 33:
				var a := TAU * i / 32.0
				ring.append(Vector2(30 + 18 * cos(a), 32 + 18 * sin(a)))
				mer.append(Vector2(30 + 7 * cos(a), 32 + 18 * sin(a)))
			c.draw_polyline(P.call(ring), ink, 4 * k.x, true)
			c.draw_polyline(P.call(mer), ink, 3 * k.x, true)
			c.draw_line(Vector2(12, 32) * k, Vector2(48, 32) * k, ink, 3 * k.x, true)
			text.call(56, 39, 18)
		3:   # a network: three hubs and the lines between them
			c.draw_colored_polygon(P.call([Vector2(0, 64), Vector2(96, 22), Vector2(96, 64)]), shade)
			var n := [Vector2(16, 46), Vector2(32, 16), Vector2(50, 40)]
			c.draw_polyline(P.call([n[0], n[1], n[2], n[0]]), ink, 3 * k.x, true)
			for q in n:
				c.draw_circle(q * k, 6 * k.x, ink, true, -1.0, true)
				c.draw_circle(q * k, 2.6 * k.x, col, true, -1.0, true)
			text.call(60, 56, 15)
		4:   # speed lines and the initials large
			c.draw_colored_polygon(P.call([Vector2(0, 64), Vector2(96, 30), Vector2(96, 64)]), shade)
			for y in [[20, 8], [32, 14], [44, 8]]:
				c.draw_line(Vector2(y[1], y[0]) * k, Vector2(y[1] + 22, y[0]) * k, ink, 5 * k.x, true)
			text.call(66, 44, 26, true)
		5:   # a monogram: the initials in the middle over a bar
			c.draw_colored_polygon(P.call([Vector2(0, 0), Vector2(30, 0), Vector2(0, 30)]), shade)
			c.draw_colored_polygon(P.call([Vector2(96, 64), Vector2(66, 64), Vector2(96, 34)]), shade)
			text.call(48, 42, 28, true)
			c.draw_rect(Rect2(Vector2(28, 48) * k, Vector2(40, 4) * k), ink)
			if ini == "":
				c.draw_rect(Rect2(Vector2(28, 20) * k, Vector2(40, 20) * k), ink)
		6:   # a wing
			c.draw_colored_polygon(P.call([Vector2(0, 64), Vector2(96, 14), Vector2(96, 64)]), shade)
			c.draw_colored_polygon(P.call([Vector2(8, 40), Vector2(36, 12), Vector2(52, 12), Vector2(24, 40)]), ink)
			c.draw_colored_polygon(P.call([Vector2(22, 52), Vector2(40, 34), Vector2(52, 34), Vector2(34, 52)]), ink)
			text.call(58, 56, 15)
		_:   # an arrow (the first logo)
			c.draw_colored_polygon(P.call([Vector2(0, 64), Vector2(96, 14), Vector2(96, 64)]), shade)
			c.draw_polyline(P.call([Vector2(18, 44), Vector2(46, 20), Vector2(46, 32), Vector2(78, 32)]), ink, 5 * k.x, true)
			text.call(58, 56, 15)
	c.draw_rect(Rect2(0, 0, w, h), Ui.LINE_HI, false, 1)


# ---------- the rail of windows ----------
## body.lplan: the rail of windows steps aside while the route planner is open
func set_planning(on: bool) -> void:
	_rail.visible = not on


func _build_rail() -> void:
	var g := Ui.glass()
	g.position = Vector2(14, 84)
	_rail = g
	var v := Ui.vbox(0)
	g.add_child(Ui.margin(v, 4))
	add_child(g)
	for r in RAIL:
		if r[0] == "|":
			var sep := ColorRect.new()
			sep.color = Ui.LINE
			sep.custom_minimum_size = Vector2(32, 1)
			v.add_child(Ui.margin(sep, 6, 4))
			continue
		var b := Button.new()
		b.custom_minimum_size = Vector2(44, 40)
		b.icon = Icons.tex(r[1], Ui.FG2, 20)
		b.add_theme_constant_override("icon_max_width", 20)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "%s\n%s" % [r[2], r[3]]
		b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		b.add_theme_stylebox_override("hover", Ui.box(Ui.ACCENT_SOFT))
		b.add_theme_stylebox_override("pressed", Ui.box(Ui.ACCENT_SOFT))
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var id: String = r[0]
		b.set_meta("silent", true)   # a click when a window opens, none when it closes
		b.pressed.connect(func():
			if open_window != id:
				Sfx.play("click", -4.0)
			window_requested.emit(id)
			_rail_state())
		v.add_child(b)
		_rail_btns[id] = [b, r[1], r[4] if r.size() > 4 else ""]   # the last: shown only in that mode ("alt", "pol")
		b.visible = r.size() <= 4
		# a red badge (the orders on the board, the trips under way)
		var bd := Label.new()
		bd.add_theme_font_override("font", Ui.font("mono", 600))
		bd.add_theme_font_size_override("font_size", 10)
		bd.add_theme_color_override("font_color", Color.WHITE)
		bd.add_theme_stylebox_override("normal", Ui.box(Ui.BAD, Color.TRANSPARENT, 0, Vector4(4, 0, 4, 0)))
		bd.position = Vector2(26, 5)
		bd.visible = false
		b.add_child(bd)
		_badges[id] = bd


# ---------- the bottom bar ----------
func _build_bar() -> void:
	var g := Ui.glass()
	g.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	g.offset_left = 14
	g.offset_right = -14
	g.offset_top = -74
	g.offset_bottom = -14
	add_child(g)
	var row := Ui.hbox(0)
	g.add_child(row)
	var sp := Ui.hbox(2)
	var spc := PanelContainer.new()
	spc.add_theme_stylebox_override("panel", _cell_box(true, Vector4(10, 0, 10, 0)))
	spc.add_child(sp)
	row.add_child(spc)
	for i in SPEED.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(34, 34)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = SPEED[i][1]
		b.add_theme_stylebox_override("normal", Ui.box(Color.TRANSPARENT, Color.TRANSPARENT))
		b.add_theme_stylebox_override("hover", Ui.box(Color.TRANSPARENT, Ui.LINE_HI))
		b.add_theme_stylebox_override("pressed", Ui.box(Ui.ACCENT_SOFT))
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", 18)
		b.pressed.connect(func():
			if session != null:
				session.set_speed(i)
				_speed_state())
		sp.add_child(b)
		_speed_btns.append(b)
	# the map layer (#modeCell, CO_MODES)
	var mc := PanelContainer.new()
	mc.add_theme_stylebox_override("panel", _cell_box(true, Vector4(16, 7, 16, 7)))
	mc.tooltip_text = "Шар мапи\nМережа компанії — ваші хаби, техніка й рейси, перекриті дороги й кордони. Логістичні шляхи — дороги, залізниці, порти, аеропорти й пункти пропуску. Ризики перевезень — наскільки небезпечно возити вантажі в кожній країні. Політична — держави та їхні кордони. Світовий попит — де найбільше замовлень на доставку."
	mode_dd = Dropdown.make([["pol", "Політична", "mapIc"], ["grid", "Логістичні шляхи", "road"],
			["risk", "Ризики перевезень", "alert"], ["co", "Мережа компанії", "truck"], ["dem", "Світовий попит", "chart"]],
			"pol", func(v): mode_changed.emit(v), 30)
	mc.add_child(Ui.vbox(4, [Ui.lbl("Шар мапи"), mode_dd]))
	row.add_child(mc)
	_mode_cell = mc
	var mp := PanelContainer.new()
	mp.add_theme_stylebox_override("panel", _cell_box(true, Vector4(16, 7, 16, 7)))
	mp.tooltip_text = "Шар мапи\nПолітична — держави та їхні кордони. Природні ресурси — ліси, кам'яні породи й родючі ґрунти. Логістичні шляхи — дороги, залізниці, порти, аеропорти й пункти пропуску."
	mp.add_child(Ui.vbox(4, [Ui.lbl("Шар мапи"), Dropdown.make([["pol", "Політична", "mapIc"], ["res", "Природні ресурси", "tree"], ["grid", "Логістичні шляхи", "road"]], "pol", func(v): mode_changed.emit(v), 30)]))
	mp.visible = false
	row.add_child(mp)
	_mode_cell_pol = mp
	# «Інфраструктура»: one network at a time, each its own layer (laying one switches to it)
	var mi := PanelContainer.new()
	mi.add_theme_stylebox_override("panel", _cell_box(true, Vector4(16, 7, 16, 7)))
	mi.tooltip_text = "Шар мапи\nПолітична — держави, міста й підприємства без мереж. Кожна мережа — окремий шар: світло біжить нею від виробників до споживачів. Коли прокладаєте мережу, її шар вмикається сам."
	var io := [["pol", "Політична", "mapIc"]]
	for k in InfRoads.ORDER:
		io.append(["net:" + k, InfRoads.KINDS[k][1], InfRoads.KINDS[k][4]])
	_inf_dd = Dropdown.make(io, "pol", func(v): _inf_layer(String(v)), 30)
	mi.add_child(Ui.vbox(4, [Ui.lbl("Шар мапи"), _inf_dd]))
	mi.visible = false
	row.add_child(mi)
	_mode_cell_inf = mi
	for c in [["date", "Дата", "1 день = 1 крок симуляції. Рейси рухаються щохвилини, економіка рахується щодня й щомісяця."],
			["trips", "Рейси в дорозі", "Скільки рейсів вашої техніки зараз у дорозі."],
			["fuel", "Пальне, барель", "Світова ціна барелю нафти. Від неї залежить вартість кожного рейсу. Стрибає при нафтових шоках, війнах і санкціях і поступово повертається до норми ≈ $80."],
			["parts", "Запчастини", "Світовий індекс цін на запчастини й електронні компоненти для техніки — автомобілів, потягів, суден і літаків (100% — норма). За ним дорожчають утримання, ремонт, евакуація й модернізація всієї техніки."],
			["rev", "Виручка за місяць", "Виручка з початку місяця і зміна проти того самого дня минулого місяця."]]:
		var cell := PanelContainer.new()
		cell.add_theme_stylebox_override("panel", _cell_box(true, Vector4(16, 9, 16, 9)))
		cell.tooltip_text = "%s\n%s" % [c[1], c[2]]
		var v := Ui.hbox(6, [Ui.num("—", 16)])
		cell.add_child(Ui.vbox(4, [Ui.lbl(c[1]), v]))
		row.add_child(cell)
		_cells[c[0]] = v
		cell.set_meta("co", c[0] != "date")   # the company's numbers: hidden in «Держава»
	# «Держава»: the world prices that moved most this month (a click: «Світовий ринок»)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _cell_box(true, Vector4(16, 9, 16, 9)))
	pc.mouse_filter = Control.MOUSE_FILTER_STOP
	pc.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pc.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		window_requested.emit("polMarket"))
	_prices = Ui.hbox(14)
	_price_lbl = Ui.lbl("Світові ціни за місяць")
	pc.add_child(Ui.vbox(4, [_price_lbl, _prices]))
	pc.visible = false
	row.add_child(pc)
	_price_cell = pc
	# the news ticker
	_ticker_clip = Control.new()
	_ticker_clip.clip_contents = true
	_ticker_clip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ticker_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_ticker_clip)
	_ticker = Ui.hbox(0)
	_ticker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ticker_clip.add_child(_ticker)
	# #gearBtn: the game menu
	var mb := Button.new()
	mb.icon = Icons.tex("menu", Ui.FG2, 18)
	mb.add_theme_constant_override("icon_max_width", 18)
	mb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mb.custom_minimum_size = Vector2(44, 0)
	mb.focus_mode = Control.FOCUS_NONE
	mb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var mb_n := StyleBoxFlat.new()
	mb_n.bg_color = Color.TRANSPARENT
	mb_n.border_color = Ui.LINE
	mb_n.border_width_left = 1
	var mb_h: StyleBoxFlat = mb_n.duplicate()
	mb_h.bg_color = Ui.ACCENT_SOFT
	mb.add_theme_stylebox_override("normal", mb_n)
	mb.add_theme_stylebox_override("hover", mb_h)
	mb.add_theme_stylebox_override("pressed", mb_h)
	mb.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	mb.mouse_entered.connect(func(): mb.icon = Icons.tex("menu", Ui.FG, 18))
	mb.mouse_exited.connect(func(): mb.icon = Icons.tex("menu", Ui.FG2, 18))
	mb.tooltip_text = "Меню (Esc)\nЗбереження, завантаження, налаштування, вихід."
	mb.pressed.connect(func(): menu_requested.emit())
	row.add_child(mb)


# ---------- values (coHUD) ----------
func _put(box: HBoxContainer, parts: Array) -> void:
	# parts: [text, colour, size] …
	while box.get_child_count() < parts.size():
		box.add_child(Ui.num("", 15))
	for i in box.get_child_count():
		var l: Label = box.get_child(i)
		l.visible = i < parts.size()
		if i < parts.size():
			var p: Array = parts[i]
			if l.text != p[0]:
				l.text = p[0]
			# a theme override re-lays out the whole bar: only when it changes
			var col: Color = p[1] if p.size() > 1 else Ui.FG
			var fs: int = p[2] if p.size() > 2 else 15
			if l.get_meta("col", Color.TRANSPARENT) != col:
				l.set_meta("col", col)
				l.add_theme_color_override("font_color", col)
			if l.get_meta("fs", 0) != fs:
				l.set_meta("fs", fs)
				l.add_theme_font_size_override("font_size", fs)
				l.size_flags_vertical = Control.SIZE_SHRINK_END


func _process(delta: float) -> void:
	Perf.begin("hud._process")
	_process_t(delta)
	Perf.end("hud._process")


func _process_t(delta: float) -> void:
	if session == null or session.sim == null or session.sim.CO.is_empty() or not session.sim.CO.has("hubs"):
		return
	_speed_state()
	var tk: bool = not Settings.get_value("no_ticker")
	_ticker.visible = tk
	if tk:
		_ticker_step(delta)
	# the numbers: 8 times a second is enough, and nothing is touched that did not change
	_refresh_t -= delta
	if _refresh_t > 0 and studio.is_empty():   # the studio's counters run every frame
		return
	_refresh_t = .125
	var sim := session.sim
	var CO := sim.CO
	var pol: bool = CO.has("pol")
	var inf: bool = pol and InfWorld.on(sim)
	if pol != _pol_on or inf != _inf_on:
		_inf_on = inf
		_pol_mode(pol)
	if pol:
		if inf:
			_inf_refresh()
			_inf_prices_refresh()
			_inf_layer_sync()
		else:
			_pol_refresh()
			_prices_refresh()
		var frp := session.fraction()
		var hp := int(frp * 24)
		_put(_cells.date, [[Ui.date_str(sim.date), Ui.FG, 16], ["%02d:%02d" % [hp, int((frp * 24 - hp) * 6) * 10], Ui.MUTED, 12]])
		_rail_state()
		return
	var sub := "%s · штаб: %s" % ["Логістика промисловості" if CO.has("ind") else GameData.LIC[int(studio.get("lic", CO.tier))].n, sim.PL[CO.hq].name]   # the licence as the studio shows it
	var lk := "%s|%s" % [CO.get("logo", 0), CO.get("col", "")]
	if _name.text != CO.name or _sub.text != sub or _logo.get_meta("k", "") != lk:
		_name.text = CO.name
		_sub.text = sub
		_logo.set_meta("k", lk)
		_logo.queue_redraw()
	var gk := "%d:%d" % [sim.co_grade(), int(CO.get("xp", 0))]
	if gk != _grade_key:
		_grade_key = gk
		_grade.queue_redraw()

	var lm: Variant = CO.lm
	var pr: float = sim.co_rev(lm) - sim.co_cost(lm) if lm != null else 0.0
	var staff := 0
	for r in CO.staff:
		staff += CO.staff[r]
	staff += CO.founder
	var cash: float = studio.get("cash", CO.cash)
	_put(_kpi_vals[0], [[Ui.usd(cash)], ["▲" if cash >= 0 else "▼", Ui.GOOD if cash >= 0 else Ui.BAD, 11]])
	_put(_kpi_vals[1], [[Ui.usd(pr, true) if lm != null else "—", (Ui.GOOD if pr >= 0 else Ui.BAD) if lm != null else Ui.FG]])
	_put(_kpi_vals[2], [["%.2f ★" % float(studio.get("rating", CO.rating))]])
	_put(_kpi_vals[3], [[Ui.grp(int(studio.get("del", CO.get("cdel", 0))))]])
	_put(_kpi_vals[4], [[str(CO.veh.size())]])
	_put(_kpi_vals[5], [[str(CO.hubs.size())]])
	_put(_kpi_vals[6], [[str(staff)]])
	var la: int = 1 if CO.get("alt", false) else 0   # «Альтернативний баланс»: no third licence
	var lt := int(studio.get("lic", CO.tier))
	var kl: Label = _kpis.get_child(7).get_child(0).get_child(0)
	if CO.has("ind"):   # «Альтернатива»: no licences — the contracts under way instead
		if kl.text != "Контракти":
			kl.text = "Контракти"
		_put(_kpi_vals[7], [[str(NetInd.of(sim).ctr.size())]])
	else:
		if kl.text != "Ліцензія":
			kl.text = "Ліцензія"
		_put(_kpi_vals[7], [["%d/%d" % [lt - (la if lt >= 4 else 0), GameData.LIC.size() - 1 - la]]])
	# the bottom bar
	_speed_state()
	var fr := session.fraction()
	var h := int(fr * 24)
	var mm := int((fr * 24 - h) * 6) * 10
	_put(_cells.date, [[Ui.date_str(sim.date), Ui.FG, 16], ["%02d:%02d" % [h, mm], Ui.MUTED, 12]])
	_put(_cells.trips, [[str(CO.jobs.size() + sim.net_loading().size()), Ui.FG, 16]])
	_put(_cells.fuel, [[Ui.usd(CO.fuel * 80), Ui.BAD if CO.fuel > 1.15 else (Ui.GOOD if CO.fuel < .9 else Ui.FG), 16]])
	var pk: float = CO.get("parts", 1.0)
	var rk := sim.rep_k()
	var parts := [["%d%%" % roundi(pk * 100), Ui.BAD if pk > 1.12 else (Ui.GOOD if pk < .92 else Ui.FG), 16]]
	if absf(rk - pk) > .005:   # the company's own price (its workshops, the upgrades)
		parts.append(["для вас %d%%" % roundi(rk * 100), Ui.MUTED, 11])
	_put(_cells.parts, parts)
	var rv := sim.co_rev(CO.m)
	var dm: int = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][sim.date.m]
	var prev: float = sim.co_rev(lm) * sim.date.d / dm if lm != null else 0.0
	var rparts := [[Ui.usd(rv), Ui.FG, 16]]
	if prev > 0:
		var dlt := (rv / prev - 1) * 100
		rparts.append(["%s%d%%" % ["+" if dlt >= 0 else "", int(JS.round_js(dlt))], Ui.GOOD if dlt >= 0 else Ui.BAD, 11])
	_put(_cells.rev, rparts)
	# rail: the open window, the badges
	_rail_state()
	_badge("coJobs", (NetInd.of(sim).off.filter(func(O): return O.get("again")).size() if CO.has("ind") else (sim.net_board_n() if sim.alt() else CO.board.size())) if CO.tier >= 1 else 0)
	var trips := 0
	for j in CO.jobs:
		if not j.get("ret"):
			trips += 1
	_badge("coTrips", trips + sim.net_loading().size())
	if CO.get("alt"):   # the cargo waiting for a pick-up
		_badge("coCargo", CO.net.cs.filter(func(c): return c.st == "wait" and c.run < 0).size())


## the three goods whose world price moved most since last month, with the change; all of them in the tooltip
func _prices_refresh() -> void:
	var P: Dictionary = session.sim.CO.pol
	if not P.has("ec"):
		return
	var ec: Dictionary = P.ec
	var key := "%d|%d" % [int(P.month), hash(ec.price)]
	if key == _price_key:
		return
	_price_key = key
	for c in _prices.get_children():
		c.queue_free()
	var ch := {}
	for g in PolEcon.ORDER:
		ch[g] = float(ec.price[g]) / maxf(.0001, float(ec.last.get(g, ec.price[g]))) - 1.0
	var gs: Array = PolEcon.ORDER.duplicate()
	gs.sort_custom(func(a, b): return absf(ch[a]) > absf(ch[b]))
	var lines := []
	for g in gs:
		lines.append("%s  %s%d%%  $%s" % [PolEcon.GOODS[g].n, "+" if ch[g] >= 0 else "−", int(round(absf(ch[g]) * 100)), Ui._f(ec.price[g], 2 if ec.price[g] < 10 else 1)])
	for g in gs.slice(0, 3):
		var c: float = ch[g]
		var col := Ui.BAD if c > .005 else (Ui.GOOD if c < -.005 else Ui.FG2)
		var item := Ui.hbox(5, [Ui.icon(PolEcon.GOODS[g].ic, 14, Ui.FG2), Ui.label(PolEcon.GOODS[g].n, 13, Ui.FG),
			Ui.num("%s%d%%" % ["▲" if c > .005 else ("▼" if c < -.005 else "±"), int(round(absf(c) * 100))], 14, col)])
		_prices.add_child(item)
	_price_cell.tooltip_text = "Світові ціни за місяць\n%s" % "\n".join(lines)


## «Держава» on or off: the state's bar instead of the company's, its numbers out of the bottom bar, the
## logistics' windows out of the rail
func _pol_mode(on: bool) -> void:
	_pol_on = on
	_top_co.visible = not on
	_top_pol.visible = on and not _inf_on
	_top_inf.visible = on and _inf_on
	_price_lbl.text = "Світові ціни щодо звичайних" if _inf_on else "Світові ціни за місяць"
	_price_key = ""
	_mode_cell.visible = not on
	_mode_cell_pol.visible = on and not _inf_on
	_mode_cell_inf.visible = on and _inf_on
	_price_cell.visible = on
	for k in _cells:
		var cell: Control = _cells[k].get_parent().get_parent()
		if cell.get_meta("co", false):
			cell.visible = not on
	_pol_key = ""
	_rail_state()


## the ticker: the latest news, scrolling (every frame)
## a running line, a conveyor: the news ride from right to left one after another, always the same gap
## between them; one that has left on the left goes to the back of the line again (only the latest TICKER_N
## stay in it); a fresh news joins at the back too, so the text on the screen never jumps. The line is kept
## longer than the screen (the news repeated when there are few), so nothing pops up in the middle.
func _ticker_step(delta: float) -> void:
	var sim := session.sim
	if not is_same(sim, _ticker_sim):   # another game: an empty line
		_ticker_sim = sim
		_ticker_last = null
		_ticker_x = 0.0
		for c in _ticker.get_children():
			_ticker.remove_child(c)
			c.queue_free()
	if _ticker_last == null or (sim.news.size() and not is_same(sim.news.back(), _ticker_last)):
		var fresh := []
		for i in range(sim.news.size() - 1, -1, -1):
			if is_same(sim.news[i], _ticker_last) or fresh.size() >= TICKER_N:
				break
			fresh.push_front(sim.news[i])
		var first_fill: bool = _ticker_last == null
		if first_fill:
			fresh.reverse()   # the first fill: the newest first, one right after another
		for it in fresh:
			_ticker_push(it, not first_fill)
		if sim.news.size():
			_ticker_last = sim.news.back()
	if _ticker.get_child_count() == 0:
		return
	_ticker_x -= delta * TICKER_SPEED
	var first: Control = _ticker.get_child(0)
	var fw := first.get_combined_minimum_size().x
	if _ticker_x + fw <= 0:
		_ticker_x += fw
		_ticker.remove_child(first)
		var it: Variant = first.get_meta("news", null)
		var keep := false
		if it != null:
			for i in range(sim.news.size() - 1, maxi(-1, sim.news.size() - 1 - TICKER_N), -1):
				if is_same(sim.news[i], it):
					keep = true
					break
		if keep:
			_ticker_back(first)
		else:
			first.queue_free()
	_ticker_fill()
	_ticker.position = Vector2(roundf(14 + _ticker_x), (_ticker_clip.size.y - _ticker.get_combined_minimum_size().y) / 2)


func _ticker_push(it: Array, gap := true) -> void:
	var dot := ColorRect.new()
	dot.custom_minimum_size = Vector2(7, 7)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.color = {"good": Ui.GOOD, "bad": Ui.BAD, "warn": Ui.WARN}.get(it[0], Ui.ACCENT)
	var m := Ui.margin(Ui.hbox(8, [dot, Ui.label(it[2], 13, Ui.FG2)]), 0, 0, 36, 0)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.set_meta("news", it)
	_ticker_back(m, gap)


## to the back of the line
func _ticker_back(c: Control, _gap := true) -> void:
	_ticker.add_child(c)


## the line's own width: the sum of its items (the container's size lags a frame behind)
func _ticker_w() -> float:
	var w := 0.0
	for c in _ticker.get_children():
		if not c.is_queued_for_deletion():
			w += (c as Control).get_combined_minimum_size().x
	return w


## the line kept longer than the screen: with few news they come round again (copies at the back)
func _ticker_fill() -> void:
	var edge := _ticker_clip.size.x
	var n := _ticker.get_child_count()
	var i := 0
	while n > 0 and _ticker_x + _ticker_w() < edge + 40 and i < 30:
		var src: Node = _ticker.get_child(i % n)
		var it: Variant = src.get_meta("news", null)
		if it != null:
			_ticker_push(it, false)
		i += 1


## .rbtn / .rbtn.on: the open window's button on the accent with a dark icon, at once when it changes
## the speed buttons: the chosen one on the accent with a dark icon, at once when it changes (as the rail)
func _speed_state() -> void:
	if session == null:
		return
	for i in _speed_btns.size():
		var on := i == session.speed
		var b: Button = _speed_btns[i]
		if not b.has_meta("on") or b.get_meta("on") != on:
			b.set_meta("on", on)
			b.icon = Icons.tex(SPEED[i][0], Ui.ACCENT_INK if on else Ui.FG2, 18, 1.7, SPEED[i][0] != "pause")
			b.add_theme_stylebox_override("normal", Ui.box(Ui.ACCENT) if on else Ui.box(Color.TRANSPARENT, Color.TRANSPARENT))
			b.add_theme_stylebox_override("hover", Ui.box(Ui.ACCENT) if on else Ui.box(Color.TRANSPARENT, Ui.LINE_HI))
			b.add_theme_stylebox_override("pressed", Ui.box(Ui.ACCENT) if on else Ui.box(Ui.ACCENT_SOFT))


func _rail_state() -> void:
	var alt: bool = session != null and session.sim != null and not session.sim.CO.is_empty() and session.sim.alt()
	var pol: bool = alt and session.sim.CO.has("pol")
	var inf: bool = pol and InfWorld.on(session.sim)
	var nat: bool = inf and InfGov.on(session.sim)
	for id in _rail_btns:
		var on: bool = id == open_window or id == tool_on
		var b: Button = _rail_btns[id][0]
		if _rail_btns[id][2] != "":
			match _rail_btns[id][2]:
				"inf":
					b.visible = inf and not (nat and id in ["infCorp", "infCtr"])   # «Країна»: the state, no corporation
				"nat":
					b.visible = nat
				"pol":
					b.visible = pol and not inf and id in POL_RAIL
				"ind":
					b.visible = alt and not pol and session.sim.CO.has("ind")
				_:
					b.visible = alt and not pol
		elif id.begins_with("co") or id == "news" or id == "ruler":   # the company's windows and tools: not in «Держава»
			b.visible = not pol
		if id == "coNet":   # the alternative balance calls the hubs terminals
			b.tooltip_text = "Термінали\nСклади, черги, модулі й покращення хабів, транзит партнерів, маршрути й лінії." if alt else "Мережа хабів\nВаші хаби та їхні рівні, країни й міста для нових хабів."
		if not b.has_meta("on") or b.get_meta("on") != on:
			b.set_meta("on", on)
			b.icon = Icons.tex(_rail_btns[id][1], Ui.ACCENT_INK if on else Ui.FG2, 20)
			b.add_theme_stylebox_override("normal", Ui.box(Ui.ACCENT) if on else StyleBoxEmpty.new())
			b.add_theme_stylebox_override("hover", Ui.box(Ui.ACCENT) if on else Ui.box(Ui.ACCENT_SOFT))
			b.add_theme_stylebox_override("pressed", Ui.box(Ui.ACCENT) if on else Ui.box(Ui.ACCENT_SOFT))


func _badge(id: String, n: int) -> void:
	var b: Label = _badges[id]
	if b.visible != (n > 0):
		b.visible = n > 0
	if b.text != str(n):
		b.text = str(n)
