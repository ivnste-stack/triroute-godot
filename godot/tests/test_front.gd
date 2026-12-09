extends RefCounted
## «Фронт» (test mode): the land in cells (the lattice's squares), armies, crystals, walls and upgrades for
## antimatter, bots.


## a war on the world of seed_value (one continent: one), players states at war; the truce over unless peace
static func _game(seed_value: int, peace := false, one := false, players := Front.PLAYERS) -> Front:
	var gen: Object = ClassDB.instantiate("TRWorldGen")
	gen.set_one(one)
	var world: Dictionary = gen.generate(seed_value)
	var sim := Sim.new()
	sim.setup(gen, seed_value, gen.generate_states(), gen.generate_board(), world)
	var ch := sim.start_choices()
	sim.co_init(ch[0].id)
	var p: Dictionary = sim.PL[ch[0].id]
	var fr := Front.new()
	fr.start(sim, int(p.cid), PolProd.tri_at(sim, float(p.x), float(p.z)), 1, players)
	if not peace:
		fr.t = Front.PEACE_T
	return fr


## the land round the great crystal of the player taken (at the start it holds that cell only), r world units
static func _grow(fr: Front, r: float) -> void:
	var c: Vector2 = fr.cen[int(fr.F[fr.me].cap)]
	for x in fr.nk:
		if fr.own[x] >= 0 and fr.own[x] != fr.me and fr.cen[x].distance_to(c) < r:
			fr._capture(x, fr.me)


## at the start: every state at war holds the cell of its great crystal only, the rest is no one's
func test_start() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var fr := _game(777)
	for f in fr.F:
		if f.act and (int(f.n) != 1 or fr.own[int(f.cap)] != int(f.cid)):
			return "%s holds %d cells at the start" % [f.name, int(f.n)]
	var land := 0
	for x in fr.nk:
		if fr.own[x] >= 0:
			land += 1
			if fr.F[fr.own[x]].act and fr.F[fr.own[x]].cap != x:
				return "a cell of a state at war besides its great crystal"
	var tot := 0
	for f in fr.F:
		tot += int(f.n)
	if tot != land:
		return "the cells counted wrong: %d of %d" % [tot, land]
	return ""


## the cells: every land cell's neighbours are land cells that have it as a neighbour too, a side apart
func test_lattice() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var fr := _game(777)
	var land := 0
	for x in fr.nk:
		if fr.own[x] < 0:
			continue
		land += 1
		for k in 4:
			var y: int = fr.nb[x * 4 + k]
			if y < 0:
				continue
			if fr.own[y] < 0:
				return "a neighbour in the sea"
			if fr.nb[y * 4 + (k + 2) % 4] != x:
				return "neighbours not both ways: %d %d" % [x, y]
			if absi(y - x) != 1 and absi(y - x) != fr.sw:
				return "a neighbour not a side apart"
		if fr.sq_at(fr.cen[x].x, fr.cen[x].y) != x:
			return "the middle of a cell not on it: %d" % x
	print("    %d cells, %d land, %d states at war" % [fr.nk, land, fr.F.filter(func(f): return f.act).size()])
	return ""


