class_name InfDip
extends RefCounted
## «Країна», the diplomacy and the trade: the relations between the states (by their ideologies, their borders,
## what they trade and what they did to each other), the trust the world has in each, four kinds of treaties,
## the blocs, the sanctions. The trade is not abstract: it goes along the lines — a network that crosses a
## border makes one market of both sides (InfSim), and every day InfFlow asks pass_ok whether a flow from a maker of one
## state to a user of another may go: a war or an embargo stops it, a ban on transit stops what goes along the
## banning state's lines; an embargo is got round through a third state's lines (the grey trade: dearer, the
## third state takes its cut) unless the sanctions are secondary. What crosses a border is the trade of both
## (td), the importer's duties go to its treasury (none between the partners of a trade treaty).

## the treaties: [name, icon, what it does]
const TR := {
	"trade": ["Торговельна угода", "trade", "Без мит між сторонами. Лінії можна вести через кордон на землю партнера."],
	"build": ["Право будівництва", "road", "Сторони прокладають лінії на землі одна одної."],
	"nap": ["Пакт про ненапад", "shield", "Зобов'язання не нападати одна на одну."],
	"alliance": ["Військовий союз", "swords", "Напад на одного — напад на обох. Лінії можна вести на землю союзника."]}
const TR_ORDER := ["trade", "build", "nap", "alliance"]
## the sanctions: [name, what it does]
const SANC := {
	"emb": ["Ембарго", "Жодної торгівлі: товари, енергія, вода й паливо між вами не ходять."],
	"res": ["Ембарго на ресурс", "Заборона продавати їм один ресурс."],
	"transit": ["Заборона транзиту", "Їхні потоки не йдуть вашими лініями."],
	"freeze": ["Заморожування активів", "10% їхньої казни заморожено, доки санкцію не знято."]}
const DUTY := .06          # the duty on imports without a trade treaty
const GREY := .25          # the grey trade: what the third state takes, a share of the fare
const BLOC_NAMES := ["Північна ліга", "Співдружність морів", "Континентальний союз", "Ліга порядку", "Вільний ринок", "Союз рівнин", "Гірський пакт", "Південна співдружність"]
const IDEOL_NEAR := {"dem": ["soc", "con", "tec"], "soc": ["dem", "tec"], "con": ["dem", "mon"], "aut": ["jun"], "mon": ["con", "jun"], "tec": ["dem", "soc"], "jun": ["aut", "mon"]}


static func G(sim: Variant) -> Dictionary:
	return InfGov.of(sim)


static func _k(a: int, b: int) -> String:
	return "%d:%d" % [mini(a, b), maxi(a, b)]


static func init(sim: Variant) -> void:
	var g := G(sim)
	var n: int = sim.states.size()
	for a in n:
		g.trust[a] = 60.0
		for b in range(a + 1, n):
			g.rel[_k(a, b)] = affinity(sim, a, b)
	# neighbours on good terms trade from the start (their networks meet at the border as the bots build)
	for a in n:
		for b in Polity.geo(sim)[a].neighbors:
			if int(b) > a and rel(sim, a, int(b)) >= 4.0:
				sign_tr(sim, a, int(b), "trade")


## where two states' relations drift on their own: like minds closer, neighbours of other minds at odds
static func affinity(sim: Variant, a: int, b: int) -> float:
	var A: Dictionary = sim.states[a]
	var B: Dictionary = sim.states[b]
	var r := 0.0
	var ia := String(A.get("ideol", ""))
	var ib := String(B.get("ideol", ""))
	if ia == ib:
		r += 22.0
	elif IDEOL_NEAR.get(ia, []).has(ib):
		r += 8.0
	else:
		r -= 12.0
	if Polity.geo(sim)[a].neighbors.has(b):
		r += -14.0 if ia != ib else 6.0
	return r + float((int(sim.seed_value) * 7 + mini(a, b) * 31 + maxi(a, b) * 17) % 21 - 10)


static func rel(sim: Variant, a: int, b: int) -> float:
	if a == b:
		return 100.0
	return float(G(sim).rel.get(_k(a, b), 0.0))


static func add_rel(sim: Variant, a: int, b: int, x: float) -> void:
	if a == b:
		return
	var d: Dictionary = G(sim).rel
	d[_k(a, b)] = clampf(float(d.get(_k(a, b), 0.0)) + x, -100.0, 100.0)


