class_name Front
extends RefCounted
## «Фронт» (test): a war of crystals for the land of the generated map, nothing else on it — no towns, no roads.
## The land is cut into the lattice's squares (a cell: both triangles of a square at once). Every cell has its
## owner (a state), the units that stand in it, its own resistance and — while someone is taking it — the
## taker and how far it has got. The great crystal (the capital) and the small crystals make units into their
## cells every second, and the state its antimatter. A cell with units (a crystal's too) is picked with a
## click, and the next click sends a share of them as one army — a stream of light: its head runs from cell
## to cell through their middles by the shortest way (few turns; round the cells behind walls — no way: it
## waits, then stands where it is), its tail follows (the longer, the more units), and at the goal it pours into
## the cell; a click on its head and on the land again turns it elsewhere. Over own land it runs freely; at a
## cell of another the head stops and strikes it — first its units, then its resistance — spending the army's
## own (the more of them, the faster); the strike that breaks it takes the cell, and the head runs on into it. More units in a cell: the
## cell darker; over 100: it glows. Antimatter grows small crystals (where the player clicks), buys upgrades and
## raises walls of light on the sides of cells: for a while no cell behind a wall can be taken. The player and
## a few nearest states are at war (bots); the other states are neutral land, weakly held.
## A fixed clock (TICK): the same orders give the same war (later: the same war on a server).

const TICK := .05                # seconds of a step
const NEU_COL := Color(.17, .2, .23)
const PAL := ["#4fb3ff", "#e8604c", "#f0a83c", "#59c27a", "#a885f0", "#e070b0", "#d8cc50", "#4cc6c0", "#ff8a3d",
	"#7d8cff", "#b4e05a", "#ff5c8a", "#3ddc97", "#c9a27a", "#e0e6f0"]
const PLAYERS := 6               # the states at war, the player's among them (2…15)
const PEACE_T := 30.0            # seconds of the truce at the start: every border a wall, nobody crosses one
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
const STRIKE := 5.0              # units an army spends a second striking a cell: so many, and a share of it
const STRIKE_K := .06
const STUCK_T := 6.0             # seconds an army waits at walls with no way round them before it stands
const BEAM := [.1, .0035, .55]   # the stream's length (world units): at least, a unit, at most
const CITY_GAP := .9             # world units between two crystals
const WALL_COST := 2.0           # antimatter a side of a cell; how long a wall stands (s)
const WALL_T := 30.0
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
var reg := PackedInt32Array()    # the state a cell belonged to on the map (the borders of the truce)
var peace_e := PackedInt32Array()   # the sides of cells on the borders (the walls of the truce)
var F: Array = []                # by state: {cid, name, col, act, alive, cap, cities, xp, up, n, u, built, took, lost}
                                 # a crystal: {t (its cell), cap}; u: all its units, in cells and running
var me := -1
var groups: Array = []           # the armies on their way: {id, f, n, cells (the way, from cell to cell), pts (their
                                 # middles), cum (the distance to each), s (the head along it), tl (the tail), ps, ptl
                                 # (both a step ago), ci (the cell of the head), dst, fight (the cell struck, -1),
                                 # stuck, st0, rt, fx_t}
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
var _dist := PackedInt32Array()  # the searches' steps to the goal
var _gen := 0
var _bot_t := {}                 # state → the time of its next decision
var _wip := {}                   # cells being taken → struck this step
var _gid := 0
var _wall_t := 0.0


