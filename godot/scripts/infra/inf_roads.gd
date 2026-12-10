class_name InfRoads
extends RefCounted
## «Інфраструктура»: the player's networks — the roads, the power lines, the water mains, the gas and the oil
## pipelines, the fibre. Each goes on the lattice of the map in half-squares (nbrs: half a side of a square,
## across it to the centre or half its diagonal), over any land of any state, paid from the corporation's cash by the
## kilometre (the mountains dearer). A settlement or an enterprise out of town stands on a node of the lattice;
## what one network joins trades in it what that network carries (InfSim.NET_OF): the settlements share it, an
## enterprise sells and buys there. An enterprise whose main good no network of its kind takes away is off.

## the kinds the player builds: [the name, a short name, $ a km on the plain, the colour, the icon, what it carries]
const KINDS := {
	"road": ["Автомобільна дорога", "Дорога", 150000.0, "#f08a3a", "road", "усі вантажі, крім газу й нафти"],
	"power": ["Лінія електропередач", "ЛЕП", 200000.0, "#ffd84a", "bolt", "електроенергію"],
	"water": ["Водопровід", "Водогін", 300000.0, "#3fd6c8", "drop", "технічну й питну воду"],
	"gas": ["Газопровід", "Газопровід", 450000.0, "#3d7bff", "flame", "природний газ"],
	"oil": ["Нафтопровід", "Нафтопровід", 600000.0, "#b0633a", "barrel", "сиру нафту"],
	"net": ["Оптоволоконна лінія", "Оптоволокно", 25000.0, "#c08cff", "antenna", "інтернет"],
	"pass": ["Пасажирський маршрут", "Пасажири", 40000.0, "#f2f4f8", "users", "людей на роботу (автобуси й приміські потяги)"]}
const ORDER := ["road", "power", "water", "gas", "oil", "net", "pass"]
const MOUNT := 2.5        # how much dearer it is in the mountains (at their highest)
const SEA := 3.0          # a pipeline on the sea bottom: how much dearer
const SEA_OK := {"oil": true, "gas": true}

static func of(sim: Variant) -> Dictionary:
	return InfWorld.of(sim)


## the edges of a kind: {PolProd._ek(a, b): true}
static func edges(I: Dictionary, kind: String = "road") -> Dictionary:
	if not I.has("lat2"):
		_halve(I)
	if not I.has("nets"):
		I.nets = {}
		if I.has("roads"):   # the saves from before the other networks
			I.nets.road = I.roads
			I.erase("roads")
	if not I.nets.has(kind):
		I.nets[kind] = {}
	return I.nets[kind]


static func node_xz(sim: Variant, n: Vector2i) -> Vector2:
	return PolProd.rnode_xz(sim, n)


static func node_at(sim: Variant, x: float, z: float) -> Vector2i:
	return PolProd.rnode_at(sim, x, z)


## the lattice of «Інфраструктура», in half-squares: every point — the squares' corners, the middles of their
## sides and their centres. A line goes half a side at a time along the squares' sides and across them (a side's
## middle to the centre), and half a diagonal (a corner to the centre): so it can stop or turn half way along a
## side as along a diagonal. The diagonals only from the corners and the centres (x + y even): they never cross
const AX := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const DG := [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]


static func nbrs(sim: Variant, n: Vector2i) -> Array:
	var w: Dictionary = sim.world_d
	var W := int(w.sqw) * PolProd.RF
	var H := int(w.sqh) * PolProd.RF
	var out := []
	for o in (AX + DG if (n.x + n.y) % 2 == 0 else AX):
		var m: Vector2i = n + o
		if m.x >= 0 and m.y >= 0 and m.x <= W and m.y <= H:
			out.append(m)
	return out


static func is_step(sim: Variant, a: Vector2i, b: Vector2i) -> bool:
	var d := (b - a).abs()
	if d.x > 1 or d.y > 1 or d == Vector2i.ZERO or (d.x == 1 and d.y == 1 and (a.x + a.y) % 2 != 0):
		return false
	var w: Dictionary = sim.world_d
	return b.x >= 0 and b.y >= 0 and b.x <= int(w.sqw) * PolProd.RF and b.y <= int(w.sqh) * PolProd.RF


## the node nearest a point of the lattice
static func rnode_round(q: Vector2) -> Vector2i:
	return Vector2i(roundi(q.x), roundi(q.y))


