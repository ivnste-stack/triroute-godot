class_name PolTech
extends RefCounted
## «Держава», the technology tree: five branches (industry, energy, the military, logistics, society) of five
## technologies each, every one after the one before it in its branch (and some after another branch's too). A country
## researches one at a time with its research points: the education line of its budget, its level of
## technology, scientific cooperation treaties and a scientific bloc. A technology done changes the
## simulation itself: the plants' output and wear, the energy they take, the transport's capacity, the
## armies' strength, cost and supply, stability, corruption, growth, how often deposits are found.
## The state: CO.pol.tech.st[cid] = {done: [ids], cur: id, prog: points}; the sum of the effects in S.tk.

const BR := {"ind": ["Промисловість", "factory"], "en": ["Енергетика", "bolt"], "mil": ["Військова справа", "swords"], "log": ["Логістика", "truck"], "soc": ["Суспільство", "users"]}
const BR_ORDER := ["ind", "en", "mil", "log", "soc"]
const T := {
	"mech": {"n": "Механізація виробництва", "ic": "gear", "br": "ind", "tier": 1, "cost": 20, "req": [], "eff": {"out": .05}},
	"geo": {"n": "Геологорозвідка", "ic": "ore", "br": "ind", "tier": 2, "cost": 30, "req": ["mech"], "eff": {"raw": .10, "disc": 1.0}},
	"auto": {"n": "Автоматизація", "ic": "factory", "br": "ind", "tier": 3, "cost": 45, "req": ["geo"], "eff": {"out": .08, "wear": .25}},
	"chem": {"n": "Сучасна хімія й агротехніка", "ic": "wheat", "br": "ind", "tier": 4, "cost": 55, "req": ["auto"], "eff": {"agro": .15}},
	"semi": {"n": "Напівпровідники", "ic": "cpu", "br": "ind", "tier": 5, "cost": 70, "req": ["chem", "grid"], "eff": {"hi": .18}},
	"grid": {"n": "Енергомережі", "ic": "coil", "br": "en", "tier": 1, "cost": 20, "req": [], "eff": {"en_use": .08}},
	"plants": {"n": "Ефективні електростанції", "ic": "bolt", "br": "en", "tier": 2, "cost": 35, "req": ["grid"], "eff": {"en_out": .12}},
	"atom": {"n": "Атомна енергетика нового покоління", "ic": "atom", "br": "en", "tier": 3, "cost": 55, "req": ["plants"], "eff": {"en_out": .10}},
	"renew": {"n": "Відновлювана енергетика", "ic": "wind", "br": "en", "tier": 4, "cost": 60, "req": ["atom"], "eff": {"en_out": .08, "stab": 2.0}},
	"smart": {"n": "Розумні енергомережі", "ic": "spark", "br": "en", "tier": 5, "cost": 75, "req": ["renew"], "eff": {"en_use": .12}},
	"drill": {"n": "Сучасна підготовка військ", "ic": "target", "br": "mil", "tier": 1, "cost": 20, "req": [], "eff": {"mil": .05}},
	"armor": {"n": "Бронетехніка", "ic": "shield", "br": "mil", "tier": 2, "cost": 35, "req": ["drill"], "eff": {"mil": .08}},
	"mlog": {"n": "Військова логістика", "ic": "fuel", "br": "mil", "tier": 3, "cost": 40, "req": ["armor", "rail"], "eff": {"supply": .25}},
	"drones": {"n": "Безпілотники", "ic": "plane", "br": "mil", "tier": 4, "cost": 60, "req": ["mlog", "semi"], "eff": {"mil": .12, "eq_cost": .10}},
	"net": {"n": "Мережецентрична війна", "ic": "cyber", "br": "mil", "tier": 5, "cost": 80, "req": ["drones"], "eff": {"mil": .12}},
	"roads": {"n": "Сучасні автомагістралі", "ic": "road", "br": "log", "tier": 1, "cost": 20, "req": [], "eff": {"cap": .06}},
	"rail": {"n": "Швидкісна залізниця", "ic": "train", "br": "log", "tier": 2, "cost": 35, "req": ["roads"], "eff": {"cap": .08}},
	"ports": {"n": "Контейнерні порти", "ic": "ship", "br": "log", "tier": 3, "cost": 40, "req": ["rail"], "eff": {"cap": .06}},
	"pipes": {"n": "Трубопроводи", "ic": "gas", "br": "log", "tier": 4, "cost": 45, "req": ["ports"], "eff": {"cap": .06, "en_use": .03}},
	"dlog": {"n": "Цифрова логістика", "ic": "layers", "br": "log", "tier": 5, "cost": 70, "req": ["pipes"], "eff": {"cap": .10}},
	"health": {"n": "Сучасна медицина", "ic": "heart", "br": "soc", "tier": 1, "cost": 20, "req": [], "eff": {"stab": 3.0}},
	"school": {"n": "Освітня реформа", "ic": "book", "br": "soc", "tier": 2, "cost": 30, "req": ["health"], "eff": {"growth": .2, "res": .10}},
	"egov": {"n": "Електронний уряд", "ic": "doc", "br": "soc", "tier": 3, "cost": 45, "req": ["school"], "eff": {"corr": 6.0}},
	"welfare": {"n": "Соціальна держава", "ic": "users", "br": "soc", "tier": 4, "cost": 55, "req": ["egov"], "eff": {"stab": 4.0}},
	"ai": {"n": "Штучний інтелект", "ic": "bulb", "br": "soc", "tier": 5, "cost": 85, "req": ["welfare", "semi"], "eff": {"growth": .4, "res": .20}}}
