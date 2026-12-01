class_name PolEvents
extends RefCounted
## «Держава», the world's events and its news. Most news comes out of the simulation itself (a war declared,
## a price that jumped, a treaty signed, a technology done — the modules write them here with their
## category); the events below happen to the countries, and the chance of most of them is the countries'
## own doing: a financial crisis comes with debt, protests with low stability, an epidemic with little spent on
## health, an earthquake in the mountains, a drought where farming is, a deposit found where geology is
## studied, an enterprise worn out and losing money goes bankrupt, a bloc whose members fell out breaks up,
## elections are lost by unpopular governments (and the new course changes the relations).
## The state: CO.pol.feed (the news, newest last) and CO.pol.shocks (a drought: plants of some goods idle).

const CATS := {"war": ["Війна", "swords"], "econ": ["Економіка", "chart"], "dip": ["Дипломатія", "handshake"], "tech": ["Технології", "atom"],
	"soc": ["Суспільство", "users"], "nat": ["Природа", "quake"]}
const FEED_MAX := 300


static func init(sim: Variant) -> void:
	sim.CO.pol.feed = []
	sim.CO.pol.shocks = []


## a piece of news: in the world's feed (by its category, with a line of what it means) and in the ticker
static func feed(sim: Variant, cat: String, tone: String, ic: String, text: String, sub: String = "") -> void:
	sim.co_news(tone, ic, text)
	if not sim.CO.has("pol"):
		return
	var P: Dictionary = sim.CO.pol
	if not P.has("feed"):
		P.feed = []
	P.feed.append({"m": int(P.month), "date": sim.date.duplicate(), "cat": cat, "tone": tone, "ic": ic, "t": text, "s": sub})
	if P.feed.size() > FEED_MAX:
		P.feed.pop_front()


## a drought and the like: the plants of these goods in that country work at k for a while
static func shock_k(sim: Variant, cid: String, g: String) -> float:
	var x := 1.0
	for s in sim.CO.pol.get("shocks", []):
		if s.cid == cid and s.g.has(g):
			x *= s.k
	return x


static func month(sim: Variant) -> void:
	if not sim.CO.pol.has("feed"):
		return
	var P: Dictionary = sim.CO.pol
	var m: int = int(P.month)
	var me := int(P.me)
	var R := Mulberry.new((sim.seed_value * 4447 + m * 6007) & 0xFFFFFFFF)
	P.shocks = P.shocks.filter(func(s): return int(s.until) > m)
	var G := Polity.geo(sim)
	for cid in P.st:
		var c := int(cid)
		if c == me:   # the player's country lives its own life, from nothing (PolProd)
			continue
		var S: Dictionary = P.st[cid]
		var nm: String = sim.states[c].name
		var E: Dictionary = P.ec.st.get(str(cid), {}) if P.has("ec") else {}
		# a drought: where the land is farmed (the more grain plants, the likelier it hurts)
		var farms := 0
		for e in E.get("ents", []):
			if PolEcon.ENT[e.t].out == "grain":
				farms += 1
		if farms > 0 and R.next() < .004 * (1.0 + farms * .3) and not _shocked(P, str(cid), "grain"):
			P.shocks.append({"cid": str(cid), "g": ["grain"], "k": .55, "until": m + 3})
			feed(sim, "nat", "bad" if c == me else "warn", "sun", "Посуха в державі %s: врожай зерна впаде майже вдвічі" % nm, "Три місяці поля даватимуть менше — ціни на зерно й продукти можуть зрости.")
		# an earthquake: in the mountains
		if R.next() < .025 * float(G[c].mount):
			var hit := 0
			for e in E.get("ents", []):
				if R.next() < .35:
					e.wear = minf(1.0, e.wear + .3)
					hit += 1
			S.gdp *= .99
			S.stab = maxf(5.0, S.stab - 4.0)
			feed(sim, "nat", "bad" if c == me else "warn", "quake", "Землетрус у державі %s" % nm, "Пошкоджено підприємств: %d. ВВП −1%%, стабільність падає." % hit)
		# a deposit found: where a resource is missing, likelier with geology
		var missing := []
		for i in S.dep.size():
			if S.dep[i] <= 0:
				missing.append(i)
		if missing.size() and R.next() < .0015 * (1.0 + PolTech.k(S, "disc")) * missing.size():
			var i: int = missing[int(R.next() * missing.size())]
			S.dep[i] = .5 + R.next() * .6
			var rn: String = Polity.D.RES[i].n
			feed(sim, "econ", "good" if c == me else "", "gem", "%s відкрила родовище: %s" % [nm, rn.to_lower()], "Тепер можна будувати видобувні підприємства: менше залежності від імпорту.")
		# a financial crisis: when the debt has grown past the economy
		if S.debt > S.gdp * .9 and R.next() < .12:
			S.gdp *= .97
			S.unemp += 3.0
			S.stab = maxf(5.0, S.stab - 6.0)
			S.debt *= .9   # a part written off, paid for by the fall
			feed(sim, "econ", "bad" if c == me else "warn", "chart", "Фінансова криза в державі %s" % nm, "Борг сягнув %d%% ВВП: економіка впала на 3%%, безробіття зросло." % int(S.debt / S.gdp * 100))
		# an epidemic: likelier where little goes on health
		var med: float = S.alloc.get("med", .15)
		if R.next() < .0015 * (1.0 + maxf(0.0, .15 - med) * 30.0):
			S.gdp *= .99
			S.stab = maxf(5.0, S.stab - 5.0)
			feed(sim, "soc", "bad" if c == me else "warn", "virus", "Епідемія в державі %s" % nm, "Лікарні переповнені: стабільність і економіка падають. Видатки на медицину знижують ризик.")
		# a bankruptcy: a worn plant losing money
		for e in E.get("ents", []).duplicate():
			if e.wear > .7 and e.profit < 0 and R.next() < .15:
				E.ents.erase(e)
				if c == me:
					feed(sim, "econ", "bad", "factory", "Збанкрутувало підприємство: %s" % PolEcon.ENT[e.t].n, "Зношене й збиткове — закрилося. Ремонтуйте підприємства вчасно.")
				break
		# protests and, when the state is falling apart, a change of power
		if S.stab < 25 and R.next() < .3:
			S.corr = minf(70.0, S.corr + 1.5)
			S.gdp *= .995
			if S.stab < 15 and R.next() < .35:
				_new_power(sim, c, R, true)
			else:
				feed(sim, "soc", "bad" if c == me else "warn", "users", "Масові протести в державі %s" % nm, "Стабільність %d%%: люди вийшли на вулиці. Корупція росте, економіка гальмує." % int(S.stab))
		# elections: where the government is chosen
		var st: Dictionary = sim.states[c]
		if st.ideol in ["dem", "soc", "con", "tec"]:
			st.election_in = int(st.election_in) - 1
			if int(st.election_in) <= 0:
				st.election_in = 48
				var keep: float = .25 + S.stab / 100.0 + S.growth / 20.0 - S.unemp / 50.0
				if R.next() < keep:
					feed(sim, "soc", "", "check", "Вибори в державі %s: влада зберегла посади" % nm, "%s: %s лишається на посаді." % [st.title, st.leader])
				else:
					_new_power(sim, c, R, false)
	_blocs(sim)


