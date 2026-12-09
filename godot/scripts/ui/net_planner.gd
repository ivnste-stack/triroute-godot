class_name NetPlanner
extends Planner
## «Створити маршрут» of the alternative balance (SimNet): the panel on the left like the route planner, the
## route on the map. The run starts at a terminal; the player clicks the towns one after another — where to
## deliver, where to pick up — and last the hub (or terminal) everything else goes to. The panel: the kind of
## transport, which vehicle (or a partner), the stops (↑ ↓ ✕, «Додати зупинку», «Попутні»), the consignments
## the run takes (each on or off), the load, the time, the costs and the pay, «Відправити» once, or a line
## that repeats the run every few days. Time stands still while it is open, as in the planner.

const MODE_N := {"road": "Авто", "rail": "Залізниця", "sea": "Корабель", "air": "Авіа"}

var st := {}
var _spec := {}
var _C := {}


## opens at a terminal; args: m (the kind of transport), way (stops already chosen)
func open_net(a: int, args: Dictionary = {}) -> void:
	st = {"a": a, "m": args.get("m", "road"), "vid": -2, "way": args.get("way", []).duplicate(), "every": int(args.get("every", 0)), "fill": 0.0, "back": false,
		"focus": int(args.get("focus", -1)), "foci": [], "av": "", "future": [], "a0": a, "cfg": [], "sel": -1, "res": [], "ctr": int(args.get("ctr", -1))}
	if args.has("vid"):   # a contract's route laid before: its vehicle
		st.cfg = [{"vid": int(args.vid), "av": ""}]
	st.nm = st.m   # the kind of transport for the next click
	st.seq = st.way.duplicate()   # what the player clicked, in order: towns and road (rail) points
	st.mseq = []   # the kind of transport each point was reached by
	_sync()
	if st.focus >= 0:
		st.foci.append(st.focus)
	LP = {"k": {}, "pts": [a], "modes": []}   # what the planner's own parts read
	on = true
	_prev_speed = session.speed
	session.set_speed(0)
	session.lock_speed = "Поки створюєш маршрут, час стоїть: відправ рейс або закрий панель"
	var A: Dictionary = sim.PL[a]
	map.camera.ttx = A.x
	map.camera.ttz = A.z + .3
	map.camera.tdist = clampf(map.camera.tdist, 4, 9)
	visible = true
	_panel_build()


func cancel() -> void:
	close("coNet")


func undo() -> void:
	if st.seq.size():
		st.seq.pop_back()
		if st.mseq.size() > st.seq.size():
			st.mseq.pop_back()
		st.sel = -1
		_sync()
		_panel_build()


# ---------- a route of several legs: the kind of transport changes on the way ----------
## The player clicks the points one after another; the tab of transport says what goes to the next one. A run
## of points of one kind is a leg (авто → авіа → авто: three legs); a leg after the first starts at the town
## where the one before ends — a hub or a terminal, where the cargo waits for it. Every leg has its own vehicle
## (or a partner); «Відправити» sends them all: the later legs' vehicles drive to their start first and wait
## there for the cargo the leg before brings.
## st.seq / st.mseq: the points and the kind each was reached by; st.nm: the kind for the next click;
## st.cfg[k]: {vid, av} of leg k; st.sel: the leg the panel shows (-1: the last).

func _legs() -> Array:
	while st.mseq.size() < st.seq.size():
		st.mseq.append(st.mseq.back() if st.mseq.size() else st.nm)
	if st.mseq.size() > st.seq.size():
		st.mseq.resize(st.seq.size())
	var out := []
	var a: int = st.a0
	var cur: Variant = null
	for i in st.seq.size():
		var m: String = st.mseq[i]
		if cur == null or m != cur.m:
			cur = {"m": m, "a": a, "seq": [], "i0": i}
			out.append(cur)
		cur.seq.append(st.seq[i])
		cur.i1 = i
		if not Sim.lp_is_w(st.seq[i]):
			a = st.seq[i]
	return out


func _cfg(k: int) -> Dictionary:
	while st.cfg.size() <= k:
		st.cfg.append({"vid": -2, "av": ""})
	return st.cfg[k]


## every leg computed in order (a leg that starts where the one before leaves cargo takes it on: it comes
## later); the leg shown (st.sel) is left in st (a, m, vid, av, future, cnt) and in _spec / _C
func _calc_legs() -> void:
	var legs := _legs()
	var full: Array = st.seq.duplicate()
	st.res = []
	var left := []
	var end := -1
	for k in legs.size():
		var L: Dictionary = legs[k]
		var c := _cfg(k)
		st.a = L.a
		st.m = L.m
		st.seq = L.seq
		_sync()
		st.vid = c.vid
		st.av = c.av
		st.future = left.duplicate() if k > 0 and L.a == end else []
		_compute()
		c.vid = st.vid
		var C: Dictionary = _C
		if k < legs.size() - 1 and _spec.get("auto_end", -1) >= 0:   # the cargo can wait for the next leg only in a hub or a terminal
			C = C.duplicate()
			C.ok = false
			C.why = "%s — не хаб і не термінал: пересадка на інший транспорт можлива лише там" % sim.PL[st.way.back()].name
		var lc := {}   # what each stop of the leg loads and unloads (a vehicle driving there first: one stop more at its front)
		var sh: int = _spec.get("pre", 0)
		for row in C.get("rows", []):
			for e in [[row.on - sh, 0], [row.off - sh, 1]]:
				if e[0] >= 0:
					if not lc.has(e[0]):
						lc[e[0]] = [0, 0]
					lc[e[0]][e[1]] += 1
		st.res.append({"spec": _spec, "C": C, "m": L.m, "k": k, "a": L.a, "way": st.way.duplicate(), "future": st.future.duplicate(), "cnt": lc,
			"via": st.via.duplicate(true), "auto_end": _spec.get("auto_end", -1), "i0": L.i0, "i1": L.i1})
		left = []
		end = -1
		if _spec.has("stops") and _spec.stops.size() > 1:
			end = _spec.stops.back()
			for row in C.get("rows", []):
				if not row.dest and row.off == _spec.stops.size() - 1:
					left.append(row.c.id)
	st.seq = full
	_sync()
	_spec = {}
	_C = {}
	st.cnt = {}
	st.a_show = st.a0
	st.hide0 = false
	if legs.is_empty():
		st.sel = -1
		st.a = st.a0
		st.m = st.nm
		st.vid = _cfg(0).vid
		st.av = _cfg(0).av
		st.future = []
		var v: Variant = _veh0()
		if v != null and v.loc != st.a0 and not _loads_at(st.a0):   # as _leg_spec will do: straight from its town
			st.a_show = v.loc
		return
	if st.sel < 0 or st.sel >= legs.size():
		st.sel = legs.size() - 1
	var R: Dictionary = st.res[st.sel]
	st.a = R.a
	st.m = R.m
	st.vid = _cfg(st.sel).vid
	st.av = _cfg(st.sel).av
	st.future = R.future
	_spec = R.spec
	_C = R.C
	st.auto_end = _spec.get("auto_end", -1)
	var sh: int = _spec.get("pre", 0)   # a vehicle driving there first (+1) or standing at the first stop (−1)
	st.a_show = _spec.get("from", R.a) if _spec.get("pre", 0) <= 0 else R.a   # the town the vehicle starts from
	st.hide0 = _spec.get("pre", 0) == -1
	for row in _C.get("rows", []):
		for e in [[row.on - sh, 0], [row.off - sh, 1]]:
			if e[0] < 0:
				continue
			if not st.cnt.has(e[0]):
				st.cnt[e[0]] = [0, 0]
			st.cnt[e[0]][e[1]] += 1


