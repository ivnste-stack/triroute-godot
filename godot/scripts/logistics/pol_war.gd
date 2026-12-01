class_name PolWar
extends RefCounted
## «Держава», the armies and the wars. Every state keeps an army of formations (men, equipment, experience)
## paid from the defence line of its budget: the money keeps the men, recruits more (faster in a
## mobilisation, which costs the economy), buys equipment (cheaper when the country makes machinery itself)
## and trains. The army's strength is not its size alone: equipment and its condition, technology,
## experience, morale and supply (fuel and food from the country's stores, carried by its transport) all count,
## and the defender holds its mountains better.
## A war has a goal (a territorial claim, an ally's defence, land taken back, a treaty forced, a hostile bloc
## left). The fronts are where the triangles held by one side touch the other's; every month the stronger side
## takes triangles along them (occupation: the controller changes, the owner does not), both lose men and
## equipment, and both grow weary: the weariness costs stability and growth. Peace talks end it — the
## status quo, the goal granted (the occupied land of the claim annexed, the treaty signed), reparations, or a
## truce first. Military alliances and guarantees call the partners in; a pact of non-aggression or a peace
## broken costs the trust of the world.
## The state is in CO.pol.war: the armies by state, the wars, the occupied (occ) and annexed (ann) triangles.

const UPK_MEN := .0025     # $B a month for 1000 men
const UPK_EQ := .0004      # $B a month for a unit of equipment
const RECRUIT := .006      # $B for 1000 recruits (kit and basic training)
const EQ_COST := .004      # $B a unit of equipment at the base price of machinery
const EQ_PER := 10.0       # units of equipment a 1000 men want
const FOCUS := {"bal": [.3, .5, .2], "men": [.6, .3, .1], "eq": [.15, .75, .1], "train": [.2, .3, .5]}
const FOCUS_N := {"bal": "Збалансовано", "men": "Комплектування", "eq": "Техніка", "train": "Навчання"}
const GOALS := {
	"claim": {"n": "Територіальні претензії", "d": "Захопити прикордонні землі супротивника. Перемога — окуповані прикордонні трикутники стають вашими.", "front": true},
	"restore": {"n": "Відновлення контролю", "d": "Повернути свої землі, які раніше відійшли супротивнику.", "front": true},
	"treaty": {"n": "Примус до умов договору", "d": "Змусити супротивника підписати вільну торгівлю й сплатити репарації.", "front": false},
	"bloc": {"n": "Вихід із ворожого альянсу", "d": "Змусити супротивника вийти з його альянсу й сплатити репарації.", "front": false},
	"ally": {"n": "Захист союзника", "d": "Вступ у війну на боці союзника, на якого напали.", "front": false}}
const DEPTH := 6           # how deep the land of a claim goes from the border, triangles


static func _st(sim: Variant) -> Dictionary:
	return sim.CO.pol.war


static func army(sim: Variant, cid: int) -> Dictionary:
	return sim.CO.pol.war.army.get(str(cid), {})


## the triangles' neighbours across their three sides (-1 none), from the world's lattice; cached
static func nb(sim: Variant) -> PackedInt32Array:
	if sim.has_meta("pol_nb"):
		return sim.get_meta("pol_nb")
	var w: Dictionary = sim.world_d
	var sqw: int = int(w.sqw)
	var sqh: int = int(w.sqh)
	var sqd: PackedByteArray = w.sqd
	var out := PackedInt32Array()
	out.resize(sqw * sqh * 6)
	out.fill(-1)
	for k in sqw * sqh:
		var i := k % sqw
		var j := k / sqw
		for h in 2:
			var t := k * 2 + h
			out[t * 3] = k * 2 + (1 - h)
			var sides: Array = (["b", "l"] if h else ["t", "r"]) if sqd[k] else (["b", "r"] if h else ["t", "l"])
			var n := 1
			for s in sides:
				var x := -1
				match s:
					"t":
						if j > 0:
							x = (k - sqw) * 2 + 1
					"b":
						if j < sqh - 1:
							x = (k + sqw) * 2
					"l":
						if i > 0:
							x = (k - 1) * 2 + (0 if sqd[k - 1] else 1)
					"r":
						if i < sqw - 1:
							x = (k + 1) * 2 + (1 if sqd[k + 1] else 0)
				out[t * 3 + n] = x
				n += 1
	sim.set_meta("pol_nb", out)
	return out


## the triangles of the states given (by the world's owners) and every annexed or occupied one
static func _cells(sim: Variant, states: Dictionary) -> PackedInt32Array:
	if not sim.has_meta("pol_tris"):
		var by := {}
		var sql: PackedInt32Array = sim.world_d.sql
		for t in sql.size():
			if sql[t] >= 0:
				if not by.has(sql[t]):
					by[sql[t]] = PackedInt32Array()
				by[sql[t]].append(t)
		sim.set_meta("pol_tris", by)
	var by: Dictionary = sim.get_meta("pol_tris")
	var out := PackedInt32Array()
	for c in states:
		out.append_array(by.get(c, PackedInt32Array()))
	var W: Dictionary = sim.CO.pol.war
	for t in W.ann:
		if not states.has(int(sim.world_d.sql[int(t)])):
			out.append(int(t))
	for t in W.occ:
		if not states.has(int(sim.world_d.sql[int(t)])) and not W.ann.has(t):
			out.append(int(t))
	return out


static func owner(sim: Variant, t: int) -> int:
	var W: Dictionary = sim.CO.pol.war
	return int(W.ann.get(t, sim.world_d.sql[t]))


