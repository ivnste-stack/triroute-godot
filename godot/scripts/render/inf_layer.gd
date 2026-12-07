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


static var mark: Array = []   # «Ресурси країни»: the enterprises marked on the map (their ids)
var _lines: InfLines         # the networks' lines under the marks (on the GPU: shaders/inf_flow.gdshader)
var _lk := ""
var _mk: InfMarks            # the enterprises and the settlements (on the GPU, an atlas)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_lines = InfLines.new()
	_lines.show_behind_parent = true
	_lines.visible = false
	add_child(_lines)
	_mk = InfMarks.new()
	_mk.show_behind_parent = true
	add_child(_mk)


func _on() -> bool:
	return session != null and session.sim != null and camera != null and InfWorld.on(session.sim)


func _process(_d: float) -> void:
	if not _on():
		_lines.visible = false
		_mk.visible = false
		if not hits.is_empty():
			hits = []
			queue_redraw()
		return
	var I := InfWorld.of(session.sim)
	_net_lines(I)
	_lines.tick(_d, session.speed > 0)
	_marks(I)
	_mk.visible = true
	_mk.set_camera(camera, size)
	# the few drawn here (the road being laid, the rings of the selection and the contracts, the hovered name):
	# again with the camera only while there are any
	var few: bool = draft.size() > 0 or draft_hover.size() > 0 or sel != null or (hover != null and hover.kind in ["ent", "dep"]) or InfCtr.taken(I).size() > 0 \
		or I.has("gov")   # «Країна»: the regions' names and the sites being built
	var gk: String = "%d|%d" % [int(I.gov.get("bver", 0)), int(I.day)] if I.has("gov") else ""
	var k := "%s|%s|%d|%s|%s|%d|%d|%d|%s|%s|%s" % [camera.global_transform if few else "", size, int(I.get("ver", 0)) / 3, hover, sel, MapVis.ver, int(I.get("rver", 0)), draft.size(), draft_hover, draft_ok, InfCtr.taken(I).map(func(x): return x.id)] + gk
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
	var nr: Variant = _near(mp)
	if nr != null:
		hits = nr
	else:
		_hits()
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
static func _sq(ci: CanvasItem, q: Vector2, s: float) -> void:
	var r := Rect2(q - Vector2(s, s), Vector2(s, s) * 2.0)
	ci.draw_rect(r, PLATE)
	ci.draw_rect(r.grow(-.5), EDGE, false, 1.0)


static func _dia(c: Vector2, h: float) -> PackedVector2Array:
	return PackedVector2Array([c + Vector2(0, -h), c + Vector2(h, 0), c + Vector2(0, h), c + Vector2(-h, 0)])


## a settlement: the map's own town diamond, filled with the colour of its state, a dark edge
static func _town(ci: CanvasItem, q: Vector2, h: float, col: Color) -> void:
	var pts := _dia(q, h)
	ci.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	ci.draw_polyline(pts, Color("#071420"), 1.3, true)


func _draw() -> void:
	Perf.begin("inf_layer._draw")
	_draw_t()
	Perf.end("inf_layer._draw")


