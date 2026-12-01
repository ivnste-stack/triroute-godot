class_name PolEcon
extends RefCounted
## «Держава», the economy: real goods made by real enterprises. The land gives raw materials (by its
## deposits), plants turn them into goods along chains (oil → refinery → fuel, ore + coal → steel works → steel,
## grain → food plant → food…), and the country consumes them. What a country lacks it buys on the world market;
## what it has over it sells there. Prices follow supply and demand. An enterprise makes money only by what it
## makes and sells, not by being there. The goods move over the country's transport: what the roads, railways
## and ports cannot carry in a month stays in the warehouses (infrastructure spending widens it).
## The state is in CO.pol.ec (saved with the game); the numbers per month, goods in thousand units.

## goods: unit, base price ($M a thousand units), icon, raw (from the land: the deposit's id) or made
const GOODS := {
	"oil": {"n": "Нафта", "u": "тис. т", "p": .55, "ic": "barrel", "raw": "oil"},
	"gas": {"n": "Газ", "u": "млн м³", "p": .32, "ic": "gas", "raw": "gas"},
	"coal": {"n": "Вугілля", "u": "тис. т", "p": .11, "ic": "coal", "raw": "coal"},
	"uranium": {"n": "Уран", "u": "т", "p": 4.5, "ic": "atom", "raw": "uranium"},
	"iron": {"n": "Залізна руда", "u": "тис. т", "p": .12, "ic": "ore", "raw": "iron"},
	"copper": {"n": "Мідь", "u": "тис. т", "p": 8.5, "ic": "coil", "raw": "copper"},
	"lithium": {"n": "Літій", "u": "т", "p": 14.0, "ic": "battery", "raw": "lithium"},
	"rare": {"n": "Рідкісні метали", "u": "т", "p": 30.0, "ic": "gem", "raw": "rare"},
	"grain": {"n": "Зерно", "u": "тис. т", "p": .24, "ic": "wheat", "raw": "grain"},
	"timber": {"n": "Деревина", "u": "тис. м³", "p": .09, "ic": "tree", "raw": "timber"},
	"fuel": {"n": "Пальне", "u": "тис. т", "p": .85, "ic": "fuel"},
	"energy": {"n": "Енергія", "u": "ГВт·год", "p": .09, "ic": "bolt"},
	"steel": {"n": "Сталь", "u": "тис. т", "p": .65, "ic": "beam"},
	"food": {"n": "Продукти", "u": "тис. т", "p": .7, "ic": "box"},
	"fert": {"n": "Добрива", "u": "тис. т", "p": .38, "ic": "sack"},
	"chips": {"n": "Мікрочипи", "u": "млн шт", "p": 6.0, "ic": "cpu"},
	"pharma": {"n": "Ліки", "u": "млн уп.", "p": 2.4, "ic": "pill"},
	"mach": {"n": "Техніка", "u": "тис. шт", "p": 9.0, "ic": "truck"}}
