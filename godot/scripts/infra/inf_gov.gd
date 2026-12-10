class_name InfGov
extends RefCounted
## «Країна»: «Інфраструктура» played as a state. The player is the government of one country and the builder
## of its networks at once; every other state is a bot with a character of its own that builds its own lines,
## trades, signs and breaks treaties, sanctions and goes to war. Everything rests on the economy of InfSim:
## a state's revenue is the tax on what its enterprises make (and the fares of its lines, the duties on its
## imports), its people's stability follows how they live (InfSim's provision of the towns), its army eats
## the fuel and the food its networks bring. The parts:
##   InfGov — the states' budgets, armies, stability, the goals and the scenarios, the map's layers (this);
##   InfDip — relations, treaties, blocs, sanctions, the trade along the lines (what may pass where);
##   InfAI  — the bots: their characters, their aims, the lines they build;
##   InfWar — the wars: fronts on the triangles of the map, occupation, supply, strikes on the networks;
##   InfOps — intelligence and pressure without war, the world's events and the decision cards.
## The state lives in InfWorld.of(sim).gov (saved with the game).

## the characters of the bots: [name, icon, what drives it]
const PERS := {
	"agr": ["Агресор", "swords", "Нарощує армію й шукає слабкого сусіда з ресурсами, яких бракує йому."],
	"trade": ["Торговець", "trade", "Підписує торговельні угоди, тягне лінії до сусідів, заробляє на транзиті."],
	"iso": ["Ізоляціоніст", "shield", "Будує власні мережі, тримає високі мита, рідко втручається."],
	"ideo": ["Ідеолог", "flag", "Збирає блок однодумців і тисне санкціями на чужих."],
	"client": ["Сателіт", "users", "Тримається за сильного покровителя: його санкції й війни — свої."]}
## the scenarios: [name, what it is]
const SCEN := {
	"free": ["Вільний вибір", "Ваша держава — та, де столиця обраного міста. Світ нейтральний."],
	"small": ["Мала країна між гігантами", "Невелика держава без власної енергетики між двома великими сусідами. Мета — вижити 10 років."],
	"oil": ["Нафтова держава", "Багата на нафту й газ, але сусіди ворожі й заздрісні."],
	"transit": ["Транзитний вузол", "Держава з найбільшою кількістю сусідів між двома блоками: через вас іде їхня торгівля."]}
## the goals: [name, what wins]
const GOALS := {
	"hegemon": ["Гегемон", "Контролювати чверть населення світу."],
	"econ": ["Економіка №1", "Бути першою економікою світу 12 місяців поспіль."],
	"bloc": ["Лідер блоку", "Очолити блок щонайменше з 6 держав."],
	"survive": ["Вижити", "Протриматися 10 років: без перевороту й без втрати столиці."]}
## the scenario's tasks on the way: [name, what is to be done, icon]; done — a reward (TASK_PAY months of the
## revenue, at least TASK_MIN) and the people's trust
const TASKS := {
	"build": ["Будівник", "Збудувати 400 км нових ліній", "road"],
	"energy": ["Енергонезалежність", "Виробляти не менше електрики, ніж споживаєте, 3 місяці поспіль", "bolt"],
	"life": ["Добробут", "Життя в містах — 70%", "home"],
	"deal": ["Надійний партнер", "Мати 2 діючі угоди на постачання", "trade"],
	"transit": ["Транзитний коридор", "Транзитний дохід — $5 млн на місяць", "route"],
	"export": ["Експортер", "Експорт більший за імпорт 3 місяці поспіль", "up"]}
const SCEN_T := {"free": ["build", "life", "deal"], "small": ["energy", "deal", "life"], "oil": ["export", "build", "deal"],
	"transit": ["transit", "build", "deal"]}
const TASK_PAY := 2.0
const TASK_MIN := 20e6
const TASK_STAB := .05
const TAX0 := .15          # the tax on the value made, by default
const ARMY_COST := 400000.0   # $ a month a thousand soldiers (their pay, their equipment's upkeep)
const RECRUIT := 2.0       # a new soldier costs this many months of his upkeep
const DEBT_I := .01        # a month on a debt


