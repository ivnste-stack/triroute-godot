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
		cb.add_child(_head(picked))
		_card(cb, picked)
		body.add_child(Windows._blk(cb, Ui.LINE_HI))
	body.add_child(Windows._sect("Держави · %d" % ids.size()))
	body.add_child(Windows._table_rows(rows, [["Держава", 0, false], ["ВВП", 110, true], ["Населення", 90, true], ["Стабільність", 90, true], ["Основний ресурс", 150, false], ["Вплив", 70, true]]))
