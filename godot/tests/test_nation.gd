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