## the vehicle the empty route would send: the one chosen, or the first the panel offers
func _veh0() -> Variant:
	var vid: int = st.vid
	if vid == -2:
		var cs := _cars()
		vid = cs[0][0] if cs.size() else -1
	return sim._veh(vid) if vid >= 0 else null


## some cargo switched on for this route waits in this town
func _loads_at(pid: int) -> bool:
	var sk := _skip_eff()
	return sim.CO.net.cs.any(func(c): return c.at == pid and c.run < 0 and c.st != "move" and c.st != "done" and not sk.has(c.id))


## «✕» on a leg: its points go (the legs after it then start from the town before it)
func _clear_leg(k: int) -> void:
	if k < 0 or k >= st.res.size():
		return
	var R: Dictionary = st.res[k]
	for i in range(R.i1, R.i0 - 1, -1):
		st.seq.remove_at(i)
		if i < st.mseq.size():
			st.mseq.remove_at(i)
	if k < st.cfg.size():
		st.cfg.remove_at(k)
	st.sel = -1
	_sync()
	_panel_build()


## the legs that have a route laid
func _routed() -> Array:
	return st.get("res", []).filter(func(r): return r.spec.has("stops") and r.spec.stops.size() > 1)


## where the next click starts from: the last town clicked (or the start)
func _last_town() -> int:
	for i in range(st.seq.size() - 1, -1, -1):
		if not Sim.lp_is_w(st.seq[i]):
			return st.seq[i]
	return st.a0


## the plan of the leg in st (its spec and its sums)
func _compute() -> void:
	_spec = {}
	_C = {}
	if st.way.is_empty():
		return
	if st.vid == -2:   # the vehicle as the panel would choose it: the first free one, else a partner
		var cs := _cars()
		st.vid = cs[0][0]
	_spec = sim.net_auto_multi(st.a, st.way, st.m, st.vid, false, _skip_eff())
	st.auto_end = _spec.get("auto_end", -1)
	_spec.via = st.via.duplicate(true)   # the roads the player chose; points after the last town lead to the hub added
	if st.auto_end >= 0 and st.tail.size():
		_spec.via[st.way.size()] = st.tail.duplicate()
	_spec.av = st.av
	_spec = _leg_spec(_spec)
	_C = sim.net_calc(_spec)


## who can drive this leg: free vehicles of its kind at its start (a later leg: anywhere they can drive there
## from), and partners
func _cars() -> Array:
	var cars := []
	for v in _leg_cars():   # standing at the start first, then the ones that drive there
		var T: Dictionary = D.VT[v.t]
		var from := (" · під'їде з %s" % sim.PL[v.loc].name) if v.loc != st.a and v.loc != st.get("a_show", st.a) else ""   # not when the route starts where it stands
		cars.append([v.id, "%s #%d · %s т%s%s" % [T.n, v.id, Ui.loc(T.cap), (" · стан %.0f%%" % v.cond) if v.cond < 60 else "", from], T.ic])
	if sim.net_part_ok(st.m):
		cars.append([-1, "Партнер-перевізник", "handshake"])
	elif cars.is_empty():   # no partners yet: nobody to send
		cars.append([-1, "Немає вільної техніки", LP_T.get(st.m, "truck")])
	return cars


## the vehicles that can take a later leg: free ones of this kind standing there, or anywhere they can drive
## there from (they go there empty first)
func _leg_cars() -> Array:
	var out := []
	var lk := NetInd.locked(sim)   # kept for a contract: only for that contract's own route
	for v in sim.CO.veh:
		if v.st != "idle" or v.get("resv") or D.VT[v.t].mode != st.m or int(lk.get(int(v.id), st.get("ctr", -1))) != int(st.get("ctr", -1)):
			continue
		if v.loc == st.a or sim.lp_seg(st.m, v.loc, st.a) != null:
			out.append(v)
	out.sort_custom(func(x, y): return int(x.loc != st.a) < int(y.loc != st.a))
	return out


## the spec of a later leg: the cargo the leg before brings counts at the start; a vehicle standing elsewhere
## drives to the start first (one more stop at its front: every index moves one on)
func _leg_spec(spec: Dictionary) -> Dictionary:
	if not st.future.is_empty():   # the cargo the leg before brings counts at the start
		if not spec.picks.has(0):
			spec.picks[0] = []
		for id in st.future:
			if not spec.picks[0].has(id):
				spec.picks[0].append(id)
		spec.await = {0: st.future.duplicate()}
	var v: Variant = sim._veh(st.vid) if st.vid >= 0 else null
	if v == null or v.loc == st.a or spec.stops.is_empty():
		return spec
	# a vehicle in another town: it drives to the start first only when something is loaded there; otherwise
	# it goes straight to the first stop (pre: how far the stops moved — +1 one more at the front, 0 the start
	# replaced by the vehicle's town, −1 the start dropped: the vehicle stands at the first stop)
	var loads0: bool = not spec.picks.get(0, []).is_empty() or not spec.get("await", {}).get(0, []).is_empty()
	var d := 1
	if loads0:
		spec.stops = [v.loc] + spec.stops
	elif spec.stops.size() > 1 and spec.stops[1] == v.loc:
		spec.stops = spec.stops.slice(1)
		d = -1
	else:
		spec.stops[0] = v.loc
		d = 0
	spec.pre = d
	spec.from = spec.stops[0]
	if d == 0:
		_pick_at_start(spec, v.loc)
		return spec
	var sh := func(o: Dictionary) -> Dictionary:
		var r := {}
		for k in o:
			if int(k) + d >= 0:
				r[int(k) + d] = o[k]
		return r
	spec.picks = sh.call(spec.picks)
	spec.await = sh.call(spec.get("await", {}))
	spec.via = sh.call(spec.get("via", {}))
	var offs := {}
	for id in spec.get("offs", {}):
		offs[id] = int(spec.offs[id]) + d
	spec.offs = offs
	if d == 1:
		_pick_at_start(spec, v.loc)
	return spec


