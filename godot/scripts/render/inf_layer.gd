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


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _on() -> bool:
	return session != null and session.sim != null and camera != null and InfWorld.on(session.sim)


func _process(_d: float) -> void:
	if not _on():
		if not hits.is_empty():
			hits = []
			queue_redraw()
		return
	var I := InfWorld.of(session.sim)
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
	hits = []
	if not _on() or camera.dist > 60:
		return
	var I := InfWorld.of(session.sim)
	var vw := size
	var far: bool = camera.dist > 16.0
	var h := clampf(80.0 / camera.dist, 9.5, 13.0)   # an enterprise's half-diagonal
	_roads(I)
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
		var ic := sq * 1.45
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
		if not MapVis.vis("own_" + kind):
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


## the networks: each a dashed line in its own colour, side by side where they share a side of the lattice (the
## bundle centred on it); the states' old lines thin and dim, the player's bright. Only what is on the screen,
## cut at its edges, and all the dashes of a colour in one draw
func _roads(I: Dictionary) -> void:
	var rw := clampf(22.0 / camera.dist, 1.8, 3.0)
	var gap := rw + 1.5
	var R := Rect2(Vector2(-20, -20), size + Vector2(40, 40))
	var P := {}   # a node → its point on the screen (null: behind the camera)
	var B := {}   # [colour, width] → the dashes' ends
	for sd in _sides(I):
		var qa: Variant = P.get(sd[0], 0)
		if typeof(qa) == TYPE_INT:
			qa = _proj_n(sd[0])
			P[sd[0]] = qa
		var qb: Variant = P.get(sd[1], 0)
		if typeof(qb) == TYPE_INT:
			qb = _proj_n(sd[1])
			P[sd[1]] = qb
		if qa == null or qb == null:
			continue
		if not R.intersects(Rect2(qa, Vector2.ZERO).expand(qb).grow(gap * 3.0)):
			continue
		var ks: Array = sd[2]   # several networks on a side (by a town or an enterprise): one line, the dashes in their colours by turns
		var own: bool = ks.any(func(x): return x[1])
		var arrs := []
		for x in ks:
			var bk := [x[0], own]
			if not B.has(bk):
				B[bk] = PackedVector2Array()
			arrs.append(B[bk])
		_dashes(arrs, qa, qb, 9.0 if own else 5.0, R)
	for bk in B:
		var own: bool = bk[1]
		draw_multiline(B[bk], Color(InfRoads.KINDS[bk[0]][3], 1.0 if own else .38), rw if own else rw * .6, true)
	if draft_hover.size() > 1:
		var pts := PackedVector2Array()
		for n in draft_hover:
			var q: Variant = _proj_n(n)
			if q != null:
				pts.append(q)
		if pts.size() > 1:
			draw_polyline(pts, Color(Ui.GOOD if draft_ok else Ui.BAD, .85), rw + 1.0, true)
			draw_circle(pts[pts.size() - 1], 4.0, Color(Ui.GOOD if draft_ok else Ui.BAD), true, -1.0, true)
	if draft.size() > 0:
		var q0: Variant = _proj_n(draft[draft.size() - 1])
		if q0 != null:
			draw_arc(q0, 8.0, 0, TAU, 24, Ui.ACCENT, 2.0, true)



## the dashes of a line (dash and gap of d px, counted from its start so they stay put as it is cut) inside R;
## the n-th dash to the n-th of the arrays by turns (the colours of the networks on the side)
static func _dashes(outs: Array, a: Vector2, b: Vector2, d: float, R: Rect2) -> void:
	var L := a.distance_to(b)
	if L < .5:
		return
	# the part of the line inside R (Liang–Barsky)
	var t0 := 0.0
	var t1 := 1.0
	var dv := b - a
	for e in [[-dv.x, a.x - R.position.x], [dv.x, R.end.x - a.x], [-dv.y, a.y - R.position.y], [dv.y, R.end.y - a.y]]:
		var p: float = e[0]
		var q: float = e[1]
		if absf(p) < 1e-6:
			if q < 0:
				return
			continue
		var r := q / p
		if p < 0:
			t0 = maxf(t0, r)
		else:
			t1 = minf(t1, r)
		if t0 > t1:
			return
	var per := d * 2.0
	var j := int(floorf(t0 * L / per))
	var s := float(j) * per
	var u := dv / L
	var n := outs.size()
	while s < t1 * L:
		var e0 := maxf(s, t0 * L)
		var e1 := minf(s + d, t1 * L)
		if e1 > e0:
			var out: PackedVector2Array = outs[j % n]
			out.append(a + u * e0)
			out.append(a + u * e1)
		s += per
		j += 1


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