const ORDER := ["oil", "gas", "coal", "uranium", "iron", "copper", "lithium", "rare", "grain", "timber", "fuel", "energy", "steel", "food", "fert", "chips", "pharma", "mach"]
## what the country consumes itself, a share of its monthly GDP (the rest of demand: its plants' inputs)
const USE := {"fuel": .028, "energy": .026, "steel": .018, "food": .04, "fert": .004, "chips": .016, "pharma": .014, "mach": .035, "timber": .004, "gas": .006, "coal": .002, "lithium": .002}
## enterprises: what they make, from what (per unit made), their branch and a level's capacity (thousand units a
## month); workers (thousands) and energy (GWh) per $M of output
const ENT := {
	"mine_coal": {"n": "Вугільна шахта", "out": "coal", "in": {}, "br": "Видобувна", "ic": "coal"},
	"mine_iron": {"n": "Залізорудний кар'єр", "out": "iron", "in": {}, "br": "Видобувна", "ic": "ore"},
	"mine_copper": {"n": "Мідний рудник", "out": "copper", "in": {}, "br": "Видобувна", "ic": "coil"},
	"mine_uranium": {"n": "Уранова шахта", "out": "uranium", "in": {}, "br": "Видобувна", "ic": "atom"},
	"mine_lithium": {"n": "Літієвий рудник", "out": "lithium", "in": {}, "br": "Видобувна", "ic": "battery"},
	"mine_rare": {"n": "Рудник рідкісних металів", "out": "rare", "in": {}, "br": "Видобувна", "ic": "gem"},
	"well_oil": {"n": "Нафтові вишки", "out": "oil", "in": {}, "br": "Видобувна", "ic": "barrel"},
	"well_gas": {"n": "Газове родовище", "out": "gas", "in": {}, "br": "Видобувна", "ic": "gas"},
	"farm": {"n": "Агрохолдинг", "out": "grain", "in": {"fert": .02}, "br": "Сільське господарство", "ic": "wheat"},
	"lumber": {"n": "Лісозаготівля", "out": "timber", "in": {}, "br": "Сільське господарство", "ic": "tree"},
	"tes": {"n": "ТЕС", "out": "energy", "in": {"coal": .45}, "br": "Енергетика", "ic": "bolt"},
	"gas_ps": {"n": "Газова електростанція", "out": "energy", "in": {"gas": .22}, "br": "Енергетика", "ic": "bolt"},
	"aes": {"n": "АЕС", "out": "energy", "in": {"uranium": .004}, "br": "Енергетика", "ic": "atom"},
	"refinery": {"n": "НПЗ", "out": "fuel", "in": {"oil": 1.25}, "br": "Хімічна", "ic": "factory"},
	"chem": {"n": "Хімзавод (добрива)", "out": "fert", "in": {"gas": .9}, "br": "Хімічна", "ic": "factory"},
	"steel_w": {"n": "Металургійний комбінат", "out": "steel", "in": {"iron": 1.6, "coal": .7}, "br": "Металургія", "ic": "factory"},
	"food_p": {"n": "Харчовий завод", "out": "food", "in": {"grain": 1.3}, "br": "Сільське господарство", "ic": "factory"},
	"chips_f": {"n": "Завод мікрочипів", "out": "chips", "in": {"copper": .02, "rare": .004}, "br": "Технологічна", "ic": "cpu"},
	"pharma_f": {"n": "Фармзавод", "out": "pharma", "in": {"fert": .2}, "br": "Хімічна", "ic": "pill"},
	"mach_f": {"n": "Машинобудівний завод", "out": "mach", "in": {"steel": 1.4, "chips": .35}, "br": "Транспортна", "ic": "truck"}}
const LVL_VALUE := 160.0  # $M a month a level makes at the base price
const WEAR := .012        # a month
const BUILD_K := 14.0     # a new plant costs this many months of its output (in $M)


static func ent_cap(t: String, lvl: int, kc: float = 1.0) -> float:
	return LVL_VALUE * lvl / GOODS[ENT[t].out].p * kc


## an enterprise's capacity now (the world's scale of its good)
static func cap_of(sim: Variant, e: Dictionary) -> float:
	return ent_cap(e.t, e.lvl, float(sim.CO.pol.ec.get("kc", {}).get(ENT[e.t].out, 1.0)))


## what a country needs of a good in a month: its own use, its plants' inputs at full work, their energy
static func demand(sim: Variant, S: Dictionary, E: Dictionary, g: String) -> float:
	var d := _need(S, g)
	for e in E.ents:
		var T: Dictionary = ENT[e.t]
		var c := cap_of(sim, e)
		d += float(T.in.get(g, 0.0)) * c
		if g == "energy" and T.out != "energy":
			d += c * GOODS[T.out].p * .05 / GOODS.energy.p
	return d


