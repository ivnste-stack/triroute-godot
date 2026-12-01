class_name PolProd
extends RefCounted
## «Держава», production on the map. The land has its natural resources where they are: zones of forest,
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
const FAC := {
	"sawmill": {"n": "Лісопилка", "ic": "tree", "in": ["wood"], "out": "wood", "cost": .2, "wood": 0, "stone": 10, "d": "Ліс на деревину для будівництва."},
	"quarry": {"n": "Каменоломня", "ic": "layers", "in": ["stone"], "out": "stone", "cost": .2, "wood": 10, "stone": 0, "d": "Кам'яні породи на камінь для будівництва."},
	"farm": {"n": "Агрокомплекс", "ic": "wheat", "in": ["soil"], "out": "grain", "cost": .6, "wood": 20, "stone": 10, "d": "Родючі ґрунти дають зерно."},
	"refinery": {"n": "Нафтопереробний завод", "ic": "fuel", "in": ["oil"], "out": "fuel", "cost": 1.5, "wood": 20, "stone": 40, "d": "Нафта на пальне."},
	"power": {"n": "Теплова електростанція", "ic": "bolt", "in": ["coal", "gas"], "any": true, "out": "energy", "cost": 1.2, "wood": 15, "stone": 40, "d": "Вугілля або газ на електроенергію."},
	"smelter": {"n": "Металургійний завод", "ic": "beam", "in": ["iron", "coal"], "out": "steel", "cost": 2.0, "wood": 20, "stone": 60, "d": "Залізна руда й вугілля на сталь: потрібні обидва."},
	"ore": {"n": "Збагачувальна фабрика", "ic": "ore", "in": ["iron", "copper", "lithium", "rare"], "any": true, "out": "*", "cost": 1.0, "wood": 20, "stone": 30, "d": "Руди й рідкісні метали на продаж і для промисловості."},
	"nuclear": {"n": "Атомна електростанція", "ic": "atom", "in": ["uranium"], "out": "energy", "cost": 4.0, "wood": 30, "stone": 120, "d": "Уран на електроенергію: багато й стабільно."}}
const FAC_ORDER := ["sawmill", "quarry", "farm", "refinery", "power", "smelter", "ore", "nuclear"]
const BUILD_UNIT := 12.0   # wood or stone a month from a sawmill or a quarry of level 1
const PER_TOWN := 3        # production sites in one town
const MAX_LVL := 5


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
	var P := {"zones": zones, "deps": [], "facs": [], "links": [], "towns": [], "roads": [], "stock": {"wood": 40.0, "stone": 40.0}, "uid": 1}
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
		if n == 0 and z != 3:   # every country has a little wood and stone to build with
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
const TOWN_COST := .3      # $B a town
const ROAD_COST := .04     # $B a step of the lattice (≈ 40 km)
const SQ := .125           # a lattice square in world units


static func town(sim: Variant, id: int) -> Variant:
	for t in of(sim).get("towns", []):
		if t.id == id:
			return t
	return null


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


static func found_check(sim: Variant, n: Vector2i) -> String:
	var c := node_xz(sim, n)
	for o in [Vector2(.02, .02), Vector2(-.02, .02), Vector2(.02, -.02), Vector2(-.02, -.02)]:
		if not my_land(sim, c.x + o.x, c.y + o.y):
			return "Місто можна заснувати лише на суші своєї країни"
	for t in of(sim).get("towns", []):
		if absi(t.i - n.x) + absi(t.j - n.y) < 3:
			return "Занадто близько до міста %s" % t.name
	if Polity.of(sim, int(sim.CO.pol.me)).treasury < TOWN_COST:
		return "Бракує коштів у скарбниці"
	return ""


static func act_found(sim: Variant, n: Vector2i, name: String) -> Dictionary:
	var why := found_check(sim, n)
	name = name.strip_edges()
	if why == "" and name == "":
		why = "Потрібна назва"
	if why == "" and of(sim).towns.any(func(t): return t.name == name):
		why = "Місто з такою назвою вже є"
	if why != "":
		return {"tone": "warn", "t": "Місто не засновано", "d": why}
	var P := of(sim)
	var c := node_xz(sim, n)
	Polity.of(sim, int(sim.CO.pol.me)).treasury -= TOWN_COST
	var t := {"id": P.uid, "name": name, "i": n.x, "j": n.y, "x": c.x, "z": c.y, "cid": int(sim.CO.pol.me)}
	P.uid += 1
	P.towns.append(t)
	PolEvents.feed(sim, "soc", "good", "building", "Засновано місто %s" % name, "Збудуйте в ньому виробництво й прокладіть дороги до родовищ.")
	return {"tone": "good", "t": "Засновано місто %s" % name, "d": "−$%.1f млрд зі скарбниці" % TOWN_COST, "town": t.id}


