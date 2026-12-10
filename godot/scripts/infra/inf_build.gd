class_name InfBuild
extends RefCounted
## «Країна»: the building of the lines. A run laid is not there at once: it is a project in its state's queue —
## its crews lay it in days by its length, its kind and its class, slower in the winter (the earthworks), and it
## takes its materials (the steel — the pipes, the wire, the rails — and the cement) day by day: from its state's
## own markets first, the rest bought abroad dearer (the player may forbid that: then it waits for its own).
## Half the price is the work, paid when ordered; the other half the materials, paid as they come at the price
## of the day. A state works on CREWS projects at once, the rest wait their turn. Done: the line is the state's
## (InfRoads.edges for the player's, sedges with its owner for a bot's).
## G.bq: the projects in order; G.bqe: kind → ek → the project's id (the sides being built).

## the materials of a kind: resource → its share of the materials' value
const MAT := {
	"road": {"cement": .6, "steel": .4},
	"power": {"steel": .7, "cement": .3},     # the towers and the wire; their footings
	"water": {"steel": .6, "cement": .4},     # the pipes (steel), the pumping stations
	"gas": {"steel": .9, "cement": .1},
	"oil": {"steel": .9, "cement": .1},
	"net": {"cement": .6, "steel": .4},       # the ducts and the masts
	"pass": {"steel": .6, "cement": .4},      # the rails, the stations
	"ent": {"cement": .5, "steel": .4, "machinery": .1}}   # a works, a town's building (InfEnt)
const MAT_SH := .5          # the materials' share of a line's price (at the usual prices)
const SPEED := {"road": 4.0, "power": 6.0, "water": 4.0, "gas": 3.0, "oil": 3.0, "net": 12.0, "pass": 5.0}   # km a day
const DAY0 := 10.0          # the days any project takes at least (the survey, the site)
const CLS_T := .3           # each class up: this much longer
const MAX_D := 360.0
## how much the winter slows a kind (at its depth): the earthworks most
const WINTER := {"ent": .35, "road": .5, "water": .4, "pass": .4, "gas": .3, "oil": .3, "power": .2, "net": .1}
const CREWS := 3            # the player's projects at once
const CREWS_BOT := 3
const DOM_SH := .3          # a day: the share of its markets' stock of a material a state's sites may take
const IMP_K := 1.3          # bought abroad: this many times the price (the freight, the margins)
const RAISE_K := 3.0        # a line raised a class: so many times faster than one laid anew
const REFUND := .8          # a project called off: this share of the unspent work paid back


static func on(sim: Variant) -> bool:
	return InfGov.on(sim)


static func _G(sim: Variant) -> Dictionary:
	var G := InfGov.of(sim)
	if not G.has("bq"):
		G.bq = []
		G.bqe = {}
		G.bimp = true
	return G


## is a side being built (a project's)
static func pending(I: Dictionary, kind: String, ek: String) -> bool:
	return I.has("gov") and I.gov.has("bqe") and I.gov.bqe.has(kind) and I.gov.bqe[kind].has(ek)


static func pending_ab(I: Dictionary, a: Vector2i, b: Vector2i, kind: String) -> bool:
	return pending(I, kind, PolProd._ek(a, b))


## the materials of a kind by name: «сталь, цемент»
static func mat_names(kind: String) -> String:
	var a := []
	for r in MAT.get(kind, {}):
		a.append(String(InfData.RES[r][0]).to_lower())
	return ", ".join(a)


## the days a project of so many km takes (in a good season); a line raised a class (along it, on its ground)
## RAISE_K times faster
static func days_of(kind: String, km: float, cls: int, raise_: bool = false) -> float:
	if raise_:
		return minf(MAX_D, DAY0 * .5 + km / float(SPEED.get(kind, 4.0)) / RAISE_K)
	return minf(MAX_D, (DAY0 + km / float(SPEED.get(kind, 4.0))) * (1.0 + CLS_T * cls))


## the materials a project of this price needs: resource → units
static func need_of(kind: String, cost: float) -> Dictionary:
	var out := {}
	var M: Dictionary = MAT.get(kind, {})
	for r in M:
		out[r] = cost * MAT_SH * float(M[r]) / maxf(1.0, float(InfData.RES[r][3]))
	return out


