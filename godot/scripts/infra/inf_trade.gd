class_name InfTrade
extends RefCounted
## «Країна», the trade across the borders: where the lines cross and on what terms.
##  - The border points: every side of a network (but the passenger routes) whose two ends lie in two states. A
##    point the player lays waits for the neighbour's consent (a bot gives it by its relations at once or within
##    the month); either side may shut its points with a state, and nothing goes through a shut or a waiting one.
##  - The supply deals: a resource, so much a day from one state to another, at a fixed price, for some months.
##    Their flows go first along the lines (InfFlow: a deal's maker and user are matched before the others); the
##    difference from the market's price passes between the treasuries every day; a seller that delivers less than
##    DUE of the month pays the buyer a penalty. The bots offer deals to the player (the cards) and answer the
##    player's at once.
##  - The spot: whatever else crosses at the market's price.
##  - The transit: a flow between two states along a third's lines pays that third a fee on top of the fare, a
##    share of the fare on its km (its owner's choice: the player's for each network, a bot's by its character;
##    half to a trade partner, none to an ally); the buyer pays it. The flows go round a dear transit where
##    another way is (InfFlow.tree: its km count as longer by the fee), and the bots that pay much lay their own
##    lines to their partners (InfAI).
## The state in I.gov: bp (the border points), deals, dk (today's deals by "s>b|r"), sp (the smoothed spot).

const KINDS := ["road", "power", "water", "gas", "oil", "net"]   # the networks that carry goods across
const DUE := .85           # the share of a month's volume a seller must deliver
const PEN := .3            # the penalty: of the value short
const BREAK := .1          # breaking a deal: of the value of the months left
const MONTHS := [6, 12, 24]
const TF_OPTS := [0.0, .25, .5, 1.0, 2.0]   # the transit fees the player may set: a share of the fare
const TF0 := .25           # the player's at the start
const TF_BOT := {"trade": .15, "client": .25, "ideo": .5, "agr": .7, "iso": 1.0}
const TF_CAP := .03        # a state's transit fee on a flow: at most this share of the value it carries


static func G(sim: Variant) -> Dictionary:
	return InfGov.of(sim)


static func _dk(s: int, b: int, r: String) -> String:
	return "%d>%d|%s" % [s, b, r]


# ====================================================================== the border points
## the points anew when the lines changed: the new ones open (a bot's) or waiting (the player's, the neighbour
## a bot); those gone forgotten
static func scan(sim: Variant) -> void:
	var g := G(sim)
	var I := InfWorld.of(sim)
	var rv := int(I.get("rver", 0))
	if int(g.get("bp_v", -1)) == rv:
		return
	g.bp_v = rv
	var first := not g.has("bp")   # the start's lines (the legacy, the old roads): all open
	if first:
		g.bp = {}
	var bp: Dictionary = g.bp
	var c0 := InfGov.me(sim)
	var seen := {}
	for kind in KINDS:
		for own in [true, false]:
			for ek in (InfRoads.edges(I, kind) if own else InfRoads.sedges(I, kind)):
				var key := "%s|%s" % [kind, ek]
				seen[key] = true
				if bp.has(key):
					continue
				var ab: Array = InfFlow.ends(String(ek))
				var sa := InfGov.node_state(sim, ab[0])
				var sb := InfGov.node_state(sim, ab[1])
				if sa < 0 or sb < 0 or sa == sb:
					continue
				var st := "open"
				if own and not first and (sa == c0 or sb == c0):   # the player's new: the neighbour's consent
					var o: int = sb if sa == c0 else sa
					st = "open" if _consents(sim, o, c0) else "wait"
				bp[key] = {"kind": kind, "ek": String(ek), "a": mini(sa, sb), "b": maxi(sa, sb), "st": st, "by": -1, "d": int(I.day)}
	for key in bp.keys():
		if not seen.has(key):
			bp.erase(key)
	_shut_index(sim)


## would a bot let the player's line through its border: on fair terms, not at war, not under its sanctions
static func _consents(sim: Variant, bot: int, c: int) -> bool:
	if InfWar.at_war(sim, bot, c) or not InfDip.sanctions_by(sim, bot, c).is_empty():
		return false
	return InfDip.rel(sim, bot, c) >= -15.0 or InfDip.has_tr(sim, bot, c, "trade")


