class_name InfSim
extends RefCounted
## «Інфраструктура»: the world's economy, a day at a time — the economic tick of nine steps:
##   1. nature: the season, the sun, the wind, the rivers;
##   2. demand: what the enterprises and the settlements want today (and the workers there are);
##   3. electricity: the power plants loaded to the demand, neighbours sharing their surplus;
##   4. water, heat and the internet: the intakes, the treatment, the boilers, the data centres;
##   5. cargo: the goods to the plants' stores and the settlements; the states trading what they lack
##      (with the tariffs, the distance and the days on the way);
##   6. production: each enterprise as far as its least resource lets it;
##   7. the people: what the settlements consume and give off (the waste, the sewage);
##   8. finance: the value made, the trade;
##   9. the world's development (a month): the settlements grow or their people leave, the prices move.
## What a step needs from a later one it takes from the previous day (the plants need power, the power plants
## coal, the coal mines power…). Electricity, heat, water and the internet are not stored: a day's is the day's.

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


static func of(sim: Variant) -> Dictionary:
	return InfWorld.of(sim)


static func _h(a: int, b: int, s: int) -> float:
	return PolProd._hash(a, b, s)


## the day of the year (0…359) and the season (−1 the depth of winter … +1 the height of summer)
static func yday(sim: Variant) -> int:
	return int(sim.date.m) * 30 + int(sim.date.d) - 1


static func season(sim: Variant) -> float:
	return sin(TAU * (yday(sim) - 90) / 360.0)


## the units of the utilities and goods a day: power and heat — MW, water — thousand m³
static func is_flow(r: String) -> bool:
	return FLOWS.has(r)


static func tradeable(r: String) -> bool:
	return not FLOWS.has(r) and not LOC_G.has(r)


# ====================================================================== the start
## the starting stocks and the tables (distances, who can trade with whom); after InfWorld.init
static func prime(sim: Variant) -> void:
	var I := of(sim)
	var n: int = sim.states.size()
	I.m = {}
	I.inb = {}
	I.fl = {}
	I.fl_s = {}
	I.pool = {}
	I.wk_r = {}
	I.nat = {}
	for c in n:
		I.m[c] = {}
		I.inb[c] = {}
		I.fl[c] = {}
		I.pool[c] = {}
		I.wk_r[c] = 1.0
		I.fl_s[c] = {}
		var dem: Dictionary = I.c[c].get("dem", {})
		for r in dem:
			if tradeable(r) or LOC_G.has(r):
				I.m[c][r] = float(dem[r]) * (60.0 if SEASONAL.has(r) else 8.0)   # the winter: last autumn's harvest in the granaries
			I.fl_s[c][r] = [0.0, float(dem[r]), 0.0, 0.0]   # made, used, exported, imported (a day, smoothed)
	for e in I.ents:
		var F: Dictionary = InfData.FAC[e.k]
		e.load = 1.0
		e.zero = 0
		var ins := InfData.ins(e.k, int(e.v))
		for r in ins:
			e.inp[r] = float(ins[r]) * float(e.cap) * BUF
		if float(F.get("mc", 0.0)) > 0:
			e.inp["machinery"] = float(F.mc) * float(e.cap) / 1000.0 * BUF * 2.0
		for r in F.out:
			var fl: Array = I.fl_s[int(e.cid)].get(r, [0.0, 0.0, 0.0, 0.0])
			fl[0] += float(F.out[r]) * float(e.cap)
			I.fl_s[int(e.cid)][r] = fl
	for ct in I.cities:
		var nd := InfWorld.city_need(sim, ct)
		for r in nd:
			if not is_flow(r):
				ct.store[r] = float(nd[r]) * C_BUF
	# the countries' centres, their lands and ports, and the distances between them
	I.cen = {}
	I.lands = {}
	for c in n:
		var x := 0.0
		var z := 0.0
		var w := 0.0
		var ls := {}
		for ct in I.cities:
			if int(ct.cid) == c:
				x += float(ct.x) * float(ct.pop)
				z += float(ct.z) * float(ct.pop)
				w += float(ct.pop)
				ls[int(ct.land)] = true
		I.cen[c] = Vector2(x / w, z / w) if w > 0 else Vector2.ZERO
		I.lands[c] = ls.keys()
	# a state reaches the sea through its own port or the nearest port of its land
	var gate := {}
	for a in n:
		var best := -1
		var bk := INF
		for b in n:
			if not I.c[b].port or not _same_land(I, a, b):
				continue
			var km := Vector2(I.cen[a] - I.cen[b]).length() * InfWorld.KM_U
			if km < bk:
				bk = km
				best = b
		gate[a] = best
	I.route = {}   # a state → [[another, km, days, $ a tonne, by sea], …] cheapest first
	for a in n:
		var rs := []
		for b in n:
			if a == b:
				continue
			var km := Vector2(I.cen[a] - I.cen[b]).length() * InfWorld.KM_U
			if _same_land(I, a, b):
				rs.append([b, km, 1 + int(km / KM_DAY), km * T_LAND, false])
			elif int(gate[a]) >= 0 and int(gate[b]) >= 0:
				var ga: int = gate[a]
				var gb: int = gate[b]
				var l1 := Vector2(I.cen[a] - I.cen[ga]).length() * InfWorld.KM_U
				var l2 := Vector2(I.cen[gb] - I.cen[b]).length() * InfWorld.KM_U
				var sk := Vector2(I.cen[ga] - I.cen[gb]).length() * InfWorld.KM_U * 1.3
				rs.append([b, l1 + sk + l2, 2 + int((l1 + l2) / KM_DAY) + int(sk / SEA_DAY), (l1 + l2) * T_LAND + sk * T_SEA + 6.0, true])
		rs.sort_custom(func(p, q): return p[3] < q[3])
		I.route[a] = rs
	I.tr = []
	I.wm = {}   # the world's market: made, used a day (smoothed)
	I.hist = {"out": [], "short": []}
	_nature(sim, I)


