class_name FrontLayer
extends Control
## «Фронт» on the map, over the cells the shader draws, in three passes:
##   light (added to what is under it): the cells where armies stand and where they pour (glowing in their
##     state's colour, the more units the brighter), the armies on their way — streams of light from cell middle
##     to cell middle (their turns rounded, their tails fading out) with pulses running along them and a bright
##     head, the crystals — pillars of light rising from their cells, wide at the foot and narrowing upwards,
##     pulsing (the small ones a little smaller), the glow round the plates of numbers, the flashes of strikes;
##   solid: the walls (curtains of light on the sides of cells — full at the foot, fading upwards), the plates
##     (in their state's colour), the picked cell or army and where it would go, the ghost of a crystal being
##     grown, the side of a cell under the pointer while walls are raised;
##   shine (added again): the white cores of the pillars and of the streams' heads.
## Only what is on the screen is drawn; the numbers of the cells are left out while the cells are small.

const F_MONO_B := preload("res://assets/fonts/JetBrainsMono-Bold.ttf")
const INK := Color(6 / 255.0, 14 / 255.0, 22 / 255.0)
const PEACE_COL := Color("#9fc4ff")   # the walls of the truce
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
var _ray: Texture2D          # a soft ray of light: brightest along its middle and at its foot, gone at the sides and the top
var _light: Pass
var _solid: Pass
var _shine: Pass
var _vr := Rect2()           # the screen and a margin round it
var _now := 0.0
var _al := 0.0
var _cell_px := 0.0          # a cell's size on the screen (px)
var _pyr: Array = []         # the crystals on the screen: [screen point of the foot, cell, state, great]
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
	var im := Image.create(64, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		var v := float(y) / 127.0   # 0 the top, 1 the foot
		var fade := pow(v, 1.25) * smoothstep(1.0, .8, v)   # fading in at the foot too: no edge there
		for x in 64:
			var u := (float(x) + .5) / 64.0 - .5
			var h := exp(-pow(u / .3, 2.0)) * .6 + exp(-pow(u / .09, 2.0)) * .4
			im.set_pixel(x, y, Color(1, 1, 1, clampf(h * fade, 0, 1)))
	_ray = ImageTexture.create_from_image(im)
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
		_plate((e[0] as Vector2) + Vector2(0, (14.0 if e[3] else 11.0) * dpr), str(int(fr.u[int(e[1])])), e[2].col, true)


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
	# the crystals: pillars of light
	for e in _pyr:
		_pillar(cv, e, false)
	# the streams
	var wk := clampf(_cell_px / (40.0 * dpr), .5, 1.6)
	for G in fr.groups:
		var col: Color = fr.F[int(G.f)].col
		var s := lerpf(float(G.ps), float(G.s), _al)
		var tl := minf(lerpf(float(G.ptl), float(G.tl), _al), s)
		var line := _beam(G, tl, s)
		if line.is_empty():
			continue
		var lc := col.lightened(.35)
		if line.size() >= 2:
			var m := line.size()
			for w in [[16.0, col, .16], [8.0, col, .3], [3.2, lc, .75], [1.2, Color.WHITE, .55]]:
				var cs := PackedColorArray()
				cs.resize(m)
				for i in m:   # the tail fades out
					var f := float(i) / (m - 1)
					cs[i] = Color(w[1], float(w[2]) * f * f * (3.0 - 2.0 * f))
				cv.draw_polyline_colors(line, cs, float(w[0]) * dpr * wk, true)
			# pulses running along it, towards the head, fading in from the tail
			var L := s - tl
			var step := .07
			for i in int(L / step) + 1:
				var x := fmod(_now * .45 + i * step, maxf(step, L + .0001))
				var q: Variant = _P(fr.at(G, tl + x))
				if q != null:
					var r := 7.0 * dpr * wk
					cv.draw_texture_rect(_glow, Rect2(q - Vector2(r, r), Vector2(r, r) * 2), false, Color(lc, .55 * clampf(x / maxf(.001, L), 0, 1)))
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


## a stream for drawing: points close along it from its tail to its head, its turns rounded (on the screen)
func _beam(G: Dictionary, tl: float, s: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var L := s - tl
	var n := clampi(int(L / .02), 1, 80)
	for i in n + 1:
		var p: Variant = _P(fr.at(G, tl + L * float(i) / n))
		if p != null:
			out.append(p)
	for it in 2:   # corners cut twice: the turns rounded, the ends kept
		if out.size() < 3:
			break
		var o := PackedVector2Array([out[0]])
		for i in out.size() - 1:
			o.append(out[i].lerp(out[i + 1], .25))
			o.append(out[i].lerp(out[i + 1], .75))
		o.append(out[out.size() - 1])
		out = o
	return out


## a crystal: a ray of light rising from its cell — as wide as the cell at its foot, narrowing upwards, soft at
## its sides and fading to nothing at the top, its light pulsing and a band of light running up it; the cell
## under it glowing. core: its white middle (the shine pass)
func _pillar(cv: CanvasItem, e: Array, core: bool) -> void:
	var big: bool = e[3]
	var k: int = e[1]
	var c: Vector2 = fr.cen[k]
	var B: Vector2 = e[0]
	var pxu := maxf(.0001, _px_unit(c))
	var T: Vector2 = B - Vector2(0, fr.S * (3.0 if big else 2.3) / pxu)   # upright on the screen
	var col: Color = e[2].col
	var ph := float(k) * .37
	var pu := .5 + .5 * sin(_now * 3.0 + ph)
	var wb := fr.S * .5 / pxu * (1.0 if big else .8)   # half its width at the foot: the cell's
	var wt := wb * .18
	if core:
		_ray_quad(cv, B, T, wb * .45, wt * .3, Color(1, 1, 1, .55 + .3 * pu), 0.0, 1.0, 1.0, 1.0)
		var cr := wb * .5
		cv.draw_texture_rect(_glow, Rect2(B - Vector2(cr, cr * .5), Vector2(cr * 2, cr)), false, Color(1, 1, 1, .35 + .2 * pu))
		return
	var pts := _cell_poly(k)
	if not pts.is_empty():
		cv.draw_colored_polygon(pts, Color(col, .12 + .1 * pu))
	var gr := wb * 1.05   # a soft spot of light at its foot
	cv.draw_texture_rect(_glow, Rect2(B - Vector2(gr, gr * .55), Vector2(gr * 2, gr * 1.1)), false, Color(col.lightened(.2), .55 + .25 * pu))
	_ray_quad(cv, B, T, wb, wt, Color(col.lightened(.15), .75 + .25 * pu), 0.0, 1.0, 1.0, 1.0)
	# a band of light running up it, soft above and below
	var h := fmod(_now * .6 + ph, 1.0)
	var bw := .12
	var a := .6 * (1.0 - h)
	_ray_quad(cv, B, T, wb, wt, Color(col.lightened(.55), a), maxf(0.0, h - bw), h, 0.0, 1.0)
	_ray_quad(cv, B, T, wb, wt, Color(col.lightened(.55), a), h, minf(1.0, h + bw), 1.0, 0.0)


## a ray of light from B (its foot, half width w0) to T (its top, half width w1), from f0 to f1 of its height;
## k0, k1: its brightness there (a band); in slices, so the texture does not bend
func _ray_quad(cv: CanvasItem, B: Vector2, T: Vector2, w0: float, w1: float, col: Color, f0: float, f1: float, k0: float, k1: float) -> void:
	var d := (T - B).normalized()
	var nn := Vector2(-d.y, d.x)
	var n := maxi(2, int(ceil((f1 - f0) * 14.0)))
	for i in n:
		var a := lerpf(f0, f1, float(i) / n)
		var b := lerpf(f0, f1, float(i + 1) / n)
		var pa := B.lerp(T, a)
		var pb := B.lerp(T, b)
		var qa := lerpf(w0, w1, a)
		var qb := lerpf(w0, w1, b)
		var ca := Color(col, col.a * lerpf(k0, k1, float(i) / n))
		var cb := Color(col, col.a * lerpf(k0, k1, float(i + 1) / n))
		cv.draw_polygon(PackedVector2Array([pa - nn * qa, pa + nn * qa, pb + nn * qb, pb - nn * qb]),
			PackedColorArray([ca, ca, cb, cb]),
			PackedVector2Array([Vector2(0, 1.0 - a), Vector2(1, 1.0 - a), Vector2(1, 1.0 - b), Vector2(0, 1.0 - b)]), _ray)


# ================================================================ the solid things
func _draw_solid(cv: CanvasItem) -> void:
	if fr == null or camera == null:
		return
	# the walls of light: the truce's on every border, fading at its end; the states'
	if fr.peace():
		var pk := clampf(fr.peace_left() / 2.0, 0.0, 1.0) * clampf(fr.t * 2.0, .2, 1.0)
		for e in fr.peace_e:
			_wall(cv, e, PEACE_COL, pk)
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
	# the crystals: the white middles of their pillars
	for e in _pyr:
		_pillar(cv, e, true)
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
	if a0 == null:
		return
	var b0: Variant = _on(ends[1])
	if b0 == null:
		return
	var a1: Variant = _P(ends[0], WALL_H)
	var b1: Variant = _P(ends[1], WALL_H)
	if a1 == null or b1 == null:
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
