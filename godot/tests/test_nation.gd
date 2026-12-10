extends RefCounted
## «Країна»: the player governs one state, the bots the rest — their characters and first networks, the
## international roads, the trade along the lines and the embargo that stops it, the war that takes land and the
## peace that keeps it, the cards of decisions.

const TI = preload("res://tests/test_infra.gd")


static func _nat(seed_value: int) -> Sim:
	var sim: Sim = TI._game(seed_value)
	InfGov.init(sim, "free", "econ")
	return sim


static func _days(sim: Sim, n: int) -> void:
	for d in n:
		sim.co_day_begin()


func test_nation_start() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _nat(777)
	var G := InfGov.of(sim)
	var I := InfWorld.of(sim)
	var c0 := InfGov.me(sim)
	if c0 < 0 or not G.st.has(c0):
		return "no player's state"
	for c in G.st:
		if not InfGov.PERS.has(String(G.st[c].pers)):
			return "state %d has no character" % c
	var own := {}
	for kind in I.get("sown", {}):
		for ek in I.sown[kind]:
			own[int(I.sown[kind][ek])] = true
	if own.size() < 10:
		return "only %d states built lines at the start" % own.size()
	# the international roads: a road stretch on each side of a border between two neighbours
	var cross := 0
	for ek in I.sown.get("road", {}):
		var ab: Array = InfFlow.ends(String(ek))
		var sa := InfGov.node_state(sim, ab[0])
		var sb := InfGov.node_state(sim, ab[1])
		if sa >= 0 and sb >= 0 and sa != sb:
			cross += 1
	if cross < 5:
		return "only %d road stretches cross a border" % cross
	if G.tr.is_empty():
		return "no trade treaty between neighbours at the start"
	if InfGov.cash(sim, c0) <= 0 or InfGov.revenue(sim, c0) <= 0:
		return "the player's state starts without money or revenue"
	return ""


func test_nation_embargo_stops_trade() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _nat(777)
	var G := InfGov.of(sim)
	var c0 := InfGov.me(sim)
	_days(sim, 16)
	# the bots' biggest trade
	var best := ""
	for k in G.td:
		var ab: PackedStringArray = String(k).split(">")
		if int(ab[0]) == c0 or int(ab[1]) == c0:
			continue
		if best == "" or float(G.td[k]) > float(G.td[best]):
			best = k
	if best == "":
		return "no trade between the states after 16 days"
	var a := int(best.split(">")[0])
	var b := int(best.split(">")[1])
	var before := InfDip.trade_with(sim, a, b)
	InfDip.sanction(sim, b, a, "emb", "", true)
	if InfDip.sanctions_on(sim, a).is_empty():
		return "the embargo was not laid"
	_days(sim, 16)
	var after := InfDip.trade_with(sim, a, b)
	if after > before * .4:
		return "the embargo did not stop the trade: $%d → $%d a day" % [roundi(before), roundi(after)]
	return ""


func test_nation_war_and_peace() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _nat(777)
	var G := InfGov.of(sim)
	var c0 := InfGov.me(sim)
	var a := -1
	var b := -1
	for x in G.st:
		if x == c0:
			continue
		for y in G.st:
			if y != c0 and y != x and InfWar.has_front(sim, x, y):
				a = x
				b = y
				break
		if a >= 0:
			break
	if a < 0:
		return "no two neighbouring bots"
	InfWar.declare(sim, a, b)
	if not InfWar.at_war(sim, a, b):
		return "the war was not declared"
	InfGov.S(sim, a).army = float(InfGov.S(sim, b).army) * 8.0 + 50.0
	for m in 2:
		InfWar.month(sim)
	var held := 0
	for t in G.occ:
		if int(G.occ[t]) == a and InfGov.owner(sim, int(t)) == b:
			held += 1
	if held == 0:
		return "a far stronger army took no land in two months"
	var w: Variant = null
	for x in G.wars:
		if (int(x.a) == a and int(x.b) == b):
			w = x
	if w == null:
		return "the war ended by itself"
	InfWar.end(sim, w, "annex")
	if InfWar.at_war(sim, a, b):
		return "the peace did not end the war"
	var ann := 0
	for t in G.ann:
		if int(G.ann[t]) == a and InfGov.owner(sim, int(t)) == a:
			ann += 1
	if ann == 0:
		return "the annexed land did not pass to the winner"
	return ""


