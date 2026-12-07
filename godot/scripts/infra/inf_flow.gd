class_name InfFlow
extends RefCounted
## «Інфраструктура»: what goes along the player's lines, from whom to whom. Every day each network's makers (the
## enterprises that made what it carries, the towns' waste) are matched to its users (what the markets of
## InfSim gave them today): the nearest along the lines first. Each such flow goes the shortest way along the
## lines; it loads every side it passes. A side carries no more than its class lets (CAP): over that the flows
## through it reach their users only in part — tomorrow they get that share (thr), until the player lays a
## second line or a higher class. The users pay the corporation for what reached them by the unit and the
## kilometre (RATE); the sides keep their share of it, so a line knows what it earns and what it costs.

## a side's capacity by its class, in the network's units a day
const CAP := {"road": [4000.0, 12000.0, 36000.0], "power": [500.0, 1500.0, 4500.0], "water": [200.0, 600.0, 2000.0],
	"gas": [4000.0, 12000.0, 40000.0], "oil": [6000.0, 20000.0, 60000.0], "net": [300.0, 1200.0, 5000.0], "pass": [3000.0, 10000.0, 30000.0]}
## what a class costs, times the first's
const CLS_K := [1.0, 2.2, 4.0]
## the classes' names
const CLS_N := {"road": ["Дорога", "Шосе", "Автомагістраль"], "power": ["ЛЕП 110 кВ", "ЛЕП 330 кВ", "ЛЕП 750 кВ"],
	"water": ["Водогін Ø400", "Водогін Ø1000", "Водогін Ø2000"], "gas": ["Газопровід Ø500", "Газопровід Ø1000", "Газопровід Ø1400"],
	"oil": ["Нафтопровід Ø500", "Нафтопровід Ø800", "Нафтопровід Ø1200"], "net": ["Оптоволокно 100G", "Оптоволокно 400G", "Магістраль 1,6T"],
	"pass": ["Автобуси", "Приміські потяги", "Швидкісна залізниця"]}
## the units of what a network carries
const UNIT := {"road": "т", "power": "МВт", "water": "тис. м³", "gas": "тис. м³", "oil": "т", "net": "Гбіт/с", "pass": "люд."}
## the fare: a share of the price of a unit, a km (the roads: within R_MIN … R_MAX $ a tonne-km); people: PASS_RATE a km
const RATE := {"road": .0006, "power": .0045, "water": .015, "gas": .003, "oil": .0012, "net": .0024}
const R_MIN := .09
const R_MAX := 1.8
const PASS_RATE := .2
const V_CAP := .35   # a flow's whole fare: at most this share of the price of what it carries
const SM := .3   # the smoothing of a line's day
const PRIO_DEAL := .3   # «Країна»: a supply deal's flow is matched as if its way were this share as long


## the member a settlement or an enterprise is on the lattice as (a factory inside a town: its town)
static func mid(o: Dictionary) -> int:
	if o.has("k"):
		return int(o.city) if o.get("in", false) else InfSim.EN_ + int(o.id)
	return int(o.id)


## the share of what a user's network brings it that gets through the lines today
static func thr(I: Dictionary, kind: String, m: int) -> float:
	return float(I.get("thr", {}).get(kind, {}).get(m, 1.0))


static func cls_of(I: Dictionary, kind: String, ek: String) -> int:
	return int(I.get("ecl", {}).get(kind, {}).get(ek, 0))


static func set_cls(I: Dictionary, kind: String, ek: String, c: int) -> void:
	if not I.has("ecl"):
		I.ecl = {}
	if not I.ecl.has(kind):
		I.ecl[kind] = {}
	if c <= 0:
		I.ecl[kind].erase(ek)
	else:
		I.ecl[kind][ek] = c


## a side's capacity: its class's; a state's old line (the old saves) as the highest; «Країна»: a bot's line by
## its class, a side struck in a war (or by a saboteur) carries next to nothing until mended
static func cap_of(I: Dictionary, kind: String, ek: String) -> float:
	var c: float
	if InfRoads.edges(I, kind).has(ek) or I.get("sown", {}).get(kind, {}).has(ek):
		c = float(CAP[kind][cls_of(I, kind, ek)])
	else:
		c = float(CAP[kind][2])
	if I.has("gov") and I.gov.dmg.get(kind, {}).has(ek):
		c *= .02
	return c


## $ a unit a km
static func rate(I: Dictionary, kind: String, r: String) -> float:
	if kind == "pass":
		return PASS_RATE
	var x: float = float(I.price.get(r, 0.0)) * float(RATE.get(kind, 0.0))
	return clampf(x, R_MIN, R_MAX) if kind == "road" else x


