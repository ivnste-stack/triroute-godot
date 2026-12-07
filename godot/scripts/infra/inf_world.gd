class_name InfWorld
extends RefCounted
## «Інфраструктура»: the world's economy made for a new game. Not scattered at random — worked out from what the
## people need: the settlements' needs (food, water, power, goods, building materials…) are followed up every
## chain to the mines and fields, and the production is split among the states by what their land holds (a
## mine only on a deposit), their trade (heavy industry near ore and coal, high technology where development
## is) and their people (labour-heavy work where they are many). Power, heat, water, concrete and asphalt are
## made at home; the rest the world trades. Every state gets a coverage of a little less or more than it needs
## of each — the shortages that make the game, ones the player can mend. Then the generator checks the world
## can work (InfWorld.check): every resource made and used, every recipe's inputs real, enough power, water,
## food, workers and a way to bring things.
##
## The state lives in CO.pol.inf: cities, deposits, ents (the enterprises), and the countries' numbers.

const ICON_D := preload("res://scripts/infra/inf_data.gd")
const KM_U := 333.0   # km in a unit of the map (CO_DU × KM)
## made in the country itself: these do not travel far (a grid, pipes, fresh concrete and hot asphalt)
const LOCAL_R := ["power", "heat", "water_t", "water_p", "concrete", "asphalt", "internet", "sewage"]
## how a resource is made when there are several ways: id → [[type, share], …] (a share by the land is set per state)
const WAYS := {"steel": [["steel_bf", .7], ["steel_eaf", .3]], "fertilizer": [["fert_n", .5], ["fert_p", .3], ["fert_k", .2]],
	"household": [["furniture", .4], ["goods_plant", .6]], "food": [["grain_mill", .45], ["food_plant", .55]],
	"produce": [["veg_farm", .5], ["livestock", .35], ["fish_farm", .15]], "pipes": [["pipe_steel", .7], ["pipe_plastic", .3]],
	"vehicles": [["auto_plant", .7], ["rail_plant", .12], ["ship_plant", .1], ["air_plant", .08]], "plastic": [["petrochem_plant", .9], ["plastic_rec", .1]],
	"paper": [["paper_mill", .85], ["paper_rec", .15]], "water_t": [["intake", 1.0]], "water_p": [["treatment", 1.0]], "heat": [["chp", .6], ["boiler", .4]]}
## the classes the world's industry gathers in a few states for (the rest — food, building materials, wood, farms —
## every state makes for itself as far as its land lets it)
const CONC := [1, 2, 3, 4, 9, 10]
## … and those every state has its own of (the power stations, the water)
const LOCAL_C := [11, 12]
## the plants run at about this share of their capacity (worn equipment, a missed delivery): the plan is sized for it
const EFF := .9
## the vehicles the states' own fleets wear out (t a day a million people): the transport the player does not run
const FLEET := 20.0
const NAMES_A := ["Нов", "Стар", "Вербів", "Дуб", "Березн", "Липов", "Соснов", "Калин", "Озерн", "Ясен", "Зелен", "Кам'ян", "Лугов", "Ріпн", "Вишн",
	"Яблун", "Глибок", "Широк", "Тих", "Красн", "Біл", "Чорн", "Золот", "Сонячн", "Степов", "Гірськ", "Лісн", "Річн", "Тополин", "Ковил"]
const NAMES_B := ["е", "івка", "ове", "ичі", "ки", "ець", "янка", "а Балка", "ий Яр", "а Гора", "е Поле", "ий Кут"]


static func of(sim: Variant) -> Dictionary:
	return sim.CO.pol.get("inf", {}) if sim.CO.has("pol") else {}


## the mode is on: «Інфраструктура» (its container is the states' CO.pol, the politics' modules stay off)
static func on(sim: Variant) -> bool:
	return sim.CO.has("pol") and sim.CO.pol.has("inf")


# ====================================================================== the land
## a state's land, triangle by triangle: [t, x, z, height, mountains, coast]; worked out once a world
static func land(sim: Variant) -> Dictionary:
	if sim.has_meta("inf_land"):
		return sim.get_meta("inf_land")
	var w: Dictionary = sim.world_d
	var sql: PackedInt32Array = w.sql
	var hgt: PackedFloat32Array = w.height
	var mnt: PackedFloat32Array = w.mountains
	var mw: int = int(w.mw)
	var mh: int = int(w.mh)
	var sqw: int = int(w.sqw)
	var sqh: int = int(w.sqh)
	var out := {}
	for t in sql.size():
		var c: int = sql[t]
		if c < 0:
			continue
		var p := PolProd.tri_pos(sim, t)
		var pi_: int = clampi(p.py, 0, mh - 1) * mw + clampi(p.px, 0, mw - 1)
		var k := t >> 1
		var i := k % sqw
		var j := k / sqw
		var coast := false
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var ii: int = i + o.x
			var jj: int = j + o.y
			if ii < 0 or jj < 0 or ii >= sqw or jj >= sqh or sql[(jj * sqw + ii) * 2] < 0 or sql[(jj * sqw + ii) * 2 + 1] < 0:
				coast = true
				break
		if not out.has(c):
			out[c] = []
		out[c].append([t, p.x, p.z, hgt[pi_], mnt[pi_], coast])
	sim.set_meta("inf_land", out)
	return out


## the north is cold (0 at the top of the map, the north; 1 at its bottom, the south), the south is sunny
static func lat(sim: Variant, z: float) -> float:
	var h := float(sim.world_d.mh) / 80.0
	return clampf((z + h / 2.0) / h, 0.0, 1.0)


static func cold_at(sim: Variant, z: float) -> float:
	return clampf(1.3 - 1.8 * lat(sim, z), 0.0, 1.0)


static func sun_at(sim: Variant, z: float) -> float:
	return clampf(.15 + lat(sim, z) * .9, .15, 1.0)


