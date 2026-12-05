class_name PolProd
extends RefCounted
## «Держава», the player's land from scratch. The land has its natural resources where they are: zones of forest,
## of stone and of fertile soil over the triangles (a layer of the map paints them), and deposits — small
## squares on the map — of what lies in each country's ground (oil, gas, coal, uranium, ores, rare metals),
## the ores in the mountains, oil and gas in the lowlands. The player builds production in the towns of the
## country (money, wood and stone: a sawmill and a quarry first) and joins a deposit to a plant by a line along
## the roads; only then does the plant work, and what it makes goes to the country's stores (wood and stone
## for building, the goods to the economy). The map starts empty: the player founds its towns on the
## lattice and lays its roads (over its own land), and a deposit feeds a plant only along them.
## The state: CO.pol.prod.

const ZN := {1: ["Ліс", "tree", "#2e8b4a", "wood"], 2: ["Кам'яні породи", "layers", "#8f99a3", "stone"], 3: ["Родючі ґрунти", "wheat", "#c8a23a", "soil"]}
## every natural resource of the map (a deposit): name, icon, colour
const RN := {"wood": ["Ліс", "tree", "#46b060"], "stone": ["Каміння", "layers", "#b8c2cc"], "soil": ["Родючі ґрунти", "wheat", "#e0bb4a"],
	"clay": ["Глина", "box", "#c47a4a"], "fish": ["Рибальське угіддя", "wave", "#5fb0e8"],
	"copper": ["Мідна руда", "ore", "#e39a5e"], "tin": ["Олов'яна руда", "ore", "#a8b4c0"], "iron": ["Залізна руда", "ore", "#d9775a"]}
const DEP_RES := ["copper", "tin", "iron"]
## the goods of the stores: name, icon, era
const RES := {
	"food": ["Їжа", "wheat", 1], "wood": ["Деревина", "tree", 1], "stone": ["Каміння", "layers", 1], "clay": ["Глина", "box", 1],
	"tools": ["Прості інструменти", "gear", 1], "rope": ["Мотузки / реманент", "coil", 1],
	"planks": ["Дошки", "layers", 2], "brick": ["Цегла", "building", 2], "flour": ["Борошно", "sack", 2], "bread": ["Хліб", "wheat", 2],
	"cloth": ["Тканина", "users", 2], "leather": ["Шкіра", "shield", 2], "ceramics": ["Кераміка", "box", 2],
	"copper_ore": ["Мідна руда", "ore", 3], "tin_ore": ["Олов'яна руда", "ore", 3], "iron_ore": ["Залізна руда", "ore", 3],
	"charcoal": ["Деревне вугілля", "coal", 3], "copper": ["Мідні зливки", "coil", 3], "bronze": ["Бронзові зливки", "shield", 3],
	"iron": ["Залізні зливки", "beam", 3], "itools": ["Інструменти", "gear", 3], "nails": ["Цвяхи", "target", 3], "weapons": ["Проста зброя", "swords", 3]}