static func ctrl(sim: Variant, t: int) -> int:
	var W: Dictionary = sim.CO.pol.war
	return int(W.occ.get(t, W.ann.get(t, sim.world_d.sql[t])))


# ====================================================================== the armies
static func init(sim: Variant) -> void:
	var W := {"army": {}, "wars": [], "occ": {}, "ann": {}, "uid": 1, "ver": 0, "mk": 1.0}
	sim.CO.pol.war = W
	var sp := 0.0
	var sm := 0.0
	for cid in sim.CO.pol.st:
		var S: Dictionary = sim.CO.pol.st[cid]
		var men: float = S.pop * 1000.0 * .004 * (.5 + S.mil / 100.0)
		var A := {"units": [], "dmen": 0.0, "deq": 0.0, "morale": clampf(45.0 + S.stab * .3, 30, 90), "supply": 1.0, "cond": .8,
			"mob": false, "focus": "bal", "auto": true, "weary": 0.0, "uid": 1, "made": 0.0, "bought": 0.0, "spent": 0.0}
		var n := clampi(int(ceil(men / 25.0)), 1, 8)
		for i in n:
			_new_unit(A, men / n, men / n * EQ_PER * (.6 + S.tech / 200.0), .15 + S.mil / 400.0)
		W.army[str(cid)] = A
		sp += power(sim, int(cid))
		sm += S.mil
	W.mk = sm / maxf(1.0, sp)   # the strength of an army as the states' «military» number


static func _new_unit(A: Dictionary, men: float, eq: float, exp: float) -> Dictionary:
	var u := {"id": A.uid, "name": "%d-а армія" % A.uid, "men": men, "eq": eq, "exp": exp, "at": -1}
	A.uid += 1
	A.units.append(u)
	return u


static func men_of(A: Dictionary) -> float:
	var x := 0.0
	for u in A.units:
		x += u.men
	return x


static func eq_of(A: Dictionary) -> float:
	var x := 0.0
	for u in A.units:
		x += u.eq
	return x


## the strength of a formation: men, equipment and its state, technology, experience, morale, supply
static func unit_power(sim: Variant, cid: int, u: Dictionary) -> float:
	var A := army(sim, cid)
	var S := Polity.of(sim, cid)
	if u.men <= 0:
		return 0.0
	var eqk := minf(1.2, u.eq / (u.men * EQ_PER))
	return u.men * (.35 + .65 * eqk * A.cond) * (1.0 + S.tech / 100.0) * (.6 + u.exp) * (A.morale / 60.0) * (.3 + .7 * A.supply) * (1.0 + PolTech.k(S, "mil"))


static func power(sim: Variant, cid: int, at := -2) -> float:   # at: only the formations there (-2: all)
	var A := army(sim, cid)
	var x := 0.0
	for u in A.get("units", []):
		if at == -2 or int(u.at) == at:
			x += unit_power(sim, cid, u)
	return x


## a month of every army: upkeep, recruits, equipment, training, supply, morale; the weariness of war
static func _armies(sim: Variant) -> void:
	var P: Dictionary = sim.CO.pol
	var W: Dictionary = P.war
	for cid in W.army:
		var c := int(cid)
		var A: Dictionary = W.army[cid]
		var S := Polity.of(sim, c)
		var E: Dictionary = P.ec.st.get(cid, {}) if P.has("ec") else {}
		var at_war := wars_of(sim, c).size() > 0
		var men := men_of(A)
		var eq := eq_of(A)
		var money: float = Polity.budget(S) * S.alloc.def / 12.0
		var free := money - men * UPK_MEN - eq * UPK_EQ
		var fs: Array = FOCUS[A.focus]
		A.made = 0.0
		A.bought = 0.0
		if free < 0:   # not enough for the upkeep: the equipment decays, the men lose heart
			A.cond = maxf(.3, A.cond - .03)
			A.morale -= 3.0
		else:
			# recruits: limited by the population, faster in a mobilisation
			var cap: float = S.pop * 1000.0 * (.03 if A.mob else .006)
			var rate: float = S.pop * 1000.0 * (.0025 if A.mob else .0006)
			var rec := minf(minf(free * fs[0] / RECRUIT, rate), maxf(0.0, cap - men - A.dmen))
			A.dmen += rec
			# equipment: made at home from the country's machinery, bought abroad dearer
			var pm: float = P.ec.price.mach / PolEcon.GOODS.mach.p if P.has("ec") else 1.0
			var cost := EQ_COST * sqrt(pm) * (1.0 - PolTech.k(S, "eq_cost"))
			var want: float = free * fs[1] / cost
			var home := 0.0
			if E.size():
				home = minf(want, E.stock.mach * 1000.0 * .2)   # a unit of equipment takes a machine
				E.stock.mach -= home / 1000.0
			var abroad: float = (want - home) / 1.3
			A.deq += home + abroad
			A.made = home
			A.bought = abroad
			# training: the formations at home learn (up to a point; the battles teach the rest)
			for u in A.units:
				if int(u.at) == -1:
					u.exp = minf(.45, u.exp + .004 + fs[2] * .02)
			A.cond = minf(1.0, A.cond + .01 + fs[1] * .01)
		A.spent = money
		# the depot to the formations: the ones at the front first; the AI (or the player's auto) forms new ones
		_fill(sim, c, A)
		# supply: fuel and food for the men (three times as much at war), carried by the country's transport
		var nf: float = men * (.03 if at_war else .01) * (1.0 - PolTech.k(S, "supply"))
		var nfd: float = men * .004 * (1.0 - PolTech.k(S, "supply"))
		# (the economy buys and shares them out with the rest of the country: its shortage is the army's)
		S.arm = {"fuel": nf, "food": nfd}
		var sup := 1.0
		if E.size() and men > 0:
			var b: Dictionary = E.get("bal", {})
			sup = 1.0 - (float(b.get("fuel", {}).get("short", 0.0)) + float(b.get("food", {}).get("short", 0.0))) / 2.0
			if E.freight > E.cap and E.freight > 0:   # the transport full: less reaches the front
				sup *= clampf(E.cap / E.freight, .6, 1.0)
		A.supply += (sup - A.supply) * .5
		# the weariness: wars wear the country down, peace heals it
		if not at_war:
			A.weary = maxf(0.0, A.weary - 3.0)
		var occ_sh := occupied_share(sim, c)
		var m_t: float = clampf(30.0 + S.stab * .4 + A.supply * 20.0 - A.weary * .3 - occ_sh * 40.0, 10.0, 100.0)
		A.morale += (m_t - A.morale) * .2
		S.war_s = A.weary * .25 + (3.0 if A.mob else 0.0)
		S.war_g = -A.weary * .03 - (.8 if A.mob else 0.0) - occ_sh * 4.0
		if A.mob:
			S.unemp = maxf(1.0, S.unemp - .3)
		S.mil = power(sim, c) * float(W.mk)


