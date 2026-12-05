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
	var k := "%s|%s|%d|%s|%s|%d|%d|%d|%s|%s" % [camera.global_transform, size, int(I.get("ver", 0)) / 3, hover, sel, MapVis.ver, int(I.get("rver", 0)), draft.size(), draft_hover, draft_ok]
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
	# the hovered enterprise's name and state: the map's label plate
	if hover != null and hover.kind == "ent":
		var e: Dictionary = ent(I, int(hover.id))
		var q: Variant = _proj(e.x, e.z) if not e.is_empty() else null
		if q != null:
			_label(q + Vector2(h * .9 + 6.0, 0), "%s · %s" % [InfData.FAC[e.k].n, InfData.STATE[e.st][0]], 11, TownLayer.F_INTER_SB)


func _proj_n(n: Vector2i) -> Variant:
	var c := PolProd.rnode_xz(session.sim, n)   # the roads' lattice
	return _proj(c.x, c.y)


## the player's networks: the roads as the game's own (an amber line on a dark casing), the power lines thin and
## light, the pipes and the fibre in their colours — side by side where they share a side of the lattice; the line
## being laid — the way along the triangles' sides to where the pointer is (green: it can be laid), a ring at its end
const OFF := {"road": 0, "power": 1, "water": -1, "gas": 2, "oil": -2, "net": 3}


func _roads(I: Dictionary) -> void:
	var rw := clampf(30.0 / camera.dist, 2.0, 4.0)
	var dark := Color(6 / 255.0, 12 / 255.0, 18 / 255.0, .7)
	var gap := clampf(24.0 / camera.dist, 2.0, 4.5)
	for kind in InfRoads.ORDER:
		if not MapVis.vis("own_" + kind):
			continue
		var col := Color(InfRoads.KINDS[kind][3])
		var w: float = rw if kind == "road" else maxf(1.4, rw * (.45 if kind == "power" or kind == "net" else .7))
		var segs := []
		for k in InfRoads.edges(I, kind):
			var v: PackedStringArray = String(k).split(",")
			var qa: Variant = _proj_n(Vector2i(int(v[0]), int(v[1])))
			var qb: Variant = _proj_n(Vector2i(int(v[2]), int(v[3])))
			if qa == null or qb == null:
				continue
			var o: Vector2 = (qb - qa).orthogonal().normalized() * gap * float(OFF[kind])
			segs.append([qa + o, qb + o])
		var cas: Color = Color(.86, .88, .9, .75) if kind == "oil" else dark   # the black oil pipe on a light casing
		for sg in segs:
			draw_line(sg[0], sg[1], cas, w + 2.5, true)
		for sg in segs:
			if kind == "power" or kind == "net":   # a line on poles: dashes
				draw_dashed_line(sg[0], sg[1], col, w, 6.0 if kind == "power" else 3.0, true, true)
			else:
				draw_line(sg[0], sg[1], col, w, true)
		if kind != "power" and kind != "net":
			for sg in segs:   # round joints
				draw_circle(sg[0], w / 2.0, col, true, -1.0, true)
				draw_circle(sg[1], w / 2.0, col, true, -1.0, true)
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