static func _same_land(I: Dictionary, a: int, b: int) -> bool:
	for l in I.lands[a]:
		if I.lands[b].has(l):
			return true
	return false


# ====================================================================== the day
static func day(sim: Variant) -> void:
	var I := of(sim)
	if I.is_empty() or not I.has("m"):
		return
	I.day = int(I.day) + 1
	_nature(sim, I)                  # 1
	var D := _demand(sim, I)         # 2
	_power(sim, I, D)                # 3
	_water(sim, I, D)                # 4
	_cargo(sim, I)                   # 5
	_produce(sim, I)                 # 6
	_consume(sim, I)                 # 7
	_finance(sim, I)                 # 8
	I.ver = int(I.ver) + 1


static func month(sim: Variant) -> void:
	var I := of(sim)
	if I.is_empty() or not I.has("m"):
		return
	_develop(sim, I)                 # 9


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
## the day's wants of each country: the utilities (MW, thousand m³, Gbit/s) and the workers
static func _demand(sim: Variant, I: Dictionary) -> Dictionary:
	var n: int = sim.states.size()
	var D := {}
	for c in n:
		D[c] = {"power": 0.0, "heat": 0.0, "water_t": 0.0, "water_p": 0.0, "internet": 0.0, "wk": 0.0, "pop": 0.0}
	for e in I.ents:
		var F: Dictionary = InfData.FAC[e.k]
		var c: int = int(e.cid)
		e.load = _load(I, e, F)
		var y: float = float(e.cap) * float(e.load) / 1000.0
		if not F.out.has("power"):
			D[c]["power"] += float(F.get("pw", 0.0)) * y
		D[c]["water_t"] += float(F.get("wt", 0.0)) * y
		D[c]["water_p"] += float(F.get("wp", 0.0)) * y
		D[c].wk += float(F.get("wk", 0.0)) * y
		if F.get("tc", 0):
			D[c]["internet"] += float(F.get("wk", 0.0)) * y * NET_WK
	for ct in I.cities:
		var c: int = int(ct.cid)
		if not ct.has("nd") or int(ct.get("nd_m", -1)) != int(I.day) / 30:   # the needs change with the people: once a month
			ct.nd = InfWorld.city_need(sim, ct)
			ct.nd_m = int(I.day) / 30
		var nd: Dictionary = ct.nd
		for r in FLOWS:
			if nd.has(r):
				D[c][r] += float(nd[r]) * (float(I.nat[c].heat) if r == "heat" else 1.0)
		D[c].pop += float(ct.pop)
	for c in n:
		I.wk_r[c] = clampf(D[c].pop * 1e6 * WORK / maxf(1.0, D[c].wk), 0.0, 1.0)
	return D


