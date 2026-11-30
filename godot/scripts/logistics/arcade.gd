class_name Arcade
extends RefCounted
## «Аркада»: a quick puzzle of routes in one country. The capital is the main terminal: every order goes from its
## town to the hub that serves it, and from there out to the town it is for (another hub between when the towns
## are served by different hubs). The player draws routes — loops through towns and hubs — and puts vehicles on
## them; vehicles go round and round on their own, unloading what is for the stop and loading what goes on to a
## stop of their route. No fuel, tolls, licences, staff or incidents: only the flow and how fast it moves.
##   · towns join the network one by one and their orders grow with the days: the routes must keep up;
##   · every town has a level of four: green (the goods leave and arrive in time), yellow (a small delay),
##     orange (a middle one), red (a big one) — the worst of what waits there and what is still on its way there;
##   · the pay of a delivered order falls with its delay against the time it was given (a bonus for express);
##     an order waiting far too long is cancelled; reputation follows both, and at zero the game is over;
##   · hubs (the capital's, and new ones in other towns) have levels: more storage, faster loading, more docks
##     and more vehicles on their routes.
## The world (towns, roads, firms) is Sim's; everything else is here, in A (a plain dictionary: saved as it is).

const D = preload("res://scripts/logistics/game_data.gd")

## vehicles: capacity in pallets, speed in world units a day, price and upkeep a day
const VT := {
	"van": {"n": "Фургон", "cap": 6, "spd": 7.5, "cost": 6000, "up": 40, "ic": "van"},
	"truck": {"n": "Вантажівка", "cap": 14, "spd": 6.0, "cost": 13000, "up": 80, "ic": "truck"},
	"rtrain": {"n": "Автопоїзд", "cap": 32, "spd": 4.6, "cost": 28000, "up": 160, "ic": "truck"}}
const VT_ORDER := ["van", "truck", "rtrain"]
## hubs by level (1…4): storage (pallets), handling (pallets a day), docks at once, vehicles on its routes,
## the price of this level (the first: opening one), upkeep a day
const HUB := [
	{"cap": 60, "rate": 140, "docks": 2, "veh": 5, "cost": 30000, "up": 60},
	{"cap": 130, "rate": 260, "docks": 3, "veh": 9, "cost": 28000, "up": 120},
	{"cap": 260, "rate": 450, "docks": 4, "veh": 15, "cost": 65000, "up": 240},
	{"cap": 520, "rate": 760, "docks": 6, "veh": 24, "cost": 150000, "up": 450}]
const TOWN_RATE := 90.0        # a town without a hub loads and unloads this many pallets a day
const DOCK_MIN := .015         # a stop takes at least this long (days): about 20 minutes
const START_CASH := 40000.0
const START_TOWNS := 3         # the capital and the nearest towns at the start
const JOIN_DAYS := 3.5         # a new town joins every … days (the first one later)
const RAMP := 1.5              # days a new town's orders take to reach their full flow
const LVL := [.5, 1.0, 1.5]    # the levels' thresholds: the share of its time an order has spent
const LOST_K := 3.0            # an order waiting three times its time is cancelled
const LVL_N := ["Вчасно", "Мала затримка", "Середня затримка", "Сильна затримка"]
const LVL_C := [Color("#4fd18b"), Color("#f2d04b"), Color("#f39a3c"), Color("#ec5050")]
const ROUTE_C := [Color("#5cc8f2"), Color("#f2a33a"), Color("#a77bf0"), Color("#5fd08a"), Color("#ef6b8a"), Color("#e8d44d"),
	Color("#4fd1c5"), Color("#f07f4f"), Color("#8fa4ff"), Color("#c6e05a")]
## the pay by the delay: the share of its time an order took → its multiplier
const PAY := [[.6, 1.25], [1.0, 1.0], [1.5, .7], [2.0, .4], [1e9, .15]]
## what a firm's goods are worth against the plain ones
const IND_K := {"tech": 1.5, "pharma": 1.6, "auto": 1.3, "bank": 1.8, "nuke": 1.7, "aero": 1.4, "food": 1.1, "furn": 1.0,
	"retail": 1.0, "agro": .85, "build": .8, "metal": .85, "energy": .95, "port": 1.1}