static func on(sim: Variant) -> bool:
	return sim != null and not sim.CO.is_empty() and InfWorld.on(sim) and InfWorld.of(sim).has("gov")


static func of(sim: Variant) -> Dictionary:
	return InfWorld.of(sim).get("gov", {})


static func me(sim: Variant) -> int:
	return int(of(sim).get("me", -1))


static func S(sim: Variant, c: int) -> Dictionary:
	return of(sim).st.get(c, {})


static func nm(sim: Variant, c: int) -> String:
	return String(sim.states[c].name) if c >= 0 and c < sim.states.size() else "—"


## a state's money: the player's is the cash of the game
static func cash(sim: Variant, c: int) -> float:
	return float(sim.CO.cash) if c == me(sim) else float(S(sim, c).get("cash", 0.0))


static func add_cash(sim: Variant, c: int, x: float) -> void:
	if c == me(sim):
		sim.CO.cash = float(sim.CO.cash) + x
	elif of(sim).st.has(c):
		S(sim, c).cash = float(S(sim, c).cash) + x


# ====================================================================== the land
## the triangles of each state by the world's owners (cached)
static func tris_by(sim: Variant) -> Dictionary:
	if sim.has_meta("gov_tris"):
		return sim.get_meta("gov_tris")
	var by := {}
	var sql: PackedInt32Array = sim.world_d.sql
	for t in sql.size():
		if sql[t] >= 0:
			if not by.has(sql[t]):
				by[sql[t]] = PackedInt32Array()
			by[sql[t]].append(t)
	sim.set_meta("gov_tris", by)
	return by


## who owns a triangle (annexed: its new owner) and who holds it (occupied: the occupier)
static func owner(sim: Variant, t: int) -> int:
	return int(of(sim).ann.get(t, sim.world_d.sql[t]))


static func ctrl(sim: Variant, t: int) -> int:
	var G := of(sim)
	return int(G.occ.get(t, G.ann.get(t, sim.world_d.sql[t])))


static func tri_of(sim: Variant, x: float, z: float) -> int:
	return PolProd.tri_at(sim, x, z)


## the state that holds a node of the lattice (-1: the sea)
static func node_state(sim: Variant, n: Vector2i) -> int:
	var p := InfRoads.node_xz(sim, n)
	var t := tri_of(sim, p.x, p.y)
	if t < 0 or int(sim.world_d.sql[t]) < 0:
		return -1
	return ctrl(sim, t)


## a member of InfSim's groups (a settlement's id, or EN_ + an enterprise's): its state
static func cid_of(I: Dictionary, m: int) -> int:
	if m < InfSim.EN_:
		return int(I.cities[m].cid) if m >= 0 and m < I.cities.size() else -1
	var e := InfSim._ent(I, m - InfSim.EN_)
	return int(e.get("cid", -1))


## whose a side of a network is: the player's lines are the player's state's, the others' as they were laid
static func edge_owner(I: Dictionary, kind: String, ek: String) -> int:
	if InfRoads.edges(I, kind).has(ek):
		return int(I.gov.get("me", -1)) if I.has("gov") else -1
	return int(I.get("sown", {}).get(kind, {}).get(ek, -1))


## may a state lay a line on a side: its own land (or land it holds), the sea, a partner's that lets it
## (InfDip.build_right)
static func can_build(sim: Variant, c: int, a: Vector2i, b: Vector2i) -> bool:
	var p := (InfRoads.node_xz(sim, a) + InfRoads.node_xz(sim, b)) * .5
	var t := tri_of(sim, p.x, p.y)
	if t < 0 or int(sim.world_d.sql[t]) < 0:
		return true
	var h := ctrl(sim, t)
	return h == c or InfDip.build_right(sim, c, h)


