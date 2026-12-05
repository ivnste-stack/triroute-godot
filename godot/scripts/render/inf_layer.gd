class_name InfLayer
extends Control
## «Інфраструктура»: the world on the map. Every settlement is the same diamond in the colour of its state
## (green — its economy works, yellow — short of something, red — stopped, grey — cut off), its name on the map's
## label plate. The enterprises that stand out of town (mines, farms, power stations, the plants that process
## raw materials and waste) are squares on that plate: the icon of their class in the colour of their state; far
## away only small squares of their state. The factories inside the towns are not on the map: they are in the
## town's card. Clicks find both by `hits`; the legend hides a class (MapVis "ic:N").

var camera: MapCamera
var session: GameSession
var hits: Array = []       # {kind: "ent" | "city", id, p: Vector2, r}
var hover: Variant = null  # {kind, id}
var sel: Variant = null    # {kind, id}: ringed
var _key := ""
var draft: Array = []         # the road being laid: its nodes so far
var draft_hover: Array = []   # the run the pointer points at
var draft_ok := true


var _lines: InfLines         # the networks' lines under the marks (on the GPU: shaders/inf_flow.gdshader)
var _lk := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_lines = InfLines.new()
	_lines.show_behind_parent = true
	_lines.visible = false
	add_child(_lines)


func _on() -> bool:
	return session != null and session.sim != null and camera != null and InfWorld.on(session.sim)


func _process(_d: float) -> void:
	if not _on():
		_lines.visible = false
		if not hits.is_empty():
			hits = []
			queue_redraw()
		return
	var I := InfWorld.of(session.sim)
	_net_lines(I)
	var k := "%s|%s|%d|%s|%s|%d|%d|%d|%s|%s|%s" % [camera.global_transform, size, int(I.get("ver", 0)) / 3, hover, sel, MapVis.ver, int(I.get("rver", 0)), draft.size(), draft_hover, draft_ok, InfCtr.taken(I).map(func(x): return x.id)]
	if k != _key:
		_key = k
		queue_redraw()


func _proj(x: float, z: float) -> Variant:
	var w := Vector3(x, 0, z)
	if camera.behind(w):
		return null
	return camera.proj(w)


## what is under the pointer: the nearest badge within its radius
func hit(mp: Vector2) -> Variant:
	var best: Variant = null
	var bd := INF
	for h in hits:
		var d: float = (h.p as Vector2).distance_to(mp)
		if d <= float(h.r) + 3.0 and d < bd:
			bd = d
			best = h
	return best


const INK := Color(.03, .06, .09, .94)
const ICON := Color("#aab4be")   # the classes' icons in the cards
const PLATE := Color(8 / 255.0, 18 / 255.0, 28 / 255.0, .86)              # the map's own label plate (TownLayer)
const SIZE := [3.5, 4.5, 5.5, 7.0, 8.5]       # a settlement's half-diagonal by its level: village … megapolis
const SHOW := [7.0, 11.0, 20.0, 34.0, 1e9]     # the camera's distance it is seen to, by its level
const EDGE := Color(160 / 255.0, 180 / 255.0, 198 / 255.0, .28)          # and its faint border


## an enterprise's square: the plate of the map's labels
func _sq(q: Vector2, s: float) -> void:
	var r := Rect2(q - Vector2(s, s), Vector2(s, s) * 2.0)
	draw_rect(r, PLATE)
	draw_rect(r.grow(-.5), EDGE, false, 1.0)


static func _dia(c: Vector2, h: float) -> PackedVector2Array:
	return PackedVector2Array([c + Vector2(0, -h), c + Vector2(h, 0), c + Vector2(0, h), c + Vector2(-h, 0)])


## a settlement: the map's own town diamond, filled with the colour of its state, a dark edge
func _town(q: Vector2, h: float, col: Color) -> void:
	var pts := _dia(q, h)
	draw_colored_polygon(pts, col)
	pts.append(pts[0])
	draw_polyline(pts, Color("#071420"), 1.3, true)


func _draw() -> void:
	Perf.begin("inf_layer._draw")
	_draw_t()
	Perf.end("inf_layer._draw")


