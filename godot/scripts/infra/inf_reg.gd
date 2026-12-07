class_name InfReg
extends RefCounted
## «Країна»: the regions (області) of each state. Its biggest towns, spread over its land, are the regions'
## centres; every triangle of the state belongs to the centre nearest it over the state's own land (Dijkstra
## along the triangles, so a region is one piece and does not jump a bay). Worked out once from the world (the
## land and the towns do not move): sim's meta "inf_reg" — {"t": region per triangle (-1 none), "r": the regions
## [{id, c, city, name, x, z, n}], "segs": the borders between two regions of one state [x1, z1, x2, z2]}.

const PER := 3.0        # a region for about so many towns
const MIN_R := 2
const MAX_R := 7
const MIN_T := 40       # the triangles a region has at least (a small state is cut in fewer)


static func of(sim: Variant) -> Dictionary:
	if sim.has_meta("inf_reg"):
		return sim.get_meta("inf_reg")
	var R := _build(sim)
	sim.set_meta("inf_reg", R)
	return R


## the region of a point (-1: none)
static func at(sim: Variant, x: float, z: float) -> int:
	var t := PolProd.tri_at(sim, x, z)
	if t < 0:
		return -1
	return int(of(sim).t[t])


static func name_of(sim: Variant, r: int) -> String:
	var A: Array = of(sim).r
	return String(A[r].name) if r >= 0 and r < A.size() else ""


## the corners of a triangle: lattice vertices (i, j)
static func _corners(w: Dictionary, t: int) -> Array:
	var k := t / 2
	var h := t % 2
	var i := k % int(w.sqw)
	var j := k / int(w.sqw)
	var A := Vector2i(i, j)
	var B := Vector2i(i + 1, j)
	var C := Vector2i(i + 1, j + 1)
	var D := Vector2i(i, j + 1)
	if w.sqd[k]:
		return [A, B, C] if h == 0 else [A, C, D]
	return [A, B, D] if h == 0 else [B, C, D]


static func _vxz(w: Dictionary, v: Vector2i) -> Vector2:
	return Vector2(v.x * PolProd.SQ - float(w.mw) / 160.0, v.y * PolProd.SQ - float(w.mh) / 160.0)