## the vehicle's own town is the first stop: the cargo switched on that waits there goes on at once (the plan
## was made from the hub, where it is not)
func _pick_at_start(spec: Dictionary, pid: int) -> void:
	var sk := _skip_eff()
	var ids: Array = spec.picks.get(0, []).duplicate()
	for c in sim.CO.net.cs:
		if c.at == pid and c.run < 0 and (c.st == "wait" or c.st == "ready") and not sk.has(c.id) and not ids.has(c.id):
			ids.append(c.id)
	if ids.size():
		spec.picks[0] = ids


## the clicks into the route: the towns (the stops), the points on the road before each of them (via, by the
## leg: 0 — from the start to the first stop) and the points after the last town (tail, not driven yet)
func _sync() -> void:
	st.way = []
	st.via = {}
	st.tail = []
	for q in st.seq:
		if Sim.lp_is_w(q):
			st.tail.append(q)
		else:
			if st.tail.size():
				st.via[st.way.size()] = st.tail
			st.tail = []
			st.way.append(q)


## the route, the cargo switched on or off and the orders marked since: all gone; the order the panel was opened
## for stays marked
func clear_route() -> void:
	st.a = st.a0
	st.cfg = []
	st.sel = -1
	st.res = []
	st.mseq = []
	st.seq = []
	_sync()
	st.foci = [st.focus] if st.focus >= 0 and sim._cs(st.focus) != null else []
	_panel_build()


## what the route does not load: everything but the orders marked and the cargo switched on by hand (no cargo
## joins on its own because it happens to wait on the way), and what was switched off
func _skip_eff() -> Dictionary:
	var sk := {}
	for c in sim.CO.net.cs:
		if c.run < 0 and not st.foci.has(c.id) and c.st != "move" and c.st != "done":
			sk[c.id] = true
	return sk


## «Прийняті вантажі»: every order taken that waits in the start's country, local ones (to a town of the same
## country) or international ones (to another), each with its switch: on — it goes on this run (and is marked on
## the map), and a tag for how it ends on the route laid
func _cargo_list(B: VBoxContainer) -> void:
	var A: Dictionary = sim.PL[st.a0]
	var rows := {}
	for row in _C.get("rows", []):
		rows[row.c.id] = row
	var stops: Array = _spec.get("stops", [])
	var loc := []
	var intl := []
	for c in sim.CO.net.cs:
		if c.run >= 0 or not (c.st == "ready" or c.st == "wait" or c.st == "proc") or sim.PL[c.at].cid != A.cid:
			continue
		(loc if sim.PL[c.k.to].cid == A.cid else intl).append(c)
	var cf: String = st.get("cf", "loc")
	B.add_child(_sect("Прийняті вантажі"))
	B.add_child(_seg_eq([["loc", "Локальні · %d" % loc.size()], ["intl", "Міжнародні · %d" % intl.size()]], cf, func(x):
		st.cf = x
		_panel_build()))
	var L: Array = loc if cf == "loc" else intl
	L.sort_custom(func(x, y): return st.foci.has(x.id) and not st.foci.has(y.id) or (st.foci.has(x.id) == st.foci.has(y.id) and x.dl < y.dl))
	if L.is_empty():
		B.add_child(Ui.margin(W._note("Локальних прийнятих вантажів у цій країні зараз немає: візьміть замовлення на біржі." if cf == "loc" else "Міжнародних прийнятих вантажів у цій країні зараз немає: візьміть замовлення на біржі.", Ui.MUTED, 12), 0, 6, 0, 0))
		return
	var lv := Ui.vbox(0)
	for c in L:
		var row: Variant = rows.get(c.id)
		var cid: int = c.id
		var on: bool = st.foci.has(cid) or st.future.has(cid)   # (cargo the leg before brings: on)
		# how it ends on the route: on time, late by…, to a warehouse, no room, the route misses it
		var tag: Control = null
		if row != null:
			if not row.dest:
				tag = Ui.pill("на склад · %s" % sim.PL[stops[row.off]].name, "acc", "building")
			elif row.late <= 0:
				tag = Ui.pill("вчасно", "good", "check")
			else:
				tag = Ui.pill("затримка %s" % Ui.days(row.late), "bad", "alert")
		elif on and stops.size():
			# no room only when the route does take it there; otherwise the route misses where it waits or where it goes
			var i0: int = stops.find(c.at)
			if i0 >= 0 and i0 < stops.size() - 1 and stops.slice(i0 + 1).has(c.k.to):
				tag = Ui.pill("не вміщується", "bad", "alert")
				var vv: Variant = sim._veh(st.vid) if st.vid >= 0 else null
				var VT_: Dictionary = D.VT[vv.t] if vv != null else {}
				var cv: float = sim._kv(c.k)
				if vv != null and (c.k.tons > VT_.cap + 1e-6 or cv > VT_.get("vol", 1e9) + 1e-6):   # too big for this vehicle at all
					tag.tooltip_text = W._tip("Не вміщується", "%s: %s т і %s м³, а %s бере до %s т і %s м³. Потрібна більша техніка." % [sim.cargo_i[c.k.cg].n, Ui.loc(c.k.tons), Ui.loc(cv), VT_.n.to_lower(), Ui.loc(VT_.cap), Ui.loc(VT_.vol)])
				else:
					tag.tooltip_text = W._tip("Не вміщується", "%s т (%s м³) не влазять у машину разом з іншими: оберіть більшу техніку або вимкніть інший вантаж." % [Ui.loc(c.k.tons), Ui.loc(cv)])
			elif i0 < 0 or i0 == stops.size() - 1:
				tag = Ui.pill("поза маршрутом", "warn")
				tag.tooltip_text = W._tip("Поза маршрутом", "Маршрут не проходить через %s, де чекає вантаж: клікніть це місто на мапі." % sim.PL[c.at].name)
			else:
				tag = Ui.pill("поза маршрутом", "warn")
				tag.tooltip_text = W._tip("Поза маршрутом", "Маршрут не веде в %s, куди їде вантаж: клікніть це місто на мапі." % sim.PL[c.k.to].name)
		var nm := Ui.rich("[b]%s → %s[/b] · %s т" % [sim.PL[c.at].name, sim.PL[c.k.to].name, Ui.loc(c.k.tons)], 12)   # from where it is now
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.tooltip_text = "%s · до дедлайну %s" % [sim.cargo_i[c.k.cg].n, Ui.days(maxf(0, c.dl - sim.co_now()))]
		var tg := W._toggle(on, func():
			if st.foci.has(cid):
				st.foci.erase(cid)
			else:
				st.foci.append(cid)
			_panel_build())
		var h := Ui.hbox(8, [tg, nm])
		if tag != null:
			tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(tag)
		lv.add_child(Ui.margin(h, 0, 3, 0, 3))
	B.add_child(Ui.margin(lv, 0, 6, 0, 0))