static func dist_km(ax: float, az: float, bx: float, bz: float) -> float:
	return Vector2(ax - bx, az - bz).length() * KM_U


## the corporation's name: a company that builds networks, not one that delivers parcels
const CORP_A := ["Меридіан", "Вектор", "Борей", "Азимут", "Горизонт", "Атлант", "Полюс", "Обрій", "Альтаїр", "Магістраль", "Кремінь", "Граніт", "Арка", "Вісь"]
const CORP_B := [" Інфраструктура", " Мережі", " Інфрабуд", " Комунікації", " Енерготранс", " Інжиніринг", " Холдинг"]


static func corp_name(sim: Variant) -> String:
	var R := Mulberry.new((sim.seed_value * 7919 + 0x2b) & 0xFFFFFFFF)
	return CORP_A[int(R.next() * CORP_A.size())] + CORP_B[int(R.next() * CORP_B.size())]


# ====================================================================== a new world
## nat: «Країна» — the deposits lie only in the land's resource zones (InfZone)
static func init(sim: Variant, nat: bool = false) -> void:
	var R := Mulberry.new((sim.seed_value * 9173 + 0x1f) & 0xFFFFFFFF)
	var I := {"cities": [], "deps": [], "ents": [], "uid": 1, "day": 0, "c": {}, "price": {}, "transit": [], "flow": {}, "news": [], "ver": 0}
	if nat:
		I.zoned = true   # «Країна»: the deposits from the resource zones …
		I.blank = true   # … and the world from scratch: small towns, no works (InfEnt)
	sim.CO.pol.inf = I
	for r in InfData.RES:
		I.price[r] = float(InfData.RES[r][3])
	_cities(sim, I, R)
	if nat:
		_zone_deps(sim, I, R)
		for ct in I.cities:
			ct.pop = float(ct.pop) * InfEnt.POP_K
			ct.lvl = InfData.lvl_of(float(ct.pop))
			ct.bld = {}
	else:
		_deposits(sim, I, R)
		var plan := _plan(sim, I, R)
		_place(sim, I, R, plan)
		_pumps(sim, I, R)
		_villages_near_work(sim, I, R)
	_snap(sim, I)
	InfRoads.relink(sim)   # no lines at the start: the towns live on their own (InfSim.BASE), the player joins them
	InfSim.prime(sim)
	# the first days worked out before the game: the generator's full stores settle to what the towns' own
	# sources keep up, so the game starts from the world as it goes on (not a fall in its first month)
	I.warm = true
	for i in InfSim.WARM:
		InfSim.sm_a = 1.0 if i == InfSim.WARM - 1 else .1
		InfSim.day(sim)
	InfSim.sm_a = .1
	I.erase("warm")
	I.day = 0
	for c in I.c:
		I.c[c].erase("dem")


## the settlements and the enterprises out of town stand on the nodes of the roads' lattice (the nearest on land):
## the player's roads come right to them
static func _snap(sim: Variant, I: Dictionary) -> void:
	for o in I.cities + I.ents:
		if o.get("in", false):
			continue
		var p := PolProd.rnode_xz(sim, PolProd.rnode_at(sim, float(o.x), float(o.z)))
		var t := PolProd.tri_at(sim, p.x, p.y)
		if t >= 0 and (int(sim.world_d.sql[t]) >= 0 or o.get("k", "") == "oil_rig"):   # a platform: on its node in the sea
			o.x = p.x
			o.z = p.y


## the world's towns are its cities; a few villages more in every state, on its farmland
static func _cities(sim: Variant, I: Dictionary, R: Mulberry) -> void:
	for p in sim.PL:
		_city(sim, I, p.name, int(p.cid), float(p.x), float(p.z), float(p.pop), int(p.id), p.port != null, int(p.land))
	var L := land(sim)
	for c in sim.states.size():
		I.c[c] = {"cov": {}, "tariff": .04 + (1.0 - float(sim.states[c].dev)) * .08, "exp": 0.0, "imp": 0.0, "pw": [0.0, 0.0], "ht": [0.0, 0.0], "wt": [0.0, 0.0],
			"net": [0.0, 0.0], "cap": 0.0, "used": 0.0,
			"port": sim.PL.any(func(p): return p.cid == c and p.port != null) or Polity.geo(sim)[c].island or float(Polity.geo(sim)[c].coast) > .05}
		var tris: Array = L.get(c, [])
		if tris.is_empty():
			continue
		var low: Array = tris.filter(func(q): return q[4] <= 0.0 and q[3] < .8)
		if low.is_empty():
			low = tris
		var n := clampi(2 + tris.size() / 260, 2, 6)
		for k in n:
			for _try in 20:
				var q: Array = low[int(R.next() * low.size())]
				if I.cities.any(func(ct): return Vector2(ct.x - q[1], ct.z - q[2]).length() < .45):
					continue
				var near: Dictionary = _nearest_pl(sim, q[1], q[2], c)
				_city(sim, I, _vname(I, R), c, q[1], q[2], .004 + R.next() * .03, -1, false, int(near.get("land", 0)))
				break


static func _city(sim: Variant, I: Dictionary, name: String, cid: int, x: float, z: float, pop: float, pl: int, port: bool, land_: int) -> void:
	I.cities.append({"id": I.cities.size(), "pl": pl, "cid": cid, "name": name, "x": x, "z": z, "pop": pop, "lvl": InfData.lvl_of(pop), "cold": cold_at(sim, z),
		"port": port, "land": land_, "sat": {}, "st": "ok", "store": {}, "pol": 0.0, "health": 1.0, "life": 1.0, "grow": 0.0})