## the first side of a run a state may not lay: "" all may be laid
static func build_err(sim: Variant, c: int, nodes: Array, kind: String) -> String:
	var I := InfWorld.of(sim)
	for i in range(1, nodes.size()):
		if InfRoads.has_edge(I, nodes[i - 1], nodes[i], kind):
			continue
		if not can_build(sim, c, nodes[i - 1], nodes[i]):
			var p := (InfRoads.node_xz(sim, nodes[i - 1]) + InfRoads.node_xz(sim, nodes[i])) * .5
			var h := ctrl(sim, tri_of(sim, p.x, p.y))
			return "Земля держави %s: потрібна торговельна угода чи союз із нею (вікно «Дипломатія»)" % nm(sim, h)
	return ""


# ====================================================================== a state's numbers
## the value its enterprises make a day
static func gdp_d(sim: Variant, c: int) -> float:
	return float(InfWorld.of(sim).c.get(c, {}).get("out_d", 0.0))


static func pop(sim: Variant, c: int) -> float:
	var p := 0.0
	for ct in InfWorld.of(sim).cities:
		if int(ct.cid) == c:
			p += float(ct.pop)
	return p


## how its people live: the towns' life (InfSim), by their people
static func life(sim: Variant, c: int) -> float:
	var s := 0.0
	var w := 0.0
	for ct in InfWorld.of(sim).cities:
		if int(ct.cid) == c:
			s += float(ct.get("life", .2)) * float(ct.pop)
			w += float(ct.pop)
	return s / w if w > 0 else .2


## what its army gets of the fuel and the food it needs: its towns' provision of them
static func supply(sim: Variant, c: int) -> float:
	var s := 0.0
	var w := 0.0
	for ct in InfWorld.of(sim).cities:
		if int(ct.cid) == c:
			s += minf(float(ct.sat.get("fuel", .5)), float(ct.sat.get("base", .5))) * float(ct.pop)
			w += float(ct.pop)
	return clampf(.3 + .7 * (s / w if w > 0 else 0.0) * 1.6, .3, 1.0)


## its army's strength: the soldiers, their equipment (the country's development), the supply, the morale
static func power(sim: Variant, c: int) -> float:
	var X := S(sim, c)
	if X.is_empty():
		return 0.0
	return float(X.army) * (.6 + .8 * float(sim.states[c].dev)) * supply(sim, c) * (.55 + .45 * float(X.stab))


## the month's revenue it would have: the tax on what it makes, as much as it collects
static func revenue(sim: Variant, c: int) -> float:
	var X := S(sim, c)
	var r := gdp_d(sim, c) * 30.0 * float(X.tax) * (.6 + .4 * float(X.stab))
	if InfEnt.on(InfWorld.of(sim)):   # from scratch: the head tax too, while there is little else
		r += InfEnt.head_tax(sim, c)
	return r


static func army_cost(sim: Variant, c: int) -> float:
	return float(S(sim, c).army) * ARMY_COST


## the share of the land of the world (its people) a state holds
static func pop_share(sim: Variant, c: int) -> float:
	var t := 0.0
	for ct in InfWorld.of(sim).cities:
		t += float(ct.pop)
	return pop(sim, c) / maxf(1e-6, t)


## what the player may see of another state: all of an ally's or one its intelligence watches
static func known(sim: Variant, c: int) -> bool:
	var G := of(sim)
	return c == me(sim) or int(G.intel.get(c, -1)) > int(InfWorld.of(sim).day) or InfDip.has_tr(sim, me(sim), c, "alliance")


