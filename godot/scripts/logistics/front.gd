class_name Front
extends RefCounted
## «Фронт» (test): a war of crystals for the land of the generated map, nothing else on it — no towns, no roads.
## The land is cut into the lattice's squares (a cell: both triangles of a square at once). Every cell has its
## owner (a state), the units that stand in it, its own resistance and — while someone is taking it — the
## taker and how far it has got. The great crystal (the capital) and the small crystals make units into their
## cells every second, and the state its antimatter. A cell with units (a crystal's too) is picked with a
## click, and the next click sends a share of them: every unit runs on its own — out of its cell at a time of
## its own, at a speed of its own, off to a side of the way and swaying — fanning out of the cell it leaves and
## gathering again at the cell clicked; the way runs in straight lines over the land. Over own land they run freely; at a cell of
## another a unit strikes it — first its units, then its resistance — and is spent; the strike that breaks it
## takes the cell, and the next units run on into it. At the goal they stand. More units in a cell: the cell
## darker; over 100: it glows. Antimatter grows small crystals (where the player clicks), buys upgrades and
## raises walls of light on the sides of cells: for a while no cell behind a wall can be taken. The player and
## a few nearest states are at war (bots); the other states are neutral land, weakly held.
## A fixed clock (TICK): the same orders give the same war (later: the same war on a server).

const TICK := .05                # seconds of a step
const NEU_COL := Color(.17, .2, .23)
const PAL := ["#4fb3ff", "#e8604c", "#f0a83c", "#59c27a", "#a885f0", "#e070b0", "#d8cc50", "#4cc6c0"]
const BOTS := 5                  # the states at war besides the player
const CAP_UPS := 3.0             # units a second: the great crystal, a small one; the great one's bonus a cell held
const CITY_UPS := 1.0
const LAND_UPS := .008
const CAP_XP := 1.0              # antimatter a second: the great crystal, a small one; for a cell taken
const CITY_XP := .35
const TAKE_XP := .06
const G_LAND := 2.5              # the resistance of a cell (strikes) of a state at war, of neutral land, of land taken
const G_NEU := 1.5
const G_TAKEN := 1.0
const CITY_WALL := 10.0          # a crystal's cell: so much more resistance
const SPD := .3                  # world units a second
const OUT_T := [.01, .07]        # seconds between two units leaving a cell (at random within)
const SPREAD := .065             # how far off the way a unit runs (world units, at random round it)
const SWAY := [.008, .035]       # how far it sways from side to side
const CITY_GAP := .9             # world units between two crystals
const WALL_COST := 2.0           # antimatter a side of a cell; how long a wall stands (s)
const WALL_T := 45.0
const GLOW := 100                # units in a cell over which it glows
const UP := {"prod": ["Виробництво", "factory", .25], "atk": ["Атака", "bolt", .15], "def": ["Захист", "shield", .2], "spd": ["Швидкість", "ff", .25]}
const UP_MAX := 5

var sim: Variant
var sw := 0                      # the lattice: squares across, down
var sh := 0
var nk := 0
var x0 := 0.0                    # the world corner of square 0
var z0 := 0.0
var S := .125
var own := PackedInt32Array()    # the owner of a cell (a state), -1 the sea
var u := PackedFloat32Array()    # the units standing in it
var g := PackedFloat32Array()    # its resistance
var dmg := PackedFloat32Array()  # the strikes its resistance has taken
var by := PackedInt32Array()     # who is taking it (-1 nobody)
var prog := PackedFloat32Array() # how far (0..1)
var nb := PackedInt32Array()     # its four neighbours: up, right, down, left (-1: none or the sea)
var cen := PackedVector2Array()  # its middle on land (x, z)
var tex := PackedByteArray()     # for the map, 4 bytes a cell: owner + 1 (0 sea), taker + 1, progress × 255, units
var ver := 0                     # changes with every change of the land
var ucell := {}                  # the cells with units in them
var walls := {}                  # a side of a cell (edge id) → {f, end}: no cell of f on it can be taken
var F: Array = []                # by state: {cid, name, col, act, alive, cap, cities, xp, up, n, u, built, took, lost}
                                 # a crystal: {t (its cell), cap}; u: all its units, in cells and running
