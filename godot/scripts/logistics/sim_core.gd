class_name SimCore
extends RefCounted
## The logistics game state and rules: a port of the company mode of the HTML version (legacy/src/08e-company.js
## and the modules that wrap it). Names follow the original (CO, PL, coGen…) so every function can be checked
## against its JS source. The order of RNG calls is kept, so a new game starts exactly like the HTML version.
##
## Part 1: places, company start, the order board (coGen with permits and firms).
## Part 2: planning a trip (coPlan1/coPlan), dispatch with border checkpoints, the trip state machine, delivery,
## returns to the hub, the day (coLocal, the board, the dispatcher, prices, permits) and the month.
## Part 3: chains of legs (lpRunLeg of 08q-planner.js): every leg is a trip of its own, the next one starts
## where the last one unloads; a leg without own vehicles goes to a partner carrier.
## Incidents (08f-incidents.js) are in sim_incidents.gd (SimIncidents extends this class) and plug in through
## _inc_frame() and _jobs_day(); the route planner's calculations are in sim.gd (Sim extends SimIncidents).
## Not ported yet: multi-drop flights and consolidated trips, the postal service.

const D = preload("res://scripts/logistics/game_data.gd")

var gen: Object                 # TRWorldGen: world, board, routes
var seed_value := 0
var states: Array = []          # G.C
var board: Dictionary = {}      # BOARD
var PL: Array = []              # places (towns)
var CO: Dictionary = {}         # the company
var R: Mulberry                 # the game RNG (R in the HTML version)
var day := 0.0                  # G.day
var date := {"d": 1, "m": 0, "y": 2026}
var diff := 1                   # G.diff
var CO_DU := .16
var routes := {}                # CO_ROUTES
var firms := {}                 # FIRMS
var nspec := {}                 # NSPEC
var cargo_i := {}               # CARGO_I
var perm_i := {}                # PERM_I
var me := -1                    # G.me: the state of the headquarters
var sky := {}                   # SKY: states with a closed sky
var blk := false                # BLK: routes are blocked (closed borders, weather)
var over := false               # G.over: bankrupt
var neighbors: Array = []       # G.C[i].geo.neighbors
var news: Array = []            # coNews: [tone, icon, text], newest last
var toasts: Array = []          # what the interface should pop up: {tone, t, d}


## A new game on the world made by gen.generate(seed) (states, board and textures already built there).
## roads that reach no town lead nowhere (a strip of road on an island with no town, villages at most): the
## board keeps only the road nets a town or a city stands on. Called once the board is made (MapView, setup); a second call finds
## nothing to do
static func prune_roads(B: Dictionary) -> void:
	if not B.has("roads") or B.get("pruned", false):
		return
	B.pruned = true
	var st: float = B.st
	var nx: int = B.nx
	var node := func(x: float, z: float) -> int:
		return int(round((x + B.wx / 2) / st)) + int(round((z + B.wz / 2) / st)) * nx
	# the road nets: nodes joined along every road (union-find)
	var up := {}
	var find := func(a: int) -> int:
		var r := a
		while up.get(r, r) != r:
			r = up[r]
		while up.get(a, a) != r:   # flattened on the way
			var n: int = up[a]
			up[a] = r
			a = n
		return r
	var nodes := []   # the nodes of each road
	for r in B.roads:
		var p: PackedFloat32Array = r.p
		var ns := PackedInt32Array()
		for i in range(0, p.size(), 2):
			ns.append(node.call(p[i], p[i + 1]))
		nodes.append(ns)
		for i in range(1, ns.size()):
			var a: int = find.call(ns[i - 1])
			var b: int = find.call(ns[i])
			if a != b:
				up[a] = b
	var lived := {}
	for t in B.towns:   # a village alone does not keep a road net (an island of villages: no roads)
		if t.type != "vil":
			lived[find.call(int(t.node))] = true
	var keep := []
	var gone := {}
	for k in B.roads.size():
		var ns: PackedInt32Array = nodes[k]
		if ns.is_empty() or lived.has(find.call(ns[0])):
			keep.append(B.roads[k])
		else:
			for v in ns:
				gone[v] = true
	if keep.size() == B.roads.size():
		return
	B.roads = keep
	var bits: PackedByteArray = B.bits
	for v in gone:   # no road left on those nodes either (picking, stations)
		if v >= 0 and v < bits.size() and not lived.has(find.call(v)):
			bits[v] = 0
	B.bits = bits


var world_d: Dictionary = {}   # the world of the generator (the own raster, heights): kept for the states' geography


func setup(gen_: Object, seed_: int, states_: Array, board_: Dictionary, world: Dictionary = {}) -> void:
	world_d = world
	gen = gen_
	prune_roads(board_)
	neighbors = []
	for c in world.get("countries", []):
		neighbors.append(c.neighbors)
	seed_value = seed_
	states = states_
	board = board_
	for c in D.CARGO:
		cargo_i[c.id] = c
	for p in D.PERM:
		perm_i[p.id] = p
	# the RNG continues after the states (makeCountry + colours), then initRelations and calibrateResources
	R = Mulberry.new(0)
	R._a = int(gen.states_rng_state())
	var n := states.size()
	for i in n * (n - 1):            # initRelations: rnd(-20,20) for every ordered pair
		R.next()
	for k in D.RES.size():           # calibrateResources: rnd(.98,1.06) per resource, rnd(1,3) per state
		R.next()
		for i in n:
			R.next()
	_places()
	_fuel_stations()


# ---------- RNG helpers (rnd, rint, pick, chance of 03-core.js) ----------
func rnd(a: float, b = null) -> float:
	return R.next() * a if b == null else a + R.next() * (float(b) - a)


func rint(a: int, b: int) -> int:
	return int(floor(rnd(a, b + 1)))


func pick(a: Array) -> Variant:
	return a[int(floor(R.next() * a.size()))]


func chance(p: float) -> bool:
	return R.next() < p


# ---------- places (coPlaces) ----------
func _places() -> void:
	var land: PackedInt32Array = gen.continents()
	var rnodes := {}
	for t in board.towns:
		if board.rbits[t.node] != 0:
			rnodes[t.node] = true
	PL = []
	var i := 0
	for t in board.towns:
		PL.append({"id": i, "cid": t.cid, "name": t.name, "type": t.type, "x": t.x, "z": t.z, "pop": t.pop,
			"air": t.air_ov if t.air_ov else (t.type == "cap" or t.type == "big"),
			"port": 1 if t.port else null, "rail": rnodes.has(t.node), "land": land[t.cid], "node": t.node,
			"wc_i": t.wc_i, "wc_j": t.wc_j})
		i += 1


# ---------- helpers (08e-company.js) ----------
## the fast progress (settings, for testing every stage of the game quickly): orders pay ×10
func fast_k() -> float:
	return 10.0 if CO.get("fast", false) else 1.0


func msk(id: String) -> float:
	return CO.mgr[id].skill / 10.0 if CO.has("mgr") and CO.mgr.has(id) else 0.0


func price_k(cid: int) -> float:
	return .45 + states[cid].dev * 1.35


func wage_k(cid: int) -> float:
	return .4 + states[cid].dev * 1.5


func bur(cid: int) -> float:
	return 10 + (1 - JS.clamp_js(states[cid].dev, 0, 1)) * 60 if cid >= 0 and cid < states.size() else 35.0


func co_risk(cid: int) -> float:
	var c: Dictionary = states[cid]
	var r: float = bur(cid) / 80 * .55 + (100 - c.stability) / 100 * .45
	for x in CO.get("conf", []):
		if x.a == cid or x.b == cid:
			r += .6
			break
	return JS.clamp_js(r, 0, 1.2)


func in_conf(cid: int) -> bool:
	for x in CO.conf:
		if x.a == cid or x.b == cid:
			return true
	return false


func hq_p() -> Dictionary:
	return PL[CO.hq]


func co_scope(p: Dictionary) -> bool:
	var H := hq_p()
	if CO.tier >= 5:
		return true
	if CO.tier >= 3:
		return p.land == H.land
	if CO.tier >= 1:
		return p.cid == H.cid
	return p.id == H.id


func hub_at(pid: int) -> Variant:
	for h in CO.get("hubs", []):
		if h.pid == pid:
			return h
	return null


## the name of a hub's level; in the alternative balance the fourth level is a terminal
func hub_lv(l: int) -> String:
	return "Термінал" if l >= 4 and CO.get("alt", false) else D.HUB_LV[l]


func co_grade() -> int:
	var x: float = CO.get("xp", 0)
	var g := 0
	for i in D.GRADES.size():
		if x >= D.GRADES[i].xp:
			g = i
	return g


func spd_k() -> float:
	return .15


func hand_k() -> float:
	return .4


## the orders on the board that count against co_board_max
func board_cnt() -> int:
	return CO.board.size()


func co_board_max() -> int:
	if CO.tier < 1:
		return 0
	var s := 0
	for h in CO.hubs:
		s += h.lvl - 1
	var mx: int = 8 + CO.tier * 2 + int(JS.round_js(msk("cco") * 4)) + s
	return maxi(3, int(JS.round_js(mx * market_k()))) if CO.tier < 3 else mx


## the home market while the company works inside its own states (licences 1–2): the towns of the states
## with its hubs against a dozen; a state of 3–4 towns gives about a third of the orders (no quick start by
## shuttling short hops), a large one more than the base
func market_k() -> float:
	var cids := {}
	for h in CO.hubs:
		cids[PL[h.pid].cid] = true
	var n := 0
	for p in PL:
		if cids.has(p.cid):
			n += 1
	return JS.clamp_js(n / 12.0, .35, 1.4)


# ---------- routes (coRoute, cached) ----------
var lp_ovr: Variant = null      # LP_OVR: a route the player drew, used for one key while planning


## LP_OVR / lpWith: plan with a given route for one leg
func lp_with(key: String, r: Variant, f: Callable) -> Variant:
	var s: Variant = lp_ovr
	lp_ovr = {"key": key, "r": r} if r != null else null
	var res: Variant = f.call()
	lp_ovr = s
	return res


# ---------- road rules: toll motorways and heavy-vehicle bans (not in the HTML version) ----------
const TOLL_FAST := .3     # on a toll motorway the trip takes this much less time
const HEAVY_CAP := 18.0   # tonnes: vehicles this heavy are banned from some stretches
const _EK := 1048576
## the parity tests against the HTML version switch the rules off
var road_rules := true
## the planner's choice for the routes it asks for: "" | "toll" | "ban" | "toll,ban" (stretches to go around)
var road_av := ""
var _rm := {}             # edge (node pair) → 1 toll motorway, 2 heavy-vehicle ban, 3 both
var _rm_edges := {}       # "toll" / "ban" → the edges of such stretches as node pairs: the detour avoids them
var _rm_done := false


static func _ekey(a: int, b: int) -> int:
	return mini(a, b) * _EK + maxi(a, b)


## which stretches are toll motorways and which are closed to heavy vehicles: drawn once from the board with
## a random stream of their own (the game's RNG stays untouched), so the same world has the same rules
## (Thread-safe: the map works them out in a worker while the player picks the country — MapView.prewarm)
func road_marks() -> void:
	if _rm_done:
		return
	_rm_mx.lock()
	if not _rm_done:
		_road_marks_make()
	_rm_mx.unlock()


var _rm_mx := Mutex.new()


func _road_marks_make() -> void:
	var rm := {}   # filled here, set on the sim once whole (another thread reads _rm_done first)
	var rng := Mulberry.new((seed_value * 7919 + 4242) & 0xFFFFFFFF)
	var mway := {}   # motorway edges: never banned (an ordinary road that shares one is the motorway there)
	for h in board.get("roads", []):
		if h.lv >= 3:
			var p0: PackedFloat32Array = h.p
			for i in range(2, p0.size() - 1, 2):
				mway[_ekey(node_at(p0[i - 2], p0[i - 1]), node_at(p0[i], p0[i + 1]))] = true
	for h in board.get("roads", []):
		var p: PackedFloat32Array = h.p
		var nodes := []
		for i in range(0, p.size() - 1, 2):
			var n := node_at(p[i], p[i + 1])
			if nodes.is_empty() or nodes.back() != n:
				nodes.append(n)
		if nodes.size() < 2:
			continue
		if h.lv >= 3:   # about a third of the motorways between cities are toll lines
			if rng.next() < .3:
				for i in range(1, nodes.size()):
					var k := _ekey(nodes[i - 1], nodes[i])
					rm[k] = rm.get(k, 0) | 1
		elif nodes.size() >= 4 and rng.next() < (.03 if h.lv >= 2 else .09):   # a stretch of an ordinary road: a weak bridge, a town centre…
			var ln := mini(nodes.size() - 1, 2 + int(rng.next() * 4))
			var s0 := int(rng.next() * (nodes.size() - ln))
			for i in range(s0 + 1, s0 + ln + 1):
				var k := _ekey(nodes[i - 1], nodes[i])
				if not mway.has(k):
					rm[k] = rm.get(k, 0) | 2
	var te := PackedInt32Array()
	var be := PackedInt32Array()
	for k in rm:
		if rm[k] & 1:
			te.append_array([k / _EK, k % _EK])
		if rm[k] & 2:
			be.append_array([k / _EK, k % _EK])
	_rm = rm
	_rm_edges = {"toll": te, "ban": be}
	_rm_done = true


## the marked stretches for the map: Array of [x1, z1, x2, z2, flags]
func road_mark_segs() -> Array:
	road_marks()
	var out := []
	for k in _rm:
		var a: int = k / _EK
		var b: int = k % _EK
		out.append([-board.wx / 2 + (a % board.nx) * board.st, -board.wz / 2 + (a / board.nx) * board.st,
			-board.wx / 2 + (b % board.nx) * board.st, -board.wz / 2 + (b / board.nx) * board.st, _rm[k]])
	return out


## how much of a road route runs on toll motorways and on banned stretches (in route length units), cached on it
func road_info(r: Variant) -> Dictionary:
	if r == null or not road_rules:
		return {"toll": 0.0, "ban": 0.0}
	if r.has("_ri"):
		return r._ri
	road_marks()
	var p: Variant = r.p
	var toll := 0.0
	var ban := 0.0
	var nx: int = board.nx
	var seg: float = board.st * CO_DU   # one step along the lattice (a diagonal step is longer)
	for i in range(2, p.size() - 1, 2):
		# the native path keeps only the turns: walk every node of a straight run
		var na := node_at(p[i - 2], p[i - 1])
		var nb := node_at(p[i], p[i + 1])
		var dx: int = nb % nx - na % nx
		var dz: int = nb / nx - na / nx
		var steps := maxi(absi(dx), absi(dz))
		if steps == 0:
			continue
		var sx := signi(dx)
		var sz := signi(dz)
		var d: float = seg * (1.4142 if sx != 0 and sz != 0 else 1.0)
		var n := na
		for q in steps:
			var m := n + sz * nx + sx
			var f: int = _rm.get(_ekey(n, m), 0)
			if f & 1:
				toll += d
			if f & 2:
				ban += d
			n = m
	var ri := {"toll": toll, "ban": ban}
	r["_ri"] = ri
	return ri


func co_route(mode: String, a: int, b: int) -> Variant:
	if lp_ovr != null and lp_ovr.key == mode + str(a) + ":" + str(b):
		return lp_ovr.r
	var A: Dictionary = PL[a]
	if a == b:
		return {"p": PackedFloat32Array([A.x, A.z, A.x, A.z]), "len": 0.0}
	var key := mode + str(a) + ":" + str(b)
	var av := road_av if mode == "road" and road_rules else ""
	if av != "":
		key += "|" + av
	if routes.has(key):
		return routes[key]
	var B: Dictionary = PL[b]
	Perf.begin("route")   # a route not known yet: the search in the native module (the F4 record shows it)
	var p := PackedFloat32Array()
	if mode == "road":
		if av != "":   # the planner's choice: around the toll motorways and/or the heavy-vehicle bans
			road_marks()
			var edges := PackedInt32Array()
			for t in av.split(","):
				edges.append_array(_rm_edges.get(t, PackedInt32Array()))
			p = gen.node_path_costly(A.node, B.node, edges, 8.0)   # a detour when there is a sensible one
		if p.size() < 4:
			p = gen.route("road", a, b)
	elif mode == "sea" and A.port != null and B.port != null:
		p = gen.route("sea", a, b)
	elif mode == "rail" and A.rail and B.rail:
		p = gen.route("rail", a, b)
	elif mode == "air" and A.air and B.air:
		p = gen.air_path(A.x, A.z, B.x, B.z)
	Perf.end("route")
	var res: Variant = null
	if p.size() >= 4:
		var L := 0.0
		for i in range(2, p.size(), 2):
			L += JS.hypot(p[i] - p[i - 2], p[i + 1] - p[i - 1])
		res = {"p": p, "len": L * CO_DU}
	routes[key] = res
	return res


func mode_ok(mode: String, p: Dictionary) -> bool:
	return p.port != null if mode == "sea" else (p.air if mode == "air" else (p.rail if mode == "rail" else true))


# ---------- company start (coInit, coSetHQ) ----------
## Suggested capitals for the first hub (startBoard), in the order the HTML version offers them.
func start_choices() -> Array:
	var comp: PackedInt32Array = board.comp
	var csz: PackedInt32Array = board.comp_size
	var tiny := func(p): return comp[p.node] < 0 or csz[comp[p.node]] < D.TINY_ISL
	var mates := func(p):
		var n := 0
		for q in PL:
			if q != p and q.cid == p.cid and comp[q.node] == comp[p.node]:
				n += 1
		return n
	var caps := PL.filter(func(p): return p.type == "cap" and not tiny.call(p))
	if caps.is_empty():   # a world of the map editor with only small islands: any capital, any town
		caps = PL.filter(func(p): return p.type == "cap")
		if caps.is_empty():
			caps = PL.duplicate()
	var ok := caps.filter(func(p): return mates.call(p) >= 2)
	if ok.size() >= 3:
		caps = ok
	caps.sort_custom(func(a, b): return states[a.cid].dev - states[b.cid].dev < 0)
	# Array.sort_custom is not stable; ties of dev never happen with random devs, but keep it explicit
	var out := []
	for f in [.08, .3, .5, .72, .94]:
		var p: Dictionary = caps[mini(caps.size() - 1, int(floor(f * caps.size())))]
		if not out.has(p):
			out.append(p)
	return out