func test_nation_cards() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _nat(777)
	var G := InfGov.of(sim)
	var c0 := InfGov.me(sim)
	var c := -1
	for x in G.st:
		if x != c0 and not InfDip.has_tr(sim, c0, x, "nap"):
			c = x
			break
	InfOps.offer(sim, c, "nap")
	if G.cards.size() != 1:
		return "the offer made no card"
	InfOps.act_card(sim, int(G.cards[0].id), 0)
	if not G.cards.is_empty() or not InfDip.has_tr(sim, c0, c, "nap"):
		return "the card's first choice did not sign the treaty"
	# an unanswered card takes its last choice when its time runs out
	InfOps.offer(sim, c, "trade" if not InfDip.has_tr(sim, c0, c, "trade") else "build")
	G.cards[0].until = int(InfWorld.of(sim).day)
	_days(sim, 2)
	if not G.cards.is_empty():
		return "an expired card stayed"
	return ""


## each state starts with its legacy networks: its towns joined by roads, passenger routes and a grid, its works
## near a town joined to it — most of them work from the first month; «Ресурси країни» shows why the rest do not
func test_nation_legacy_and_resources() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _nat(777)
	var I := InfWorld.of(sim)
	var c0 := InfGov.me(sim)
	for kind in ["road", "power", "pass"]:
		if InfRoads.edges(I, kind).is_empty():
			return "the player's state starts with no %s lines" % kind
	var near := 0
	var linked := 0
	for e in I.ents:
		if e.get("in", false) or e.k == "oil_rig":
			continue
		var ct: int = InfWorld.near_city(I, float(e.x), float(e.z), int(e.cid))
		if ct < 0 or InfWorld.dist_km(float(e.x), float(e.z), float(I.cities[ct].x), float(I.cities[ct].z)) > InfAI.LEG_KM * .8:
			continue
		near += 1
		if int(e.g) >= 0:
			linked += 1
	if near == 0 or float(linked) / near < .85:
		return "only %d of %d works near a town are on a network at the start" % [linked, near]
	_days(sim, 30)
	var mine: Array = I.ents.filter(func(e): return int(e.cid) == c0)
	var run: int = mine.filter(func(e): return e.st == "ok" or e.st == "short").size()
	if float(run) / maxi(1, mine.size()) < .6:
		return "only %d of the player's %d works run after a month" % [run, mine.size()]
	var w := Windows.new(sim)
	var marks := [0]
	w.acted.connect(func(r): if r.has("inf_mark"): marks[0] += 1)
	for id in ["natRes", "natGov"]:
		var body := VBoxContainer.new()
		w.build(id, body)
		if body.get_child_count() < 3:
			body.free()
			return "%s: only %d parts" % [id, body.get_child_count()]
		if id == "natRes":
			var cs := []
			_buttons(body, cs)
			for c in cs:
				if not c.disabled:
					c.pressed.emit()
		body.free()
	if mine.any(func(e): return e.st != "ok") and marks[0] == 0:
		return "«Ресурси країни» marks nothing on the map"
	InfLayer.mark = []
	return ""