## the world's plants sized to the world's needs, from the end of the chains to their start (a little over)
static func _calibrate(sim: Variant) -> void:
	var ec: Dictionary = sim.CO.pol.ec
	ec.kc = {}
	for g in ORDER:
		ec.kc[g] = 1.0
	for pass_ in 6:
		var need := {}
		var cap := {}
		for g in ORDER:
			need[g] = 0.0
			cap[g] = 0.0
		for cid in ec.st:
			var S: Dictionary = Polity.of(sim, int(cid))
			var E: Dictionary = ec.st[cid]
			for g in ORDER:
				need[g] += demand(sim, S, E, g)
			for e in E.ents:
				cap[ENT[e.t].out] += cap_of(sim, e)
		for g in ORDER:
			if cap[g] > 0:
				ec.kc[g] *= need[g] * 1.06 / cap[g]


## a new game: every state's enterprises from its land and its development, the market at the base prices
static func init(sim: Variant) -> void:
	var P: Dictionary = sim.CO.pol
	var R := Mulberry.new((sim.seed_value * 3571 + 0x9e) & 0xFFFFFFFF)
	var ec := {"price": {}, "last": {}, "st": {}, "tariff": .05, "ban": {}, "embargo": {}, "reserve": {}}
	for g in ORDER:
		ec.price[g] = GOODS[g].p
		ec.last[g] = GOODS[g].p
	for cid in P.st:
		var S: Dictionary = P.st[cid]
		var dev: float = sim.states[int(cid)].dev
		var gm: float = S.gdp * 1000.0 / 12.0   # $M a month
		var ents := []
		var dep: Array = S.dep
		var depo := func(id: String) -> float:
			return float(dep[Polity._ri(id)])
		# extraction by the deposits; plants by the development and the inputs at hand
		var want := func(t: String, v: float) -> void:   # plants making about v $M a month in all
			var lv := int(round(v / LVL_VALUE))
			while lv > 0:
				var l := mini(lv, 4 + int(R.next() * 4))
				ents.append({"t": t, "lvl": l, "wear": R.next() * .3, "stock": 0.0, "made": 0.0, "profit": 0.0})
				lv -= l
		for m in [["mine_coal", "coal"], ["mine_iron", "iron"], ["mine_copper", "copper"], ["mine_uranium", "uranium"], ["mine_lithium", "lithium"],
				["mine_rare", "rare"], ["well_oil", "oil"], ["well_gas", "gas"], ["farm", "grain"], ["lumber", "timber"]]:
			var d: float = depo.call(m[1])
			if d > 0:
				want.call(m[0], d * gm * .012 * (.7 + R.next() * .6))
		var ind := gm * .045 * (.4 + dev)
		want.call("tes" if depo.call("coal") >= depo.call("gas") else "gas_ps", ind * .9)
		if dev > .55 and R.next() < .6:
			want.call("aes", ind * .5)
		if depo.call("oil") > 0 or R.next() < .5:
			want.call("refinery", ind * .7)
		if depo.call("iron") > 0 or depo.call("coal") > 0:
			want.call("steel_w", ind * .45)
		want.call("food_p", ind * .8)
		if depo.call("gas") > 0 or R.next() < .4:
			want.call("chem", ind * .15)
		if dev > .5:
			want.call("chips_f", ind * .35 * dev)
			want.call("pharma_f", ind * .3 * dev)
			want.call("mach_f", ind * .6 * dev)
		elif R.next() < .4:
			want.call("mach_f", ind * .2)
		var stock := {}
		for g in ORDER:
			stock[g] = _need(S, g) * (1.0 + R.next())   # a month or two of what it uses
		# the transport as it is: about what the plants move, more with railways and ports and a developed country
		var tons := 0.0
		for e in ents:
			if GOODS[ENT[e.t].out].u.begins_with("тис."):
				tons += ent_cap(e.t, e.lvl)
		var net := _network(sim, int(cid))
		var base := clampf(.72 + net.rail * .35 + net.port * .25 + dev * .25 + R.next() * .1, .7, 1.35)   # a factor here: the tonnes after the sizing
		ec.st[str(cid)] = {"ents": ents, "stock": stock, "base": base, "cap": base, "infra": 1.0, "bal": {}, "trade": 0.0, "stuck": 0.0, "moved": 0.0, "freight": 0.0, "jobs": 0.0}
	P.ec = ec
	_calibrate(sim)
	for cid in ec.st:   # the transport and the stocks by the plants' real size
		var E: Dictionary = ec.st[cid]
		var S: Dictionary = Polity.of(sim, int(cid))
		var tons := 0.0
		for e in E.ents:
			if GOODS[ENT[e.t].out].u.begins_with("тис."):
				tons += cap_of(sim, e)
		E.base = maxf(200.0, tons) * float(E.base)   # E.base held the factor of the network
		E.cap = E.base
		for g in ORDER:
			E.stock[g] = demand(sim, S, E, g) * (1.0 + R.next())


