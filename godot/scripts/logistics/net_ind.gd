class_name NetInd
extends RefCounted
## «Альтернатива»: the world's industry the network carries for (CO.ind). Concerns (metal, cars, energy, food,
## medicines, retail, building) own plants in towns of many countries and continents. Every plant makes goods
## and needs others: ore → steel → parts → engines and cars; crude → fuel, chemicals, gas; grain → meat → food;
## the retail centres take the end goods. Each need is a link — a steady flow of tons a month from a supplier
## plant to the plant that uses it: inside one concern (its own plants in other countries) or bought from
## another concern, often on another continent.
##   · the exchange offers links as contracts: so many tons a month for 3 months to 3 years, a rate a ton; the
##     shipments appear at the supplier's town on a schedule and go through the player's network;
##   · the plants live by their supplies: a link carried by others arrives at 75–100%, one the player carries
##     arrives as well as the player delivers. A plant short of its inputs works less — it needs less and its
##     own buyers get less (the next contract down the chain shrinks); a plant fed well grows;
##   · a month settled: the on-time share of a contract below 85% costs a penalty; three bad months and the
##     concern ends the contract.

const D = preload("res://scripts/logistics/game_data.gd")
const PROD := {
	"ore": ["Залізна руда", "metal"], "steel": ["Сталь", "metal"], "crude": ["Сира нафта", "crude"], "fuel": ["Пальне", "fuel"],
	"chem": ["Хімікати", "chem"], "lpg": ["Скраплений газ", "gas"], "grain": ["Зерно", "grain"], "meat": ["М'ясо й риба", "rcont"],
	"food": ["Продукти", "food"], "cement": ["Цемент і будматеріали", "build"], "parts": ["Комплектуючі", "cont"], "elec": ["Електроніка", "elec"],
	"engines": ["Двигуни й обладнання", "engines"], "cars": ["Автомобілі", "cars"], "furn": ["Меблі", "furn"], "med": ["Ліки", "med"], "expl": ["Вибухівка", "expl"]}

## a plant: what it makes and needs at full work (tons a month at size 1); where it stands
const KIND := {
	"mine": {"n": "Рудник", "ic": "ore", "out": {"ore": 3000}, "in": {"expl": 6}, "at": "small"},
	"oil": {"n": "Нафтопромисел", "ic": "barrel", "out": {"crude": 4000}, "in": {"chem": 20}, "at": "small"},
	"farm": {"n": "Агрохолдинг", "ic": "wheat", "out": {"grain": 2500}, "in": {"chem": 40, "fuel": 60}, "at": "small"},
	"ranch": {"n": "Тваринницький комплекс", "ic": "tractor", "out": {"meat": 300}, "in": {"grain": 700}, "at": "small"},
	"cement": {"n": "Цементний завод", "ic": "building", "out": {"cement": 1500}, "in": {"fuel": 60, "expl": 4}, "at": "any"},
	"refin": {"n": "НПЗ", "ic": "flame", "out": {"fuel": 2400, "chem": 300, "lpg": 400}, "in": {"crude": 3200}, "at": "port"},
	"steel": {"n": "Металургійний комбінат", "ic": "factory", "out": {"steel": 1800}, "in": {"ore": 2700, "lpg": 120}, "at": "big"},
	"parts": {"n": "Завод комплектуючих", "ic": "gear", "out": {"parts": 500}, "in": {"steel": 600, "chem": 40}, "at": "big"},
	"elec": {"n": "Завод електроніки", "ic": "cpu", "out": {"elec": 60}, "in": {"parts": 50, "chem": 10}, "at": "big"},
	"motor": {"n": "Моторний завод", "ic": "gear", "out": {"engines": 40}, "in": {"steel": 120, "parts": 60}, "at": "big"},
	"auto": {"n": "Автозавод", "ic": "factory", "out": {"cars": 400}, "in": {"steel": 300, "parts": 200, "elec": 20, "engines": 30}, "at": "big"},
	"foodp": {"n": "Харчовий комбінат", "ic": "apple", "out": {"food": 500}, "in": {"grain": 700, "meat": 150}, "at": "any"},
	"furn": {"n": "Меблева фабрика", "ic": "sofa", "out": {"furn": 120}, "in": {"parts": 30, "chem": 15}, "at": "any"},
	"pharma": {"n": "Фармацевтичний завод", "ic": "pill", "out": {"med": 20}, "in": {"chem": 30}, "at": "big"},
	"explp": {"n": "Завод вибухівки", "ic": "flask", "out": {"expl": 30}, "in": {"chem": 40}, "at": "any"},
	"dc": {"n": "Розподільчий центр", "ic": "warehouse", "out": {}, "in": {"food": 150, "med": 8, "elec": 15, "cars": 60, "furn": 25, "fuel": 300, "cement": 400}, "at": "big"},
	# the shops of a town: supplied from the distribution centres round it (food and one more kind of goods) —
	# the flows from a centre to the towns of its country, so the exchange has senders and consignees all over
	"shop": {"n": "Магазини міста", "ic": "cart", "out": {}, "in": {"food": 45, "furn": 8, "elec": 5, "med": 3}, "at": "any", "shop": 1}}
const SHOP_GOODS := ["furn", "elec", "med"]   # a town's shops take food and one of these

## the concerns: industry of their names, how many of them, their kinds of plants
const CORP := [["metal", 3, ["mine", "mine", "steel", "parts"]], ["auto", 3, ["parts", "motor", "auto", "elec"]], ["energy", 3, ["oil", "oil", "refin", "explp"]],
	["agro", 3, ["farm", "farm", "ranch", "foodp"]], ["pharma", 2, ["pharma", "explp", "furn"]], ["retail", 3, ["dc", "dc", "dc", "dc"]], ["build", 2, ["cement", "cement", "furn"]]]
const COLS := ["#5cc8f2", "#f1c453", "#e8743b", "#7ed957", "#c77dff", "#ff6b9a", "#3ddbd9", "#ffd166", "#a0c4ff", "#f28482", "#90be6d", "#b5838d", "#ffb703", "#8ecae6",
	"#e9c46a", "#f4a261", "#2a9d8f", "#bdb2ff", "#caffbf", "#ffc6ff"]
const MONTHS := [3, 6, 12, 24, 36]
const TERM_K := {3: 1.08, 6: 1.04, 12: 1.0, 24: .97, 36: .95}   # a longer contract: a little lower rate, a steadier flow
const PIECE := {"road": 20.0, "rail": 900.0, "sea": 6000.0, "air": 30.0}   # the largest consignment of a shipment by the way's main transport
const OK_SHARE := .85      # the on-time share of a month below which the contract is penalised
const PEN := .25           # the penalty: of the rate for every ton not delivered on time
const MISS_MAX := 3        # bad months before the concern ends the contract
const OFF_DAYS := [10, 20]  # how long an offer stays on the exchange
const PLAN_DAYS := 14      # a contract taken waits so long for the player's route, then the concern gives it to others
const ONCE_K := .35        # the share of one-off shipments among the new offers
const OPEN_SHARE := .7     # the share of the exchange's offers the company may take now (the rest: licences, permits)
const TENDER_K := .14      # the share of tenders: a long contract given to the carrier that bids the lowest rate
const TENDER_TIER := 2     # tenders open with the licence «Вантажні перевезення»
const BID_K := [1.0, .95, .9, .85]   # the bids the player can make: shares of the tender's ceiling
const EARLY := 60.0        # the first days: offers near the headquarters, small enough for the first trucks


static func on(sim: Variant) -> bool:
	return sim != null and not sim.CO.is_empty() and sim.CO.has("ind")


static func of(sim: Variant) -> Dictionary:
	return sim.CO.ind


static func pname(p: String) -> String:
	return PROD[p][0]


static func cg_of(p: String) -> String:
	return PROD[p][1]


