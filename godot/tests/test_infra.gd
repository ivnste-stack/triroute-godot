extends RefCounted
## «Інфраструктура»: the generated world passes its own checks; with no networks of the player's the
## enterprises out of town stand idle and the settlements go without; all joined, the world's economy runs.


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
	InfWorld.init(sim)
	return sim


static func _count(I: Dictionary) -> Dictionary:
	var st := {}
	for e in I.ents:
		st[e.st] = int(st.get(e.st, 0)) + 1
	return st


func test_infra_world_runs() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	for r in InfWorld.check(sim):
		if not r[1]:
			return "generator check failed: %s — %s" % [r[0], r[2]]
	var I := InfWorld.of(sim)
	var out: Array = I.ents.filter(func(e): return not e.get("in", false))
	if out.size() > 400:
		return "%d enterprises out of town: too many marks on the map" % out.size()
	# no networks: everything out of town idle, the settlements grey and going without
	for d in 20:
		sim.co_day_begin()
	if out.any(func(e): return e.st != "off"):
		return "an enterprise works out of town with no connection"
	if I.cities.any(func(ct): return ct.st != "off"):
		return "a settlement looks connected with no network"
	var base := 0.0
	for ct in I.cities:
		base += float(ct.sat.get("energy", 1.0)) / I.cities.size()
	if base > .9:
		return "the settlements keep their energy with no power stations connected (%d%%)" % roundi(base * 100)
	# every enterprise linked to the nearest settlement, all the settlements of the world joined
	for e in out:
		e.link = InfWorld.near_city(I, e.x, e.z)
	for ct in I.cities:
		if int(ct.id) > 0:
			I.links.append([0, int(ct.id)])
	for d in 40:
		sim.co_day_begin()
	InfSim.month(sim)
	var st := _count(I)
	var ok: float = float(st.get("ok", 0)) / I.ents.size()
	if int(st.get("off", 0)) > 0:
		return "%d enterprises still off when linked" % int(st.off)
	if ok < .6:
		return "only %d%% of the enterprises work once joined: %s" % [roundi(ok * 100), st]
	print("       %d enterprises (%d out of town); all joined: %s" % [I.ents.size(), out.size(), st])
	return ""