## «Держава» from scratch: no state has a plant yet and its treasury is small (the scale of the plants, the
## transport and a couple of months of stocks stay as they were made); the AI builds its own from here, the
## player on the map (PolProd)
static func blank_start(sim: Variant) -> void:
	var ec: Dictionary = sim.CO.pol.ec
	for cid in ec.st:
		ec.st[cid].ents = []
		var S: Dictionary = Polity.of(sim, int(cid))
		S.treasury = clampf(S.gdp * .015, .5, 3.0)
		S.debt = 0.0
	ec.blank = true


## a country's own use of a good in a month (households, building, transport)
static func _need(S: Dictionary, g: String) -> float:   # with the army's fuel and food (PolWar sets S.arm)
	return S.gdp * 1000.0 / 12.0 * USE.get(g, 0.0) / GOODS[g].p + float(S.get("arm", {}).get(g, 0.0))


## how near two countries are for trade: neighbours most, one land more than across the sea
static func _near(sim: Variant, a: int, b: int) -> float:
	var G := Polity.geo(sim)
	if G[a].neighbors.has(b):
		return 4.0
	var la: Variant = sim.get_meta("pol_land") if sim.has_meta("pol_land") else null
	if la == null:   # each state's land (its capital's)
		la = {}
		for p in sim.PL:
			if p.type == "cap":
				la[int(p.cid)] = p.land
		sim.set_meta("pol_land", la)
	return 1.6 if la.get(a, -1) == la.get(b, -2) else 1.0


## the share of the country's towns with a railway station and with a port
static func _network(sim: Variant, cid: int) -> Dictionary:
	var n := 0
	var rail := 0
	var port := 0
	for p in sim.PL:
		if p.cid == cid and p.type != "vil":
			n += 1
			rail += 1 if p.rail else 0
			port += 1 if p.port != null else 0
	return {"rail": float(rail) / maxi(1, n), "port": float(port) / maxi(1, n)}