## would a bot keep its points with a state open: unless the relations are bad, at war, under its sanctions
static func _keeps(sim: Variant, bot: int, c: int) -> bool:
	if InfWar.at_war(sim, bot, c) or not InfDip.sanctions_by(sim, bot, c).is_empty():
		return false
	return InfDip.rel(sim, bot, c) >= -40.0


## what nothing goes through: the shut and the waiting points' sides, by the kind
static func _shut_index(sim: Variant) -> void:
	var g := G(sim)
	var sh := {}
	for key in g.get("bp", {}):
		var p: Dictionary = g.bp[key]
		if p.st != "open":
			if not sh.has(p.kind):
				sh[p.kind] = {}
			sh[p.kind][p.ek] = true
	g.shut = sh
	g.ver = int(g.ver) + 1
	InfWorld.of(sim).erase("fl_last")


## the points between the player and a state (or all of the player's: -1)
static func points(sim: Variant, o: int = -1) -> Array:
	scan(sim)
	var c0 := InfGov.me(sim)
	var out := []
	for key in G(sim).get("bp", {}):
		var p: Dictionary = G(sim).bp[key]
		if (int(p.a) == c0 or int(p.b) == c0) and (o < 0 or int(p.a) == o or int(p.b) == o):
			out.append(p)
	return out


## the states the player's lines reach across an open point, with the kinds
static func reach(sim: Variant) -> Dictionary:
	var c0 := InfGov.me(sim)
	var out := {}
	for p in points(sim):
		if p.st != "open":
			continue
		var o: int = int(p.b) if int(p.a) == c0 else int(p.a)
		if not out.has(o):
			out[o] = {}
		out[o][p.kind] = true
	return out


## the player shuts or opens its points with a state (one kind or all); a point the neighbour shut stays shut
static func act_point(sim: Variant, o: int, kind: String, open: bool) -> Dictionary:
	var c0 := InfGov.me(sim)
	var n := 0
	for p in points(sim, o):
		if kind != "" and p.kind != kind:
			continue
		if open and p.st == "shut" and int(p.by) == c0:
			p.st = "open" if _consents(sim, o, c0) or not _mine(sim, p) else "wait"
			p.by = -1
			n += 1
		elif not open and p.st != "shut":
			p.st = "shut"
			p.by = c0
			n += 1
	_shut_index(sim)
	if n == 0:
		return {"tone": "", "t": "Нічого не змінилося", "d": ""}
	if not open:
		InfDip.add_rel(sim, c0, o, -4.0)
		return {"tone": "warn", "t": "Кордон закрито", "d": "Пунктів: %d. Потоки з державою %s через них зупинено." % [n, InfGov.nm(sim, o)]}
	return {"tone": "good", "t": "Кордон відкрито", "d": "Пунктів: %d." % n}


static func _mine(sim: Variant, p: Dictionary) -> bool:
	return InfRoads.edges(InfWorld.of(sim), String(p.kind)).has(p.ek)


## a point's numbers: [its capacity, its load (want / capacity), carried a day]
static func point_load(sim: Variant, p: Dictionary) -> Array:
	var I := InfWorld.of(sim)
	var fx: Array = I.get("fx", {}).get(p.kind, {}).get(p.ek, [0.0, 0.0, 0.0])
	return [InfFlow.cap_of(I, String(p.kind), String(p.ek)), float(fx[0]), float(fx[1])]


# ====================================================================== the deals
static func deals(sim: Variant) -> Array:
	var g := G(sim)
	if not g.has("deals"):
		g.deals = []
	return g.deals


static func mine(sim: Variant) -> Array:
	var c0 := InfGov.me(sim)
	return deals(sim).filter(func(d): return int(d.s) == c0 or int(d.b) == c0)


## a new deal: s sells b q a day of r at p for m months
static func sign_deal(sim: Variant, s: int, b: int, r: String, q: float, p: float, m: int) -> Dictionary:
	var g := G(sim)
	var d := {"id": int(g.uid), "r": r, "s": s, "b": b, "q": q, "p": p, "m": m, "m0": m, "got": 0.0, "days": 0, "short": 0}
	g.uid = int(g.uid) + 1
	deals(sim).append(d)
	InfDip.add_rel(sim, s, b, 3.0)
	_index(sim)
	return d