static func _shocked(P: Dictionary, cid: String, g: String) -> bool:
	return P.shocks.any(func(s): return s.cid == cid and s.g.has(g))


## a new government: by elections (a near course) or a fall of the old one (any course); the relations change
static func _new_power(sim: Variant, c: int, R: Mulberry, fall: bool) -> void:
	var st: Dictionary = sim.states[c]
	var old: String = st.ideol
	var near: Array = PolDip.IDEOL_NEAR.get(old, ["dem"])
	var nid: String = near[int(R.next() * near.size())] if not fall else ["dem", "soc", "con", "aut", "jun", "tec"][int(R.next() * 6)]
	# a new leader: a first name and a surname from the world's names
	var n: int = sim.states.size()
	var a: String = String(sim.states[int(R.next() * n)].leader).get_slice(" ", 0)
	var b: String = String(sim.states[int(R.next() * n)].leader).get_slice(" ", 1)
	st.leader = "%s %s" % [a, b]
	st.ideol = nid
	var S := Polity.of(sim, c)
	S.stab = minf(98.0, S.stab + (12.0 if fall else 6.0))
	S.tax = Polity.TAX.get(nid, S.tax)
	# the relations follow the new course: closer to the like-minded, further from the others
	if sim.CO.pol.has("dip"):
		for x in n:
			if x == c:
				continue
			var xi: String = sim.states[x].ideol
			var was: float = 25.0 if xi == old else (10.0 if PolDip.IDEOL_NEAR.get(old, []).has(xi) else -12.0)
			var now: float = 25.0 if xi == nid else (10.0 if PolDip.IDEOL_NEAR.get(nid, []).has(xi) else -12.0)
			PolDip._add_rel(sim, c, x, now - was)
	var me := int(sim.CO.pol.me)
	var gov := Polity.gov(sim, c)
	if fall:
		feed(sim, "soc", "bad" if c == me else "warn", "siren", "Зміна влади в державі %s" % st.name, "Після протестів новий курс — %s, лідер — %s. Відносини зі світом змінюються." % [gov.to_lower(), st.leader])
	else:
		feed(sim, "soc", "", "check", "Вибори в державі %s: перемогла опозиція" % st.name, "Новий лідер — %s, курс — %s. Відносини зі світом змінюються." % [st.leader, gov.to_lower()])


## a bloc whose members fell out with one another breaks up
static func _blocs(sim: Variant) -> void:
	if not sim.CO.pol.has("dip"):
		return
	for A in sim.CO.pol.dip.allies.duplicate():
		if A.members.size() < 2:
			continue
		var s := 0.0
		var k := 0
		for i in A.members.size():
			for j in range(i + 1, A.members.size()):
				s += PolDip.rel(sim, A.members[i], A.members[j])
				k += 1
		if k > 0 and s / k < -10.0:
			sim.CO.pol.dip.allies.erase(A)
			feed(sim, "dip", "warn", "flag", "Альянс «%s» розпався" % A.name, "Його члени посварилися між собою: спільний бюджет і санкції скасовано.")
