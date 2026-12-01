extends RefCounted
## «Держава»: every state's picture, nobody self-sufficient, and the budget's split moves the country.


static func _game(seed_value: int) -> Sim:
	var gen: Object = ClassDB.instantiate("TRWorldGen")
	var world: Dictionary = gen.generate(seed_value)
	var sim := Sim.new()
	sim.setup(gen, seed_value, gen.generate_states(), gen.generate_board(), world)
	var ch := sim.start_choices()
	sim.co_init(ch[0].id)
	sim.co_set_hq(ch[0].id)
	sim.net_init()
	sim.road_rules = false
	Polity.init(sim)
	return sim


func test_states_have_a_full_picture() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	var specs := {}
	for cid in sim.states.size():
		var S := Polity.of(sim, cid)
		if S.is_empty():
			return "state %d has no picture" % cid
		var missing: int = S.dep.filter(func(d): return d <= 0).size()
		if missing < Polity.MIN_MISSING:
			return "%s lacks only %d resources: it makes nearly everything" % [sim.states[cid].name, missing]
		if S.dep[int(S.main)] <= 0:
			return "%s: its main resource is one it has none of" % sim.states[cid].name
		if Polity.budget(S) <= 0 or Polity.influence(S) <= 0 or Polity.geo(sim)[cid].tri <= 0:
			return "%s: a budget, influence or territory of nothing" % sim.states[cid].name
		specs[S.spec] = specs.get(S.spec, 0) + 1
	if specs.size() < 3:
		return "the states are all alike: %s" % specs
	print("       %d states; specialisations %s" % [sim.states.size(), specs])
	return ""


func test_budget_moves_the_country() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var a := _game(303)
	var b := _game(303)
	var me: int = int(a.CO.pol.me)
	# one spends on roads and schools, the other on the army only
	Polity.act_alloc(a, {"def": .05, "med": .15, "edu": .25, "inf": .3, "soc": .15})
	Polity.act_alloc(b, {"def": .6, "med": .3, "edu": .02, "inf": .02, "soc": .3})   # 124%: over the budget, mostly the army
	for m in 24:
		Polity.month(a)
		Polity.month(b)
	var A := Polity.of(a, me)
	var B := Polity.of(b, me)
	if not (A.gdp > B.gdp and A.unemp < B.unemp and A.mil < B.mil and A.tech > B.tech):
		return "2 years of roads and schools against the army alone: GDP %d / %d, jobless %.1f / %.1f, stability %d / %d, army %d / %d" % [A.gdp, B.gdp, A.unemp, B.unemp, A.stab, B.stab, A.mil, B.mil]
	if B.treasury >= A.treasury and B.debt <= A.debt:
		return "an overspent budget costs nothing"
	print("       2 years: GDP %d vs %d, jobless %.1f%% vs %.1f%%, stability %d%% vs %d%%" % [A.gdp, B.gdp, A.unemp, B.unemp, A.stab, B.stab])
	return ""