## an army out of a crystal: the share asked; over own land freely, at a cell of another it stops and strikes it
## until it is taken (never a crowd at once); it stands at the goal; the strike costs units; the cell's units
## are its defenders; an army on its way turned elsewhere
func test_units() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var fr := _game(777)
	var me := fr.me
	var A: Dictionary = fr.F[me]
	var cap: int = A.cap
	# the cell at a point and PolProd agree
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 3000:
		var p := Vector2(fr.x0 + rng.randf() * fr.sw * fr.S, fr.z0 + rng.randf() * fr.sh * fr.S)
		var tr := PolProd.tri_at(fr.sim, p.x, p.y)
		var want := (tr >> 1) if tr >= 0 and int(fr.sim.world_d.sql[tr]) >= 0 else -1
		if fr.sq_at(p.x, p.y) != want:
			return "the cell at a point wrong: %s" % p
	# a target: another state's land a little beyond the border nearest the great crystal
	var tg := -1
	var bd := 1e9
	for x in fr.nk:
		if fr.own[x] == me:
			for k in 4:
				var y: int = fr.nb[x * 4 + k]
				if y >= 0 and fr.own[y] != me and fr.cen[y].distance_to(fr.cen[cap]) < bd:
					bd = fr.cen[y].distance_to(fr.cen[cap])
					tg = y
	if tg < 0:
		return "no border"
	var o0: int = fr.own[tg]
	for k in 8:   # a few cells deeper into it
		var best := tg
		for j in 4:
			var y: int = fr.nb[tg * 4 + j]
			if y >= 0 and fr.own[y] == o0 and fr.cen[y].distance_to(fr.cen[cap]) > fr.cen[best].distance_to(fr.cen[cap]):
				best = y
		tg = best
	var n0: int = A.n
	fr._addu(cap, 200.0 - fr.u[cap])
	var a0: float = fr.army(A)
	var r := fr.act_send(me, cap, fr.cen[tg], .5)
	if not r.get("ok", false):
		return "nothing sent: " + str(r)
	if int(r.n) != 100 or absf(fr.u[cap] - 100.0) > .01 or absf(fr.army(A) - a0) > .01:
		return "not half the crystal's units sent: %s" % str(r)
	var G: Dictionary = fr.groups[0]
	var most := 0   # the most cells taken in one step
	var half := 0   # steps with a cell half taken
	for k in 1200:
		var a: int = A.n
		fr.step(Front.TICK)
		most = maxi(most, int(A.n) - a)
		for x in fr._wip:
			if fr.by[x] == me and fr.prog[x] > .2 and fr.prog[x] < .8:
				half += 1
				break
		if fr.groups.has(G):   # the army never on land not its own
			var c: int = G.cells[int(G.ci)]
			if c >= 0 and fr.own[c] != me:
				return "the army on land not taken"
		if not fr.groups.has(G):
			break
	if fr.groups.has(G):
		return "the units never got there"
	if fr.own[tg] != me:
		return "the goal not taken"
	if int(A.n) <= n0 + 6:
		return "too little land taken: %d" % (int(A.n) - n0)
	if most > 3 or half < 3:
		return "the land not taken one by one: %d at once, %d steps half" % [most, half]
	if fr.u[tg] < 1 or fr.u[tg] >= 100:
		return "the units at the goal: %.1f" % fr.u[tg]
	print("    took %d cells, %d units at the goal, %.1f s" % [int(A.n) - n0, int(fr.u[tg]), fr.t])
	# the units there sent on, a share of them; drawn gliding between two steps
	var u0: float = fr.u[tg]
	if not fr.act_send(me, tg, fr.cen[cap], 1.0).get("ok", false) or fr.u[tg] > 0:
		return "the units at the goal not sent on"
	var G2: Dictionary = fr.groups[0]
	fr.step(Front.TICK * 3.5)
	var p0 := fr.head(G2, fr.alpha())
	fr.step(Front.TICK * .5)
	var p1 := fr.head(G2, fr.alpha())
	if p0.distance_to(p1) <= 0 or p0.distance_to(p1) > fr.spd(me) * Front.TICK * 1.01:
		return "the army does not glide"
	# a quarter of it split off on its way: a new army, the rest goes on
	var n2 := float(G2.n)
	var sp := fr.act_move(me, int(G2.id), fr.cen[cap], .25)
	if not sp.get("ok", false) or absf(float(G2.n) - (n2 - floorf(n2 * .25))) > .01 or fr.group(int(sp.id)) == null:
		return "a quarter not split off: %s" % str(sp)
	G2.n = float(G2.n) + float(fr.group(int(sp.id)).n)   # put back (the test goes on with the whole army)
	fr.groups.erase(fr.group(int(sp.id)))
	# turned on its way: to a cell of the player's beside the great crystal
	var side := -1
	for j in 4:
		var y: int = fr.nb[cap * 4 + j]
		if y >= 0 and fr.own[y] == me:
			side = y
	if side < 0 or not fr.act_move(me, int(G2.id), fr.cen[side]).get("ok", false) or int(G2.dst) != side:
		return "the army not turned"
	var un: float = fr.u[side]
	for k in 1200:
		fr.step(Front.TICK)
		if not fr.groups.has(G2):
			break
	if fr.groups.has(G2) or fr.u[side] < un + u0 * .5:
		return "the turned army not there: %.1f of %.1f" % [fr.u[side] - un, u0]
	# the defenders of a cell: they are struck first
	var o: int = fr.F.filter(func(f): return f.act and f.cid != me)[0].cid
	var x := fr._own_sq(o)
	fr._addu(x, 5.0)
	for k in 5:
		if fr._hit(x, me):
			return "a cell taken while its units stand"
	if fr.u[x] > 1.0:
		return "the defenders not struck"
	var took := false
	for k in 20:
		if fr._hit(x, me):
			took = true
			break
	if not took or fr.own[x] != me:
		return "the cell not taken once its units are gone"
	if u0 <= 0:
		return "?"
	return ""