func co_init(hq: int) -> void:
	var nm: String = pick(D.CO_NAMES_A) + pick(D.CO_NAMES_B)
	CO = {"name": nm, "col": "#ffb347", "hq": hq, "cash": [8000, 3500, 2000][diff], "rating": 3.0, "tier": 1, "veh": [], "jobs": [], "board": [], "hubs": [],
		"staff": {"driver": 1, "rail": 0, "sailor": 0, "pilot": 0}, "founder": 0, "wageLv": 1, "morale": 66.0, "mgr": {}, "cand": {}, "loans": [], "ins": false,
		"fuel": 1.0, "maint": 1, "pir": [], "conf": [], "comp": [], "hist": {"cash": [], "rev": [], "rat": [], "prof": []}, "m": co_zero(), "lm": null, "uid": 1,
		"auto": false, "ms": [], "deliv": 0.0, "cdel": 0, "xp": 0.0, "tons": 0.0, "mcd": 0, "tenders": [], "flags": {}, "neg": 0, "cls": [], "wx": [], "clV": 1,
		"pool": {"driver": 3, "rail": 0, "sailor": 0, "pilot": 0}, "strike": 0, "dayLocal": 0, "buyAt": null, "last": []}


func co_zero() -> Dictionary:
	return {"office": 0.0, "local": 0.0, "contract": 0.0, "tender": 0.0, "wage": 0.0, "mgmt": 0.0, "fuel": 0.0, "upkeep": 0.0, "rent": 0.0, "ins": 0.0,
		"interest": 0.0, "claims": 0.0, "other": 0.0, "mk": 0.0, "stolen": 0.0, "hubtax": 0.0}


func co_set_hq(pid: int) -> void:
	CO.hq = pid
	me = PL[pid].cid
	CO.hubs = [{"pid": pid, "lvl": 1, "share": .05, "mk": 0}]
	CO.veh = [{"id": CO.uid, "t": "ltruck", "loc": pid, "st": "idle", "cond": 100.0, "km": 0.0}]
	CO.uid += 1
	var R2 := Mulberry.new((seed_value ^ 0x7f4a) & 0xFFFFFFFF)
	CO.comp = []
	var cn: Array = D.COMP_N
	for i in cn.size():
		var rev := JS.exp(JS.log(1.5e6) + (float(i) / (cn.size() - 1) * .8 + R2.next() * .2) * JS.log(60))
		CO.comp.append({"n": cn[i], "rev": rev, "g": .004 + R2.next() * .01})
	var i := 0
	while i < 40 and CO.board.size() < mini(co_board_max(), 10):
		var k: Variant = co_gen()
		if k != null:
			CO.board.append(k)
		i += 1
	CO.ms = []
	news = []
	for t in 6:
		co_mgr_cand("")


func co_mgr_sal(skill: int) -> int:
	var rev := 0.0
	if CO.lm != null:
		rev = CO.lm.local + CO.lm.contract + CO.lm.tender
	return int(JS.round_js((1200 + skill * 380) * (1 + JS.log10(1 + rev / 150000) * .8) * (.6 + .4 * price_k(hq_p().cid)) / 10) * 10)


func co_mgr_cand(id: String) -> void:
	if id == "":
		for s in D.MG:
			if not CO.cand.has(s.id):
				co_mgr_cand(s.id)
		return
	var L := []
	for i in 3:
		var sk := int(JS.clamp_js(JS.round_js(rnd(2, 9.5)), 1, 10))
		var nm: String = pick(D.FIRST) + " " + pick(D.LAST)
		var age := rint(28, 63)
		L.append({"name": nm, "age": age, "skill": sk, "sal": co_mgr_sal(sk), "trait": pick(D.MG_TR), "honest": chance(.78), "loyal": rint(45, 85)})
	CO.cand[id] = L


# ---------- firms (08g-business.js) ----------
func _firm_name(ind: String, r: Mulberry) -> String:
	var I: Dictionary = D.IND[ind]
	if I.has("fixed"):
		return I.fixed[int(floor(r.next() * I.fixed.size()))]
	var nm: String = I.a[int(floor(r.next() * I.a.size()))] + I.b[int(floor(r.next() * I.b.size()))]
	var f := int(floor(r.next() * 5))
	if ind == "bank":
		return "АТ «%s»" % nm
	return ["ТОВ «%s»", "ПрАТ «%s»", "Група «%s»"][f] % nm if f < 3 else "«%s»" % nm


func firms_of(pid: int) -> Array:
	if firms.has(pid):
		return firms[pid]
	var p: Dictionary = PL[pid]
	var r := Mulberry.new((seed_value * 31 + pid * 7919) & 0xFFFFFFFF)
	var L := []
	var base: int = {"cap": 9, "big": 7, "city": 4, "town": 2, "vil": 1}.get(p.type, 2)
	var mult := 1.0 if p.type == "vil" else JS.clamp_js(.75 + sqrt(p.pop if p.pop else .1) * .35, .75, 1.6)
	var n := maxi(1, int(JS.round_js(base * mult)))
	var pool := ["retail", "food", "build", "tech", "furn", "agro", "pharma", "auto", "metal", "energy"]
	if p.type == "vil" or p.type == "town":
		pool.append_array(["agro", "agro", "food"])
	var want := ["retail"]
	if p.port != null:
		want.append("port")
	if p.air and p.type != "town":
		want.append("aero")
	if p.type == "cap":
		want.append_array(["bank", "pharma"])
	while want.size() < n:
		want.append(pool[int(floor(r.next() * pool.size()))])
	var seen := {}
	for ind in want.slice(0, n):
		var nm := _firm_name(ind, r)
		var k := 0
		while seen.has(nm) and k < 5:
			k += 1
			nm = _firm_name(ind, r)
		seen[nm] = true
		L.append({"n": nm, "ind": ind})
	firms[pid] = L
	return L


func firm_for(pid: int, inds: Array, salt: int) -> Dictionary:
	var L := firms_of(pid)
	var m := L.filter(func(f): return inds.has(f.ind))
	if m.size():
		return m[absi(salt) % m.size()]
	var r := Mulberry.new((seed_value * 131 + pid * 31 + String(inds[0]).length() * 977 + salt) & 0xFFFFFFFF)
	var f := {"n": _firm_name(inds[0], r), "ind": inds[0], "extra": 1}
	L.append(f)
	return f


func biz_firms_k(k: Dictionary) -> void:
	var ii: Array = D.CG_IND.get(k.cg, [["retail"], ["retail"]])
	k.fs = firm_for(k.get("src", k.from), ii[0], k.id).n
	k.ft = firm_for(k.get("dst", k.to), ii[1], k.id * 7 + 3).n


# ---------- permits (08g-business.js) ----------
func perm_need(cg: Variant, mode: String) -> Array:
	var r := []
	if cg == null:
		return r
	if cg.get("dg"):
		r.append("imdg" if mode == "sea" else ("dgr" if mode == "air" else "adr"))
	if cg.get("cls"):
		r.append(cg.cls)
	if cg.id == "med":
		r.append("gdp")
	if cg.id == "gold":
		r.append("valu")
	return r


func perm_ok(id: String) -> bool:
	return CO.has("perm") and CO.perm.has(id) and CO.perm[id].until > day


# ---------- chains (chNear, chLand, roadLim) ----------
func road_lim() -> float:
	if _gen_pre.has("rlim"):
		return _gen_pre.rlim
	var own := []
	for v in CO.veh:
		if D.VT[v.t].mode == "road":
			own.append(D.VT[v.t].cap)
	var c := own
	if c.is_empty():
		for t in D.VT:
			if D.VT[t].mode == "road" and D.VT[t].tier <= CO.tier:
				c.append(D.VT[t].cap)
	return c.max() * 8 if c.size() else 0.0


func node_ok(m: String, p: Dictionary) -> bool:
	return true if m == "road" else (p.rail if m == "rail" else (p.port != null if m == "sea" else p.air))


func ch_near(p: Dictionary, m: String, n: int = 2) -> Array:
	var L := []
	for q in PL:
		if q.land == p.land and node_ok(m, q) and not in_conf(q.cid) and (CO.tier >= 3 or q.cid == p.cid):
			L.append({"q": q, "d": JS.hypot(q.x - p.x, q.z - p.z)})
	_stable_sort(L, func(a, b): return a.d - b.d)
	return L.slice(0, n).map(func(o): return o.q)


func ch_cost(m: String, len_: float, t: float) -> float:
	return D.CH_RATE[m] * len_ * JS.pow(t, .85) + D.CH_BASE[m] * .15


func ch_land(X: Dictionary, Y: Dictionary, tons: float, no_rail: bool) -> Variant:
	if X.id == Y.id:
		return []
	var lim := road_lim()
	var best: Variant = null
	var bc := 1e18
	if tons <= lim:
		var r: Variant = co_route("road", X.id, Y.id)
		if r != null:
			bc = ch_cost("road", r.len, tons)
			best = [{"a": X.id, "b": Y.id, "m": "road", "len": r.len}]
	if not no_rail and CO.tier >= 4:
		for S1 in ch_near(X, "rail", 2):
			for S2 in ch_near(Y, "rail", 2):
				if S1.id == S2.id:
					continue
				var rr: Variant = co_route("rail", S1.id, S2.id)
				if rr == null:
					continue
				var L := []
				var c := ch_cost("rail", rr.len, tons)
				var ok := true
				for uv in [[X, S1], [S2, Y]]:
					if uv[0].id == uv[1].id:
						continue
					if tons > lim:
						ok = false
						break
					var r2: Variant = co_route("road", uv[0].id, uv[1].id)
					if r2 == null:
						ok = false
						break
					c += ch_cost("road", r2.len, tons)
					L.append({"a": uv[0].id, "b": uv[1].id, "m": "road", "len": r2.len})
				if not ok:
					continue
				var legs := []
				if X.id != S1.id:
					legs.append(L[0])
				legs.append({"a": S1.id, "b": S2.id, "m": "rail", "len": rr.len})
				if S2.id != Y.id:
					legs.append(L[L.size() - 1])
				if c < bc:
					bc = c
					best = legs
	return best


func co_pir_on(p: PackedFloat32Array) -> bool:
	if CO.pir.is_empty():
		return false
	for i in range(0, p.size(), 2):
		for z in CO.pir:
			if JS.hypot(p[i] - z.x, p[i + 1] - z.z) < z.r:
				return true
	return false


## Array.prototype.sort with a numeric comparator: stable (TimSort). GDScript's sort_custom is not stable,
## so this is a plain stable merge sort.
static func _stable_sort(a: Array, cmp: Callable) -> void:
	if a.size() < 2:
		return
	var tmp := a.duplicate()
	_msort(a, tmp, 0, a.size(), cmp)


static func _msort(a: Array, tmp: Array, lo: int, hi: int, cmp: Callable) -> void:
	if hi - lo < 2:
		return
	var mid := (lo + hi) >> 1
	_msort(a, tmp, lo, mid, cmp)
	_msort(a, tmp, mid, hi, cmp)
	var i := lo
	var j := mid
	var k := lo
	while i < mid and j < hi:
		if cmp.call(a[j], a[i]) < 0:
			tmp[k] = a[j]
			j += 1
		else:
			tmp[k] = a[i]
			i += 1
		k += 1
	while i < mid:
		tmp[k] = a[i]
		i += 1
		k += 1
	while j < hi:
		tmp[k] = a[j]
		j += 1
		k += 1
	for q in range(lo, hi):
		a[q] = tmp[q]


# ---------- the order board (coGen + the permit / firm wrapper of 08g) ----------
## coGen with the wrappers of 08g (permits, firms) and 08r (a flight becomes a multi-drop one)
func co_gen() -> Variant:
	var k: Variant = _co_gen_perm()
	if k == null or k.mode != "air" or k.get("legs") != null or not chance(.4):
		return k
	var mk: Variant = lp_make_multi(k)
	return mk if mk != null else k


func _co_gen_perm() -> Variant:
	var k: Variant = _co_gen()
	if k == null:
		return null
	var nd := perm_need(cargo_i[k.cg], k.mode).filter(func(id): return not perm_ok(id))
	if nd.size():
		var above := nd.any(func(id): return perm_i[id].tier > CO.tier)
		if above or chance(.8):
			return null
	biz_firms_k(k)
	return k


## where the orders come from: the cities of the lands and countries with a hub, each with the parts of its
## weight that stay the same all day (the size, the nearest hub's level and distance, the waiting vehicles);
## multiplied in the same order as the weight in one, so the same numbers
func _gen_pool() -> Dictionary:
	var HP: Array = CO.hubs.map(func(h): return PL[h.pid])
	var lands := {}
	for p in HP:
		lands[p.land] = true
	var Dref := 2.6
	var hubC := {}
	for p in HP:
		hubC[p.cid] = true
	var ownC := {}
	for h in CO.hubs:
		if not h.get("rent"):
			ownC[PL[h.pid].cid] = true
	var pool := PL.filter(func(p): return lands.has(p.land) and co_scope(p) and not in_conf(p.cid) and hubC.has(p.cid))
	var base := []
	if pool.size():
		var waitAt: Dictionary = _gen_pre.wait if _gen_pre.has("wait") else _gen_wait()
		var near := _nearest_hubs(pool)
		for p in pool:
			var nh: Array = near[p.id]
			var d: float = nh[0]
			var lv: int = nh[1]
			base.append([sqrt(p.pop) + .15, D.HUB_ORD[lv], 1 + (d / Dref) * (d / Dref), 3.0 if waitAt.has(p.id) else 1.0])
	return {"HP": HP, "ownC": ownC, "pool": pool, "base": base}


## the nearest hub of the cities orders come from (its distance and level), counted once for a city and kept
## while the hubs stay the same
var _nh_key := ""
var _nh := {}


func _nearest_hubs(cities: Array) -> Dictionary:
	var key := ""
	for h in CO.hubs:
		key += "%d:%d " % [h.pid, h.lvl]
	if key != _nh_key:
		_nh_key = key
		_nh = {}
	var hx := PackedFloat64Array()
	var hz := PackedFloat64Array()
	var hl := PackedInt32Array()
	for p in cities:
		if _nh.has(p.id):
			continue
		if hx.is_empty():
			for h in CO.hubs:
				var q: Dictionary = PL[h.pid]
				hx.append(q.x)
				hz.append(q.z)
				hl.append(h.lvl)
		var d := 1e9
		var lv := 1
		var px: float = p.x
		var pz: float = p.z
		for j in hx.size():
			var dd := JS.hypot(hx[j] - px, hz[j] - pz)
			if dd < d:
				d = dd
				lv = hl[j]
		_nh[p.id] = [d, lv]
	return _nh


## the weight of a city's firms (their number to the power 1.25), kept while the number stays the same
var _fw := {}


func _firm_w(pid: int) -> float:
	var n: int = firms_of(pid).size()
	var c: Variant = _fw.get(pid)
	if c == null or c[0] != n:
		c = [n, JS.pow(n, 1.25)]
		_fw[pid] = c
	return c[1]