# ====================================================================== the start
## the world's concerns and their plants: all of it but the first contracts round the headquarters, so it is
## worked out while the player picks the country (Main._pick_hq → prewarm), not on the click that starts the game.
## The same random stream goes on in init: the world comes out the same whenever it was made
static func world(sim: Variant) -> Dictionary:
	var r := Mulberry.new((int(sim.seed_value) * 7717 + 4242) & 0xFFFFFFFF)
	var W := {"key": _world_key(sim), "r": r, "used": {}, "I": {"corp": [], "pl": [], "ln": [], "off": [], "ctr": [], "uid": 1, "d0": sim.day}}
	var I: Dictionary = W.I
	var PL: Array = sim.PL
	var lands := {}
	for p in PL:
		lands[p.land] = int(lands.get(p.land, 0)) + 1
	var big_lands: Array = lands.keys().filter(func(l): return int(lands[l]) >= 8)
	var ci := 0
	for C in CORP:
		for n in int(C[1]):
			var home: int = big_lands[int(r.next() * big_lands.size())] if r.next() < .8 else lands.keys()[int(r.next() * lands.size())]
			var nm: String = sim._firm_name(String(C[0]), r)
			I.corp.append({"id": ci, "n": nm, "ind": C[0], "col": COLS[ci % COLS.size()], "home": home})
			for k in C[2]:
				_add_pl(sim, W, k, ci, _place(sim, W, k, home, null))
			if r.next() < .5:   # a second plant of one kind, on another land
				var k2: String = C[2][int(r.next() * C[2].size())]
				_add_pl(sim, W, k2, ci, _place(sim, W, k2, lands.keys()[int(r.next() * lands.size())], null))
			ci += 1
	return W


## what the world of plants depends on besides the seed: the day and the conflicts (no plant in a war)
static func _world_key(sim: Variant) -> int:
	return hash([sim.day, sim.CO.get("conf", [])])


## the town for a plant of kind k: weighted by size and kind, on its concern's home land, near (the
## headquarters, for the first contracts) when given; the fewer plants a town has the likelier
static func _place(sim: Variant, W: Dictionary, k: String, home: int, near: Variant) -> int:
	var r: Mulberry = W.r
	var used: Dictionary = W.used
	var at: String = KIND[k].at
	var best := -1
	var bw := -1.0
	for p in sim.PL:
		if sim.in_conf(p.cid):
			continue
		var w: float = r.next() * (sqrt(maxf(.05, p.pop)) + .3)
		if at == "big":
			w *= 3.0 if p.type in ["cap", "big", "city"] else .25
		elif at == "small":
			w *= 2.0 if p.type == "town" else .6
		elif at == "port":
			w *= 3.0 if p.port != null else .5
		w *= 2.5 if p.land == home else .35
		if near != null:   # near the headquarters (the first contracts): in its country, which the first licence covers
			var d: float = JS.hypot(p.x - near.x, p.z - near.z)
			w = (w + .1) * (8.0 if p.cid == near.cid and p.id != near.id else (.1 if p.land == near.land and d < 2.4 and d > .2 else .01))
		w /= 1.0 + float(used.get(p.id, 0)) * 1.5
		if w > bw:
			bw = w
			best = p.id
	used[best] = int(used.get(best, 0)) + 1
	return best


static func _add_pl(sim: Variant, W: Dictionary, k: String, corp: int, pid: int, small := false) -> void:
	var r: Mulberry = W.r
	var I: Dictionary = W.I
	var P: Dictionary = sim.PL[pid]
	var sz := clampf(.5 + sqrt(maxf(.05, P.pop)) * .45 + r.next() * .3, .5, 1.8)
	if small:   # the first contracts' plants: small flows for the first light trucks
		sz = .5 + r.next() * .2
	I.pl.append({"id": I.pl.size(), "k": k, "corp": corp, "pid": pid, "sz": snappedf(sz, .01), "e": .9 + r.next() * .1, "good": 0})


static func init(sim: Variant) -> void:
	var CO: Dictionary = sim.CO
	CO.tier = 1   # licences step by step: the roads of the home country, then abroad, then rail, sea and air
	sim.fuel_off()   # no filling stations: a trip's fuel is counted and paid as it goes
	CO.board = []
	var W: Variant = sim.get_meta("ind_world") if sim.has_meta("ind_world") else null
	if W != null:
		sim.remove_meta("ind_world")
	if W == null or W.key != _world_key(sim):
		W = world(sim)
	var I: Dictionary = W.I
	CO.ind = I
	var r: Mulberry = W.r
	var PL: Array = sim.PL
	# the first contracts: a retail centre in the headquarters' town and small plants round it in its country
	# (the first licence covers it): furniture, medicines, electronics, explosives, a second retail centre,
	# components and a refinery's chemicals for them — light flows between them for the first trucks
	var H: Dictionary = PL[CO.hq]
	var ret: Array = I.corp.filter(func(c): return c.ind == "retail")
	if not I.pl.any(func(P): return P.k == "dc" and int(P.pid) == int(CO.hq)):
		_add_pl(sim, W, "dc", int(ret[0].id), CO.hq, true)
	for k in ["furn", "pharma", "elec", "explp", "dc", "parts", "refin"]:
		var cs: Array = I.corp.filter(func(c): return k in _kinds(String(c.ind)))
		_add_pl(sim, W, k, int(cs[int(r.next() * cs.size())].id), _place(sim, W, k, H.land, H), true)
	_shops(sim, I)
	_links(sim, I, r)
	for i in 6:
		day(sim)


## the shops of every town without a distribution centre (villages aside), of the retail concern whose centre is
## nearest; a random stream of their own, so the rest of the world stays as it was
static func _shops(sim: Variant, I: Dictionary) -> void:
	var dcs: Array = I.pl.filter(func(P): return P.k == "dc")
	if dcs.is_empty():
		return
	var has_dc := {}
	for P in dcs:
		has_dc[int(P.pid)] = true
	var r := Mulberry.new((int(sim.seed_value) * 4099 + 777) & 0xFFFFFFFF)
	for p in sim.PL:
		if p.get("type", "") == "vil" or has_dc.has(int(p.id)) or sim.in_conf(p.cid):
			continue
		var best: Dictionary = dcs[0]
		var bd := 1e9
		for P in dcs:
			var q: Dictionary = sim.PL[P.pid]
			var d: float = JS.hypot(q.x - p.x, q.z - p.z) * (1.0 if q.land == p.land else 4.0)
			if d < bd:
				bd = d
				best = P
		I.pl.append({"id": I.pl.size(), "k": "shop", "corp": int(best.corp), "pid": int(p.id), "sz": snappedf(clampf(.4 + sqrt(maxf(.05, p.pop)) * .3, .4, 1.5), .01),
			"e": .9 + r.next() * .1, "good": 0, "g2": SHOP_GOODS[int(r.next() * SHOP_GOODS.size())]})


static func _kinds(ind: String) -> Array:
	for C in CORP:
		if C[0] == ind:
			return C[2]
	return []


## the needs of every plant met by suppliers: its own concern's plants first, the nearer the likelier, some
## from another continent
static func _links(sim: Variant, I: Dictionary, r: Mulberry) -> void:
	var PL: Array = sim.PL
	var makers := {}
	for P in I.pl:
		for p in KIND[P.k].out:
			if not makers.has(p):
				makers[p] = []
			makers[p].append(P)
	var dcs: Array = I.pl.filter(func(P): return P.k == "dc")
	for B in I.pl:
		var Pb: Dictionary = PL[B.pid]
		var shop: bool = KIND[B.k].has("shop")
		for p in KIND[B.k].in:
			if shop and p != "food" and p != String(B.get("g2", "")):
				continue
			var need: float = float(KIND[B.k].in[p]) * float(B.sz)
			var ms: Array = (dcs if shop else makers.get(p, [])).filter(func(A): return A.pid != B.pid)
			if ms.is_empty():
				continue
			var n := 1 if need < 60 or shop else (2 if need < 1500 else 3)
			var got := []
			for i in n:
				var tw := 0.0
				var ws := []
				for A in ms:
					var Pa: Dictionary = PL[A.pid]
					var d: float = JS.hypot(Pa.x - Pb.x, Pa.z - Pb.z)
					var w: float = (5.0 if A.corp == B.corp else 1.0) / (1.0 + d / 3.0) * (1.0 if Pa.land == Pb.land else .3) * (3.0 if Pa.cid == Pb.cid else 1.0) * (0.0 if got.has(A) else 1.0)
					w *= sqrt(float(A.sz))
					tw += w
					ws.append(w)
				if tw <= 0:
					break
				var x := r.next() * tw
				for j in ms.size():
					x -= ws[j]
					if x <= 0:
						got.append(ms[j])
						break
			var sh := []
			var st := 0.0
			for A in got:
				var s := .5 + r.next()
				sh.append(s)
				st += s
			for j in got.size():
				var t: float = maxf(1.0, round(need * sh[j] / st))
				I.ln.append({"id": I.ln.size(), "a": int(got[j].id), "b": int(B.id), "p": p, "tpm": t, "sh": sh[j] / st, "ot": .8 + r.next() * .2, "ctr": -1, "off": -1})


