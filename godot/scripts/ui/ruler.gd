class_name Ruler
extends Planner
## «Виміряти відстань»: a panel on the left like the route planner's; clicks on the map put points — a town or
## any place on a road (a railway) — and every next point is one more stretch. The panel gives each stretch's
## length along the roads, the whole way, the straight distance, the time on the road and what it costs a
## vehicle chosen (fuel; toll motorways). Time goes on while it is open.

const KM_TIP := "По дорогах — той шлях, яким поїхала б техніка (з обраними дорогами); напряму — по прямій між першою й останньою точкою."

var pts: Array = []        # pid (int) or a road / rail point {v, x, z}
var vt := "ltruck"         # the vehicle the costs are counted for
var av := ""               # the roads: "" | "toll" | "ban" | "toll,ban"
var load := 1.0            # how full it goes (0..1): a loaded vehicle burns more


func open_ruler() -> void:
	pts = []
	LP = {"k": {}, "pts": [], "modes": []}
	on = true
	visible = true
	_panel_build()


func cancel() -> void:
	close("")


func undo() -> void:
	if pts.size():
		pts.pop_back()
		_panel_build()


func _mode() -> String:
	return D.VT[vt].mode


func click(mp: Vector2) -> void:
	var m := _mode()
	var q: Variant = fuel_pt(mp) if m == "road" else null
	if q == null:
		q = city_at(mp, 18)
	if not Sim.lp_is_w(q) and q < 0:
		q = pick_w(mp, m)
		if q == null:
			acted.emit({"tone": "", "t": "Клікніть на місто або дорогу", "d": "Точку можна поставити в місті або в будь-якому місці на залізниці" if m == "rail" else "Точку можна поставити в місті або в будь-якому місці на дорозі"})
			return
	if pts.size():
		var last: Variant = pts.back()
		if (not Sim.lp_is_w(q) and not Sim.lp_is_w(last) and q == last) or (Sim.lp_is_w(q) and Sim.lp_is_w(last) and q.v == last.v):
			return
	pts.append(q)
	_panel_build()


func _seg(a: Variant, b: Variant) -> Variant:
	var av0 := sim.road_av
	sim.road_av = av if _mode() == "road" else ""
	var r: Variant = sim.lp_seg(_mode(), a, b)
	sim.road_av = av0
	return r


func _xz(q: Variant) -> Vector2:
	var p: Dictionary = q if Sim.lp_is_w(q) else sim.PL[q]
	return Vector2(p.x, p.z)


