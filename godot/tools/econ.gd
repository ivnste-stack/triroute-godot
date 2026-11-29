extends SceneTree
## The economy as it plays: the scenarios of the tests (tests/test_sim.gd — a company that sends what pays, with
## its fleet) and the network of terminals played by NetBot, month by month: the revenue, the fuel, the wages and
## management, the upkeep of the vehicles, the rest, the profit, and what a delivered order pays and burns.
## The company takes only what pays by the plan (a player would not send a trip that loses money); --naive plays
## the tests' policy as it is (it sends whatever can make the deadline).
##   godot --headless --path godot -s res://tools/econ.gd [-- --days=150 --seeds=777,303 --only=fleet,air --naive]

const TSim = preload("res://tests/test_sim.gd")
const D = preload("res://scripts/logistics/game_data.gd")
const SCEN := ["start", "fleet", "abroad", "staff", "ocean", "air"]
var naive := false
var trips := {}   # what the company took, by the kind of the order


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "true"
	var days := int(args.get("days", "150"))
	var seeds: Array = Array(String(args.get("seeds", "777,303")).split(",")).map(func(x): return int(x))
	naive = args.has("naive")
	var only: Array = Array(String(args.get("only", ",".join(SCEN + ["net"]))).split(","))
	print("%-14s %5s %9s %9s %9s %9s %9s %9s %9s %10s %6s %9s" % ["scenario", "month", "revenue", "fuel", "partners", "tolls", "wages", "upkeep", "other", "profit", "deliv", "cash"])
	for s in seeds:
		for sc in SCEN + ["net"]:
			if only.has(sc):
				_run(s, sc, days)
	quit()


func _run(seed_value: int, scenario: String, days: int) -> void:
	var sim: Sim
	if scenario == "net":
		var gen: Object = ClassDB.instantiate("TRWorldGen")
		var world: Dictionary = gen.generate(seed_value)
		sim = Sim.new()
		sim.setup(gen, seed_value, gen.generate_states(), gen.generate_board(), world)
		var ch := sim.start_choices()
		sim.co_init(ch[0].id)
		sim.co_set_hq(ch[0].id)
		sim.net_init()
	else:
		sim = TSim._new_game(seed_value)
		_setup(sim, scenario)
	var last_m: int = sim.date.m
	var tot := {"rev": 0.0, "fuel": 0.0, "part": 0.0, "toll": 0.0, "wage": 0.0, "up": 0.0, "other": 0.0, "profit": 0.0}
	var d0: int = sim.CO.cdel
	var okeys := {}
	for n in days:
		if sim.over:
			break
		if scenario == "net":
			NetBot.policy(sim)
		else:
			if naive:
				TSim._policy(sim, scenario)
			else:
				_policy(sim, scenario)
		for f in 8:
			sim.co_frame(f / 8.0)
		sim.co_day()
		if sim.date.m != last_m and sim.CO.lm != null:
			last_m = sim.date.m
			var m: Dictionary = sim.CO.lm
			var rev := sim.co_rev(m)
			var cost := sim.co_cost(m)
			var wage: float = m.wage + m.mgmt
			var part: float = m.get("part", 0)
			var toll: float = m.get("toll", 0)
			var other: float = cost - m.fuel - part - toll - wage - m.upkeep
			print("%-14s %5d %9d %9d %9d %9d %9d %9d %9d %10d %6d %9d" % ["%s %d" % [scenario, seed_value], sim.date.m, rev, m.fuel, part, toll, wage, m.upkeep, other, rev - cost, sim.CO.cdel - d0, sim.CO.cash])
			tot.rev += rev
			tot.fuel += m.fuel
			tot.part += part
			tot.toll += toll
			for key in m:
				if not key in ["local", "contract", "tender", "fuel", "part", "toll", "wage", "mgmt", "upkeep"] and (m[key] is float or m[key] is int):
					okeys[key] = okeys.get(key, 0.0) + m[key]
			tot.wage += wage
			tot.up += m.upkeep
			tot.other += other
			tot.profit += rev - cost
	for m in trips:
		var st: Dictionary = trips[m]
		print("    %-5s %4d orders: pay %8d  fuel %8d (%2d%%)  plan profit %8d  %5.1f t  load %3d%%  lead %5d km  main %5d km" % [m, st.n, st.pay / st.n, st.fuel / st.n, st.fuel / maxf(1, st.pay) * 100,
			st.profit / st.n, st.tons / st.n, st.fill / st.n * 100, st.lead / st.n * D.KM, st.main / st.n * D.KM])
	trips = {}
	var ok := okeys.keys().filter(func(x): return absf(okeys[x]) >= 1)
	ok.sort_custom(func(a, b): return okeys[a] > okeys[b])
	print("    other: ", ", ".join(ok.map(func(x): return "%s %d" % [x, okeys[x]])))
	var dl: int = sim.CO.cdel - d0
	print("%-14s %5s %9d %9d %9d %9d %9d %9d %9d %10d %6d %9d   fuel %.0f%% of revenue, margin %.0f%%%s" % ["%s %d" % [scenario, seed_value], "all", tot.rev, tot.fuel, tot.part, tot.toll, tot.wage, tot.up, tot.other, tot.profit, dl, sim.CO.cash,
		tot.fuel / maxf(1, tot.rev) * 100, tot.profit / maxf(1, tot.rev) * 100, " — OVER" if sim.over else ""])