# ====================================================================== what is now
static func plant(sim: Variant, id: int) -> Dictionary:
	return of(sim).pl[id]


static func corp(sim: Variant, id: int) -> Dictionary:
	return of(sim).corp[id]


static func pl_name(sim: Variant, P: Dictionary) -> String:
	return "%s · %s" % [KIND[P.k].n, sim.PL[P.pid].name]


## the tons a month a link carries now: its plant's need as it works, no more than the supplier makes
static func tpm(sim: Variant, L: Dictionary) -> float:
	var I := of(sim)
	var A: Dictionary = I.pl[L.a]
	var B: Dictionary = I.pl[L.b]
	return float(L.tpm) * minf(float(B.e), float(A.e) + .1)


static func plants_at(sim: Variant, pid: int) -> Array:
	return of(sim).pl.filter(func(P): return int(P.pid) == pid)


static func links_of(sim: Variant, P: Dictionary) -> Array:
	return of(sim).ln.filter(func(L): return int(L.a) == int(P.id) or int(L.b) == int(P.id))


# ====================================================================== the exchange: offers
static func off_max(sim: Variant) -> int:
	return 24 + sim.CO.hubs.size() * 3


## the terms of a link as a contract (null: no way to it)
## pmax: the shipment no bigger than this (a «попутний» offer: the room left in the vehicle); every_fix: the
## shipments on this schedule (the anchor's, so both are loaded together)
## the difficulty: how well the shippers pay, how hard they fine a missed delivery or a broken contract
const DIFF_RATE := [1.12, 1.0, .9]
const DIFF_PEN := [.6, 1.0, 1.4]


static func terms(sim: Variant, L: Dictionary, pmax := 0.0, every_fix := 0) -> Variant:
	var I := of(sim)
	var A: Dictionary = I.pl[L.a]
	var B: Dictionary = I.pl[L.b]
	var Pa: Dictionary = sim.PL[A.pid]
	var Pb: Dictionary = sim.PL[B.pid]
	var t: float = maxf(1.0, round(tpm(sim, L)))
	var probe: Variant = sim.net_ref(Pa, Pb, minf(t, 20.0))
	if probe == null:
		return null
	var main: String = probe.m
	if main == "air" and t > 30:   # no bulk freight by air: cement or ore at hundreds of tonnes a month goes by sea or rail, or not at all
		return null
	var piece: float = PIECE.get(main, 20.0)
	if main == "road":   # no more than the company's largest truck takes, by weight and by volume (a light truck's 5 t at the start)
		var cv: float = float(sim.cargo_i[cg_of(L.p)].get("v", 0))
		if cv <= 0:
			cv = 3.0
		var big := minf(float(D.VT.ltruck.cap), float(D.VT.ltruck.vol) / cv)
		for v in sim.CO.veh:
			if String(D.VT[v.t].mode) == "road":
				big = maxf(big, minf(float(D.VT[v.t].cap), float(D.VT[v.t].get("vol", 1e9)) / cv))
		piece = minf(piece, floorf(big * 10.0) / 10.0)
	if pmax > 0:
		piece = minf(piece, floorf(pmax * 10.0) / 10.0)
	var every := clampi(int(floor(piece * 30.0 / t)), 1, 15)   # a shipment fills the vehicle, no more
	if every_fix > 0:
		every = every_fix
	var batch: float = t * every / 30.0
	var n := maxi(1, int(ceil(batch / piece)))
	var one: float = batch / n
	var ref: Variant = sim.net_ref(Pa, Pb, one)
	if ref == null:
		return null
	var cg: Dictionary = sim.cargo_i[cg_of(L.p)]
	var r := Mulberry.new((int(sim.seed_value) * 13 + int(L.id) * 977 + int(sim.day)) & 0xFFFFFFFF)
	var months: int = MONTHS[int(r.next() * MONTHS.size())]
	var pk: float = (sim.price_k(Pa.cid) + sim.price_k(Pb.cid)) / 2
	var rate: float = ref.c / one * 1.8 * DIFF_RATE[clampi(int(sim.diff), 0, 2)] * float(cg.k) * pk * (.95 + r.next() * .25) * float(TERM_K[months]) * (1.1 if Pa.land != Pb.land else 1.0)
	var ln := 0.0
	var via := []   # the countries the road or rail way crosses between the two (a transit one may be closed)
	var vl := []
	for x in ref.legs:
		ln += x.len
		if x.m == "road" or x.m == "rail":
			var rr: Variant = sim.co_route(x.m, x.a, x.b)
			if rr == null:
				continue
			var cs: Array = sim.path_cids(rr.p).filter(func(c): return c != int(Pa.cid) and c != int(Pb.cid))
			if not cs.is_empty():
				vl.append([x.m, int(x.a), int(x.b)])
				for c in cs:
					if not c in via:
						via.append(c)
	return {"via": via, "vl": vl, "ln": int(L.id), "a": int(L.a), "b": int(L.b), "from": int(A.pid), "to": int(B.pid), "p": L.p, "cg": cg.id, "tpm": t, "months": months,
		"rate": snappedf(rate, .01), "every": every, "n": n, "dl": snappedf(maxf(6.0, ref.t * 3.0 + 5.0), .1), "mode": ref.m, "ref": ref.legs.map(func(x): return x.m),
		"len": ln, "own": A.corp == B.corp, "corp": int(A.corp), "cap": piece}


## the exchange each day: old offers go, new ones come (from the links nobody carries for the player), more of
## them near the player's hubs; the first days near the headquarters and small enough for the first trucks
static func _fill(sim: Variant) -> void:
	sim.nt_memo = {}   # the nearest terminals, worked out once a fill: the towns and the conflicts stand still in it
	_fill_run(sim)
	sim.nt_memo = null


