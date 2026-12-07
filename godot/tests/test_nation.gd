extends RefCounted
## «Країна»: the player governs one state, the bots the rest — their characters and first networks, the
## international roads, the trade along the lines and the embargo that stops it, the war that takes land and the
## peace that keeps it, the cards of decisions.

const TI = preload("res://tests/test_infra.gd")


static func _nat(seed_value: int) -> Sim:
	var sim: Sim = TI._game(seed_value)
	InfGov.init(sim, "free", "econ")
	return sim


static func _days(sim: Sim, n: int) -> void:
	for d in n:
		sim.co_day_begin()


func test_nation_start() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _nat(777)
	var G := InfGov.of(sim)
	var I := InfWorld.of(sim)
	var c0 := InfGov.me(sim)
	if c0 < 0 or not G.st.has(c0):
		return "no player's state"
	for c in G.st:
		if not InfGov.PERS.has(String(G.st[c].pers)):
			return "state %d has no character" % c
	var own := {}
	for kind in I.get("sown", {}):
		for ek in I.sown[kind]:
			own[int(I.sown[kind][ek])] = true
	if own.size() < 10:
		return "only %d states built lines at the start" % own.size()
	# the international roads: a road stretch on each side of a border between two neighbours
	var cross := 0
	for ek in I.sown.get("road", {}):
		var ab: Array = InfFlow.ends(String(ek))
		var sa := InfGov.node_state(sim, ab[0])
		var sb := InfGov.node_state(sim, ab[1])
		if sa >= 0 and sb >= 0 and sa != sb:
			cross += 1
	if cross < 5:
		return "only %d road stretches cross a border" % cross
	if G.tr.is_empty():
		return "no trade treaty between neighbours at the start"
	if InfGov.cash(sim, c0) <= 0 or InfGov.revenue(sim, c0) <= 0:
		return "the player's state starts without money or revenue"
	return ""


func test_nation_embargo_stops_trade() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _nat(777)
	var G := InfGov.of(sim)
	var c0 := InfGov.me(sim)
	_days(sim, 16)
	# the bots' biggest trade
	var best := ""
	for k in G.td:
		var ab: PackedStringArray = String(k).split(">")
		if int(ab[0]) == c0 or int(ab[1]) == c0:
			continue
		if best == "" or float(G.td[k]) > float(G.td[best]):
			best = k
	if best == "":
		return "no trade between the states after 16 days"
	var a := int(best.split(">")[0])
	var b := int(best.split(">")[1])
	var before := InfDip.trade_with(sim, a, b)
	InfDip.sanction(sim, b, a, "emb", "", true)
	if InfDip.sanctions_on(sim, a).is_empty():
		return "the embargo was not laid"
	_days(sim, 16)
	var after := InfDip.trade_with(sim, a, b)
	if after > before * .4:
		return "the embargo did not stop the trade: $%d → $%d a day" % [roundi(before), roundi(after)]
	return ""


func test_nation_war_and_peace() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _nat(777)
	var G := InfGov.of(sim)
	var c0 := InfGov.me(sim)
	var a := -1
	var b := -1
	for x in G.st:
		if x == c0:
			continue
		for y in G.st:
			if y != c0 and y != x and InfWar.has_front(sim, x, y):
				a = x
				b = y
				break
		if a >= 0:
			break
	if a < 0:
		return "no two neighbouring bots"
	InfWar.declare(sim, a, b)
	if not InfWar.at_war(sim, a, b):
		return "the war was not declared"
	InfGov.S(sim, a).army = float(InfGov.S(sim, b).army) * 8.0 + 50.0
	for m in 2:
		InfWar.month(sim)
	var held := 0
	for t in G.occ:
		if int(G.occ[t]) == a and InfGov.owner(sim, int(t)) == b:
			held += 1
	if held == 0:
		return "a far stronger army took no land in two months"
	var w: Variant = null
	for x in G.wars:
		if (int(x.a) == a and int(x.b) == b):
			w = x
	if w == null:
		return "the war ended by itself"
	InfWar.end(sim, w, "annex")
	if InfWar.at_war(sim, a, b):
		return "the peace did not end the war"
	var ann := 0
	for t in G.ann:
		if int(G.ann[t]) == a and InfGov.owner(sim, int(t)) == a:
			ann += 1
	if ann == 0:
		return "the annexed land did not pass to the winner"
	return ""


func test_nation_cards() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _nat(777)
	var G := InfGov.of(sim)
	var c0 := InfGov.me(sim)
	var c := -1
	for x in G.st:
		if x != c0 and not InfDip.has_tr(sim, c0, x, "nap"):
			c = x
			break
	InfOps.offer(sim, c, "nap")
	if G.cards.size() != 1:
		return "the offer made no card"
	InfOps.act_card(sim, int(G.cards[0].id), 0)
	if not G.cards.is_empty() or not InfDip.has_tr(sim, c0, c, "nap"):
		return "the card's first choice did not sign the treaty"
	# an unanswered card takes its last choice when its time runs out
	InfOps.offer(sim, c, "trade" if not InfDip.has_tr(sim, c0, c, "trade") else "build")
	G.cards[0].until = int(InfWorld.of(sim).day)
	_days(sim, 2)
	if not G.cards.is_empty():
		return "an expired card stayed"
	return ""