## what an effect does, a whole phrase each
const EFF_N := {"out": "Випуск усіх підприємств +%d%%", "raw": "Видобуток сировини +%d%%", "disc": "Нові родовища знаходять удвічі частіше",
	"wear": "Знос підприємств −%d%%", "agro": "Зерно, продукти й добрива +%d%%", "hi": "Мікрочипи, ліки й техніка +%d%%",
	"en_use": "Підприємства споживають на %d%% менше енергії", "en_out": "Вироблення енергії +%d%%", "mil": "Сила армій +%d%%",
	"supply": "Армії потребують на %d%% менше пального й продуктів", "eq_cost": "Військова техніка дешевша на %d%%",
	"cap": "Пропускна здатність транспорту +%d%%", "stab": "Стабільність +%d", "growth": "Ріст ВВП +%.1f%% на рік",
	"corr": "Корупція −%d", "res": "Дослідження швидші на %d%%"}
const AGRO := ["grain", "food", "fert"]
const HI := ["chips", "pharma", "mach"]


static func init(sim: Variant) -> void:
	var st := {}
	for cid in sim.CO.pol.st:
		st[str(cid)] = {"done": [], "cur": "", "prog": 0.0, "pts": 0.0}
		sim.CO.pol.st[cid].tk = {}
	sim.CO.pol.tech = {"st": st}


static func of(sim: Variant, cid: int) -> Dictionary:
	return sim.CO.pol.tech.st.get(str(cid), {})


static func k(S: Dictionary, key: String) -> float:
	return float(S.get("tk", {}).get(key, 0.0))


## the output of a plant of a good: the technologies of its country
static func out_k(S: Dictionary, g: String) -> float:
	var x := 1.0 + k(S, "out")
	if PolEcon.GOODS[g].has("raw"):
		x += k(S, "raw")
	if g == "energy":
		x += k(S, "en_out")
	if AGRO.has(g):
		x += k(S, "agro")
	if HI.has(g):
		x += k(S, "hi")
	return x


static func available(sim: Variant, cid: int, id: String) -> bool:
	var R := of(sim, cid)
	if R.done.has(id):
		return false
	for q in T[id].req:
		if not R.done.has(q):
			return false
	return true


