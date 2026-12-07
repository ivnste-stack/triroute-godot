class_name InfWar
extends RefCounted
## «Країна», the wars — kept simple: an army is its soldiers (InfGov: their number, the country's
## development for their equipment, the supply of fuel and food its networks bring, the people's mood).
## A war has two sides (each with the allies that came in) and a goal: the defender's land along the border.
## The front is where the triangles one side holds touch the other's; every month the stronger side takes
## triangles along it (occupation: the holder changes, the owner does not), both lose soldiers and grow weary,
## and both strike at the other's networks — lines and plants out of work for weeks. The towns and the works on
## occupied land work for the occupier (their state changes; their people do not like it). Peace: the status
## quo (the occupied land given back), or the occupied land annexed by the side that holds it.

const DEPTH := 10          # the goal: the defender's land this many triangles deep from the border
const STRIKE_COST := 5e6   # the player's strike at the enemy's networks
const MAX_WARS := 3        # the bots start no war while this many go on


static func G(sim: Variant) -> Dictionary:
	return InfGov.of(sim)


static func at_war(sim: Variant, a: int, b: int) -> bool:
	if a == b:
		return false
	for w in G(sim).get("wars", []):
		if (w.sa.has(a) and w.sb.has(b)) or (w.sa.has(b) and w.sb.has(a)):
			return true
	return false


static func at_war_any(sim: Variant, c: int) -> bool:
	for w in G(sim).get("wars", []):
		if w.sa.has(c) or w.sb.has(c):
			return true
	return false


static func wars_of(sim: Variant, c: int) -> Array:
	return G(sim).get("wars", []).filter(func(w): return w.sa.has(c) or w.sb.has(c))


static func war(sim: Variant, id: int) -> Variant:
	for w in G(sim).wars:
		if int(w.id) == id:
			return w
	return null


## the share of a state's own land another holds
static func occupied_share(sim: Variant, c: int) -> float:
	var g := G(sim)
	var n := 0
	for t in g.occ:
		if InfGov.owner(sim, int(t)) == c:
			n += 1
	var tot: int = (InfGov.tris_by(sim).get(c, PackedInt32Array()) as PackedInt32Array).size()
	return float(n) / maxf(1.0, float(tot))


## the triangles of these states (by the world) and every one annexed or occupied
static func _cells(sim: Variant, states: Dictionary) -> Array:
	var by := InfGov.tris_by(sim)
	var g := G(sim)
	var out := {}
	for c in states:
		for t in by.get(c, PackedInt32Array()):
			out[t] = true
	for t in g.ann:
		out[int(t)] = true
	for t in g.occ:
		out[int(t)] = true
	return out.keys()


## the front: the triangles of each side touching the other's
static func front(sim: Variant, la: Dictionary, lb: Dictionary) -> Dictionary:
	var sql: PackedInt32Array = sim.world_d.sql
	var N := PolWar.nb(sim)
	var fa := {}
	var fb := {}
	var both := la.duplicate()
	both.merge(lb)
	for t in _cells(sim, both):
		if not la.has(InfGov.ctrl(sim, t)):
			continue
		for k in 3:
			var x := N[t * 3 + k]
			if x >= 0 and sql[x] >= 0 and lb.has(InfGov.ctrl(sim, x)):
				fa[t] = true
				fb[x] = true
	return {"fa": fa, "fb": fb}


static func _side(w: Dictionary, s: String) -> Dictionary:
	var out := {}
	for c in (w.sa if s == "a" else w.sb):
		out[int(c)] = true
	return out


## the goal: the defender's land up to DEPTH triangles from where the attacker's touches it
static func _target(sim: Variant, a: int, b: int) -> Array:
	var f := front(sim, {a: true}, {b: true})
	var sql: PackedInt32Array = sim.world_d.sql
	var N := PolWar.nb(sim)
	var seen := {}
	var q: Array = f.fb.keys()
	for t in q:
		seen[t] = 0
	var i := 0
	while i < q.size():
		var t: int = q[i]
		i += 1
		if int(seen[t]) >= DEPTH:
			continue
		for k in 3:
			var x := N[t * 3 + k]
			if x >= 0 and sql[x] >= 0 and not seen.has(x) and InfGov.ctrl(sim, x) == b:
				seen[x] = int(seen[t]) + 1
				q.append(x)
	return seen.keys()