# ====================================================================== the start
static func init(sim: Variant, scen: String = "free", goal: String = "") -> void:
	var I := InfWorld.of(sim)
	var n: int = sim.states.size()
	var c0: int = int(sim.PL[int(sim.CO.hq)].cid)
	var G := {"me": c0, "scen": scen, "goal": goal if goal != "" else ("survive" if scen == "small" else "econ"), "m": 0, "uid": 1, "ver": 0,
		"st": {}, "rel": {}, "trust": {}, "tr": [], "sanc": [], "blocs": [], "wars": [], "occ": {}, "ann": {}, "wver": 0,
		"intel": {}, "ev": [], "cards": [], "td": {}, "tdm": {}, "dmg": {}, "over": {}, "top": 0, "cap": int(sim.CO.hq), "log": []}
	I.gov = G
	I.sown = {}
	var R := Mulberry.new((int(sim.seed_value) * 7919 + 0x51) & 0xFFFFFFFF)
	for c in n:
		var st: Dictionary = sim.states[c]
		var pp := pop(sim, c)
		var army: float = maxf(2.0, pp * 4.0 * (.5 + float(st.get("mil", 50)) / 100.0))
		G.st[c] = {"pers": _pers(sim, c, R), "cash": 0.0, "tax": TAX0, "soc": .05, "army": army, "army_t": army, "stab": clampf(float(st.get("stability", 60)) / 100.0, .35, .85),
			"weary": 0.0, "unrest": 0.0, "patron": -1, "aim": {}, "tar_m": 0.0, "fare_m": 0.0, "rev_m": 0.0, "exp_m": 0.0, "low": 0, "mob": false,
			"hist": {"gdp": [], "stab": []}, "cool": 0}
	_clients(sim, G)
	InfDip.init(sim)
	var blank := InfEnt.on(I)
	if blank:   # the start's year: building faster and cheaper (InfEnt.boost_left)
		G.boost_to = int(I.get("day", 0)) + InfEnt.BOOST_DAYS
	for c in n:   # the bots' money: a few months of their revenue to build their first lines (from scratch: the start's sum)
		var X: Dictionary = G.st[c]
		X.cash = InfEnt.start_cash(sim, c) if blank else revenue(sim, c) * 8.0 + 4e7
		X.army = minf(float(X.army), revenue(sim, c) * .3 / ARMY_COST + 2.0)
		X.army_t = X.army
	_scenario(sim, G, scen, R)
	sim.CO.cash = InfEnt.start_cash(sim, c0) if blank else maxf(float(sim.CO.cash), revenue(sim, c0) * 6.0 + 6e7)
	sim.CO.name = String(sim.states[c0].get("full", sim.states[c0].name))
	InfAI.start(sim)   # the bots' first networks: their towns to their power and their water
	InfSim.news(sim, "up", "Ви — уряд держави %s. Мета: %s." % [nm(sim, c0), GOALS[G.goal][1]], c0)


static func _pers(sim: Variant, c: int, R: Mulberry) -> String:
	var st: Dictionary = sim.states[c]
	var ide: String = String(st.get("ideol", "dem"))
	var mil: float = float(st.get("mil", 50))
	var x := R.next()
	match ide:
		"jun":
			return "agr"
		"aut":
			return "agr" if mil > 45 or x < .4 else "ideo"
		"mon", "con":
			return "iso" if x < .6 else "trade"
		"soc":
			return "ideo" if x < .35 else "trade"
	return "trade" if x < .75 else "iso"


## the small states beside a big one: its clients
static func _clients(sim: Variant, G: Dictionary) -> void:
	var geo := Polity.geo(sim)
	var P := {}
	for c in G.st:
		P[c] = pop(sim, c)
	for c in G.st:
		var big := -1
		for b in geo[c].neighbors:
			if G.st.has(b) and float(P[b]) > float(P[c]) * 2.5 and (big < 0 or float(P[b]) > float(P[big])):
				big = b
		if big >= 0 and (c * 7 + int(sim.seed_value)) % 3 == 0:
			G.st[c].pers = "client"
			G.st[c].patron = big


## the scenario's start: which state is the player's, and the world round it
static func _scenario(sim: Variant, G: Dictionary, scen: String, _R: Mulberry) -> void:
	var c0: int = int(G.me)
	var geo := Polity.geo(sim)
	match scen:
		"small":   # its neighbours' biggest two: wary, armed
			var nbs: Array = geo[c0].neighbors.duplicate()
			nbs.sort_custom(func(a, b): return pop(sim, a) > pop(sim, b))
			for i in mini(2, nbs.size()):
				var X: Dictionary = G.st[nbs[i]]
				X.pers = "agr"
				X.army *= 1.6
				InfDip.add_rel(sim, c0, nbs[i], -35.0)
		"oil":
			for b in geo[c0].neighbors:
				InfDip.add_rel(sim, c0, b, -40.0)
				if (int(b) + int(sim.seed_value)) % 2 == 0:
					G.st[b].pers = "agr"
		"transit":   # two blocs on either side of it
			var nbs: Array = geo[c0].neighbors.duplicate()
			if nbs.size() >= 2:
				nbs.sort()
				var h: int = nbs.size() / 2
				InfDip.make_bloc(sim, nbs[0], nbs.slice(0, h), "Західна співдружність")
				InfDip.make_bloc(sim, nbs[h], nbs.slice(h), "Східний союз")


