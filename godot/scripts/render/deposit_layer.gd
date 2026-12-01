class_name DepositLayer
extends Control
## «Держава»: the natural resources on the map — a small square for every deposit (the size of the border
## checkpoints, the resource's icon in its colour), the lines that join a deposit to its plant along the roads
## (dash-dot, in the resource's colour), and the plants as badges by their towns. Clicks find them by `hits`.

var camera: MapCamera
var session: GameSession
var hits: Array = []    # {kind: "dep" | "fac", id, p: Vector2}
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
	var k := "%s|%s|%d|%d|%d|%d" % [camera.global_transform, size, P.facs.size(), P.links.size(), MapVis.ver, int(session.sim.CO.pol.month)]
	if k != _key:
		_key = k
		queue_redraw()


func _proj(x: float, z: float) -> Variant:
	var w := Vector3(x, 0, z)
	if camera.behind(w):
		return null
	return camera.proj(w)


func _draw() -> void:
	hits = []
	if not _on() or camera.dist > 40:
		return
	var sim := session.sim
	var P := PolProd.of(sim)
	var s := clampf(100.0 / camera.dist, 11.0, 19.0)   # as the checkpoints
	# the lines: deposit → road → plant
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
		draw_rect(r, Color(.05, .08, .11, .92))
		draw_rect(r, Color(col, .45) if dim else col, false, 1.5 if d.fac < 0 else 2.2, true)
		var ic := s * .7
		draw_texture_rect(Icons.tex(PolProd.RN[d.r][1], Color(col, .45) if dim else col, ic, 1.8), Rect2(q - Vector2(ic, ic) / 2.0, Vector2(ic, ic)), false)
		hits.append({"kind": "dep", "id": d.id, "p": q})
	# the plants: badges to the upper right of their towns, side by side
	var by := {}
	for f in P.facs:
		if not by.has(f.pid):
			by[f.pid] = []
		by[f.pid].append(f)
	for pid in by:
		var tp: Dictionary = sim.PL[pid]
		var q: Variant = _proj(tp.x, tp.z)
		if q == null:
			continue
		var b := s * 1.05
		for i in by[pid].size():
			var f: Dictionary = by[pid][i]
			var c: Vector2 = q + Vector2(-b * by[pid].size() / 2.0 + b * (i + .5) + i * 2, -b - 14)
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
