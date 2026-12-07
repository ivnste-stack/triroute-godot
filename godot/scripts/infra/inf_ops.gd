class_name InfOps
extends RefCounted
## «Країна», pressure without war and the world moving on its own. The operations against another state:
## intelligence (its army, money and mood seen as they are for half a year), sabotage on its lines, support for
## its opposition, a cyber attack on its networks — each may be found out, and then the target and the world
## like the doer less. The world's events: a failed harvest, an accident at a nuclear plant, the oil price
## collapsing, new reserves found, an epidemic, a wave of refugees. What wants the player's decision comes as a
## card (a bot's treaty offered, an ally attacked, a peace offered, refugees at the border, a neighbour asking
## for aid, the unions, a strong neighbour's demand): it waits a month, then the last choice is taken.

## the operations: [name, icon, what it does, $, the chance it is found out]
const OPS := {
	"spy": ["Розвідка", "eye", "Пів року бачите їхню армію, казну й настрої такими, як є.", 2e6, .1],
	"sab": ["Диверсія на лініях", "target", "Пошкоджує 2–3 їхні лінії на місяць-два.", 6e6, .35],
	"opp": ["Підтримка опозиції", "users", "Знижує їхню стабільність.", 8e6, .3],
	"cyber": ["Кібератака", "cyber", "Виводить з ладу частину їхнього зв'язку й енергомереж на три тижні.", 5e6, .25]}
const CARD_DAYS := 30


static func G(sim: Variant) -> Dictionary:
	return InfGov.of(sim)


# ====================================================================== the operations
static func act_op(sim: Variant, k: String, c: int) -> Dictionary:
	var c0 := InfGov.me(sim)
	var cost: float = float(OPS[k][3])
	if InfGov.cash(sim, c0) < cost:
		return {"tone": "warn", "t": "Бракує грошей", "d": "Потрібно %s" % Ui.usd(cost)}
	InfGov.add_cash(sim, c0, -cost)
	var R := Mulberry.new((int(sim.seed_value) * 919 + int(InfWorld.of(sim).day) * 53 + c * 7 + k.length()) & 0xFFFFFFFF)
	var d := op(sim, c0, k, c, R)
	return {"tone": "warn" if d[1] else "good", "t": String(OPS[k][0]) + (": викрито" if d[1] else ""), "d": String(d[0]) + (" Операцію викрито: відносини з ними й довіра світу впали." if d[1] else "")}


## an operation of state by against c: [what it did, found out]
static func op(sim: Variant, by: int, k: String, c: int, R: Mulberry) -> Array:
	var I := InfWorld.of(sim)
	var g := G(sim)
	var txt := ""
	match k:
		"spy":
			if by == InfGov.me(sim):
				g.intel[c] = int(I.day) + 180
			txt = "Розвідка доповідає про державу %s." % InfGov.nm(sim, c)
		"sab":
			var n := InfWar.strike(sim, c, "", 2, R)
			txt = "Пошкоджено об'єктів: %d." % n
		"opp":
			var X := InfGov.S(sim, c)
			X.unrest = float(X.unrest) + .08
			X.stab = maxf(0.0, float(X.stab) - .04)
			txt = "Опозиція в державі %s посилилася." % InfGov.nm(sim, c)
		"cyber":
			var n := InfWar.strike(sim, c, "net", 2, R) + InfWar.strike(sim, c, "power", 1, R)
			for kind in ["net", "power"]:   # a cyber attack is short
				for ek in g.dmg.get(kind, {}):
					g.dmg[kind][ek] = mini(int(g.dmg[kind][ek]), int(I.day) + 21)
			txt = "Уражено вузлів: %d." % n
	var found: bool = R.next() < float(OPS[k][4])
	if found:
		InfDip.add_rel(sim, by, c, -25.0)
		InfDip.add_trust(sim, by, -10.0)
		InfSim.news(sim, "bad", "Викрито: %s — операція «%s» проти держави %s" % [InfGov.nm(sim, by), OPS[k][0], InfGov.nm(sim, c)], by)
	elif c == InfGov.me(sim) and k != "spy":
		InfSim.news(sim, "bad", "Невідомі провели проти нас операцію: %s" % String(OPS[k][0]).to_lower(), c)
	return [txt, found]