## the states a scenario starts in: the capital of the best fit (-1: the player picks)
static func scen_state(sim: Variant, scen: String) -> int:
	var I := InfWorld.of(sim)
	var geo := Polity.geo(sim)
	var best := -1
	var bv := -INF
	for c in sim.states.size():
		var p := pop(sim, c)
		if p <= 0 or geo[c].neighbors.size() == 0:
			continue
		var v := 0.0
		match scen:
			"small":
				var big := 0
				for b in geo[c].neighbors:
					if pop(sim, b) > p * 2.5:
						big += 1
				if big < 2:
					continue
				var pw := 0.0
				for e in I.ents:
					if int(e.cid) == c and InfData.FAC[e.k].out.has("power"):
						pw += 1.0
				v = -p * 10.0 - pw
			"oil":
				v = 0.0
				for e in I.ents:
					if int(e.cid) == c and (e.k == "oil_well" or e.k == "gas_well" or e.k == "oil_rig"):
						v += float(e.cap)
				v = v / 1000.0 + geo[c].neighbors.size()
			"transit":
				v = geo[c].neighbors.size() * 10.0 + p
			_:
				return -1
		if v > bv:
			bv = v
			best = c
	if best < 0:
		return -1
	for p in sim.PL:
		if int(p.cid) == best and p.type == "cap":
			return int(p.id)
	for p in sim.PL:
		if int(p.cid) == best:
			return int(p.id)
	return -1


# ====================================================================== the day and the month
static func day(sim: Variant) -> void:
	if not on(sim):
		return
	var G := of(sim)
	var I := InfWorld.of(sim)
	var d: int = int(I.day)
	for kind in G.dmg.keys():   # the damaged sides mend
		for ek in G.dmg[kind].keys():
			if int(G.dmg[kind][ek]) <= d:
				G.dmg[kind].erase(ek)
	InfBuild.day(sim)
	InfOps.day(sim)


static func month(sim: Variant) -> void:
	if not on(sim):
		return
	var G := of(sim)
	var I := InfWorld.of(sim)
	G.m = int(G.m) + 1
	var c0 := me(sim)
	for c in G.st:
		_budget(sim, c)
		_stability(sim, c)
	InfDip.month(sim)
	InfTrade.month(sim)
	InfBuild.month(sim)
	InfEnt.month(sim)
	InfAI.month(sim)
	InfWar.month(sim)
	InfOps.month(sim)
	_tasks(sim)
	_goal(sim)
	G.ver = int(G.ver) + 1
	I.ver = int(I.ver) + 1
	var X := S(sim, c0)
	X.hist.gdp.append(gdp_d(sim, c0))
	X.hist.stab.append(float(X.stab))
	for k in X.hist:
		if X.hist[k].size() > 60:
			X.hist[k].pop_front()


