class_name PolTech
extends RefCounted
## «Держава», the tree of development: the eras (I, II, III for now), each with its lines of diamonds. A diamond
## costs development points (the people make them) and resources; it opens the next one in its line, a new
## building or a bonus. The next era opens with one whole line of the era done and the population grown to the
## era's goal. The state: CO.pol.tech = {era, done: [ids], pts}; the sum of the effects in S.tk (the player's).

const ERA_R := ["I", "II", "III"]
const ERA_N := ["Перші поселення", "Бронзова доба", "Залізна доба"]
const ERA_GOAL := [1000, 10000, 50000]   # the population to reach before the next era
## per era: its lines, each a name, an icon and its diamonds in order
const LINES := [
	[
		{"id": "agri", "n": "Сільське господарство", "ic": "wheat", "nodes": [
			{"id": "a1", "n": "Збиральництво", "ic": "leaf", "pts": 10, "res": {}, "eff": {"food": .25}},
			{"id": "a2", "n": "Землеробство", "ic": "wheat", "pts": 25, "res": {"food": 30}, "eff": {"b_field": 1}},
			{"id": "a3", "n": "Знаряддя праці", "ic": "gear", "pts": 40, "res": {"wood": 30, "stone": 10}, "eff": {"food": .25}},
			{"id": "a4", "n": "Зерносховища", "ic": "box", "pts": 60, "res": {"wood": 40, "stone": 30}, "eff": {"food": .2, "house": 30}}]},
		{"id": "wood", "n": "Деревообробка", "ic": "tree", "nodes": [
			{"id": "w1", "n": "Кам'яна сокира", "ic": "tree", "pts": 8, "res": {}, "eff": {"b_woodcut": 1}},
			{"id": "w2", "n": "Колоди", "ic": "layers", "pts": 25, "res": {"wood": 20}, "eff": {"wood": .3}},
			{"id": "w3", "n": "Теслярство", "ic": "house", "pts": 40, "res": {"wood": 40}, "eff": {"house": 40}},
			{"id": "w4", "n": "Майстерні", "ic": "factory", "pts": 60, "res": {"wood": 60, "stone": 20}, "eff": {"wood": .4}}]},
		{"id": "stone", "n": "Каменярство", "ic": "layers", "nodes": [
			{"id": "s1", "n": "Збір каміння", "ic": "layers", "pts": 12, "res": {"wood": 10}, "eff": {"road": .25}},
			{"id": "s2", "n": "Каменоломні", "ic": "ore", "pts": 25, "res": {"wood": 25}, "eff": {"b_quarry": 1}},
			{"id": "s3", "n": "Обробка каменю", "ic": "gear", "pts": 40, "res": {"wood": 20, "stone": 30}, "eff": {"stone": .4}},
			{"id": "s4", "n": "Мурування", "ic": "building", "pts": 60, "res": {"stone": 60}, "eff": {"b_stonehouse": 1}}]},
		{"id": "settle", "n": "Поселення", "ic": "house", "nodes": [
			{"id": "h1", "n": "Хати", "ic": "house", "pts": 10, "res": {"wood": 15}, "eff": {"b_house": 1}},
			{"id": "h2", "n": "Стежки", "ic": "road", "pts": 25, "res": {"wood": 20}, "eff": {"road": .35}},
			{"id": "h3", "n": "Нові поселення", "ic": "pin", "pts": 40, "res": {"wood": 40, "food": 60}, "eff": {"towns": 1}},
			{"id": "h4", "n": "Громада", "ic": "users", "pts": 60, "res": {"wood": 40, "stone": 30, "food": 60}, "eff": {"house": 50, "pts": .25}}]},
		{"id": "gov", "n": "Устрій", "ic": "gavel", "nodes": [
			{"id": "g1", "n": "Старійшини", "ic": "users", "pts": 12, "res": {}, "eff": {"org": 150}},
			{"id": "g2", "n": "Звичаї", "ic": "book", "pts": 25, "res": {"food": 40}, "eff": {"org": 200}},
			{"id": "g3", "n": "Вождь", "ic": "crown", "pts": 45, "res": {"wood": 30, "food": 60}, "eff": {"org": 300}},
			{"id": "g4", "n": "Закони", "ic": "gavel", "pts": 65, "res": {"stone": 40, "food": 80}, "eff": {"org": 500, "pts": .25}}]}],
	[
		{"id": "craft", "n": "Ремесла", "ic": "gear", "nodes": [
			{"id": "c1", "n": "Гончарство", "ic": "box", "pts": 80, "res": {"wood": 60, "stone": 40}, "eff": {"food": .15}},
			{"id": "c2", "n": "Ткацтво", "ic": "layers", "pts": 120, "res": {"food": 150}, "eff": {"house": 60}},
			{"id": "c3", "n": "Виплавка міді", "ic": "coil", "pts": 170, "res": {"wood": 120, "stone": 60}, "eff": {"wood": .25, "stone": .25}},
			{"id": "c4", "n": "Бронза", "ic": "shield", "pts": 240, "res": {"wood": 150, "stone": 120}, "eff": {"food": .2, "wood": .2, "stone": .2}}]},
		{"id": "trade", "n": "Торгівля", "ic": "trade", "nodes": [
			{"id": "t1", "n": "Обмін", "ic": "trade", "pts": 80, "res": {"food": 120}, "eff": {"pts": .15}},
			{"id": "t2", "n": "Ринок", "ic": "chart", "pts": 120, "res": {"wood": 80, "stone": 40}, "eff": {"food": .15}},
			{"id": "t3", "n": "Міра й вага", "ic": "scale", "pts": 170, "res": {"stone": 80}, "eff": {"org": 1500}},
			{"id": "t4", "n": "Каравани", "ic": "truck", "pts": 240, "res": {"wood": 150, "food": 200}, "eff": {"road": .3, "pts": .2}}]},
		{"id": "write", "n": "Писемність", "ic": "book", "nodes": [
			{"id": "l1", "n": "Знаки й лічба", "ic": "doc", "pts": 90, "res": {"wood": 40}, "eff": {"pts": .25}},
			{"id": "l2", "n": "Писарі", "ic": "edit", "pts": 130, "res": {"food": 150}, "eff": {"org": 2000}},
			{"id": "l3", "n": "Календар", "ic": "sun", "pts": 180, "res": {"stone": 80}, "eff": {"food": .25}},
			{"id": "l4", "n": "Школи", "ic": "book", "pts": 250, "res": {"wood": 120, "stone": 120}, "eff": {"pts": .4}}]},
		{"id": "eng", "n": "Інженерія", "ic": "road", "nodes": [
			{"id": "e1", "n": "Колесо", "ic": "gear", "pts": 80, "res": {"wood": 100}, "eff": {"road": .25}},
			{"id": "e2", "n": "Вози", "ic": "truck", "pts": 120, "res": {"wood": 150}, "eff": {"wood": .2, "stone": .2}},
			{"id": "e3", "n": "Мости", "ic": "road", "pts": 170, "res": {"wood": 120, "stone": 120}, "eff": {"house": 80}},
			{"id": "e4", "n": "Зрошення", "ic": "wave", "pts": 240, "res": {"stone": 200}, "eff": {"food": .4}}]},
		{"id": "power", "n": "Влада", "ic": "crown", "nodes": [
			{"id": "p1", "n": "Союз племен", "ic": "users", "pts": 90, "res": {"food": 150}, "eff": {"org": 2000}},
			{"id": "p2", "n": "Рада", "ic": "gavel", "pts": 130, "res": {"wood": 100}, "eff": {"org": 2500}},
			{"id": "p3", "n": "Данина", "ic": "coins", "pts": 180, "res": {"food": 250}, "eff": {"pts": .2}},
			{"id": "p4", "n": "Перші закони", "ic": "doc", "pts": 250, "res": {"stone": 200}, "eff": {"org": 5000}}]}],
	[
		{"id": "iron", "n": "Залізо", "ic": "ore", "nodes": [
			{"id": "i1", "n": "Залізна руда", "ic": "ore", "pts": 400, "res": {"wood": 300, "stone": 200}, "eff": {"stone": .3}},
			{"id": "i2", "n": "Кузні", "ic": "flame", "pts": 550, "res": {"wood": 400}, "eff": {"wood": .3}},
			{"id": "i3", "n": "Залізні знаряддя", "ic": "gear", "pts": 700, "res": {"stone": 400}, "eff": {"food": .4}},
			{"id": "i4", "n": "Сталь", "ic": "beam", "pts": 900, "res": {"wood": 500, "stone": 500}, "eff": {"wood": .3, "stone": .3}}]},
		{"id": "mill", "n": "Млини", "ic": "wind", "nodes": [
			{"id": "m1", "n": "Водяні колеса", "ic": "wave", "pts": 400, "res": {"wood": 300}, "eff": {"food": .3}},
			{"id": "m2", "n": "Вітряки", "ic": "wind", "pts": 550, "res": {"wood": 400, "stone": 200}, "eff": {"food": .3}},
			{"id": "m3", "n": "Пекарні", "ic": "flame", "pts": 700, "res": {"stone": 400}, "eff": {"house": 150}},
			{"id": "m4", "n": "Мануфактури", "ic": "factory", "pts": 900, "res": {"wood": 500, "stone": 500}, "eff": {"wood": .4, "stone": .4}}]},
		{"id": "town", "n": "Міста", "ic": "building", "nodes": [
			{"id": "u1", "n": "Мури", "ic": "shield", "pts": 400, "res": {"stone": 500}, "eff": {"house": 150}},
			{"id": "u2", "n": "Акведуки", "ic": "wave", "pts": 550, "res": {"stone": 600}, "eff": {"house": 200}},
			{"id": "u3", "n": "Бруковані дороги", "ic": "road", "pts": 700, "res": {"stone": 600}, "eff": {"road": .3}},
			{"id": "u4", "n": "Міське право", "ic": "doc", "pts": 900, "res": {"wood": 500, "stone": 500}, "eff": {"org": 20000}}]},
		{"id": "state", "n": "Держава", "ic": "flag", "nodes": [
			{"id": "d1", "n": "Монархія", "ic": "crown", "pts": 450, "res": {"food": 600}, "eff": {"org": 10000}},
			{"id": "d2", "n": "Податки", "ic": "coins", "pts": 600, "res": {"food": 800}, "eff": {"pts": .3}},
			{"id": "d3", "n": "Військо", "ic": "swords", "pts": 750, "res": {"wood": 600, "stone": 300}, "eff": {"org": 10000}},
			{"id": "d4", "n": "Кодекс", "ic": "book", "pts": 950, "res": {"stone": 600}, "eff": {"org": 20000, "pts": .3}}]},
		{"id": "sea", "n": "Мореплавство", "ic": "ship", "nodes": [
			{"id": "v1", "n": "Човни", "ic": "anchor", "pts": 400, "res": {"wood": 400}, "eff": {"food": .2}},
			{"id": "v2", "n": "Рибальство", "ic": "wave", "pts": 550, "res": {"wood": 300}, "eff": {"food": .3}},
			{"id": "v3", "n": "Вітрила", "ic": "ship", "pts": 700, "res": {"wood": 600}, "eff": {"pts": .2}},
			{"id": "v4", "n": "Порти", "ic": "anchor", "pts": 900, "res": {"wood": 500, "stone": 500}, "eff": {"house": 200}}]}]]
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