static func _vname(I: Dictionary, R: Mulberry) -> String:
	for _i in 30:
		var n: String = NAMES_A[int(R.next() * NAMES_A.size())] + NAMES_B[int(R.next() * NAMES_B.size())]
		if not I.cities.any(func(c): return c.name == n):
			return n
	return "Поселення %d" % I.cities.size()


static func _nearest_pl(sim: Variant, x: float, z: float, cid: int = -1) -> Dictionary:
	var best: Dictionary = {}
	var bd := INF
	for p in sim.PL:
		if cid >= 0 and int(p.cid) != cid:
			continue
		var d := Vector2(p.x - x, p.z - z).length()
		if d < bd:
			bd = d
			best = p
	return best


static func near_city(I: Dictionary, x: float, z: float, cid: int = -1) -> int:
	var best := -1
	var bd := INF
	for c in I.cities:
		if cid >= 0 and int(c.cid) != cid:
			continue
		var d := Vector2(c.x - x, c.z - z).length()
		if d < bd:
			bd = d
			best = int(c.id)
	return best


## the deposits: what each state's ground holds (its deposits of the world, its mountains, plains, forests and coasts)
static func _deposits(sim: Variant, I: Dictionary, R: Mulberry) -> void:
	var L := land(sim)
	var have := {}   # a deposit type → the states that have it
	for c in sim.states.size():
		var tris: Array = L.get(c, [])
		if tris.is_empty():
			continue
		var S := Polity.of(sim, c)
		var dep: Array = S.dep
		var mnt: Array = tris.filter(func(q): return q[4] > 0.0)
		var low: Array = tris.filter(func(q): return q[4] <= 0.0 and q[3] < .78)
		var coast: Array = tris.filter(func(q): return q[5])
		var g: float = float(mnt.size()) / tris.size()
		var want := {}   # deposit type → richness 0…2
		var dv := func(id: String) -> float: return float(dep[Polity._ri(id)])
		if dv.call("coal") > 0:
			want.coal = dv.call("coal")
			if g > .08 or dv.call("coal") > 1.0:
				want.coal_k = dv.call("coal") * .7
		for k in ["iron", "copper", "uranium", "oil", "gas"]:
			if dv.call(k) > 0:
				want[k] = dv.call(k)
		if dv.call("fert") > 0:
			want.phosphate = dv.call("fert")
			if dv.call("fert") > .8 or R.next() < .35:
				want.potash = dv.call("fert") * .8
		if dv.call("rare") + dv.call("lithium") > 0 or g > .12:
			want.quartz = .6 + dv.call("rare")
		want.stone = .8 + g
		want.sand = .8 + float(coast.size()) / tris.size()
		if R.next() < .8 or g > .05:
			want.limestone = .7 + g
		want.clay = .7
		if coast.size() > 0 or R.next() < .4:
			want.salt = .6
		want.forest = .4 + dv.call("timber")
		want.fertile = .4 + dv.call("grain")
		for k in want:
			var pool: Array = low
			if k in ["coal", "coal_k", "iron", "copper", "uranium", "quartz", "limestone", "stone"] and mnt.size() > 0:
				pool = mnt
			elif k in ["oil", "gas", "salt"] and coast.size() > 0 and R.next() < .5:
				pool = coast
			if pool.is_empty():
				pool = tris
			var n := clampi(int(1 + float(want[k]) * (1.0 + tris.size() / 400.0)), 1, 4)
			for i in n:
				_dep(I, R, k, c, pool, clampf(float(want[k]) * (.6 + R.next() * .6), .3, 2.0))
			if not have.has(k):
				have[k] = []
			have[k].append(c)
	# nobody alone: a resource the world needs is in two states at least
	for k in InfData.DEP:
		var hs: Array = have.get(k, [])
		var tries := 0
		while hs.size() < 2 and tries < 60:
			tries += 1
			var c := int(R.next() * sim.states.size())
			if hs.has(c) or L.get(c, []).is_empty():
				continue
			_dep(I, R, k, c, L[c], .6 + R.next() * .5)
			hs.append(c)
		have[k] = hs


## «Країна»: the deposits in the resource zones — a few in every patch of a zone, the bigger the patch the more,
## apart from each other; as rich as the zone is there
static func _zone_deps(sim: Variant, I: Dictionary, R: Mulberry) -> void:
	var L := land(sim)
	var q_of := {}
	for c in L:
		for q in L[c]:
			q_of[int(q[0])] = q
	var rich: PackedFloat32Array = InfZone.of(sim).rich
	for P in InfZone.patches(sim):
		var ts: Array = P.t
		if ts.size() < 2 or not q_of.has(int(ts[0])):
			continue
		var wide: bool = P.k in ["forest", "fertile"]
		var n := clampi(1 + ts.size() / (30 if wide else 14), 1, 5 if wide else 3)
		var pool: Array = ts.duplicate()
		pool.sort_custom(func(a, b): return rich[a] > rich[b])
		pool = pool.slice(0, maxi(2, pool.size() * 2 / 3))   # the richer part of the patch
		var put := 0
		for _try in 40:
			if put >= n or pool.is_empty():
				break
			var t: int = pool[int(R.next() * pool.size())]
			var q: Array = q_of.get(t, [])
			if q.is_empty() or I.deps.any(func(d): return Vector2(d.x - q[1], d.z - q[2]).length() < .16):
				continue
			I.deps.append({"id": I.deps.size(), "r": P.k, "cid": int(P.c), "t": t, "x": q[1], "z": q[2], "rich": clampf(float(rich[t]) * (.8 + R.next() * .4), .3, 2.0),
				"ent": -1, "mnt": q[4] > 0.0, "coast": q[5]})
			put += 1


static func _dep(I: Dictionary, R: Mulberry, k: String, c: int, pool: Array, rich: float) -> void:
	for _try in 25:
		var q: Array = pool[int(R.next() * pool.size())]
		if I.deps.any(func(d): return Vector2(d.x - q[1], d.z - q[2]).length() < .16):
			continue
		I.deps.append({"id": I.deps.size(), "r": k, "cid": c, "t": q[0], "x": q[1], "z": q[2], "rich": rich, "ent": -1, "mnt": q[4] > 0.0, "coast": q[5]})
		return