func _draw_t() -> void:
	if not _on() or camera.dist > 60:
		return
	var I := InfWorld.of(session.sim)
	var h := EH
	_regions(I)
	_draft()
	_sites(I)
	# the selection: a ring; a settlement picked while too small to be seen from here, drawn here
	if sel != null and sel.kind == "ent":
		var e: Dictionary = ent(I, int(sel.id))
		var q: Variant = _proj(e.x, e.z) if not e.is_empty() and (not e.get("in", false) or e.get("at", false)) else null
		if q != null and camera.dist <= FAR:
			draw_rect(Rect2(q - Vector2(ES, ES), Vector2(ES, ES) * 2.0).grow(4.0), Ui.ACCENT, false, 2.0)
	if sel != null and sel.kind == "line":   # a line picked: the whole stretch, bright
		var si := InfFlow.seg_of(session.sim, I, String(sel.net), String(sel.ek))
		if si >= 0:
			var dp := PackedVector2Array()
			for n in InfFlow.segs(session.sim, I, String(sel.net))[si].n:
				var q: Variant = _proj_n(n)
				if q != null:
					dp.append(q)
			if dp.size() > 1:
				draw_polyline(dp, Color(Ui.ACCENT, .55), _lw() * 2.2, true)
	if sel != null and sel.kind == "city" and int(sel.id) >= 0 and int(sel.id) < I.cities.size():
		var ct: Dictionary = I.cities[int(sel.id)]
		var q: Variant = _proj(ct.x, ct.z)
		if q != null:
			var lv: int = int(ct.lvl)
			var ch: float = SIZE[lv]
			if camera.dist >= SHOW[lv]:
				_town(self, q, ch, Color(InfData.STATE[ct.get("st", "ok")][1]))
				var fs := 12 if lv >= 2 else (11 if lv >= 1 else 10)
				_label(self, q + Vector2(ch + 6.0, 0), I18n.t(String(ct.name)), fs, TownLayer.F_INTER_B if lv >= 2 else TownLayer.F_INTER_SB)
			var pts := _dia(q, ch + 9.0)
			pts.append(pts[0])
			draw_polyline(pts, Ui.ACCENT, 2.0, true)
	# the marked enterprises (those in a town: its diamond): an orange ring
	if not mark.is_empty():
		var seen := {}
		for id in mark:
			var e: Dictionary = ent(I, int(id))
			if e.is_empty():
				continue
			var p := Vector2(e.x, e.z) if not e.get("in", false) else Vector2(I.cities[int(e.city)].x, I.cities[int(e.city)].z)
			if seen.has(p):
				continue
			seen[p] = true
			var q: Variant = _proj(p.x, p.y)
			if q != null:
				draw_arc(q, h * 1.5 + 5.0, 0.0, TAU, 28, Color(Ui.WARN, .95), 2.5, true)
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
	# a deposit hovered or picked: its name
	for o in [hover, sel]:
		if o != null and o.kind == "dep" and int(o.id) >= 0 and int(o.id) < I.deps.size():
			var dp: Dictionary = I.deps[int(o.id)]
			var q: Variant = _proj(float(dp.x), float(dp.z))
			if q != null:
				if o == sel:
					draw_arc(q, 12.0, 0.0, TAU, 28, Ui.ACCENT, 2.0, true)
				_label(self, q + Vector2(14.0, 0), "%s · %s" % [InfZone.name_of(String(dp.r)), I18n.t(InfGov.nm(session.sim, int(dp.cid))) if InfGov.on(session.sim) else ""], 11, TownLayer.F_INTER_SB)
	# the hovered enterprise's name and state: the map's label plate
	if hover != null and hover.kind == "ent":
		var e: Dictionary = ent(I, int(hover.id))
		var q: Variant = _proj(e.x, e.z) if not e.is_empty() else null
		if q != null:
			_label(self, q + Vector2(h * .9 + 6.0, 0), "%s · %s" % [InfData.FAC[e.k].n, InfData.STATE[e.st][0]], 11, TownLayer.F_INTER_SB)


const GOLD := Color("#f5c84b")


const EH := 11.0    # an enterprise's half-diagonal on the map, px
const ES := 10.0    # the half-side of its square
const FAR := 16.0   # the camera's distance past which an enterprise is only a small square of its state
const OFF := 60.0   # and past which nothing of the world is drawn

var _mk_key := ""
var _em: Array = []   # the enterprises out of town: [world point, id]
var _dm: Array = []   # «Країна» from scratch: the deposits no works stands on yet: [world point, id]
var _cm: Array = []   # the settlements: [world point, id, level, label rectangle round the place]