func _draw_t() -> void:
	hits = []
	if not _on() or camera.dist > 60:
		return
	var I := InfWorld.of(session.sim)
	var vw := size
	var far: bool = camera.dist > 16.0
	var h := clampf(80.0 / camera.dist, 9.5, 13.0)   # an enterprise's half-diagonal
	_draft()
	# the enterprises out of town
	var hid := {}
	for i in InfData.CLS.size():
		if not MapVis.vis("ic:%d" % i):
			hid[i] = true
	for e in I.ents:
		if e.get("in", false) or hid.has(int(e.c)):
			continue
		var q: Variant = _proj(e.x, e.z)
		if q == null or q.x < -30 or q.y < -30 or q.x > vw.x + 30 or q.y > vw.y + 30:
			continue
		var col := Color(InfData.STATE[e.st][1])
		var hv: bool = hover != null and hover.kind == "ent" and int(hover.id) == int(e.id)
		var sl: bool = sel != null and sel.kind == "ent" and int(sel.id) == int(e.id)
		if far:
			draw_rect(Rect2(q - Vector2(3.6, 3.6), Vector2(7.2, 7.2)), PLATE)
			draw_rect(Rect2(q - Vector2(2.2, 2.2), Vector2(4.4, 4.4)), col)
			hits.append({"kind": "ent", "id": int(e.id), "p": q, "r": 5.0})
			continue
		var hh := h
		var sq := hh * .9
		_sq(q, sq)
		var ic := snappedf(sq * 1.45, 2.0)   # a few sizes only: each is an icon rasterized once
		draw_texture_rect(Icons.tex(InfData.CLS[int(e.c)][2], col, ic, 1.8), Rect2(q - Vector2(ic, ic) / 2.0, Vector2(ic, ic)), false)
		if sl:
			draw_rect(Rect2(q - Vector2(sq, sq), Vector2(sq, sq) * 2.0).grow(4.0), Ui.ACCENT, false, 2.0)
		hits.append({"kind": "ent", "id": int(e.id), "p": q, "r": hh + 4.0})
	# the settlements over the enterprises: the bigger the settlement, the bigger its diamond; the big towns are
	# seen from afar, the small ones closer, the villages close up (the diamond goes with its name)
	for ct in I.cities:
		var lv: int = int(ct.lvl)
		var sl: bool = sel != null and sel.kind == "city" and int(sel.id) == int(ct.id)
		if camera.dist >= SHOW[lv] and not sl:
			continue
		var q: Variant = _proj(ct.x, ct.z)
		if q == null or q.x < -80 or q.y < -30 or q.x > vw.x + 80 or q.y > vw.y + 30:
			continue
		var ch: float = SIZE[lv]
		_town(q, ch, Color(InfData.STATE[ct.get("st", "ok")][1]))
		if sl:
			var pts := _dia(q, ch + 9.0)
			pts.append(pts[0])
			draw_polyline(pts, Ui.ACCENT, 2.0, true)
		hits.append({"kind": "city", "id": int(ct.id), "p": q, "r": ch + 4.0})
		_label(q + Vector2(ch + 6.0, 0), I18n.t(String(ct.name)), 12 if lv >= 2 else (11 if lv >= 1 else 10), TownLayer.F_INTER_B if lv >= 2 else TownLayer.F_INTER_SB)
	# the targets of the contracts in work: a gold ring
	for x in InfCtr.taken(I):
		var pts := []
		if x.has("ent"):
			var e: Dictionary = ent(I, int(x.ent))
			if not e.is_empty() and not e.get("in", false):
				pts.append(Vector2(e.x, e.z))
			elif not e.is_empty():
				pts.append(Vector2(I.cities[int(e.city)].x, I.cities[int(e.city)].z))
		for c in ["city", "city2"]:
			if x.has(c):
				pts.append(Vector2(I.cities[int(x[c])].x, I.cities[int(x[c])].z))
		for p in pts:
			var q: Variant = _proj(p.x, p.y)
			if q == null:
				continue
			draw_arc(q, h * 1.6 + 6.0, 0.0, TAU, 32, Color(GOLD, .9), 2.0, true)
			draw_texture_rect(Icons.tex("briefcase", GOLD, 13), Rect2(q + Vector2(h * 1.1 + 2.0, -h * 1.6 - 12.0), Vector2(13, 13)), false)
	# the hovered enterprise's name and state: the map's label plate
	if hover != null and hover.kind == "ent":
		var e: Dictionary = ent(I, int(hover.id))
		var q: Variant = _proj(e.x, e.z) if not e.is_empty() else null
		if q != null:
			_label(q + Vector2(h * .9 + 6.0, 0), "%s · %s" % [InfData.FAC[e.k].n, InfData.STATE[e.st][0]], 11, TownLayer.F_INTER_SB)