## a click on the map: a town is the next stop; a point on a road (a railway) between the towns is a point the
## run goes through — the player's own way, not the shortest one
func click(mp: Vector2) -> void:
	var m: String = st.nm   # the kind of transport chosen for the next point
	var q: Variant = city_at(mp, 18)
	if q < 0:
		q = pick_w(mp, m)
		if q == null:
			if m == "sea" or m == "air":
				acted.emit({"tone": "", "t": "Проміжні точки — лише для авто і потяга", "d": "%s іде від міста до міста" % MODE_N[m]})
			return
	var last: Variant = st.seq.back() if st.seq.size() else st.a0
	if (not Sim.lp_is_w(q) and not Sim.lp_is_w(last) and q == last) or (Sim.lp_is_w(q) and Sim.lp_is_w(last) and q.v == last.v):
		return
	var prev_m: String = st.mseq.back() if st.mseq.size() else m
	if st.seq.size() and m != prev_m:   # another kind of transport: a new leg from the last town
		if Sim.lp_is_w(last):
			acted.emit({"tone": "warn", "t": "Пересадка — лише в місті", "d": "Доведіть ділянку (%s) до хабу чи термінала, потім обирайте інший транспорт" % MODE_N[prev_m].to_lower()})
			return
		if not sim.node_ok(m, sim.PL[last]):
			acted.emit({"tone": "warn", "t": "%s: немає %s" % [sim.PL[last].name, {"rail": "станції", "sea": "порту", "air": "аеропорту"}.get(m, "дороги")], "d": "Тут не пересісти на %s" % MODE_N[m].to_lower()})
			return
	if not Sim.lp_is_w(q) and not sim.node_ok(m, sim.PL[q]):
		acted.emit({"tone": "warn", "t": "%s: немає %s" % [MODE_N[m], {"rail": "станції", "sea": "порту", "air": "аеропорту"}.get(m, "дороги")], "d": sim.PL[q].name})
		return
	var seg: Variant = sim.lp_seg(m, last, q)
	if seg == null:
		acted.emit({"tone": "warn", "t": "Маршрут недоступний", "d": "%s не пройде між %s і %s" % [MODE_N[m], sim.lp_name(last), sim.lp_name(q)]})
		return
	if not Sim.lp_is_w(q) and not sim.co_scope(sim.PL[q]):   # the industry: a country with no permit yet
		acted.emit({"tone": "warn", "t": "%s: тут поки не можна працювати" % sim.PL[q].name, "d": "Потрібні ліцензія «%s» і дозвіл на роботу в країні %s" % [D.LIC[NetInd.LIC_INTL].n, sim.states[sim.PL[q].cid].name]})
		return
	var shut: String = sim.ind_path_why(seg.p, -1 if Sim.lp_is_w(last) else last, -1 if Sim.lp_is_w(q) else q) if m == "road" or m == "rail" else ""
	if shut != "":
		acted.emit({"tone": "warn", "t": "Шлях через %s закритий" % shut, "d": "Без ліцензії «%s» і дозволу країни туди не можна, навіть транзитом. Клікніть на дорозі, щоб об'їхати" % D.LIC[NetInd.LIC_INTL].n})
		return
	_legs()   # the kinds lined up with the points before
	st.seq.append(q)
	st.mseq.append(m)
	st.sel = -1   # the panel follows the leg being laid
	st.all = false
	_sync()
	_panel_build()


func _unhandled_key_input(e: InputEvent) -> void:
	if not on or not (e is InputEventKey) or not e.pressed:
		return
	if e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		cancel()
	elif e.keycode == KEY_Z and (e.ctrl_pressed or e.meta_pressed):
		get_viewport().set_input_as_handled()
		undo()


func _sect(t: String) -> Control:
	return Ui.margin(Ui.lbl(t), 0, 12, 0, 6)


