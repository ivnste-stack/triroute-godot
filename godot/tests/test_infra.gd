extends RefCounted
## «Інфраструктура»: the generated world passes its own checks, and after a month of days its economy runs —
## nearly every enterprise works and the settlements get their basic needs.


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


func test_infra_world_runs() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var sim := _game(777)
	for r in InfWorld.check(sim):
		if not r[1]:
			return "generator check failed: %s — %s" % [r[0], r[2]]
	for d in 30:
		sim.co_day_begin()
	InfSim.month(sim)
	var I := InfWorld.of(sim)
	var st := {}
	for e in I.ents:
		st[e.st] = int(st.get(e.st, 0)) + 1
	var ok: float = float(st.get("ok", 0)) / I.ents.size()
	if ok < .85:
		return "only %d%% of the enterprises work after a month: %s" % [roundi(ok * 100), st]
	var base := 0.0
	for ct in I.cities:
		base += float(ct.sat.get("base", 0.0)) / I.cities.size()
	if base < .9:
		return "the settlements get only %d%% of their basic needs" % roundi(base * 100)
	print("       %d enterprises %s; basic needs %d%%" % [I.ents.size(), st, roundi(base * 100)])
	return ""
