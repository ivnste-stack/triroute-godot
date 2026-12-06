class_name InfCtr
extends RefCounted
## «Інфраструктура»: the contracts — the jobs the world offers the corporation, and what it pays for them.
## The enterprises ask to be joined to a network or to have their workers brought; the governments put out
## tenders for their towns' power, water and the internet, for lines between their towns, for corridors across
## the borders; the mayors want their shops full. An offer stands a while on the board; the corporation takes
## it (no more than MAX at once) and has its days to do it; a done one pays its reward and raises the
## corporation's name in that state (the bigger the name, the more the next ones pay), a failed one costs a fine
## and the name. A line built to order stays the corporation's: the client pays about what it costs, the tariffs on it are the profit.

const MAX := 6            # contracts in work at once
const BOARD := 16         # offers on the board
const FINE := .15         # a failed one: this share of its reward
## the kinds: [the client's kind, the icon, the name of the kind]
const KIND := {
	"link": ["ent", "road", "Підключення"],
	"staff": ["ent", "users", "Працівники"],
	"restore": ["ent", "factory", "Відновлення"],
	"supply": ["city", "home", "Забезпечення міста"],
	"utility": ["state", "bolt", "Державний тендер"],
	"join": ["state", "road", "Мережа між містами"],
	"corridor": ["state", "globe", "Міжнародний коридор"]}
## what a settlement's flows are called in a tender
const UTIL := {"power": "електроенергією", "water_p": "питною водою", "internet": "інтернетом"}
const NET_UTIL := {"power": "power", "water_p": "water", "internet": "net"}
## the goods a mayor wants in the shops
const GOODS := ["food", "fuel", "medicine", "clothing", "household", "concrete", "lumber", "steel", "glass"]


static func of(I: Dictionary) -> Dictionary:
	if not I.has("ctr"):
		I.ctr = {"next": 1, "list": [], "done": 0, "fail": 0, "earned": 0.0, "fines": 0.0, "rep": {}}
	return I.ctr


static func rep(I: Dictionary, c: int) -> float:
	return float(of(I).rep.get(c, 0.0))


static func taken(I: Dictionary) -> Array:
	return of(I).list.filter(func(x): return x.st == "taken")


static func offers(I: Dictionary) -> Array:
	return of(I).list.filter(func(x): return x.st == "offer")


static func find(I: Dictionary, id: int) -> Dictionary:
	for x in of(I).list:
		if int(x.id) == id:
			return x
	return {}


## a contract on an enterprise or a settlement (its card shows it)
static func about(I: Dictionary, kind: String, id: int) -> Array:
	return of(I).list.filter(func(x): return x.st in ["offer", "taken"] and x.get(kind, -1) == id)


# ====================================================================== the day
static func day(sim: Variant) -> void:
	var I := InfWorld.of(sim)
	if I.is_empty() or not I.has("fin"):
		return
	var C := of(I)
	var d: int = int(I.day)
	# the offers that stood too long go; the board fills again (a few a week, a full board at the start)
	C.list = C.list.filter(func(x): return not (x.st == "offer" and d > int(x.exp)) and not (x.st in ["done", "fail"] and d > int(x.get("end", d)) + 60))
	var n: int = offers(I).size()
	if n < BOARD and (d % 5 == 1 or n < BOARD / 2):
		gen(sim, I, mini(BOARD - n, 4 if n >= BOARD / 2 else BOARD))
	for x in taken(I):
		var p := progress(sim, I, x)
		x.p = p[0]
		x.pt = p[1]
		if float(p[0]) >= 1.0:
			x.ok_d = int(x.get("ok_d", 0)) + 1
		else:
			x.ok_d = 0
		if int(x.ok_d) >= int(x.get("hold", 1)):
			_close(sim, I, x, true)
		elif d > int(x.due):
			_close(sim, I, x, false)


