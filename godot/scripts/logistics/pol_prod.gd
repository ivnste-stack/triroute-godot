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
## every natural resource of the map: name, icon, colour
const RN := {"wood": ["Ліс", "tree", "#46b060"], "stone": ["Камінь", "layers", "#b8c2cc"], "soil": ["Родючі ґрунти", "wheat", "#e0bb4a"],
	"oil": ["Нафта", "barrel", "#e8a04a"], "gas": ["Природний газ", "gas", "#6fc3f0"], "coal": ["Вугілля", "coal", "#a0a0a0"],
	"uranium": ["Уран", "atom", "#9be06a"], "iron": ["Залізна руда", "ore", "#d9775a"], "copper": ["Мідь", "coil", "#e39a5e"],
	"lithium": ["Літій", "battery", "#d6d6f5"], "rare": ["Рідкісноземельні метали", "gem", "#c79bff"]}
const DEP_RES := ["oil", "gas", "coal", "uranium", "iron", "copper", "lithium", "rare"]
## the production: what it takes from the deposits joined to it (any of them, or all), what it makes, what
## building it costs ($B, wood, stone)
## the buildings of a settlement (era I): what they make, from which deposit joined by road, how many hands
## they take, what they cost to build, which diamond of the tree opens them
const FAC := {
	"gather": {"n": "Збиральники", "ic": "leaf", "in": [], "out": "food", "q": 100.0, "work": 15, "cost": {"wood": 10}, "tech": "", "d": "Збирають ягоди, коріння й дичину біля поселення."},
	"woodcut": {"n": "Лісоруби", "ic": "tree", "in": ["wood"], "out": "wood", "q": 40.0, "work": 10, "cost": {"food": 20}, "tech": "b_woodcut", "d": "Рубають ліс на родовищі, з'єднаному дорогою з поселенням."},
	"quarry": {"n": "Каменярі", "ic": "layers", "in": ["stone"], "out": "stone", "q": 30.0, "work": 12, "cost": {"wood": 15}, "tech": "b_quarry", "d": "Ламають камінь на родовищі, з'єднаному дорогою."},
	"field": {"n": "Поле", "ic": "wheat", "in": ["soil"], "out": "food", "q": 260.0, "work": 20, "cost": {"wood": 20}, "tech": "b_field", "d": "Обробляють родючі ґрунти, з'єднані дорогою з поселенням."},
	"house": {"n": "Хати", "ic": "house", "in": [], "out": "", "house": 80, "work": 0, "cost": {"wood": 25}, "tech": "b_house", "d": "Житло для 80 людей."},
	"stonehouse": {"n": "Кам'яні будинки", "ic": "building", "in": [], "out": "", "house": 220, "work": 0, "cost": {"wood": 15, "stone": 40}, "tech": "b_stonehouse", "d": "Міцне житло для 220 людей."}}
const FAC_ORDER := ["gather", "woodcut", "field", "quarry", "house", "stonehouse"]
const PER_TOWN := 12       # buildings in one settlement
const MAX_LVL := 3
const START_POP := 100.0
const BASE_HOUSE := 120.0  # the people a settlement shelters with no houses built
const BASE_ORG := 150.0    # the people the country can keep in order with no rule at all
const ROAD_WOOD := 1.0     # wood a step of the lattice


static func of(sim: Variant) -> Dictionary:
	return sim.CO.pol.get("prod", {})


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
	var P := {"zones": zones, "deps": [], "facs": [], "links": [], "towns": [], "edges": {}, "stock": {"food": 200.0, "wood": 40.0, "stone": 0.0}, "flow": {}, "uid": 1}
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
				P.deps.append({"id": P.uid, "r": r, "cid": cid, "t": t, "x": p.x, "z": p.z, "size": size, "left": size * 2400.0, "fac": -1})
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
	# the deposits of what the ground holds
	for r in DEP_RES:
		var d: float = S.dep[Polity._ri(r)]
		if d <= 0:
			continue
		var cands: Array = []
		for t in tris:
			var p := tri_pos(sim, t)
			var pi_: int = clampi(p.py, 0, int(w.mh) - 1) * mw + clampi(p.px, 0, mw - 1)
			var hv: float = hgt[pi_]
			var ore: bool = r in ["coal", "iron", "copper", "rare", "uranium"]
			if ore and (P.zones[t] == 2 or (mnt[pi_] > 0 and hv > .76)):
				cands.append(t)
			elif (r == "oil" or r == "gas") and hv < .7 and P.zones[t] != 2:
				cands.append(t)
			elif r == "lithium" and hv < .76 and P.zones[t] == 0:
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
	if P.towns.size() > 0 and not PolTech.k(Polity.of(sim, int(sim.CO.pol.me)), "towns") > 0:
		return "Нові поселення відкриває «Нові поселення» в дереві розвитку"
	if not node_mine(sim, n):
		return "Поселення можна заснувати лише на суші своєї країни"
	for t in P.towns:
		if absi(t.i - n.x) + absi(t.j - n.y) < 4:
			return "Занадто близько до поселення %s" % t.name
	if P.towns.size() > 0:
		if float(P.stock.wood) < 30:
			return "Потрібно 30 деревини"
		if population(sim) < 60:
			return "Замало людей, щоб відселити 30"
	return ""


