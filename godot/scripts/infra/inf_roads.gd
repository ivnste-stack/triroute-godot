class_name InfRoads
extends RefCounted
## «Інфраструктура»: the player's networks — the roads, the power lines, the water mains, the gas and the oil
## pipelines, the fibre. Each goes on the lattice of the map (PolProd's roads' lattice: the triangles' sides, and
## their halves to a square's centre), over any land of any state, paid from the corporation's cash by the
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
## the legend's lines → the kind (MapVis "own_<kind>")
const LEG := {"road": "Ваші дороги", "power": "Ваші ЛЕП", "water": "Ваші водогони", "gas": "Ваші газопроводи",
	"oil": "Ваші нафтопроводи", "net": "Ваше оптоволокно", "pass": "Ваші пасажирські маршрути"}


static func of(sim: Variant) -> Dictionary:
	return InfWorld.of(sim)


## the edges of a kind: {PolProd._ek(a, b): true}
static func edges(I: Dictionary, kind: String = "road") -> Dictionary:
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


static func city_node(sim: Variant, ct: Dictionary) -> Vector2i:
	return node_at(sim, float(ct.x), float(ct.z))


static func ent_node(sim: Variant, e: Dictionary) -> Vector2i:
	return node_at(sim, float(e.x), float(e.z))


static func has_edge(I: Dictionary, a: Vector2i, b: Vector2i, kind: String = "road") -> bool:
	return edges(I, kind).has(PolProd._ek(a, b))


static func on_net(I: Dictionary, sim: Variant, n: Vector2i, kind: String = "road") -> bool:
	for o in PolProd.nbrs(sim, n):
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
static func step_cost(sim: Variant, a: Vector2i, b: Vector2i, kind: String = "road") -> Array:
	var ts := _tris(sim, a, b)
	var km: float = Vector2(b - a).length() / PolProd.RF * PolProd.SQ * InfWorld.KM_U
	if ts.is_empty():   # the sea: only the pipelines, on the bottom, dearer
		return [km, km * float(KINDS[kind][2]) * SEA] if SEA_OK.has(kind) else [0.0, -1.0]
	var mt := 0.0
	for t in ts:
		mt = maxf(mt, _mount(sim, t))
	return [km, km * float(KINDS[kind][2]) * (1.0 + (MOUNT - 1.0) * mt)]


## what a run along the lattice would cost and whether it can be laid: [new steps, km, $, why not]
static func check(sim: Variant, nodes: Array, kind: String = "road") -> Array:
	var I := of(sim)
	if nodes.size() < 2:
		return [0, 0.0, 0.0, "Наведіть на точку, куди вести лінію"]
	var n := 0
	var km := 0.0
	var cost := 0.0
	for i in range(1, nodes.size()):
		if not PolProd.is_step(sim, nodes[i - 1], nodes[i]):
			return [0, 0.0, 0.0, "Лінія йде лише по сторонах трикутників сітки"]
		var sc := step_cost(sim, nodes[i - 1], nodes[i], kind)
		if float(sc[1]) < 0:
			return [0, 0.0, 0.0, "Морем ідуть лише нафто- й газопроводи (по дну)"]
		if not has_edge(I, nodes[i - 1], nodes[i], kind):
			n += 1
			km += float(sc[0])
			cost += float(sc[1])
	if n == 0:
		return [0, 0.0, 0.0, "Тут вона вже є"]
	if float(sim.CO.cash) < cost:
		return [n, km, cost, "Бракує грошей: потрібно %s" % Ui.usd(cost)]
	return [n, km, cost, ""]


static func act_run(sim: Variant, nodes: Array, kind: String = "road") -> Dictionary:
	var ck := check(sim, nodes, kind)
	if ck[3] != "":
		return {"tone": "warn", "t": "Не прокладено", "d": ck[3]}
	var I := of(sim)
	var E := edges(I, kind)
	for i in range(1, nodes.size()):
		E[PolProd._ek(nodes[i - 1], nodes[i])] = true
	sim.CO.cash = float(sim.CO.cash) - float(ck[2])
	I.spent_nets = float(I.get("spent_nets", 0.0)) + float(ck[2])
	var was := _linked(I)
	relink(sim)
	var now := _linked(I)
	if now > was:
		return {"tone": "good", "t": "Підключено: %d" % (now - was), "d": "%s з'єднала підприємства з мережею міста — вони запрацюють." % KINDS[kind][1], "cost": float(ck[2])}
	return {"tone": "", "t": "", "d": "", "cost": float(ck[2])}


## a step laid by mistake taken up again, its money given back
static func act_unstep(sim: Variant, a: Vector2i, b: Vector2i, refund: float, kind: String = "road") -> void:
	var I := of(sim)
	if edges(I, kind).erase(PolProd._ek(a, b)):
		sim.CO.cash = float(sim.CO.cash) + refund
		I.spent_nets = maxf(0.0, float(I.get("spent_nets", 0.0)) - refund)
		relink(sim)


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
	for kind in ORDER:
		var adj := {}
		for k in edges(I, kind):
			var v: PackedStringArray = String(k).split(",")
			var a := Vector2i(int(v[0]), int(v[1]))
			var b := Vector2i(int(v[2]), int(v[3]))
			if not adj.has(a):
				adj[a] = []
			if not adj.has(b):
				adj[b] = []
			adj[a].append(b)
			adj[b].append(a)
		var seen := {}
		var L := []
		for s in adj:
			if seen.has(s):
				continue
			seen[s] = true
			var st := [s]
			var mem := []
			while st.size():
				var u: Vector2i = st.pop_back()
				mem.append_array(at.get(u, []))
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
