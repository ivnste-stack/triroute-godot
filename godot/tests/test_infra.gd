extends RefCounted
## «Інфраструктура»: the generated world passes its own checks; with no networks of the player's the
## enterprises out of town stand idle and the settlements go without; all joined, the world's economy runs.


static func _game(seed_value: int, nat: bool = false) -> Sim:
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
	InfWorld.init(sim, nat)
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
			if InfData.FAC[e.k].out.has("power") and e.k != "chp":   # a CHP heats its town: it stands in it
				return "a power station inside a town: %s" % InfData.FAC[e.k].n
		elif e.k == "oil_rig":
			var t := PolProd.tri_at(sim, e.x, e.z)
			if t >= 0 and int(sim.world_d.sql[t]) >= 0:
				return "an oil platform on land"
	if not I.ents.any(func(e): return e.k == "oil_rig"):
		return "no oil platform off any shore"
	var out: Array = I.ents.filter(func(e): return not e.get("in", false))
	if out.size() > 800:   # the basics in every state or every other one: short chains by the towns
		return "%d enterprises out of town: too many marks on the map" % out.size()
	# the map starts empty: no lines, so no enterprise out of town is on a network; the workers leave those
	# no passenger route joins to a town
	sim.co_day_begin()
	for kd in InfRoads.KINDS:
		if not InfRoads.edges(I, kd).is_empty():
			return "the map should start with no lines, the %s network has %d" % [kd, InfRoads.edges(I, kd).size()]
	if out.any(func(e): return int(e.g) >= 0):
		return "an enterprise out of town is on a network with no lines built"
	if out.any(func(e): return int(e.g) < 0 and e.st != "off"):
		return "an enterprise works out of town with no connection"
	var lone: Array = out.filter(func(e): return e.k != "oil_rig" and not I.ckeys.has(InfSim.kp(I, e)))
	var w0: float = lone.reduce(func(a, e): return a + InfSim.wk_of(I, e), 0.0) / maxi(1, lone.size())
	if w0 > .55:
		return "an enterprise out of town with no passenger route has %d%% of its workers at the start" % roundi(w0 * 100)
	var out0 := 0.0
	for c in I.c:
		out0 += float(I.c[c].get("out_d", 0.0))
	for d in 40:
		sim.co_day_begin()
	var w1: float = lone.reduce(func(a, e): return a + InfSim.wk_of(I, e), 0.0) / maxi(1, lone.size())
	if w1 > w0 * .5:
		return "the workers do not leave an enterprise with no passenger route: %d%% → %d%%" % [roundi(w0 * 100), roundi(w1 * 100)]
	# the specialists move to their work: a few months, and the towns' factories keep or gain them
	var ins: Array = I.ents.filter(func(e): return e.get("in", false))
	var a0: float = ins.reduce(func(a, e): return a + InfSim.wk_of(I, e), 0.0) / ins.size()
	for m in 3:
		InfSim.month(sim)
		for d in 2:
			sim.co_day_begin()
	var a1: float = ins.reduce(func(a, e): return a + InfSim.wk_of(I, e), 0.0) / ins.size()
	if a1 < a0 - .02 or a1 < .6:
		return "the towns' factories lose their specialists: %d%% → %d%%" % [roundi(a0 * 100), roundi(a1 * 100)]
	print("       the towns' factories staffed %d%% → %d%% after 3 months of migration" % [roundi(a0 * 100), roundi(a1 * 100)])
	# the world's economy does not fall apart by itself
	var out1 := 0.0
	for c in I.c:
		out1 += float(I.c[c].get("out_d", 0.0))
	if out1 < out0 * .4:
		return "the world's output falls apart on its own: $%dM → $%dM a day" % [roundi(out0 / 1e6), roundi(out1 / 1e6)]
	print("       an empty map; the world makes $%dM → $%dM a day" % [roundi(out0 / 1e6), roundi(out1 / 1e6)])
	if I.cities.any(func(ct): return ct.st != "off"):
		return "a settlement is on a network with no lines built"
	var base := 0.0
	var basic := 0.0
	for ct in I.cities:
		base += float(ct.sat.get("energy", 1.0)) / I.cities.size()
		basic += float(ct.sat.get("base", 1.0)) / I.cities.size()
	if basic < InfSim.BASE * .7 or basic > InfSim.BASE + .15:
		return "on their own small sources the settlements should be poorly provided, not %d%%" % roundi(basic * 100)
	print("       on their own sources: energy %d%%, basic needs %d%%" % [roundi(base * 100), roundi(basic * 100)])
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
		if InfSim.net_of(InfData.FAC[e.k].out.keys()[0]) == "road" and int(e.g) < 0 and d > .05 and d < bd:
			bd = d
			best = e
	if best == null:
		return "no enterprise out of town"
	var e: Dictionary = best
	var ct: Dictionary = I.cities[int(e.city)]
	var a := InfRoads.city_node(sim, ct)
	var b := InfRoads.ent_node(sim, e)
	var ns := InfRoads.route(sim, a, b, "road")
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
	var pps: Array = I.ents.filter(func(x): return not x.get("in", false) and InfData.FAC[x.k].out.has("power") and int(x.g) < 0)
	var dc := func(x): return Vector2(x.x - I.cities[int(x.city)].x, x.z - I.cities[int(x.city)].z).length()
	pps.sort_custom(func(p1, p2): return dc.call(p1) < dc.call(p2))
	var pa := a
	for x in pps:
		var c0 := InfRoads.city_node(sim, I.cities[int(x.city)])
		var w := InfRoads.route(sim, c0, InfRoads.ent_node(sim, x), "power")
		if w.size() > 1 and w[w.size() - 1] == InfRoads.ent_node(sim, x) and InfRoads.check(sim, w, "power")[3] == "":
			pp = x
			pa = c0
			break
	if pp == null:
		return "no power station out of town a power line can reach"
	if pp != null:
		var pn := InfRoads.ent_node(sim, pp)
		InfRoads.act_run(sim, InfRoads.route(sim, pa, pn, "road"), "road")
		var pw := InfRoads.route(sim, pa, pn, "power")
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
		var pw := InfRoads.route(sim, pa, InfRoads.ent_node(sim, pp), "road")
		for i in range(pw.size() - 1, 0, -1):
			InfRoads.act_unstep(sim, pw[i - 1], pw[i], 0.0, "road")
	if e.st != "off":
		return "the enterprise works with its road taken up"
	# the lattice in half-squares: half a side from a corner, across from a side's middle; no diagonal from there
	var c0 := Vector2i(10, 10)
	if not InfRoads.is_step(sim, c0, c0 + Vector2i(1, 0)) or not InfRoads.is_step(sim, c0 + Vector2i(1, 0), c0 + Vector2i(1, 1)):
		return "no half a side on the lattice"
	if InfRoads.is_step(sim, c0 + Vector2i(1, 0), c0 + Vector2i(2, 1)) or InfRoads.nbrs(sim, c0 + Vector2i(1, 0)).size() != 4:
		return "a diagonal from a side's middle (they would cross)"
	var st := InfRoads.route(sim, c0, c0 + Vector2i(5, 0), "net")
	if st.size() == 6 and st != InfRoads.way(sim, c0, c0 + Vector2i(5, 0)):
		return "a free straight way found bent: %s" % [st]
	var old := {"nets": {"road": {PolProd._ek(c0, c0 + Vector2i(2, 0)): 10.0}}, "snets": {}}   # a save from before
	InfRoads._halve(old)
	if old.nets.road.size() != 2 or not old.nets.road.has(PolProd._ek(c0, c0 + Vector2i(1, 0))):
		return "an old whole side not split in halves: %s" % [old.nets.road]
	print("       a road of %d km for %s: %s → %s works; a power line to %s" % [roundi(float(ck[1])), Ui.usd(float(ck[2])), ct.name, InfData.FAC[e.k].n, InfData.FAC[pp.k].n if pp != null else "—"])
	return ""