func _co_gen() -> Variant:
	var modes := []
	if CO.tier >= 1:
		modes.append_array(["road", "road", "road"])
	if CO.tier >= 4:
		modes.append_array(["rail", "rail"])
	if CO.tier >= 5:
		modes.append_array(["sea", "sea"])
	if CO.tier >= 6:
		modes.append_array(["air", "air"])
	var mode: String = pick(modes)
	var aid_ok: bool = CO.tier >= 3
	Perf.begin("day.g_pool")
	var G: Variant = _gen_pre.get("pool")
	if G == null:
		G = _gen_pool()
		if not _gen_pre.is_empty():   # filling the day's board: the same for every order of the day
			_gen_pre.pool = G
	var HP: Array = G.HP
	var ownC: Dictionary = G.ownC
	var pool: Array = G.pool
	if pool.is_empty():
		Perf.end("day.g_pool")
		return null
	var onB := {}
	for q in CO.board:
		onB[str(q.from)] = onB.get(str(q.from), 0) + 1
		var kk := str(q.from) + ":" + str(q.to)
		onB[kk] = onB.get(kk, 0) + 1
	var tw := 0.0
	var ws := []
	var bw: Array = G.base
	for i in pool.size():
		var p: Dictionary = pool[i]
		var b: Array = bw[i]
		# the firms are counted every time: an order may add a firm to its city (firm_for)
		var w: float = _firm_w(p.id) * b[0] * b[1] / b[2] * b[3] / (1 + 1.5 * onB.get(str(p.id), 0)) * (1.0 if ownC.has(p.cid) else .3)
		tw += w
		ws.append(w)
	Perf.end("day.g_pool")
	var chosen := -1
	# capitals ship about half of the freight, the other cities the rest
	var has_own := pool.any(func(p): return ownC.has(p.cid))
	var has_rent := pool.any(func(p): return not ownC.has(p.cid))
	var want_own := (not has_rent) or (has_own and chance(.78))
	var in_set := func(p): return ownC.has(p.cid) == want_own or not has_own
	var capI := []
	var oth := []
	for i in pool.size():
		if pool[i].type == "cap" and in_set.call(pool[i]):
			capI.append(i)
		elif pool[i].type != "cap" and in_set.call(pool[i]):
			oth.append(i)
	var use_cap: bool = capI.size() > 0 and (oth.is_empty() or chance(.5))
	var idx: Array = capI if use_cap else oth
	var t := 0.0
	var wl := []
	for i in idx:
		var x: float = ws[i] if use_cap else sqrt(ws[i]) * (1.0 if ownC.has(pool[i].cid) else .3)
		t += x
		wl.append(x)
	if t > 0:
		var r := R.next() * t
		for q in idx.size():
			r -= wl[q]
			if r <= 0:
				chosen = idx[q]
				break
	var r0 := R.next() * tw
	var A: Dictionary = pool[0]
	if chosen >= 0:
		A = pool[chosen]
	else:
		for i in pool.size():
			r0 -= ws[i]
			if r0 <= 0:
				A = pool[i]
				break
	# cargo and tonnage by the main mode
	var caps := []
	for tk in D.VT:
		if D.VT[tk].mode == mode and D.VT[tk].tier <= CO.tier:
			caps.append(D.VT[tk].cap)
	if caps.is_empty():
		return null
	var cap_max: float = caps.max()
	var own: float = _gen_pre.own if _gen_pre.has("own") else _gen_sum("cap")
	var rng_: Array = {"road": [.3, maxf(1.5, minf(cap_max * 2.4, own * 1.15))], "rail": [80, 5000 if CO.tier >= 7 else 2400],
		"sea": [300, 40000 if CO.tier >= 7 else 16000], "air": [1, 400 if CO.tier >= 7 else 110]}[mode]
	var main: Variant = null
	var B: Dictionary
	var far := func(p, q, kk): return JS.hypot(p.x - q.x, p.z - q.z) * CO_DU > kk
	Perf.begin("day.g_dest")
	if mode == "road":
		var c := PL.filter(func(p): return p.id != A.id and p.land == A.land and co_scope(p) and (CO.tier >= 3 or p.cid == A.cid) and (not in_conf(p.cid) or aid_ok))
		if c.is_empty():
			return null
		var dom := c.filter(func(p): return p.cid == A.cid)
		if dom.size() and chance(.5):
			c = dom
		var gr_ := co_grade()
		var t2 := 0.0
		var w2 := []
		for p in c:
			var w: float = (sqrt(p.pop) + .1) / (1 + 3 * onB.get(str(A.id) + ":" + str(p.id), 0)) * (4.0 if p.cid == A.cid else 1.0)
			if gr_ < 2:
				var dd := JS.hypot(p.x - A.x, p.z - A.z)
				w /= 1 + dd * dd / 4
			t2 += w
			w2.append(w)
		var r2 := R.next() * t2
		B = c[0]
		for i in c.size():
			r2 -= w2[i]
			if r2 <= 0:
				B = c[i]
				break
	else:
		var n1 := ch_near(A, mode, 1)
		if n1.is_empty():
			return null
		var P1: Dictionary = n1[0]
		var c := PL.filter(func(p): return p.id != P1.id and node_ok(mode, p) and co_scope(p) and (not in_conf(p.cid) or aid_ok) and (
			(p.land == P1.land and (CO.tier >= 3 or p.cid == P1.cid) and far.call(p, P1, .5)) if mode == "rail" else (
			(p.land != P1.land or far.call(p, P1, .9)) if mode == "sea" else far.call(p, P1, .6))))
		if c.is_empty():
			return null
		var P2: Dictionary = pick(c)
		var rr: Variant = co_route(mode, P1.id, P2.id)
		if rr == null:
			return null
		main = {"a": P1.id, "b": P2.id, "m": mode, "len": rr.len}
		var nearL := PL.filter(func(p): return p.land == P2.land and co_scope(p) and (not in_conf(p.cid) or aid_ok) and JS.hypot(p.x - P2.x, p.z - P2.z) < 1.2)
		_stable_sort(nearL, func(a, b): return JS.hypot(a.x - P2.x, a.z - P2.z) - JS.hypot(b.x - P2.x, b.z - P2.z))
		nearL = nearL.slice(0, 6)
		B = P2 if chance(.35) else pick(nearL if nearL.size() else [P2])
	Perf.end("day.g_dest")
	var aid := (in_conf(B.cid) or in_conf(A.cid)) and aid_ok
	var cgs := D.CARGO.filter(func(cg): return (cg.get("aid", false) if aid else not cg.get("aid", false)) and cg.t[1] >= rng_[0] and cg.t[0] <= rng_[1] and (mode != "air" or cg.val >= 2500 or cg.get("aid", false)))
	if cgs.is_empty():
		return null
	var cg: Dictionary = pick(cgs)
	var lo := maxf(cg.t[0], rng_[0])
	var hi := minf(cg.t[1], rng_[1])
	var tons := lo * JS.pow(hi / lo, JS.pow(R.next(), 1.6))
	if mode == "road":
		var ov: float = _gen_pre.ov if _gen_pre.has("ov") else _gen_sum("vol")
		if ov > 0:
			tons = maxf(.3, minf(tons, ov * 1.1 / (cg.get("v", 3) if cg.get("v", 0) else 3)))
	tons = JS.fixed1(tons) if tons < 5 else JS.round_js(tons)
	# legs: feeders by road (or rail) to the port / station / airport and from it; partners sometimes do a part
	var legs: Variant
	var p_in: Variant = null
	var p_out: Variant = null
	Perf.begin("day.g_legs")
	if mode == "road":
		legs = ch_land(A, B, tons, true)
		if legs == null or legs.is_empty():
			return null
		if legs[0].len < .03:
			return null
	else:
		var P1: Dictionary = PL[main.a]
		var P2: Dictionary = PL[main.b]
		var pre: Variant = ch_land(A, P1, tons, mode == "rail")
		var post: Variant = ch_land(P2, B, tons, mode == "rail")
		var hub_on := {}
		for p in HP:
			hub_on[p.land] = true
		if pre == null or (pre.size() and chance(.3)):
			if (pre != null and pre.size()) or A.id != P1.id:
				p_in = P1.id
			pre = []
		if post == null or (post.size() and (chance(.25) or not hub_on.has(P2.land))):
			if B.id != P2.id:
				p_out = P2.id
			post = []
		legs = pre + [main] + post
	Perf.end("day.g_legs")
	var from: int = legs[0].a
	var to: int = legs[legs.size() - 1].b
	var F: Dictionary = PL[from]
	var T_: Dictionary = PL[to]
	var ml: Dictionary = legs[0]
	for L in legs:
		if D.CH_RATE[L.m] * L.len > D.CH_RATE[ml.m] * ml.len:
			ml = L
	var len_ := 0.0
	for L in legs:
		len_ += L.len
	var border: bool = F.cid != T_.cid
	var travel := 0.0
	for L in legs:
		travel += L.len / (D.CH_SPD[L.m] * spd_k()) + D.HAND[L.m] * hand_k() * 2
	travel += 1 * hand_k() if border else 0.0
	var urg := R.next()
	var has_sea: bool = legs.any(func(L): return L.m == "sea")
	var dl_days := maxf(.6, travel * (2.3 - urg * .9) + (3.0 if has_sea else .4))
	var sea_l: Variant = null
	for L in legs:
		if L.m == "sea":
			sea_l = L
			break
	var risk := JS.clamp_js((co_risk(F.cid) + co_risk(T_.cid)) / 2 * cg.get("theft", .7) + (.5 if sea_l != null and co_pir_on(co_route("sea", sea_l.a, sea_l.b).p) else 0.0), 0, 2)
	var min_r := JS.clamp_js(JS.round_js((CO.rating + rnd(-.4, .5)) * 10) / 10, 2.5, 4.9) if chance(.22) else 0.0
	var gr := co_grade()
	var prem := gr >= 2 and chance(.15)
	var vip := (not prem) and gr >= 3 and chance(.12)
	var pk := (price_k(F.cid) + price_k(T_.cid)) / 2
	var base := 0.0
	for L in legs:
		base += D.CH_BASE[L.m] * (1.0 if is_same(L, ml) else .25) + D.CH_RATE[L.m] * L.len * JS.pow(tons, .85)
	var pay := JS.round_js(base * cg.k * pk * (1 + urg * .45) * (1 + risk * .18) * (.8 + CO.rating * .07) * (1 + msk("cco") * .12) * (1.3 if min_r else 1.0) * (1.4 if aid else 1.0) * rnd(.9, 1.1) * (1 + gr * .03) * (rnd(1.4, 1.6) if prem else 1.0) * (1.35 if vip else 1.0))
	pay *= fast_k()   # the fast progress of the settings: every order pays ten times as much
	var dl_k := .65 if prem else (1.25 if gr < 2 else 1.0)
	var k := {"id": CO.uid, "from": from, "to": to, "cg": cg.id, "tons": tons, "pay": pay, "dlDays": JS.fixed1(dl_days * dl_k), "mode": ml.m, "risk": risk,
		"minR": min_r, "len": len_, "exp": day + (rint(2, 4) if prem else rint(5, 12))}
	CO.uid += 1
	if prem:
		k.prem = 1
	if vip:
		k.vip = 1
	if legs.size() > 1:
		k.legs = legs.map(func(L): return {"a": L.a, "b": L.b, "m": L.m})
	if p_in != null:
		k.pIn = p_in
		k.src = A.id
	if p_out != null:
		k.pOut = p_out
		k.dst = B.id
	return k


# =====================================================================================================
# Part 2: trips, the day and the month
# =====================================================================================================

# ---------- hooks for the incidents (sim.gd) ----------
## coJobsDay: what goes wrong on each trip today, and trips that end on the day tick
func _jobs_day() -> void:
	pass


## incFrame: incidents, checkpoints, weather and traffic, every frame
func _inc_frame(_T: float) -> void:
	pass


# ---------- decisions (coModal): the player chooses; tests and the headless run take a fixed choice ----------
## >= 0: every decision is taken at once with this choice (tests, headless). -1: decisions wait in `modals`
## for the interface, which calls the chosen choice's "f".
var auto_choice := 0
var modals: Array = []


func co_modal_ok() -> bool:
	return day >= CO.get("mcd", 0)


## spec: {title, body, choices: [{t, d, f: Callable}]}
func co_modal(spec: Dictionary) -> void:
	CO.mcd = day + rint(9, 18)
	if auto_choice >= 0:
		spec.choices[mini(auto_choice, spec.choices.size() - 1)].f.call()
	else:
		modals.append(spec)


# ---------- small helpers (08e-company.js, 08g-business.js) ----------
func co_now() -> float:
	return day + CO.get("lastFr", 0.0)


func dfk() -> float:
	return [.6, 1.0, 1.45][diff]


func co_news(tone: String, icon: String, text: String) -> void:
	news.append([tone, icon, text])
	if news.size() > 200:
		news.pop_front()


## Array.filter(x => x !== o) for one object: dictionaries compare by value in GDScript, so by identity here.
static func _drop(a: Array, o: Variant) -> void:
	for i in a.size():
		if is_same(a[i], o):
			a.remove_at(i)
			return


func hub_veh_n(pid: int) -> int:
	var n := 0
	for v in CO.veh:
		if v.loc == pid and v.st != "trip":
			n += 1
	return n


func hub_veh_cap(h: Dictionary) -> int:
	return D.HUB_VEH[h.lvl]


func hand_f(pid: int) -> float:
	var h: Variant = hub_at(pid)
	return D.HUB_HAND[h.lvl if h != null else 0]


func hub_cost(p: Dictionary) -> float:
	return JS.round_js({"cap": 60000, "big": 35000, "city": 20000, "town": 8000, "vil": 4000}.get(p.type, 8000) * price_k(p.cid))


func hub_rent_m(h: Dictionary) -> float:
	var p: Dictionary = PL[h.pid]
	return D.HUB_RENT[h.lvl] * price_k(p.cid) * (2.5 if h.get("rent") else 1.0) + (hub_cost(p) * .05 if h.get("rent") else 0.0)


func co_rev(m: Variant) -> float:
	return m.local + m.contract + m.tender if m != null else 0.0


func co_cost(m: Variant) -> float:
	if m == null:
		return 0.0
	return m.get("office", 0) + m.wage + m.mgmt + m.fuel + m.upkeep + m.rent + m.ins + m.interest + m.claims + m.other + m.mk + m.get("hubtax", 0) + m.get("toll", 0) + m.get("part", 0)


func co_value() -> float:
	var v: float = CO.cash
	for x in CO.veh:
		v += D.VT[x.t].cost * (.35 + .4 * x.cond / 100)
	for h in CO.hubs:
		v += hub_cost(PL[h.pid]) * h.lvl * .8
	for l in CO.loans:
		v -= l.left
	return v


func co_credit() -> float:
	return maxf(15000, JS.round_js(co_value() * .45 + co_rev(CO.lm) * 2))


func co_year_rev() -> float:
	var h: Array = CO.hist.rev.slice(-12)
	var s := 0.0
	for x in h:
		s += x
	return s / maxf(1, h.size()) * 12 if h.size() < 12 else s


func co_rank() -> int:
	var my := co_year_rev()
	var n := 1
	for c in CO.comp:
		if c.rev > my:
			n += 1
	return n


func co_crew_free() -> Dictionary:
	var f := {}
	for r in D.ROLE:
		f[r] = CO.staff.get(r, 0) + (CO.founder if r == "driver" else 0)
	for v in CO.veh:
		if v.st == "trip" or v.st == "tender":
			var T: Dictionary = D.VT[v.t]
			f[T.role] -= T.get("crew", 1)
	return f


func has_u(id: String) -> bool:
	return CO.has("upg") and CO.upg.has(id)


## what a vehicle of a type burns along a route (length in route units): litres a kilometre from empty to full by
## its load (0..1: the tonnes on board against what it carries), at today's price of its fuel, with the company's
## upgrades
func fuel_cost(t: String, len_: float, load: float = 0.0) -> float:
	var T: Dictionary = D.VT[t]
	var L: Array = D.FUEL_LKM.get(t, [T.fuel / 600.0, T.fuel / 400.0])
	var lpk: float = lerpf(L[0], L[1], clampf(load, 0, 1))
	return len_ * D.KM * lpk * D.FUEL_PRICE[T.mode] * CO.fuel * fuel_k(T.mode)


## a toll motorway's charge for one vehicle of a type along so much of it (route units)
func toll_cost(t: String, len_: float) -> float:
	return len_ * D.KM * (D.TOLL_KM[0] + D.TOLL_KM[1] * minf(40.0, D.VT[t].cap)) * price_k(me)


# ---------- filling stations and tanks (road vehicles; not in the HTML version) ----------
## The road vehicles carry their fuel: a tank (D.TANK) filled at the company's hubs and at the stations of a few
## networks along the roads, each at its own price. A road trip burns its way to the cargo empty and the rest at
## its load; it stops at the stations the player put in its route (the dispatcher and the network's runs choose
## them themselves); when the fuel runs out a service van brings some, dear and late.
var fst: Array = []        # {v (lattice node), x, z, br (network), cid, k (its own price), nm (the town near)}
var fst_at := {}           # lattice node → station index


func _fuel_stations() -> void:
	fst = []
	fst_at = {}
	if board.is_empty() or not board.has("roads"):
		return
	var rng := RandomNumberGenerator.new()   # its own: the game's RNG goes on as before
	rng.seed = seed_value * 7919 + 4111
	var B := board
	var st: float = B.st
	var nx: int = B.nx
	var wsum := 0.0
	for b in D.FUEL_BRANDS:
		wsum += b.w
	var towns: Array = B.towns
	var near := func(x: float, z: float) -> String:
		var bn := ""
		var bd := 1e9
		for t in towns:
			var d: float = (t.x - x) * (t.x - x) + (t.z - z) * (t.z - z)
			if d < bd:
				bd = d
				bn = t.name
		return bn
	var add := func(v: int, x: float, z: float, hw: bool, town: bool) -> bool:
		if fst_at.has(v):
			return false
		if not town:   # not near another one (about 170 km)
			var i0 := v % nx
			var j0 := v / nx
			for j in range(j0 - 4, j0 + 5):
				for i in range(i0 - 4, i0 + 5):
					if fst_at.has(j * nx + i):
						return false
		var br := 1
		if not (hw and rng.randf() < .6):
			var r := rng.randf() * wsum
			for bi in D.FUEL_BRANDS.size():
				r -= D.FUEL_BRANDS[bi].w
				if r <= 0:
					br = bi
					break
		var cid: int = gen.state_at(x, z)
		fst_at[v] = fst.size()
		fst.append({"v": v, "x": x, "z": z, "br": br, "cid": cid, "k": rng.randf_range(.97, 1.04), "nm": near.call(x, z), "town": town})
		return true
	for t in towns:   # a station in every town a road reaches (shown on its name plate, not as a sign)
		if B.bits[int(t.node)] != 0:
			add.call(int(t.node), t.x, t.z, false, true)
	for r in B.roads:   # and along the roads, every so many kilometres
		var p: Array = r.p
		var gap := rng.randf_range(280, 480)
		var acc := rng.randf_range(0, gap)
		for i in range(2, p.size(), 2):
			acc += JS.hypot(p[i] - p[i - 2], p[i + 1] - p[i - 1]) * CO_DU * D.KM
			if acc >= gap:
				var v := int(round((p[i] + B.wx / 2) / st)) + int(round((p[i + 1] + B.wz / 2) / st)) * nx
				add.call(v, p[i], p[i + 1], r.get("lv", 1) >= 3, false)
				acc = 0.0
				gap = rng.randf_range(280, 480)


func _fpk(cid: int) -> float:
	return pow(price_k(cid), .35) if cid >= 0 and cid < states.size() else 1.0


