class_name PolDip
extends RefCounted
## «Держава», diplomacy: relations between the states (by their ideologies, their borders and their deals), the
## trust the world has in the player (broken treaties cost it with everybody), twelve kinds of treaties — each
## with its term, its money and what breaking it costs — and alliances: blocs with a name, a flag, a charter, a
## shared budget, votes on members and sanctions. The weak band together against the too strong.
## The state is in CO.pol.dip (saved with the game).

## treaties: name, icon, what it does, money a month ($B, each side; - pays, + gets), breach (trust lost),
## war-only (stage 4: wars)
const KINDS := {
	"nap": {"n": "Пакт про ненапад", "ic": "shield", "d": "Зобов'язання не атакувати одна одну.", "fee": 0.0, "breach": 20, "rel": 10},
	"fta": {"n": "Вільна торгівля", "ic": "trade", "d": "Без мит між сторонами: дешевший імпорт, більше торгівлі.", "fee": 0.0, "breach": 12, "rel": 8},
	"alliance": {"n": "Військовий союз", "ic": "swords", "d": "Взаємна оборона: напад на одного — напад на обох.", "fee": .05, "breach": 30, "rel": 15},
	"access": {"n": "Військовий доступ", "ic": "flag", "d": "Дозвіл на переміщення військ територією сторін.", "fee": 0.0, "breach": 10, "rel": 4},
	"transit": {"n": "Транзитний договір", "ic": "truck", "d": "Перевезення через територію партнера: транспорт обох країн бере на 6% більше.", "fee": .02, "breach": 8, "rel": 5},
	"energy": {"n": "Енергетична угода", "ic": "bolt", "d": "Партнер щомісяця постачає енергію за фіксованою ціною.", "fee": 0.0, "breach": 15, "rel": 6},
	"resource": {"n": "Ресурсний контракт", "ic": "box", "d": "Регулярна поставка обраного товару за фіксованою ціною.", "fee": 0.0, "breach": 12, "rel": 5},
	"science": {"n": "Наукова співпраця", "ic": "atom", "d": "Спільні дослідження: технології обох ростуть швидше. Внесок щомісяця.", "fee": .08, "breach": 8, "rel": 8},
	"loan": {"n": "Кредитна угода", "ic": "coins", "d": "Позика між державами: щомісячні виплати з відсотками до кінця терміну.", "fee": 0.0, "breach": 35, "rel": 4},
	"truce": {"n": "Перемир'я", "ic": "flag", "d": "Тимчасове припинення війни.", "fee": 0.0, "breach": 40, "rel": 5, "war": true},
	"peace": {"n": "Мирний договір", "ic": "handshake", "d": "Завершення війни на певних умовах.", "fee": 0.0, "breach": 50, "rel": 15, "war": true},
	"guarantee": {"n": "Гарантія незалежності", "ic": "shield", "d": "Зобов'язання захищати державу партнера.", "fee": .03, "breach": 25, "rel": 12}}
const KIND_ORDER := ["nap", "fta", "alliance", "access", "transit", "energy", "resource", "science", "loan", "truce", "peace", "guarantee"]
const ALLY_T := {"mil": "Військовий альянс", "econ": "Економічний альянс", "sci": "Науковий альянс", "energy": "Енергетичний альянс", "uni": "Універсальний альянс"}
const BLOC_NAMES := {"mil": ["Північний пакт", "Ліга порядку", "Залізний союз"], "econ": ["Торгова співдружність", "Спільний ринок", "Економічна спілка"],
	"sci": ["Науковий консорціум", "Технологічна ліга"], "energy": ["Енергетичне коло", "Паливна спілка"], "uni": ["Співдружність націй", "Велика ліга"]}
const IDEOL_NEAR := {"dem": ["soc", "con", "tec"], "soc": ["dem", "tec"], "con": ["dem", "mon"], "aut": ["jun"], "mon": ["con", "jun"], "tec": ["dem", "soc"], "jun": ["aut", "mon"]}


static func _k(a: int, b: int) -> String:
	return "%d:%d" % [mini(a, b), maxi(a, b)]