func _panel_build() -> void:
	var vs := get_viewport_rect().size
	_panel.position = Vector2(14, 84)
	_panel.size.x = minf(380, vs.x - 32)   # the height follows the content (_size_to_body)
	var keep := _scroll.scroll_vertical
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	var B := _body
	var CO := sim.CO
	_calc_legs()   # the legs first: the head names the town the vehicle starts from
	var A: Dictionary = sim.PL[st.a_show]
	LP.pts = [st.a] + st.seq
	# head
	var CT: Dictionary = NetInd.ctr(sim, int(st.ctr)) if int(st.ctr) >= 0 else {}
	B.add_child(_row(Ui.hbox(8, [Ui.icon("road", 18, Ui.FG), W._b("Маршрут контракту" if CT.size() else "Новий маршрут", 15)]), MapUi._xbtn(cancel)))
	if CT.size():
		B.add_child(Ui.margin(Ui.hint("[b]%s: %s → %s, %s т/міс.[/b] Оберіть машину й клікайте міста по черзі зі старту %s: %s — забрати поставку, %s — доставити, далі куди машина повертається. Клік на дорозі задає, якою дорогою їхати. Ctrl+Z — крок назад." % [
			NetInd.pname(CT.p), sim.PL[CT.from].name, sim.PL[CT.to].name, Ui.grp(CT.tpm), A.name, sim.PL[CT.from].name, sim.PL[CT.to].name], "handshake"), 0, 4, 0, 0))
	else:
		B.add_child(Ui.margin(Ui.hint(("[b]Старт — %s.[/b] Клікайте міста по черзі: де забрати й куди доставити вантаж, останнім — хаб або термінал для решти. Клік на дорозі задає, якою дорогою їхати. Інший транспорт угорі — нова ділянка з останнього міста. Ctrl+Z — крок назад." if sim.net_multi_ok() else \
			"[b]Старт — %s.[/b] Клікайте міста по черзі: де забрати й куди доставити вантаж, останнім — хаб для решти. Клік на дорозі задає, якою дорогою їхати. Ctrl+Z — крок назад.") % A.name, "pin"), 0, 4, 0, 0))
	# the route's legs (computed above): a run of points of one kind of transport each; a later leg starts where
	# the one before ends and takes its cargo on
	A = sim.PL[st.a]
	var routed := _routed()
	if st.future.size():
		B.add_child(Ui.margin(W._icl("box", "З попередньої ділянки прибуде вантажів: %d" % st.future.size(), Ui.FG2, 12), 0, 4, 0, 0))
	# the kind of transport for the next point: a click with another kind starts a new leg there
	B.add_child(_sect("Транспорт наступного відрізку" if st.seq.size() else "Вид транспорту"))
	var ms := ["road", "rail", "sea", "air"]
	var lt: Dictionary = sim.PL[_last_town()]
	if not sim.node_ok(st.nm, lt):
		st.nm = "road"
	var mseg := _seg_eq(ms.map(func(m): return [m, ""]), st.nm, func(x):
		st.nm = x
		if st.seq.is_empty():   # no point yet: the first leg's own kind
			st.cfg = []
		_panel_build())
	var mb: Array = mseg.get_child(0).get_children()
	for q in ms.size():   # each kind as its icon, its name under the pointer
		var b: Button = mb[q]
		b.icon = Icons.tex(W.MODE_IC[ms[q]], Color.WHITE, 16)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.tooltip_text = MODE_N[ms[q]]
		var on: bool = ms[q] == st.nm
		for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
			b.add_theme_color_override(k, Ui.ACCENT_INK if on else Ui.FG2)
		b.add_theme_color_override("icon_disabled_color", Color(Ui.FG2, .35))
	for q in ms.size():   # no station, port or airport where the next point would start from
		if ms[q] != "road" and not sim.net_multi_ok():   # other kinds of transport come with the licence
			mb[q].disabled = true
			mb[q].tooltip_text = "%s — з ліцензії «%s»" % [MODE_N[ms[q]], sim.lic_n(3)]
		elif not sim.node_ok(ms[q], lt):
			mb[q].disabled = true
			mb[q].tooltip_text = "У %s немає %s" % [lt.name, {"rail": "залізничної станції", "sea": "порту", "air": "аеропорту"}.get(ms[q], "дороги")]
	B.add_child(mseg)
	if st.seq.size() and st.nm != st.mseq.back():
		B.add_child(Ui.margin(W._note("Наступний клік почне нову ділянку (%s) з %s." % [MODE_N[st.nm].to_lower(), lt.name], Ui.ACCENT, 12), 0, 4, 0, 0))
	# who drives the leg shown
	var who0 := B.get_child_count()
	B.add_child(_sect("Хто їде" if st.res.size() <= 1 else "Хто їде · ділянка %d (%s)" % [st.sel + 1, MODE_N[st.m].to_lower()]))
	var cars := _cars()
	if st.vid == -2 or not cars.any(func(x): return x[0] == st.vid):
		st.vid = cars[0][0]
	var ksel: int = maxi(0, st.sel)
	var dd := Dropdown.make(cars, st.vid, func(x):
		_cfg(ksel).vid = x
		_panel_build())
	dd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	B.add_child(dd)
	if st.vid < 0 and not sim.net_part_ok(st.m):   # nobody free and no partners yet
		B.add_child(Ui.margin(Ui.hint("[b]Вільної техніки немає.[/b] Дочекайтеся, поки повернеться машина, або купіть ще одну в «Автопарку». Партнери-перевізники — з ліцензії «%s»." % sim.lic_n(2 if st.m == "road" else 3), "truck", Ui.WARN), 0, 6, 0, 0))
	elif st.vid < 0:   # partners know the market: they keep most of the pay for their part of the way
		B.add_child(Ui.margin(Ui.hint("[b]Своєї техніки тут немає.[/b] Партнер бере за бронювання й тонни: один вантаж коштує більше, ніж платить замовник, повна машина чи потяг багатьох — десь половину. Найбільший заробіток — на власній техніці." if cars.size() == 1 else "[b]Партнер.[/b] Бере за бронювання й тонни: один вантаж коштує більше, ніж платить замовник, повна машина чи потяг багатьох — десь половину. Найбільший заробіток — на власній техніці.", "handshake", Ui.WARN), 0, 6, 0, 0))
	st.planned = st.way.size() > 0
	var who1 := B.get_child_count()
	B.add_child(_sect("Маршрут"))
	if st.res.size() > 1:   # every leg in one timeline: start, the legs with their stops, finish
		var tl := []
		for R in st.res:
			tl.append({"m": R.m, "a": R.a, "way": R.way, "via": R.via, "cnt": R.cnt, "cost": R.C.get("c", 0), "ok": R.C.get("ok", false), "auto_end": R.auto_end})
		B.add_child(NetWin.new(_wins()).legs_timeline(tl, -1 if st.get("all", false) else st.sel, func(k):
			if k == st.sel and not st.get("all", false):   # the open leg clicked again: the whole route
				st.all = true
			else:
				st.all = false
				st.sel = k
			_panel_build(), _clear_leg))
		B.add_child(Ui.margin(Ui.hint("Усі ділянки відправляються разом: техніка наступної ділянки заздалегідь їде на її старт і чекає там вантаж попередньої. Клік по ділянці — її техніка й вантажі нижче, ще раз — підсумок усього маршруту.", "layers"), 0, 4, 0, 0))
		for q in range(who1 - who0):   # the leg's own settings under the timeline (none for the whole route)
			if st.get("all", false):
				B.get_child(who0).free()
			else:
				B.move_child(B.get_child(who0), B.get_child_count() - 1)
	else:
		B.add_child(NetWin.new(_wins()).way_editor(st, _panel_build))
	if st.tail.size() and st.get("auto_end", -1) < 0:
		B.add_child(Ui.margin(Ui.hint("Останні точки на дорозі: доведіть маршрут до міста.", "alert", Ui.WARN), 0, 4, 0, 0))
	if CT.size():   # a contract's route: saved, not sent — its vehicle goes with every shipment
		_ctr_end(B, keep, CT)
		return
	if st.way.is_empty():
		B.add_child(Ui.margin(W._note("Клікніть на мапі перше місто маршруту.", Ui.MUTED), 0, 6, 0, 0))
		_cargo_list(B)
		_end(B, keep)
		return
	var C: Dictionary = _C
	_cargo_list(B)
	# the sums
	var whole: bool = st.get("all", false) and st.res.size() > 1
	B.add_child(_sect("Рейс · весь маршрут" if whole else "Рейс"))
	var own: bool = st.vid >= 0
	if whole:   # no leg open: the route as a whole
		var tt := 0.0
		var cc := 0.0
		var rv := 0.0
		var tn := 0.0
		for R in st.res:
			tt += R.C.get("t", 0.0)
			cc += R.C.get("c", 0.0)
			rv += R.C.get("rev", 0.0)
			tn = maxf(tn, R.C.get("tons", 0.0))
		B.add_child(W._grid(2, [W._stat("Вантаж", "%s т" % Ui.loc(tn), "ділянок: %d" % st.res.size()),
			W._stat("Час", Ui.days(tt), "усі ділянки з обробкою на складах"),
			W._stat("Витрати", Ui.usd(cc), "усіх ділянок"),
			W._stat("Оплата", Ui.usd(rv), "за доставлені цим маршрутом", "", "good" if rv > cc else "")], 8))
	else:
		var fs := W._stat("Заповнення", ("%d%%" % int(C.fill * 100)) if own else "%s т" % Ui.loc(C.tons), "%s т" % Ui.loc(C.tons) if own else "партнер бере будь-яку вагу", "", "bad" if C.get("over") else "")
		if own:   # the whole width of the tile a bar, filled from the left, the percent in its middle
			var txt: VBoxContainer = fs.get_child(0)
			var num: Label = txt.get_child(1)
			txt.remove_child(num)
			var bar := FillBar.new()
			bar.f = C.fill
			bar.col = Ui.BAD if C.fill > 1 else Ui.ACCENT
			num.custom_minimum_size = Vector2.ZERO
			num.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			bar.add_child(num)
			txt.add_child(Ui.margin(bar, 0, 4, 0, 4))
			txt.move_child(txt.get_child(txt.get_child_count() - 1), 1)
		var g := W._grid(2, [
			fs,
			W._stat("Час", Ui.days(C.t), "з обробкою на складах"),
			W._stat("Витрати", Ui.usd(C.c), "пальне, екіпаж, збори" if own else "тариф і збори партнера"),
			W._stat("Оплата в рейсі", Ui.usd(C.rev), "за доставлені цим рейсом", "", "good" if C.rev > C.c else "")], 8)
		B.add_child(g)
	if not C.ok and not whole:
		B.add_child(Ui.margin(W._icl("alert", C.why, Ui.WARN, 12), 0, 8, 0, 0))
	if st.res.size() > 1:   # a route of several legs goes once, all its legs together
		var bs0 := Ui.hbox(8)
		bs0.add_child(W._btn("Очистити маршрут", "", "trash", clear_route, true))
		bs0.add_child(Ui.spacer())
		var tot := 0.0
		var bad := ""
		for R in st.res:
			tot += R.C.get("c", 0)
			if not R.spec.has("stops") and bad == "":
				bad = "Ділянка %d (%s): доведіть до міста" % [R.k + 1, MODE_N[R.m].to_lower()]
			elif not R.C.get("ok", false) and bad == "":
				bad = "Ділянка %d (%s): %s" % [R.k + 1, MODE_N[R.m].to_lower(), R.C.why]
		if bad != "":
			B.add_child(Ui.margin(W._icl("alert", bad, Ui.WARN, 12), 0, 8, 0, 0))
		bs0.add_child(W._btn("Відправити", "pri", "send", _go, bad == "", W._tip("Відправити всі ділянки", "Ділянок: %d · витрати всіх ≈ %s" % [st.res.size(), Ui.usd(tot)])))
		B.add_child(Ui.margin(bs0, 0, 14, 0, 0))
		_end(B, keep)
		return
	# how often (lines on a schedule come with the licence of freight)
	B.add_child(_sect("Повторювати"))
	if sim.net_lines_ok():
		B.add_child(_seg_eq([[0, "раз"], [1, "щодня"], [2, "2 дн."], [3, "3 дн."], [5, "5 дн."], [7, "тиждень"]], st.every, func(x):
			st.every = x
			_panel_build()))
	else:
		st.every = 0
		B.add_child(Ui.hint("Рейс за розкладом, що повторюється сам, — з ліцензії «%s». Поки що кожен рейс відправляєте вручну." % D.LIC[2].n, "lock", Ui.MUTED))
	# how full the vehicle must be to leave
	var own_fill: float = C.fill if own else C.tons / 40.0
	B.add_child(_sect("Рушати, коли заповнено від"))
	B.add_child(_seg_eq([[0.0, "одразу"], [.3, "30%"], [.5, "50%"], [.7, "70%"], [.9, "90%"]], st.fill, func(x):
		st.fill = x
		_panel_build()))
	var wait: bool = st.fill > 0 and own_fill + 1e-6 < st.fill
	var now_s := ("%d%%" % int(own_fill * 100)) if own else ("%s т" % Ui.loc(C.tons))
	var ft: String
	if wait:
		ft = "Зараз %s — рейс чекатиме в %s, поки назбирається вантаж (не довше %d дн.; термінові вантажі не чекають)." % [now_s, sim.PL[st.a].name, maxi(st.every, 5)]
	elif st.fill > 0:
		ft = "Зараз %s — достатньо, рейс може рушати." % now_s
	else:
		ft = "Зараз %s." % now_s
	if not own:
		ft += " Для партнера 100% — це 40 т."
	B.add_child(Ui.margin(W._note(ft, Ui.WARN if wait else Ui.MUTED, 12), 0, 6, 0, 0))
	if st.every > 0:
		B.add_child(Ui.margin(Ui.hint("Рейс повторюватиметься сам — щоразу з тим, що на той момент чекає на цих зупинках.", "refresh"), 0, 4, 0, 0))
	# the buttons
	var bs := Ui.hbox(8)
	bs.add_child(W._btn("Очистити маршрут", "", "trash", clear_route, true))
	bs.add_child(Ui.spacer())
	if st.every > 0:
		bs.add_child(W._btn("Створити лінію", "pri", "refresh", _make_line, C.ok or C.rows.is_empty(), W._tip("Лінія за розкладом", "Перший рейс — зараз, якщо вантаж уже є й заповнення досягнуто, далі кожні %d дн." % st.every)))
	elif wait:
		bs.add_child(W._btn("Чекати заповнення", "pri", "clock" if Icons.has("clock") else "refresh", _make_line, C.ok or C.rows.is_empty(), W._tip("Чекати заповнення", "Машина стоїть у хабі й рушить цим маршрутом, щойно заповнення досягне %d%%." % int(st.fill * 100))))
	else:
		bs.add_child(W._btn("Відправити", "pri", "send", _go, C.ok))
	B.add_child(Ui.margin(bs, 0, 14, 0, 0))
	_end(B, keep)


