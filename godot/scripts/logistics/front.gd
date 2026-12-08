class_name Front
extends RefCounted
## «Фронт» (test): a war for the land on the generated map, nothing else on it — no towns, no roads.
## Every lattice triangle of the land has its owner (a state) and its garrison. The capital and the cities make
## units and experience every second; the units go out in waves: a click on another's land sends a share of the
## army there — it walks over the land from the nearest own triangle and takes every triangle on its way and
## beside it whose garrison it outnumbers, then fills the land round the target until it runs out. A click on own
## land sends a wave of reinforcement. Experience builds new cities (where the player clicks) and buys upgrades.
## The player and a few nearest states are at war (bots); the other states are neutral land, defended weakly.
## A fixed clock (TICK) so the same orders give the same war (later: the same war on a server).

const TICK := .1                 # seconds of a step
const NEU_COL := Color(.17, .2, .23)
const PAL := ["#4fb3ff", "#e8604c", "#f0a83c", "#59c27a", "#a885f0", "#e070b0", "#d8cc50", "#4cc6c0"]
const BOTS := 5                  # the states at war besides the player
const CAP_UPS := 3.0             # units a second: the capital, a city, a triangle of the land
const CITY_UPS := 1.0
const LAND_UPS := .004
const CAP_XP := 1.0              # experience a second: the capital, a city; for a triangle taken
const CITY_XP := .35
const TAKE_XP := .03
const G_LAND := 1.0              # the garrison of a triangle of a state at war, of neutral land
const G_NEU := .5
const G_CAP := 60.0              # more on the capital's triangle and a city's
const G_CITY := 15.0
const LEAVE := .5                # what a wave leaves on a triangle it took
const WAVE_SPD := 7.0            # triangles a second
const FILL_STEP := 4             # triangles a step when it fills the land round the target
const FILL_MAX := 160
const REIN_N := 30               # a reinforcement spreads over so many triangles round the target
const CITY_GAP := .9             # world units between two cities
const UP := {"prod": ["Виробництво", "factory", .25], "atk": ["Атака", "bolt", .15], "def": ["Захист", "shield", .2], "spd": ["Швидкість", "ff", .25]}
const UP_MAX := 5

var sim: Variant
var nt := 0
var own := PackedInt32Array()    # the owner of a triangle (a state), -1 the sea
var g := PackedFloat32Array()    # its garrison
var nb := PackedInt32Array()     # its three neighbours over a side (-1: none or the sea)
var cen := PackedVector2Array()  # its middle (x, z)
var occ := PackedByteArray()     # for the map: 0 its own state's, else 128 + the holder + 1 (MapView.set_occupation)
var ver := 0                     # changes when a triangle changes hands
var F: Array = []                # by state: {cid, name, col, act, alive, cap, cities, pool, xp, up, n, built, took, lost}
var me := -1
var waves: Array = []            # {f, n, path, i, prog, tgt, fill, fq, fi, seen, got, rein}
var t := 0.0
var over := ""                   # "win" / "lose"
var events: Array = []           # {tone, t, d}: toasts for the interface
var bot_k := 1.0                 # the bots' production (the difficulty)
var _acc := 0.0
var _rng := RandomNumberGenerator.new()
var _mark := PackedInt32Array()  # the searches' marks (_gen), the way back
var _prev := PackedInt32Array()
var _gen := 0
var _bot_t := {}                 # state → the time of its next decision
var auto_me := false             # tests: the player's state played by the bot too


# ================================================================ the start
## the war on sim's world: the player's state cid with its capital on triangle cap_t; diff 0..2
func start(s: Variant, cid: int, cap_t: int, diff: int = 1) -> void:
	sim = s
	_rng.seed = int(sim.seed_value) ^ 0x7f3a
	bot_k = [.8, 1.0, 1.25][clampi(diff, 0, 2)]
	_lattice()
	F = []
	for c in sim.states.size():
		F.append({"cid": c, "name": String(sim.states[c].name), "col": NEU_COL, "act": false, "alive": false, "cap": -1, "cities": [],
			"pool": 0.0, "xp": 0.0, "up": {"prod": 0, "atk": 0, "def": 0, "spd": 0}, "n": 0, "built": 0, "took": 0, "lost": 0})
	for x in nt:
		if own[x] >= 0:
			F[own[x]].n += 1
	me = cid
	# the bots: the states nearest the player's, big enough to fight
	var mid := _mid(cid)
	var cand := []
	for f in F:
		if int(f.cid) != cid and int(f.n) >= 40:
			cand.append([mid.distance_to(_mid(int(f.cid))), int(f.cid)])
	cand.sort_custom(func(a, b): return a[0] < b[0])
	var act := [cid]
	for e in cand.slice(0, BOTS):
		act.append(e[1])
	for i in act.size():
		var f: Dictionary = F[act[i]]
		f.act = true
		f.alive = true
		f.col = Color(PAL[i % PAL.size()])
		f.pool = 30.0
		f.cap = cap_t if i == 0 else _bot_cap(int(f.cid))
		_bot_t[int(f.cid)] = 3.0 + _rng.randf() * 3.0
	for x in nt:
		if own[x] >= 0:
			g[x] = G_LAND if F[own[x]].act else G_NEU
	for f in F:
		if f.act:
			g[f.cap] = G_CAP
	_event("", "Війна почалась", "Клік на чужу землю — наступ, на свою — підкріплення. Досвід — на нові міста й покращення.")


