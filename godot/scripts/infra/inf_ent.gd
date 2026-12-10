class_name InfEnt
extends RefCounted
## «Країна» from scratch: the world starts empty — small towns living on their own small sources (InfSim.BASE),
## the deposits in their zones (InfZone), no works, no lines. Every state builds its economy itself: a works in
## a town (a factory, a power station, a water works) or on a deposit near one of its towns (a mine, a quarry, a
## well, a farm, a forestry — worked from that town: its people go there, its lorries bring the goods), and the
## town's own buildings (a railway station, an airport, a port, a university). Each is a project of InfBuild: its
## work paid when ordered, its materials day by day, built in weeks. A works starts small (level 1) and is
## improved level by level with the state's experience and money.
##
## The experience: points a state earns by the value it makes, by what it builds and by the scenario's tasks;
## its level (all it has earned) opens the next tiers of works, the points themselves pay for the improvements.
## The money: a sum to start with, a small head tax on the people and the tax on what its works make; a port
## sells the surplus of its town's market abroad.
## The state (on InfWorld.of(sim)): I.blank; a works is an InfSim enterprise «in» its town (e.at: one standing out
## on its deposit), with its level e.lvl; a town's buildings ct.bld; the experience X.xp, X.xp_t (InfGov's state).

## a works' capacity at a level: this share of its type's usual one (InfData.FAC cap)
const LVL_CAP := [0.0, .08, .16, .3, .5, .8]
const MAX_LVL := 5
const COST_D := 25.0        # a works' price: so many days of what it makes at the usual prices
const COST_MIN := 1.5e6
const UP_K := .8            # an improvement: this share of the difference of the two levels' prices
const DAYS0 := 25.0         # the days a works takes at least …
const DAYS_T := 12.0        # … and so many more each tier up
const DAYS_UP := .6         # an improvement: this share of the days
const REACH := 200.0        # km: a deposit is worked from a town of its state at most this far
const POP_K := .25          # the people of the world's towns at the start: this share of the world's
const START := 60e6         # the money a state starts with …
const START_POP := 50e6     # … and this much more a million of its people
const HEAD := 2.5e6         # $ a month a million people: the head tax (at the usual tax rate)
const GROW_K := 1.6         # a town grows this much faster than in «Інфраструктура» on what its works bring
const TRAIN := .5           # a month: the share of a town's shortage of specialists its own people learn
## the experience: the total a level wants; a month's points for every so many $ of value made; points for every
## $1M a project cost; the points an improvement to the level (index: the level it is at) takes
const XP_L := [0, 300, 1200, 4000, 10000, 22000]
const XP_GDP := 300000.0
const XP_BUILD := 12.0
const UP_XP := [0, 80, 250, 700, 1600, 0]
const UNIV_K := .25         # each university: this much more experience (two at most)

## the tiers of the works: what a state's experience level must be to build them (not listed: 0)
const TIER := {
	"oil_well": 1, "gas_field": 1, "refinery": 1, "gas_tpp": 1, "chp": 1, "steel_bf": 1, "steel_eaf": 1, "glass_plant": 1,
	"pipe_steel": 1, "textile": 1, "garment": 1, "furniture": 1, "fert_n": 1, "fert_p": 1, "fert_k": 1, "sorting": 1,
	"sewage_plant": 1, "salt_mine": 1, "phos_mine": 1, "potash_mine": 1, "copper_mine": 1, "livestock": 1, "fish_farm": 1, "paper_mill": 1,
	"mach_plant": 2, "auto_plant": 2, "rail_plant": 2, "ship_plant": 2, "petrochem_plant": 2, "chem_plant": 2, "copper_smelter": 2,
	"cable_plant": 2, "eleq_plant": 2, "datacenter": 2, "goods_plant": 2, "pipe_plastic": 2, "plastic_rec": 2, "paper_rec": 2, "desal": 2,
	"quartz_q": 2,
	"pharma": 3, "silicon_plant": 3, "elec_plant": 3, "optic_plant": 3, "air_plant": 3, "uranium_mine": 3,
	"comp_plant": 4, "nfuel_plant": 4, "npp": 4}
## not built in this mode: the platforms at sea
const NO := {"oil_rig": true}
## the deposits several works share (a field of farms, a forest)
const SHARED := ["fertile", "forest"]