static func act_found(sim: Variant, n: Vector2i, name: String, free: bool = false) -> Dictionary:
	var why := "" if free else found_check(sim, n)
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
		P.stock.wood = float(P.stock.wood) - 30.0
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
				P.facs.append({"id": P.uid, "k": "gather", "pid": int(r.town), "lvl": 1, "made": {}})
				P.uid += 1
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


## the road's nodes from a to b along one of the lattice's eight directions (a straight or a diagonal run)
static func run(a: Vector2i, b: Vector2i) -> Array:
	var d := b - a
	if d == Vector2i.ZERO:
		return [a]
	if d.x != 0 and d.y != 0 and absi(d.x) != absi(d.y):
		return []
	var st := Vector2i(signi(d.x), signi(d.y))
	var out := [a]
	var c := a
	while c != b:
		c += st
		out.append(c)
	return out


## the end of a run from a towards a point: the direction of the eight nearest to it, as far as the point
static func snap(a: Vector2i, toward: Vector2) -> Vector2i:
	var v := toward - Vector2(a)
	if v.length() < .5:
		return a
	var ang := snappedf(v.angle(), PI / 4.0)
	var dir := Vector2i(roundi(cos(ang)), roundi(sin(ang)))
	var n := roundi(v.length() / Vector2(dir).length())
	return a + dir * maxi(1, n)


## (tests and hooks) the two runs that join a to b: the diagonal one, then the straight one
static func two_runs(a: Vector2i, b: Vector2i) -> Array:
	var d := b - a
	var n := mini(absi(d.x), absi(d.y))
	var m := a + Vector2i(signi(d.x), signi(d.y)) * n
	var out := []
	if n > 0:
		out.append(run(a, m))
	if m != b:
		out.append(run(m, b))
	return out


static func road_cost(sim: Variant, steps: int) -> float:
	return ceilf(steps * ROAD_WOOD * (1.0 - minf(.8, PolTech.k(Polity.of(sim, int(sim.CO.pol.me)), "road"))))


## what a run would cost and whether it can be laid: [new steps, wood, why not]
static func run_check(sim: Variant, nodes: Array) -> Array:
	if nodes.size() < 2:
		return [0, 0.0, "Оберіть точку по прямій або діагоналі сітки"]
	var n := 0
	for i in range(1, nodes.size()):
		var m := (node_xz(sim, nodes[i]) + node_xz(sim, nodes[i - 1])) / 2.0
		if not my_land(sim, m.x, m.y):
			return [0, 0.0, "Дорога може йти лише по суші своєї країни"]
		if not has_edge(sim, nodes[i - 1], nodes[i]):
			n += 1
	var c := road_cost(sim, n)
	if n == 0:
		return [0, 0.0, "Тут дорога вже є"]
	if float(of(sim).stock.wood) < c:
		return [n, c, "Бракує деревини: потрібно %d" % int(c)]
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
	return {"tone": "", "t": "", "d": ""}


## a deposit's node on the lattice: the nearest corner of its square, where a road reaches it
static func dep_node(sim: Variant, d: Dictionary) -> Vector2i:
	return node_at(sim, d.x, d.z)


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
	var t: String = FAC[k].tech
	return t == "" or PolTech.k(Polity.of(sim, int(sim.CO.pol.me)), t) > 0


static func cost_text(c: Dictionary) -> String:
	if c.is_empty():
		return "безкоштовно"
	var parts := []
	for r in c:
		parts.append("%s %d" % [PolTech.RES_N[r], int(c[r])])
	return ", ".join(parts)


static func build_check(sim: Variant, tid: int, k: String) -> String:
	var F: Dictionary = FAC[k]
	var P := of(sim)
	if town(sim, tid) == null:
		return "Немає такого поселення"
	if not open_(sim, k):
		return "Відкривається в дереві розвитку"
	if fac_at(sim, tid).size() >= PER_TOWN:
		return "У поселенні вже %d будівель" % PER_TOWN
	for r in F.cost:
		if float(P.stock.get(r, 0.0)) < float(F.cost[r]):
			return "Бракує: %s" % PolTech.RES_N[r]
	return ""