## the contracts: a line to order pays its reward; a contract not done in its days costs a fine
func test_infra_contracts_pay() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	var I := InfWorld.of(sim)
	sim.co_day_begin()
	var O: Array = InfCtr.offers(I)
	if O.size() < 8:
		return "only %d offers on the board at the start" % O.size()
	var kinds := {}
	for x in O:
		kinds[x.k] = true
	if kinds.size() < 3:
		return "the board offers only %s" % kinds.keys()
	# a link to order: the main good's network to an enterprise that stands
	var x: Dictionary = {}
	for o in O:
		if o.k == "link" and InfSim._ent(I, int(o.ent)).st == "off":
			x = o
			break
	if x.is_empty():
		for o in O:
			if o.k == "link":
				x = o
				break
	if x.is_empty():
		return "no link contract on the board"
	var r := InfCtr.act_take(sim, int(x.id))
	if r.tone != "good" or x.st != "taken":
		return "the contract was not taken: %s" % r
	var e: Dictionary = InfSim._ent(I, int(x.ent))
	var ns := InfRoads.route(sim, InfRoads.city_node(sim, I.cities[int(e.city)]), InfRoads.ent_node(sim, e), x.net)
	var run := InfRoads.act_run(sim, ns, x.net)
	if run.get("tone", "") == "warn":
		return "the line to order cannot be laid: %s" % run.d
	var cash: float = float(sim.CO.cash)
	sim.co_day_begin()
	if x.st != "done":
		return "the contract is not done with its line laid: %s" % x.get("pt", "")
	if float(sim.CO.cash) - cash < float(x.rew) * .9:
		return "the reward %s was not paid: the cash went %s → %s" % [x.rew, cash, sim.CO.cash]
	if InfCtr.rep(I, int(x.cid)) <= 0:
		return "the done contract did not raise the corporation's name"
	for d in 10:
		sim.co_day_begin()
	# a contract not done: the fine
	var y: Dictionary = {}
	for o in InfCtr.offers(I):
		if o.k in ["utility", "supply", "staff", "join"]:
			y = o
			break
	if y.is_empty():
		return "no contract to fail"
	InfCtr.act_take(sim, int(y.id))
	y.due = int(I.day)   # its days are up
	var c0: float = float(sim.CO.cash)
	sim.co_day_begin()
	if y.st == "done":
		return ""   # it happened to be done already: nothing to fine
	if y.st != "fail":
		return "a contract past its days is not failed"
	if float(I.fin.rev_d) - float(I.fin.upk_d) + c0 - float(sim.CO.cash) < float(y.rew) * InfCtr.FINE * .9:
		return "no fine for a failed contract"
	print("       a contract «%s» paid %s; fares %s so far; a failed one fined %s" % [x.t, Ui.usd(float(x.rew)), Ui.usd(float(I.fin.tot_rev)), Ui.usd(float(y.rew) * InfCtr.FINE)])
	return ""