## a name from the world's names nobody uses yet
static func random_name(sim: Variant, rng: RandomNumberGenerator) -> String:
	var used := {}
	for t in of(sim).get("towns", []):
		used[t.name] = true
	var pool: Array = sim.PL.filter(func(p): return not used.has(String(p.name)))
	if pool.is_empty():
		return "Місто %d" % (used.size() + 1)
	return String(pool[rng.randi() % pool.size()].name)


## a road node: a town ("t<id>") or a deposit ("d<id>"); its point and its lattice node
static func node_of(sim: Variant, key: String) -> Dictionary:
	var id := int(key.substr(1))
	var o: Variant = town(sim, id) if key.begins_with("t") else dep(sim, id)
	if o == null:
		return {}
	return {"x": float(o.x), "z": float(o.z), "n": node_at(sim, o.x, o.z), "name": String(o.name) if key.begins_with("t") else RN[o.r][0]}


## a road's way over the lattice from a to b (as straight as the lattice lets it), on the player's land only
static func road_way(sim: Variant, a: String, b: String) -> Variant:
	var A := node_of(sim, a)
	var B := node_of(sim, b)
	if A.is_empty() or B.is_empty():
		return null
	var pts: Array = [Vector2(A.x, A.z)]
	var n0: Vector2i = A.n
	var n1: Vector2i = B.n
	var dx := n1.x - n0.x
	var dy := n1.y - n0.y
	var steps := maxi(absi(dx), absi(dy))
	var diag := mini(absi(dx), absi(dy))
	var cur := n0
	var acc := 0
	if node_xz(sim, cur).distance_to(pts[0]) > .001:
		pts.append(node_xz(sim, cur))
	for k in steps:   # the diagonal steps spread evenly among the straight ones
		acc += diag
		var dg := acc >= steps
		if dg:
			acc -= steps
		if absi(dx) >= absi(dy):
			cur += Vector2i(signi(dx), signi(dy) if dg else 0)
		else:
			cur += Vector2i(signi(dx) if dg else 0, signi(dy))
		pts.append(node_xz(sim, cur))
	var end := Vector2(B.x, B.z)
	if pts[pts.size() - 1].distance_to(end) > .001:
		pts.append(end)
	var p := PackedFloat32Array()
	var L := 0.0
	for i in pts.size():
		if i > 0:
			var m: Vector2 = (pts[i] + pts[i - 1]) / 2.0
			if not my_land(sim, m.x, m.y):
				return {"err": "Дорога пройшла б морем або чужою землею: прокладіть її через інше місто"}
			L += pts[i].distance_to(pts[i - 1])
		p.append_array([pts[i].x, pts[i].y])
	return {"p": p, "len": L, "cost": snappedf(ROAD_COST * L / SQ, .01)}


static func has_road(sim: Variant, a: String, b: String) -> bool:
	return of(sim).get("roads", []).any(func(r): return (r.a == a and r.b == b) or (r.a == b and r.b == a))


static func act_road(sim: Variant, a: String, b: String) -> Dictionary:
	if a == b or has_road(sim, a, b):
		return {"tone": "warn", "t": "Дорогу не прокладено", "d": "Ця дорога вже є"}
	var r: Variant = road_way(sim, a, b)
	if r == null:
		return {}
	if r.has("err"):
		return {"tone": "warn", "t": "Дорогу не прокладено", "d": r.err}
	var S := Polity.of(sim, int(sim.CO.pol.me))
	if S.treasury < r.cost:
		return {"tone": "warn", "t": "Дорогу не прокладено", "d": "Потрібно $%.2f млрд" % r.cost}
	S.treasury -= r.cost
	var P := of(sim)
	P.roads.append({"id": P.uid, "a": a, "b": b, "p": r.p, "len": r.len})
	P.uid += 1
	return {"tone": "good", "t": "Прокладено дорогу: %s — %s" % [node_of(sim, a).name, node_of(sim, b).name], "d": "−$%.2f млрд" % r.cost}


