class_name FrontLayer
extends Control
## «Фронт» on the map, over the cells the shader draws, in three passes:
##   light (added to what is under it): the cells where armies stand and where they pour (glowing in their
##     state's colour, the more units the brighter), the armies on their way — streams of light from cell middle
##     to cell middle with pulses running along them and a bright head, the glow round the crystals and round
##     the plates of numbers, the flashes of strikes;
##   solid: the walls (curtains of light on the sides of cells — full at the foot, fading upwards), the crystals
##     (pyramids lying on the land, the great one bigger), the plates (in their state's colour), the picked cell
##     or army and where it would go, the ghost of a crystal being grown, the side of a cell under the pointer
##     while walls are raised;
##   shine (added again): the light of the crystals over their faces, the cores of the streams' heads.
## Only what is on the screen is drawn; the numbers of the cells are left out while the cells are small.

const F_MONO_B := preload("res://assets/fonts/JetBrainsMono-Bold.ttf")
const INK := Color(6 / 255.0, 14 / 255.0, 22 / 255.0)
const WALL_H := .13          # world units: how high a wall of light rises

var camera: MapCamera
var fr: Front = null
var dpr := 1.0
var sel := -1                # the picked cell
var sel_g := -1              # the picked army (its id)
var aim: Variant = null      # where it would go (world x, z)
var aim_ok := false
var ghost := -1              # growing a crystal: the cell
var ghost_ok := false
var wall_e := -1             # raising walls: the side of a cell under the pointer
var wall_ok := false

var _glow: Texture2D         # a soft round spot of light
var _light: Pass
var _solid: Pass
var _shine: Pass
var _vr := Rect2()           # the screen and a margin round it
var _now := 0.0
var _al := 0.0
var _cell_px := 0.0          # a cell's size on the screen (px)
var _pyr: Array = []         # the crystals on the screen: [screen point, cell, state, great]
var _plates: Array = []      # [rect, text, colour]
var _lit: Dictionary = {}    # cell → [state, how bright]
var _tw := {}                # a text's width (the plates)