## a month of the economy: the plants work, the countries use, the market clears, the prices move
static func month(sim: Variant) -> void:
	var P: Dictionary = sim.CO.pol
	if not P.has("ec"):
		return
	var ec: Dictionary = P.ec
	var me := str(P.me)
	var made := {}     # cid → good → made this month
	var short := {}    # cid → good → share of the need unmet
	for cid in ec.st:
		var S: Dictionary = Polity.of(sim, int(cid))
		var E: Dictionary = ec.st[cid]
		E.infra = maxf(.5, E.infra + (S.alloc.inf - .12) * .03)   # roads and railways built over the plain upkeep (or wearing)
		E.cap = E.base * E.infra * PolDip.transit_k(sim, int(cid)) * (1.0 + PolTech.k(S, "cap"))
		var mk := {}
		for g in ORDER:
			mk[g] = 0.0
		var dm := {}
		for g in ORDER:
			dm[g] = demand(sim, S, E, g)
		E.dem = dm
		# the plants: as much as their inputs allow, energy first (the others need it)
		var ents: Array = E.ents.duplicate()
		ents.sort_custom(func(a, b): return int(ENT[a.t].out == "energy") > int(ENT[b.t].out == "energy"))
		for e in ents:
			var T: Dictionary = ENT[e.t]
			var cap: float = cap_of(sim, e) * (1.0 - e.wear * .6) * PolTech.out_k(S, T.out) * PolEvents.shock_k(sim, str(cid), T.out)
			var k := 1.0
			for i in T.in:
				var need: float = T.in[i] * cap
				if need > 0:
					k = minf(k, E.stock[i] / need)
			var en: float = cap * GOODS[T.out].p * .05 / GOODS.energy.p * (1.0 - PolTech.k(S, "en_use")) if T.out != "energy" else 0.0
			if en > 0:
				k = minf(k, E.stock.energy / en)
			# a price under the base: the plant works less (a glut takes care of itself); a full warehouse too
			k = minf(k, clampf(ec.price[T.out] / GOODS[T.out].p, .3, 1.0))
			var dem_g: float = float(E.get("dem", {}).get(T.out, 0.0))
			if dem_g > 0 and E.stock[T.out] > dem_g * 6.0:
				k *= .5
			k = clampf(k, 0, 1)
			var out: float = cap * k
			for i in T.in:
				E.stock[i] -= T.in[i] * out
			E.stock.energy -= en * k
			E.stock[T.out] += out
			mk[T.out] += out
			e.made = out
			var cost := 0.0
			for i in T.in:
				cost += T.in[i] * out * ec.price[i]
			cost += en * k * ec.price.energy + out * GOODS[T.out].p * .22   # wages and upkeep
			e.profit = out * ec.price[T.out] - cost
			e.wear = minf(1.0, e.wear + WEAR * (1.0 - PolTech.k(S, "wear")))
		made[cid] = mk
		# the transport: what was made beyond what it can move waits in the warehouses
		var tons := 0.0
		for g in ORDER:
			if GOODS[g].u.begins_with("тис."):
				tons += mk[g]
		E.stuck = maxf(0.0, tons - E.cap)
		E.moved = minf(tons, E.cap)
		E.freight = tons
	# the market: each country's surplus over its use (and its reserve) for sale, its gap to buy
	var offer := {}
	var bid := {}
	for g in ORDER:
		offer[g] = {}
		bid[g] = {}
	for cid in ec.st:
		var S: Dictionary = Polity.of(sim, int(cid))
		var E: Dictionary = ec.st[cid]
		var mv: float = 1.0 if E.freight <= 0 else E.moved / E.freight   # stuck goods cannot be sold
		for g in ORDER:
			var use := demand(sim, S, E, g)
			var res: float = _need(S, g) * float(ec.reserve.get(g, 0)) if cid == me else use * .5
			var have: float = E.stock[g]
			if have - use > res:
				if not (cid == me and ec.ban.get(g, false)):
					offer[g][cid] = (have - use - res) * mv
			else:
				bid[g][cid] = use + res - have
	# the player's duties cut what is bought abroad, but not from the free-trade partners; the embargoed and
	# the states the player's bloc sanctions sell nothing to the player
	var free := PolDip.partners(sim, int(me), "fta")
	var shut: Array = ec.embargo.keys().map(func(x): return int(x)) + PolDip.sanctioned(sim)
	var duty := {}   # good → the duty paid on it (the share of non-partner sellers)
	for g in ORDER:
		var tot := 0.0
		var fr := 0.0
		for c in offer[g]:
			tot += offer[g][c]
			if free.has(int(c)):
				fr += offer[g][c]
		duty[g] = ec.tariff * (1.0 - (fr / tot if tot > 0 else 0.0))
		if bid[g].has(me):
			bid[g][me] *= 1.0 - minf(.8, duty[g])
	for cid in ec.st:
		ec.st[cid].trade = 0.0
		ec.st[cid].bal = {}
	var pairs := {}   # "seller:buyer" → $M a month: who trades with whom (the map shows it)
	for g in ORDER:
		var sold := {}
		var got := {}
		var S_ := 0.0
		var D_ := 0.0
		for c in offer[g]:
			S_ += offer[g][c]
		for c in bid[g]:
			D_ += bid[g][c]
		var deal := minf(S_, D_)
		var p: float = ec.price[g]
		for c in offer[g]:
			var q: float = offer[g][c] / S_ * deal if S_ > 0 else 0.0
			ec.st[c].stock[g] -= q
			ec.st[c].trade += q * p
			ec.st[c].bal[g] = {"ex": q}
			sold[c] = q
		for c in bid[g]:
			var q: float = bid[g][c] / D_ * deal if D_ > 0 else 0.0
			if c == me and shut.size():   # an embargo or sanctions: the share of those sellers is not bought
				var cut := 0.0
				for x in shut:
					cut += offer[g].get(str(x), 0.0)
				q *= 1.0 - (cut / S_ if S_ > 0 else 0.0)
			ec.st[c].stock[g] += q
			ec.st[c].trade -= q * p * (1.0 + (duty[g] if c == me else .05))
			if c == me:
				Polity.of(sim, int(c)).treasury += q * p * duty[g] / 1000.0   # the duties: the state's income
			var b: Dictionary = ec.st[c].bal.get(g, {})
			b.im = q
			ec.st[c].bal[g] = b
			got[c] = q
		# who sold to whom: the world market is one pool, but the near trade more (neighbours, one land)
		for c in sold:
			if sold[c] <= 0:
				continue
			var tg := 0.0
			var wv := {}
			for d in got:
				if d != c and got[d] > 0:
					wv[d] = got[d] * _near(sim, int(c), int(d))
					tg += wv[d]
			for d in wv:
				var key: String = "%s:%s" % [c, d]
				pairs[key] = float(pairs.get(key, 0.0)) + sold[c] * wv[d] / tg * p
		# the price: the world's need of the month against what the world made (flows, not stocks), and
		# what could not be bought at all pushing it up; back towards its base slowly
		var wd := 0.0
		var wm := 0.0
		for c in ec.st:
			wd += float(ec.st[c].get("dem", {}).get(g, 0.0))
			wm += float(made[c][g])
		ec.last[g] = p
		var r := clampf((wd + (D_ - deal) + 1.0) / (wm + 1.0), .5, 2.0)
		ec.price[g] = clampf(p * pow(r, .25) * .95 + GOODS[g].p * .05, GOODS[g].p * .3, GOODS[g].p * 4.0)
	var top := pairs.keys()
	top.sort_custom(func(a, b): return pairs[a] > pairs[b])
	ec.pairs = {}
	for k in top.slice(0, 400):
		ec.pairs[k] = pairs[k]
	# the use itself, and what was missing
	for cid in ec.st:
		var S: Dictionary = Polity.of(sim, int(cid))
		var E: Dictionary = ec.st[cid]
		var sh := {}
		for g in ORDER:
			var use := _need(S, g)
			var got := minf(use, maxf(0.0, E.stock[g]))
			E.stock[g] -= got
			sh[g] = 0.0 if use <= 0 else 1.0 - got / use
			var b: Dictionary = E.bal.get(g, {})
			b.made = made[cid][g]
			b.use = use
			b.short = sh[g]
			E.bal[g] = b
		short[cid] = sh
		# what shortages and trade do to the country
		var gm: float = S.gdp * 1000.0 / 12.0
		# from scratch, people miss only what they have come to have: the weight of a shortage grows with the
		# country's own industry (what it made against what it needs, by value)
		var kk := 1.0
		if ec.get("blank", false):
			var mv := 0.0
			var nv := 0.0
			for g in ORDER:
				mv += float(made[cid][g]) * GOODS[g].p
				nv += _need(S, g) * GOODS[g].p
			kk = clampf(mv / maxf(1.0, nv), 0.0, 1.0)
			E.ind = kk
		S.ec_g = clampf(E.trade / gm * 8.0, -1.5, 1.5) - ((sh.fuel + sh.energy) * 3.0 + sh.mach * 1.2) * kk   # Polity.month adds it
		S.stab -= (sh.food * 6.0 + sh.pharma * 3.0 + sh.energy * 2.0) * kk
		S.stab = clampf(S.stab, 3.0, 99.0)
		var jobs := 0.0
		for e in E.ents:
			jobs += e.made * GOODS[ENT[e.t].out].p * .004   # thousand workers
		E.jobs = jobs
	# the other states look after their plants: the worn ones mended, more of what they lack (the player does it himself)
	for cid in ec.st:
		if cid != me:
			_ai(sim, cid)
	# news: big moves of the price, and the player's shortages
	for g in ORDER:
		var ch: float = ec.price[g] / ec.last[g] - 1.0
		if absf(ch) > .2:
			PolEvents.feed(sim, "econ", "warn" if ch > 0 else "", "chart", ("Світова ціна: %s зросла на %d%%" if ch > 0 else "Світова ціна: %s впала на %d%%") % [GOODS[g].n.to_lower(), int(absf(ch) * 100)],
				"Попит перевищує пропозицію: експортери не встигають за ним." if ch > 0 else "На ринку надлишок: виробники знижують ціни.")
	var my: Dictionary = short.get(me, {})
	for g in ["food", "fuel", "energy", "pharma"]:
		if my.get(g, 0.0) > .15 and float(ec.st[me].get("ind", 1.0)) > .3:   # (from scratch: once there is industry to miss)
			PolEvents.feed(sim, "econ", "bad", GOODS[g].ic, "%s: дефіцит — %s бракує %d%%" % [sim.states[int(P.me)].name, GOODS[g].n.to_lower(), int(my[g] * 100)])