static func has_front(sim: Variant, a: int, b: int) -> bool:
	return not front(sim, {a: true}, {b: true}).fb.is_empty()


## who comes in on a side: its allies and the members of its bloc that like it
static func _allies(sim: Variant, c: int, foe: int) -> Array:
	var out := []
	var cand: Array = InfDip.partners(sim, c, "alliance")
	var b: Variant = InfDip.bloc_of(sim, c)
	if b != null:
		for x in b.mem:
			if not cand.has(x):
				cand.append(x)
	for x in cand:
		if x != c and x != foe and not at_war(sim, x, c) and InfDip.rel(sim, x, foe) < 40 and InfDip.rel(sim, x, c) > 15:
			out.append(x)
	return out


## a war begins: the allies called in (the player asked by a card), the world's opinion of the attacker
static func declare(sim: Variant, a: int, b: int) -> Dictionary:
	var g := G(sim)
	var c0 := InfGov.me(sim)
	var w := {"id": int(g.uid), "a": a, "b": b, "sa": [a], "sb": [b], "since": int(g.m), "target": _target(sim, a, b), "last": {}, "mom": 0.0}
	g.uid = int(g.uid) + 1
	for x in _allies(sim, b, a):
		if x == c0:
			InfOps.card(sim, {"k": "ally_war", "c": b, "w": int(w.id), "t": "Союзника атаковано", "d": "%s напала на вашого союзника — державу %s. Вступити у війну?" % [InfGov.nm(sim, a), InfGov.nm(sim, b)],
				"opts": [["Вступити у війну", "join"], ["Відмовитися (союз розірвано)", "refuse"]]})
		else:
			w.sb.append(x)
	for x in _allies(sim, a, b):
		if x != c0 and String(InfGov.S(sim, x).pers) != "iso":
			w.sa.append(x)
	if InfDip.has_tr(sim, a, b, "nap"):
		for t in InfDip.treaties_of(sim, a):
			if t.k == "nap" and (int(t.a) == b or int(t.b) == b):
				InfDip.act_break(sim, int(t.id), a)
				break
	for t in InfDip.treaties_of(sim, a).duplicate():   # what tied them goes
		if int(t.a) == b or int(t.b) == b:
			g.tr.erase(t)
	for c in g.st:
		if c != a:
			InfDip.add_rel(sim, a, c, -8.0)
	InfDip.add_trust(sim, a, -10.0)
	g.wars.append(w)
	g.busy = true
	g.ver = int(g.ver) + 1
	InfSim.news(sim, "bad", "Війна: %s напала на державу %s" % [InfGov.nm(sim, a), InfGov.nm(sim, b)], a)
	return w


static func act_declare(sim: Variant, b: int) -> Dictionary:
	var c0 := InfGov.me(sim)
	if at_war(sim, c0, b):
		return {"tone": "warn", "t": "Уже воюєте", "d": ""}
	if not has_front(sim, c0, b):
		return {"tone": "warn", "t": "Немає спільного кордону", "d": "Воювати можна лише з тим, чия земля межує з вашою."}
	var w := declare(sim, c0, b)
	return {"tone": "warn", "t": "Війну оголошено", "d": "Мета — прикордонні землі держави %s (%d трикутників). На боці супротивника: %d." % [InfGov.nm(sim, b), (w.target as Array).size(), (w.sb as Array).size()]}


## the player joins a war on a side
static func join(sim: Variant, wid: int, side: String) -> void:
	var w: Variant = war(sim, wid)
	var c0 := InfGov.me(sim)
	if w != null and not w.sa.has(c0) and not w.sb.has(c0):
		(w.sa if side == "a" else w.sb).append(c0)
		G(sim).ver = int(G(sim).ver) + 1


