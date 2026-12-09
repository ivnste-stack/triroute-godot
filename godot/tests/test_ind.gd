extends RefCounted

## «Альтернатива» as the logistics of industry (scripts/logistics/net_ind.gd, net_auto.gd): concerns with plants
## in several countries and the flows between them; the exchange offers long contracts (tonnes a month for
## months or years) instead of one-off orders; the world is open (no licences or permits); the vehicles given to a
## hub carry the contracts' shipments by themselves; the month settles each contract; a saved game goes on
## exactly like the one that kept running.

const TN = preload("res://tests/test_net.gd")
const D = preload("res://scripts/logistics/game_data.gd")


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
	var av: Array = I.off.filter(func(O): return NetInd.why(sim, O) == "" and not O.get("once"))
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


## the terminal's window: the runs laid by hand (the stops and what the vehicle does at each) — a bad one is
## refused, «Призначити рейс» puts a consignment that arrived in the terminal on a run with a vehicle, the run
## leaves it at the stop that unloads it; the window, the assign panel and the editor build with no error
func test_runs_laid_by_hand_carry_terminal_cargo() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	var I := NetInd.of(sim)
	var hq: int = sim.CO.hq
	var av: Array = I.off.filter(func(O): return NetInd.why(sim, O) == "" and int(O.to) != hq and int(O.from) != int(O.to) and not O.get("once"))
	if av.is_empty():
		return "no contract to take"
	NetInd.take(sim, int(av[0].id))
	var C: Dictionary = I.ctr[0]
	var from: int = int(C.from)
	var to: int = int(C.to)
	# taken: no automatic way — nothing ships until the player's run joins the towns
	if NetInd.live(C):
		return "the contract is in work with no route"
	C.next = sim.day
	NetInd.day(sim)
	if sim.CO.net.cs.any(func(c): return int(c.k.get("ictr", -1)) == int(C.id)):
		return "a contract with no route shipped"
	# bad runs
	for bad in [{"m": "road", "stops": [hq], "act": ["load"]}, {"m": "road", "stops": [hq, hq], "act": ["load", "unload"]},
			{"m": "road", "stops": [hq, to], "act": ["load", "pass"]}, {"m": "road", "stops": [hq, to], "act": ["unload", "unload"]}]:
		if NetRoutes.check(sim, bad) == "" or NetRoutes.save(sim, bad).tone != "warn":
			return "a bad run saved: %s" % [bad]
	if not NetRoutes.all(sim).is_empty():
		return "a bad run is kept"
	var st: Array = [hq] + ([from] if from != hq else []) + [to, hq]
	var act: Array = ["load"] + (["load"] if from != hq else []) + ["both", "unload"]
	var ti: int = st.find(to)
	NetRoutes.save(sim, {"id": -1, "m": "road", "stops": st, "act": act})
	if not NetInd.live(C) or float(C.next) > sim.day + 1:
		return "the route was laid but the contract did not start"
	C.next = sim.day
	NetInd.day(sim)
	var cs: Array = sim.CO.net.cs.filter(func(c): return int(c.k.get("ictr", -1)) == int(C.id))
	if cs.is_empty():
		return "the contract shipped nothing"
	var c: Dictionary = cs[0]
	c.at = hq   # arrived in the terminal
	c.st = "ready"
	# a run that only passes the consignee does not take the cargo; one that unloads there does
	var R: Dictionary = NetRoutes.all(sim)[0]
	R.act[ti] = "pass"
	if not NetRoutes.for_cs(sim, c).is_empty():
		return "a run that passes the consignee took its cargo"
	R.act[ti] = "both"
	var opts := NetRoutes.for_cs(sim, c)
	if opts.size() != 1 or int(opts[0].off) != ti:
		return "the run does not leave the cargo at its consignee: %s" % [opts]
	if NetRoutes.at(sim, hq).size() != 1 or NetRoutes.at(sim, to).size() != 1:
		return "the run is not listed at its terminals"
	# the window: the cargo with «Призначити рейс», the assign panel, the editor of a new run (no editing or
	# deleting of the runs there)
	var w := Windows.new(sim)
	var tw := TermWin.new(w)
	var box: Control = tw.terminal(hq, func(): pass)
	var bs := []
	_buttons(box, bs)
	if not bs.any(func(b): return b.text == "Призначити рейс"):
		box.free()
		return "no «Призначити рейс» in the terminal's window"
	bs.filter(func(b): return b.text == "Призначити рейс")[0].pressed.emit()   # the click itself rebuilds the window
	bs = []
	_buttons(box, bs)
	var go: Array = bs.filter(func(b): return b.text == "Відправити рейс")
	if go.is_empty() or go[0].disabled:
		box.free()
		return "the assign panel cannot send the run"
	if bs.any(func(b): return b.text in ["Змінити рейс", "Змінити"] or b.tooltip_text == "Видалити рейс"):
		box.free()
		return "the terminal's window still edits or deletes runs"
	bs.filter(func(b): return b.text == "Новий рейс")[0].pressed.emit()
	bs = []
	_buttons(box, bs)
	var has_save: bool = bs.any(func(b): return b.text == "Зберегти рейс")
	box.free()
	if not has_save:
		return "the run editor did not open"
	# sent with the truck of the headquarters, the cargo reaches its consignee
	var vs: Array = sim.net_idle_at(hq, "road")
	if vs.is_empty():
		return "no free truck at the headquarters"
	var done0: int = int(sim.CO.net.stat.done)
	var res: Dictionary = NetRoutes.go(sim, R, 0, int(vs[0].id), [c.id])
	if res.tone != "good" or int(c.run) < 0:
		return "the run was not sent: %s" % [res]
	_days(sim, 12, false)
	if int(sim.CO.net.stat.done) <= done0 or sim.CO.net.cs.has(c) and c.st != "done":
		return "the cargo did not reach %s: %s at %s" % [sim.PL[to].name, c.st, sim.PL[c.at].name]
	return ""


