class_name Front
extends RefCounted
## «Фронт» (test): a war for the land on the generated map, nothing else on it — no towns, no roads.
## Every lattice triangle of the land has its owner (a state), the garrison that holds it, and — while someone
## is taking it — the taker and how far it has got (0..1). The capital and the cities each gather their own
## units every second (and the state its experience). A city or a troop is picked with a click, and the next
## click sends it: a troop leaves the city with a share of its units (all of a troop goes), drives in straight
## lines over the land and takes the triangles ahead and round it one by one — it moves on only over what is
## taken. At its goal it stays and holds the land round it. Troops of states at war near each other fight.
## Experience builds new cities (where the player clicks) and buys upgrades. The player and a few nearest
## states are at war (bots); the other states are neutral land, weakly held.
## A fixed clock (TICK): the same orders give the same war (later: the same war on a server).

const TICK := .05                # seconds of a step
const NEU_COL := Color(.17, .2, .23)
const PAL := ["#4fb3ff", "#e8604c", "#f0a83c", "#59c27a", "#a885f0", "#e070b0", "#d8cc50", "#4cc6c0"]
const BOTS := 5                  # the states at war besides the player
const CAP_UPS := 3.0             # units a second: the capital, a city; the capital's bonus for each triangle held
const CITY_UPS := 1.0
const LAND_UPS := .004
const CAP_XP := 1.0              # experience a second: the capital, a city; for a triangle taken
const CITY_XP := .35
const TAKE_XP := .03
const G_LAND := 1.0              # the garrison of a triangle of a state at war, of neutral land, of land taken
const G_NEU := .5
const G_TAKEN := .6
const CITY_WALL := 10.0          # a city fights as if it had so many units more, and better (CITY_DEF)
const CITY_DEF := 1.5
const SPD := .28                 # world units a second
const CAP_R := .2                # a troop takes the land within this of it
const WORK := 1.2                # the work of taking a second: WORK × √units (a triangle needs 1 + its garrison)
const LOSS := .7                 # units lost for a triangle taken: LOSS × its garrison + .1
const FIGHT_R := .2              # troops (or a troop and a city) this near fight
const FIGHT_K := .12             # a second: each loses FIGHT_K × the other's units
const MERGE_R := .07             # two idle troops of a state this near become one
const CITY_GAP := .9             # world units between two cities
const UP := {"prod": ["Виробництво", "factory", .25], "atk": ["Атака", "bolt", .15], "def": ["Захист", "shield", .2], "spd": ["Швидкість", "ff", .25]}
const UP_MAX := 5

var sim: Variant
var nt := 0
var own := PackedInt32Array()    # the owner of a triangle (a state), -1 the sea
var g := PackedFloat32Array()    # its garrison
var by := PackedInt32Array()     # who is taking it (-1 nobody)
var prog := PackedFloat32Array() # how far (0..1)
var nb := PackedInt32Array()     # its three neighbours over a side (-1: none or the sea)
var cen := PackedVector2Array()  # its middle (x, z)
var tex := PackedByteArray()     # for the map, 4 bytes a triangle: owner + 1 (0 sea), taker + 1, progress × 255, 0
var ver := 0                     # changes with every change of the land
var F: Array = []                # by state: {cid, name, col, act, alive, cap, cities, xp, up, n, built, took, lost}
                                 # a city: {t, n, cap}
var me := -1
var troops: Array = []           # {id, f, n, p, pp, path, wi, idle, fight}
var t := 0.0
var over := ""                   # "win" / "lose"
var events: Array = []           # {tone, t, d}: toasts for the interface
var bot_k := 1.0                 # the bots' production (the difficulty)
var auto_me := false             # tests: the player's state played by the bot too
var _acc := 0.0
var _rng := RandomNumberGenerator.new()
var _mark := PackedInt32Array()  # the searches' marks (_gen), the way back
var _prev := PackedInt32Array()
var _gen := 0
var _bot_t := {}                 # state → the time of its next decision
var _wip := {}                   # triangles being taken → worked this step
var _tid := 0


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
			"xp": 0.0, "up": {"prod": 0, "atk": 0, "def": 0, "spd": 0}, "n": 0, "built": 0, "took": 0, "lost": 0})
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
		f.cap = cap_t if i == 0 else _bot_cap(int(f.cid))
		f.cities = [{"t": f.cap, "n": 30.0, "cap": true}]
		_bot_t[int(f.cid)] = 3.0 + _rng.randf() * 3.0
	for x in nt:
		if own[x] >= 0:
			g[x] = G_LAND if F[own[x]].act else G_NEU
			_tex(x)
	_event("", "Війна почалась", "Клікніть на столицю, потім — куди йти. Клік на загін, потім — куди його вести.")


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
	by.resize(nt)
	by.fill(-1)
	prog.resize(nt)
	prog.fill(0.0)
	tex.resize(nt * 4)
	tex.fill(0)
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
			var m: Vector2
			if d:
				m = Vector2(2.0 / 3.0, 1.0 / 3.0) if h == 0 else Vector2(1.0 / 3.0, 2.0 / 3.0)
			else:
				m = Vector2(1.0 / 3.0, 1.0 / 3.0) if h == 0 else Vector2(2.0 / 3.0, 2.0 / 3.0)
			cen[x] = Vector2(x0 + (i + m.x) * S, z0 + (j + m.y) * S)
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


