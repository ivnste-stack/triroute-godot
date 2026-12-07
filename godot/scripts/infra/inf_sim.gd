class_name InfSim
extends RefCounted
## «Інфраструктура»: the world's economy, a day at a time — the economic tick of nine steps:
##   1. nature: the season, the sun, the wind, the rivers;
##   2. the networks and the demand: which settlements and enterprises are connected, what they want today
##      (and the workers there are). A connected group is a market of its own: a settlement alone is one — the
##      factories inside it and its people; an enterprise out of town works only once linked to a settlement;
##   3. electricity: the group's power plants loaded to its demand;
##   4. water, heat and the internet: the intakes, the treatment, the boilers, the data centres;
##   5. cargo: the goods of the group's market to the plants' stores and the settlements' shops;
##   6. production: each enterprise as far as its least resource lets it;
##   7. the people: what the settlements consume and give off (the waste, the sewage);
##   8. finance: the value made, by country;
##   9. the world's development (a month): the settlements grow or their people leave, the prices move.
## The map starts empty: no lines, every town a market of its own living on its own small sources (BASE) — it
## grows only once the player's networks bring it what it needs. What goes along a line, from whom to whom, how
## much of it a line lets through and what it pays: InfFlow. What a step
## needs from a later one it takes from the previous day (the plants need power, the power plants coal, the
## coal mines power…). Electricity, heat, water and the internet are not stored: a day's is the day's.

## not stored: made and used the same day, a country's own
const FLOWS := ["power", "heat", "water_t", "water_p", "internet"]
## goods that stay in their state: fresh concrete, hot asphalt, the sorted fractions, the waste and the sewage
const LOC_G := ["concrete", "asphalt", "rplastic", "rpaper", "waste", "sewage"]
## harvested once a year and stored until the next harvest
const SEASONAL := ["grain", "produce", "fiber"]
const BUF := 6.0          # the days of inputs an enterprise keeps in its store
const C_BUF := 3.0        # the days of goods a settlement's shops keep
const WORK := .42         # the share of the people who work
const NET_WK := .00002    # Gbit/s a worker of a modern enterprise
const KM_DAY := 700.0     # the public logistics: km a day by land
const SEA_DAY := 900.0    # km a day by sea
const T_LAND := .04       # $ a tonne-km by land
const T_SEA := .012       # $ a tonne-km by sea
## the player's networks and what each carries: electricity the power lines, water the water mains, gas and crude
## oil their pipelines, the internet the fibre; every other good the roads. Heat and sewage stay in their town.
const NETS := ["road", "power", "water", "gas", "oil", "net", "pass", "local"]
const NET_OF := {"power": "power", "water_t": "water", "water_p": "water", "gas": "gas", "oil": "oil", "internet": "net",
	"heat": "local", "sewage": "local"}
const KM_ := 1000000      # a group's key: its network's number × KM_ + its root (a settlement's id, or EN_ + an enterprise's)
const EN_ := 500000
## what a settlement gets with no network of the player's: its own wells, gardens and small works give it this
## share of what it needs (and its factories of what they need) — the rest only the player's lines bring
const BASE := .5
const GROW := .05         # a month: a settlement's growth with everything it needs (none on its own sources alone)
const E_GROW := .03       # a month: an enterprise out of town that sells all it makes grows its capacity …
const E_MAX := 3.0        # … up to this many times what it was built with
## an enterprise out of town with no power line or water main: its own diesel generator, its own well
const AUTO := {"power": .5, "water_t": .5, "water_p": .5}
## the workers: specialists of each class of industry (InfData.CLS) live in the settlements (ct.lab). An enterprise
## in a town takes them from its town; one out of town from the settlements a passenger route of the player's
## brings them from — and all the settlements one route joins share their specialists. With no route only the
## locals work there: half at first, and they leave day by day (to nobody in a few months). Every month the
## specialists move where their work is: from the towns where they are idle to those short of them, in their
## state first, then from the other states.
const WK0 := .5
const WK_LEAVE := .97
const MIG := .2           # the share of the idle specialists (or of the shortage) that moves in a month
## the player's money: the fares of what the lines carry (InfFlow); the upkeep of the lines, a year, of what they cost
const UPKEEP := .03
const PRICE_BACK := .04   # a month: the share of the way back to its usual price a resource's price goes
## the share of today in the smoothed numbers (1: the warm-up's last day sets them, InfWorld.init)
static var sm_a := .1
## the days the world works out before the game starts: the stores settle from the generator's full ones
const WARM := 10


## the passenger group an enterprise or a settlement is in (a platform's people fly from its town)
static func kp(I: Dictionary, o: Dictionary) -> int:
	if o.get("k", "") == "oil_rig":
		return int(I.cities[int(o.city)].gk.get("pass", -1))
	return int(o.get("gk", {}).get("pass", -1))


## the share of the workers an enterprise has: those its passenger route's towns have for it, as far as the
## route lets them through (InfFlow)
static func wk_of(I: Dictionary, e: Dictionary) -> float:
	var w := wk_raw(I, e)
	if not e.get("in", false) and I.get("ckeys", {}).has(kp(I, e)):
		w *= InfFlow.thr(I, "pass", InfFlow.mid(e))
	return w


## … the towns' alone, before the route's capacity
static func wk_raw(I: Dictionary, e: Dictionary) -> float:
	var k := kp(I, e)
	if I.get("ckeys", {}).has(k):
		return clampf(float(I.get("wk_k", {}).get(k, {}).get(int(e.c), 1.0)), 0.0, 1.0)
	return float(e.get("wkl", WK0))


## the workers an enterprise needs at its load
static func jobs(e: Dictionary) -> float:
	return float(InfData.FAC[e.k].get("wk", 0.0)) * float(e.cap) * float(e.get("load", 1.0)) / 1000.0


static func net_of(r: String) -> String:
	return NET_OF.get(r, "road")


## the group a settlement or an enterprise trades a resource in (-1: no network carries it there)
static func kof(o: Dictionary, r: String) -> int:
	return int(o.get("gk", {}).get(net_of(r), -1))


static func of(sim: Variant) -> Dictionary:
	return InfWorld.of(sim)


static func _h(a: int, b: int, s: int) -> float:
	return PolProd._hash(a, b, s)


## the day of the year (0…359) and the season (−1 the depth of winter … +1 the height of summer)
static func yday(sim: Variant) -> int:
	return int(sim.date.m) * 30 + int(sim.date.d) - 1


static func season(sim: Variant) -> float:
	return sin(TAU * (yday(sim) - 90) / 360.0)


## the season's weight on a settlement's need of a resource: the heat by the cold (nature's "heat": .1 at the
## height of summer … 1.9 at the depth of winter); the lights, the stoves and the fuel for them a little
const SEA_W := {"heat": 1.0, "power": .08, "fuel": .2, "gas": .3}


static func sea_k(I: Dictionary, c: int, r: String) -> float:
	if not SEA_W.has(r) or not I.has("nat") or not I.nat.has(c):
		return 1.0
	return maxf(.1, 1.0 + float(SEA_W[r]) * (float(I.nat[c].heat) - 1.0))


## the units of the utilities and goods a day: power and heat — MW, water — thousand m³
static func is_flow(r: String) -> bool:
	return FLOWS.has(r)


static func tradeable(r: String) -> bool:
	return not FLOWS.has(r) and not LOC_G.has(r)


