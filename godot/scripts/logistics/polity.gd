class_name Polity
extends RefCounted
## «Держава» (the economic-political mode): the network of the alternative balance stays as it is, and the
## player governs the country of the headquarters. Every state of the world gets the full picture of a country —
## its form of government, territory, GDP, budget, stability, corruption, unemployment, its main resource and
## political influence — and an economy of its own: the land shapes it (an island trades by sea, the mountains
## dig ore, wide plains grow grain), and no state has everything (the deposits of a few resources are always
## missing: trade and diplomacy are needed). The state budget is split among five lines; every month the split
## moves the country: growth, jobs, stability, corruption, technology and the army.
## The dynamic part lives in CO.pol (saved with the game); the geography is worked out again from the world.

const D = preload("res://scripts/logistics/game_data.gd")

## the budget lines: [id, name, colour, default share]
const LINES := [["def", "Оборона", "#b0605a", .25], ["med", "Медицина", "#4f9a7e", .15], ["edu", "Освіта та наука", "#5b86c6", .15],
	["inf", "Інфраструктура", "#c49a52", .20], ["soc", "Соціальні програми", "#9a72c0", .15]]
const GOV := {"dem": "Президентська республіка", "soc": "Парламентська федерація", "con": "Консервативна республіка",
	"aut": "Однопартійна держава", "mon": "Конституційна монархія", "tec": "Технократія", "jun": "Військова хунта"}
const TAX := {"dem": .28, "soc": .34, "con": .24, "aut": .22, "mon": .25, "tec": .27, "jun": .2}   # the budget, a share of GDP
const SPEC := {"sea": ["Морська торгівля", "anchor"], "ore": ["Видобуток руди", "ore"], "agro": ["Сільське господарство", "wheat"],
	"energy": ["Енергетика", "barrel"], "tech": ["Технології", "cpu"], "ind": ["Промисловість", "factory"]}
const MIN_MISSING := 4   # every state lacks at least this many of the resources: nobody makes everything


## the geography of the states (worked out once a world: the land under each, its coast, its mountains)
static func geo(sim: Variant) -> Array:
	if sim.has_meta("pol_geo"):
		return sim.get_meta("pol_geo")
	var w: Dictionary = sim.world_d
	var mw: int = w.mw
	var mh: int = w.mh
	var own: PackedByteArray = w.own
	var hgt: PackedFloat32Array = w.height
	var mnt: PackedFloat32Array = w.mountains
	var n: int = sim.states.size()
	var px := []
	var coast := []
	var hsum := []
	var msum := []
	for i in n:
		px.append(0)
		coast.append(0)
		hsum.append(0.0)
		msum.append(0.0)
	var st := 3   # every third pixel each way: enough for shares
	for y in range(st, mh - st, st):
		for x in range(st, mw - st, st):
			var o := own[y * mw + x]
			if o >= n:
				continue
			px[o] += 1
			hsum[o] += hgt[y * mw + x]
			msum[o] += mnt[y * mw + x]
			if own[y * mw + x + st * 2] == 255 or own[y * mw + x - st * 2] == 255 or own[(y + st * 2) * mw + x] == 255 or own[(y - st * 2) * mw + x] == 255:
				coast[o] += 1
	# islands: every town on the state's land(s) is its own
	var lands := {}
	for p in sim.PL:
		if not lands.has(p.land):
			lands[p.land] = {}
		lands[p.land][p.cid] = true
	var out := []
	for i in n:
		var c: Dictionary = w.countries[i] if i < w.countries.size() else {}
		var mine := []
		for l in lands:
			if lands[l].has(i):
				mine.append(l)
		var island: bool = mine.size() > 0 and mine.all(func(l): return lands[l].size() == 1)
		var a: int = maxi(1, px[i])
		out.append({"tri": maxi(1, int(round(float(c.get("area", a * st * st)) / (float(w.tri_s) * w.tri_s / 2.0)))), "coast": float(coast[i]) / a,
			"height": hsum[i] / a, "mount": msum[i] / a, "island": island, "neighbors": c.get("neighbors", [])})
	sim.set_meta("pol_geo", out)
	return out