var me := -1
var groups: Array = []           # the units on their way: {id, f, dst, path, cum, len, s, ps, live, n, k, off, ph}:
                                 # each unit its distance along the way, its speed, its place off the way, its sway
var fx: Array = []               # flashes for the map: {p, t, f, big} (a strike, a cell taken)
var t := 0.0
var over := ""                   # "win" / "lose"
var events: Array = []           # {tone, t, d}: toasts for the interface
var bot_k := 1.0                 # the bots' production (the difficulty)
var auto_me := false             # tests: the player's state played by the bot too
var _lm := PackedByteArray()     # a square: bit 0 its first half on land, bit 1 its second
var _dg := PackedByteArray()     # a square: its diagonal «\\»
var _acc := 0.0
var _rng := RandomNumberGenerator.new()
var _mark := PackedInt32Array()  # the searches' marks (_gen), the way back
var _prev := PackedInt32Array()
var _gen := 0
var _bot_t := {}                 # state → the time of its next decision
var _wip := {}                   # cells being taken → struck this step
var _gid := 0
var _wall_t := 0.0


# ================================================================ the start
## the war on sim's world: the player's state cid with its great crystal on triangle cap_t; diff 0..2
func start(s: Variant, cid: int, cap_t: int, diff: int = 1) -> void:
	sim = s
	_rng.seed = int(sim.seed_value) ^ 0x7f3a
	bot_k = [.8, 1.0, 1.25][clampi(diff, 0, 2)]
	_lattice()
	F = []
	for c in sim.states.size():
		F.append({"cid": c, "name": String(sim.states[c].name), "col": NEU_COL, "act": false, "alive": false, "cap": -1, "cities": [],
			"xp": 0.0, "up": {"prod": 0, "atk": 0, "def": 0, "spd": 0}, "n": 0, "u": 0.0, "built": 0, "took": 0, "lost": 0})
	for k in nk:
		if own[k] >= 0:
			F[own[k]].n += 1
	me = cid
	# the bots: the states nearest the player's, big enough to fight
	var mid := _mid(cid)
	var cand := []
	for f in F:
		if int(f.cid) != cid and int(f.n) >= 20:
			cand.append([mid.distance_to(_mid(int(f.cid))), int(f.cid)])
	cand.sort_custom(func(a, b): return a[0] < b[0])
	var act := [cid]
	for e in cand.slice(0, BOTS):
		act.append(e[1])
	var mk := cap_t >> 1 if cap_t >= 0 else -1
	for i in act.size():
		var f: Dictionary = F[act[i]]
		f.act = true
		f.alive = true
		f.col = Color(PAL[i % PAL.size()])
		f.cap = mk if i == 0 and mk >= 0 and own[mk] == cid else _bot_cap(int(f.cid))
		f.cities = [{"t": f.cap, "cap": true}]
		_bot_t[int(f.cid)] = 3.0 + _rng.randf() * 3.0
	for k in nk:
		if own[k] >= 0:
			g[k] = G_LAND if F[own[k]].act else G_NEU
			_tex(k)
	for f in F:
		if f.alive:
			_addu(int(f.cap), 30.0)
	_event("", "Війна почалась", "Клікніть на великий кристал, потім — куди бігти юнітам. Так само — на клітинку з вашими юнітами.")