# ====================================================================== the month
static func month(sim: Variant) -> void:
	var g := G(sim)
	var R := Mulberry.new((int(sim.seed_value) * 6133 + int(g.m) * 389) & 0xFFFFFFFF)
	var moved := false
	for w in g.wars.duplicate():
		if _battle(sim, w, R):
			moved = true
		_strikes(sim, w, R)
	for c in g.st:   # the weariness of war fades in peace
		var X: Dictionary = g.st[c]
		X.weary = maxf(0.0, float(X.weary) - (0.0 if at_war_any(sim, c) else 5.0))
	_ai_peace(sim, R)
	_ai_war(sim, R)
	if moved:
		sync(sim)


## a month of fighting: the square law of the strengths (the defender holds better in its mountains); the
## winner takes triangles along the front; both lose soldiers and grow weary. True when the front moved
static func _battle(sim: Variant, w: Dictionary, R: Mulberry) -> bool:
	var g := G(sim)
	var pa := 0.0
	var pb := 0.0
	for c in w.sa:
		pa += InfGov.power(sim, int(c)) / maxf(1.0, wars_of(sim, int(c)).size())
	for c in w.sb:
		pb += InfGov.power(sim, int(c)) / maxf(1.0, wars_of(sim, int(c)).size())
	pb *= 1.15 + float(Polity.geo(sim)[int(w.b)].mount) * 1.2
	var r := .5
	if pa + pb > 0:
		r = clampf(pa * pa / (pa * pa + pb * pb) + (R.next() - .5) * .12, 0.0, 1.0)
	var la := _side(w, "a")
	var lb := _side(w, "b")
	var f := front(sim, la, lb)
	var took := 0
	var lost := 0
	if r > .55:
		took = _take(sim, w, la, lb, clampi(int(f.fb.size() * (r - .5) * .7) + 1, 1, 40), true)
	elif r < .45:
		lost = _take(sim, w, lb, la, clampi(int(f.fa.size() * (.5 - r) * .7) + 1, 1, 40), false)
	var inten: float = minf(pa, pb) / maxf(1.0, pa + pb) * 2.0
	for s in ["a", "b"]:
		var k: float = .01 + .05 * (1.0 - r if s == "a" else r) * inten
		for c in (w.sa if s == "a" else w.sb):
			var X := InfGov.S(sim, int(c))
			X.army = maxf(0.0, float(X.army) * (1.0 - k))
			X.weary = minf(100.0, float(X.weary) + 3.0 + k * 120.0 + occupied_share(sim, int(c)) * 20.0)
	w.mom = float(w.mom) * .8 + (r - .5) * 30.0
	w.last = {"pa": pa, "pb": pb, "r": r, "took": took, "lost": lost, "front": f.fa.size() + f.fb.size()}
	var c0 := InfGov.me(sim)
	if (w.sa.has(c0) or w.sb.has(c0)) and took + lost > 0:
		var mine: bool = w.sa.has(c0)
		var gn: int = took if mine else lost
		var ls: int = lost if mine else took
		if gn > 0:
			InfSim.news(sim, "up", "Фронт: наші війська зайняли %d трикутників" % gn, c0)
		if ls > 0:
			InfSim.news(sim, "bad", "Фронт: супротивник зайняв %d наших трикутників" % ls, c0)
	if took + lost > 0:
		g.wver = int(g.wver) + 1
	return took + lost > 0