## a contract taken waits for the player's run (PLAN_DAYS), then goes back to the concern; the exchange also
## has one-off shipments: «Взяти вантаж» puts one consignment at the sender at once
func test_contract_waits_for_a_route_and_one_offs() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	var I := NetInd.of(sim)
	var av: Array = I.off.filter(func(O): return NetInd.why(sim, O) == "" and not O.get("once"))
	if av.is_empty():
		return "no contract to take"
	NetInd.take(sim, int(av[0].id))
	var C: Dictionary = I.ctr[0]
	_days(sim, NetInd.PLAN_DAYS + 1, false)
	if I.ctr.has(C):
		return "a contract with no route is still on after %d days" % NetInd.PLAN_DAYS
	if float(C.tot.sent) > 0:
		return "a contract with no route shipped %.1f t" % C.tot.sent
	var once: Array = I.off.filter(func(O): return O.get("once") and NetInd.why(sim, O) == "")
	for d in 30:
		if once.size():
			break
		_days(sim, 1, false)
		once = I.off.filter(func(O): return O.get("once") and NetInd.why(sim, O) == "")
	if once.is_empty():
		return "no one-off shipment on the exchange"
	var O: Dictionary = once[0]
	if not NetInd.kinds(sim, O).once:
		return "a one-off is not in «Разові»"
	var n0: int = sim.CO.net.cs.size()
	var res := NetInd.take(sim, int(O.id))
	var c: Dictionary = sim.CO.net.cs.back() if sim.CO.net.cs.size() > n0 else {}
	if res.tone != "good" or c.is_empty() or int(c.k.from) != int(O.from) or absf(float(c.k.pay) - float(O.pay)) > .5 or I.off.has(O):
		return "«Взяти вантаж» put no consignment: %s" % [res]
	return ""