## a town's own buildings: name, icon, price, days, tier, what it gives
const CITY_B := {
	"rail_st": {"n": "Залізнична станція", "ic": "train", "cost": 18e6, "days": 60.0, "t": 0,
		"d": "Місто може вирости до рівня «Велике місто»; родовища за 300 км від нього стають досяжними."},
	"univ": {"n": "Університет", "ic": "book", "cost": 25e6, "days": 90.0, "t": 1,
		"d": "Держава здобуває на 25% більше досвіду; місто швидше вчить фахівців."},
	"port": {"n": "Морський порт", "ic": "anchor", "cost": 30e6, "days": 90.0, "t": 1, "coast": true,
		"d": "Надлишок товарів на ринку міста продається за кордон морем — гроші в казну."},
	"airport": {"n": "Аеропорт", "ic": "plane", "cost": 45e6, "days": 120.0, "t": 2,
		"d": "Місто може стати мегаполісом; до нього охочіше їдуть фахівці з інших держав."}}
## a town grows to this level only with this building
const LVL_NEED := {3: "rail_st", 4: "airport"}
const PORT_DAYS := 20.0     # a port sells what its market holds over so many days of use …
const PORT_SH := .5         # … this share of it a month …
const PORT_K := .75         # … at this share of the price


static func on(I: Dictionary) -> bool:
	return I.has("blank")


## the start's year (from scratch): every state builds its first works and lines faster and cheaper — the
## projects ordered in it take this share of the days and of the price; after it, as usual
const BOOST_DAYS := 360
const BOOST_T := .4
const BOOST_C := .65


## the days of the start's year left (0: over, or not a game from scratch)
static func boost_left(sim: Variant) -> int:
	var I := InfWorld.of(sim)
	if not I.has("gov"):
		return 0
	return maxi(0, int(I.gov.get("boost_to", 0)) - int(I.get("day", 0)))


static func days_k(sim: Variant) -> float:
	return BOOST_T if boost_left(sim) > 0 else 1.0


static func price_k(sim: Variant) -> float:
	return BOOST_C if boost_left(sim) > 0 else 1.0


## a works' price and days as they are now (the start's year counted)
static func price(sim: Variant, k: String) -> float:
	return cost_of(k) * price_k(sim)


static func dur(sim: Variant, k: String) -> float:
	return days_of(k) * days_k(sim)


# ====================================================================== the types
static func tier(k: String) -> int:
	return int(TIER.get(k, 0))


static func is_dep(k: String) -> bool:
	return InfData.DEP.has(String(InfData.FAC[k].get("site", "")))


## the capacity a works of the type has at a level (cycles a day)
static func cap_of(k: String, lvl: int) -> float:
	return float(InfData.FAC[k].cap) * float(LVL_CAP[clampi(lvl, 1, MAX_LVL)])


## the value it makes a day at a level, at the usual prices
static func value_d(k: String, lvl: int) -> float:
	var F: Dictionary = InfData.FAC[k]
	var v := 0.0
	for r in F.out:
		v += float(F.out[r]) * float(InfData.RES[r][3])
	return v * cap_of(k, lvl)


static func cost_of(k: String, lvl: int = 1) -> float:
	return maxf(COST_MIN, value_d(k, lvl) * COST_D)


static func days_of(k: String) -> float:
	return DAYS0 + DAYS_T * tier(k)


## the improvement of a works to the next level: [price, days, points] ([] at the top)
static func up_of(e: Dictionary) -> Array:
	var l: int = int(e.get("lvl", 1))
	if l >= MAX_LVL:
		return []
	return [maxf(COST_MIN * .5, (cost_of(e.k, l + 1) - cost_of(e.k, l)) * UP_K), days_of(e.k) * DAYS_UP, int(UP_XP[l])]


## the types a town or a deposit could have, in the registry's order
static func types_city() -> Array:
	var out := []
	for k in InfData.FAC:
		if not NO.has(k) and not is_dep(k):
			out.append(k)
	return out


static func types_dep(r: String) -> Array:
	var out := []
	for k in InfData.FAC:
		if not NO.has(k) and String(InfData.FAC[k].get("site", "")) == r:
			out.append(k)
	return out


# ====================================================================== the experience
static func xp(sim: Variant, c: int) -> float:
	return float(InfGov.S(sim, c).get("xp", 0.0))