## the native search (TRInfPath, native/src/godot/tr_inf_path.cpp) set up for the world once: the squares'
## diagonals and every triangle's dearness; null without the native module (then the same in GDScript)
static var _np: Object = null
static var _np_w := ""
static var _np_k := ""


static func _nat(sim: Variant) -> Object:
	if not ClassDB.class_exists("TRInfPath"):
		return null
	var w: Dictionary = sim.world_d
	var wk := "%d|%d|%d|%d" % [int(sim.seed_value), int(w.sqw), int(w.sqh), (w.sql as PackedInt32Array).size()]
	if _np == null or wk != _np_w:
		var sql: PackedInt32Array = w.sql
		var td := PackedFloat32Array()
		td.resize(sql.size())
		for t in sql.size():
			td[t] = -1.0 if sql[t] < 0 else 1.0 + (MOUNT - 1.0) * _mount(sim, t)
		var sd := PackedInt32Array()
		for x in w.sqd:
			sd.append(int(x))
		_np = ClassDB.instantiate("TRInfPath")
		_np.setup(int(w.sqw), int(w.sqh), sd, td)
		_np_w = wk
		_np_k = ""
	return _np


## … with the sides of the kind searched for (along its own lines the way goes almost free)
static func _nat_kind(sim: Variant, I: Dictionary, kind: String) -> Object:
	var np := _nat(sim)
	if np == null:
		return null
	var E := edges(I, kind)
	var SE := sedges(I, kind)
	var kk := "%s|%s|%d|%d|%d" % [_np_w, kind, int(I.get("rver", 0)), E.size(), SE.size()]
	if kk != _np_k:
		var keys := PackedInt64Array()
		for D in [E, SE]:
			for k in D:
				var v: PackedStringArray = String(k).split(",")
				keys.append(_ik(Vector2i(int(v[0]), int(v[1])), Vector2i(int(v[2]), int(v[3]))))
		np.set_own(keys)
		_np_k = kk
	return np


## the straight way from a to b along the lattice: each step the one that brings it nearer and keeps nearest
## to the line from a to b
static func way(sim: Variant, a: Vector2i, b: Vector2i) -> Array:
	var np := _nat(sim)
	if np != null:
		return np.way(a, b)
	var out := [a]
	var L := Vector2(b - a)
	var ll := maxf(L.length(), .001)
	var c := a
	for _i in 4000:
		if c == b:
			break
		var dc := Vector2(b - c).length()
		var best: Variant = null
		var bs := INF
		for n in nbrs(sim, c):
			var dn := Vector2(b - n).length()
			if dn >= dc - .001:
				continue
			var sc: float = absf(L.cross(Vector2(n - a))) / ll + dn * .01
			if sc < bs:
				bs = sc
				best = n
		if best == null:
			break
		c = best
		out.append(c)
	return out


## the saves from before the half-square lattice: a whole side of a square becomes its two halves
static func _halve(I: Dictionary) -> void:
	if I.get("lat2", false):
		return
	I.lat2 = true
	for g in ["nets", "snets"]:
		for kind in I.get(g, {}):
			var E: Dictionary = I[g][kind]
			for k in E.keys():
				var v: PackedStringArray = String(k).split(",")
				var a := Vector2i(int(v[0]), int(v[1]))
				var b := Vector2i(int(v[2]), int(v[3]))
				var d := b - a
				if d.abs() != Vector2i(2, 0) and d.abs() != Vector2i(0, 2):
					continue
				var x: Variant = E[k]
				E.erase(k)
				var m := a + d / 2
				E[PolProd._ek(a, m)] = float(x) / 2.0 if (x is float or x is int) else x
				E[PolProd._ek(m, b)] = float(x) / 2.0 if (x is float or x is int) else x


static func city_node(sim: Variant, ct: Dictionary) -> Vector2i:
	return node_at(sim, float(ct.x), float(ct.z))


static func ent_node(sim: Variant, e: Dictionary) -> Vector2i:
	return node_at(sim, float(e.x), float(e.z))


## the states' own old networks of a kind: only in the saves from before the empty start (the world now starts with
## no lines: every one is the player's to lay); the player pays nothing for them, takes them down for nothing
static func sedges(I: Dictionary, kind: String = "road") -> Dictionary:
	if not I.has("lat2"):
		_halve(I)
	if not I.has("snets"):
		I.snets = {}
	if not I.snets.has(kind):
		I.snets[kind] = {}
	return I.snets[kind]