## the month's money: the tax (as much as the stability lets collect), the duties, the fares of its lines;
## the army (its upkeep and the recruits), the social programmes, the upkeep of a bot's lines; a debt's interest
static func _budget(sim: Variant, c: int) -> void:
	var X := S(sim, c)
	var I := InfWorld.of(sim)
	var rev := revenue(sim, c) + float(X.tar_m)
	var soc: float = rev * float(X.soc)
	var t: float = float(X.army_t)
	var a: float = float(X.army)
	var step: float = maxf(1.0, a * (.1 if not X.mob else .25))
	var na: float = clampf(t, a - step * 2.0, a + step)
	var rec: float = maxf(0.0, na - a) * ARMY_COST * RECRUIT
	X.army = maxf(0.0, na)
	var ex: float = army_cost(sim, c) + rec + soc
	if c != me(sim):   # a bot's lines: their upkeep (the player's go by the day, InfFlow)
		var upk := 0.0
		for kind in I.get("sown", {}):
			for ek in I.sown[kind]:
				if int(I.sown[kind][ek]) == c:
					upk += float(InfRoads.sedges(I, kind).get(ek, 0.0))
		ex += upk * InfSim.UPKEEP / 12.0
	add_cash(sim, c, float(X.fare_m))   # the fares on its state lines (the player's: the international roads on its land)
	if cash(sim, c) < 0:
		ex += -cash(sim, c) * DEBT_I
	add_cash(sim, c, rev - ex)
	X.rev_m = rev + float(X.fare_m) + (0.0 if c != me(sim) else float(I.get("fin", {}).get("rev_d", 0.0)) * 30.0)
	X.exp_m = ex
	X.tar_m = 0.0
	X.fare_m = 0.0
	X.mob = InfWar.at_war_any(sim, c) and X.mob


## the people: how they live, the taxes, the war, the sanctions, the land lost; the protests, the people who
## leave, the coup
static func _stability(sim: Variant, c: int) -> void:
	var X := S(sim, c)
	var G := of(sim)
	var I := InfWorld.of(sim)
	var t: float = .32 + .5 * life(sim, c) + float(X.soc) * .8 - maxf(0.0, float(X.tax) - TAX0) * 1.6
	t -= float(X.weary) / 100.0 * .35
	t -= InfWar.occupied_share(sim, c) * .6
	t -= minf(.2, InfDip.sanctions_on(sim, c).size() * .05)
	t -= float(X.unrest)
	if cash(sim, c) < -revenue(sim, c) * 3.0:
		t -= .15   # the default: wages and pensions late
	if X.mob:
		t -= .06
	if not InfWar.at_war_any(sim, c):
		t += .04
	X.unrest = float(X.unrest) * .7
	X.stab = clampf(float(X.stab) + (clampf(t, 0.0, 1.0) - float(X.stab)) * .25, 0.0, 1.0)
	var R := Mulberry.new((int(sim.seed_value) * 31 + int(G.m) * 977 + c * 13) & 0xFFFFFFFF)
	if float(X.stab) < .3:   # protests: strikes at a few works
		var ents: Array = I.ents.filter(func(e): return int(e.cid) == c and int(e.g) >= 0)
		for i in mini(ents.size(), 1 + int((.3 - float(X.stab)) * 20.0)):
			ents[int(R.next() * ents.size())].hold = int(I.day) + 10
		if c == me(sim) or R.next() < .12:
			InfSim.news(sim, "bad", "%s: протести й страйки — люди незадоволені життям" % nm(sim, c), c)
	if float(X.stab) < .25:   # they leave: to the best-living neighbour
		var to := -1
		for b in Polity.geo(sim)[c].neighbors:
			if G.st.has(b) and (to < 0 or life(sim, b) > life(sim, to)) and not InfWar.at_war(sim, b, c):
				to = b
		var moved := 0.0
		for ct in I.cities:
			if int(ct.cid) == c:
				moved += float(ct.pop) * .01
				ct.pop = float(ct.pop) * .99
		if to >= 0:
			_receive(sim, to, moved)
			if c == me(sim):
				InfSim.news(sim, "bad", "Люди виїжджають до держави %s: %s" % [nm(sim, to), Ui.people(moved)], c)
	X.low = int(X.low) + 1 if float(X.stab) < .12 else 0
	if int(X.low) >= 2:
		_coup(sim, c)


## people who came: to the state's biggest town
static func _receive(sim: Variant, c: int, p: float) -> void:
	var best: Dictionary = {}
	for ct in InfWorld.of(sim).cities:
		if int(ct.cid) == c and (best.is_empty() or float(ct.pop) > float(best.pop)):
			best = ct
	if not best.is_empty():
		best.pop = float(best.pop) + p


