class_name PolTech
extends RefCounted
## «Держава», the tree of development: the eras (I, II, III for now), each with its lines of diamonds. A diamond
## costs development points (the people make them) and resources; it opens the next one in its line, a new
## building or a bonus. The next era opens with one whole line of the era done and the population grown to the
## era's goal. The state: CO.pol.tech = {era, done: [ids], pts}; the sum of the effects in S.tk (the player's).

const ERA_R := ["I", "II", "III"]
const ERA_N := ["Первісне господарство", "Аграрна епоха", "Епоха металів"]
const ERA_GOAL := [1000, 10000, 50000]   # the population to reach before the next era
## per era: its six lines (industry, energy, the military, logistics, society, farming), three diamonds each
const LINES := [
	[
		{"id": "ind", "n": "Промисловість", "ic": "factory", "nodes": [
			{"id": "1ind1", "n": "Кам'яні знаряддя", "ic": "gear", "pts": 10, "res": {}, "eff": {"food": 0.15, "wood": 0.15}},
			{"id": "1ind2", "n": "Лісозаготівля", "ic": "tree", "pts": 25, "res": {"wood": 20}, "eff": {"b_woodcut": 1}},
			{"id": "1ind3", "n": "Обробка дерева", "ic": "factory", "pts": 45, "res": {"wood": 40, "stone": 20}, "eff": {"wood": 0.25, "house": 30}}]},
		{"id": "en", "n": "Енергетика", "ic": "flame", "nodes": [
			{"id": "1en1", "n": "Вогонь", "ic": "flame", "pts": 10, "res": {}, "eff": {"org": 100, "food": 0.1}},
			{"id": "1en2", "n": "Дрова", "ic": "layers", "pts": 25, "res": {"wood": 20}, "eff": {"wood": 0.2}},
			{"id": "1en3", "n": "Деревне вугілля", "ic": "coal", "pts": 45, "res": {"wood": 40, "stone": 20}, "eff": {"pts": 0.15}}]},
		{"id": "mil", "n": "Військова справа", "ic": "shield", "nodes": [
			{"id": "1mil1", "n": "Самозахист", "ic": "shield", "pts": 10, "res": {}, "eff": {"org": 100}},
			{"id": "1mil2", "n": "Ополчення", "ic": "users", "pts": 25, "res": {"wood": 20}, "eff": {"org": 200}},
			{"id": "1mil3", "n": "Укріплення", "ic": "building", "pts": 45, "res": {"wood": 40, "stone": 20}, "eff": {"b_stonehouse": 1, "house": 30}}]},
		{"id": "log", "n": "Логістика", "ic": "road", "nodes": [
			{"id": "1log1", "n": "Стежки", "ic": "road", "pts": 10, "res": {}, "eff": {"road": 0.35}},
			{"id": "1log2", "n": "Ручне перенесення", "ic": "box", "pts": 25, "res": {"wood": 20}, "eff": {"b_quarry": 1}},
			{"id": "1log3", "n": "Склади", "ic": "sack", "pts": 45, "res": {"wood": 40, "stone": 20}, "eff": {"house": 30, "food": 0.1}}]},
		{"id": "soc", "n": "Суспільство", "ic": "users", "nodes": [
			{"id": "1soc1", "n": "Поселення", "ic": "house", "pts": 10, "res": {}, "eff": {"b_house": 1}},
			{"id": "1soc2", "n": "Розподіл праці", "ic": "users", "pts": 25, "res": {"wood": 20}, "eff": {"pts": 0.25, "food": 0.1}},
			{"id": "1soc3", "n": "Управління", "ic": "gavel", "pts": 45, "res": {"wood": 40, "stone": 20}, "eff": {"org": 500, "towns": 1}}]},
		{"id": "agr", "n": "Сільське господарство", "ic": "wheat", "nodes": [
			{"id": "1agr1", "n": "Збирання", "ic": "leaf", "pts": 10, "res": {}, "eff": {"food": 0.25}},
			{"id": "1agr2", "n": "Землеробство", "ic": "wheat", "pts": 25, "res": {"wood": 20}, "eff": {"b_field": 1}},
			{"id": "1agr3", "n": "Зберігання їжі", "ic": "box", "pts": 45, "res": {"wood": 40, "stone": 20}, "eff": {"food": 0.2, "house": 30}}]}
	],
	[
		{"id": "ind", "n": "Промисловість", "ic": "factory", "nodes": [
			{"id": "2ind1", "n": "Лісопилки", "ic": "tree", "pts": 90, "res": {"wood": 80, "stone": 40}, "eff": {"wood": 0.4}},
			{"id": "2ind2", "n": "Гончарство", "ic": "box", "pts": 150, "res": {"wood": 120, "stone": 80, "food": 120}, "eff": {"food": 0.15, "house": 60}},
			{"id": "2ind3", "n": "Цегельні", "ic": "building", "pts": 230, "res": {"wood": 160, "stone": 160, "food": 200}, "eff": {"house": 150, "stone": 0.2}}]},
		{"id": "en", "n": "Енергетика", "ic": "flame", "nodes": [
			{"id": "2en1", "n": "Водяні млини", "ic": "wave", "pts": 90, "res": {"wood": 80, "stone": 40}, "eff": {"food": 0.25}},
			{"id": "2en2", "n": "Вітряні млини", "ic": "wind", "pts": 150, "res": {"wood": 120, "stone": 80, "food": 120}, "eff": {"food": 0.25}},
			{"id": "2en3", "n": "Печі", "ic": "flame", "pts": 230, "res": {"wood": 160, "stone": 160, "food": 200}, "eff": {"stone": 0.3, "pts": 0.15}}]},
		{"id": "mil", "n": "Військова справа", "ic": "shield", "nodes": [
			{"id": "2mil1", "n": "Організація війська", "ic": "users", "pts": 90, "res": {"wood": 80, "stone": 40}, "eff": {"org": 1500}},
			{"id": "2mil2", "n": "Спорядження", "ic": "shield", "pts": 150, "res": {"wood": 120, "stone": 80, "food": 120}, "eff": {"org": 1000}},
			{"id": "2mil3", "n": "Оборона міст", "ic": "target", "pts": 230, "res": {"wood": 160, "stone": 160, "food": 200}, "eff": {"org": 1500, "house": 80}}]},
		{"id": "log", "n": "Логістика", "ic": "road", "nodes": [
			{"id": "2log1", "n": "Ґрунтові дороги", "ic": "road", "pts": 90, "res": {"wood": 80, "stone": 40}, "eff": {"road": 0.3}},
			{"id": "2log2", "n": "Вози", "ic": "truck", "pts": 150, "res": {"wood": 120, "stone": 80, "food": 120}, "eff": {"wood": 0.2, "stone": 0.2}},
			{"id": "2log3", "n": "Торгові шляхи", "ic": "trade", "pts": 230, "res": {"wood": 160, "stone": 160, "food": 200}, "eff": {"pts": 0.25, "food": 0.15}}]},
		{"id": "soc", "n": "Суспільство", "ic": "users", "nodes": [
			{"id": "2soc1", "n": "Писемність", "ic": "book", "pts": 90, "res": {"wood": 80, "stone": 40}, "eff": {"pts": 0.35}},
			{"id": "2soc2", "n": "Податки", "ic": "coins", "pts": 150, "res": {"wood": 120, "stone": 80, "food": 120}, "eff": {"org": 2000}},
			{"id": "2soc3", "n": "Міста", "ic": "building", "pts": 230, "res": {"wood": 160, "stone": 160, "food": 200}, "eff": {"org": 3000, "house": 200}}]},
		{"id": "agr", "n": "Сільське господарство", "ic": "wheat", "nodes": [
			{"id": "2agr1", "n": "Тваринництво", "ic": "heart", "pts": 90, "res": {"wood": 80, "stone": 40}, "eff": {"food": 0.3}},
			{"id": "2agr2", "n": "Іригація", "ic": "wave", "pts": 150, "res": {"wood": 120, "stone": 80, "food": 120}, "eff": {"food": 0.35}},
			{"id": "2agr3", "n": "Сівозміна", "ic": "refresh", "pts": 230, "res": {"wood": 160, "stone": 160, "food": 200}, "eff": {"food": 0.3, "house": 60}}]}
	],
	[
		{"id": "ind", "n": "Промисловість", "ic": "factory", "nodes": [
			{"id": "3ind1", "n": "Гірнича справа", "ic": "ore", "pts": 380, "res": {"wood": 300, "stone": 250}, "eff": {"stone": 0.4}},
			{"id": "3ind2", "n": "Металургія", "ic": "beam", "pts": 580, "res": {"wood": 450, "stone": 400, "food": 400}, "eff": {"wood": 0.3, "stone": 0.3}},
			{"id": "3ind3", "n": "Ковальство", "ic": "gear", "pts": 850, "res": {"wood": 600, "stone": 600, "food": 600}, "eff": {"food": 0.2, "wood": 0.2, "stone": 0.2}}]},
		{"id": "en", "n": "Енергетика", "ic": "flame", "nodes": [
			{"id": "3en1", "n": "Паливні печі", "ic": "flame", "pts": 380, "res": {"wood": 300, "stone": 250}, "eff": {"pts": 0.2}},
			{"id": "3en2", "n": "Теплова енергія", "ic": "bolt", "pts": 580, "res": {"wood": 450, "stone": 400, "food": 400}, "eff": {"house": 150}},
			{"id": "3en3", "n": "Промислове тепло", "ic": "factory", "pts": 850, "res": {"wood": 600, "stone": 600, "food": 600}, "eff": {"wood": 0.3, "stone": 0.3}}]},
		{"id": "mil", "n": "Військова справа", "ic": "shield", "nodes": [
			{"id": "3mil1", "n": "Піхота", "ic": "fist", "pts": 380, "res": {"wood": 300, "stone": 250}, "eff": {"org": 8000}},
			{"id": "3mil2", "n": "Регулярні війська", "ic": "swords", "pts": 580, "res": {"wood": 450, "stone": 400, "food": 400}, "eff": {"org": 8000}},
			{"id": "3mil3", "n": "Фортифікації", "ic": "shield", "pts": 850, "res": {"wood": 600, "stone": 600, "food": 600}, "eff": {"org": 6000, "house": 200}}]},
		{"id": "log", "n": "Логістика", "ic": "road", "nodes": [
			{"id": "3log1", "n": "Кам'яні дороги", "ic": "road", "pts": 380, "res": {"wood": 300, "stone": 250}, "eff": {"road": 0.3}},
			{"id": "3log2", "n": "Мости", "ic": "layers", "pts": 580, "res": {"wood": 450, "stone": 400, "food": 400}, "eff": {"house": 150}},
			{"id": "3log3", "n": "Вантажні вози", "ic": "truck", "pts": 850, "res": {"wood": 600, "stone": 600, "food": 600}, "eff": {"wood": 0.3, "stone": 0.3}}]},
		{"id": "soc", "n": "Суспільство", "ic": "users", "nodes": [
			{"id": "3soc1", "n": "Закони", "ic": "gavel", "pts": 380, "res": {"wood": 300, "stone": 250}, "eff": {"org": 10000}},
			{"id": "3soc2", "n": "Адміністрація", "ic": "doc", "pts": 580, "res": {"wood": 450, "stone": 400, "food": 400}, "eff": {"org": 15000}},
			{"id": "3soc3", "n": "Освіта", "ic": "book", "pts": 850, "res": {"wood": 600, "stone": 600, "food": 600}, "eff": {"pts": 0.5}}]},
		{"id": "agr", "n": "Сільське господарство", "ic": "wheat", "nodes": [
			{"id": "3agr1", "n": "Металеві знаряддя", "ic": "gear", "pts": 380, "res": {"wood": 300, "stone": 250}, "eff": {"food": 0.35}},
			{"id": "3agr2", "n": "Плуг", "ic": "wheat", "pts": 580, "res": {"wood": 450, "stone": 400, "food": 400}, "eff": {"food": 0.4}},
			{"id": "3agr3", "n": "Зерносховища", "ic": "box", "pts": 850, "res": {"wood": 600, "stone": 600, "food": 600}, "eff": {"food": 0.25, "house": 200}}]}
	]
]
const RES_N := {"food": "їжа", "wood": "деревина", "stone": "камінь"}
const EFF_N := {"food": "Їжі більше на %d%%", "wood": "Деревини більше на %d%%", "stone": "Каменю більше на %d%%", "house": "Житла в кожному поселенні +%d",
	"org": "Організованість +%d людей", "pts": "Очки розвитку +%d%%", "road": "Дороги дешевші на %d%%", "b_field": "Відкриває будівлю «Поле»",
	"b_woodcut": "Відкриває будівлю «Лісоруби»", "b_quarry": "Відкриває будівлю «Каменярі»", "b_house": "Відкриває будівлю «Хати»",
	"b_stonehouse": "Відкриває будівлю «Кам'яні будинки»", "towns": "Можна засновувати нові поселення"}