## a line of the kind on a side: the player's or a state's
static func has_edge(I: Dictionary, a: Vector2i, b: Vector2i, kind: String = "road") -> bool:
	var k := PolProd._ek(a, b)
	return edges(I, kind).has(k) or sedges(I, kind).has(k)


static var _hub := {}
static var _hub_k := ""


## the nodes of the settlements and of the enterprises out of town: the lines meet there (drawn side by side
## by them, InfLines)
static func hubs(sim: Variant, I: Dictionary) -> Dictionary:
	var k := "%d|%d|%d" % [int(sim.seed_value), I.cities.size(), I.ents.size()]
	if k != _hub_k:
		_hub_k = k
		_hub = {}
		for ct in I.cities:
			_hub[city_node(sim, ct)] = true
		for e in I.ents:
			if not e.get("in", false):
				_hub[ent_node(sim, e)] = true
	return _hub


static func own_edge(I: Dictionary, a: Vector2i, b: Vector2i, kind: String = "road") -> bool:
	return edges(I, kind).has(PolProd._ek(a, b))


static func on_net(I: Dictionary, sim: Variant, n: Vector2i, kind: String = "road") -> bool:
	for o in nbrs(sim, n):
		if has_edge(I, n, o, kind):
			return true
	return false


## the land under a side: the triangles on either side of it ([] when both are sea)
static func _tris(sim: Variant, a: Vector2i, b: Vector2i) -> Array:
	var pa := node_xz(sim, a)
	var pb := node_xz(sim, b)
	var m := (pa + pb) / 2.0
	var nv := (pb - pa).orthogonal().normalized() * PolProd.SQ * .08
	var out := []
	for p in [m + nv, m - nv]:
		var t := PolProd.tri_at(sim, p.x, p.y)
		if t >= 0 and int(sim.world_d.sql[t]) >= 0:
			out.append(t)
	return out


## how mountainous a triangle is (0 … 1)
static func _mount(sim: Variant, t: int) -> float:
	if not sim.has_meta("inf_mount"):
		var M := {}
		var L := InfWorld.land(sim)
		for c in L:
			for q in L[c]:
				M[int(q[0])] = clampf(float(q[4]), 0.0, 1.0)
		sim.set_meta("inf_mount", M)
	return float(sim.get_meta("inf_mount").get(t, 0.0))


## a side's kilometres and its price for a kind; -1 off the land
static var _sc := {}        # the sides' km and how dear the ground is (the ground does not change)
static var _sc_w := -1


static func step_cost(sim: Variant, a: Vector2i, b: Vector2i, kind: String = "road") -> Array:
	var g := _gr(sim, a, b, _ik(a, b))
	if float(g[1]) < 0:   # the sea: only the pipelines, on the bottom, dearer
		return [g[0], float(g[0]) * float(KINDS[kind][2]) * SEA] if SEA_OK.has(kind) else [0.0, -1.0]
	return [g[0], float(g[0]) * float(KINDS[kind][2]) * float(g[1])]


static func _gr(sim: Variant, a: Vector2i, b: Vector2i, ik: int) -> Array:
	if _sc_w != int(sim.seed_value) or _sc.size() > 600000:
		_sc = {}
		_sc_w = int(sim.seed_value)
	var g: Variant = _sc.get(ik)
	if g == null:
		g = _ground(sim, a, b)
		_sc[ik] = g
	return g


## a side's km and the dearness of its ground (1 the plain … MOUNT the mountains; -1 the sea)
static func _ground(sim: Variant, a: Vector2i, b: Vector2i) -> Array:
	var km: float = Vector2(b - a).length() / PolProd.RF * PolProd.SQ * InfWorld.KM_U
	var np := _nat(sim)
	if np != null:
		return [km, float(np.dear(a, b))]
	var ts := _tris(sim, a, b)
	if ts.is_empty():
		return [km, -1.0]
	var mt := 0.0
	for t in ts:
		mt = maxf(mt, _mount(sim, t))
	return [km, 1.0 + (MOUNT - 1.0) * mt]