## the lines carry from whom to whom, as much as their class lets: a water main of the lowest class from a big
## state's pumping station to its biggest town is overloaded — the town gets only a part, the fares come in by the
## kilometre; the main raised to the highest class lets it all through; the town on the network grows
func test_infra_line_capacity() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	var I := InfWorld.of(sim)
	sim.CO.cash = 1e11
	var pump: Dictionary = {}
	for e in I.ents:
		if e.k == "pump" and (pump.is_empty() or float(e.cap) > float(pump.cap)):
			pump = e
	if pump.is_empty():
		return "no pumping station"
	var big: Dictionary = {}
	for ct in I.cities:
		if int(ct.cid) == int(pump.cid) and (big.is_empty() or float(ct.pop) > float(big.pop)):
			big = ct
	var ns := InfRoads.route(sim, InfRoads.city_node(sim, big), InfRoads.ent_node(sim, pump), "water")
	var r := InfRoads.act_run(sim, ns, "water", 0)
	if r.get("tone", "") == "warn":
		return "the water main cannot be laid: %s" % r.d
	for d in 6:
		sim.co_day_begin()
	var L := InfFlow.segs(sim, I, "water")
	if L.is_empty():
		return "no line of the water main"
	var worst := 0.0
	for sg in L:
		worst = maxf(worst, float(InfFlow.seg_info(sim, I, "water", sg).load))
	var th := InfFlow.thr(I, "water", int(big.id))
	if worst <= 1.0 or th >= .99:
		return "the lowest class main is not overloaded (load %d%%, %d%% through) — the pump makes %s a day" % [roundi(worst * 100), roundi(th * 100), roundi(float(pump.cap) * float(pump.f))]
	if float(I.fin.tot_rev) <= 0 or float(big.get("toll", 0.0)) <= 0:
		return "the water that got through brings no fares"
	var fl := InfFlow.seg_flows(sim, I, "water", L[0])
	if fl.is_empty() or fl[0][0] != "water_p":
		return "the main's card does not say it carries drinking water: %s" % [fl]
	var got0: float = float(big.got.get("water_p", 0.0))
	for sg in L:
		InfRoads.act_raise(sim, "water", sg.e, 2)
	for d in 8:
		sim.co_day_begin()
	var th2 := InfFlow.thr(I, "water", int(big.id))
	if th2 < .99:
		return "the main raised to the highest class still lets through %d%%" % roundi(th2 * 100)
	if float(big.got.get("water_p", 0.0)) <= got0 + .01:
		return "the town gets no more water with the main raised: %.2f → %.2f" % [got0, float(big.got.get("water_p", 0.0))]
	for d in 22:
		sim.co_day_begin()
	sim.co_month()
	if float(big.grow) <= 0:
		return "the town on the network does not grow"
	print("       a water main of %d km: %d%% through at the lowest class, %d%% at the highest; drinking water %d%% → %d%%; fares %s a day; the town +%.1f%% a month" % [roundi(float(InfFlow.seg_info(sim, I, "water", L[0]).km)), roundi(th * 100), roundi(th2 * 100), roundi(got0 * 100), roundi(float(big.got.water_p) * 100), Ui.usd(float(I.fin.rev_d)), float(big.grow) * 100])
	return ""