## today's deals by "seller>buyer|resource" (InfFlow: their flows first)
static func _index(sim: Variant) -> void:
	var g := G(sim)
	var dk := {}
	var dks := {}
	for d in deals(sim):
		dk[_dk(int(d.s), int(d.b), String(d.r))] = true
		dks["%d|%s" % [int(d.s), String(d.r)]] = true
	g.dk = dk
	g.dks = dks
	g.ver = int(g.ver) + 1
	InfWorld.of(sim).erase("fl_last")   # the flows anew tomorrow, not the last day's again


## what a bot thinks of a deal: [yes, why not]. It sells what it has over (and the price not under the market's
## by more than its liking of the buyer lets), it buys what it lacks (the price not over the market's likewise);
## no deal with an enemy, across a shut border or with no line to carry it
static func judge(sim: Variant, bot: int, s: int, b: int, r: String, q: float, p: float) -> Array:
	var I := InfWorld.of(sim)
	var o: int = b if bot == s else s
	if InfWar.at_war(sim, s, b):
		return [false, "ви у війні"]
	for x in I.gov.sanc:
		if InfDip._stops(x, s, b, r):
			return [false, "санкції"]
	var kind := InfSim.net_of(r)
	if not reach_with(sim, o, bot).has(kind):
		return [false, "немає відкритого пункту мережі «%s» на кордоні" % InfRoads.KINDS[kind][1]]
	var rel := InfDip.rel(sim, bot, o)
	if rel < -30:
		return [false, "погані відносини"]
	var now: float = spot(sim, s, b, r)
	for d in deals(sim):
		if int(d.s) == s and int(d.b) == b and String(d.r) == r:
			now += float(d.q)
	if q > now * 1.3 + 1e-6:
		return [false, "лінії між вами везуть лише %s %s на добу" % [InfData.num(now), InfData.unit(r)]]
	var mk: float = float(I.price.get(r, 0.0))
	var f := InfSim.flow(I, bot, r)
	var room := 0.04 + clampf(rel, -30.0, 60.0) / 1000.0   # how far from the market's price it goes
	if String(InfGov.S(sim, bot).pers) == "trade":
		room += .03
	if bot == s:
		if float(f[0]) - float(f[1]) + float(f[2]) < q * .7:
			return [false, "у них немає стільки надлишку"]
		if p < mk * (1.0 - room):
			return [false, "замала ціна"]
	else:
		if float(f[1]) - float(f[0]) + float(f[3]) < q * .5:
			return [false, "їм стільки не потрібно"]
		if p > mk * (1.0 + room):
			return [false, "завелика ціна"]
	return [true, ""]


## what crosses a day from state a to state b of a resource beyond the deals (the spot, smoothed)
static func spot(sim: Variant, a: int, b: int, r: String) -> float:
	return float(G(sim).get("sp", {}).get(_dk(a, b, r), 0.0))


## the kinds of the open points between two states
static func reach_with(sim: Variant, a: int, b: int) -> Dictionary:
	scan(sim)
	var out := {}
	for key in G(sim).get("bp", {}):
		var p: Dictionary = G(sim).bp[key]
		if p.st == "open" and ((int(p.a) == a and int(p.b) == b) or (int(p.a) == b and int(p.b) == a)):
			out[p.kind] = true
	return out


## the player proposes a deal: the bot answers at once
static func act_propose(sim: Variant, o: int, r: String, buy: bool, q: float, p: float, m: int) -> Dictionary:
	var c0 := InfGov.me(sim)
	var s: int = o if buy else c0
	var b: int = c0 if buy else o
	var j := judge(sim, o, s, b, r, q, p)
	if not j[0]:
		InfDip.add_rel(sim, c0, o, -1.0)
		return {"tone": "warn", "t": "Відмова", "d": "%s не погоджується: %s." % [InfGov.nm(sim, o), j[1]]}
	sign_deal(sim, s, b, r, q, p, m)
	InfSim.news(sim, "up", "Угода з державою %s: %s, %s на добу на %d міс." % [InfGov.nm(sim, o), InfData.rn(r).to_lower(), InfData.num(q) + " " + InfData.unit(r), m], c0)
	return {"tone": "good", "t": "Угоду підписано", "d": "%s: %s %s на добу по %s, %d міс." % [InfGov.nm(sim, o), InfData.rn(r), InfData.num(q) + " " + InfData.unit(r), Ui.usd(p), m]}