static func init(sim: Variant) -> void:
	var dip := {"rel": {}, "trust": {}, "treaties": [], "offers": [], "allies": [], "uid": 1, "broken": 0}
	var n: int = sim.states.size()
	var G := Polity.geo(sim)
	for a in n:
		dip.trust[str(a)] = 60.0
		for b in range(a + 1, n):
			var A: Dictionary = sim.states[a]
			var B: Dictionary = sim.states[b]
			var r := 0.0
			if A.ideol == B.ideol:
				r += 25.0
			elif IDEOL_NEAR.get(A.ideol, []).has(B.ideol):
				r += 10.0
			else:
				r -= 12.0
			if G[a].neighbors.has(b):   # neighbours: closer, or at odds
				r += -15.0 if A.ideol != B.ideol else 8.0
			dip.rel[_k(a, b)] = clampf(r + (sim.seed_value * 7 + a * 31 + b * 17) % 21 - 10, -80, 80)
	sim.CO.pol.dip = dip
	_base_blocs(sim)


## the blocs the world starts with (the player is in none: it may join one, or found its own): the strongest
## of like-minded states band together, and the energy exporters keep a cartel
const BASE_BLOCS := [
	{"n": "Північний оборонний союз", "type": "mil", "ideol": ["dem", "con"], "max": 5},
	{"n": "Східний безпековий пакт", "type": "mil", "ideol": ["aut", "jun"], "max": 4},
	{"n": "Співдружність вільної торгівлі", "type": "econ", "ideol": ["soc", "tec", "mon"], "max": 5},
	{"n": "Енергетичний картель", "type": "energy", "spec": "energy", "max": 4}]


static func _base_blocs(sim: Variant) -> void:
	var me := int(sim.CO.pol.me)
	var ids := range(sim.states.size())
	ids.sort_custom(func(a, b): return Polity.influence(Polity.of(sim, a)) > Polity.influence(Polity.of(sim, b)))
	for B in BASE_BLOCS:
		var mem := []
		for c in ids:
			if c == me or ally_of(sim, c) != null:
				continue
			var ok: bool = sim.states[c].ideol in B.ideol if B.has("ideol") else Polity.of(sim, c).spec == B.spec
			if ok:
				mem.append(c)
			if mem.size() >= int(B.max):
				break
		if mem.size() < 2:
			continue
		var A := _new_ally(sim, B.n, B.type, mem[0])
		for c in mem.slice(1):
			A.members.append(c)
		for i in mem.size():   # the members are closer to one another
			for j in range(i + 1, mem.size()):
				_add_rel(sim, mem[i], mem[j], 12)


static func rel(sim: Variant, a: int, b: int) -> float:
	return float(sim.CO.pol.dip.rel.get(_k(a, b), 0.0))


static func _add_rel(sim: Variant, a: int, b: int, x: float) -> void:
	var d: Dictionary = sim.CO.pol.dip.rel
	d[_k(a, b)] = clampf(float(d.get(_k(a, b), 0.0)) + x, -100, 100)


static func trust(sim: Variant, cid: int) -> float:   # how much the world trusts this state (the player)
	return float(sim.CO.pol.dip.trust.get(str(cid), 60.0))


static func treaties_of(sim: Variant, cid: int) -> Array:
	return sim.CO.pol.dip.treaties.filter(func(t): return t.a == cid or t.b == cid)


## the states this one has a treaty of this kind with
static func partners(sim: Variant, cid: int, kind: String) -> Array:
	if not sim.CO.pol.has("dip"):
		return []
	var out := []
	for t in sim.CO.pol.dip.treaties:
		if t.kind == kind and (t.a == cid or t.b == cid):
			out.append(t.b if t.a == cid else t.a)
	return out


## transit treaties: the country's transport carries more (6% for each, two at most)
static func transit_k(sim: Variant, cid: int) -> float:
	return 1.0 + .06 * mini(2, partners(sim, cid, "transit").size())


static func has_treaty(sim: Variant, a: int, b: int, kind: String) -> bool:
	return sim.CO.pol.dip.treaties.any(func(t): return t.kind == kind and ((t.a == a and t.b == b) or (t.a == b and t.b == a)))