## a new game of the mode: every state's picture and the player's country (the headquarters')
static func init(sim: Variant) -> void:
	var G := geo(sim)
	var R := Mulberry.new((sim.seed_value * 6151 + 0x701) & 0xFFFFFFFF)
	var st := {}
	for i in sim.states.size():
		var s: Dictionary = sim.states[i]
		var g: Dictionary = G[i]
		# the land shapes the economy: the deposits leaning to it
		var dep: Array = s.deposit.duplicate()
		var spec := "ind"
		if g.island or g.coast > .35:
			spec = "sea"
		elif g.mount >= .15:   # mountains: ore
			spec = "ore"
			for k in ["iron", "copper", "coal", "rare"]:
				dep[_ri(k)] = maxf(dep[_ri(k)], .6) * 1.6
		elif g.tri >= 250 and g.mount < .06:   # wide plains: grain
			spec = "agro"
			for k in ["grain", "fert", "timber"]:
				dep[_ri(k)] = maxf(dep[_ri(k)], .5) * 1.7
		if spec == "ind":
			if dep[_ri("oil")] + dep[_ri("gas")] > 2.6:
				spec = "energy"
			elif s.dev > .7:
				spec = "tech"
		# nobody has everything: the weakest deposits are none at all
		var order := range(dep.size())
		order.sort_custom(func(a, b): return dep[a] < dep[b])
		var zero := 0
		for k in dep.size():
			if dep[k] <= 0:
				zero += 1
		for k in order:
			if zero >= MIN_MISSING:
				break
			if dep[k] > 0:
				dep[k] = 0.0
				zero += 1
		# the main resource: the richest of what the country lives by (any, when it lives by trade or industry)
		var pool: Array = {"ore": ["iron", "copper", "coal", "rare", "uranium"], "agro": ["grain", "fert", "timber"], "energy": ["oil", "gas", "coal", "uranium"],
			"tech": ["chips", "pharma", "lithium", "rare"]}.get(spec, []).map(func(x): return _ri(x))
		if pool.is_empty() or pool.all(func(k): return dep[k] <= 0):
			pool = range(dep.size())
		var main: int = pool[0]
		for k in pool:
			if dep[k] * D.RES[k].p > dep[main] * D.RES[main].p:
				main = k
		var gdp: float = s.gdp
		var ide: String = s.ideol
		var alloc := {}
		for L in LINES:
			alloc[L[0]] = L[3] * (.85 + R.next() * .3) * (1.5 if L[0] == "def" and (ide == "jun" or ide == "aut") else 1.0)
		st[i] = {"gdp": gdp, "pop": s.pop, "stab": s.stability, "corr": s.corr, "unemp": s.unemp, "infl": s.infl, "tech": s.tech, "mil": s.mil,
			"treasury": s.treasury, "debt": s.debt, "tax": TAX.get(ide, .26), "alloc": alloc, "spec": spec, "dep": dep, "main": main, "growth": 2.0,
			"hist": {"gdp": [gdp], "stab": [s.stability]}}
	sim.CO.pol = {"me": sim.me, "st": st, "month": 0}


static func _ri(id: String) -> int:
	for k in D.RES.size():
		if D.RES[k].id == id:
			return k
	return 0


## a state's numbers now (CO.pol.st[cid]) with the static ones beside them
static func of(sim: Variant, cid: int) -> Dictionary:
	return sim.CO.pol.st.get(cid, sim.CO.pol.st.get(str(cid), {}))


static func budget(S: Dictionary) -> float:
	return S.gdp * S.tax


static func spent_share(S: Dictionary) -> float:
	var t := 0.0
	for L in LINES:
		t += S.alloc[L[0]]
	return t