## the player breaks a deal: a tenth of the value of the months left, the partner's anger
static func act_break(sim: Variant, id: int) -> Dictionary:
	var c0 := InfGov.me(sim)
	for d in deals(sim):
		if int(d.id) != id:
			continue
		var o: int = int(d.b) if int(d.s) == c0 else int(d.s)
		var fine: float = float(d.q) * float(d.p) * 30.0 * int(d.m) * BREAK
		InfGov.add_cash(sim, c0, -fine)
		InfGov.add_cash(sim, o, fine)
		InfDip.add_rel(sim, c0, o, -10.0)
		InfDip.add_trust(sim, c0, -4.0)
		deals(sim).erase(d)
		_index(sim)
		return {"tone": "warn", "t": "Угоду розірвано", "d": "Неустойка державі %s — %s." % [InfGov.nm(sim, o), Ui.usd(fine)]}
	return {}


# ====================================================================== the transit
## the fee a state's lines take of a flow from a to b of a kind (a share of the fare on its km)
static func tf(sim: Variant, o: int, kind: String, a: int, b: int) -> float:
	var x := tf_base(sim, o, kind)
	if x <= 0:
		return 0.0
	if InfDip.has_tr(sim, o, a, "alliance") or InfDip.has_tr(sim, o, b, "alliance"):
		return 0.0
	if InfDip.has_tr(sim, o, a, "trade") or InfDip.has_tr(sim, o, b, "trade"):
		x *= .5
	return x


## … its own, before the treaties
static func tf_base(sim: Variant, o: int, kind: String) -> float:
	if o < 0 or kind == "pass":
		return 0.0
	var X := InfGov.S(sim, o)
	if X.is_empty():
		return 0.0
	if o == InfGov.me(sim):
		return float(X.get("tf", {}).get(kind, TF0))
	return float(TF_BOT.get(String(X.pers), .5))


## the ways from a state's node: each other state's lines count longer by its fee (InfFlow.tree)
static func route_k(sim: Variant, kind: String, from: int) -> Dictionary:
	var out := {}
	if kind == "pass":
		return out
	for o in G(sim).st:
		if o != from:
			var x := tf_base(sim, o, kind)
			if x > 0:
				out[o] = 1.0 + x
	return out


## the player sets its fee for a network
static func act_tf(sim: Variant, kind: String, x: float) -> Dictionary:
	var X := InfGov.S(sim, InfGov.me(sim))
	if not X.has("tf"):
		X.tf = {}
	X.tf[kind] = x
	G(sim).tfv = int(G(sim).get("tfv", 0)) + 1   # the ways anew (InfFlow)
	InfWorld.of(sim).erase("fl_last")
	return {"tone": "", "t": "Транзитний збір: %s" % InfRoads.KINDS[kind][1], "d": "%d%% тарифу на ваших лініях з потоків між іншими державами." % roundi(x * 100.0)}


## the day's fees: to the owners, from the buyers; the month's sums; the player's transit smoothed for the window
static func transit_day(sim: Variant, trn: Dictionary, trc: Dictionary, tdt: Dictionary) -> void:
	var g := G(sim)
	for o in trn:
		InfGov.add_cash(sim, int(o), float(trn[o]))
		var X := InfGov.S(sim, int(o))
		if not X.is_empty():
			X.trn_acc = float(X.get("trn_acc", 0.0)) + float(trn[o])
	for c in trc:
		InfGov.add_cash(sim, int(c), -float(trc[c]))
		var X := InfGov.S(sim, int(c))
		if not X.is_empty():
			X.trc_acc = float(X.get("trc_acc", 0.0)) + float(trc[c])
	if not g.has("tt"):
		g.tt = {}
	var tt: Dictionary = g.tt
	for k in tt.keys():
		var n: Array = tdt.get(k, [0.0, 0.0])
		tt[k] = [float(tt[k][0]) * .9 + float(n[0]) * .1, float(tt[k][1]) * .9 + float(n[1]) * .1]
		if float(tt[k][1]) < 1.0 and not tdt.has(k):
			tt.erase(k)
	for k in tdt:
		if not tt.has(k):
			tt[k] = [float(tdt[k][0]) * .1, float(tdt[k][1]) * .1]