## how hard a plant runs: no more than its goods can be sold (a stock of weeks of what is used and exported slows it)
static func _load(I: Dictionary, e: Dictionary, F: Dictionary) -> float:
	var r: String = F.out.keys()[0]
	if is_flow(r):
		return 1.0
	var c: int = int(e.cid)
	var fl: Array = flow(I, c, r)
	var use: float = float(fl[1]) + float(fl[2])
	var st: float = float(I.m[c].get(r, 0.0))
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
	var n: int = sim.states.size()
	var gens := {}
	var A := {}
	for c in n:
		gens[c] = []
		A[c] = 0.0
	for e in I.ents:
		var F: Dictionary = InfData.FAC[e.k]
		if not F.out.has("power"):
			continue
		var c: int = int(e.cid)
		var R := _ratios(I, e, F, 1.0)
		var av: float = float(e.cap) * float(R[0])
		e.lim = R[1]
		gens[c].append([e, av])
		A[c] += av
	# the neighbours' grids: a state short of power takes from its neighbours' surplus (a sixth of its want at most)
	var imp := {}
	var exp_ := {}
	for c in n:
		imp[c] = 0.0
		exp_[c] = 0.0
	var G: Array = Polity.geo(sim)
	for c in n:
		var short: float = D[c]["power"] - A[c]
		if short <= 0:
			continue
		short = minf(short, D[c]["power"] / 6.0)
		for nb in G[c].neighbors:
			var b := int(nb)
			if b < 0 or b >= n:
				continue
			var spare: float = A[b] - D[b].power - exp_[b]
			if spare <= 0:
				continue
			var t := minf(short, spare)
			exp_[b] += t
			imp[c] += t
			short -= t
			if short <= 0:
				break
	for c in n:
		var want: float = D[c]["power"] - imp[c] + exp_[c]
		var ld: float = clampf(want / A[c], 0.0, 1.0) if A[c] > 0 else 0.0
		var made := 0.0
		for g in gens[c]:
			var e: Dictionary = g[0]
			var F: Dictionary = InfData.FAC[e.k]
			var y: float = float(g[1]) * ld
			_run(I, e, F, y, false)
			made += y
			_state(e, float(g[1]) / float(e.cap), _nat_f(I, e, F))   # the sun, the wind, the river: judged by what nature gives today
		var sup: float = made + imp[c] - exp_[c]
		I.pool[c]["power"] = [sup, D[c]["power"], imp[c] - exp_[c]]
		_fl(I, c, "power", made, minf(sup, D[c]["power"]))