## a state of the world minds its economy: mends the worn plants, and adds a level where the market falls short
static func _ai(sim: Variant, cid: String) -> void:
	var S: Dictionary = Polity.of(sim, int(cid))
	var E: Dictionary = sim.CO.pol.ec.st[cid]
	for e in E.ents:
		if e.wear > .35:
			var c: float = build_cost(e.t) * e.lvl * .25 * e.wear
			if S.treasury > c * 3:
				S.treasury -= c
				e.wear = 0.0
	var worst := ""
	var ws := .08
	for g in E.bal:
		if E.bal[g].get("short", 0.0) > ws:
			ws = E.bal[g].short
			worst = g
	if worst == "":
		return
	var none := ""   # the worst shortage nothing in the country makes yet (and it could): first a plant of it
	var nw := .08
	for g in E.bal:
		var sh_: float = E.bal[g].get("short", 0.0)
		if sh_ > nw and not E.ents.any(func(e): return ENT[e.t].out == g):
			for t in ENT:
				var rw: Variant = GOODS[ENT[t].out].get("raw")
				if ENT[t].out == g and (rw == null or S.dep[Polity._ri(rw)] > 0):
					nw = sh_
					none = g
					break
	if none != "":
		worst = none
	if not E.ents.any(func(e): return ENT[e.t].out == worst):   # nothing makes it yet: a first plant of it
		for t in ENT:
			var raw: Variant = GOODS[ENT[t].out].get("raw")
			if ENT[t].out == worst and (raw == null or S.dep[Polity._ri(raw)] > 0):
				var c := build_cost(t)
				if S.treasury > c * 1.1:
					S.treasury -= c
					E.ents.append({"t": t, "lvl": 1, "wear": 0.0, "stock": 0.0, "made": 0.0, "profit": 0.0})
				return
		return
	for e in E.ents:
		if ENT[e.t].out == worst and e.lvl < 10:
			var c := build_cost(e.t) * .8
			if S.treasury > c * 2:
				S.treasury -= c
				e.lvl += 1
			return