# ====================================================================== the cards
static func card(sim: Variant, c: Dictionary) -> void:
	var g := G(sim)
	c.id = int(g.uid)
	g.uid = int(g.uid) + 1
	c.until = int(InfWorld.of(sim).day) + CARD_DAYS
	g.cards.append(c)
	g.ver = int(g.ver) + 1


static func has_card(sim: Variant, k: String, w: int = -1) -> bool:
	for c in G(sim).cards:
		if c.k == k and (w < 0 or int(c.get("w", -1)) == w):
			return true
	return false


## a bot offers the player a treaty
static func offer(sim: Variant, c: int, k: String) -> void:
	for x in G(sim).cards:
		if x.k == "offer" and int(x.c) == c:
			return
	card(sim, {"k": "offer", "c": c, "tk": k, "t": "%s пропонує: %s" % [InfGov.nm(sim, c), String(InfDip.TR[k][0]).to_lower()], "d": InfDip.TR[k][2],
		"opts": [["Підписати", "yes"], ["Відхилити", "no"]]})


## a choice taken: its effect
static func act_card(sim: Variant, id: int, i: int) -> Dictionary:
	var g := G(sim)
	var cd: Variant = null
	for x in g.cards:
		if int(x.id) == id:
			cd = x
	if cd == null:
		return {}
	g.cards.erase(cd)
	g.ver = int(g.ver) + 1
	var key: String = String(cd.opts[clampi(i, 0, cd.opts.size() - 1)][1])
	var c0 := InfGov.me(sim)
	var c: int = int(cd.get("c", -1))
	match String(cd.k):
		"offer":
			if key == "yes":
				InfDip.sign_tr(sim, c0, c, String(cd.tk))
				return {"tone": "good", "t": "Підписано", "d": "%s з державою %s." % [InfDip.TR[cd.tk][0], InfGov.nm(sim, c)]}
			InfDip.add_rel(sim, c0, c, -3.0)
		"deal":
			if key == "yes":
				var buy: bool = bool(cd.buy)
				var s: int = c if buy else c0
				var b: int = c0 if buy else c
				if InfTrade.reach_with(sim, c0, c).has(InfSim.net_of(String(cd.r))):
					InfTrade.sign_deal(sim, s, b, String(cd.r), float(cd.q), float(cd.p), int(cd.m))
					return {"tone": "good", "t": "Угоду підписано", "d": "%s з державою %s на %d міс." % [InfData.rn(cd.r), InfGov.nm(sim, c), int(cd.m)]}
				return {"tone": "warn", "t": "Не вийшло", "d": "Пункт на кордоні з державою %s закрито." % InfGov.nm(sim, c)}
			InfDip.add_rel(sim, c0, c, -1.0)
		"ally_war":
			if key == "join":
				var w: Variant = InfWar.war(sim, int(cd.w))
				if w != null:
					InfWar.join(sim, int(cd.w), "b" if w.sb.has(c) else "a")
					return {"tone": "warn", "t": "Ви у війні", "d": "На боці держави %s." % InfGov.nm(sim, c)}
			else:
				for t in InfDip.treaties_of(sim, c0):
					if t.k == "alliance" and (int(t.a) == c or int(t.b) == c):
						InfDip.act_break(sim, int(t.id))
						break
		"peace":
			var w: Variant = InfWar.war(sim, int(cd.w))
			if w != null and key != "no":
				InfWar.end(sim, w, key)
				return {"tone": "good", "t": "Мир", "d": ""}
		"refugees":
			if key == "accept":
				InfGov._receive(sim, c0, float(cd.n))
				var X := InfGov.S(sim, c0)
				X.stab = maxf(0.0, float(X.stab) - .03)
				InfDip.add_trust(sim, c0, 6.0)
			else:
				InfDip.add_trust(sim, c0, -5.0)
				InfDip.add_rel(sim, c0, c, -6.0)
		"aid":
			if key == "give":
				return InfDip.act_aid(sim, c, float(cd.amt))
			InfDip.add_rel(sim, c0, c, -5.0)
		"union":
			var X := InfGov.S(sim, c0)
			if key == "pay":
				if InfGov.cash(sim, c0) >= float(cd.amt):
					InfGov.add_cash(sim, c0, -float(cd.amt))
					X.stab = minf(1.0, float(X.stab) + .05)
			else:
				X.stab = maxf(0.0, float(X.stab) - .05)
				var I := InfWorld.of(sim)
				for e in I.ents.filter(func(e): return int(e.cid) == c0).slice(0, 6):
					e.hold = int(I.day) + 7
		"demand":
			if key == "cede":
				var t: Array = cd.tris
				for x in t:
					g.ann[int(x)] = c
				g.wver = int(g.wver) + 1
				InfWar.sync(sim)
				InfDip.add_rel(sim, c0, c, 20.0)
				return {"tone": "warn", "t": "Землі віддано", "d": "%d трикутників відійшли державі %s." % [t.size(), InfGov.nm(sim, c)]}
			InfDip.add_rel(sim, c0, c, -15.0)
			InfGov.S(sim, c).cool = 0   # it may march now
	return {"tone": "", "t": "Рішення прийнято", "d": ""}