static func init(sim: Variant) -> void:
	sim.CO.pol.tech = {"era": 1, "done": [], "pts": 0.0}
	for cid in sim.CO.pol.st:
		sim.CO.pol.st[cid].tk = {}


static func st(sim: Variant) -> Dictionary:
	return sim.CO.pol.get("tech", {})


## (kept for the modules that ask: the player's sum of an effect)
static func of(sim: Variant, _cid: int) -> Dictionary:
	return st(sim)


static func k(S: Dictionary, key: String) -> float:
	return float(S.get("tk", {}).get(key, 0.0))


static func out_k(S: Dictionary, _g: String) -> float:
	return 1.0


static func node(id: String) -> Dictionary:
	for e in LINES.size():
		for L in LINES[e]:
			for i in L.nodes.size():
				if L.nodes[i].id == id:
					var n: Dictionary = L.nodes[i].duplicate()
					n.era = e + 1
					n.line = L.id
					n.i = i
					n.prev = L.nodes[i - 1].id if i > 0 else ""
					return n
	return {}


static func has(sim: Variant, id: String) -> bool:
	return st(sim).get("done", []).has(id)


static func available(sim: Variant, _cid: int, id: String) -> bool:
	var n := node(id)
	var T := st(sim)
	if n.is_empty() or T.done.has(id) or int(n.era) > int(T.era):
		return false
	return n.prev == "" or T.done.has(n.prev)