## how fast the season lets a kind be built (1 in summer … 1 − WINTER at the depth of winter)
static func season_k(sim: Variant, kind: String) -> float:
	return 1.0 - float(WINTER.get(kind, .3)) * maxf(0.0, -InfSim.season(sim))


## a project ordered for a state: [the nodes of the run, the kind, the class]; the sides there are already (or
## being built) skipped, those of a lower class (the state's own) raised. The work is paid now. An untouched
## project of the player's of the same kind and class ordered the same day takes the new sides in (a run drawn
## click by click is one project). The result: {"id", "new": [ek], "up": [[ek, its class, its price]], "work", "km"}
static func order(sim: Variant, c: int, nodes: Array, kind: String, cls: int) -> Dictionary:
	var pairs := []
	for i in range(1, nodes.size()):
		pairs.append([nodes[i - 1], nodes[i]])
	return order_pairs(sim, c, pairs, kind, cls)


## … of the sides of a line (its class raised)
static func order_eks(sim: Variant, c: int, eks: Array, kind: String, cls: int) -> Dictionary:
	var pairs := []
	for ek in eks:
		pairs.append(InfFlow.ends(String(ek)))
	return order_pairs(sim, c, pairs, kind, cls)


static func order_pairs(sim: Variant, c: int, pairs: Array, kind: String, cls: int) -> Dictionary:
	var G := _G(sim)
	var I := InfWorld.of(sim)
	var mine := c == InfGov.me(sim)
	var E := InfRoads.edges(I, kind) if mine else InfRoads.sedges(I, kind)
	var nw := []
	var up := []
	var price := {}
	var km := 0.0
	var cost := 0.0
	for pr in pairs:
		var a: Vector2i = pr[0]
		var b: Vector2i = pr[1]
		var ek := PolProd._ek(a, b)
		if pending(I, kind, ek):
			continue
		var sc := InfRoads.step_cost(sim, a, b, kind)
		if float(sc[1]) < 0:
			continue
		var p := float(sc[1]) * float(InfFlow.CLS_K[cls]) * InfEnt.price_k(sim)   # (the start's year: cheaper)
		if not InfRoads.has_edge(I, a, b, kind):
			nw.append(ek)
			price[ek] = p
			km += float(sc[0])
			cost += p
		elif E.has(ek) and InfFlow.cls_of(I, kind, ek) < cls and (mine or int(I.get("sown", {}).get(kind, {}).get(ek, -1)) == c):
			up.append([ek, InfFlow.cls_of(I, kind, ek), float(E[ek])])
			price[ek] = maxf(p, float(E[ek]))
			km += float(sc[0])
			cost += maxf(0.0, p - float(E[ek]))
	if nw.is_empty() and up.is_empty():
		return {}
	var work := cost * (1.0 - MAT_SH)
	InfGov.add_cash(sim, c, -work)
	var P: Dictionary = {}
	var merged := false
	var last: Dictionary = G.bq[G.bq.size() - 1] if G.bq.size() else {}
	if mine and not last.is_empty() and int(last.c) == c and String(last.kind) == kind and int(last.cls) == cls \
			and float(last.prog) <= 0.0 and int(last.d0) == int(I.day) and not bool(last.get("lock", false)):
		P = last
		merged = true
	else:
		P = {"id": int(G.get("uid", 1)), "c": c, "kind": kind, "cls": cls, "nw": [], "up": [], "price": {}, "km": 0.0,
			"cost": 0.0, "work": 0.0, "need": {}, "got": {}, "prog": 0.0, "d0": int(I.day), "mat_v": 0.0, "imp_v": 0.0,
			"fill": 1.0, "why": ""}
		G.uid = int(G.get("uid", 1)) + 1
		var at: int = G.bq.size()
		if nw.is_empty():   # a raise: the first of its state's queue (the line carries more at once it is done)
			for i in G.bq.size():
				if int(G.bq[i].c) == c:
					at = i
					break
		G.bq.insert(at, P)
	P.nw.append_array(nw)
	P.up.append_array(up)
	for ek in price:
		P.price[ek] = price[ek]
	P.km = float(P.km) + km
	P.cost = float(P.cost) + cost
	P.work = float(P.work) + work
	P.need = need_of(kind, float(P.cost))
	P.days = days_of(kind, float(P.km), cls, (P.nw as Array).is_empty()) * InfEnt.days_k(sim)
	if not G.bqe.has(kind):
		G.bqe[kind] = {}
	for ek in nw:
		G.bqe[kind][ek] = int(P.id)
	for u in up:
		G.bqe[kind][u[0]] = int(P.id)
	if mine:
		I.spent_nets = float(I.get("spent_nets", 0.0)) + work
	G.bver = int(G.get("bver", 0)) + 1   # the map draws the sites again (the networks did not change)
	return {"id": int(P.id), "new": nw, "up": up, "work": work, "km": km, "cost": cost, "merged": merged}