const GOLD := Color("#f5c84b")


func _proj_n(n: Vector2i) -> Variant:
	var c := PolProd.rnode_xz(session.sim, n)   # the roads' lattice
	return _proj(c.x, c.y)


var _by_key := ""
var _by: Array = []   # [node a, node b, [[kind, the player's], …]] of every side with a line on it


## the sides with lines, by the kinds on each (rebuilt when the networks or the legend's toggles change)
func _sides(I: Dictionary) -> Array:
	var key := "%d|%d" % [int(I.get("rver", 0)), MapVis.ver]
	if key == _by_key:
		return _by
	_by_key = key
	var by := {}
	for kind in InfRoads.ORDER:
		if kind != MapVis.inf_net:   # one network at a time: the map's layer (MapVis.inf_net)
			continue
		for own in [false, true]:
			for k in (InfRoads.edges(I, kind) if own else InfRoads.sedges(I, kind)):
				if not by.has(k):
					by[k] = []
				by[k].append([kind, own])
	_by = []
	for k in by:
		var v: PackedStringArray = String(k).split(",")
		_by.append([Vector2i(int(v[0]), int(v[1])), Vector2i(int(v[2]), int(v[3])), by[k]])
	return _by


## the line's width (px) at the camera's distance; a state's is thinner
func _lw() -> float:
	return clampf(44.0 / camera.dist, 3.2, 6.5)


## the networks: built again when they, the legend's toggles or the flows change; the camera only moves them
## (the GPU). Far off (where the marks are not drawn either) none
func _net_lines(I: Dictionary) -> void:
	if camera.dist > 60:
		_lines.visible = false
		return
	var FD := _flow(I)
	_sides(I)
	var key := "%s|%s" % [_by_key, _fd_key]
	if key != _lk:
		_lk = key
		var sim: Variant = session.sim
		_lines.build(_sides(I), FD, func(n): return PolProd.rnode_xz(sim, n), InfRoads.hubs(sim, I))
	_lines.visible = _lines._mm.instance_count > 0
	_lines.set_camera(camera, size, _lw())


## the road being laid
func _draft() -> void:
	var rw := _lw()
	if draft_hover.size() > 1:
		var dp := PackedVector2Array()
		for n in draft_hover:
			var q: Variant = _proj_n(n)
			if q != null:
				dp.append(q)
		if dp.size() > 1:
			draw_polyline(dp, Color(Ui.GOOD if draft_ok else Ui.BAD, .85), rw + 1.0, true)
			draw_circle(dp[dp.size() - 1], 4.0, Color(Ui.GOOD if draft_ok else Ui.BAD), true, -1.0, true)
	if draft.size() > 0:
		var q0: Variant = _proj_n(draft[draft.size() - 1])
		if q0 != null:
			draw_arc(q0, 8.0, 0, TAU, 24, Ui.ACCENT, 2.0, true)


var _fd_key := ""
var _fd := {}   # kind → {"d": node → km from its maker, "par": node → the node it is fed from, "use": the fed nodes}