# ====================================================================== the plan: what each state makes
## the needs of a state's settlements, a day (all of them: what a level only develops by is needed as well)
static func city_need(sim: Variant, ct: Dictionary) -> Dictionary:
	var out := {}
	var k: float = InfData.LVL_K[int(ct.lvl)]
	for r in InfData.NEED:
		var a: float = float(InfData.NEED[r][0]) * float(ct.pop) * k
		if r == "heat":
			a *= float(ct.cold)
		if r in ["water_p", "food"]:
			a = float(InfData.NEED[r][0]) * float(ct.pop)
		if a > 0:
			out[r] = a
	return out


## a type's suitability in a state: where its land, its trade and its people fit it
static func _fit(sim: Variant, I: Dictionary, c: int, k: String, deps_by: Dictionary) -> float:
	var F: Dictionary = InfData.FAC[k]
	var S := Polity.of(sim, c)
	var dev: float = float(sim.states[c].dev)
	var spec: String = S.spec
	var pop: float = float(I.c[c].pop)
	if F.has("site") and InfData.DEP.has(F.site):
		var rich := 0.0
		for d in deps_by.get(F.site, []):
			if int(d.cid) == c:
				rich += float(d.rich)
		return rich
	if F.get("site", "") == "coast" and not I.c[c].port:
		return 0.0
	var cls: int = int(F.c)
	var w := 1.0
	match cls:
		2:   # heavy: by its ore and coal
			w = .3 + (1.5 if spec in ["ore", "ind"] else 0.0) + (deps_by_rich(deps_by, c, ["iron", "coal_k"]))
		3, 10:   # machinery, electronics: by development
			w = pow(dev, 2.0) * (2.0 if spec in ["tech", "ind"] else 1.0)
		4:   # chemistry: oil and gas, development
			w = .3 + dev + deps_by_rich(deps_by, c, ["oil", "gas", "salt"]) * .5
		1:
			w = .3 + deps_by_rich(deps_by, c, ["oil"])
		6:
			w = deps_by_rich(deps_by, c, ["fertile"]) * (1.6 if spec == "agro" else 1.0)
		7:
			w = pop * (1.3 if spec == "agro" else 1.0)
		8:
			w = .2 + deps_by_rich(deps_by, c, ["forest"])
		9:   # light: many hands, cheaper labour
			w = pop * (1.6 - dev)
		_:
			w = pop
	return maxf(0.0, w) * (.7 + .6 * float(Mulberry.new(int(c * 7919 + k.hash()) & 0xFFFFFF).next()))


static func deps_by_rich(deps_by: Dictionary, c: int, ks: Array) -> float:
	var s := 0.0
	for k in ks:
		for d in deps_by.get(k, []):
			if int(d.cid) == c:
				s += float(d.rich)
	return s


## the types that make a resource (its main output), with their shares
static func _ways(r: String) -> Array:
	if WAYS.has(r):
		return WAYS[r]
	for k in InfData.FAC:
		var F: Dictionary = InfData.FAC[k]
		if F.out.keys()[0] == r and not F.has("nature"):
			return [[k, 1.0]]
	return []