# ====================================================================== the start
## the stores at the start and the tables; after InfWorld.init
static func prime(sim: Variant) -> void:
	var I := of(sim)
	var n: int = sim.states.size()
	I.m = {}
	I.fl = {}
	I.fl_s = {}
	I.pool = {}
	I.wk_r = {}
	I.nat = {}
	I.fleet = {}
	I.cfl = {}
	I.cfl_s = {}
	I.cpool = {}
	if not I.has("lk"):
		I.lk = {}   # a network → [[a, b], …]: what it joins (a settlement's id, or EN_ + an enterprise's)
	for c in n:
		I.cfl[c] = {}
		I.cfl_s[c] = {}
		I.cpool[c] = {}
	for e in I.ents:
		var F: Dictionary = InfData.FAC[e.k]
		e.load = 1.0
		e.zero = 0
		e.wkl = WK0
		var ins := InfData.ins(e.k, int(e.v))
		for r in ins:
			e.inp[r] = float(ins[r]) * float(e.cap) * BUF
		if float(F.get("mc", 0.0)) > 0:
			e.inp["machinery"] = float(F.mc) * float(e.cap) / 1000.0 * BUF * 2.0
	for ct in I.cities:
		var nd := InfWorld.city_need(sim, ct)
		for r in nd:
			if not is_flow(r):
				ct.store[r] = float(nd[r]) * C_BUF
	# the countries' centres (their weather)
	I.cen = {}
	for c in n:
		var x := 0.0
		var z := 0.0
		var w := 0.0
		for ct in I.cities:
			if int(ct.cid) == c:
				x += float(ct.x) * float(ct.pop)
				z += float(ct.z) * float(ct.pop)
				w += float(ct.pop)
		I.cen[c] = Vector2(x / w, z / w) if w > 0 else Vector2.ZERO
	I.hist = {"out": [], "short": []}
	groups(I)
	# the specialists: each state's jobs of each class (and a few idle more); those of the jobs the passenger
	# groups reach live in their settlements, the rest (of the enterprises nobody can get to) all over the state
	var J := {}
	var P := {}
	var DK := {}   # a passenger group → a class → its jobs
	var PK := {}   # a passenger group → its people
	for e in I.ents:
		var c: int = int(e.cid)
		if not J.has(c):
			J[c] = {}
		var j: float = float(InfData.FAC[e.k].get("wk", 0.0)) * float(e.cap) / 1000.0
		J[c][int(e.c)] = float(J[c].get(int(e.c), 0.0)) + j * 1.05
		var k := kp(I, e)
		if I.ckeys.has(k):
			if not DK.has(k):
				DK[k] = {}
			DK[k][int(e.c)] = float(DK[k].get(int(e.c), 0.0)) + j
	for ct in I.cities:
		P[int(ct.cid)] = float(P.get(int(ct.cid), 0.0)) + float(ct.pop)
		PK[kp(I, ct)] = float(PK.get(kp(I, ct), 0.0)) + float(ct.pop)
		ct.lab = {}
	var left := J.duplicate(true)
	for ct in I.cities:
		var k := kp(I, ct)
		var c: int = int(ct.cid)
		for cl in DK.get(k, {}):
			var a: float = float(DK[k][cl]) * float(ct.pop) / maxf(.001, float(PK[k]))
			ct.lab[cl] = a
			if left.has(c) and left[c].has(cl):
				left[c][cl] = float(left[c][cl]) - a
	for ct in I.cities:
		var c: int = int(ct.cid)
		for cl in left.get(c, {}):
			ct.lab[cl] = float(ct.lab.get(cl, 0.0)) + maxf(0.0, float(left[c][cl])) * float(ct.pop) / maxf(.001, float(P[c]))
	for e in I.ents:
		if int(e.g) < 0:
			_off(e)
	_nature(sim, I)


# ====================================================================== the networks
## each settlement's and enterprise's group in every network (gk: a network → its key): a settlement alone is
## a group of its own in each; what a network of the player's joins is one. An enterprise inside a town is in its
## town's; out of town it is in no group of a network that does not reach it (-1). It works (g 0) once the
## network of its main good reaches it, else it is off (g -1).
static func groups(I: Dictionary) -> void:
	var nl := 0
	for nk in I.get("lk", {}):
		nl += (I.lk[nk] as Array).size() * 31 + nk.length()
	var gkey := "%d|%d|%d|%d" % [int(I.get("rver", 0)), I.ents.size(), I.cities.size(), nl]
	if String(I.get("g_key", "")) == gkey and I.has("keys") and I.has("ckeys"):
		return   # the lines are as they were: the groups too
	I.g_key = gkey
	var ks := {}
	I.ckeys = {}
	I.kc = {}
	for ni in NETS.size():
		var nk: String = NETS[ni]
		var par := {}
		for ct in I.cities:
			par[int(ct.id)] = int(ct.id)
		for l in I.get("lk", {}).get(nk, []):
			for x in l:
				if not par.has(int(x)):
					par[int(x)] = int(x)
			var a := _root(par, int(l[0]))
			var b := _root(par, int(l[1]))
			if a != b:
				par[maxi(a, b)] = mini(a, b)
		for ct in I.cities:
			if not ct.has("gk"):
				ct.gk = {}
			var k: int = (ni + 1) * KM_ + _root(par, int(ct.id))
			ct.gk[nk] = k
			ks[k] = true
			I.ckeys[k] = true
			I.kc[k] = int(ct.cid)
		for e in I.ents:
			if not e.has("gk"):
				e.gk = {}
			if e.get("in", false):
				e.gk[nk] = int(I.cities[int(e.city)].gk[nk])
				continue
			var n: int = EN_ + int(e.id)
			var k := -1
			if par.has(n):
				k = (ni + 1) * KM_ + _root(par, n)
				ks[k] = true
				if not I.kc.has(k):
					I.kc[k] = int(e.cid)
			e.gk[nk] = k
	for e in I.ents:
		var r0: String = InfData.FAC[e.k].out.keys()[0]
		e.g = 0 if kof(e, r0) >= 0 else -1
		e.miss = "" if int(e.g) >= 0 else net_of(r0)
	# a settlement is on the player's networks once one of them joins it to anyone
	var cnt := {}
	for o in I.cities + I.ents:
		if o.get("in", false):
			continue
		for nk in o.gk:
			if int(o.gk[nk]) >= 0:
				cnt[int(o.gk[nk])] = int(cnt.get(int(o.gk[nk]), 0)) + 1
	for ct in I.cities:
		ct.on = false
		for nk in ct.gk:
			if int(cnt.get(int(ct.gk[nk]), 0)) > 1:
				ct.on = true
	I.keys = ks.keys()
	for k in I.keys:
		for d in ["m", "fl", "fl_s", "pool", "fleet"]:
			if not I[d].has(k):
				I[d][k] = {}


static func _root(par: Dictionary, a: int) -> int:
	while int(par[a]) != a:
		par[a] = par[int(par[a])]
		a = int(par[a])
	return a


## an enterprise no network reaches: idle, grey on the map
static func _off(e: Dictionary) -> void:
	e.yd = 0.0
	e.prev = e.st
	e.st = "off"
	e.f = 0.0
	e.load = 0.0
	e.lim = "conn"
	e.zero = 0


# ====================================================================== the day
static func day(sim: Variant) -> void:
	var I := of(sim)
	if I.is_empty() or not I.has("m") or not I.has("cfl"):
		return
	I.day = int(I.day) + 1
	groups(I)
	I.rx = {}   # a user → a resource → [its group, what the market gave it before the lines' limits] (InfFlow)
	I.uw = {}   # … the utilities it wanted
	for e in I.ents:
		e.yd = 0.0
	_nature(sim, I)                  # 1
	var D := _demand(sim, I)         # 2
	_power(sim, I, D)                # 3
	_water(sim, I, D)                # 4
	_cargo(sim, I)                   # 5
	_produce(sim, I)                 # 6
	_consume(sim, I)                 # 7
	_finance(sim, I)                 # 8
	InfFlow.day(sim, I)              # the lines: the flows, their loads, the fares and the upkeep
	if I.has("gov"):
		InfGov.day(sim)              # «Країна»: the damaged lines mend, the cards wait
	elif not I.has("warm"):
		InfCtr.day(sim)              # the contracts: the board, the progress, the rewards
	I.ver = int(I.ver) + 1