var sim: Sim
var A := {}
var R: Mulberry
var _hub_of := {}       # town → the hub that serves it (cache, again when the hubs change)
var _legs := {}         # "a:b" → {p: PackedVector2Array, len, cum: PackedFloat32Array}
var events: Array = []  # {tone, t, d}: for the interface (toasts)


## a new game in the country of the capital hq
func start(sim_: Sim, hq: int) -> void:
	sim = sim_
	var H: Dictionary = sim.PL[hq]
	R = Mulberry.new((sim.seed_value * 977 + hq * 31) & 0xFFFFFFFF)
	A = {"cid": H.cid, "hq": hq, "t": 0.0, "cash": START_CASH, "rep": 70.0, "uid": 1, "towns": [], "pool": [], "next_join": 5.0, "joined": {},
		"hubs": {}, "units": [], "routes": [], "veh": [], "stat": {"done": 0, "lost": 0, "earned": 0.0, "spent": 0.0, "late": 0, "express": 0},
		"lvl": {}, "lvl_t": -1.0, "wait": {}, "acc": {}, "day": 0, "over": "", "today": {"in": 0.0, "out": 0.0}, "last": {"in": 0.0, "out": 0.0}}
	A.hubs[hq] = {"lvl": 1, "busy": 0}
	# the towns of the country a road reaches from the capital, the nearest first
	var pool := []
	for p in sim.PL:
		if p.cid == H.cid and p.id != hq and sim.co_route("road", hq, p.id) != null:
			pool.append(p.id)
	pool.sort_custom(func(a, b): return _dist(hq, a) < _dist(hq, b))
	A.towns = [hq]
	A.pool = pool
	for i in mini(START_TOWNS - 1, pool.size()):
		_join(false)
	_hubs_changed()


func _dist(a: int, b: int) -> float:
	var P: Dictionary = sim.PL[a]
	var Q: Dictionary = sim.PL[b]
	return Vector2(P.x - Q.x, P.z - Q.z).length()


## the next town of the country joins: the nearest to the network of what is left, the big ones a little sooner
func _join(say: bool = true) -> void:
	if A.pool.is_empty():
		return
	var best := 0
	var bs := 1e18
	for i in A.pool.size():
		var pid: int = A.pool[i]
		var d := 1e9
		for t in A.towns:
			d = minf(d, _dist(pid, t))
		var s: float = d / (.6 + sqrt(maxf(.01, sim.PL[pid].pop)) * .5)
		if s < bs:
			bs = s
			best = i
	var pid: int = A.pool[best]
	A.pool.remove_at(best)
	A.towns.append(pid)
	A.acc[pid] = 0.0
	A.joined[pid] = A.t if say else -RAMP
	_hub_of.erase(pid)
	if say:
		_ev("", "Нове місто в мережі", "%s: його замовлення йдуть через хаб %s" % [sim.PL[pid].name, sim.PL[hub_of(pid)].name])


func _ev(tone: String, t: String, d: String) -> void:
	events.append({"tone": tone, "t": t, "d": d})


# ====================================================================== hubs
func is_hub(pid: int) -> bool:
	return A.hubs.has(pid)


func hub_lv(pid: int) -> Dictionary:
	return HUB[int(A.hubs[pid].lvl) - 1]


## the hub that serves a town: the nearest one (a hub serves itself)
func hub_of(pid: int) -> int:
	if A.hubs.has(pid):
		return pid
	if _hub_of.has(pid):
		return _hub_of[pid]
	var best: int = A.hq
	var bd := 1e18
	for h in A.hubs:
		var d := _dist(pid, h)
		if d < bd:
			bd = d
			best = h
	_hub_of[pid] = best
	return best


func _hubs_changed() -> void:
	_hub_of = {}


func hub_cost(pid: int) -> int:
	if A.hubs.has(pid):
		var l: int = A.hubs[pid].lvl
		return HUB[l].cost if l < HUB.size() else 0
	return HUB[0].cost