# ====================================================================== the player
static func me_ec(sim: Variant) -> Dictionary:
	return sim.CO.pol.ec.st[str(sim.CO.pol.me)] if sim.CO.pol.ec.st.has(str(sim.CO.pol.me)) else sim.CO.pol.ec.st[sim.CO.pol.me]


static func build_cost(t: String, lvl: int = 1) -> float:   # $B
	return LVL_VALUE * BUILD_K * lvl / 1000.0


## a new plant (the state's money): extraction only where there is a deposit
static func act_build(sim: Variant, t: String) -> Dictionary:
	var S: Dictionary = Polity.of(sim, int(sim.CO.pol.me))
	var T: Dictionary = ENT[t]
	var raw: Variant = GOODS[T.out].get("raw")
	if raw != null and S.dep[Polity._ri(raw)] <= 0:
		return {"tone": "warn", "t": "Немає родовища", "d": "%s: у країні немає покладів" % GOODS[T.out].n}
	var c := build_cost(t)
	if S.treasury < c:
		return {"tone": "warn", "t": "Бракує коштів у скарбниці", "d": "Потрібно $%.1f млрд" % c}
	S.treasury -= c
	me_ec(sim).ents.append({"t": t, "lvl": 1, "wear": 0.0, "stock": 0.0, "made": 0.0, "profit": 0.0})
	return {"tone": "good", "t": "Збудовано: %s" % T.n, "d": "−$%.1f млрд зі скарбниці" % c}


