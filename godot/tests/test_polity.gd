extends RefCounted
## «Держава»: every state's picture, nobody self-sufficient, and the budget's split moves the country.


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
	PolEcon.init(sim)
	PolDip.init(sim)
	PolWar.init(sim)
	PolTech.init(sim)
	PolEvents.init(sim)
	PolProd.init(sim)
	return sim


func test_states_have_a_full_picture() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	var specs := {}
	for cid in sim.states.size():
		var S := Polity.of(sim, cid)
		if S.is_empty():
			return "state %d has no picture" % cid
		var missing: int = S.dep.filter(func(d): return d <= 0).size()
		if missing < Polity.MIN_MISSING:
			return "%s lacks only %d resources: it makes nearly everything" % [sim.states[cid].name, missing]
		if S.dep[int(S.main)] <= 0:
			return "%s: its main resource is one it has none of" % sim.states[cid].name
		if Polity.budget(S) <= 0 or Polity.influence(S) <= 0 or Polity.geo(sim)[cid].tri <= 0:
			return "%s: a budget, influence or territory of nothing" % sim.states[cid].name
		specs[S.spec] = specs.get(S.spec, 0) + 1
	if specs.size() < 3:
		return "the states are all alike: %s" % specs
	print("       %d states; specialisations %s" % [sim.states.size(), specs])
	return ""


func test_budget_moves_the_country() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var a := _game(303)
	var b := _game(303)
	var me: int = int(a.CO.pol.me)
	# one spends on roads and schools, the other on the army only
	Polity.act_alloc(a, {"def": .05, "med": .15, "edu": .25, "inf": .3, "soc": .15})
	Polity.act_alloc(b, {"def": .6, "med": .3, "edu": .02, "inf": .02, "soc": .3})   # 124%: over the budget, mostly the army
	for m in 24:
		Polity.month(a)
		Polity.month(b)
		PolWar.month(a)   # the army: its strength from the defence money
		PolWar.month(b)
	var A := Polity.of(a, me)
	var B := Polity.of(b, me)
	if not (A.gdp > B.gdp and A.unemp < B.unemp and A.mil < B.mil and A.tech > B.tech):
		return "2 years of roads and schools against the army alone: GDP %d / %d, jobless %.1f / %.1f, stability %d / %d, army %d / %d" % [A.gdp, B.gdp, A.unemp, B.unemp, A.stab, B.stab, A.mil, B.mil]
	if B.treasury >= A.treasury and B.debt <= A.debt:
		return "an overspent budget costs nothing"
	print("       2 years: GDP %d vs %d, jobless %.1f%% vs %.1f%%, stability %d%% vs %d%%" % [A.gdp, B.gdp, A.unemp, B.unemp, A.stab, B.stab])
	return ""


## a year of the economy: plants make goods, the market trades them, prices move, nobody runs on nothing
func test_economy_runs_a_year() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	var ec: Dictionary = sim.CO.pol.ec
	for m in 12:
		PolEcon.month(sim)
		Polity.month(sim)
	var traded := 0.0
	var moved := 0
	var ents := 0
	for cid in ec.st:
		var E: Dictionary = ec.st[cid]
		ents += E.ents.size()
		for g in E.bal:
			traded += E.bal[g].get("im", 0.0)
		for g in E.stock:
			if E.stock[g] < -1e-3:
				return "%s: a stock below nothing (%s %.2f)" % [sim.states[int(cid)].name, g, E.stock[g]]
	for g in PolEcon.ORDER:
		if absf(ec.price[g] / PolEcon.GOODS[g].p - 1.0) > .02:
			moved += 1
	if ents < sim.states.size() * 3:
		return "only %d enterprises in the world" % ents
	if traded <= 0:
		return "nothing traded in a year"
	if moved < 3:
		return "the prices did not move: %d of %d" % [moved, PolEcon.ORDER.size()]
	var me := PolEcon.me_ec(sim)
	print("       a year: %d enterprises, %d prices moved; the player: %d plants, freight %d of %d kt, trade %+.0f $M" % [ents, moved, me.ents.size(), me.freight, me.cap, me.trade])
	return ""


## the player builds where the land allows, and an embargo cuts the trade with that country
func test_player_builds_and_embargoes() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(303)
	var S := Polity.of(sim, int(sim.CO.pol.me))
	S.treasury = 100.0
	var n0: int = PolEcon.me_ec(sim).ents.size()
	if PolEcon.act_build(sim, "refinery").tone != "good" or PolEcon.me_ec(sim).ents.size() != n0 + 1:
		return "a refinery not built"
	var none := ""
	for t in PolEcon.ENT:
		var raw: Variant = PolEcon.GOODS[PolEcon.ENT[t].out].get("raw")
		if raw != null and S.dep[Polity._ri(raw)] <= 0:
			none = t
			break
	if none != "" and PolEcon.act_build(sim, none).tone == "good":
		return "a mine built where there is no deposit"
	if PolEcon.act_upgrade(sim, 0).tone != "good" or PolEcon.me_ec(sim).ents[0].lvl < 2:
		return "no upgrade"
	return ""