static func month(sim: Variant) -> void:
	var I := of(sim)
	if I.is_empty() or not I.has("m") or not I.has("cfl"):
		return
	_develop(sim, I)                 # 9
	InfGov.month(sim)                # «Країна»: the budgets, the people, the diplomacy, the bots, the wars


# ---------------------------------------------------------------------- 1. nature
static func _nature(sim: Variant, I: Dictionary) -> void:
	var s := season(sim)
	var d: int = int(I.day)
	var yd := yday(sim)
	for c in sim.states.size():
		var cen: Vector2 = I.cen.get(c, Vector2.ZERO) if I.has("cen") else Vector2.ZERO
		var wn := lerpf(_h(d / 3, c, 71), _h(d / 3 + 1, c, 71), float(d % 3) / 3.0)   # the wind: weather of a few days
		var cl := _h(d, c, 13)   # clouds
		var dry := .8 + .3 * _h(d / 30, c, 29)   # a dry or a wet month
		I.nat[c] = {"sun": clampf(.22 * (1.0 + .45 * s) * (.45 + 1.1 * cl), .02, .5), "wind": .35 * (.25 + 1.5 * wn),
			"hydro": clampf((1.0 + .35 * sin(TAU * (yd - 45) / 360.0)) * dry, .4, 1.5), "farm": clampf(1.0 + .9 * s, .1, 1.9),
			"heat": maxf(.1, 1.0 - .9 * s), "cold": InfWorld.cold_at(sim, cen.y)}


static func _nat_f(I: Dictionary, e: Dictionary, F: Dictionary) -> float:
	var N: Dictionary = I.nat[int(e.cid)]
	match F.get("nature", ""):
		"sun":
			return N.sun
		"wind":
			return N.wind
		"hydro":
			return N.hydro
	if F.get("season", false):
		return N.farm
	return 1.0


# ---------------------------------------------------------------------- 2. demand
## the day's wants of each group: the utilities (MW, thousand m³, Gbit/s) and the workers
static func _demand(sim: Variant, I: Dictionary) -> Dictionary:
	var D := {}
	I.dem_e = {}   # a group → a utility → what its enterprises want of it (from scratch they come first: sup)
	for k in I.keys:
		D[k] = {"power": 0.0, "heat": 0.0, "water_t": 0.0, "water_p": 0.0, "internet": 0.0}
	var SUP := {}   # a passenger group → a class → the specialists living there
	var DEM := {}   # … the workers its enterprises want
	for ct in I.cities:
		var k := kp(I, ct)
		if not SUP.has(k):
			SUP[k] = {}
		for cl in ct.get("lab", {}):
			SUP[k][cl] = float(SUP[k].get(cl, 0.0)) + float(ct.lab[cl])
	for e in I.ents:
		var F: Dictionary = InfData.FAC[e.k]
		var k := kp(I, e)
		if not I.ckeys.has(k):   # the locals leave an enterprise no passenger route joins to a settlement
			e.wkl = float(e.get("wkl", WK0)) * WK_LEAVE
		else:
			e.wkl = WK0
		if int(e.g) < 0:
			_off(e)
			continue
		e.load = _load(I, e, F)
		var y: float = float(e.cap) * float(e.load) / 1000.0
		if not F.out.has("power"):
			_udem(I, D, e, "power", float(F.get("pw", 0.0)) * y)
		_udem(I, D, e, "water_t", float(F.get("wt", 0.0)) * y)
		_udem(I, D, e, "water_p", float(F.get("wp", 0.0)) * y)
		var kk := kp(I, e)
		if I.ckeys.has(kk):
			if not DEM.has(kk):
				DEM[kk] = {}
			DEM[kk][int(e.c)] = float(DEM[kk].get(int(e.c), 0.0)) + float(F.get("wk", 0.0)) * y
		if F.get("tc", 0):
			_udem(I, D, e, "internet", float(F.get("wk", 0.0)) * y * NET_WK)
	for ct in I.cities:
		var c: int = int(ct.cid)
		if not ct.has("nd") or int(ct.get("nd_m", -1)) != int(I.day) / 30:   # the needs change with the people: once a month
			ct.nd = InfWorld.city_need(sim, ct)
			ct.nd_m = int(I.day) / 30
		var nd: Dictionary = ct.nd
		for r in FLOWS:
			if nd.has(r):
				_udem(I, D, ct, r, float(nd[r]) * sea_k(I, c, r))
	I.wk_k = {}
	I.wk_sd = [SUP, DEM]
	for k in DEM:
		I.wk_k[k] = {}
		for cl in DEM[k]:
			I.wk_k[k][cl] = clampf(float(SUP.get(k, {}).get(cl, 0.0)) / maxf(1.0, float(DEM[k][cl])), 0.0, 1.0)
	return D


static func _dem(D: Dictionary, k: int, r: String, a: float) -> void:
	if k >= 0 and a > 0:
		D[k][r] += a


## a user's want of a utility: to its group's, and kept for the lines' flows (InfFlow)
static func _udem(I: Dictionary, D: Dictionary, o: Dictionary, r: String, a: float) -> void:
	var k := kof(o, r)
	if k < 0 or a <= 0:
		return
	D[k][r] += a
	if o.has("k"):
		if not I.dem_e.has(k):
			I.dem_e[k] = {}
		I.dem_e[k][r] = float(I.dem_e[k].get(r, 0.0)) + a
	var m := InfFlow.mid(o)
	if not I.uw.has(m):
		I.uw[m] = {}
	var w: Array = I.uw[m].get(r, [k, 0.0])
	w[1] += a
	I.uw[m][r] = w


## how hard a plant runs: no more than its goods can be sold (a stock of weeks of what is used slows it)
static func _load(I: Dictionary, e: Dictionary, F: Dictionary) -> float:
	var r: String = F.out.keys()[0]
	if is_flow(r):
		return 1.0
	var k: int = kof(e, r)
	if k < 0:
		return 1.0
	var fl: Array = kflow(I, k, r)
	var use: float = float(fl[1])
	var st: float = float(I.m[k].get(r, 0.0))
	var days: float = st / maxf(use, float(fl[0]) * .05 + 1.0)
	if SEASONAL.has(r):
		days /= 8.0   # the harvest is stored for the year
	if days > 30:
		return .3
	if days > 15:
		return .65
	return 1.0


# ---------------------------------------------------------------------- 3. electricity
static func _power(sim: Variant, I: Dictionary, D: Dictionary) -> void:
	var gens := {}
	var A := {}
	for k in I.keys:
		gens[k] = []
		A[k] = 0.0
	for e in I.ents:
		var F: Dictionary = InfData.FAC[e.k]
		if not F.out.has("power") or int(e.g) < 0:
			continue
		var k: int = kof(e, "power")
		var R := _ratios(I, e, F, 1.0)
		var av: float = float(e.cap) * float(R[0])
		e.lim = R[1]
		gens[k].append([e, av])
		A[k] += av
	for k in I.keys:
		var want: float = D[k]["power"]
		var ld: float = clampf(want / A[k], 0.0, 1.0) if A[k] > 0 else 0.0
		var made := 0.0
		for g in gens[k]:
			var e: Dictionary = g[0]
			var F: Dictionary = InfData.FAC[e.k]
			var y: float = float(g[1]) * ld
			_run(I, e, F, y, false)
			made += y
			_state(e, float(g[1]) / float(e.cap), _nat_f(I, e, F))   # the sun, the wind, the river: judged by what nature gives today
		I.pool[k]["power"] = [made, want, 0.0]
		_fl(I, k, "power", made, minf(made, want))