## the map's texture: owner, taker, progress
func test_texture() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var fr := _game(777)
	for x in fr.nk:
		if fr.tex[x * 4] != (fr.own[x] + 1 if fr.own[x] >= 0 else 0):
			return "the owner wrong at %d" % x
	var x := fr._own_sq(fr.me)
	fr.by[x] = 3
	fr.prog[x] = .5
	fr._tex(x)
	if fr.tex[x * 4 + 1] != 4 or absi(fr.tex[x * 4 + 2] - 127) > 1:
		return "the taking not shown"
	return ""


## a wall on the side of a cell: it costs antimatter, keeps the cell on it from being taken while it stands,
## then falls; a wall only by own land
func test_walls() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var fr := _game(777)
	_grow(fr, .6)
	var me := fr.me
	var A: Dictionary = fr.F[me]
	# an own cell on the border and the side it shares with another's
	var k := -1
	var e := -1
	for x in fr.nk:
		if fr.own[x] != me:
			continue
		var es := fr._edges(x)
		for d in 4:
			var y: int = fr.nb[x * 4 + d]
			if y >= 0 and fr.own[y] != me and fr.city_at(x) == null:
				k = x
				e = es[d]
		if k >= 0:
			break
	if k < 0:
		return "no border"
	var c: Array = fr.edge_cells(e)
	if not (c.has(k)) or fr.edge_at((fr.edge_ends(e)[0] + fr.edge_ends(e)[1]) / 2.0) != e:
		return "the side of a cell wrong"
	A.xp = 1.0
	if fr.act_wall(me, e).get("ok", false):
		return "a wall without antimatter"
	A.xp = 10.0
	if not fr.act_wall(me, e).get("ok", false) or absf(float(A.xp) - (10.0 - Front.WALL_COST)) > .01:
		return "the wall not raised"
	if not fr.shielded(k):
		return "the cell not behind the wall"
	# strikes of an enemy: the cell holds while the wall stands
	var o: int = c[0] if c[1] == k else c[1]
	var foe: int = fr.own[o]
	fr._bot_t.clear()   # no bot sends the army on
	fr._addu(o, 300.0)
	if fr.act_send(foe, o, fr.cen[k], 1.0).get("ok", false):
		return "an army sent into a cell behind a wall"
	# an army on its way when the wall rises: it waits, then stands
	fr.walls.erase(e)
	if not fr.act_send(foe, o, fr.cen[k], 1.0).get("ok", false):
		return "the enemy's army not sent"
	fr.walls[e] = {"f": me, "end": fr.t + Front.WALL_T}
	for s in int(10.0 / Front.TICK):
		for G in fr.groups.duplicate():
			if G.f == foe:
				fr._group(G)
		if fr.own[k] != me:
			return "a cell behind a wall taken"
	fr.t += Front.WALL_T
	fr._wall_t = 0.0
	fr._tick()
	if fr.walls.has(e) or fr.shielded(k):
		return "the wall stands for ever"
	if fr.groups.any(func(G): return G.f == foe) or fr.u[o] < 100:
		return "the army at the wall does not stand"
	if not fr.act_send(foe, o, fr.cen[k], 1.0).get("ok", false):
		return "the enemy's army not sent again"
	for s in int(10.0 / Front.TICK):
		for G in fr.groups.duplicate():
			if G.f == foe:
				fr._group(G)
		if fr.own[k] != me:
			break
	if fr.own[k] == me:
		return "the cell not taken after the wall fell"
	# far from own land: no wall
	for x in fr.nk:
		var es := fr._edges(x)
		if fr.own[x] >= 0 and fr.own[x] != me and es[1] >= 0 and fr.own[x + 1] >= 0 and fr.own[x + 1] != me:
			if fr.wall_why(me, es[1]) == "":
				return "a wall far from own land"
			break
	return ""