## a hub in a town, or its next level
func act_hub(pid: int) -> Dictionary:
	if not A.towns.has(pid):
		return {"tone": "warn", "t": "Місто ще не в мережі", "d": sim.PL[pid].name}
	var c := hub_cost(pid)
	if c <= 0:
		return {"tone": "warn", "t": "Найвищий рівень", "d": "Хаб %s уже на 4 рівні" % sim.PL[pid].name}
	if A.cash < c:
		return {"tone": "warn", "t": "Бракує грошей", "d": "Потрібно %s" % _usd(c)}
	A.cash -= c
	A.stat.spent += c
	if A.hubs.has(pid):
		A.hubs[pid].lvl += 1
		return {"tone": "good", "t": "Хаб %s — рівень %d" % [sim.PL[pid].name, A.hubs[pid].lvl], "d": "Швидше завантаження, більший склад і більше доків"}
	A.hubs[pid] = {"lvl": 1, "busy": 0}
	# what waits in the town now waits in the hub's warehouse
	_hubs_changed()
	return {"tone": "good", "t": "Відкрито хаб %s" % sim.PL[pid].name, "d": "Найближчі міста тепер звозять замовлення сюди"}


## the vehicles on the routes through a hub, against what it allows
func hub_veh(pid: int) -> int:
	var n := 0
	for r in A.routes:
		if r.stops.has(pid):
			n += r.veh.size()
	return n


func hub_store(pid: int) -> int:
	return A.wait.get(pid, []).size()


## an order put down at a town (waiting there) / taken from where it waits
func _put(u: Dictionary, pid: int) -> void:
	u.at = pid
	u.v = -1
	if not A.wait.has(pid):
		A.wait[pid] = []
	A.wait[pid].append(u)


func _take(u: Dictionary) -> void:
	if A.wait.has(u.at):
		A.wait[u.at].erase(u)


# ====================================================================== routes and vehicles
## a route: a loop through these towns (back from the last to the first); at least one of them a hub
func act_route(stops: Array) -> Dictionary:
	if stops.size() < 2:
		return {"tone": "warn", "t": "Замало зупинок", "d": "Маршрут — щонайменше два міста"}
	if not stops.any(func(p): return A.hubs.has(p)):
		return {"tone": "warn", "t": "Маршрут без хабу", "d": "Замовлення йдуть через хаб: додайте його в маршрут"}
	for i in stops.size():
		if leg(stops[i], stops[(i + 1) % stops.size()]).is_empty():
			return {"tone": "warn", "t": "Немає дороги", "d": "%s → %s" % [sim.PL[stops[i]].name, sim.PL[stops[(i + 1) % stops.size()]].name]}
	var used: Array = A.routes.map(func(r): return r.col)
	var col := 0
	while used.has(col) and col < ROUTE_C.size() - 1:
		col += 1
	var r := {"id": A.uid, "stops": stops.duplicate(), "col": col if not used.has(col) else A.uid % ROUTE_C.size(), "veh": []}
	A.uid += 1
	A.routes.append(r)
	return {"tone": "good", "t": "Маршрут %d створено" % (A.routes.size()), "d": "Додайте на нього техніку", "rid": r.id}


func route(rid: int) -> Variant:
	for r in A.routes:
		if r.id == rid:
			return r
	return null


func act_del_route(rid: int) -> Dictionary:
	var r: Variant = route(rid)
	if r == null:
		return {}
	for vid in r.veh.duplicate():
		act_sell(vid)
	A.routes.erase(r)
	return {"tone": "", "t": "Маршрут видалено", "d": ""}


## a new vehicle on a route: it starts at the route's first hub
func act_buy(rid: int, t: String) -> Dictionary:
	var r: Variant = route(rid)
	if r == null:
		return {}
	var T: Dictionary = VT[t]
	if A.cash < T.cost:
		return {"tone": "warn", "t": "Бракує грошей", "d": "%s коштує %s" % [T.n, _usd(T.cost)]}
	for p in r.stops:
		if A.hubs.has(p) and hub_veh(p) >= hub_lv(p).veh:
			return {"tone": "warn", "t": "Хаб %s переповнений" % sim.PL[p].name, "d": "На його маршрутах уже %d машин — покращіть хаб" % hub_lv(p).veh}
	A.cash -= T.cost
	A.stat.spent += T.cost
	var i0 := 0
	for i in r.stops.size():
		if A.hubs.has(r.stops[i]):
			i0 = i
			break
	# spread along the loop: the next vehicle sets off a little later
	var v := {"id": A.uid, "t": t, "rid": r.id, "leg": i0, "d": 0.0, "st": "hold", "tl": .01 + r.veh.size() * .08, "load": [], "at": r.stops[i0], "dk": false}
	A.uid += 1
	A.veh.append(v)
	r.veh.append(v.id)
	return {"tone": "good", "t": "%s на маршруті" % T.n, "d": _usd(T.cost)}