# ---------------------------------------------------------------------- 4. water, heat, the internet
static func _water(sim: Variant, I: Dictionary, D: Dictionary) -> void:
	var by := {}
	for k in I.keys:
		by[k] = {"water_t": [], "treatment": [], "pump": [], "heat": [], "internet": [], "chp_heat": 0.0}
	for e in I.ents:
		var F: Dictionary = InfData.FAC[e.k]
		if int(e.g) < 0:
			continue
		if e.k == "chp":
			if kof(e, "heat") >= 0:   # out of town its heat reaches no one
				by[kof(e, "heat")].chp_heat += float(e.cap) * float(e.f) * 1.3
		elif F.out.has("water_t"):
			by[kof(e, "water_t")].water_t.append(e)
		elif e.k == "treatment":
			by[kof(e, "water_p")].treatment.append(e)
		elif F.out.has("water_p"):   # a pumping station: drinking water straight away
			by[kof(e, "water_p")].pump.append(e)
		elif F.out.has("heat"):
			by[kof(e, "heat")].heat.append(e)
		elif F.out.has("internet"):
			by[kof(e, "internet")].internet.append(e)
	for k in I.keys:
		var B: Dictionary = by[k]
		if B.water_t.is_empty() and B.treatment.is_empty() and B.pump.is_empty() and B.heat.is_empty() and B.internet.is_empty() and float(B.chp_heat) <= 0:
			for r in ["water_t", "water_p", "heat", "internet"]:   # nothing of them made here
				I.pool[k][r] = [0.0, D[k][r], 0.0]
			continue
		# the pumping stations give their drinking water first; the treatment the rest
		var dp: float = D[k]["water_p"]
		var ps := []
		var apump := 0.0
		for e in B.pump:
			var R := _ratios(I, e, InfData.FAC[e.k], 1.0)
			ps.append([e, float(e.cap) * float(R[0]), R[1]])
			apump += float(e.cap) * float(R[0])
		var lpump: float = clampf(dp / apump, 0.0, 1.0) if apump > 0 else 0.0
		var made_pump := 0.0
		for s in ps:
			_run(I, s[0], InfData.FAC[s[0].k], float(s[1]) * lpump, false)
			s[0].lim = s[2]
			_state(s[0], float(s[1]) / float(s[0].cap), 1.0)
			made_pump += float(s[1]) * lpump
		# the drinking water first decides how much raw water the treatment takes
		var tr := []
		var at_p := 0.0
		for e in B.treatment:
			var R := _ratios(I, e, InfData.FAC[e.k], 1.0, ["water_t"])
			tr.append([e, float(e.cap) * float(R[0]), R[1]])
			at_p += float(e.cap) * float(R[0])
		var want_p: float = minf(at_p, maxf(0.0, dp - made_pump))
		var dt: float = D[k]["water_t"] + want_p * 1.05
		var src := []
		var at := 0.0
		for e in B.water_t:
			var R := _ratios(I, e, InfData.FAC[e.k], 1.0)
			src.append([e, float(e.cap) * float(R[0]), R[1]])
			at += float(e.cap) * float(R[0])
		var ld: float = clampf(dt / at, 0.0, 1.0) if at > 0 else 0.0
		var made_t := 0.0
		for s in src:
			_run(I, s[0], InfData.FAC[s[0].k], float(s[1]) * ld, false)
			s[0].lim = s[2]
			_state(s[0], float(s[1]) / float(s[0].cap), 1.0)
			made_t += float(s[1]) * ld
		var wt_r: float = clampf(made_t / dt, 0.0, 1.0) if dt > 0 else 1.0
		var made_p := 0.0
		var pl: float = (want_p / at_p if at_p > 0 else 0.0) * wt_r
		for t in tr:
			_run(I, t[0], InfData.FAC[t[0].k], float(t[1]) * pl, false)
			t[0].lim = t[2] if wt_r > .9 else "wt"
			_state(t[0], float(t[1]) * (wt_r if wt_r < .9 else 1.0) / float(t[0].cap), 1.0)
			made_p += float(t[1]) * pl
		made_p += made_pump
		I.pool[k]["water_t"] = [made_t, dt, 0.0]
		I.pool[k]["water_p"] = [made_p, D[k]["water_p"], 0.0]
		_fl(I, k, "water_t", made_t, minf(made_t, dt))
		_fl(I, k, "water_p", made_p, minf(made_p, D[k]["water_p"]))
		# heat: the CHPs give theirs with their power, the boilers the rest
		var dh: float = D[k]["heat"]
		var hs := []
		var ah := 0.0
		for e in B.heat:
			var R := _ratios(I, e, InfData.FAC[e.k], 1.0)
			hs.append([e, float(e.cap) * float(R[0]), R[1]])
			ah += float(e.cap) * float(R[0])
		var rest: float = maxf(0.0, dh - float(B.chp_heat))
		var lh: float = clampf(rest / ah, 0.0, 1.0) if ah > 0 else 0.0
		var made_h: float = float(B.chp_heat)
		for h in hs:
			_run(I, h[0], InfData.FAC[h[0].k], float(h[1]) * lh, false)
			h[0].lim = h[2]
			_state(h[0], float(h[1]) / float(h[0].cap), 1.0)
			made_h += float(h[1]) * lh
		I.pool[k]["heat"] = [made_h, dh, 0.0]
		_fl(I, k, "heat", made_h, minf(made_h, dh))
		# the internet: the data centres
		var an := 0.0
		var ns := []
		for e in B.internet:
			var R := _ratios(I, e, InfData.FAC[e.k], 1.0)
			ns.append([e, float(e.cap) * float(R[0]), R[1]])
			an += float(e.cap) * float(R[0])
		var dn: float = D[k]["internet"]
		var ln: float = clampf(dn / an, 0.0, 1.0) if an > 0 else 0.0
		var made_n := 0.0
		for q in ns:
			_run(I, q[0], InfData.FAC[q[0].k], float(q[1]) * ln, false)
			q[0].lim = q[2]
			_state(q[0], float(q[1]) / float(q[0].cap), 1.0)
			made_n += float(q[1]) * ln
		I.pool[k]["internet"] = [made_n, dn, 0.0]
		_fl(I, k, "internet", made_n, minf(made_n, dn))


## the share of what a group's settlements and plants want of a utility that they get today (none for no group)
## (with no network: an enterprise's own generator and well; a settlement's group: never under its old networks')
static func kratio(I: Dictionary, k: int, r: String) -> float:
	if k < 0:
		return float(AUTO.get(r, 0.0))
	var p: Array = I.pool.get(k, {}).get(r, [1.0, 1.0, 0.0])
	var q: float = clampf(float(p[0]) / float(p[1]), 0.0, 1.0) if float(p[1]) > 0 else 1.0
	if I.has("blank"):
		q = _q_split(I, k, r, p, false)
	return maxf(q, BASE) if I.get("ckeys", {}).has(k) else q


## from scratch (InfEnt): a group's works get their power and water first, its people the rest (the town's own
## small sources give them BASE anyway) — a first power station runs the first factories
static func _q_split(I: Dictionary, k: int, r: String, p: Array, ent: bool) -> float:
	var made: float = float(p[0])
	var want: float = float(p[1])
	var we: float = minf(want, float(I.get("dem_e", {}).get(k, {}).get(r, 0.0)))
	if ent:
		return clampf(made / we, 0.0, 1.0) if we > 0 else 1.0
	var wt := want - we
	return clampf((made - minf(made, we)) / wt, 0.0, 1.0) if wt > 0 else 1.0


## the share of what it wants of a utility a settlement or an enterprise gets today: its group's, as far as the
## lines let it through (InfFlow); a settlement's own small sources give BASE
static func sup(I: Dictionary, o: Dictionary, r: String) -> float:
	var k := kof(o, r)
	if k < 0:
		return float(AUTO.get(r, 0.0))
	var p: Array = I.pool.get(k, {}).get(r, [1.0, 1.0, 0.0])
	var q: float = clampf(float(p[0]) / float(p[1]), 0.0, 1.0) if float(p[1]) > 0 else 1.0
	if I.has("blank"):
		q = _q_split(I, k, r, p, o.has("k"))
	q *= InfFlow.thr(I, net_of(r), InfFlow.mid(o))
	return maxf(q, BASE) if I.get("ckeys", {}).has(k) else q