# ====================================================================== the day and the month
static func day(sim: Variant) -> void:
	var g := G(sim)
	var I := InfWorld.of(sim)
	var d: int = int(I.day)
	for cd in g.cards.duplicate():
		if int(cd.until) <= d:
			act_card(sim, int(cd.id), (cd.opts as Array).size() - 1)
	for e in I.ents:   # a harvest failed, reserves found: the capacity back to what it was
		if e.has("evc") and int(e.evc[0]) <= d:
			e.cap = float(e.evc[1])
			e.erase("evc")


static func month(sim: Variant) -> void:
	var g := G(sim)
	var I := InfWorld.of(sim)
	var R := Mulberry.new((int(sim.seed_value) * 2711 + int(g.m) * 613) & 0xFFFFFFFF)
	var n: int = sim.states.size()
	var c0 := InfGov.me(sim)
	# the bots' operations against those they hate or fight
	for c in g.st:
		if c == c0 or R.next() > .12:
			continue
		var foe := -1
		for w in InfWar.wars_of(sim, c):
			foe = int(w.b) if w.sa.has(c) else int(w.a)
		if foe < 0:
			for o in Polity.geo(sim)[c].neighbors:
				if InfDip.rel(sim, c, o) < -55:
					foe = o
		if foe >= 0 and foe != c:
			var ks: Array = OPS.keys()
			op(sim, c, ks[int(R.next() * ks.size())], foe, R)
	# an event of the world, now and then
	if R.next() < .45:
		_event(sim, I, R, int(R.next() * n))
	# the player's cards
	var X := InfGov.S(sim, c0)
	if float(X.stab) < .55 and R.next() < .15 and not has_card(sim, "union"):
		var amt: float = InfGov.revenue(sim, c0) * .15
		card(sim, {"k": "union", "c": c0, "amt": amt, "t": "Профспілки вимагають підвищення зарплат", "d": "Інакше — страйки на заводах. Підвищення коштуватиме %s." % Ui.usd(amt),
			"opts": [["Підвищити", "pay"], ["Відмовити", "no"]]})
	var geo := Polity.geo(sim)
	for o in geo[c0].neighbors:
		if not g.st.has(o):
			continue
		var Y: Dictionary = g.st[o]
		if float(Y.stab) < .35 and InfDip.rel(sim, c0, o) > 0 and R.next() < .2 and not has_card(sim, "aid"):
			var amt: float = InfGov.revenue(sim, o) * .5 + 2e6
			card(sim, {"k": "aid", "c": o, "amt": amt, "t": "%s просить допомоги" % InfGov.nm(sim, o), "d": "Криза: їм бракує грошей на зарплати й ліки. Допомога — %s." % Ui.usd(amt),
				"opts": [["Допомогти", "give"], ["Відмовити", "no"]]})
		if String(Y.pers) == "agr" and InfGov.power(sim, o) > InfGov.power(sim, c0) * 1.3 and InfDip.rel(sim, c0, o) < -10 and R.next() < .08 and not has_card(sim, "demand") and not InfWar.at_war(sim, o, c0):
			var tr: Array = InfWar._target(sim, o, c0)
			tr = tr.slice(0, mini(tr.size(), 14))
			if not tr.is_empty():
				card(sim, {"k": "demand", "c": o, "tris": tr, "t": "%s вимагає прикордонних земель" % InfGov.nm(sim, o), "d": "Ультиматум: віддати %d трикутників на кордоні. Відмова — ризик війни." % tr.size(),
					"opts": [["Поступитися", "cede"], ["Відмовити", "refuse"]]})