func _panel_build() -> void:
	var vs := get_viewport_rect().size
	_panel.position = Vector2(78, 84)   # to the right of the rail of windows, as the windows stand
	_panel.size.x = minf(380, vs.x - 96)
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	var B := _body
	B.add_child(_row(Ui.hbox(8, [Ui.icon("ruler" if Icons.has("ruler") else "road", 18, Ui.FG), W._b("Виміряти відстань", 15)]), MapUi._xbtn(cancel)))
	B.add_child(Ui.margin(Ui.hint("Клікайте на мапі місто або будь-яке місце на дорозі: кожна наступна точка — ще одна ділянка. Ctrl+Z прибирає останню точку, Esc закриває.", "ruler"), 0, 4, 0, 10))
	# the vehicle
	var opts := []
	for t in D.VT:
		var T: Dictionary = D.VT[t]
		if T.mode == "road" or T.mode == "rail":
			opts.append([t, "%s · до %s т" % [T.n, Ui.loc(T.cap)], T.ic])
	var dd := Dropdown.make(opts, vt, func(x):
		var m0 := _mode()
		vt = x
		if _mode() != m0:   # road points do not lie on a railway: the way starts again
			pts = []
		_panel_build())
	dd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	B.add_child(Ui.hbox(8, [Ui.lbl("Техніка"), dd]))
	var lg := Ui.seg([["0", "Порожня"], ["0.5", "Половина"], ["1", "Повна"]], str(snappedf(load, .5)).trim_suffix(".0"), func(x):
		load = float(x)
		_panel_build())
	B.add_child(Ui.margin(Ui.hbox(8, [Ui.lbl("Завантаження"), lg]), 0, 8, 0, 0))
	if _mode() == "road" and sim.road_rules:
		var sg := Ui.seg([["", "Найкоротші"], ["toll", "Без платних"], ["ban", "Без заборон"], ["toll,ban", "Без обох"]], av, func(x):
			av = x
			_panel_build())
		B.add_child(Ui.margin(sg, 0, 8, 0, 0))
	# the stretches
	B.add_child(Ui.margin(Ui.lbl("Точки"), 0, 12, 0, 6))
	if pts.is_empty():
		B.add_child(W._note("Клікніть першу точку на мапі.", Ui.MUTED))
		_fit()
		return
	var T: Dictionary = D.VT[vt]
	var m := _mode()
	var total := 0.0
	var toll := 0.0
	var gap := false
	var rows := Ui.vbox(4)
	rows.add_child(W._icl("pin", sim.lp_name(pts[0]), Ui.FG, 13))
	for i in range(1, pts.size()):
		var r: Variant = _seg(pts[i - 1], pts[i])
		var t := "%s → %s" % [sim.lp_name(pts[i - 1]), sim.lp_name(pts[i])]
		if r == null:
			gap = true
			rows.add_child(Ui.hbox(8, [W._icl("alert", t, Ui.WARN, 12), Ui.spacer(), Ui.label("немає колії" if m == "rail" else "немає дороги", 12, Ui.WARN)]))
			continue
		total += r.len
		if m == "road":
			toll += sim.road_info(r).toll
		var l := W._icl(T.ic, t, Ui.FG2, 12)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.add_child(Ui.hbox(8, [l, Ui.num(Ui.km(r.len), 12)]))
	B.add_child(rows)
	if pts.size() < 2:
		B.add_child(Ui.margin(W._note("Клікніть другу точку.", Ui.MUTED), 0, 6, 0, 0))
		_fit()
		return
	# the sums
	var fuel: float = sim.fuel_cost(vt, total, load)
	var toll_c: float = sim.toll_cost(vt, toll)
	var days: float = (total - toll * sim.TOLL_FAST) / (T.spd * sim.spd_k())
	var straight: float = _xz(pts[0]).distance_to(_xz(pts.back())) * sim.CO_DU
	var g := W._grid(2, [
		W._stat("По дорогах", Ui.km(total), "напряму %s" % Ui.km(straight), W._tip("Відстань", KM_TIP)),
		W._stat("У дорозі", Ui.days(days), "без завантаження й кордонів"),
		W._stat("Пальне", Ui.usd(fuel), "%s л · %s" % [Ui.grp(roundi(_litres(total))), _load_name()], W._tip("Пальне", "Скільки спалить ця техніка на цю відстань за нинішньою ціною пального (з модернізаціями компанії). Завантажена техніка витрачає більше, ніж порожня.")),
		W._stat("Платні траси", Ui.usd(toll_c) if toll > 0 else "—", ("%s платних" % Ui.km(toll)) if toll > 0 else "без платних ділянок")], 8)
	B.add_child(Ui.margin(g, 0, 12, 0, 0))
	if D.TANK.has(vt):   # how far a full tank goes at this load, and where on the way it can fill up
		var rng: float = sim.tank(vt) / maxf(.001, sim.lpk(vt, load))
		var ns := 0
		for i in range(1, pts.size()):
			var r: Variant = _seg(pts[i - 1], pts[i])
			if r != null:
				var seen := {}
				for j in range(0, r.p.size(), 2):
					var nv := sim.node_at(r.p[j], r.p[j + 1])
					if sim.fst_at.has(nv):
						seen[sim.fst_at[nv]] = true
				ns += seen.size()
		var col := Ui.WARN if total * D.KM > rng else Ui.FG2
		B.add_child(Ui.margin(W._icl("fuel", "Бак %s л: вистачить на %s · заправок на шляху: %d" % [Ui.grp(sim.tank(vt)), Ui.km(rng / D.KM), ns], col, 12), 0, 8, 0, 0))
		if total * D.KM > rng:
			B.add_child(Ui.margin(Ui.hint("На одному баку не доїхати: у маршруті рейсу додайте зупинку на заправці.", "fuel", Ui.WARN), 0, 6, 0, 0))
	if gap:
		B.add_child(Ui.margin(Ui.hint("Між деякими точками немає колії: ці ділянки не враховано." if m == "rail" else "Між деякими точками немає дороги: ці ділянки не враховано.", "alert", Ui.WARN), 0, 6, 0, 0))
	B.add_child(Ui.margin(W._btn("Очистити", "sm", "trash", func():
		pts = []
		_panel_build()), 0, 12, 0, 0))
	_fit()