static func _fill_run(sim: Variant) -> void:
	var I := of(sim)
	var CO: Dictionary = sim.CO
	for O in I.off.duplicate():
		if float(O.exp) <= sim.day:
			I.off.erase(O)
			if int(I.ln[O.ln].off) == int(O.id):
				I.ln[O.ln].off = -1
			if O.get("tender") and float(O.get("bid", -1)) > 0:
				_tender_close(sim, O)
	var early := clampf(1.0 - (sim.day - float(I.d0)) / EARLY, 0, 1)
	var H: Dictionary = sim.PL[CO.hq]
	var hubs: Array = CO.hubs.map(func(h): return sim.PL[h.pid])
	if hubs.is_empty():
		hubs = [H]
	# the exchange keeps about OPEN_SHARE of its offers ones the company may take now; the rest show what the
	# next licences and permits open
	var nmax: int = off_max(sim)
	var shut := 0
	for O in I.off:
		if why(sim, O) != "":
			shut += 1
	# every lane's weight once a fill (nothing in it changes between the tries but which lanes are taken and
	# whether the closed share is full): the tries below only pick from it — the same lanes, weights and draws
	# as weighing every lane again on every try, which cost a stall at the start of a game
	var base := []   # [lane, weight, closed]
	for L in I.ln:
		if int(L.ctr) >= 0:
			continue
		var Pa: Dictionary = sim.PL[I.pl[L.a].pid]
		var Pb: Dictionary = sim.PL[I.pl[L.b].pid]
		if sim.in_conf(Pa.cid) or sim.in_conf(Pb.cid):
			continue
		var d := 1e9
		for q in hubs:
			for P in [Pa, Pb]:
				if P.land == q.land:
					d = minf(d, JS.hypot(P.x - q.x, P.z - q.z))
		var t: float = tpm(sim, L)
		var w: float = .25 + 3.0 * exp(-d * d / 8.0)
		var closed := not (cty_ok(sim, Pa.cid) and cty_ok(sim, Pb.cid))   # a closed country: only while the closed share is short
		if closed:
			w *= .5
		if early > 0:   # the first offers: small and round the headquarters (not all of them from its nearest plant)
			var dh: float = JS.hypot(Pa.x - H.x, Pa.z - H.z) + JS.hypot(Pb.x - H.x, Pb.z - H.z) if Pa.land == H.land and Pb.land == H.land else 1e9
			w *= 1.0 + early * 12.0 * exp(-dh * dh / 10.0) * (1.0 if t <= 40 else .03)
		base.append([L, w, closed, int(Pa.id), int(Pb.id)])
	# how many offers each town sends and gets now: a town already on the exchange is picked the less likely,
	# so the offers come from many towns, not the same plant's flows over and over
	var cnt := {"a": {}, "b": {}}
	for O in I.off:
		_cnt_add(cnt, O)
	_pairs(sim, I, base, nmax, cnt)
	var tries := 0
	var skips := 0
	while I.off.size() < nmax and tries < 6 and skips < 40:
		tries += 1
		var shut_full: bool = shut + 1 > int(round(nmax * (1.0 - OPEN_SHARE)))   # the locked ones: at most their share
		var tw := 0.0
		var ws := []
		var cand := []
		for e in base:
			if int(e[0].off) >= 0 or (e[2] and shut_full):
				continue
			var we: float = e[1] / ((1.0 + 1.5 * float(cnt.a.get(e[3], 0))) * (1.0 + .7 * float(cnt.b.get(e[4], 0))))
			cand.append(e[0])
			ws.append(we)
			tw += we
		if cand.is_empty():
			return
		var x: float = sim.RX.next() * tw
		var L: Dictionary = cand[0]
		for j in cand.size():
			x -= ws[j]
			if x <= 0:
				L = cand[j]
				break
		var T: Variant = terms(sim, L)
		if T == null:
			L.off = -2   # no way: not offered again today
			continue
		T.id = int(I.uid)
		I.uid = int(I.uid) + 1
		T.exp = sim.day + OFF_DAYS[0] + int(sim.RX.next() * (OFF_DAYS[1] - OFF_DAYS[0]))
		var rk: float = sim.RX.next()
		if rk >= ONCE_K and rk < ONCE_K + TENDER_K and not (shut_full and int(CO.tier) < TENDER_TIER):   # a tender: a long contract, bids until exp, the lowest rate wins
			_as_tender(sim, T)
		elif rk < ONCE_K:   # a one-off shipment: one consignment now, paid a little better, off the exchange sooner
			_as_once(sim, T, 1.0)
		var closed: bool = why(sim, T) != ""
		if closed and shut_full:   # too many the company may not take: another lane
			L.off = -2
			tries -= 1
			skips += 1
			continue
		if closed:
			shut += 1
		L.off = int(T.id)
		I.off.append(T)
		_cnt_add(cnt, T)
	# few lanes the company may serve now (at home, at the start): one-off shipments on them, of other sizes,
	# keep OPEN_SHARE of the exchange open (up to SPOT_LN on a lane besides its contract)
	var nopen: int = I.off.size() - shut
	var spots := 0
	var open_ln := []   # the lanes the company may serve now (the same for every spot below)
	if I.off.size() < nmax and nopen < int(round(nmax * OPEN_SHARE)):
		for L in I.ln:
			var Pa: Dictionary = sim.PL[I.pl[L.a].pid]
			var Pb: Dictionary = sim.PL[I.pl[L.b].pid]
			if cty_ok(sim, Pa.cid) and cty_ok(sim, Pb.cid) and not sim.in_conf(Pa.cid) and not sim.in_conf(Pb.cid):
				open_ln.append(L)
	while I.off.size() < nmax and nopen < int(round(nmax * OPEN_SHARE)) and spots < 12:
		spots += 1
		var nsp := {}   # the spot offers on each lane
		for O in I.off:
			if O.get("spot"):
				nsp[int(O.ln)] = int(nsp.get(int(O.ln), 0)) + 1
		var cand := []
		var ws := []
		var tw := 0.0
		for L in open_ln:
			if int(nsp.get(int(L.id), 0)) < SPOT_LN:
				var we: float = 1.0 / ((1.0 + 1.5 * float(cnt.a.get(int(I.pl[L.a].pid), 0))) * (1.0 + .7 * float(cnt.b.get(int(I.pl[L.b].pid), 0))))
				cand.append(L)
				ws.append(we)
				tw += we
		if cand.is_empty():
			break
		var x: float = sim.RX.next() * tw
		var L0: Dictionary = cand[0]
		for j in cand.size():
			x -= ws[j]
			if x <= 0:
				L0 = cand[j]
				break
		var T: Variant = terms(sim, L0)
		if T == null:
			continue
		T.id = int(I.uid)
		I.uid = int(I.uid) + 1
		# a free lane, with the licence for tenders: now and then a tender there instead
		var tnd: bool = int(CO.tier) >= TENDER_TIER and int(L0.ctr) < 0 and int(L0.off) < 0 and sim.RX.next() < TENDER_K * 2
		if tnd:
			_as_tender(sim, T)
		else:
			_as_once(sim, T, .5 + sim.RX.next() * 1.5)
			T.spot = 1
		if why(sim, T) != "":
			continue
		if tnd:
			L0.off = int(T.id)
		I.off.append(T)
		_cnt_add(cnt, T)
		nopen += 1
	for L in I.ln:
		if int(L.off) == -2:
			L.off = -1


const SPOT_LN := 2


static func _cnt_add(cnt: Dictionary, O: Dictionary) -> void:
	cnt.a[int(O.from)] = int(cnt.a.get(int(O.from), 0)) + 1
	cnt.b[int(O.to)] = int(cnt.b.get(int(O.to), 0)) + 1


# ---------------------------------------------------------------------- «попутні» offers
## the detour a «попутний» load may cost, of the anchor's own way (straight lines): a truck picks it up in a town
## near the anchor's sender and drops it near its consignee; a train, a ship or a plane — near their terminals
const PAIR_DET := {"road": .3, "rail": .45, "sea": .5, "air": .45}
const PAIR_MIN := .15      # the room left in the vehicle worth an offer: of its capacity


## the largest vehicle the company has of each kind of transport (tons)
static func caps(sim: Variant) -> Dictionary:
	var c := {}
	for v in sim.CO.veh:
		var m: String = D.VT[v.t].mode
		c[m] = maxf(float(c.get(m, 0.0)), float(D.VT[v.t].cap))
	return c


## the share of the exchange kept for «попутні» offers: none with the first light trucks; with the licence
## «Вантажні перевезення» and a 20 t truck about 30%, a 40 t road train 35%; each licensed kind of transport the
## company has vehicles of (rail, sea, air) a little more — never all of it
static func pair_share(sim: Variant, c: Dictionary) -> float:
	var tier := int(sim.CO.tier)
	var s := 0.0
	if tier >= TENDER_TIER and float(c.get("road", 0.0)) >= 15.0:
		s += clampf(.1 + .1 * log(float(c.road) / 5.0) / log(2.0), 0.0, .35)
	for m in LIC_M:
		if tier >= int(LIC_M[m]) and float(c.get(m, 0.0)) > 0:
			s += .08
	return minf(s, .45)


## a shipment of a contract or an offer (tons)
static func _one(O: Dictionary) -> float:
	if O.get("once"):
		return float(O.tons)
	return float(O.tpm) * float(O.every) / 30.0 / maxf(1.0, float(O.n))