## diplomacy: the world signs treaties among itself, offers some to the player, blocs form and vote; a treaty
## broken costs the player trust everywhere; free trade spares the duties, a loan is paid back
func test_diplomacy_and_blocs() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(512)
	var me: int = int(sim.CO.pol.me)
	var dip: Dictionary = sim.CO.pol.dip
	var offers := 0
	for i in 24:
		var n0: int = dip.offers.size()
		sim.co_month()
		offers += maxi(0, dip.offers.size() - n0)
	if dip.treaties.size() < 5:
		return "the world signed only %d treaties in 2 years" % dip.treaties.size()
	if offers > 0:   # the player's young country gets no offers for now (it starts from nothing)
		return "the world made offers to a country of one settlement"
	# the player: the friendliest neighbour takes a non-aggression pact (a sure one forced by the relations)
	var best := -1
	for c in sim.states.size():
		if c != me and not PolDip.has_treaty(sim, me, c, "nap") and (best < 0 or PolDip.rel(sim, me, c) > PolDip.rel(sim, me, best)):
			best = c
	dip.rel[PolDip._k(me, best)] = 90.0
	var r := {}
	for i in 6:
		r = PolDip.act_propose(sim, best, "nap", 24)
		if r.tone == "good":
			break
	if not PolDip.has_treaty(sim, me, best, "nap"):
		return "a pact with a friend was never signed"
	var tr0 := PolDip.trust(sim, me)
	var id: int = PolDip.partners(sim, me, "nap").size()
	for t in dip.treaties:
		if t.kind == "nap" and (t.a == me or t.b == me):
			id = t.id
	PolDip.act_break(sim, id)
	if PolDip.trust(sim, me) >= tr0 or PolDip.has_treaty(sim, me, best, "nap"):
		return "breaking a pact cost nothing"
	# a loan: the money comes now, the payments go back with interest
	var lender := (best + 1) % sim.states.size()
	if lender == me:
		lender = (lender + 1) % sim.states.size()
	Polity.of(sim, lender).treasury += 50.0
	var S := Polity.of(sim, me)
	var t0: float = S.treasury
	var L := PolDip.make(sim, me, lender, "loan", 12, {"amt": 6.0})
	if absf(S.treasury - t0 - 6.0) > .01 or L.terms.pay * 12 <= 6.0:
		return "the loan: no money or no interest"
	# a bloc of the player's: invited state voted in by the members' relations, sanctions become an embargo
	PolDip.act_leave(sim)
	PolDip.act_create(sim, "Тестовий союз", "econ")
	var A: Dictionary = PolDip.ally_of(sim, me)
	if A == null or A.leader != me:
		return "no bloc created"
	PolDip.act_vote_open(sim, A.id, "sanction", best)
	PolDip.act_vote(sim, A.id, 0, "yes")
	sim.co_month()
	if not PolDip.sanctioned(sim).has(best):
		return "the player's own vote for sanctions did not pass"
	print("       2 years: %d treaties, %d blocs, %d offers to the player; trust after a breach %d (was %d)" % [dip.treaties.size(), dip.allies.size(), offers, PolDip.trust(sim, me), tr0])
	return ""