static func trust(sim: Variant, c: int) -> float:
	return float(G(sim).trust.get(c, 60.0))


static func add_trust(sim: Variant, c: int, x: float) -> void:
	G(sim).trust[c] = clampf(trust(sim, c) + x, 0.0, 100.0)


# ====================================================================== the treaties
static func has_tr(sim: Variant, a: int, b: int, k: String) -> bool:
	for t in G(sim).get("tr", []):
		if t.k == k and ((int(t.a) == a and int(t.b) == b) or (int(t.a) == b and int(t.b) == a)):
			return true
	return false


static func treaties_of(sim: Variant, c: int) -> Array:
	return G(sim).tr.filter(func(t): return int(t.a) == c or int(t.b) == c)


static func partners(sim: Variant, c: int, k: String) -> Array:
	var out := []
	for t in G(sim).tr:
		if t.k == k and (int(t.a) == c or int(t.b) == c):
			out.append(int(t.b) if int(t.a) == c else int(t.a))
	return out


## may state c lay lines on the land of state h
static func build_right(sim: Variant, c: int, h: int) -> bool:
	if h < 0:
		return true
	if has_tr(sim, c, h, "trade") or has_tr(sim, c, h, "build") or has_tr(sim, c, h, "alliance"):
		return true
	var b: Variant = bloc_of(sim, c)
	return b != null and (b.mem as Array).has(h)


## how likely the other side signs
static func chance(sim: Variant, from: int, to: int, k: String) -> float:
	if has_tr(sim, from, to, k) or InfWar.at_war(sim, from, to):
		return 0.0
	var p: float = .4 + rel(sim, from, to) / 150.0 + (trust(sim, from) - 60.0) / 150.0
	var pers: String = String(InfGov.S(sim, to).get("pers", "trade"))
	match k:
		"trade":
			p += .2 if pers == "trade" else (-.3 if pers == "iso" else 0.0)
		"build":
			p -= .05 + (.25 if pers == "iso" else 0.0)
		"nap":
			p += .1 - (.15 if pers == "agr" else 0.0)
		"alliance":
			p -= .25
			if rel(sim, from, to) < 25:
				p -= .3
	if sanctions_by(sim, from, to).size() > 0:
		p -= .5
	return clampf(p, .02, .95)


static func sign_tr(sim: Variant, a: int, b: int, k: String) -> void:
	var g := G(sim)
	if has_tr(sim, a, b, k):
		return
	g.tr.append({"id": int(g.uid), "k": k, "a": a, "b": b, "since": int(g.m)})
	g.uid = int(g.uid) + 1
	add_rel(sim, a, b, 8.0)
	g.ver = int(g.ver) + 1


## the player proposes a treaty: the other side answers at once
static func act_propose(sim: Variant, to: int, k: String) -> Dictionary:
	var c0 := InfGov.me(sim)
	var p := chance(sim, c0, to, k)
	var R := Mulberry.new((int(sim.seed_value) * 131 + int(G(sim).m) * 7 + to * 17 + TR_ORDER.find(k)) & 0xFFFFFFFF)
	if R.next() < p:
		sign_tr(sim, c0, to, k)
		InfSim.news(sim, "up", "%s: %s підписано" % [InfGov.nm(sim, to), TR[k][0].to_lower()], c0)
		return {"tone": "good", "t": "Угоду підписано", "d": "%s з державою %s." % [TR[k][0], InfGov.nm(sim, to)]}
	add_rel(sim, c0, to, -2.0)
	return {"tone": "warn", "t": "Відмова", "d": "%s відхилила пропозицію (шанс був %d%%)." % [InfGov.nm(sim, to), roundi(p * 100.0)]}


## a treaty broken: its partner and the world trust the breaker less
static func act_break(sim: Variant, id: int, by: int = -1) -> Dictionary:
	var g := G(sim)
	if by < 0:
		by = InfGov.me(sim)
	for t in g.tr:
		if int(t.id) == id:
			g.tr.erase(t)
			var o: int = int(t.b) if int(t.a) == by else int(t.a)
			add_rel(sim, by, o, -25.0)
			add_trust(sim, by, -12.0)
			InfSim.news(sim, "bad", "%s розірвала з %s: %s" % [InfGov.nm(sim, by), InfGov.nm(sim, o), TR[t.k][0].to_lower()], by)
			g.ver = int(g.ver) + 1
			return {"tone": "warn", "t": "Угоду розірвано", "d": "Довіра до вас у світі впала."}
	return {}