func _litres(len_: float) -> float:
	var L: Array = D.FUEL_LKM.get(vt, [0.0, 0.0])
	return len_ * D.KM * lerpf(L[0], L[1], load)


func _load_name() -> String:
	return "порожня" if load < .25 else ("наполовину завантажена" if load < .75 else "повністю завантажена")


func _fit() -> void:
	var vs := get_viewport_rect().size
	var w := minf(380, vs.x - 96)
	var h := minf(vs.y - 84 - 86, _body.get_combined_minimum_size().y + 28)
	_scroll.custom_minimum_size = Vector2(w, h)
	_panel.custom_minimum_size = Vector2(w, h)
	_panel.size = Vector2(w, h)
	_panel.reset_size()
	if not _body.minimum_size_changed.is_connected(_fit):
		_body.minimum_size_changed.connect(_fit)


func _draw_route() -> void:
	if not on:
		return
	var n := _draw_node
	var m := _mode()
	var col: Color = LP_C[m]
	for i in range(1, pts.size()):
		var r: Variant = _seg(pts[i - 1], pts[i])
		if r != null:
			var pp := _path(r, m)
			_poly(n, pp, Color(6 / 255.0, 12 / 255.0, 18 / 255.0, .7), 5)
			_poly(n, pp, col, 3)
	# the way to what is under the pointer
	var mp := get_viewport().get_mouse_position()
	if get_viewport().gui_get_hovered_control() == null:
		var t: Variant = city_at(mp, 22)
		if t == -1:
			var key := "%d,%d%s%d" % [mp.x, mp.y, m, pts.size()]
			if _hover_k != key:
				_hover_k = key
				_hover_w = pick_w(mp, m)
			t = _hover_w
		if t != null and Sim.lp_is_w(t):   # the place on the road a click would put the point at
			var hq: Variant = _scr(t.x, 0, t.z)
			if hq != null:
				n.draw_circle(hq, 6.25, col, true, -1.0, true)
				n.draw_circle(hq, 3.75, Color.WHITE, true, -1.0, true)
		if t != null and pts.size():
			var r: Variant = _seg(pts.back(), t)
			if r != null:
				map.vehicles._wdash_on(n, _path(r, m), Color(col, .85), 2.4)
				var f := Ui.font("mono", 700)
				var s := Ui.km(r.len)
				var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
				n.draw_rect(Rect2(mp.x + 14, mp.y + 10, w + 12, 20), Color(6 / 255.0, 12 / 255.0, 18 / 255.0, .88))
				n.draw_string(f, Vector2(mp.x + 20, mp.y + 25), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	var fnt := Ui.font("mono", 700)
	for i in pts.size():
		var p := _xz(pts[i])
		var q: Variant = _scr(p.x, 0, p.y)
		if q == null:
			continue
		n.draw_circle(q, 9, Color("#06121b"), true, -1.0, true)
		n.draw_circle(q, 7.5, col if i else Color(Ui.ACCENT), true, -1.0, true)
		var s := str(i + 1)
		var w := fnt.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		n.draw_string(fnt, Vector2(q.x - w / 2, q.y + 4), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#06121b"))
