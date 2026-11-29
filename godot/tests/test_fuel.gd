extends RefCounted
## The filling stations and the tanks of road vehicles: stations along the roads of several networks at prices of
## their own; a trip the tank does not last for calls the service van, a stop at a station on its way does not.

const TSim = preload("res://tests/test_sim.gd")


func test_stations_and_the_tank() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim: Sim = TSim._new_game(777)
	if sim.fst.size() < 100:
		return "only %d filling stations" % sim.fst.size()
	var brands := {}
	var lo := 1e9
	var hi := 0.0
	for i in sim.fst.size():
		brands[sim.fst[i].br] = true
		lo = minf(lo, sim.fst_price(i))
		hi = maxf(hi, sim.fst_price(i))
		if sim.board.bits[sim.fst[i].v] == 0:
			return "station %d is not on a road" % i
	if brands.size() < GameData.FUEL_BRANDS.size():
		return "networks met: %d" % brands.size()
	if hi < lo * 1.15:
		return "prices hardly differ: $%.2f–%.2f" % [lo, hi]
	# a long road way between two towns of one land, a truck with little fuel
	var H: Dictionary = sim.PL[sim.CO.hq]
	var best: Variant = null
	for p in sim.PL:
		if p.land == H.land and p.id != H.id:
			var r: Variant = sim.co_route("road", H.id, p.id)
			if r != null and (best == null or r.len > best.len):
				best = r
	if best == null:
		return "no road way"
	var t := "ltruck"
	var need: float = best.len * GameData.KM * sim.lpk(t, 1.0)
	var dry: Dictionary = sim.fuel_run(t, best.p, 0.0, best.len, 1.0, 10.0, [], false)
	if dry.dry < 1 or dry.cost <= 0:
		return "10 l for %.0f l of way: no service call" % need
	var auto: Dictionary = sim.fuel_run(t, best.p, 0.0, best.len, 1.0, 10.0, [], true)
	if need > 10 and auto.ev.filter(func(e): return e.kind == "fill").is_empty() and auto.dry == 0:
		return "the driver did not fill up"
	# the player's stop: the first station on the way
	var on := []
	for j in range(0, best.p.size(), 2):
		var v := sim.node_at(best.p[j], best.p[j + 1])
		if sim.fst_at.has(v) and j > 0:
			on.append(sim.fst_at[v])
	if on.is_empty():
		return "no station along %.0f km" % (best.len * GameData.KM)
	var stop: Dictionary = sim.fuel_run(t, best.p, 0.0, best.len, 1.0, 10.0, [on[0]], false)
	if stop.ev.filter(func(e): return e.kind == "fill" and e.st == on[0]).is_empty():
		return "no stop at the station chosen"
	print("       %d stations, $%.2f–%.2f a litre; %.0f km: %d service calls with 10 l, %d with a stop at %s" % [sim.fst.size(), lo, hi, best.len * GameData.KM, dry.dry, stop.dry, sim.fst_name(on[0])])
	return ""


func test_dispatch_buys_fuel_on_the_way() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim: Sim = TSim._new_game(303)
	var v: Dictionary = sim.CO.veh[0]
	var cash0: float = sim.CO.cash
	for k in sim.CO.board.duplicate():
		var P: Dictionary = sim.co_plan(k)
		if P.ok and k.mode == "road" and not P.get("chain"):
			k._fauto = true
			sim.co_dispatch(k, P, true)
			break
	if v.st != "trip":
		return "nothing sent"
	if v.get("fl") == null:
		return "the tank is not kept"
	var j: Variant = null
	for x in sim.CO.jobs:
		if x.vids.has(v.id):
			j = x
	if j == null or j.get("fuel") == null:
		return "the trip has no fuel plan"
	for d in 6:
		for f in 8:
			sim.co_frame(f / 8.0)
		sim.co_day()
	var fills := 0
	for q in j.get("stops", []):
		if q.has("fuel") and not q.get("fh"):
			return "a station on the way was not paid"
		if q.has("fuel"):
			fills += 1
	print("       %s: tank %.0f → %.0f l, %d stops on the way, cash %d → %d" % [v.t, j.fuel.fl0, j.fuel.fl1, fills, cash0, sim.CO.cash])
	return ""