## a pass of drawing with its own blending
class Pass extends Control:
	var fn: Callable

	func _draw() -> void:
		fn.call(self)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, .25, .6, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, .55), Color(1, 1, 1, .14), Color(1, 1, 1, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(.5, .5)
	gt.fill_to = Vector2(1, .5)
	gt.width = 128
	gt.height = 128
	_glow = gt
	_light = _pass(_draw_light, true)
	_solid = _pass(_draw_solid, false)
	_shine = _pass(_draw_shine, true)


func _pass(fn: Callable, add: bool) -> Pass:
	var p := Pass.new()
	p.fn = fn
	p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if add:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		p.material = m
	add_child(p)
	return p


func _process(_delta: float) -> void:
	if fr == null or camera == null:
		if not _pyr.is_empty() or not _plates.is_empty() or not _lit.is_empty():
			_pyr = []
			_plates = []
			_lit = {}
			for p in [_light, _solid, _shine]:
				p.queue_redraw()
		return
	_prep()
	for p in [_light, _solid, _shine]:
		p.queue_redraw()


func _P(v: Vector2, y: float = 0.0) -> Variant:
	var w := Vector3(v.x, y, v.y)
	if camera.behind(w):
		return null
	return camera.proj(w)


## on the screen (with a margin), null: not
func _on(v: Vector2) -> Variant:
	var p: Variant = _P(v)
	return p if p != null and _vr.has_point(p) else null


func _zf() -> float:
	return clampf(9.0 / camera.dist, .6, 1.8)


# ================================================================ once a frame: what is on the screen
func _prep() -> void:
	_now = Time.get_ticks_msec() / 1000.0
	_al = fr.alpha()
	_vr = get_viewport_rect().grow(80 * dpr)
	_cell_px = fr.S / maxf(.0001, _px_unit(Vector2(camera.tx, camera.tz)))
	var nums := _cell_px >= 16.0 * dpr   # the numbers of the cells: only while the cells are big enough
	_pyr = []
	_plates = []
	_lit = {}
	var crys := {}
	for f in fr.F:
		if not f.alive:
			continue
		for c in f.cities:
			var k: int = c.t
			crys[k] = true
			var p: Variant = _on(fr.cen[k])
			if p != null:
				_pyr.append([p, k, f, bool(c.cap)])
	_pyr.sort_custom(func(a, b): return a[0].y < b[0].y)
	for k in fr.ucell:
		var n: float = fr.u[k]
		if n < .5 or fr.own[k] < 0 or crys.has(k):
			continue
		var p: Variant = _on(fr.cen[k])
		if p == null:
			continue
		_lit[k] = [fr.own[k], .12 + .3 * clampf(n / 100.0, 0, 1)]
		if nums:
			_plate(p, str(int(round(n))), fr.F[fr.own[k]].col, true)
	for G in fr.groups:
		var d: int = G.dst
		if _on(fr.cen[d]) != null:
			var b: float = _lit[d][1] if _lit.has(d) else 0.0
			_lit[d] = [int(G.f), maxf(b, .2 + .12 * sin(_now * 5.0 + float(G.id)))]
		var h: Variant = _on(fr.head(G, _al))
		if h != null:
			_plate((h as Vector2) + Vector2(10 * dpr, -8 * dpr), str(int(round(float(G.n)))), fr.F[int(G.f)].col, false)
	for e in _pyr:
		var k: int = e[1]
		var hs: float = fr.S * (.46 if e[3] else .33)
		var low: Variant = _P(fr.cen[k] + Vector2(0, hs))
		var y: float = (low as Vector2).y if low != null else (e[0] as Vector2).y
		_plate(Vector2(e[0].x, maxf(e[0].y, y) + (10.0 if e[3] else 8.0) * dpr), str(int(fr.u[k])), e[2].col, true)


## a plate of numbers: centred on p (mid), or its left bottom at p
func _plate(p: Vector2, t: String, col: Color, mid: bool) -> void:
	var fs := int(11 * dpr)
	if not _tw.has(t):
		if _tw.size() > 600:
			_tw.clear()
		_tw[t] = F_MONO_B.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var sz := Vector2(float(_tw[t]) + 10 * dpr, fs + 6 * dpr)
	var o: Vector2 = p - sz * .5 if mid else p - Vector2(0, sz.y)
	_plates.append([Rect2(o.round(), sz), t, col])


# ================================================================ the light
func _draw_light(cv: CanvasItem) -> void:
	if fr == null or camera == null:
		return
	var zf := _zf()
	# the cells where armies stand, where they pour
	for k in _lit:
		var col: Color = fr.F[int(_lit[k][0])].col
		var a: float = _lit[k][1]
		var pts := _cell_poly(k)
		if pts.is_empty():
			continue
		cv.draw_colored_polygon(pts, Color(col, a))
		pts.append(pts[0])
		cv.draw_polyline(pts, Color(col.lightened(.3), minf(1.0, a * 1.6)), 1.5 * dpr, true)
	# the glow round the crystals (on the land under them)
	for e in _pyr:
		var col: Color = e[2].col
		var r := _cell_px * (1.6 if e[3] else 1.15) * (1.0 + .06 * sin(_now * 2.2 + float(e[1])))
		cv.draw_texture_rect(_glow, Rect2(e[0] - Vector2(r, r * .8), Vector2(r * 2, r * 1.6)), false, Color(col, .55 if e[3] else .4))
	# the streams
	var wk := clampf(_cell_px / (40.0 * dpr), .5, 1.6)
	for G in fr.groups:
		var col: Color = fr.F[int(G.f)].col
		var s := lerpf(float(G.ps), float(G.s), _al)
		var tl := minf(lerpf(float(G.ptl), float(G.tl), _al), s)
		var line := _stream(G, tl, s)
		if line.is_empty():
			continue
		var lc := col.lightened(.35)
		if line.size() >= 2:
			cv.draw_polyline(line, Color(col, .16), 16.0 * dpr * wk, true)
			cv.draw_polyline(line, Color(col, .3), 8.0 * dpr * wk, true)
			cv.draw_polyline(line, Color(lc, .75), 3.2 * dpr * wk, true)
			cv.draw_polyline(line, Color(1, 1, 1, .55), 1.2 * dpr * wk, true)
			# pulses running along it, towards the head
			var L := s - tl
			var step := .07
			for i in int(L / step) + 1:
				var d := tl + fmod(_now * .45 + i * step, maxf(step, L + .0001))
				var q: Variant = _P(fr.at(G, d))
				if q != null:
					var r := 7.0 * dpr * wk
					cv.draw_texture_rect(_glow, Rect2(q - Vector2(r, r), Vector2(r, r) * 2), false, Color(lc, .55))
		var h: Vector2 = line[line.size() - 1]
		var r := (22.0 if int(G.fight) < 0 else 26.0 + 6.0 * sin(_now * 30.0)) * dpr * wk
		cv.draw_texture_rect(_glow, Rect2(h - Vector2(r, r), Vector2(r, r) * 2), false, Color(col.lightened(.2), .95))
	# the flashes: a glow where an army strikes, a ring and a bigger glow where a cell was taken
	for e in fr.fx:
		var a := clampf((fr.t + _al * Front.TICK - float(e.t)) / (.6 if e.big else .35), 0, 1)
		if a >= 1:
			continue
		var p: Variant = _on(e.p)
		if p == null:
			continue
		var col: Color = fr.F[int(e.f)].col.lightened(.4)
		if e.big:
			var rr := (6.0 + 22.0 * a) * dpr * zf
			cv.draw_arc(p, rr, 0, TAU, 32, Color(col, 1.0 - a), 2.4 * dpr, true)
			cv.draw_texture_rect(_glow, Rect2(p - Vector2(rr, rr), Vector2(rr, rr) * 2), false, Color(col, .6 * (1.0 - a)))
		else:
			var rr := (4.0 + 10.0 * a) * dpr * zf
			cv.draw_texture_rect(_glow, Rect2(p - Vector2(rr, rr), Vector2(rr, rr) * 2), false, Color(col, .7 * (1.0 - a)))
	# the glow round the plates
	for e in _plates:
		var r: Rect2 = e[0]
		var m := r.size.y
		cv.draw_texture_rect(_glow, r.grow_individual(m * .8, m * .9, m * .8, m * .9), false, Color(e[2], .6))


## a stream on the screen: from its tail to its head through the middles of the cells between
func _stream(G: Dictionary, tl: float, s: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var cum: PackedFloat32Array = G.cum
	var pts: PackedVector2Array = G.pts
	var a: Variant = _P(fr.at(G, tl))
	if a != null:
		out.append(a)
	for i in cum.size():
		if cum[i] > tl and cum[i] < s:
			var p: Variant = _P(pts[i])
			if p != null:
				out.append(p)
	var b: Variant = _P(fr.at(G, s))
	if b != null:
		out.append(b)
	return out


# ================================================================ the solid things
func _draw_solid(cv: CanvasItem) -> void:
	if fr == null or camera == null:
		return
	# the walls of light
	for e in fr.walls:
		var w: Dictionary = fr.walls[e]
		_wall(cv, e, fr.F[int(w.f)].col, clampf((float(w.end) - fr.t) / 8.0, .35, 1.0))
	if wall_e >= 0:
		_wall(cv, wall_e, Color("#59c27a") if wall_ok else Color("#f0625f"), .9)
	# the picked army: its way ahead
	var from: Variant = null
	if sel_g >= 0:
		var G: Variant = fr.group(sel_g)
		if G != null:
			from = fr.head(G, _al)
			var cum: PackedFloat32Array = G.cum
			var line := _stream(G, lerpf(float(G.ps), float(G.s), _al), cum[cum.size() - 1] + .001)
			for i in line.size() - 1:
				cv.draw_dashed_line(line[i], line[i + 1], Color(1, 1, 1, .8), 1.6 * dpr, 6 * dpr, true, true)
			var hp: Variant = _P(from)
			if hp != null:
				cv.draw_arc(hp, 11 * dpr, 0, TAU, 32, Color.WHITE, 2.0 * dpr, true)
	# the picked cell and where it would go
	if sel >= 0:
		_cell_mark(cv, sel, Color(1, 1, 1, .12), Color(1, 1, 1, .95), 2.2 * dpr)
		from = fr.cen[sel]
	if from != null and aim != null:
		var a: Variant = _P(from)
		var b: Variant = _P(aim)
		if a != null and b != null:
			var c := Color.WHITE if aim_ok else Color("#f0625f")
			cv.draw_dashed_line(a, b, Color(c, .85), 2.0 * dpr, 8 * dpr, true, true)
			var ak := fr.sq_at(aim.x, aim.y)
			if ak >= 0:
				_cell_mark(cv, ak, Color(c, .12), Color(c, .9), 1.6 * dpr)
	# the crystals, the farther first
	for e in _pyr:
		var hs: float = fr.S * (.46 if e[3] else .33)
		_pyramid(cv, fr.cen[int(e[1])], hs, hs * (2.5 if e[3] else 2.1), e[2].col, e[3])
	# the plates: in their state's colour
	var fs := int(11 * dpr)
	for e in _plates:
		var r: Rect2 = e[0]
		var col: Color = e[2]
		cv.draw_rect(r, col.darkened(.12), true)
		cv.draw_rect(r, col.lightened(.5), false, 1.2 * dpr)
		var tp := r.position + Vector2(5 * dpr, r.size.y * .5 + fs * .36)
		cv.draw_string_outline(F_MONO_B, tp, e[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(3 * dpr), Color(INK, .55))
		cv.draw_string(F_MONO_B, tp, e[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	# growing a crystal
	if ghost >= 0:
		var c := Color("#59c27a") if ghost_ok else Color("#f0625f")
		_cell_mark(cv, ghost, Color(c, .3), c, 2.0 * dpr)
		var p: Variant = _P(fr.cen[ghost])
		if p != null:
			cv.draw_arc(p, Front.CITY_GAP / maxf(.001, _px_unit(fr.cen[ghost])), 0, TAU, 64, Color(c, .4), 1.2 * dpr, true)


# ================================================================ the shine
func _draw_shine(cv: CanvasItem) -> void:
	if fr == null or camera == null:
		return
	# the crystals' own light over their faces, brightest round the top
	for e in _pyr:
		var hs: float = fr.S * (.46 if e[3] else .33)
		var top: Variant = _P(fr.cen[int(e[1])], hs * (2.5 if e[3] else 2.1))
		if top == null:
			continue
		var p: Vector2 = (e[0] as Vector2).lerp(top, .45)
		var gl := .5 + .5 * sin(_now * 2.2 + float(e[1]) * .37)
		var col: Color = e[2].col.lightened(.45)
		var r := _cell_px * (.55 if e[3] else .42)
		cv.draw_texture_rect(_glow, Rect2(p - Vector2(r, r * 1.2), Vector2(r * 2, r * 2.4)), false, Color(col, .3 + .15 * gl))
		var t := r * .45
		cv.draw_texture_rect(_glow, Rect2(top - Vector2(t, t), Vector2(t, t) * 2), false, Color(1, 1, 1, .55 + .3 * gl))
	# the heads of the streams: a white core
	var wk := clampf(_cell_px / (40.0 * dpr), .5, 1.6)
	for G in fr.groups:
		var h: Variant = _on(fr.head(G, _al))
		if h != null:
			var r := 6.0 * dpr * wk
			cv.draw_texture_rect(_glow, Rect2(h - Vector2(r, r), Vector2(r, r) * 2), false, Color(1, 1, 1, .9))


# ================================================================ the pieces
## a cell's four corners on the screen (empty if one is behind the camera)
func _cell_poly(k: int) -> PackedVector2Array:
	var i := k % fr.sw
	var j := k / fr.sw
	var out := PackedVector2Array()
	for c in [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]:
		var p: Variant = _P(Vector2(fr.x0 + c.x * fr.S, fr.z0 + c.y * fr.S))
		if p == null:
			return PackedVector2Array()
		out.append(p)
	return out


func _cell_mark(cv: CanvasItem, k: int, fill: Color, line: Color, w: float) -> void:
	var pts := _cell_poly(k)
	if pts.is_empty():
		return
	if fill.a > 0:
		cv.draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	cv.draw_polyline(pts, line, w, true)


## a wall of light on the side of a cell: a curtain rising from it, its colour full at the foot and thinning
## upwards, a bright line along the foot, a band of light running up it
func _wall(cv: CanvasItem, e: int, col: Color, k: float) -> void:
	var ends := fr.edge_ends(e)
	var a0: Variant = _on(ends[0])
	var b0: Variant = _on(ends[1])
	var a1: Variant = _P(ends[0], WALL_H)
	var b1: Variant = _P(ends[1], WALL_H)
	if a0 == null or b0 == null or a1 == null or b1 == null:
		return
	var c := col.lightened(.3)
	var am: Vector2 = a0.lerp(a1, .4)
	var bm: Vector2 = b0.lerp(b1, .4)
	cv.draw_polygon(PackedVector2Array([a0, b0, bm, am]), PackedColorArray([Color(c, .97 * k), Color(c, .97 * k), Color(c, .68 * k), Color(c, .68 * k)]))
	cv.draw_polygon(PackedVector2Array([am, bm, b1, a1]), PackedColorArray([Color(c, .68 * k), Color(c, .68 * k), Color(c, .18 * k), Color(c, .18 * k)]))
	var h := fmod(_now * .7 + float(e % 97) * .13, 1.0)
	cv.draw_line(a0.lerp(a1, h), b0.lerp(b1, h), Color(1, 1, 1, .5 * (1.0 - h) * k), 1.2 * dpr, true)
	cv.draw_line(a0, b0, Color(c.lightened(.55), k), 2.4 * dpr, true)


## world units per screen pixel round a point
func _px_unit(v: Vector2) -> float:
	var a: Variant = _P(v)
	var b: Variant = _P(v + Vector2(.1, 0))
	if a == null or b == null:
		return 1.0
	return .1 / maxf(.001, (b - a).length())


## a crystal: a pyramid lying on the land — its base a square round the cell's middle, its top above it; the
## faces turned to the camera, each lit by its own slope; a dark outline (its glow: the passes of light)
func _pyramid(cv: CanvasItem, c: Vector2, hs: float, h: float, col: Color, big: bool) -> void:
	var base := [Vector3(c.x - hs, 0, c.y - hs), Vector3(c.x + hs, 0, c.y - hs), Vector3(c.x + hs, 0, c.y + hs), Vector3(c.x - hs, 0, c.y + hs)]
	var top := Vector3(c.x, h, c.y)
	for w in base + [top]:
		if camera.behind(w):
			return
	var B := []
	for w in base:
		B.append(camera.proj(w))
	var T: Vector2 = camera.proj(top)
	var eye := camera.eye()
	var L := Vector3(-.45, .8, -.4).normalized()
	var sil := Geometry2D.convex_hull(PackedVector2Array(B + [T]))   # closed: its first point again at the end
	if sil.size() >= 4:
		cv.draw_colored_polygon(sil.slice(0, sil.size() - 1), INK)
	for i in 4:
		var a: Vector3 = base[i]
		var b: Vector3 = base[(i + 1) % 4]
		var n := (b - a).cross(top - a).normalized()
		var m := (a + b + top) / 3.0
		if n.dot(Vector3(m.x - c.x, 0, m.z - c.y)) < 0:   # outward
			n = -n
		if n.dot(eye - m) <= 0:
			continue
		var lum := clampf(.3 + .8 * maxf(0.0, n.dot(L)), 0, 1)
		cv.draw_colored_polygon(PackedVector2Array([B[i], B[(i + 1) % 4], T]), col.darkened(.35).lerp(col.lightened(.55), lum))
		cv.draw_line(B[i], T, Color(col.lightened(.7), .9), 1.0 * dpr, true)
		cv.draw_line(B[(i + 1) % 4], T, Color(col.lightened(.7), .9), 1.0 * dpr, true)
	cv.draw_polyline(sil, INK, 2.0 * dpr, true)
	if big:
		cv.draw_polyline(sil, Color(col.lightened(.7), .9), 1.0 * dpr, true)
