class_name ArcadeLayer
extends Control
## «Аркада» on the map. Two of them: the low one under the towns' names draws the routes (each in its colour,
## side by side where they share a road) and the route being drawn; the top one the towns in play with their
## level (green, yellow, orange, red), the hubs, the orders waiting and the vehicles.

var camera: MapCamera
var arc: Arcade = null
var top := false
var draft: Array = []          # the stops of the route being drawn
var draft_hover := -1          # the town under the pointer while drawing
var hover := -1                # the town under the pointer
var sel_route := -1            # the route picked in the panel: brighter, the others dimmer
var hits: Array = []           # {pid, p: Vector2}: the towns on the screen, for the pointer (top layer)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if arc != null or not hits.is_empty():
		queue_redraw()


func _P(x: float, z: float) -> Variant:
	var w := Vector3(x, 0, z)
	if camera.behind(w):
		return null
	return camera.proj(w)


func _pt(pid: int) -> Variant:
	var P: Dictionary = arc.sim.PL[pid]
	return _P(P.x, P.z)


func _draw() -> void:
	hits = []
	if arc == null or camera == null:
		return
	if top:
		_draw_top()
	else:
		_draw_routes()


# ---------------------------------------------------------------- routes
func _draw_routes() -> void:
	var dark := Color(.02, .05, .08, .85)
	var n_on := {}   # a road shared by several routes: each one beside the other
	for r in arc.A.routes:
		var k := 0
		for i in r.stops.size():
			var key := _pair(r.stops[i], r.stops[(i + 1) % r.stops.size()])
			k = maxi(k, n_on.get(key, 0))
		for i in r.stops.size():
			var key := _pair(r.stops[i], r.stops[(i + 1) % r.stops.size()])
			n_on[key] = n_on.get(key, 0) + 1
		var col: Color = Arcade.ROUTE_C[r.col % Arcade.ROUTE_C.size()]
		if sel_route >= 0 and sel_route != r.id:
			col = Color(col, .45)
		var off := (k % 3) * 3.5 - (3.5 if k >= 3 else 0.0)
		for i in r.stops.size():
			var pts := _leg_pts(r.stops[i], r.stops[(i + 1) % r.stops.size()], off)
			if pts.size() > 1:
				draw_polyline(pts, dark, 6.0, true)
				draw_polyline(pts, col, 3.5 if sel_route == r.id else 3.0, true)
	# the route being drawn: its stops in order, the way to the town under the pointer dashed
	if draft.size():
		var c := Color("#ffffff")
		for i in range(1, draft.size()):
			var pts := _leg_pts(draft[i - 1], draft[i], 0.0)
			if pts.size() > 1:
				draw_polyline(pts, Color(0, 0, 0, .6), 6.0, true)
				draw_polyline(pts, c, 3.0, true)
		if draft_hover >= 0 and draft_hover != draft.back():
			var pts := _leg_pts(draft.back(), draft_hover, 0.0)
			if pts.size() > 1:
				for j in range(0, pts.size() - 1):
					if j % 2 == 0:
						draw_line(pts[j], pts[j + 1], Color(c, .8), 2.5, true)


static func _pair(a: int, b: int) -> String:
	return "%d:%d" % [mini(a, b), maxi(a, b)]


## a leg on the screen, moved off its road by off pixels (to its right in the direction a → b)
func _leg_pts(a: int, b: int, off: float) -> PackedVector2Array:
	var L := arc.leg(a, b)
	var out := PackedVector2Array()
	if L.is_empty():
		return out
	var step := maxi(1, L.p.size() / 160)   # long roads: every few points is enough on the screen
	for i in range(0, L.p.size(), step):
		var q: Variant = _P(L.p[i].x, L.p[i].y)
		if q != null:
			out.append(q)
	var e: Variant = _P(L.p[L.p.size() - 1].x, L.p[L.p.size() - 1].y)
	if e != null and (out.is_empty() or out[out.size() - 1] != e):
		out.append(e)
	if off != 0.0 and out.size() > 1:
		var o := PackedVector2Array()
		for i in out.size():
			var d: Vector2 = out[mini(i + 1, out.size() - 1)] - out[maxi(i - 1, 0)]
			var nrm := Vector2(-d.y, d.x).normalized() if d.length() > 1e-3 else Vector2.ZERO
			o.append(out[i] + nrm * off * (1 if a < b else -1))
		out = o
	return out


