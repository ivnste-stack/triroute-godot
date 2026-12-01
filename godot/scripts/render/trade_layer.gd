class_name TradeLayer
extends Control
## «Держава»: the world's trade on the map. The biggest flows of the last month (PolEcon's ec.pairs, seller →
## buyer) run as small dots along the real ways between the two countries: by road between neighbours whose
## capitals a road joins, by sea between their largest ports, by air between their airports otherwise. The more
## a pair trades, the more dots; the colours are the modes' own (as the vehicles').

const MAX_PAIRS := 36
const SPEED := {"road": 1.6, "rail": 2.2, "sea": 1.3, "air": 5.0}   # world units a game day: still on a pause, slow at ×1

var camera: MapCamera
var session: GameSession
var _lanes: Array = []      # [{p: PackedVector2Array, cum: PackedFloat32Array, len, mode, n, phase}]
var _key := ""
var _vkey := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


static var enabled := false   # off for now: the map of «Держава» without moving dots


func _on() -> bool:
	return enabled and session != null and session.sim != null and camera != null and session.sim.CO.has("pol") and session.sim.CO.pol.has("ec")


func _process(_d: float) -> void:
	if not _on():
		if not _lanes.is_empty():
			_lanes = []
			queue_redraw()
		return
	var ec: Dictionary = session.sim.CO.pol.ec
	var k := "%d|%d" % [int(session.sim.CO.pol.month), ec.get("pairs", {}).size()]
	if k != _key:
		_key = k
		_build()
	var vk := "%.5f|%s|%s" % [float(session.sim.day) + session.fraction(), camera.global_transform, size]
	if not _lanes.is_empty() and vk != _vkey:
		_vkey = vk
		queue_redraw()


## the ways of the month's biggest flows (a route is looked up once: the sim caches it)
func _build() -> void:
	_lanes = []
	var sim := session.sim
	var pairs: Dictionary = sim.CO.pol.ec.get("pairs", {})
	if pairs.is_empty():
		return
	var keys := pairs.keys()
	keys.sort_custom(func(a, b): return pairs[a] > pairs[b])
	# the world's biggest flows, and every country's two main partners (so trade shows everywhere)
	var pick := {}
	for k in keys.slice(0, MAX_PAIRS):
		pick[k] = true
	var per := {}
	for k in keys:
		var c: String = String(k).get_slice(":", 0)
		if int(per.get(c, 0)) < 2:
			per[c] = int(per.get(c, 0)) + 1
			pick[k] = true
	var top: float = pairs[keys[0]]
	var hubs := _hubs(sim)
	for key in pick:
		var ab: PackedStringArray = String(key).split(":")
		var a := int(ab[0])
		var b := int(ab[1])
		if sim.CO.pol.has("war") and PolWar.at_war(sim, a, b) != null:   # no trade across a front
			continue
		var r: Variant = null
		var mode := ""
		var ca: int = hubs[a].cap
		var cb: int = hubs[b].cap
		if ca >= 0 and cb >= 0 and sim.PL[ca].land == sim.PL[cb].land:   # one land: by road (or rail)
			if sim.PL[ca].rail and sim.PL[cb].rail and (a + b) % 3 == 0:
				r = sim.co_route("rail", ca, cb)
				mode = "rail"
			if r == null:
				r = sim.co_route("road", ca, cb)
				mode = "road"
		if r == null and hubs[a].port >= 0 and hubs[b].port >= 0:
			r = sim.co_route("sea", hubs[a].port, hubs[b].port)
			mode = "sea"
		if r == null and hubs[a].air >= 0 and hubs[b].air >= 0:
			r = sim.co_route("air", hubs[a].air, hubs[b].air)
			mode = "air"
		if r == null:
			continue
		var raw: PackedFloat32Array = r.p
		var pts := PackedVector2Array()
		var cum := PackedFloat32Array()
		var L := 0.0
		for i in range(0, raw.size(), 2):
			var q := Vector2(raw[i], raw[i + 1])
			if pts.size():
				L += q.distance_to(pts[pts.size() - 1])
			pts.append(q)
			cum.append(L)
		if L <= 0:
			continue
		var n := clampi(int(round(L / 1.2 * (.35 + .65 * sqrt(pairs[key] / top)))), 1, 12)   # dots by the way's length and the flow
		_lanes.append({"p": pts, "cum": cum, "len": L, "mode": mode, "n": n, "phase": float(hash(key) % 1000) / 1000.0})