## the marks (InfMarks): again when the world or the legend change; the camera only moves them
func _marks(I: Dictionary) -> void:
	var key := "%d|%d|%d|%d|%s" % [int(I.get("ver", 0)), MapVis.ver, I.ents.size(), I.cities.size(), I18n.lang()]
	if key == _mk_key:
		return
	_mk_key = key
	_hk = ""
	_em = []
	_cm = []
	_dm = []
	var hid := {}
	for i in InfData.CLS.size():
		if not MapVis.vis("ic:%d" % i):
			hid[i] = true
	var sc := {}
	for k in InfData.STATE:
		sc[k] = Color(InfData.STATE[k][1])
	var ms := []
	var ic := 16.0
	if InfEnt.on(I) and MapVis.vis("inf_dep"):   # from scratch: the deposits — a ring in the zone's colour, its icon
		var c0 := InfGov.me(session.sim) if InfGov.on(session.sim) else -1
		var ds := 6.5
		for d in I.deps:
			if int(d.ent) >= 0:
				continue
			var zi := InfZone.idx(String(d.r))
			var zc := Color(String(InfZone.Z[zi][1])) if zi >= 0 else Color(.8, .7, .5)
			var own: bool = int(d.cid) == c0
			var icn: String = String(InfData.DEP[d.r][1])
			var p := Vector2(float(d.x), float(d.z))
			_dm.append([p, int(d.id)])
			ms.append(["d|%s|%s|%s" % [icn, zc.to_html(), own], func(ci: CanvasItem) -> void:
				ci.draw_circle(Vector2.ZERO, ds + 1.5, PLATE if own else Color(PLATE, .6))
				ci.draw_arc(Vector2.ZERO, ds + .5, 0.0, TAU, 20, Color(zc, .95 if own else .5), 1.6, true)
				ci.draw_texture_rect(Icons.tex(icn, Color(zc.lightened(.25), 1.0 if own else .55), 9.0, 2.0), Rect2(-4.5, -4.5, 9, 9), false),
				Rect2(-ds - 2, -ds - 2, ds * 2 + 4, ds * 2 + 4), p.x, p.y, 0.0, FAR])
	for e in I.ents:
		if (e.get("in", false) and not e.get("at", false)) or hid.has(int(e.c)):
			continue
		var p := Vector2(e.x, e.z)
		_em.append([p, int(e.id)])
		var col: Color = sc[e.st]
		var icn: String = InfData.CLS[int(e.c)][2]
		ms.append(["e|%s|%s" % [icn, e.st], func(ci: CanvasItem) -> void:
			_sq(ci, Vector2.ZERO, ES)
			ci.draw_texture_rect(Icons.tex(icn, col, ic, 1.8), Rect2(-Vector2(ic, ic) / 2.0, Vector2(ic, ic)), false),
			Rect2(-ES - 1, -ES - 1, ES * 2 + 2, ES * 2 + 2), p.x, p.y, 0.0, FAR])
		ms.append(["f|%s" % e.st, func(ci: CanvasItem) -> void:
			ci.draw_rect(Rect2(-3.6, -3.6, 7.2, 7.2), PLATE)
			ci.draw_rect(Rect2(-2.2, -2.2, 4.4, 4.4), col),
			Rect2(-5, -5, 10, 10), p.x, p.y, FAR, OFF])
	# the settlements over the enterprises: the bigger the settlement, the bigger its diamond; the big towns are
	# seen from afar, the small ones closer, the villages close up (the diamond goes with its name)
	var lbs := []
	var towns: Array = I.cities if MapVis.vis("inf_city") else []   # the legend hides the settlements
	for ct in towns:
		var lv: int = int(ct.lvl)
		var p := Vector2(ct.x, ct.z)
		var ch: float = SIZE[lv]
		var col: Color = sc[ct.get("st", "ok")]
		var fs := 12 if lv >= 2 else (11 if lv >= 1 else 10)
		var fnt: Font = TownLayer.F_INTER_B if lv >= 2 else TownLayer.F_INTER_SB
		var t := I18n.t(String(ct.name))
		var lr := _label_r(Vector2(ch + 6.0, 0), t, fs, fnt)
		var upto: float = minf(SHOW[lv], OFF)
		var gr: bool = float(ct.get("grow", 0.0)) > .002   # growing: a green arrow by its name
		_cm.append([p, int(ct.id), lv, lr])
		ms.append(["c|%d|%s" % [lv, ct.get("st", "ok")], func(ci: CanvasItem) -> void: _town(ci, Vector2.ZERO, ch, col),
			Rect2(-ch - 2, -ch - 2, ch * 2 + 4, ch * 2 + 4), p.x, p.y, 0.0, upto])
		var lrr := lr.grow(1.0)
		if gr:
			lrr = lrr.grow_side(SIDE_RIGHT, 14.0)
		lbs.append(["l|%d|%s" % [int(ct.id), gr], func(ci: CanvasItem) -> void:
			_label(ci, Vector2(ch + 6.0, 0), t, fs, fnt)
			if gr:
				var x := lr.end.x + 4.0
				ci.draw_colored_polygon(PackedVector2Array([Vector2(x, 4.0), Vector2(x + 9.0, 4.0), Vector2(x + 4.5, -4.5)]), Ui.GOOD),
			lrr, p.x, p.y, 0.0, upto])
	ms.append_array(lbs)   # the names over every diamond
	_mk.build(ms)


var _hk := ""