## a litre of diesel at a station today
func fst_price(i: int) -> float:
	var f: Dictionary = fst[i]
	return D.FUEL_PRICE.road * CO.fuel * D.FUEL_BRANDS[f.br].k * f.k * _fpk(f.cid)


## a litre at a hub of the company (its own tank: a little under the country's average)
func hub_fuel_price(pid: int) -> float:
	return D.FUEL_PRICE.road * CO.fuel * _fpk(PL[pid].cid) * .97


func fst_name(i: int) -> String:
	return "%s · %s" % [D.FUEL_BRANDS[fst[i].br].n, fst[i].nm]


## the tanks and the filling stations: not in «Альтернатива» of the industry, where a trip's fuel is simply
## counted and paid as it goes (the month's «Пальне»)
func tanks_on() -> bool:
	return not CO.has("ind")


## «Альтернатива» of the industry: no filling stations on the map or in the routes
func fuel_off() -> void:
	fst = []
	fst_at = {}


func tank(t: String) -> float:
	return float(D.TANK.get(t, 0))


## litres a kilometre for a type at a load (0..1), with the company's upgrades
func lpk(t: String, load: float) -> float:
	var L: Array = D.FUEL_LKM.get(t, [.3, .4])
	return lerpf(L[0], L[1], clampf(load, 0, 1)) * fuel_k(D.VT[t].mode)


func v_fl(v: Dictionary) -> float:
	return float(v.get("fl", tank(v.t)))


func at_own_hub(v: Dictionary) -> bool:
	return v.st == "idle" and (v.loc == CO.hq or hub_at(v.loc) != null)


## what is in the tank now: full at a hub (filled before it leaves), what is left on the way home
func v_fl_now(v: Dictionary) -> float:
	if at_own_hub(v):
		return tank(v.t)
	var rj: Variant = _ret_job(v) if v.st == "trip" else null
	if rj != null and rj.has("fl0"):
		return lerpf(rj.fl0, rj.fl1, clampf((co_now() - rj.t0) / maxf(.001, rj.tm), 0, 1))
	return v_fl(v)


## the fuel along a road trip: path (the lead and the main way as one), lead and total in route units; the lead
## goes empty, the rest at the load. From fl0 litres it stops at the stations chosen (indices) — or, auto, where
## the driver must; when the fuel runs out the service van comes. Returns {ev: [{s, kind: "fill" | "dry", st, l,
## c, w}], fl0, fl1, need (litres to the end), cost, dry (calls)}
func fuel_run(t: String, p: PackedFloat32Array, lead: float, total: float, load: float, fl0: float, chosen: Array, auto: bool, st0: int = -1) -> Dictionary:
	var cap := tank(t)
	var wl := 0.0
	for i in range(2, p.size(), 2):
		wl += JS.hypot(p[i] - p[i - 2], p[i + 1] - p[i - 1])
	var eco := total / wl if wl > 0 else CO_DU
	var on := []   # the stations on the way, in order (the one where it stands first: it may fill up before it leaves)
	var seen := {}
	if st0 >= 0:
		on.append({"s": 0.0, "i": st0})
		seen[st0] = true
	var acc := 0.0
	for i in range(0, p.size(), 2):
		if i > 0:
			acc += JS.hypot(p[i] - p[i - 2], p[i + 1] - p[i - 1]) * eco
		var v := node_at(p[i], p[i + 1])
		if fst_at.has(v) and not seen.has(fst_at[v]) and acc > .002 and acc < total - .002:
			seen[fst_at[v]] = true
			on.append({"s": acc, "i": fst_at[v]})
	var le := lpk(t, 0) * D.KM
	var ll := lpk(t, load) * D.KM
	var use := func(s0: float, s1: float) -> float:
		return maxf(0, minf(s1, lead) - s0) * le + maxf(0, s1 - maxf(s0, lead)) * ll
	var reach := func(s0: float, l: float) -> float:   # where l litres from s0 run out
		if s0 < lead:
			var e: float = (lead - s0) * le
			if l <= e:
				return s0 + l / le
			return lead + (l - e) / ll
		return s0 + l / ll
	var res := {"ev": [], "fl0": fl0, "fl1": 0.0, "need": use.call(0.0, total), "cost": 0.0, "dry": 0}
	var fl := fl0
	var pos := 0.0
	var marks: Array = on + [{"s": total, "i": -1}]
	for mi in marks.size():
		var x: Dictionary = marks[mi]
		var u: float = use.call(pos, x.s)
		while fl < u - 1e-6:   # it runs dry before this mark: the service van, with enough for the mark and a quarter of the tank
			var sd: float = reach.call(pos, fl)
			var l: float = minf(cap, use.call(sd, x.s) + cap * .25)
			var q: Vector2 = _path_at(p, sd / eco)
			var cid: int = gen.state_at(q.x, q.y)
			var c: float = JS.round_js(D.FUEL_SVC.fee * (price_k(cid) if cid >= 0 and cid < states.size() else 1.0) + l * D.FUEL_PRICE.road * CO.fuel * _fpk(cid) * D.FUEL_SVC.k)
			res.ev.append({"s": sd, "kind": "dry", "st": -1, "l": l, "c": c, "w": D.FUEL_SVC.w, "x": q.x, "z": q.y})
			res.cost += c
			res.dry += 1
			pos = sd
			fl = l
			u = use.call(pos, x.s)
		fl -= u
		pos = x.s
		if x.i < 0:
			break
		var fill: bool = chosen.has(x.i)
		if auto and not fill:   # the driver fills up where the tank would not last to the next station with a reserve
			var nxt: float = marks[mi + 1].s
			fill = fl - use.call(pos, nxt) < cap * .15
		if fill and cap - fl > 1:
			var l := cap - fl
			var c := JS.round_js(l * fst_price(x.i))
			res.ev.append({"s": x.s, "kind": "fill", "st": x.i, "l": l, "c": c, "w": .03})
			res.cost += c
			fl = cap
	res.fl1 = maxf(0, fl)
	return res


## the point a part of the way along a path (in the path's own units)
func _path_at(p: PackedFloat32Array, d: float) -> Vector2:
	for i in range(2, p.size(), 2):
		var l := JS.hypot(p[i] - p[i - 2], p[i + 1] - p[i - 1])
		if d <= l:
			var f := d / l if l > 0 else 0.0
			return Vector2(lerpf(p[i - 2], p[i], f), lerpf(p[i - 1], p[i + 1], f))
		d -= l
	return Vector2(p[p.size() - 2], p[p.size() - 1]) if p.size() >= 2 else Vector2.ZERO


## the filling stations among a leg's points: the trip stops there to fill up
func lp_fuel_at(via: Array) -> Array:
	var o := []
	for q in via:
		if q is Dictionary and fst_at.has(q.v):
			o.append(fst_at[q.v])
	return o


## the station where a vehicle stands (its town's, or the nearest within two lattice steps), or -1
func fst_near(x: float, z: float) -> int:
	var v := node_at(x, z)
	if fst_at.has(v):
		return fst_at[v]
	var nx: int = board.nx
	var best := -1
	var bd := 1e9
	for j in range(-2, 3):
		for i in range(-2, 3):
			var w := v + j * nx + i
			if fst_at.has(w) and i * i + j * j < bd:
				bd = i * i + j * j
				best = fst_at[w]
	return best


## the fuel of a planned road trip without doing it (what the panels show): P is a plan of co_plan1; fill0: fill
## up at the station where the vehicle stands before it leaves
func fuel_plan(k: Dictionary, P: Dictionary, chosen: Array = [], auto: bool = false, fill0: bool = false) -> Variant:
	if k.mode != "road" or P.get("vids", []).is_empty() or P.get("chain") or not D.TANK.has(P.t) or not tanks_on():
		return null
	var fl0 := 1e9
	var hub := true
	for v in CO.veh:
		if P.vids.has(v.id):
			fl0 = minf(fl0, v_fl_now(v))
			hub = hub and at_own_hub(v)
	var path := PackedFloat32Array(P.leadR.p)
	path.append_array(P.main.p.slice(2))
	var st0 := -1 if hub or path.size() < 2 else fst_near(path[0], path[1])
	var ch := chosen.duplicate()
	if fill0 and st0 >= 0:
		ch.append(st0)
	var r := fuel_run(P.t, path, P.lead, P.lead + P.main.len, k.tons / maxf(.01, D.VT[P.t].cap * P.n), fl0, ch, auto, st0)
	r.hub = hub
	r.cap = tank(P.t)
	r.st0 = st0
	r.fill0 = fill0 and st0 >= 0
	return r


func fuel_k(mode: String) -> float:
	var k := 1.0
	for u in D.UPG:
		if has_u(u.id) and u.has("fx") and u.fx.get(mode, 0):
			k *= 1 - u.fx[mode]
	return k


func rep_k() -> float:
	var k: float = CO.get("parts", 1) if CO.get("parts", 0) else 1.0
	for u in D.UPG:
		if has_u(u.id) and u.get("rep", 0):
			k *= 1 - u.rep
	return k


func rev_key(k: Dictionary) -> String:
	return "local" if PL[k.from].cid == PL[k.to].cid else "contract"


# ---------- node specialisation (nodeSpec, specWhy of 08g) ----------
func node_spec(p: Dictionary) -> Dictionary:
	if nspec.has(p.id):
		return nspec[p.id]
	var sd := seed_value if seed_value else 1
	var h: int = (((p.id + 1) * 2654435761) & 0xFFFFFFFF) ^ ((sd * 40503) & 0xFFFFFFFF)
	var a := h % 100
	var b := (h >> 8) % 100
	var c := (h >> 16) % 100
	var port: bool = p.port != null
	var s := {"reefer": port and (p.type == "cap" or p.type == "big" or (p.type == "city" and a < 60) or (p.type == "town" and a < 25)),
		"deep": port and (p.type == "cap" or (p.type == "big" and b < 70) or (p.type == "city" and b < 30)),
		"heavy": p.air == true and (p.type == "cap" or (p.type == "big" and c < 65) or (p.type == "city" and c < 20))}
	nspec[p.id] = s
	return s


func spec_why(k: Dictionary, t: Variant) -> Variant:
	var A: Dictionary = PL[k.from]
	var B: Dictionary = PL[k.to]
	var cg: Variant = cargo_i.get(k.cg)
	if k.mode == "sea" and cg != null and cg.get("reefer"):
		for p in [A, B]:
			if not node_spec(p).reefer:
				return "Порт %s не приймає рефрижераторні контейнери" % p.name
	if t == "bulk":
		for p in [A, B]:
			if not node_spec(p).deep:
				return "Порт %s мілководний: балкер не зайде" % p.name
	if t == "jumbo" or t == "mega":
		for p in [A, B]:
			if not node_spec(p).heavy:
				return "Аеропорт %s: коротка смуга для важкого літака" % p.name
	return null


## incPortCl (08f): why a port or an airport is closed now, or null
func inc_port_cl(p: Dictionary, mode: String) -> Variant:
	if CO.get("cls") == null:
		return null
	if mode == "air" and sky.has(p.cid):
		return "Закрите небо: воєнний стан"
	for c in CO.cls:
		if c.kind == "cty" and c.a == p.cid:
			return c.why
	for w in CO.get("wx", []):
		var K: Dictionary = D.WXK[w.k]
		if w.t0 > co_now():
			continue
		if (K.get("sea") if mode == "sea" else K.get("air")) and JS.hypot(p.x - w.x, p.z - w.z) < w.r:
			return w.n
	return null


# ---------- positions along a trip (coCum, coPosAt, retPos, retLead, vCid) ----------
func co_cum(j: Dictionary) -> PackedFloat32Array:
	var n: int = j.p.size() / 2
	if j.has("_c") and j._c.size() == n:
		return j._c
	var c := PackedFloat32Array()
	c.resize(n)
	for i in range(1, n):
		c[i] = c[i - 1] + JS.hypot(j.p[i * 2] - j.p[i * 2 - 2], j.p[i * 2 + 1] - j.p[i * 2 - 1])
	j._c = c
	return c


func co_pos_at(j: Dictionary, s: float) -> Array:
	s /= CO_DU
	var c := co_cum(j)
	var n := c.size()
	var p: PackedFloat32Array = j.p
	if s <= 0:
		return [p[0], p[1], 0]
	if s >= c[n - 1]:
		return [p[n * 2 - 2], p[n * 2 - 1], 0]
	var lo := 0
	var hi := n - 1
	while hi - lo > 1:
		var m := (lo + hi) >> 1
		if c[m] <= s:
			lo = m
		else:
			hi = m
	var d: float = c[hi] - c[lo]
	var t: float = (s - c[lo]) / (d if d else 1.0)
	return [p[lo * 2] + (p[hi * 2] - p[lo * 2]) * t, p[lo * 2 + 1] + (p[hi * 2 + 1] - p[lo * 2 + 1]) * t, lo]


func _ret_job(v: Dictionary) -> Variant:
	for x in CO.jobs:
		if x.get("ret") and x.vids.has(v.id):
			return x
	return null


func is_ret_v(v: Dictionary) -> bool:
	return v.st == "trip" and D.VT[v.t].mode == "road" and _ret_job(v) != null


func ret_pos(v: Dictionary) -> Variant:
	var j: Variant = _ret_job(v)
	if j == null:
		return null
	return co_pos_at(j, co_job_state(j, co_now() - j.t0).s)


func node_at(x: float, z: float) -> int:
	var i := int(JS.clamp_js(JS.round_js((x + board.wx / 2) / board.st), 0, board.nx - 1))
	var k := int(JS.clamp_js(JS.round_js((z + board.wz / 2) / board.st), 0, board.nz - 1))
	return k * board.nx + i


func ret_lead(v: Dictionary, dest: int) -> Variant:
	var q: Variant = ret_pos(v)
	if q == null:
		return null
	var p: PackedFloat32Array = gen.node_path(node_at(q[0], q[1]), PL[dest].node, false)
	if p.is_empty():
		return null
	var a: Array = [q[0], q[1]]
	a.append_array(Array(p))
	var L := 0.0
	for i in range(2, a.size(), 2):
		L += JS.hypot(a[i] - a[i - 2], a[i + 1] - a[i - 1])
	return {"p": PackedFloat32Array(a), "len": L * CO_DU}


func v_cid(v: Dictionary) -> int:
	if v.st == "trip":
		var q: Variant = ret_pos(v)
		if q != null:
			var o: int = gen.state_at(q[0], q[1])
			if o >= 0:
				return o
	return PL[v.loc].cid if v.loc != null and v.loc >= 0 and v.loc < PL.size() else -1


# ---------- planning one leg (coPlan1) ----------
func cp_wait(cid: int, mode: String) -> float:
	return ((.25 if mode == "rail" else .35) + bur(cid) / 110) * (1 - .6 * msk("clo")) * .45


var _plan_batch := false
var _plan_fleet := false
var _plan_free_dirty := false
var _plan_pre := {}


## many plans in a row with the company unchanged (a window listing the board): what every plan counts
## over the whole fleet is counted once; off again after, so the game itself always plans on fresh data
func plan_batch(on: bool) -> void:
	_plan_batch = on
	_plan_pre = {}


func _plan_prepare() -> Dictionary:
	var by_t := {}
	for v in CO.veh:
		if not by_t.has(v.t):
			by_t[v.t] = []
		by_t[v.t].append(v)
	var hub_pid := {}
	for h in CO.hubs:
		hub_pid[h.pid] = true
	return {"by_t": by_t, "hub_pid": hub_pid, "free": co_crew_free()}