## the winner (mine) takes n triangles along the front: its own lost land first, then the goal, then the rest
static func _take(sim: Variant, w: Dictionary, mine: Dictionary, theirs: Dictionary, n: int, att: bool) -> int:
	var g := G(sim)
	var sql: PackedInt32Array = sim.world_d.sql
	var N := PolWar.nb(sim)
	var tset := {}
	for t in w.target:
		tset[int(t)] = true
	var main: int = int(w.a) if att else int(w.b)
	var cand := []
	var both := mine.duplicate()
	both.merge(theirs)
	for t in _cells(sim, both):
		if not theirs.has(InfGov.ctrl(sim, t)):
			continue
		for k in 3:
			var x := N[t * 3 + k]
			if x >= 0 and sql[x] >= 0 and mine.has(InfGov.ctrl(sim, x)):
				var o := InfGov.owner(sim, t)
				cand.append([0 if mine.has(o) else (1 if tset.has(t) and att else 2), t])
				break
	cand.sort_custom(func(p, q): return p[0] < q[0] or (p[0] == q[0] and p[1] < q[1]))
	var got := 0
	for c in cand:
		if got >= n:
			break
		var t: int = c[1]
		var o := InfGov.owner(sim, t)
		if mine.has(o):
			g.occ.erase(t)   # liberated
		elif theirs.has(o):
			g.occ[t] = main
		else:
			continue
		got += 1
	return got


## a month's strikes of each side at the other's networks: lines and plants out of work for weeks
static func _strikes(sim: Variant, w: Dictionary, R: Mulberry) -> void:
	var c0 := InfGov.me(sim)
	for s in ["a", "b"]:
		var foes: Array = w.sb if s == "a" else w.sa
		var me_side: Array = w.sa if s == "a" else w.sb
		if me_side.has(c0) and me_side.size() == 1:
			continue   # the player strikes by hand (act_strike)
		var foe: int = int(foes[int(R.next() * foes.size())])
		strike(sim, foe, "", 2, R)


## n of a state's sides (of a kind, or the most hurting) and maybe one of its plants: out of work for a while
static func strike(sim: Variant, foe: int, kind: String, n: int, R: Mulberry) -> int:
	var I := InfWorld.of(sim)
	var g := G(sim)
	var hit := 0
	var kinds: Array = [kind] if kind != "" else ["power", "gas", "oil", "road", "water"]
	for i in n:
		var kd: String = kinds[int(R.next() * kinds.size())]
		var pool := []
		if foe == InfGov.me(sim):
			pool = InfRoads.edges(I, kd).keys()
		else:
			for ek in I.get("sown", {}).get(kd, {}):
				if int(I.sown[kd][ek]) == foe:
					pool.append(ek)
		if pool.is_empty():
			continue
		var ek: String = pool[int(R.next() * pool.size())]
		if not g.dmg.has(kd):
			g.dmg[kd] = {}
		g.dmg[kd][ek] = int(I.day) + 30 + int(R.next() * 30.0)
		# the next sides of the line as well: a bridge, a pylon, a pumping station
		var ab: Array = InfFlow.ends(ek)
		for o in InfRoads.nbrs(sim, ab[1]):
			var e2 := PolProd._ek(ab[1], o)
			if pool.has(e2):
				g.dmg[kd][e2] = int(g.dmg[kd][ek])
		hit += 1
	if R.next() < .5:   # a plant
		var pl: Array = I.ents.filter(func(e): return int(e.cid) == foe and (InfData.FAC[e.k].out.has("power") or e.k == "refinery"))
		if not pl.is_empty():
			pl[int(R.next() * pl.size())].hold = int(I.day) + 40
			hit += 1
	if hit > 0 and foe == InfGov.me(sim):
		InfSim.news(sim, "bad", "Удар по нашій інфраструктурі: пошкоджено %d об'єктів" % hit, foe)
	return hit


static func act_strike(sim: Variant, foe: int, kind: String) -> Dictionary:
	var c0 := InfGov.me(sim)
	if not at_war(sim, c0, foe):
		return {"tone": "warn", "t": "Ви не воюєте з ними", "d": ""}
	if InfGov.cash(sim, c0) < STRIKE_COST:
		return {"tone": "warn", "t": "Бракує грошей", "d": "Удар коштує %s" % Ui.usd(STRIKE_COST)}
	InfGov.add_cash(sim, c0, -STRIKE_COST)
	var R := Mulberry.new((int(sim.seed_value) * 17 + int(InfWorld.of(sim).day) * 101 + foe) & 0xFFFFFFFF)
	var n := strike(sim, foe, kind, 3, R)
	for c in G(sim).st:
		if c != foe and c != c0 and not at_war(sim, c, foe):
			InfDip.add_rel(sim, c0, c, -1.0)
	return {"tone": "good" if n > 0 else "warn", "t": "Удар завдано" if n > 0 else "Цілей не знайдено", "d": "Пошкоджено об'єктів: %d. Їхні лінії стоятимуть місяць-два." % n}