func _setup(sim: Sim, scenario: String) -> void:
	var SC: Dictionary = {"fleet": {"cash": 250000.0, "tier": 2, "staff": {"driver": 8}, "veh": ["ltruck", "ltruck", "van", "van", "van", "truck", "truck"]},
		"abroad": {"cash": 2e6, "tier": 4, "staff": {"driver": 12, "rail": 6}, "veh": ["truck", "truck", "truck", "rtrain", "reefer", "ltruck", "van", "train", "train"]},
		"staff": {"cash": 250000.0, "tier": 2, "staff": {"driver": 8}, "veh": ["ltruck", "ltruck", "van", "van", "van", "truck", "truck"]},
		"ocean": {"cash": 5e7, "tier": 5, "staff": {"driver": 16, "rail": 8, "sailor": 40}, "veh": ["truck", "truck", "truck", "truck", "train", "train"]},
		"air": {"cash": 2e8, "tier": 6, "staff": {"driver": 16, "pilot": 30}, "veh": ["plane", "plane", "turbo", "truck", "truck", "truck"]}}.get(scenario, {})
	if SC:
		sim.CO.cash = SC.cash
		sim.CO.tier = SC.tier
		for vt in SC.veh:
			sim.CO.veh.append({"id": sim.CO.uid, "t": vt, "loc": sim.CO.hq, "st": "idle", "cond": 100.0, "km": 0.0})
			sim.CO.uid += 1
		if not naive:   # the crews the vehicles need and a fifth more, as a player would hire (the tests overstaff)
			var need := {}
			for vt in SC.veh + (["feeder", "ship", "feeder"] if scenario == "ocean" else []):
				var T: Dictionary = D.VT[vt]
				need[T.role] = need.get(T.role, 0) + T.get("crew", 1)
			for r in need:
				SC.staff[r] = int(ceil(need[r] * 1.2))
		sim.CO.staff.merge(SC.staff, true)
		sim.CO.mgr.cto = sim.CO.cand.cto[0].duplicate()
		sim.CO.cand.erase("cto")
		sim.CO.auto = true
	if scenario == "ocean":
		var H: Dictionary = sim.PL[sim.CO.hq]
		var L: Array = sim.PL.filter(func(p): return p.port != null and p.land == H.land)
		Sim._stable_sort(L, func(a, b): return JS.hypot(a.x - H.x, a.z - H.z) - JS.hypot(b.x - H.x, b.z - H.z))
		var P: Variant = H if H.port != null else (L[0] if L.size() else null)
		if P != null:
			if P.id != sim.CO.hq:
				sim.CO.hubs.append({"pid": P.id, "lvl": 1, "share": .04, "mk": 0})
			for vt in ["feeder", "ship", "feeder"]:
				sim.CO.veh.append({"id": sim.CO.uid, "t": vt, "loc": P.id, "st": "idle", "cond": 100.0, "km": 0.0})
				sim.CO.uid += 1
	if scenario == "staff":
		sim.auto_choice = 1
		sim.CO.wageLv = .7


## the tests' policy, but only what the plan says pays
func _policy(sim: Sim, scenario: String) -> void:
	if scenario == "fleet" and sim.CO.tenders.is_empty() and sim.CO.get("toff", []).size():
		sim.co_tender_take(sim.CO.toff[0].id)
	var L: Array = sim.CO.board.duplicate()
	Sim._stable_sort(L, func(a, b): return b.pay - a.pay)
	for k in L:
		var P: Dictionary = sim.co_plan(k)
		if P.ok and not P.late and P.profit > 0:
			var st: Dictionary = trips.get_or_add(k.mode, {"n": 0, "pay": 0.0, "fuel": 0.0, "profit": 0.0, "lead": 0.0, "main": 0.0, "tons": 0.0, "fill": 0.0})
			st.n += 1
			st.pay += k.pay * P.payK
			st.fuel += P.fuel
			st.profit += P.profit
			st.tons += k.tons
			var ch: Array = P.get("chain", [P])
			for c in ch:
				if c.get("main") != null:
					st.lead += c.lead
					st.main += c.main.len
					st.fill += k.tons / (D.VT[c.t].cap * c.n) / ch.size()
			k._fauto = true   # a player who plans the stops at the filling stations
			sim.co_dispatch(k, P, true)
	var ks: Array = []
	if scenario == "abroad" or scenario == "ocean":
		ks = sim.CO.board.filter(func(x): return x.get("legs") != null)
	elif scenario == "air":
		ks = sim.CO.board.filter(func(x): return x.get("multi") != null)
	Sim._stable_sort(ks, func(a, b): return b.pay - a.pay)
	if ks.size():
		var k: Dictionary = ks[0]
		var pts: Array = sim.lp_order(k, "urg") if scenario == "air" else [k.from] + k.legs.map(func(x): return x.b)
		var LP := {"k": k, "pts": pts, "modes": pts.slice(1).map(func(_p): return "air") if scenario == "air" else k.legs.map(func(x): return x.m), "veh0": null}
		var C: Dictionary = sim.lp_calc(LP)
		if C.done and C.get("bad") == null and C.legs.size() and C.legs.size() == C.get("groups", C.legs.size()) and sim.lp_block(LP, C) == null and C.net > 0:
			sim.lp_go(LP)