# ---------------------------------------------------------------------- 4. water, heat, the internet
static func _water(sim: Variant, I: Dictionary, D: Dictionary) -> void:
	var n: int = sim.states.size()
	var by := {}
	for c in n:
		by[c] = {"water_t": [], "treatment": [], "heat": [], "internet": [], "chp_heat": 0.0}
	for e in I.ents:
		var F: Dictionary = InfData.FAC[e.k]
		var c: int = int(e.cid)
		if e.k == "chp":
			by[c].chp_heat += float(e.cap) * float(e.f) * 1.3
		elif F.out.has("water_t"):
			by[c].water_t.append(e)
		elif e.k == "treatment":
			by[c].treatment.append(e)
		elif F.out.has("heat"):
			by[c].heat.append(e)
		elif F.out.has("internet"):
			by[c].internet.append(e)
	for c in n:
		var B: Dictionary = by[c]
		# the drinking water first decides how much raw water the treatment takes
		var tr := []
		var at_p := 0.0
		for e in B.treatment:
			var R := _ratios(I, e, InfData.FAC[e.k], 1.0, ["water_t"])
			tr.append([e, float(e.cap) * float(R[0]), R[1]])
			at_p += float(e.cap) * float(R[0])
		var want_p: float = minf(at_p, D[c]["water_p"])
		var dt: float = D[c]["water_t"] + want_p * 1.05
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
		I.pool[c]["water_t"] = [made_t, dt, 0.0]
		I.pool[c]["water_p"] = [made_p, D[c]["water_p"], 0.0]
		_fl(I, c, "water_t", made_t, minf(made_t, dt))
		_fl(I, c, "water_p", made_p, minf(made_p, D[c]["water_p"]))
		# heat: the CHPs give theirs with their power, the boilers the rest
		var dh: float = D[c]["heat"]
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
		I.pool[c]["heat"] = [made_h, dh, 0.0]
		_fl(I, c, "heat", made_h, minf(made_h, dh))
		# the internet: the data centres
		var an := 0.0
		var ns := []
		for e in B.internet:
			var R := _ratios(I, e, InfData.FAC[e.k], 1.0)
			ns.append([e, float(e.cap) * float(R[0]), R[1]])
			an += float(e.cap) * float(R[0])
		var dn: float = D[c]["internet"]
		var ln: float = clampf(dn / an, 0.0, 1.0) if an > 0 else 0.0
		var made_n := 0.0
		for q in ns:
			_run(I, q[0], InfData.FAC[q[0].k], float(q[1]) * ln, false)
			q[0].lim = q[2]
			_state(q[0], float(q[1]) / float(q[0].cap), 1.0)
			made_n += float(q[1]) * ln
		I.pool[c]["internet"] = [made_n, dn, 0.0]
		_fl(I, c, "internet", made_n, minf(made_n, dn))


## the share of what a country's settlements and plants want of a utility that they get today
static func ratio(I: Dictionary, c: int, r: String) -> float:
	var p: Array = I.pool.get(c, {}).get(r, [1.0, 1.0, 0.0])
	return clampf(float(p[0]) / float(p[1]), 0.0, 1.0) if float(p[1]) > 0 else 1.0


# ---------------------------------------------------------------------- an enterprise
## [the cycles it can run as a share of its capacity, what limits it] — its inputs (but those in skip),
## the utilities, the workers, the equipment, the internet and the nature
static func _ratios(I: Dictionary, e: Dictionary, F: Dictionary, load: float, skip: Array = []) -> Array:
	var c: int = int(e.cid)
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
		var q := ratio(I, c, "power")
		if q < f:
			f = q
			lim = "pw"
	if float(F.get("wt", 0.0)) > 0 and not F.out.has("power"):
		var q := ratio(I, c, "water_t")
		if q < f:
			f = q
			lim = "wt"
	if float(F.get("wp", 0.0)) > 0:
		var q := ratio(I, c, "water_p")
		if q < f:
			f = q
			lim = "wt"
	var wk: float = float(I.wk_r.get(c, 1.0))
	if wk < f:
		f = wk
		lim = "wk"
	f = clampf(f, 0.0, 1.0) * float(e.eq)
	if float(e.eq) < .9 and lim == "":
		lim = "mc"
	if F.get("tc", 0):
		var q := ratio(I, c, "internet")
		f *= .7 + .3 * q
		if q < .7 and lim == "":
			lim = "tc"
	f *= _nat_f(I, e, F)
	return [f * load, lim]