## the way by the roads from one node to another (the roads' own lines joined), null when they do not meet
static func road_path(sim: Variant, from: String, to: String) -> Variant:
	var adj := {}
	for r in of(sim).get("roads", []):
		if not adj.has(r.a):
			adj[r.a] = []
		if not adj.has(r.b):
			adj[r.b] = []
		adj[r.a].append([r.b, r, false])
		adj[r.b].append([r.a, r, true])
	if not adj.has(from):
		return null
	var prev := {from: null}
	var q := [from]
	while q.size():
		var u: String = q.pop_front()
		if u == to:
			break
		for e in adj.get(u, []):
			if not prev.has(e[0]):
				prev[e[0]] = [u, e[1], e[2]]
				q.append(e[0])
	if not prev.has(to):
		return null
	var legs := []
	var v := to
	while prev[v] != null:
		legs.push_front(prev[v])
		v = prev[v][0]
	var p := PackedFloat32Array()
	var L := 0.0
	for lg in legs:
		var rp: PackedFloat32Array = lg[1].p
		var n := rp.size() / 2
		for k in n:
			var i: int = (n - 1 - k) if lg[2] else k
			if p.size() >= 2 and k == 0:
				continue   # the joint is the end of the leg before
			p.append_array([rp[i * 2], rp[i * 2 + 1]])
		L += float(lg[1].len)
	return {"p": p, "len": L}


# ====================================================================== the player's production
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


static func build_check(sim: Variant, tid: int, k: String) -> String:
	var me := int(sim.CO.pol.me)
	var F: Dictionary = FAC[k]
	var P := of(sim)
	if town(sim, tid) == null:
		return "Немає такого міста"
	if fac_at(sim, tid).size() >= PER_TOWN:
		return "У місті вже %d виробництва" % PER_TOWN
	if Polity.of(sim, me).treasury < F.cost:
		return "Бракує коштів у скарбниці"
	if P.stock.wood < F.wood:
		return "Бракує деревини"
	if P.stock.stone < F.stone:
		return "Бракує каменю"
	return ""


static func act_build(sim: Variant, tid: int, k: String) -> Dictionary:
	var why := build_check(sim, tid, k)
	if why != "":
		return {"tone": "warn", "t": "Не збудовано", "d": why}
	var F: Dictionary = FAC[k]
	var P := of(sim)
	Polity.of(sim, int(sim.CO.pol.me)).treasury -= F.cost
	P.stock.wood -= F.wood
	P.stock.stone -= F.stone
	P.facs.append({"id": P.uid, "k": k, "pid": tid, "lvl": 1, "made": {}})
	P.uid += 1
	PolEvents.feed(sim, "econ", "good", F.ic, "Збудовано: %s у місті %s" % [F.n, town(sim, tid).name], "Прокладіть дорогу до родовища й підключіть його до заводу.")
	return {"tone": "good", "t": "Збудовано: %s" % F.n, "d": "Тепер прокладіть дорогу до родовища й підключіть його"}


static func upgrade_cost(f: Dictionary) -> Array:   # $B, wood, stone
	var F: Dictionary = FAC[f.k]
	return [F.cost * .8 * f.lvl, ceilf(F.wood * .5 * f.lvl), ceilf(F.stone * .5 * f.lvl)]


static func act_upgrade(sim: Variant, id: int) -> Dictionary:
	var f: Variant = fac(sim, id)
	if f == null or f.lvl >= MAX_LVL:
		return {}
	var c := upgrade_cost(f)
	var P := of(sim)
	var S := Polity.of(sim, int(sim.CO.pol.me))
	if S.treasury < c[0] or P.stock.wood < c[1] or P.stock.stone < c[2]:
		return {"tone": "warn", "t": "Бракує ресурсів", "d": "Потрібно $%.1f млрд, деревина %d, камінь %d" % [c[0], int(c[1]), int(c[2])]}
	S.treasury -= c[0]
	P.stock.wood -= c[1]
	P.stock.stone -= c[2]
	f.lvl += 1
	return {"tone": "good", "t": "%s — рівень %d" % [FAC[f.k].n, f.lvl], "d": "Потужність зросла"}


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


## the way of a line: only by the player's roads, from the deposit to the plant's town
static func link_path(sim: Variant, d: Dictionary, f: Dictionary) -> Variant:
	return road_path(sim, "d%d" % d.id, "t%d" % f.pid)