## the cells: a square of the lattice is land if one of its triangles is; its owner the owner of its land
## (its first half where the two differ); its middle the middle of its land
func _lattice() -> void:
	var w: Dictionary = sim.world_d
	var sql: PackedInt32Array = w.sql
	var sqd = w.sqd
	sw = int(w.sqw)
	sh = int(w.sqh)
	nk = sw * sh
	x0 = -float(w.mw) / 160.0
	z0 = -float(w.mh) / 160.0
	S = PolProd.SQ
	for a in [own, by]:
		a.resize(nk)
		a.fill(-1)
	for a in [u, g, dmg, prog]:
		a.resize(nk)
		a.fill(0.0)
	tex.resize(nk * 4)
	tex.fill(0)
	cen.resize(nk)
	nb.resize(nk * 4)
	nb.fill(-1)
	_mark.resize(nk)
	_mark.fill(0)
	_prev.resize(nk)
	_lm.resize(nk)
	_dg.resize(nk)
	for k in nk:
		var i := k % sw
		var j := k / sw
		var d: bool = bool(sqd[k])
		_dg[k] = 1 if d else 0
		_lm[k] = (1 if int(sql[k * 2]) >= 0 else 0) | (2 if int(sql[k * 2 + 1]) >= 0 else 0)
		var m := Vector2(.5, .5)
		for h in 2:
			var o := int(sql[k * 2 + h])
			if o < 0:
				continue
			if own[k] < 0:
				own[k] = o
			if d:
				m = Vector2(2.0 / 3.0, 1.0 / 3.0) if h == 0 else Vector2(1.0 / 3.0, 2.0 / 3.0)
			else:
				m = Vector2(1.0 / 3.0, 1.0 / 3.0) if h == 0 else Vector2(2.0 / 3.0, 2.0 / 3.0)
		if _lm[k] == 3:
			m = Vector2(.5, .5)
		cen[k] = Vector2(x0 + (i + m.x) * S, z0 + (j + m.y) * S)
	for k in nk:
		if own[k] < 0:
			continue
		var i := k % sw
		var j := k / sw
		var ns := [k - sw if j > 0 else -1, k + 1 if i < sw - 1 else -1, k + sw if j < sh - 1 else -1, k - 1 if i > 0 else -1]
		for e in 4:
			var y: int = ns[e]
			if y >= 0 and own[y] >= 0:
				nb[k * 4 + e] = y


func _tex(k: int) -> void:
	var i := k * 4
	tex[i] = own[k] + 1 if own[k] >= 0 else 0
	tex[i + 1] = by[k] + 1 if by[k] >= 0 else 0
	tex[i + 2] = int(clampf(prog[k], 0, 1) * 255.0)
	tex[i + 3] = mini(255, int(round(u[k])))


## units into (or out of) a cell, its owner's count with them
func _addu(k: int, d: float) -> void:
	u[k] = maxf(0.0, u[k] + d)
	if own[k] >= 0:
		F[own[k]].u = float(F[own[k]].u) + d
	if u[k] > 1e-3:
		ucell[k] = true
	else:
		u[k] = 0.0
		ucell.erase(k)
	_tex(k)
	ver += 1


## the middle of a state's land
func _mid(cid: int) -> Vector2:
	var s := Vector2.ZERO
	var n := 0
	for k in range(0, nk, 2):
		if own[k] == cid:
			s += cen[k]
			n += 1
	return s / maxf(1, n)


## a bot's great crystal: the cell of its capital town, else the middle of its land
func _bot_cap(cid: int) -> int:
	for p in sim.PL:
		if int(p.cid) == cid and String(p.get("type", "")) == "cap":
			var k := sq_at(float(p.x), float(p.z))
			if k >= 0 and own[k] == cid:
				return k
	var m := _mid(cid)
	var best := -1
	var bd := 1e9
	for k in nk:
		if own[k] == cid and cen[k].distance_squared_to(m) < bd:
			bd = cen[k].distance_squared_to(m)
			best = k
	return best


# ================================================================ the numbers
## units a second of a crystal (the great one: more, and a little for every cell held)
func c_ups(f: Dictionary, c: Dictionary) -> float:
	if not f.alive:
		return 0.0
	var r: float = (CAP_UPS + LAND_UPS * float(f.n)) if c.cap else CITY_UPS
	return r * (1.0 + UP.prod[2] * int(f.up.prod)) * (bot_k if int(f.cid) != me else 1.0)


func ups(f: Dictionary) -> float:
	var s := 0.0
	for c in f.cities:
		s += c_ups(f, c)
	return s


## up to how many units a crystal makes in its cell
func c_max(f: Dictionary, c: Dictionary) -> float:
	return (150.0 + .6 * float(f.n)) if c.cap else 60.0


func xps(f: Dictionary) -> float:
	return (CAP_XP + CITY_XP * (f.cities.size() - 1)) if f.alive else 0.0


## all of a state's units: in its cells and running
func army(f: Dictionary) -> float:
	return maxf(0.0, float(f.u))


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


func city_at(k: int) -> Variant:
	if k < 0 or own[k] < 0:
		return null
	for c in F[own[k]].cities:
		if int(c.t) == k:
			return c
	return null


## the resistance of a cell: its own, a crystal's walls with it
func base(k: int) -> float:
	return g[k] + (CITY_WALL if city_at(k) != null else 0.0)