## the armies and the wars: the world goes to war now and then and makes peace; the player's strong army
## takes the border land of a weak neighbour along the front, and the peace of the claim annexes it
func test_armies_and_wars() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	var me: int = int(sim.CO.pol.me)
	var W: Dictionary = sim.CO.pol.war
	var p0 := PolWar.power(sim, me)
	if p0 <= 0 or PolWar.army(sim, me).units.is_empty():
		return "no army"
	var t0 := Time.get_ticks_msec()
	var wars := 0
	var seen := {}
	for i in 48:
		sim.co_month()
		for w in W.wars:
			if not seen.has(w.id):
				seen[w.id] = true
				wars += 1
	var ms := (Time.get_ticks_msec() - t0) / 48.0
	var ended: int = wars - W.wars.size()
	# the player: the weakest neighbour, an army five times as strong, a claim
	var nbs: Array = Array(Polity.geo(sim)[me].neighbors).filter(func(c): return PolWar.at_war(sim, me, c) == null and PolWar._defenders(sim, me, c).is_empty())
	if nbs.is_empty():
		return "no neighbour to fight"
	nbs.sort_custom(func(a, b): return PolWar.power(sim, a) < PolWar.power(sim, b))
	var b: int = nbs[0]
	for k in ["truce", "peace", "nap"]:
		while PolDip.has_treaty(sim, me, b, k):
			PolDip.breach(sim, me, b, k)
	var A := PolWar.army(sim, me)
	var E := PolEcon.me_ec(sim)
	E.stock.fuel += 1e6   # no shortage of fuel and food: the army fully supplied
	E.stock.food += 1e6
	var boost := maxf(6.0, 3.0 * PolWar.power(sim, b) / maxf(1.0, PolWar.power(sim, me)))   # three times the target
	for u in A.units:
		u.men *= boost
		u.eq *= boost
		u.exp = .6
	var r := PolWar.act_declare(sim, b, "claim")
	var w: Variant = PolWar.at_war(sim, me, b)
	if w == null:
		return "no war declared: %s" % r.get("d", "")
	if w.target.is_empty():
		return "a claim with no land"
	for i in 6:
		sim.co_month()
		if PolWar.war(sim, w.id) == null:
			break
	var held := 0
	for t in w.target:
		if int(W.occ.get(t, -1)) == me:
			held += 1
	if held == 0 and PolWar.war(sim, w.id) != null:
		return "a strong army took nothing in 6 months (score %d)" % PolWar.score(sim, w)
	if PolWar.war(sim, w.id) != null:
		var n0: int = W.ann.size()
		PolWar._settle(sim, w, me, "goal")
		if W.ann.size() <= n0:
			return "the peace of a claim annexed nothing"
	if PolWar.war(sim, w.id) != null:
		return "the war did not end"
	print("       4 years: %d wars (%d ended), %.0f ms a month; the player's claim: %d of %d triangles held, %d annexed in all" % [wars, ended, ms, held, w.target.size(), W.ann.size()])
	return ""


## the world's events: the news comes in its categories — a crisis where the debt has outgrown the economy
func test_world_events() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(512)
	var me: int = int(sim.CO.pol.me)
	var other := (me + 1) % sim.states.size()
	var S := Polity.of(sim, other)
	S.debt = S.gdp * 1.5   # a debt over the economy: a crisis is coming
	for i in 36:
		sim.co_month()
	var cats := {}
	for x in sim.CO.pol.feed:
		cats[x.cat] = int(cats.get(x.cat, 0)) + 1
	if cats.size() < 3:
		return "the news of only %s" % str(cats)
	if not sim.CO.pol.feed.any(func(x): return x.t.begins_with("Фінансова криза") and x.t.ends_with(sim.states[other].name)):
		return "no crisis with a debt of 150% of GDP"
	if sim.CO.pol.feed.any(func(x): return x.t.ends_with(sim.states[me].name) and (x.t.begins_with("Фінансова криза") or x.t.begins_with("Епідемія"))):
		return "the player's young country got the world's crises"
	print("       3 years of news %s" % str(cats))
	return ""