# ====================================================================== the lines as a graph
static var _key := ""
static var _g := {}       # kind → node → [[node, ek, km], …]
static var _ekn := {}     # ek → [a, b]
static var _tree := {}    # kind → node → [km from it, node → [the node before, ek]]
static var _path := {}    # kind → Vector4i(from, to) → [ek, …]
static var _mn := {}      # a member → its node
static var _cid := {}     # a member → its state (the land changes hands with the networks' version: a war's)
static var _pix := {}     # kind → Vector4i(from, to) → the way's sides' numbers (_eix)
static var _pda := {}     # kind → Vector4i(from, to) → its sides' ends' km from its start: [a, b, a, b, …]
static var _pow := {}     # kind → Vector4i(from, to) → its sides' owners → their km on it («Країна»: the transit)
static var _ix := {}      # kind → [ek → number, number → ek, number → km]
static var _segs := {}    # kind → the lines cut at the towns, the enterprises and the forks


static func _fresh(sim: Variant, I: Dictionary) -> void:
	if not I.has("tok"):
		I.tok = randi()
	var key := "%d|%d|%d|%d|%d" % [int(I.tok), int(sim.seed_value), int(I.get("rver", 0)), I.ents.size(), int(I.get("gov", {}).get("tfv", 0))]
	if key == _key:
		return
	_key = key
	_g = {}
	_ekn = {}
	_tree = {}
	_path = {}
	_pix = {}
	_pda = {}
	_ix = {}
	_segs = {}
	_mn = {}
	_cid = {}
	for ct in I.cities:
		_mn[int(ct.id)] = InfRoads.city_node(sim, ct)
		_cid[int(ct.id)] = int(ct.cid)
	for e in I.ents:
		if not e.get("in", false):
			_mn[InfSim.EN_ + int(e.id)] = InfRoads.ent_node(sim, e)
			_cid[InfSim.EN_ + int(e.id)] = int(e.cid)


static func node_of(sim: Variant, I: Dictionary, m: int) -> Vector2i:
	_fresh(sim, I)
	return _mn.get(m, Vector2i(-1, -1))


static var _ekm := {}   # ek → its km


## a side's km
static func ekm(sim: Variant, kind: String, ek: String) -> float:
	var v: Variant = _ekm.get(ek)
	if v == null:
		var ab: Array = ends(ek)
		v = float(InfRoads.step_cost(sim, ab[0], ab[1], kind)[0])
		_ekm[ek] = v
	return v


static func ends(ek: String) -> Array:
	if not _ekn.has(ek):
		var v: PackedStringArray = ek.split(",")
		_ekn[ek] = [Vector2i(int(v[0]), int(v[1])), Vector2i(int(v[2]), int(v[3]))]
	return _ekn[ek]


static func graph(sim: Variant, I: Dictionary, kind: String) -> Dictionary:
	_fresh(sim, I)
	if _g.has(kind):
		return _g[kind]
	var adj := {}
	var gov: bool = I.has("gov")
	for D in [InfRoads.edges(I, kind), InfRoads.sedges(I, kind)]:
		for ek in D:
			var ab: Array = ends(String(ek))
			var km := float(InfRoads.step_cost(sim, ab[0], ab[1], kind)[0])
			var o: int = InfGov.edge_owner(I, kind, String(ek)) if gov else -1
			for i in 2:
				if not adj.has(ab[i]):
					adj[ab[i]] = []
				adj[ab[i]].append([ab[1 - i], String(ek), km, o])
	_g[kind] = adj
	return adj


## the shortest ways along a kind's lines from a node: [km to each node, node → [the node before, the side]]
static func tree(sim: Variant, I: Dictionary, kind: String, s: Vector2i) -> Array:
	var adj := graph(sim, I, kind)
	if not _tree.has(kind):
		_tree[kind] = {}
	var TK: Dictionary = _tree[kind]
	if TK.has(s):
		return TK[s]
	# «Країна»: the ways go round the lines of a state that takes a transit fee (InfTrade) as if they were longer by
	# it — the km stay the km
	var fk: Dictionary = InfTrade.route_k(sim, kind, InfGov.node_state(sim, s)) if I.has("gov") else {}
	var d := {s: 0.0}
	var cst := {s: 0.0}
	var par := {}
	var hp := [[0.0, s]]
	while hp.size():
		var top: Array = InfRoads._pop(hp)
		var u: Vector2i = top[1]
		if float(top[0]) > float(cst[u]):
			continue
		for x in adj.get(u, []):
			var nc: float = float(cst[u]) + float(x[2]) * float(fk.get(x[3], 1.0))
			if nc < float(cst.get(x[0], INF)):
				cst[x[0]] = nc
				d[x[0]] = float(d[u]) + float(x[2])
				par[x[0]] = [u, x[1]]
				InfRoads._push(hp, [nc, x[0]])
	TK[s] = [d, par]
	return TK[s]


