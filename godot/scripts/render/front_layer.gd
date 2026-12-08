class_name FrontLayer
extends Control
## «Фронт» on the map, over the cells the shader draws: the walls (curtains of light on the sides of cells —
## bright at the foot, fading upwards), the units on their way (a small circle each, drawn between two steps of
## the war so they glide), the cells the player's units run to (lit), the crystals (the great one bigger) with
## the units in their cells, the picked cell and where its units would go; while a crystal is being grown — its
## ghost, green where it may stand; while walls are raised — the side under the pointer. All antialiased.

const F_MONO_B := preload("res://assets/fonts/JetBrainsMono-Bold.ttf")
const INK := Color(6 / 255.0, 14 / 255.0, 22 / 255.0)
const WALL_H := .13          # world units: how high a wall of light rises

var camera: MapCamera
var fr: Front = null
var dpr := 1.0
var sel := -1                # the picked cell
var aim: Variant = null      # where its units would go (world x, z)
var aim_ok := false
var ghost := -1              # growing a crystal: the cell
var ghost_ok := false
var wall_e := -1             # raising walls: the side of a cell under the pointer
var wall_ok := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if fr != null:
		queue_redraw()


func _P(v: Vector2, y: float = 0.0) -> Variant:
	var w := Vector3(v.x, y, v.y)
	if camera.behind(w):
		return null
	return camera.proj(w)


func _zf() -> float:
	return clampf(9.0 / camera.dist, .6, 1.8)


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


func _cell_mark(k: int, fill: Color, line: Color, w: float) -> void:
	var pts := _cell_poly(k)
	if pts.is_empty():
		return
	if fill.a > 0:
		draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	draw_polyline(pts, line, w, true)


func _draw() -> void:
	if fr == null or camera == null:
		return
	var zf := _zf()
	var now := Time.get_ticks_msec() / 1000.0
	var pulse := .5 + .5 * sin(now * 5.0)
	# the walls of light
	for e in fr.walls:
		var w: Dictionary = fr.walls[e]
		_wall(e, fr.F[int(w.f)].col, clampf((float(w.end) - fr.t) / 8.0, .2, 1.0), now)
	if wall_e >= 0:
		_wall(wall_e, Color("#59c27a") if wall_ok else Color("#f0625f"), .8, now)
	# the cells the player's units run to: lit
	var tg := {}
	for G in fr.groups:
		if G.f == fr.me:
			tg[int(G.dst)] = true
	for k in tg:
		var col: Color = fr.F[fr.me].col.lightened(.5)
		_cell_mark(k, Color(col, .18 + .14 * pulse), Color(col, .7 + .3 * pulse), 2.0 * dpr)
	# the picked cell and where its units would go
	if sel >= 0:
		_cell_mark(sel, Color(1, 1, 1, .14), Color(1, 1, 1, .95), 2.2 * dpr)
		if aim != null:
			var a: Variant = _P(fr.cen[sel])
			var b: Variant = _P(aim)
			if a != null and b != null:
				var c := Color.WHITE if aim_ok else Color("#f0625f")
				draw_dashed_line(a, b, Color(c, .85), 2.0 * dpr, 8 * dpr, true, true)
				var ak := fr.sq_at(aim.x, aim.y)
				if ak >= 0:
					_cell_mark(ak, Color(c, .12), Color(c, .9), 1.6 * dpr)
	# the units on their way: a circle each, a little bigger or smaller, lighter or darker, with a short tail of
	# light behind it (towards where it was a moment ago)
	var al := fr.alpha()
	var r := 2.3 * dpr * zf
	for G in fr.groups:
		var base: Color = fr.F[G.f].col
		var s: PackedFloat32Array = G.s
		var ps: PackedFloat32Array = G.ps
		var live: PackedByteArray = G.live
		var ph: PackedFloat32Array = G.ph
		for i in s.size():
			if live[i] == 0 or s[i] <= 0:
				continue
			var sd := lerpf(maxf(0.0, ps[i]), s[i], al)
			var p: Variant = _P(fr.gpos(G, sd, i))
			if p == null:
				continue
			var h := fmod(ph[i] * .613, 1.0)
			var col := base.lightened(.2 + .4 * h)
			var ri := r * (.75 + .5 * fmod(ph[i] * .291, 1.0))
			var tp: Variant = _P(fr.gpos(G, maxf(0.0, sd - .05), i))
			if tp != null and (tp as Vector2).distance_to(p) > 1.0:
				var mid: Vector2 = (tp as Vector2).lerp(p, .5)
				draw_line(tp, mid, Color(col, .12), ri * .9, true)
				draw_line(mid, p, Color(col, .4), ri * 1.3, true)
			draw_circle(p, ri * 2.2, Color(col, .12), true, -1.0, true)
			draw_circle(p, ri + 1.1 * dpr, Color(INK, .7), true, -1.0, true)
			draw_circle(p, ri, col, true, -1.0, true)
			draw_circle(p - Vector2(ri, ri) * .3, ri * .38, Color(1, 1, 1, .7), true, -1.0, true)
	# the flashes: a ring where a unit struck, a bigger burst of rays where a cell was taken
	for e in fr.fx:
		var a := clampf((fr.t + al * Front.TICK - float(e.t)) / (.6 if e.big else .35), 0, 1)
		if a >= 1:
			continue
		var p: Variant = _P(e.p)
		if p == null:
			continue
		var col: Color = fr.F[int(e.f)].col.lightened(.5)
		if e.big:
			var rr := (6.0 + 22.0 * a) * dpr * zf
			draw_arc(p, rr, 0, TAU, 32, Color(col, 1.0 - a), 2.2 * dpr, true)
			for k in 8:
				var d := Vector2.from_angle(k * TAU / 8 + float(e.t) * 3.0)
				draw_line(p + d * rr * .5, p + d * rr * 1.1, Color(1, 1, 1, .8 * (1.0 - a)), 1.4 * dpr, true)
		else:
			draw_arc(p, (2.0 + 9.0 * a) * dpr * zf, 0, TAU, 20, Color(col, .8 * (1.0 - a)), 1.3 * dpr, true)
	# the crystals, with the units in their cells
	for f in fr.F:
		if not f.alive:
			continue
		for c in f.cities:
			var k: int = c.t
			var p: Variant = _P(fr.cen[k])
			if p == null:
				continue
			var rr := (11.0 if c.cap else 6.5) * dpr * zf
			_crystal(p, rr, f.col, c.cap, now + float(k) * .37)
			var n := str(int(fr.u[k]))
			var fs := int(11 * dpr)
			var tw := F_MONO_B.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var tp: Vector2 = p + Vector2(-tw / 2, rr * 1.25 + fs + 3 * dpr)
			draw_string_outline(F_MONO_B, tp, n, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(4 * dpr), Color(INK, .9))
			draw_string(F_MONO_B, tp, n, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, .95))
	# growing a crystal
	if ghost >= 0:
		var c := Color("#59c27a") if ghost_ok else Color("#f0625f")
		_cell_mark(ghost, Color(c, .3), c, 2.0 * dpr)
		var p: Variant = _P(fr.cen[ghost])
		if p != null:
			draw_arc(p, Front.CITY_GAP / maxf(.001, _px_unit(fr.cen[ghost])), 0, TAU, 64, Color(c, .4), 1.2 * dpr, true)