## the same for a country: all its groups together
static func ratio(I: Dictionary, c: int, r: String) -> float:
	var p: Array = I.get("cpool", {}).get(c, {}).get(r, [1.0, 1.0])
	return clampf(float(p[0]) / float(p[1]), 0.0, 1.0) if float(p[1]) > 0 else 1.0


# ---------------------------------------------------------------------- an enterprise
## [the cycles it can run as a share of its capacity, what limits it] — its inputs (but those in skip),
## the utilities, the workers, the equipment, the internet and the nature
static func _ratios(I: Dictionary, e: Dictionary, F: Dictionary, load: float, skip: Array = []) -> Array:
	if int(e.get("hold", 0)) > int(I.day):   # «Країна»: a strike, a hit in a war, an accident — it stands
		return [0.0, "hold"]
	var f := 1.0
	var lim := ""
	var ins := InfData.ins(e.k, int(e.v))
	var want: float = float(e.cap) * load
	for r in ins:
		if skip.has(r) or want <= 0:
			continue
		var q: float = float(e.inp.get(r, 0.0)) / (float(ins[r]) * want)
		if q < f:
			f = q
			lim = "raw:" + r
	if float(F.get("pw", 0.0)) > 0:
		var q := sup(I, e, "power")
		if q < f:
			f = q
			lim = "pw"
	if float(F.get("wt", 0.0)) > 0 and not F.out.has("power"):
		var q := sup(I, e, "water_t")
		if q < f:
			f = q
			lim = "wt"
	if float(F.get("wp", 0.0)) > 0:
		var q := sup(I, e, "water_p")
		if q < f:
			f = q
			lim = "wt"
	var wk: float = wk_of(I, e)
	if wk < f:
		f = wk
		lim = "wk"
	f = clampf(f, 0.0, 1.0) * float(e.eq)
	if float(e.eq) < .9 and lim == "":
		lim = "mc"
	if F.get("tc", 0):
		var q := sup(I, e, "internet")
		f *= .7 + .3 * q
		if q < .7 and lim == "":
			lim = "tc"
	f *= _nat_f(I, e, F)
	return [f * load, lim]


## the enterprise runs y cycles today: its inputs used from its store, its goods to its group's market
## (to_m false: a utility's output is counted by its step)
static func _run(I: Dictionary, e: Dictionary, F: Dictionary, y: float, to_m: bool = true) -> void:
	var ins := InfData.ins(e.k, int(e.v))
	for r in ins:
		var u: float = minf(float(e.inp.get(r, 0.0)), float(ins[r]) * y)
		e.inp[r] = float(e.inp.get(r, 0.0)) - u
		_fl(I, kof(e, r), r, 0.0, u)
	if to_m:
		for r in F.out:
			var k := kof(e, r)
			if k < 0:
				continue   # no network takes it away
			var o: float = float(F.out[r]) * y
			I.m[k][r] = float(I.m[k].get(r, 0.0)) + o
			_fl(I, k, r, o, 0.0)
	e.f = y / float(e.cap) if float(e.cap) > 0 else 0.0
	e.yd = y
	e.made = float(e.made) * .97 + y * .03
	# the equipment wears out; the machinery it gets mends it
	var mc: float = float(F.get("mc", 0.0)) * y / 1000.0
	if mc > 0:
		var got: float = minf(float(e.inp.get("machinery", 0.0)), mc)
		e.inp["machinery"] = float(e.inp.get("machinery", 0.0)) - got
		_fl(I, kof(e, "machinery"), "machinery", 0.0, got)
		var q: float = got / mc
		e.eq = clampf(float(e.eq) + (.0012 * q - .0015 * (1.0 - q)) * (y / float(e.cap)), .3, 1.0)


## its state from how much of its capacity it runs and how much it would (want: the load the market lets)
static func _state(e: Dictionary, f: float, want: float) -> void:
	var q: float = f / maxf(.01, want)
	e.prev = e.st
	if q >= .9:
		e.st = "ok"
	elif q >= .15:
		e.st = "short"
	else:
		e.st = "stop"


static func _fl(I: Dictionary, k: int, r: String, made: float, used: float) -> void:
	if k < 0:
		return
	var a: Array = I.fl[k].get(r, [0.0, 0.0, 0.0, 0.0])
	a[0] += made
	a[1] += used
	I.fl[k][r] = a


# ---------------------------------------------------------------------- 5. cargo
## the group's market gives out what it has: to the plants' stores, the settlements' shops, the fleets. What the
## market lacks the old trade of a network with a settlement in it brings, up to BASE of a day's need — to the
## shops and to the enterprises of that network (not to an enterprise no network joins to a settlement)
static func _cargo(sim: Variant, I: Dictionary) -> void:
	var blank := I.has("blank")   # «Країна» from scratch: the towns' small works serve the shops, not a factory's main inputs (InfEnt)
	var W := {}
	var tot := {}
	for k in I.keys:
		W[k] = {}
		tot[k] = {}
	for e in I.ents:
		if int(e.g) < 0:
			continue
		var F: Dictionary = InfData.FAC[e.k]
		var ins := InfData.ins(e.k, int(e.v))
		var y: float = float(e.cap) * float(e.load) * _nat_f(I, e, F)
		var m := InfFlow.mid(e)
		for r in ins:
			if is_flow(r):
				continue
			var w: float = float(ins[r]) * y * BUF - float(e.inp.get(r, 0.0))
			if w > 0:   # in a settlement's network its own small sources bring up to BASE of a day; else only what is there
				_want(W, tot, kof(e, r), r, e.inp, w, float(ins[r]) * y, m, not blank or minor(e.k, r))
		var mc: float = float(F.get("mc", 0.0)) * y / 1000.0 * BUF * 2.0 - float(e.inp.get("machinery", 0.0))
		if mc > 0:
			_want(W, tot, kof(e, "machinery"), "machinery", e.inp, mc, float(F.get("mc", 0.0)) * y / 1000.0, m)
	var pop := {}
	for ct in I.cities:
		var nd: Dictionary = ct.nd
		var kr := kof(ct, "vehicles")
		pop[kr] = float(pop.get(kr, 0.0)) + float(ct.pop)
		for r in nd:
			if is_flow(r):
				continue
			var sk := sea_k(I, int(ct.cid), r)
			var w: float = float(nd[r]) * sk * C_BUF - float(ct.store.get(r, 0.0))
			if w > 0:
				_want(W, tot, kof(ct, r), r, ct.store, w, float(nd[r]) * sk, int(ct.id))
	for k in pop:   # the group's own lorries, buses and trains: new vehicles for the worn ones
		var w: float = InfWorld.FLEET * float(pop[k]) * C_BUF - float(I.fleet[k].get("vehicles", 0.0))
		if w > 0:
			_want(W, tot, k, "vehicles", I.fleet[k], w, InfWorld.FLEET * float(pop[k]))
	var ck: Dictionary = I.get("ckeys", {})
	for k in I.keys:
		for r in W[k]:
			var have: float = maxf(0.0, float(I.m[k].get(r, 0.0)))
			var t: float = float(tot[k][r])
			if t <= 0:
				continue
			var q: float = minf(1.0, have / t)
			var out := 0.0
			for w in W[k][r]:
				var meant: float = float(w[1]) * q
				var got: float = meant
				if int(w[3]) >= 0:   # as much as the lines let through (InfFlow); the rest stays at the market
					got *= InfFlow.thr(I, net_of(r), int(w[3]))
					var rx: Dictionary = I.rx.get(int(w[3]), {})
					var a: Array = rx.get(r, [k, 0.0])
					a[1] += meant
					rx[r] = a
					I.rx[int(w[3])] = rx
				out += got
				if ck.has(k) and net_of(r) == "road" and w[4]:   # the town's own small works and gardens: up to BASE of a day's need (what a pipe carries — gas, crude — comes only from its wells)
					got += clampf(BASE * float(w[2]) - got, 0.0, float(w[1]) - got)
				w[0][r] = float(w[0].get(r, 0.0)) + got
			I.m[k][r] = have - out