## the lattice: its triangles' owners, middles and neighbours (two triangles a square, «\\» or «/» across it)
func _lattice() -> void:
	var w: Dictionary = sim.world_d
	var sql: PackedInt32Array = w.sql
	var sqd = w.sqd
	var sw: int = int(w.sqw)
	var sh: int = int(w.sqh)
	var x0: float = -float(w.mw) / 160.0
	var z0: float = -float(w.mh) / 160.0
	var S: float = PolProd.SQ
	nt = sql.size()
	own.resize(nt)
	g.resize(nt)
	g.fill(0.0)
	occ.resize(nt)
	occ.fill(0)
	cen.resize(nt)
	nb.resize(nt * 3)
	nb.fill(-1)
	_mark.resize(nt)
	_mark.fill(0)
	_prev.resize(nt)
	for k in sw * sh:
		var i := k % sw
		var j := k / sw
		var d: bool = bool(sqd[k])
		for h in 2:
			var x := k * 2 + h
			own[x] = int(sql[x])
			# the middle: the mean of its corners
			var a := Vector2(i, j)
			var c3: Array
			if d:
				c3 = [a, a + Vector2(1, 0), a + Vector2(1, 1)] if h == 0 else [a, a + Vector2(1, 1), a + Vector2(0, 1)]
			else:
				c3 = [a, a + Vector2(1, 0), a + Vector2(0, 1)] if h == 0 else [a + Vector2(1, 0), a + Vector2(1, 1), a + Vector2(0, 1)]
			var m: Vector2 = (c3[0] + c3[1] + c3[2]) / 3.0
			cen[x] = Vector2(x0 + m.x * S, z0 + m.y * S)
			if own[x] < 0:
				continue
			# its sides: the top (always half 0 of a square), the bottom (half 1), the left and the right (by
			# the diagonal), and the diagonal (the other half)
			var sides := []
			if d:
				sides = ["t", "r"] if h == 0 else ["b", "l"]
			else:
				sides = ["t", "l"] if h == 0 else ["r", "b"]
			var n := 0
			for sd in sides:
				var y := -1
				match sd:
					"t":
						if j > 0:
							y = (k - sw) * 2 + 1
					"b":
						if j < sh - 1:
							y = (k + sw) * 2
					"l":
						if i > 0:
							y = (k - 1) * 2 + (0 if sqd[k - 1] else 1)
					"r":
						if i < sw - 1:
							y = (k + 1) * 2 + (1 if sqd[k + 1] else 0)
				if y >= 0 and int(sql[y]) >= 0:
					nb[x * 3 + n] = y
				n += 1
			var o := k * 2 + (1 - h)
			if int(sql[o]) >= 0:
				nb[x * 3 + 2] = o


## the middle of a state's land
func _mid(cid: int) -> Vector2:
	var s := Vector2.ZERO
	var n := 0
	for x in range(0, nt, 3):
		if own[x] == cid:
			s += cen[x]
			n += 1
	return s / maxf(1, n)


## a bot's capital: the triangle of its capital town, else the middle of its land
func _bot_cap(cid: int) -> int:
	for p in sim.PL:
		if int(p.cid) == cid and String(p.get("type", "")) == "cap":
			var x := PolProd.tri_at(sim, float(p.x), float(p.z))
			if x >= 0 and own[x] == cid:
				return x
	var m := _mid(cid)
	var best := -1
	var bd := 1e9
	for x in nt:
		if own[x] == cid and cen[x].distance_squared_to(m) < bd:
			bd = cen[x].distance_squared_to(m)
			best = x
	return best