static func level(sim: Variant, c: int) -> int:
	var t := float(InfGov.S(sim, c).get("xp_t", 0.0))
	var l := 0
	for i in XP_L.size():
		if t >= float(XP_L[i]):
			l = i
	return l


static func add_xp(sim: Variant, c: int, x: float) -> void:
	var X := InfGov.S(sim, c)
	if X.is_empty() or x <= 0:
		return
	var I := InfWorld.of(sim)
	var u := 0
	for ct in I.cities:
		if int(ct.cid) == c and ct.get("bld", {}).has("univ"):
			u += 1
	x *= 1.0 + UNIV_K * mini(2, u)
	var l0 := level(sim, c)
	X.xp = float(X.get("xp", 0.0)) + x
	X.xp_t = float(X.get("xp_t", 0.0)) + x
	X.xp_acc = float(X.get("xp_acc", 0.0)) + x
	var l1 := level(sim, c)
	if l1 > l0 and c == InfGov.me(sim):
		InfSim.news(sim, "up", "Досвід держави — рівень %d: відкрито нові підприємства" % l1, c)


# ====================================================================== where a works may stand
static func _town_has(I: Dictionary, ct: Dictionary, k: String) -> bool:
	for e in I.ents:
		if e.get("in", false) and int(e.city) == int(ct.id) and e.k == k and not e.get("at", false):
			return true
	return false


## a project of the state's for this works, building or improving: its id (-1 none)
static func pending(sim: Variant, city: int, dep: int, k: String, b: String = "") -> int:
	var G := InfGov.of(sim)
	for P in G.get("bq", []):
		if String(P.kind) != "ent":
			continue
		if b != "" and String(P.get("b", "")) == b and int(P.city) == city:
			return int(P.id)
		if b == "" and String(P.get("fk", "")) == k and int(P.city) == city and int(P.get("dep", -1)) == dep and int(P.get("eid", -1)) < 0:
			return int(P.id)
	return -1


## a town on hills or mountains (a river with a fall for a hydro station)
static func hill(sim: Variant, ct: Dictionary) -> bool:
	if ct.has("hill"):
		return bool(ct.hill)
	var h := false
	for q in InfWorld.land(sim).get(int(ct.cid), []):
		if float(q[4]) > 0.0 and Vector2(float(q[1]) - float(ct.x), float(q[2]) - float(ct.z)).length() < .35:
			h = true
			break
	ct.hill = h
	return h


## why a works of the type cannot be built in the town ("" it can)
static func err_city(sim: Variant, c: int, ct: Dictionary, k: String) -> String:
	var I := InfWorld.of(sim)
	var F: Dictionary = InfData.FAC[k]
	if int(ct.cid) != c:
		return "Не ваше місто"
	if tier(k) > level(sim, c):
		return "Потрібен рівень досвіду %d" % tier(k)
	match String(F.get("site", "")):
		"coast":
			if not ct.port:
				return "Лише в портовому місті"
		"hydro":
			if not hill(sim, ct):
				return "Потрібні гори поруч"
	if _town_has(I, ct, k):
		return "Уже є в місті — покращуйте його"
	if pending(sim, int(ct.id), -1, k) >= 0:
		return "Уже будується"
	return ""


## the town a deposit is worked from: [its id, km] (-1: none of the state's near enough)
static func dep_town(sim: Variant, d: Dictionary) -> Array:
	var I := InfWorld.of(sim)
	var best := -1
	var bd := INF
	for ct in I.cities:
		if int(ct.cid) != int(d.cid):
			continue
		var km := InfWorld.dist_km(float(ct.x), float(ct.z), float(d.x), float(d.z))
		var reach := REACH + (100.0 if ct.get("bld", {}).has("rail_st") else 0.0)
		if km <= reach and km < bd:
			bd = km
			best = int(ct.id)
	return [best, bd]


static func err_dep(sim: Variant, c: int, d: Dictionary, k: String) -> String:
	var I := InfWorld.of(sim)
	if int(d.cid) != c:
		return "Родовище іншої держави"
	if String(InfData.FAC[k].get("site", "")) != String(d.r):
		return "Не на цьому родовищі"
	if tier(k) > level(sim, c):
		return "Потрібен рівень досвіду %d" % tier(k)
	if int(dep_town(sim, d)[0]) < 0:
		return "Далеко від ваших міст (понад %d км)" % roundi(REACH)
	for e in I.ents:
		if int(e.get("dep", -1)) == int(d.id) and (e.k == k or not SHARED.has(String(d.r))):
			return "Родовище вже розробляється"
	for P in InfGov.of(sim).get("bq", []):
		if String(P.kind) == "ent" and int(P.get("dep", -1)) == int(d.id) and int(P.get("eid", -1)) < 0 and (String(P.fk) == k or not SHARED.has(String(d.r))):
			return "Уже будується"
	return ""


