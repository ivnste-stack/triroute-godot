class_name InfAI
extends RefCounted
## «Країна», the bots at home: each state but the player's governs itself by its character (InfGov.PERS) —
## its taxes, its social programmes and its army — and builds its own networks the way the player does,
## a project a month when its money lets: its towns to the power plants and the water works they lack, its
## works that stand for want of a line to a town, the workers to them by passenger routes; a trader also ties
## its network to its partners' across the border; an overloaded line of its own gets a higher class.
## A bot's lines are the states' lines (InfRoads.sedges) with their owner (I.sown): the fares on them are its.

## the army's share of the revenue, the tax, by character
const ARMY_SH := {"agr": .45, "ideo": .3, "trade": .18, "iso": .25, "client": .2}
const TAX := {"agr": .17, "ideo": .16, "trade": .13, "iso": .18, "client": .15}
const MAX_STEPS := 170     # a project's line at most (half-squares)
const RESERVE := 2.0       # months of its army's upkeep a bot keeps


## the bots' first networks at the start of a game: a few projects each, then the networks once
static func start(sim: Variant) -> void:
	var G := InfGov.of(sim)
	var c0 := InfGov.me(sim)
	if InfEnt.on(InfWorld.of(sim)):   # from scratch: no lines, no works — each bot orders its first works
		for c in G.st:
			if c != c0:
				for i in 2:
					if not InfEnt.ai(sim, c, InfGov.cash(sim, c) * .5):
						break
		InfTrade.scan(sim)
		return
	legacy(sim)
	InfRoads.relink(sim)
	for c in G.st:
		if c == c0:
			continue
		for i in 4:
			if not _build(sim, c, true):
				break
	_border_roads(sim)
	InfRoads.relink(sim)
	InfTrade.scan(sim)   # the border points of the start: all open


## each state's networks at the start, its legacy (all of the lowest class): roads, passenger routes and power
## lines joining its towns (each to the nearest one already joined), and to its works out of town within LEG_KM of a town the lines they need most
## (InfRoads.needs): the road, a plant's power line, a water works' main, the passenger route for the workers.
## The gas and oil pipelines, the lines across the borders and the capacity are left to build. The player's
## state's are the player's own lines (InfRoads.edges); a bot's are its (I.sown)
const LEG_KM := 160.0
const LEG_KINDS := ["road", "power", "water", "pass"]


static func legacy(sim: Variant) -> void:
	var I := InfWorld.of(sim)
	var c0 := InfGov.me(sim)
	var by := {}
	for ct in I.cities:
		if not by.has(int(ct.cid)):
			by[int(ct.cid)] = []
		by[int(ct.cid)].append(ct)
	for c in by:
		var cts: Array = by[c]
		cts.sort_custom(func(x, y): return float(x.pop) > float(y.pop))
		var joined := [cts[0]]
		for ct in cts.slice(1):
			var nb: Dictionary = _nearest(joined, float(ct.x), float(ct.z))
			if InfWorld.dist_km(float(ct.x), float(ct.z), float(nb.x), float(nb.z)) <= 450.0:
				for kind in ["road", "pass", "power"]:   # a national grid, the people to work between the towns too
					_leg(sim, I, int(c) == c0, int(c), InfRoads.city_node(sim, ct), InfRoads.city_node(sim, nb), kind)
			joined.append(ct)
	for e in I.ents:
		if e.get("in", false) or e.k == "oil_rig" or not by.has(int(e.cid)):
			continue
		var ct: Dictionary = _nearest(by[int(e.cid)], float(e.x), float(e.z))
		if InfWorld.dist_km(float(ct.x), float(ct.z), float(e.x), float(e.z)) > LEG_KM:
			continue
		for nd in InfRoads.needs(e):
			if LEG_KINDS.has(nd[0]):
				_leg(sim, I, int(e.cid) == c0, int(e.cid), InfRoads.ent_node(sim, e), InfRoads.city_node(sim, ct), nd[0])
	I.rver = int(I.get("rver", 0)) + 1