## money given: the receiver likes it
static func act_aid(sim: Variant, to: int, amt: float) -> Dictionary:
	var c0 := InfGov.me(sim)
	if InfGov.cash(sim, c0) < amt:
		return {"tone": "warn", "t": "Бракує грошей", "d": ""}
	InfGov.add_cash(sim, c0, -amt)
	InfGov.add_cash(sim, to, amt)
	var x: float = clampf(amt / maxf(1.0, InfGov.revenue(sim, to)) * 25.0, 2.0, 25.0)
	add_rel(sim, c0, to, x)
	return {"tone": "good", "t": "Допомогу надано", "d": "Відносини з державою %s покращилися на %d." % [InfGov.nm(sim, to), roundi(x)]}


# ====================================================================== the blocs
static func bloc_of(sim: Variant, c: int) -> Variant:
	for b in G(sim).get("blocs", []):
		if (b.mem as Array).has(c):
			return b
	return null


static func make_bloc(sim: Variant, lead: int, mem: Array, name: String = "") -> Dictionary:
	var g := G(sim)
	for c in mem + [lead]:
		var o: Variant = bloc_of(sim, c)
		if o != null:
			o.mem.erase(c)
	var m: Array = [lead]
	for c in mem:
		if not m.has(c):
			m.append(c)
	if name == "":
		name = BLOC_NAMES[int(g.uid) % BLOC_NAMES.size()]
	var b := {"id": int(g.uid), "name": name, "lead": lead, "mem": m}
	g.uid = int(g.uid) + 1
	g.blocs.append(b)
	_blocs_clean(sim)
	g.ver = int(g.ver) + 1
	return b


static func _blocs_clean(sim: Variant) -> void:
	var g := G(sim)
	for b in g.blocs.duplicate():
		if (b.mem as Array).size() < 2:
			g.blocs.erase(b)
		elif not (b.mem as Array).has(int(b.lead)):
			b.lead = b.mem[0]


static func act_bloc_create(sim: Variant) -> Dictionary:
	var c0 := InfGov.me(sim)
	var mem := []
	for c in partners(sim, c0, "alliance") + partners(sim, c0, "trade"):
		if not mem.has(c) and rel(sim, c0, c) > 30:
			mem.append(c)
	if mem.is_empty():
		return {"tone": "warn", "t": "Ніхто не готовий", "d": "Для блоку потрібен хоча б один партнер (угода чи союз) з відносинами понад 30."}
	var b := make_bloc(sim, c0, mem)
	InfSim.news(sim, "up", "Створено блок «%s» на чолі з державою %s" % [b.name, InfGov.nm(sim, c0)], c0)
	return {"tone": "good", "t": "Блок «%s»" % b.name, "d": "Членів: %d." % (b.mem as Array).size()}


static func act_bloc_invite(sim: Variant, c: int) -> Dictionary:
	var c0 := InfGov.me(sim)
	var b: Variant = bloc_of(sim, c0)
	if b == null or int(b.lead) != c0:
		return {"tone": "warn", "t": "Ви не очолюєте блок", "d": ""}
	var p: float = clampf(.3 + rel(sim, c0, c) / 100.0 - (.3 if bloc_of(sim, c) != null else 0.0), .02, .9)
	var R := Mulberry.new((int(sim.seed_value) * 37 + int(G(sim).m) * 11 + c) & 0xFFFFFFFF)
	if R.next() < p:
		var o: Variant = bloc_of(sim, c)
		if o != null:
			o.mem.erase(c)
		b.mem.append(c)
		_blocs_clean(sim)
		return {"tone": "good", "t": "%s у блоці" % InfGov.nm(sim, c), "d": ""}
	return {"tone": "warn", "t": "Відмова", "d": "Шанс був %d%%." % roundi(p * 100.0)}


static func act_bloc_leave(sim: Variant) -> Dictionary:
	var c0 := InfGov.me(sim)
	var b: Variant = bloc_of(sim, c0)
	if b == null:
		return {}
	b.mem.erase(c0)
	for c in b.mem:
		add_rel(sim, c0, c, -10.0)
	_blocs_clean(sim)
	return {"tone": "", "t": "Ви вийшли з блоку", "d": ""}