## «Автоматичне відправлення»: the contract's route laid with a vehicle; on, the vehicle is kept for the contract
## (no other run gets it) and goes by itself with every shipment
func test_contract_auto_dispatch_keeps_its_vehicle() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	var I := NetInd.of(sim)
	var hq: int = sim.CO.hq
	var av: Array = I.off.filter(func(O): return NetInd.why(sim, O) == "" and not O.get("once") and int(O.from) != int(O.to))
	if av.is_empty():
		return "no contract to take"
	NetInd.take(sim, int(av[0].id))
	var C: Dictionary = I.ctr[0]
	if NetInd.set_auto(sim, int(C.id), true).tone != "warn" or C.get("auto", false):
		return "auto dispatch with no route and no vehicle"
	var v: Dictionary = sim.CO.veh[0]
	var a: int = C.from
	var b: int = C.to
	var stops: Array = [hq] + ([a] if a != hq else []) + [b] + ([hq] if b != hq else [])
	var act: Array = ["load"]
	for i in range(1, stops.size()):
		act.append("unload" if i == stops.size() - 1 or int(stops[i]) == b else "load")
	NetRoutes.save(sim, {"id": -1, "m": "road", "stops": stops, "act": act, "vid": int(v.id), "ctr": int(C.id)})
	if not NetInd.live(C):
		return "the contract's route did not start it"
	NetInd.set_auto(sim, int(C.id), true)
	if not NetInd.locked(sim).has(int(v.id)) or sim.net_idle_at(int(v.loc)).has(v):
		return "the contract's vehicle is still free for other runs"
	var done0: int = int(sim.CO.net.stat.done)
	for d in 25:   # the contract's shipments go with its own vehicle only, never with another
		_days(sim, 1, false)
		for r in sim.CO.net.runs:
			if int(r.vid) == int(v.id):
				continue
			for c in sim.CO.net.cs:
				if int(c.run) == int(r.id) and int(c.k.get("ictr", -1)) == int(C.id):
					return "a shipment of the contract on a run of another vehicle (#%d)" % int(r.vid)
	if float(C.tot.sent) <= 0 or float(C.tot.ok) <= 0 or int(sim.CO.net.stat.done) <= done0:
		return "the vehicle on auto dispatch carried nothing: sent %.1f t, on time %.1f t" % [C.tot.sent, C.tot.ok]
	NetInd.set_auto(sim, int(C.id), false)
	if NetInd.locked(sim).has(int(v.id)):
		return "the vehicle stays kept after auto dispatch is off"
	return ""


## a run may not go to or through a country the company may not work in yet (no international licence or
## permit): the editor refuses it, the road at home goes round such a country
func test_routes_keep_to_open_countries() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	var home: int = int(sim.PL[sim.CO.hq].cid)
	var A: int = int(sim.CO.hq)
	var B := -1
	for p in sim.PL:
		if int(p.cid) != home and not NetInd.cty_ok(sim, int(p.cid)) and sim.node_ok("road", p) and sim.co_route("road", A, int(p.id)) != null:
			B = int(p.id)
			break
	if B < 0:
		return "no closed foreign town"
	var R := {"m": "road", "stops": [A, B], "act": ["load", "unload"]}
	if NetRoutes.check(sim, R) == "":
		return "a run to a closed country passes the check"
	var x: Variant = sim.co_route("road", A, B)
	if sim.ind_path_why(x.p) == "":
		return "the way abroad crosses no closed country"
	for p in sim.PL:   # the home roads: none crosses a closed country
		if int(p.cid) == home and int(p.id) != A and sim.node_ok("road", p):
			var r: Variant = sim.net_leg_route("road", A, int(p.id), [])
			if r != null and sim.ind_path_why(r.p) != "":
				return "the home road %s → %s goes through %s" % [sim.PL[A].name, p.name, sim.ind_path_why(r.p)]
	return ""