static func _fill(sim: Variant, c: int, A: Dictionary) -> void:
	var me := int(sim.CO.pol.me)
	if c != me or A.auto:
		if A.dmen >= 15.0 and (A.units.size() < 3 or A.dmen > 40.0) and A.units.size() < 12:
			_new_unit(A, A.dmen, A.deq, .08)
			A.dmen = 0.0
			A.deq = 0.0
			return
	if A.units.is_empty() or (c == me and not A.auto):
		return
	var us: Array = A.units.duplicate()
	us.sort_custom(func(a, b): return int(a.at) > int(b.at))   # the ones at a war first
	var share := 1.0 / us.size()
	for u in us:
		var m: float = A.dmen * share
		var e: float = A.deq * share
		u.exp = (u.exp * u.men + .08 * m) / maxf(1.0, u.men + m)   # the recruits dilute the experience
		u.men += m
		u.eq += e
	A.dmen = 0.0
	A.deq = 0.0


# ====================================================================== the player's army
static func act_mob(sim: Variant) -> Dictionary:
	var A := army(sim, int(sim.CO.pol.me))
	A.mob = not A.mob
	if A.mob:
		PolEvents.feed(sim, "war", "warn", "swords", "%s оголосила мобілізацію" % sim.states[int(sim.CO.pol.me)].name)
		return {"tone": "warn", "t": "Мобілізацію оголошено", "d": "Набір утричі швидший, але економіка й стабільність страждають"}
	return {"tone": "", "t": "Мобілізацію скасовано", "d": ""}


static func act_focus(sim: Variant, f: String) -> Dictionary:
	army(sim, int(sim.CO.pol.me)).focus = f
	return {}


static func act_auto(sim: Variant) -> Dictionary:
	var A := army(sim, int(sim.CO.pol.me))
	A.auto = not A.auto
	return {}


static func act_form(sim: Variant) -> Dictionary:
	var A := army(sim, int(sim.CO.pol.me))
	if A.dmen < 5.0:
		return {"tone": "warn", "t": "Замало новобранців", "d": "Потрібно щонайменше 5 тис."}
	var u := _new_unit(A, A.dmen, A.deq, .08)
	A.dmen = 0.0
	A.deq = 0.0
	return {"tone": "good", "t": "Сформовано: %s" % u.name, "d": "%d тис. осіб" % int(u.men)}


static func act_send(sim: Variant, uid: int, war: int) -> Dictionary:
	var A := army(sim, int(sim.CO.pol.me))
	for u in A.units:
		if u.id == uid:
			u.at = war
	return {}


static func act_disband(sim: Variant, uid: int) -> Dictionary:
	var A := army(sim, int(sim.CO.pol.me))
	for u in A.units:
		if u.id == uid:
			A.units.erase(u)
			A.deq += u.eq * .8
			return {"tone": "", "t": "Розформовано: %s" % u.name, "d": "Техніка — на склад"}
	return {}


# ====================================================================== the wars
## a war: {id, a, b, goal, sa: [attackers], sb: [defenders], from, status: "war"/"truce", until, target (the
## triangles the goal wants), mom (the momentum of the battles), loss_a, loss_b, last (the month's battle),
## calls (states called in, the player's answer awaited), offer (a peace the AI offers the player)}
static func wars_of(sim: Variant, cid: int) -> Array:
	return sim.CO.pol.war.wars.filter(func(w): return w.sa.has(cid) or w.sb.has(cid))


static func at_war(sim: Variant, a: int, b: int) -> Variant:
	for w in sim.CO.pol.war.wars:
		if (w.sa.has(a) and w.sb.has(b)) or (w.sa.has(b) and w.sb.has(a)):
			return w
	return null


static func war(sim: Variant, id: int) -> Variant:
	for w in sim.CO.pol.war.wars:
		if w.id == id:
			return w
	return null


static func side_of(w: Dictionary, cid: int) -> String:
	return "a" if w.sa.has(cid) else ("b" if w.sb.has(cid) else "")


## the triangles of a state (as it holds them now) and the share of its land under the enemy
static func occupied_share(sim: Variant, cid: int) -> float:
	var W: Dictionary = sim.CO.pol.war
	if W.occ.is_empty():
		return 0.0
	var n := 0
	for t in W.occ:
		if owner(sim, int(t)) == cid:
			n += 1
	return float(n) / maxf(1.0, float(Polity.geo(sim)[cid].tri))