## what a run along the lattice would cost and whether it can be laid: [new or raised steps, km, $, why not].
## A class over the one a side of the player's has raises it: the difference paid
static func check(sim: Variant, nodes: Array, kind: String = "road", cls: int = 0) -> Array:
	var I := of(sim)
	if nodes.size() < 2:
		return [0, 0.0, 0.0, "Наведіть на точку, куди вести лінію"]
	var n := 0
	var km := 0.0
	var cost := 0.0
	var E := edges(I, kind)
	var pend := 0
	for i in range(1, nodes.size()):
		if not is_step(sim, nodes[i - 1], nodes[i]):
			return [0, 0.0, 0.0, "Лінія йде лише по сторонах трикутників сітки"]
		var sc := step_cost(sim, nodes[i - 1], nodes[i], kind)
		if float(sc[1]) < 0:
			return [0, 0.0, 0.0, "Морем ідуть лише нафто- й газопроводи (по дну)"]
		var ek := PolProd._ek(nodes[i - 1], nodes[i])
		if InfBuild.pending(I, kind, ek):
			pend += 1
			continue
		if not has_edge(I, nodes[i - 1], nodes[i], kind):
			n += 1
			km += float(sc[0])
			cost += float(sc[1]) * float(InfFlow.CLS_K[cls])
		elif E.has(ek) and InfFlow.cls_of(I, kind, ek) < cls:
			n += 1
			km += float(sc[0])
			cost += maxf(0.0, float(sc[1]) * float(InfFlow.CLS_K[cls]) - float(E[ek]))
	if n == 0:
		return [0, 0.0, 0.0, "Тут вона вже будується" if pend > 0 else "Тут вона вже є"]
	if I.has("gov"):   # «Країна»: on its own land, or a partner's that lets it; the work paid now (InfBuild)
		cost *= InfEnt.price_k(sim)   # the start's year: cheaper
		var be := InfGov.build_err(sim, InfGov.me(sim), nodes, kind)
		if be != "":
			return [n, km, cost, be]
		if float(sim.CO.cash) < cost * (1.0 - InfBuild.MAT_SH):
			return [n, km, cost, "Бракує грошей на роботи: потрібно %s" % Ui.usd(cost * (1.0 - InfBuild.MAT_SH))]
		return [n, km, cost, ""]
	if float(sim.CO.cash) < cost:
		return [n, km, cost, "Бракує грошей: потрібно %s" % Ui.usd(cost)]
	return [n, km, cost, ""]


## a run laid (of a class: the sides of the player's of a lower one on it raised to it); the result's "new": the
## sides laid, "up": [side, its class, its price] of those raised (for the undo)
static func act_run(sim: Variant, nodes: Array, kind: String = "road", cls: int = 0) -> Dictionary:
	var ck := check(sim, nodes, kind, cls)
	if ck[3] != "":
		return {"tone": "warn", "t": "Не прокладено", "d": ck[3]}
	var I := of(sim)
	if I.has("gov"):   # «Країна»: a project of the state's (InfBuild): built in days, of materials
		var o := InfBuild.order(sim, InfGov.me(sim), nodes, kind, cls)
		if o.is_empty():
			return {"tone": "warn", "t": "Не прокладено", "d": "Тут вона вже є"}
		if o.merged:   # one more click of the same run: no new toast
			return {"tone": "", "t": "", "d": "", "cost": float(o.work), "new": o.new, "up": o.up}
		return {"tone": "good", "t": "Будівництво почато", "d": "%s, %s км: близько %d днів. Роботи — %s зараз, матеріали (%s) — поступово, за ціною дня." % [
			KINDS[kind][1], Ui._f(float(o.km), 0), roundi(float(InfBuild.find(sim, int(o.id)).get("days", InfBuild.days_of(kind, float(o.km), cls)))),
			Ui.usd(float(o.work)), InfBuild.mat_names(kind)], "cost": float(o.work), "new": o.new, "up": o.up}
	var E := edges(I, kind)
	var nw := []
	var up := []
	for i in range(1, nodes.size()):
		var ek := PolProd._ek(nodes[i - 1], nodes[i])
		var price := float(step_cost(sim, nodes[i - 1], nodes[i], kind)[1]) * float(InfFlow.CLS_K[cls])   # its price: the upkeep goes by it
		if not has_edge(I, nodes[i - 1], nodes[i], kind):
			E[ek] = price
			InfFlow.set_cls(I, kind, ek, cls)
			nw.append(ek)
		elif E.has(ek) and InfFlow.cls_of(I, kind, ek) < cls:
			up.append([ek, InfFlow.cls_of(I, kind, ek), float(E[ek])])
			E[ek] = maxf(price, float(E[ek]))
			InfFlow.set_cls(I, kind, ek, cls)
	sim.CO.cash = float(sim.CO.cash) - float(ck[2])
	I.spent_nets = float(I.get("spent_nets", 0.0)) + float(ck[2])
	var was := _linked(I)
	relink(sim)
	var now := _linked(I)
	if now > was:
		return {"tone": "good", "t": "Підключено: %d" % (now - was), "d": "%s з'єднала підприємства з мережею міста — вони запрацюють." % KINDS[kind][1], "cost": float(ck[2]), "new": nw, "up": up}
	return {"tone": "", "t": "", "d": "", "cost": float(ck[2]), "new": nw, "up": up}