## «Попутні» offers: worked out, not drawn at random. Anchors are the player's contracts and the offers it may
## take now; for an anchor whose shipment leaves room in the company's largest vehicle of its transport, a lane
## from a town near its sender to a town near its consignee (the detour within PAIR_DET of its way, the same
## direction), sized to the room left and on the anchor's schedule: one vehicle takes both in one run
static func _pairs(sim: Variant, I: Dictionary, base: Array, nmax: int, cnt: Dictionary) -> void:
	var c := caps(sim)
	var share := pair_share(sim, c)
	if share <= 0:
		return
	var want: int = int(round(nmax * share)) - I.off.filter(func(O): return O.has("pair")).size()
	if want <= 0:
		return
	var anchors := []
	var aw := []
	var tw := 0.0
	for C in I.ctr:   # the contracts weigh most: the player runs there anyway
		var room: float = float(c.get(String(C.mode), 0.0)) - _one(C)
		if room >= maxf(1.0, PAIR_MIN * float(c.get(String(C.mode), 0.0))):
			anchors.append(C)
			aw.append(3.0)
			tw += 3.0
	for O in I.off:
		if O.get("tender") or O.has("pair") or why(sim, O) != "":
			continue
		var room: float = float(c.get(String(O.mode), 0.0)) - _one(O)
		if room >= maxf(1.0, PAIR_MIN * float(c.get(String(O.mode), 0.0))):
			anchors.append(O)
			aw.append(1.0)
			tw += 1.0
	# the plain open offers by id: in a small country nearly every lane is on the exchange already, so a load on
	# the anchor's way may also be one of those, offered again sized to the room left (not only a free lane)
	var plain := {}
	for O in I.off:
		if not (O.get("tender") or O.has("pair") or O.has("bid")) and int(O.get("ln", -1)) >= 0:
			plain[int(O.id)] = O
	var tries := 0
	while want > 0 and anchors.size() and tries < 12:
		tries += 1
		var x: float = sim.RX.next() * tw
		var k := 0
		for j in anchors.size():
			x -= aw[j]
			if x <= 0:
				k = j
				break
		var Anc: Dictionary = anchors[k]
		var m := String(Anc.mode)
		var room: float = float(c.get(m, 0.0)) - _one(Anc)
		var A: Dictionary = sim.PL[int(Anc.from)]
		var B: Dictionary = sim.PL[int(Anc.to)]
		var ab := JS.hypot(B.x - A.x, B.z - A.z)
		if ab < .3:
			continue
		var kd: float = float(PAIR_DET.get(m, .3))
		var cand := []
		var ws := []
		var cw := 0.0
		for e in base:
			var L: Dictionary = e[0]
			if e[2] or int(L.id) == int(Anc.ln) or int(L.off) == -2 or (int(L.off) >= 0 and not plain.has(int(L.off))):
				continue
			var a: Dictionary = sim.PL[e[3]]
			var b: Dictionary = sim.PL[e[4]]
			if m == "road" and (a.land != A.land or b.land != B.land):
				continue
			if not _perm_ok(sim, L, m):   # a permit for the cargo the company has not: not a load it may add
				continue
			var dab := JS.hypot(b.x - a.x, b.z - a.z)
			if (b.x - a.x) * (B.x - A.x) + (b.z - a.z) * (B.z - A.z) <= .5 * dab * ab:   # the same way: under 60° to it
				continue
			# the pickup before the anchor's sender or on the way out of it; the drop on the way in or just past
			var pick := minf(JS.hypot(A.x - a.x, A.z - a.z), JS.hypot(a.x - A.x, a.z - A.z) + JS.hypot(B.x - a.x, B.z - a.z) - ab)
			var drop := minf(JS.hypot(B.x - b.x, B.z - b.z), JS.hypot(b.x - A.x, b.z - A.z) + JS.hypot(B.x - b.x, B.z - b.z) - ab)
			var det := pick + drop
			if det > kd * ab:
				continue
			var fit: float = 1.0 - det / (kd * ab)
			var we: float = (.15 + fit) * (.5 if e[3] == int(A.id) and e[4] == int(B.id) else 1.0) / (1.0 + float(cnt.a.get(e[3], 0)))
			if int(L.off) >= 0:   # one on the exchange already: a free lane first
				we *= .6
			cand.append(e)
			ws.append(we)
			cw += we
		if cand.is_empty():   # nothing on this one's way: not tried again in this fill
			tw -= aw[k]
			anchors.remove_at(k)
			aw.remove_at(k)
			continue
		var y: float = sim.RX.next() * cw
		var E: Array = cand[0]
		for j in cand.size():
			y -= ws[j]
			if y <= 0:
				E = cand[j]
				break
		var T: Variant = terms(sim, E[0], room, 0 if Anc.get("once") else int(Anc.every))
		if T == null or String(T.mode) != m:
			E[0].off = -2
			continue
		if Anc.get("once"):   # with a one-off shipment: one-off too, what the room takes
			_as_once(sim, T, 1.0)
		if why(sim, T) != "" or _one(T) > room + .05:
			E[0].off = -2
			continue
		if int(E[0].off) >= 0:   # offered again: the plain one goes, the pair takes its place
			var O0: Dictionary = plain[int(E[0].off)]
			plain.erase(int(O0.id))
			I.off.erase(O0)
			var j0 := anchors.find(O0)
			if j0 >= 0:
				tw -= aw[j0]
				anchors.remove_at(j0)
				aw.remove_at(j0)
		T.id = int(I.uid)
		I.uid = int(I.uid) + 1
		T.exp = minf(float(Anc.exp), sim.day + OFF_DAYS[1]) if Anc.has("exp") and not Anc.has("st") else sim.day + OFF_DAYS[0] + int(sim.RX.next() * (OFF_DAYS[1] - OFF_DAYS[0]))
		var a2: Dictionary = sim.PL[E[3]]
		var b2: Dictionary = sim.PL[E[4]]
		var det2 := minf(JS.hypot(A.x - a2.x, A.z - a2.z), JS.hypot(a2.x - A.x, a2.z - A.z) + JS.hypot(B.x - a2.x, B.z - a2.z) - ab) \
			+ minf(JS.hypot(B.x - b2.x, B.z - b2.z), JS.hypot(b2.x - A.x, b2.z - A.z) + JS.hypot(B.x - b2.x, B.z - b2.z) - ab)
		T.pair = {"ln": int(Anc.ln), "from": int(Anc.from), "to": int(Anc.to), "ctr": Anc.has("st"), "cap": float(c.get(m, 0.0)), "one": _one(Anc), "det": snappedf(det2 / ab, .01)}
		E[0].off = int(T.id)
		I.off.append(T)
		_cnt_add(cnt, T)
		want -= 1


static func _perm_ok(sim: Variant, L: Dictionary, m: String) -> bool:
	for id in sim.perm_need(sim.cargo_i[cg_of(L.p)], m):
		if not sim.perm_ok(id):
			return false
	return true


## an offer as a tender: a long contract, bids until exp, the lowest rate wins
static func _as_tender(sim: Variant, T: Dictionary) -> void:
	T.tender = 1
	T.months = [12, 24, 36][int(sim.RX.next() * 3)]
	T.ceil = snappedf(float(T.rate) * 1.12, .01)
	T.rate = T.ceil
	T.bids = 2 + int(sim.RX.next() * 4)
	T.exp = sim.day + 6 + int(sim.RX.next() * 7)
	T.bid = -1.0


## an offer as a one-off shipment: one consignment (k times one delivery of the flow), paid a little better
static func _as_once(sim: Variant, T: Dictionary, k: float) -> void:
	T.once = 1
	var t: float = float(T.tpm) * float(T.every) / 30.0 / maxf(1.0, float(T.n)) * k
	var cap: float = float(T.get("cap", 1e9))   # one vehicle takes it: a light truck's 5 t at the start
	if t > cap:
		t = cap * (.7 + sim.RX.next() * .3)
	T.tons = maxf(.1, snappedf(t, .1))
	T.pay = round(float(T.tons) * float(T.rate) * 1.25)
	T.exp = sim.day + 3 + int(sim.RX.next() * 6)


## the licence a contract's kind of transport needs (D.LIC): the roads of the home country with the first one
const LIC_M := {"rail": 4, "sea": 5, "air": 6}
const LIC_INTL := 3