## per state: its capital, its largest port and its largest airport (place ids, -1 none)
func _hubs(sim: Variant) -> Array:
	var out := []
	for c in sim.states.size():
		out.append({"cap": -1, "port": -1, "air": -1, "pp": -1.0, "pa": -1.0})
	for i in sim.PL.size():
		var p: Dictionary = sim.PL[i]
		var c: int = int(p.cid)
		if c < 0 or c >= out.size():
			continue
		var h: Dictionary = out[c]
		if p.type == "cap":
			h.cap = i
		if p.port != null and float(p.pop) > h.pp:
			h.pp = float(p.pop)
			h.port = i
		if p.air and float(p.pop) > h.pa:
			h.pa = float(p.pop)
			h.air = i
	return out


func _at(l: Dictionary, d: float) -> Vector2:
	var cum: PackedFloat32Array = l.cum
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:   # the segment holding d
		var mid := (lo + hi) / 2
		if cum[mid] <= d:
			lo = mid
		else:
			hi = mid
	var seg := cum[hi] - cum[lo]
	var t := 0.0 if seg <= 0 else (d - cum[lo]) / seg
	return l.p[lo].lerp(l.p[hi], t)


func _draw() -> void:
	if _lanes.is_empty() or not _on():
		return
	var now: float = float(session.sim.day) + session.fraction()   # the game's clock, not the wall's
	var r := clampf(28.0 / camera.dist, 2.2, 4.5)
	var zf := clampf(11.0 / camera.dist, 1, 1.8)
	var edge := Color(.02, .05, .08, .85)
	for l in _lanes:
		var col: Color = VehicleLayer.MODE_RGB.get(l.mode, Color.WHITE)
		var L: float = l.len
		var tail: bool = VehicleLayer.trails and (l.mode == "sea" or l.mode == "air")
		# the trail, as the company's ships and planes leave it: 9 steps behind, fading
		var step: float = (.08 if l.mode == "sea" else .12) * minf(1.0, camera.dist / 6.0 + .25) / 1.6
		for i in int(l.n):
			var f := fposmod(now * SPEED[l.mode] / L + l.phase + float(i) / l.n, 1.0)
			var d := f * L
			var q := _at(l, d)
			var w := Vector3(q.x, _alt(l, d), q.y)   # on the ground, as the roads and towns; planes on their arc
			if camera.behind(w):
				continue
			var sp: Vector2 = camera.proj(w)
			if sp.x < -60 or sp.y < -60 or sp.x > size.x + 60 or sp.y > size.y + 60:
				continue
			if tail and d > 0:
				var tp := PackedVector2Array([sp])
				var tc := PackedColorArray([Color(col, .75)])
				var n := 12   # along the way itself, through its bends
				var len_ := minf(d, 9.0 * step)
				for k in range(1, n + 1):
					var d2 := d - len_ * k / n
					var q2 := _at(l, d2)
					var w2 := Vector3(q2.x, _alt(l, d2), q2.y)
					if camera.behind(w2):
						break
					tp.append(camera.proj(w2))
					tc.append(Color(col, .75 * (1.0 - .9 * float(k) / n)))
				if tp.size() > 1:
					draw_polyline_colors(tp, tc, maxf(2.0, (2.4 if l.mode == "sea" else 1.8) * zf * .8), true)
			if l.mode == "air" and w.y > 0:   # its shadow on the ground under it
				var sh := Vector3(q.x, 0, q.y)
				if not camera.behind(sh):
					var c: Vector2 = camera.proj(sh)
					var pts := PackedVector2Array()
					for k in 12:
						var t := TAU * k / 12.0
						pts.append(c + Vector2(cos(t) * 3.0 * zf, sin(t) * 1.6 * zf))
					draw_colored_polygon(pts, Color(0, 0, 0, .35))
			draw_circle(sp, r + 1.2, edge, true, -1.0, true)
			draw_circle(sp, r, col, true, -1.0, true)


## a plane's height on its way: an arc over the flight, higher for a longer one (as the company's planes)
func _alt(l: Dictionary, d: float) -> float:
	if l.mode != "air":
		return 0.0
	var L: float = l.len
	return sin(PI * clampf(d / L, 0.0, 1.0)) * clampf(L * .22, .05, .9)