# ================================================================ the numbers
func ups(f: Dictionary) -> float:
	if not f.alive:
		return 0.0
	var u: float = CAP_UPS + CITY_UPS * f.cities.size() + LAND_UPS * float(f.n)
	return u * (1.0 + UP.prod[2] * int(f.up.prod)) * (bot_k if int(f.cid) != me else 1.0)


func xps(f: Dictionary) -> float:
	return (CAP_XP + CITY_XP * f.cities.size()) if f.alive else 0.0


func cap_of(f: Dictionary) -> float:
	return 60.0 + .6 * float(f.n) + 30.0 * f.cities.size()


func city_cost(f: Dictionary) -> int:
	return 40 + 30 * int(f.built)


func up_cost(f: Dictionary, k: String) -> int:
	return int(round(30.0 * pow(int(f.up[k]) + 1, 1.6)))


func atk(f: int) -> float:
	return 1.0 + UP.atk[2] * int(F[f].up.atk)


func dfn(f: int) -> float:
	return 1.0 + UP.def[2] * int(F[f].up.def) if F[f].act else 1.0


func spd(f: int) -> float:
	return WAVE_SPD * (1.0 + UP.spd[2] * int(F[f].up.spd))


## the share of the land of the states at war that a state holds
func share(f: Dictionary) -> float:
	var tot := 0
	for e in F:
		tot += int(e.n)
	return float(f.n) / maxf(1, tot)


# ================================================================ the clock
func step(dt: float) -> void:
	if over != "":
		return
	_acc += dt
	var n := 0
	while _acc >= TICK and n < 40:
		_acc -= TICK
		n += 1
		_tick()


func _tick() -> void:
	t += TICK
	for f in F:
		if not f.alive:
			continue
		f.pool = minf(cap_of(f), float(f.pool) + ups(f) * TICK)
		f.xp = float(f.xp) + xps(f) * TICK
	for w in waves.duplicate():
		if not F[w.f].alive:
			waves.erase(w)
			continue
		w.prog += spd(w.f) * TICK
		while w.prog >= 1.0 and waves.has(w):
			w.prog -= 1.0
			_wave_step(w)
	for c in _bot_t:
		if F[c].alive and (c != me or auto_me) and t >= float(_bot_t[c]):
			_bot_t[c] = t + 1.2 + _rng.randf() * 1.6
			_bot(F[c])


# ================================================================ the orders
## a wave of a share of the army to triangle x: another's land — an attack, own land — a reinforcement
func act_send(f: int, x: int, frac: float) -> Dictionary:
	var A: Dictionary = F[f]
	if x < 0 or x >= nt or own[x] < 0:
		return {"tone": "warn", "t": "Тут море", "d": "Клікніть на сушу"}
	var n: float = floorf(float(A.pool) * clampf(frac, 0, 1))
	if n < 1:
		return {"tone": "warn", "t": "Замало військ", "d": "Зачекайте, поки столиця й міста їх наберуть"}
	var rein: bool = own[x] == f
	var path := _path(f, x, rein)
	if path.is_empty():
		return {"tone": "warn", "t": "Туди не дістатися", "d": "Лише суходолом від своєї землі" if not rein else "Ця земля відрізана від столиці й міст"}
	A.pool = float(A.pool) - n
	waves.append({"f": f, "n": n, "path": path, "i": 0, "prog": 0.0, "tgt": x, "fill": false, "fq": PackedInt32Array(), "fi": 0, "seen": {}, "got": [], "gd": {}, "rein": rein})
	return {"ok": true}


## a new city on own land, at least CITY_GAP from the others
func act_city(f: int, x: int) -> Dictionary:
	var A: Dictionary = F[f]
	var why := city_why(f, x)
	if why != "":
		return {"tone": "warn", "t": "Тут не можна", "d": why}
	A.xp = float(A.xp) - city_cost(A)
	A.built = int(A.built) + 1
	A.cities.append(x)
	g[x] = maxf(g[x], G_CITY)
	return {"ok": true, "tone": "good", "t": "Нове місто", "d": "Набирає військо й досвід"}


func city_why(f: int, x: int) -> String:
	var A: Dictionary = F[f]
	if x < 0 or own[x] != f:
		return "Місто будують лише на своїй землі"
	if float(A.xp) < city_cost(A):
		return "Бракує досвіду: потрібно %d" % city_cost(A)
	for e in F:
		if not e.alive:
			continue
		for y in [e.cap] + e.cities:
			if int(y) >= 0 and cen[int(y)].distance_to(cen[x]) < CITY_GAP:
				return "Надто близько до іншого міста"
	return ""