# ================================================================ the start
## the war on sim's world: the player's state cid with its great crystal on triangle cap_t; diff 0..2
func start(s: Variant, cid: int, cap_t: int, diff: int = 1, players: int = PLAYERS) -> void:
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
	reg = own.duplicate()
	peace_e = PackedInt32Array()
	for k in nk:
		for e in [k * 2 if k % sw < sw - 1 else -1, k * 2 + 1 if k / sw < sh - 1 else -1]:
			if e >= 0 and border(e):
				peace_e.append(e)
	me = cid
	# the bots: the states nearest the player's, big enough to fight
	var mid := _mid(cid)
	var cand := []
	for f in F:
		if int(f.cid) != cid and int(f.n) >= 20:
			cand.append([mid.distance_to(_mid(int(f.cid))), int(f.cid)])
	cand.sort_custom(func(a, b): return a[0] < b[0])
	var act := [cid]
	for e in cand.slice(0, clampi(players, 2, PAL.size()) - 1):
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
	# at the start every state at war holds the cell of its great crystal only; the rest of its land is no one's
	# (a neutral twin of it: its borders and its name stay on the map), to be taken
	var twin := {}
	for c in act:
		var f: Dictionary = F[c]
		var tw := {"cid": F.size(), "name": f.name, "col": NEU_COL, "act": false, "alive": false, "cap": -1, "cities": [],
			"xp": 0.0, "up": {"prod": 0, "atk": 0, "def": 0, "spd": 0}, "n": 0, "u": 0.0, "built": 0, "took": 0, "lost": 0}
		F.append(tw)
		twin[c] = int(tw.cid)
	for k in nk:
		var o := own[k]
		if o >= 0 and twin.has(o) and k != int(F[o].cap):
			own[k] = twin[o]
			F[o].n -= 1
			F[twin[o]].n += 1
	for k in nk:
		if own[k] >= 0:
			g[k] = G_LAND if F[own[k]].act else G_NEU
			_tex(k)
	for f in F:
		if f.alive:
			_addu(int(f.cap), 30.0)
	_event("", "Перемир'я", "Перші %d секунд кордони закриті стінами: розширюйтеся на своїй землі. Клікніть на кристал, потім — куди йти." % int(PEACE_T))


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
	_dist.resize(nk)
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
	var was := t < PEACE_T
	t += TICK
	if was and t >= PEACE_T:
		_event("warn", "Перемир'я скінчилось", "Кордони відкриті — війна почалась")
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
		if float(G.n) <= 0:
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
	var n: float = u[src] if frac >= .999 else floorf(u[src] * clampf(frac, 0, 1))   # all: the bits of units too
	if n < 1:
		return {"tone": "warn", "t": "Замало юнітів", "d": "Тут їх ще немає"}
	var dst := sq_at(to.x, to.y)
	if dst < 0:
		return {"tone": "warn", "t": "Туди не дістатися", "d": "Лише суходолом"}
	if dst == src:
		return {"tone": "warn", "t": "Вони вже тут", "d": ""}
	if own[dst] != f and closed(dst, f):
		return {"tone": "warn", "t": "Туди не дістатися", "d": ("Перемир'я: кордони закриті ще %d с" % ceili(peace_left())) if peace() and reg[dst] != f else "Клітинка за стіною"}
	var cells := _cells(src, dst, f)
	if cells.is_empty():
		return {"tone": "warn", "t": "Туди не дістатися", "d": "Шлях закривають стіни або море"}
	_addu(src, -n)
	F[f].u = float(F[f].u) + n
	_gid += 1
	var G := {"id": _gid, "f": f, "n": n, "s": 0.0, "tl": 0.0, "ps": 0.0, "ptl": 0.0, "ci": 0, "dst": dst, "fight": -1,
		"stuck": false, "st0": 0.0, "rt": 0.0, "fx_t": 0.0}
	_way(G, cells)
	groups.append(G)
	return {"ok": true, "id": _gid, "n": int(round(n))}


## the way of an army: its cells, their middles, the distance to each
func _way(G: Dictionary, cells: PackedInt32Array) -> void:
	var pts := PackedVector2Array()
	var cum := PackedFloat32Array()
	for i in cells.size():
		pts.append(cen[cells[i]])
		cum.append(0.0 if i == 0 else cum[i - 1] + pts[i - 1].distance_to(pts[i]))
	G.cells = cells
	G.pts = pts
	G.cum = cum


## an army's way from the cell of its head on to new cells w (w[0] that cell): what the stream already covers
## kept, the head back at that cell's middle
func _reway(G: Dictionary, w: PackedInt32Array) -> void:
	var cells: PackedInt32Array = G.cells
	var cum: PackedFloat32Array = G.cum
	var ci: int = G.ci
	var ti := 0
	while ti < ci and cum[ti + 1] <= float(G.tl):
		ti += 1
	var nc := cells.slice(ti, ci)
	nc.append_array(w)
	var o := cum[ti]
	var hs := cum[ci] - o
	_way(G, nc)
	G.ci = ci - ti
	G.s = hs
	G.ps = minf(float(G.ps) - o, hs)
	G.tl = clampf(float(G.tl) - o, 0.0, hs)
	G.ptl = clampf(float(G.ptl) - o, 0.0, hs)