## the land the goal wants: for a claim, the defender's land within DEPTH triangles of the attacker's; to take
## back, the attacker's old land the defender holds now
static func _target(sim: Variant, a: int, b: int, goal: String) -> Array:
	var sql: PackedInt32Array = sim.world_d.sql
	var out := []
	if goal == "restore":
		for t in sim.CO.pol.war.ann:
			if sql[int(t)] == a and owner(sim, int(t)) == b:
				out.append(int(t))
		return out
	var N := nb(sim)
	var dist := {}
	var q := []
	for t in sql.size():
		if sql[t] >= 0 and owner(sim, t) == a:
			for k in 3:
				var x := N[t * 3 + k]
				if x >= 0 and owner(sim, x) == b and not dist.has(x):
					dist[x] = 1
					q.append(x)
	var i := 0
	while i < q.size():
		var t: int = q[i]
		i += 1
		out.append(t)
		if dist[t] >= DEPTH:
			continue
		for k in 3:
			var x := N[t * 3 + k]
			if x >= 0 and not dist.has(x) and owner(sim, x) == b:
				dist[x] = dist[t] + 1
				q.append(x)
	return out


## does the land of one side touch the other's (or the land of its military-access partners)
static func has_front(sim: Variant, a: int, b: int) -> bool:
	var G := Polity.geo(sim)
	if G[a].neighbors.has(b):
		return true
	for p in PolDip.partners(sim, a, "access"):
		if G[p].neighbors.has(b):
			return true
	return false


## what a declaration would bring: the goal possible, the treaties broken, the states called in for the defender
static func preview(sim: Variant, a: int, b: int, goal: String) -> Dictionary:
	var out := {"ok": true, "why": "", "breaks": [], "allies": [], "front": has_front(sim, a, b)}
	if a == b or at_war(sim, a, b) != null:
		out.ok = false
		out.why = "Ви вже воюєте"
	elif PolDip.has_treaty(sim, a, b, "truce"):
		out.ok = false
		out.why = "Діє перемир'я"
	elif goal == "claim" and not out.front:
		out.ok = false
		out.why = "Немає спільного кордону (чи військового доступу через сусіда)"
	elif goal == "restore" and _target(sim, a, b, "restore").is_empty():
		out.ok = false
		out.why = "У цієї держави немає ваших колишніх земель"
	elif goal == "bloc" and PolDip.ally_of(sim, b) == null:
		out.ok = false
		out.why = "Держава не в альянсі"
	for k in ["nap", "peace", "fta", "alliance", "guarantee"]:
		if PolDip.has_treaty(sim, a, b, k):
			out.breaks.append(k)
	out.allies = _defenders(sim, a, b)
	return out


## who stands by the attacked: its military allies, its guarantors, its military bloc
static func _defenders(sim: Variant, a: int, b: int) -> Array:
	var out := []
	for k in ["alliance", "guarantee"]:
		for p in PolDip.partners(sim, b, k):
			if p != a and not out.has(p):
				out.append(p)
	var B: Variant = PolDip.ally_of(sim, b)
	if B != null and (B.type == "mil" or B.type == "uni"):
		for m in B.members:
			if m != b and m != a and not out.has(m):
				out.append(m)
	return out.filter(func(c): return not PolDip.has_treaty(sim, a, c, "alliance"))


static func act_declare(sim: Variant, b: int, goal: String) -> Dictionary:
	var me := int(sim.CO.pol.me)
	var pv := preview(sim, me, b, goal)
	if not pv.ok:
		return {"tone": "warn", "t": "Війну не оголошено", "d": pv.why}
	var w := declare(sim, me, b, goal)
	for u in army(sim, me).units:   # the formations at home go to the front
		if int(u.at) == -1:
			u.at = w.id
	return {"tone": "bad", "t": "Оголошено війну: %s" % sim.states[b].name, "d": GOALS[goal].n}


static func declare(sim: Variant, a: int, b: int, goal: String) -> Dictionary:
	var W: Dictionary = sim.CO.pol.war
	var me := int(sim.CO.pol.me)
	var w := {"id": W.uid, "a": a, "b": b, "goal": goal, "sa": [a], "sb": [b], "from": int(sim.CO.pol.month), "status": "war", "until": 0,
		"target": _target(sim, a, b, goal), "mom": 0.0, "loss_a": 0.0, "loss_b": 0.0, "last": {}, "calls": [], "offer": {}}
	W.uid += 1
	W.wars.append(w)
	# the treaties broken by the war: the trust of the world falls
	for k in ["nap", "peace", "fta", "alliance", "guarantee", "access", "transit", "energy", "resource", "science"]:
		if PolDip.has_treaty(sim, a, b, k):
			PolDip.breach(sim, a, b, k)
	var dip: Dictionary = sim.CO.pol.dip
	dip.trust[str(a)] = clampf(PolDip.trust(sim, a) - (8.0 if goal == "claim" else 4.0), 0, 100)
	PolDip._add_rel(sim, a, b, -45)
	for c in sim.states.size():
		if c != a and c != b and PolDip.rel(sim, c, b) > 30:
			PolDip._add_rel(sim, a, c, -10)
	var dn := _defenders(sim, a, b).size()
	PolEvents.feed(sim, "war", "bad", "swords", "%s оголосила війну державі %s: %s" % [sim.states[a].name, sim.states[b].name, GOALS[goal].n.to_lower()],
		("Союзники держави %s скликають екстрене засідання: %d держав зобов'язані допомогти." % [sim.states[b].name, dn]) if dn > 0 else "У держави %s немає союзників, зобов'язаних її захищати." % sim.states[b].name)
	# the defender's allies are called in: the AI decides at once, the player answers in «Війни»
	var R := Mulberry.new((sim.seed_value * 31 + w.id * 7907) & 0xFFFFFFFF)
	for c in _defenders(sim, a, b):
		if c == me:
			w.calls.append(c)
			PolEvents.feed(sim, "war", "warn", "shield", "%s кличе вас на допомогу: напад держави %s" % [sim.states[b].name, sim.states[a].name])
		elif R.next() < .55 + PolDip.rel(sim, c, b) / 200.0:
			join(sim, w, c, "b")
		else:
			for k in ["alliance", "guarantee"]:
				if PolDip.has_treaty(sim, c, b, k):
					PolDip.breach(sim, c, b, k)
	W.ver += 1
	return w


