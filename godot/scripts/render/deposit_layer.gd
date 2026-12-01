class_name DepositLayer
extends Control
## «Держава»: the player's map — its towns and roads, a small square for every deposit (the size of the
## border checkpoints, filled with the resource's colour, its icon on it), the lines that join a deposit to its
## plant along the roads (dash-dot, in the resource's colour), and the plants as badges over their towns.
## Clicks find them by `hits`.

var camera: MapCamera
var session: GameSession
var hits: Array = []    # {kind: "dep" | "fac" | "town", id, p: Vector2}
var pick: Variant = null   # a lattice node picked for a new town (Vector2i), ringed on the map
var draft: Array = []         # the road being laid: its nodes so far
var draft_hover: Array = []   # the run the pointer points at
var draft_ok := true
var opts: Array = []          # the neighbours the road's end can go to: the ends of its sides
var _key := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _on() -> bool:
	return session != null and session.sim != null and camera != null and session.sim.CO.has("pol") and not PolProd.of(session.sim).is_empty()


func _process(_d: float) -> void:
	if not _on():
		if not hits.is_empty():
			hits = []
			queue_redraw()
		return
	var P := PolProd.of(session.sim)
	var k := "%s|%s|%d|%d|%d|%d|%d|%d|%s|%d" % [camera.global_transform, size, P.facs.size(), P.links.size(), MapVis.ver, int(session.sim.CO.pol.month),
		P.get("towns", []).size(), P.get("edges", {}).size(), pick, P.deps.reduce(func(a, d): return a + (1 if d.fac >= 0 else 0), 0)] + "|%s|%s|%s|%s" % [draft.size(), draft_hover, draft_ok, opts]
	if k != _key:
		_key = k
		queue_redraw()


func _proj(x: float, z: float) -> Variant:
	var w := Vector3(x, 0, z)
	if camera.behind(w):
		return null
	return camera.proj(w)


func _proj_n(n: Vector2i) -> Variant:
	var c := PolProd.node_xz(session.sim, n)
	return _proj(c.x, c.y)