# ====================================================================== the sanctions
static func sanctions_on(sim: Variant, c: int) -> Array:
	return G(sim).get("sanc", []).filter(func(s): return int(s.on) == c)


static func sanctions_by(sim: Variant, by: int, on: int) -> Array:
	return G(sim).get("sanc", []).filter(func(s): return int(s.by) == by and int(s.on) == on)


static func sanction(sim: Variant, by: int, on: int, k: String, r: String = "", sec: bool = false) -> Dictionary:
	var g := G(sim)
	for s in sanctions_by(sim, by, on):
		if s.k == k and String(s.r) == r:
			return s
	var s := {"id": int(g.uid), "by": by, "on": on, "k": k, "r": r, "sec": sec, "since": int(g.m), "frozen": 0.0}
	g.uid = int(g.uid) + 1
	if k == "freeze":
		var x: float = maxf(0.0, InfGov.cash(sim, on)) * .1
		InfGov.add_cash(sim, on, -x)
		s.frozen = x
	g.sanc.append(s)
	add_rel(sim, by, on, -20.0)
	g.ver = int(g.ver) + 1
	var what: String = SANC[k][0] + (" (%s)" % InfData.rn(r).to_lower() if r != "" else "")
	InfSim.news(sim, "bad", "%s запровадила проти %s: %s%s" % [InfGov.nm(sim, by), InfGov.nm(sim, on), what.to_lower(), " — вторинні санкції" if sec else ""], by)
	return s


static func lift(sim: Variant, id: int) -> void:
	var g := G(sim)
	for s in g.sanc:
		if int(s.id) == id:
			if s.k == "freeze":
				InfGov.add_cash(sim, int(s.on), float(s.frozen))
			g.sanc.erase(s)
			add_rel(sim, int(s.by), int(s.on), 8.0)
			g.ver = int(g.ver) + 1
			InfSim.news(sim, "up", "%s зняла санкції з %s: %s" % [InfGov.nm(sim, int(s.by)), InfGov.nm(sim, int(s.on)), String(SANC[s.k][0]).to_lower()], int(s.by))
			return


static func act_sanction(sim: Variant, on: int, k: String, r: String = "", sec: bool = false) -> Dictionary:
	var c0 := InfGov.me(sim)
	sanction(sim, c0, on, k, r, sec)
	for c in G(sim).st:   # the allies and the bloc may follow
		if c == c0 or c == on:
			continue
		var b: Variant = bloc_of(sim, c0)
		if (b != null and (b.mem as Array).has(c)) or has_tr(sim, c0, c, "alliance"):
			if rel(sim, c, on) < 20 and String(InfGov.S(sim, c).pers) != "iso":
				sanction(sim, c, on, k, r)
	return {"tone": "good", "t": "Санкції запроваджено", "d": "%s проти держави %s." % [SANC[k][0], InfGov.nm(sim, on)]}


static func act_lift(sim: Variant, id: int) -> Dictionary:
	lift(sim, id)
	return {"tone": "good", "t": "Санкції знято", "d": ""}


## does a sanction of `by` stop the goods of state a going to state b (either way for an embargo)
static func _stops(s: Dictionary, a: int, b: int, r: String) -> bool:
	var by: int = int(s.by)
	var on: int = int(s.on)
	match String(s.k):
		"emb":
			return (by == a and on == b) or (by == b and on == a)
		"res":
			return by == a and on == b and String(s.r) == r
	return false


## a flow of resource r from a maker of state a to a user of state b along the sides pth: -1 it goes, -2 it is
## stopped, a state's id: it goes as grey trade through that state's lines
static func pass_ok(sim: Variant, I: Dictionary, kind: String, r: String, a: int, b: int, pth: Array) -> int:
	var g: Dictionary = I.gov
	if not bool(g.get("busy", false)) or kind == "pass":
		return -1
	var hot: Dictionary = g.get("hot", {})
	if not hot.has(a) and not hot.has(b):
		return -1   # neither is in a war or under or behind a sanction: nothing on the way may stop it
	if a != b and InfWar.at_war(sim, a, b):
		return -2
	var stop: Variant = null
	if a != b:
		for s in g.sanc:
			if _stops(s, a, b, r):
				stop = s
				break
	var owners := {}
	for ek in pth:
		var o := InfGov.edge_owner(I, kind, String(ek))
		if o >= 0 and o != a and o != b:
			owners[o] = true
	for o in owners:   # a third state on the way: its ban on transit, its war with either side
		for s in g.sanc:
			if s.k == "transit" and int(s.by) == o and (int(s.on) == a or int(s.on) == b):
				return -2
		if InfWar.at_war(sim, o, a) or InfWar.at_war(sim, o, b):
			return -2
	if stop == null:
		return -1
	for o in owners:   # the embargo got round through a third state, unless the sanctions are secondary
		var ok := true
		for s in g.sanc:
			if int(s.on) == o and (s.sec or int(s.by) == int(stop.by)):
				ok = false
				break
		if ok and not (stop.sec):
			return o
	return -2