func co_plan1(k: Dictionary) -> Dictionary:
	var mode: String = k.mode
	var A: Dictionary = PL[k.from]
	if k.get("minR", 0) and CO.rating < k.minR:
		return {"ok": false, "why": "Замовник хоче рейтинг %.1f+" % k.minR}
	if CO.strike > day:
		return {"ok": false, "why": "Страйк: водії не виходять на рейси"}
	var nd := perm_need(cargo_i.get(k.cg), mode).filter(func(x): return not perm_ok(x))
	if nd.size():
		return {"ok": false, "why": "Потрібна ліцензія «%s»" % perm_i[nd[0]].n, "perm": nd[0]}
	var w0: Variant = spec_why(k, null)
	if w0 != null:
		return {"ok": false, "why": w0}
	if mode == "sea" or mode == "air":
		for pid in [k.from, k.to]:
			var w: Variant = inc_port_cl(PL[pid], mode)
			if w != null:
				return {"ok": false, "why": "%s %s закрито: %s" % ["Порт" if mode == "sea" else "Аеропорт", PL[pid].name, w.to_lower()]}
	var main: Variant = co_route(mode, k.from, k.to)
	if main == null:
		return {"ok": false, "why": "Маршрут перекрито: закритий кордон або негода" if blk else "Маршрут недоступний"}
	var best: Variant = null
	var why: String = "Немає вільної техніки: " + D.MODE_N[mode].to_lower()
	var ex: Dictionary = k.get("_ex", {})
	# the fleet by type in one pass and the hub cities as a set: the same vehicles in the same order as a
	# scan of the whole fleet for every type, without it (a large fleet made a plan take milliseconds);
	# while a window lists many orders (plan_batch) they are counted once for all of them
	var pre: Dictionary
	if (_plan_batch or _plan_fleet) and not _plan_pre.is_empty():
		pre = _plan_pre
		if not _plan_batch and _plan_free_dirty:   # the dispatcher sent a trip: who is on a trip has changed
			pre.free = co_crew_free()
			pre.idle = {}
			_plan_free_dirty = false
	else:
		pre = _plan_prepare()
	if _plan_batch or _plan_fleet:
		_plan_pre = pre
	var free: Dictionary = pre.free.duplicate()
	var by_t: Dictionary = pre.by_t
	var hub_pid: Dictionary = pre.hub_pid
	var now := co_now()
	for t in D.VT:
		var T: Dictionary = D.VT[t]
		if T.mode != mode:
			continue
		var sw: Variant = spec_why(k, t)
		if sw != null:
			why = sw
			continue
		# the vehicles of this type that can take an order now, in fleet order: the same for every order of a
		# batch (kept in pre until a dispatch changes who is free)
		if not pre.has("idle"):
			pre.idle = {}
		if not pre.idle.has(t):
			var base := []
			for v in by_t.get(t, []):
				if (v.st == "idle" and (hub_pid.has(v.loc) or (v.get("idle0") != null and now - v.idle0 < 1))) or is_ret_v(v):
					base.append(v)
			pre.idle[t] = base
		var idle := []
		var kc: Variant = k.get("_ctry")
		var kv: Variant = k.get("_veh")
		var kvs: Array = kv if kv is Array else ([kv] if kv != null else [])   # one vehicle chosen, or several
		if kc == null and kv == null and ex.is_empty():   # the common case: only the reserved ones drop out
			for v in pre.idle[t]:
				if not v.get("resv"):
					idle.append(v)
		else:
			for v in pre.idle[t]:
				if kc != null and v_cid(v) != kc:
					continue
				if ex.has(v.id):
					continue
				if kv != null and not kvs.has(v.id):
					continue
				if v.get("resv") and not kvs.has(v.id):
					continue
				idle.append(v)
		if idle.is_empty():
			continue
		var crew: int = T.get("crew", 1)
		var vol_n := 1
		if T.get("vol", 0):
			var cv: Variant = cargo_i.get(k.cg)
			var vol: float = k._vol if k.get("_vol") != null else k.tons * (cv.v if cv != null and cv.get("v", 0) else 3)
			vol_n = int(ceil(vol / T.vol))
		var n := maxi(int(ceil(k.tons / T.cap)), vol_n)
		if k.get("_one") and n > 1:
			why = "Не вміщує: %s бере %s т і %s м³" % [T.n.to_lower(), T.cap, T.vol]
			continue
		if n > 14:
			why = "Замало місткості: потрібно %d × %s" % [n, T.n.to_lower()]
			continue
		if idle.size() < n:
			why = "Потрібно %d × %s, вільних %d" % [n, T.n.to_lower(), idle.size()]
			continue
		var ret_n := 0
		for v in idle:
			if is_ret_v(v):
				ret_n += 1
		if free[T.role] + mini(n, ret_n) * crew < crew * n:
			why = "Бракує персоналу: " + D.ROLE[T.role].n.to_lower()
			continue
		# the nearest first (as a stable sort by distance: ties keep the fleet order), taken only as far as
		# needed. A fleet stands in a few cities: the cities are sorted by distance (ties merged back into
		# fleet order) instead of the whole fleet, and a city with no route from it (another continent, a
		# closed border) is passed over at once instead of trying every vehicle in it
		var dl := {}   # the distance once per city
		var at := {}   # the vehicles of each city, in fleet order
		for i in idle.size():
			var lc: int = idle[i].loc
			if not dl.has(lc):
				dl[lc] = JS.hypot(PL[lc].x - A.x, PL[lc].z - A.z)
				at[lc] = []
			at[lc].append(i)
		var locs: Array = dl.keys()
		locs.sort_custom(func(x, y): return dl[x] < dl[y])
		var order := []
		var gi := 0
		while gi < locs.size():
			var gj := gi + 1
			while gj < locs.size() and dl[locs[gj]] == dl[locs[gi]]:
				gj += 1
			if gj - gi == 1:
				order.append_array(at[locs[gi]])
			else:   # cities at the very same distance: their vehicles in fleet order, as the stable sort had them
				var m := []
				for q in range(gi, gj):
					m.append_array(at[locs[q]])
				m.sort()
				order.append_array(m)
			gi = gj
		var sel := []
		var lead := 0.0
		var lead_r: Variant = null
		var dead := {}
		for bi in order:
			var v: Dictionary = idle[bi]
			var on_trip: bool = v.st == "trip"
			if not on_trip and dead.has(v.loc):
				continue
			var r: Variant = ret_lead(v, k.from) if on_trip else co_route(mode, v.loc, k.from)
			if r == null:
				if not on_trip:
					dead[v.loc] = true   # the same route for every vehicle standing there
				continue
			sel.append(v)
			if lead_r == null or r.len >= lead:
				lead = r.len
				lead_r = r
			if sel.size() == n:
				break
		if sel.size() < n:
			why = "Техніку відрізано: закритий кордон або негода" if blk else "Техніка на іншому материку"
			continue
		var border: bool = PL[k.from].cid != PL[k.to].cid
		var cust := 0.0
		if border:
			if mode == "road" or mode == "rail":
				cust = cp_wait(PL[k.to].cid, mode) * maxf(1, JS.round_js(JS.hypot(PL[k.to].x - A.x, PL[k.to].z - A.z) / 5))
			else:
				cust = .3
		# road rules: a toll motorway is quicker but paid; a heavy vehicle on a banned stretch risks a fine
		var ri := road_info(main) if mode == "road" else {"toll": 0.0, "ban": 0.0}
		var rl := road_info(lead_r) if mode == "road" else {"toll": 0.0, "ban": 0.0}
		var tl: float = (lead - rl.toll * TOLL_FAST) / (T.spd * spd_k())
		var tm: float = (main.len - ri.toll * TOLL_FAST) / (T.spd * spd_k())
		var toll_l: float = ri.toll + rl.toll
		var toll := JS.round_js(toll_cost(t, toll_l) * n) if toll_l > 0 else 0.0
		var ban_l: float = (ri.ban + rl.ban) if T.cap >= HEAVY_CAP else 0.0
		var ban_p := 1.0 - exp(-ban_l * D.KM / 250.0) if ban_l > 0 else 0.0
		var ban_f := JS.round_js((700 + ban_l * D.KM * 4) * price_k(A.cid)) * n if ban_l > 0 else 0.0
		var hs: float = D.HAND[mode] * hand_k() * (hand_f(k.from) + hand_f(k.to)) / 2
		var tot: float = tl + hs + tm + cust + hs
		# the way to the cargo empty, the way with it at its load (shared by the vehicles of a convoy)
		var load: float = k.tons / maxf(.01, T.cap * n)
		var fuel: float = (fuel_cost(t, lead, 0.0) + fuel_cost(t, main.len, load)) * n * (1 - .06 * msk("cto"))
		var runc: float = (T.up * rep_k() * [.8, 1.0, 1.35][CO.maint] + D.ROLE[T.role].w * wage_k(me) * CO.wageLv / 30 * crew) * tot * n
		var pk_ := 1.2 if T.has("fit") and T.fit.has(k.cg) else 1.0
		var c := {"ok": true, "t": t, "n": n, "vids": sel.map(func(v): return v.id), "lead": lead, "leadR": lead_r, "main": main, "tl": tl, "tm": tm,
			"hs": hs, "cust": cust, "tot": tot, "fuel": fuel, "payK": pk_, "profit": k.pay * pk_ - fuel - runc - toll - ban_p * ban_f, "late": tot > k.dlDays}
		if toll_l > 0:
			c.toll = toll
			c.tollL = toll_l
		if ban_l > 0:
			c.banL = ban_l
			c.banP = ban_p
			c.banF = ban_f
		if best == null or (not c.late and best.late) or (c.late == best.late and c.profit > best.profit):
			best = c
	return best if best != null else {"ok": false, "why": why}


# ---------- planning an order (coPlan: chains of legs, the multi-drop wrapper of 08r) ----------
func hub_tax(k: Variant, pid: int, m: String) -> float:
	if hub_at(pid) != null:
		return 0.0
	return JS.round_js((k.pay if k != null else 0.0) * .04 + {"road": 120, "rail": 450, "sea": 1500, "air": 1100}[m] * price_k(PL[pid].cid))


func hub_tax_pay(ht: Array) -> float:
	var x := 0.0
	for h in ht:
		x += h.f
	if x:
		CO.cash -= x
		CO.m.hubtax = CO.m.get("hubtax", 0) + x
	return x


func co_plan(k: Dictionary) -> Dictionary:
	if k.get("multi"):
		return {"ok": false, "why": "Збірний рейс: порядок посадок прокладається вручну"}
	var legs: Array = k.get("legs", []) if k.get("legs") != null else []
	if legs.size() < 2:
		return co_plan1(k)
	if k.get("minR", 0) and CO.rating < k.minR:
		return {"ok": false, "why": "Замовник хоче рейтинг %.1f+" % k.minR}
	var ex := {}
	var sub := []
	var ht := []
	var tot := 0.0
	var fuel := 0.0
	var cost := 0.0
	var pay_k := 1.0
	for i in legs.size():
		var L: Dictionary = legs[i]
		var kk := k.duplicate()
		var r: Variant = co_route(L.m, L.a, L.b)
		kk.legs = null
		kk.from = L.a
		kk.to = L.b
		kk.mode = L.m
		kk.minR = 0
		kk.pay = 0
		kk._ex = ex
		kk.len = r.len if r != null and r.len else k.len
		var P := co_plan1(kk)
		if not P.ok:
			return {"ok": false, "why": "Ділянка %d (%s %s → %s): %s" % [i + 1, D.MODE_N[L.m].to_lower(), PL[L.a].name, PL[L.b].name, P.why]}
		for id in P.vids:
			ex[id] = true
		sub.append(P)
		tot += P.tot
		fuel += P.fuel
		cost += -P.profit + ((250 + k.tons * 1.5) * price_k(PL[L.a].cid) if i else 0.0)
		if i and legs[i - 1].m != L.m:
			var x := hub_tax(k, L.a, L.m)
			if x:
				cost += x
				ht.append({"pid": L.a, "f": x})
		if L.m == k.mode:
			pay_k = P.payK if P.payK else 1.0
	var mi := -1
	for i in legs.size():
		if legs[i].m == k.mode:
			mi = i
			break
	var M: Dictionary = sub[mi] if mi >= 0 else sub[0]
	return {"ok": true, "chain": sub, "ht": ht, "t": M.t, "n": M.n, "lead": sub[0].lead, "tot": tot, "fuel": fuel, "payK": pay_k,
		"profit": k.pay * pay_k - cost, "late": tot > k.dlDays}


# ---------- dispatch (coDispatch) ----------
func co_dispatch(k: Dictionary, P: Dictionary, _silent: bool = false) -> bool:
	if not P.get("ok"):
		return false
	if P.has("chain"):
		_drop(CO.board, k)
		hub_tax_pay(P.ht)
		var plan := {"legs": k.legs.map(func(L): return {"a": L.a, "b": L.b, "m": L.m, "r": null})}
		lp_run_leg(k, plan, 0, day + k.dlDays)
		return true
	# a road trip of own vehicles buys its fuel: the hub fills the tanks before they leave, the stations on the
	# way and the service van are paid when the trip gets there
	var fr: Variant = fuel_plan(k, P, k.get("_fuel", []), k.get("how") == "mgr" or k.get("_fauto", false), k.get("_fuel0", false))
	if fr != null:
		var hc := 0.0
		for v in CO.veh:
			if P.vids.has(v.id):
				if at_own_hub(v):
					hc += (tank(P.t) - v_fl(v)) * hub_fuel_price(v.loc)
				v.fl = fr.fl1
		hc = JS.round_js(hc)
		CO.cash -= hc
		CO.m.fuel += hc
	else:
		CO.cash -= P.fuel
		if P.vids.is_empty():   # a partner carries this leg: its fee, not fuel
			CO.m.part = CO.m.get("part", 0) + P.fuel
		else:
			CO.m.fuel += P.fuel
	if P.get("toll", 0) > 0:
		CO.cash -= P.toll
		CO.m.toll = CO.m.get("toll", 0) + P.toll
	var lp: PackedFloat32Array = P.leadR.p
	var mp: PackedFloat32Array = P.main.p
	var path := PackedFloat32Array(lp)
	path.append_array(mp.slice(2))
	var j := {"id": k.id, "k": k, "mode": k.mode, "t": P.t, "n": P.n, "vids": P.vids, "payK": P.payK if P.get("payK") else 1.0, "p": path, "lead": P.lead,
		"len": P.main.len, "tl": P.tl, "tm": P.tm, "hs": P.hs, "cust": P.cust, "tot": P.tot, "t0": co_now(), "dl": day + k.dlDays, "dmg": 0.0,
		"lost": false, "hold": 0.0, "ev": []}
	if P.get("toll", 0) > 0:
		j.toll = P.toll
		j.ev.append("Платна траса: %s км, %s" % [Ui.grp(JS.round_js(P.tollL * D.KM)), Ui.usd(P.toll)])
	if P.get("banP", 0) > 0:
		j.ban = {"p": P.banP, "f": P.banF, "km": JS.round_js(P.banL * D.KM)}
	if k.mode == "road" or k.mode == "rail":
		var tot: float = j.lead + j.len
		var wl := 0.0
		for i in range(2, path.size(), 2):
			wl += JS.hypot(path[i] - path[i - 2], path[i + 1] - path[i - 1])
		var eco: float = tot / wl if wl > 0 else CO_DU
		var stops := []
		for c in gen.crossings(path, eco):
			stops.append({"s": c.s, "a": c.a, "b": c.b, "x": c.x, "z": c.z, "w": cp_wait(c.b, k.mode)})
		if fr != null:   # the filling stations on the way and where the fuel runs out
			for e in fr.ev:
				stops.append({"s": e.s, "w": e.w, "fuel": e})
			stops.sort_custom(func(a, b): return a.s < b.s)
			j.fuel = {"fl0": fr.fl0, "fl1": fr.fl1, "need": fr.need, "cap": tank(P.t), "fills": fr.ev.filter(func(e): return e.kind == "fill").size(), "dry": fr.dry}
			if fr.dry:
				j.ev.append("Пального не вистачить до кінця маршруту: в дорозі доведеться викликати сервіс дозаправки")
		j.stops = stops
		if stops.size():
			var W := 0.0
			for q in stops:
				W += q.w
			j.tot = j.tl + j.hs + j.tm + j.hs + W
			j.cust = 0.0
	for v in CO.veh:
		if P.vids.has(v.id) and v.st == "trip":
			var rj: Variant = _ret_job(v)
			if rj != null:
				_drop(CO.jobs, rj)   # a truck on its way home turns to the new order
	for v in CO.veh:
		if P.vids.has(v.id):
			v.st = "trip"
			v.job = j.id
			v.idle0 = null
	CO.jobs.append(j)
	_drop(CO.board, k)
	if k.mode == "sea" and PL[k.from].land != PL[k.to].land:
		CO.flags.ocean = 1
	return true


# ---------- chains: legs run one after another (lpRunLeg, lpFee, lpUnlocked) ----------
func lp_unlocked(m: String) -> bool:
	for t in D.VT:
		if D.VT[t].mode == m and D.VT[t].tier <= CO.tier:
			return true
	return false


## a partner carrier's price: market rate for a hand-made multi-drop leg, a share of the order otherwise
func lp_fee(k: Dictionary, r: Dictionary, m: String, tons: float, cid: int) -> float:
	if k.get("multi"):
		return JS.round_js(({"road": 600, "rail": 5000, "sea": 20000, "air": 15000}[m] * .25 + {"road": 150, "rail": 22, "sea": 9, "air": 260}[m] * r.len * JS.pow(tons, .85)) * cargo_i[k.cg].k * price_k(cid) * .5)
	var kl: float = k.len if k.get("len") else r.len
	return JS.round_js(k.pay * .55 * minf(1.4, r.len / maxf(.05, kl)) + {"road": 150, "rail": 900, "sea": 4000, "air": 3000}[m] * price_k(cid))


## plan: {legs: [{a, b, m, r (a drawn route or null), tons?, pay?, dl?}], veh0?, ctry?}
func lp_run_leg(k: Dictionary, plan: Dictionary, i: int, dl: float) -> void:
	if i == 0 and plan.get("t00") == null:
		plan.t00 = co_now()   # a chain keeps the moment the order was accepted (08v)
	var L: Dictionary = plan.legs[i]
	var kk := k.duplicate()
	kk.multi = null
	kk.legs = null
	kk.cons = null
	if plan.get("cons"):   # a consolidated trip: one pinned vehicle carries everything
		kk._veh = plan.veh
		kk._one = true
		kk._vol = L.vol
	elif plan.get("vehs", {}).has(i):   # the multimodal mode: the vehicle the player chose for this leg
		kk._veh = plan.vehs[i]
	elif i == 0 and plan.get("veh0") != null:
		kk._veh = plan.veh0
	kk.from = L.a
	kk.to = L.b
	kk.mode = L.m
	kk.minR = 0
	kk.id = k.id
	kk.tons = L.tons if L.get("tons") else k.tons
	kk.pay = L.pay if L.get("pay") != null else k.pay
	kk._fuel = L.get("fuel", [])
	kk._fuel0 = L.get("fuel0", false)
	var P: Variant = null
	if lp_unlocked(L.m):
		P = lp_with(L.m + str(L.a) + ":" + str(L.b), L.get("r"), func(): return co_plan(kk))
	if P == null or not P.ok:
		var r: Variant = L.get("r") if L.get("r") != null else co_route(L.m, L.a, L.b)
		if r == null:
			co_news("bad", "", "Ділянку не пройти: %s → %s" % [PL[L.a].name, PL[L.b].name])
			return
		var t := "truck"
		for x in D.VT:
			if D.VT[x].mode == L.m and not D.VT[x].get("loc", 0):
				t = x
				break
		var T: Dictionary = D.VT[t]
		var tm: float = r.len / (T.spd * spd_k())
		var hs: float = D.HAND[L.m] * hand_k()
		var fee := lp_fee(k, r, L.m, L.tons if L.get("tons") else k.tons, PL[L.a].cid)
		P = {"ok": true, "t": t, "n": 1, "vids": [], "lead": 0.0, "leadR": {"p": PackedFloat32Array([r.p[0], r.p[1]]), "len": 0.0}, "main": r, "tl": 0.0, "tm": tm,
			"hs": hs, "cust": 0.0, "tot": hs + tm + hs, "fuel": fee, "profit": 0.0, "late": false}
	if i > 0 and not plan.get("cons"):
		var f := JS.round_js((250 + k.tons * 1.5) * price_k(PL[L.a].cid))
		CO.cash -= f
		CO.m.other += f
	co_dispatch(kk, P, true)
	if plan.get("vehs", {}).has(i):   # it leaves now (or a partner took the leg): no longer kept for it
		for v in CO.veh:
			if v.id == plan.vehs[i] and v.get("resv") == k.id:
				v.resv = null
	for j in CO.jobs:
		if is_same(j.k, kk):
			j.lp = {"plan": plan, "i": i, "k0": k}
			j.dl = L.dl if L.get("dl") else dl
			if i > 0:
				j.cont = false
			return