static func _buttons(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is BaseButton:
			out.append(c)
		_buttons(c, out)


## the trade across the borders: the points where the lines cross (open from the start between neighbours), a
## supply deal — its flows first, its price between the treasuries, its month reckoned — and a shut border
## that stops the flows through it; «Торгівля» builds and its buttons work
func test_nation_trade_points_and_deals() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _nat(777)
	var I := InfWorld.of(sim)
	var c0 := InfGov.me(sim)
	_days(sim, 6)
	var rc := InfTrade.reach(sim)
	if rc.is_empty():
		return "the player's lines reach no neighbour across an open point"
	# what crosses from a neighbour to the player by road
	var sp: Dictionary = InfGov.of(sim).get("sp", {})
	var best := ""
	var bv := 0.0
	for k in sp:
		var v: PackedStringArray = String(k).split("|")
		if v[0].ends_with(">%d" % c0) and InfSim.net_of(v[1]) == "road" and float(sp[k]) > bv:
			bv = float(sp[k])
			best = String(k)
	if best == "":
		return "nothing comes to the player across a border (spot %d)" % sp.size()
	var s := int(best.split(">")[0])
	var r := best.split("|")[1]
	var mk: float = float(I.price[r])
	var cash0: float = InfGov.cash(sim, s)
	var d := InfTrade.sign_deal(sim, s, c0, r, bv * .5, mk * 1.2, 6)
	_days(sim, 4)
	if float(d.got) <= 0:
		return "the deal got nothing delivered in 4 days"
	if InfGov.cash(sim, s) <= cash0:
		return "the seller got nothing over the market's price"
	_days(sim, 26)
	InfSim.month(sim)
	if int(d.m) != 5 or not InfTrade.mine(sim).has(d):
		return "the deal's month was not reckoned (%d months left)" % int(d.m)
	# shut the border with the seller: nothing of r comes from it any more
	InfTrade.act_point(sim, s, "", false)
	_days(sim, 4)
	var tdr: Dictionary = I.get("fl_last", {}).get("tdr", {})
	var tdt: Dictionary = I.get("fl_last", {}).get("tdt", {})
	for k in tdr:
		if String(k).begins_with("%d>%d|" % [s, c0]) and float(tdr[k]) > 0:
			if tdt.keys().any(func(x): return String(x).ends_with("|" + String(k))):
				continue   # round through a third state's lines: the bypass (its transit fee), not the shut border
			return "a shut border still lets %s through" % k
	InfTrade.act_point(sim, s, "", true)
	var w := Windows.new(sim)
	var body := VBoxContainer.new()
	w.build("natTrade", body)
	if body.get_child_count() < 4:
		body.free()
		return "«Торгівля»: only %d parts" % body.get_child_count()
	var cs := []
	_buttons(body, cs)
	for c in cs:
		if not c.disabled and c.text != "Розірвати":
			c.pressed.emit()
	body.free()
	var again := VBoxContainer.new()
	w.build("natTrade", again)
	again.free()
	return ""


## the transit: a flow between two states along a third's lines pays that third its fee (the buyer pays: the
## money only moves); the player's fee set to nothing takes nothing; a dear transit sends the ways round
func test_nation_transit() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _nat(777)
	var I := InfWorld.of(sim)
	_days(sim, 8)
	var L: Dictionary = I.get("fl_last", {})
	var got := 0.0
	var paid := 0.0
	for o in L.get("trn", {}):
		got += float(L.trn[o])
	for c in L.get("trc", {}):
		paid += float(L.trc[c])
	if got <= 0:
		return "no state took a transit fee"
	if absf(got - paid) > got * 1e-6:
		return "the transit fees taken (%.0f) and paid (%.0f) differ" % [got, paid]
	# the player's fees to nothing: its lines take nothing of the transit
	var c0 := InfGov.me(sim)
	for kind in InfTrade.KINDS:
		InfTrade.act_tf(sim, kind, 0.0)
	_days(sim, 3)
	if float(I.fl_last.get("trn", {}).get(c0, 0.0)) > 0:
		return "the player's lines take a fee set to nothing"
	# a state's fee: the ways from its neighbours count its lines longer
	var o := -1
	for c in InfGov.of(sim).st:
		if c != c0 and InfTrade.tf_base(sim, c, "road") > 0:
			o = c
			break
	if InfTrade.route_k(sim, "road", -1).get(o, 1.0) <= 1.0:
		return "a state's fee does not weigh on the ways"
	return ""


## a line laid is a project: built in days of materials, the work paid at once; undone in full; the window; the
## scenario's tasks; the season's weight on the heat
func test_nation_build() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _nat(777)
	var I := InfWorld.of(sim)
	var c0 := InfGov.me(sim)
	_days(sim, 3)
	var cts: Array = I.cities.filter(func(ct): return int(ct.cid) == c0)
	var nodes := []
	for i in range(1, cts.size()):
		var ns: Array = InfRoads.route(sim, InfRoads.city_node(sim, cts[0]), InfRoads.city_node(sim, cts[i]), "gas")
		if ns.size() >= 4 and int(InfRoads.check(sim, ns, "gas")[0]) >= 3 and InfRoads.check(sim, ns, "gas")[3] == "":
			nodes = ns
			break
	if nodes.is_empty():
		return "no gas main to lay between the player's towns"
	var ck := InfRoads.check(sim, nodes, "gas")
	var cash0 := float(sim.CO.cash)
	var r := InfRoads.act_run(sim, nodes, "gas")
	if r.tone != "good":
		return "the run was not ordered: %s" % r
	var E := InfRoads.edges(I, "gas")
	for ek in r.new:
		if E.has(ek):
			return "a side ordered is there at once"
	if absf(cash0 - float(sim.CO.cash) - float(ck[2]) * (1.0 - InfBuild.MAT_SH)) > 1.0:
		return "the work paid (%.0f) is not half the price (%.0f)" % [cash0 - float(sim.CO.cash), float(ck[2])]
	if InfBuild.of_state(sim, c0).size() != 1:
		return "no project in the queue"
	if InfRoads.check(sim, nodes, "gas")[3] != "Тут вона вже будується":
		return "the sides being built may be ordered again"
	InfRoads.act_undo(sim, "gas", r.new, r.up)
	if InfBuild.of_state(sim, c0).size() != 0 or absf(float(sim.CO.cash) - cash0) > 1.0:
		return "the undo left the project or the money"
	r = InfRoads.act_run(sim, nodes, "gas")
	var P: Dictionary = InfBuild.of_state(sim, c0)[0]
	# no materials and no import: the site stands
	var G := InfGov.of(sim)
	G.bimp = false
	for k in I.m:
		if InfGov.cid_of(I, int(k) % InfSim.KM_) == c0:
			I.m[k]["steel"] = 0.0
			I.m[k]["cement"] = 0.0
	InfBuild.day(sim)
	if float(P.prog) > 0 or String(P.why) != "mat":
		return "the site went on with no steel (%.3f, %s)" % [float(P.prog), P.why]
	G.bimp = true
	var days := int(P.days)
	var w := Windows.new(sim)
	var body := VBoxContainer.new()
	w.build("natBuild", body)
	var parts := body.get_child_count()
	body.free()
	if parts < 4:
		return "«Будівництво»: only %d parts" % parts
	for d in days * 3 + 30:
		sim.co_day_begin()
		if d % 30 == 29:
			InfSim.month(sim)
		if not InfBuild.find(sim, int(P.id)).is_empty() and d < days / 2 and float(P.prog) >= 1.0:
			return "built in under half its days"
		if InfBuild.find(sim, int(P.id)).is_empty():
			break
	if not InfBuild.find(sim, int(P.id)).is_empty():
		return "not built in %d days (%.0f%%, %s)" % [days * 3 + 30, float(P.prog) * 100.0, P.why]
	for ek in r.new:
		if not E.has(ek):
			return "a side built is not laid"
	if float(P.got.get("steel", 0.0)) < float(P.need.steel) * .99:
		return "built of %.0f of %.0f t of steel" % [float(P.got.get("steel", 0.0)), float(P.need.steel)]
	if float(P.mat_v) <= 0:
		return "the materials cost nothing"
	var T: Dictionary = InfGov.tasks(sim).filter(func(t): return t.id == "build")[0]
	if float(InfGov.task_state(sim, T)[0]) <= 0:
		return "the build task does not count the line"
	if absf(InfSim.sea_k(I, c0, "heat") - float(I.nat[c0].heat)) > 1e-9 or InfSim.sea_k(I, c0, "steel") != 1.0:
		return "the season's weight is wrong"
	return ""


## the regions: every land triangle in one of its state's, a few in a big state, each named, its borders on the map
func test_nation_regions() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _nat(777)
	var R := InfReg.of(sim)
	var sql: PackedInt32Array = sim.world_d.sql
	for t in sql.size():
		var r: int = R.t[t]
		if (sql[t] >= 0) != (r >= 0):
			return "triangle %d: land %s, region %d" % [t, sql[t] >= 0, r]
		if r >= 0 and int(R.r[r].c) != sql[t]:
			return "triangle %d of state %d in a region of state %d" % [t, sql[t], int(R.r[r].c)]
	var by := {}
	for r in R.r:
		by[int(r.c)] = int(by.get(int(r.c), 0)) + 1
		if int(r.city) >= 0 and String(r.name) == "":
			return "a region with no name"
	var I := InfWorld.of(sim)
	var big := 0
	for c in by:
		if I.cities.filter(func(ct): return int(ct.cid) == int(c)).size() >= 9:
			big += 1
			if int(by[c]) < 3:
				return "state %d with many towns has %d regions" % [c, by[c]]
	if big == 0 or R.segs.is_empty():
		return "no region borders"
	# a region's centre town is in its own region
	for r in R.r:
		if int(r.city) >= 0:
			var ct: Dictionary = I.cities[int(r.city)]
			if InfReg.at(sim, float(ct.x), float(ct.z)) != int(r.id):
				return "%s is not in its own region" % ct.name
	if InfReg.adj("Веренбург") != "Веренбурзька область" or InfReg.adj("Хмелополь") != "Хмелопольська область" or InfReg.adj("Сенія") != "Сенійська область":
		return "region names: %s, %s, %s" % [InfReg.adj("Веренбург"), InfReg.adj("Хмелополь"), InfReg.adj("Сенія")]
	return ""


func test_nation_blank_start() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim: Sim = TI._game(777, true)
	var I := InfWorld.of(sim)
	if not InfEnt.on(I):
		return "«Країна» does not start from scratch"
	if not I.ents.is_empty():
		return "%d works at the start" % I.ents.size()
	for kind in I.get("sown", {}):
		if not I.sown[kind].is_empty():
			return "lines of %s at the start" % kind
	# a deposit lies in a zone of its own resource
	if I.deps.size() < 50:
		return "only %d deposits" % I.deps.size()
	for d in I.deps:
		if InfZone.at(sim, int(d.t)) != String(d.r):
			return "a deposit of %s in the zone «%s»" % [d.r, InfZone.at(sim, int(d.t))]
	InfGov.init(sim, "free", "econ")
	var G := InfGov.of(sim)
	var c0 := InfGov.me(sim)
	if I.ents.any(func(e): return int(e.cid) == c0) or InfGov.cash(sim, c0) < 10e6:
		return "the player starts with works or without money"
	if G.bq.is_empty():
		return "the bots ordered nothing at the start"
	# the player's orders: a works in a town, one on a deposit
	var cts: Array = I.cities.filter(func(ct): return int(ct.cid) == c0)
	cts.sort_custom(func(a, b): return float(a.pop) > float(b.pop))
	var r1 := InfEnt.order(sim, c0, "solar", int(cts[0].id))
	if String(r1.get("tone", "")) != "good":
		return "a solar plant in the capital: %s" % r1.get("d", "")
	var dep := -1
	for d in I.deps:
		if InfEnt.err_dep(sim, c0, d, "forestry") == "":
			dep = int(d.id)
			break
	if dep < 0 or String(InfEnt.order(sim, c0, "forestry", -1, dep).get("tone", "")) != "good":
		return "no forestry on the player's deposits"
	if String(InfEnt.order(sim, c0, "solar", int(cts[0].id)).get("tone", "")) == "good":
		return "a second solar plant ordered in the same town"
	for d in 60:
		sim.co_day_begin()
		if d % 30 == 29:
			InfSim.month(sim)
	var mine: Array = I.ents.filter(func(e): return int(e.cid) == c0)
	var sol: Array = mine.filter(func(e): return e.k == "solar")
	var fo: Array = mine.filter(func(e): return e.k == "forestry")
	if sol.is_empty() or fo.is_empty():
		return "the orders did not become works: %s" % [mine.map(func(e): return e.k)]
	if not sol[0].get("in") or sol[0].get("at") or not fo[0].get("at") or int(I.deps[dep].ent) != int(fo[0].id):
		return "the works are not in their town or on their deposit"
	if I.ents.filter(func(e): return int(e.cid) != c0).size() < 10:
		return "the bots built only %d works in two months" % I.ents.filter(func(e): return int(e.cid) != c0).size()
	# an improvement costs experience
	var e0: Dictionary = sol[0]
	InfGov.S(sim, c0).xp = 0.0
	if String(InfEnt.order_up(sim, c0, int(e0.id)).get("t", "")) != "Бракує досвіду":
		return "an improvement without experience"
	var need: float = float(InfEnt.up_of(e0)[2])
	InfGov.S(sim, c0).xp = need + 5.0
	InfGov.add_cash(sim, c0, 50e6)
	if String(InfEnt.order_up(sim, c0, int(e0.id)).get("tone", "")) != "good" or absf(InfEnt.xp(sim, c0) - 5.0) > .01:
		return "the improvement did not spend its points"
	for d in 90:
		sim.co_day_begin()
	if int(e0.get("lvl", 1)) != 2:
		return "the works is still at level %d" % int(e0.get("lvl", 1))
	return ""
