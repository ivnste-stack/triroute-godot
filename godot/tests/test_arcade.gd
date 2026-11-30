extends RefCounted
## «Аркада» (Arcade): orders go town → hub → town on the player's routes; the levels and the pay follow the delay.


static func _game(seed_value: int) -> Arcade:
	var gen: Object = ClassDB.instantiate("TRWorldGen")
	var world: Dictionary = gen.generate(seed_value)
	var sim := Sim.new()
	sim.setup(gen, seed_value, gen.generate_states(), gen.generate_board(), world)
	var ch := sim.start_choices()
	sim.co_init(ch[0].id)
	var big: int = ch[0].id   # the start in the country with the most towns: room for the network to grow
	var bn := 0
	for c in ch:
		var n: int = sim.PL.filter(func(p): return p.cid == sim.PL[c.id].cid).size()
		if n > bn:
			bn = n
			big = c.id
	var a := Arcade.new()
	a.start(sim, big)
	return a


## a player: every town of the network on a route with the capital (two towns a route), and a truck more where
## the queue is longest for its vehicles
static func _play(a: Arcade, days: float, extend: bool = true, log_every: float = 0.0) -> void:
	var t := 0.0
	var next_log := log_every
	while t < days and a.A.over == "":
		if extend:
			var on := {}
			for r in a.A.routes:
				for p in r.stops:
					on[p] = true
			var free: Array = a.A.towns.filter(func(p): return not on.has(p) and not a.is_hub(p))
			if free.size() and a.A.cash > 15000:
				var st := [a.A.hq, free.pop_front()]
				if free.size():
					st.append(free.pop_front())
				var res := a.act_route(st)
				if res.has("rid"):
					a.act_buy(res.rid, "truck")
			elif a.A.cash > 18000 and a.A.routes.size():
				var best: Variant = null
				var bq := -1.0
				for r in a.A.routes:
					var q := 0
					for pid in r.stops:
						q += a.waiting(pid).size()
					var k: float = float(q) / (1 + r.veh.size())
					if k > bq:
						bq = k
						best = r
				if best != null and bq > 4:
					a.act_buy(best.id, "truck")
			for h in a.A.hubs:   # a hub at its limit of vehicles: the next level
				if a.hub_veh(h) >= a.hub_lv(h).veh and a.A.cash > a.hub_cost(h) + 5000:
					a.act_hub(h)
		a.step(.05)
		t += .05
		if log_every > 0 and t >= next_log:
			next_log += log_every
			var ls := [0, 0, 0, 0]
			for pid in a.A.towns:
				ls[a.level(pid).l] += 1
			print("       day %4.1f  towns %2d  routes %d  veh %2d  open %3d  done %4d  lost %3d  cash %7d  rep %3.0f  levels %s  day +%d −%d" % [a.A.t, a.A.towns.size(), a.A.routes.size(), a.A.veh.size(),
				a.A.units.size(), a.A.stat.done, a.A.stat.lost, a.A.cash, a.A.rep, ls, a.A.last.in, a.A.last.out])


func test_orders_flow_through_the_hub() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var a := _game(777)
	if a.A.towns.size() < 3:
		return "only %d towns at the start" % a.A.towns.size()
	var hq: int = a.A.hq
	var other: int = a.A.towns[1]
	var res := a.act_route([hq, other])
	if not res.has("rid"):
		return "the route: %s" % res.get("d", "")
	if a.act_buy(res.rid, "van").tone != "good":
		return "no van bought"
	var bad := a.act_route([a.A.towns[1], a.A.towns[2]])
	if bad.has("rid"):
		return "a route without a hub accepted"
	# an order from the town to the capital and one from the capital to the town
	for i in 40:
		a.step(.05)
	var done0: int = a.A.stat.done
	_play(a, 4.0, false)
	if a.A.stat.done <= done0:
		return "nothing delivered in 4 days by a van between the capital and %s" % a.sim.PL[other].name
	for u in a.A.units:
		if u.v >= 0 and a.veh(u.v) == null:
			return "an order aboard a vehicle that is gone"
	print("       4 days, one van: %d delivered, cash %d, %d orders open" % [a.A.stat.done, a.A.cash, a.A.units.size()])
	return ""


func test_next_hop_goes_through_hubs() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var a := _game(777)
	var hq: int = a.A.hq
	var x: int = a.A.towns[1]
	var y: int = a.A.towns[2]
	var u := {"from": x, "to": y, "at": x}
	if a.next_of(u) != hq:
		return "from a town the order goes to its hub first"
	u.at = hq
	if a.next_of(u) != y:
		return "from the hub serving its town the order goes there"
	a.A.cash = 1e6
	a.act_hub(y)
	u.at = x
	if a.next_of(u) != a.hub_of(x):
		return "from a town to its own hub"
	u.at = hq
	if a.hub_of(x) == hq and a.next_of(u) != y:
		return "the town is a hub now: straight there"
	return ""


func test_levels_and_pay_follow_the_delay() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var a := _game(303)
	# nobody carries anything: the orders wait, the levels climb to red, orders are cancelled
	for i in 80:
		a.step(.05)
	var l0: int = a.level(a.A.towns[1]).l
	for i in 200:
		a.step(.05)
	var l1: int = a.level(a.A.towns[1]).l
	if l1 < 2 or l1 < l0:
		return "the level of a town nobody serves: %d → %d" % [l0, l1]
	if a.A.stat.lost == 0:
		return "nothing cancelled after %d days of waiting" % int(a.A.t)
	if a.A.rep >= 60:
		return "the reputation did not fall"
	return ""


func test_a_careful_player_earns() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var a := _game(777)
	_play(a, 30.0, true, 3.0)
	var s: Dictionary = a.A.stat
	print("       30 days: %d towns, %d routes, %d vehicles; %d delivered (%d express, %d late), %d cancelled; cash %d, reputation %.0f" % [a.A.towns.size(),
		a.A.routes.size(), a.A.veh.size(), s.done, s.express, s.late, s.lost, a.A.cash, a.A.rep])
	if a.A.over != "":
		return "game over: %s" % a.A.over
	if s.done < 100:
		return "only %d delivered" % s.done
	return ""