## the contract's route as the player's runs (NetRoutes), one a leg: the stops clicked from the start; the
## sender loads, the consignee unloads, a terminal both, the last stop unloads what is left
func _ctr_routes(CT: Dictionary) -> Array:
	var out := []
	for R in st.get("res", []):
		if R.way.is_empty():
			continue
		var stops: Array = [R.a] + R.way
		var act := ["load"]
		for i in range(1, stops.size()):
			var p: int = stops[i]
			act.append("unload" if i == stops.size() - 1 or p == int(CT.to) else ("load" if p == int(CT.from) else "both"))
		out.append({"id": -1, "m": R.m, "stops": stops, "act": act, "vid": int(_cfg(R.k).vid), "via": R.via.duplicate(true), "ctr": int(CT.id)})
	return out


func _ctr_end(B: VBoxContainer, keep: int, CT: Dictionary) -> void:
	var rs := _ctr_routes(CT)
	var why := ""
	if rs.is_empty():
		why = "Клікніть на мапі міста маршруту: %s, потім %s" % [sim.PL[CT.from].name, sim.PL[CT.to].name]
	for R in rs:
		if why == "":
			why = NetRoutes.check(sim, R)
	if why == "" and NetRoutes.chain(sim, int(CT.from), int(CT.to), rs).is_empty():
		why = "Маршрут має пройти через %s (забрати) і далі через %s (доставити)" % [sim.PL[CT.from].name, sim.PL[CT.to].name]
	if why == "" and rs.any(func(R): return int(R.vid) < 0):
		B.add_child(Ui.margin(W._note("Партнер-перевізник: автоматичне відправлення контракту працює лише з вашою машиною.", Ui.MUTED, 12), 0, 6, 0, 0))
	if why != "":
		B.add_child(Ui.margin(W._icl("alert", why, Ui.WARN, 12), 0, 8, 0, 0))
	else:
		var km := 0.0
		for R in rs:
			for i in range(1, R.stops.size()):
				var r: Variant = sim.net_leg_route(R.m, R.stops[i - 1], R.stops[i], R.via.get(i - 1, []))
				if r != null:
					km += float(r.len)
		B.add_child(Ui.margin(W._icl("check", "Маршрут з'єднує %s і %s · %s" % [sim.PL[CT.from].name, sim.PL[CT.to].name, Ui.km(km)], Ui.GOOD, 12), 0, 8, 0, 0))
	var bs := Ui.hbox(8)
	bs.add_child(W._btn("Очистити маршрут", "", "trash", clear_route, true))
	bs.add_child(Ui.spacer())
	var cid: int = CT.id
	bs.add_child(W._btn("Зберегти маршрут", "pri", "check", func():
		for R in NetRoutes.of_ctr(sim, cid):   # laid again: the old runs of the contract go
			NetRoutes.del(sim, int(R.id))
		for R in rs:
			NetRoutes.save(sim, R)
		NetInd.routed(sim)
		close("coCargo")
		acted.emit({"tone": "good", "t": "Маршрут контракту збережено", "d": "%s → %s · %s" % [sim.PL[CT.from].name, sim.PL[CT.to].name, " · ".join(rs.map(func(R): return NetRoutes.name(sim, R)))]}), why == ""))
	B.add_child(Ui.margin(bs, 0, 14, 0, 0))
	_end(B, keep)