## the enterprise runs y cycles today: its inputs used from its store, its goods to its country's market
## (to_m false: a utility's output is counted by its step)
static func _run(I: Dictionary, e: Dictionary, F: Dictionary, y: float, to_m: bool = true) -> void:
	var c: int = int(e.cid)
	var ins := InfData.ins(e.k, int(e.v))
	for r in ins:
		var u: float = minf(float(e.inp.get(r, 0.0)), float(ins[r]) * y)
		e.inp[r] = float(e.inp.get(r, 0.0)) - u
		_fl(I, c, r, 0.0, u)
	if to_m:
		for r in F.out:
			var o: float = float(F.out[r]) * y
			I.m[c][r] = float(I.m[c].get(r, 0.0)) + o
			_fl(I, c, r, o, 0.0)
	e.f = y / float(e.cap) if float(e.cap) > 0 else 0.0
	e.made = float(e.made) * .97 + y * .03
	# the equipment wears out; the machinery it gets mends it
	var mc: float = float(F.get("mc", 0.0)) * y / 1000.0
	if mc > 0:
		var got: float = minf(float(e.inp.get("machinery", 0.0)), mc)
		e.inp["machinery"] = float(e.inp.get("machinery", 0.0)) - got
		_fl(I, c, "machinery", 0.0, got)
		var k: float = got / mc
		e.eq = clampf(float(e.eq) + (.0012 * k - .0015 * (1.0 - k)) * (y / float(e.cap)), .3, 1.0)


## its state from how much of its capacity it runs and how much it would (want: the load the market lets)
static func _state(e: Dictionary, f: float, want: float) -> void:
	var q: float = f / maxf(.01, want)
	var prev: String = e.st
	if q >= .9:
		e.st = "ok"
	elif q >= .15:
		e.st = "short"
	else:
		e.st = "stop"
	if e.st == "stop" and str(e.lim).begins_with("raw:"):
		e.zero = int(e.get("zero", 0)) + 1
		if int(e.zero) > 20:
			e.st = "off"   # no supply of its raw material reaches it at all
	else:
		e.zero = 0
	e.prev = prev


static func _fl(I: Dictionary, c: int, r: String, made: float, used: float) -> void:
	var a: Array = I.fl[c].get(r, [0.0, 0.0, 0.0, 0.0])
	a[0] += made
	a[1] += used
	I.fl[c][r] = a


