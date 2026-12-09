class_name NetRoutes
extends RefCounted
## The player's runs of the network (CO.net.routes): a route laid by hand — the start terminal, the towns and
## hubs one after another, and at every stop what the vehicle does there: loads, unloads, both, or only passes.
## «Призначити рейс» in a terminal's window puts a consignment on such a run with a vehicle (or a partner): the
## run takes it from that terminal and leaves it where the route unloads it — at its consignee, at the terminal
## of its next step, or at the last hub on the way that brings it nearer. What else waits at the stops goes
## along if it fits, as the stops' actions allow.
## A route: {id, m, stops: [pid…], act: ["both" | "load" | "unload" | "pass"…]}

const D = preload("res://scripts/logistics/game_data.gd")
const ACTS := [["both", "Завантаження й вивантаження"], ["load", "Лише завантаження"], ["unload", "Лише вивантаження"], ["pass", "Проїзд"]]
const ACT_S := {"both": "↑↓", "load": "↑", "unload": "↓", "pass": "→"}


static func all(sim: Variant) -> Array:
	if not sim.CO.net.has("routes"):
		sim.CO.net.routes = []
	return sim.CO.net.routes


static func of(sim: Variant, id: int) -> Dictionary:
	for R in all(sim):
		if int(R.id) == id:
			return R
	return {}


static func name(sim: Variant, R: Dictionary) -> String:
	var ns: Array = R.stops.map(func(p): return String(sim.PL[p].name))
	if ns.size() > 5:
		return "%s → %s → … → %s · %d зупинок" % [ns[0], ns[1], ns.back(), ns.size()]
	return " → ".join(ns)


static func can_load(R: Dictionary, i: int) -> bool:
	return String(R.act[i]) in ["both", "load"]


static func can_unload(R: Dictionary, i: int) -> bool:
	return String(R.act[i]) in ["both", "unload"]


## why a route cannot be saved ("" — it can): two stops at least, each reached by its kind of transport
static func check(sim: Variant, R: Dictionary) -> String:
	var st: Array = R.stops
	if st.size() < 2:
		return "Додайте хоча б одну зупинку після старту"
	if R.act.size() != st.size():
		return "Дії зупинок не збігаються з маршрутом"
	for i in st.size():
		if not sim.node_ok(R.m, sim.PL[st[i]]):
			return "%s: сюди не дістатися цим транспортом" % sim.PL[st[i]].name
		if i and st[i] == st[i - 1]:
			return "Одне місто двічі поспіль: %s" % sim.PL[st[i]].name
		if i:
			var r: Variant = sim.net_leg_route(R.m, st[i - 1], st[i], R.get("via", {}).get(i - 1, []))
			if r == null:
				return "Немає шляху %s → %s" % [sim.PL[st[i - 1]].name, sim.PL[st[i]].name]
			if not sim.co_scope(sim.PL[st[i]]):
				return "%s: тут поки не можна працювати" % sim.PL[st[i]].name
			var shut: String = sim.ind_path_why(r.p, st[i - 1], st[i]) if R.m == "road" or R.m == "rail" else ""
			if shut != "":
				return "Шлях %s → %s проходить через %s: там поки не можна працювати" % [sim.PL[st[i - 1]].name, sim.PL[st[i]].name, shut]
	if not range(st.size()).any(func(i): return can_load(R, i)):
		return "Ніде не завантажується"
	if not range(st.size()).any(func(i): return can_unload(R, i)):
		return "Ніде не вивантажується"
	return ""