static func line_done(sim: Variant, era: int) -> bool:
	for L in LINES[era - 1]:
		if L.nodes.all(func(n): return has(sim, n.id)):
			return true
	return false


static func _sum(sim: Variant, cid: int) -> void:
	var tk := {}
	for id in st(sim).done:
		var n := node(id)
		for e in n.get("eff", {}):
			tk[e] = float(tk.get(e, 0.0)) + float(n.eff[e])
	Polity.of(sim, cid).tk = tk


## what a diamond does, a line each
static func effects(id: String) -> String:
	var out := []
	var n := node(id)
	for e in n.get("eff", {}):
		var v: float = n.eff[e]
		if e.begins_with("b_") or e == "towns":
			out.append(EFF_N[e])
		elif e in ["house", "org"]:
			out.append(EFF_N[e] % int(v))
		else:
			out.append(EFF_N[e] % int(round(v * 100)))
	return " · ".join(out)


static func cost_text(id: String) -> String:
	var n := node(id)
	var parts := ["%d очок розвитку" % int(n.pts)]
	for r in n.res:
		parts.append("%s %d" % [RES_N[r], int(n.res[r])])
	return ", ".join(parts)


static func why_not(sim: Variant, id: String) -> String:
	var n := node(id)
	var T := st(sim)
	if T.done.has(id):
		return "Уже відкрито"
	if int(n.era) > int(T.era):
		return "Відкривається в епоху %s" % ERA_R[int(n.era) - 1]
	if n.prev != "" and not T.done.has(n.prev):
		return "Спершу «%s»" % node(n.prev).n
	if float(T.pts) < float(n.pts):
		return "Бракує очок розвитку"
	var P := PolProd.of(sim)
	for r in n.res:
		if float(P.stock.get(r, 0.0)) < float(n.res[r]):
			return "Бракує: %s" % RES_N[r]
	return ""