## the player's transit a day: [what its lines take, what it pays] and the rows ["owner|a>b|r" → [units, fees]]
static func transit_of(sim: Variant) -> Array:
	var c0 := InfGov.me(sim)
	var got := 0.0
	var paid := 0.0
	var tt: Dictionary = G(sim).get("tt", {})
	for k in tt:
		var v: PackedStringArray = String(k).split("|")
		var ab: PackedStringArray = v[1].split(">")
		if int(v[0]) == c0:
			got += float(tt[k][1])
		elif int(ab[1]) == c0:
			paid += float(tt[k][1])
	return [got, paid, tt]


# ====================================================================== the day and the month
## what crossed today (InfFlow: "s>b|r" → units): the deals' share of it, their price's difference between the
## treasuries; the rest is the spot, smoothed for the window
static func day(sim: Variant, tdr: Dictionary) -> void:
	var g := G(sim)
	var I := InfWorld.of(sim)
	var left := tdr.duplicate()
	for d in deals(sim):
		var k := _dk(int(d.s), int(d.b), String(d.r))
		var x: float = minf(float(left.get(k, 0.0)), float(d.q))
		left[k] = float(left.get(k, 0.0)) - x
		d.got = float(d.got) + x
		d.days = int(d.days) + 1
		var diff: float = (float(d.p) - float(I.price.get(String(d.r), 0.0))) * x   # the buyer pays the seller the deal's price
		InfGov.add_cash(sim, int(d.b), -diff)
		InfGov.add_cash(sim, int(d.s), diff)
	if not g.has("sp"):
		g.sp = {}
	var sp: Dictionary = g.sp
	for k in sp.keys():
		sp[k] = float(sp[k]) * .9 + float(left.get(k, 0.0)) * .1
		if float(sp[k]) < .01 and float(left.get(k, 0.0)) <= 0:
			sp.erase(k)
	for k in left:
		if not sp.has(k) and float(left[k]) > 0:
			sp[k] = float(left[k]) * .1


## the month: each deal reckoned (the penalty of a seller short of DUE), one month less; the bots' offers to the
## player
static func month(sim: Variant) -> void:
	scan(sim)
	var c0 := InfGov.me(sim)
	for d in deals(sim).duplicate():
		var due: float = float(d.q) * maxi(1, int(d.days))
		if float(d.got) < due * DUE:
			var fine: float = (due * DUE - float(d.got)) * float(d.p) * PEN
			InfGov.add_cash(sim, int(d.s), -fine)
			InfGov.add_cash(sim, int(d.b), fine)
			InfDip.add_rel(sim, int(d.s), int(d.b), -3.0)
			d.short = int(d.short) + 1
			if int(d.s) == c0 or int(d.b) == c0:
				var o: int = int(d.b) if int(d.s) == c0 else int(d.s)
				InfSim.news(sim, "bad" if int(d.s) == c0 else "", "Угода з державою %s (%s): поставлено %s%% місячного обсягу, неустойка %s %s" % [InfGov.nm(sim, o), InfData.rn(d.r).to_lower(),
					roundi(float(d.got) / due * 100.0), Ui.usd(fine), "з нас" if int(d.s) == c0 else "нам"], c0)
		d.last = float(d.got) / due
		d.got = 0.0
		d.days = 0
		d.m = int(d.m) - 1
		if int(d.m) <= 0:
			deals(sim).erase(d)
			if int(d.s) == c0 or int(d.b) == c0:
				InfSim.news(sim, "", "Скінчилася угода: %s з державою %s" % [InfData.rn(d.r).to_lower(), InfGov.nm(sim, int(d.b) if int(d.s) == c0 else int(d.s))], c0)
	_index(sim)
	for c in G(sim).st:   # the month's transit fees: taken and paid
		var X: Dictionary = G(sim).st[c]
		X.trn_m = float(X.get("trn_acc", 0.0))
		X.trc_m = float(X.get("trc_acc", 0.0))
		X.trn_acc = 0.0
		X.trc_acc = 0.0
	_bots(sim)


