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


## the states' own old networks of a kind (built with the world; the player neither pays for them nor takes them up)
static func sedges(I: Dictionary, kind: String = "road") -> Dictionary:
	if not I.has("snets"):
		I.snets = {}
	if not I.snets.has(kind):
		I.snets[kind] = {}
	return I.snets[kind]


## a line of the kind on a side: the player's or a state's
static func has_edge(I: Dictionary, a: Vector2i, b: Vector2i, kind: String = "road") -> bool:
	var k := PolProd._ek(a, b)
	return edges(I, kind).has(k) or sedges(I, kind).has(k)


## the network on a side (a side of the lattice carries one network only: no bundles of lines), "" when free
static func occ(I: Dictionary, a: Vector2i, b: Vector2i) -> String:
	var k := PolProd._ek(a, b)
	for kind in ORDER:
		if edges(I, kind).has(k) or sedges(I, kind).has(k):
			return kind
	return ""


static var _hub := {}
static var _hub_k := ""


## the nodes of the settlements and of the enterprises out of town: the lines meet there, so the sides that
## touch one may carry several networks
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


## another network on a side where it may not share: [] when the kind may go there, else [the other kind]
static func blocked(sim: Variant, I: Dictionary, a: Vector2i, b: Vector2i, kind: String) -> String:
	var o := ""
	var k := PolProd._ek(a, b)
	for x in ORDER:
		if x != kind and (edges(I, x).has(k) or sedges(I, x).has(k)):
			o = x
			break
	if o == "":
		return ""
	var H := hubs(sim, I)
	return "" if H.has(a) or H.has(b) else o


static func own_edge(I: Dictionary, a: Vector2i, b: Vector2i, kind: String = "road") -> bool:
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
static var _sc := {}        # the sides' km and how dear the ground is (the ground does not change)
static var _sc_w := -1


static func step_cost(sim: Variant, a: Vector2i, b: Vector2i, kind: String = "road") -> Array:
	if _sc_w != int(sim.seed_value) or _sc.size() > 400000:
		_sc = {}
		_sc_w = int(sim.seed_value)
	var k := PolProd._ek(a, b)
	var g: Variant = _sc.get(k)
	if g == null:
		g = _ground(sim, a, b)
		_sc[k] = g
	if float(g[1]) < 0:   # the sea: only the pipelines, on the bottom, dearer
		return [g[0], float(g[0]) * float(KINDS[kind][2]) * SEA] if SEA_OK.has(kind) else [0.0, -1.0]
	return [g[0], float(g[0]) * float(KINDS[kind][2]) * float(g[1])]


## a side's km and the dearness of its ground (1 the plain … MOUNT the mountains; -1 the sea)
static func _ground(sim: Variant, a: Vector2i, b: Vector2i) -> Array:
	var ts := _tris(sim, a, b)
	var km: float = Vector2(b - a).length() / PolProd.RF * PolProd.SQ * InfWorld.KM_U
	if ts.is_empty():
		return [km, -1.0]
	var mt := 0.0
	for t in ts:
		mt = maxf(mt, _mount(sim, t))
	return [km, 1.0 + (MOUNT - 1.0) * mt]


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
		var o := blocked(sim, I, nodes[i - 1], nodes[i], kind)
		if o != "":
			return [0, 0.0, 0.0, "Тут уже проходить мережа «%s»: одна сторона сітки — одна мережа (сходяться вони лише біля міст і підприємств)" % KINDS[o][1]]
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
		if not has_edge(I, nodes[i - 1], nodes[i], kind):
			E[PolProd._ek(nodes[i - 1], nodes[i])] = float(step_cost(sim, nodes[i - 1], nodes[i], kind)[1])   # its price: the upkeep goes by it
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


const SALVAGE := .25   # what a line taken down gives back of what it cost (the scrap, the pipes and the wires)


## the line of the kind (the player's or a state's) nearest the point q (in the lattice's node units), within r of
## it: [a, b] or []
static func own_near(sim: Variant, I: Dictionary, q: Vector2, kind: String, r: float = 1.2) -> Array:
	var E := edges(I, kind)
	var SE := sedges(I, kind)
	var c := PolProd.rnode_round(q)
	var best: Array = []
	var bd := r
	var seen := {}
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			var a := c + Vector2i(dx, dy)
			for b in PolProd.nbrs(sim, a):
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
		return PolProd.nbrs(sim, n).filter(func(o): var k := PolProd._ek(n, o); return E.has(k) or SE.has(k))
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
	I.toll = {}   # a network → those it brings to the states' network by the player's lines alone: they pay the tariff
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
		var pay := []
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
			if W.size() > 1:
				var core: Variant = null
				for g in W:
					if core == null or float(W[g]) > float(W[core]):
						core = g
				for x in mem:
					if mid[x] != core:
						pay.append(x)
			for i in range(1, mem.size()):
				L.append([mem[0], mem[i]])
			if mem.size() == 1:
				L.append([mem[0], mem[0]])   # one alone on a line: still on the network
		I.lk[kind] = L
		I.toll[kind] = pay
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
## the cheapest way of a kind from a to b along the lattice: around the sides other networks take, on the land
## (the pipelines also by sea), the mountains dearer, along its own kind's lines almost free. A* in a box round
## the two ends; the straight way when there is none (check then says why)
static func route(sim: Variant, a: Vector2i, b: Vector2i, kind: String) -> Array:
	if a == b:
		return [a]
	var I := of(sim)
	var M := 12
	var lo := Vector2i(mini(a.x, b.x) - M, mini(a.y, b.y) - M)
	var hi := Vector2i(maxi(a.x, b.x) + M, maxi(a.y, b.y) + M)
	var unit: float = PolProd.SQ / PolProd.RF * InfWorld.KM_U
	var g := {a: 0.0}
	var came := {}
	var hp := [[Vector2(b - a).length() * unit, a]]   # a binary heap of [f, node]
	var shut := {}
	var n := 0
	while hp.size() and n < 20000:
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
		for w in PolProd.nbrs(sim, u):
			if w.x < lo.x or w.y < lo.y or w.x > hi.x or w.y > hi.y or shut.has(w):
				continue
			var c: float
			if has_edge(I, u, w, kind):
				c = float(step_cost(sim, u, w, kind)[0]) * .05
			elif blocked(sim, I, u, w, kind) != "":
				continue
			else:
				var sc := step_cost(sim, u, w, kind)
				if float(sc[1]) < 0:
					continue
				c = float(sc[1]) / float(KINDS[kind][2])
			var ng: float = float(g[u]) + c
			if ng < float(g.get(w, INF)):
				g[w] = ng
				came[w] = u
				_push(hp, [ng + Vector2(b - w).length() * unit, w])
	return PolProd.way_to(sim, a, b)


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