# ================================================================ the clock
## the time since the last step as a share of a step (the interface draws the units between two steps)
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
	while fx.size() and t - float(fx[0].t) > 1.0:
		fx.pop_front()
	for f in F:
		if not f.alive:
			continue
		for c in f.cities:
			var k: int = c.t
			var m := c_max(f, c)
			if u[k] < m:
				_addu(k, minf(c_ups(f, c) * TICK, m - u[k]))
		f.xp = float(f.xp) + xps(f) * TICK
	for k in _wip:
		_wip[k] = false
	for G in groups.duplicate():
		_group(G)
		if int(G.n) <= 0:
			groups.erase(G)
	# what nobody strikes any more heals
	for k in _wip.keys():
		if not _wip[k]:
			dmg[k] -= .6 * TICK * base(k)
			if dmg[k] <= 0 or by[k] < 0 or own[k] == by[k]:
				dmg[k] = 0.0
				by[k] = -1
				_wip.erase(k)
			prog[k] = clampf(dmg[k] / base(k), 0, 1)
			_tex(k)
			ver += 1
	if t >= _wall_t:   # the walls that have stood their time fall
		_wall_t = t + .5
		for e in walls.keys():
			if float(walls[e].end) <= t:
				walls.erase(e)
	for c in _bot_t:
		if F[c].alive and (c != me or auto_me) and t >= float(_bot_t[c]):
			_bot_t[c] = t + 1.0 + _rng.randf() * 1.5
			_bot(F[c])


# ================================================================ the orders
## a share of the units of an own cell (a crystal's too) to the cell at point to
func act_send(f: int, src: int, to: Vector2, frac: float) -> Dictionary:
	if src < 0 or own[src] != f:
		return {"tone": "warn", "t": "Це не ваша клітинка", "d": ""}
	var n := int(floorf(u[src] * clampf(frac, 0, 1)))
	if n < 1:
		return {"tone": "warn", "t": "Замало юнітів", "d": "Тут їх ще немає"}
	var dst := sq_at(to.x, to.y)
	if dst < 0:
		return {"tone": "warn", "t": "Туди не дістатися", "d": "Лише суходолом"}
	if dst == src:
		return {"tone": "warn", "t": "Вони вже тут", "d": ""}
	var path := _path(cen[src], cen[dst])
	if path.is_empty():
		return {"tone": "warn", "t": "Туди не дістатися", "d": "Лише суходолом"}
	path.insert(0, cen[src])
	var cum := PackedFloat32Array([0.0])
	for i in range(1, path.size()):
		cum.append(cum[i - 1] + path[i - 1].distance_to(path[i]))
	_addu(src, -n)
	F[f].u = float(F[f].u) + n
	_gid += 1
	# each its own: when it leaves (s below 0: still in the cell), how fast, where off the way, how it sways
	var s := PackedFloat32Array()
	var k := PackedFloat32Array()
	var off := PackedFloat32Array()
	var ph := PackedFloat32Array()
	var at := 0.0
	var v := spd(f)
	for i in n:
		var ki := _rng.randf_range(.78, 1.3)
		s.append(-at * v * ki)
		at += _rng.randf_range(OUT_T[0], OUT_T[1])
		k.append(ki)
		off.append(clampf(_rng.randfn(0.0, SPREAD), -SPREAD * 2.2, SPREAD * 2.2))
		ph.append(_rng.randf() * 1000.0)
	var live := PackedByteArray()
	live.resize(n)
	live.fill(1)
	var hold := PackedFloat32Array()
	hold.resize(n)
	hold.fill(0.0)
	groups.append({"id": _gid, "f": f, "dst": dst, "path": path, "cum": cum, "len": cum[cum.size() - 1], "s": s, "ps": s.duplicate(), "live": live, "n": n,
		"k": k, "off": off, "ph": ph, "safe": 0.0, "safe_t": 0.0, "hold": hold})
	return {"ok": true, "id": _gid, "n": n}


## a small crystal on own land, at least CITY_GAP from the others
func act_city(f: int, k: int) -> Dictionary:
	var A: Dictionary = F[f]
	var why := city_why(f, k)
	if why != "":
		return {"tone": "warn", "t": "Тут не можна", "d": why}
	A.xp = float(A.xp) - city_cost(A)
	A.built = int(A.built) + 1
	A.cities.append({"t": k, "cap": false})
	return {"ok": true, "tone": "good", "t": "Новий кристал", "d": "Виробляє юнітів і антиматерію"}