## the research points a month: the education money, the level of technology, cooperation
static func points(sim: Variant, cid: int) -> float:
	var S := Polity.of(sim, cid)
	var edu: float = Polity.budget(S) * S.alloc.edu / 12.0
	var p: float = 2.5 + sqrt(maxf(0.0, edu)) * 5.0 + S.tech * .02   # the root: a small country is not left hopeless
	p *= 1.0 + k(S, "res")
	if sim.CO.pol.has("dip"):
		p *= 1.0 + .15 * mini(2, PolDip.partners(sim, cid, "science").size())
		var A: Variant = PolDip.ally_of(sim, cid)
		if A != null and A.type == "sci":
			p *= 1.25
	return p


static func _sum(sim: Variant, cid: int) -> void:
	var tk := {}
	for id in of(sim, cid).done:
		for e in T[id].eff:
			tk[e] = float(tk.get(e, 0.0)) + float(T[id].eff[e])
	Polity.of(sim, cid).tk = tk


static func month(sim: Variant) -> void:
	if not sim.CO.pol.has("tech"):
		return
	var me := int(sim.CO.pol.me)
	var R := Mulberry.new((sim.seed_value * 61 + int(sim.CO.pol.month) * 3001) & 0xFFFFFFFF)
	for cid in sim.CO.pol.tech.st:
		var c := int(cid)
		var Rs: Dictionary = sim.CO.pol.tech.st[cid]
		if Rs.cur == "" and c != me:
			Rs.cur = _ai_pick(sim, c)
		var p := points(sim, c)
		Rs.pts = p
		if Rs.cur == "":
			Rs.prog = minf(Rs.prog + p, 60.0)   # points kept for the next one (not without end)
			continue
		Rs.prog += p
		var cost: float = T[Rs.cur].cost
		if Rs.prog >= cost:
			Rs.prog -= cost
			var id: String = Rs.cur
			Rs.done.append(id)
			Rs.cur = ""
			_sum(sim, c)
			Polity.of(sim, c).tech += 2.0
			if c == me:
				PolEvents.feed(sim, "tech", "good", "atom", "%s завершила дослідження: %s" % [sim.states[c].name, T[id].n], effects(id))
			elif T[id].tier >= 4 and R.next() < .3:
				PolEvents.feed(sim, "tech", "", "atom", "%s завершила дослідження: %s" % [sim.states[c].name, T[id].n], effects(id))


## the text of what a technology does
static func effects(id: String) -> String:
	var out := []
	for e in T[id].eff:
		var v: float = T[id].eff[e]
		if e == "disc":
			out.append(EFF_N[e])
		elif e == "growth":
			out.append(EFF_N[e] % v)
		elif e in ["stab", "corr"]:
			out.append(EFF_N[e] % int(v))
		else:
			out.append(EFF_N[e] % int(round(v * 100)))
	return " · ".join(out)


## the AI: the cheapest open technology of the branches its country leans to
static func _ai_pick(sim: Variant, cid: int) -> String:
	var S := Polity.of(sim, cid)
	var lean := {"ind": 1.0, "en": 1.0, "mil": 1.0, "log": 1.0, "soc": 1.0}
	match S.spec:
		"tech":
			lean.ind = .6
			lean.soc = .7
		"energy":
			lean.en = .6
		"sea":
			lean.log = .6
		"ore", "ind":
			lean.ind = .7
		"agro":
			lean.soc = .8
	if sim.states[cid].ideol in ["aut", "jun"]:
		lean.mil = .5
	var best := ""
	var bv := 1e9
	for id in T:
		if available(sim, cid, id):
			var v: float = T[id].cost * lean[T[id].br]
			if v < bv:
				bv = v
				best = id
	return best


static func act_research(sim: Variant, id: String) -> Dictionary:
	var me := int(sim.CO.pol.me)
	if not available(sim, me, id):
		return {"tone": "warn", "t": "Недоступно", "d": "Спершу дослідіть попередні технології"}
	of(sim, me).cur = id
	return {"tone": "", "t": "Дослідження: %s" % T[id].n, "d": ""}
