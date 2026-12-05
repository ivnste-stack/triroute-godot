class_name InfRoads
extends RefCounted
## «Інфраструктура»: the player's roads. They go on the roads' lattice of the map (PolProd's: the triangles'
## sides, and their halves to a square's centre), over any land of any state, paid from the corporation's cash
## by the kilometre (the mountains dearer). A settlement or an enterprise out of town stands on a node of the
## lattice; what one road joins is one network: its settlements share one market, and the enterprises on it
## work for it. An enterprise on a road that reaches no settlement still works for nobody.

const KM := 150000.0      # $ a kilometre of road on the plain: a two-lane gravel road
const MOUNT := 2.5        # how much dearer it is in the mountains (at their highest)


static func of(sim: Variant) -> Dictionary:
	return InfWorld.of(sim)


static func edges(I: Dictionary) -> Dictionary:
	if not I.has("roads"):
		I.roads = {}
	return I.roads


static func node_xz(sim: Variant, n: Vector2i) -> Vector2:
	return PolProd.rnode_xz(sim, n)


static func node_at(sim: Variant, x: float, z: float) -> Vector2i:
	return PolProd.rnode_at(sim, x, z)


static func city_node(sim: Variant, ct: Dictionary) -> Vector2i:
	return node_at(sim, float(ct.x), float(ct.z))


static func ent_node(sim: Variant, e: Dictionary) -> Vector2i:
	return node_at(sim, float(e.x), float(e.z))


static func has_edge(I: Dictionary, a: Vector2i, b: Vector2i) -> bool:
	return edges(I).has(PolProd._ek(a, b))


static func on_road(I: Dictionary, sim: Variant, n: Vector2i) -> bool:
	for o in PolProd.nbrs(sim, n):
		if has_edge(I, n, o):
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


## a side's kilometres and its price; -1 off the land
static func step_cost(sim: Variant, a: Vector2i, b: Vector2i) -> Array:
	var ts := _tris(sim, a, b)
	if ts.is_empty():
		return [0.0, -1.0]
	var km: float = Vector2(b - a).length() / PolProd.RF * PolProd.SQ * InfWorld.KM_U
	var mt := 0.0
	for t in ts:
		mt = maxf(mt, _mount(sim, t))
	return [km, km * KM * (1.0 + (MOUNT - 1.0) * mt)]


## what a run along the lattice would cost and whether it can be laid: [new steps, km, $, why not]
static func check(sim: Variant, nodes: Array) -> Array:
	var I := of(sim)
	if nodes.size() < 2:
		return [0, 0.0, 0.0, "Наведіть на точку, куди вести дорогу"]
	var n := 0
	var km := 0.0
	var cost := 0.0
	for i in range(1, nodes.size()):
		if not PolProd.is_step(sim, nodes[i - 1], nodes[i]):
			return [0, 0.0, 0.0, "Дорога йде лише по сторонах трикутників сітки"]
		var sc := step_cost(sim, nodes[i - 1], nodes[i])
		if float(sc[1]) < 0:
			return [0, 0.0, 0.0, "Дорога не йде морем: лише по суші"]
		if not has_edge(I, nodes[i - 1], nodes[i]):
			n += 1
			km += float(sc[0])
			cost += float(sc[1])
	if n == 0:
		return [0, 0.0, 0.0, "Тут дорога вже є"]
	if float(sim.CO.cash) < cost:
		return [n, km, cost, "Бракує грошей: потрібно %s" % Ui.usd(cost)]
	return [n, km, cost, ""]


static func act_run(sim: Variant, nodes: Array) -> Dictionary:
	var ck := check(sim, nodes)
	if ck[3] != "":
		return {"tone": "warn", "t": "Дорогу не прокладено", "d": ck[3]}
	var I := of(sim)
	var E := edges(I)
	for i in range(1, nodes.size()):
		E[PolProd._ek(nodes[i - 1], nodes[i])] = true
	sim.CO.cash = float(sim.CO.cash) - float(ck[2])
	I.spent_roads = float(I.get("spent_roads", 0.0)) + float(ck[2])
	var was := _linked(I)
	relink(sim)
	var now := _linked(I)
	var r := {"tone": "", "t": "", "d": "", "cost": float(ck[2])}
	if now > was:
		r = {"tone": "good", "t": "Підключено: %d" % (now - was), "d": "Дорога з'єднала підприємства з містом — вони запрацюють.", "cost": float(ck[2])}
	return r


## a step laid by mistake taken up again, its money given back
static func act_unstep(sim: Variant, a: Vector2i, b: Vector2i, refund: float) -> void:
	var I := of(sim)
	if edges(I).erase(PolProd._ek(a, b)):
		sim.CO.cash = float(sim.CO.cash) + refund
		I.spent_roads = maxf(0.0, float(I.get("spent_roads", 0.0)) - refund)
		relink(sim)


static func _linked(I: Dictionary) -> int:
	return I.ents.filter(func(e): return int(e.get("g", -1)) >= 0 and not e.get("in", false)).size()


## the networks the roads make: the settlements one road joins share a market (I.links), an enterprise out of
## town on a road that reaches a settlement works for it (e.link); then the groups and the states at once
static func relink(sim: Variant) -> void:
	var I := of(sim)
	var E := edges(I)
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
	var comp := {}   # a node → its network's number
	var nc := 0
	for s in adj:
		if comp.has(s):
			continue
		var st := [s]
		comp[s] = nc
		while st.size():
			var u: Vector2i = st.pop_back()
			for w in adj[u]:
				if not comp.has(w):
					comp[w] = nc
					st.append(w)
		nc += 1
	var first := {}   # a network → its first settlement
	I.links = []
	for ct in I.cities:
		var n := city_node(sim, ct)
		if not comp.has(n):
			continue
		var k: int = comp[n]
		if first.has(k):
			I.links.append([int(first[k]), int(ct.id)])
		else:
			first[k] = int(ct.id)
	for e in I.ents:
		if e.get("in", false):
			continue
		var n := ent_node(sim, e)
		e.link = int(first[comp[n]]) if comp.has(n) and first.has(comp[n]) else -1
	I.rver = int(I.get("rver", 0)) + 1
	InfSim.refresh(I)
	I.ver = int(I.get("ver", 0)) + 1