# ---------------------------------------------------------------------- 5. cargo
static func _cargo(sim: Variant, I: Dictionary) -> void:
	var n: int = sim.states.size()
	var d: int = int(I.day)
	# the goods on the way that arrive today
	var keep := []
	for t in I.tr:
		if int(t.at) <= d:
			I.m[int(t.to)][t.r] = float(I.m[int(t.to)].get(t.r, 0.0)) + float(t.a)
			I.inb[int(t.to)][t.r] = maxf(0.0, float(I.inb[int(t.to)].get(t.r, 0.0)) - float(t.a))
		else:
			keep.append(t)
	I.tr = keep
	# who wants what: the plants' stores, the settlements' shops
	var W := {}
	var tot := {}
	for c in n:
		W[c] = {}
		tot[c] = {}
	for e in I.ents:
		var F: Dictionary = InfData.FAC[e.k]
		var c: int = int(e.cid)
		var ins := InfData.ins(e.k, int(e.v))
		var y: float = float(e.cap) * float(e.load) * _nat_f(I, e, F)
		for r in ins:
			if is_flow(r):
				continue
			var w: float = float(ins[r]) * y * BUF - float(e.inp.get(r, 0.0))
			if w > 0:
				_want(W, tot, c, r, e.inp, w)
		var mc: float = float(F.get("mc", 0.0)) * y / 1000.0 * BUF * 2.0 - float(e.inp.get("machinery", 0.0))
		if mc > 0:
			_want(W, tot, c, "machinery", e.inp, mc)
	var pop := {}
	for ct in I.cities:
		var nd: Dictionary = ct.nd
		pop[int(ct.cid)] = float(pop.get(int(ct.cid), 0.0)) + float(ct.pop)
		for r in nd:
			if is_flow(r):
				continue
			var w: float = float(nd[r]) * C_BUF - float(ct.store.get(r, 0.0))
			if w > 0:
				_want(W, tot, int(ct.cid), r, ct.store, w)
	for c in pop:   # the states' fleets: new vehicles for the worn ones
		if not I.c[c].has("fleet"):
			I.c[c]["fleet"] = {}
		var w: float = InfWorld.FLEET * float(pop[c]) * C_BUF - float(I.c[c].fleet.get("vehicles", 0.0))
		if w > 0:
			_want(W, tot, c, "vehicles", I.c[c].fleet, w)
	# the states' trade: a state short of a good buys from the nearest that has it to spare
	var spare := {}
	for c in n:
		spare[c] = {}
		for r in I.m[c]:
			if not tradeable(r):
				continue
			var fl: Array = flow(I, c, r)
			var s: float = float(I.m[c][r]) - float(tot[c].get(r, 0.0)) - float(fl[1]) * .3
			if s > 0:
				spare[c][r] = s
	for i in n:
		var c: int = (i + d * 7) % n   # a different state first each day: nobody always takes the spare first
		for r in tot[c]:
			if not tradeable(r):
				continue
			var lack: float = float(tot[c][r]) - float(I.m[c].get(r, 0.0)) - float(I.inb[c].get(r, 0.0))
			if lack <= 0:
				continue
			for rt in I.route[c]:
				var b: int = rt[0]
				var s: float = float(spare[b].get(r, 0.0))
				if s <= 0:
					continue
				var a := minf(lack, s)
				spare[b][r] = s - a
				I.m[b][r] = float(I.m[b][r]) - a
				I.inb[c][r] = float(I.inb[c].get(r, 0.0)) + a
				I.tr.append({"to": c, "fr": b, "r": r, "a": a, "at": d + int(rt[2]), "sea": rt[4]})
				var val: float = a * float(I.price[r])
				I.c[b].exp += val
				I.c[c].imp += val
				I.c[c].duty = float(I.c[c].get("duty", 0.0)) + val * float(I.c[c].tariff)
				I.c[c].fare = float(I.c[c].get("fare", 0.0)) + a * float(rt[3])
				_fl_trade(I, b, r, a, 2)
				_fl_trade(I, c, r, a, 3)
				lack -= a
				if lack <= 0:
					break
	# the market gives out what it has, to everyone in the same share
	for c in n:
		for r in W[c]:
			var have: float = float(I.m[c].get(r, 0.0))
			var t: float = float(tot[c][r])
			if have <= 0 or t <= 0:
				continue
			var k: float = minf(1.0, have / t)
			for w in W[c][r]:
				w[0][r] = float(w[0].get(r, 0.0)) + float(w[1]) * k
			I.m[c][r] = have - t * k


static func _want(W: Dictionary, tot: Dictionary, c: int, r: String, store: Dictionary, a: float) -> void:
	if not W[c].has(r):
		W[c][r] = []
	W[c][r].append([store, a])
	tot[c][r] = float(tot[c].get(r, 0.0)) + a


static func _fl_trade(I: Dictionary, c: int, r: String, a: float, i: int) -> void:
	var f: Array = I.fl[c].get(r, [0.0, 0.0, 0.0, 0.0])
	f[i] += a
	I.fl[c][r] = f