func _tex(x: int) -> void:
	var i := x * 4
	tex[i] = own[x] + 1 if own[x] >= 0 else 0
	tex[i + 1] = by[x] + 1 if by[x] >= 0 else 0
	tex[i + 2] = int(clampf(prog[x], 0, 1) * 255.0)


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
			var x := tri_at(float(p.x), float(p.z))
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
## units a second of a city (the capital: more, and a little for every triangle held)
func c_ups(f: Dictionary, c: Dictionary) -> float:
	if not f.alive:
		return 0.0
	var u: float = (CAP_UPS + LAND_UPS * float(f.n)) if c.cap else CITY_UPS
	return u * (1.0 + UP.prod[2] * int(f.up.prod)) * (bot_k if int(f.cid) != me else 1.0)


func ups(f: Dictionary) -> float:
	var s := 0.0
	for c in f.cities:
		s += c_ups(f, c)
	return s


## how many units a city keeps at most
func c_max(f: Dictionary, c: Dictionary) -> float:
	return (150.0 + .3 * float(f.n)) if c.cap else 60.0


func xps(f: Dictionary) -> float:
	return (CAP_XP + CITY_XP * (f.cities.size() - 1)) if f.alive else 0.0


## all of a state's units: in its cities and its troops
func army(f: Dictionary) -> float:
	var s := 0.0
	for c in f.cities:
		s += float(c.n)
	for q in troops:
		if q.f == int(f.cid):
			s += float(q.n)
	return s


func city_cost(f: Dictionary) -> int:
	return 40 + 30 * int(f.built)


func up_cost(f: Dictionary, k: String) -> int:
	return int(round(30.0 * pow(int(f.up[k]) + 1, 1.6)))


func atk(f: int) -> float:
	return 1.0 + UP.atk[2] * int(F[f].up.atk)


func dfn(f: int) -> float:
	return 1.0 + UP.def[2] * int(F[f].up.def) if F[f].act else 1.0


func spd(f: int) -> float:
	return SPD * (1.0 + UP.spd[2] * int(F[f].up.spd))


## the share of the land that a state holds
func share(f: Dictionary) -> float:
	var tot := 0
	for e in F:
		tot += int(e.n)
	return float(f.n) / maxf(1, tot)


func city_at(x: int) -> Variant:
	for f in F:
		if f.alive:
			for c in f.cities:
				if int(c.t) == x:
					return c
	return null


# ================================================================ the clock
## the time since the last step as a share of a step (the interface draws the troops between two steps)
func alpha() -> float:
	return clampf(_acc / TICK, 0, 1)


func step(dt: float) -> void:
	if over != "":
		return
	_acc += dt
	var n := 0
	while _acc >= TICK and n < 80:
		_acc -= TICK
		n += 1
		_tick()


func _tick() -> void:
	t += TICK
	for f in F:
		if not f.alive:
			continue
		for c in f.cities:
			c.n = minf(c_max(f, c), float(c.n) + c_ups(f, c) * TICK)
		f.xp = float(f.xp) + xps(f) * TICK
	for x in _wip:
		_wip[x] = false
	_fights()
	for q in troops.duplicate():
		if troops.has(q):
			_troop(q)
	# what nobody works at any more slips back
	for x in _wip.keys():
		if not _wip[x]:
			prog[x] -= .4 * TICK
			if prog[x] <= 0 or by[x] < 0 or own[x] == by[x]:
				prog[x] = 0.0
				by[x] = -1
				_wip.erase(x)
			_tex(x)
			ver += 1
	_merge()
	for c in _bot_t:
		if F[c].alive and (c != me or auto_me) and t >= float(_bot_t[c]):
			_bot_t[c] = t + 1.0 + _rng.randf() * 1.5
			_bot(F[c])