## an army on its way turned to the cell at point to — all of it, or a share of it split off (a new stream from
## the cell of its head; the rest goes on)
func act_move(f: int, gid: int, to: Vector2, frac: float = 1.0) -> Dictionary:
	var G: Variant = group(gid)
	if G == null or int(G.f) != f:
		return {"tone": "warn", "t": "Цієї армії вже немає", "d": ""}
	var dst := sq_at(to.x, to.y)
	if dst < 0:
		return {"tone": "warn", "t": "Туди не дістатися", "d": "Лише суходолом"}
	if own[dst] != f and closed(dst, f):
		return {"tone": "warn", "t": "Туди не дістатися", "d": ("Перемир'я: кордони закриті ще %d с" % ceili(peace_left())) if peace() and reg[dst] != f else "Клітинка за стіною"}
	var w := _cells(int(G.cells[int(G.ci)]), dst, f)
	if w.is_empty():
		return {"tone": "warn", "t": "Туди не дістатися", "d": "Шлях закривають стіни або море"}
	if frac < .999:   # a share split off
		var m := floorf(float(G.n) * clampf(frac, 0, 1))
		if m < 1 or float(G.n) - m < 1:
			return {"tone": "warn", "t": "Замало юнітів", "d": "Нема кого відділити"}
		G.n = float(G.n) - m
		_gid += 1
		var H := {"id": _gid, "f": f, "n": m, "s": 0.0, "tl": 0.0, "ps": 0.0, "ptl": 0.0, "ci": 0, "dst": dst, "fight": -1,
			"stuck": false, "st0": 0.0, "rt": 0.0, "fx_t": 0.0}
		_way(H, w)
		groups.append(H)
		return {"ok": true, "id": _gid, "n": int(m)}
	_reway(G, w)
	G.dst = dst
	G.stuck = false
	G.fight = -1
	return {"ok": true}


func group(gid: int) -> Variant:
	for G in groups:
		if int(G.id) == gid:
			return G
	return null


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


## the truce at the start: every border a wall
func peace() -> bool:
	return t < PEACE_T


## seconds of the truce left
func peace_left() -> float:
	return maxf(PEACE_T - t, 0.0)


## a cell f cannot take now: behind a wall of its owner, or over a border in the truce
func closed(k: int, f: int) -> bool:
	return (t < PEACE_T and reg[k] != f) or shielded(k)


## a side of a cell on a border of the map's states (both on land)
func border(e: int) -> bool:
	var c := edge_cells(e)
	return reg[c[0]] >= 0 and reg[c[1]] >= 0 and reg[c[0]] != reg[c[1]]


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
## the shortest way from cell a to cell b from middle to middle (a first), round the cells behind walls of f's
## foes: of the shortest ways, one that turns little (on straight while it can); empty: none
func _cells(a: int, b: int, f: int = -1) -> PackedInt32Array:
	var out := PackedInt32Array()
	if a < 0 or b < 0 or own[a] < 0 or own[b] < 0 or _blocked(b, f):
		return out
	_gen += 1
	var q := PackedInt32Array([b])
	_mark[b] = _gen
	_dist[b] = 0
	var qi := 0
	var found := a == b
	while qi < q.size() and not found:
		var y: int = q[qi]
		qi += 1
		for k in 4:
			var z := nb[y * 4 + k]
			if z >= 0 and _mark[z] != _gen and (z == a or not _blocked(z, f)):
				_mark[z] = _gen
				_dist[z] = _dist[y] + 1
				if z == a:
					found = true
					break
				q.append(z)
	if not found:
		return out
	out.append(a)
	var y := a
	var dir := -1
	while y != b:
		var nx := -1
		var nd := -1
		for k in 4:
			var z := nb[y * 4 + k]
			if z >= 0 and _mark[z] == _gen and _dist[z] == _dist[y] - 1 and (nx < 0 or k == dir):
				nx = z
				nd = k
		if nx < 0:
			return PackedInt32Array()
		dir = nd
		y = nx
		out.append(y)
	return out


## a cell an army of f cannot enter: another's, behind its wall
func _blocked(c: int, f: int) -> bool:
	return f >= 0 and own[c] != f and closed(c, f)


# ================================================================ the armies on their way
## the length of an army's stream
func blen(n: float) -> float:
	return clampf(BEAM[0] + BEAM[1] * n, BEAM[0], BEAM[2])


## a step of an army: its head on along its way; at a cell of another it stops at its side and strikes it until
## it is taken (or the army is spent); behind a wall — a way round it, none: it waits, and in the end stands
## where it is. The tail follows; at the goal the stream pours into the cell
func _group(G: Dictionary) -> void:
	var f: int = G.f
	G.ps = G.s
	G.ptl = G.tl
	var cells: PackedInt32Array = G.cells
	var cum: PackedFloat32Array = G.cum
	var L: float = cum[cum.size() - 1]
	var st := spd(f) * TICK
	var ci: int = G.ci
	var s: float = G.s
	if s < L:
		var ns := minf(s + st, L)
		if ci < cells.size() - 1:
			var bnd := (cum[ci] + cum[ci + 1]) * .5
			if ns >= bnd:
				var c := cells[ci + 1]
				if own[c] != f:
					ns = minf(ns, bnd - .004)
					if closed(c, f):   # a wall: a way round it
						G.fight = -1
						G.s = maxf(s, ns)
						if t >= float(G.rt):
							G.rt = t + .5
							var w := _cells(cells[ci], int(G.dst), f)
							if w.size() < 2 or w[1] == c:
								if not G.stuck:
									G.stuck = true
									G.st0 = t
							else:
								_reway(G, w)
								G.stuck = false
						if G.stuck and t - float(G.st0) > STUCK_T:
							_settle(G, int(G.cells[int(G.ci)]))
							return
						_tail(G, st)
						return
					G.fight = c
					var m := minf(float(G.n), (STRIKE + STRIKE_K * float(G.n)) * TICK)
					var r := _strike(c, f, m)
					G.n = float(G.n) - float(r.spent)
					F[f].u = float(F[f].u) - float(r.spent)
					if t >= float(G.fx_t):
						G.fx_t = t + .12
						_fx(G.pts[ci].lerp(G.pts[ci + 1], .5), f, false)
					if float(G.n) < .5:   # spent
						F[f].u = float(F[f].u) - float(G.n)
						G.n = 0.0
						return
					if r.took:
						_fx(cen[c], f, true)
						ci += 1
						ns = bnd + .004
					else:
						G.s = maxf(s, ns)
						_tail(G, st)
						return
				else:
					ci += 1
		G.fight = -1
		G.stuck = false
		G.s = ns
		G.ci = ci
	_tail(G, st)


