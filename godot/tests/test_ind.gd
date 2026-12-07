extends RefCounted

## «Альтернатива» as the logistics of industry (scripts/logistics/net_ind.gd, net_auto.gd): concerns with plants
## in several countries and the flows between them; the exchange offers long contracts (tonnes a month for
## months or years) instead of one-off orders; the world is open (no licences or permits); the vehicles given to a
## hub carry the contracts' shipments by themselves; the month settles each contract; a saved game goes on
## exactly like the one that kept running.

const TN = preload("res://tests/test_net.gd")


static func _game(seed_value: int) -> Sim:
	var sim: Sim = TN._game(seed_value)
	NetInd.init(sim)
	return sim


static func _days(sim: Sim, n: int, bot: bool = true) -> void:
	for d in n:
		if bot and d % 5 == 0:
			NetInd.bot(sim)
		for f in 8:
			sim.co_frame(f / 8.0)
		sim.co_day()


func test_world_of_plants_and_contract_offers() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	if not NetInd.on(sim):
		return "the industry is not on"
	var I := NetInd.of(sim)
	if I.corp.size() < 10 or I.pl.size() < 40 or I.ln.size() < 100:
		return "a thin industry: %d concerns, %d plants, %d links" % [I.corp.size(), I.pl.size(), I.ln.size()]
	var lands := {}
	var other := 0
	for L in I.ln:
		var a: Dictionary = sim.PL[I.pl[L.a].pid]
		var b: Dictionary = sim.PL[I.pl[L.b].pid]
		lands[a.land] = true
		if a.land != b.land:
			other += 1
	if lands.size() < 2 or other == 0:
		return "no flows between continents"
	if I.off.is_empty():
		return "no contracts on the exchange"
	for O in I.off:
		if int(O.months) < 3 or float(O.tpm) <= 0 or float(O.rate) <= 0:
			return "a contract with no term: %s" % O
		if O.mode == "air" and float(O.tpm) > 30:
			return "bulk freight by air: %s t/month of %s" % [O.tpm, O.p]
	if not sim.CO.board.is_empty() or sim.co_board_max() != 0:
		return "one-off orders on the board"
	# licences step by step: the home country's roads first; abroad the international licence and the permits
	if int(sim.CO.tier) != 1 or sim.perm_ok("adr"):
		return "the start: licence %d, ADR %s" % [sim.CO.tier, sim.perm_ok("adr")]
	var home: int = sim.PL[sim.CO.hq].cid
	var abroad: Array = I.off.filter(func(O): return sim.PL[O.from].cid != home or sim.PL[O.to].cid != home)
	if abroad.is_empty() or abroad.any(func(O): return NetInd.why(sim, O) == ""):
		return "a contract abroad without the international licence"
	if NetInd.take(sim, int(abroad[0].id)).get("tone", "") != "warn" or not I.ctr.is_empty():
		return "a contract abroad was taken"
	if sim.act_wp(sim.PL[abroad[0].to if sim.PL[abroad[0].to].cid != home else abroad[0].from].cid).get("tone", "") != "warn":
		return "a country's permit before the international licence"
	sim.CO.tier = 3
	var cid: int = sim.PL[abroad[0].to].cid if sim.PL[abroad[0].to].cid != home else sim.PL[abroad[0].from].cid
	sim.CO.cash = 1e6
	sim.act_wp(cid)
	sim.CO.wp[str(cid)].d = sim.day
	sim.wp_day()
	if not NetInd.cty_ok(sim, cid) or not sim.co_scope(sim.PL.filter(func(p): return p.cid == cid)[0]):
		return "the permit does not open the country"
	# no filling stations: the fuel is paid as the trips go
	if not sim.fst.is_empty() or sim.tanks_on():
		return "filling stations in the industry"
	# abroad the partners' terminals are not open: only the hubs the company buys
	for p in sim.PL:
		if p.cid != home and sim.n_kind(p.id) == "part":
			return "a partner's terminal abroad in %s" % p.name
	return ""