static func join(sim: Variant, w: Dictionary, c: int, side: String) -> void:
	(w.sa if side == "a" else w.sb).append(c)
	var main: int = w.a if side == "a" else w.b
	var enemy: int = w.b if side == "a" else w.a
	PolDip._add_rel(sim, c, enemy, -30)
	PolDip._add_rel(sim, c, main, 10)
	if c != int(sim.CO.pol.me):   # an AI ally sends part of its army
		var us: Array = army(sim, c).units
		for i in us.size():
			if i % 2 == 0 and int(us[i].at) == -1:
				us[i].at = w.id
	PolEvents.feed(sim, "war", "warn", "shield", "%s вступила у війну на боці держави %s" % [sim.states[c].name, sim.states[main].name])


## the player's answer to a call to arms: in, or the treaty broken
static func act_call(sim: Variant, wid: int, yes: bool) -> Dictionary:
	var me := int(sim.CO.pol.me)
	var w: Variant = war(sim, wid)
	if w == null or not w.calls.has(me):
		return {}
	w.calls.erase(me)
	if yes:
		join(sim, w, me, "b")
		return {"tone": "warn", "t": "Ви вступили у війну", "d": "Відправте армії на фронт у вікні «Армія»"}
	for k in ["alliance", "guarantee"]:
		if PolDip.has_treaty(sim, me, w.b, k):
			PolDip.breach(sim, me, w.b, k)
	return {"tone": "bad", "t": "Ви відмовили союзнику", "d": "Договір розірвано, довіра світу впала"}


# ---------------------------------------------------------------------- a month of the wars
static func month(sim: Variant) -> void:
	if not sim.CO.pol.has("war"):
		return
	var P: Dictionary = sim.CO.pol
	var W: Dictionary = P.war
	var m: int = int(P.month)
	var R := Mulberry.new((sim.seed_value * 977 + m * 7951) & 0xFFFFFFFF)
	_armies(sim)
	for w in W.wars.duplicate():
		if w.status == "truce":
			if m >= int(w.until):   # the truce over with no peace: the war goes on
				w.status = "war"
				PolEvents.feed(sim, "war", "bad", "swords", "Перемир'я між %s і %s скінчилося: бої відновилися" % [sim.states[w.a].name, sim.states[w.b].name])
			else:
				_ai_peace(sim, w, R)
				continue
		_battle(sim, w, R)
		_ai_peace(sim, w, R)
		# the calls the player left unanswered for two months: a refusal
		if w.has("calls") and w.calls.has(int(P.me)) and m - int(w.from) >= 2:
			act_call(sim, w.id, false)
	_ai_declare(sim, R)
	_ai_assign(sim)


## the battle of a month: the strength of both sides, the front, the triangles taken, the losses, the weariness
static func _battle(sim: Variant, w: Dictionary, R: Mulberry) -> void:
	var W: Dictionary = sim.CO.pol.war
	var pa := _side_power(sim, w, "a")
	var pb := _side_power(sim, w, "b")
	var G := Polity.geo(sim)
	pb *= 1.0 + G[w.b].mount * 1.2 + .1   # the defender: its mountains and its fortifications
	var r := .5
	if pa + pb > 0:
		r = clampf(pa * pa / (pa * pa + pb * pb) + (R.next() - .5) * .12, 0.0, 1.0)   # the square law: numbers tell
	var lands_a := _lands(sim, w, "a")
	var lands_b := _lands(sim, w, "b")
	var front := _front(sim, lands_a, lands_b)
	var took := 0
	var lost := 0
	if front.fa.size() + front.fb.size() > 0:
		var fl: int = front.fb.size()
		if r > .55:
			took = _take(sim, w, "a", lands_a, lands_b, int(fl * (r - .5) * 2.0) + 1)
		elif r < .45:
			lost = _take(sim, w, "b", lands_b, lands_a, int(front.fa.size() * (.5 - r) * 2.0) + 1)
	w.mom = w.mom * .85 + (r - .5) * 30.0
	# the losses: the weaker side loses more; the experience grows, the equipment wears
	var inten: float = minf(pa, pb) / maxf(1.0, pa + pb) * 2.0
	var la := _losses(sim, w, "a", .003 + .05 * (1.0 - r) * inten * minf(1.0, pb / maxf(1.0, pa)))
	var lb := _losses(sim, w, "b", .003 + .05 * r * inten * minf(1.0, pa / maxf(1.0, pb)))
	w.loss_a += la
	w.loss_b += lb
	for side in ["a", "b"]:
		for c in (w.sa if side == "a" else w.sb):
			var A := army(sim, c)
			var S := Polity.of(sim, c)
			var main: bool = c == w.a or c == w.b
			A.weary = minf(100.0, A.weary + (2.5 if main else 1.0) + (la if side == "a" else lb) / maxf(1.0, S.pop * 1000.0) * 6000.0 + occupied_share(sim, c) * 15.0)
			A.cond = maxf(.3, A.cond - .03 * inten)
	w.last = {"pa": pa, "pb": pb, "r": r, "took": took, "lost": lost, "la": la, "lb": lb, "front": front.fb.size() + front.fa.size()}
	if took + lost > 0:
		W.ver += 1
	var me := int(sim.CO.pol.me)
	if (w.sa.has(me) or w.sb.has(me)) and took + lost > 0:
		var mine_a: bool = w.sa.has(me)
		var g := took if mine_a else lost
		var l := lost if mine_a else took
		if g > 0:
			PolEvents.feed(sim, "war", "good", "flag", "Фронт: наші війська зайняли %d трикутників" % g)
		if l > 0:
			PolEvents.feed(sim, "war", "bad", "alert", "Фронт: супротивник зайняв %d наших трикутників" % l)
	elif took >= 20 or lost >= 20:
		PolEvents.feed(sim, "war", "", "swords", "Війна %s і %s: фронт зрушив на %d трикутників" % [sim.states[w.a].name, sim.states[w.b].name, took + lost])