## the tail after the head, the stream as long as its units ask; the head at the goal: the stream pours into it
func _tail(G: Dictionary, st: float) -> void:
	var cum: PackedFloat32Array = G.cum
	var L: float = cum[cum.size() - 1]
	var s: float = G.s
	var tl := maxf(float(G.tl), minf(s - blen(float(G.n)), float(G.tl) + st * 2.5))   # it catches up smoothly
	if s < L - 1e-5:
		G.tl = tl
		return
	var rest := L - tl
	var d := minf(st * 1.6, rest)
	if rest <= 1e-4 or float(G.n) < 1.0 or d >= rest:
		_settle(G, int(G.dst))
		return
	var tr: float = float(G.n) * d / rest
	var dst: int = G.dst
	G.n = float(G.n) - tr
	F[int(G.f)].u = float(F[int(G.f)].u) - tr
	if own[dst] == int(G.f):
		_addu(dst, tr)
	G.tl = tl + d


## an army stands in cell c (its own: the units its; not — they are lost)
func _settle(G: Dictionary, c: int) -> void:
	var f: int = G.f
	var n: float = G.n
	F[f].u = float(F[f].u) - n
	G.n = 0.0
	if c >= 0 and own[c] == f:
		_addu(c, n)


## a flash on the map where an army strikes (big: where it took the cell); the old ones go
func _fx(p: Vector2, f: int, big: bool) -> void:
	fx.append({"p": p, "t": t, "f": f, "big": big})
	if fx.size() > 400:
		fx = fx.slice(fx.size() - 300)


## m units of f strike cell k: its units first, then its resistance; how many were spent (the rest of the strike
## that breaks it is left), whether it was taken
func _strike(k: int, f: int, m: float) -> Dictionary:
	var o := own[k]
	var a: float = atk(f) / dfn(o)
	var h := m * a
	if u[k] > 0:
		var d := minf(u[k], h)
		_addu(k, -d)
		h -= d
		if h <= 1e-6:
			return {"spent": m, "took": false}
	if by[k] != f:
		by[k] = f
		dmg[k] = 0.0
	dmg[k] += h
	_wip[k] = true
	var b := base(k)
	if dmg[k] >= b:
		var left := (dmg[k] - b) / a
		_capture(k, f)
		return {"spent": maxf(0.0, m - left), "took": true}
	prog[k] = clampf(dmg[k] / b, 0, 1)
	_tex(k)
	ver += 1
	return {"spent": m, "took": false}


## a single unit of f strikes cell k; true when the strike takes it
func _hit(k: int, f: int) -> bool:
	return _strike(k, f, 1.0).took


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
			var h: Vector2 = head(G)
			if A.cities.any(func(ct): return cen[int(ct.t)].distance_to(h) < 1.0):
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
			if not closed(y, c):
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
		if y >= 0 and own[y] == o and not closed(y, c):
			pick = y
	return pick


# ================================================================ for the interface
## a point at distance d along an army's way
func at(G: Dictionary, d: float) -> Vector2:
	var pts: PackedVector2Array = G.pts
	var cum: PackedFloat32Array = G.cum
	if pts.size() == 1:
		return pts[0]
	var j := 0
	while j < cum.size() - 2 and cum[j + 1] < d:
		j += 1
	return pts[j].lerp(pts[j + 1], clampf((d - cum[j]) / maxf(1e-5, cum[j + 1] - cum[j]), 0, 1))


## where an army's head is (al: the share of a step since the last one — drawn gliding between two steps)
func head(G: Dictionary, al: float = 1.0) -> Vector2:
	return at(G, lerpf(float(G.ps), float(G.s), al))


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