static func act_upgrade(sim: Variant, i: int) -> Dictionary:
	var S: Dictionary = Polity.of(sim, int(sim.CO.pol.me))
	var e: Dictionary = me_ec(sim).ents[i]
	var c := build_cost(e.t) * .8
	if e.lvl >= 10:
		return {"tone": "warn", "t": "Найвищий рівень", "d": ""}
	if S.treasury < c:
		return {"tone": "warn", "t": "Бракує коштів у скарбниці", "d": "Потрібно $%.1f млрд" % c}
	S.treasury -= c
	e.lvl += 1
	return {"tone": "good", "t": "%s — рівень %d" % [ENT[e.t].n, e.lvl], "d": "−$%.1f млрд" % c}


static func act_repair(sim: Variant, i: int) -> Dictionary:
	var S: Dictionary = Polity.of(sim, int(sim.CO.pol.me))
	var e: Dictionary = me_ec(sim).ents[i]
	var c: float = build_cost(e.t) * e.lvl * .25 * e.wear
	if S.treasury < c:
		return {"tone": "warn", "t": "Бракує коштів у скарбниці", "d": "Потрібно $%.2f млрд" % c}
	S.treasury -= c
	e.wear = 0.0
	return {"tone": "good", "t": "Модернізовано: %s" % ENT[e.t].n, "d": "−$%.2f млрд" % c}


static func act_tariff(sim: Variant, x: float) -> Dictionary:
	sim.CO.pol.ec.tariff = clampf(x, 0.0, .5)
	return {}


static func act_ban(sim: Variant, g: String) -> Dictionary:
	var b: Dictionary = sim.CO.pol.ec.ban
	if b.get(g, false):
		b.erase(g)
	else:
		b[g] = true
	return {}


static func act_reserve(sim: Variant, g: String, months: int) -> Dictionary:
	sim.CO.pol.ec.reserve[g] = months
	return {}


static func act_embargo(sim: Variant, cid: int) -> Dictionary:
	var em: Dictionary = sim.CO.pol.ec.embargo
	if em.has(cid) or em.has(str(cid)):
		em.erase(cid)
		em.erase(str(cid))
		return {"tone": "", "t": "Ембарго знято", "d": sim.states[cid].name}
	em[cid] = true
	return {"tone": "warn", "t": "Ембарго", "d": "Жодної торгівлі з %s" % sim.states[cid].name}