## a run undone: its new sides taken up and the raised ones lowered back, the money for them all returned
static func act_undo(sim: Variant, kind: String, nw: Array, up: Array) -> void:
	var I := of(sim)
	if I.has("gov"):
		var eks := nw.duplicate()
		for u in up:
			eks.append(u[0])
		InfBuild.unorder(sim, kind, eks)
		return
	var E := edges(I, kind)
	var back := 0.0
	for ek in nw:
		back += float(E.get(ek, 0.0))
		E.erase(ek)
		InfFlow.set_cls(I, kind, ek, 0)
	for u in up:
		if E.has(u[0]):
			back += maxf(0.0, float(E[u[0]]) - float(u[2]))
			E[u[0]] = float(u[2])
			InfFlow.set_cls(I, kind, u[0], int(u[1]))
	sim.CO.cash = float(sim.CO.cash) + back
	I.spent_nets = maxf(0.0, float(I.get("spent_nets", 0.0)) - back)
	relink(sim)


## a line's sides raised to a class, the difference paid
static func act_raise(sim: Variant, kind: String, eks: Array, cls: int) -> Dictionary:
	var I := of(sim)
	var E := edges(I, kind)
	var cost := raise_cost(sim, kind, eks, cls)
	if cost <= 0:
		return {"tone": "warn", "t": "Нічого підвищувати", "d": "Лінія вже такого класу"}
	if I.has("gov"):
		if float(sim.CO.cash) < cost * (1.0 - InfBuild.MAT_SH):
			return {"tone": "warn", "t": "Бракує грошей", "d": "На роботи потрібно %s" % Ui.usd(cost * (1.0 - InfBuild.MAT_SH))}
		var o := InfBuild.order_eks(sim, InfGov.me(sim), eks, kind, cls)
		if o.is_empty():
			return {"tone": "warn", "t": "Нічого підвищувати", "d": "Лінію вже підвищують"}
		return {"tone": "good", "t": "Підвищення почато", "d": "%s → «%s»: близько %d днів (вікно «Будівництво»)." % [KINDS[kind][1], InfFlow.CLS_N[kind][cls], roundi(InfBuild.days_of(kind, float(o.km), cls, true) * InfEnt.days_k(sim))], "cost": float(o.work)}
	if float(sim.CO.cash) < cost:
		return {"tone": "warn", "t": "Бракує грошей", "d": "Потрібно %s" % Ui.usd(cost)}
	for ek in eks:
		if E.has(ek) and InfFlow.cls_of(I, kind, ek) < cls:
			var ab: Array = InfFlow.ends(ek)
			E[ek] = maxf(float(step_cost(sim, ab[0], ab[1], kind)[1]) * float(InfFlow.CLS_K[cls]), float(E[ek]))
			InfFlow.set_cls(I, kind, ek, cls)
	sim.CO.cash = float(sim.CO.cash) - cost
	I.spent_nets = float(I.get("spent_nets", 0.0)) + cost
	relink(sim)
	return {"tone": "good", "t": "Лінію підвищено", "d": "%s: тепер «%s», до %s %s на добу." % [KINDS[kind][1], InfFlow.CLS_N[kind][cls], InfData.num(float(InfFlow.CAP[kind][cls])), InfFlow.UNIT[kind]], "cost": cost}


static func raise_cost(sim: Variant, kind: String, eks: Array, cls: int) -> float:
	var I := of(sim)
	var E := edges(I, kind)
	var cost := 0.0
	for ek in eks:
		if E.has(ek) and InfFlow.cls_of(I, kind, ek) < cls:
			var ab: Array = InfFlow.ends(ek)
			cost += maxf(0.0, float(step_cost(sim, ab[0], ab[1], kind)[1]) * float(InfFlow.CLS_K[cls]) - float(E[ek]))
	return cost


## a step laid by mistake taken up again, its money given back
static func act_unstep(sim: Variant, a: Vector2i, b: Vector2i, refund: float, kind: String = "road") -> void:
	var I := of(sim)
	if edges(I, kind).erase(PolProd._ek(a, b)):
		InfFlow.set_cls(I, kind, PolProd._ek(a, b), 0)
		sim.CO.cash = float(sim.CO.cash) + refund
		I.spent_nets = maxf(0.0, float(I.get("spent_nets", 0.0)) - refund)
		relink(sim)