## the enterprises (and the settlement's own buildings): their era, the deposit they work (joined by road)
## and what it gives, or what they make from the stores; the hands; the recipe of five cells to build one
const FAC := {
	"woodcut": {"n": "Лісозаготівля", "ic": "tree", "era": 1, "in": ["wood"], "out": {"wood": 40}, "work": 10, "tech": "",
		"recipe": [["wood", 10], ["stone", 6], ["food", 10], ["wood", 6], ["stone", 4]], "d": "Рубає ліс на родовищі, з'єднаному дорогою."},
	"quarry": {"n": "Каменоломня", "ic": "layers", "era": 1, "in": ["stone"], "out": {"stone": 30}, "work": 12, "tech": "",
		"recipe": [["wood", 12], ["food", 10], ["wood", 6], ["stone", 4], ["food", 6]], "d": "Ламає каміння на родовищі, з'єднаному дорогою."},
	"farm": {"n": "Ферма", "ic": "wheat", "era": 1, "in": ["soil"], "out": {"food": 220}, "work": 20, "tech": "",
		"recipe": [["wood", 10], ["food", 15], ["wood", 6], ["stone", 4], ["food", 10]], "d": "Обробляє родючі ґрунти, з'єднані дорогою."},
	"fishery": {"n": "Рибальське угіддя", "ic": "wave", "era": 1, "in": ["fish"], "out": {"food": 160}, "work": 12, "tech": "b_fishery",
		"recipe": [["wood", 12], ["rope", 4], ["food", 8], ["tools", 2], ["wood", 6]], "d": "Ловить рибу на угідді, з'єднаному дорогою."},
	"claypit": {"n": "Глиняний кар'єр", "ic": "box", "era": 1, "in": ["clay"], "out": {"clay": 30}, "work": 10, "tech": "b_claypit",
		"recipe": [["wood", 10], ["stone", 8], ["food", 10], ["tools", 2], ["rope", 2]], "d": "Копає глину на родовищі, з'єднаному дорогою."},
	"toolshop": {"n": "Майстерня первісних інструментів", "ic": "gear", "era": 1, "in": [], "make": [[{"wood": 8, "stone": 4}, {"tools": 8}], [{"wood": 6}, {"rope": 10}]], "work": 8, "tech": "b_toolshop",
		"recipe": [["wood", 15], ["stone", 10], ["food", 10], ["wood", 8], ["stone", 6]], "d": "З деревини й каміння — прості інструменти, мотузки й реманент."},
	"storage": {"n": "Склад", "ic": "sack", "era": 1, "in": [], "store": 400, "work": 2, "tech": "b_storage",
		"recipe": [["wood", 20], ["stone", 15], ["clay", 10], ["food", 10], ["tools", 3]], "d": "Більше місця в коморах: +400 кожного ресурсу."},
	"house": {"n": "Хати", "ic": "house", "era": 1, "in": [], "house": 80, "work": 0, "tech": "b_house",
		"recipe": [["wood", 20], ["clay", 8], ["stone", 6], ["food", 6], ["rope", 3]], "d": "Житло для 80 людей."},
	"sawmill": {"n": "Лісопилка", "ic": "tree", "era": 2, "in": [], "make": [[{"wood": 30}, {"planks": 20}]], "work": 10, "tech": "",
		"recipe": [["wood", 30], ["stone", 20], ["tools", 6], ["rope", 6], ["clay", 10]], "d": "Деревина на дошки."},
	"brickworks": {"n": "Цегельня", "ic": "building", "era": 2, "in": [], "make": [[{"clay": 20, "wood": 5}, {"brick": 15}]], "work": 12, "tech": "",
		"recipe": [["clay", 30], ["stone", 20], ["wood", 20], ["tools", 6], ["food", 15]], "d": "Глина й дрова на цеглу."},
	"mill": {"n": "Млин", "ic": "wind", "era": 2, "in": [], "make": [[{"food": 60}, {"flour": 40}]], "work": 8, "tech": "",
		"recipe": [["planks", 15], ["stone", 25], ["brick", 10], ["rope", 8], ["tools", 6]], "d": "Зерно на борошно."},
	"bakery": {"n": "Пекарня", "ic": "flame", "era": 2, "in": [], "make": [[{"flour": 30}, {"bread": 30}]], "work": 8, "tech": "",
		"recipe": [["brick", 20], ["planks", 10], ["clay", 10], ["tools", 4], ["flour", 5]], "d": "Борошно на хліб: хліб годує вдвічі ситніше."},
	"livestock": {"n": "Тваринницька ферма", "ic": "heart", "era": 2, "in": ["soil"], "out": {"food": 180}, "work": 16, "tech": "",
		"recipe": [["planks", 15], ["wood", 20], ["rope", 10], ["food", 30], ["tools", 4]], "d": "Худоба на пасовищах — родючих ґрунтах, з'єднаних дорогою."},
	"weaving": {"n": "Ткацька майстерня", "ic": "users", "era": 2, "in": [], "make": [[{"rope": 10}, {"cloth": 10}]], "work": 10, "tech": "",
		"recipe": [["planks", 15], ["rope", 15], ["tools", 6], ["brick", 8], ["food", 15]], "d": "Волокно на тканину."},
	"tannery": {"n": "Шкіряна майстерня", "ic": "shield", "era": 2, "in": [], "make": [[{"food": 30}, {"leather": 10}]], "work": 10, "tech": "",
		"recipe": [["planks", 12], ["brick", 10], ["tools", 6], ["rope", 8], ["food", 20]], "d": "Шкури худоби на шкіру."},
	"pottery": {"n": "Гончарня", "ic": "box", "era": 2, "in": [], "make": [[{"clay": 15}, {"ceramics": 12}]], "work": 8, "tech": "",
		"recipe": [["clay", 25], ["brick", 15], ["planks", 8], ["tools", 5], ["wood", 15]], "d": "Глина на кераміку."},
	"coppermine": {"n": "Шахта міді", "ic": "ore", "era": 3, "in": ["copper"], "out": {"copper_ore": 20}, "work": 14, "tech": "",
		"recipe": [["planks", 30], ["rope", 20], ["tools", 15], ["brick", 20], ["food", 40]], "d": "Мідна руда з родовища, з'єднаного дорогою."},
	"tinmine": {"n": "Шахта олова", "ic": "ore", "era": 3, "in": ["tin"], "out": {"tin_ore": 12}, "work": 14, "tech": "",
		"recipe": [["planks", 30], ["rope", 20], ["tools", 15], ["brick", 20], ["food", 40]], "d": "Олов'яна руда з родовища, з'єднаного дорогою."},
	"ironmine": {"n": "Шахта заліза", "ic": "ore", "era": 3, "in": ["iron"], "out": {"iron_ore": 20}, "work": 16, "tech": "",
		"recipe": [["planks", 40], ["rope", 20], ["tools", 20], ["brick", 25], ["bronze", 10]], "d": "Залізна руда з родовища, з'єднаного дорогою."},
	"charcoal": {"n": "Вугільна яма", "ic": "coal", "era": 3, "in": [], "make": [[{"wood": 30}, {"charcoal": 20}]], "work": 8, "tech": "",
		"recipe": [["clay", 30], ["brick", 20], ["wood", 40], ["tools", 10], ["stone", 20]], "d": "Деревина на деревне вугілля."},
	"smelter": {"n": "Плавильня", "ic": "flame", "era": 3, "in": [], "make": [[{"copper_ore": 15, "charcoal": 8}, {"copper": 10}], [{"copper": 6, "tin_ore": 4, "charcoal": 6}, {"bronze": 8}], [{"iron_ore": 15, "charcoal": 10}, {"iron": 10}]], "work": 14, "tech": "",
		"recipe": [["brick", 40], ["stone", 30], ["planks", 20], ["tools", 15], ["charcoal", 20]], "d": "Руда й вугілля на мідні, бронзові й залізні зливки."},
	"forge": {"n": "Кузня", "ic": "fist", "era": 3, "in": [], "make": [[{"iron": 5, "charcoal": 3}, {"nails": 20}]], "work": 10, "tech": "",
		"recipe": [["brick", 30], ["stone", 20], ["copper", 15], ["charcoal", 20], ["tools", 15]], "d": "Залізо на цвяхи."},
	"toolworks": {"n": "Майстерня інструментів", "ic": "gear", "era": 3, "in": [], "make": [[{"iron": 4, "planks": 4}, {"itools": 8}]], "work": 10, "tech": "",
		"recipe": [["planks", 25], ["bronze", 15], ["brick", 20], ["charcoal", 15], ["tools", 10]], "d": "Залізо й дошки на інструменти."},
	"armory": {"n": "Збройова майстерня", "ic": "swords", "era": 3, "in": [], "make": [[{"iron": 4, "planks": 3}, {"weapons": 6}]], "work": 10, "tech": "",
		"recipe": [["iron", 20], ["planks", 25], ["brick", 25], ["charcoal", 20], ["itools", 10]], "d": "Залізо й дошки на просту зброю."}}
const FAC_ORDER := ["woodcut", "quarry", "farm", "fishery", "claypit", "toolshop", "storage", "house",
	"sawmill", "brickworks", "mill", "bakery", "livestock", "weaving", "tannery", "pottery",
	"coppermine", "tinmine", "ironmine", "charcoal", "smelter", "forge", "toolworks", "armory"]
## a new settlement: its recipe (wood, stone, clay, food, simple tools)
const TOWN_RECIPE := [["wood", 30], ["stone", 20], ["clay", 15], ["food", 40], ["tools", 5]]
const PER_TOWN := 12       # buildings in one settlement
const MAX_LVL := 10
const START_POP := 100.0
const BASE_HOUSE := 120.0  # the people a settlement shelters with no houses built
const BASE_ORG := 150.0    # the people the country can keep in order with no rule at all
const BASE_STORE := 400.0  # what the stores keep of each good with no warehouse
const FORAGE := 70.0       # food a month a settlement gathers by itself
const ROAD_WOOD := 1.0     # wood a side of a square of the lattice
const RF := 2              # the roads' nodes in half-squares: the squares' corners (even, even) and centres (odd, odd)