## the sides of a run ordered by mistake taken out of their project again (the drawing's undo): their work paid
## back in full while the project is untouched, else as a call-off
static func unorder(sim: Variant, kind: String, eks: Array) -> float:
	var G := _G(sim)
	var I := InfWorld.of(sim)
	var back := 0.0
	for P in G.bq.duplicate():
		if String(P.kind) != kind:
			continue
		var drop := []
		for ek in eks:
			if P.price.has(ek):
				drop.append(ek)
		if drop.is_empty():
			continue
		var k := 1.0 if float(P.prog) <= 0.0 else REFUND * (1.0 - float(P.prog))
		for ek in drop:
			var p0 := float(P.price[ek])
			var old := 0.0
			for u in P.up:
				if u[0] == ek:
					old = float(u[2])
			var w := (p0 - old) * (1.0 - MAT_SH)
			back += w * k
			P.work = float(P.work) - w
			P.cost = float(P.cost) - (p0 - old)
			var ab: Array = InfFlow.ends(String(ek))
			P.km = maxf(0.0, float(P.km) - float(InfRoads.step_cost(sim, ab[0], ab[1], kind)[0]))
			P.price.erase(ek)
			P.nw.erase(ek)
			P.up = P.up.filter(func(u): return u[0] != ek)
			G.bqe.get(kind, {}).erase(ek)
		if P.price.is_empty():
			G.bq.erase(P)
		else:
			P.need = need_of(kind, float(P.cost))
			P.days = days_of(kind, float(P.km), int(P.cls), (P.nw as Array).is_empty()) * InfEnt.days_k(sim)
	if back > 0:
		InfGov.add_cash(sim, InfGov.me(sim), back)
		I.spent_nets = maxf(0.0, float(I.get("spent_nets", 0.0)) - back)
	G.bver = int(G.get("bver", 0)) + 1   # the map draws the sites again (the networks did not change)
	return back


## the projects of a state, in their order
static func of_state(sim: Variant, c: int) -> Array:
	return _G(sim).bq.filter(func(P): return int(P.c) == c)


static func find(sim: Variant, id: int) -> Dictionary:
	for P in _G(sim).bq:
		if int(P.id) == id:
			return P
	return {}


## the player calls a project off: the sides never laid, the unspent work paid back (REFUND of it)
static func act_cancel(sim: Variant, id: int) -> Dictionary:
	var P := find(sim, id)
	if P.is_empty():
		return {}
	if String(P.kind) == "ent":
		var b := InfEnt.cancel(sim, P)
		return {"tone": "", "t": "Будівництво скасовано", "d": "%s: повернуто %s за невиконані роботи. Куплені матеріали не повертаються." % [InfEnt.p_name(P), Ui.usd(b)]}
	var eks: Array = P.price.keys()
	var back := unorder(sim, String(P.kind), eks)
	return {"tone": "", "t": "Будівництво скасовано", "d": "%s: повернуто %s за невиконані роботи. Куплені матеріали не повертаються." % [InfRoads.KINDS[P.kind][1], Ui.usd(back)]}


## a project of the player's one place up (or down) the queue
static func act_move(sim: Variant, id: int, dir: int) -> void:
	var G := _G(sim)
	var c0 := InfGov.me(sim)
	var ix := []
	for i in G.bq.size():
		if int(G.bq[i].c) == c0:
			ix.append(i)
	for j in ix.size():
		if int(G.bq[ix[j]].id) == id:
			var k: int = j + dir
			if k < 0 or k >= ix.size():
				return
			var t: Dictionary = G.bq[ix[j]]
			G.bq[ix[j]] = G.bq[ix[k]]
			G.bq[ix[k]] = t
			t.lock = true
			return


static func act_imp(sim: Variant, on_: bool) -> void:
	_G(sim).bimp = on_