func city_why(f: int, k: int) -> String:
	var A: Dictionary = F[f]
	if k < 0 or own[k] != f:
		return "Кристал вирощують лише на своїй землі"
	if float(A.xp) < city_cost(A):
		return "Бракує антиматерії: потрібно %d" % city_cost(A)
	for e in F:
		if not e.alive:
			continue
		for c in e.cities:
			if cen[int(c.t)].distance_to(cen[k]) < CITY_GAP:
				return "Надто близько до іншого кристала"
	return ""


func act_up(f: int, k: String) -> Dictionary:
	var A: Dictionary = F[f]
	if int(A.up[k]) >= UP_MAX:
		return {"tone": "warn", "t": "Найвищий рівень", "d": ""}
	var c := up_cost(A, k)
	if float(A.xp) < c:
		return {"tone": "warn", "t": "Бракує антиматерії", "d": "Потрібно %d" % c}
	A.xp = float(A.xp) - c
	A.up[k] = int(A.up[k]) + 1
	return {"ok": true}


# ================================================================ the walls
## a side of a cell: its id (k × 2 the right side of k, k × 2 + 1 its bottom), its two cells, its ends (world)
func edge_cells(e: int) -> Array:
	var k := e >> 1
	return [k, k + 1] if e & 1 == 0 else [k, k + sw]


func edge_ends(e: int) -> Array:
	var k := e >> 1
	var i := k % sw
	var j := k / sw
	if e & 1 == 0:
		return [Vector2(x0 + (i + 1) * S, z0 + j * S), Vector2(x0 + (i + 1) * S, z0 + (j + 1) * S)]
	return [Vector2(x0 + i * S, z0 + (j + 1) * S), Vector2(x0 + (i + 1) * S, z0 + (j + 1) * S)]


## the side of a cell nearest a world point (within a third of a square of it), -1 none
func edge_at(p: Vector2) -> int:
	var fu := (p.x - x0) / S
	var fv := (p.y - z0) / S
	var i := int(floor(fu))
	var j := int(floor(fv))
	if i < 0 or j < 0 or i >= sw or j >= sh:
		return -1
	var fx := fu - i
	var fy := fv - j
	var d := [fx, 1.0 - fx, fy, 1.0 - fy]
	var best := 0
	for n in 4:
		if d[n] < d[best]:
			best = n
	if d[best] > .34:
		return -1
	match best:
		0:
			return (j * sw + i - 1) * 2 if i > 0 else -1
		1:
			return (j * sw + i) * 2 if i < sw - 1 else -1
		2:
			return ((j - 1) * sw + i) * 2 + 1 if j > 0 else -1
		_:
			return (j * sw + i) * 2 + 1 if j < sh - 1 else -1


## the sides of k (up, right, down, left) as edge ids, -1 off the board
func _edges(k: int) -> Array:
	var i := k % sw
	var j := k / sw
	return [((k - sw) * 2 + 1) if j > 0 else -1, k * 2 if i < sw - 1 else -1, k * 2 + 1 if j < sh - 1 else -1, ((k - 1) * 2) if i > 0 else -1]


## a cell behind a wall of its owner: it cannot be taken
func shielded(k: int) -> bool:
	if walls.is_empty():
		return false
	for e in _edges(k):
		if e >= 0 and walls.has(e) and int(walls[e].f) == own[k]:
			return true
	return false


func wall_why(f: int, e: int) -> String:
	if e < 0:
		return "Тут немає грані"
	var c := edge_cells(e)
	if own[c[0]] < 0 or own[c[1]] < 0:
		return "Стіну ставлять лише між клітинками суходолу"
	if own[c[0]] != f and own[c[1]] != f:
		return "Стіну ставлять лише біля своєї землі"
	if walls.has(e) and int(walls[e].f) == f:
		return "Тут уже є стіна"
	if float(F[f].xp) < WALL_COST:
		return "Бракує антиматерії"
	return ""


