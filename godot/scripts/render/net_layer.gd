class_name NetLayer
extends Control
## The network of the alternative balance on the map (SimNet): a box with a count in the towns where cargo waits
## for a pick-up (the runs are the vehicles on the map, with no traces of their routes). Drawn again only when
## the camera or the network changes.

const BOX_DX := 0.0   # the box's left edge against the label's
const F_MONO_B := preload("res://assets/fonts/JetBrainsMono-Bold.ttf")

var camera: MapCamera
var towns: TownLayer           # where the towns' labels are on the screen (the boxes sit over them)
var session: GameSession
var dpr := 1.0
var _key := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _on() -> bool:
	return session != null and session.sim != null and camera != null and not session.sim.CO.is_empty() and session.sim.alt() and MapVis.vis("hub")


func _process(_delta: float) -> void:
	if not _on():
		if _key != "":
			_key = ""
			queue_redraw()
		return
	var CO: Dictionary = session.sim.CO
	var k := "%s|%s|%d|%d|%d|%d|%d" % [camera.global_transform, size, int(session.sim.co_now() * 8), CO.net.cs.size(), CO.net.runs.size(), CO.hubs.size(),
		CO.ind.ctr.size() * 1000 + CO.net.get("routes", []).size() if CO.has("ind") else -1]
	if k != _key:
		_key = k
		queue_redraw()


func _P(x: float, z: float) -> Variant:
	var w := Vector3(x, 0, z)
	if camera.behind(w):
		return null
	return camera.proj(w)