func _draw() -> void:
	hits = []
	if not _on() or camera.dist > 40:
		return
	var sim := session.sim
	var P := PolProd.of(sim)
	var s := clampf(100.0 / camera.dist, 11.0, 19.0)   # as the checkpoints
	# the player's roads: as the game's own roads, an amber line on a dark casing
	var rw := clampf(30.0 / camera.dist, 2.0, 4.0)
	var dark := Color(6 / 255.0, 12 / 255.0, 18 / 255.0, .7)
	var segs := []
	for k in P.get("edges", {}):
		var v: PackedStringArray = String(k).split(",")
		var qa: Variant = _proj_n(Vector2i(int(v[0]), int(v[1])))
		var qb: Variant = _proj_n(Vector2i(int(v[2]), int(v[3])))
		if qa != null and qb != null:
			segs.append([qa, qb])
	for sg in segs:
		draw_line(sg[0], sg[1], dark, rw + 2.5, true)
	for sg in segs:
		draw_line(sg[0], sg[1], Color("#f4b453"), rw, true)
	for sg in segs:   # round joints
		draw_circle(sg[0], rw / 2.0, Color("#f4b453"), true, -1.0, true)
		draw_circle(sg[1], rw / 2.0, Color("#f4b453"), true, -1.0, true)
	# the road being laid: the sides its end can go along (faint), the one the pointer chooses (green: can be laid)
	if draft.size() > 0:
		var qe: Variant = _proj_n(draft[draft.size() - 1])
		if qe != null:
			for n in opts:
				var qo: Variant = _proj_n(n)
				if qo != null:
					draw_line(qe, qo, Color(1, 1, 1, .3), 1.5, true)
					draw_circle(qo, 3.5, Color(.03, .06, .09, .9), true, -1.0, true)
					draw_circle(qo, 3.5, Color(1, 1, 1, .65), false, 1.2, true)
	if draft_hover.size() > 1:
		var pts := PackedVector2Array()
		for n in draft_hover:
			var q: Variant = _proj_n(n)
			if q != null:
				pts.append(q)
		if pts.size() > 1:
			draw_polyline(pts, Color(Ui.GOOD if draft_ok else Ui.BAD, .85), rw + 1.0, true)
			for q in pts:
				draw_circle(q, 3.0, Color(Ui.GOOD if draft_ok else Ui.BAD), true, -1.0, true)
	if draft.size() > 0:
		var q0: Variant = _proj_n(draft[draft.size() - 1])
		if q0 != null:
			draw_arc(q0, 8.0, 0, TAU, 24, Ui.ACCENT, 2.0, true)
	# the lines: deposit → by the roads → plant
	for l in P.links:
		var d: Variant = PolProd.dep(sim, int(l.dep))
		if d == null:
			continue
		var pts := PackedVector2Array()
		var p: PackedFloat32Array = l.p
		for i in range(0, p.size(), 2):
			var q: Variant = _proj(p[i], p[i + 1])
			if q != null:
				pts.append(q)
		_dashdot(pts, Color(PolProd.RN[d.r][2]), 2.0)
	# the deposits
	var vw := size
	for d in P.deps:
		var q: Variant = _proj(d.x, d.z)
		if q == null or q.x < -20 or q.y < -20 or q.x > vw.x + 20 or q.y > vw.y + 20:
			continue
		var col := Color(PolProd.RN[d.r][2])
		var dim: bool = d.left <= 0
		var r := Rect2(q - Vector2(s, s) / 2.0, Vector2(s, s))
		draw_rect(r, Color(.42, .45, .48) if dim else col)   # a filled square, no frame; the icon dark on it
		var ic := s * .72
		draw_texture_rect(Icons.tex(PolProd.RN[d.r][1], Color(.04, .07, .1), ic, 2.0), Rect2(q - Vector2(ic, ic) / 2.0, Vector2(ic, ic)), false)
		hits.append({"kind": "dep", "id": d.id, "p": q})
	# the player's towns: a diamond and the name on a dark plate, as the game's towns
	var font: Font = Ui.font("display", 600)
	for t in P.get("towns", []):
		var q: Variant = _proj(t.x, t.z)
		if q == null or q.x < -80 or q.y < -40 or q.x > vw.x + 80 or q.y > vw.y + 40:
			continue
		var dm := 6.0
		draw_colored_polygon(PackedVector2Array([q + Vector2(0, -dm), q + Vector2(dm, 0), q + Vector2(0, dm), q + Vector2(-dm, 0)]), Color("#5cc8f2"))
		draw_polyline(PackedVector2Array([q + Vector2(0, -dm), q + Vector2(dm, 0), q + Vector2(0, dm), q + Vector2(-dm, 0), q + Vector2(0, -dm)]), Color(.04, .07, .1), 1.5, true)
		var nm := "%s · %d" % [String(t.name).to_upper(), int(t.pop)]
		var fs := 12
		var tw := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var bx := Rect2(q + Vector2(10, -10), Vector2(tw + 12, 20))
		draw_rect(bx, Color(.03, .06, .09, .92))
		draw_rect(bx, Color(1, 1, 1, .18), false, 1.0)
		draw_string(font, bx.position + Vector2(6, 15), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Ui.FG)
		hits.append({"kind": "town", "id": t.id, "pid": t.id, "p": q})
	# the node picked for a new town
	if pick != null:
		var c := PolProd.node_xz(sim, pick)
		var q: Variant = _proj(c.x, c.y)
		if q != null:
			draw_arc(q, 9.0, 0, TAU, 28, Ui.ACCENT, 2.0, true)
			draw_circle(q, 3.0, Ui.ACCENT, true, -1.0, true)
	# the plants: badges to the upper right of their towns, side by side
	var by := {}
	for f in P.facs:
		if not by.has(f.pid):
			by[f.pid] = []
		by[f.pid].append(f)
	for pid in by:
		var tp: Variant = PolProd.town(sim, pid)
		if tp == null:
			continue
		var q: Variant = _proj(tp.x, tp.z)
		if q == null:
			continue
		var b := s * 1.05
		for i in by[pid].size():
			var f: Dictionary = by[pid][i]
			var c: Vector2 = q + Vector2(-b * by[pid].size() / 2.0 + b * (i + .5) + i * 2, -b - 6)
			var r := Rect2(c - Vector2(b, b) / 2.0, Vector2(b, b))
			var on: bool = not f.made.is_empty()
			draw_rect(r, Ui.ACCENT if on else Color(.05, .08, .11, .95))
			draw_rect(r, Ui.ACCENT, false, 1.5, true)
			var ic := b * .7
			draw_texture_rect(Icons.tex(PolProd.FAC[f.k].ic, Ui.ACCENT_INK if on else Ui.ACCENT, ic, 1.8), Rect2(c - Vector2(ic, ic) / 2.0, Vector2(ic, ic)), false)
			hits.append({"kind": "fac", "id": f.id, "pid": pid, "p": c})


## a dash-dot line along the points: a dash, a gap, a dot, a gap
func _dashdot(pts: PackedVector2Array, col: Color, w: float) -> void:
	if pts.size() < 2:
		return
	var pat := [[true, 10.0], [false, 4.0], [true, 2.5], [false, 4.0]]
	var k := 0
	var left: float = pat[0][1]
	var shade := Color(0, 0, 0, .45)
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var L := a.distance_to(b)
		var t := 0.0
		while t < L:
			var step := minf(left, L - t)
			if pat[k][0]:
				var p0 := a.lerp(b, t / L)
				var p1 := a.lerp(b, (t + step) / L)
				draw_line(p0, p1, shade, w + 2.0, true)
				draw_line(p0, p1, col, w, true)
			t += step
			left -= step
			if left <= .001:
				k = (k + 1) % pat.size()
				left = pat[k][1]


func hit(mp: Vector2) -> Variant:
	var best: Variant = null
	var bd := 12.0
	for h in hits:
		var d: float = h.p.distance_to(mp)
		if d < bd:
			bd = d
			best = h
	return best