func test_contract_ships_and_the_hub_carries_it() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	var I := NetInd.of(sim)
	_days(sim, 1)
	if I.ctr.is_empty():
		return "the bot took no contract near the headquarters (%d offers)" % I.off.size()
	for v in sim.CO.veh:
		if NetAuto.hub_of(v) != sim.CO.hq:
			return "a vehicle is not given to the headquarters' dispatcher"
	_days(sim, 35)
	var sent := 0.0
	var ok := 0.0
	var rev := 0.0
	for C in I.ctr:
		sent += float(C.tot.sent)
		ok += float(C.tot.ok)
		rev += float(C.tot.rev)
	if sent <= 0:
		return "the plants shipped nothing"
	if ok <= 0 or rev <= 0:
		return "nothing delivered by the dispatcher: sent %.1f t, delivered %.1f t" % [sent, ok]
	if sim.CO.net.stat.done == 0:
		return "no consignment done"
	var hist := 0
	for C in I.ctr:
		hist += C.hist.size()
	if hist == 0:
		return "the month did not settle the contracts"
	return ""


func test_breaking_a_contract_costs_a_fine() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	var I := NetInd.of(sim)
	var av: Array = I.off.filter(func(O): return NetInd.why(sim, O) == "")
	if av.is_empty():
		return "no contract the company may take at the start"
	var O: Dictionary = av[0]
	NetInd.take(sim, int(O.id))
	if I.ctr.size() != 1 or I.off.has(O):
		return "the contract was not taken"
	var C: Dictionary = I.ctr[0]
	var cash: float = sim.CO.cash
	var rat: float = sim.CO.rating
	var fine: float = NetInd.end_fine(C, sim.day)
	NetInd.end(sim, int(C.id))
	if not I.ctr.is_empty():
		return "the contract is still on"
	if fine <= 0 or absf(cash - fine - sim.CO.cash) > 1:
		return "the fine %.0f: cash %.0f → %.0f" % [fine, cash, sim.CO.cash]
	if sim.CO.rating >= rat:
		return "breaking a contract did not cost rating"
	return ""


func test_saved_industry_goes_on() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var a := _game(777)
	_days(a, 20)
	var d: Dictionary = a.save_state()
	var gen: Object = ClassDB.instantiate("TRWorldGen")
	var world: Dictionary = gen.generate(777)
	var b := Sim.new()
	b.setup(gen, 777, gen.generate_states(), gen.generate_board(), world)
	b.load_state(d)
	if not NetInd.on(b):
		return "the loaded game lost the industry"
	_days(a, 20)
	_days(b, 20)
	if var_to_bytes(a.save_state()) != var_to_bytes(b.save_state()):
		return "after 20 more days: cash %d vs %d, contracts %d vs %d" % [int(a.CO.cash), int(b.CO.cash), NetInd.of(a).ctr.size(), NetInd.of(b).ctr.size()]
	return ""


## the windows of the mode (the exchange of contracts, the contracts, the industry, the terminals with the
## dispatcher, the company) are built from a running game with no script error, and «Укласти контракт» takes one
func test_windows_of_the_industry() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	_days(sim, 12)
	var I := NetInd.of(sim)
	var n0: int = I.ctr.size()
	var w := Windows.new(sim)
	for id in ["coJobs", "coCargo", "coInd", "coNet", "coHome"]:
		var body := VBoxContainer.new()
		w.build(id, body)
		if body.get_child_count() < 2:
			body.free()
			return "%s: only %d parts" % [id, body.get_child_count()]
		if id == "coJobs":
			var bs := []
			_buttons(body, bs)
			var take: Array = bs.filter(func(b): return b.text.begins_with("Укласти контракт") and not b.disabled)
			if take.is_empty():
				body.free()
				return "no «Укласти контракт» on the exchange"
			take[0].pressed.emit()
		body.free()
	if I.ctr.size() != n0 + 1:
		return "«Укласти контракт» took no contract (%d → %d)" % [n0, I.ctr.size()]
	return ""


static func _buttons(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Button:
			out.append(c)
		_buttons(c, out)
