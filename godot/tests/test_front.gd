extends RefCounted
## «Фронт» (test mode): the land of the lattice triangles, troops, cities and upgrades for experience, bots.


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


## a troop out of a city: it takes the share asked, drives over the land and takes the triangles ahead one by
## one (never all at once), moves on only over taken land, stays at its goal; a click on it sends it again
func test_troops() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var fr := _game(777)
	var me := fr.me
	var A: Dictionary = fr.F[me]
	var cap: Dictionary = A.cities[0]
	# a target: another state's land a little beyond the border nearest the capital
	var tg := -1
	var bd := 1e9
	for x in fr.nt:
		if fr.own[x] == me:
			for k in 3:
				var y: int = fr.nb[x * 3 + k]
				if y >= 0 and fr.own[y] != me and fr.cen[y].distance_to(fr.cen[A.cap]) < bd:
					bd = fr.cen[y].distance_to(fr.cen[A.cap])
					tg = y
	if tg < 0:
		return "no border"
	var o0: int = fr.own[tg]
	for k in 12:   # a few triangles deeper into it
		var best := tg
		for j in 3:
			var y: int = fr.nb[tg * 3 + j]
			if y >= 0 and fr.own[y] == o0 and fr.cen[y].distance_to(fr.cen[A.cap]) > fr.cen[best].distance_to(fr.cen[A.cap]):
				best = y
		tg = best
	var n0: int = A.n
	cap.n = 100.0
	var r := fr.act_city_send(me, 0, fr.cen[tg], .5)
	if not r.get("ok", false):
		return "no troop: " + str(r)
	if absf(float(cap.n) - 50.0) > .01 or fr.troops.size() != 1 or int(fr.troops[0].n) != 50:
		return "the troop did not take half the city"
	var q: Dictionary = fr.troops[0]
	var most := 0   # the most triangles taken in one step
	var half := 0   # steps with a triangle half taken
	for k in 1200:
		var a: int = A.n
		fr.step(Front.TICK)
		most = maxi(most, int(A.n) - a)
		for x in fr._wip:
			if fr.by[x] == me and fr.prog[x] > .2 and fr.prog[x] < .8:
				half += 1
				break
		var here := fr.tri_at(q.p.x, q.p.y)
		if here >= 0 and fr.own[here] != me and fr.by[here] != me:
			return "the troop on land not taken"
		if q.idle:
			break
	if not q.idle:
		return "the troop never got there"
	for k in 60:   # it holds the land round it
		fr.step(Front.TICK)
	if fr.own[tg] != me:
		return "the goal not taken"
	if int(A.n) <= n0 + 5:
		return "too little land taken: %d" % (int(A.n) - n0)
	if most > 3 or half < 5:
		return "the land not taken one by one: %d at once, %d steps half" % [most, half]
	if q.n >= 50:
		return "taking cost nothing"
	print("    took %d triangles, %d units left, %.1f s" % [int(A.n) - n0, int(q.n), fr.t])
	# the same troop sent back home, and the drawing between two steps
	if not fr.act_move(q.id, fr.cen[A.cap]).get("ok", false) or q.idle:
		return "the troop does not take a new order"
	fr.step(Front.TICK * 1.5)
	var p0: Vector2 = fr.troop_pos(q)
	fr.step(Front.TICK * .5)
	var p1: Vector2 = fr.troop_pos(q)
	if p0.distance_to(p1) <= 0 or p0.distance_to(p1) > Front.SPD * Front.TICK * 1.5:
		return "the troop does not glide"
	# a city's units fight a troop: the bigger side wins, the city falls to it
	var o: int = fr.F.filter(func(f): return f.act and f.cid != me)[0].cid
	var oc: Dictionary = fr.F[o].cities[0]
	oc.n = 5.0
	fr.troops.append({"id": 999, "f": me, "n": 200.0, "p": fr.cen[int(oc.t)], "pp": fr.cen[int(oc.t)], "path": PackedVector2Array(), "wi": 0, "idle": true, "fight": false})
	for k in 200:
		fr._fights()
		if fr.own[int(oc.t)] == me:
			break
	if fr.own[int(oc.t)] != me or not A.cities.any(func(c): return int(c.t) == int(oc.t)):
		return "a strong troop did not take a weak capital"
	return ""


## the map's texture: owner, taker, progress
func test_texture() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var fr := _game(777)
	for x in fr.nt:
		if fr.tex[x * 4] != (fr.own[x] + 1 if fr.own[x] >= 0 else 0):
			return "the owner wrong at %d" % x
	var x := fr._own_tri(fr.me)
	fr.by[x] = 3
	fr.prog[x] = .5
	fr._tex(x)
	if fr.tex[x * 4 + 1] != 4 or absi(fr.tex[x * 4 + 2] - 127) > 1:
		return "the taking not shown"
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
	for k in 40:
		fr.step(Front.TICK)
	if float(A.cities[1].n) <= 0:
		return "the city gathers no units"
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
		print("    %2d min: %s · troops %d" % [m + 1, " ".join(line), fr.troops.size()])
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