## sold for half its price; what it carries is left at the stop it was last at
func act_sell(vid: int) -> Dictionary:
	var v: Variant = veh(vid)
	if v == null:
		return {}
	var r: Variant = route(v.rid)
	for u in v.load:
		_put(u, v.at)
	v.load = []
	if v.dk and A.hubs.has(v.at):
		A.hubs[v.at].busy = maxi(0, A.hubs[v.at].busy - 1)
	A.veh.erase(v)
	if r != null:
		r.veh.erase(vid)
	var back: int = int(VT[v.t].cost * .5)
	A.cash += back
	return {"tone": "", "t": "Продано: %s" % VT[v.t].n, "d": "+" + _usd(back)}


func veh(vid: int) -> Variant:
	for v in A.veh:
		if v.id == vid:
			return v
	return null


## the road between two towns, as a polyline of world points with its length (cached)
func leg(a: int, b: int) -> Dictionary:
	var key := "%d:%d" % [a, b]
	if _legs.has(key):
		return _legs[key]
	var res := {}
	var r: Variant = sim.co_route("road", a, b) if a != b else null
	if r != null:
		var pts := PackedVector2Array()
		var cum := PackedFloat32Array([0.0])
		for i in range(0, r.p.size(), 2):
			pts.append(Vector2(r.p[i], r.p[i + 1]))
			if pts.size() > 1:
				cum.append(cum[cum.size() - 1] + pts[pts.size() - 1].distance_to(pts[pts.size() - 2]))
		res = {"p": pts, "len": cum[cum.size() - 1], "cum": cum}
	_legs[key] = res
	return res


## where a vehicle is now: a world point on its leg
func veh_pos(v: Dictionary) -> Vector2:
	var r: Variant = route(v.rid)
	if r == null:
		return Vector2(sim.PL[v.at].x, sim.PL[v.at].z)
	if v.st != "go":
		var P: Dictionary = sim.PL[v.at]
		return Vector2(P.x, P.z)
	var n: int = r.stops.size()
	var a: int = r.stops[(v.leg - 1 + n) % n]
	var b: int = r.stops[v.leg]
	var L := leg(a, b)
	if L.is_empty():
		return Vector2(sim.PL[b].x, sim.PL[b].z)
	var cum: PackedFloat32Array = L.cum
	var d: float = clampf(v.d, 0, L.len)
	var i := cum.bsearch(d)
	if i <= 0:
		return L.p[0]
	if i >= cum.size():
		return L.p[L.p.size() - 1]
	var f: float = (d - cum[i - 1]) / maxf(1e-6, cum[i] - cum[i - 1])
	return L.p[i - 1].lerp(L.p[i], f)


# ====================================================================== orders (units: pallets)
## where an order goes next from where it is: the hub that serves its town, then its own town (through the
## hub that serves that one when it is another)
func next_of(u: Dictionary) -> int:
	var at: int = u.at
	if at == u.to:
		return -1
	if not A.hubs.has(at):
		return hub_of(at)
	var h := hub_of(u.to)
	return u.to if h == at else h


## the time an order is given (days): the way through its hub at a truck's pace, the stops, a margin
func _time_for(a: int, b: int) -> float:
	var h1 := hub_of(a)
	var h2 := hub_of(b)
	var d := _dist(a, h1) + _dist(h1, h2) + _dist(h2, b)
	return .7 + d * 1.35 / VT.truck.spd + (.25 if h1 != h2 else 0.0)