## what a treaty would cost each side a month ($B), by the smaller economy
static func fee(sim: Variant, kind: String, a: int, b: int) -> float:
	var g := minf(Polity.of(sim, a).gdp, Polity.of(sim, b).gdp)
	return KINDS[kind].fee * g / 100.0


## how likely the other side signs: relations, the trust in the proposer, the ideologies, and what it gains
static func chance(sim: Variant, from: int, to: int, kind: String, terms: Dictionary = {}) -> float:
	if KINDS[kind].get("war", false):
		return 0.0
	if has_treaty(sim, from, to, kind):
		return 0.0
	var p := .45 + rel(sim, from, to) / 160.0 + (trust(sim, from) - 60.0) / 150.0
	match kind:
		"alliance", "guarantee", "access":
			p -= .2
			if rel(sim, from, to) < 20:
				p -= .25
		"fta":   # the side with the deficit likes it less
			p += .05
		"loan":   # a lender: a rich one, to a borrower it trusts
			var L: Dictionary = Polity.of(sim, to)
			p += (.2 if L.treasury > float(terms.get("amt", 1.0)) * 3 else -.4) + (trust(sim, from) - 60.0) / 100.0
		"energy", "resource":
			var g: String = terms.get("g", "energy") if kind == "resource" else "energy"
			var E: Dictionary = sim.CO.pol.ec.st.get(str(to), {})
			var b: Dictionary = E.get("bal", {}).get(g, {})
			p += .25 if b.get("ex", 0.0) > float(terms.get("q", 0.0)) else -.35
	return clampf(p, 0.0, .95)


## a treaty signed: its term in months, its terms (the good and amount, the loan, the price fixed now)
static func make(sim: Variant, a: int, b: int, kind: String, months: int, terms: Dictionary = {}) -> Dictionary:
	var dip: Dictionary = sim.CO.pol.dip
	var t := {"id": dip.uid, "kind": kind, "a": a, "b": b, "from": int(sim.CO.pol.month), "until": int(sim.CO.pol.month) + months, "terms": terms.duplicate()}
	dip.uid += 1
	if kind == "energy" or kind == "resource":
		var g: String = terms.get("g", "energy") if kind == "resource" else "energy"
		t.terms.g = g
		t.terms.p = sim.CO.pol.ec.price[g]   # the price fixed for the whole term
	if kind == "loan":   # the lender (b) gives the money now; the borrower (a) pays it back with 6% a year
		var amt: float = float(terms.get("amt", 1.0))
		Polity.of(sim, b).treasury -= amt
		Polity.of(sim, a).treasury += amt
		t.terms.pay = amt * (1.0 + .06 * months / 12.0) / months
	dip.treaties.append(t)
	_add_rel(sim, a, b, KINDS[kind].rel)
	return t


## the player proposes: signed or refused at once (the reply of the other government)
static func act_propose(sim: Variant, to: int, kind: String, months: int, terms: Dictionary = {}) -> Dictionary:
	var me: int = int(sim.CO.pol.me)
	var p := chance(sim, me, to, kind, terms)
	var R := Mulberry.new((sim.seed_value * 13 + int(sim.CO.pol.month) * 977 + to * 31 + kind.length()) & 0xFFFFFFFF)
	if p <= 0 or R.next() > p:
		_add_rel(sim, me, to, -2)
		return {"tone": "warn", "t": "%s відхилила пропозицію" % sim.states[to].name, "d": KINDS[kind].n}
	make(sim, me, to, kind, months, terms)
	PolEvents.feed(sim, "dip", "good", KINDS[kind].ic, "%s і %s підписали: %s" % [sim.states[me].name, sim.states[to].name, KINDS[kind].n.to_lower()], KINDS[kind].d)
	return {"tone": "good", "t": "Підписано: %s" % KINDS[kind].n, "d": "%s · %d міс." % [sim.states[to].name, months]}