static func _close(sim: Variant, I: Dictionary, x: Dictionary, ok: bool) -> void:
	var C := of(I)
	x.st = "done" if ok else "fail"
	x.end = int(I.day)
	var cs: Array = x.get("cids", [int(x.cid)])
	if ok:
		sim.CO.cash = float(sim.CO.cash) + float(x.rew)
		C.earned = float(C.earned) + float(x.rew)
		C.done = int(C.done) + 1
		I.fin.ctr = float(I.fin.get("ctr", 0.0)) + float(x.rew)
		for c in cs:
			C.rep[c] = minf(10.0, float(C.rep.get(c, 0.0)) + 1.0)
		InfSim.news(sim, "good", "Контракт виконано: %s — %s" % [x.t, Ui.usd(float(x.rew))], int(x.cid))
	else:
		var f: float = float(x.rew) * FINE
		sim.CO.cash = float(sim.CO.cash) - f
		C.fines = float(C.fines) + f
		C.fail = int(C.fail) + 1
		for c in cs:
			C.rep[c] = maxf(-5.0, float(C.rep.get(c, 0.0)) - 1.5)
		InfSim.news(sim, "bad", "Контракт зірвано: %s — штраф %s" % [x.t, Ui.usd(f)], int(x.cid))


## the corporation takes an offer: its days run from now
static func act_take(sim: Variant, id: int) -> Dictionary:
	var I := InfWorld.of(sim)
	var x := find(I, id)
	if x.is_empty() or x.st != "offer":
		return {"tone": "warn", "t": "Контракт недоступний", "d": "Цю пропозицію вже зняли з дошки."}
	if taken(I).size() >= MAX:
		return {"tone": "warn", "t": "Забагато контрактів", "d": "Одночасно можна виконувати не більше %d контрактів." % MAX}
	x.st = "taken"
	x.t0 = int(I.day)
	x.due = int(I.day) + int(x.days)
	x.ok_d = 0
	var p := progress(sim, I, x)
	x.p = p[0]
	x.pt = p[1]
	return {"tone": "good", "t": "Контракт узято", "d": "%s: %d днів на виконання." % [x.t, int(x.days)]}


## the corporation gives a taken one up: the fine, the name
static func act_drop(sim: Variant, id: int) -> Dictionary:
	var I := InfWorld.of(sim)
	var x := find(I, id)
	if x.is_empty() or x.st != "taken":
		return {}
	_close(sim, I, x, false)
	return {"tone": "warn", "t": "Контракт скасовано", "d": "Сплачено штраф %s." % Ui.usd(float(x.rew) * FINE)}


# ====================================================================== how far a contract is: [0 … 1, the text]
static func progress(sim: Variant, I: Dictionary, x: Dictionary) -> Array:
	match String(x.k):
		"link":
			var e: Dictionary = InfSim._ent(I, int(x.ent))
			var k: int = InfSim.kp(I, e) if x.net == "pass" else int(e.gk.get(x.net, -1))
			if I.ckeys.has(k):
				return [1.0, "Мережа дійшла до міста"]
			return [0.0, "Мережа «%s» ще не з'єднує підприємство з містом" % InfRoads.KINDS[x.net][1]]
		"staff":
			var e: Dictionary = InfSim._ent(I, int(x.ent))
			var q := InfSim.wk_of(I, e)
			return [q / .9, "Працівників %d%% з потрібних 90%%" % roundi(q * 100)]
		"restore":
			var e: Dictionary = InfSim._ent(I, int(x.ent))
			var q: float = float(e.get("f", 0.0)) / maxf(.01, float(e.get("load", 1.0)))
			return [q / .85 if e.st != "off" else 0.0, "Працює на %d%% потужності з потрібних 85%%" % roundi(minf(q, 1.0) * 100)]
		"supply":
			var ct: Dictionary = I.cities[int(x.city)]
			var q: float = float(ct.get("got", {}).get(x.r, 0.0))
			return [q / .85, "Отримує %d%% потреби з потрібних 85%%" % roundi(minf(q, 1.0) * 100)]
		"utility":
			var ct: Dictionary = I.cities[int(x.city)]
			var q := raw_ratio(I, InfSim.kof(ct, x.r), x.r)
			return [q / .9, "Забезпечено на %d%% з потрібних 90%%" % roundi(q * 100)]
		"join", "corridor":
			var a: Dictionary = I.cities[int(x.city)]
			var b: Dictionary = I.cities[int(x.city2)]
			if int(a.gk.get(x.net, -1)) == int(b.gk.get(x.net, -2)):
				return [1.0, "Міста з'єднано"]
			return [0.0, "%s і %s ще не в одній мережі «%s»" % [a.name, b.name, InfRoads.KINDS[x.net][1]]]
	return [0.0, ""]