func _end(_B: VBoxContainer, keep: int) -> void:
	_restore(keep)
	_fit()


## the options of a segmented control in equal parts across the panel, the text centred
func _seg_eq(options: Array, sel: Variant, cb: Callable) -> Control:
	var p := Ui.seg(options, sel, cb)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h: HBoxContainer = p.get_child(0)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for b in h.get_children():
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_stretch_ratio = 1.0
		b.custom_minimum_size.x = 1
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	return p


## the panel as tall as its content (to «Відправити»), never more than the screen: set whenever the content's
## height changes — at once, without waiting a frame (no growing for a moment and shrinking back)
func _fit() -> void:
	if not _body.minimum_size_changed.is_connected(_size_to_body):
		_body.minimum_size_changed.connect(_size_to_body)
	_size_to_body()


func _size_to_body() -> void:
	if not on or not is_inside_tree():
		return
	var vs := get_viewport_rect().size
	var w := minf(380, vs.x - 32)
	var h := minf(vs.y - 84 - 86, _body.get_combined_minimum_size().y + 28)
	_scroll.custom_minimum_size = Vector2(w, h)
	_panel.custom_minimum_size = Vector2(w, h)
	_panel.size = Vector2(w, h)
	_panel.reset_size()


class FillBar extends Control:
	var f := 0.0
	var col := Color.WHITE

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(40, 28)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(1, 1, 1, .04))
		var w := (size.x - 4) * clampf(f, 0, 1)
		if w > 0:
			draw_rect(Rect2(2, 2, w, size.y - 4), Color(col, .45))
			draw_rect(Rect2(2 + w - minf(2, w), 2, minf(2, w), size.y - 4), col)
		draw_rect(r.grow(-.5), Ui.LINE_HI, false, 1.0)


func _wins() -> Windows:
	var w := Windows.new(sim)
	return w


func _go() -> void:
	var routed := _routed()
	if routed.size() <= 1:
		var res := sim.net_go(_spec)
		close("")
		acted.emit(res)
		return
	for R in routed:   # in order: the cargo the earlier legs carry is what the later ones wait for
		var r0 := sim.net_go(R.spec)
		if r0.get("tone", "") != "good":
			close("")
			acted.emit(r0)
			return
	close("")
	acted.emit({"tone": "good", "t": "Маршрут відправлено", "d": "Ділянок: %d · техніка наступних ділянок їде на місця перевантаження" % routed.size()})