## broken by the player before its term: the other side is offended and every state trusts less
static func act_break(sim: Variant, id: int) -> Dictionary:
	var dip: Dictionary = sim.CO.pol.dip
	var me: int = int(sim.CO.pol.me)
	for t in dip.treaties:
		if t.id == id:
			var other: int = t.b if t.a == me else t.a
			var K: Dictionary = KINDS[t.kind]
			dip.treaties.erase(t)
			_add_rel(sim, me, other, -K.breach * 1.5)
			dip.trust[str(me)] = clampf(trust(sim, me) - K.breach * .6, 0, 100)
			dip.broken += 1
			if t.kind == "loan" and t.a == me:   # a loan walked away from: the rest is owed at once
				var left: float = t.terms.pay * maxi(0, t.until - int(sim.CO.pol.month))
				Polity.of(sim, me).treasury -= left
			PolEvents.feed(sim, "dip", "bad", "alert", "%s розірвала договір із %s: %s" % [sim.states[me].name, sim.states[other].name, K.n.to_lower()])
			return {"tone": "bad", "t": "Договір розірвано", "d": "Довіра до вас упала: %d" % int(trust(sim, me))}
	return {}


## a treaty broken by a (a war declared, an ally left alone): the other side offended, the world trusts a less
static func breach(sim: Variant, a: int, b: int, kind: String) -> bool:
	var dip: Dictionary = sim.CO.pol.dip
	for t in dip.treaties:
		if t.kind == kind and ((t.a == a and t.b == b) or (t.a == b and t.b == a)):
			dip.treaties.erase(t)
			var K: Dictionary = KINDS[kind]
			_add_rel(sim, a, b, -K.breach * 1.5)
			dip.trust[str(a)] = clampf(trust(sim, a) - K.breach * .6, 0, 100)
			if a == int(sim.CO.pol.me):
				dip.broken += 1
			PolEvents.feed(sim, "dip", "bad", "alert", "%s розірвала договір із %s: %s" % [sim.states[a].name, sim.states[b].name, K.n.to_lower()])
			return true
	return false


static func act_offer(sim: Variant, id: int, yes: bool) -> Dictionary:
	var dip: Dictionary = sim.CO.pol.dip
	for o in dip.offers:
		if o.id == id:
			dip.offers.erase(o)
			if yes:
				make(sim, o.a, o.b, o.kind, o.months, o.terms)
				return {"tone": "good", "t": "Підписано: %s" % KINDS[o.kind].n, "d": sim.states[o.from].name}
			_add_rel(sim, o.from, int(sim.CO.pol.me), -4)
			return {"tone": "", "t": "Пропозицію відхилено", "d": sim.states[o.from].name}
	return {}