## the sides of a kind's lines numbered: [ek → its number, number → ek, number → km]
static func _eix(sim: Variant, I: Dictionary, kind: String) -> Array:
	_fresh(sim, I)
	if _ix.has(kind):
		return _ix[kind]
	var ix := {}
	var xe := []
	var km := PackedFloat64Array()
	for D in [InfRoads.edges(I, kind), InfRoads.sedges(I, kind)]:
		for ek in D:
			if ix.has(ek):
				continue
			ix[ek] = xe.size()
			xe.append(String(ek))
			km.append(ekm(sim, kind, String(ek)))
	_ix[kind] = [ix, xe, km]
	return _ix[kind]


## the way from s to t as the sides' numbers (_eix)
static func path_ix(sim: Variant, I: Dictionary, kind: String, s: Vector2i, t: Vector2i) -> PackedInt32Array:
	var pk := Vector4i(s.x, s.y, t.x, t.y)
	if not _pix.has(kind):
		_pix[kind] = {}
	var PK: Dictionary = _pix[kind]
	if PK.has(pk):
		return PK[pk]
	var ix: Dictionary = _eix(sim, I, kind)[0]
	var out := PackedInt32Array()
	var da := PackedFloat64Array()   # each side's ends' km from s along the way
	var d: Dictionary = tree(sim, I, kind, s)[0]
	var ok := {}   # the owners → their km on the way
	var kx: PackedFloat64Array = _eix(sim, I, kind)[2]
	var gov: bool = I.has("gov")
	for ek in path(sim, I, kind, s, t):
		out.append(int(ix[ek]))
		var ab: Array = ends(String(ek))
		da.append(float(d.get(ab[0], 0.0)))
		da.append(float(d.get(ab[1], 0.0)))
		if gov:
			var o := InfGov.edge_owner(I, kind, String(ek))
			ok[o] = float(ok.get(o, 0.0)) + kx[int(ix[ek])]
	PK[pk] = out
	if not _pow.has(kind):
		_pow[kind] = {}
	_pow[kind][pk] = ok
	if not _pda.has(kind):
		_pda[kind] = {}
	_pda[kind][pk] = da
	return out


## the sides of the way from s to t (from t back to s)
static func path(sim: Variant, I: Dictionary, kind: String, s: Vector2i, t: Vector2i) -> Array:
	var pk := Vector4i(s.x, s.y, t.x, t.y)
	if not _path.has(kind):
		_path[kind] = {}
	var PK: Dictionary = _path[kind]
	if PK.has(pk):
		return PK[pk]
	var par: Dictionary = tree(sim, I, kind, s)[1]
	var out := []
	var n: Vector2i = t
	for _i in 100000:
		if n == s or not par.has(n):
			break
		out.append(par[n][1])
		n = par[n][0]
	PK[pk] = out
	return out


# ====================================================================== the day
static func _add(D: Dictionary, kind: String, k: int, r: String, m: int, a: float) -> void:
	if k < 0 or a <= 0 or not CAP.has(kind):
		return
	if not D.has(kind):
		D[kind] = {}
	if not D[kind].has(k):
		D[kind][k] = {}
	if not D[kind][k].has(r):
		D[kind][k][r] = {}
	D[kind][k][r][m] = float(D[kind][k][r].get(m, 0.0)) + a