static func err_b(sim: Variant, c: int, ct: Dictionary, b: String) -> String:
	var B: Dictionary = CITY_B[b]
	if int(ct.cid) != c:
		return "Не ваше місто"
	if ct.get("bld", {}).has(b):
		return "Уже є"
	if int(B.t) > level(sim, c):
		return "Потрібен рівень досвіду %d" % int(B.t)
	if B.get("coast", false) and not ct.port:
		return "Лише в портовому місті"
	if pending(sim, int(ct.id), -1, "", b) >= 0:
		return "Уже будується"
	return ""


# ====================================================================== the orders
## a project (InfBuild): the work paid now, the materials day by day
static func _project(sim: Variant, c: int, P: Dictionary, cost: float, days: float) -> Dictionary:
	var G := InfBuild._G(sim)
	var I := InfWorld.of(sim)
	cost *= price_k(sim)   # the start's year: cheaper and quicker
	days *= days_k(sim)
	var work := cost * (1.0 - InfBuild.MAT_SH)
	if InfGov.cash(sim, c) < work:
		return {}
	InfGov.add_cash(sim, c, -work)
	P.merge({"id": int(G.get("uid", 1)), "c": c, "kind": "ent", "cls": 0, "nw": [], "up": [], "price": {}, "km": 0.0,
		"cost": cost, "work": work, "need": InfBuild.need_of("ent", cost), "got": {}, "prog": 0.0, "d0": int(I.day), "mat_v": 0.0,
		"imp_v": 0.0, "fill": 1.0, "why": "", "days": days}, true)
	G.uid = int(G.get("uid", 1)) + 1
	var at: int = G.bq.size()
	if int(P.get("eid", -1)) >= 0:   # an improvement: first of its state's queue
		for i in G.bq.size():
			if int(G.bq[i].c) == c:
				at = i
				break
	G.bq.insert(at, P)
	G.bver = int(G.get("bver", 0)) + 1
	return P


## a works in a town, or on a deposit (dep ≥ 0: worked from its town)
static func order(sim: Variant, c: int, k: String, city: int, dep: int = -1) -> Dictionary:
	var I := InfWorld.of(sim)
	var e := ""
	if dep >= 0:
		var d: Dictionary = I.deps[dep]
		e = err_dep(sim, c, d, k)
		if e == "":
			city = int(dep_town(sim, d)[0])
	else:
		e = err_city(sim, c, I.cities[city], k)
	if e != "":
		return {"tone": "bad", "t": "Не можна збудувати", "d": e}
	var cost := cost_of(k, 1)
	var P := _project(sim, c, {"fk": k, "city": city, "dep": dep, "lvl": 1, "eid": -1}, cost, days_of(k))
	if P.is_empty():
		return {"tone": "bad", "t": "Бракує грошей", "d": "На початок робіт потрібно %s." % Ui.usd(cost * price_k(sim) * (1.0 - InfBuild.MAT_SH))}
	return {"tone": "good", "t": "Будівництво почато", "d": "%s · %d дн. Матеріали купуватимуться щодня (вікно «Будівництво»)." % [InfData.FAC[k].n, roundi(float(P.days))], "id": int(P.id)}


