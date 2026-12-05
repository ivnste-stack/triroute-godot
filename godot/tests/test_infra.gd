extends RefCounted
## «Інфраструктура»: the generated world passes its own checks; with no networks of the player's the
## enterprises out of town stand idle and the settlements go without; all joined, the world's economy runs.


static func _game(seed_value: int) -> Sim:
	var gen: Object = ClassDB.instantiate("TRWorldGen")
	var world: Dictionary = gen.generate(seed_value)
	var sim := Sim.new()
	sim.setup(gen, seed_value, gen.generate_states(), gen.generate_board(), world)
	var ch := sim.start_choices()
	sim.co_init(ch[0].id)
	sim.co_set_hq(ch[0].id)
	sim.net_init()
	sim.road_rules = false
	Polity.init(sim)
	InfWorld.init(sim)
	sim.CO.cash = GameSession.INF_CASH[1]
	return sim


static func _count(I: Dictionary) -> Dictionary:
	var st := {}
	for e in I.ents:
		st[e.st] = int(st.get(e.st, 0)) + 1
	return st


func test_infra_world_runs() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	for r in InfWorld.check(sim):
		if not r[1]:
			return "generator check failed: %s — %s" % [r[0], r[2]]
	var I := InfWorld.of(sim)
	var seen := {}
	for e in I.ents:
		if e.get("in", false):
			var key := "%d|%s" % [int(e.city), e.k]
			if seen.has(key):
				return "two %s in one town" % InfData.FAC[e.k].n
			seen[key] = true
			if InfData.FAC[e.k].out.has("power"):
				return "a power station inside a town: %s" % InfData.FAC[e.k].n
		elif e.k == "oil_rig":
			var t := PolProd.tri_at(sim, e.x, e.z)
			if t >= 0 and int(sim.world_d.sql[t]) >= 0:
				return "an oil platform on land"
	if not I.ents.any(func(e): return e.k == "oil_rig"):
		return "no oil platform off any shore"
	var out: Array = I.ents.filter(func(e): return not e.get("in", false))
	if out.size() > 400:
		return "%d enterprises out of town: too many marks on the map" % out.size()
	# no networks: everything out of town idle, the settlements provided middling, the workers out of town leaving
	sim.co_day_begin()
	var w0: float = out.reduce(func(a, e): return a + InfSim.wk_of(I, e), 0.0) / out.size()
	if w0 > .55:
		return "an enterprise out of town with no road has %d%% of its workers at the start" % roundi(w0 * 100)
	for d in 40:
		sim.co_day_begin()
	var w1: float = out.reduce(func(a, e): return a + InfSim.wk_of(I, e), 0.0) / out.size()
	if w1 > w0 * .5:
		return "the workers do not leave an enterprise with no passenger route: %d%% → %d%%" % [roundi(w0 * 100), roundi(w1 * 100)]
	# the specialists move to their work: a month, and the towns' factories have more of them
	var ins: Array = I.ents.filter(func(e): return e.get("in", false))
	var a0: float = ins.reduce(func(a, e): return a + InfSim.wk_of(I, e), 0.0) / ins.size()
	var lab0 := 0.0
	for ct in I.cities:
		for cl in ct.lab:
			lab0 += float(ct.lab[cl])
	for m in 3:
		InfSim.month(sim)
		for d in 2:
			sim.co_day_begin()
	var a1: float = ins.reduce(func(a, e): return a + InfSim.wk_of(I, e), 0.0) / ins.size()
	if a1 < a0 + .05:
		return "the specialists do not move to the towns' factories: %d%% → %d%%" % [roundi(a0 * 100), roundi(a1 * 100)]
	print("       the towns' factories staffed %d%% → %d%% in 3 months of migration" % [roundi(a0 * 100), roundi(a1 * 100)])
	if out.any(func(e): return e.st != "off"):
		return "an enterprise works out of town with no connection"
	if I.cities.any(func(ct): return ct.st == "off"):
		return "a settlement is grey: a settlement always has its own economy"
	var base := 0.0
	var basic := 0.0
	for ct in I.cities:
		base += float(ct.sat.get("energy", 1.0)) / I.cities.size()
		basic += float(ct.sat.get("base", 1.0)) / I.cities.size()
	if base > .9:
		return "the settlements keep their energy with no power stations connected (%d%%)" % roundi(base * 100)
	if basic < .45 or basic > .85:
		return "with no networks the settlements should be provided middling, not %d%%" % roundi(basic * 100)
	print("       no networks: energy %d%%, basic needs %d%%" % [roundi(base * 100), roundi(basic * 100)])
	# every enterprise joined to the nearest settlement by every network, all the settlements of the world joined
	for nk in InfSim.NETS:
		if nk == "local":
			continue
		var L := []
		for e in out:
			L.append([InfWorld.near_city(I, e.x, e.z), InfSim.EN_ + int(e.id)])
		for ct in I.cities:
			if int(ct.id) > 0:
				L.append([0, int(ct.id)])
		I.lk[nk] = L
	for d in 40:
		sim.co_day_begin()
	InfSim.month(sim)
	var st := _count(I)
	var ok: float = float(st.get("ok", 0)) / I.ents.size()
	if int(st.get("off", 0)) > 0:
		return "%d enterprises still off when linked" % int(st.off)
	if ok < .6:
		return "only %d%% of the enterprises work once joined: %s" % [roundi(ok * 100), st]
	print("       %d enterprises (%d out of town); all joined: %s" % [I.ents.size(), out.size(), st])
	return ""