## a state's way of a kind between two nodes: straight, or bent through a point off to a side (1, 2, 3 squares
## either way) where the straight one would take sides other networks have; [] when none is free
static func _sway(sim: Variant, I: Dictionary, a: Vector2i, b: Vector2i, kind: String) -> Array:
	var d := Vector2(b - a)
	var nv := d.orthogonal().normalized()
	for k in [0, 1, -1, 2, -2, 3, -3]:
		var ns: Array
		if k == 0:
			ns = PolProd.way_to(sim, a, b)
		else:
			var m := PolProd.rnode_round(Vector2(a) + d / 2.0 + nv * 2.0 * k)
			var p1: Array = PolProd.way_to(sim, a, m)
			var p2: Array = PolProd.way_to(sim, m, b)
			if p1[p1.size() - 1] != m:
				continue
			ns = p1 + p2.slice(1)
		if ns.size() < 2 or ns[ns.size() - 1] != b:
			continue
		var ok := true
		for i in range(1, ns.size()):
			if blocked(sim, I, ns[i - 1], ns[i], kind) != "" or float(step_cost(sim, ns[i - 1], ns[i], kind)[1]) < 0:
				ok = false
				break
		if ok:
			return ns
	return []


# ====================================================================== the states' own networks
## the share of a state's settlements joined to their neighbours by its old lines, by how developed it is
## (dev 0 … 1): [at dev 0, more at dev 1]
const S_LINK := {"road": [.8, .2], "power": [.45, .5], "net": [.3, .6], "gas": [.1, .45], "pass": [.15, .4]}
const S_ENT := [.25, .5]   # the enterprises out of town its old lines reach
const S_MAX := 14          # the longest a state's line between two of its settlements, in the lattice's steps


## the networks every state has from the start: its towns joined to their nearest neighbours by roads (nearly
## always), by power lines, cables, gas mains and buses (the more developed, the more); some of its enterprises
## out of town linked to their town with what they need. What is not there the player builds.
static func state_build(sim: Variant) -> void:
	var I := of(sim)
	var R := Mulberry.new((int(sim.seed_value) * 7919 + 0x5a) & 0xFFFFFFFF)
	I.snets = {}
	for kind in ORDER:
		I.snets[kind] = {}
	var dev := func(c: int) -> float: return clampf(float(sim.states[c].dev), 0.0, 1.0)
	var done := {}
	for ct in I.cities:
		var near := []
		for o in I.cities:
			if int(o.cid) == int(ct.cid) and int(o.id) != int(ct.id):
				near.append([Vector2(float(o.x) - float(ct.x), float(o.z) - float(ct.z)).length(), o])
		near.sort_custom(func(p, q): return p[0] < q[0])
		for i in mini(2, near.size()):
			var o: Dictionary = near[i][1]
			var pk := "%d-%d" % [mini(int(ct.id), int(o.id)), maxi(int(ct.id), int(o.id))]
			if done.has(pk) or (i == 1 and R.next() < .5):
				continue
			done[pk] = true
			var a := city_node(sim, ct)
			var b := city_node(sim, o)
			if PolProd.way_to(sim, a, b).size() > S_MAX + 1:
				continue
			var d: float = dev.call(int(ct.cid))
			for kind in S_LINK:   # each network its own way: no bundles of lines
				if R.next() < float(S_LINK[kind][0]) + float(S_LINK[kind][1]) * d:
					_slay(sim, I, _sway(sim, I, a, b, kind), kind)
	for e in I.ents:
		if e.get("in", false):
			continue
		if R.next() >= S_ENT[0] + S_ENT[1] * dev.call(int(e.cid)) * (.5 if e.k == "oil_rig" else 1.0):
			continue
		var a := city_node(sim, I.cities[int(e.city)])
		var b := ent_node(sim, e)
		var r0: String = InfData.FAC[e.k].out.keys()[0]
		var ks := []
		for nd in needs(e):
			if nd[0] == InfSim.net_of(r0) or R.next() < .7:   # its main good's network always, the rest mostly
				ks.append(nd[0])
		if e.k == "oil_rig":
			ks = ["oil"]
		for kind in ks:
			_slay(sim, I, _sway(sim, I, a, b, kind), kind)
	relink(sim)


## a state's line along the nodes, where the ground lets this kind go
static func _slay(sim: Variant, I: Dictionary, ns: Array, kind: String) -> void:
	if ns.size() < 2:
		return
	for i in range(1, ns.size()):
		if float(step_cost(sim, ns[i - 1], ns[i], kind)[1]) < 0:
			return
	var E := sedges(I, kind)
	for i in range(1, ns.size()):
		E[PolProd._ek(ns[i - 1], ns[i])] = true