const SALVAGE := .25   # what a line taken down gives back of what it cost (the scrap, the pipes and the wires)


## the line of the kind (the player's or a state's) nearest the point q (in the lattice's node units), within r of
## it: [a, b] or []
static func own_near(sim: Variant, I: Dictionary, q: Vector2, kind: String, r: float = 1.2) -> Array:
	var E := edges(I, kind)
	var SE := sedges(I, kind)
	var c := rnode_round(q)
	var best: Array = []
	var bd := r
	var seen := {}
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			var a := c + Vector2i(dx, dy)
			for b in nbrs(sim, a):
				var k := PolProd._ek(a, b)
				if seen.has(k) or not (E.has(k) or SE.has(k)):
					continue
				seen[k] = true
				var d := Geometry2D.get_closest_point_to_segment(q, Vector2(a), Vector2(b)).distance_to(q)
				if d < bd:
					bd = d
					best = [a, b]
	return best


## the stretch of the line a side is on: on along it both ways through the nodes where it only goes on (not a
## town, an enterprise or a fork), in order
static func stretch(sim: Variant, I: Dictionary, a: Vector2i, b: Vector2i, kind: String) -> Array:
	var E := edges(I, kind)
	var SE := sedges(I, kind)
	var H := hubs(sim, I)
	var own_nb := func(n: Vector2i) -> Array:
		return nbrs(sim, n).filter(func(o): var k := PolProd._ek(n, o); return E.has(k) or SE.has(k))
	var out: Array = [a, b]
	for dir in 2:
		var prev: Vector2i = out[1] if dir == 0 else out[out.size() - 2]
		var cur: Vector2i = out[0] if dir == 0 else out[out.size() - 1]
		for _i in 4000:
			if H.has(cur):
				break
			var nb: Array = own_nb.call(cur)
			if nb.size() != 2:
				break
			var nx: Vector2i = nb[0] if nb[1] == prev else nb[1]
			if out.has(nx):
				break
			if dir == 0:
				out.push_front(nx)
			else:
				out.append(nx)
			prev = cur
			cur = nx
	return out


## what taking a run down gives back
static func salvage(I: Dictionary, nodes: Array, kind: String) -> float:
	var E := edges(I, kind)
	var v := 0.0
	for i in range(1, nodes.size()):
		v += float(E.get(PolProd._ek(nodes[i - 1], nodes[i]), 0.0))
	return v * SALVAGE


## a line taken down along a run of nodes (the player's: a share of its cost back; a state's old one: nothing),
## the networks it joined apart
static func act_demolish(sim: Variant, nodes: Array, kind: String) -> Dictionary:
	var I := of(sim)
	var E := edges(I, kind)
	var SE := sedges(I, kind)
	var back := salvage(I, nodes, kind)
	var n := 0
	var km := 0.0
	for i in range(1, nodes.size()):
		var k := PolProd._ek(nodes[i - 1], nodes[i])
		if E.erase(k) or SE.erase(k):
			InfFlow.set_cls(I, kind, k, 0)
			n += 1
			km += float(step_cost(sim, nodes[i - 1], nodes[i], kind)[0])
	if n == 0:
		return {"tone": "warn", "t": "Нічого розбирати", "d": "Тут немає лінії цієї мережі"}
	sim.CO.cash = float(sim.CO.cash) + back
	var was := _linked(I)
	relink(sim)
	var lost := was - _linked(I)
	var d := "%s: %d км розібрано, повернуто %s." % [KINDS[kind][1], roundi(km), Ui.usd(back)]
	if lost > 0:
		d += " Відключено підприємств: %d." % lost
	return {"tone": "", "t": "Лінію розібрано", "d": d, "back": back, "km": km}


static func _linked(I: Dictionary) -> int:
	return I.ents.filter(func(e): return int(e.get("g", -1)) >= 0 and not e.get("in", false)).size()