static func rname(r: String) -> String:
	return RES[r][0] if RES.has(r) else r


## the cells of a recipe at a level: five for levels 1–3, seven for 4–6 (planks and bricks more), nine for
## 7–10 (iron and nails more); the amounts grow with the level
static func recipe(base: Array, lvl: int) -> Array:
	var k := 1.0 + .5 * (lvl - 1)
	var out := []
	for c in base:
		out.append([c[0], ceili(float(c[1]) * k)])
	if lvl >= 4:
		out.append(["planks", 10 * lvl])
		out.append(["brick", 8 * lvl])
	if lvl >= 7:
		out.append(["iron", 5 * lvl])
		out.append(["nails", 8 * lvl])
	return out


static func store_cap(sim: Variant) -> float:
	var c := BASE_STORE
	for f in of(sim).get("facs", []):
		c += float(FAC[f.k].get("store", 0)) * f.lvl
	return c


## a craft under way (its cells filled so far), by its key
static func craft(sim: Variant, key: String, n: int) -> Array:
	var P := of(sim)
	if not P.has("craft"):
		P.craft = {}
	if not P.craft.has(key) or P.craft[key].size() != n:
		var a := []
		a.resize(n)
		a.fill(false)
		P.craft[key] = a
	return P.craft[key]


## a cell filled: its resource taken from the stores
static func act_fill(sim: Variant, key: String, cells: Array, i: int) -> Dictionary:
	var f := craft(sim, key, cells.size())
	if f[i]:
		return {}
	var r: String = cells[i][0]
	var q := float(cells[i][1])
	var P := of(sim)
	if float(P.stock.get(r, 0.0)) < q:
		return {"tone": "warn", "t": "Бракує: %s" % rname(r), "d": "Потрібно %d, є %d" % [int(q), int(P.stock.get(r, 0.0))]}
	P.stock[r] = float(P.stock[r]) - q
	f[i] = true
	return {}


## (tests and hooks) every cell filled that the stores allow; true when all of them are
static func fill_all(sim: Variant, key: String, cells: Array) -> bool:
	for i in cells.size():
		act_fill(sim, key, cells, i)
	return craft_done(sim, key, cells.size())


## (tests and hooks) a building crafted at once from the stores
static func quick_build(sim: Variant, tid: int, k: String) -> Dictionary:
	fill_all(sim, build_key(tid, k), FAC[k].recipe)
	return act_build(sim, tid, k)


static func craft_done(sim: Variant, key: String, n: int) -> bool:
	return craft(sim, key, n).all(func(x): return x)


static func _craft_clear(sim: Variant, key: String) -> void:
	of(sim).get("craft", {}).erase(key)


static func of(sim: Variant) -> Dictionary:
	var P: Dictionary = sim.CO.pol.get("prod", {})
	if not P.is_empty() and int(P.get("rf", 1)) != RF:
		_to_fine(sim, P)
	return P


## (older games) the roads of the earlier lattices carried over (the big one, rf 1, or the one in quarters, rf 4):
## a square's side stays a side, a diagonal goes through the square's centre; the deposits stand in their
## squares' centres; the lines take their way again by the roads
static func _to_fine(sim: Variant, P: Dictionary) -> void:
	var rf := int(P.get("rf", 1))
	var coarse := []   # [a, b] on the big lattice
	if rf == 1:
		for k in P.get("edges", {}):
			var v: PackedStringArray = String(k).split(",")
			coarse.append([Vector2i(int(v[0]), int(v[1])), Vector2i(int(v[2]), int(v[3]))])
	else:
		for k in P.get("edges", {}):
			var v: PackedStringArray = String(k).split(",")
			for e in [Vector2i(int(v[0]), int(v[1])), Vector2i(int(v[2]), int(v[3]))]:
				if e.x % rf != 0 or e.y % rf != 0:
					continue
				for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(-1, 1)]:
					var ok := true
					for i in rf:
						if not P.edges.has(_ek(e + d * i, e + d * (i + 1))):
							ok = false
							break
					if ok:
						coarse.append([e / rf, e / rf + d])
	var E := {}
	for c in coarse:
		var a: Vector2i = c[0] * RF
		var b: Vector2i = c[1] * RF
		if a.x == b.x or a.y == b.y:
			E[_ek(a, b)] = true
		else:
			var m := (a + b) / 2
			E[_ek(a, m)] = true
			E[_ek(m, b)] = true
	P.edges = E
	P.rf = RF
	for d in P.get("deps", []):
		var tp := tri_pos(sim, int(d.t))
		var x := rnode_xz(sim, Vector2i(int(tp.i) * 2 + 1, int(tp.j) * 2 + 1))
		d.x = x.x
		d.z = x.y
	for l in P.get("links", []).duplicate():
		var d: Variant = dep(sim, int(l.dep))
		var f: Variant = fac(sim, int(l.fac))
		var path: Variant = link_path(sim, d, f) if d != null and f != null else null
		if path == null:
			_unlink(sim, l)
		else:
			l.p = path.p
			l.len = path.len


# ====================================================================== the land
static func _hash(x: int, y: int, s: int) -> float:
	var h := (x * 374761393 + y * 668265263 + s * 2147483647) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	return float(h & 0xFFFF) / 65535.0


## smooth noise over the lattice squares (cells of g squares), 0…1
static func _noise(i: int, j: int, g: float, s: int) -> float:
	var x := i / g
	var y := j / g
	var x0 := int(floor(x))
	var y0 := int(floor(y))
	var fx := x - x0
	var fy := y - y0
	fx = fx * fx * (3 - 2 * fx)
	fy = fy * fy * (3 - 2 * fy)
	var a := lerpf(_hash(x0, y0, s), _hash(x0 + 1, y0, s), fx)
	var b := lerpf(_hash(x0, y0 + 1, s), _hash(x0 + 1, y0 + 1, s), fx)
	return lerpf(a, b, fy)


## the centre of a triangle: lattice square, its pixel in the world's rasters, its point in the world
static func tri_pos(sim: Variant, t: int) -> Dictionary:
	var w: Dictionary = sim.world_d
	var sqw: int = int(w.sqw)
	var k := t >> 1
	var h := t & 1
	var i := k % sqw
	var j := k / sqw
	var c := (Vector2(1.0 / 3, 2.0 / 3) if h else Vector2(2.0 / 3, 1.0 / 3)) if w.sqd[k] else (Vector2(2.0 / 3, 2.0 / 3) if h else Vector2(1.0 / 3, 1.0 / 3))
	var ts: float = float(w.tri_s)
	var px := int((i + c.x) * ts)
	var py := int((j + c.y) * ts)
	return {"i": i, "j": j, "px": px, "py": py, "x": -float(w.mw) / 160.0 + (i + c.x) * ts / 80.0, "z": -float(w.mh) / 160.0 + (j + c.y) * ts / 80.0}