## a coup: the player's game ends; a bot's government changes — a new character, its wars ended
static func _coup(sim: Variant, c: int) -> void:
	var G := of(sim)
	var X := S(sim, c)
	if c == me(sim):
		G.over = {"win": false, "t": "Переворот", "d": "Стабільність упала надто низько: уряд повалено. Гру завершено."}
		return
	var ks: Array = PERS.keys()
	X.pers = ks[(int(G.m) + c) % ks.size()]
	X.stab = .45
	X.low = 0
	X.weary = 0.0
	for w in G.wars.duplicate():
		if w.sa.has(c) or w.sb.has(c):
			InfWar.end(sim, w, "white")
	for t in G.tr.duplicate():
		if int(t.a) == c or int(t.b) == c:
			G.tr.erase(t)
	InfSim.news(sim, "bad", "Переворот у державі %s: новий уряд — «%s»" % [nm(sim, c), PERS[X.pers][0]], c)


# ====================================================================== the scenario's tasks
static func tasks(sim: Variant) -> Array:
	var G := of(sim)
	if not G.has("tasks"):
		G.tasks = []
		for t in SCEN_T.get(String(G.scen), SCEN_T.free):
			G.tasks.append({"id": t, "done": false, "n": 0})
	return G.tasks


## a task's progress: [0…1, how far]
static func task_state(sim: Variant, T: Dictionary) -> Array:
	var c0 := me(sim)
	var X := S(sim, c0)
	match String(T.id):
		"build":
			var km := float(X.get("km_b", 0.0))
			return [clampf(km / 400.0, 0.0, 1.0), "%s з 400 км" % Ui._f(km, 0)]
		"energy", "export":
			return [clampf(int(T.n) / 3.0, 0.0, 1.0), "%d з 3 місяців" % int(T.n)]
		"life":
			var lf := life(sim, c0)
			return [clampf(lf / .7, 0.0, 1.0), "%d%% з 70%%" % roundi(lf * 100.0)]
		"deal":
			var n: int = InfTrade.mine(sim).size()
			return [clampf(n / 2.0, 0.0, 1.0), "%d з 2 угод" % n]
		"transit":
			var t := float(X.get("trn_m", 0.0))
			return [clampf(t / 5e6, 0.0, 1.0), "%s з $5 млн на місяць" % Ui.usd(t)]
	return [0.0, ""]


static func task_pay(sim: Variant) -> float:
	return maxf(TASK_MIN, revenue(sim, me(sim)) * TASK_PAY)


## a month: the counters of the tasks that want months in a row; the done ones paid
static func _tasks(sim: Variant) -> void:
	var c0 := me(sim)
	var I := InfWorld.of(sim)
	for T in tasks(sim):
		if bool(T.done):
			continue
		match String(T.id):
			"energy":
				var f := InfSim.flow(I, c0, "power")
				T.n = int(T.n) + 1 if float(f[0]) >= float(f[1]) and float(f[1]) > 0 else 0
			"export":
				var tr: Array = InfDip.trade_of(sim, c0)
				T.n = int(T.n) + 1 if float(tr[0]) > float(tr[1]) else 0
		if float(task_state(sim, T)[0]) >= 1.0:
			T.done = true
			var pay := task_pay(sim)
			add_cash(sim, c0, pay)
			var X := S(sim, c0)
			X.stab = minf(1.0, float(X.stab) + TASK_STAB)
			InfSim.news(sim, "up", "Завдання виконано: «%s». Казна отримала %s, довіра людей зросла." % [TASKS[T.id][0], Ui.usd(pay)], c0)


# ====================================================================== the goal
static func goal_state(sim: Variant) -> Array:
	var G := of(sim)
	var c0 := me(sim)
	match String(G.goal):
		"hegemon":
			var s := pop_share(sim, c0)
			return [clampf(s / .25, 0.0, 1.0), "%d%% населення світу з 25%%" % roundi(s * 100.0)]
		"econ":
			return [clampf(float(G.top) / 12.0, 0.0, 1.0), "%d з 12 місяців першою економікою" % int(G.top)]
		"bloc":
			var b: Variant = InfDip.bloc_of(sim, c0)
			var n: int = (b.mem as Array).size() if b != null and int(b.lead) == c0 else 0
			return [clampf(n / 6.0, 0.0, 1.0), "%d з 6 держав у вашому блоці" % n]
		_:
			return [clampf(float(G.m) / 120.0, 0.0, 1.0), "%d з 120 місяців" % int(G.m)]