static func save(sim: Variant, R: Dictionary) -> Dictionary:
	var why := check(sim, R)
	if why != "":
		return SimActions._toast("warn", "Рейс не збережено", why)
	var x := {"m": String(R.m), "stops": R.stops.duplicate(), "act": R.act.duplicate()}
	for k in ["vid", "ctr"]:   # the vehicle laid with it, the contract it was laid for
		if R.has(k):
			x[k] = int(R[k])
	if R.has("via"):   # the roads the player clicked: leg k (stop k → k+1) → its points
		x.via = R.via.duplicate(true)
	var old := of(sim, int(R.get("id", -1)))
	if not old.is_empty():
		old.merge(x, true)
		if NetInd.on(sim):
			NetInd.routed(sim)
		return SimActions._toast("good", "Рейс змінено", name(sim, old))
	x.id = int(sim.CO.net.uid)
	sim.CO.net.uid = int(sim.CO.net.uid) + 1
	all(sim).append(x)
	if NetInd.on(sim):   # a contract waiting for its route may start now
		NetInd.routed(sim)
	return SimActions._toast("good", "Рейс створено", name(sim, x))


static func del(sim: Variant, id: int) -> Dictionary:
	var R := of(sim, id)
	if R.is_empty():
		return {}
	all(sim).erase(R)
	return SimActions._toast("", "Рейс видалено", name(sim, R))


## how the player's runs carry cargo from `a` to `b`: the pieces [{R, i, j}] — a run loads at stop i and unloads
## at stop j, at `b` itself or at a terminal the next piece starts from ([] — no way yet). The fewest pieces
static func chain(sim: Variant, a: int, b: int, rs: Array = []) -> Array:
	if a == b:
		return []
	if rs.is_empty():
		rs = all(sim)
	var prev := {a: null}
	var q := [a]
	while q.size():
		var p: int = q.pop_front()
		for R in rs:
			var st: Array = R.stops
			for i in st.size() - 1:
				if int(st[i]) != p or not can_load(R, i):
					continue
				for j in range(i + 1, st.size()):
					var t: int = st[j]
					if not can_unload(R, j) or prev.has(t) or (t != b and sim.n_kind(t) == ""):
						continue
					prev[t] = {"R": R, "i": i, "j": j, "from": p}
					if t == b:
						var out := []
						var x: int = b
						while prev[x] != null:
							out.push_front(prev[x])
							x = int(prev[x].from)
						return out
					q.append(t)
	return []


## the runs laid for a contract
static func of_ctr(sim: Variant, cid: int) -> Array:
	return all(sim).filter(func(R): return int(R.get("ctr", -1)) == cid)


## the contracts' own vehicles: contract id → {vehicle id: true} (a contract run by a partner, or by none of
## the player's vehicles, is not in it)
static func ctr_keep(sim: Variant) -> Dictionary:
	var out := {}
	for R in all(sim):
		var c := int(R.get("ctr", -1))
		var vid := int(R.get("vid", -1))
		if c >= 0 and vid >= 0 and sim._veh(vid) != null:
			if not out.has(c):
				out[c] = {}
			out[c][vid] = true
	return out


## a contract's shipment goes only with a vehicle of that contract (keep: ctr_keep); other cargo with any
static func ctr_free(c: Dictionary, vid: int, keep: Dictionary) -> bool:
	var ic := int(c.k.get("ictr", -1))
	return ic < 0 or not keep.has(ic) or keep[ic].has(vid)


## the routes that go through a terminal
static func at(sim: Variant, pid: int) -> Array:
	return all(sim).filter(func(R): return R.stops.has(pid))


## where a run of the route from stop i0 leaves a consignment (-1: it does not take it): its consignee first,
## then the terminal of its next step, else the terminal on the way nearest to its consignee that brings it nearer
static func off_of(sim: Variant, R: Dictionary, i0: int, c: Dictionary) -> int:
	var st: Array = R.stops
	for j in range(i0 + 1, st.size()):
		if can_unload(R, j) and int(st[j]) == int(c.k.to):
			return j
	var nx: Variant = sim.net_next(c)
	if nx != null:
		for j in range(i0 + 1, st.size()):
			if can_unload(R, j) and int(st[j]) == int(nx.b) and sim.n_kind(st[j]) != "":
				return j
	var Z: Dictionary = sim.PL[int(c.k.to)]
	var best := -1
	var bd := 1e9
	for j in range(i0 + 1, st.size()):
		if can_unload(R, j) and sim.n_kind(st[j]) != "" and int(st[j]) != int(c.at) and sim._goes(c, st[j], R.m):
			var P: Dictionary = sim.PL[st[j]]
			var d := JS.hypot(P.x - Z.x, P.z - Z.z)
			if d < bd:
				bd = d
				best = j
	return best