## the networks the lines make: for each kind what one connected line joins (the settlements and the enterprises
## out of town whose nodes it passes) is one group of InfSim (I.lk); then the groups and the states at once
static func relink(sim: Variant) -> void:
	var I := of(sim)
	var at := {}   # a node → the settlements and enterprises on it (InfSim's numbers)
	for ct in I.cities:
		var n := city_node(sim, ct)
		if not at.has(n):
			at[n] = []
		at[n].append(int(ct.id))
	for e in I.ents:
		if e.get("in", false):
			continue
		var n := ent_node(sim, e)
		if not at.has(n):
			at[n] = []
		at[n].append(InfSim.EN_ + int(e.id))
	I.lk = {}
	I.erase("toll")
	for kind in ORDER:
		var adj := {}
		var sadj := {}   # the states' lines alone
		for own in [true, false]:
			for k in (edges(I, kind) if own else sedges(I, kind)):
				var v: PackedStringArray = String(k).split(",")
				var a := Vector2i(int(v[0]), int(v[1]))
				var b := Vector2i(int(v[2]), int(v[3]))
				for A in ([adj] if own else [adj, sadj]):
					if not A.has(a):
						A[a] = []
					if not A.has(b):
						A[b] = []
					A[a].append(b)
					A[b].append(a)
		# the states' networks: each node's component of the states' lines alone
		var sid := {}
		for s in sadj:
			if sid.has(s):
				continue
			sid[s] = s
			var st := [s]
			while st.size():
				var u: Vector2i = st.pop_back()
				for w in sadj[u]:
					if not sid.has(w):
						sid[w] = s
						st.append(w)
		var seen := {}
		var L := []
		for s in adj:
			if seen.has(s):
				continue
			seen[s] = true
			var st := [s]
			var mem := []
			var W := {}    # a states' network in this one → its people (the core: the biggest; the rest reach it by the player's lines)
			var mid := {}  # a member → its states' network
			while st.size():
				var u: Vector2i = st.pop_back()
				for x in at.get(u, []):
					mem.append(x)
					var g: Variant = sid.get(u, u)
					mid[x] = g
					W[g] = float(W.get(g, 0.0)) + (float(I.cities[x].pop) if x < InfSim.EN_ else .0005)
				for w in adj[u]:
					if not seen.has(w):
						seen[w] = true
						st.append(w)
			for i in range(1, mem.size()):
				L.append([mem[0], mem[i]])
			if mem.size() == 1:
				L.append([mem[0], mem[0]])   # one alone on a line: still on the network
		I.lk[kind] = L
	I.rver = int(I.get("rver", 0)) + 1
	InfSim.refresh(I)
	I.ver = int(I.get("ver", 0)) + 1


## the networks an enterprise out of town needs: [kind, what for, joined]
static func needs(e: Dictionary) -> Array:
	var F: Dictionary = InfData.FAC[e.k]
	var want := {}
	for r in F.out:
		if InfSim.net_of(r) != "local":
			want[InfSim.net_of(r)] = "збут: " + InfData.rn(r).to_lower()
	for r in InfData.ins(e.k, int(e.v)):
		var nk := InfSim.net_of(r)
		if not want.has(nk) and nk != "local":
			want[nk] = "сировина: " + InfData.rn(r).to_lower()
	if float(F.get("pw", 0.0)) > 0 and not want.has("power"):
		want["power"] = "живлення"
	if (float(F.get("wt", 0.0)) > 0 and not F.out.has("power")) or float(F.get("wp", 0.0)) > 0:
		if not want.has("water"):
			want["water"] = "вода"
	if float(F.get("wk", 0.0)) > 0 and e.k != "oil_rig":
		want["pass"] = "працівники з міст"
	var out := []
	for k in ORDER:
		if want.has(k):
			out.append([k, want[k], int(e.get("gk", {}).get(k, -1)) >= 0])
	return out


