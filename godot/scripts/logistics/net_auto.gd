class_name NetAuto
extends RefCounted
## The hubs' own dispatcher (the network of terminals, SimNet): a vehicle given to a hub (v.ahub) works from it
## by itself, four times a day when it stands there free:
##   · a road vehicle: a round of the hub's area — the deliveries from the warehouse to the towns round it and the
##     pick-ups waiting there (the shippers' cargo comes in), or a haul to the next terminal of the cargo in the
##     warehouse and back with what waits there for this hub;
##   · a train, a ship, a plane: a haul to the terminal most of the warehouse's cargo goes to next, and back;
##   · it goes once its load is worth it (half of the vehicle), or something on it would be late, or the cargo has
##     waited long enough; a vehicle left at another place comes home.
## A hub may also book partner carriers by itself (T.apart) for the cargo whose next step no vehicle of the hub
## takes. The player's own runs and lines go on as before: a vehicle on a line is the line's.

const D = preload("res://scripts/logistics/game_data.gd")
const FILL := .5          # the least load of a run unless something on it is due or has waited long
const WAIT_MAX := 2.0     # days cargo may wait in a warehouse for a fuller run
const PART_T := {"road": 8.0, "rail": 250.0, "sea": 700.0, "air": 4.0}   # the least tons of a partner booking


static func hub_of(v: Dictionary) -> int:
	return int(v.get("ahub", -1))


static func give(sim: Variant, vid: int, pid: int) -> void:
	var v: Variant = sim._veh(vid)
	if v == null:
		return
	if pid < 0:
		v.erase("ahub")
	else:
		v.ahub = pid


## «Закріпити транспорт»: the vehicle is the hub's from now on; standing free elsewhere, it goes there at once
static func pin(sim: Variant, vid: int, pid: int) -> void:
	give(sim, vid, pid)
	var v: Variant = sim._veh(vid)
	if v == null or v.st != "idle" or v.get("resv") or int(v.loc) == pid:
		return
	var r: Variant = sim.co_route(D.VT[v.t].mode, v.loc, pid)
	if r != null:
		sim._ret_trip(v, pid, r)


static func vehs(sim: Variant, pid: int) -> Array:
	return sim.CO.veh.filter(func(v): return hub_of(v) == pid)


static func parts_on(sim: Variant, pid: int) -> bool:
	return bool(sim._T(pid).get("apart", false))


static func set_parts(sim: Variant, pid: int, on: bool) -> void:
	sim._T(pid).apart = on


static func _on_line(sim: Variant, vid: int) -> bool:
	return sim.CO.net.lines.any(func(L): return int(L.get("vid", -1)) == vid and L.on)


static func _due(sim: Variant, C: Dictionary) -> bool:
	var now: float = sim.co_now()
	for row in C.rows:
		if float(row.c.dl) - now < C.t + 1.5 or now - float(row.c.get("since", now)) > WAIT_MAX:
			return true
	return false


## the warehouse's cargo by its next step (this kind of transport): place → tons
static func _next_of(sim: Variant, pid: int, m: String) -> Dictionary:
	var out := {}
	var area := {}
	if m == "road":   # the towns of the hub's own area are the rounds' work
		for p in sim.net_area(pid):
			area[p] = true
	for c in sim.CO.net.cs:
		if int(c.at) != pid or int(c.run) >= 0 or not (c.st == "ready" or c.st == "proc"):
			continue
		var nx: Variant = sim.net_next(c)
		if nx == null or String(nx.m) != m or int(nx.b) == pid or area.has(int(nx.b)):
			continue
		out[int(nx.b)] = float(out.get(int(nx.b), 0.0)) + float(c.k.tons)
	return out


static func run(sim: Variant) -> void:
	var CO: Dictionary = sim.CO
	var own_m := {}   # hub → the kinds of transport its own vehicles take
	var lk := NetInd.locked(sim)   # the industry: the vehicles kept for a contract go only its runs
	if lk.size():
		NetInd.auto_run(sim)
	for v in CO.veh:
		var h := hub_of(v)
		if h < 0 or lk.has(int(v.id)):
			continue
		if sim.hub_at(h) == null:
			v.erase("ahub")
			continue
		var m: String = D.VT[v.t].mode
		if not own_m.has(h):
			own_m[h] = {}
		own_m[h][m] = true
		if v.st != "idle" or v.get("resv") or _on_line(sim, int(v.id)) or m == "local":
			continue
		if int(v.loc) != h:   # home first
			var r: Variant = sim.co_route(m, v.loc, h)
			if r != null:
				sim._ret_trip(v, h, r)
			continue
		_dispatch(sim, v, h, m)
	for hb in CO.hubs:
		var h: int = hb.pid
		if parts_on(sim, h):
			_partners(sim, h, own_m.get(h, {}))