## a works one level up: the points now, the money as a project
static func order_up(sim: Variant, c: int, eid: int) -> Dictionary:
	var I := InfWorld.of(sim)
	var e: Dictionary = InfLayer.ent(I, eid)
	if e.is_empty() or int(e.cid) != c:
		return {}
	var u := up_of(e)
	if u.is_empty():
		return {"tone": "bad", "t": "Найвищий рівень", "d": "Підприємство вже на рівні %d." % MAX_LVL}
	for P in InfGov.of(sim).get("bq", []):
		if String(P.kind) == "ent" and int(P.get("eid", -1)) == eid:
			return {"tone": "bad", "t": "Уже покращується", "d": ""}
	if xp(sim, c) < float(u[2]):
		return {"tone": "bad", "t": "Бракує досвіду", "d": "Потрібно %d очок досвіду, є %d." % [int(u[2]), int(xp(sim, c))]}
	var P := _project(sim, c, {"fk": e.k, "city": int(e.city), "dep": int(e.get("dep", -1)), "lvl": int(e.get("lvl", 1)) + 1, "eid": eid, "xp": int(u[2])}, float(u[0]), float(u[1]))
	if P.is_empty():
		return {"tone": "bad", "t": "Бракує грошей", "d": "На початок робіт потрібно %s." % Ui.usd(float(u[0]) * price_k(sim) * (1.0 - InfBuild.MAT_SH))}
	InfGov.S(sim, c).xp = xp(sim, c) - float(u[2])
	return {"tone": "good", "t": "Покращення почато", "d": "%s → рівень %d · %d дн." % [InfData.FAC[e.k].n, int(P.lvl), roundi(float(P.days))], "id": int(P.id)}


## a town's building
static func order_b(sim: Variant, c: int, city: int, b: String) -> Dictionary:
	var I := InfWorld.of(sim)
	var e := err_b(sim, c, I.cities[city], b)
	if e != "":
		return {"tone": "bad", "t": "Не можна збудувати", "d": e}
	var B: Dictionary = CITY_B[b]
	var P := _project(sim, c, {"b": b, "fk": "", "city": city, "dep": -1, "lvl": 1, "eid": -1}, float(B.cost), float(B.days))
	if P.is_empty():
		return {"tone": "bad", "t": "Бракує грошей", "d": "На початок робіт потрібно %s." % Ui.usd(float(B.cost) * price_k(sim) * (1.0 - InfBuild.MAT_SH))}
	return {"tone": "good", "t": "Будівництво почато", "d": "%s · %d дн." % [String(B.n), roundi(float(P.days))], "id": int(P.id)}


## a project called off: the unspent work paid back; an improvement's points back
static func cancel(sim: Variant, P: Dictionary) -> float:
	var G := InfBuild._G(sim)
	var back: float = float(P.work) * (1.0 if float(P.prog) <= 0.0 else InfBuild.REFUND * (1.0 - float(P.prog)))
	InfGov.add_cash(sim, int(P.c), back)
	if int(P.get("xp", 0)) > 0:
		InfGov.S(sim, int(P.c)).xp = xp(sim, int(P.c)) + float(P.xp)
	G.bq.erase(P)
	G.bver = int(G.get("bver", 0)) + 1
	return back


## the name of a project: «Вугільна шахта», «Цементний завод → рівень 2», «Аеропорт»
static func p_name(P: Dictionary) -> String:
	if String(P.get("b", "")) != "":
		return String(CITY_B[P.b].n)
	var n: String = InfData.FAC[P.fk].n
	return n + (" → рівень %d" % int(P.lvl) if int(P.get("eid", -1)) >= 0 else "")


static func p_icon(P: Dictionary) -> String:
	if String(P.get("b", "")) != "":
		return String(CITY_B[P.b].ic)
	return String(InfData.CLS[int(InfData.FAC[P.fk].c)][2])


## a project done: the works stands (or is a level up), the building is there; the experience for it
static func finish(sim: Variant, P: Dictionary) -> void:
	var I := InfWorld.of(sim)
	var c: int = int(P.c)
	var ct: Dictionary = I.cities[int(P.city)]
	var what := p_name(P)
	if String(P.get("b", "")) != "":
		if not ct.has("bld"):
			ct.bld = {}
		ct.bld[P.b] = true
	elif int(P.get("eid", -1)) >= 0:
		var e: Dictionary = InfLayer.ent(I, int(P.eid))
		if not e.is_empty():
			e.lvl = int(P.lvl)
			e.cap = cap_of(e.k, int(e.lvl)) * float(e.get("rich", 1.0))
			e.cap0 = e.cap
			e.eq = minf(1.0, float(e.get("eq", .95)) + .02)
			_train(I, ct, e)
	else:
		place(sim, I, c, String(P.fk), int(P.city), int(P.dep))
	add_xp(sim, c, float(P.cost) / 1e6 * XP_BUILD)
	I.ver = int(I.ver) + 1
	if c == InfGov.me(sim):
		InfSim.news(sim, "up", "Збудовано: %s (%s)." % [what, ct.name], c)
	else:
		var X := InfGov.S(sim, c)
		X.built = int(X.get("built", 0)) + 1