## the bots' answers to a neighbour's line (the waiting points) and their offers: the most valuable of what
## already crosses between them at the market's price, most of it at a fixed price (one card at a time)
static func _bots(sim: Variant) -> void:
	var g := G(sim)
	var I := InfWorld.of(sim)
	var c0 := InfGov.me(sim)
	var R := Mulberry.new((int(sim.seed_value) * 3301 + int(g.m) * 97) & 0xFFFFFFFF)
	for p in points(sim):
		var o: int = int(p.b) if int(p.a) == c0 else int(p.a)
		if p.st == "wait" and _consents(sim, o, c0):
			p.st = "open"
			InfSim.news(sim, "up", "%s погодилася на ваш прикордонний пункт (%s)" % [InfGov.nm(sim, o), String(InfRoads.KINDS[p.kind][1])], c0)
		elif p.st == "open" and int(p.by) < 0 and not _keeps(sim, o, c0) and R.next() < .5:
			p.st = "shut"
			p.by = o
			InfSim.news(sim, "bad", "%s закрила прикордонний пункт (%s)" % [InfGov.nm(sim, o), String(InfRoads.KINDS[p.kind][1])], c0)
		elif p.st == "shut" and int(p.by) == o and _consents(sim, o, c0) and R.next() < .4:
			p.st = "open"
			p.by = -1
	_shut_index(sim)
	if InfOps.has_card(sim, "deal"):
		return
	var rc := reach(sim)
	var best: Array = []
	var bv := 0.0
	for k in g.get("sp", {}):   # what already crosses between the player and a state its lines reach
		var v: PackedStringArray = String(k).split("|")
		var ab: PackedStringArray = v[0].split(">")
		var a := int(ab[0])
		var b := int(ab[1])
		var r: String = v[1]
		if (a != c0 and b != c0) or not InfSim.tradeable(r):
			continue
		var o: int = b if a == c0 else a
		if not rc.has(o) or not g.st.has(o) or R.next() < .3:
			continue
		if not deals(sim).filter(func(d): return String(d.r) == r and (int(d.s) == o or int(d.b) == o)).is_empty():
			continue
		var q: float = float(g.sp[k]) * .8
		var val: float = q * float(I.price.get(r, 0.0))
		if val > bv:
			bv = val
			best = [o, r, q, a == o]
	if best.is_empty() or bv < 3e4:
		return
	var o: int = best[0]
	var r: String = best[1]
	var buy: bool = best[3]   # the player buys
	var q: float = _round(best[2])
	var rel := InfDip.rel(sim, c0, o)
	var k: float = (1.06 if buy else .95) - clampf(rel, -30.0, 60.0) / 1500.0 * (1.0 if buy else -1.0)
	var p: float = float(I.price[r]) * k
	var m: int = MONTHS[int(R.next() * 2)]
	InfOps.card(sim, {"k": "deal", "c": o, "r": r, "q": q, "p": p, "m": m, "buy": buy,
		"t": "%s пропонує %s: %s" % [InfGov.nm(sim, o), "продати вам" if buy else "купувати у вас", InfData.rn(r).to_lower()],
		"d": "%s %s на добу по %s (ринок %s), %d міс. %s" % [InfData.num(q), InfData.unit(r), Ui.usd(p), Ui.usd(float(I.price[r])), m,
			"Ціна не зміниться, хай що буде з ринком; ці потоки йдуть лініями першими." if buy else "Гарантований збут за сталою ціною; якщо поставите менше 85% — неустойка."],
		"opts": [["Підписати", "yes"], ["Відхилити", "no"]]})


## a volume rounded to two figures
static func _round(q: float) -> float:
	if q <= 0:
		return 0.0
	var e: float = pow(10.0, floorf(log(q) / log(10.0)) - 1.0)
	return maxf(e, roundf(q / e) * e)