## what a group really has of a flow against what it wants (the old networks' floor not counted)
static func raw_ratio(I: Dictionary, k: int, r: String) -> float:
	if k < 0:
		return 0.0
	var p: Array = I.pool.get(k, {}).get(r, [0.0, 0.0, 0.0])
	return clampf(float(p[0]) / float(p[1]), 0.0, 1.0) if float(p[1]) > 0 else 1.0


# ====================================================================== the offers
## n new offers on the board: of each kind by turns, the clients picked at random from those who need it
static func gen(sim: Variant, I: Dictionary, n: int) -> void:
	var C := of(I)
	var R := Mulberry.new((int(sim.seed_value) * 31 + int(I.day) * 977 + int(C.next) * 13) & 0xFFFFFFFF)
	var order := ["link", "link", "utility", "join", "staff", "supply", "link", "restore", "corridor", "utility", "link", "join"]
	var made := 0
	for _try in n * 6:
		if made >= n:
			break
		var k: String = order[int(R.next() * order.size())]
		var x: Dictionary = {}
		match k:
			"link": x = _g_link(sim, I, R)
			"staff": x = _g_staff(sim, I, R)
			"restore": x = _g_restore(sim, I, R)
			"supply": x = _g_supply(sim, I, R)
			"utility": x = _g_utility(sim, I, R)
			"join": x = _g_join(sim, I, R)
			"corridor": x = _g_corridor(sim, I, R)
		if x.is_empty():
			continue
		if C.list.any(func(o): return o.st in ["offer", "taken"] and o.get("key", "") == x.key):
			continue   # the same job is on the board already
		x.id = int(C.next)
		C.next = int(C.next) + 1
		x.k = k
		x.st = "offer"
		x.exp = int(I.day) + 40 + int(R.next() * 40)
		var cs: Array = x.get("cids", [int(x.cid)])
		var rp := 0.0
		for c in cs:
			rp += rep(I, int(c))
		x.rew = float(x.rew) * (1.0 + clampf(rp / cs.size(), -5.0, 10.0) * .05)
		if x.has("est"):   # a line built to order: its price and a margin; the tariffs on it are the profit after
			x.rew = minf(float(x.rew), float(x.est) * 1.45 + 2e6)
		x.rew = snappedf(float(x.rew), 10000.0)
		C.list.append(x)
		made += 1


## the price of a line of a kind along the lattice from one node to another (-1: it cannot go there)
static func est(sim: Variant, a: Vector2i, b: Vector2i, kind: String) -> float:
	var ns: Array = InfRoads.route(sim, a, b, kind)
	if ns.size() < 2 or ns[ns.size() - 1] != b:
		return -1.0
	var ck := InfRoads.check(sim, ns, kind)
	if ck[3] != "" and not String(ck[3]).begins_with("Бракує"):
		return -1.0
	return float(ck[2])


static func _pick(R: Mulberry, a: Array) -> Variant:
	return null if a.is_empty() else a[int(R.next() * a.size())]


static func _ename(I: Dictionary, e: Dictionary) -> String:
	return "%s (%s)" % [InfData.FAC[e.k].n, I.cities[int(e.city)].name]


## an enterprise out of town asks for a network it lacks
static func _g_link(sim: Variant, I: Dictionary, R: Mulberry) -> Dictionary:
	var c := []
	for e in I.ents:
		if not e.get("in", false):
			for nd in InfRoads.needs(e):
				if not nd[2]:
					c.append([e, nd])
	var p: Variant = _pick(R, c)
	if p == null:
		return {}
	var e: Dictionary = p[0]
	var kind: String = p[1][0]
	var ct: Dictionary = I.cities[int(e.city)]
	var cost := est(sim, InfRoads.city_node(sim, ct), InfRoads.ent_node(sim, e), kind)
	if cost < 0:
		return {}
	var main: bool = kind == InfSim.net_of(InfData.FAC[e.k].out.keys()[0])
	return {"key": "link%d%s" % [int(e.id), kind], "cid": int(e.cid), "ent": int(e.id), "net": kind, "who": _ename(I, e),
		"t": "Мережа «%s» до підприємства %s" % [InfRoads.KINDS[kind][1], InfData.FAC[e.k].n],
		"d": ("Підприємство стоїть: його продукцію нікуди везти. " if main else "Підприємству бракує: %s. " % p[1][1]) + "Прокладіть %s від міста %s." % [InfRoads.KINDS[kind][0].to_lower(), ct.name],
		"rew": cost * (1.05 + R.next() * .25) + 5e5, "days": 45 + int(R.next() * 60), "hold": 1, "est": cost}