func _value(a: int, b: int, ind: String) -> float:
	var h1 := hub_of(a)
	var h2 := hub_of(b)
	var d := _dist(a, h1) + _dist(h1, h2) + _dist(h2, b)
	return (60.0 + d * 55.0) * IND_K.get(ind, 1.0)


## the orders of a day of a town: more in bigger towns, more as the days go, more with a good reputation
func rate(pid: int) -> float:
	var P: Dictionary = sim.PL[pid]
	var base := 1.5 + sqrt(maxf(.01, P.pop)) * 2.5 + (2.0 if pid == A.hq else 0.0)
	var grow := 1.0 + minf(3.0, A.t / 35.0)
	return base * grow * (.75 + A.rep / 200.0) * ramp(pid)


## a town that joined lately: its orders grow from nothing to their flow over RAMP days
func ramp(pid: int) -> float:
	return clampf((A.t - float(A.joined.get(pid, -RAMP))) / RAMP, .05, 1.0)


func _gen(pid: int) -> void:
	var dests := []
	var tw := 0.0
	for t in A.towns:
		if t != pid:
			var w: float = (sqrt(maxf(.01, sim.PL[t].pop)) + .3) * ramp(t)
			tw += w
			dests.append([t, w])
	if dests.is_empty():
		return
	var x := R.next() * tw
	var to: int = dests[0][0]
	for e in dests:
		x -= e[1]
		if x <= 0:
			to = e[0]
			break
	var F: Array = sim.firms_of(pid)
	var f: Dictionary = F[int(R.next() * F.size())] if F.size() else {"n": "", "ind": "retail"}
	var T := _time_for(pid, to)
	var u := {"id": A.uid, "from": pid, "to": to, "at": pid, "v": -1, "born": A.t, "T": T, "val": _value(pid, to, f.ind), "ind": f.ind, "firm": f.n}
	A.uid += 1
	A.units.append(u)
	_put(u, pid)


## an order at its town: paid by its delay
func _deliver(u: Dictionary) -> void:
	var k: float = (A.t - u.born) / u.T
	var m := .15
	for e in PAY:
		if k <= e[0]:
			m = e[1]
			break
	var pay: float = u.val * m
	A.cash += pay
	A.today.in += pay
	A.stat.done += 1
	A.stat.earned += pay
	if k <= .6:
		A.stat.express += 1
	if k > 1:
		A.stat.late += 1
	A.rep = clampf(A.rep + (.35 if k <= 1 else (-.05 if k <= 1.5 else -.3)), 0, 100)
	A.units.erase(u)


# ====================================================================== time
## dt: days of play
func step(dt: float) -> void:
	if A.over != "" or dt <= 0:
		return
	A.t += dt
	# new orders
	for pid in A.towns:
		A.acc[pid] = A.acc.get(pid, 0.0) + rate(pid) * dt
		while A.acc[pid] >= 1.0:
			A.acc[pid] -= 1.0
			_gen(pid)
	# vehicles
	for v in A.veh:
		_veh_step(v, dt)
	# a new town now and then
	if A.t >= A.next_join:
		A.next_join += JOIN_DAYS * (1.0 + A.towns.size() * .04)
		_join()
	# the day: upkeep, orders cancelled, the levels
	if int(A.t) > int(A.day):
		A.day = int(A.t)
		_day()
	if A.t - A.lvl_t >= .02:
		A.lvl_t = A.t
		_levels()
	if A.rep <= 0:
		A.over = "rep"
	elif A.cash < -20000:
		A.over = "cash"


func _day() -> void:
	var up := 0.0
	for v in A.veh:
		up += VT[v.t].up
	for h in A.hubs:
		up += hub_lv(h).up
	A.cash -= up
	A.today.out += up
	A.stat.spent += up
	A.last = A.today
	A.today = {"in": 0.0, "out": 0.0}
	for u in A.units.duplicate():
		if u.v < 0 and A.t - u.born > u.T * LOST_K:
			A.units.erase(u)
			_take(u)
			A.stat.lost += 1
			A.rep = clampf(A.rep - 1.5, 0, 100)
			_ev("bad", "Замовлення скасовано", "%s → %s: чекало надто довго" % [sim.PL[u.from].name, sim.PL[u.to].name])