## the stock of a material in a state's markets (its road groups), by group
static func _stock(I: Dictionary, c: int, r: String, groups: Dictionary) -> Array:
	var out := []
	for k in groups.get(c, []):
		var s := float(I.m[k].get(r, 0.0))
		if s > 0:
			out.append([k, s])
	return out


## the road groups of each state (the goods' markets)
static func _groups(I: Dictionary) -> Dictionary:
	var by := {}
	var ri: int = InfSim.NETS.find("road") + 1   # the goods' markets: the road groups (InfSim: the network's number + 1)
	for k in I.get("m", {}):
		if int(k) / InfSim.KM_ != ri:
			continue
		var c := InfGov.cid_of(I, int(k) % InfSim.KM_)
		if c < 0:
			continue
		if not by.has(c):
			by[c] = []
		by[c].append(k)
	return by


## a day of building: each state's first projects take their materials and go on; the done ones laid
static func day(sim: Variant) -> void:
	if not on(sim):
		return
	var G := _G(sim)
	if G.bq.is_empty():
		return
	var I := InfWorld.of(sim)
	var c0 := InfGov.me(sim)
	var groups := _groups(I)
	var busy := {}
	var took := {}   # state → resource → taken today from its markets
	var done := []
	for P in G.bq:
		var c: int = int(P.c)
		var n: int = int(busy.get(c, 0))
		if n >= (CREWS if c == c0 else CREWS_BOT):
			P.why = "queue"
			P.fill = 0.0
			continue
		busy[c] = n + 1
		_work(sim, I, G, P, c == c0, groups, took)
		if float(P.prog) >= 1.0:
			done.append(P)
	for P in done:
		_finish(sim, I, G, P)
	if done.size():
		InfRoads.relink(sim)


static func _work(sim: Variant, I: Dictionary, G: Dictionary, P: Dictionary, mine: bool, groups: Dictionary, took: Dictionary) -> void:
	var c: int = int(P.c)
	var sk := season_k(sim, String(P.kind))
	var dd := maxf(1.0, float(P.days))
	var want := {}
	var fill := 1.0
	var dom := {}
	if not took.has(c):
		took[c] = {}
	var imp_ok: bool = bool(G.bimp) or not mine
	for r in P.need:
		var w: float = float(P.need[r]) * sk / dd
		w = minf(w, maxf(0.0, float(P.need[r]) - float(P.got.get(r, 0.0))))
		if w <= 0:
			continue
		want[r] = w
		var st := 0.0
		for g in _stock(I, c, r, groups):
			st += float(g[1])
		var d := maxf(0.0, st * DOM_SH - float(took[c].get(r, 0.0)))
		dom[r] = minf(w, d)
		if not imp_ok:
			fill = minf(fill, float(dom[r]) / w)
	# the money: what the materials of the day cost (the own at the price, the bought abroad dearer)
	var bill := 0.0
	for r in want:
		var x: float = float(want[r]) * fill
		var d := minf(float(dom[r]), x)
		bill += d * float(I.price.get(r, 0.0)) + (x - d) * float(I.price.get(r, 0.0)) * IMP_K
	var cash := InfGov.cash(sim, c)
	var why := ""
	if bill > 0 and cash < bill:
		var k := maxf(0.0, cash / bill)
		fill *= k
		bill *= k
		why = "cash"
	elif fill < .999:
		why = "mat"
	elif sk < .95:
		why = "winter"
	var mv := 0.0
	var iv := 0.0
	for r in want:
		var x: float = float(want[r]) * fill
		if x <= 0:
			continue
		var d := minf(float(dom[r]), x)
		# the own taken from its markets, from the biggest stock first
		var left := d
		var gs := _stock(I, c, r, groups)
		gs.sort_custom(func(a, b): return float(a[1]) > float(b[1]))
		for g in gs:
			var t := minf(left, float(g[1]) * DOM_SH)
			I.m[g[0]][r] = float(g[1]) - t
			left -= t
			if left <= 0:
				break
		took[c][r] = float(took[c].get(r, 0.0)) + d
		P.got[r] = float(P.got.get(r, 0.0)) + x
		mv += d * float(I.price.get(r, 0.0))
		iv += (x - d) * float(I.price.get(r, 0.0)) * IMP_K
	InfGov.add_cash(sim, c, -(mv + iv))
	P.mat_v = float(P.mat_v) + mv + iv
	P.imp_v = float(P.imp_v) + iv
	P.fill = fill
	P.why = why
	P.dom_d = mv
	P.imp_d = iv
	if want.is_empty():
		fill = 1.0   # every material there: the crews finish
	P.prog = minf(1.0, float(P.prog) + fill * sk / dd)
	var X := InfGov.S(sim, c)
	X.bld_acc = float(X.get("bld_acc", 0.0)) + mv + iv
	X.bimp_acc = float(X.get("bimp_acc", 0.0)) + iv