static func _dispatch(sim: Variant, v: Dictionary, h: int, m: String) -> void:
	var cap: float = D.VT[v.t].cap
	var vid: int = v.id
	if sim.CO.has("ind"):   # the industry: only the runs the player laid (NetRoutes), never a way of its own
		var sp := _by_routes(sim, h, m, vid)
		if not sp.is_empty():
			sim.net_go(sp, true)
		return
	# a haul: to where most of the warehouse's cargo goes next
	var nx := _next_of(sim, h, m)
	var best := -1
	for b in nx:
		if best < 0 or float(nx[b]) > float(nx[best]):
			best = b
	if best >= 0:
		var spec: Dictionary = sim.net_auto_multi(h, [best], m, vid, true)
		var C: Dictionary = sim.net_calc(spec)
		if C.ok and (C.fill >= FILL or _due(sim, C)):
			sim.net_go(spec, true)
			return
	if m != "road":
		return
	# a run round the area: to the town that needs it most (the nearest deadline: cargo waiting there, or in the
	# warehouse for it), with the other towns on the way that cost little detour, and back
	var spec2 := _star(sim, h, vid)
	if spec2.is_empty():
		return
	var C2: Dictionary = sim.net_calc(spec2)
	if C2.ok and (C2.fill >= FILL * .6 or _due(sim, C2) or C2.tons >= cap * .4):
		sim.net_go(spec2, true)


## the player's runs from this hub by this kind of transport: the one that takes most now, if it is worth going
## (half of the vehicle, or something on it would be late or has waited long)
static func _by_routes(sim: Variant, h: int, m: String, vid: int) -> Dictionary:
	var best := {}
	var bt := 0.0
	for R in NetRoutes.all(sim):
		if String(R.m) != m:
			continue
		var i0: int = R.stops.find(h)
		if i0 < 0 or i0 >= R.stops.size() - 1:
			continue
		var sp := NetRoutes.spec(sim, R, i0, vid)
		if sp.picks.is_empty():
			continue
		var C: Dictionary = sim.net_calc(sp)
		if C.ok and (C.fill >= FILL or _due(sim, C) or vid < 0 and C.tons >= float(PART_T[m])) and float(C.tons) > bt:
			bt = float(C.tons)
			best = sp
	return best


## the towns of the hub's area with work: town → the nearest deadline there
static func _work(sim: Variant, h: int) -> Dictionary:
	var area := {}
	for p in sim.net_area(h):
		area[p] = true
	var out := {}
	var now: float = sim.co_now()
	for c in sim.CO.net.cs:
		if int(c.run) >= 0:
			continue
		var town := -1
		if c.st == "wait" and area.has(int(c.at)):
			town = int(c.at)
		elif int(c.at) == h and (c.st == "ready" or (c.st == "proc" and float(c.rdy) - now < .5)) and area.has(int(c.k.to)):
			town = int(c.k.to)
		if town >= 0:
			out[town] = minf(float(out.get(town, 1e9)), float(c.dl))
	return out


static func _star(sim: Variant, h: int, vid: int) -> Dictionary:
	var work := _work(sim, h)
	if work.is_empty():
		return {}
	var first := -1
	for t in work:
		if first < 0 or float(work[t]) < float(work[first]):
			first = t
	var way: Array = [first]
	for t in work:
		if t == first or way.size() >= 4:
			continue
		var ins: Dictionary = sim.net_way_insert(h, way, t, true)
		if float(ins.det) < .3:
			way = ins.way
	return sim.net_auto_multi(h, way, "road", vid, true)


## partner carriers booked by the hub: the cargo whose next step none of its own vehicles takes
static func _partners(sim: Variant, h: int, own: Dictionary) -> void:
	for m in ["road", "rail", "sea", "air"]:
		if own.has(m) or not sim.net_part_ok(m):
			continue
		if sim.CO.has("ind"):
			var sp := _by_routes(sim, h, m, -1)
			if not sp.is_empty():
				sim.net_go(sp, true)
			continue
		var nx := _next_of(sim, h, m)
		for b in nx:
			var spec: Dictionary = sim.net_auto_multi(h, [b], m, -1)
			if spec.picks.is_empty():
				continue
			var C: Dictionary = sim.net_calc(spec)
			if C.ok and (C.tons >= float(PART_T[m]) or _due(sim, C)):
				sim.net_go(spec, true)