## the company may work in the country: at home always; abroad with the international licence and the
## country's permit (CO.wp, «Дозвіл на роботу» in the country's card)
static func cty_ok(sim: Variant, cid: int) -> bool:
	var CO: Dictionary = sim.CO
	if CO.hq == null or cid == int(sim.PL[CO.hq].cid):
		return true
	return int(CO.tier) >= LIC_INTL and sim.wp_ok(cid)


## why the company may not take the contract now ("" — it may): a licence for the kind of transport, abroad
## the international one and the countries' permits, the permit for the dangerous or special cargo
static func why(sim: Variant, O: Dictionary) -> String:
	var CO: Dictionary = sim.CO
	if O.get("tender") and int(CO.tier) < TENDER_TIER:
		return "Тендери — з ліцензії «%s»" % D.LIC[TENDER_TIER].n
	for pid in [int(O.from), int(O.to)]:
		var cid: int = sim.PL[pid].cid
		if cty_ok(sim, cid):
			continue
		if int(CO.tier) < LIC_INTL:
			return "Потрібна ліцензія «%s»" % D.LIC[LIC_INTL].n
		if sim.wp_wait(cid):
			return "Дозвіл у країні %s ще оформлюється" % sim.states[cid].name
		return "Потрібен дозвіл на роботу в країні %s" % sim.states[cid].name
	for cid in O.get("via", []):   # a closed country on the way: only if there is no way round it
		if not cty_ok(sim, int(cid)):
			var shut := _via_shut(sim, O)
			if shut != "":
				return "Шлях іде через %s: потрібна ліцензія «%s»" % [shut, D.LIC[LIC_INTL].n] if int(CO.tier) < LIC_INTL else "Шлях іде через %s: потрібен дозвіл на роботу там" % shut
			break
	for m in O.ref:
		var t: int = LIC_M.get(m, 1)
		if int(CO.tier) < t:
			return "Потрібна ліцензія «%s»" % D.LIC[t].n
	var cg: Dictionary = sim.cargo_i[O.cg]
	for m in O.ref:
		for id in sim.perm_need(cg, m):
			if not sim.perm_ok(id):
				return "Потрібна ліцензія «%s»" % String(sim.perm_i[id].n).split(":")[0]
	return ""


## the closed country the offer's way still has to cross (the roads round the closed ones tried, as a run's
## route does), "" — a way round it; kept on the offer until the licence or the permits change
static func _via_shut(sim: Variant, O: Dictionary) -> String:
	var CO: Dictionary = sim.CO
	var key := "%d|%s" % [int(CO.tier), str(CO.get("wp", {}).keys().filter(func(k): return CO.wp[k].get("st", "") == "ok").size())]
	var vs: Array = O.get("vs", [])
	if vs.size() == 2 and vs[0] == key:
		return vs[1]
	var shut := ""
	for x in O.get("vl", []):
		var r: Variant = sim.net_leg_route(String(x[0]), int(x[1]), int(x[2]), [])
		shut = sim.ind_path_why(r.p, int(x[1]), int(x[2])) if r != null else sim.states[int(O.get("via")[0])].name
		if shut != "":
			break
	O.vs = [key, shut]
	return shut


## the exchange's groups: «Локальні» (in one country by road), «Міжнародні» (across a border), «Мультимодальні»
## (a train, a ship or a plane on the way), «Небезпечні» (a permit for the cargo)
static func kinds(sim: Variant, O: Dictionary) -> Dictionary:
	var A: Dictionary = sim.PL[int(O.from)]
	var B: Dictionary = sim.PL[int(O.to)]
	var multi: bool = O.ref.any(func(m): return m != "road")
	var cg: Dictionary = sim.cargo_i[O.cg]
	return {"once": bool(O.get("once", false)), "tender": bool(O.get("tender", false)), "local": A.cid == B.cid and not multi, "intl": A.cid != B.cid, "multi": multi, "dang": bool(cg.get("dg", false)) or bool(cg.get("cls", false))}


static func offer(sim: Variant, oid: int) -> Dictionary:
	for O in of(sim).off:
		if int(O.id) == oid:
			return O
	return {}


## «Укласти контракт»
static func take(sim: Variant, oid: int) -> Dictionary:
	var I := of(sim)
	var O := offer(sim, oid)
	if O.is_empty():
		return {}
	var y := why(sim, O)
	if y != "":
		return SimActions._toast("warn", "Контракт поки недоступний", y)
	if O.get("tender"):
		return SimActions._toast("warn", "Це тендер", "Подайте заявку зі своєю ставкою — контракт отримає найнижча")
	I.off.erase(O)
	if O.get("once"):   # «Взяти вантаж»: the consignment waits at the sender for a run
		if int(I.ln[O.ln].off) == int(O.id):
			I.ln[O.ln].off = -1
		var A0: Dictionary = I.pl[O.a]
		var k := {"id": sim.CO.uid, "from": int(O.from), "to": int(O.to), "cg": O.cg, "tons": float(O.tons), "pay": float(O.pay), "dlDays": float(O.dl), "mode": O.mode,
			"risk": .3, "minR": 0, "len": float(O.len), "net": 1, "once": 1, "p": O.p, "exp": sim.day, "fs": corp(sim, int(A0.corp)).n, "ft": pl_name(sim, I.pl[O.b])}
		sim.CO.uid += 1
		sim._take(k)
		return SimActions._toast("good", "Вантаж узято", "%s, %s т: %s → %s · %s. Відправте його своїм рейсом до дедлайну (%s)" % [pname(O.p), Ui.loc(O.tons), sim.PL[O.from].name, sim.PL[O.to].name,
			SimActions.usd_s(O.pay), Ui.days(float(O.dl))])
	return _ctr_new(sim, O)


## a contract from an offer (taken, or a tender won): it waits for the player's route
static func _ctr_new(sim: Variant, O: Dictionary) -> Dictionary:
	var I := of(sim)
	var C: Dictionary = O.duplicate(true)
	C.id = int(I.uid)
	I.uid = int(I.uid) + 1
	C.d0 = sim.day
	C.st = "plan"   # in work only once the player's runs join its towns (routed)
	C.plan_by = sim.day + PLAN_DAYS
	C.until = sim.day + PLAN_DAYS + int(C.months) * 30
	C.next = 1e9
	C.miss = 0
	C.m = {"sent": 0.0, "ok": 0.0, "bad": 0.0, "rev": 0.0}   # this month
	C.tot = {"sent": 0.0, "ok": 0.0, "bad": 0.0, "rev": 0.0, "pen": 0.0}
	C.hist = []
	I.ctr.append(C)
	I.ln[C.ln].ctr = int(C.id)
	I.ln[C.ln].off = -1
	var A: Dictionary = I.pl[C.a]
	var B: Dictionary = I.pl[C.b]
	sim.co_news("good", "handshake", "%s уклала контракт: %s, %s → %s, %s т/міс на %d міс." % [sim.CO.name, pname(C.p).to_lower(), sim.PL[A.pid].name, sim.PL[B.pid].name, Ui.grp(C.tpm), C.months])
	routed(sim)
	if C.st == "plan":
		return SimActions._toast("good", "Контракт укладено", "%s: %s т/міс, %s → %s. Оберіть машину й прокладіть маршрут за %d дн. — тоді почнуться поставки" % [pname(C.p), Ui.grp(C.tpm), sim.PL[A.pid].name, sim.PL[B.pid].name, PLAN_DAYS])
	return SimActions._toast("good", "Контракт укладено", "%s: %s т/міс, %s → %s · %s/т · перша поставка завтра" % [pname(C.p), Ui.grp(C.tpm), sim.PL[A.pid].name, sim.PL[B.pid].name, SimActions.usd_s(C.rate)])


## «Автоматичне відправлення»: the contract's own vehicles go by themselves the moment its shipment waits, and
## take nothing else while the contract lasts
static func set_auto(sim: Variant, cid: int, on: bool) -> Dictionary:
	var C := ctr(sim, cid)
	if C.is_empty():
		return {}
	var vs := ctr_vehs(sim, C)
	if on and vs.is_empty():
		return SimActions._toast("warn", "Автоматичне відправлення", "Спершу прокладіть маршрут контракту й оберіть для нього свою машину")
	C.auto = on
	if not on:
		return SimActions._toast("", "Автоматичне відправлення вимкнено", "%s → %s: машини контракту знову вільні для інших рейсів" % [sim.PL[C.from].name, sim.PL[C.to].name])
	return SimActions._toast("good", "Автоматичне відправлення", "%s → %s: %s їде, щойно надходить партія, і не береться за інші рейси, поки діє контракт" % [sim.PL[C.from].name, sim.PL[C.to].name,
		", ".join(vs.map(func(v): return "%s #%d" % [D.VT[v.t].n, v.id]))])