static func _nearest(cts: Array, x: float, z: float) -> Dictionary:
	var b: Dictionary = cts[0]
	var bd := INF
	for ct in cts:
		var d := InfWorld.dist_km(float(ct.x), float(ct.z), x, z)
		if d < bd:
			bd = d
			b = ct
	return b


## one legacy run: the sides not yet laid, the player's or the state's
static func _leg(sim: Variant, I: Dictionary, mine: bool, c: int, a: Vector2i, b: Vector2i, kind: String) -> void:
	var nodes: Array = InfRoads.route(sim, a, b, kind)
	if nodes.size() < 2 or nodes.size() > MAX_STEPS:
		return
	var E := InfRoads.edges(I, kind) if mine else InfRoads.sedges(I, kind)
	if not mine:
		if not I.has("sown"):
			I.sown = {}
		if not I.sown.has(kind):
			I.sown[kind] = {}
	for i in range(1, nodes.size()):
		if InfRoads.has_edge(I, nodes[i - 1], nodes[i], kind):
			continue
		var p := float(InfRoads.step_cost(sim, nodes[i - 1], nodes[i], kind)[1])
		if p < 0:
			return   # the sea or the like: the rest not laid
		var ek := PolProd._ek(nodes[i - 1], nodes[i])
		E[ek] = p
		if not mine:
			I.sown[kind][ek] = c
		InfFlow.set_cls(I, kind, ek, 0)


## the world's international roads at the start: between the nearest towns of neighbours not at odds; each
## stretch the state's on whose land it lies (the trade between them goes along these, and the sanctions stop it)
static func _border_roads(sim: Variant) -> void:
	var I := InfWorld.of(sim)
	var SE := InfRoads.sedges(I, "road")
	if not I.has("sown"):
		I.sown = {}
	if not I.sown.has("road"):
		I.sown["road"] = {}
	var by := {}
	for ct in I.cities:
		if not by.has(int(ct.cid)):
			by[int(ct.cid)] = []
		by[int(ct.cid)].append(ct)
	for a in by:
		for b in Polity.geo(sim)[a].neighbors:
			if int(b) <= int(a) or not by.has(int(b)) or InfDip.rel(sim, a, int(b)) < -25.0:
				continue
			var best := []
			var bd := INF
			for x in by[a]:
				for y in by[int(b)]:
					var d := InfWorld.dist_km(float(x.x), float(x.z), float(y.x), float(y.z))
					if d < bd:
						bd = d
						best = [x, y]
			if best.is_empty() or bd > 450:
				continue
			var nodes: Array = InfRoads.route(sim, InfRoads.city_node(sim, best[0]), InfRoads.city_node(sim, best[1]), "road")
			if nodes.size() < 2 or nodes.size() > MAX_STEPS:
				continue
			for i in range(1, nodes.size()):
				if InfRoads.has_edge(I, nodes[i - 1], nodes[i], "road"):
					continue
				var p := float(InfRoads.step_cost(sim, nodes[i - 1], nodes[i], "road")[1])
				if p < 0:
					continue
				var ek := PolProd._ek(nodes[i - 1], nodes[i])
				var o := InfGov.node_state(sim, nodes[i])
				SE[ek] = p
				I.sown["road"][ek] = o if o >= 0 else int(a)
				InfFlow.set_cls(I, "road", ek, 0)
	I.rver = int(I.get("rver", 0)) + 1


static func month(sim: Variant) -> void:
	var G := InfGov.of(sim)
	var c0 := InfGov.me(sim)
	var any := false
	for c in G.st:
		if c == c0:
			continue
		_govern(sim, c)
		for i in 2:   # up to two projects a month (InfBuild: its crews lay them in days)
			if not _build(sim, c, false):
				break
			any = true
	if any:
		InfRoads.relink(sim)