## the marks near the pointer only: its point on the board and a radius in world units (on the flat map; null
## on the ball, where they are all projected)
func _near(mp: Vector2) -> Variant:
	if not _on() or Globe.on:
		return null
	var o := camera.project_ray_origin(mp)
	var n := camera.project_ray_normal(mp)
	var o2 := camera.project_ray_origin(mp + Vector2(24, 0))
	var n2 := camera.project_ray_normal(mp + Vector2(24, 0))
	if n.y > -1e-3 or n2.y > -1e-3:
		return null
	var w := o + n * (-o.y / n.y)
	var w2 := o2 + n2 * (-o2.y / n2.y)
	var g := Vector2(w.x, w.z)
	var R := Vector2(w2.x - w.x, w2.z - w.z).length() * 2.0   # ~48 px round the pointer
	var out := []
	var d := camera.dist
	if d > OFF:
		return out
	for m in _em:
		if (m[0] as Vector2).distance_squared_to(g) < R * R:
			var q: Variant = _proj(m[0].x, m[0].y)
			if q != null:
				out.append({"kind": "ent", "id": m[1], "p": q, "r": 5.0 if d > FAR else EH + 4.0})
	if d <= FAR:
		for m in _dm:
			if (m[0] as Vector2).distance_squared_to(g) < R * R:
				var q: Variant = _proj(m[0].x, m[0].y)
				if q != null:
					out.append({"kind": "dep", "id": m[1], "p": q, "r": 9.0})
	for m in _cm:
		if d < SHOW[m[2]] and (m[0] as Vector2).distance_squared_to(g) < R * R:
			var q: Variant = _proj(m[0].x, m[0].y)
			if q != null:
				out.append({"kind": "city", "id": m[1], "p": q, "r": SIZE[m[2]] + 4.0})
	return out


## the marks on the screen for the pointer (only when it asks and the camera has moved)
func _hits() -> void:
	if not _on():
		hits = []
		return
	var k := "%s|%s|%s" % [camera.global_transform, size, _mk_key]
	if k == _hk:
		return
	_hk = k
	hits = []
	var d := camera.dist
	if d > OFF:
		return
	var vw := size
	var V := _vrect()
	var cull := V.has_area()
	for m in _em:
		if cull and not V.has_point(m[0]):
			continue
		var q: Variant = _proj(m[0].x, m[0].y)
		if q != null and q.x > -30 and q.y > -30 and q.x < vw.x + 30 and q.y < vw.y + 30:
			hits.append({"kind": "ent", "id": m[1], "p": q, "r": 5.0 if d > FAR else EH + 4.0})
	for m in (_dm if d <= FAR else []):
		if cull and not V.has_point(m[0]):
			continue
		var q: Variant = _proj(m[0].x, m[0].y)
		if q != null and q.x > -30 and q.y > -30 and q.x < vw.x + 30 and q.y < vw.y + 30:
			hits.append({"kind": "dep", "id": m[1], "p": q, "r": 9.0})
	for m in _cm:
		if d >= SHOW[m[2]]:
			continue
		if cull and not V.has_point(m[0]):
			continue
		var q: Variant = _proj(m[0].x, m[0].y)
		if q != null and q.x > -80 and q.y > -30 and q.x < vw.x + 80 and q.y < vw.y + 30:
			hits.append({"kind": "city", "id": m[1], "p": q, "r": SIZE[m[2]] + 4.0})


## the part of the board on the screen, a margin round it (world x, z); empty: it cannot be told (the ball,
## the horizon in view) and nothing is left out by it
func _vrect() -> Rect2:
	if Globe.on:
		return Rect2()
	var vs := get_viewport().get_visible_rect().size
	var r := Rect2()
	for i in 4:
		var c := Vector2(vs.x * (i % 2), vs.y * (i / 2))
		var o := camera.project_ray_origin(c)
		var n := camera.project_ray_normal(c)
		if n.y > -1e-3:
			return Rect2()
		var p := o + n * (-o.y / n.y)
		if i == 0:
			r = Rect2(p.x, p.z, 0, 0)
		else:
			r = r.expand(Vector2(p.x, p.z))
	return r.grow(camera.dist * .2)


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