## a damaged side of the player's mended now, for a third of its price
static func act_repair(sim: Variant, kind: String, ek: String) -> Dictionary:
	var I := InfWorld.of(sim)
	var g := G(sim)
	var c: float = float(InfRoads.edges(I, kind).get(ek, 0.0)) * .3
	if InfGov.cash(sim, InfGov.me(sim)) < c:
		return {"tone": "warn", "t": "Бракує грошей", "d": ""}
	InfGov.add_cash(sim, InfGov.me(sim), -c)
	g.dmg.get(kind, {}).erase(ek)
	return {"tone": "good", "t": "Відремонтовано", "d": Ui.usd(c)}


static func damaged(I: Dictionary, kind: String, ek: String) -> int:
	if not I.has("gov"):
		return 0
	return maxi(0, int(I.gov.dmg.get(kind, {}).get(ek, 0)) - int(I.day))


# ====================================================================== the peace
## the war's end: white — the occupied land given back; annex — what each holds of the other's it keeps
static func end(sim: Variant, w: Dictionary, kind: String) -> void:
	var g := G(sim)
	var la := _side(w, "a")
	var lb := _side(w, "b")
	for t in g.occ.keys():
		var h: int = int(g.occ[t])
		var o := InfGov.owner(sim, int(t))
		if (la.has(h) and lb.has(o)) or (lb.has(h) and la.has(o)):
			if kind == "annex":
				g.ann[t] = h
			g.occ.erase(t)
	g.wars.erase(w)
	g.wver = int(g.wver) + 1
	g.ver = int(g.ver) + 1
	sync(sim)
	InfSim.news(sim, "up", "Мир між %s і %s: %s" % [InfGov.nm(sim, int(w.a)), InfGov.nm(sim, int(w.b)), "кордони як були" if kind == "white" else "зайняті землі відходять тому, хто їх тримає"], int(w.a))


## the player offers peace: the other side's leader answers by the war's course and its weariness
static func act_peace(sim: Variant, wid: int, kind: String) -> Dictionary:
	var w: Variant = war(sim, wid)
	if w == null:
		return {}
	var c0 := InfGov.me(sim)
	var mine: bool = w.sa.has(c0)
	var foe: int = int(w.b) if mine else int(w.a)
	if foe == c0:
		foe = int(w.a)
	var X := InfGov.S(sim, foe)
	var r: float = float(w.last.get("r", .5))
	var my_r: float = r if mine else 1.0 - r
	var held := _held_of(sim, w, c0)
	var p := 0.0
	match kind:
		"white":
			p = .15 + float(X.weary) / 120.0 + (my_r - .5)
		"annex":
			p = -.2 + float(X.weary) / 150.0 + (my_r - .5) * 1.5 + (.1 if held > 0 else -1.0)
		"cede":
			p = 1.0
	var R := Mulberry.new((int(sim.seed_value) * 13 + int(G(sim).m) * 29 + wid) & 0xFFFFFFFF)
	if R.next() < clampf(p, 0.0, .95):
		if kind == "cede":   # the player gives up: the enemy keeps what it holds of ours
			end(sim, w, "annex")
		else:
			end(sim, w, kind)
		return {"tone": "good", "t": "Мир укладено", "d": "Війну з державою %s завершено." % InfGov.nm(sim, foe)}
	return {"tone": "warn", "t": "Мир відхилено", "d": "%s хоче воювати далі (шанс був %d%%)." % [InfGov.nm(sim, foe), roundi(clampf(p, 0.0, .95) * 100.0)]}


## the triangles of the other side a state holds in a war
static func _held_of(sim: Variant, w: Dictionary, c: int) -> int:
	var n := 0
	for t in G(sim).occ:
		if int(G(sim).occ[t]) == c:
			n += 1
	return n