static func _side_power(sim: Variant, w: Dictionary, side: String) -> float:
	var x := 0.0
	var main: int = w.a if side == "a" else w.b
	for c in (w.sa if side == "a" else w.sb):
		x += power(sim, c, w.id)
		if c == main and side == "b":   # the defender's formations at home defend it
			x += power(sim, c, -1) / maxf(1.0, wars_of(sim, c).size())
	return x


## the states whose land a side holds or moves through: its members and their military-access partners
static func _lands(sim: Variant, w: Dictionary, side: String) -> Dictionary:
	var out := {}
	for c in (w.sa if side == "a" else w.sb):
		out[c] = true
		for p in PolDip.partners(sim, c, "access"):
			if not w.sa.has(p) and not w.sb.has(p):
				out[p] = true
	return out


## the front: the triangles of each side touching the other's
static func _front(sim: Variant, la: Dictionary, lb: Dictionary) -> Dictionary:
	var sql: PackedInt32Array = sim.world_d.sql
	var N := nb(sim)
	var fa := {}
	var fb := {}
	var both := la.duplicate()
	both.merge(lb)
	for t in _cells(sim, both):
		if not la.has(ctrl(sim, t)):
			continue
		for k in 3:
			var x := N[t * 3 + k]
			if x >= 0 and sql[x] >= 0 and lb.has(ctrl(sim, x)):
				fa[t] = true
				fb[x] = true
	return {"fa": fa, "fb": fb}


## the winner takes n triangles along the front: its own lost land first, then the goal's, then the rest
static func _take(sim: Variant, w: Dictionary, side: String, mine: Dictionary, theirs: Dictionary, n: int) -> int:
	var W: Dictionary = sim.CO.pol.war
	var sql: PackedInt32Array = sim.world_d.sql
	var N := nb(sim)
	var main: int = w.a if side == "a" else w.b
	var tset := {}
	for t in w.target:
		tset[t] = true
	var cand := []
	var both := mine.duplicate()
	both.merge(theirs)
	var seen := {}
	for t in _cells(sim, both):
		if seen.has(t) or not theirs.has(ctrl(sim, t)):
			continue
		seen[t] = true
		for k in 3:
			var x := N[t * 3 + k]
			if x >= 0 and sql[x] >= 0 and mine.has(ctrl(sim, x)):
				var o := owner(sim, t)
				var pr := 0 if mine.has(o) else (1 if tset.has(t) and side == "a" else 2)
				cand.append([pr, t])
				break
	cand.sort_custom(func(p, q): return p[0] < q[0] or (p[0] == q[0] and p[1] < q[1]))
	var got := 0
	for c in cand:
		if got >= mini(n, 60):
			break
		var t: int = c[1]
		var o := owner(sim, t)
		if mine.has(o):
			W.occ.erase(t)   # liberated
		elif w.sa.has(o) or w.sb.has(o):
			W.occ[t] = main
		else:
			continue   # a neutral's land (an access partner's) is never taken
		got += 1
	return got


static func _losses(sim: Variant, w: Dictionary, side: String, k: float) -> float:
	var lost := 0.0
	for c in (w.sa if side == "a" else w.sb):
		for u in army(sim, c).units:
			if int(u.at) == w.id or (c == (w.b if side == "b" else -9) and int(u.at) == -1):
				var dm: float = u.men * k
				u.men -= dm
				u.eq -= u.eq * k * 1.3
				u.exp = minf(1.0, u.exp + .04)
				lost += dm
	return lost


## the war score from the attacker's side: the goal's land held, the momentum, its own land lost
static func score(sim: Variant, w: Dictionary) -> float:
	var W: Dictionary = sim.CO.pol.war
	var held := 0
	for t in w.target:
		if W.occ.get(t, -1) == w.a or (w.goal == "restore" and ctrl(sim, t) == w.a):
			held += 1
	var lost := 0
	for t in W.occ:
		if owner(sim, int(t)) == w.a and w.sb.has(int(W.occ[t])):
			lost += 1
	var s: float = float(w.mom) * 1.5 - 200.0 * lost / maxf(1.0, float(Polity.geo(sim)[w.a].tri))
	if w.target.size():
		s += 100.0 * held / w.target.size()
	return clampf(s, -100.0, 100.0)