## «Країна»: the regions' names (InfReg) in their middles, faint capitals, from mid-distance in; a region's
## centre town is named on its own
func _regions(I: Dictionary) -> void:
	if not I.has("gov"):
		return
	var d: float = camera.dist
	if d > 60.0 or d < 5.0:
		return
	var a := clampf((d - 5.0) / 4.0, 0.0, 1.0)   # close in the towns' own names say it
	var fnt := TownLayer.F_INTER_SB
	var fs := 12
	var col := Color(.05, .08, .11).srgb_to_linear()   # the layer's buffer is linear: a dark sRGB colour comes out pale
	col.a = a
	for r in InfReg.of(session.sim).r:
		if int(r.n) < 25 or String(r.name) == "":
			continue
		var q: Variant = _proj(float(r.x), float(r.z))
		if q == null:
			continue
		var t := String(I18n.t(String(r.name))).to_upper()
		var tw := fnt.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var at: Vector2 = q - Vector2(tw * .5, -fs * .35)
		draw_string(fnt, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## «Країна»: the lines being built (InfBuild) of the layer's network: dashed, the player's with how far along
func _sites(I: Dictionary) -> void:
	if not I.has("gov") or I.gov.get("bq", []).is_empty():
		return
	var K := MapVis.inf_net
	var c0 := int(I.gov.me)
	var rw := _lw()
	var fnt := TownLayer.F_INTER_SB
	for P in I.gov.bq:
		if String(P.kind) != K:
			continue
		var mine := int(P.c) == c0
		var col := Color(String(InfRoads.KINDS[K][3]))
		col.a = .9 if mine else .5
		var mid: Variant = null
		var eks: Array = P.price.keys()
		for i in eks.size():
			var ab: Array = InfFlow.ends(String(eks[i]))
			var qa: Variant = _proj_n(ab[0])
			var qb: Variant = _proj_n(ab[1])
			if qa == null or qb == null:
				continue
			draw_dashed_line(qa, qb, col, rw * (.7 if mine else .5), rw * 1.6, true, true)
			if i == eks.size() / 2:
				mid = (qa + qb) * .5
		if mine and mid != null and camera.dist <= 40:
			_label(self, mid, "%d%%" % roundi(float(P.prog) * 100.0), 11, fnt)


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
			draw_polyline(dp, Color(Ui.GOOD if draft_ok else Ui.BAD, .85), rw * .72, true)   # as wide as a line (InfLines)
			draw_circle(dp[dp.size() - 1], maxf(3.0, rw * .6), Color(Ui.GOOD if draft_ok else Ui.BAD), true, -1.0, true)
	if draft.size() > 0:
		var q0: Variant = _proj_n(draft[draft.size() - 1])
		if q0 != null:
			draw_arc(q0, 8.0, 0, TAU, 24, Ui.ACCENT, 2.0, true)


var _fd_key := ""
var _fd := {}   # kind → ek → [km of the flow at a, at b (< 0: none), the class, the load]


## where the light runs on the network of the layer: along the flows of the day (InfFlow) — on each side the
## biggest one's way from its maker, so the light runs from whom it is made by to whom it is for; the sides
## nothing goes along stay dark. With each side its class (the line's width) and its load (an overloaded one
## goes red). Again when the networks change and every few days
func _flow(I: Dictionary) -> Dictionary:
	var K := MapVis.inf_net
	var key := "%d|%d|%s" % [int(I.get("rver", 0)), int(I.get("day", 0)) / 3, K]
	if key == _fd_key:
		return _fd
	_fd_key = key
	_fd = {}
	if K == "":
		return _fd
	var F := {}
	for ek in InfRoads.edges(I, K):
		var f := InfFlow.fx(I, K, String(ek))
		var on: bool = float(f[1]) > .01 and float(f[3]) >= 0
		F[ek] = [float(f[3]) if on else -1.0, float(f[4]) if on else -1.0, InfFlow.cls_of(I, K, String(ek)), float(f[0])]
	_fd[K] = F
	return _fd


## a side's [km of the light at a, at b (-1, -1: no light runs there), its class, its load]
static func flow_km(F: Dictionary, a: Vector2i, b: Vector2i) -> Array:
	return F.get(PolProd._ek(a, b), [-1.0, -1.0, 2, 0.0])




## a name on the map's own label plate (TownLayer): dark, a faint border, Inter; at its left middle
static func _label(ci: CanvasItem, at: Vector2, t: String, fs: int, fnt: Font, w: float = -1.0) -> void:
	var r := _label_r(at, t, fs, fnt, w)
	ci.draw_rect(r, PLATE)
	ci.draw_rect(r.grow(-.5), EDGE, false, 1.0)
	var asc := fnt.get_ascent(fs)
	var desc := fnt.get_descent(fs)
	ci.draw_string(fnt, Vector2(r.position.x + 6.0, at.y + (asc - desc) / 2.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#c9d4de"))


static func _label_r(at: Vector2, t: String, fs: int, fnt: Font, w: float = -1.0) -> Rect2:
	var tw := (w if w >= 0.0 else fnt.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x) + 12.0
	var th := float(fs) + 8.0
	return Rect2(at - Vector2(0, th / 2.0), Vector2(tw, th))


static func ent(I: Dictionary, id: int) -> Dictionary:
	# ids grow with the list: a guess first, a search when it misses
	var i := id - 1
	if i >= 0 and i < I.ents.size() and int(I.ents[i].id) == id:
		return I.ents[i]
	for e in I.ents:
		if int(e.id) == id:
			return e
	return {}
