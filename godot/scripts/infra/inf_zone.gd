class_name InfZone
extends RefCounted
## «Країна»: the natural resources of the land — zones of forest, fertile soil, coal, ore, oil, gas, stone…
## grown over the whole map by noise, whatever the borders: a state has what its land happens to hold. An
## extraction plant (a mine, a quarry, a well, a farm, a forestry) stands only on a deposit, and the deposits lie
## only in their zones (InfWorld._zone_deps). Worked out from the world and its seed, the same every time
## (cached on the sim, not saved).

## the zones: [deposit id (InfData.DEP), the colour, the share of the land, the noise's scale in squares, the
## ground it prefers: "mnt" the mountains and hills, "low" the plains, "coast" the shores, "" anywhere]
## (the rare first: they take their land before the wide ones)
const Z := [
	["uranium", "#a6d63c", .006, 3.0, "mnt"],
	["quartz", "#bcd4ee", .01, 3.5, "mnt"],
	["phosphate", "#7fae6a", .012, 4.0, "low"],
	["potash", "#d483a0", .012, 4.0, "low"],
	["salt", "#ecebe4", .014, 4.0, "coast"],
	["copper", "#d0873f", .016, 4.0, "mnt"],
	["coal_k", "#6b625a", .016, 4.0, "mnt"],
	["clay", "#b0805a", .02, 4.5, "low"],
	["limestone", "#d9d2b6", .024, 5.0, ""],
	["sand", "#e6cf86", .026, 5.0, "coast"],
	["iron", "#b3523a", .03, 5.0, "mnt"],
	["gas", "#4fb0d8", .03, 6.0, "low"],
	["oil", "#8a5cc8", .034, 6.0, "low"],
	["coal", "#3e434b", .036, 5.5, "mnt"],
	["stone", "#9aa2ab", .036, 5.0, "mnt"],
	["fertile", "#c9a43c", .15, 9.0, "low"],
	["forest", "#2f8048", .16, 9.0, ""]]


## {"z": PackedByteArray (a byte a triangle: the zone's index in Z + 1, 0 none), "rich": PackedFloat32Array (0.3…2)}
static func of(sim: Variant) -> Dictionary:
	if sim.has_meta("inf_zone"):
		return sim.get_meta("inf_zone")
	var o := _build(sim)
	sim.set_meta("inf_zone", o)
	return o


## the zone's index in Z of a deposit id (-1: none)
static func idx(dep: String) -> int:
	for i in Z.size():
		if Z[i][0] == dep:
			return i
	return -1


## the zone a triangle lies in ("" none)
static func at(sim: Variant, t: int) -> String:
	var z: PackedByteArray = of(sim).z
	if t < 0 or t >= z.size() or z[t] == 0:
		return ""
	return String(Z[z[t] - 1][0])


static func name_of(dep: String) -> String:
	return String(InfData.DEP[dep][0]) if InfData.DEP.has(dep) else dep


## the colours for the map's shader: index 0 unused, then Z's
static func colors() -> PackedVector3Array:
	var out := PackedVector3Array([Vector3.ZERO])
	for q in Z:
		var c := Color(String(q[1]))
		out.append(Vector3(c.r, c.g, c.b))
	return out