# ---------------------------------------------------------------------- peace
const TERMS := {"white": "Повернення до довоєнних кордонів", "goal": "Виконання мети війни", "rep": "Капітуляція нападника: репарації", "truce": "Перемир'я на 12 місяців", "yield": "Поступитися: визнати вимоги супротивника"}


## how likely the other side signs these terms (the proposer's side, its score and the other's weariness)
static func peace_chance(sim: Variant, w: Dictionary, who: int, terms: String) -> float:
	var s := score(sim, w) * (1.0 if side_of(w, who) == "a" else -1.0)
	var other: int = w.b if side_of(w, who) == "a" else w.a
	var wo: float = army(sim, other).weary
	match terms:
		"white":
			return clampf(.25 + wo / 120.0 + s / 150.0, 0.0, .95)
		"goal":
			return clampf((s - 30.0) / 60.0 + wo / 200.0, 0.0, .95) if side_of(w, who) == "a" else 0.0
		"rep":
			return clampf((s - 40.0) / 60.0 + wo / 200.0, 0.0, .95) if side_of(w, who) == "b" else 0.0
		"truce":
			return clampf(.3 + wo / 150.0 + s / 200.0, 0.0, .95) if w.status == "war" else 0.0
		"yield":
			return .95
	return 0.0


static func act_peace(sim: Variant, wid: int, terms: String) -> Dictionary:
	var me := int(sim.CO.pol.me)
	var w: Variant = war(sim, wid)
	if w == null or (me != w.a and me != w.b):
		return {"tone": "warn", "t": "Мир укладають головні сторони війни", "d": ""}
	var p := peace_chance(sim, w, me, terms)
	var R := Mulberry.new((sim.seed_value * 5 + int(sim.CO.pol.month) * 131 + wid * 17 + terms.length()) & 0xFFFFFFFF)
	var other: int = w.b if me == w.a else w.a
	if p <= 0 or R.next() > p:
		return {"tone": "warn", "t": "%s відхилила умови" % sim.states[other].name, "d": TERMS[terms]}
	_settle(sim, w, me, terms)
	return {"tone": "good", "t": "Укладено: %s" % TERMS[terms], "d": sim.states[other].name}


static func act_offer(sim: Variant, wid: int, yes: bool) -> Dictionary:
	var w: Variant = war(sim, wid)
	if w == null or w.offer.is_empty():
		return {}
	var o: Dictionary = w.offer
	w.offer = {}
	if yes:
		_settle(sim, w, int(o.from), o.terms)
		return {"tone": "good", "t": "Укладено: %s" % TERMS[o.terms], "d": ""}
	return {"tone": "", "t": "Умови відхилено", "d": "Війна триває"}


## the peace (or the truce) made: by whom, on what terms
static func _settle(sim: Variant, w: Dictionary, by: int, terms: String) -> void:
	var W: Dictionary = sim.CO.pol.war
	var a: int = w.a
	var b: int = w.b
	var winner_a := (terms == "goal" and by == a) or (terms == "yield" and by == b)
	var winner_b := (terms == "rep" and by == b) or (terms == "yield" and by == a)
	if terms == "truce":
		w.status = "truce"
		w.until = int(sim.CO.pol.month) + 12
		PolDip.make(sim, a, b, "truce", 12)
		PolEvents.feed(sim, "war", "", "flag", "%s і %s уклали перемир'я на 12 місяців" % [sim.states[a].name, sim.states[b].name])
		return
	var n := 0
	if winner_a:
		match w.goal:
			"claim", "restore":   # the goal's land the attacker holds becomes its own
				for t in w.target:
					if int(W.occ.get(t, -1)) == a or (w.goal == "restore" and ctrl(sim, t) == a):
						W.occ.erase(t)
						if sim.world_d.sql[t] == a:
							W.ann.erase(t)
						else:
							W.ann[t] = a
						n += 1
				_transfer(sim, b, a, n)
			"treaty":
				PolDip.make(sim, b, a, "fta", 60)
				_repay(sim, b, a, .03)
			"bloc":
				var B: Variant = PolDip.ally_of(sim, b)
				if B != null:
					B.members.erase(b)
				_repay(sim, b, a, .02)
			_:
				_repay(sim, b, a, .02)
	elif winner_b:
		_repay(sim, a, b, .04)
	# the rest of the occupation ends
	var sides := {}
	for c in w.sa + w.sb:
		sides[c] = true
	for t in W.occ.keys():
		if sides.has(owner(sim, int(t))) and sides.has(int(W.occ[t])) and not _other_war(sim, w, int(t)):
			W.occ.erase(t)
	W.wars.erase(w)
	for c in w.sa + w.sb:
		for u in army(sim, c).units:
			if int(u.at) == w.id:
				u.at = -1
	PolDip.make(sim, a, b, "peace", 120)
	W.ver += 1
	var txt := "%s і %s уклали мир: %s" % [sim.states[a].name, sim.states[b].name, TERMS[terms].to_lower()]
	PolEvents.feed(sim, "war", "good", "handshake", txt)
	if n > 0:
		PolEvents.feed(sim, "war", "warn", "flag", "%s приєднала %d трикутників держави %s" % [sim.states[a].name, n, sim.states[b].name])


static func _other_war(sim: Variant, w: Dictionary, t: int) -> bool:
	var o := owner(sim, t)
	var c: int = int(sim.CO.pol.war.occ[t])
	for x in sim.CO.pol.war.wars:
		if x != w and ((x.sa.has(o) and x.sb.has(c)) or (x.sb.has(o) and x.sa.has(c))):
			return true
	return false