## the day's flows: who sent what to whom, along which lines; the lines' loads, the shares that got through for
## tomorrow, the fares to the corporation (and each side's share of them), the lines' upkeep from it
static func day(sim: Variant, I: Dictionary) -> void:
	_fresh(sim, I)
	if I.has("gov"):
		InfTrade.scan(sim)   # the border points of the lines laid since
	if I.has("gov") and int(I.day) % 2 == 1 and I.has("fl_last") and String(I.fl_last.key) == _key:
		_replay(sim, I)
		return
	var S := {}   # kind → group → resource → member → what it made today
	var U := {}   # … → what its market gave it today (before the lines' limits)
	for e in I.ents:
		var y: float = float(e.get("yd", 0.0))
		if int(e.g) < 0 or y <= 0:
			continue
		var F: Dictionary = InfData.FAC[e.k]
		for r in F.out:
			_add(S, InfSim.net_of(r), InfSim.kof(e, r), r, mid(e), float(F.out[r]) * y)
	for ct in I.cities:
		for r in InfData.OUT_CITY:
			_add(S, InfSim.net_of(r), InfSim.kof(ct, r), r, int(ct.id), float(InfData.OUT_CITY[r]) * float(ct.pop))
	for m in I.get("rx", {}):
		for r in I.rx[m]:
			var a: Array = I.rx[m][r]
			_add(U, InfSim.net_of(r), int(a[0]), r, int(m), float(a[1]))
	for m in I.get("uw", {}):   # the utilities: a user's want times the share its group made of all the wants
		for r in I.uw[m]:
			var a: Array = I.uw[m][r]
			var p: Array = I.pool.get(int(a[0]), {}).get(r, [0.0, 0.0, 0.0])
			var q: float = clampf(float(p[0]) / float(p[1]), 0.0, 1.0) if float(p[1]) > 0 else 0.0
			_add(U, InfSim.net_of(r), int(a[0]), r, int(m), float(a[1]) * q)
	# the people to work: from the towns of a passenger route (by their people) to the enterprises out of town on it
	var pop_k := {}
	var cts_k := {}   # a passenger group → its towns
	for ct in I.cities:
		var k := InfSim.kp(I, ct)
		pop_k[k] = float(pop_k.get(k, 0.0)) + float(ct.pop)
		if not cts_k.has(k):
			cts_k[k] = []
		cts_k[k].append(ct)
	for e in I.ents:
		var k := InfSim.kp(I, e)
		if e.get("in", false) or e.k == "oil_rig" or not I.get("ckeys", {}).has(k) or int(e.g) < 0:
			continue
		var w: float = InfSim.jobs(e) * InfSim.wk_raw(I, e)
		if w <= 0:
			continue
		_add(U, "pass", k, "people", mid(e), w)
		for ct in cts_k[k]:
			_add(S, "pass", k, "people", int(ct.id), w * float(ct.pop) / maxf(1e-6, float(pop_k[k])))
	# matched: in each group, each resource, the nearest along the lines first («Країна»: a flow a war or a
	# sanction stops is not matched — its user goes without it, unless another maker's flow may go)
	var gov: bool = I.has("gov")
	var busy: bool = gov and bool(I.gov.get("busy", false))
	var hot: Dictionary = I.gov.get("hot", {}) if gov else {}
	var dk: Dictionary = I.gov.get("dk", {}) if gov else {}       # the supply deals: their flows first
	var dks: Dictionary = I.gov.get("dks", {}) if gov else {}     # … their sellers: "state|resource"
	var shut: Dictionary = I.gov.get("shut", {}) if gov else {}   # the border points nothing goes through
	var TR := {}   # kind → [[from node, to node, user, resource, what its market gave it, km, maker, grey state], …]
	var BL := {}   # kind → a user → what was meant for it that no flow could bring
	for kind in U:
		var L := []
		for k in U[kind]:
			for r in U[kind][k]:
				var us: Dictionary = U[kind][k][r]
				var ms: Dictionary = S.get(kind, {}).get(k, {}).get(r, {})
				if ms.is_empty():
					continue
				var tu := 0.0
				var tm := 0.0
				for m in us:
					tu += float(us[m])
				for m in ms:
					tm += float(ms[m])
				if tu <= 0 or tm <= 0:
					continue
				var sc: float = tu / tm   # the market's stores even the makers' day out
				var src := []
				var nodes := {}
				for m in ms:
					src.append([m, float(ms[m]) * sc, node_of(sim, I, int(m))])
					nodes[src[src.size() - 1][2]] = true
				var dst := []
				for m in us:
					dst.append([m, float(us[m]), node_of(sim, I, int(m))])
					nodes[dst[dst.size() - 1][2]] = true
				if nodes.size() < 2:
					continue   # all in one place (a town and its own factories): nothing goes along a line
				var pairs := []
				var deal := not dk.is_empty()
				for i in src.size():
					var dd: Dictionary = tree(sim, I, kind, src[i][2])[0]
					var ca: int = _cid.get(int(src[i][0]), -1) if deal else -1
					var sd: bool = deal and dks.has("%d|%s" % [ca, r])
					for j in dst.size():
						var km: float = 0.0 if src[i][2] == dst[j][2] else float(dd.get(dst[j][2], -1.0))
						if km >= 0:
							var key := km
							if sd and dk.has("%d>%d|%s" % [ca, int(_cid.get(int(dst[j][0]), -1)), r]):
								key = km * PRIO_DEAL
							pairs.append([km, i, j, key])
				if pairs.size() > 1:
					pairs.sort_custom(func(a, b): return a[3] < b[3])
				var stopped := {}
				var sh: Dictionary = shut.get(kind, {})
				for p in pairs:
					var x: float = minf(float(src[p[1]][1]), float(dst[p[2]][1]))
					if x <= 1e-9:
						continue
					var gy := -1
					if gov and (busy or not sh.is_empty()):
						var ca: int = _cid.get(int(src[p[1]][0]), -1)
						var cb: int = _cid.get(int(dst[p[2]][0]), -1)
						if busy and (hot.has(ca) or hot.has(cb)):
							gy = InfDip.pass_ok(sim, I, kind, r, ca, cb, path(sim, I, kind, src[p[1]][2], dst[p[2]][2]) if float(p[0]) > 0 else [])
						if gy != -2 and not sh.is_empty() and float(p[0]) > 0 and ca != cb:   # a shut border point on the way
							for ek in path(sim, I, kind, src[p[1]][2], dst[p[2]][2]):
								if sh.has(ek):
									gy = -2
									break
						if gy == -2:
							stopped[p[2]] = true
							continue
					src[p[1]][1] = float(src[p[1]][1]) - x
					dst[p[2]][1] = float(dst[p[2]][1]) - x
					if float(p[0]) > 0:
						L.append([src[p[1]][2], dst[p[2]][2], int(dst[p[2]][0]), r, x, float(p[0]), int(src[p[1]][0]), gy])
				for j in stopped:
					if float(dst[j][1]) > 1e-9:
						if not BL.has(kind):
							BL[kind] = {}
						BL[kind][int(dst[j][0])] = float(BL[kind].get(int(dst[j][0]), 0.0)) + float(dst[j][1])
		TR[kind] = L
	# the loads, the shares through, the fares
	var thr_n := {}
	var fx_n := {}
	var rev := {}
	var pay := {}   # a user → what it paid today
	var keep := {}  # kind → the day's flows for the lines' cards: [from node, to node, user, resource, got]
	var own := {}   # «Країна»: a state → the fares on its lines today
	var tdd := {}   # «Країна»: "a>b" → the value that crossed from state a to state b today
	var tdr := {}   # «Країна»: "a>b|resource" → the units that crossed today (InfTrade: the deals, the spot)
	var trn := {}   # «Країна»: a state → the transit fees its lines took today
	var trc := {}   # … a state → the transit fees it paid (the buyer's)
	var tdt := {}   # … "owner|a>b|resource" → [units, fees]: the player's transit, for «Торгівля»
	var tfc := {}   # … the fees looked up today
	var me := int(I.gov.me) if gov else -1
	for kind in BL:
		if not TR.has(kind):
			TR[kind] = []
	for kind in TR:
		# the flows by their way (from node, to node): each way's sides (their numbers, _eix) walked once a day,
		# the sides' numbers in packed arrays (the speed with the states' networks)
		var EI := _eix(sim, I, kind)
		var xe: Array = EI[1]
		var kmx: PackedFloat64Array = EI[2]
		var ne: int = xe.size()
		var WY := {}   # Vector4i → [its sides, sent along it, got through, the fares' rate × got through, its sides' ends' km, the worst load]
		var wof := []  # a flow → its way
		for t in TR[kind]:
			var a_: Vector2i = t[0]
			var b_: Vector2i = t[1]
			var wk := Vector4i(a_.x, a_.y, b_.x, b_.y)
			var wy: Variant = WY.get(wk)
			if wy == null:
				wy = [path_ix(sim, I, kind, a_, b_), 0.0, 0.0, 0.0, _pda[kind][wk], 1.0, _pow.get(kind, {}).get(wk, {})]
				WY[wk] = wy
			wy[1] += float(t[4])
			wof.append(wy)
		var ld := PackedFloat64Array()
		ld.resize(ne)
		var used := PackedInt32Array()   # the sides something went along today
		for wk in WY:
			var wy: Array = WY[wk]
			var x_: float = wy[1]
			for i in (wy[0] as PackedInt32Array):
				if ld[i] == 0.0:
					used.append(i)
				ld[i] += x_
		var got := {}   # a user → [what was meant for it, what gets through]
		for m in BL.get(kind, {}):
			got[m] = [float(BL[kind][m]), 0.0]
		var rv := 0.0
		var kp_ := []
		var cp := PackedFloat64Array()   # a side's capacity today (looked up once a day; 0: not yet)
		cp.resize(ne)
		for i in used:
			cp[i] = cap_of(I, kind, String(xe[i]))
		for wk in WY:
			var wy: Array = WY[wk]
			var worst := 1.0
			for i in (wy[0] as PackedInt32Array):
				var q_: float = ld[i] / cp[i]
				if q_ > worst:
					worst = q_
			wy[5] = worst
		var ti := -1
		var dut := {}   # "a>b" → the duty between them today
		for t in TR[kind]:
			ti += 1
			var wy: Array = wof[ti]
			var g: Array = got.get(t[2], [0.0, 0.0])
			g[0] += float(t[4])
			g[1] += float(t[4]) / float(wy[5])
			got[t[2]] = g
			var real: float = float(t[4]) * thr(I, kind, int(t[2]))   # what reached it today
			var rt := rate(I, kind, String(t[3]))
			if kind != "pass" and float(t[5]) > 0:   # a long way: the fare no more than V_CAP of what the unit is worth
				rt = minf(rt, V_CAP * float(I.price.get(String(t[3]), 0.0)) / float(t[5]))
			var fare: float = real * rt * float(t[5])
			if not gov:
				rv += fare
			pay[int(t[2])] = float(pay.get(int(t[2]), 0.0)) + fare
			kp_.append([t[0], t[1], int(t[2]), t[3], real])
			if gov and kind != "pass":   # the trade: what crossed a border, the importer's duty; the grey trade's cut
				var ca: int = _cid.get(int(t[6]), -1)
				var cb: int = _cid.get(int(t[2]), -1)
				if ca != cb and ca >= 0 and cb >= 0:
					var val: float = real * float(I.price.get(String(t[3]), 0.0))
					var rk := "%d>%d|%s" % [ca, cb, t[3]]
					tdr[rk] = float(tdr.get(rk, 0.0)) + real
					var tk := "%d>%d" % [ca, cb]
					tdd[tk] = float(tdd.get(tk, 0.0)) + val
					var X: Dictionary = I.gov.st.get(cb, {})
					if not X.is_empty():
						if not dut.has(tk):
							dut[tk] = InfDip.duty(sim, ca, cb)
						X.tar_m = float(X.tar_m) + val * float(dut[tk])
					var wo: Dictionary = wy[6]
					if wo.size() > 1 or (wo.size() == 1 and not wo.has(ca) and not wo.has(cb)):   # a third state's lines on the way: its transit fee, the buyer's
						for o in wo:
							if o < 0 or o == ca or o == cb:
								continue
							var fk_ := "%d|%s|%d|%d" % [o, kind, ca, cb]
							if not tfc.has(fk_):
								tfc[fk_] = InfTrade.tf(sim, o, kind, ca, cb)
							var fee: float = minf(real * rt * float(wo[o]) * float(tfc[fk_]), val * InfTrade.TF_CAP)
							if fee > 0:
								trn[o] = float(trn.get(o, 0.0)) + fee
								trc[cb] = float(trc.get(cb, 0.0)) + fee
								if o == me or ca == me or cb == me:
									var xk := "%d|%d>%d|%s" % [o, ca, cb, t[3]]
									var xa: Array = tdt.get(xk, [0.0, 0.0])
									xa[0] += real
									xa[1] += fee
									tdt[xk] = xa
				if int(t[7]) >= 0:
					own[int(t[7])] = float(own.get(int(t[7]), 0.0)) + fare * InfDip.GREY
					if int(t[7]) == me:
						rv += fare * InfDip.GREY
			wy[2] += real
			wy[3] += real * rt
		# the sides: what went along them, the fares and to whom; the biggest way's direction
		var f0 := PackedFloat64Array()
		f0.resize(ne)
		var f1 := PackedFloat64Array()
		f1.resize(ne)
		var f4 := PackedFloat64Array()
		f4.resize(ne)
		var fa := PackedFloat64Array()
		fa.resize(ne)
		var fb := PackedFloat64Array()
		fb.resize(ne)
		var ow := PackedInt32Array()   # a side's owner («Країна»)
		var osh := PackedFloat64Array()   # … the fares on its lines today, by the state
		if gov:
			ow.resize(ne)
			for i in used:
				ow[i] = InfGov.edge_owner(I, kind, String(xe[i]))
			osh.resize(sim.states.size())
		for wk in WY:
			var wy: Array = WY[wk]
			var real: float = wy[2]
			var rr: float = wy[3]
			var da: PackedFloat64Array = wy[4]
			var j := 0
			for i in (wy[0] as PackedInt32Array):
				f0[i] += real
				var sh: float = rr * kmx[i]
				f1[i] += sh
				if gov:   # each side's fare to its owner
					var o: int = ow[i]
					if o >= 0:
						osh[o] += sh
				if real > f4[i]:
					fa[i] = da[j]
					fb[i] = da[j + 1]
					f4[i] = real
				j += 2
		if gov:
			for o in osh.size():
				if osh[o] > 0:
					own[o] = float(own.get(o, 0.0)) + osh[o]
					if o == me:
						rv += osh[o]
		var load := {}
		var F := {}     # ek → [carried today, its fares today, the biggest flow: km at a, at b, how much]
		for i in used:
			load[xe[i]] = ld[i]
			F[xe[i]] = [f0[i], f1[i], fa[i] if f4[i] > 0 else -1.0, fb[i] if f4[i] > 0 else -1.0, f4[i]]
		keep[kind] = kp_
		rev[kind] = rv
		thr_n[kind] = {}
		for m in got:
			thr_n[kind][m] = clampf(float(got[m][1]) / maxf(1e-9, float(got[m][0])), 0.0, 1.0)
		# the sides' day, smoothed: [the load (want / capacity), carried, fares, km at a, km at b]
		var was: Dictionary = I.get("fx", {}).get(kind, {})
		var nw := {}
		var eks: Array = InfRoads.edges(I, kind).keys()
		if gov:   # the bots' lines: those that carry or carried lately
			for ek in load:
				if not InfRoads.edges(I, kind).has(ek):
					eks.append(ek)
			for ek in was:
				if not load.has(ek) and not InfRoads.edges(I, kind).has(ek) and float(was[ek][0]) > .005:
					eks.append(ek)
		for ek in eks:
			var o: Array = was.get(ek, [0.0, 0.0, 0.0, -1.0, -1.0])
			var f: Array = F.get(ek, [0.0, 0.0, -1.0, -1.0, 0.0])
			var c_: float = cp[int(EI[0][ek])] if load.has(ek) else cap_of(I, kind, ek)
			var lq: float = float(load.get(ek, 0.0)) / c_
			nw[ek] = [lerpf(float(o[0]), lq, SM), lerpf(float(o[1]), float(f[0]), SM), lerpf(float(o[2]), float(f[1]), SM), f[2], f[3]]
		fx_n[kind] = nw
	I.thr = thr_n
	I.fx = fx_n
	I.ftr = keep
	# the corporation's day: the fares in, the lines' upkeep out
	if not I.has("fin"):
		I.fin = {"rev": {}, "rev_d": 0.0, "upk_d": 0.0, "tot_rev": 0.0, "tot_upk": 0.0, "ctr": 0.0, "hist": []}
	for e in I.ents:
		e.toll = float(pay.get(InfSim.EN_ + int(e.id), 0.0)) if not e.get("in", false) else 0.0
	for ct in I.cities:
		ct.toll = float(pay.get(int(ct.id), 0.0))
	var r_all := 0.0
	for kind in InfRoads.ORDER:
		var v: float = float(rev.get(kind, 0.0))
		r_all += v
		I.fin.rev[kind] = float(I.fin.rev.get(kind, 0.0)) * .9 + v * .1
	var upk := 0.0
	for kind in InfRoads.ORDER:
		for k in InfRoads.edges(I, kind):
			var c: Variant = InfRoads.edges(I, kind)[k]
			upk += float(c) if typeof(c) == TYPE_FLOAT else 1e6
	upk *= InfSim.UPKEEP / 365.0
	sim.CO.cash = float(sim.CO.cash) + r_all - upk
	if gov:   # the bots' fares, the trade between the states
		for c in own:
			if c != me and I.gov.st.has(c):
				I.gov.st[c].fare_m = float(I.gov.st[c].fare_m) + float(own[c])
		InfDip.trade_day(sim, I, tdd)
		InfTrade.day(sim, tdr)
		InfTrade.transit_day(sim, trn, trc, tdt)
		I.fl_last = {"key": _key, "r": r_all, "own": own, "tdd": tdd, "tdr": tdr, "trn": trn, "trc": trc, "tdt": tdt}
	I.fin.rev_d = float(I.fin.rev_d) * .9 + r_all * .1
	I.fin.upk_d = upk
	I.fin.tot_rev = float(I.fin.tot_rev) + r_all
	I.fin.tot_upk = float(I.fin.tot_upk) + upk