# ---------- multi-drop flights: one plane, drops in several countries, each with its own deadline (08r) ----------
## all orderings of a (perms of 08r-multi.js, in the same order)
static func _perms(a: Array) -> Array:
	if a.size() < 2:
		return [a]
	var out := []
	for i in a.size():
		var rest := []
		for j in a.size():
			if j != i:
				rest.append(a[j])
		for r in _perms(rest):
			out.append([a[i]] + r)
	return out


func lp_make_multi(k: Dictionary) -> Variant:
	var A: Dictionary = PL[k.from]
	if not A.air:
		return null
	var Ts := []
	for t in D.VT:
		var T: Dictionary = D.VT[t]
		if T.mode == "air" and T.tier <= CO.tier and not T.get("loc", 0):
			Ts.append(T)
	_stable_sort(Ts, func(a, b): return b.cap - a.cap)
	if Ts.is_empty():
		return null
	var T: Dictionary = Ts[0]
	var used := {A.cid: true}
	var drops := []
	var B: Dictionary = PL[k.to]
	if B.air and not used.has(B.cid):
		drops.append(B)
		used[B.cid] = true
	var cand: Array = PL.filter(func(p): return p.air and p.id != A.id and not used.has(p.cid) and co_scope(p) and not in_conf(p.cid) and JS.hypot(p.x - A.x, p.z - A.z) * CO_DU > .35)
	var want := 4 if chance(.5) else 3
	while drops.size() < want and cand.size():
		var p: Dictionary = cand.pop_at(int(floor(R.next() * cand.size())))
		if used.has(p.cid):
			continue
		if co_route("air", A.id, p.id) == null:
			continue
		drops.append(p)
		used[p.cid] = true
	if drops.size() < 3:
		return null
	var PT: Dictionary = T
	for t in D.VT:
		if D.VT[t].mode == "air" and D.VT[t].tier <= 7 and not D.VT[t].get("loc", 0):
			PT = D.VT[t]
			break
	var sp: float = minf(T.spd, PT.spd) * spd_k()
	var hd: float = D.HAND.air * hand_k()
	var ul := hd * .5
	var lt := func(a: Dictionary, b: Dictionary) -> float:
		var r: Variant = co_route("air", a.id, b.id)
		return r.len / sp if r != null else 1e9
	var eta := func(ord: Array) -> Array:
		var t := 0.0
		var prev: Dictionary = A
		var out := []
		for i in ord.size():
			t += lt.call(prev, ord[i]) + hd * (1 if i else 2)
			out.append(t)
			t += ul
			prev = ord[i]
		return out
	var all := _perms(drops)
	var best: Array = all[0]
	var bt := 1e9
	for o in all:
		var e: Array = eta.call(o)
		if e.back() < bt:
			bt = e.back()
			best = o
	var eB: Array = eta.call(best)
	var dl := {}
	for i in best.size():
		dl[best[i].id] = JS.fixed1(eB[i] * rnd(1.06, 1.25) + .08)
	# one drop is critical: it must go early, even if it is not the nearest
	var crit_id := -1
	if chance(.75):
		var c: Dictionary = best[rint(1, best.size() - 1)]
		dl[c.id] = JS.fixed1((2 * hd + lt.call(A, c)) * rnd(1.08, 1.2) + .05)
		crit_id = c.id
		var b2: Variant = null
		var t2 := 1e9
		for o in all:
			if not is_same(o[0], c):
				continue
			var e: Array = eta.call(o)
			if e.back() < t2:
				t2 = e.back()
				b2 = o
		var e2: Array = eta.call(b2)
		for i in b2.size():
			if not is_same(b2[i], c):
				dl[b2[i].id] = maxf(dl[b2[i].id], JS.fixed1(e2[i] * rnd(1.04, 1.15) + .05))
	var cg: Dictionary = cargo_i[k.cg]
	var tons := minf(k.tons, T.cap * .9)
	var sh := []
	for d in drops:
		sh.append(.5 + R.next())
	var ss := 0.0
	for x in sh:
		ss += x
	var multi := []
	for i in drops.size():
		var d: Dictionary = drops[i]
		var tn := maxf(.2, JS.fixed1(tons * sh[i] / ss))
		var r: Dictionary = co_route("air", A.id, d.id)
		var crit: bool = d.id == crit_id
		multi.append({"to": d.id, "tons": tn, "dl": dl[d.id], "crit": crit,
			"pay": JS.round_js((6000 + 260 * r.len * JS.pow(tn, .85)) * cg.k * price_k(d.cid) * (1.35 if crit else 1.0) * rnd(.95, 1.1) * 1.15) * fast_k()})
	var mk := k.duplicate()
	mk.to = best.back().id
	var tt := 0.0
	var pp := 0.0
	var dm := 0.0
	for d in multi:
		tt += d.tons
		pp += d.pay
		dm = maxf(dm, d.dl)
	mk.tons = JS.fixed1(tt)
	mk.pay = pp
	mk.dlDays = dm
	mk.multi = multi
	mk.minR = 0
	return mk


## an order of a consolidated trip is paid at its own drop, against its own deadline (consPay)
func cons_pay(j: Dictionary, o: Dictionary) -> void:
	if o.get("done"):
		return
	o.done = 1
	var cg: Dictionary = cargo_i[o.cg]
	var late := maxf(0, co_now() - o.dlA)
	if j.lost or j.get("back"):
		CO.rating = JS.clamp_js(CO.rating - .08, 1, 5)
		co_news("bad", "truck", "%s: «%s» до %s не доставлено" % [CO.name, cg.n.to_lower(), PL[o.to].name])
		return
	var pay := JS.round_js(o.pay * (j.payK if j.get("payK") else 1.0) * (maxf(.35, 1 - late * .12) if late > 0 else 1.0) * (1 - minf(.8, j.get("dmg", 0))))
	CO.cash += pay
	CO.m[rev_key(o)] += pay
	CO.cdel += 1
	CO.deliv += 1
	CO.tons += o.tons
	var s := 2.0 if late > 2 else (3.2 if late > 0 else (3.8 if j.dmg > .05 else 5.0))
	var w := minf(.05, .01 + JS.log10(1 + pay) * .005)
	CO.rating = JS.clamp_js(CO.rating + (s - CO.rating) * w, 1, 5)
	var xp := int(JS.round_js(co_xp(j, o, late) * 1.25))   # planning a shared trip teaches more
	CO.xp = CO.get("xp", 0) + xp * (5.0 if CO.get("fast") else 1.0)
	var tone := "warn" if late > 0 else "good"
	co_news(tone, "truck", "%s: %s доставлено в %s (збірний рейс)" % [CO.name, cg.n.to_lower(), PL[o.to].name])
	_last({"d": date.duplicate(), "from": o.from, "to": o.to, "cg": o.cg, "pay": pay, "tone": tone, "mode": "road"})
	j.ev.append("Доставлено в %s: %d" % [PL[o.to].name, int(pay)])


## the pay for one drop of a multi-drop flight, on its own deadline (lpDropPay)
func lp_drop_pay(j: Dictionary, d: Dictionary) -> void:
	var late := maxf(0, day - d.dlA)
	var pay: float = 0.0 if j.lost else d.pay * (maxf(.35, 1 - late * .12) if late > 0 else 1.0) * (1 - minf(.8, j.get("dmg", 0)))
	pay = JS.round_js(pay)
	CO.cash += pay
	CO.m.contract += pay
	if not j.lost:
		CO.cdel += 1
		CO.deliv += 1
		CO.tons += d.tons
	var s := 2.0 if late > 2 else (3.2 if late > 0 else 5.0)
	CO.rating = JS.clamp_js(CO.rating + (s - CO.rating) * .012, 1, 5)
	var tone := "warn" if late > 0 else "good"
	co_news(tone, "plane", "%s: збірний рейс — %s т доставлено в %s" % [CO.name, d.tons, PL[d.to].name])
	_last({"d": date.duplicate(), "from": j.lp.k0.from, "to": d.to, "cg": j.k.cg, "pay": pay, "tone": tone, "mode": "air"})


# ---------- the dispatcher (coAuto) ----------
func co_auto() -> void:
	var st := {"stage": "auto0"}
	_day_run(st, "returns", 1 << 60)


## the dispatcher, first step: the board by pay, the best first
func _auto0(st: Dictionary) -> void:
	st.stage = "returns"
	if not CO.auto or not CO.mgr.has("cto") or CO.strike > day:
		return
	var L: Array = CO.board.duplicate()
	_stable_sort(L, func(a, b): return b.pay - a.pay)
	st.L = L
	st.n = 0
	st.sk = msk("cto")
	st.pre = {}
	st.stage = "auto"


## the dispatcher looks at one order; false when it has sent enough or seen them all
func _auto1(st: Dictionary) -> bool:
	var L: Array = st.L
	if st.n >= 4 or L.is_empty():
		if st.n:
			co_news("", "cpu", "Диспетчерська %s відправила %d %s" % [CO.name, st.n, "рейс" if st.n == 1 else "рейси"])
		return false
	var k: Dictionary = L.pop_front()
	var sk: float = st.sk
	Perf.begin("day.auto_plan")
	var P := co_plan(k)
	Perf.end("day.auto_plan")
	var guess: float = P.get("profit", NAN) * (1 + (R.next() - .5) * (1 - sk) * .9)   # a weak dispatcher misjudges orders
	if P.ok and (not P.late and guess > k.pay * .15):
		var extra := JS.round_js(P.fuel * (1 - sk) * .45)   # and plans longer, costlier routes
		CO.cash -= extra
		CO.m.fuel += extra
		k.how = "mgr"
		Perf.begin("day.auto_disp")
		co_dispatch(k, P, true)
		Perf.end("day.auto_disp")
		_plan_free_dirty = true
		st.n += 1
	return true


# ---------- trip state (driveAt, segW, coJobState, coJobState0) ----------
func drive_at(j: Dictionary, e: float, s0: float, s1: float, T: float) -> Dictionary:
	var st := []
	for q in j.get("stops", []):
		if q.s >= s0 and q.s < s1:
			st.append(q)
	if st.is_empty():
		return {"s": s0 + (e / T if T > 0 else 1.0) * (s1 - s0)}
	var v := (s1 - s0) / T if T > 0 else 1e9
	var pos := s0
	for q in st:
		var t: float = (q.s - pos) / v
		if e < t:
			return {"s": pos + e * v}
		e -= t
		pos = q.s
		if e < q.w:
			return {"s": pos, "wait": q}
		e -= q.w
	return {"s": minf(s1, pos + e * v)}


func seg_w(j: Dictionary, s0: float, s1: float) -> float:
	var a := 0.0
	for q in j.get("stops", []):
		if q.s >= s0 and q.s < s1:
			a += q.w
	return a


func co_job_state(j: Dictionary, e: float) -> Dictionary:
	var inc: Variant = null
	if j.get("pz"):
		var sub := 0.0
		for p in j.pz:
			if e >= p.e + p.w:
				sub += p.w
			elif e >= p.e:
				inc = p
				sub += e - p.e
				break
			else:
				break
		e -= sub
	var drg: Variant = null
	if j.get("drag"):
		for d in j.drag:
			if e > d.e0:
				if e < d.e1:
					drg = d
				e -= (minf(e, d.e1) - d.e0) * (1 - d.f)
	var st := co_job_state0(j, e)
	if inc != null:
		st.ph = inc.ph
		st.inc = inc
	elif drg != null and st.seg >= 0:
		st.ph = drg.ph
	elif j.get("gps") and co_now() < j.gps.until:
		st.ph = "Втрачено сигнал GPS: остання відома позиція"
	elif j.get("back") and st.seg >= 0:
		st.ph = "Везе вантаж назад відправнику"
	return st


func _cp_ph(q: Dictionary) -> String:
	if q.has("fuel"):
		return ("Заправка: %s" % fst_name(q.fuel.st)) if q.fuel.kind == "fill" else "Пальне скінчилося: чекає на сервіс дозаправки"
	return "Пропускний пункт %s → %s: очікування" % [states[q.a].name, states[q.b].name]


func co_job_state0(j: Dictionary, e: float) -> Dictionary:
	var h0: float = 0.0 if j.get("cont") else j.hs
	if j.get("stops") and not j.get("ret"):
		var tl: float = j.tl + seg_w(j, 0, j.lead)
		var tm: float = j.tm + seg_w(j, j.lead, j.lead + j.len + 1e-9)
		if e < tl:
			var d := drive_at(j, e, 0, j.lead, j.tl)
			var wt: Variant = d.get("wait")
			return {"s": d.s, "w": wt, "seg": -1 if wt != null else 0, "f": d.s / j.lead if j.lead > 0 else 1.0,
				"ph": _cp_ph(wt) if wt != null else "Порожній перегін до відвантаження"}
		e -= tl
		if e < h0:
			return {"s": j.lead, "seg": -1, "ph": "Завантаження"}
		e -= h0
		if e < tm:
			var d := drive_at(j, e, j.lead, j.lead + j.len + 1e-9, j.tm)
			var wt: Variant = d.get("wait")
			return {"s": d.s, "w": wt, "seg": -1 if wt != null else 1, "f": (d.s - j.lead) / (j.len if j.len else 1.0),
				"ph": _cp_ph(wt) if wt != null else ("Захоплено" if j.hold > 0 else "У дорозі з вантажем")}
		return {"s": j.lead + j.len, "seg": -1, "ph": "Розвантаження"}
	if j.get("ret"):
		var f := JS.clamp_js(e / j.tm, 0, 1)
		return {"s": f * j.len, "seg": 1, "f": f, "ph": "Повертається в хаб без вантажу"}
	if e < j.tl:
		return {"s": e / j.tl * j.lead if j.tl > 0 else 0.0, "seg": 0, "f": e / j.tl if j.tl > 0 else 1.0, "ph": "Порожній перегін до відвантаження"}
	e -= j.tl
	if e < h0:
		return {"s": j.lead, "seg": -1, "ph": "Завантаження"}
	e -= h0
	if e < j.tm:
		return {"s": j.lead + e / j.tm * j.len, "seg": 1, "f": e / j.tm, "ph": "Захоплено" if j.hold > 0 else "У дорозі з вантажем"}
	e -= j.tm
	if e < j.cust:
		return {"s": j.lead + j.len, "seg": -1, "ph": "Митне оформлення"}
	return {"s": j.lead + j.len, "seg": -1, "ph": "Розвантаження"}


# ---------- delivery (coComplete, coXP) ----------
func co_xp(j: Dictionary, k: Dictionary, late: float) -> int:
	var nl: int = j.lp.plan.legs.size() if j.get("lp") else 1
	var mgr: bool = k.get("how") == "mgr"
	var x := (10 + 6 * (nl - 1) + 4 * JS.log2(1 + k.pay / 2000)) * (.5 if late > 0 else 1.0) * (.6 if j.dmg > .05 else 1.0)
	if mgr:
		x *= .08
	return int(maxf(0 if mgr else 1, JS.round_js(x)))


func _last(e: Dictionary) -> void:
	CO.last.push_front(e)
	if CO.last.size() > 30:
		CO.last.pop_back()


# ---------- a filling station on the way, or the service van where the fuel ran out ----------
func fuel_arrive(j: Dictionary, e: Dictionary) -> void:
	var c: float = e.c * j.n
	CO.cash -= c
	if e.kind == "fill":
		CO.m.fuel += c
		j.ev.append("Заправка %s: %s л · %s" % [fst_name(e.st), Ui.grp(JS.round_js(e.l * j.n)), Ui.usd(c)])
	else:
		CO.m.other += c
		j.ev.append("Пальне скінчилося: сервіс дозаправки привіз %s л · %s, простій %s" % [Ui.grp(JS.round_js(e.l * j.n)), Ui.usd(c), Ui.days(e.w)])
		co_news("warn", "", "%s: у %s скінчилося пальне в дорозі — викликано сервіс дозаправки" % [CO.name, D.VT[j.t].n.to_lower()])


## the stations and service calls up to a point of the way (route units), each once
func fuel_settle(j: Dictionary, s: float) -> void:
	for q in j.get("stops", []):
		if q.has("fuel") and not q.get("fh") and q.s <= s + 1e-6:
			q.fh = 1
			fuel_arrive(j, q.fuel)