## a project done: its sides laid (those someone else laid meanwhile skipped), raised ones raised
static func _finish(sim: Variant, I: Dictionary, G: Dictionary, P: Dictionary) -> void:
	if String(P.kind) == "ent":   # a works or a town's building (InfEnt)
		G.bq.erase(P)
		G.bver = int(G.get("bver", 0)) + 1
		InfEnt.finish(sim, P)
		return
	var c: int = int(P.c)
	var kind: String = String(P.kind)
	var cls: int = int(P.cls)
	var mine := c == InfGov.me(sim)
	var E := InfRoads.edges(I, kind) if mine else InfRoads.sedges(I, kind)
	if not mine:
		if not I.has("sown"):
			I.sown = {}
		if not I.sown.has(kind):
			I.sown[kind] = {}
	for ek in P.nw:
		G.bqe.get(kind, {}).erase(ek)
		var ab: Array = InfFlow.ends(String(ek))
		if InfRoads.has_edge(I, ab[0], ab[1], kind):
			continue
		E[ek] = float(P.price[ek])
		InfFlow.set_cls(I, kind, ek, cls)
		if not mine:
			I.sown[kind][ek] = c
	for u in P.up:
		G.bqe.get(kind, {}).erase(u[0])
		if E.has(u[0]) and InfFlow.cls_of(I, kind, u[0]) < cls:
			E[u[0]] = maxf(float(P.price[u[0]]), float(E[u[0]]))
			InfFlow.set_cls(I, kind, u[0], cls)
	G.bq.erase(P)
	I.rver = int(I.get("rver", 0)) + 1
	G.bver = int(G.get("bver", 0)) + 1
	if mine:
		I.spent_nets = float(I.get("spent_nets", 0.0)) + float(P.mat_v)
		if not P.nw.is_empty():
			var X := InfGov.S(sim, c)
			X.km_b = float(X.get("km_b", 0.0)) + float(P.km)
		InfSim.news(sim, "up", "Збудовано: %s, %s км%s." % [InfRoads.KINDS[kind][1], Ui._f(float(P.km), 0),
			"" if P.up.is_empty() or not P.nw.is_empty() else " (підвищено клас)"], c)
	else:
		var X := InfGov.S(sim, c)
		X.built = int(X.get("built", 0)) + 1


## a month: the money the sites took moved to the month's numbers
static func month(sim: Variant) -> void:
	if not on(sim):
		return
	var G := InfGov.of(sim)
	for c in G.st:
		var X: Dictionary = G.st[c]
		X.bld_m = float(X.get("bld_acc", 0.0))
		X.bimp_m = float(X.get("bimp_acc", 0.0))
		X.bld_acc = 0.0
		X.bimp_acc = 0.0


## the days a project has left at today's pace (-1: stands)
static func eta(sim: Variant, P: Dictionary) -> float:
	var v: float = float(P.get("fill", 1.0)) * season_k(sim, String(P.kind)) / maxf(1.0, float(P.days))
	if v <= 1e-6:
		return -1.0
	return (1.0 - float(P.prog)) / v


## the materials the player's working projects want a day: resource → [want, the stock, the price]
static func mat_day(sim: Variant, c: int) -> Dictionary:
	var I := InfWorld.of(sim)
	var groups := _groups(I)
	var out := {}
	var n := 0
	for P in of_state(sim, c):
		if n >= (CREWS if c == InfGov.me(sim) else CREWS_BOT):
			break
		n += 1
		for r in P.need:
			var w: float = maxf(0.0, minf(float(P.need[r]) / maxf(1.0, float(P.days)), float(P.need[r]) - float(P.got.get(r, 0.0))))
			if not out.has(r):
				var st := 0.0
				for g in _stock(I, c, r, groups):
					st += float(g[1])
				out[r] = [0.0, st, float(I.price.get(r, 0.0))]
			out[r][0] = float(out[r][0]) + w
	return out