## the bot's budget: its tax and programmes by its character and its people's mood; its army by its revenue,
## more at war
static func _govern(sim: Variant, c: int) -> void:
	var X := InfGov.S(sim, c)
	var pers: String = String(X.pers)
	var tax: float = float(TAX.get(pers, .15))
	var soc := .05
	if float(X.stab) < .4:
		tax -= .03
		soc = .12
	X.tax = tax
	X.soc = soc
	var sh: float = float(ARMY_SH.get(pers, .2))
	var war := InfWar.at_war_any(sim, c)
	if war:
		sh *= 1.6
	X.mob = war and float(X.stab) > .3
	X.army_t = maxf(1.0, InfGov.revenue(sim, c) * sh / InfGov.ARMY_COST)
	if InfGov.cash(sim, c) < 0:
		X.army_t = float(X.army) * .9


## one project of a bot's: the most needed line it can afford; laid at once (free: the start's)
static func _build(sim: Variant, c: int, start: bool) -> bool:
	var I := InfWorld.of(sim)
	var X := InfGov.S(sim, c)
	var budget: float = InfGov.cash(sim, c) - (0.0 if start else InfGov.army_cost(sim, c) * RESERVE)
	if budget <= 1e6:
		return false
	var busy: int = 0 if start else InfBuild.of_state(sim, c).size()
	if InfEnt.on(I) and busy >= 6 and busy < 9:   # from scratch: its works' crews busy — the lines' own crews still lay
		return _lines(sim, I, c, X, budget * .5, start)
	if busy >= 6:   # its crews are busy enough
		return false
	if not start and _raise(sim, c, budget):
		return true
	if InfEnt.on(I):   # from scratch: the works and the lines by turns, so its works get joined as they stand
		X.lf = not bool(X.get("lf", false))
		if X.lf and _lines(sim, I, c, X, budget * .5, start):
			return true
		if InfEnt.ai(sim, c, budget * .75):   # the rest kept for the lines
			return true
		return not X.lf and _lines(sim, I, c, X, budget * .5, start)
	return _lines(sim, I, c, X, budget, start)


## the most needed line it can afford: laid at once at the start, a project after
static func _lines(sim: Variant, I: Dictionary, c: int, X: Dictionary, budget: float, start: bool) -> bool:
	for p in _projects(sim, I, c):
		var nodes: Array = InfRoads.route(sim, p[0], p[1], p[2])
		if nodes.size() < 2 or nodes.size() > MAX_STEPS:
			continue
		if InfGov.build_err(sim, c, nodes, p[2]) != "":
			continue
		var cost := cost_of(sim, nodes, p[2], 0)
		if cost <= 0 or cost > budget:
			continue   # nothing new to lay (built already), or too dear
		if start:
			lay(sim, c, nodes, p[2], 0)
			X.built = int(X.get("built", 0)) + 1
		elif InfBuild.order(sim, c, nodes, p[2], 0).is_empty():   # a project: built in days, of materials (InfBuild)
			continue
		return true
	return false


## a line of its own that its users want more of than it carries: one class up
static func _raise(sim: Variant, c: int, budget: float) -> bool:
	var I := InfWorld.of(sim)
	for kind in I.get("sown", {}):
		var eks := []
		var cl := 3
		for ek in I.sown[kind]:
			if int(I.sown[kind][ek]) != c:
				continue
			if float(InfFlow.fx(I, kind, ek)[0]) > 1.15 and InfFlow.cls_of(I, kind, ek) < 2:
				eks.append(ek)
				cl = mini(cl, InfFlow.cls_of(I, kind, ek))
		eks = eks.filter(func(ek): return not InfBuild.pending(I, kind, ek))
		if eks.is_empty():
			continue
		var cost := 0.0
		for ek in eks:
			var ab: Array = InfFlow.ends(String(ek))
			cost += float(InfRoads.step_cost(sim, ab[0], ab[1], kind)[1]) * (float(InfFlow.CLS_K[cl + 1]) - float(InfFlow.CLS_K[cl]))
		if cost > budget:
			continue
		return not InfBuild.order_eks(sim, c, eks, kind, cl + 1).is_empty()
	return false