func _draw() -> void:
	if not _on():
		return
	var sim: Sim = session.sim
	var CO: Dictionary = sim.CO
	var rect := Rect2(Vector2(-60, -60), size + Vector2(120, 120))
	if NetInd.on(sim):
		_draw_ind(sim, rect)
	# cargo waiting in towns
	var wait := {}
	for c in CO.net.cs:
		if c.st == "wait" and c.run < 0:
			wait[c.at] = wait.get(c.at, 0) + 1
	var fs := int(11 * dpr)
	var lbl := {}   # town → its label's rectangle on the screen
	if towns != null:
		var R: PackedFloat32Array = towns._lbl_r
		var k := maxf(.01, towns.dpr)
		for i in range(0, R.size() - 4, 5):
			lbl[int(R[i])] = Rect2(R[i + 1] / k, R[i + 2] / k, R[i + 3] / k, R[i + 4] / k)
	for pid in wait:
		var P: Dictionary = sim.PL[pid]
		var s: Variant = _P(P.x, P.z)
		if s == null or not rect.has_point(s):
			continue
		var txt := str(wait[pid])
		var tw := F_MONO_B.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var r := Rect2(s + Vector2(1, -25) * dpr, Vector2(22 * dpr + tw, 18 * dpr))
		if lbl.has(pid):   # over the town's name, from the left edge of its label
			var L: Rect2 = lbl[pid]
			r.position = Vector2(L.position.x + BOX_DX * dpr, L.position.y - r.size.y - 3 * dpr)
		var c := Vector2(r.position.x + 9 * dpr, r.get_center().y)
		draw_rect(r, Color(8 / 255.0, 18 / 255.0, 28 / 255.0, .92))
		draw_rect(r, Color("#f1c453"), false, 1.2 * dpr)
		Icons.draw(self, "box", r.position.x + 3 * dpr, c.y, 12 * dpr, Color("#f1c453"))
		draw_string(F_MONO_B, Vector2(r.position.x + 17 * dpr, c.y + 4 * dpr), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#f1c453"))


## a way of the world (x, z pairs) on the screen: the points in front of the camera
func _proj(p: PackedFloat32Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, p.size() - 1, 2):
		var s: Variant = _P(p[i], p[i + 1])
		if s != null:
			out.append(s)
	return out


## «Альтернатива» with the industry (NetInd): the plants by their towns (a mark in the concern's colour, a count
## when there are more) and the contracts the player carries as arcs from the sender to the consignee
func _draw_ind(sim: Sim, rect: Rect2) -> void:
	var I := NetInd.of(sim)
	var big := Rect2(rect.position - Vector2(400, 400), rect.size + Vector2(800, 800))
	for C in I.ctr:
		var col := Color(String(I.corp[int(C.corp)].col))
		# the way the cargo goes: along the roads (rails, sea lanes) of the player's runs; before the run is laid,
		# the road between the towns, dashed
		var ways := []
		var chn := NetRoutes.chain(sim, int(C.from), int(C.to))
		for x in chn:
			for k in range(int(x.i), int(x.j)):
				var r: Variant = sim.co_route(String(x.R.m), int(x.R.stops[k]), int(x.R.stops[k + 1]))
				if r != null:
					ways.append(r.p)
		var dash := chn.is_empty()
		if dash:
			var r: Variant = sim.co_route("road", int(C.from), int(C.to))
			if r == null:
				r = sim.co_route(String(C.mode), int(C.from), int(C.to))
			if r != null:
				ways.append(r.p)
		var all := PackedVector2Array()
		for wp in ways:
			var pts := _proj(wp)
			if pts.size() < 2:
				continue
			var bb := Rect2(pts[0], Vector2.ZERO)
			for q in pts:
				bb = bb.expand(q)
			if not bb.intersects(big):
				continue
			if dash:
				for i in range(1, pts.size()):
					draw_dashed_line(pts[i - 1], pts[i], Color(col, .8), 2 * dpr, 7 * dpr)
			else:
				draw_polyline(pts, Color(col, .28), 6 * dpr, true)
				draw_polyline(pts, Color(col, .95), 2 * dpr, true)
			all.append_array(pts)
		if all.size() >= 3:   # an arrow halfway, toward the consignee
			var mi: int = all.size() / 2
			var h: Vector2 = all[mini(mi + 1, all.size() - 1)] - all[maxi(mi - 1, 0)]
			if h.length() > .1:
				h = h.normalized() * 7 * dpr
				var o := Vector2(-h.y, h.x) * .6
				draw_colored_polygon(PackedVector2Array([all[mi] + h, all[mi] - h + o, all[mi] - h - o]), col)
	var at := {}   # town → its plants
	for P in I.pl:
		if not at.has(P.pid):
			at[P.pid] = []
		at[P.pid].append(P)
	var sz := 17 * dpr
	for pid in at:
		var T: Dictionary = sim.PL[pid]
		if TownLayer.only_cids.size() and not TownLayer.only_cids.has(T.cid):   # a country in the dark: no marks, as no towns
			continue
		var s: Variant = _P(T.x, T.z)
		if s == null or not rect.has_point(s):
			continue
		var L: Array = at[pid]
		var r := Rect2(s + Vector2(-sz - 5 * dpr, 6 * dpr), Vector2(sz, sz))
		for i in mini(L.size(), 3):   # up to three marks in a row, to the left under the town
			var P: Dictionary = L[i]
			var q := Rect2(r.position - Vector2(i * (sz + 2 * dpr), 0), r.size)
			var col := Color(String(I.corp[int(P.corp)].col))
			draw_rect(q, Color(8 / 255.0, 18 / 255.0, 28 / 255.0, .9))
			draw_rect(q, col, false, 1.2 * dpr)
			Icons.draw(self, String(NetInd.KIND[P.k].ic), q.position.x + 2.5 * dpr, q.get_center().y, 12 * dpr, col)
		if L.size() > 3:
			draw_string(F_MONO_B, Vector2(r.position.x - 3 * (sz + 2 * dpr) - 2 * dpr, r.get_center().y + 4 * dpr), "+%d" % (L.size() - 3), HORIZONTAL_ALIGNMENT_RIGHT, -1, int(10 * dpr), Color("#9fb3c8"))