static func _want(W: Dictionary, tot: Dictionary, k: int, r: String, store: Dictionary, a: float, day: float, m: int = -1, base: bool = true) -> void:
	if k < 0:
		return
	if not W[k].has(r):
		W[k][r] = []
	W[k][r].append([store, a, day, m, base])
	tot[k][r] = float(tot[k].get(r, 0.0)) + a


static var _minor := {}


## a minor input of a works: worth less than MINOR of what it makes (the fuel of a quarry, the paper of a mill) —
## the town's small trade brings it even to a works from scratch (InfEnt)
const MINOR := .1


static func minor(k: String, r: String) -> bool:
	var key := k + "|" + r
	if not _minor.has(key):
		var F: Dictionary = InfData.FAC[k]
		var ov := 0.0
		for o in F.out:
			ov += float(F.out[o]) * float(InfData.RES[o][3])
		_minor[key] = float(InfData.ins(k, 0).get(r, 0.0)) * float(InfData.RES[r][3]) < ov * MINOR
	return bool(_minor[key])


# ---------------------------------------------------------------------- 6. production
static func _produce(sim: Variant, I: Dictionary) -> void:
	for e in I.ents:
		if int(e.g) < 0:
			continue
		var F: Dictionary = InfData.FAC[e.k]
		var r0: String = F.out.keys()[0]
		if is_flow(r0):
			continue
		var R := _ratios(I, e, F, float(e.load))
		e.lim = R[1]
		_run(I, e, F, float(e.cap) * float(R[0]))
		_state(e, float(R[0]), float(e.load) * _nat_f(I, e, F))


# ---------------------------------------------------------------------- 7. the people
static func _consume(sim: Variant, I: Dictionary) -> void:
	# yesterday's waste and sewage nobody took: to the landfill and the rivers
	var left := {}   # a group: [the waste, the sewage nobody took, its people]
	for k in I.keys:
		left[k] = [float(I.m[k].get("waste", 0.0)), float(I.m[k].get("sewage", 0.0)), 0.0]
		I.m[k]["waste"] = 0.0
		I.m[k]["sewage"] = 0.0
	for ct in I.cities:
		var c: int = int(ct.cid)
		var nd: Dictionary = ct.nd
		var got := {}
		for r in nd:
			var need: float = float(nd[r]) * sea_k(I, int(ct.cid), r)
			if is_flow(r):
				got[r] = sup(I, ct, r)
			else:
				var t: float = minf(float(ct.store.get(r, 0.0)), need)
				ct.store[r] = float(ct.store.get(r, 0.0)) - t
				got[r] = t / need if need > 0 else 1.0
				_fl(I, kof(ct, r), r, 0.0, t)
		# the needs by their groups (the table of deficits): half the worst of a group, half their mean — what is
		# brought shows at once, what is missing still weighs most
		var grp := {}
		var gs := {}   # a group → [the sum, the count]
		for r in got:
			var g: String = InfData.NEED[r][2]
			if int(ct.lvl) < int(InfData.NEED[r][1]):
				continue   # a need this settlement only develops by: not a basic one yet
			grp[g] = minf(float(grp.get(g, 1.0)), float(got[r]))
			var a: Array = gs.get(g, [0.0, 0])
			a[0] += float(got[r])
			a[1] += 1
			gs[g] = a
		for g in grp:
			grp[g] = float(grp[g]) * .5 + float(gs[g][0]) / int(gs[g][1]) * .5
		for g in grp:
			ct.sat[g] = float(ct.sat[g]) * (1.0 - sm_a) + float(grp[g]) * sm_a if ct.sat.has(g) else float(grp[g])
		ct.got = got
		for r in InfData.OUT_CITY:
			var o: float = float(InfData.OUT_CITY[r]) * float(ct.pop)
			var k := kof(ct, r)
			I.m[k][r] = float(I.m[k].get(r, 0.0)) + o
			_fl(I, k, r, o, 0.0)
		left[kof(ct, "waste")][2] += float(ct.pop)
		if kof(ct, "sewage") != kof(ct, "waste"):
			left[kof(ct, "sewage")][2] += float(ct.pop)
	# the groups' own fleets of lorries, buses and trains wear out: new vehicles replace them
	for k in I.keys:
		var fl_: Dictionary = I.fleet[k]
		var v: float = minf(float(fl_.get("vehicles", 0.0)), InfWorld.FLEET * float(left[k][2]))
		fl_["vehicles"] = float(fl_.get("vehicles", 0.0)) - v
		_fl(I, k, "vehicles", 0.0, v)
	var inside := _inside(I)
	for ct in I.cities:
		var Lw: Array = left[kof(ct, "waste")]
		var Ls: Array = left[kof(ct, "sewage")]
		var dirt: float = float(Lw[0]) / maxf(1.0, float(InfData.OUT_CITY.waste) * float(Lw[2])) * .5 + float(Ls[1]) / maxf(1.0, float(InfData.OUT_CITY.sewage) * float(Ls[2])) * .5
		dirt *= .4   # the old landfills and sewers take the rest
		ct.pol = clampf(float(ct.pol) * .99 + dirt * .01, 0.0, 1.0)
		ct.sat["waste"] = 1.0 - float(ct.pol)
		ct.health = clampf(float(ct.health) * .98 + float(ct.sat.get("health", 1.0)) * (1.0 - float(ct.pol) * .3) * .02, 0.0, 1.0)
		var life := 0.0
		var n := 0
		for g in ["base", "energy", "life", "fuel", "build"]:
			if ct.sat.has(g):
				life += float(ct.sat[g])
				n += 1
		ct.life = life / maxi(1, n)
		ct.st = _city_state(ct, inside.get(int(ct.id), [0, 0, 0]))


static func _inside(I: Dictionary) -> Dictionary:
	var inside := {}   # the enterprises inside each settlement: [how many, how many short, how many stopped]
	for e in I.ents:
		if e.get("in", false):
			var a: Array = inside.get(int(e.city), [0, 0, 0])
			a[0] += 1
			if e.st != "ok":
				a[1] += 1
			if e.st == "stop" or e.st == "off":
				a[2] += 1
			inside[int(e.city)] = a
	return inside


## the player's networks changed (a line laid or taken up): the groups again, the stores of the groups joined
## put together, and the states at once — what a network reaches starts work, what it no longer reaches stops
static func refresh(I: Dictionary) -> void:
	if not I.has("m"):
		return
	var was := []
	for o in I.cities + I.ents:
		was.append(o.get("gk", {}).duplicate())
	groups(I)
	var to := {}
	var i := 0
	for o in I.cities + I.ents:
		for nk in was[i]:
			var a: int = int(was[i][nk])
			var b: int = int(o.gk.get(nk, -1))
			if a >= 0 and b >= 0 and a != b and not I.keys.has(a) and not to.has(a):
				to[a] = b
		i += 1
	for a in to:
		for d in ["m", "fleet"]:
			if I[d].has(a):
				var dst: Dictionary = I[d][to[a]]
				for r in I[d][a]:
					dst[r] = float(dst.get(r, 0.0)) + float(I[d][a][r])
	for d in ["m", "fl", "fl_s", "pool", "fleet"]:
		for k in I[d].keys():
			if not I.keys.has(k):
				I[d].erase(k)
	for e in I.ents:
		if int(e.g) < 0:
			if e.st != "off":
				_off(e)
		elif e.st == "off":
			e.st = "ok"
			e.lim = ""
			e.load = 1.0
	var inside := _inside(I)
	for ct in I.cities:
		ct.st = _city_state(ct, inside.get(int(ct.id), [0, 0, 0]))