# ====================================================================== the month
static func month(sim: Variant) -> void:
	if not sim.CO.pol.has("dip"):
		return
	var P: Dictionary = sim.CO.pol
	var dip: Dictionary = P.dip
	var m: int = int(P.month)
	var R := Mulberry.new((sim.seed_value * 101 + m * 7919) & 0xFFFFFFFF)
	# the treaties work, and end at their term
	for t in dip.treaties.duplicate():
		var A: Dictionary = Polity.of(sim, t.a)
		var B: Dictionary = Polity.of(sim, t.b)
		var f := fee(sim, t.kind, t.a, t.b)
		A.treasury -= f
		B.treasury -= f
		match t.kind:
			"science":
				A.tech += .25
				B.tech += .25
			"loan":
				A.treasury -= t.terms.pay
				B.treasury += t.terms.pay
			"energy", "resource":   # the delivery: from the supplier's (b) stock to the buyer (a) at the price fixed
				var g: String = t.terms.g
				var q: float = float(t.terms.get("q", 0.0))
				var EB: Dictionary = P.ec.st.get(str(t.b), {})
				var EA: Dictionary = P.ec.st.get(str(t.a), {})
				if EA.size() and EB.size():
					var got := minf(q, maxf(0.0, EB.stock[g]))
					EB.stock[g] -= got
					EA.stock[g] += got
					A.treasury -= got * t.terms.p / 1000.0
					B.treasury += got * t.terms.p / 1000.0
		_add_rel(sim, t.a, t.b, .4)
		if m >= int(t.until):
			dip.treaties.erase(t)
			if t.a == int(P.me) or t.b == int(P.me):
				PolEvents.feed(sim, "dip", "", KINDS[t.kind].ic, "Завершився термін: %s (%s)" % [KINDS[t.kind].n.to_lower(), sim.states[t.b if t.a == int(P.me) else t.a].name])
	# trust heals slowly
	for k in dip.trust:
		dip.trust[k] = minf(80.0, float(dip.trust[k]) + .4)
	# the world: now and then a state offers the player a treaty, and the others sign among themselves
	var me: int = int(P.me)
	var n: int = sim.states.size()
	if R.next() < .45:
		var who := int(R.next() * n)
		if who != me:
			var kind: String = ["nap", "fta", "science", "transit", "energy", "resource", "loan"][int(R.next() * 7)]
			var terms := {}
			if kind == "resource":
				terms = {"g": PolEcon.ORDER[int(R.next() * PolEcon.ORDER.size())], "q": 0.0}
			if kind == "loan":
				terms = {"amt": snappedf(Polity.of(sim, me).gdp * .01, .1)}
				kind = "loan" if R.next() < .5 else "fta"
			if kind == "energy" or kind == "resource":   # an offer to sell what it has over
				var g: String = terms.get("g", "energy")
				var ex: float = P.ec.st.get(str(who), {}).get("bal", {}).get(g, {}).get("ex", 0.0)
				terms.g = g
				terms.q = snappedf(ex * .5, .1)
				if terms.q <= 0:
					kind = "nap"
			if rel(sim, who, me) > -20 and not has_treaty(sim, me, who, kind) and dip.offers.size() < 6:
				# who is a and who b: the buyer of a delivery is a; the borrower of a loan is a (the player
				# borrows when short of money, lends otherwise)
				var a := who
				var b := me
				if kind == "energy" or kind == "resource" or (kind == "loan" and Polity.of(sim, me).treasury < 0):
					a = me
					b = who
				if kind != "loan" or Polity.of(sim, b).treasury > float(terms.amt) * 2:
					dip.offers.append({"id": dip.uid, "from": who, "kind": kind, "months": [12, 24, 36][int(R.next() * 3)], "terms": terms, "a": a, "b": b, "until": m + 2})
					dip.uid += 1
	dip.offers = dip.offers.filter(func(o): return int(o.until) >= m)
	for i in 3:   # the others among themselves
		var a := int(R.next() * n)
		var b := int(R.next() * n)
		if a == b or a == me or b == me:
			continue
		var kind: String = ["nap", "fta", "science", "transit"][int(R.next() * 4)]
		if R.next() < chance(sim, a, b, kind) * .5:
			make(sim, a, b, kind, 24)
			if R.next() < .3:
				PolEvents.feed(sim, "dip", "", KINDS[kind].ic, "%s і %s підписали: %s" % [sim.states[a].name, sim.states[b].name, KINDS[kind].n.to_lower()], KINDS[kind].d)
	_allies_month(sim, R)


# ====================================================================== alliances
## a bloc: {id, name, type, flag, leader, members, budget, fee (a share of each member's budget a year), votes, sanctions}
static func act_create(sim: Variant, name: String, type: String) -> Dictionary:
	var me: int = int(sim.CO.pol.me)
	if ally_of(sim, me) != null:
		return {"tone": "warn", "t": "Ви вже в альянсі", "d": "Спершу вийдіть з нього"}
	if name.strip_edges() == "":
		return {"tone": "warn", "t": "Потрібна назва", "d": ""}
	var A := _new_ally(sim, name.strip_edges(), type, me)
	return {"tone": "good", "t": "Створено альянс «%s»" % A.name, "d": "Запросіть інші держави: їхній вступ вирішить голосування"}


static func _new_ally(sim: Variant, name: String, type: String, leader: int) -> Dictionary:
	var dip: Dictionary = sim.CO.pol.dip
	var R := Mulberry.new((sim.seed_value + dip.uid * 131) & 0xFFFFFFFF)
	var pal := ["#2f5d8a", "#8a2f3f", "#2f8a5a", "#c9a227", "#5a2f8a", "#e8e8e8", "#1d1d1d", "#d2691e"]
	var A := {"id": dip.uid, "name": name, "type": type, "leader": leader, "members": [leader], "budget": 0.0, "fee": .01,
		"flag": {"cols": [], "type": int(R.next() * 6), "emblem": int(R.next() * 3) - 1},
		"votes": [], "sanctions": []}
	var i0 := int(R.next() * 8)   # three different colours
	var i1 := (i0 + 1 + int(R.next() * 7)) % 8
	var i2 := i0
	while i2 == i0 or i2 == i1:
		i2 = int(R.next() * 8)
	A.flag.cols = [pal[i0], pal[i1], pal[i2]]
	dip.uid += 1
	dip.allies.append(A)
	return A