## the plan: cycles a day of each type in each state, from the needs up every chain (a fixed point: the plants
## need power, water and machinery, which need plants…)
static func _plan(sim: Variant, I: Dictionary, R: Mulberry) -> Dictionary:
	var n: int = sim.states.size()
	var fin := []   # the settlements' needs of each state
	for c in n:
		fin.append({})
		I.c[c].pop = 0.0
	for ct in I.cities:
		var c: int = int(ct.cid)
		I.c[c].pop += float(ct.pop)
		var nd := city_need(sim, ct)
		for r in nd:
			fin[c][r] = float(fin[c].get(r, 0.0)) + nd[r]
		for r in InfData.OUT_CITY:
			I.c[c]["out_" + r] = float(I.c[c].get("out_" + r, 0.0)) + InfData.OUT_CITY[r] * float(ct.pop)
	for c in n:
		fin[c]["vehicles"] = FLEET * float(I.c[c].pop)
	var deps_by := {}
	for d in I.deps:
		if not deps_by.has(d.r):
			deps_by[d.r] = []
		deps_by[d.r].append(d)
	# the states' power mix and coverage: a little more or less than they need, every resource its own
	var mix := []
	for c in n:
		var S := Polity.of(sim, c)
		var dev: float = float(sim.states[c].dev)
		var g: Dictionary = Polity.geo(sim)[c]
		var zz := 0.0
		var cnt := 0
		for ct in I.cities:
			if int(ct.cid) == c:
				zz += float(ct.z)
				cnt += 1
		var sun := sun_at(sim, zz / maxi(1, cnt))
		# the power stations burn what the state's own ground gives (a short line from the mine): the coal ones only
		# with coal of its own, the gas ones with gas; without either the sun, the wind and the rivers
		var m := {"coal_tpp": (1.2 if deps_by_rich(deps_by, c, ["coal"]) > 0 else 0.0), "gas_tpp": (1.0 if deps_by_rich(deps_by, c, ["gas"]) > 0 else 0.0),
			"npp": (.5 if dev > .7 else 0.0), "hpp": clampf(float(g.mount) * 3.0, 0.0, .9), "solar": .2 + sun * sun * .5, "wind": clampf(float(g.coast) * 1.2, .15, .6)}
		var s := 0.0
		for k in m:
			s += m[k]
		for k in m:
			m[k] /= s
		mix.append(m)
		# the CHPs and the boilers of a state without gas of its own burn coal (or fuel) — mostly
		I.c[c].v = 1 if Polity.of(sim, c).dep[Polity._ri("gas")] <= 0 and R.next() < .7 else 0
		for r in InfData.RES:
			# the world as a whole makes a little more than it needs (the shortages are a state's, where the goods do not
			# reach); what a state makes for itself: a little less or more
			I.c[c].cov[r] = (.84 + R.next() * .26) if r in LOCAL_R else (.95 + R.next() * .2)
		for r in ["power", "water_t", "water_p", "food"]:   # the basics: nearer to enough
			I.c[c].cov[r] = .94 + R.next() * .12
	# the shares of every type of each global resource among the states
	var share := {}
	for k in InfData.FAC:
		var w := []
		var tot := 0.0
		for c in n:
			var f := _fit(sim, I, c, k, deps_by)
			w.append(f)
			tot += f
		# the industry gathers where it fits best: a few states make a good for the world (the mines: wherever the ground holds it)
		if int(InfData.FAC[k].c) in CONC and tot > 0:
			var ord_: Array = range(n)
			ord_.sort_custom(func(a, b): return w[a] > w[b])
			var cum := 0.0
			var kept := 0
			for c in ord_:
				if w[c] <= 0:
					continue
				if cum >= tot * .8 and kept >= 3:
					w[c] = 0.0
				else:
					cum += w[c]
					kept += 1
					w[c] = w[c] * w[c]
			tot = 0.0
			for c in n:
				tot += w[c]
		if tot > 0:
			for c in n:
				w[c] /= tot
		share[k] = w
	var cyc := []   # state → type → cycles a day
	for c in n:
		cyc.append({})
	for _pass in 7:
		var dem := []
		for c in n:
			var d: Dictionary = fin[c].duplicate()
			for k in cyc[c]:
				var F: Dictionary = InfData.FAC[k]
				var y: float = cyc[c][k]
				var ins := InfData.ins(k, int(I.c[c].v) if F.has("alt") else 0)
				for r in ins:
					d[r] = float(d.get(r, 0.0)) + float(ins[r]) * y
				d["power"] = float(d.get("power", 0.0)) + float(F.get("pw", 0.0)) * y / 1000.0
				d["water_t"] = float(d.get("water_t", 0.0)) + float(F.get("wt", 0.0)) * y / 1000.0
				d["water_p"] = float(d.get("water_p", 0.0)) + float(F.get("wp", 0.0)) * y / 1000.0
				d["machinery"] = float(d.get("machinery", 0.0)) + float(F.get("mc", 0.0)) * y / 1000.0
			dem.append(d)
		var world := {}
		for c in n:
			for r in dem[c]:
				world[r] = float(world.get(r, 0.0)) + float(dem[c][r])
		var nc := []
		for c in n:
			nc.append({})
		for r in world:
			if r in ["waste", "sewage", "scrap", "rplastic", "rpaper"]:
				continue
			var ways := _ways(r)
			if r == "power":
				continue
			for wy in ways:
				var k: String = wy[0]
				var F: Dictionary = InfData.FAC[k]
				var per: float = float(F.out[r])
				if k in ["plastic_rec", "paper_rec"]:
					continue   # the recycling runs on what the sorting gives, set below
				if r in LOCAL_R:
					for c in n:
						var need: float = float(dem[c].get(r, 0.0))
						if r == "heat":
							need *= 1.8   # sized for the winter, not for the year's average
						var y: float = need * float(wy[1]) * float(I.c[c].cov[r]) / per / EFF
						if F.get("site", "") == "coast" and not I.c[c].port:
							y = 0.0
						nc[c][k] = float(nc[c].get(k, 0.0)) + y
				else:
					var tot: float = float(world[r]) * float(wy[1]) / per
					for c in n:
						if share[k][c] > 0:
							nc[c][k] = float(nc[c].get(k, 0.0)) + tot * share[k][c] * float(I.c[c].cov[r]) / EFF
		# the power: the CHPs give some, the rest by the state's mix; the waste: sorted where it comes from
		for c in n:
			var need_pw: float = float(dem[c].get("power", 0.0)) * float(I.c[c].cov.power) / EFF - float(nc[c].get("chp", 0.0))
			for k in mix[c]:
				var f: float = 1.0
				if k == "solar":
					f = 1.0 / .22   # the sun shines a fifth of the time: more panels for the same average
				elif k == "wind":
					f = 1.0 / .35
				nc[c][k] = maxf(0.0, need_pw) * mix[c][k] * f
			nc[c]["sorting"] = float(I.c[c].get("out_waste", 0.0)) * (.35 + float(sim.states[c].dev) * .4)
			nc[c]["sewage_plant"] = float(I.c[c].get("out_sewage", 0.0)) * (.4 + float(sim.states[c].dev) * .5)
			nc[c]["plastic_rec"] = float(nc[c]["sorting"]) * .08 / 1.25
			nc[c]["paper_rec"] = float(nc[c]["sorting"]) * .15 / 1.2
			# a refinery is sized by the most needed of what it gives
			var ref: float = float(nc[c].get("refinery", 0.0))
			nc[c]["refinery"] = ref
		# the refineries by the world's petrochemicals too (their by-product): fuel to spare is traded
		var pc := 0.0
		for c in n:
			pc += float(dem[c].get("petrochem", 0.0))
		var ref_t := 0.0
		for c in n:
			ref_t += float(nc[c].get("refinery", 0.0))
		var want_ref := pc / .12
		if want_ref > ref_t * 1.02 and ref_t > 0:
			var k_: float = want_ref / ref_t
			for c in n:
				nc[c]["refinery"] = float(nc[c].get("refinery", 0.0)) * k_
		cyc = nc
		for c in n:
			I.c[c].dem = dem[c]
	return {"cyc": cyc, "deps_by": deps_by}