static func act_build(sim: Variant, tid: int, k: String) -> Dictionary:
	var why := build_check(sim, tid, k)
	if why != "":
		return {"tone": "warn", "t": "Не збудовано", "d": why}
	var F: Dictionary = FAC[k]
	var P := of(sim)
	for r in F.cost:
		P.stock[r] = float(P.stock[r]) - float(F.cost[r])
	P.facs.append({"id": P.uid, "k": k, "pid": tid, "lvl": 1, "made": {}})
	P.uid += 1
	var need: Array = F.in
	return {"tone": "good", "t": "Збудовано: %s" % F.n, "d": ("Прокладіть дорогу до родовища (%s) і підключіть його" % ", ".join(need.map(func(r): return RN[r][0].to_lower()))) if need.size() else ""}


static func upgrade_cost(f: Dictionary) -> Dictionary:
	var F: Dictionary = FAC[f.k]
	var c := {"wood": 20.0 * f.lvl}
	if f.lvl >= 2:
		c.stone = 20.0 * f.lvl
	for r in F.cost:
		c[r] = float(c.get(r, 0.0)) + float(F.cost[r]) * f.lvl
	return c


static func act_upgrade(sim: Variant, id: int) -> Dictionary:
	var f: Variant = fac(sim, id)
	if f == null or f.lvl >= MAX_LVL:
		return {}
	var c := upgrade_cost(f)
	var P := of(sim)
	for r in c:
		if float(P.stock.get(r, 0.0)) < float(c[r]):
			return {"tone": "warn", "t": "Бракує ресурсів", "d": "Потрібно: %s" % cost_text(c)}
	for r in c:
		P.stock[r] = float(P.stock[r]) - float(c[r])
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
	var ns: Variant = road_nodes(sim, dep_node(sim, d), Vector2i(t.i, t.j))
	if ns == null:
		return null
	var p := PackedFloat32Array([d.x, d.z])
	var L := 0.0
	var last := Vector2(d.x, d.z)
	for n in ns:
		var q := node_xz(sim, n)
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
	P.flow = {"food": 0.0, "wood": 0.0, "stone": 0.0}
	for f in P.facs:
		var F: Dictionary = FAC[f.k]
		f.made = {}
		if F.out == "":
			continue
		var q: float = float(F.q) / 30.0 * f.lvl * hands * (1.0 + PolTech.k(S, F.out))
		if F.in.size():
			var ds := []
			for l in P.links:
				if l.fac == f.id:
					var d: Variant = dep(sim, int(l.dep))
					if d != null and d.left > 0 and mine(sim, d):
						ds.append(d)
			if ds.is_empty():
				continue
			q *= minf(2.0, .7 + .3 * ds.size())
			for d in ds:
				d.left = maxf(0.0, float(d.left) - q / ds.size() * .5)
				if d.left <= 0:
					PolEvents.feed(sim, "econ", "warn", RN[d.r][1], "Родовище вичерпане: %s" % RN[d.r][0], "Підключіть інше родовище.")
		P.stock[F.out] = float(P.stock.get(F.out, 0.0)) + q
		P.flow[F.out] += q
		f.made[F.out] = q * 30.0
	# the food: everyone eats; with food in store the settlements grow (up to their houses and the country's order)
	var eat := pop / 30.0
	P.flow.food -= eat
	P.stock.food = float(P.stock.food) - eat
	var org := org_cap(sim)
	if P.stock.food < 0:   # hunger
		P.stock.food = 0.0
		for t in P.towns:
			t.pop = maxf(5.0, float(t.pop) * .992)
		if int(P.get("hunger", 0)) % 15 == 0:
			PolEvents.feed(sim, "soc", "bad", "alert", "Голод: їжі не вистачає", "Люди гинуть і тікають. Збудуйте збиральників чи поле.")
		P.hunger = int(P.get("hunger", 0)) + 1
	else:
		P.hunger = 0
		for t in P.towns:
			var room := minf(housing(sim, t) - float(t.pop), (org - pop) * float(t.pop) / maxf(1.0, pop))
			if room > 0 and (P.flow.food >= 0 or P.stock.food > eat * 20.0):   # fed now, or with three weeks in store
				var g := minf(room, maxf(.25, float(t.pop) * .006))
				t.pop = float(t.pop) + g
	P.blocked = "house" if P.towns.all(func(t): return float(t.pop) >= housing(sim, t) - .5) else ("org" if population(sim) >= org - .5 else "")
	# the points of development: the people think
	var T := PolTech.st(sim)
	T.pts = float(T.pts) + population(sim) / 150.0 * (1.0 + PolTech.k(S, "pts"))


## (the world's monthly turn: nothing more here, the settlements live by the day)
static func month(_sim: Variant) -> void:
	pass


static func zone_bytes(sim: Variant) -> PackedByteArray:
	return of(sim).get("zones", PackedByteArray())