## a new works: «in» its town for the economy (its markets, its people, its power), on its deposit for the map
static func place(sim: Variant, I: Dictionary, c: int, k: String, city: int, dep: int) -> Dictionary:
	var F: Dictionary = InfData.FAC[k]
	var ct: Dictionary = I.cities[city]
	var p := Vector2(float(ct.x), float(ct.z))
	var rich := 1.0
	if dep >= 0:
		var d: Dictionary = I.deps[dep]
		p = Vector2(float(d.x), float(d.z))
		if int(d.ent) >= 0:   # a field shared: the farm a little aside
			var a := float((I.uid * 37) % 360) * PI / 180.0
			p += Vector2(cos(a), sin(a)) * .04
		d.ent = I.uid
		rich = clampf(float(d.rich), .3, 2.0)   # a rich deposit gives more
	var cap := cap_of(k, 1) * rich
	var e := {"id": I.uid, "k": k, "c": int(F.c), "cid": c, "x": p.x, "z": p.y, "cap": cap, "cap0": cap, "v": 0, "dep": dep, "city": city,
		"in": true, "at": dep >= 0, "land": int(ct.land), "inp": {}, "outp": {}, "eq": .95, "st": "ok", "f": 1.0, "lim": {}, "made": 0.0,
		"own": false, "lvl": 1, "rich": rich, "load": 1.0, "zero": 0, "wkl": InfSim.WK0}
	var ins := InfData.ins(k, 0)
	for r in ins:   # the first days' inputs with the works
		e.inp[r] = float(ins[r]) * cap * 2.0
	if float(F.get("mc", 0.0)) > 0:
		e.inp["machinery"] = float(F.mc) * cap / 1000.0 * InfSim.BUF * 2.0
	I.ents.append(e)
	I.uid = int(I.uid) + 1
	_train(I, ct, e)
	InfSim.groups(I)
	return e


## a works' specialists: the town's own people learn the trade, as many as are free of work (the rest later,
## InfEnt.month, or from other towns, InfSim._migrate)
static func _train(I: Dictionary, ct: Dictionary, e: Dictionary) -> void:
	if not ct.has("lab"):
		ct.lab = {}
	var cl: int = int(e.c)
	var want := maxf(2.0, float(InfData.FAC[e.k].get("wk", 0.0)) * float(e.cap) / 1000.0 * 1.05)
	var have := 0.0
	for x in I.ents:
		if int(x.c) == cl and int(x.city) == int(ct.id) and x != e:
			have += float(InfData.FAC[x.k].get("wk", 0.0)) * float(x.cap) / 1000.0
	var need := maxf(0.0, have * 1.05 + want - float(ct.lab.get(cl, 0.0)))
	var n := minf(need, free_hands(ct))
	ct.lab[cl] = float(ct.lab.get(cl, 0.0)) + n


## the town's working people no works employs yet
static func free_hands(ct: Dictionary) -> float:
	var used := 0.0
	for cl in ct.get("lab", {}):
		used += float(ct.lab[cl])
	return maxf(0.0, float(ct.pop) * 1e6 * InfSim.WORK - used)


# ====================================================================== the month
## the experience of the month's value made; the towns teach their people the trades their works lack; the
## ports sell the surplus abroad
static func month(sim: Variant) -> void:
	var I := InfWorld.of(sim)
	if not on(I) or not InfGov.on(sim):
		return
	var G := InfGov.of(sim)
	for c in G.st:
		add_xp(sim, int(c), InfGov.gdp_d(sim, int(c)) * 30.0 / XP_GDP)
		var X: Dictionary = G.st[c]
		X.xp_m = float(X.get("xp_acc", 0.0))
		X.xp_acc = 0.0
		X.port_m = float(X.get("port_acc", 0.0))
		X.port_acc = 0.0
	# the specialists: a town short of them in its passenger group teaches its own
	var SUP: Dictionary = I.get("wk_sd", [{}, {}])[0]
	var DEM: Dictionary = I.get("wk_sd", [{}, {}])[1]
	for ct in I.cities:
		var k := InfSim.kp(I, ct)
		var tk: float = TRAIN * (1.5 if ct.get("bld", {}).has("univ") else 1.0)
		for cl in DEM.get(k, {}):
			var short := float(DEM[k][cl]) - float(SUP.get(k, {}).get(cl, 0.0))
			if short <= 1.0:
				continue
			var n := minf(short * tk, free_hands(ct))
			if not ct.has("lab"):
				ct.lab = {}
			ct.lab[cl] = float(ct.lab.get(cl, 0.0)) + n
	_ports(sim, I)