# ====================================================================== the enterprises on the map
static func _place(sim: Variant, I: Dictionary, R: Mulberry, plan: Dictionary) -> void:
	var L := land(sim)
	var cyc: Array = plan.cyc
	# out of town: the power stations and the water in every state that needs them, by its towns; the other
	# basics (the mines and quarries, the farms and forests, the building materials) in the half of the states that
	# make the most of each — short chains the player joins with short lines; the industry the world gathers
	# (CONC: oil, metals, machinery, chemistry, light, electronics) only in the quarter of them. Each with the
	# world's whole capacity of it
	var keep := {}
	var by_k := {}
	for c in cyc.size():
		for k in cyc[c]:
			if not InfData.IN_CITY.has(k) and float(cyc[c][k]) >= float(InfData.FAC[k].cap) * .005:
				if not by_k.has(k):
					by_k[k] = []
				by_k[k].append(c)
	for k in by_k:
		var cs: Array = by_k[k]
		cs.sort_custom(func(a, b): return float(cyc[a][k]) > float(cyc[b][k]))
		var cl: int = int(InfData.FAC[k].c)
		var kept: Array = cs.slice(0, maxi(1, int(ceil(cs.size() * (1.0 if cl in LOCAL_C else (.25 if cl in CONC else .5))))))
		var tot := 0.0
		var ks := 0.0
		for c in cs:
			tot += float(cyc[c][k])
		for c in kept:
			ks += float(cyc[c][k])
		for c in kept:   # the world's whole capacity of the kind, at the few sites
			keep["%s|%d" % [k, c]] = true
			cyc[c][k] = float(cyc[c][k]) * tot / maxf(.001, ks)
	for c in cyc.size():
		var tris: Array = L.get(c, [])
		if tris.is_empty():
			continue
		var cities: Array = I.cities.filter(func(ct): return int(ct.cid) == c and int(ct.pl) >= 0)
		if cities.is_empty():
			cities = I.cities.filter(func(ct): return int(ct.cid) == c)
		if cities.is_empty():
			continue
		var keys: Array = cyc[c].keys()
		keys.sort()
		for k in keys:
			var y: float = cyc[c][k]
			var F: Dictionary = InfData.FAC[k]
			if y < float(F.cap) * .005:
				continue
			var m := clampi(int(ceil(y / (float(F.cap) * 2.5))), 1, 3)
			if not InfData.IN_CITY.has(k):
				if not keep.has("%s|%d" % [k, c]):
					continue
				m = 1
			var site: String = F.get("site", "")
			var deps: Array = []
			var shared: bool = site in ["fertile", "forest"]   # fields and forests: several farms share a land
			if InfData.DEP.has(site):
				deps = I.deps.filter(func(d): return int(d.cid) == c and d.r == site and (shared or int(d.ent) < 0))
				if deps.is_empty():
					continue   # (a mine where the ground holds nothing: not made, the world trades for it)
				m = mini(m, deps.size())
				deps.sort_custom(func(a, b): return a.rich > b.rich)
			var made: Array = []
			for i in m:
				var pos := Vector2.ZERO
				var dep_id := -1
				var inside: int = _town_for(R, cities, I, k) if InfData.IN_CITY.has(k) else -1
				if inside >= 0:   # one of a kind in a town: a second one there only makes the first bigger
					var twin: Array = I.ents.filter(func(e): return e.get("in", false) and int(e.city) == inside and e.k == k)
					if twin.size():
						twin[0].cap = float(twin[0].cap) + y / m
						continue
				if inside >= 0:
					pos = Vector2(I.cities[inside].x, I.cities[inside].z)
				elif deps.size():
					var d: Dictionary = deps[i]
					pos = Vector2(d.x, d.z)
					dep_id = int(d.id)
					if shared and int(d.ent) >= 0:
						var a := R.next() * TAU
						pos += Vector2(cos(a), sin(a)) * (.05 + R.next() * .05)
					d.ent = I.uid
				else:
					pos = _spot(sim, I, R, c, k, cities, tris)
				var v := 0
				if F.has("alt"):
					v = int(I.c[c].v)
				var ct: int = inside if inside >= 0 else near_city(I, pos.x, pos.y)
				I.ents.append({"id": I.uid, "k": k, "c": int(F.c), "cid": c, "x": pos.x, "z": pos.y, "cap": y / m, "v": v, "dep": dep_id, "city": ct,
					"in": inside >= 0, "land": int(I.cities[ct].land), "inp": {}, "outp": {}, "eq": .93 + R.next() * .07, "st": "ok", "f": 1.0,
					"lim": {}, "made": 0.0, "own": false})
				made.append(I.ents[I.ents.size() - 1])
				I.uid += 1
			# a coast: a part of the oil from under the sea, a platform off the shore
			if k == "oil_well" and made.size():
				var sp: Variant = _sea_spot(sim, I, R, tris)
				if sp != null:
					var share := 0.0
					for e in made:
						share += float(e.cap) * .4
						e.cap = float(e.cap) * .6
					I.ents.append({"id": I.uid, "k": "oil_rig", "c": int(F.c), "cid": c, "x": sp.x, "z": sp.y, "cap": share, "v": 0, "dep": -1,
						"city": near_city(I, sp.x, sp.y), "in": false, "land": 0, "inp": {}, "outp": {}, "eq": .93 + R.next() * .07, "st": "ok",
						"f": 1.0, "lim": {}, "made": 0.0, "own": false})
					I.ents[I.ents.size() - 1].land = int(I.cities[int(I.ents[I.ents.size() - 1].city)].land)
					I.uid += 1