# ================================================================ the orders
## a troop out of a city: a share of its units to point to
func act_city_send(f: int, ci: int, to: Vector2, frac: float) -> Dictionary:
	var A: Dictionary = F[f]
	if ci < 0 or ci >= A.cities.size():
		return {"tone": "warn", "t": "Немає такого міста", "d": ""}
	var c: Dictionary = A.cities[ci]
	var n: float = floorf(float(c.n) * clampf(frac, 0, 1))
	if n < 1:
		return {"tone": "warn", "t": "Замало військ", "d": "Місто ще набирає їх"}
	var p: Vector2 = cen[c.t]
	var path := _path(p, to)
	if path.is_empty():
		return {"tone": "warn", "t": "Туди не дістатися", "d": "Лише суходолом"}
	c.n = float(c.n) - n
	_tid += 1
	var q := {"id": _tid, "f": f, "n": n, "p": p, "pp": p, "path": path, "wi": 0, "idle": false, "fight": false}
	troops.append(q)
	return {"ok": true, "id": _tid}


## a troop somewhere else
func act_move(id: int, to: Vector2) -> Dictionary:
	var q: Variant = troop(id)
	if q == null:
		return {"tone": "warn", "t": "Загону вже немає", "d": ""}
	var path := _path(q.p, to)
	if path.is_empty():
		return {"tone": "warn", "t": "Туди не дістатися", "d": "Лише суходолом"}
	q.path = path
	q.wi = 0
	q.idle = false
	return {"ok": true}


func troop(id: int) -> Variant:
	for q in troops:
		if q.id == id:
			return q
	return null


## a new city on own land, at least CITY_GAP from the others
func act_city(f: int, x: int) -> Dictionary:
	var A: Dictionary = F[f]
	var why := city_why(f, x)
	if why != "":
		return {"tone": "warn", "t": "Тут не можна", "d": why}
	A.xp = float(A.xp) - city_cost(A)
	A.built = int(A.built) + 1
	A.cities.append({"t": x, "n": 0.0, "cap": false})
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
		for c in e.cities:
			if cen[int(c.t)].distance_to(cen[x]) < CITY_GAP:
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