## tenders: locked before the licence «Вантажні перевезення»; then a bid, and when the bids close the lowest
## rate gets the contract (at that rate) or the player loses it
func test_tenders_from_the_second_licence() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	var I := NetInd.of(sim)
	sim.CO.tier = 1
	var O := _tender(sim, [])
	if O.is_empty():
		return "no tender in 80 days"
	if not NetInd.kinds(sim, O).tender or int(O.months) < 12:
		return "a tender is not in «Тендери» or short"
	if NetInd.why(sim, O).find("Тендер") < 0:
		return "a tender is open before the licence: «%s»" % NetInd.why(sim, O)
	if NetInd.take(sim, int(O.id)).get("tone", "") == "good":
		return "a tender was taken as a contract"
	sim.CO.tier = NetInd.TENDER_TIER
	var why := NetInd.why(sim, O)
	if why != "":
		return "a tender is locked with the licence: %s" % why
	var n0: int = I.ctr.size()
	NetInd.bid(sim, int(O.id), NetInd.BID_K[2])
	if absf(float(O.bid) - float(O.ceil) * NetInd.BID_K[2]) > .02:
		return "the bid is %s, not %s" % [O.bid, float(O.ceil) * NetInd.BID_K[2]]
	O.bids = 0   # nobody else: the player wins
	O.exp = sim.day
	_days(sim, 1, false)
	if I.ctr.size() != n0 + 1 or absf(float(I.ctr.back().rate) - float(O.bid)) > .02 or NetInd.live(I.ctr.back()):
		return "a won tender made no contract at the bid's rate waiting for a route"
	var O2 := _tender(sim, [int(O.id)])
	if O2.is_empty():
		return "no second tender"
	NetInd.bid(sim, int(O2.id), 1.0)
	O2.bids = 60   # many bidders under the ceiling: the player's ceiling rate loses
	O2.exp = sim.day
	var n1: int = I.ctr.size()
	_days(sim, 1, false)
	if I.ctr.size() != n1 or I.off.has(O2):
		return "a lost tender made a contract or stays on the exchange"
	return ""


## the exchange: about OPEN_SHARE of the offers the company may take now, the rest locked by licences and permits
func test_exchange_mostly_open() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	var I := NetInd.of(sim)
	var shares := []
	for d in 40:
		_days(sim, 1, false)
		if d % 10 == 9:
			var ok: int = I.off.filter(func(O): return NetInd.why(sim, O) == "").size()
			shares.append(float(ok) / maxf(1.0, I.off.size()))
			if I.off.size() < 10:
				return "only %d offers on the exchange" % I.off.size()
	for x in shares:
		if x < NetInd.OPEN_SHARE - .12:
			return "the share the company may take is %s, not ≈ %.0f%%" % [shares, NetInd.OPEN_SHARE * 100]
	if shares.all(func(x): return x > .97):
		return "nothing locked on the exchange: %s" % [shares]
	return ""