## from nothing: one settlement of 100, the tree's first diamonds, lumberjacks joined to a forest by a road laid
## by hand (and not before the road), the people growing with food, houses and order
func test_settlement_from_nothing() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	PolEcon.blank_start(sim)
	var me: int = int(sim.CO.pol.me)
	var P := PolProd.of(sim)
	if P.towns.size() > 0 or not P.edges.is_empty():
		return "the land does not start empty"
	var tid := PolProd.first_town(sim, "Перше")
	var t: Variant = PolProd.town(sim, tid)
	if t == null or int(t.pop) != 100 or not PolProd.node_mine(sim, Vector2i(t.i, t.j)):
		return "no first settlement of 100 on the player's land"
	if PolProd.act_found(sim, Vector2i(t.i + 6, t.j), "Друге").has("town"):
		return "a second settlement with no craft"
	if PolProd.quick_build(sim, tid, "claypit").tone == "good":
		return "a clay pit before carrying by hand"
	P.stock.food = 5.0
	if PolProd.quick_build(sim, tid, "woodcut").tone == "good":
		return "lumberjacks crafted with empty stores"
	P.stock.food = 300.0
	for i in 60:   # the points of the first days
		sim.co_day_begin()
	P.stock.wood = 80.0
	if PolTech.act_research(sim, "1ind3").tone == "good":
		return "a diamond opened out of its order"
	if PolTech.act_research(sim, "1ind1").tone != "good":
		return "the stone tools not researched (%.1f points)" % PolTech.st(sim).pts
	var r0 := PolProd.quick_build(sim, tid, "woodcut")
	if r0.tone != "good":
		return "no lumberjacks crafted: %s" % r0.d
	if PolProd.craft(sim, PolProd.build_key(tid, "woodcut"), 5).size() != 5 or PolProd.recipe(PolProd.FAC.woodcut.recipe, 5).size() != 7 or PolProd.recipe(PolProd.FAC.woodcut.recipe, 8).size() != 9:
		return "the cells of the craft are not 5 / 7 / 9"
	var wc: Dictionary = P.facs.filter(func(f): return f.k == "woodcut")[0]
	var ds: Array = P.deps.filter(func(d): return d.cid == me and d.r == "wood")
	ds.sort_custom(func(a, b): return Vector2(a.x - t.x, a.z - t.z).length() < Vector2(b.x - t.x, b.z - t.z).length())
	var d: Dictionary = ds[0]
	if PolProd.act_link(sim, d.id, wc.id).tone == "good":
		return "a deposit joined with no road"
	# a road goes along the triangles' sides or half of one: from a corner the squares' sides and the halves of
	# their diagonals, from a square's centre the halves to its corners; a deposit stands in its square's centre
	var tn := PolProd.town_rnode(t)
	var nb := PolProd.nbrs(sim, tn)
	if nb.size() != 8 or not nb.has(tn + Vector2i(2, 0)) or not nb.has(tn + Vector2i(1, 1)) or nb.has(tn + Vector2i(2, 2)):
		return "the steps of the roads from a corner: %s" % [nb]
	if PolProd.nbrs(sim, tn + Vector2i(1, 1)).size() != 4:
		return "the steps of the roads from a square's centre"
	if PolProd.run_check(sim, [tn, tn + Vector2i(2, 2)])[2] == "" or PolProd.run_check(sim, [tn, tn + Vector2i(4, 0)])[2] == "":
		return "a road jumped over a node"
	var dn := PolProd.dep_node(sim, d)
	if PolProd.rnode_xz(sim, dn).distance_to(Vector2(d.x, d.z)) > .001 or dn.x % 2 == 0 or dn.y % 2 == 0:
		return "the deposit is not in its square's centre"
	var wy := PolProd.way_to(sim, tn, tn + Vector2i(-7, 3))
	if wy[wy.size() - 1] != tn + Vector2i(-7, 3) or range(1, wy.size()).any(func(i): return not PolProd.is_step(sim, wy[i - 1], wy[i])):
		return "the way to the pointer is not along the sides: %s" % [wy]
	P.stock.wood = 200.0
	var way := PolProd.lattice_path(sim, tn, dn)
	if way.size() < 2:
		return "no way along the lattice to the forest"
	for i in range(1, way.size()):
		var r := PolProd.act_run(sim, [way[i - 1], way[i]])
		if r.tone == "warn":
			return "the road not laid: %s" % r.d
	if PolProd.act_link(sim, d.id, wc.id).tone != "good":
		return "the forest not joined after the road"
	var line: Dictionary = P.links[0]
	var w0: float = P.stock.wood
	for i in 60:
		sim.co_day_begin()
	if P.stock.wood <= w0:
		return "no wood from the lumberjacks"
	var p0 := PolProd.population(sim)
	# order and houses: the people grow to what the land feeds
	for id in ["1en1", "1mil1", "1soc1"]:   # order and huts
		PolTech.st(sim).pts = 999.0
		P.stock.food = 999.0
		PolTech.act_research(sim, id)
	P.stock.clay = 50.0
	P.stock.rope = 20.0
	PolProd.quick_build(sim, tid, "house")
	for i in 120:
		sim.co_day_begin()
	var p1 := PolProd.population(sim)
	if p1 <= p0 + 20:
		return "the people did not grow (%d → %d)" % [p0, p1]
	if PolTech.advance_why(sim) == "":
		return "the next era open too early"
	print("       a settlement of %d, a road of %d steps, wood %d → %d, people %d → %d" % [100, line.p.size() / 2 - 1, w0, P.stock.wood, p0, p1])
	return ""


## from scratch: no plants and little money anywhere; the AI builds its economy and the world holds together
func test_world_from_scratch() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(512)
	PolEcon.blank_start(sim)
	var ec: Dictionary = sim.CO.pol.ec
	for c in ec.st:
		if ec.st[c].ents.size() > 0:
			return "a country starts with plants"
	if PolProd.of(sim).towns.size() > 0 or PolProd.of(sim).edges.size() > 0:
		return "the map starts with towns or roads"
	for i in 24:
		sim.co_month()
	var ents := 0
	var stab := 0.0
	for c in ec.st:
		ents += ec.st[c].ents.size()
		stab += Polity.of(sim, int(c)).stab
	stab /= ec.st.size()
	if ents < ec.st.size() * 2:
		return "the AI built only %d plants in 2 years" % ents
	if stab < 30:
		return "the world fell apart: stability %d" % stab
	print("       from scratch, 2 years: %d AI plants, average stability %d" % [ents, stab])
	return ""