## an enterprise short of workers wants them brought from the towns
static func _g_staff(sim: Variant, I: Dictionary, R: Mulberry) -> Dictionary:
	var c: Array = I.ents.filter(func(e): return e.st != "off" and e.k != "oil_rig" and InfSim.wk_of(I, e) < .7)
	var e: Variant = _pick(R, c)
	if e == null:
		return {}
	var j := InfSim.jobs(e)
	return {"key": "staff%d" % int(e.id), "cid": int(e.cid), "ent": int(e.id), "who": _ename(I, e),
		"t": "Працівники для %s" % InfData.FAC[e.k].n,
		"d": "Бракує фахівців галузі «%s». Привезіть їх пасажирським маршрутом з інших міст — там, де вони без роботи." % InfData.CLS[int(e.c)][0],
		"rew": clampf(j * 3000.0, 1.5e6, 2.5e7) * (1.0 + R.next() * .4), "days": 60 + int(R.next() * 60), "hold": 10}


## an enterprise that stands or works short of what networks give
static func _g_restore(sim: Variant, I: Dictionary, R: Mulberry) -> Dictionary:
	var c: Array = I.ents.filter(func(e): return not e.get("in", false) and e.st in ["stop", "short", "off"] and String(e.get("lim", "")) in ["pw", "wt", "wk", "conn", "tc"])
	var e: Variant = _pick(R, c)
	if e == null:
		return {}
	var F: Dictionary = InfData.FAC[e.k]
	var val := 0.0
	for r in F.out:
		val += float(F.out[r]) * float(e.cap) * float(I.price.get(r, 0.0))
	return {"key": "restore%d" % int(e.id), "cid": int(e.cid), "ent": int(e.id), "who": _ename(I, e),
		"t": "Запустити %s на повну" % F.n,
		"d": "%s. Дайте підприємству все, що йому потрібно, щоб воно працювало на 85%% потужності 15 днів поспіль." % InfSim.why(e),
		"rew": clampf(val * .25, 2e6, 4e7) * (1.0 + R.next() * .4), "days": 70 + int(R.next() * 60), "hold": 15}


## a mayor wants the shops full of a good
static func _g_supply(sim: Variant, I: Dictionary, R: Mulberry) -> Dictionary:
	var c := []
	for ct in I.cities:
		if int(ct.lvl) < 1:
			continue
		for r in GOODS:
			if ct.get("nd", {}).has(r) and float(ct.get("got", {}).get(r, 1.0)) < .8:
				c.append([ct, r])
	var p: Variant = _pick(R, c)
	if p == null:
		return {}
	var ct: Dictionary = p[0]
	var r: String = p[1]
	return {"key": "supply%d%s" % [int(ct.id), r], "cid": int(ct.cid), "city": int(ct.id), "r": r, "who": "Мерія міста %s" % ct.name,
		"t": "%s: %s для міста" % [ct.name, InfData.rn(r)],
		"d": "У магазинах бракує: %s. З'єднайте місто дорогою з підприємствами, що це виробляють, щоб воно отримувало 85%% потреби 20 днів поспіль." % InfData.rn(r).to_lower(),
		"rew": clampf(float(ct.pop) * 8e6, 2e6, 6e7) * (1.0 + R.next() * .4), "days": 90 + int(R.next() * 60), "hold": 20}