## experience: a city on own land, not too near another, then it makes units; an upgrade
func test_cities_and_upgrades() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var fr := _game(777)
	_grow(fr, Front.CITY_GAP * 2.0)
	var me := fr.me
	var A: Dictionary = fr.F[me]
	if fr.act_city(me, A.cap).get("ok", false):
		return "a city without experience"
	A.xp = 500.0
	if fr.act_city(me, A.cap).get("ok", false):
		return "a city on the capital"
	var far := -1
	for x in fr.nk:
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
	if fr.u[int(A.cities[1].t)] <= 0:
		return "the crystal makes no units"
	var c0 := fr.up_cost(A, "prod")
	var u1: float = fr.ups(A)
	if not fr.act_up(me, "prod").get("ok", false) or fr.ups(A) <= u1 or fr.up_cost(A, "prod") <= c0:
		return "the upgrade does nothing"
	return ""


## the bots at war, the player too (auto_me): the fronts move, states fall, the clock stays cheap
## one continent: all its land one piece; 2…15 states at war
func test_one_continent() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	for sd in [777, 4242]:
		var fr := _game(sd, true, true, 15)
		var seen := PackedByteArray()
		seen.resize(fr.nk)
		var first := -1
		var land := 0
		for x in fr.nk:
			if fr.own[x] >= 0:
				land += 1
				if first < 0:
					first = x
		var q := [first]
		seen[first] = 1
		var n := 0
		while n < q.size():
			var y: int = q[n]
			n += 1
			for k in 4:
				var z := fr.nb[y * 4 + k]
				if z >= 0 and not seen[z]:
					seen[z] = 1
					q.append(z)
		if n < land * .97:
			return "seed %d: the land in pieces: %d of %d cells reached" % [sd, n, land]
		var act: int = fr.F.filter(func(e): return e.act).size()
		if act != 15:
			return "seed %d: %d states at war, not 15" % [sd, act]
	var two: int = _game(777, false, true, 2).F.filter(func(e): return e.act).size()
	if two != 2:
		return "%d states at war, not 2" % two
	return ""


## the truce: for its seconds nobody crosses a border (the player's orders refused, the bots stay home);
## then the war
func test_peace() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var fr := _game(777, true, true)
	fr.auto_me = true
	if not fr.peace() or fr.peace_e.is_empty():
		return "no truce at the start"
	var cap: int = fr.F[fr.me].cap
	var far := -1
	for x in fr.nk:
		if fr.reg[x] >= 0 and fr.reg[x] != fr.me and (far < 0 or fr.cen[x].distance_to(fr.cen[cap]) < fr.cen[far].distance_to(fr.cen[cap])):
			far = x
	var r := fr.act_send(fr.me, cap, fr.cen[far], 1.0)
	if r.has("ok"):
		return "an army sent over a border in the truce"
	while fr.peace():
		for i in 10:
			fr.step(.1)
		for x in fr.nk:
			var o := fr.own[x]
			if o >= 0 and fr.F[o].act and fr.reg[x] != o:
				return "%s took a cell over a border in the truce (%.1f s)" % [fr.F[o].name, fr.t]
	var grown := 0
	for f in fr.F:
		if f.act:
			grown += int(f.n) - 1
	if grown < 20:
		return "the states hardly grew in the truce: %d cells" % grown
	for i in 900:
		fr.step(.1)
	var over := 0
	for x in fr.nk:
		var o := fr.own[x]
		if o >= 0 and fr.F[o].act and fr.reg[x] != o:
			over += 1
	if over == 0:
		return "no border crossed after the truce"
	return ""


func test_bots_war() -> String:
	if not ClassDB.class_exists("TRWorldGen"):
		return "no native module"
	var fr := _game(777, true)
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
		var dots := 0
		for G in fr.groups:
			dots += int(G.n)
			if fr.F[G.f].alive and float(G.n) < 0:
				return "an army below nought"
		print("    %2d min: %s · on the way %d" % [m + 1, " ".join(line), dots])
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