## a port: the surplus of its town's market abroad, by sea
static func _ports(sim: Variant, I: Dictionary) -> void:
	var seen := {}
	for ct in I.cities:
		if not ct.get("bld", {}).has("port"):
			continue
		var k: int = int(ct.gk.get("road", -1))
		if k < 0 or seen.has(k) or not I.m.has(k):
			continue
		seen[k] = true
		var c: int = int(ct.cid)
		var got := 0.0
		for r in I.m[k].keys():
			if not InfSim.tradeable(r) or InfData.RES[r][3] <= 0:
				continue
			var st: float = float(I.m[k][r])
			var use: float = float(InfSim.kflow(I, k, r)[1])
			var over: float = st - use * PORT_DAYS
			if over <= 0:
				continue
			var s := over * PORT_SH
			I.m[k][r] = st - s
			got += s * float(I.price.get(r, 0.0)) * PORT_K
		if got > 0:
			InfGov.add_cash(sim, c, got)
			var X := InfGov.S(sim, c)
			X.port_acc = float(X.get("port_acc", 0.0)) + got


# ====================================================================== the start
## the money each state starts with
static func start_cash(sim: Variant, c: int) -> float:
	return START + START_POP * InfGov.pop(sim, c)


## the head tax of a month (at its tax rate, as far as its people's stability lets it collect)
static func head_tax(sim: Variant, c: int) -> float:
	var X := InfGov.S(sim, c)
	return HEAD * InfGov.pop(sim, c) * float(X.get("tax", InfGov.TAX0)) / InfGov.TAX0 * (.6 + .4 * float(X.get("stab", .6)))


# ====================================================================== the bots
## one project of a bot's: what its towns lack most that it can make, the inputs its works stand for, an
## improvement of a works that sells all it makes, a town's building when it is rich (false: nothing it can do)
static func ai(sim: Variant, c: int, budget: float) -> bool:
	var I := InfWorld.of(sim)
	for P in InfBuild.of_state(sim, c):   # the materials its sites will still buy (abroad, at the worst)
		budget -= float(P.cost) * InfBuild.MAT_SH * InfBuild.IMP_K * (1.0 - float(P.prog))
	if budget < COST_MIN:
		return false
	var cts: Array = I.cities.filter(func(ct): return int(ct.cid) == c)
	if cts.is_empty():
		return false
	cts.sort_custom(func(a, b): return float(a.pop) > float(b.pop))
	var mine: Array = I.ents.filter(func(e): return int(e.cid) == c)
	# 1. an improvement: a works that sells all it makes, when the points let
	for e in mine:
		var u := up_of(e)
		if u.size() and xp(sim, c) >= float(u[2]) and float(u[0]) * (1.0 - InfBuild.MAT_SH) < budget * .6 \
				and float(e.get("f", 0.0)) >= .85 and float(e.get("load", 0.0)) >= 1.0:
			if order_up(sim, c, int(e.id)).get("tone", "") == "good":
				return true
	# 2. the wants: the towns' needs short (their value), the inputs its works stand for
	var want := {}
	for ct in cts.slice(0, 4):
		for r in ct.get("nd", {}):
			var g: float = float(ct.get("got", {}).get(r, 1.0))
			if g < .85:
				want[r] = float(want.get(r, 0.0)) + float(ct.nd[r]) * float(InfData.RES[r][3]) * (1.0 - g) * (2.0 if r in ["food", "water_p", "power"] else 1.0)
	for e in mine:
		var l: String = str(e.get("lim", ""))
		if l.begins_with("raw:") or l.begins_with("res:"):
			var r := l.substr(4)
			if InfData.RES.has(r):
				want[r] = float(want.get(r, 0.0)) + value_d(e.k, int(e.get("lvl", 1))) * 1.5
		elif l == "pw":
			want["power"] = float(want.get("power", 0.0)) + value_d(e.k, 1)
		elif l == "wt":
			var wr := "water_p" if float(InfData.FAC[e.k].get("wp", 0.0)) > 0 else "water_t"
			want[wr] = float(want.get(wr, 0.0)) + value_d(e.k, 1)
	var rs: Array = want.keys()
	rs.sort_custom(func(a, b): return float(want[a]) > float(want[b]))
	for r in rs.slice(0, 6):
		if _making(sim, c, String(r)):
			continue   # its works of it are being built: wait for them
		if _make(sim, I, c, String(r), cts, budget, 0):
			return true
	# 3. a town's building, when rich
	if budget > 120e6:
		for ct in cts.slice(0, 2):
			for b in ["rail_st", "univ", "port", "airport"]:
				if err_b(sim, c, ct, b) == "" and float(CITY_B[b].cost) < budget * .4:
					if order_b(sim, c, int(ct.id), b).get("tone", "") == "good":
						return true
	return false