## the own vehicles of the contract's runs
static func ctr_vehs(sim: Variant, C: Dictionary) -> Array:
	var out := []
	for R in NetRoutes.of_ctr(sim, int(C.id)):
		var v: Variant = sim._veh(int(R.get("vid", -1)))
		if v != null and not out.has(v):
			out.append(v)
	return out


## the vehicles kept for a contract on «Автоматичне відправлення»: vehicle id → contract id
static func locked(sim: Variant) -> Dictionary:
	var out := {}
	if not on(sim):
		return out
	for C in of(sim).ctr:
		if C.get("auto", false):
			for v in ctr_vehs(sim, C):
				out[int(v.id)] = int(C.id)
	return out


## four times a day: a contract's vehicle on «Автоматичне відправлення» goes its run as soon as the contract's
## cargo waits on it; away from the run's start it comes back there first
static func auto_run(sim: Variant) -> void:
	for C in of(sim).ctr:
		if not C.get("auto", false) or not live(C):
			continue
		for R in NetRoutes.of_ctr(sim, int(C.id)):
			var v: Variant = sim._veh(int(R.get("vid", -1)))
			if v == null or v.st != "idle" or v.get("resv") or String(D.VT[v.t].mode) != String(R.m):
				continue
			var home: int = R.stops[0]
			if int(v.loc) != home:
				var r: Variant = sim.co_route(String(R.m), v.loc, home)
				if r != null:
					sim._ret_trip(v, home, r)
				continue
			var sp := NetRoutes.spec(sim, R, 0, int(v.id), [], int(C.id))
			if sp.picks.is_empty():
				continue
			if sim.net_calc(sp).ok:
				sim.net_go(sp, true)


## «Подати заявку»: the player's rate for a tender (one of BID_K of its ceiling); it can be changed until the
## bids close
static func bid(sim: Variant, oid: int, k: float) -> Dictionary:
	var O := offer(sim, oid)
	if O.is_empty() or not O.get("tender"):
		return {}
	var y := why(sim, O)
	if y != "":
		return SimActions._toast("warn", "Заявку не подано", y)
	var again: bool = float(O.get("bid", -1)) > 0
	O.bid = snappedf(float(O.ceil) * k, .01)
	return SimActions._toast("good", "Заявку змінено" if again else "Заявку подано", "%s → %s: %s/т · результат через %s" % [sim.PL[O.from].name, sim.PL[O.to].name,
		SimActions.usd_s(O.bid), Ui.days(maxf(0, float(O.exp) - sim.day))])


## the bids close: the others' rates (a little under the ceiling, some lower) against the player's; a better
## rating counts for a few percent. Won — a contract at the player's rate
static func _tender_close(sim: Variant, O: Dictionary) -> void:
	var best := 1e9
	for i in int(O.bids):
		best = minf(best, float(O.ceil) * (.8 + sim.RX.next() * .2))
	var eff: float = float(O.bid) * (1.0 - (float(sim.CO.rating) - 3.0) * .04)
	var nm := "%s → %s (%s)" % [sim.PL[O.from].name, sim.PL[O.to].name, pname(O.p).to_lower()]
	if eff <= best and why(sim, O) == "":
		var T: Dictionary = O.duplicate(true)
		T.rate = float(O.bid)
		T.erase("tender")
		_ctr_new(sim, T)
		sim.toasts.append({"tone": "good", "t": "Тендер виграно", "d": "%s: %s/т на %d міс. Прокладіть маршрут за %d дн." % [nm, SimActions.usd_s(O.bid), int(O.months), PLAN_DAYS]})
	else:
		sim.co_news("warn", "handshake", "Тендер %s: переміг інший перевізник зі ставкою %s/т" % [nm, SimActions.usd_s(best)])
		sim.toasts.append({"tone": "warn", "t": "Тендер програно", "d": "%s: переможна ставка %s/т, ваша %s/т" % [nm, SimActions.usd_s(best), SimActions.usd_s(O.bid)]})


## is the contract in work (its route laid)?
static func live(C: Dictionary) -> bool:
	return String(C.get("st", "live")) != "plan"


## the routes changed: the contracts whose towns the player's runs join now start (the first shipment tomorrow,
## the term from today)
static func routed(sim: Variant) -> void:
	for C in of(sim).ctr:
		if live(C) or NetRoutes.chain(sim, int(C.from), int(C.to)).is_empty():
			continue
		C.st = "live"
		C.d0 = sim.day
		C.until = sim.day + int(C.months) * 30
		C.next = sim.day + 1
		var Anc := pair_ctr(sim, C)
		if not Anc.is_empty() and live(Anc) and int(Anc.every) == int(C.every):   # «попутний»: shipped the day its anchor's is, one vehicle takes both
			var nx: float = float(Anc.next)
			while nx < sim.day + 1:
				nx += float(Anc.every)
			C.next = nx
		sim.co_news("good", "road", "%s: маршрут прокладено, контракт %s → %s у роботі" % [sim.CO.name, sim.PL[C.from].name, sim.PL[C.to].name])
		sim.toasts.append({"tone": "good", "t": "Контракт у роботі", "d": "%s → %s: перша поставка завтра" % [sim.PL[C.from].name, sim.PL[C.to].name]})


## the contract a «попутний» one goes with (its anchor's lane carried by the player), or {}
static func pair_ctr(sim: Variant, C: Dictionary) -> Dictionary:
	if not C.has("pair"):
		return {}
	var I := of(sim)
	var ln: int = int(C.pair.ln)
	if ln < 0 or ln >= I.ln.size() or int(I.ln[ln].ctr) < 0:
		return {}
	return ctr(sim, int(I.ln[ln].ctr))


static func ctr(sim: Variant, cid: int) -> Dictionary:
	for C in of(sim).ctr:
		if int(C.id) == cid:
			return C
	return {}


## «Розірвати»: the rest of the contract's value as a fine, rating −0.2
static func end(sim: Variant, cid: int) -> Dictionary:
	var C := ctr(sim, cid)
	if C.is_empty():
		return {}
	var left: float = maxf(0.0, (float(C.until) - sim.day) / 30.0)
	var fine: float = round(float(C.tpm) * float(C.rate) * minf(left, 3.0) * .15 * DIFF_PEN[clampi(int(sim.diff), 0, 2)])
	sim.CO.cash -= fine
	sim.CO.m.claims = float(sim.CO.m.get("claims", 0.0)) + fine
	sim.CO.rating = JS.clamp_js(sim.CO.rating - .2, 1, 5)
	_close(sim, C, "розірвано вами")
	return SimActions._toast("warn", "Контракт розірвано", "Неустойка %s · рейтинг −0.2" % SimActions.usd_s(fine))


static func end_fine(C: Dictionary, day: float) -> float:
	return round(float(C.tpm) * float(C.rate) * minf(maxf(0.0, (float(C.until) - day) / 30.0), 3.0) * .15)


static func _close(sim: Variant, C: Dictionary, why: String) -> void:
	var I := of(sim)
	I.ctr.erase(C)
	I.ln[C.ln].ctr = -1
	var good := why == "строк завершився"
	sim.co_news("good" if good else "warn", "handshake", "Контракт %s → %s (%s) завершено: %s" % [sim.PL[C.from].name, sim.PL[C.to].name, pname(C.p).to_lower(), why])
	sim.toasts.append({"tone": "good" if good else "warn", "t": "Контракт завершено", "d": "%s → %s: %s" % [sim.PL[C.from].name, sim.PL[C.to].name, why]})
	if good and float(C.tot.ok) >= float(C.tot.sent) * .9:   # served well: the concern offers it again, as much as it needs now
		var T: Variant = terms(sim, I.ln[C.ln])
		if T != null:
			T.id = int(I.uid)
			I.uid = int(I.uid) + 1
			T.exp = sim.day + 14
			T.again = 1
			I.ln[C.ln].off = int(T.id)
			I.off.push_front(T)
			sim.toasts.append({"tone": "good", "t": "Пропозиція продовжити", "d": "%s → %s: %s т/міс на %d міс. — на біржі" % [sim.PL[T.from].name, sim.PL[T.to].name, Ui.grp(T.tpm), T.months]})