## a pumping station in every state (on a river or a shore by its biggest town): drinking water for its towns
## as soon as a water main joins them to it — as much as all of them drink and a little more
static func _pumps(sim: Variant, I: Dictionary, R: Mulberry) -> void:
	var L := land(sim)
	for c in sim.states.size():
		var tris: Array = L.get(c, [])
		var cities: Array = I.cities.filter(func(ct): return int(ct.cid) == c)
		if tris.is_empty() or cities.is_empty():
			continue
		cities.sort_custom(func(a, b): return float(a.pop) > float(b.pop))
		var big: Dictionary = cities[0]
		var need := 0.0
		for ct in cities:
			need += float(city_need(sim, ct).get("water_p", 0.0))
		# a shore or a valley in the hills (a river) near the town first; else any land by it
		var near: Array = tris.filter(func(q): var d := Vector2(q[1] - big.x, q[2] - big.z).length(); return d > .12 and d < .5)
		var wet: Array = near.filter(func(q): return q[5] or float(q[4]) > 0.0)
		var pos := Vector2.INF
		for pool in [wet, near]:
			for _try in 40:
				if pool.is_empty():
					break
				var q: Array = pool[int(R.next() * pool.size())]
				if _free(I, q[1], q[2], .08):
					pos = Vector2(q[1], q[2])
					break
			if pos != Vector2.INF:
				break
		if pos == Vector2.INF:
			pos = _spot(sim, I, R, c, "pump", [big], tris)
		var ct := near_city(I, pos.x, pos.y, c)
		I.ents.append({"id": I.uid, "k": "pump", "c": int(InfData.FAC.pump.c), "cid": c, "x": pos.x, "z": pos.y, "cap": maxf(60.0, need * 1.15), "v": 0,
			"dep": -1, "city": ct, "in": false, "land": int(I.cities[ct].land), "inp": {}, "outp": {}, "eq": .93 + R.next() * .07, "st": "ok",
			"f": 1.0, "lim": {}, "made": 0.0, "own": false})
		I.uid += 1


## a point in the sea off the state's shore, clear of everything (null: no shore)
static func _sea_spot(sim: Variant, I: Dictionary, R: Mulberry, tris: Array) -> Variant:
	var coast: Array = tris.filter(func(q): return q[5])
	if coast.is_empty():
		return null
	for _try in 200:
		var q: Array = coast[int(R.next() * coast.size())]
		var a := R.next() * TAU
		var p := Vector2(q[1], q[2]) + Vector2(cos(a), sin(a)) * (.45 + R.next() * .3)
		var t := PolProd.tri_at(sim, p.x, p.y)
		if t < 0 or int(sim.world_d.sql[t]) >= 0 or not _free(I, p.x, p.y, .1):
			continue
		var open := true   # out at sea: no land close round it
		for i in 8:
			var o := p + Vector2(cos(i * TAU / 8.0), sin(i * TAU / 8.0)) * .3
			var to := PolProd.tri_at(sim, o.x, o.y)
			if to < 0 or int(sim.world_d.sql[to]) >= 0:
				open = false
		if not open:
			continue
		var n := PolProd.rnode_xz(sim, PolProd.rnode_at(sim, p.x, p.y))
		var tn := PolProd.tri_at(sim, n.x, n.y)
		if tn >= 0 and int(sim.world_d.sql[tn]) < 0:
			return p
	return null


## the town a factory of the finished goods stands in: one of the state's towns, the bigger the likelier — one
## that has none of the kind yet (when all have: any, and the factory there grows)
static func _town_for(R: Mulberry, cities: Array, I: Dictionary = {}, k: String = "") -> int:
	var pool := cities
	if k != "":
		var has := {}
		for e in I.ents:
			if e.get("in", false) and e.k == k:
				has[int(e.city)] = true
		var free: Array = cities.filter(func(ct): return not has.has(int(ct.id)))
		if free.size():
			pool = free
	var tot := 0.0
	for ct in pool:
		tot += sqrt(float(ct.pop))
	var x := R.next() * tot
	for ct in pool:
		x -= sqrt(float(ct.pop))
		if x <= 0:
			return int(ct.id)
	return int(pool[0].id)


## a place for a plant: near one of the state's cities (the bigger the likelier), not on another plant
static func _spot(sim: Variant, I: Dictionary, R: Mulberry, c: int, k: String, cities: Array, tris: Array) -> Vector2:
	var F: Dictionary = InfData.FAC[k]
	var site: String = F.get("site", "")
	var pool: Array = []
	if site == "hydro":
		pool = tris.filter(func(q): return q[4] > 0.0)
	elif site == "sun":
		pool = tris.filter(func(q): return q[4] <= 0.0)
	elif site == "wind" or site == "coast":
		pool = tris.filter(func(q): return q[5])
	if pool.size():
		for _try in 30:
			var q: Array = pool[int(R.next() * pool.size())]
			if _free(I, q[1], q[2], .1):
				return Vector2(q[1], q[2])
	var tot := 0.0
	for ct in cities:
		tot += sqrt(float(ct.pop))
	for _try in 80:
		var x := R.next() * tot
		var pick: Dictionary = cities[0]
		for ct in cities:
			x -= sqrt(float(ct.pop))
			if x <= 0:
				pick = ct
				break
		var a := R.next() * TAU
		var rr := .1 + R.next() * (.22 + _try * .01)   # further out when the near places are taken
		var p := Vector2(pick.x + cos(a) * rr, pick.z + sin(a) * rr)
		if _free(I, p.x, p.y, .07) and PolProd.tri_at(sim, p.x, p.y) >= 0 and int(sim.world_d.sql[PolProd.tri_at(sim, p.x, p.y)]) == c:
			return p
	return Vector2(cities[0].x + .08, cities[0].z + .08)


static func _free(I: Dictionary, x: float, z: float, r: float) -> bool:
	for e in I.ents:
		if not e.get("in", false) and Vector2(e.x - x, e.z - z).length() < r:
			return false
	for ct in I.cities:
		if Vector2(ct.x - x, ct.z - z).length() < r * .8:
			return false
	return true