static func act_research(sim: Variant, id: String) -> Dictionary:
	var why := why_not(sim, id)
	if why != "":
		return {"tone": "warn", "t": "Не відкрито", "d": why}
	var n := node(id)
	var T := st(sim)
	var P := PolProd.of(sim)
	T.pts = float(T.pts) - float(n.pts)
	for r in n.res:
		P.stock[r] = float(P.stock[r]) - float(n.res[r])
	T.done.append(id)
	_sum(sim, int(sim.CO.pol.me))
	PolEvents.feed(sim, "tech", "good", n.ic, "Відкрито: %s" % n.n, effects(id))
	return {"tone": "good", "t": "Відкрито: %s" % n.n, "d": effects(id)}


static func advance_why(sim: Variant) -> String:
	var T := st(sim)
	var e: int = int(T.era)
	if e >= ERA_R.size():
		return "Це остання епоха поки що"
	if not line_done(sim, e):
		return "Відкрийте повністю хоча б одну лінію епохи %s" % ERA_R[e - 1]
	if PolProd.population(sim) < ERA_GOAL[e - 1]:
		return "Населення має сягнути %s" % Ui.grp(ERA_GOAL[e - 1])
	return ""


static func act_advance(sim: Variant) -> Dictionary:
	var why := advance_why(sim)
	if why != "":
		return {"tone": "warn", "t": "Ще рано", "d": why}
	var T := st(sim)
	T.era = int(T.era) + 1
	PolEvents.feed(sim, "tech", "good", "star", "Нова епоха: %s" % ERA_N[int(T.era) - 1], "Відкрито нові лінії розвитку.")
	return {"tone": "good", "t": "Епоха %s: %s" % [ERA_R[int(T.era) - 1], ERA_N[int(T.era) - 1]], "d": "Нові лінії в дереві розвитку"}


## (the world's monthly turn: nothing here — the points come every day with the people, PolProd.day)
static func month(_sim: Variant) -> void:
	pass


static func points(sim: Variant, _cid: int) -> float:   # a month
	return PolProd.population(sim) / 150.0 * 30.0 * (1.0 + k(Polity.of(sim, int(sim.CO.pol.me)), "pts"))