## the day's trade along the lines into the smoothed trade between the states
static func trade_day(sim: Variant, I: Dictionary, tdd: Dictionary) -> void:
	var g: Dictionary = I.gov
	var td: Dictionary = g.td
	for k in td.keys():
		td[k] = float(td[k]) * .9 + float(tdd.get(k, 0.0)) * .1
		if float(td[k]) < 1.0 and not tdd.has(k):
			td.erase(k)
	for k in tdd:
		if not td.has(k):
			td[k] = float(tdd[k]) * .1
	# the busy flag: anything that may stop a flow (InfFlow asks pass_ok only then), and the states it concerns
	g.busy = g.sanc.size() > 0 or g.wars.size() > 0
	var hot := {}
	for s in g.sanc:
		hot[int(s.by)] = true
		hot[int(s.on)] = true
	for w in g.wars:
		for c in w.sa + w.sb:
			hot[int(c)] = true
	g.hot = hot


## the trade a day between two states (both ways)
static func trade_with(sim: Variant, a: int, b: int) -> float:
	var td: Dictionary = G(sim).get("td", {})
	return float(td.get("%d>%d" % [a, b], 0.0)) + float(td.get("%d>%d" % [b, a], 0.0))


## a state's exports and imports a day
static func trade_of(sim: Variant, c: int) -> Array:
	var ex := 0.0
	var im := 0.0
	var pre := "%d>" % c
	var suf := ">%d" % c
	for k in G(sim).get("td", {}):
		if String(k).begins_with(pre):
			ex += float(G(sim).td[k])
		elif String(k).ends_with(suf):
			im += float(G(sim).td[k])
	return [ex, im]


## the importer's duty on what crossed today (none with a trade treaty, none in a bloc)
static func duty(sim: Variant, a: int, b: int) -> float:
	if has_tr(sim, a, b, "trade"):
		return 0.0
	var bl: Variant = bloc_of(sim, a)
	if bl != null and (bl.mem as Array).has(b):
		return 0.0
	return DUTY * (1.6 if String(InfGov.S(sim, b).get("pers", "")) == "iso" else 1.0)


# ====================================================================== the month
static func month(sim: Variant) -> void:
	var g := G(sim)
	var n: int = sim.states.size()
	# the relations drift to where the deeds put them
	for a in n:
		for b in range(a + 1, n):
			var t := affinity(sim, a, b)
			for tr in g.tr:
				if (int(tr.a) == a and int(tr.b) == b) or (int(tr.a) == b and int(tr.b) == a):
					t += 12.0 if tr.k == "alliance" else 6.0
			var ba: Variant = bloc_of(sim, a)
			if ba != null and (ba.mem as Array).has(b):
				t += 15.0
			if trade_with(sim, a, b) > 0:
				t += clampf(trade_with(sim, a, b) / 2e5, 2.0, 15.0)
			t -= 30.0 * (sanctions_by(sim, a, b).size() + sanctions_by(sim, b, a).size())
			if InfWar.at_war(sim, a, b):
				t -= 80.0
			var k := _k(a, b)
			g.rel[k] = clampf(float(g.rel.get(k, 0.0)) + (clampf(t, -100.0, 100.0) - float(g.rel.get(k, 0.0))) * .08, -100.0, 100.0)
	for c in g.trust:
		g.trust[c] = float(g.trust[c]) + (60.0 - float(g.trust[c])) * .03
	# the secondary sanctions: who trades with the sanctioned loses the sanctioner
	for s in g.sanc:
		if s.sec:
			for c in g.st:
				if c != int(s.by) and c != int(s.on) and trade_with(sim, c, int(s.on)) > 0:
					add_rel(sim, int(s.by), c, -4.0)
	_ai(sim)