# ---------------------------------------------------------------------- 6. production
static func _produce(sim: Variant, I: Dictionary) -> void:
	for e in I.ents:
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
	var n: int = sim.states.size()
	# yesterday's waste and sewage nobody took: to the landfill and the rivers
	var left := {}
	for c in n:
		left[c] = [float(I.m[c].get("waste", 0.0)), float(I.m[c].get("sewage", 0.0)), 0.0]
		I.m[c]["waste"] = 0.0
		I.m[c]["sewage"] = 0.0
	for ct in I.cities:
		var c: int = int(ct.cid)
		var nd: Dictionary = ct.nd
		var got := {}
		for r in nd:
			var need: float = float(nd[r]) * (float(I.nat[c].heat) if r == "heat" else 1.0)
			if is_flow(r):
				got[r] = ratio(I, c, r)
			else:
				var t: float = minf(float(ct.store.get(r, 0.0)), need)
				ct.store[r] = float(ct.store.get(r, 0.0)) - t
				got[r] = t / need if need > 0 else 1.0
				_fl(I, c, r, 0.0, t)
		# the needs by their groups (the table of deficits): the worst of a group is the group's
		var grp := {}
		for r in got:
			var g: String = InfData.NEED[r][2]
			if int(ct.lvl) < int(InfData.NEED[r][1]):
				continue   # a need this settlement only develops by: not a basic one yet
			grp[g] = minf(float(grp.get(g, 1.0)), float(got[r]))
		for g in grp:
			ct.sat[g] = float(ct.sat.get(g, 1.0)) * .9 + float(grp[g]) * .1
		ct.got = got
		for r in InfData.OUT_CITY:
			var o: float = float(InfData.OUT_CITY[r]) * float(ct.pop)
			I.m[c][r] = float(I.m[c].get(r, 0.0)) + o
			_fl(I, c, r, o, 0.0)
		left[c][2] += float(ct.pop)
	# the states' own fleets of lorries, buses and trains wear out: new vehicles replace them
	for c in n:
		var fl_: Dictionary = I.c[c].get("fleet", {})
		var v: float = minf(float(fl_.get("vehicles", 0.0)), InfWorld.FLEET * float(left[c][2]))
		fl_["vehicles"] = float(fl_.get("vehicles", 0.0)) - v
		_fl(I, c, "vehicles", 0.0, v)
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
	for ct in I.cities:
		var c: int = int(ct.cid)
		var L: Array = left[c]
		var base: float = (float(InfData.OUT_CITY.waste) + float(InfData.OUT_CITY.sewage) * 5.0) * float(L[2])
		var dirt: float = (float(L[0]) + float(L[1]) * 5.0) / maxf(1.0, base)
		ct.pol = clampf(float(ct.pol) * .99 + dirt * .01, 0.0, 1.0)
		ct.sat["waste"] = 1.0 - float(ct.pol)
		ct.health = clampf(float(ct.health) * .98 + float(ct.sat.get("health", 1.0)) * (1.0 - float(ct.pol) * .3) * .02, 0.0, 1.0)
		var life := 0.0
		var k := 0
		for g in ["base", "energy", "life", "fuel", "build"]:
			if ct.sat.has(g):
				life += float(ct.sat[g])
				k += 1
		ct.life = life / maxi(1, k)
		ct.st = _city_state(ct, inside.get(int(ct.id), [0, 0, 0]))


## a settlement's state on the map, by its economy: how its basic needs are met and how its enterprises work
static func _city_state(ct: Dictionary, ins: Array) -> String:
	var q := 1.0
	for g in ["base", "energy", "health", "fuel", "life"]:
		if ct.sat.has(g):
			q = minf(q, float(ct.sat[g]))
	var n: float = maxf(1.0, float(ins[0]))
	if q < .5 or float(ins[2]) / n > .5:
		return "stop"
	if q < .85 or float(ins[1]) / n > .25:
		return "short"
	return "ok"


