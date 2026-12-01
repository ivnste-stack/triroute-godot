class_name PolProd
extends RefCounted
## «Держава», production on the map. The land has its natural resources where they are: zones of forest,
## of stone and of fertile soil over the triangles (a layer of the map paints them), and deposits — small
## squares on the map — of what lies in each country's ground (oil, gas, coal, uranium, ores, rare metals),
## the ores in the mountains, oil and gas in the lowlands. The player builds production in the towns of the
## country (money, wood and stone: a sawmill and a quarry first) and joins a deposit to a plant by a line along
## the roads; only then does the plant work, and what it makes goes to the country's stores (wood and stone
## for building, the goods to the economy). The state: CO.pol.prod.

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
	var P := {"zones": zones, "deps": [], "facs": [], "links": [], "stock": {"wood": 40.0, "stone": 40.0}, "uid": 1}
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


# ====================================================================== the player's production
static func fac_at(sim: Variant, pid: int) -> Array:
	return of(sim).get("facs", []).filter(func(f): return f.pid == pid)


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


static func build_check(sim: Variant, pid: int, k: String) -> String:
	var me := int(sim.CO.pol.me)
	var F: Dictionary = FAC[k]
	var P := of(sim)
	if int(sim.PL[pid].cid) != me:
		return "Будувати можна лише в містах своєї країни"
	if fac_at(sim, pid).size() >= PER_TOWN:
		return "У місті вже %d виробництва" % PER_TOWN
	if Polity.of(sim, me).treasury < F.cost:
		return "Бракує коштів у скарбниці"
	if P.stock.wood < F.wood:
		return "Бракує деревини"
	if P.stock.stone < F.stone:
		return "Бракує каменю"
	return ""


static func act_build(sim: Variant, pid: int, k: String) -> Dictionary:
	var why := build_check(sim, pid, k)
	if why != "":
		return {"tone": "warn", "t": "Не збудовано", "d": why}
	var F: Dictionary = FAC[k]
	var P := of(sim)
	Polity.of(sim, int(sim.CO.pol.me)).treasury -= F.cost
	P.stock.wood -= F.wood
	P.stock.stone -= F.stone
	P.facs.append({"id": P.uid, "k": k, "pid": pid, "lvl": 1, "made": {}})
	P.uid += 1
	PolEvents.feed(sim, "econ", "good", F.ic, "Збудовано: %s у місті %s" % [F.n, sim.PL[pid].name], "Підключіть до нього родовище: клікніть на квадратик ресурсу на мапі.")
	return {"tone": "good", "t": "Збудовано: %s" % F.n, "d": "Тепер підключіть родовище: клікніть на його квадратик на мапі"}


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


## the way of a line: from the deposit to the town nearest it, then by road to the plant's town
static func link_path(sim: Variant, d: Dictionary, f: Dictionary) -> Variant:
	var near := -1
	var bd := 1e9
	for p in sim.PL:
		if int(p.cid) != int(d.cid) and int(p.cid) != int(sim.PL[f.pid].cid):
			continue
		var dd := Vector2(p.x - d.x, p.z - d.z).length()
		if dd < bd:
			bd = dd
			near = int(p.id)
	if near < 0:
		return null
	var path := PackedFloat32Array([d.x, d.z])
	if near == int(f.pid):
		path.append_array([sim.PL[near].x, sim.PL[near].z])
	else:
		var r: Variant = sim.co_route("road", near, int(f.pid))
		if r == null:
			return null
		path.append_array(r.p)
	var L := 0.0
	for i in range(2, path.size(), 2):
		L += Vector2(path[i] - path[i - 2], path[i + 1] - path[i - 1]).length()
	return {"p": path, "len": L}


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
		return {"tone": "warn", "t": "Не підключено", "d": "Немає дороги від родовища до заводу"}
	var P := of(sim)
	P.links.append({"id": P.uid, "dep": d.id, "fac": f.id, "p": path.p, "len": path.len})
	P.uid += 1
	d.fac = f.id
	return {"tone": "good", "t": "Підключено: %s → %s" % [RN[d.r][0], FAC[f.k].n], "d": "Ресурс іде дорогою до міста %s" % sim.PL[f.pid].name}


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