static func ally_of(sim: Variant, cid: int) -> Variant:
	for A in sim.CO.pol.dip.allies:
		if A.members.has(cid):
			return A
	return null


static func ally(sim: Variant, id: int) -> Variant:
	for A in sim.CO.pol.dip.allies:
		if A.id == id:
			return A
	return null


## a vote opened: admitting or excluding a state, or sanctions on one (decided next month by the members)
static func act_vote_open(sim: Variant, aid: int, subj: String, target: int) -> Dictionary:
	var A: Variant = ally(sim, aid)
	if A == null:
		return {}
	if A.votes.any(func(v): return v.subj == subj and v.target == target):
		return {"tone": "warn", "t": "Голосування вже триває", "d": ""}
	var v := {"subj": subj, "target": target, "yes": [], "no": [], "abst": [], "until": int(sim.CO.pol.month)}   # decided at the next month
	A.votes.append(v)
	_ai_vote(sim, A, v)
	return {"tone": "", "t": "Голосування відкрито", "d": vote_name(sim, v)}


static func vote_name(sim: Variant, v: Dictionary) -> String:
	return {"join": "Прийняття до альянсу: %s", "kick": "Виключення з альянсу: %s", "sanction": "Санкції проти: %s"}[v.subj] % sim.states[v.target].name


static func act_vote(sim: Variant, aid: int, i: int, how: String) -> Dictionary:
	var A: Variant = ally(sim, aid)
	var me: int = int(sim.CO.pol.me)
	if A == null or i >= A.votes.size():
		return {}
	var v: Dictionary = A.votes[i]
	for k in ["yes", "no", "abst"]:
		v[k].erase(me)
	v[how].append(me)
	return {}


static func act_leave(sim: Variant) -> Dictionary:
	var me: int = int(sim.CO.pol.me)
	var A: Variant = ally_of(sim, me)
	if A == null:
		return {}
	A.members.erase(me)
	for m in A.members:
		_add_rel(sim, me, m, -10)
	if A.members.is_empty():
		sim.CO.pol.dip.allies.erase(A)
	elif A.leader == me:
		A.leader = A.members[0]
	return {"tone": "warn", "t": "Ви вийшли з альянсу «%s»" % A.name, "d": "Колишні союзники ображені"}


## the members vote by their relations with the state in question (the player votes himself)
static func _ai_vote(sim: Variant, A: Dictionary, v: Dictionary) -> void:
	var me: int = int(sim.CO.pol.me)
	for m in A.members:
		if m == me or v.yes.has(m) or v.no.has(m) or v.abst.has(m):
			continue
		var r := rel(sim, m, v.target)
		var x: float = r if v.subj == "join" else -r
		(v.yes if x > 10 else (v.no if x < -10 else v.abst)).append(m)


static func joint(sim: Variant, A: Dictionary) -> Dictionary:
	var gdp := 0.0
	var mil := 0.0
	for m in A.members:
		var S := Polity.of(sim, m)
		gdp += S.gdp
		mil += S.mil
	return {"gdp": gdp, "mil": mil}


## sanctioned by a bloc the player is in: no trade with that state (PolEcon reads it as an embargo)
static func sanctioned(sim: Variant) -> Array:
	if not sim.CO.pol.has("dip"):
		return []
	var A: Variant = ally_of(sim, int(sim.CO.pol.me))
	return A.sanctions if A != null else []