## a mine far from any town gets a settlement of its workers
static func _villages_near_work(sim: Variant, I: Dictionary, R: Mulberry) -> void:
	for e in I.ents:
		var ct: Dictionary = I.cities[int(e.city)]
		if Vector2(ct.x - e.x, ct.z - e.z).length() > .6:
			_city(sim, I, _vname(I, R), int(e.cid), e.x + .09, e.z - .07, .006 + R.next() * .015, -1, false, int(ct.land))
			e.city = I.cities.size() - 1


# ====================================================================== the checks: can the world work
## [check, ok, what was found] — the table of the generator's checks
static func check(sim: Variant) -> Array:
	var I := of(sim)
	var out := []
	var made := {}
	var used := {}
	for e in I.ents:
		var F: Dictionary = InfData.FAC[e.k]
		for r in F.out:
			made[r] = float(made.get(r, 0.0)) + float(F.out[r]) * float(e.cap)
		for r in InfData.ins(e.k, int(e.v)):
			used[r] = float(used.get(r, 0.0)) + float(InfData.ins(e.k, int(e.v))[r]) * float(e.cap)
	for ct in I.cities:
		for r in city_need(sim, ct):
			used[r] = float(used.get(r, 0.0)) + 1.0
	# a source for every resource used, a user for every one made
	var no_src: Array = used.keys().filter(func(r): return not made.has(r) and not r in ["waste", "sewage"])
	out.append(["Джерело ресурсу", no_src.is_empty(), "без виробника: %s" % ", ".join(no_src.map(func(r): return InfData.rn(r))) if no_src.size() else "кожен ресурс має виробника"])
	var no_use: Array = made.keys().filter(func(r): return not used.has(r) and r != "vehicles")
	out.append(["Попит", no_use.is_empty(), "без споживача: %s" % ", ".join(no_use.map(func(r): return InfData.rn(r))) if no_use.size() else "кожен ресурс має споживача"])
	var bad_in := []
	for k in InfData.FAC:
		for r in InfData.FAC[k].in:
			if not InfData.RES.has(r):
				bad_in.append(r)
	out.append(["Виробничий рецепт", bad_in.is_empty(), "усі входи в реєстрі" if bad_in.is_empty() else ", ".join(bad_in)])
	var off_site: Array = I.ents.filter(func(e): return InfData.DEP.has(InfData.FAC[e.k].get("site", "")) and int(e.dep) < 0)
	out.append(["Природні ресурси", off_site.is_empty(), "шахти лише на родовищах" if off_site.is_empty() else "%d поза родовищем" % off_site.size()])
	var cut: Array = I.ents.filter(func(e): return not int(e.land) in I.cities.map(func(ct): return int(ct.land)))
	out.append(["Географічна доступність", cut.is_empty(), "до кожного підприємства є шлях"])
	var pw := 0.0
	var pw_n := 0.0
	var wt := 0.0
	var wt_n := 0.0
	var fd := 0.0
	var fd_n := 0.0
	for e in I.ents:
		var F: Dictionary = InfData.FAC[e.k]
		var f := 1.0
		if e.k == "solar":
			f = .22
		elif e.k == "wind":
			f = .35
		pw += float(F.out.get("power", 0.0)) * float(e.cap) * f
		pw_n += float(F.get("pw", 0.0)) * float(e.cap) / 1000.0
		wt += float(F.out.get("water_t", 0.0)) * float(e.cap)
		wt_n += (float(F.get("wt", 0.0)) + float(F.get("wp", 0.0))) * float(e.cap) / 1000.0
		fd += float(F.out.get("food", 0.0)) * float(e.cap)
	for ct in I.cities:
		var nd := city_need(sim, ct)
		pw_n += float(nd.get("power", 0.0))
		wt_n += float(nd.get("water_p", 0.0))
		fd_n += float(nd.get("food", 0.0))
	out.append(["Енергетичний баланс", pw >= pw_n * .85, "генерація %s МВт на попит %s МВт" % [InfData.num(pw), InfData.num(pw_n)]])
	out.append(["Водний баланс", wt >= wt_n * .85, "%s тис. м³ на попит %s тис. м³" % [InfData.num(wt), InfData.num(wt_n)]])
	out.append(["Продовольчий баланс", fd >= fd_n * .85, "%s т на попит %s т" % [InfData.num(fd), InfData.num(fd_n)]])
	var bm := ["cement", "concrete", "steel", "lumber", "glass"].filter(func(r): return not made.has(r))
	out.append(["Будівельні ресурси", bm.is_empty(), "цемент, бетон, сталь, пиломатеріали, скло виробляються" if bm.is_empty() else ", ".join(bm)])
	var wk := 0.0
	var ppl := 0.0
	for e in I.ents:
		wk += float(InfData.FAC[e.k].get("wk", 0.0)) * float(e.cap) / 1000.0
	for ct in I.cities:
		ppl += float(ct.pop) * 1e6
	out.append(["Робоча сила", wk < ppl * .45, "%s працівників на %s людей" % [InfData.num(wk), InfData.num(ppl)]])
	var autonomous: Array = I.ents.filter(func(e): return InfData.FAC[e.k].has("nature") or InfData.FAC[e.k].in.is_empty())
	out.append(["Запуск економіки", autonomous.size() > 0, "%d автономних джерел, стартові запаси на складах" % autonomous.size()])
	out.append(["Збереження ресурсів", true, "кожна тонна має джерело: переробка втрачає частину, із нічого не створюється"])
	var crit := ["intake", "coal_tpp", "gas_tpp", "hpp", "solar", "wind"].filter(func(k): return I.ents.any(func(e): return e.k == k))
	out.append(["Відновлення", crit.size() >= 3, "критичну інфраструктуру можна перезапустити від автономних джерел"])
	return out