static func _build(sim: Variant) -> Dictionary:
	var w: Dictionary = sim.world_d
	var sql: PackedInt32Array = w.sql
	var hgt: PackedFloat32Array = w.height
	var mnt: PackedFloat32Array = w.mountains
	var mw: int = int(w.mw)
	var mh: int = int(w.mh)
	var sqw: int = int(w.sqw)
	var sqh: int = int(w.sqh)
	var sd: int = int(sim.seed_value)
	var n := sql.size()
	var z := PackedByteArray()
	z.resize(n)
	var rich := PackedFloat32Array()
	rich.resize(n)
	# the ground of each land triangle: mountains, plains, shore, the latitude
	var land := PackedInt32Array()
	var gm := PackedFloat32Array()   # +1 mountains/hills … -1 low plains
	var gc := PackedByteArray()      # a shore
	var gl := PackedFloat32Array()   # 0 north … 1 south
	var gi := PackedInt32Array()
	var gj := PackedInt32Array()
	var gx := PackedFloat32Array()   # the triangle's centre in squares (the noise's point)
	var gy := PackedFloat32Array()
	for t in n:
		if sql[t] < 0:
			continue
		var p := PolProd.tri_pos(sim, t)
		var pi_: int = clampi(p.py, 0, mh - 1) * mw + clampi(p.px, 0, mw - 1)
		var hv: float = hgt[pi_]
		var mv: float = mnt[pi_]
		var i: int = p.i
		var j: int = p.j
		var coast := false
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var ii: int = i + o.x
			var jj: int = j + o.y
			if ii < 0 or jj < 0 or ii >= sqw or jj >= sqh or sql[(jj * sqw + ii) * 2] < 0 or sql[(jj * sqw + ii) * 2 + 1] < 0:
				coast = true
				break
		land.append(t)
		gm.append(1.0 if mv > 0.0 or hv > .86 else (-1.0 if hv < .74 else 0.0))
		gc.append(1 if coast else 0)
		gl.append(InfWorld.lat(sim, p.z))
		gi.append(i)
		gj.append(j)
		var ts: float = float(w.tri_s)
		gx.append(float(p.px) / ts)
		gy.append(float(p.py) / ts)
	var free := PackedByteArray()
	free.resize(land.size())
	free.fill(1)
	for zi in Z.size():
		var q: Array = Z[zi]
		var g: float = q[3]
		var pref: String = q[4]
		var s: int = sd * 31 + zi * 977 + 7
		var sc := PackedFloat32Array()
		sc.resize(land.size())
		var cand: Array = []
		for a in land.size():
			if not free[a]:
				continue
			var v := _noise(gx[a], gy[a], g, s) * .75 + _noise(gx[a], gy[a], g * .45, s + 5) * .25
			match pref:
				"mnt":
					v += .22 * gm[a]
				"low":
					v -= .3 if gm[a] > .5 else 0.0
					v += .06 if gm[a] < -.5 else 0.0
				"coast":
					v += .16 if gc[a] else 0.0
					v -= .2 if gm[a] > .5 else 0.0
			if q[0] == "fertile":
				v += .18 * gl[a] - .1 * gm[a]
			elif q[0] == "forest":
				v += .1 * (1.0 - absf(gl[a] - .35) * 2.0)
			sc[a] = v
			cand.append(a)
		cand.sort_custom(func(x, y): return sc[x] > sc[y])
		var want: int = mini(cand.size(), int(round(float(q[2]) * land.size())))
		if want <= 0:
			continue
		var top: float = sc[cand[0]]
		var thr: float = sc[cand[want - 1]]
		for m in want:
			var a: int = cand[m]
			free[a] = 0
			z[land[a]] = zi + 1
			rich[land[a]] = clampf(.45 + 1.4 * (sc[a] - thr) / maxf(.001, top - thr), .3, 2.0)
	# lone triangles: no zone (a speck is no deposit)
	for a in land.size():
		var t: int = land[a]
		if z[t] == 0:
			continue
		var k := t >> 1
		var same := z[t ^ 1] == z[t]
		var i: int = gi[a]
		var j: int = gj[a]
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if same:
				break
			var ii: int = i + o.x
			var jj: int = j + o.y
			if ii < 0 or jj < 0 or ii >= sqw or jj >= sqh:
				continue
			var kk: int = jj * sqw + ii
			same = z[kk * 2] == z[t] or z[kk * 2 + 1] == z[t]
		if not same and k >= 0:
			z[t] = 0
	return {"z": z, "rich": rich}


## smooth value noise at a point given in squares (PolProd's lattice of hashes, g squares a cell)
static func _noise(x0: float, y0: float, g: float, s: int) -> float:
	var x := x0 / g
	var y := y0 / g
	var xi := int(floor(x))
	var yi := int(floor(y))
	var fx := x - xi
	var fy := y - yi
	fx = fx * fx * (3 - 2 * fx)
	fy = fy * fy * (3 - 2 * fy)
	var a := lerpf(PolProd._hash(xi, yi, s), PolProd._hash(xi + 1, yi, s), fx)
	var b := lerpf(PolProd._hash(xi, yi + 1, s), PolProd._hash(xi + 1, yi + 1, s), fx)
	return lerpf(a, b, fy)


## the zones' patches: [{"k": deposit id, "c": state, "t": [triangles], "rich": mean richness}] — a zone's
## connected land within one state
static func patches(sim: Variant) -> Array:
	var o := of(sim)
	var z: PackedByteArray = o.z
	var rich: PackedFloat32Array = o.rich
	var sql: PackedInt32Array = sim.world_d.sql
	var sqw: int = int(sim.world_d.sqw)
	var sqh: int = int(sim.world_d.sqh)
	var seen := PackedByteArray()
	seen.resize(z.size())
	var out := []
	for t0 in z.size():
		if z[t0] == 0 or seen[t0]:
			continue
		var c: int = sql[t0]
		var st := [t0]
		seen[t0] = 1
		var ts := []
		var rs := 0.0
		while st.size():
			var t: int = st.pop_back()
			ts.append(t)
			rs += rich[t]
			var k := t >> 1
			var i := k % sqw
			var j := k / sqw
			var nb := [t ^ 1]
			for o2 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var ii: int = i + o2.x
				var jj: int = j + o2.y
				if ii >= 0 and jj >= 0 and ii < sqw and jj < sqh:
					nb.append((jj * sqw + ii) * 2)
					nb.append((jj * sqw + ii) * 2 + 1)
			for u in nb:
				if not seen[u] and z[u] == z[t0] and sql[u] == c:
					seen[u] = 1
					st.append(u)
		out.append({"k": String(Z[z[t0] - 1][0]), "c": c, "t": ts, "rich": rs / ts.size()})
	return out