static func init(sim: Variant) -> void:
	var w: Dictionary = sim.world_d
	var sql: PackedInt32Array = w.sql
	var hgt: PackedFloat32Array = w.height
	var mnt: PackedFloat32Array = w.mountains
	var mw: int = int(w.mw)
	var sd: int = int(sim.seed_value)
	var zones := PackedByteArray()
	zones.resize(sql.size())
	var by := {}   # state → its land triangles
	for t in sql.size():
		if sql[t] < 0:
			continue
		var c: int = sql[t]
		if not by.has(c):
			by[c] = []
		by[c].append(t)
		var p := tri_pos(sim, t)
		var pi_: int = clampi(p.py, 0, int(w.mh) - 1) * mw + clampi(p.px, 0, mw - 1)
		var hv: float = hgt[pi_]
		var mv: float = mnt[pi_]
		var n1 := _noise(p.i, p.j, 7.0, sd + 11)
		var n2 := _noise(p.i, p.j, 6.0, sd + 23)
		var n3 := _noise(p.i, p.j, 9.0, sd + 37)
		var z := 0
		if (mv > 0 and n1 > .64) or hv > .9:   # (the land lies at .6….9 of height; mountains cover much of it)
			z = 2
		elif n2 > .56 and hv < .85:
			z = 1
		elif hv < .74 and mv <= 0 and n3 > .45:
			z = 3
		zones[t] = z
	var P := {"zones": zones, "deps": [], "facs": [], "links": [], "towns": [], "edges": {}, "rf": RF, "stock": {"food": 300.0, "wood": 60.0, "stone": 30.0}, "flow": {}, "craft": {}, "uid": 1}
	sim.CO.pol.prod = P
	var R := Mulberry.new((sd * 7349 + 0x5d) & 0xFFFFFFFF)
	for c in by:
		_place(sim, P, int(c), by[c], R)


## a country's squares: its zones (a few in each), its deposits by what its ground holds, kept apart
static func _place(sim: Variant, P: Dictionary, cid: int, tris: Array, R: Mulberry) -> void:
	var w: Dictionary = sim.world_d
	var hgt: PackedFloat32Array = w.height
	var mnt: PackedFloat32Array = w.mountains
	var mw: int = int(w.mw)
	var S := Polity.of(sim, cid)
	var taken: Array = []   # Vector2(i, j) of the squares placed
	var put := func(r: String, cands: Array, size: int) -> void:
		for _try in 40:
			if cands.is_empty():
				return
			var t: int = cands[int(R.next() * cands.size())]
			var p := tri_pos(sim, t)
			var ok := true
			for q in taken:
				if absi(q.x - p.i) + absi(q.y - p.j) < 4:
					ok = false
					break
			if ok:
				taken.append(Vector2i(p.i, p.j))
				var fx := rnode_xz(sim, Vector2i(int(p.i) * 2 + 1, int(p.j) * 2 + 1))   # in its square's centre: a node of the roads
				P.deps.append({"id": P.uid, "r": r, "cid": cid, "t": t, "x": fx.x, "z": fx.y, "size": size, "left": size * 2400.0, "fac": -1})
				P.uid += 1
				return
	# the zones
	for z in ZN:
		var zt: Array = tris.filter(func(t): return P.zones[t] == z)
		var n := clampi(int(zt.size() / 70.0) + (1 if zt.size() >= 8 else 0), 0, 3)
		if n == 0:   # every country has a little wood and stone to build with, and soil to feed it
			n = 1
			if zt.is_empty():
				zt = tris
		for k in n:
			put.call(ZN[z][3], zt, 1 + int(R.next() * 3))
	# clay in the lowlands, a fishing ground on the coast
	var low: Array = []
	var coast: Array = []
	var N := PolWar.nb(sim)
	for t in tris:
		var p := tri_pos(sim, t)
		var pi_: int = clampi(p.py, 0, int(w.mh) - 1) * mw + clampi(p.px, 0, mw - 1)
		if hgt[pi_] < .76 and P.zones[t] != 2 and P.zones[t] != 1:
			low.append(t)
		for k in 3:
			var x := N[t * 3 + k]
			if x >= 0 and int(sim.world_d.sql[x]) < 0:
				coast.append(t)
				break
	for k in clampi(int(tris.size() / 150.0) + 1, 1, 3):
		put.call("clay", low if low.size() >= 3 else tris, 1 + int(R.next() * 3))
	for k in clampi(int(coast.size() / 40.0) + (1 if coast.size() > 0 else 0), 0, 3):
		put.call("fish", coast, 1 + int(R.next() * 3))
	# the ores of what the ground holds (tin where the rare metals lie)
	var ores := {"copper": float(S.dep[Polity._ri("copper")]), "iron": float(S.dep[Polity._ri("iron")]),
		"tin": maxf(float(S.dep[Polity._ri("rare")]), float(S.dep[Polity._ri("lithium")]))}
	for r in DEP_RES:
		var d: float = ores[r]
		if d <= 0:
			continue
		var cands: Array = []
		for t in tris:
			var p := tri_pos(sim, t)
			var pi_: int = clampi(p.py, 0, int(w.mh) - 1) * mw + clampi(p.px, 0, mw - 1)
			if P.zones[t] == 2 or (mnt[pi_] > 0 and hgt[pi_] > .76):
				cands.append(t)
		if cands.size() < 3:
			cands = tris
		for k in clampi(1 + int(d), 1, 3):
			put.call(r, cands, clampi(int(d * 1.5) + 1, 1, 3))


# ====================================================================== towns and roads of the player
const SQ := .125           # a lattice square in world units


static func town(sim: Variant, id: int) -> Variant:
	for t in of(sim).get("towns", []):
		if t.id == id:
			return t
	return null


static func population(sim: Variant) -> float:
	var x := 0.0
	for t in of(sim).get("towns", []):
		x += float(t.pop)
	return x


static func housing(sim: Variant, t: Dictionary) -> float:
	var h := BASE_HOUSE + PolTech.k(Polity.of(sim, int(sim.CO.pol.me)), "house")
	for f in fac_at(sim, t.id):
		h += float(FAC[f.k].get("house", 0)) * f.lvl
	return h


static func org_cap(sim: Variant) -> float:
	return BASE_ORG + PolTech.k(Polity.of(sim, int(sim.CO.pol.me)), "org")