# ====================================================================== the way
## the cheapest way of a kind from a to b along the lattice: on the land (the pipelines also by sea; the other
## networks' sides are no hindrance — the lines of several kinds may go along one side), the mountains dearer, along its own kind's lines almost free. A* in a box round
## the two ends; the straight way when there is none (check then says why)
static func route(sim: Variant, a: Vector2i, b: Vector2i, kind: String) -> Array:
	if a == b:
		return [a]
	var I := of(sim)
	var np := _nat_kind(sim, I, kind)
	if np != null:   # the native search: the same, a hundred times faster
		var r: Array = np.route(a, b, SEA_OK.has(kind), SEA, 40, HW)
		return r if r.size() else way(sim, a, b)
	var O := _occ(sim, I)
	var bit := 1 << ORDER.find(kind)
	var sea := SEA_OK.has(kind)
	var w_d: Dictionary = sim.world_d
	var M := 16
	var lo := Vector2i(maxi(0, mini(a.x, b.x) - M), maxi(0, mini(a.y, b.y) - M))
	var hi := Vector2i(mini(int(w_d.sqw) * PolProd.RF, maxi(a.x, b.x) + M), mini(int(w_d.sqh) * PolProd.RF, maxi(a.y, b.y) + M))
	var unit: float = PolProd.SQ / PolProd.RF * InfWorld.KM_U
	var L := Vector2(b - a)
	var ll := maxf(L.length(), .001)
	var lean := unit * .02 / ll   # of the ways as dear, the one nearest the straight line from a to b
	var g := {a: 0.0}
	var came := {}
	var d0 := (b - a).abs()
	var hp := [[(maxi(d0.x, d0.y) + (R2 - 1.0) * mini(d0.x, d0.y)) * unit, a]]   # a binary heap of [f, node]
	var shut := {}
	var n := 0
	while hp.size() and n < 60000:
		var top: Array = _pop(hp)
		var u: Vector2i = top[1]
		if shut.has(u):
			continue
		if u == b:
			var out := [b]
			while came.has(out[0]):
				out.push_front(came[out[0]])
			return out
		shut[u] = true
		n += 1
		var gu: float = g[u]
		for o in (AXDG if (u.x + u.y) % 2 == 0 else AX):
			var w: Vector2i = u + o
			if w.x < lo.x or w.y < lo.y or w.x > hi.x or w.y > hi.y or shut.has(w):
				continue
			var ik := _ik(u, w)
			var gr: Array = _gr(sim, u, w, ik)
			var c: float
			if int(O.get(ik, 0)) & bit:
				c = float(gr[0]) * .05
			else:
				var dear: float = gr[1]
				if dear < 0:
					if not sea:
						continue
					dear = SEA
				c = float(gr[0]) * dear
			c += lean * absf(L.cross(Vector2(w - a)))
			var ng: float = gu + c
			if ng < float(g.get(w, INF)):
				g[w] = ng
				came[w] = u
				var dd := (b - w).abs()
				_push(hp, [ng + (maxi(dd.x, dd.y) + (R2 - 1.0) * mini(dd.x, dd.y)) * unit * HW, w])
	return way(sim, a, b)


const R2 := 1.4142135623730951
static var HW := 1.05   # the heuristic's weight: a little over 1 — the way found twice as fast, hardly ever dearer
const AXDG := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]


## a side as a number (the ways' search goes faster with these than with PolProd._ek's text)
static func _ik(a: Vector2i, b: Vector2i) -> int:
	var ia := (a.x << 14) | a.y
	var ib := (b.x << 14) | b.y
	return (mini(ia, ib) << 28) | maxi(ia, ib)


static var _oc := {}       # a side (_ik) → the networks on it, own or a state's: a mask of ORDER's places (route: along its own kind's lines almost free)
static var _oc_key := ""


static func _occ(sim: Variant, I: Dictionary) -> Dictionary:
	var cnt := 0
	for kind in ORDER:
		cnt += edges(I, kind).size() + sedges(I, kind).size()
	var key := "%d|%d|%d" % [int(sim.seed_value), int(I.get("rver", 0)), cnt]
	if key == _oc_key:
		return _oc
	_oc_key = key
	_oc = {}
	for i in ORDER.size():
		for E in [edges(I, ORDER[i]), sedges(I, ORDER[i])]:
			for k in E:
				var v: PackedStringArray = String(k).split(",")
				var ik := _ik(Vector2i(int(v[0]), int(v[1])), Vector2i(int(v[2]), int(v[3])))
				_oc[ik] = int(_oc.get(ik, 0)) | (1 << i)
	return _oc


static func _push(h: Array, x: Array) -> void:
	h.append(x)
	var i := h.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if float(h[p][0]) <= float(h[i][0]):
			break
		var t: Array = h[p]
		h[p] = h[i]
		h[i] = t
		i = p


static func _pop(h: Array) -> Array:
	var top: Array = h[0]
	var last: Array = h.pop_back()
	if h.size():
		h[0] = last
		var i := 0
		while true:
			var l := i * 2 + 1
			var r := l + 1
			var m := i
			if l < h.size() and float(h[l][0]) < float(h[m][0]):
				m = l
			if r < h.size() and float(h[r][0]) < float(h[m][0]):
				m = r
			if m == i:
				break
			var t: Array = h[m]
			h[m] = h[i]
			h[i] = t
			i = m
	return top