## a road laid along the lattice from a settlement to an enterprise near it switches the enterprise on at once
## and costs the corporation its kilometres; taken up again, the enterprise is off and the money back
func test_infra_road_connects() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	var I := InfWorld.of(sim)
	var best: Variant = null
	var bd := INF
	for e in I.ents:
		if e.get("in", false):
			continue
		var ct: Dictionary = I.cities[int(e.city)]
		var d := Vector2(e.x, e.z).distance_to(Vector2(ct.x, ct.z))
		if InfSim.net_of(InfData.FAC[e.k].out.keys()[0]) == "road" and d > .05 and d < bd:
			bd = d
			best = e
	if best == null:
		return "no enterprise out of town"
	var e: Dictionary = best
	var ct: Dictionary = I.cities[int(e.city)]
	var a := InfRoads.city_node(sim, ct)
	var b := InfRoads.ent_node(sim, e)
	var ns := PolProd.way_to(sim, a, b)
	if ns[ns.size() - 1] != b:
		return "no way along the lattice from %s to %s" % [a, b]
	var ck := InfRoads.check(sim, ns)
	if ck[3] != "":
		return "the road cannot be laid: %s" % ck[3]
	var cash: float = float(sim.CO.cash)
	var r := InfRoads.act_run(sim, ns)
	if r.tone == "warn":
		return "road refused: %s" % r.d
	if e.st == "off" or int(e.g) < 0:
		return "the enterprise is still off with a road to %s" % ct.name
	if InfSim.kof(e, "coal_e") != InfSim.kof(ct, "coal_e"):
		return "the enterprise and the settlement are not in one road network"
	# a power line from the settlement to a power station out of town: it switches on, a road does not do it
	var pp: Variant = null
	var pps: Array = I.ents.filter(func(x): return not x.get("in", false) and InfData.FAC[x.k].out.has("power"))
	var dc := func(x): return Vector2(x.x - I.cities[int(x.city)].x, x.z - I.cities[int(x.city)].z).length()
	pps.sort_custom(func(p1, p2): return dc.call(p1) < dc.call(p2))
	var pa := a
	for x in pps:
		var c0 := InfRoads.city_node(sim, I.cities[int(x.city)])
		var w := PolProd.way_to(sim, c0, InfRoads.ent_node(sim, x))
		if w.size() > 1 and w[w.size() - 1] == InfRoads.ent_node(sim, x) and InfRoads.check(sim, w, "power")[3] == "":
			pp = x
			pa = c0
			break
	if pp == null:
		return "no power station out of town a power line can reach"
	if pp != null:
		var pn := InfRoads.ent_node(sim, pp)
		var pw := PolProd.way_to(sim, pa, pn)
		InfRoads.act_run(sim, pw, "road")
		if pp.st != "off":
			return "a road switched on a power station: it needs a power line"
		var pr := InfRoads.act_run(sim, pw, "power")
		if pr.tone == "warn":
			return "power line refused: %s" % pr.d
		if pp.st == "off":
			return "the power station is still off with a power line"
	if pp == null and absf(cash - float(sim.CO.cash) - float(ck[2])) > 1.0:
		return "the road cost %s, the cash went down by %s" % [ck[2], cash - float(sim.CO.cash)]
	for d in 5:
		sim.co_day_begin()
	if e.st == "off":
		return "the enterprise went off again on its road"
	# taken up: off again, the money back
	for i in range(ns.size() - 1, 0, -1):
		var sc := InfRoads.step_cost(sim, ns[i - 1], ns[i])
		InfRoads.act_unstep(sim, ns[i - 1], ns[i], float(sc[1]))
	if pp != null:   # the road to the power station may pass by the enterprise: up with it too
		var pw := PolProd.way_to(sim, pa, InfRoads.ent_node(sim, pp))
		for i in range(pw.size() - 1, 0, -1):
			InfRoads.act_unstep(sim, pw[i - 1], pw[i], 0.0, "road")
	if e.st != "off":
		return "the enterprise works with its road taken up"
	print("       a road of %d km for %s: %s → %s works; a power line to %s" % [roundi(float(ck[1])), Ui.usd(float(ck[2])), ct.name, InfData.FAC[e.k].n, InfData.FAC[pp.k].n if pp != null else "—"])
	return ""