## a government's tender: a town's power, water or internet
static func _g_utility(sim: Variant, I: Dictionary, R: Mulberry) -> Dictionary:
	var c := []
	for ct in I.cities:
		for r in UTIL:
			if ct.get("nd", {}).has(r) and raw_ratio(I, InfSim.kof(ct, r), r) < .75:
				c.append([ct, r])
	var p: Variant = _pick(R, c)
	if p == null:
		return {}
	var ct: Dictionary = p[0]
	var r: String = p[1]
	return {"key": "util%d%s" % [int(ct.id), r], "cid": int(ct.cid), "city": int(ct.id), "r": r, "who": "Уряд держави %s" % sim.states[int(ct.cid)].name,
		"t": "%s: забезпечити %s" % [ct.name, UTIL[r]],
		"d": "Місто живе на місцевих джерелах. Під'єднайте його мережею «%s» до тих, хто це виробляє, щоб забезпечення трималося на 90%% місяць." % InfRoads.KINDS[NET_UTIL[r]][1],
		"rew": clampf(float(ct.pop) * 1.2e7, 3e6, 9e7) * (1.0 + R.next() * .4), "days": 100 + int(R.next() * 80), "hold": 30, "net": NET_UTIL[r]}


## a government wants two of its towns joined
static func _g_join(sim: Variant, I: Dictionary, R: Mulberry) -> Dictionary:
	var a: Dictionary = I.cities[int(R.next() * I.cities.size())]
	var kind: String = ["road", "power", "net", "gas", "pass"][int(R.next() * 5)]
	var best: Dictionary = {}
	var bd := INF
	for b in I.cities:
		if int(b.cid) != int(a.cid) or int(b.id) == int(a.id) or int(b.gk.get(kind, -1)) == int(a.gk.get(kind, -2)):
			continue
		var d := Vector2(float(b.x) - float(a.x), float(b.z) - float(a.z)).length()
		if d < bd:
			bd = d
			best = b
	if best.is_empty():
		return {}
	var cost := est(sim, InfRoads.city_node(sim, a), InfRoads.city_node(sim, best), kind)
	if cost < 0 or cost > 1.5e8:
		return {}
	return {"key": "join%d-%d%s" % [mini(int(a.id), int(best.id)), maxi(int(a.id), int(best.id)), kind], "cid": int(a.cid), "city": int(a.id), "city2": int(best.id), "net": kind,
		"who": "Уряд держави %s" % sim.states[int(a.cid)].name,
		"t": "%s між містами %s і %s" % [InfRoads.KINDS[kind][1], a.name, best.name],
		"d": "Держава хоче з'єднати свої міста: прокладіть %s, щоб %s і %s були в одній мережі." % [InfRoads.KINDS[kind][0].to_lower(), a.name, best.name],
		"rew": cost * (1.1 + R.next() * .25) + 1e6, "days": 60 + int(R.next() * 70), "hold": 1, "est": cost}


## two governments want a corridor across their border
static func _g_corridor(sim: Variant, I: Dictionary, R: Mulberry) -> Dictionary:
	var a: Dictionary = I.cities[int(R.next() * I.cities.size())]
	var kind: String = ["road", "power", "gas", "net", "oil"][int(R.next() * 5)]
	var best: Dictionary = {}
	var bd := INF
	for b in I.cities:
		if int(b.cid) == int(a.cid) or int(b.gk.get(kind, -1)) == int(a.gk.get(kind, -2)):
			continue
		var d := Vector2(float(b.x) - float(a.x), float(b.z) - float(a.z)).length()
		if d < bd:
			bd = d
			best = b
	if best.is_empty() or bd > 1.6:
		return {}
	var cost := est(sim, InfRoads.city_node(sim, a), InfRoads.city_node(sim, best), kind)
	if cost < 0 or cost > 2.5e8:
		return {}
	var sa: String = sim.states[int(a.cid)].name
	var sb: String = sim.states[int(best.cid)].name
	return {"key": "corr%d-%d%s" % [mini(int(a.id), int(best.id)), maxi(int(a.id), int(best.id)), kind], "cid": int(a.cid), "cids": [int(a.cid), int(best.cid)],
		"city": int(a.id), "city2": int(best.id), "net": kind, "who": "Уряди держав %s і %s" % [sa, sb],
		"t": "Коридор «%s»: %s — %s" % [InfRoads.KINDS[kind][1], a.name, best.name],
		"d": "%s і %s домовилися про спільну мережу через кордон. Прокладіть %s від міста %s до міста %s. Платять обидві держави." % [sa, sb, InfRoads.KINDS[kind][0].to_lower(), a.name, best.name],
		"rew": cost * (1.15 + R.next() * .3) + 2e6, "days": 90 + int(R.next() * 90), "hold": 1, "est": cost}