## a wall on a side of a cell: for WALL_T seconds no cell of f on it can be taken
func act_wall(f: int, e: int) -> Dictionary:
	var why := wall_why(f, e)
	if why != "":
		return {"tone": "warn", "t": "Стіни тут не буде", "d": why}
	F[f].xp = float(F[f].xp) - WALL_COST
	walls[e] = {"f": f, "end": t + WALL_T}
	return {"ok": true}


# ================================================================ the way
## the way from a to b over the land: the cells in between found, then pulled straight — the units run the
## longest straight runs that stay on land (without a, with b)
func _path(a: Vector2, b: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var xa := sq_at(a.x, a.y)
	var xb := sq_at(b.x, b.y)
	if xa < 0 or xb < 0:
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
		for k in 4:
			var z := nb[y * 4 + k]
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
		if sq_at(p.x, p.y) < 0:
			return false
	return true


# ================================================================ the units on their way
## where unit i of a group is at distance s along its way: off to its side of it and swaying, the more the
## farther from both ends (they fan out of the cell they leave and gather at the goal); where that would be
## off the land, nearer the way
func gpos(G: Dictionary, s: float, i: int) -> Vector2:
	var path: PackedVector2Array = G.path
	var cum: PackedFloat32Array = G.cum
	var L: float = G.len
	s = clampf(s, 0.0, L)
	var j := 0
	while j < cum.size() - 2 and cum[j + 1] < s:
		j += 1
	var a: Vector2 = path[j]
	var b: Vector2 = path[j + 1]
	var sl: float = maxf(1e-5, cum[j + 1] - cum[j])
	var d := (b - a) / sl
	var p := a + d * (s - cum[j])
	var ph: float = G.ph[i]
	var sw: float = lerpf(SWAY[0], SWAY[1], fmod(ph * .137, 1.0))
	var off: float = G.off[i] + sw * sin(ph + s * (16.0 + 14.0 * fmod(ph * .371, 1.0)))
	off *= smoothstep(0.0, .22, s) * smoothstep(0.0, .3, L - s)
	if absf(off) < 1e-4:
		return p
	var n := Vector2(-d.y, d.x)
	for m in [1.0, .5]:
		var q: Vector2 = p + n * off * m
		if sq_at(q.x, q.y) >= 0:
			return q
	return p


## how far along a group's way all the land on both sides of it (as far as its units stray) is its own: there
## the units only run (looked at again twice a second)
func _safe(G: Dictionary) -> float:
	var f: int = G.f
	var path: PackedVector2Array = G.path
	var cum: PackedFloat32Array = G.cum
	var L: float = G.len
	var x := 0.0
	var j := 0
	while x < L:
		while j < cum.size() - 2 and cum[j + 1] < x:
			j += 1
		var d: Vector2 = (path[j + 1] - path[j]) / maxf(1e-5, cum[j + 1] - cum[j])
		var p: Vector2 = path[j] + d * (x - cum[j])
		var n := Vector2(-d.y, d.x)
		for o in [-.2, -.1, 0.0, .1, .2]:
			var c := sq_at(p.x + n.x * o, p.y + n.y * o)
			if c >= 0 and own[c] != f:
				return maxf(0.0, x - .09)
		x += .05
	return maxf(0.0, L - .06)


func _group(G: Dictionary) -> void:
	var f: int = G.f
	if t >= float(G.safe_t):
		G.safe = _safe(G)
		G.safe_t = t + .5
	var safe: float = G.safe
	var st: float = spd(f) * TICK
	var s: PackedFloat32Array = G.s
	var ps: PackedFloat32Array = G.ps
	var live: PackedByteArray = G.live
	var kk: PackedFloat32Array = G.k
	var hold: PackedFloat32Array = G.hold
	var L: float = G.len
	for i in s.size():
		if live[i] == 0:
			continue
		var s0 := s[i]
		ps[i] = s0
		var ns := minf(s0 + st * kk[i], L)
		if ns < safe:   # still waiting in the cell it leaves, or running over own land
			s[i] = ns
			continue
		if hold[i] > t:   # it waits at a wall
			continue
		var q := gpos(G, ns, i)
		var c := sq_at(q.x, q.y)
		if c >= 0 and own[c] != f:   # a cell of another: struck (behind a wall: the unit waits a while)
			if shielded(c):
				hold[i] = t + .4
				continue
			var took := _hit(c, f)
			_fx(q, f, took)
			if not took:
				live[i] = 0
				G.n = int(G.n) - 1
				F[f].u = float(F[f].u) - 1.0
				continue
		s[i] = ns
		if ns >= L:   # there: it stands in the cell
			live[i] = 0
			G.n = int(G.n) - 1
			F[f].u = float(F[f].u) - 1.0
			if c >= 0 and own[c] == f:
				_addu(c, 1.0)
	G.s = s
	G.ps = ps
	G.live = live
	G.hold = hold


## a flash on the map where a unit struck (big: where it took the cell); the old ones go
func _fx(p: Vector2, f: int, big: bool) -> void:
	fx.append({"p": p, "t": t, "f": f, "big": big})
	if fx.size() > 400:
		fx = fx.slice(fx.size() - 300)


## a unit of f strikes cell k: its units first, then its resistance; true when the strike takes it
func _hit(k: int, f: int) -> bool:
	var o := own[k]
	var h: float = atk(f) / dfn(o)
	if u[k] > 0:
		var d := minf(u[k], h)
		_addu(k, -d)
		h -= d
		if h <= 0:
			return false
	if by[k] != f:
		by[k] = f
		dmg[k] = 0.0
	dmg[k] += h
	_wip[k] = true
	var b := base(k)
	if dmg[k] >= b:
		_capture(k, f)
		return true
	prog[k] = clampf(dmg[k] / b, 0, 1)
	_tex(k)
	ver += 1
	return false


func _capture(k: int, f: int) -> void:
	var o := own[k]
	if u[k] > 0:
		_addu(k, -u[k])
	own[k] = f
	g[k] = G_TAKEN
	by[k] = -1
	dmg[k] = 0.0
	prog[k] = 0.0
	_wip.erase(k)
	_tex(k)
	ver += 1
	F[o].n -= 1
	F[f].n += 1
	F[f].took += 1
	F[o].lost += 1
	F[f].xp = float(F[f].xp) + TAKE_XP
	for c in F[o].cities.duplicate():
		if int(c.t) != k:
			continue
		F[o].cities.erase(c)
		var was_cap: bool = c.cap
		if F[f].act and F[f].alive:
			F[f].cities.append({"t": k, "cap": false})
			F[f].xp = float(F[f].xp) + (25.0 if was_cap else 8.0)
		if f == me:
			_event("good", ("Великий кристал %s захоплено" % F[o].name) if was_cap else "Кристал захоплено", "Тепер він виробляє юнітів для вас")
		elif o == me:
			_event("bad", "Ворог захопив ваш великий кристал" if was_cap else "Ворог захопив ваш кристал", F[f].name)
		if was_cap:
			_lose_cap(o, f)
	if F[o].act and F[o].alive and int(F[o].n) <= 0:
		_defeat(o, f)


## the great crystal taken: the oldest small one grows into it; none — the state is defeated
func _lose_cap(o: int, by_: int) -> void:
	var A: Dictionary = F[o]
	if A.cities.size():
		A.cities[0].cap = true
		A.cap = int(A.cities[0].t)
		if o == me:
			_event("bad", "Новий великий кристал", "Ним став ваш найстаріший кристал")
		return
	_defeat(o, by_)


func _defeat(o: int, by_: int) -> void:
	var A: Dictionary = F[o]
	if not A.alive:
		return
	A.alive = false
	A.cap = -1
	A.cities = []
	for G in groups.duplicate():
		if G.f == o:
			groups.erase(G)
	for k in ucell.keys():
		if own[k] == o:
			_addu(k, -u[k])
	A.u = 0.0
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
## a bot every second or so: a crystal when it can, walls before units of an enemy near its crystals, an
## upgrade; units on from a cell where they stand, or out of a full crystal
func _bot(A: Dictionary) -> void:
	var c: int = A.cid
	if float(A.xp) >= city_cost(A) and _rng.randf() < .7:
		for k in 30:
			var x := _own_sq(c)
			if x >= 0 and city_why(c, x) == "":
				act_city(c, x)
				return
	if float(A.xp) >= 16 and _rng.randf() < .5:
		for G in groups:
			if G.f == c or not F[G.f].alive:
				continue
			var h: Variant = head(G)
			if h != null and A.cities.any(func(ct): return cen[int(ct.t)].distance_to(h) < 1.0):
				if _wall_near(c, h, 8) > 0:
					return
				break
	var ks := UP.keys()
	var k: String = ks[_rng.randi() % ks.size()]
	if float(A.xp) >= up_cost(A, k) + 20 and int(A.up[k]) < UP_MAX:
		act_up(c, k)
		return
	if groups.filter(func(G): return G.f == c).size() >= 2 + A.cities.size():
		return
	var cities := {}
	for ct in A.cities:
		cities[int(ct.t)] = ct
	for x in ucell:   # units standing at the front: on
		if own[x] == c and not cities.has(x) and u[x] >= 12:
			var tg := _bot_target(c, x)
			if tg >= 0:
				act_send(c, x, cen[tg], .9)
				return
	for ct in A.cities:
		var x: int = ct.t
		if u[x] >= maxf(15.0, c_max(A, ct) * .5):
			var tg := _bot_target(c, x)
			if tg >= 0:
				act_send(c, x, cen[tg], .6 + _rng.randf() * .3)
			return


## walls on the sides of c's land that face another's, near p (at most n); how many were raised
func _wall_near(c: int, p: Vector2, n: int) -> int:
	var made := 0
	var k0 := sq_at(p.x, p.y)
	if k0 < 0:
		return 0
	_gen += 1
	var q := PackedInt32Array([k0])
	_mark[k0] = _gen
	var qi := 0
	while qi < q.size() and qi < 60 and made < n:
		var y: int = q[qi]
		qi += 1
		if own[y] == c:
			var es := _edges(y)
			for d in 4:
				var z := nb[y * 4 + d]
				if z >= 0 and own[z] != c and es[d] >= 0 and wall_why(c, es[d]) == "":
					act_wall(c, es[d])
					made += 1
		for d in 4:
			var z := nb[y * 4 + d]
			if z >= 0 and _mark[z] != _gen and cen[z].distance_to(p) < .45:
				_mark[z] = _gen
				q.append(z)
	return made


## a random cell of a state (sampled: no list kept)
func _own_sq(c: int) -> int:
	for k in 4000:
		var x := _rng.randi() % nk
		if own[x] == c:
			return x
	return -1


## a target near a cell of the bot: the nearest land of another, then a few steps into it (neutral land first
## while there is some near)
func _bot_target(c: int, from: int) -> int:
	if from < 0:
		return -1
	_gen += 1
	var q := PackedInt32Array([from])
	_mark[from] = _gen
	var qi := 0
	var cands := []
	while qi < q.size() and qi < 4000 and cands.size() < 30:
		var y: int = q[qi]
		qi += 1
		if own[y] != c:
			cands.append(y)
			continue
		for k in 4:
			var z := nb[y * 4 + k]
			if z >= 0 and _mark[z] != _gen:
				_mark[z] = _gen
				q.append(z)
	if cands.is_empty():
		return -1
	var neu: Array = cands.filter(func(y): return not F[own[y]].alive)
	var pick: int = neu[_rng.randi() % neu.size()] if neu.size() and _rng.randf() < .65 else cands[_rng.randi() % cands.size()]
	var o := own[pick]
	for s in 4 + _rng.randi() % 6:
		var y := nb[pick * 4 + _rng.randi() % 4]
		if y >= 0 and own[y] == o:
			pick = y
	return pick


# ================================================================ for the interface
## the first of a group's units on the way (null: none out yet)
func head(G: Dictionary) -> Variant:
	var s: PackedFloat32Array = G.s
	for i in s.size():
		if G.live[i] == 1:
			return gpos(G, maxf(0.0, s[i]), i) if s[i] > 0 else null
	return null


## the cell at a world point: only where the point is on a land triangle (the coast stays as it is)
func sq_at(x: float, z: float) -> int:
	var fu := (x - x0) / S
	var fv := (z - z0) / S
	if fu < 0 or fv < 0:
		return -1
	var i := int(fu)
	var j := int(fv)
	if i >= sw or j >= sh:
		return -1
	var k := j * sw + i
	var lm := _lm[k]
	if lm == 3:
		return k
	if lm == 0:
		return -1
	var fx := fu - i
	var fy := fv - j
	var h := (0 if fx > fy else 1) if _dg[k] == 1 else (0 if fx + fy < 1.0 else 1)
	return k if (lm >> h) & 1 else -1