## political influence: the weight of a state in the world
static func influence(S: Dictionary) -> int:
	return int(round(sqrt(maxf(1.0, S.gdp)) * 22 + S.mil * .9 + S.pop * 1.2 + S.stab * .8))


static func gov(sim: Variant, cid: int) -> String:
	return GOV.get(sim.states[cid].ideol, sim.states[cid].gov)


## a month: the budget is spent by its split, and the split moves the country
static func month(sim: Variant) -> void:
	if not sim.CO.has("pol"):
		return
	var P: Dictionary = sim.CO.pol
	P.month = int(P.month) + 1
	for cid in P.st:
		var S: Dictionary = P.st[cid]
		var a: Dictionary = S.alloc
		var dev: float = sim.states[int(cid)].dev
		var bud := budget(S)
		var spend := bud * spent_share(S)
		# the treasury: what is left over goes in, an overspend is borrowed
		var left := (bud - spend) / 12.0
		if left >= 0:
			S.treasury += left
		else:
			S.debt += -left
		# jobs: infrastructure builds, social programmes support
		var u_t: float = clampf(10.0 - a.inf * 22.0 - a.soc * 10.0 + (1.0 - dev) * 5.0 + S.corr * .04, 2.0, 25.0)
		S.unemp += (u_t - S.unemp) * .12
		# corruption: education and a stable country bring it down
		var c_t: float = clampf(34.0 - a.edu * 90.0 - S.stab * .12 + (8.0 if sim.states[int(cid)].ideol == "jun" else 0.0) - PolTech.k(S, "corr"), 3.0, 70.0)
		S.corr += (c_t - S.corr) * .05
		# stability: health and social programmes, jobs and honest government
		var s_t: float = clampf(30.0 + a.med * 110.0 + a.soc * 110.0 - S.unemp * 1.4 - S.corr * .45 + (8.0 if left >= 0 else -6.0) - float(S.get("war_s", 0.0)) + PolTech.k(S, "stab"), 5.0, 98.0)
		S.stab += (s_t - S.stab) * .1
		# growth: roads and schools pay back, corruption and unrest hold back
		S.growth = clampf(.6 + (a.inf - .15) * 18.0 + (a.edu - .12) * 12.0 - (S.corr - 15.0) * .05 - maxf(0.0, 45.0 - S.stab) * .06 + (1.0 - dev) * 1.2 + float(S.get("ec_g", 0.0)) + float(S.get("dip_g", 0.0)) + float(S.get("war_g", 0.0)) + PolTech.k(S, "growth"), -12.0, 9.0)
		S.gdp *= 1.0 + S.growth / 1200.0
		S.tech += a.edu * 2.4 / 12.0 * (1.0 + dev)
		if not P.has("war"):   # with the armies (PolWar) the number is their strength
			S.mil = S.mil * .985 + a.def * bud * .02
		S.hist.gdp.append(S.gdp)
		S.hist.stab.append(S.stab)
		for k in ["gdp", "stab"]:
			if S.hist[k].size() > 60:
				S.hist[k].pop_front()
	var me: Dictionary = of(sim, int(P.me))
	if me.stab < 30:
		PolEvents.feed(sim, "soc", "bad", "users", "%s: стабільність упала до %d%% — у містах протести" % [sim.states[int(P.me)].name, int(me.stab)])


## the player's split of the budget (shares of it, each 0…0.6); not more than 120% in all
static func act_alloc(sim: Variant, alloc: Dictionary) -> Dictionary:
	var S := of(sim, int(sim.CO.pol.me))
	for k in alloc:
		S.alloc[k] = clampf(float(alloc[k]), 0.0, .6)
	return {}


static func act_reset(sim: Variant) -> Dictionary:
	var S := of(sim, int(sim.CO.pol.me))
	for L in LINES:
		S.alloc[L[0]] = L[3]
	return {"tone": "", "t": "Розподіл бюджету скинуто", "d": ""}