## the runs that could take a consignment from where it is: [{R, i0, off}]
static func for_cs(sim: Variant, c: Dictionary) -> Array:
	var out := []
	for R in all(sim):
		for i0 in R.stops.size() - 1:
			if int(R.stops[i0]) == int(c.at) and can_load(R, i0):
				var off := off_of(sim, R, i0, c)
				if off >= 0:
					out.append({"R": R, "i0": i0, "off": off})
					break
	return out


## a run of the route from stop i0 (where the vehicle stands) with a vehicle (vid -1: a partner): the
## consignments it takes — the chosen ones first, then whatever else fits that the stops load and unload.
## The spec SimNet.net_calc / net_go take
static func spec(sim: Variant, R: Dictionary, i0: int, vid: int, must: Array = [], only: int = -1) -> Dictionary:
	var sub := {"m": R.m, "stops": R.stops.slice(i0), "act": R.act.slice(i0)}
	var stops: Array = sub.stops
	var n := stops.size()
	var sp := {"vid": vid, "m": String(R.m), "stops": stops.duplicate(), "picks": {}, "offs": {}, "route": int(R.id)}
	if R.has("via"):
		var via := {}
		for k in R.via:
			if int(k) >= i0:
				via[int(k) - i0] = R.via[k]
		sp.via = via
	var cap := 1e9
	var cv := 1e9
	if vid >= 0:
		var v: Variant = sim._veh(vid)
		if v == null:
			return sp
		cap = float(D.VT[v.t].cap)
		cv = float(D.VT[v.t].get("vol", 1e9))
	var lt := []
	var lv := []
	for i in n - 1:
		lt.append(0.0)
		lv.append(0.0)
	var taken := {}
	var now: float = sim.co_now()
	var keep := ctr_keep(sim)
	for i in n - 1:
		if not can_load(sub, i):
			continue
		var here: int = stops[i]
		var L: Array = sim.CO.net.cs.filter(func(c): return int(c.at) == here and int(c.run) < 0 and not taken.has(c.id) \
			and (only < 0 or int(c.k.get("ictr", -1)) == only) and ctr_free(c, vid, keep) \
			and (c.st == "ready" or c.st == "wait" or (c.st == "proc" and float(c.rdy) - now < 1)))
		L.sort_custom(func(a, b): return (must.has(a.id) and not must.has(b.id)) or (must.has(a.id) == must.has(b.id) and float(a.dl) < float(b.dl)))
		for c in L:
			var off := off_of(sim, sub, i, c)
			if off < 0:
				continue
			var fits := true
			for q in range(i, off):
				if float(lt[q]) + float(c.k.tons) > cap + 1e-6 or float(lv[q]) + sim._kv(c.k) > cv + 1e-6:
					fits = false
					break
			if not fits:
				continue
			for q in range(i, off):
				lt[q] = float(lt[q]) + float(c.k.tons)
				lv[q] = float(lv[q]) + sim._kv(c.k)
			taken[c.id] = true
			if not sp.picks.has(i):
				sp.picks[i] = []
			sp.picks[i].append(c.id)
			sp.offs[c.id] = off
	return sp


## «Відправити рейс»: the run goes now with the chosen consignment on board
static func go(sim: Variant, R: Dictionary, i0: int, vid: int, must: Array) -> Dictionary:
	var sp := spec(sim, R, i0, vid, must)
	for id in must:
		if not sp.offs.has(id):
			return SimActions._toast("warn", "Рейс не відправлено", "Вантаж не вміщається або рейс не вивантажує його ніде по дорозі")
	return sim.net_go(sp)