static func _build(sim: Variant) -> Dictionary:
	var w: Dictionary = sim.world_d
	var sql: PackedInt32Array = w.sql
	var nt := sql.size()
	var I := InfWorld.of(sim)
	# the triangles' centres and their neighbours over a shared side (the land of one state only)
	var cen := PackedVector2Array()
	cen.resize(nt)
	var side := {}   # a side's two vertices → the triangles on it
	for t in nt:
		if sql[t] < 0:
			continue
		var cs := _corners(w, t)
		cen[t] = (_vxz(w, cs[0]) + _vxz(w, cs[1]) + _vxz(w, cs[2])) / 3.0
		for e in [[cs[0], cs[1]], [cs[1], cs[2]], [cs[0], cs[2]]]:
			var key := Vector4i(e[0].x, e[0].y, e[1].x, e[1].y) if (e[0].x < e[1].x or (e[0].x == e[1].x and e[0].y < e[1].y)) else Vector4i(e[1].x, e[1].y, e[0].x, e[0].y)
			if not side.has(key):
				side[key] = []
			side[key].append(t)
	var nb := {}
	for key in side:
		var ts: Array = side[key]
		if ts.size() == 2 and sql[ts[0]] == sql[ts[1]]:
			for a in 2:
				if not nb.has(ts[a]):
					nb[ts[a]] = []
				nb[ts[a]].append(ts[1 - a])
	# the centres: each state's biggest towns, far enough apart
	var tb := InfGov.tris_by(sim)
	var regs := []
	var reg := PackedInt32Array()
	reg.resize(nt)
	reg.fill(-1)
	var dist := PackedFloat64Array()
	dist.resize(nt)
	dist.fill(1e18)
	var heap := []
	for c in tb:
		var tris: PackedInt32Array = tb[c]
		var cts: Array = I.cities.filter(func(ct): return int(ct.cid) == int(c))
		cts.sort_custom(func(a, b): return float(a.pop) > float(b.pop))
		var k := clampi(roundi(cts.size() / PER), MIN_R, MAX_R)
		k = mini(k, maxi(1, tris.size() / MIN_T))
		k = mini(k, cts.size())
		var gap := sqrt(tris.size() * PolProd.SQ * PolProd.SQ * .5 / maxf(1.0, k)) * .6
		var picked := []
		for pass_ in 2:   # far apart first; then, if too few, any of the rest
			for ct in cts:
				if picked.size() >= k:
					break
				if picked.has(ct):
					continue
				var t := PolProd.tri_at(sim, float(ct.x), float(ct.z))
				if t < 0 or sql[t] != int(c):
					continue
				var far := true
				if pass_ == 0:
					for p in picked:
						if Vector2(float(p.x) - float(ct.x), float(p.z) - float(ct.z)).length() < gap:
							far = false
							break
				if far:
					picked.append(ct)
		if picked.is_empty() and tris.size():   # no town on its land: one region, round its middle
			regs.append({"id": regs.size(), "c": int(c), "city": -1, "name": "", "x": 0.0, "z": 0.0, "n": 0})
			var t0: int = tris[0]
			dist[t0] = 0.0
			reg[t0] = regs.size() - 1
			_push(heap, [0.0, t0])
			continue
		for ct in picked:
			var t := PolProd.tri_at(sim, float(ct.x), float(ct.z))
			regs.append({"id": regs.size(), "c": int(c), "city": int(ct.id), "name": adj(String(ct.name)), "x": 0.0, "z": 0.0, "n": 0})
			dist[t] = 0.0
			reg[t] = regs.size() - 1
			_push(heap, [0.0, t])
	# every triangle to its nearest centre over the land
	while heap.size():
		var x: Array = _pop(heap)
		var t: int = x[1]
		if float(x[0]) > dist[t]:
			continue
		for u in nb.get(t, []):
			var d: float = dist[t] + cen[t].distance_to(cen[u])
			if d < dist[u]:
				dist[u] = d
				reg[u] = reg[t]
				_push(heap, [d, u])
	# land cut off from its state's centres (an island): the region nearest it in a straight line
	for c in tb:
		var mine: Array = regs.filter(func(r): return int(r.c) == int(c))
		for t in tb[c]:
			if reg[t] >= 0 or mine.is_empty():
				continue
			var best := -1
			var bd := 1e18
			for r in mine:
				if int(r.city) < 0:
					continue
				var ct: Dictionary = I.cities[int(r.city)]
				var d := cen[t].distance_to(Vector2(float(ct.x), float(ct.z)))
				if d < bd:
					bd = d
					best = int(r.id)
			reg[t] = best if best >= 0 else int(mine[0].id)
	# their middles and sizes
	for t in nt:
		if reg[t] >= 0:
			var r: Dictionary = regs[reg[t]]
			r.x = float(r.x) + cen[t].x
			r.z = float(r.z) + cen[t].y
			r.n = int(r.n) + 1
	for r in regs:
		if int(r.n) > 0:
			r.x = float(r.x) / int(r.n)
			r.z = float(r.z) / int(r.n)
	# the borders: a side between two regions of one state
	var segs := []
	for key in side:
		var ts: Array = side[key]
		if ts.size() == 2 and sql[ts[0]] == sql[ts[1]] and reg[ts[0]] != reg[ts[1]]:
			var a := _vxz(w, Vector2i(key.x, key.y))
			var b := _vxz(w, Vector2i(key.z, key.w))
			segs.append([a.x, a.y, b.x, b.y])
	return {"t": reg, "r": regs, "segs": segs}


static func _push(h: Array, x: Array) -> void:
	h.append(x)
	var i := h.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if float(h[p][0]) <= float(h[i][0]):
			break
		var s: Array = h[p]
		h[p] = h[i]
		h[i] = s
		i = p


static func _pop(h: Array) -> Array:
	var top: Array = h[0]
	var last: Array = h.pop_back()
	if h.size():
		h[0] = last
		var i := 0
		while true:
			var l := i * 2 + 1
			var r := l + 1
			var m := i
			if l < h.size() and float(h[l][0]) < float(h[m][0]):
				m = l
			if r < h.size() and float(h[r][0]) < float(h[m][0]):
				m = r
			if m == i:
				break
			var s: Array = h[m]
			h[m] = h[i]
			h[i] = s
			i = m
	return top


## a region's name from its centre's: «Веренбург» → «Веренбурзька область»; a name of a few words —
## «область Красний Кут»
static func adj(city: String) -> String:
	var n := city.strip_edges()
	if n == "" or n.contains(" ") or n.contains("-") or n.contains("'") or n.contains("’"):
		return "область %s" % n
	var a := n
	if n.ends_with("бург"):
		a = n.left(-1) + "зька"
	elif n.ends_with("ськ") or n.ends_with("цьк"):
		a = n + "а"
	elif n.ends_with("ія") or n.ends_with("ея") or n.ends_with("ая"):
		a = n.left(-1) + "йська"
	elif n.ends_with("ль"):
		a = n + "ська"
	elif n.ends_with("ць"):
		a = n.left(-1) + "ька"
	elif n.ends_with("ь"):
		a = n.left(-1) + "ська"
	elif n.ends_with("к") or n.ends_with("ц") or n.ends_with("ч"):
		a = n.left(-1) + "цька"
	elif n.ends_with("г") or n.ends_with("ж") or n.ends_with("з"):
		a = n.left(-1) + "зька"
	elif n.right(1) in ["а", "я", "о", "е", "и", "і", "у", "ю"]:
		a = n.left(-1) + "ська"
	elif n.ends_with("с"):
		a = n + "ька"
	else:
		a = n + "ська"
	return "%s область" % a