## land annexed: the share of the loser's economy and people on it goes with it
static func _transfer(sim: Variant, from: int, to: int, n: int) -> void:
	if n <= 0:
		return
	var G := Polity.geo(sim)
	var sh := float(n) / maxf(1.0, float(G[from].tri))
	var F := Polity.of(sim, from)
	var T := Polity.of(sim, to)
	T.gdp += F.gdp * sh * .8
	T.pop += F.pop * sh
	F.gdp *= 1.0 - sh
	F.pop *= 1.0 - sh
	G[from].tri = maxi(1, G[from].tri - n)
	G[to].tri += n


static func _repay(sim: Variant, from: int, to: int, k: float) -> void:
	var F := Polity.of(sim, from)
	var x: float = F.gdp * k
	F.treasury -= x
	Polity.of(sim, to).treasury += x
	PolEvents.feed(sim, "war", "", "coins", "%s сплачує репарації державі %s: %s" % [sim.states[from].name, sim.states[to].name, "$%.1f млрд" % x])


## the AI sides: they make peace when the goal is reached, when they lose, or when weary
static func _ai_peace(sim: Variant, w: Dictionary, R: Mulberry) -> void:
	var me := int(sim.CO.pol.me)
	if int(sim.CO.pol.month) - int(w.from) < 3:
		return
	var s := score(sim, w)
	for who in [w.a, w.b]:
		if who == me:
			continue
		var my_s: float = s if who == w.a else -s
		var terms := ""
		if who == w.a and my_s >= 60:
			terms = "goal"
		elif who == w.b and my_s >= 60:
			terms = "rep"
		elif my_s <= -55 or army(sim, who).weary > 75:
			terms = "white" if my_s > -70 else "yield"
		elif army(sim, who).weary > 50 and w.status == "war" and R.next() < .3:
			terms = "truce"
		if terms == "":
			continue
		var other: int = w.b if who == w.a else w.a
		if other == me:   # the player answers in «Війни»
			if w.offer.is_empty():
				w.offer = {"from": who, "terms": terms}
				PolEvents.feed(sim, "war", "warn", "handshake", "%s пропонує мир: %s" % [sim.states[who].name, TERMS[terms].to_lower()])
			return
		if R.next() < peace_chance(sim, w, who, terms) + (.3 if terms == "yield" else 0.0):
			_settle(sim, w, who, terms)
			return


## now and then an AI state goes to war: an aggressive one against a weaker neighbour it dislikes
static func _ai_declare(sim: Variant, R: Mulberry) -> void:
	if R.next() > .25 or W_count(sim) >= 3:
		return
	var n: int = sim.states.size()
	var a := int(R.next() * n)
	var me := int(sim.CO.pol.me)
	if a == me or wars_of(sim, a).size() > 0 or army(sim, a).weary > 20:
		return
	var aggr: bool = sim.states[a].ideol in ["aut", "jun", "mon"]
	var best := -1
	var bs := 0.0
	for b in Polity.geo(sim)[a].neighbors:
		if b == me:   # the player's young country is left alone (for now)
			continue
		var rel := PolDip.rel(sim, a, b)
		if rel > (-15 if aggr else -35) or PolDip.has_treaty(sim, a, b, "nap") or PolDip.has_treaty(sim, a, b, "peace") or PolDip.has_treaty(sim, a, b, "truce"):
			continue
		var ratio := power(sim, a) / maxf(1.0, power(sim, b) + _allies_power(sim, a, b))
		if ratio > 1.3 and ratio - rel / 100.0 > bs:
			bs = ratio - rel / 100.0
			best = b
	if best >= 0:
		var goal := "claim"
		if not _target(sim, a, best, "restore").is_empty():
			goal = "restore"
		var w := declare(sim, a, best, goal)
		for u in army(sim, a).units:
			u.at = w.id


static func W_count(sim: Variant) -> int:
	return sim.CO.pol.war.wars.size()


static func _allies_power(sim: Variant, a: int, b: int) -> float:
	var x := 0.0
	for c in _defenders(sim, a, b):
		x += power(sim, c) * .5
	return x


## the AI's formations: all to its wars (half kept home by a defender), none left idle at a war that ended
static func _ai_assign(sim: Variant) -> void:
	var me := int(sim.CO.pol.me)
	for cid in sim.CO.pol.war.army:
		var c := int(cid)
		if c == me:
			for u in army(sim, c).units:   # the player's formations at a war that ended come home
				if int(u.at) >= 0 and war(sim, int(u.at)) == null:
					u.at = -1
			continue
		var ws := wars_of(sim, c).filter(func(w): return w.status == "war")
		var us: Array = army(sim, c).units
		for i in us.size():
			var u: Dictionary = us[i]
			if int(u.at) >= 0 and war(sim, int(u.at)) == null:
				u.at = -1
			if int(u.at) == -1 and ws.size() and (side_of(ws[0], c) == "a" or i % 2 == 0):
				u.at = ws[i % ws.size()].id


## the occupied and annexed triangles for the map: one byte a triangle (the lattice order), the holder + 1;
## 128 + the owner + 1 for annexed land (drawn plain in the new owner's colour), the occupied hatched
static func occ_bytes(sim: Variant) -> PackedByteArray:
	var W: Dictionary = sim.CO.pol.war
	var out := PackedByteArray()
	out.resize(sim.world_d.sql.size())
	for t in W.ann:
		out[int(t)] = 128 + int(W.ann[t]) + 1
	for t in W.occ:
		out[int(t)] = int(W.occ[t]) + 1
	return out