## a tender the licence «Вантажні перевезення» opens (none of `not_ids`), waiting up to 40 days with that licence
## «Відмовитись»: free within a day of taking a cargo, after that the fine; every hub has its code (the country's
## letter, two digits, the town's letter, the level); «Гараж» → «Закріпити транспорт» → «Сюди» gives the vehicle
## to the hub
func test_drop_codes_and_the_garage() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	var CO: Dictionary = sim.CO
	var k := {"id": CO.uid, "from": int(CO.hq), "to": int(CO.hq), "cg": sim.cargo_i.keys()[0], "tons": 5.0, "pay": 4000.0, "dlDays": 9.0, "mode": "road", "risk": .3, "minR": 0, "len": 100.0, "net": 1, "once": 1}
	CO.uid += 1
	var c: Dictionary = sim._take(k)
	var cash0: float = CO.cash
	var r0: float = CO.rating
	sim.act_net_drop(int(c.id))
	if CO.net.cs.has(c) or CO.cash != cash0 or CO.rating != r0:
		return "dropped on the first day: still there or fined (%.0f → %.0f)" % [cash0, CO.cash]
	var k2: Dictionary = k.duplicate()
	k2.id = CO.uid
	CO.uid += 1
	var c2: Dictionary = sim._take(k2)
	c2.t0 = sim.co_now() - 2.0
	sim.act_net_drop(int(c2.id))
	if CO.net.cs.has(c2) or absf(cash0 - CO.cash - 1200.0) > 1 or CO.rating >= r0:
		return "dropped after two days: no fine (%.0f → %.0f, rating %.2f → %.2f)" % [cash0, CO.cash, r0, CO.rating]
	var code: String = sim.n_code(int(CO.hq))
	var rx := RegEx.create_from_string("^.\\d\\d.\\d$")
	if rx.search(code) == null or not code.ends_with(str(int(sim.hub_at(int(CO.hq)).lvl))) or code[0] != String(sim.states[sim.PL[int(CO.hq)].cid].name)[0].to_upper():
		return "a bad hub code «%s»" % code
	var road: Array = CO.veh.filter(func(v): return D.VT[v.t].mode == "road")
	if road.is_empty():
		return "no truck"
	var v: Dictionary = road[0]
	NetAuto.give(sim, int(v.id), -1)
	var w := Windows.new(sim)
	var box := NetWin.new(w).manage(int(CO.hq), func(): pass)
	var bs := []
	_buttons(box, bs)
	var pb: Array = bs.filter(func(b): return b.text == "Закріпити транспорт")
	if pb.is_empty():
		box.free()
		return "no «Закріпити транспорт» in «Керування хабом»"
	pb[0].pressed.emit()
	bs = []
	_buttons(box, bs)
	var here: Array = bs.filter(func(b): return b.text == "Сюди" and not b.is_queued_for_deletion())
	if here.is_empty():
		box.free()
		return "«Закріпити транспорт» lists no vehicle"
	here[0].pressed.emit()
	box.free()
	if NetAuto.vehs(sim, int(CO.hq)).is_empty():
		return "«Сюди» gave no vehicle to the hub"
	return ""


## the other carriers: terminals in towns, some at the player's home, more of them month by month; the board
## with a town picked on the map shows only the offers from it and to it
func test_rivals_and_the_town_board() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	var R: Array = sim.rivals()
	if R.size() < 3 or R.any(func(c): return c.get("pts", []).size() < 3 or String(c.get("col", "")) == ""):
		return "the carriers have no terminals"
	var home: int = int(sim.PL[sim.CO.hq].cid)
	if not R.any(func(c): return c.pts.any(func(p): return int(sim.PL[int(p)].cid) == home)):
		return "no carrier at the player's home"
	var n0: int = NetLayer._rival_n(sim)
	for m in 6:
		sim.rivals_month()
	if NetLayer._rival_n(sim) <= n0:
		return "the carriers do not grow"
	var I := NetInd.of(sim)
	var twn: int = int(I.off[0].from)
	var w := Windows.new(sim)
	NetWin.town = twn
	NetWin.cty = int(sim.PL[twn].cid)
	var body := VBoxContainer.new()
	IndWin.new(w).board(body)
	NetWin.town = -1
	NetWin.cty = -1
	var head := false
	for ch in _all(body):
		if ch is Label and String(ch.text).begins_with(("Вантажі міста " + sim.PL[twn].name).to_upper()):
			head = true
	body.free()
	if not head:
		return "the board with a town picked has no «Вантажі міста»"
	return ""


static func _all(n: Node) -> Array:
	var out := []
	for c in n.get_children():
		out.append(c)
		out.append_array(_all(c))
	return out


static func _tender(sim: Sim, not_ids: Array) -> Dictionary:
	var t0: int = int(sim.CO.tier)
	for d in 80:   # a tender comes about once in ten days, some of them abroad
		sim.CO.tier = NetInd.TENDER_TIER
		for O in NetInd.of(sim).off:
			if O.get("tender") and not not_ids.has(int(O.id)) and NetInd.why(sim, O) == "":
				sim.CO.tier = t0
				return O
		_days(sim, 1, false)   # with the licence: the exchange counts the tenders among what the company may take
		sim.CO.tier = t0
	return {}


static func _buttons(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c.is_queued_for_deletion():   # a window rebuilt: the old parts go at the end of the frame
			continue
		if c is Button:
			out.append(c)
		_buttons(c, out)