## the bots' peace: a long or wearying war ends — the side ahead keeps what it holds
static func _ai_peace(sim: Variant, R: Mulberry) -> void:
	var g := G(sim)
	var c0 := InfGov.me(sim)
	for w in g.wars.duplicate():
		var mo: int = int(g.m) - int(w.since)
		var wa: float = float(InfGov.S(sim, int(w.a)).weary)
		var wb: float = float(InfGov.S(sim, int(w.b)).weary)
		if mo < 4:
			continue
		var player: bool = w.sa.has(c0) or w.sb.has(c0)
		if player:   # the bot proposes to the player by a card, now and then
			var foe: int = int(w.b) if w.sa.has(c0) else int(w.a)
			if float(InfGov.S(sim, foe).weary) > 55 and R.next() < .3 and not InfOps.has_card(sim, "peace", int(w.id)):
				InfOps.card(sim, {"k": "peace", "w": int(w.id), "c": foe, "t": "%s пропонує мир" % InfGov.nm(sim, foe), "d": "Супротивник утомився від війни. Мир на умовах «кожен тримає, що зайняв»?",
					"opts": [["Укласти мир", "annex"], ["Воювати далі", "no"]]})
			continue
		if maxf(wa, wb) > 60 or mo > 18 or R.next() < .05:
			end(sim, w, "annex" if absf(float(w.mom)) > 3 else "white")


## the aggressors: a neighbour weaker by half with what they lack, no pact between them
static func _ai_war(sim: Variant, R: Mulberry) -> void:
	var g := G(sim)
	if g.wars.size() >= MAX_WARS or int(g.m) < 6:
		return
	var geo := Polity.geo(sim)
	for c in g.st:
		var X: Dictionary = g.st[c]
		if String(X.pers) != "agr" or at_war_any(sim, c) or int(X.get("cool", 0)) > int(g.m) or R.next() > .25:
			continue
		var best := -1
		var bv := 0.0
		for o in geo[c].neighbors:
			if not g.st.has(o) or at_war_any(sim, o) or InfDip.has_tr(sim, c, o, "nap") or InfDip.has_tr(sim, c, o, "alliance"):
				continue
			if InfDip.rel(sim, c, o) > -20:
				continue
			var po := InfGov.power(sim, o)
			for x in _allies(sim, o, c):
				po += InfGov.power(sim, x) * .7
			var ratio: float = InfGov.power(sim, c) / maxf(1.0, po)
			if ratio < 1.5:
				continue
			var v: float = ratio - InfDip.rel(sim, c, o) / 50.0
			if v > bv and has_front(sim, c, o):
				bv = v
				best = o
		if best >= 0:
			X.cool = int(g.m) + 24
			declare(sim, c, best)
			return


## the towns and the works on land whose holder changed: their state now (the first owner remembered)
static func sync(sim: Variant) -> void:
	var I := InfWorld.of(sim)
	var ch := false
	for ct in I.cities:
		var t := InfGov.tri_of(sim, float(ct.x), float(ct.z))
		if t < 0 or int(sim.world_d.sql[t]) < 0:
			continue
		var h := InfGov.ctrl(sim, t)
		if h != int(ct.cid):
			if not ct.has("cid0"):
				ct.cid0 = int(ct.cid)
			ct.cid = h
			ch = true
	for e in I.ents:
		var h := -1
		if e.get("in", false):
			h = int(I.cities[int(e.city)].cid)
		else:
			var t := InfGov.tri_of(sim, float(e.x), float(e.z))
			if t < 0 or int(sim.world_d.sql[t]) < 0:
				continue
			h = InfGov.ctrl(sim, t)
		if h != int(e.cid):
			if not e.has("cid0"):
				e.cid0 = int(e.cid)
			e.cid = h
			ch = true
	if ch:
		I.ver = int(I.ver) + 1
		I.rver = int(I.get("rver", 0)) + 1   # the flows' tables (InfFlow: whose each member is) anew