static func _allies_month(sim: Variant, R: Mulberry) -> void:
	var dip: Dictionary = sim.CO.pol.dip
	var m: int = int(sim.CO.pol.month)
	var me: int = int(sim.CO.pol.me)
	for c in sim.CO.pol.st:
		sim.CO.pol.st[c].dip_g = .05 * mini(4, partners(sim, int(c), "fta").size())   # free trade: a little growth
	for A in dip.allies:
		# the shared budget: each member's fee; the bloc's benefits by its kind
		for x in A.members:
			var S := Polity.of(sim, x)
			var f: float = Polity.budget(S) * A.fee / 12.0
			S.treasury -= f
			A.budget += f
			match A.type:
				"econ", "uni":
					S.dip_g += .15
				"sci":
					S.tech += .2
		# the votes decided at their term
		for v in A.votes.duplicate():
			_ai_vote(sim, A, v)
			if m >= int(v.until):
				A.votes.erase(v)
				var ok: bool = v.yes.size() > v.no.size()
				match v.subj:
					"join":
						if ok and ally_of(sim, v.target) == null:
							A.members.append(v.target)
					"kick":
						if ok:
							A.members.erase(v.target)
					"sanction":
						if ok and not A.sanctions.has(v.target):
							A.sanctions.append(v.target)
				if A.members.has(me) or v.target == me:
					PolEvents.feed(sim, "dip", "good" if ok else "", "flag", ("«%s»: %s — прийнято (%d за, %d проти, %d утрим.)" if ok else "«%s»: %s — відхилено (%d за, %d проти, %d утрим.)") % [A.name, vote_name(sim, v), v.yes.size(), v.no.size(), v.abst.size()])
		# a member that fell out with the others asks to leave; an outsider liked by them asks to join
		if R.next() < .25:
			var cand := int(R.next() * sim.states.size())
			if ally_of(sim, cand) == null and cand != me:
				var like := 0.0
				for x in A.members:
					like += rel(sim, x, cand)
				if like / A.members.size() > 15 and not A.votes.any(func(v): return v.target == cand):
					A.votes.append({"subj": "join", "target": cand, "yes": [], "no": [], "abst": [], "until": m})
	dip.allies = dip.allies.filter(func(A): return A.members.size() > 0)
	# like-minded states found their own blocs: two friends outside any, the kind by what they share
	if R.next() < .15 and dip.allies.size() < 6:
		var a := int(R.next() * sim.states.size())
		if a != me and ally_of(sim, a) == null:
			var best := -1
			for b in sim.states.size():
				if b != a and b != me and ally_of(sim, b) == null and rel(sim, a, b) > 25 and (best < 0 or rel(sim, a, b) > rel(sim, a, best)):
					best = b
			if best >= 0:
				var sa: String = Polity.of(sim, a).spec
				var type: String = {"tech": "sci", "energy": "energy", "ore": "econ", "agro": "econ", "ind": "econ"}.get(sa, "uni")
				if sim.states[a].ideol in ["aut", "jun"]:
					type = "mil"
				var names: Array = BLOC_NAMES[type]
				var A := _new_ally(sim, names[int(R.next() * names.size())], type, a)
				A.members.append(best)
				PolEvents.feed(sim, "dip", "", "flag", "%s і %s заснували альянс «%s»" % [sim.states[a].name, sim.states[best].name, A.name])
	# the balance: when one state grows too strong, its neighbours band together against it
	if R.next() < .15:
		var inf := []
		var tot := 0.0
		for c in sim.states.size():
			var x := float(Polity.influence(Polity.of(sim, c)))
			inf.append(x)
			tot += x
		var avg := tot / maxf(1.0, inf.size())
		var top := 0
		for c in inf.size():
			if inf[c] > inf[top]:
				top = c
		if inf[top] > avg * 2.2:
			var near: Array = Array(Polity.geo(sim)[top].neighbors).filter(func(x): return x != me and ally_of(sim, x) == null and rel(sim, x, top) < 10)
			if near.size() >= 2:
				var A := _new_ally(sim, "Союз проти %s" % sim.states[top].name, "mil", near[0])
				for x in near.slice(1):
					A.members.append(x)
				PolEvents.feed(sim, "dip", "warn", "swords", "Сусіди %s об'єдналися в «%s»: %d держав" % [sim.states[top].name, A.name, A.members.size()])