## «Країна»: a day between two of the flows (every other day, for the speed with the bots' networks): the
## last day's money again — the fares, the bots' and the trade; the loads and the shares through stay
static func _replay(sim: Variant, I: Dictionary) -> void:
	var L: Dictionary = I.fl_last
	var upk := 0.0
	for kind in InfRoads.ORDER:
		for k in InfRoads.edges(I, kind):
			var c: Variant = InfRoads.edges(I, kind)[k]
			upk += float(c) if typeof(c) == TYPE_FLOAT else 1e6
	upk *= InfSim.UPKEEP / 365.0
	sim.CO.cash = float(sim.CO.cash) + float(L.r) - upk
	var me := int(I.gov.me)
	for c in L.own:
		if c != me and I.gov.st.has(c):
			I.gov.st[c].fare_m = float(I.gov.st[c].fare_m) + float(L.own[c])
	InfDip.trade_day(sim, I, L.tdd)
	InfTrade.day(sim, L.get("tdr", {}))
	InfTrade.transit_day(sim, L.get("trn", {}), L.get("trc", {}), L.get("tdt", {}))
	I.fin.rev_d = float(I.fin.rev_d) * .9 + float(L.r) * .1
	I.fin.upk_d = upk
	I.fin.tot_rev = float(I.fin.tot_rev) + float(L.r)
	I.fin.tot_upk = float(I.fin.tot_upk) + upk