func act_up(f: int, k: String) -> Dictionary:
	var A: Dictionary = F[f]
	if int(A.up[k]) >= UP_MAX:
		return {"tone": "warn", "t": "Найвищий рівень", "d": ""}
	var c := up_cost(A, k)
	if float(A.xp) < c:
		return {"tone": "warn", "t": "Бракує досвіду", "d": "Потрібно %d" % c}
	A.xp = float(A.xp) - c
	A.up[k] = int(A.up[k]) + 1
	return {"ok": true}


# ================================================================ the waves
## the way of a wave: from the nearest own triangle over the land to x (a reinforcement: over own land only,
## from the capital or a city)
func _path(f: int, x: int, rein: bool) -> PackedInt32Array:
	_gen += 1
	var q := PackedInt32Array([x])
	_mark[x] = _gen
	_prev[x] = -1
	var src := {}
	if rein:
		for y in [F[f].cap] + F[f].cities:
			src[int(y)] = true
	var qi := 0
	var found := -1
	while qi < q.size() and qi < 40000:
		var y: int = q[qi]
		qi += 1
		if (rein and src.has(y)) or (not rein and own[y] == f):
			found = y
			break
		for k in 3:
			var z := nb[y * 3 + k]
			if z < 0 or _mark[z] == _gen or (rein and own[z] != f):
				continue
			_mark[z] = _gen
			_prev[z] = y
			q.append(z)
	var out := PackedInt32Array()
	if found < 0:
		return out
	var y := found
	while y >= 0:
		out.append(y)
		y = _prev[y]
	return out


func _wave_step(w: Dictionary) -> void:
	if not w.fill:
		if w.i < w.path.size():
			var x: int = w.path[w.i]
			w.i += 1
			if not w.rein:
				if not _take(w, x, true):
					return
				for k in 3:   # beside the way too, where it is affordable: a band, not a thread
					var y := nb[x * 3 + k]
					if y >= 0 and own[y] != w.f:
						_take(w, y, false)
			return
		w.fill = true
		w.fq = PackedInt32Array([w.tgt])
		w.seen = {w.tgt: true}
		w.fi = 0
	# round the target: the land in rings, until the units run out
	for s in FILL_STEP:
		if w.fi >= w.fq.size() or w.got.size() >= (REIN_N if w.rein else FILL_MAX) or w.n < .5:
			_wave_end(w)
			return
		var x: int = w.fq[w.fi]
		w.fi += 1
		if w.rein:
			if own[x] != w.f:
				continue
			w.got.append(x)
		elif own[x] != w.f and not _take(w, x, false):
			continue
		for k in 3:
			var y := nb[x * 3 + k]
			# an attack spreads over the land it is taking and has taken, not back over the land at home
			if y >= 0 and not w.seen.has(y) and ((own[y] == w.f) if w.rein else (own[y] != w.f or w.gd.has(y))):
				w.seen[y] = true
				w.fq.append(y)


## a triangle taken by a wave if it outnumbers the garrison; must: a triangle of its way (the wave stops there
## if it cannot, having worn the garrison down)
func _take(w: Dictionary, x: int, must: bool) -> bool:
	var o := own[x]
	if o == w.f:
		return true
	var cost: float = g[x] * dfn(o) / atk(w.f) + LEAVE
	if w.n >= cost:
		w.n -= cost
		_capture(x, w.f)
		g[x] = LEAVE
		w.got.append(x)
		w.gd[x] = true
		return true
	if must:
		g[x] = maxf(.05, g[x] - w.n * atk(w.f) / dfn(o))
		w.n = 0.0
		_wave_end(w)
	return false


## what is left of a wave stays as the garrison of the land it took (a reinforcement: of the land round it)
func _wave_end(w: Dictionary) -> void:
	waves.erase(w)
	var L: Array = w.got.filter(func(x): return own[x] == w.f)
	if w.n > 0 and L.size():
		var each: float = w.n / L.size()
		for x in L:
			g[x] += each
	elif w.n > 0 and own[w.tgt] == w.f:
		g[w.tgt] += w.n


func _capture(x: int, f: int) -> void:
	var o := own[x]
	own[x] = f
	occ[x] = 0 if int(sim.world_d.sql[x]) == f else 128 + f + 1
	ver += 1
	F[o].n -= 1
	F[f].n += 1
	F[f].took += 1
	F[o].lost += 1
	F[f].xp = float(F[f].xp) + TAKE_XP
	if F[o].cities.has(x):   # a city taken: it works for the new holder
		F[o].cities.erase(x)
		if F[f].act:
			F[f].cities.append(x)
		if f == me:
			_event("good", "Місто захоплено", "Тепер воно набирає військо для вас")
		elif o == me:
			_event("bad", "Ворог захопив ваше місто", F[f].name)
	if F[o].act and F[o].cap == x:
		_lose_cap(o, f)
	if F[o].act and F[o].alive and int(F[o].n) <= 0:
		_defeat(o, f)