# ---------------------------------------------------------------- towns, hubs, vehicles
func _draw_top() -> void:
	var f := Ui.font("mono", 700)
	var ink := Color("#06121b")
	var R := get_rect().grow(30)
	# the towns of the country not in the network yet: grey dots
	for pid in arc.A.pool:
		var q: Variant = _pt(pid)
		if q != null and R.has_point(q):
			draw_circle(q, 3.0, Color(.55, .6, .66, .55), true, -1.0, true)
	# the vehicles under the towns' markers: they stop on them
	for v in arc.A.veh:
		var r: Variant = arc.route(v.rid)
		if r == null:
			continue
		var w := arc.veh_pos(v)
		var q: Variant = _P(w.x, w.y)
		if q == null or not R.has_point(q):
			continue
		var col: Color = Arcade.ROUTE_C[r.col % Arcade.ROUTE_C.size()]
		var rad := 5.5 if v.t == "rtrain" else (4.8 if v.t == "truck" else 4.0)
		draw_circle(q, rad + 1.6, ink, true, -1.0, true)
		draw_circle(q, rad, col, true, -1.0, true)
		var fill: float = float(v.load.size()) / Arcade.VT[v.t].cap
		if fill > 0:
			draw_arc(q, rad + 3.2, -PI / 2, -PI / 2 + TAU * fill, 24, Color.WHITE, 1.6, true)
	for pid in arc.A.towns:
		var q: Variant = _pt(pid)
		if q == null or not R.has_point(q):
			continue
		var L := arc.level(pid)
		var lc: Color = Arcade.LVL_C[L.l]
		hits.append({"pid": pid, "p": q})
		if arc.is_hub(pid):
			var s: float = 9.0 + arc.A.hubs[pid].lvl
			var rc := Rect2(q - Vector2(s, s), Vector2(s, s) * 2)
			draw_rect(rc.grow(2), ink)
			draw_rect(rc, lc)
			Icons.draw(self, "building", rc.position.x + s * .3, q.y, s * 1.4, ink, 2.0)
			# the warehouse: how full
			var fill := clampf(float(arc.hub_store(pid)) / arc.hub_lv(pid).cap, 0, 1.4)
			var bw: float = s * 2
			var br := Rect2(Vector2(q.x - s, q.y + s + 4), Vector2(bw, 4))
			draw_rect(br.grow(1), ink)
			draw_rect(Rect2(br.position, Vector2(bw * minf(1, fill), 4)), Arcade.LVL_C[3] if fill > 1 else Color.WHITE)
		else:
			draw_circle(q, 9.0, ink, true, -1.0, true)
			draw_circle(q, 7.0, lc, true, -1.0, true)
			draw_circle(q, 3.0, ink, true, -1.0, true)
		if pid == hover or draft.has(pid) or pid == draft_hover:
			draw_arc(q, 15.0, 0, TAU, 40, Color.WHITE, 2.0, true)
		if draft.has(pid):   # the order of the stops in the route being drawn
			var t := str(draft.find(pid) + 1)
			var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			draw_circle(q + Vector2(14, -14), 8.0, Color.WHITE, true, -1.0, true)
			draw_string(f, q + Vector2(14 - tw / 2, -10), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink)
		# the orders waiting here: a count above
		var n: int = arc.waiting(pid).size()
		if n > 0:
			var t := str(n)
			var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			var b := Rect2(q + Vector2(-tw / 2 - 5, -30), Vector2(tw + 10, 16))
			draw_rect(b.grow(1), ink)
			draw_rect(b, lc)
			draw_string(f, Vector2(b.position.x + 5, b.position.y + 12), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink)


## the town in play under a point of the screen, or -1
func town_at(mp: Vector2, r: float = 16.0) -> int:
	var best := -1
	var bd := r
	for h in hits:
		var d: float = h.p.distance_to(mp)
		if d < bd:
			bd = d
			best = h.pid
	return best