## a settlement's state on the map, by its economy: none of the player's networks reach it yet (off), or how its
## basic needs are met
static func _city_state(ct: Dictionary, _ins: Array) -> String:
	if not ct.get("on", false):
		return "off"
	var q := 1.0
	for g in ["base", "energy", "health", "fuel", "life"]:
		if ct.sat.has(g):
			q = minf(q, float(ct.sat[g]))
	if q < .4:
		return "stop"
	if q < .8:
		return "short"
	return "ok"


# ---------------------------------------------------------------------- 8. finance
static func _finance(sim: Variant, I: Dictionary) -> void:
	# the day's counters into the smoothed day (made, used), by group and by country; the value each country made
	var n: int = sim.states.size()
	var day_c := {}
	var val := {}
	for c in n:
		day_c[c] = {}
		val[c] = 0.0
		I.cpool[c] = {}
	for k in I.keys:
		var c: int = int(I.kc.get(k, 0))
		var fk: Dictionary = I.fl[k]
		var fs: Dictionary = I.fl_s[k]
		var dcc: Dictionary = day_c[c]
		for r in fk:
			var a: Array = fk[r]
			var a0: float = a[0]
			var a1: float = a[1]
			val[c] += a0 * float(I.price.get(r, 0.0))
			var s: Array = fs.get(r, [0.0, 0.0, 0.0, 0.0])
			var dc: Array = dcc.get(r, [0.0, 0.0, 0.0, 0.0])
			s[0] = float(s[0]) * (1.0 - sm_a) + a0 * sm_a
			s[1] = float(s[1]) * (1.0 - sm_a) + a1 * sm_a
			s[2] = float(s[2]) * (1.0 - sm_a) + float(a[2]) * sm_a
			s[3] = float(s[3]) * (1.0 - sm_a) + float(a[3]) * sm_a
			dc[0] += a0
			dc[1] += a1
			dc[2] += float(a[2])
			dc[3] += float(a[3])
			fs[r] = s
			dcc[r] = dc
		if not fk.is_empty():
			I.fl[k] = {}
		for r in I.pool[k]:
			var p: Array = I.pool[k][r]
			var cp: Array = I.cpool[c].get(r, [0.0, 0.0])
			cp[0] += minf(float(p[0]), float(p[1]))
			cp[1] += float(p[1])
			I.cpool[c][r] = cp
	for c in n:
		for r in day_c[c]:
			var s: Array = I.cfl_s[c].get(r, [0.0, 0.0, 0.0, 0.0])
			for i in 4:
				s[i] = float(s[i]) * (1.0 - sm_a) + float(day_c[c][r][i]) * sm_a
			I.cfl_s[c][r] = s
		I.c[c].out_d = float(I.c[c].get("out_d", val[c])) * (1.0 - sm_a) + float(val[c]) * sm_a


static func _ent(I: Dictionary, id: int) -> Dictionary:
	if id >= 0 and id < I.ents.size() and int(I.ents[id].id) == id:
		return I.ents[id]
	for e in I.ents:
		if int(e.id) == id:
			return e
	return {}


## a group's smoothed day of a resource: [made, used, -, -]
static func kflow(I: Dictionary, k: int, r: String) -> Array:
	if I.fl_s.has(k) and I.fl_s[k].has(r):
		return I.fl_s[k][r]
	return [0.0, 0.0, 0.0, 0.0]


## a country's smoothed day of a resource: [made, used, exported, imported]
static func flow(I: Dictionary, c: int, r: String) -> Array:
	if I.has("cfl_s") and I.cfl_s.has(c) and I.cfl_s[c].has(r):
		return I.cfl_s[c][r]
	return [0.0, 0.0, 0.0, 0.0]


## the world's smoothed day of a resource
static func world_flow(I: Dictionary, r: String) -> Array:
	var s := [0.0, 0.0, 0.0, 0.0]
	for c in I.c:
		var a := flow(I, int(c), r)
		for i in 4:
			s[i] += float(a[i])
	return s


# ---------------------------------------------------------------------- 9. the world's development (a month)
static func _develop(sim: Variant, I: Dictionary) -> void:
	# the prices: what the world uses more than it makes gets dearer
	for r in InfData.RES:
		if float(InfData.RES[r][3]) <= 0:
			continue
		var w := world_flow(I, r)
		var st := 0.0
		for c in I.m:
			st += float(I.m[c].get(r, 0.0))
		var days: float = st / maxf(1.0, float(w[1]))
		var k: float = 1.0   # the markets' stocks in days of use: short — dearer, overfull — cheaper, by steps
		if days < 2:
			k = 1.08
		elif days < 5:
			k = 1.04
		elif days > 40:
			k = .94
		elif days > 20:
			k = .97
		var p0: float = float(InfData.RES[r][3])
		var p: float = float(I.price[r]) * k
		p += (p0 - p) * PRICE_BACK   # the long contracts and the other markets pull it back to its usual
		I.price[r] = clampf(p, p0 * .5, p0 * 2.5)
	_migrate(sim, I)
	# the settlements: grow when they live well, lose people when the basics fail for long
	var moved := {}
	for ct in I.cities:
		var b: float = minf(float(ct.sat.get("base", 1.0)), float(ct.sat.get("energy", 1.0)))
		var lvl0: int = int(ct.lvl)
		var g := 0.0
		if b < BASE - .05:   # worse than its own sources give: people leave
			g = -.004 * (BASE - b) / BASE - .001
			moved[int(ct.cid)] = float(moved.get(int(ct.cid), 0.0)) - float(ct.pop) * g
		elif ct.get("on", false) or I.has("blank"):   # on the player's networks (from scratch: whatever brings it, its own works too): each of its needs the networks bring over what its own sources give: it grows by their average
			var up := 0.0
			var n := 0
			for r in ct.get("got", {}):
				if int(ct.lvl) >= int(InfData.NEED[r][1]):
					up += clampf((float(ct.got[r]) - BASE) / (1.0 - BASE), 0.0, 1.0)
					n += 1
			g = GROW * up / maxi(1, n) * (.5 + .5 * float(ct.health))
		ct.erase("cap_b")
		if I.has("blank") and g > 0:   # from scratch: a big city wants its railway station, a metropolis its airport (InfEnt)
			g *= InfEnt.GROW_K
			for lv in InfEnt.LVL_NEED:
				var th: float = float(InfData.LVL[lv][1])
				if not ct.get("bld", {}).has(InfEnt.LVL_NEED[lv]) and float(ct.pop) * (1.0 + g) >= th:
					g = maxf(0.0, th * .999 / float(ct.pop) - 1.0)
					ct.cap_b = InfEnt.LVL_NEED[lv]
					break
		ct.grow = g
		ct.pop = maxf(.002, float(ct.pop) * (1.0 + g))
		ct.lvl = InfData.lvl_of(float(ct.pop))
		if int(ct.lvl) != lvl0:
			news(sim, "up" if int(ct.lvl) > lvl0 else "down", ("%s виросло до рівня «%s»" if int(ct.lvl) > lvl0 else "%s скоротилося до рівня «%s»") % [ct.name, InfData.LVL[int(ct.lvl)][0]], int(ct.cid))
		if g < 0 and int(ct.lvl) >= 2:
			news(sim, "bad", "Люди виїжджають із міста %s: бракує води, їжі чи енергії" % ct.name, int(ct.cid))
	# the enterprises that sell all they make grow (their capacity), up to E_MAX times what they were built with
	for e in I.ents:
		if e.get("in", false) or int(e.g) < 0:
			continue
		if not e.has("cap0"):
			e.cap0 = float(e.cap)
		if float(e.f) >= .8 and float(e.get("load", 1.0)) >= 1.0 and float(e.cap) < float(e.cap0) * E_MAX:
			e.cap = minf(float(e.cap) * (1.0 + E_GROW), float(e.cap0) * E_MAX)
	# those who leave go to the best city of their state
	for c in moved:
		var best: Dictionary = {}
		for ct in I.cities:
			if int(ct.cid) == c and (best.is_empty() or float(ct.life) > float(best.life)):
				best = ct
		if not best.is_empty() and float(best.life) > .8:
			best.pop = float(best.pop) + float(moved[c]) * .6
	var tot := 0.0
	var sh := 0
	for c in I.c:
		tot += float(I.c[c].get("out_d", 0.0))
	for e in I.ents:
		if e.st in ["stop", "off"]:
			sh += 1
	I.hist.out.append(tot)
	I.hist.short.append(sh)
	for k in I.hist:
		if I.hist[k].size() > 60:
			I.hist[k].pop_front()