## the bots' diplomacy: one step each a month at most
static func _ai(sim: Variant) -> void:
	var g := G(sim)
	var c0 := InfGov.me(sim)
	var R := Mulberry.new((int(sim.seed_value) * 4099 + int(g.m) * 271) & 0xFFFFFFFF)
	var geo := Polity.geo(sim)
	for c in g.st:
		if c == c0 or R.next() > .5:
			continue
		var X: Dictionary = g.st[c]
		var pers: String = String(X.pers)
		# lift what no longer has a reason; break what turned sour
		for s in g.sanc.filter(func(q): return int(q.by) == c):
			if rel(sim, c, int(s.on)) > -10 and not InfWar.at_war(sim, c, int(s.on)) and R.next() < .3:
				lift(sim, int(s.id))
		for t in treaties_of(sim, c):
			var o: int = int(t.b) if int(t.a) == c else int(t.a)
			if rel(sim, c, o) < -35 and R.next() < .25:
				act_break(sim, int(t.id), c)
				break
		var cand: Array = geo[c].neighbors.duplicate()
		for o in g.st:
			if trade_with(sim, c, o) > 0 and not cand.has(o):
				cand.append(o)
		if cand.is_empty():
			continue
		for _pick in 3:
			var o: int = cand[int(R.next() * cand.size())]
			if o == c:
				continue
			var r := rel(sim, c, o)
			# the client follows its patron
			if pers == "client" and int(X.patron) >= 0:
				for s in g.sanc:
					if int(s.by) == int(X.patron) and sanctions_by(sim, c, int(s.on)).is_empty() and int(s.on) != c:
						sanction(sim, c, int(s.on), String(s.k), String(s.r))
						break
			if pers == "ideo" and r < -45 and sanctions_by(sim, c, o).is_empty():
				var ex := _main_export(sim, o)
				sanction(sim, c, o, "emb" if r < -65 or ex == "" else "res", "" if r < -65 or ex == "" else ex, r < -70)
				continue
			if r < -55 and sanctions_by(sim, c, o).is_empty() and pers != "iso" and R.next() < .4:
				sanction(sim, c, o, "transit")
				continue
			# a treaty to propose
			var k := ""
			if r > (0.0 if pers == "trade" else 12.0) and not has_tr(sim, c, o, "trade") and pers != "iso":
				k = "trade"
			elif r > 25 and not has_tr(sim, c, o, "nap") and pers != "agr":
				k = "nap"
			elif r > 55 and not has_tr(sim, c, o, "alliance"):
				k = "alliance"
			if k != "":
				if o == c0:
					InfOps.offer(sim, c, k)
				elif R.next() < chance(sim, c, o, k):
					sign_tr(sim, c, o, k)
					if k == "alliance":
						InfSim.news(sim, "", "%s і %s уклали військовий союз" % [InfGov.nm(sim, c), InfGov.nm(sim, o)], c)
				continue
			# a bloc: of its partners
			if (pers == "ideo" or pers == "trade") and bloc_of(sim, c) == null:
				var mem := []
				for p in partners(sim, c, "trade") + partners(sim, c, "alliance"):
					if p != c0 and rel(sim, c, p) > 28 and bloc_of(sim, p) == null and not mem.has(p):
						mem.append(p)
				if mem.size() >= 2:
					var b := make_bloc(sim, c, mem)
					InfSim.news(sim, "", "Новий блок «%s» на чолі з державою %s: членів %d" % [b.name, InfGov.nm(sim, c), (b.mem as Array).size()], c)
			elif bloc_of(sim, c) != null and int(bloc_of(sim, c).lead) == c and bloc_of(sim, o) == null and r > 35 and o != c0 and (bloc_of(sim, c).mem as Array).size() < 8:
				bloc_of(sim, c).mem.append(o)


## what a state sells most across its borders
static func _main_export(sim: Variant, c: int) -> String:
	var I := InfWorld.of(sim)
	var best := ""
	var bv := 0.0
	for r in InfData.RES:
		if not InfSim.tradeable(r):
			continue
		var f := InfSim.flow(I, c, r)
		var v: float = (float(f[0]) - float(f[1])) * float(I.price.get(r, 0.0))
		if v > bv:
			bv = v
			best = r
	return best