## a works of the state's that makes r is being built
static func _making(sim: Variant, c: int, r: String) -> bool:
	for P in InfBuild.of_state(sim, c):
		if String(P.kind) == "ent" and String(P.get("fk", "")) != "" and int(P.get("eid", -1)) < 0 and InfData.FAC[P.fk].out.has(r):
			return true
	return false


## the share of what a works of the type would take of its major input that the town's market has (made a day,
## its stock over a month)
static func _fed(I: Dictionary, ct: Dictionary, k: String, r: String) -> float:
	var kr: int = int(ct.get("gk", {}).get("road", -1))
	if kr < 0 or not I.has("m") or not I.m.has(kr):
		return 0.0
	var want: float = float(InfData.ins(k, 0)[r]) * cap_of(k, 1)
	var have: float = float(InfSim.kflow(I, kr, r)[0]) - float(InfSim.kflow(I, kr, r)[1]) * .8 + float(I.m[kr].get(r, 0.0)) / 30.0
	return clampf(have / maxf(1e-6, want), 0.0, 1.0)


## a works that makes r: in its biggest town that can have one, or on its nearest deposit. Its major inputs
## first: when no town of its has them, a works of those (two steps up the chain at most)
static func _make(sim: Variant, I: Dictionary, c: int, r: String, cts: Array, budget: float, depth: int) -> bool:
	var ks := []
	for k in InfData.FAC:
		var F: Dictionary = InfData.FAC[k]
		if NO.has(k) or F.out.keys()[0] != r or tier(k) > level(sim, c):
			continue
		if F.get("nature", "") in ["sea"]:
			continue
		ks.append(k)
	# the cheapest to run first: no inputs (the sun, the wind, the river, a mine), then by price
	ks.sort_custom(func(a, b): return InfData.ins(a, 0).size() * 1e9 + cost_of(a) < InfData.ins(b, 0).size() * 1e9 + cost_of(b))
	for k in ks:
		if cost_of(k) * (1.0 - InfBuild.MAT_SH) > budget:
			continue
		if is_dep(k):
			var best := -1
			var bd := INF
			for d in I.deps:
				if int(d.cid) != c or String(d.r) != String(InfData.FAC[k].site) or err_dep(sim, c, d, k) != "":
					continue
				var km := float(dep_town(sim, d)[1]) / maxf(.3, float(d.rich))
				if km < bd:
					bd = km
					best = int(d.id)
			if best >= 0 and order(sim, c, k, -1, best).get("tone", "") == "good":
				return true
			continue
		var major: Array = InfData.ins(k, 0).keys().filter(func(x): return not InfSim.minor(k, x) and not InfSim.is_flow(x))
		var best: Dictionary = {}
		var bf := -1.0
		for ct in cts:
			if err_city(sim, c, ct, k) != "":
				continue
			var f := 1.0
			for x in major:
				f = minf(f, _fed(I, ct, k, x))
			if f > bf + .05:
				bf = f
				best = ct
		if best.is_empty():
			continue
		if bf < .5:   # its inputs are not there: a works of them first (or another way to make r)
			if depth < 2:
				for x in major:
					if _fed(I, best, k, x) < .5 and not _making(sim, c, x) and _make(sim, I, c, x, [best] + cts, budget, depth + 1):
						return true
			continue
		if order(sim, c, k, int(best.id)).get("tone", "") == "good":
			return true
	return false