func co_complete(j: Dictionary) -> void:
	if j.has("fuel"):
		fuel_settle(j, 1e9)
	# a chain of the multimodal mode that ends here (delivered, or turned back): its vehicles kept for the
	# legs that will not run are free again
	if j.get("lp") and j.lp.plan.get("vehs") and (j.lp.i >= j.lp.plan.legs.size() - 1 or j.get("back") or j.get("cx0") or j.lost):
		for v in CO.veh:
			if v.get("resv") == j.lp.k0.id and v.st == "idle":
				v.resv = null
	if j.get("cons"):
		push_error("Sim: the old single-trip consolidated orders are not used any more")
	# a consolidated trip (the wrapper of 08v-cons.js): the last leg pays its drops and frees the pinned vehicle;
	# an aborted trip settles every drop left
	var pl: Variant = j.lp.plan if j.get("lp") else null
	if pl != null and pl.get("cons") and not j.get("ret"):
		var last: bool = j.lp.i == pl.legs.size() - 1
		if j.get("back") or j.get("cx0") or j.lost:
			for v in CO.veh:
				if v.get("resv") == j.lp.k0.id:
					v.resv = null
			for L in pl.legs.slice(j.lp.i):
				for d in L.get("drops", []):
					cons_pay(j, d)
		if last or j.get("back") or j.get("cx0"):
			var L: Dictionary = pl.legs[j.lp.i]
			if not L.get("paid"):
				L.paid = 1
				for d in L.get("drops", []):
					cons_pay(j, d)
			_drop(CO.jobs, j)
			for v in CO.veh:
				if j.vids.has(v.id):
					v.st = "idle"
					v.job = null
					v.loc = j.k.from if j.get("back") else L.b
					v.idle0 = null if hub_at(v.loc) != null else co_now()
					v.km += (j.lead + j.len) * D.KM
					v.resv = null
			for v in CO.veh:
				if v.get("resv") == j.lp.k0.id:
					v.resv = null
			return
	# a leg of a chain: the cargo is handed over and the next leg starts (the wrapper of 08q-planner.js)
	if j.get("lp") and j.lp.i < j.lp.plan.legs.size() - 1 and not j.get("back") and not j.get("cx0"):
		_drop(CO.jobs, j)
		var L: Dictionary = j.lp.plan.legs[j.lp.i]
		if L.get("drop") and not L.get("paid"):
			L.paid = 1
			lp_drop_pay(j, L.drop)
		if L.get("drops") and not L.get("paid"):
			L.paid = 1
			for dd in L.drops:
				cons_pay(j, dd)
		for v in CO.veh:
			if j.vids.has(v.id):
				v.st = "idle"
				v.job = null
				v.loc = L.b
				v.idle0 = null if hub_at(L.b) != null else co_now()
		co_news("", "", "Перевантаження в %s: «%s» їде далі" % [PL[L.b].name, cargo_i[j.k.cg].n.to_lower()])
		var d: float = j.dmg
		var lost: bool = j.lost
		var ev: Array = j.ev
		lp_run_leg(j.lp.k0, j.lp.plan, j.lp.i + 1, j.dl)
		for n in CO.jobs:
			if n.get("lp") and is_same(n.lp.k0, j.lp.k0):
				n.dmg = d
				n.lost = lost
				n.ev = ev + n.ev
				break
		return
	if j.get("ret"):
		_drop(CO.jobs, j)
		for v in CO.veh:
			if j.vids.has(v.id):
				v.st = "idle"
				v.job = null
				v.loc = j.k.to
				v.km += j.len * D.KM
				v.idle0 = null
		return
	if j.get("back") or j.get("cx0"):
		_drop(CO.jobs, j)
		var at: int = j.k.from
		for v in CO.veh:
			if j.vids.has(v.id):
				v.st = "idle"
				v.job = null
				v.loc = at
				v.idle0 = null if hub_at(at) != null else co_now()
				v.km += j.get("len", 0) * D.KM
		if j.get("back"):
			co_news("warn", "", "%s: вантаж «%s» повернено відправнику в %s" % [CO.name, cargo_i[j.k.cg].n.to_lower(), PL[at].name])
			_last({"d": date.duplicate(), "from": j.k.from, "to": j.k.to, "cg": j.k.cg, "pay": j.get("comp", 0), "tone": "warn", "mode": j.mode})
		return
	_drop(CO.jobs, j)
	var k: Dictionary = j.k
	var cg: Dictionary = cargo_i[k.cg]
	var late := maxf(0, day - j.dl)
	var pay: float = k.pay * (j.payK if j.get("payK") else 1.0)
	if late > 0:
		pay *= maxf(.35, 1 - late * .12)
	var value: float = k.tons * cg.val
	var claim := 0.0
	if j.lost:
		pay = 0
		claim = value * .6
	elif j.dmg > 0:
		claim = minf(value * minf(1, j.dmg) * .8, k.pay * 3 + 1500)
		pay *= 1 - minf(.8, j.dmg)
		if j.dmg > .08:
			CO.rating = JS.clamp_js(CO.rating - minf(.3, j.dmg * .6), 1, 5)
	var covered := claim * .8 if CO.ins else 0.0
	CO.cash += pay - claim + covered
	CO.m[rev_key(k)] += pay
	CO.m.claims += claim - covered
	var s := 1.0 if j.lost else (1.6 if j.dmg > .3 else (2.0 if late > 2 else (3.2 if late > 0 else (3.8 if j.dmg > 0 else 5.0))))
	var w := minf(.05, .01 + JS.log10(1 + k.pay) * .005)
	CO.rating = JS.clamp_js(CO.rating + (s - CO.rating) * w, 1, 5)
	var wear: float = {"road": 1.6, "rail": .5, "sea": .25, "air": .12}[j.mode] * [1.4, 1.0, .65][CO.maint]
	for v in CO.veh:
		if j.vids.has(v.id):
			v.st = "idle"
			v.job = null
			v.loc = k.to
			v.idle0 = null if hub_at(k.to) != null else co_now()
			v.km += (j.lead + j.len) * D.KM
			v.cond = maxf(0, v.cond - (j.lead + j.len) * wear)
	if not j.lost:
		CO.cdel += 1
		CO.deliv += 1
		CO.tons += k.tons
		var xp := co_xp(j, k, late)
		CO.xp = CO.get("xp", 0) + xp * (5.0 if CO.get("fast") else 1.0)
		j.xp = xp
	var tone := "bad" if j.lost else ("warn" if late > 0 or j.dmg > .05 else "good")
	co_news(tone, "", "%s: %s доставлено в %s" % [CO.name, cg.n.to_lower(), PL[k.to].name])
	_last({"d": date.duplicate(), "from": k.from, "to": k.to, "cg": k.cg, "pay": pay - claim + covered, "tone": tone, "mode": j.mode})


# ---------- returns to a hub (coReturns + the home-hub wrapper of 08w) ----------
func _ret_trip(v: Dictionary, to: int, r: Dictionary) -> void:
	var T: Dictionary = D.VT[v.t]
	var fuel: float = fuel_cost(v.t, r.len, 0.0)   # back home empty
	var fl := {}
	if D.TANK.has(v.t):   # a truck fills up on the way where it must (the driver's choice), at those stations' prices
		var f0: float = v_fl_now(v)
		var hc: float = (tank(v.t) - v_fl(v)) * hub_fuel_price(v.loc) if at_own_hub(v) else 0.0
		var fr := fuel_run(v.t, r.p, 0.0, r.len, 0.0, f0, [], true)
		fuel = JS.round_js(fr.cost + hc)
		v.fl = fr.fl1
		fl = {"fl0": f0, "fl1": fr.fl1}
	CO.cash -= fuel
	CO.m.fuel += fuel
	var tm: float = r.len / (T.spd * spd_k())
	var j := {"id": CO.uid, "ret": true, "k": {"id": 0, "from": v.loc, "to": to, "cg": "parcel", "tons": 0, "pay": 0, "dlDays": 1e3, "mode": T.mode, "risk": 0},
		"mode": T.mode, "t": v.t, "n": 1, "vids": [v.id], "p": r.p, "lead": 0.0, "len": r.len, "tl": 0.0, "tm": tm, "hs": 0.0, "cust": 0.0, "tot": tm,
		"t0": co_now(), "dl": day + 1e3, "dmg": 0.0, "lost": false, "hold": 0.0, "ev": []}
	j.merge(fl)
	CO.uid += 1
	v.st = "trip"
	v.job = j.id
	v.idle0 = null
	CO.jobs.append(j)


func co_returns() -> void:
	# the hubs by city and the vehicles standing in every city, counted once (hub_at / hub_veh_n for each
	# vehicle scanned the hubs and the whole fleet: a large fleet made the day stutter); kept up to date below
	var hubp := {}
	for h in CO.get("hubs", []):
		if not hubp.has(h.pid):
			hubp[h.pid] = h
	var cnt := {}
	for v in CO.veh:
		if v.st != "trip":
			cnt[v.loc] = cnt.get(v.loc, 0) + 1
	# a vehicle with a home hub goes there, not to the nearest one
	for v in CO.veh:
		if v.get("home") == null or v.st != "idle" or v.loc == v.home or hubp.has(v.loc):
			continue
		var h: Variant = hubp.get(v.home)
		if h == null:
			v.home = null
			continue
		if v.get("idle0") == null or co_now() - v.idle0 < 1:
			continue
		var r: Variant = co_route(D.VT[v.t].mode, v.loc, v.home)
		if r == null or cnt.get(v.home, 0) >= hub_veh_cap(h):
			continue
		_ret_trip(v, v.home, r)
		cnt[v.loc] -= 1
	var memo := {}
	var now := co_now()
	for v in CO.veh:
		var T: Dictionary = D.VT[v.t]
		if v.st != "idle" or T.mode == "local":
			v.idle0 = null
			continue
		if hubp.has(v.loc):
			v.idle0 = null
			continue
		if v.get("idle0") == null:
			v.idle0 = now
			continue
		if now - v.idle0 < 1:
			continue   # a day in the unloading city waiting for a new order
		# the nearest hub with room, once per city and mode: the hubs' counts do not change in this pass (only
		# the cities the vehicles leave are counted down), so every vehicle there would find the same one
		var mk: String = T.mode + str(v.loc)
		var best: Variant = null
		if memo.has(mk):
			best = memo[mk]
		else:
			var bl := 1e9
			for h in CO.hubs:
				if not mode_ok(T.mode, PL[h.pid]) or cnt.get(h.pid, 0) >= hub_veh_cap(h):
					continue
				var r: Variant = co_route(T.mode, v.loc, h.pid)
				if r != null and r.len < bl:
					bl = r.len
					best = {"h": h, "r": r}
			memo[mk] = best
		if best == null:
			v.idle0 = co_now() + 30
			continue
		_ret_trip(v, best.h.pid, best.r)
		cnt[v.loc] -= 1


# ---------- per frame: trips finish mid-day (coFrame) ----------
## fr: the fraction of the current day that has passed (0…1)
func co_frame(fr: float) -> void:
	CO.lastFr = fr
	var T := day + fr
	_inc_frame(T)
	var done := 0
	for j in CO.jobs.duplicate():
		if j.hold <= 0 and T - j.t0 >= j.tot:
			co_complete(j)
			done += 1
	if done:
		co_returns()


# ---------- the day of the company: upkeep and morale (coLocal without the city deliveries: the game has
# no local delivery market any more, no city revenue, no couriers) ----------
func co_local() -> void:
	# wear & upkeep
	var up := 0.0
	for v in CO.veh:
		var T: Dictionary = D.VT[v.t]
		up += T.up * [.8, 1.0, 1.35][CO.maint]
	CO.cash -= up
	CO.m.upkeep += up
	# morale
	var mt := JS.clamp_js(52 + (CO.wageLv - 1) * 130 + msk("hro") * 16 - (12 if CO.cash < 0 else 0) + (6 if CO.founder else 0), 5, 98)
	CO.morale += (mt - CO.morale) * .04


# ---------- the order board (coBoardDay) ----------
## what an order's generation reads from the whole fleet, counted once for the day's new orders (the fleet
## does not change while the board fills; the sums in the same order give the same numbers)
var _gen_pre := {}


func _gen_wait() -> Dictionary:
	var waitAt := {}
	for v in CO.veh:
		if v.st == "idle" and v.get("idle0") != null and hub_at(v.loc) == null:
			waitAt[v.loc] = true
	return waitAt


func _gen_sum(field: String) -> float:
	var x := 0.0
	for v in CO.veh:
		if D.VT[v.t].mode == "road":
			x += D.VT[v.t].get(field, 0)
	return x


func co_board_day() -> void:
	var st := {"stage": "board0"}
	_day_run(st, "auto0", 1 << 60)


## the board of the day, first step: what every order's generation reads from the fleet, the old orders gone
func _board0(st: Dictionary) -> void:
	Perf.begin("day.gen_pre")
	# the road fleet's capacity, volume and the largest truck in one pass (the sums in fleet order)
	var own := 0.0
	var ov := 0.0
	var mx := -INF
	for v in CO.veh:
		var T: Dictionary = D.VT[v.t]
		if T.mode == "road":
			own += T.get("cap", 0)
			ov += T.get("vol", 0)
			mx = maxf(mx, T.cap)
	_gen_pre = {"wait": _gen_wait(), "own": own, "ov": ov}
	_gen_pre.rlim = mx * 8 if mx > -INF else road_lim()
	Perf.end("day.gen_pre")
	CO.board = CO.board.filter(func(k): return k.exp > day)
	st.mx = co_board_max()
	st.i = 0
	st.a = -1
	st.stage = "pool" if board_cnt() < st.mx else "board"


## the cities orders come from, counted once for the day (no randomness in it: the same as counting it at the
## first order)
func _board_pool() -> void:
	Perf.begin("day.g_pool")
	_gen_pre.pool = _gen_pool()
	Perf.end("day.g_pool")


## a step of the board: a new attempt at an order (up to five tries, one try a step); false when the board is
## full or the attempts are spent
func _board1(st: Dictionary) -> bool:
	if st.a < 0:   # a new attempt
		var mx: int = st.mx
		if not (st.i < maxi(3, int(ceil(mx / 5.0))) and board_cnt() < mx):
			_gen_pre = {}
			return false
		st.i += 1
		if not chance(.65):
			return true
		st.a = 0
	Perf.begin("day.gen")
	var k: Variant = co_gen()
	Perf.end("day.gen")
	st.a += 1
	if k != null:
		CO.board.append(k)
		st.a = -1
	elif st.a >= 5:
		st.a = -1
	return true


# ---------- world prices, permits (08g) ----------
func biz_prices() -> void:
	if not CO.get("parts", 0):
		CO.parts = 1.0
	var conf: int = CO.conf.size()
	var cls: Array = CO.get("cls", [])
	var sanc := 0
	var cty := 0
	for c in cls:
		var why: String = c.why.to_lower()
		if why.contains("санкц") or why.contains("торговельна"):
			sanc += 1
		if c.kind == "cty":
			cty += 1
	var hur := 0
	for w in CO.get("wx", []):
		if w.k == "hur":
			hur += 1
	var fT := 1 + .1 * conf + .04 * sanc + .03 * cty + .03 * hur
	var pT := 1 + .07 * conf + .08 * sanc + .03 * cty
	CO.fuel = JS.clamp_js(CO.fuel + (fT - CO.fuel) * .015 + CO.fuel * rnd(-.006, .006), .6, 2.2)
	CO.parts = JS.clamp_js(CO.parts + (pT - CO.parts) * .015 + CO.parts * rnd(-.004, .004), .7, 2)


func perm_fee(id: String) -> float:
	var p: Dictionary = perm_i[id]
	return JS.round_js(p.fee * (.55 + .45 * price_k(hq_p().cid)) * (1 + .05 * CO.conf.size()) / 100) * 100


func perm_day() -> void:
	if not CO.has("perm"):
		return
	for id in CO.perm:
		var P: Dictionary = CO.perm[id]
		var p: Dictionary = perm_i[id]
		var left := JS.round_js(P.until - day)
		if left == 30 and not P.get("warn"):
			P.warn = 1
			co_news("warn", "doc", "Через 30 днів спливає ліцензія «%s»" % p.n)
		if P.until <= day and not P.get("gone"):
			var f := perm_fee(id)
			if P.auto and CO.cash >= f:
				CO.cash -= f
				CO.m.other += f
				P.until += 365
				P.warn = 0
				co_news("good", "doc", "Ліцензію «%s» продовжено ще на рік" % p.n)
			else:
				P.gone = 1
				co_news("bad", "doc", "Ліцензія «%s» сплила: такі вантажі більше не можна брати" % p.n)
		if P.until > day:
			P.gone = 0


func biz_month() -> void:
	if has_u("shop"):
		var c: float = D.UPG.filter(func(u): return u.id == "shop")[0].mo
		CO.cash -= c
		CO.m.upkeep += c
	if chance(.07):
		var E := [["Дефіцит мікрочипів: запчастини й електроніка для техніки подорожчали", rnd(1.12, 1.3)], ["Нові мита на імпортні запчастини", rnd(1.08, 1.15)],
			["Обвал цін на сталь: запчастини подешевшали", rnd(.85, .93)]]
		var e: Array = pick(E)
		CO.parts = JS.clamp_js(CO.get("parts", 1) * e[1], .7, 2)
		co_news("bad" if e[1] > 1 else "good", "gear", e[0])


# ---------- the day (coDay) ----------
func co_day() -> void:
	var st := co_day_begin()
	co_day_run(st, 1 << 60)