## the lattice node nearest to a point of the world
static func node_at(sim: Variant, x: float, z: float) -> Vector2i:
	var w: Dictionary = sim.world_d
	return Vector2i(roundi((x + float(w.mw) / 160.0) / SQ), roundi((z + float(w.mh) / 160.0) / SQ))


static func node_xz(sim: Variant, n: Vector2i) -> Vector2:
	var w: Dictionary = sim.world_d
	return Vector2(-float(w.mw) / 160.0 + n.x * SQ, -float(w.mh) / 160.0 + n.y * SQ)


## the roads' nodes, counted in half-squares: the squares' corners (both even) and centres (both odd) — a road
## goes along a triangle's side (a square's side or its diagonal, the diagonal through the centre) or half of one
## (a corner to the centre: so either diagonal, and a turn in the middle of a square)
static func rnode_round(q: Vector2) -> Vector2i:
	var e := Vector2i(roundi(q.x / 2.0) * 2, roundi(q.y / 2.0) * 2)
	var o := Vector2i(floori(q.x / 2.0) * 2 + 1, floori(q.y / 2.0) * 2 + 1)
	return e if Vector2(e).distance_to(q) <= Vector2(o).distance_to(q) else o


static func rnode_at(sim: Variant, x: float, z: float) -> Vector2i:
	var w: Dictionary = sim.world_d
	return rnode_round(Vector2((x + float(w.mw) / 160.0) / SQ * RF, (z + float(w.mh) / 160.0) / SQ * RF))


static func rnode_xz(sim: Variant, n: Vector2i) -> Vector2:
	var w: Dictionary = sim.world_d
	return Vector2(-float(w.mw) / 160.0 + n.x * SQ / RF, -float(w.mh) / 160.0 + n.y * SQ / RF)


static func town_rnode(t: Dictionary) -> Vector2i:
	return Vector2i(int(t.i), int(t.j)) * RF


## the triangle at a point of the world (-1 off the board)
static func tri_at(sim: Variant, x: float, z: float) -> int:
	var w: Dictionary = sim.world_d
	var fx_ := (x + float(w.mw) / 160.0) / SQ
	var fy_ := (z + float(w.mh) / 160.0) / SQ
	var i := int(floor(fx_))
	var j := int(floor(fy_))
	if i < 0 or j < 0 or i >= int(w.sqw) or j >= int(w.sqh):
		return -1
	var fx := fx_ - i
	var fy := fy_ - j
	var k := j * int(w.sqw) + i
	var h := (0 if fx > fy else 1) if w.sqd[k] else (0 if fx + fy < 1 else 1)
	return k * 2 + h


## the player's land at a point: its own (or occupied by it) and not sea
static func my_land(sim: Variant, x: float, z: float) -> bool:
	var t := tri_at(sim, x, z)
	if t < 0 or int(sim.world_d.sql[t]) < 0:
		return false
	var me := int(sim.CO.pol.me)
	return (PolWar.ctrl(sim, t) if sim.CO.pol.has("war") else int(sim.world_d.sql[t])) == me


static func node_mine(sim: Variant, n: Vector2i) -> bool:
	var c := node_xz(sim, n)
	for o in [Vector2(.02, .02), Vector2(-.02, .02), Vector2(.02, -.02), Vector2(-.02, -.02)]:
		if not my_land(sim, c.x + o.x, c.y + o.y):
			return false
	return true


static func found_check(sim: Variant, n: Vector2i) -> String:
	var P := of(sim)
	if not node_mine(sim, n):
		return "Поселення можна заснувати лише на суші своєї країни"
	for t in P.towns:
		if absi(t.i - n.x) + absi(t.j - n.y) < 4:
			return "Занадто близько до поселення %s" % t.name
	if P.towns.size() > 0 and population(sim) < 60:
		return "Замало людей, щоб відселити 30"
	return ""


static func act_found(sim: Variant, n: Vector2i, name: String, free: bool = false) -> Dictionary:
	var key := "t:%d,%d" % [n.x, n.y]
	var why := "" if free else found_check(sim, n)
	if why == "" and not free and not craft_done(sim, key, TOWN_RECIPE.size()):
		why = "Заповніть усі комірки крафту"
	name = name.strip_edges()
	var P := of(sim)
	if why == "" and name == "":
		why = "Потрібна назва"
	if why == "" and P.towns.any(func(t): return t.name == name):
		why = "Поселення з такою назвою вже є"
	if why != "":
		return {"tone": "warn", "t": "Поселення не засновано", "d": why}
	var c := node_xz(sim, n)
	var pop := START_POP
	if P.towns.size() > 0:   # the settlers come from the biggest settlement
		_craft_clear(sim, key)
		var big: Dictionary = P.towns[0]
		for t in P.towns:
			if t.pop > big.pop:
				big = t
		big.pop = float(big.pop) - 30.0
		pop = 30.0
	var t := {"id": P.uid, "name": name, "i": n.x, "j": n.y, "x": c.x, "z": c.y, "cid": int(sim.CO.pol.me), "pop": pop}
	P.uid += 1
	P.towns.append(t)
	if not free:
		PolEvents.feed(sim, "soc", "good", "house", "Засновано поселення %s" % name, "Сюди переселилися 30 людей.")
	return {"tone": "good", "t": "Засновано поселення %s" % name, "d": "", "town": t.id}


## a name from the world's names nobody uses yet
static func random_name(sim: Variant, rng: RandomNumberGenerator) -> String:
	var used := {}
	for t in of(sim).get("towns", []):
		used[t.name] = true
	var pool: Array = sim.PL.filter(func(p): return not used.has(String(p.name)))
	if pool.is_empty():
		return "Поселення %d" % (used.size() + 1)
	return String(pool[rng.randi() % pool.size()].name)


## the first settlement of a new country: a node of its land near a forest (and fertile soil if there is)
static func first_town(sim: Variant, name: String) -> int:
	var me := int(sim.CO.pol.me)
	var P := of(sim)
	var R := Mulberry.new((sim.seed_value * 811 + me * 97) & 0xFFFFFFFF)
	var woods: Array = P.deps.filter(func(d): return d.cid == me and d.r == "wood")
	var tries := []
	for d in woods:
		var a := node_at(sim, d.x, d.z)
		for o in [Vector2i(3, 2), Vector2i(-3, 2), Vector2i(2, -3), Vector2i(-2, -3), Vector2i(4, 0), Vector2i(0, 4)]:
			tries.append(a + o)
	for i in range(tries.size() - 1, 0, -1):   # in a random order
		var j := int(R.next() * (i + 1))
		var x: Vector2i = tries[i]
		tries[i] = tries[j]
		tries[j] = x
	var land: Array = []
	for t in sim.world_d.sql.size():
		if int(sim.world_d.sql[t]) == me:
			land.append(t)
	for k in 40:
		var tp := tri_pos(sim, land[int(R.next() * land.size())])
		tries.append(node_at(sim, tp.x, tp.z))
	for n in tries:
		if node_mine(sim, n) and not P.deps.any(func(d): return node_at(sim, d.x, d.z) == n):
			var r := act_found(sim, n, name, true)
			if r.has("town"):
				return int(r.town)
	return -1