## the capital taken: the oldest city is the new one and half the army is lost; none — the state is defeated
func _lose_cap(o: int, by: int) -> void:
	var A: Dictionary = F[o]
	if F[by].act:
		F[by].cities.append(A.cap)
		F[by].xp = float(F[by].xp) + 25.0
	if A.cities.size():
		A.cap = A.cities.pop_front()
		g[A.cap] = maxf(g[A.cap], G_CAP * .5)
		A.pool = float(A.pool) * .5
		if o == me:
			_event("bad", "Столицю втрачено", "Новою столицею стало ваше найстаріше місто")
		elif by == me:
			_event("good", "Столицю %s захоплено" % A.name, "Вони перенесли її в інше місто")
		return
	_defeat(o, by)


func _defeat(o: int, by: int) -> void:
	var A: Dictionary = F[o]
	A.alive = false
	A.cap = -1
	A.cities = []
	A.pool = 0.0
	for w in waves.duplicate():
		if w.f == o:
			waves.erase(w)
	if o == me:
		over = "lose"
		_event("bad", "Поразка", "Вашу державу розгромлено")
		return
	_event("good" if by == me else "", "%s розгромлено" % A.name, ("Ви здобули перемогу над ними" if by == me else "Їх розбив %s" % F[by].name))
	if F.all(func(e): return int(e.cid) == me or not e.act or not e.alive):
		over = "win"
		_event("good", "Перемога", "Усіх суперників розгромлено")


func _event(tone: String, title: String, d: String) -> void:
	events.append({"tone": tone, "t": title, "d": d})


# ================================================================ the bots
## a bot every second or two: a city when it can, an upgrade, an attack on the weakest near land (neutral land
## first while there is some), now and then a reinforcement round its capital
func _bot(A: Dictionary) -> void:
	var c: int = A.cid
	if float(A.xp) >= city_cost(A) and _rng.randf() < .7:
		for k in 30:
			var x := _own_tri(c)
			if x >= 0 and city_why(c, x) == "":
				act_city(c, x)
				return
	var ks := UP.keys()
	var k: String = ks[_rng.randi() % ks.size()]
	if float(A.xp) >= up_cost(A, k) + 20 and int(A.up[k]) < UP_MAX:
		act_up(c, k)
		return
	if waves.filter(func(w): return w.f == c).size() >= 2:
		return
	if float(A.pool) < maxf(20.0, cap_of(A) * .45):
		return
	if _rng.randf() < .12:
		act_send(c, A.cap, .3)
		return
	var tg := _bot_target(c)
	if tg >= 0:
		act_send(c, tg, .5 + _rng.randf() * .3)


## a random triangle of a state (sampled: no list kept)
func _own_tri(c: int) -> int:
	for k in 4000:
		var x := _rng.randi() % nt
		if own[x] == c:
			return x
	return -1


## a target: another's triangle at the bot's border, then a few steps into that land
func _bot_target(c: int) -> int:
	var cands := []
	for k in 60:
		var x := _own_tri(c)
		if x < 0:
			break
		for j in 3:
			var y := nb[x * 3 + j]
			if y >= 0 and own[y] != c:
				cands.append(y)
	if cands.is_empty():
		return -1
	# neutral land first while there is some near, then the weakest of the states at war
	var neu: Array = cands.filter(func(y): return not F[own[y]].alive)
	var pick: int = neu[_rng.randi() % neu.size()] if neu.size() and _rng.randf() < .7 else cands[_rng.randi() % cands.size()]
	var o := own[pick]
	for s in 6 + _rng.randi() % 8:
		var y := nb[pick * 3 + _rng.randi() % 3]
		if y >= 0 and own[y] == o:
			pick = y
	return pick


# ================================================================ for the interface
## where a wave is now: its head on the map
func wave_pos(w: Dictionary) -> Vector2:
	if w.fill or w.path.is_empty():
		return cen[w.tgt]
	var i: int = clampi(w.i, 0, w.path.size() - 1)
	var a: Vector2 = cen[w.path[maxi(0, i - 1)]]
	var b: Vector2 = cen[w.path[i]]
	return a.lerp(b, clampf(w.prog, 0, 1))


func tri_at(x: float, z: float) -> int:
	return PolProd.tri_at(sim, x, z)