## A game day in steps, so that a big company's day does not hold up one frame: co_day_begin() moves the
## date on and does the light part; co_day_run(st, µs) goes on with the day for at most that long (at least
## one step) and says when it is done. The steps in a row are exactly co_day(); between frames the game may
## act (the player sends an order, buys a vehicle): the dispatcher then counts the fleet again and passes
## over the orders that have left the board.
func co_day_begin() -> Dictionary:
	if over:
		return {"stage": "done"}
	day += 1
	date.d += 1
	var dim: int = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][date.m]
	var nm := false
	if date.d > dim:
		date.d = 1
		date.m += 1
		nm = true
		if date.m > 11:
			date.m = 0
			date.y += 1
	for k in D.RES.size():   # updateMarketDaily: world commodity prices (not shown in logistics), one R() each
		R.next()
	Perf.begin("day.co_local")
	co_local()
	Perf.end("day.co_local")
	Perf.begin("day._jobs_day")
	_jobs_day()
	Perf.end("day._jobs_day")
	return {"stage": "board0", "nm": nm}


func co_day_run(st: Dictionary, budget_us: int) -> bool:
	return _day_run(st, "done", budget_us)


## the fleet, the trips and the board as the game leaves them between two steps
func _day_sig() -> Array:
	return [CO.veh.size(), CO.jobs.size(), CO.board.size(), CO.hubs.size()]


func _day_run(st: Dictionary, until: String, budget_us: int) -> bool:
	var t0 := Time.get_ticks_usec()
	# what a step keeps for the next one is held in st between runs, not in the shared caches the windows use
	_gen_pre = st.get("gp", {})
	if st.stage == "auto":
		if st.has("sig") and st.sig != _day_sig():   # the game acted in between
			var ids := {}
			for q in CO.board:
				ids[q.id] = true
			st.L = st.L.filter(func(q): return ids.has(q.id))
			st.pre = {}
		_plan_fleet = true   # the fleet by type once for every plan; the free crews counted again after a dispatch
		_plan_pre = st.pre
	while st.stage != until:
		match st.stage:
			"board0":
				_board0(st)
			"pool":
				_board_pool()
				st.stage = "board"
			"board":
				if not _board1(st):
					st.stage = "auto0"
			"auto0":
				_auto0(st)
				if st.stage == "auto":
					_plan_fleet = true
					_plan_pre = {}
			"auto":
				if not _auto1(st):
					_plan_fleet = false
					_plan_pre = {}
					st.stage = "returns"
			"returns":
				Perf.begin("day.co_returns")
				co_returns()
				Perf.end("day.co_returns")
				st.stage = "prices"
			"prices":
				Perf.begin("day.biz_prices")
				biz_prices()
				Perf.end("day.biz_prices")
				Perf.begin("day.perm_day")
				perm_day()
				Perf.end("day.perm_day")
				st.stage = "month" if st.get("nm") else "done"
			"month":
				co_month()
				st.stage = "done"
		if Time.get_ticks_usec() - t0 >= budget_us:
			break
	st.gp = _gen_pre
	_gen_pre = {}
	if st.stage == "auto":
		st.pre = _plan_pre
		st.sig = _day_sig()
		_plan_fleet = false
		_plan_pre = {}
	return st.stage == until


# ---------- the month (coMonth + bizMonth) ----------
const CO_MS := [["d100", "Перша сотня"], ["f5", "Маленький автопарк"], ["van", "На колесах"], ["hub2", "Друга точка"], ["c1", "Перший контракт"],
	["abroad", "За кордон"], ["d10k", "Десять тисяч"], ["rail", "Сталеві колії"], ["ocean", "Через океан"], ["air", "У небі"], ["m1", "Мільйон на місяць"],
	["c3", "Три материки"], ["r45", "Бездоганна репутація"], ["top3", "Призер"], ["top1", "Лідер ринку"]]


func _ms_done(id: String) -> bool:
	match id:
		"d100": return CO.deliv >= 100
		"f5": return CO.veh.size() >= 5
		"van": return CO.veh.any(func(v): return v.t == "van")
		"hub2": return CO.hubs.size() >= 2
		"c1": return CO.cdel >= 1
		"abroad": return CO.hubs.any(func(h): return PL[h.pid].cid != me)
		"d10k": return CO.deliv >= 1e4
		"rail": return CO.veh.any(func(v): return D.VT[v.t].mode == "rail")
		"ocean": return CO.flags.get("ocean", 0) != 0
		"air": return CO.veh.any(func(v): return D.VT[v.t].mode == "air")
		"m1": return co_rev(CO.lm) >= 1e6
		"c3":
			var s := {}
			for h in CO.hubs:
				s[PL[h.pid].land] = true
			return s.size() >= 3
		"r45": return CO.rating >= 4.5
		"top3": return co_rank() <= 3
		"top1": return co_rank() == 1
	return false


func co_month() -> void:
	var m: Dictionary = CO.m
	var wk: float = wage_k(me) * CO.wageLv * (1 - msk("hro") * .08)
	var wage := 0.0
	var mgmt := 0.0
	var rent := 0.0
	var mk := 0.0
	var ins := 0.0
	var interest := 0.0
	var stolen := 0.0
	for r in D.ROLE:
		wage += CO.staff.get(r, 0) * D.ROLE[r].w * wk
	var N := 0
	for r in CO.staff:
		N += CO.staff[r]
	var office := JS.round_js(45 * JS.pow(N, 1.12) * price_k(me) * (1 - msk("cfo") * .1))
	m.office = m.get("office", 0) + office
	CO.cash -= office
	# labour market refresh: depends on wages, HR director, network size
	var lk: float = JS.clamp_js(CO.wageLv, .8, 1.8) * (1 + msk("hro") * .8) * (1 + minf(3, CO.hubs.size() * .25))
	for r in D.ROLE:
		var open := false
		for t in D.VT:
			if D.VT[t].role == r and D.VT[t].tier <= CO.tier:
				open = true
		var pl: float = D.ROLE[r].pool
		CO.pool[r] = JS.round_js(minf(CO.pool.get(r, 0) * .5 + pl * lk, pl * lk * 2.5)) if open else 0.0
	for id in CO.mgr:
		mgmt += CO.mgr[id].sal
	for h in CO.hubs:
		rent += hub_rent_m(h)
	if CO.ins:
		var vc := 0.0
		for v in CO.veh:
			vc += D.VT[v.t].cost
		ins = JS.round_js(500 + vc * .0035)
	for l in CO.loans:
		var it: float = l.left * l.rate / 12
		var pr: float = minf(l.left, l.amt / 24)
		interest += it
		l.left -= pr
		CO.cash -= pr
	CO.loans = CO.loans.filter(func(l): return l.left > 1)
	if CO.cash < 0:
		interest += -CO.cash * .025
	# tenders
	for t in CO.tenders:
		m.tender += t.pay * t.n
		t.left -= 1
	CO.cash += m.tender
	for t in CO.tenders:
		if t.left <= 0:
			var n: int = t.n
			for v in CO.veh:
				if n > 0 and v.st == "tender" and v.t == t.t:
					v.st = "idle"
					n -= 1
			co_news("good", "doc", "Завершено тендер «%s»: техніка повернулася в роботу" % t.n_)
	CO.tenders = CO.tenders.filter(func(t): return t.left > 0)
	# dishonest managers
	for id in CO.mgr:
		if not CO.mgr[id].honest:
			stolen += maxf(200, co_rev(m) * rnd(.008, .025))
	m.wage += wage
	m.mgmt += mgmt
	m.rent += rent
	m.mk += mk
	m.ins += ins
	m.interest += interest
	m.stolen += stolen
	m.other += stolen
	CO.cash -= wage + mgmt + rent + mk + ins + interest + stolen
	# history
	CO.hist.cash.append(CO.cash)
	CO.hist.rev.append(co_rev(m))
	CO.hist.rat.append(JS.fixed2(CO.rating))
	CO.hist.prof.append(co_rev(m) - co_cost(m))
	for key in CO.hist:
		if CO.hist[key].size() > 48:
			CO.hist[key].pop_front()
	CO.lm = m
	CO.m = co_zero()
	# competitors
	for c in CO.comp:
		c.rev *= 1 + c.g + rnd(-.02, .02)
	if CO.get("alt"):   # the network (SimNet): the other carriers' terminals on the map grow
		call("rivals_month")
	# world: border conflicts
	for x in CO.conf:
		if x.until <= day:
			co_news("good", "handshake", "Кордон %s — %s знову відкрито" % [states[x.a].name, states[x.b].name])
	CO.conf = CO.conf.filter(func(x): return x.until > day)
	if chance(.12) and CO.conf.size() < 3:
		var a: Dictionary = pick(states)
		var nb: Array = Array(neighbors[a.id]) if a.id < neighbors.size() else []
		nb = nb.filter(func(j): return j >= 0 and j < states.size())
		var bi: Variant = _pick_or_null(nb)
		if bi != null and not in_conf(a.id) and not in_conf(bi):
			var b: Dictionary = states[bi]
			CO.conf.append({"a": a.id, "b": b.id, "until": day + rint(90, 270)})
			co_news("bad", "swords", "Конфлікт на кордоні %s — %s: перевезення ускладнені, ризики зросли" % [a.name, b.name])
	if chance(.05):
		var k := rnd(1.15, 1.4)
		CO.fuel = minf(2.2, CO.fuel * k)
		co_news("bad", "barrel", "Пальне подорожчало на %d%%: світові ціни на нафту стрибнули" % int(JS.round_js((k - 1) * 100)))
	# events (one optional decision per month at most)
	co_month_events()
	# management candidates refresh
	for sd in D.MG:
		if not CO.mgr.has(sd.id) and (not CO.cand.has(sd.id) or chance(.25)):
			co_mgr_cand(sd.id)
	# achievements
	for ms in CO_MS:
		if not CO.ms.has(ms[0]) and _ms_done(ms[0]):
			CO.ms.append(ms[0])
			co_news("good", "star", "Досягнення %s: «%s»" % [CO.name, ms[1]])
	# bankruptcy
	if CO.cash < -co_credit() * .5:
		CO.neg += 1
	elif CO.cash > 0:
		CO.neg = 0
	if CO.neg >= 3 and not CO.has("pol"):   # «Держава»: the country is the game, not the company
		over = true
	biz_month()


# ---------- monthly events: strike, embezzlement, pay rises, tenders, viral reviews, inspections (coMonthEvents) ----------
func co_month_events() -> void:
	var ok := co_modal_ok()
	# strike
	var staff_n := 0
	for r in CO.staff:
		staff_n += CO.staff[r]
	if ok and CO.morale < 34 and staff_n >= 5 and chance(.4 - msk("hro") * .25):
		var raise := func() -> void:
			CO.wageLv = minf(1.8, CO.wageLv + .15)
			CO.morale += 15
		var talk := func() -> void:
			if chance(.3 + msk("hro") * .6):
				CO.morale += 10
			else:
				CO.strike = day + 6
				co_news("bad", "fist", "Страйк у %s: техніка стоїть" % CO.name)
		var fire := func() -> void:
			for r in CO.staff:
				CO.staff[r] = int(floor(CO.staff[r] * .9))
			CO.rating = JS.clamp_js(CO.rating - .1, 1, 5)
			CO.morale -= 10
		co_modal({"kind": "strike", "title": "Працівники погрожують страйком",
			"choices": [{"t": "Підняти зарплати на 15%", "d": "зарплати в місяць більші, мораль +15", "f": raise},
				{"t": "Переговори", "d": "безкоштовно · шанс %d%%, інакше страйк на 6 днів" % int(round((.3 + msk("hro") * .6) * 100)), "f": talk},
				{"t": "Звільнити заводіїв", "d": "−10% персоналу, рейтинг −0,1, мораль −10", "f": fire}]})
		return
	# embezzlement caught
	var thief: Variant = null
	for id in CO.mgr:
		if not CO.mgr[id].honest and id != "cfo":
			thief = id
			break
	if ok and thief != null and CO.mgr.has("cfo") and CO.mgr.cfo.honest and chance(.15 + msk("cfo") * .5):
		var id: String = thief
		var g: Dictionary = CO.mgr[id]
		g.honest = true
		var loss := JS.round_js(maxf(3000, co_rev(CO.lm) * rnd(.03, .08)))
		var sue := func() -> void:
			CO.mgr.erase(id)
			CO.cash += loss * .5
			co_mgr_cand(id)
		var warn := func() -> void:
			g.honest = chance(.6)
			g.loyal = mini(100, g.loyal + 20)
		co_modal({"kind": "thief", "title": "%s краде" % _mg_name(id), "choices": [{"t": "Звільнити і подати до суду", "d": "суд поверне %s · посада звільниться" % Ui.usd(JS.round_js(loss * .5)), "f": sue},
			{"t": "Залишити з попередженням", "d": "шанс 60%, що виправиться · лояльність +20", "f": warn}]})
		return
	# a manager asks for a raise
	for id in CO.mgr.keys():
		var g: Dictionary = CO.mgr[id]
		var want := co_mgr_sal(g.skill)
		if ok and want > g.sal * 1.25 and chance(.3):
			var ns := want
			var agree := func() -> void:
				g.sal = ns
				g.loyal = mini(100, g.loyal + 20)
			var half := func() -> void:
				if chance(.5):
					g.sal = int(JS.round_js((g.sal + ns) / 2.0))
				else:
					g.loyal -= 20
			var refuse := func() -> void:
				g.loyal -= 30
				if g.loyal < 25:
					CO.mgr.erase(id)
					co_mgr_cand(id)
					co_news("bad", "briefcase", "%s %s пішов до конкурентів" % [_mg_name(id), CO.name])
			co_modal({"kind": "raise", "title": "%s просить підвищення" % _mg_name(id),
				"choices": [{"t": "Погодитись", "d": "%s → %s на місяць · лояльність +20" % [Ui.usd(g.sal), Ui.usd(ns)], "f": agree},
					{"t": "Компроміс", "d": "50%%: %s на місяць · інакше лояльність −20" % Ui.usd(JS.round_js((g.sal + ns) / 2.0)), "f": half},
					{"t": "Відмовити", "d": "лояльність −30 · при низькій піде до конкурентів", "f": refuse}]})
			return
	# tenders
	co_tender_offers()
	if chance(.1):
		var up := chance(.55)
		CO.rating = JS.clamp_js(CO.rating + (.12 if up else -.12), 1, 5)
		co_news("good" if up else "bad", "star" if up else "alert", ("Вірусний відгук: клієнт розхвалив швидкість %s" if up else "Вірусне відео: водій %s кидає посилки через паркан") % CO.name)
	var avg_c := 100.0
	if CO.veh.size():
		avg_c = 0.0
		for v in CO.veh:
			avg_c += v.cond
		avg_c /= CO.veh.size()
	if avg_c < 50 and chance(.4):
		var fine := JS.round_js(800 + CO.veh.size() * 300 * price_k(me))
		CO.cash -= fine
		CO.lm.other += fine
		co_news("bad", "gavel", "Техогляд виявив зношену техніку %s: штраф %d" % [CO.name, int(fine)])


func _mg_name(id: String) -> String:
	for s in D.MG:
		if s.id == id:
			return s.n
	return id


# ---------- tenders: long contracts that keep vehicles busy for months (coTenderOffers, ACT.coTd) ----------
const TD_NM := {"air": ["фармацевтичного концерну", "виробника електроніки", "авіабудівного заводу", "міжнародного Червоного Хреста"],
	"sea": ["зернотрейдера", "металургійного комбінату", "автоконцерну", "нафтової компанії"],
	"rail": ["вугільної шахти", "металургійного комбінату", "зернового елеватора", "цементного заводу"],
	"road": ["мережі супермаркетів", "автозаводу", "фармацевтичної компанії", "інтернет-магазину", "будівельного холдингу", "виробника добрив"]}


func co_tender_offers() -> void:
	CO.toff = CO.get("toff", []).filter(func(o): return o.exp > day)
	if CO.tier < 2:
		return
	var types := []
	for t in D.VT:
		var T: Dictionary = D.VT[t]
		if T.tier >= 1 and T.tier <= CO.tier and T.mode != "local":
			types.append(t)
	var i := 0
	while i < 3 and CO.toff.size() < 5:
		i += 1
		if not chance(.45 if i > 1 else .85):
			continue
		var t: String = pick(types)
		var T: Dictionary = D.VT[t]
		var n := 1 if T.cost > 1e7 else (rint(1, 2) if T.cost > 1e6 else rint(2, 5))
		var months := rint(4, 9)
		var pay := JS.round_js(T.cost * (.036 if T.cost > 1e7 else (.06 if T.cost > 1e6 else .11)) * price_k(me) * (1 + msk("cco") * .1))
		var o := {"id": CO.uid, "t": t, "n": n, "months": months, "pay": pay}
		CO.uid += 1
		o.n_ = pick(TD_NM.get(T.mode, TD_NM.road))
		o.exp = day + rint(20, 40)
		CO.toff.append(o)


## take a tender offer (ACT.coTd): "" when done, or why not
func co_tender_take(id: int) -> String:
	var o: Variant = null
	for x in CO.get("toff", []):
		if x.id == id:
			o = x
	if o == null:
		return "Пропозицію не знайдено"
	var idle: Array = CO.veh.filter(func(v): return v.t == o.t and v.st == "idle")
	if idle.size() < o.n:
		return "Бракує техніки: потрібно %d, вільних %d" % [o.n, idle.size()]
	var T: Dictionary = D.VT[o.t]
	if co_crew_free()[T.role] < T.get("crew", 1) * o.n:
		return "Бракує екіпажів: " + D.ROLE[T.role].n
	for v in idle.slice(0, o.n):
		v.st = "tender"
	CO.tenders.append({"t": o.t, "n": o.n, "left": o.months, "pay": o.pay, "n_": o.n_})
	_drop(CO.toff, o)
	co_news("good", "doc", "%s виграла тендер %s" % [CO.name, o.n_])
	return ""


## pick() of an empty array: the HTML version still draws R() and gets undefined
func _pick_or_null(a: Array) -> Variant:
	var i := int(floor(R.next() * a.size()))
	return a[i] if i < a.size() else null