# ================================================================ the way
## the way from a to b over the land: the triangles in between found, then pulled straight — the troop drives
## the longest straight runs that stay on land
func _path(a: Vector2, b: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var xa := tri_at(a.x, a.y)
	var xb := tri_at(b.x, b.y)
	if xa < 0 or xb < 0 or own[xa] < 0 or own[xb] < 0:
		return out
	if _clear(a, b):
		out.append(b)
		return out
	_gen += 1
	var q := PackedInt32Array([xb])
	_mark[xb] = _gen
	_prev[xb] = -1
	var qi := 0
	var found := false
	while qi < q.size():
		var y: int = q[qi]
		qi += 1
		if y == xa:
			found = true
			break
		for k in 3:
			var z := nb[y * 3 + k]
			if z >= 0 and _mark[z] != _gen:
				_mark[z] = _gen
				_prev[z] = y
				q.append(z)
	if not found:
		return out
	var pts := PackedVector2Array([a])
	var y := _prev[xa]
	while y >= 0 and y != xb:
		pts.append(cen[y])
		y = _prev[y]
	pts.append(b)
	# pulled straight: from each point the farthest one still in sight over land
	var i := 0
	while i < pts.size() - 1:
		var j := pts.size() - 1
		while j > i + 1 and not _clear(pts[i], pts[j]):
			j -= 1
		out.append(pts[j])
		i = j
	return out


## a straight run over land only
func _clear(a: Vector2, b: Vector2) -> bool:
	var n := int(ceil(a.distance_to(b) / .03))
	for k in range(1, n):
		var p := a.lerp(b, float(k) / n)
		var x := tri_at(p.x, p.y)
		if x < 0 or own[x] < 0:
			return false
	return true


# ================================================================ the troops
func _troop(q: Dictionary) -> void:
	q.pp = q.p
	if q.get("fight", false):
		return
	var f: int = q.f
	var here := tri_at(q.p.x, q.p.y)
	# where it goes next: only over what is its own (or nearly taken)
	var ahead := -1
	if q.wi < q.path.size():
		var tg: Vector2 = q.path[q.wi]
		var d: Vector2 = tg - q.p
		var st: float = spd(f) * TICK
		var nxt: Vector2 = tg if d.length() <= st else q.p + d.normalized() * st
		ahead = tri_at(nxt.x, nxt.y)
		var ok: bool = ahead < 0 or own[ahead] == f or (by[ahead] == f and prog[ahead] > .55)
		if ok:
			q.p = nxt
			if nxt == tg:
				q.wi += 1
				if q.wi >= q.path.size():
					q.idle = true
	# the land ahead and round it, taken one triangle after another
	var first := -1
	if ahead >= 0 and own[ahead] != f:
		first = ahead
	elif here >= 0 and own[here] != f:
		first = here
	var tri := _near_foreign(f, q.p, first)
	if tri.is_empty():
		return
	var w: float = WORK * sqrt(maxf(1.0, q.n)) * atk(f) * TICK / tri.size()
	for x in tri:
		if city_at(x) != null:   # a city is taken only when its units are beaten (_fights)
			continue
		if by[x] != f:
			by[x] = f
			prog[x] = 0.0
		var ge: float = g[x] * dfn(own[x])
		prog[x] += w / (1.0 + ge)
		_wip[x] = true
		if prog[x] >= 1.0:
			q.n -= LOSS * ge / atk(f) + .1
			_capture(x, f)
			if q.n < .5:
				troops.erase(q)
				return
		_tex(x)
		ver += 1


## the triangles not of f within CAP_R of p, the nearest first, the one ahead before all (at most three)
func _near_foreign(f: int, p: Vector2, first: int) -> Array:
	var x0 := tri_at(p.x, p.y)
	if x0 < 0:
		return []
	_gen += 1
	var q := PackedInt32Array([x0])
	_mark[x0] = _gen
	var qi := 0
	var found := []
	while qi < q.size() and qi < 80:
		var y: int = q[qi]
		qi += 1
		if own[y] != f:
			found.append([cen[y].distance_squared_to(p), y])
		for k in 3:
			var z := nb[y * 3 + k]
			if z >= 0 and _mark[z] != _gen and cen[z].distance_to(p) < CAP_R:
				_mark[z] = _gen
				q.append(z)
	found.sort_custom(func(a, b): return a[0] < b[0])
	var out := []
	if first >= 0:
		out.append(first)
	for e in found:
		if out.size() >= 3:
			break
		if not out.has(e[1]):
			out.append(e[1])
	return out


## troops near troops (or a city) of another state at war: both sides lose, the troops stand while they fight
func _fights() -> void:
	for q in troops:
		q.fight = false
	var hit := []
	for i in troops.size():
		var a: Dictionary = troops[i]
		for j in range(i + 1, troops.size()):
			var b: Dictionary = troops[j]
			if a.f != b.f and a.p.distance_to(b.p) < FIGHT_R:
				hit.append([a, b])
		for e in F:
			if int(e.cid) == a.f or not e.alive:
				continue
			for c in e.cities:
				if cen[int(c.t)].distance_to(a.p) < FIGHT_R:
					hit.append([a, c, e])
	for h in hit:
		var a: Dictionary = h[0]
		a.fight = true
		if h.size() == 2:
			var b: Dictionary = h[1]
			b.fight = true
			var da: float = FIGHT_K * float(b.n) * atk(b.f) / dfn(a.f) * TICK
			var db: float = FIGHT_K * float(a.n) * atk(a.f) / dfn(b.f) * TICK
			a.n = float(a.n) - da
			b.n = float(b.n) - db
		else:   # a troop at a city: the city's units and its walls
			var c: Dictionary = h[1]
			var e: Dictionary = h[2]
			if not e.cities.has(c):
				continue
			var cn: float = float(c.n) + CITY_WALL
			var da: float = FIGHT_K * cn * CITY_DEF * dfn(int(e.cid)) / dfn(a.f) * TICK
			var dc: float = FIGHT_K * float(a.n) * atk(a.f) / (CITY_DEF * dfn(int(e.cid))) * TICK
			a.n = float(a.n) - da
			c.n = float(c.n) - dc
			if float(c.n) <= 0 and a.n > 0:   # the city falls to the troop
				c.n = 0.0
				a.fight = false
				_capture(int(c.t), a.f)
	for q in troops.duplicate():
		if float(q.n) < .5:
			troops.erase(q)


## idle troops of a state close together become one
func _merge() -> void:
	var i := 0
	while i < troops.size():
		var a: Dictionary = troops[i]
		var j := i + 1
		while j < troops.size():
			var b: Dictionary = troops[j]
			if a.f == b.f and a.idle and b.idle and a.p.distance_to(b.p) < MERGE_R:
				a.n = float(a.n) + float(b.n)
				troops.remove_at(j)
			else:
				j += 1
		i += 1


func _capture(x: int, f: int) -> void:
	var o := own[x]
	own[x] = f
	g[x] = G_TAKEN
	by[x] = -1
	prog[x] = 0.0
	_wip.erase(x)
	_tex(x)
	ver += 1
	F[o].n -= 1
	F[f].n += 1
	F[f].took += 1
	F[o].lost += 1
	F[f].xp = float(F[f].xp) + TAKE_XP
	for c in F[o].cities.duplicate():
		if int(c.t) != x:
			continue
		F[o].cities.erase(c)
		var was_cap: bool = c.cap
		if F[f].act and F[f].alive:
			F[f].cities.append({"t": x, "n": 0.0, "cap": false})
			F[f].xp = float(F[f].xp) + (25.0 if was_cap else 8.0)
		if f == me:
			_event("good", ("Столицю %s захоплено" % F[o].name) if was_cap else "Місто захоплено", "Тепер воно набирає військо для вас")
		elif o == me:
			_event("bad", "Ворог захопив вашу столицю" if was_cap else "Ворог захопив ваше місто", F[f].name)
		if was_cap:
			_lose_cap(o, f)
	if F[o].act and F[o].alive and int(F[o].n) <= 0:
		_defeat(o, f)


## the capital taken: the oldest city is the new one; none — the state is defeated
func _lose_cap(o: int, by_: int) -> void:
	var A: Dictionary = F[o]
	if A.cities.size():
		A.cities[0].cap = true
		A.cap = int(A.cities[0].t)
		if o == me:
			_event("bad", "Нова столиця", "Нею стало ваше найстаріше місто")
		return
	_defeat(o, by_)


func _defeat(o: int, by_: int) -> void:
	var A: Dictionary = F[o]
	if not A.alive:
		return
	A.alive = false
	A.cap = -1
	A.cities = []
	for q in troops.duplicate():
		if q.f == o:
			troops.erase(q)
	if o == me:
		over = "lose"
		_event("bad", "Поразка", "Вашу державу розгромлено")
		return
	_event("good" if by_ == me else "", "%s розгромлено" % A.name, ("Ви здобули перемогу над ними" if by_ == me else "Їх розбив %s" % F[by_].name))
	if F.all(func(e): return int(e.cid) == me or not e.act or not e.alive):
		over = "win"
		_event("good", "Перемога", "Усіх суперників розгромлено")


func _event(tone: String, title: String, d: String) -> void:
	events.append({"tone": tone, "t": title, "d": d})


# ================================================================ the bots
## a bot every second or so: a city when it can, an upgrade; idle troops on; a troop out of a full city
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
	var mine: Array = troops.filter(func(q): return q.f == c)
	for q in mine:
		if q.idle and not q.fight and _near_foreign(c, q.p, -1).is_empty():
			var tg := _bot_target(c, tri_at(q.p.x, q.p.y))
			if tg >= 0:
				act_move(q.id, cen[tg])
	if mine.size() >= 2 + A.cities.size():
		return
	for i in A.cities.size():
		var ct: Dictionary = A.cities[i]
		if float(ct.n) >= maxf(15.0, c_max(A, ct) * .5):
			var tg := _bot_target(c, int(ct.t))
			if tg >= 0:
				act_city_send(c, i, cen[tg], .6 + _rng.randf() * .3)
			return


## a random triangle of a state (sampled: no list kept)
func _own_tri(c: int) -> int:
	for k in 4000:
		var x := _rng.randi() % nt
		if own[x] == c:
			return x
	return -1


## a target near a triangle of the bot: the nearest land of another, then a few steps into it (neutral land
## first while there is some near)
func _bot_target(c: int, from: int) -> int:
	if from < 0:
		return -1
	_gen += 1
	var q := PackedInt32Array([from])
	_mark[from] = _gen
	var qi := 0
	var cands := []
	while qi < q.size() and qi < 6000 and cands.size() < 40:
		var y: int = q[qi]
		qi += 1
		if own[y] != c:
			cands.append(y)
			continue
		for k in 3:
			var z := nb[y * 3 + k]
			if z >= 0 and _mark[z] != _gen:
				_mark[z] = _gen
				q.append(z)
	if cands.is_empty():
		return -1
	var neu: Array = cands.filter(func(y): return not F[own[y]].alive)
	var pick: int = neu[_rng.randi() % neu.size()] if neu.size() and _rng.randf() < .65 else cands[_rng.randi() % cands.size()]
	var o := own[pick]
	for s in 8 + _rng.randi() % 10:
		var y := nb[pick * 3 + _rng.randi() % 3]
		if y >= 0 and own[y] == o:
			pick = y
	return pick


# ================================================================ for the interface
## where a troop is drawn: between its last two steps
func troop_pos(q: Dictionary) -> Vector2:
	return (q.pp as Vector2).lerp(q.p, alpha())


func tri_at(x: float, z: float) -> int:
	return PolProd.tri_at(sim, x, z)