func _make_line() -> void:
	var L := {"kind": "trunk", "a": st.a, "b": st.way.back(), "way": st.way.duplicate(), "m": st.m, "vid": st.vid, "back": false, "every": st.every, "fill": st.fill, "next": sim.day,
		"via": _spec.get("via", {}).duplicate(true), "av": st.av}
	var res := sim.net_line_add(L)
	var full: bool = (_C.fill if st.vid >= 0 else _C.tons / 40.0) + 1e-6 >= st.fill
	if _C.get("ok", false) and full:   # the first run now
		sim.net_go(_spec, true)
		L.next = sim.day + st.every
		if st.every == 0:   # once: done
			sim.net_line_del(L.id)
	elif st.every == 0:
		res = {"tone": "good", "t": "Рейс чекає заповнення", "d": "%s: рушить, коли заповнення досягне %d%%" % [sim.PL[st.a].name, int(st.fill * 100)]}
	close("")
	acted.emit(res)


## every leg of the route in the colour of its transport (the one shown brighter), the preview to the point
## under the pointer in the colour of the next segment's transport, the stops numbered, waves where the run
## picks cargo up (blue) and where it delivers (yellow)
func _draw_route() -> void:
	if not on:
		return
	var n := _draw_node
	var dark := Color(6 / 255.0, 12 / 255.0, 18 / 255.0, .7)
	for R in st.get("res", []):
		var lm: String = R.m
		var s: Array = R.spec.get("stops", [])
		var a_: float = 1.0 if R.k == st.sel or st.res.size() <= 1 else .7
		for i in range(1, s.size()):
			var r0: Variant = sim.net_leg_route(lm, s[i - 1], s[i], R.spec.get("via", {}).get(i - 1, []), R.spec.get("av", ""))
			if r0 != null:
				var p0 := _path(r0, lm)
				_poly(n, p0, dark, 5)
				_poly(n, p0, Color(LP_C[lm], a_), 3)
	# points after the last town: drawn, not driven yet
	var prev: Variant = _last_town()
	if not st.seq.any(func(q): return not Sim.lp_is_w(q)):   # no town clicked yet: from where the vehicle starts
		prev = st.get("a_show", st.a0)
	var k0: int = st.seq.size() - st.tail.size()
	for i in st.tail.size():
		var q: Variant = st.tail[i]
		var tm: String = st.mseq[k0 + i] if k0 + i < st.mseq.size() else st.nm
		var r: Variant = sim.lp_seg(tm, prev, q)
		if r != null:
			_poly(n, _path(r, tm), Color(LP_C[tm], .7), 3)
		prev = q
	# the preview: from the last point clicked, by the transport of the next segment
	var m: String = st.nm
	var last: Variant = st.seq.back() if st.seq.size() else st.get("a_show", st.a0)
	var mp := get_viewport().get_mouse_position()
	if get_viewport().gui_get_hovered_control() == null:   # the way to what is under the pointer: a town or a road point
		var t: Variant = city_at(mp, 22)
		if t == -1:
			var key := "%d,%d%s%d" % [mp.x, mp.y, m, st.seq.size()]
			if _hover_k != key:
				_hover_k = key
				_hover_w = pick_w(mp, m)
			t = _hover_w
		if t != null and not (not Sim.lp_is_w(t) and not Sim.lp_is_w(last) and t == last) and (Sim.lp_is_w(t) or sim.node_ok(m, sim.PL[t])):
			var r: Variant = sim.lp_seg(m, last, t)
			if r != null:
				map.vehicles._wdash_on(n, _path(r, m), Color(LP_C[m], .85), 2.4)
			if Sim.lp_is_w(t):
				var q: Variant = _scr(t.x, 0, t.z)
				if q != null:
					n.draw_circle(q, 6.25, LP_C[m], true, -1.0, true)
					n.draw_circle(q, 3.75, Color.WHITE, true, -1.0, true)
	for i in st.seq.size():   # the player's road points
		var q: Variant = st.seq[i]
		if Sim.lp_is_w(q):
			var s2: Variant = _scr(q.x, 0, q.z)
			if s2 != null:
				var c2: Color = LP_C[st.mseq[i] if i < st.mseq.size() else m]
				n.draw_circle(s2, 5.25, c2, true, -1.0, true)
				n.draw_circle(s2, 2.75, Color.WHITE, true, -1.0, true)
	if int(st.get("ctr", -1)) >= 0:   # a contract's route: where its shipments wait and where they go
		var CT: Dictionary = NetInd.ctr(sim, int(st.ctr))
		if CT.size():
			_wave(n, sim.PL[int(CT.from)], DEP)
			_wave(n, sim.PL[int(CT.to)], ARR)
	for fid in st.get("foci", []):
		var fc: Variant = sim._cs(fid)
		if fc != null:
			_wave(n, sim.PL[fc.at], DEP)
			_wave(n, sim.PL[fc.k.to], ARR)
	var ons := {}
	var offs := {}
	for R in st.get("res", []):
		for row in R.C.get("rows", []):
			ons[R.spec.stops[row.on]] = true
			offs[R.spec.stops[row.off]] = true
	for pid in ons:
		if pid != st.a0:
			_wave(n, sim.PL[pid], DEP)
	for pid in offs:
		_wave(n, sim.PL[pid], ARR)
	# the stops: the start, then every town clicked (and a hub a leg goes on to), in the colour of the way there
	var pts := [] if st.get("hide0", false) else [[st.get("a_show", st.a0), ""]]   # the vehicle's own town when it starts there
	for i in st.seq.size():
		if not Sim.lp_is_w(st.seq[i]):
			pts.append([st.seq[i], st.mseq[i] if i < st.mseq.size() else m])
	if st.res.size() and st.res.back().spec.get("auto_end", -1) >= 0:
		pts.append([st.res.back().spec.auto_end, st.res.back().m])
	var f := Ui.font("mono", 700)
	for i in pts.size():
		var p: Dictionary = sim.PL[pts[i][0]]
		var q: Variant = _scr(p.x, 0, p.z)
		if q == null:
			continue
		n.draw_circle(q, 9, Color("#06121b"), true, -1.0, true)
		n.draw_circle(q, 7.5, LP_C[pts[i][1]] if i else Color(Ui.ACCENT), true, -1.0, true)
		var s := "★" if i == 0 else str(i)
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		n.draw_string(f, Vector2(q.x - w / 2, q.y + 4), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#06121b"))