## one of the world's events in state c
static func _event(sim: Variant, I: Dictionary, R: Mulberry, c: int) -> void:
	var g := G(sim)
	var d: int = int(I.day)
	var c0 := InfGov.me(sim)
	var x := R.next()
	if x < .2:   # a failed harvest
		var n := 0
		for e in I.ents:
			if int(e.cid) == c and (e.k == "grain_farm" or e.k == "veg_farm" or e.k == "fiber_farm") and not e.has("evc"):
				e.evc = [d + 90, float(e.cap)]
				e.cap = float(e.cap) * .5
				n += 1
		if n > 0:
			InfSim.news(sim, "bad", "Неврожай у державі %s: ферми дадуть удвічі менше" % InfGov.nm(sim, c), c)
	elif x < .3:   # an accident at a nuclear plant
		var np: Array = I.ents.filter(func(e): return e.k == "npp" and int(e.cid) == c)
		if np.is_empty():
			return
		var e: Dictionary = np[int(R.next() * np.size())]
		e.hold = d + 180
		for ct in I.cities:
			if InfWorld.dist_km(float(ct.x), float(ct.z), float(e.x), float(e.z)) < 150:
				ct.pol = minf(1.0, float(ct.pol) + .3)
		var X := InfGov.S(sim, c)
		X.stab = maxf(0.0, float(X.stab) - .08)
		InfSim.news(sim, "bad", "Аварія на АЕС у державі %s: станцію зупинено на пів року" % InfGov.nm(sim, c), c)
	elif x < .45:   # the oil price collapses
		I.price["oil"] = float(I.price.get("oil", 1.0)) * .55
		I.price["gas"] = float(I.price.get("gas", 1.0)) * .8
		InfSim.news(sim, "bad", "Обвал цін на нафту: барель подешевшав майже вдвічі", -1)
	elif x < .6:   # new reserves
		var ms: Array = I.ents.filter(func(e): return int(e.cid) == c and (e.k.ends_with("_mine") or e.k.ends_with("_q") or e.k == "oil_well" or e.k == "gas_field") and not e.has("evc"))
		if ms.is_empty():
			return
		var e: Dictionary = ms[int(R.next() * ms.size())]
		e.evc = [d + 720, float(e.cap)]
		e.cap = float(e.cap) * 1.6
		InfSim.news(sim, "up", "%s: розвідано нові запаси — %s дасть на 60%% більше" % [InfGov.nm(sim, c), InfData.FAC[e.k].n], c)
	elif x < .75:   # an epidemic
		for ct in I.cities:
			if int(ct.cid) == c:
				ct.health = maxf(0.0, float(ct.health) - .25)
		var X := InfGov.S(sim, c)
		X.stab = maxf(0.0, float(X.stab) - .05)
		InfSim.news(sim, "bad", "Епідемія в державі %s" % InfGov.nm(sim, c), c)
	else:   # refugees: from a troubled state to its best neighbour
		var src := -1
		for s in g.st:
			if float(g.st[s].stab) < .3 or InfWar.at_war_any(sim, s):
				src = s
				break
		if src < 0:
			return
		var best := -1
		for b in Polity.geo(sim)[src].neighbors:
			if g.st.has(b) and not InfWar.at_war(sim, b, src) and (best < 0 or InfGov.life(sim, b) > InfGov.life(sim, best)):
				best = b
		if best < 0:
			return
		var np: float = InfGov.pop(sim, src) * .02
		if best == c0:
			if not has_card(sim, "refugees"):
				card(sim, {"k": "refugees", "c": src, "n": np, "t": "Біженці з держави %s" % InfGov.nm(sim, src), "d": "На кордоні %s. Прийняти — більше людей і довіри світу, але навантаження на міста." % Ui.people(np),
					"opts": [["Прийняти", "accept"], ["Закрити кордон", "close"]]})
		else:
			InfGov._receive(sim, best, np)
			InfSim.news(sim, "", "Хвиля біженців: %s з держави %s до держави %s" % [Ui.people(np), InfGov.nm(sim, src), InfGov.nm(sim, best)], best)
		for ct in I.cities:
			if int(ct.cid) == src:
				ct.pop = float(ct.pop) * .98
