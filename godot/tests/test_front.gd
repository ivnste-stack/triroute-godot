extends RefCounted
## «Фронт» (test mode): the land of the lattice triangles, waves of units, cities and upgrades for experience, bots.


static func _game(seed_value: int) -> Front:
	var gen: Object = ClassDB.instantiate("TRWorldGen")
	var world: Dictionary = gen.generate(seed_value)
	var sim := Sim.new()
	sim.setup(gen, seed_value, gen.generate_states(), gen.generate_board(), world)
	var ch := sim.start_choices()
	sim.co_init(ch[0].id)
	var p: Dictionary = sim.PL[ch[0].id]
	var fr := Front.new()
	fr.start(sim, int(p.cid), PolProd.tri_at(sim, float(p.x), float(p.z)))
	return fr


## the lattice: every land triangle's neighbours are land triangles that have it as a neighbour too
func test_lattice() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var fr := _game(777)
	var land := 0
	for x in fr.nt:
		if fr.own[x] < 0:
			continue
		land += 1
		for k in 3:
			var y: int = fr.nb[x * 3 + k]
			if y < 0:
				continue
			if fr.own[y] < 0:
				return "a neighbour in the sea"
			if not [fr.nb[y * 3], fr.nb[y * 3 + 1], fr.nb[y * 3 + 2]].has(x):
				return "neighbours not both ways: %d %d" % [x, y]
			if fr.cen[x].distance_to(fr.cen[y]) > PolProd.SQ:
				return "a neighbour too far"
	print("    %d triangles, %d land, %d states at war" % [fr.nt, land, fr.F.filter(func(f): return f.act).size()])
	return ""


## a wave: it takes the land on its way and round the target, leaves its rest as the garrison; the more units
## win; a reinforcement adds to the garrison
func test_waves() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var fr := _game(777)
	var me := fr.me
	var A: Dictionary = fr.F[me]
	# a target: another state's triangle near the border
	var tg := -1
	for x in fr.nt:
		if fr.own[x] == me:
			for k in 3:
				var y: int = fr.nb[x * 3 + k]
				if y >= 0 and fr.own[y] != me:
					tg = y
		if tg >= 0:
			break
	if tg < 0:
		return "no border"
	var n0: int = A.n
	A.pool = 100.0
	var r := fr.act_send(me, tg, .5)
	if not r.get("ok", false):
		return "no wave: " + str(r)
	if absf(float(A.pool) - 50.0) > .01:
		return "the wave did not take half the army"
	for k in 100:
		fr.step(.1)
	if fr.own[tg] != me:
		return "the target not taken"
	if int(A.n) <= n0 + 10:
		return "too little land taken: %d" % (int(A.n) - n0)
	if fr.waves.any(func(w): return w.f == me):
		return "the wave still goes"
	if fr.occ[tg] != 128 + me + 1:
		return "the map does not show it"
	# a garrison stronger than a wave holds
	var o: int = fr.F.filter(func(f): return f.act and f.cid != me)[0].cid
	var x := fr._own_tri(o)
	fr.g[x] = 1000.0
	var w := {"f": me, "n": 50.0, "got": [], "gd": {}, "tgt": x, "rein": false}
	fr.waves.append(w)
	if fr._take(w, x, true) or fr.own[x] != o or fr.g[x] > 1000.0 - 49.0:
		return "a weaker wave took a strong garrison"
	# a reinforcement
	A.pool = 60.0
	var g0: float = fr.g[A.cap]
	fr.act_send(me, A.cap, 1.0)
	for k in 60:
		fr.step(.1)
	if fr.g[A.cap] <= g0:
		return "the reinforcement did not reach the capital"
	return ""


## experience: a city on own land, not too near another, then it makes units; an upgrade
func test_cities_and_upgrades() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var fr := _game(777)
	var me := fr.me
	var A: Dictionary = fr.F[me]
	if fr.act_city(me, A.cap).get("ok", false):
		return "a city without experience"
	A.xp = 500.0
	if fr.act_city(me, A.cap).get("ok", false):
		return "a city on the capital"
	var far := -1
	for x in fr.nt:
		if fr.own[x] == me and fr.cen[x].distance_to(fr.cen[A.cap]) > Front.CITY_GAP * 1.2:
			far = x
			break
	if far < 0:
		return "no room for a city"
	var u0: float = fr.ups(A)
	if not fr.act_city(me, far).get("ok", false):
		return "the city not built"
	if fr.ups(A) <= u0 or fr.xps(A) <= Front.CAP_XP:
		return "the city makes nothing"
	var c0 := fr.up_cost(A, "prod")
	var u1: float = fr.ups(A)
	if not fr.act_up(me, "prod").get("ok", false) or fr.ups(A) <= u1 or fr.up_cost(A, "prod") <= c0:
		return "the upgrade does nothing"
	return ""


## the bots at war, the player too (auto_me): the fronts move, states fall, the clock stays cheap
func test_bots_war() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var fr := _game(777)
	fr.auto_me = true
	var t0 := Time.get_ticks_usec()
	var n0 := {}
	for f in fr.F:
		n0[f.cid] = f.n
	for m in 10:   # ten minutes of the war, a line a minute
		for k in 600:
			fr.step(.1)
		var line := []
		for f in fr.F.filter(func(e): return e.act):
			line.append("%s%d%s" % [f.name.substr(0, 3), int(f.n), "" if f.alive else "†"])
		print("    %2d min: %s · waves %d" % [m + 1, " ".join(line), fr.waves.size()])
		if fr.over != "":
			break
	var us := (Time.get_ticks_usec() - t0) / maxf(1.0, fr.t / Front.TICK)
	print("    %.0f µs a tick" % us)
	var moved := 0
	for f in fr.F:
		moved += absi(int(f.n) - int(n0[f.cid]))
	if moved < 500:
		return "the fronts hardly move: %d" % moved
	if us > 2000:
		return "a tick too slow: %.0f µs" % us
	return ""