# ====================================================================== the day and the month
static func day(sim: Variant) -> void:
	var I := of(sim)
	for C in I.ctr.duplicate():
		if not live(C):
			if sim.day >= float(C.plan_by):
				_close(sim, C, "маршрут не прокладено вчасно")
			continue
		if sim.day >= float(C.until):
			_close(sim, C, "строк завершився")
			continue
		while sim.day >= float(C.next):   # a shipment: what the supplier made of the contract's tons
			var A: Dictionary = I.pl[C.a]
			var batch: float = float(C.tpm) * float(C.every) / 30.0 * clampf(float(A.e) + .1, .3, 1.0)
			var n: int = maxi(1, int(C.n))
			var one: float = batch / n
			one = snappedf(one, .1) if one < 10 else round(one)
			for i in n:
				var k := {"id": sim.CO.uid, "from": int(C.from), "to": int(C.to), "cg": C.cg, "tons": maxf(.1, one), "pay": round(maxf(.1, one) * float(C.rate)),
					"dlDays": float(C.dl), "mode": C.mode, "risk": .3, "minR": 0, "len": float(C.len), "net": 1, "ictr": int(C.id), "p": C.p, "exp": sim.day,
					"fs": corp(sim, int(A.corp)).n, "ft": pl_name(sim, I.pl[C.b])}
				sim.CO.uid += 1
				sim._take(k)
				C.m.sent += float(k.tons)
				C.tot.sent += float(k.tons)
			C.next = float(C.next) + float(C.every)
	_fill(sim)


## a consignment of a contract done: on time or not (delivered late, lost, taken away)
static func note(sim: Variant, c: Dictionary, ok: bool, pay: float) -> void:
	var C := ctr(sim, int(c.k.ictr))
	if C.is_empty():
		return
	var t: float = float(c.k.tons)
	if ok:
		C.m.ok += t
		C.tot.ok += t
	else:
		C.m.bad += t
		C.tot.bad += t
	C.m.rev += pay
	C.tot.rev += pay


static func month(sim: Variant) -> void:
	var I := of(sim)
	# the contracts: the month settled
	var link_ok := {}
	for C in I.ctr.duplicate():
		if not live(C):
			continue
		var done: float = float(C.m.ok) + float(C.m.bad)
		var sh: float = float(C.m.ok) / done if done > 0 else 1.0
		link_ok[int(C.ln)] = sh
		var pen := 0.0
		if done > 0 and sh < OK_SHARE:
			pen = round(float(C.m.bad) * float(C.rate) * PEN * DIFF_PEN[clampi(int(sim.diff), 0, 2)])
			sim.CO.cash -= pen
			sim.CO.m.claims = float(sim.CO.m.get("claims", 0.0)) + pen
			C.tot.pen += pen
			C.miss = int(C.miss) + 1
			sim.co_news("bad", "handshake", "Контракт %s → %s: вчасно лише %d%%, штраф %s" % [sim.PL[C.from].name, sim.PL[C.to].name, roundi(sh * 100), SimActions.usd_s(pen)])
		C.hist.append({"sent": C.m.sent, "ok": C.m.ok, "bad": C.m.bad, "rev": C.m.rev, "pen": pen})
		if C.hist.size() > 12:
			C.hist.pop_front()
		C.m = {"sent": 0.0, "ok": 0.0, "bad": 0.0, "rev": 0.0}
		if int(C.miss) >= MISS_MAX:
			sim.CO.rating = JS.clamp_js(sim.CO.rating - .3, 1, 5)
			_close(sim, C, "три місяці зривів поставок")
	# the plants: as well as they were supplied
	var rin := {}
	var win := {}
	for L in I.ln:
		var ot: float = clampf(float(L.ot) + (sim.RX.next() - .5) * .08, .72, 1.0)
		L.ot = ot
		var got: float = float(link_ok.get(int(L.id), ot)) if int(L.ctr) >= 0 or link_ok.has(int(L.id)) else ot
		var w: float = float(L.tpm)
		rin[int(L.b)] = float(rin.get(int(L.b), 0.0)) + got * w
		win[int(L.b)] = float(win.get(int(L.b), 0.0)) + w
	for P in I.pl:
		var r: float = float(rin[P.id]) / float(win[P.id]) if win.has(P.id) else .9 + sim.RX.next() * .1
		var e0: float = float(P.e)
		P.e = snappedf(clampf(e0 * .4 + minf(1.0, r * 1.08) * .6, .25, 1.0), .001)
		if float(P.e) > .9:
			P.good = int(P.good) + 1
			if int(P.good) >= 3:   # supplied well for a season: it grows
				P.sz = snappedf(minf(2.5, float(P.sz) * 1.03), .01)
		else:
			P.good = 0
			if float(P.e) < .6:
				P.sz = snappedf(maxf(.4, float(P.sz) * .98), .01)
		if e0 >= .6 and float(P.e) < .6 and links_of(sim, P).any(func(L): return int(L.ctr) >= 0):
			if P.k == "shop":
				sim.co_news("warn", KIND[P.k].ic, "%s: полиці напівпорожні, продажі %d%% — бракує товарів" % [pl_name(sim, P), roundi(float(P.e) * 100)])
			else:
				sim.co_news("warn", KIND[P.k].ic, "%s скоротив виробництво до %d%%: бракує сировини" % [pl_name(sim, P), roundi(float(P.e) * 100)])
	# the links grow with their plants
	for L in I.ln:
		var B: Dictionary = I.pl[L.b]
		L.tpm = maxf(1.0, round(float(KIND[B.k].in[L.p]) * float(B.sz) * float(L.sh)))


## the test bot (tests, screenshots, balance probes): all vehicles to the headquarters' dispatcher, contracts
## within the headquarters' area while the fleet keeps up, a light truck when the cash allows
static func bot(sim: Variant) -> void:
	var I := of(sim)
	var CO: Dictionary = sim.CO
	for v in CO.veh:
		if NetAuto.hub_of(v) < 0:
			NetAuto.give(sim, v.id, CO.hq)
	var area := {CO.hq: true}
	for p in sim.net_area(CO.hq):
		area[p] = true
	var load := 0.0
	for C in I.ctr:
		load += C.tpm * (1.0 if C.from == CO.hq or C.to == CO.hq else 2.0)
	var capm := 0.0
	for v in CO.veh:
		capm += D.VT[v.t].cap * 5.0
	var L: Array = I.off.filter(func(O): return area.has(O.from) and area.has(O.to) and why(sim, O) == "")
	L.sort_custom(func(a, b): return a.rate * a.tpm > b.rate * b.tpm)
	for O in L:
		if O.get("once") or O.get("tender"):   # a one-off shipment, a tender: not for the bot
			continue
		var add: float = O.tpm * (1.0 if O.from == CO.hq or O.to == CO.hq else 2.0)
		if load + add <= capm:
			var a: int = O.from
			var b: int = O.to
			take(sim, O.id)
			load += add
			# the run for it, as a player lays it: from the headquarters to the sender, to the consignee, back
			var st: Array = [CO.hq] + ([a] if a != CO.hq else []) + [b] + ([CO.hq] if b != CO.hq else [])
			var act: Array = ["load"]
			for i in range(1, st.size()):
				act.append("unload" if i == st.size() - 1 else ("load" if int(st[i]) == a else "both"))
			NetRoutes.save(sim, {"id": -1, "m": "road", "stops": st, "act": act})
	if CO.cash > 45000 * 1.5:
		sim.act_buy("ltruck")
		sim.act_hire("driver", 1)
		NetAuto.give(sim, CO.veh.back().id, CO.hq)