## a wall of light on the side of a cell: a curtain rising from it, its colour full at the foot and gone at the
## top, a bright line along the foot, a faint band of light running up it
func _wall(e: int, col: Color, k: float, now: float) -> void:
	var ends := fr.edge_ends(e)
	var a0: Variant = _P(ends[0])
	var b0: Variant = _P(ends[1])
	var a1: Variant = _P(ends[0], WALL_H)
	var b1: Variant = _P(ends[1], WALL_H)
	if a0 == null or b0 == null or a1 == null or b1 == null:
		return
	var c := col.lightened(.35)
	var am: Vector2 = a0.lerp(a1, .35)
	var bm: Vector2 = b0.lerp(b1, .35)
	draw_polygon(PackedVector2Array([a0, b0, bm, am]), PackedColorArray([Color(c, .75 * k), Color(c, .75 * k), Color(c, .3 * k), Color(c, .3 * k)]))
	draw_polygon(PackedVector2Array([am, bm, b1, a1]), PackedColorArray([Color(c, .3 * k), Color(c, .3 * k), Color(c, 0), Color(c, 0)]))
	var h := fmod(now * .7 + float(e % 97) * .13, 1.0)
	draw_line(a0.lerp(a1, h), b0.lerp(b1, h), Color(1, 1, 1, .35 * (1.0 - h) * k), 1.0 * dpr, true)
	draw_line(a0, b0, Color(c.lightened(.5), k), 2.2 * dpr, true)


## world units per screen pixel round a point (for the ring of the gap between crystals)
func _px_unit(v: Vector2) -> float:
	var a: Variant = _P(v)
	var b: Variant = _P(v + Vector2(.1, 0))
	if a == null or b == null:
		return 1.0
	return .1 / maxf(.001, (b - a).length())


## a crystal: a soft pulsing glow, a diamond with a dark edge, four facets lit from the top left, a bright core;
## the great one with a light ring. Its outline drawn again antialiased, so its edges stay smooth
func _crystal(p: Vector2, r: float, col: Color, big: bool, ph: float) -> void:
	var gl := .5 + .5 * sin(ph * 2.2)
	for k in 3:
		draw_circle(p, r * (1.5 + .35 * k + .15 * gl), Color(col, .07 + .03 * gl), true, -1.0, true)
	var dia := func(o: float) -> PackedVector2Array:
		return PackedVector2Array([p + Vector2(0, -o * 1.25), p + Vector2(o, 0), p + Vector2(0, o * 1.25), p + Vector2(-o, 0), p + Vector2(0, -o * 1.25)])
	var outer: PackedVector2Array = dia.call(r + 3.0 * dpr)
	draw_colored_polygon(outer.slice(0, 4), INK)
	draw_polyline(outer, INK, 1.2 * dpr, true)
	if big:
		var ring: PackedVector2Array = dia.call(r + 1.6 * dpr)
		draw_colored_polygon(ring.slice(0, 4), Color(1, 1, 1, .92))
		draw_polyline(ring, Color(1, 1, 1, .92), 1.0 * dpr, true)
	var T := p + Vector2(0, -r * 1.25)
	var R := p + Vector2(r, 0)
	var B := p + Vector2(0, r * 1.25)
	var Lf := p + Vector2(-r, 0)
	var C := p + Vector2(-r * .12, -r * .15)
	draw_colored_polygon(PackedVector2Array([T, R, C]), col.lightened(.15))
	draw_colored_polygon(PackedVector2Array([T, C, Lf]), col.lightened(.45))
	draw_colored_polygon(PackedVector2Array([Lf, C, B]), col.darkened(.05))
	draw_colored_polygon(PackedVector2Array([C, R, B]), col.darkened(.35))
	for e in [[T, C, col.lightened(.3)], [R, C, col], [B, C, col.darkened(.2)], [Lf, C, col.lightened(.2)]]:
		draw_line(e[0], e[1], e[2], .8 * dpr, true)
	draw_polyline(PackedVector2Array([T, R, B, Lf, T]), col.lightened(.2), .9 * dpr, true)
	draw_circle(C, r * (.16 + .06 * gl), Color(1, 1, 1, .85), true, -1.0, true)