## the candidates, the most needed first: [from node, to node, kind]
static func _projects(sim: Variant, I: Dictionary, c: int) -> Array:
	var out := []
	var cts: Array = I.cities.filter(func(ct): return int(ct.cid) == c)
	cts.sort_custom(func(a, b): return float(a.pop) > float(b.pop))
	var ents: Array = I.ents.filter(func(e): return not e.get("in", false) and int(e.cid) == c and e.k != "oil_rig")
	# 1. the towns short of power or water: the nearest maker of it not yet theirs
	for ct in cts.slice(0, 5):
		for kr in [["power", "power"], ["water", "water_p"]]:
			var k: int = int(ct.gk.get(kr[0], -1))
			if k >= 0 and InfSim.kratio(I, k, kr[1]) > .7:
				continue
			var best: Variant = null
			var bd := INF
			for e in ents:
				if not InfData.FAC[e.k].out.has(kr[1]) or int(e.gk.get(kr[0], -2)) == k:
					continue
				var d := InfWorld.dist_km(float(ct.x), float(ct.z), float(e.x), float(e.z))
				if d < bd:
					bd = d
					best = e
			if best != null and bd < 400:
				out.append([InfRoads.city_node(sim, ct), InfRoads.ent_node(sim, best), kr[0]])
	# 2. the works that stand: their main good's network to the nearest town; then their workers
	var near := func(e: Dictionary) -> Variant:
		var b: Variant = null
		var bd := INF
		for ct in cts:
			var d := InfWorld.dist_km(float(ct.x), float(ct.z), float(e.x), float(e.z))
			if d < bd:
				bd = d
				b = ct
		return b
	var off: Array = ents.filter(func(e): return int(e.g) < 0)
	off.sort_custom(func(a, b): return float(a.cap) * float(I.price.get(InfData.FAC[a.k].out.keys()[0], 1.0)) > float(b.cap) * float(I.price.get(InfData.FAC[b.k].out.keys()[0], 1.0)))
	for e in off.slice(0, 4):
		var ct: Variant = near.call(e)
		if ct != null:
			out.append([InfRoads.ent_node(sim, e), InfRoads.city_node(sim, ct), String(e.get("miss", "road"))])
	for e in ents:
		if int(e.g) >= 0 and float(InfData.FAC[e.k].get("wk", 0.0)) > 0 and int(e.gk.get("pass", -1)) < 0:
			var ct: Variant = near.call(e)
			if ct != null:
				out.append([InfRoads.ent_node(sim, e), InfRoads.city_node(sim, ct), "pass"])
				break
	for e in ents:   # the inputs: a works with a line of its own kind but no road for its raw goods
		if int(e.g) >= 0 and int(e.gk.get("road", -1)) < 0:
			for r in InfData.ins(e.k, int(e.v)):
				if InfSim.net_of(r) == "road":
					var ct: Variant = near.call(e)
					if ct != null:
						out.append([InfRoads.ent_node(sim, e), InfRoads.city_node(sim, ct), "road"])
					break
			if out.size() > 12:
				break
	# from scratch: its towns joined into one grid, each to the nearest one already joined (as the legacy's), the
	# road first and then the power line — so a works in one town serves the others
	if InfEnt.on(I) and cts.size() > 1:
		var joined := [cts[0]]
		for ct in cts.slice(1, 5):
			var nb: Dictionary = _nearest(joined, float(ct.x), float(ct.z))
			joined.append(ct)
			if InfWorld.dist_km(float(ct.x), float(ct.z), float(nb.x), float(nb.z)) > 450.0:
				continue
			for kind in ["road", "power"]:
				var ka: int = int(ct.get("gk", {}).get(kind, -1))
				if ka < 0 or ka != int(nb.get("gk", {}).get(kind, -2)):
					out.append([InfRoads.city_node(sim, nb), InfRoads.city_node(sim, ct), kind])
	# the pipelines: a works that stands for want of gas or oil to the nearest field (or refinery) of its own
	var pipes := 0
	for e in ents + I.ents.filter(func(x): return x.get("in", false) and int(x.cid) == c):
		var l: String = str(e.get("lim", ""))
		if not l.begins_with("raw:") or e.st == "ok":
			continue
		var r := l.substr(4)
		var nk := InfSim.net_of(r)
		if nk != "gas" and nk != "oil":
			continue
		var at: Vector2i = InfRoads.ent_node(sim, e) if not e.get("in", false) else InfRoads.city_node(sim, I.cities[int(e.city)])
		var best: Variant = null
		var bd := INF
		for m in ents:
			if not InfData.FAC[m.k].out.has(r) or int(m.gk.get(nk, -2)) == int(InfSim.kof(e, r)):
				continue
			var d := InfWorld.dist_km(float(e.x), float(e.z), float(m.x), float(m.z))
			if d < bd:
				bd = d
				best = m
		if best != null and bd < 500:
			out.append([InfRoads.ent_node(sim, best), at, nk])
			pipes += 1
			if pipes >= 2:
				break
	# 3. the trade: its towns to its trade partners' nearest across the border, by road (a trader by power
	# line too) — a trader first, the others every third month
	var pers := String(InfGov.S(sim, c).pers)
	if pers != "iso" and not cts.is_empty():
		# … and first when the transit through a third state costs it much: its own way round (InfTrade)
		var dear: bool = float(InfGov.S(sim, c).get("trc_m", 0.0)) > InfGov.revenue(sim, c) * .02
		var tl := _trade_links(sim, I, c, cts, ["road", "power"] if pers == "trade" or dear else ["road"])
		if pers == "trade" or dear or int(InfGov.of(sim).m) % 3 == 0:
			out = tl + out
		else:
			out += tl
	return out