## a side's smoothed day: [load (want / capacity), carried, fares, km of the flow at a, at b]
static func fx(I: Dictionary, kind: String, ek: String) -> Array:
	return I.get("fx", {}).get(kind, {}).get(ek, [0.0, 0.0, 0.0, -1.0, -1.0])


# ====================================================================== the lines
## the player's lines of a kind cut at the towns, the enterprises and the forks: [{"e": [ek, …], "n": [node, …]}]
static func segs(sim: Variant, I: Dictionary, kind: String) -> Array:
	_fresh(sim, I)
	if _segs.has(kind):
		return _segs[kind]
	var E := InfRoads.edges(I, kind)
	var adj := {}
	for ek in E:
		var ab: Array = ends(String(ek))
		for i in 2:
			if not adj.has(ab[i]):
				adj[ab[i]] = []
			adj[ab[i]].append([ab[1 - i], String(ek)])
	var H := InfRoads.hubs(sim, I)
	var stop := func(n: Vector2i) -> bool: return H.has(n) or adj[n].size() != 2
	var seen := {}
	var out := []
	for ek in E:
		if seen.has(ek):
			continue
		seen[ek] = true
		var ab: Array = ends(String(ek))
		var ns: Array = [ab[0], ab[1]]
		var es: Array = [String(ek)]
		for dir in 2:
			var cur: Vector2i = ns[0] if dir == 0 else ns[ns.size() - 1]
			var came: String = es[0] if dir == 0 else es[es.size() - 1]
			for _i in 100000:
				if stop.call(cur):
					break
				var nx: Array = adj[cur][0] if adj[cur][0][1] != came else adj[cur][1]
				if seen.has(nx[1]):
					break
				seen[nx[1]] = true
				if dir == 0:
					ns.push_front(nx[0])
					es.push_front(nx[1])
				else:
					ns.append(nx[0])
					es.append(nx[1])
				cur = nx[0]
				came = nx[1]
		out.append({"e": es, "n": ns})
	_segs[kind] = out
	return out