# ---------------------------------------------------------------------- 8. finance
static func _finance(sim: Variant, I: Dictionary) -> void:
	# the day's counters into the smoothed day (made, used, exported, imported), the value the country made
	for c in sim.states.size():
		var val := 0.0
		for r in I.fl[c]:
			var a: Array = I.fl[c][r]
			val += float(a[0]) * float(I.price.get(r, 0.0))
			var s: Array = I.fl_s[c].get(r, [0.0, 0.0, 0.0, 0.0])
			for i in 4:
				s[i] = float(s[i]) * .9 + float(a[i]) * .1
			I.fl_s[c][r] = s
		I.fl[c] = {}
		I.c[c].out_d = float(I.c[c].get("out_d", val)) * .9 + val * .1


## a country's smoothed day of a resource: [made, used, exported, imported]
static func flow(I: Dictionary, c: int, r: String) -> Array:
	if I.fl_s.has(c) and I.fl_s[c].has(r):
		return I.fl_s[c][r]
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
		var k: float = 1.0
		if days < 4:
			k = 1.04
		elif days > 25:
			k = .97
		I.price[r] = clampf(float(I.price[r]) * k, float(InfData.RES[r][3]) * .5, float(InfData.RES[r][3]) * 2.5)
	# the settlements: grow when they live well, lose people when the basics fail for long
	var moved := {}
	for ct in I.cities:
		var b: float = minf(float(ct.sat.get("base", 1.0)), float(ct.sat.get("energy", 1.0)))
		var lvl0: int = int(ct.lvl)
		var g := 0.0
		if b < .7:
			g = -.004 * (.7 - b) / .7 - .001
			moved[int(ct.cid)] = float(moved.get(int(ct.cid), 0.0)) - float(ct.pop) * g
		elif float(ct.life) > .9 and float(ct.health) > .85:
			g = .0012
		elif float(ct.life) > .75:
			g = .0005
		ct.grow = g
		ct.pop = maxf(.002, float(ct.pop) * (1.0 + g))
		ct.lvl = InfData.lvl_of(float(ct.pop))
		if int(ct.lvl) != lvl0:
			news(sim, "up" if int(ct.lvl) > lvl0 else "down", ("%s виросло до рівня «%s»" if int(ct.lvl) > lvl0 else "%s скоротилося до рівня «%s»") % [ct.name, InfData.LVL[int(ct.lvl)][0]], int(ct.cid))
		if b < .5 and int(ct.lvl) >= 2:
			news(sim, "bad", "Люди виїжджають із міста %s: бракує води, їжі чи енергії" % ct.name, int(ct.cid))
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
	var c: int = int(e.cid)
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
	out.append(["pw", ratio(I, c, "power") if float(F.get("pw", 0.0)) > 0 else -1.0, ""])
	var w := -1.0
	if float(F.get("wt", 0.0)) > 0 and not F.out.has("power"):
		w = ratio(I, c, "water_t")
	if float(F.get("wp", 0.0)) > 0:
		w = minf(w if w >= 0 else 1.0, ratio(I, c, "water_p"))
	out.append(["wt", w, ""])
	out.append(["wk", float(I.wk_r.get(c, 1.0)) if float(F.get("wk", 0.0)) > 0 else -1.0, ""])
	out.append(["mc", float(e.eq) if float(F.get("mc", 0.0)) > 0 else -1.0, ""])
	out.append(["tc", ratio(I, c, "internet") if F.get("tc", 0) else -1.0, ""])
	return out


## why an enterprise does not run in full, in words
static func why(e: Dictionary) -> String:
	var l: String = str(e.get("lim", ""))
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
	if float(e.get("load", 1.0)) < 1.0:
		return "Склади повні: продукцію не встигають продати"
	return ""


## the deficits now: a state, a resource and how much of its want it gets (utilities and the settlements' goods)
static func shortages(sim: Variant, c: int) -> Array:
	var I := of(sim)
	var out := []
	for r in FLOWS:
		var q := ratio(I, c, r)
		if q < .97 and float(I.pool.get(c, {}).get(r, [0, 0, 0])[1]) > 0:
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