## where the light runs on the network of the layer: from those who make what it carries (the working
## enterprises; the towns for the passenger routes, whose people go to work) along the shortest way to each
## that uses it (the enterprises that take it in, the towns that need it; the jobs for the passengers), and
## no further: it ends at whom it is for. The sides on no such way stay dark. Again when the networks change
## and every few days (the makers start and stop)
func _flow(I: Dictionary) -> Dictionary:
	var K := MapVis.inf_net
	var key := "%d|%d|%s" % [int(I.get("rver", 0)), int(I.get("day", 0)) / 3, K]
	if key == _fd_key:
		return _fd
	_fd_key = key
	_fd = {}
	if K == "":
		return _fd
	var sim: Variant = session.sim
	var src := {}
	var dst := {}
	if K == "pass":
		for ct in I.cities:
			src[InfRoads.city_node(sim, ct)] = true
	else:
		for ct in I.cities:
			for r in InfData.NEED:
				if InfSim.net_of(r) == K:
					dst[InfRoads.city_node(sim, ct)] = true
					break
	for e in I.ents:
		var nd: Vector2i = InfRoads.city_node(sim, I.cities[int(e.city)]) if e.get("in", false) else InfRoads.ent_node(sim, e)
		if K == "pass":
			if not e.get("in", false):
				dst[nd] = true
			continue
		if e.st != "off" and float(e.get("f", 0.0)) >= .02:
			for r in InfData.FAC[e.k].out:
				if InfSim.net_of(r) == K:
					src[nd] = true
		for r in InfData.ins(e.k, int(e.get("v", 0))):
			if InfSim.net_of(r) == K:
				dst[nd] = true
	if src.is_empty():
		return _fd
	var unit: float = PolProd.SQ / PolProd.RF * InfWorld.KM_U
	var adj := {}
	for own in [true, false]:
		for k in (InfRoads.edges(I, K) if own else InfRoads.sedges(I, K)):
			var v: PackedStringArray = String(k).split(",")
			var a := Vector2i(int(v[0]), int(v[1]))
			var b := Vector2i(int(v[2]), int(v[3]))
			if not adj.has(a):
				adj[a] = []
			if not adj.has(b):
				adj[b] = []
			adj[a].append(b)
			adj[b].append(a)
	var d := {}
	var par := {}
	var hp := []
	for s in src:
		if adj.has(s):
			d[s] = 0.0
			InfRoads._push(hp, [0.0, s])
	while hp.size():
		var top: Array = InfRoads._pop(hp)
		var u: Vector2i = top[1]
		if float(top[0]) > float(d[u]):
			continue
		for w in adj[u]:
			var nd: float = float(d[u]) + Vector2(w - u).length() * unit
			if nd < float(d.get(w, INF)):
				d[w] = nd
				par[w] = u
				InfRoads._push(hp, [nd, w])
	# the ways to the users, back along the tree to their makers
	var use := {}
	for c in dst:
		var n: Variant = c
		while par.has(n) and not use.has(n):
			use[n] = true
			n = par[n]
	_fd[K] = {"d": d, "par": par, "use": use}
	return _fd


## km of the light at the two ends of a side, from the maker's end; (-1, -1): no light runs there
static func flow_km(F: Dictionary, a: Vector2i, b: Vector2i) -> Vector2:
	if F.is_empty():
		return Vector2(-1, -1)
	if F.use.has(b) and F.par[b] == a:
		return Vector2(F.d[a], F.d[b])
	if F.use.has(a) and F.par[a] == b:
		return Vector2(F.d[a], F.d[b])
	return Vector2(-1, -1)




## a name on the map's own label plate (TownLayer): dark, a faint border, Inter; at its left middle
func _label(at: Vector2, t: String, fs: int, fnt: Font) -> void:
	var tw := fnt.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 12.0
	var th := float(fs) + 8.0
	var r := Rect2(at - Vector2(0, th / 2.0), Vector2(tw, th))
	draw_rect(r, PLATE)
	draw_rect(r.grow(-.5), EDGE, false, 1.0)
	var asc := fnt.get_ascent(fs)
	var desc := fnt.get_descent(fs)
	draw_string(fnt, Vector2(r.position.x + 6.0, at.y + (asc - desc) / 2.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#c9d4de"))


static func ent(I: Dictionary, id: int) -> Dictionary:
	# ids grow with the list: a guess first, a search when it misses
	var i := id - 1
	if i >= 0 and i < I.ents.size() and int(I.ents[i].id) == id:
		return I.ents[i]
	for e in I.ents:
		if int(e.id) == id:
			return e
	return {}