## each state starts with its legacy networks: its towns joined by roads, passenger routes and a grid, its works
## near a town joined to it — most of them work from the first month; «Ресурси країни» shows why the rest do not
func test_nation_legacy_and_resources() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _nat(777)
	var I := InfWorld.of(sim)
	var c0 := InfGov.me(sim)
	for kind in ["road", "power", "pass"]:
		if InfRoads.edges(I, kind).is_empty():
			return "the player's state starts with no %s lines" % kind
	var near := 0
	var linked := 0
	for e in I.ents:
		if e.get("in", false) or e.k == "oil_rig":
			continue
		var ct: int = InfWorld.near_city(I, float(e.x), float(e.z), int(e.cid))
		if ct < 0 or InfWorld.dist_km(float(e.x), float(e.z), float(I.cities[ct].x), float(I.cities[ct].z)) > InfAI.LEG_KM * .8:
			continue
		near += 1
		if int(e.g) >= 0:
			linked += 1
	if near == 0 or float(linked) / near < .85:
		return "only %d of %d works near a town are on a network at the start" % [linked, near]
	_days(sim, 30)
	var mine: Array = I.ents.filter(func(e): return int(e.cid) == c0)
	var run: int = mine.filter(func(e): return e.st == "ok" or e.st == "short").size()
	if float(run) / maxi(1, mine.size()) < .6:
		return "only %d of the player's %d works run after a month" % [run, mine.size()]
	var w := Windows.new(sim)
	var marks := [0]
	w.acted.connect(func(r): if r.has("inf_mark"): marks[0] += 1)
	for id in ["natRes", "natGov"]:
		var body := VBoxContainer.new()
		w.build(id, body)
		if body.get_child_count() < 3:
			body.free()
			return "%s: only %d parts" % [id, body.get_child_count()]
		if id == "natRes":
			var cs := []
			_buttons(body, cs)
			for c in cs:
				if not c.disabled:
					c.pressed.emit()
		body.free()
	if mine.any(func(e): return e.st != "ok") and marks[0] == 0:
		return "«Ресурси країни» marks nothing on the map"
	InfLayer.mark = []
	return ""


static func _buttons(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is BaseButton:
			out.append(c)
		_buttons(c, out)


## the trade across the borders: the points where the lines cross (open from the start between neighbours), a
## supply deal — its flows first, its price between the treasuries, its month reckoned — and a shut border
## that stops the flows through it; «Торгівля» builds and its buttons work
func test_nation_trade_points_and_deals() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _nat(777)
	var I := InfWorld.of(sim)
	var c0 := InfGov.me(sim)
	_days(sim, 6)
	var rc := InfTrade.reach(sim)
	if rc.is_empty():
		return "the player's lines reach no neighbour across an open point"
	# what crosses from a neighbour to the player by road
	var sp: Dictionary = InfGov.of(sim).get("sp", {})
	var best := ""
	var bv := 0.0
	for k in sp:
		var v: PackedStringArray = String(k).split("|")
		if v[0].ends_with(">%d" % c0) and InfSim.net_of(v[1]) == "road" and float(sp[k]) > bv:
			bv = float(sp[k])
			best = String(k)
	if best == "":
		return "nothing comes to the player across a border (spot %d)" % sp.size()
	var s := int(best.split(">")[0])
	var r := best.split("|")[1]
	var mk: float = float(I.price[r])
	var cash0: float = InfGov.cash(sim, s)
	var d := InfTrade.sign_deal(sim, s, c0, r, bv * .5, mk * 1.2, 6)
	_days(sim, 4)
	if float(d.got) <= 0:
		return "the deal got nothing delivered in 4 days"
	if InfGov.cash(sim, s) <= cash0:
		return "the seller got nothing over the market's price"
	_days(sim, 26)
	InfSim.month(sim)
	if int(d.m) != 5 or not InfTrade.mine(sim).has(d):
		return "the deal's month was not reckoned (%d months left)" % int(d.m)
	# shut the border with the seller: nothing of r comes from it any more
	InfTrade.act_point(sim, s, "", false)
	_days(sim, 4)
	var tdr: Dictionary = I.get("fl_last", {}).get("tdr", {})
	for k in tdr:
		if String(k).begins_with("%d>%d|" % [s, c0]) and float(tdr[k]) > 0:
			return "a shut border still lets %s through" % k
	InfTrade.act_point(sim, s, "", true)
	var w := Windows.new(sim)
	var body := VBoxContainer.new()
	w.build("natTrade", body)
	if body.get_child_count() < 4:
		body.free()
		return "«Торгівля»: only %d parts" % body.get_child_count()
	var cs := []
	_buttons(body, cs)
	for c in cs:
		if not c.disabled and c.text != "Розірвати":
			c.pressed.emit()
	body.free()
	var again := VBoxContainer.new()
	w.build("natTrade", again)
	again.free()
	return ""