## the line (of segs) a side is on; -1 none
static func seg_of(sim: Variant, I: Dictionary, kind: String, ek: String) -> int:
	var L := segs(sim, I, kind)
	for i in L.size():
		if (L[i].e as Array).has(ek):
			return i
	return -1


## what stands at a node: a town's or an enterprise's name, or "" (a fork, a turn); of several enterprises there
## the one that makes or takes what the kind of line carries
static func node_name(sim: Variant, I: Dictionary, n: Vector2i, kind: String = "") -> String:
	for ct in I.cities:
		if InfRoads.city_node(sim, ct) == n:
			return String(ct.name)
	var first := ""
	for e in I.ents:
		if not e.get("in", false) and InfRoads.ent_node(sim, e) == n:
			if first == "":
				first = String(InfData.FAC[e.k].n)
			if kind == "":
				break
			for q in InfRoads.needs(e):
				if q[0] == kind:
					return String(InfData.FAC[e.k].n)
	return first


## a line's numbers: {km, cost, cls (its lowest), cap, load (the worst side's), carried, rev, upk, name}
static func seg_info(sim: Variant, I: Dictionary, kind: String, sg: Dictionary) -> Dictionary:
	var E := InfRoads.edges(I, kind)
	var km := 0.0
	var cost := 0.0
	var cl := 9
	var ld := 0.0
	var car := 0.0
	var rv := 0.0
	var es: Array = sg.e
	for ek in es:
		var ab: Array = ends(String(ek))
		km += float(InfRoads.step_cost(sim, ab[0], ab[1], kind)[0])
		cost += float(E.get(ek, 0.0))
		cl = mini(cl, cls_of(I, kind, String(ek)))
		var f := fx(I, kind, String(ek))
		ld = maxf(ld, float(f[0]))
		car = maxf(car, float(f[1]))
		rv += float(f[2])
	var ns: Array = sg.n
	var a := node_name(sim, I, ns[0], kind)
	var b := node_name(sim, I, ns[ns.size() - 1], kind)
	var nm := "%s — %s" % [a if a != "" else "розвилка", b if b != "" else "розвилка"]
	cl = mini(cl, 2)
	return {"km": km, "cost": cost, "cls": cl, "cap": float(CAP[kind][cl]), "load": ld, "carried": car, "rev": rv,
		"upk": cost * InfSim.UPKEEP / 365.0, "name": nm}


## what went along a line yesterday: [[resource, from member's name, to member's name, how much], …], the most first
static func seg_flows(sim: Variant, I: Dictionary, kind: String, sg: Dictionary) -> Array:
	var ek: String = sg.e[0]
	var agg := {}
	for t in I.get("ftr", {}).get(kind, []):
		if not (path(sim, I, kind, t[0], t[1]) as Array).has(ek):
			continue
		var key := "%s|%s|%s" % [t[3], t[0], t[1]]
		var a: Array = agg.get(key, [t[3], _maker(sim, I, t[0], String(t[3])), node_name(sim, I, t[1], kind), 0.0])
		a[3] += float(t[4])
		agg[key] = a
	var out: Array = agg.values()
	out.sort_custom(func(x, y): return float(x[3]) > float(y[3]))
	return out


## who at a node makes a resource (its name), else what stands there
static func _maker(sim: Variant, I: Dictionary, n: Vector2i, r: String) -> String:
	for e in I.ents:
		if not e.get("in", false) and InfRoads.ent_node(sim, e) == n and InfData.FAC[e.k].out.has(r):
			return String(InfData.FAC[e.k].n)
	return node_name(sim, I, n)