static func _goal(sim: Variant) -> void:
	var G := of(sim)
	if not G.over.is_empty():
		return
	var c0 := me(sim)
	var top := c0
	for c in G.st:
		if gdp_d(sim, c) > gdp_d(sim, top):
			top = c
	G.top = int(G.top) + 1 if top == c0 else 0
	var cap: Dictionary = sim.PL[int(G.cap)]
	var ct := tri_of(sim, float(cap.x), float(cap.z))
	if ct >= 0 and ctrl(sim, ct) != c0:
		G.over = {"win": false, "t": "Столицю захоплено", "d": "Війська держави %s увійшли до столиці. Гру завершено." % nm(sim, ctrl(sim, ct))}
		return
	if float(goal_state(sim)[0]) >= 1.0:
		G.over = {"win": true, "t": "Перемога: %s" % GOALS[G.goal][0], "d": "%s. Ваша держава досягла мети. Можна грати далі." % GOALS[G.goal][1]}


# ====================================================================== the map
## the states' colours for a layer of «Країна»
static func layer_cols(sim: Variant, mode: String) -> Array:
	var G := of(sim)
	var c0 := me(sim)
	var n: int = sim.states.size()
	var out := []
	var grey := Color(.42, .45, .49)
	var MEC := Color(.3, .56, .95)
	for c in n:
		if c == c0:
			out.append(MEC)
			continue
		var col := grey
		match mode:
			"n_rel":
				var r := InfDip.rel(sim, c0, c) / 100.0
				col = grey.lerp(Color(.32, .74, .45), r) if r > 0 else grey.lerp(Color(.86, .3, .28), -r)
				if InfWar.at_war(sim, c0, c):
					col = Color(.78, .16, .16)
			"n_def":
				var l := life(sim, c)
				col = Color(.86, .3, .28).lerp(Color(.32, .74, .45), clampf((l - .2) / .6, 0.0, 1.0))
			"n_trade":
				var v: float = InfDip.trade_with(sim, c0, c)
				var tot := 0.0
				for b in n:
					tot = maxf(tot, InfDip.trade_with(sim, c0, b))
				col = grey.lerp(Color(.95, .72, .25), sqrt(clampf(v / maxf(1.0, tot), 0.0, 1.0))) if v > 0 else grey.darkened(.25)
			"n_sanc":
				var on_me := InfDip.sanctions_by(sim, c, c0).size() > 0
				var by_me := InfDip.sanctions_by(sim, c0, c).size() > 0
				col = Color(.86, .3, .28) if on_me and by_me else (Color(.9, .5, .25) if on_me else (Color(.72, .42, .86) if by_me else grey))
				if not on_me and not by_me and InfDip.sanctions_on(sim, c).size() > 0:
					col = grey.lerp(Color(.72, .42, .86), .35)
			"n_war":
				col = grey
				for w in G.wars:
					if w.sa.has(c) or w.sb.has(c):
						col = Color(.86, .3, .28) if (w.sa.has(c0) and w.sb.has(c)) or (w.sb.has(c0) and w.sa.has(c)) else Color(.9, .6, .3)
				if InfDip.has_tr(sim, c0, c, "alliance"):
					col = Color(.32, .74, .45)
		out.append(col)
	return out


## the occupied and annexed triangles for the map (a byte a triangle: the holder + 1, +128 annexed)
static func occ_bytes(sim: Variant) -> PackedByteArray:
	var G := of(sim)
	var out := PackedByteArray()
	out.resize(sim.world_d.sql.size())
	for t in G.ann:
		out[int(t)] = 128 + int(G.ann[t]) + 1
	for t in G.occ:
		out[int(t)] = int(G.occ[t]) + 1
	return out