## the specialists move to their work: from the passenger groups where they are idle to those short of them —
## in their own state first, then across the borders; they settle in the town of the group nearest to the work
static func _migrate(sim: Variant, I: Dictionary) -> void:
	if not I.has("wk_sd"):
		return
	var SUP: Dictionary = I.wk_sd[0]
	var DEM: Dictionary = I.wk_sd[1]
	var kc := {}   # a passenger group → its state (its first settlement's) and its settlements
	var members := {}
	for ct in I.cities:
		var k := kp(I, ct)
		if not members.has(k):
			members[k] = []
			kc[k] = int(ct.cid)
		members[k].append(ct)
	var abroad := 0.0
	for cl in InfData.CLS.size():
		var idle := {}
		var short := {}
		for k in members:
			var sp: float = float(SUP.get(k, {}).get(cl, 0.0))
			var dm: float = float(DEM.get(k, {}).get(cl, 0.0))
			if sp > dm * 1.05 + 1.0:
				idle[k] = (sp - dm) * MIG
			elif dm > sp + 1.0:
				short[k] = (dm - sp) * MIG
		if idle.is_empty() or short.is_empty():
			continue
		for pass_ in 2:   # 0: in the state, 1: from abroad
			for k in short:
				for f in idle:
					if float(short[k]) <= 0:
						break
					if float(idle[f]) <= 0 or (pass_ == 0) != (int(kc[f]) == int(kc[k])):
						continue
					var n: float = minf(float(idle[f]), float(short[k]))
					idle[f] = float(idle[f]) - n
					short[k] = float(short[k]) - n
					_move(I, members[f], members[k], cl, n, DEM.get(k, {}))
					if pass_ == 1:
						abroad += n
	if abroad > 2000:
		news(sim, "info", "За роботою переїхали з інших держав %s фахівців" % Ui.grp(roundi(abroad)))


## n specialists of a class from the settlements of one group (from each by its share) to the one of another
## nearest to that group's work
static func _move(I: Dictionary, from: Array, to: Array, cl: int, n: float, dem: Dictionary) -> void:
	var have := 0.0
	for ct in from:
		have += float(ct.lab.get(cl, 0.0))
	if have <= 0:
		return
	for ct in from:
		var x: float = n * float(ct.lab.get(cl, 0.0)) / have
		ct.lab[cl] = float(ct.lab.get(cl, 0.0)) - x
		ct.pop = maxf(.002, float(ct.pop) - x / WORK / 1e6)
	var dst: Dictionary = to[0]
	if to.size() > 1:   # the town nearest to the work of the class
		var best := INF
		for ct in to:
			var d := 0.0
			for e in I.ents:
				if int(e.c) == cl and kp(I, e) == kp(I, ct) and not e.get("in", false):
					d = minf(d if d > 0 else INF, Vector2(e.x - ct.x, e.z - ct.z).length())
			if d > 0 and d < best:
				best = d
				dst = ct
	dst.lab[cl] = float(dst.lab.get(cl, 0.0)) + n
	dst.pop = float(dst.pop) + n / WORK / 1e6


static func news(sim: Variant, kind: String, text: String, cid: int = -1) -> void:
	var I := of(sim)
	I.news.push_front({"k": kind, "t": text, "c": cid, "date": Ui.date_str(sim.date)})
	if I.news.size() > 80:
		I.news.pop_back()


# ====================================================================== for the interface
## an enterprise's six needs: [id, the share it has (0…1, -1 not needed), what]
static func needs(sim: Variant, e: Dictionary) -> Array:
	var I := of(sim)
	var F: Dictionary = InfData.FAC[e.k]
	var out := []
	var ins := InfData.ins(e.k, int(e.v))
	var raw := 1.0
	var worst := ""
	for r in ins:
		var q: float = clampf(float(e.inp.get(r, 0.0)) / maxf(.001, float(ins[r]) * float(e.cap) * BUF), 0.0, 1.0)
		if q < raw:
			raw = q
			worst = r
	out.append(["raw", raw if ins.size() else -1.0, (InfData.rn(worst) if worst != "" else "")])
	out.append(["pw", sup(I, e, "power") if float(F.get("pw", 0.0)) > 0 else -1.0, ""])
	var w := -1.0
	if float(F.get("wt", 0.0)) > 0 and not F.out.has("power"):
		w = sup(I, e, "water_t")
	if float(F.get("wp", 0.0)) > 0:
		w = minf(w if w >= 0 else 1.0, sup(I, e, "water_p"))
	out.append(["wt", w, ""])
	out.append(["wk", wk_of(I, e) if float(F.get("wk", 0.0)) > 0 else -1.0, ""])
	out.append(["mc", float(e.eq) if float(F.get("mc", 0.0)) > 0 else -1.0, ""])
	out.append(["tc", sup(I, e, "internet") if F.get("tc", 0) else -1.0, ""])
	return out


## why an enterprise does not run in full, in words
static func why(e: Dictionary) -> String:
	var l: String = str(e.get("lim", ""))
	if l == "conn":
		var nk: String = str(e.get("miss", "road"))
		return "Не підключено: потрібна мережа «%s» до міста" % InfData.NET[nk][0] if InfData.NET.has(nk) else "Не підключено: проведіть до нього мережу від міста"
	if l.begins_with("raw:"):
		return "Бракує сировини: %s" % InfData.rn(l.substr(4))
	match l:
		"pw":
			return "Бракує електроенергії"
		"wt":
			return "Бракує води"
		"wk":
			return "Бракує працівників"
		"mc":
			return "Зношене обладнання"
		"tc":
			return "Слабкий зв'язок"
		"hold":
			return "Стоїть: страйк, аварія чи удар"
	if float(e.get("load", 1.0)) < 1.0:
		return "Склади повні: продукцію не встигають продати"
	return ""


## the deficits now: a state, a resource and how much of its want it gets (utilities and the settlements' goods)
static func shortages(sim: Variant, c: int) -> Array:
	var I := of(sim)
	var out := []
	for r in FLOWS:
		var q := ratio(I, c, r)
		if q < .97 and float(I.cpool.get(c, {}).get(r, [0, 0])[1]) > 0:
			out.append([r, q])
	var got := {}
	var n := 0
	for ct in I.cities:
		if int(ct.cid) != c or not ct.has("got"):
			continue
		n += 1
		for r in ct.got:
			if not is_flow(r):
				got[r] = float(got.get(r, 0.0)) + float(ct.got[r])
	for r in got:
		var q: float = float(got[r]) / maxi(1, n)
		if q < .97:
			out.append([r, q])
	out.sort_custom(func(a, b): return a[1] < b[1])
	return out