func _rate_at(pid: int) -> float:
	if not A.hubs.has(pid):
		return TOWN_RATE
	var r: float = hub_lv(pid).rate
	if hub_store(pid) > hub_lv(pid).cap:   # an overfull warehouse works slower
		r *= .5
	return r


func _veh_step(v: Dictionary, dt: float) -> void:
	var r: Variant = route(v.rid)
	if r == null:
		return
	var left := dt
	var n: int = r.stops.size()
	var guard := 0
	while left > 0 and guard < 8:
		guard += 1
		if v.st == "hold":   # a new vehicle: sets off a little after the one before on its route
			if v.tl > left:
				v.tl -= left
				return
			left -= v.tl
			v.st = "wait"
		if v.st == "go":
			var a: int = r.stops[(v.leg - 1 + n) % n]
			var b: int = r.stops[v.leg]
			var L := leg(a, b)
			var len_: float = L.get("len", 0.0)
			var need: float = (len_ - v.d) / VT[v.t].spd
			if need > left:
				v.d += left * VT[v.t].spd
				return
			left -= maxf(0, need)
			v.at = b
			v.d = 0.0
			v.st = "wait"
		if v.st == "wait":   # a dock free at a hub (a town takes anyone)
			if A.hubs.has(v.at):
				if A.hubs[v.at].busy >= hub_lv(v.at).docks:
					return
				A.hubs[v.at].busy += 1
			v.dk = true
			var moved := _exchange(v, r)
			v.tl = DOCK_MIN + moved / _rate_at(v.at)
			v.st = "dock"
		if v.st == "dock":
			if v.tl > left:
				v.tl -= left
				return
			left -= v.tl
			v.tl = 0.0
			if v.dk and A.hubs.has(v.at):
				A.hubs[v.at].busy = maxi(0, A.hubs[v.at].busy - 1)
			v.dk = false
			v.leg = (v.leg + 1) % n
			v.st = "go"
			v.d = 0.0


## at a stop: off what is for here (delivered, or into the warehouse), then on what goes to a later stop
func _exchange(v: Dictionary, r: Dictionary) -> int:
	var S: int = v.at
	var moved := 0
	for u in v.load.duplicate():
		if int(u.get("nx", -1)) == S or u.to == S:
			v.load.erase(u)
			moved += 1
			if S == u.to:
				u.at = S
				u.v = -1
				_deliver(u)
			else:
				_put(u, S)
	var cap: int = VT[v.t].cap
	if v.load.size() < cap:
		var here := []
		for u in A.wait.get(S, []):   # oldest first: they were put down in order
			var nx := next_of(u)
			if nx >= 0 and nx != S and r.stops.has(nx):
				here.append(u)
				if here.size() >= cap - v.load.size():
					break
		for u in here:
			_take(u)
			u.v = v.id
			u.nx = next_of(u)
			v.load.append(u)
			moved += 1
	return moved


# ====================================================================== the levels
## a town's level: the worst share of its time among the orders waiting there and the ones on their way there
func _levels() -> void:
	var worst := {}
	var n_out := {}
	var n_in := {}
	for u in A.units:
		var k: float = (A.t - u.born) / u.T
		if u.v < 0:
			var at: int = u.at
			worst[at] = maxf(worst.get(at, 0.0), k)
			n_out[at] = n_out.get(at, 0) + 1
		worst[u.to] = maxf(worst.get(u.to, 0.0), k)
		n_in[u.to] = n_in.get(u.to, 0) + 1
	var L := {}
	for pid in A.towns:
		var k: float = worst.get(pid, 0.0)
		var l := 0
		while l < LVL.size() and k >= LVL[l]:
			l += 1
		L[pid] = {"l": l, "k": k, "out": n_out.get(pid, 0), "in": n_in.get(pid, 0)}
	A.lvl = L


func level(pid: int) -> Dictionary:
	return A.lvl.get(pid, {"l": 0, "k": 0.0, "out": 0, "in": 0})


## orders waiting at a town (to be picked up) and the ones for it still on their way
func waiting(pid: int) -> Array:
	return A.wait.get(pid, [])


static func _usd(x: float) -> String:
	return Ui.usd(x)