## the closest pair of towns of the state and of each trade partner not yet joined by the kind's network
static func _trade_links(sim: Variant, I: Dictionary, c: int, cts: Array, kinds: Array) -> Array:
	var out := []
	for p in InfDip.partners(sim, c, "trade"):
		var best := []
		var bd := INF
		for ct in I.cities:
			if int(ct.cid) != int(p):
				continue
			for c1 in cts:
				var d := InfWorld.dist_km(float(c1.x), float(c1.z), float(ct.x), float(ct.z))
				if d < bd:
					bd = d
					best = [c1, ct]
		if best.is_empty() or bd > 500:
			continue
		for kind in kinds:
			if int(best[1].gk.get(kind, -1)) != int(best[0].gk.get(kind, -2)):
				out.append([InfRoads.city_node(sim, best[0]), InfRoads.city_node(sim, best[1]), kind])
	return out


## what laying a run would cost (-1: it cannot be laid there)
static func cost_of(sim: Variant, nodes: Array, kind: String, cls: int) -> float:
	var I := InfWorld.of(sim)
	var cost := 0.0
	for i in range(1, nodes.size()):
		if InfRoads.has_edge(I, nodes[i - 1], nodes[i], kind) or InfBuild.pending_ab(I, nodes[i - 1], nodes[i], kind):
			continue
		var sc := InfRoads.step_cost(sim, nodes[i - 1], nodes[i], kind)
		if float(sc[1]) < 0:
			return -1.0
		cost += float(sc[1]) * float(InfFlow.CLS_K[cls])
	return cost * InfEnt.price_k(sim)


## a bot's run laid: the states' lines, its own (no relink: the month does it once for all)
static func lay(sim: Variant, c: int, nodes: Array, kind: String, cls: int = 0) -> float:
	var I := InfWorld.of(sim)
	var SE := InfRoads.sedges(I, kind)
	if not I.has("sown"):
		I.sown = {}
	if not I.sown.has(kind):
		I.sown[kind] = {}
	var cost := 0.0
	for i in range(1, nodes.size()):
		if InfRoads.has_edge(I, nodes[i - 1], nodes[i], kind):
			continue
		var p := float(InfRoads.step_cost(sim, nodes[i - 1], nodes[i], kind)[1]) * float(InfFlow.CLS_K[cls])
		if p < 0:
			continue
		var ek := PolProd._ek(nodes[i - 1], nodes[i])
		SE[ek] = p
		I.sown[kind][ek] = c
		InfFlow.set_cls(I, kind, ek, cls)
		cost += p
	InfGov.add_cash(sim, c, -cost)
	I.rver = int(I.get("rver", 0)) + 1
	return cost