# ---------------------------------------------------------------------- roads: steps of the lattice laid by hand
static func _ek(a: Vector2i, b: Vector2i) -> String:
	if a.x > b.x or (a.x == b.x and a.y > b.y):
		var x := a
		a = b
		b = x
	return "%d,%d,%d,%d" % [a.x, a.y, b.x, b.y]


static func has_edge(sim: Variant, a: Vector2i, b: Vector2i) -> bool:
	return of(sim).get("edges", {}).has(_ek(a, b))


## the nodes a road can go to from n: from a corner the four sides of the squares and the four halves of their
## diagonals (to the centres); from a centre the four halves to the corners
static func nbrs(sim: Variant, n: Vector2i) -> Array:
	var w: Dictionary = sim.world_d
	var W := int(w.sqw) * RF
	var H := int(w.sqh) * RF
	var dirs: Array = [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
	if n.x % 2 == 0:
		dirs = dirs + [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]
	var out := []
	for o in dirs:
		var m: Vector2i = n + o
		if m.x >= 0 and m.y >= 0 and m.x <= W and m.y <= H:
			out.append(m)
	return out


static func is_step(sim: Variant, a: Vector2i, b: Vector2i) -> bool:
	return nbrs(sim, a).has(b)


## a side lies on the player's land when a triangle on either side of it does
static func step_mine(sim: Variant, a: Vector2i, b: Vector2i) -> bool:
	var pa := rnode_xz(sim, a)
	var pb := rnode_xz(sim, b)
	var m := (pa + pb) / 2.0
	var nv := (pb - pa).orthogonal().normalized() * SQ * .08
	return my_land(sim, m.x + nv.x, m.y + nv.y) or my_land(sim, m.x - nv.x, m.y - nv.y)


## the way along the triangles' sides from a to where the player points (b): from corner to corner — a square's
## side or its whole diagonal (through the centre) — each step the one that keeps nearest to the straight line
## from a to b and brings it nearer; a square's centre only at the ends (a start or a target there)
static func way_to(sim: Variant, a: Vector2i, b: Vector2i) -> Array:
	var out := [a]
	var L := Vector2(b - a)
	var ll := maxf(L.length(), .001)
	var c := a
	var big := [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i(2, 2), Vector2i(-2, 2), Vector2i(2, -2), Vector2i(-2, -2)]
	var half := [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
	for _i in 400:
		if c == b:
			break
		var steps: Array = []
		if c.x % 2 != 0:   # a centre: to a corner
			steps = half
		elif (b - c).abs() == Vector2i(1, 1):   # the centre aimed at, next to the corner
			steps = [b - c]
		else:
			steps = big
		var dc := Vector2(b - c).length()
		var best: Variant = null
		var bs := INF
		for o in steps:
			var n: Vector2i = c + o
			if n.x < 0 or n.y < 0:
				continue
			var dn := Vector2(b - n).length()
			if dn >= dc - .001:
				continue
			var sc: float = absf(L.cross(Vector2(n - a))) / ll + dn * .01
			if sc < bs:
				bs = sc
				best = n
		if best == null:
			break
		var st: Vector2i = best - c
		if st.x != 0 and st.y != 0 and absi(st.x) == 2:   # a whole diagonal: through the centre
			out.append(c + st / 2)
		c = best
		out.append(c)
	return out


## (tests and hooks) the shortest way along the lattice's sides over the player's land from a to b
static func lattice_path(sim: Variant, a: Vector2i, b: Vector2i) -> Array:
	var prev := {a: a}
	var q := [a]
	var lim := 80000
	while q.size() and lim > 0:
		lim -= 1
		var u: Vector2i = q.pop_front()
		if u == b:
			break
		for v in nbrs(sim, u):
			if not prev.has(v) and step_mine(sim, u, v):
				prev[v] = u
				q.append(v)
	if not prev.has(b):
		return []
	var out := [b]
	var c := b
	while c != a:
		c = prev[c]
		out.push_front(c)
	return out


## the wood of a road so long (in squares' sides: a side ROAD_WOOD, half a diagonal .71 of it)
static func road_cost(sim: Variant, length: float) -> float:
	return snappedf(length * ROAD_WOOD * (1.0 - minf(.8, PolTech.k(Polity.of(sim, int(sim.CO.pol.me)), "road"))), .01)


## what a run would cost and whether it can be laid: [new steps, wood, why not]
static func run_check(sim: Variant, nodes: Array) -> Array:
	if nodes.size() < 2:
		return [0, 0.0, "Наведіть на точку, куди вести дорогу"]
	var n := 0
	var ln := 0.0
	for i in range(1, nodes.size()):
		if not is_step(sim, nodes[i - 1], nodes[i]):
			return [0, 0.0, "Дорога йде лише по сторонах трикутників сітки"]
		if not step_mine(sim, nodes[i - 1], nodes[i]):
			return [0, 0.0, "Дорога може йти лише по суші своєї країни"]
		if not has_edge(sim, nodes[i - 1], nodes[i]):
			n += 1
			ln += Vector2(nodes[i] - nodes[i - 1]).length() / RF
	var c := road_cost(sim, ln)
	if n == 0:
		return [0, 0.0, "Тут дорога вже є"]
	if float(of(sim).stock.wood) < c:
		return [n, c, "Бракує деревини: потрібно %s" % str(snappedf(c, .1))]
	return [n, c, ""]


static func act_run(sim: Variant, nodes: Array) -> Dictionary:
	var ck := run_check(sim, nodes)
	if ck[2] != "":
		return {"tone": "warn", "t": "Дорогу не прокладено", "d": ck[2]}
	var P := of(sim)
	P.stock.wood = float(P.stock.wood) - float(ck[1])
	for i in range(1, nodes.size()):
		P.edges[_ek(nodes[i - 1], nodes[i])] = true
	P.ver = int(P.get("ver", 0)) + 1
	return {"tone": "", "t": "", "d": "", "wood": float(ck[1])}


## a step laid by mistake taken up again, its wood given back
static func act_unstep(sim: Variant, a: Vector2i, b: Vector2i, wood: float) -> void:
	var P := of(sim)
	if P.edges.erase(_ek(a, b)):
		P.stock.wood = float(P.stock.wood) + wood
		P.ver = int(P.get("ver", 0)) + 1
		for l in P.links.duplicate():   # a line that went along it takes another way by the roads, or is cut
			var d: Variant = dep(sim, int(l.dep))
			var f: Variant = fac(sim, int(l.fac))
			var path: Variant = link_path(sim, d, f) if d != null and f != null else null
			if path == null:
				_unlink(sim, l)
			else:
				l.p = path.p
				l.len = path.len


## a deposit's node on the roads' lattice: the one it stands on (inside its triangle), where a road reaches it
static func dep_node(sim: Variant, d: Dictionary) -> Vector2i:
	return rnode_at(sim, d.x, d.z)


## the way by the roads from one node to another (the nodes in order), null when they do not meet
static func road_nodes(sim: Variant, from: Vector2i, to: Vector2i) -> Variant:
	if from == to:
		return [from]
	var E: Dictionary = of(sim).get("edges", {})
	if E.is_empty():
		return null
	var adj := {}
	for k in E:
		var v: PackedStringArray = String(k).split(",")
		var a := Vector2i(int(v[0]), int(v[1]))
		var b := Vector2i(int(v[2]), int(v[3]))
		if not adj.has(a):
			adj[a] = []
		if not adj.has(b):
			adj[b] = []
		adj[a].append(b)
		adj[b].append(a)
	if not adj.has(from) or not adj.has(to):
		return null
	var prev := {from: from}
	var q := [from]
	while q.size():
		var u: Vector2i = q.pop_front()
		if u == to:
			break
		for w in adj[u]:
			if not prev.has(w):
				prev[w] = u
				q.append(w)
	if not prev.has(to):
		return null
	var out := [to]
	var c := to
	while c != from:
		c = prev[c]
		out.push_front(c)
	return out


# ====================================================================== the player's buildings
static func fac_at(sim: Variant, tid: int) -> Array:
	return of(sim).get("facs", []).filter(func(f): return f.pid == tid)


static func dep(sim: Variant, id: int) -> Variant:
	for d in of(sim).get("deps", []):
		if d.id == id:
			return d
	return null


static func fac(sim: Variant, id: int) -> Variant:
	for f in of(sim).get("facs", []):
		if f.id == id:
			return f
	return null


## a deposit is the player's while the country holds its land (an occupied one too)
static func mine(sim: Variant, d: Dictionary) -> bool:
	var me := int(sim.CO.pol.me)
	if sim.CO.pol.has("war"):
		return PolWar.ctrl(sim, int(d.t)) == me
	return int(d.cid) == me


static func open_(sim: Variant, k: String) -> bool:
	var F: Dictionary = FAC[k]
	if int(F.era) > int(PolTech.st(sim).get("era", 1)):
		return false
	var t: String = F.tech
	return t == "" or PolTech.k(Polity.of(sim, int(sim.CO.pol.me)), t) > 0


static func cells_text(cells: Array) -> String:
	var parts := []
	for c in cells:
		parts.append("%s %d" % [rname(c[0]), int(c[1])])
	return ", ".join(parts)


## why a building cannot be crafted in a settlement now ("" when it can)
static func build_check(sim: Variant, tid: int, k: String) -> String:
	var F: Dictionary = FAC[k]
	if town(sim, tid) == null:
		return "Немає такого поселення"
	if int(F.era) > int(PolTech.st(sim).get("era", 1)):
		return "Відкривається в епоху %s" % PolTech.ERA_R[int(F.era) - 1]
	if not open_(sim, k):
		return "Відкривається в дереві розвитку"
	if fac_at(sim, tid).size() >= PER_TOWN:
		return "У поселенні вже %d будівель" % PER_TOWN
	return ""


static func build_key(tid: int, k: String) -> String:
	return "b:%d:%s" % [tid, k]


static func act_build(sim: Variant, tid: int, k: String) -> Dictionary:
	var why := build_check(sim, tid, k)
	var F: Dictionary = FAC[k]
	var key := build_key(tid, k)
	if why == "" and not craft_done(sim, key, F.recipe.size()):
		why = "Заповніть усі комірки крафту"
	if why != "":
		return {"tone": "warn", "t": "Не збудовано", "d": why}
	var P := of(sim)
	_craft_clear(sim, key)
	P.facs.append({"id": P.uid, "k": k, "pid": tid, "lvl": 1, "made": {}})
	P.uid += 1
	var need: Array = F.in
	return {"tone": "good", "t": "Збудовано: %s" % F.n, "d": ("Прокладіть дорогу до родовища (%s) і підключіть його" % ", ".join(need.map(func(r): return RN[r][0].to_lower()))) if need.size() else ""}


static func upgrade_key(f: Dictionary) -> String:
	return "u:%d:%d" % [f.id, int(f.lvl) + 1]


static func upgrade_cells(f: Dictionary) -> Array:
	return recipe(FAC[f.k].recipe, int(f.lvl) + 1)


static func act_upgrade(sim: Variant, id: int) -> Dictionary:
	var f: Variant = fac(sim, id)
	if f == null or f.lvl >= MAX_LVL:
		return {}
	var key := upgrade_key(f)
	if not craft_done(sim, key, upgrade_cells(f).size()):
		return {"tone": "warn", "t": "Не покращено", "d": "Заповніть усі комірки крафту"}
	_craft_clear(sim, key)
	f.lvl += 1
	return {"tone": "good", "t": "%s — рівень %d" % [FAC[f.k].n, f.lvl], "d": "Віддача зросла"}


static func act_demolish(sim: Variant, id: int) -> Dictionary:
	var P := of(sim)
	var f: Variant = fac(sim, id)
	if f == null:
		return {}
	for l in P.links.duplicate():
		if l.fac == id:
			_unlink(sim, l)
	P.facs.erase(f)
	return {"tone": "", "t": "Розібрано: %s" % FAC[f.k].n, "d": ""}


## the way of a line: only by the player's roads, from the deposit's node to the building's settlement
static func link_path(sim: Variant, d: Dictionary, f: Dictionary) -> Variant:
	var t: Variant = town(sim, f.pid)
	if t == null:
		return null
	var ns: Variant = road_nodes(sim, dep_node(sim, d), town_rnode(t))
	if ns == null:
		return null
	var p := PackedFloat32Array([d.x, d.z])
	var L := 0.0
	var last := Vector2(d.x, d.z)
	for n in ns:
		var q := rnode_xz(sim, n)
		p.append_array([q.x, q.y])
		L += q.distance_to(last)
		last = q
	return {"p": p, "len": L}


static func link_check(sim: Variant, d: Dictionary, f: Dictionary) -> String:
	if not mine(sim, d):
		return "Родовище не на вашій землі"
	if not FAC[f.k].in.has(d.r):
		return "%s не бере цей ресурс" % FAC[f.k].n
	if int(d.fac) >= 0:
		return "Родовище вже підключене"
	if d.left <= 0:
		return "Родовище вичерпане"
	return ""


static func act_link(sim: Variant, dep_id: int, fac_id: int) -> Dictionary:
	var d: Variant = dep(sim, dep_id)
	var f: Variant = fac(sim, fac_id)
	if d == null or f == null:
		return {}
	var why := link_check(sim, d, f)
	if why != "":
		return {"tone": "warn", "t": "Не підключено", "d": why}
	var path: Variant = link_path(sim, d, f)
	if path == null:
		return {"tone": "warn", "t": "Не підключено", "d": "Немає дороги від родовища до поселення: прокладіть її"}
	var P := of(sim)
	P.links.append({"id": P.uid, "dep": d.id, "fac": f.id, "p": path.p, "len": path.len})
	P.uid += 1
	d.fac = f.id
	return {"tone": "good", "t": "Підключено: %s → %s" % [RN[d.r][0], FAC[f.k].n], "d": "Ресурс іде дорогою до поселення %s" % town(sim, f.pid).name}


static func _unlink(sim: Variant, l: Dictionary) -> void:
	var d: Variant = dep(sim, int(l.dep))
	if d != null:
		d.fac = -1
	of(sim).links.erase(l)


static func act_unlink(sim: Variant, dep_id: int) -> Dictionary:
	for l in of(sim).get("links", []).duplicate():
		if l.dep == dep_id:
			_unlink(sim, l)
			return {"tone": "", "t": "Родовище від'єднано", "d": ""}
	return {}


# ====================================================================== the day of the settlements
## the hands, the work of every building (its deposit joined), the food eaten, the people born or lost,
## the points of development
static func day(sim: Variant) -> void:
	var P := of(sim)
	if P.is_empty() or P.towns.is_empty():
		return
	var S := Polity.of(sim, int(sim.CO.pol.me))
	var pop := population(sim)
	var demand := 0.0
	for f in P.facs:
		demand += float(FAC[f.k].work) * f.lvl
	var hands := minf(1.0, pop * .6 / maxf(1.0, demand))
	var cap := store_cap(sim)
	P.flow = {}
	var add := func(r: String, q: float) -> void:
		var before := float(P.stock.get(r, 0.0))
		var after := clampf(before + q, 0.0, cap if q > 0 else 1e12)
		P.stock[r] = after
		P.flow[r] = float(P.flow.get(r, 0.0)) + (after - before)
	# the settlements gather a little food by themselves
	add.call("food", FORAGE / 30.0 * P.towns.size())
	for f in P.facs:
		var F: Dictionary = FAC[f.k]
		f.made = {}
		var k: float = f.lvl * hands / 30.0
		if F.has("out"):   # from a deposit joined by road
			var ds := []
			for l in P.links:
				if l.fac == f.id:
					var d: Variant = dep(sim, int(l.dep))
					if d != null and d.left > 0 and mine(sim, d):
						ds.append(d)
			if ds.is_empty():
				continue
			var m := minf(2.0, .7 + .3 * ds.size())
			for r in F.out:
				var q: float = float(F.out[r]) * k * m * (1.0 + PolTech.k(S, r))
				add.call(r, q)
				f.made[r] = q * 30.0
				for d in ds:
					d.left = maxf(0.0, float(d.left) - q / ds.size() * .5)
					if d.left <= 0:
						PolEvents.feed(sim, "econ", "warn", RN[d.r][1], "Родовище вичерпане: %s" % RN[d.r][0], "Підключіть інше родовище.")
		for mk in F.get("make", []):   # from the stores: as much as the inputs allow
			var ins: Dictionary = mk[0]
			var x := k
			for r in ins:
				x = minf(x, float(P.stock.get(r, 0.0)) / float(ins[r]))
			if x <= 0:
				continue
			for r in ins:
				add.call(r, -float(ins[r]) * x)
			for r in mk[1]:
				var q: float = float(mk[1][r]) * x * (1.0 + PolTech.k(S, r))
				add.call(r, q)
				f.made[r] = float(f.made.get(r, 0.0)) + q * 30.0
	# the food: everyone eats (bread first: it feeds twice as much); with food in store the settlements grow
	var eat := pop / 30.0
	var bread := minf(float(P.stock.get("bread", 0.0)), eat / 2.0)
	add.call("bread", -bread)
	var need := eat - bread * 2.0
	var org := org_cap(sim)
	if float(P.stock.get("food", 0.0)) < need:   # hunger
		add.call("food", -float(P.stock.get("food", 0.0)))
		for t in P.towns:
			t.pop = maxf(5.0, float(t.pop) * .992)
		if int(P.get("hunger", 0)) % 15 == 0:
			PolEvents.feed(sim, "soc", "bad", "alert", "Голод: їжі не вистачає", "Люди гинуть і тікають. Збудуйте ферму чи рибальське угіддя.")
		P.hunger = int(P.get("hunger", 0)) + 1
	else:
		add.call("food", -need)
		P.hunger = 0
		var fed: bool = float(P.flow.get("food", 0.0)) + float(P.flow.get("bread", 0.0)) * 2.0 >= 0 or float(P.stock.food) > eat * 20.0
		for t in P.towns:
			var room := minf(housing(sim, t) - float(t.pop), (org - pop) * float(t.pop) / maxf(1.0, pop))
			if room > 0 and fed:
				t.pop = float(t.pop) + minf(room, maxf(.25, float(t.pop) * .006))
	P.blocked = "house" if P.towns.all(func(t): return float(t.pop) >= housing(sim, t) - .5) else ("org" if population(sim) >= org - .5 else "")
	# the points of development: the people think
	var T := PolTech.st(sim)
	T.pts = float(T.pts) + population(sim) / 150.0 * (1.0 + PolTech.k(S, "pts"))


## (the world's monthly turn: nothing more here, the settlements live by the day)
static func month(_sim: Variant) -> void:
	pass


static func zone_bytes(sim: Variant) -> PackedByteArray:
	return of(sim).get("zones", PackedByteArray())