static func link_check(sim: Variant, d: Dictionary, f: Dictionary) -> String:
	if not mine(sim, d):
		return "Родовище не на вашій землі"
	if not FAC[f.k].in.has(d.r):
		return "%s не переробляє цей ресурс" % FAC[f.k].n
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
		return {"tone": "warn", "t": "Не підключено", "d": "Немає дороги від родовища до міста заводу: прокладіть її"}
	var P := of(sim)
	P.links.append({"id": P.uid, "dep": d.id, "fac": f.id, "p": path.p, "len": path.len})
	P.uid += 1
	d.fac = f.id
	return {"tone": "good", "t": "Підключено: %s → %s" % [RN[d.r][0], FAC[f.k].n], "d": "Ресурс іде дорогою до міста %s" % town(sim, f.pid).name}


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


## a plant's capacity a month at its level, in the units of what it makes
static func cap(sim: Variant, f: Dictionary, g: String) -> float:
	if g == "wood" or g == "stone":
		return BUILD_UNIT * f.lvl
	var kc: float = float(sim.CO.pol.ec.get("kc", {}).get(g, 1.0)) if sim.CO.pol.has("ec") else 1.0
	return PolEcon.LVL_VALUE / PolEcon.GOODS[g].p * kc * f.lvl * .6


## the month: every plant takes from its deposits what it can work and puts what it makes in the stores
static func month(sim: Variant) -> void:
	var P := of(sim)
	if P.is_empty():
		return
	var me := int(sim.CO.pol.me)
	var S := Polity.of(sim, me)
	var E: Dictionary = sim.CO.pol.ec.st.get(str(me), {}) if sim.CO.pol.has("ec") else {}
	for f in P.facs:
		var F: Dictionary = FAC[f.k]
		f.made = {}
		S.treasury -= F.cost * .01 * f.lvl   # the upkeep
		var ls: Array = P.links.filter(func(l): return l.fac == f.id)
		var ds := []
		for l in ls:
			var d: Variant = dep(sim, int(l.dep))
			if d != null and d.left > 0 and mine(sim, d):
				ds.append(d)
		if ds.is_empty():
			continue
		if F.out == "*":   # each ore to its own good
			for d in ds:
				var q := minf(d.left, cap(sim, f, d.r) * (.5 + .25 * d.size))
				d.left -= q
				_put(sim, P, E, d.r, q)
				f.made[d.r] = float(f.made.get(d.r, 0.0)) + q
			continue
		var out: String = "grain" if F.out == "grain" else F.out
		var c := cap(sim, f, out)
		var av := {}    # deposit id → what it can give this month
		var got := {}   # resource → what all its deposits can give
		for d in ds:
			av[d.id] = minf(d.left, c * (.5 + .25 * d.size))
			got[d.r] = float(got.get(d.r, 0.0)) + av[d.id]
		var any_: bool = F.get("any", false)
		var q := 0.0
		if any_:
			q = _sum(got)
		else:
			q = 1e9
			for r in F.in:
				q = minf(q, float(got.get(r, 0.0)))
		q = minf(q, c)
		if q <= 0:
			continue
		# what was taken, from each deposit by its share: of the whole (any input) or of its own input (all of them)
		var tot := _sum(got)
		for d in ds:
			var take: float = q * av[d.id] / maxf(.001, tot if any_ else float(got[d.r]))
			d.left = maxf(0.0, d.left - take)
			if d.left <= 0:
				PolEvents.feed(sim, "econ", "warn", RN[d.r][1], "Родовище вичерпане: %s" % RN[d.r][0], "Підключіть до заводу інше родовище.")
		_put(sim, P, E, out, q)
		f.made[out] = q


static func _sum(d: Dictionary) -> float:
	var x := 0.0
	for k in d:
		x += d[k]
	return x


static func _put(sim: Variant, P: Dictionary, E: Dictionary, g: String, q: float) -> void:
	if g == "wood" or g == "stone":
		P.stock[g] = float(P.stock.get(g, 0.0)) + q
	elif E.size() and E.stock.has(g):
		E.stock[g] += q


## the zones for the map: a byte a triangle (0 none, 1 forest, 2 stone, 3 fertile soil)
static func zone_bytes(sim: Variant) -> PackedByteArray:
	return of(sim).get("zones", PackedByteArray())
