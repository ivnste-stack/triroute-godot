class_name FrontLayer
extends Control
## «Фронт» on the map: the capitals (diamonds) and the cities (squares) in their state's colour, the waves on
## their way (the rest of the way faint, the head with its count), the triangle under the pointer, and while
## a city is being placed — its ghost, green where it may stand.

const F_MONO_B := preload("res://assets/fonts/JetBrainsMono-Bold.ttf")
const INK := Color(6 / 255.0, 14 / 255.0, 22 / 255.0)

var camera: MapCamera
var fr: Front = null
var dpr := 1.0
var hover := -1          # the triangle under the pointer
var ghost := -1          # placing a city: the triangle
var ghost_ok := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if fr != null:
		queue_redraw()


func _P(v: Vector2) -> Variant:
	var w := Vector3(v.x, 0, v.y)
	if camera.behind(w):
		return null
	return camera.proj(w)


func _draw() -> void:
	if fr == null or camera == null:
		return
	var zf := clampf(9.0 / camera.dist, .7, 1.6)
	# the triangle under the pointer
	if hover >= 0 and fr.own[hover] >= 0:
		_tri(hover, Color(1, 1, 1, .9), 1.5 * dpr)
	# the waves: the rest of the way, the head with its count
	for w in fr.waves:
		var col: Color = fr.F[w.f].col
		if not w.fill:
			var pts := PackedVector2Array()
			var h: Variant = _P(fr.wave_pos(w))
			if h != null:
				pts.append(h)
			for i in range(w.i, w.path.size(), 2):
				var q: Variant = _P(fr.cen[w.path[i]])
				if q != null:
					pts.append(q)
			var e: Variant = _P(fr.cen[w.tgt])
			if e != null:
				pts.append(e)
			if pts.size() >= 2:
				draw_polyline(pts, Color(col, .55), 2.0 * dpr, true)
		var t: Variant = _P(fr.cen[w.tgt])
		if t != null:   # where it goes: a ring
			draw_arc(t, 7 * dpr * zf, 0, TAU, 24, Color(col, .9), 1.6 * dpr, true)
		var p: Variant = _P(fr.wave_pos(w))
		if p == null:
			continue
		var r := 6.0 * dpr * zf
		draw_circle(p, r + 1.5 * dpr, INK)
		draw_circle(p, r, col)
		var s := str(int(w.n))
		var fs := int(11 * dpr)
		var sw := F_MONO_B.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var b := Rect2(p + Vector2(r + 3 * dpr, -fs * .75), Vector2(sw + 8 * dpr, fs * 1.4))
		draw_rect(b, Color(INK, .85))
		draw_string(F_MONO_B, b.position + Vector2(4 * dpr, fs * 1.05), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col.lightened(.3))
	# the cities and the capitals
	for f in fr.F:
		if not f.alive:
			continue
		var col: Color = f.col
		for c in f.cities:
			var p: Variant = _P(fr.cen[int(c)])
			if p != null:   # a square: dark, a light ring, the state's colour
				var s := 5.5 * dpr * zf
				for e in [[s + 3.0 * dpr, INK], [s + 1.6 * dpr, Color(1, 1, 1, .92)], [s, col.darkened(.15)]]:
					draw_rect(Rect2(p - Vector2(e[0], e[0]), Vector2(2 * e[0], 2 * e[0])), e[1])
		var cp: Variant = _P(fr.cen[int(f.cap)]) if int(f.cap) >= 0 else null
		if cp != null:
			_diamond(cp, 10.0 * dpr * zf, col, int(f.cid) == fr.me)
			if camera.dist < 30:
				var nm := String(f.name)
				var fs := int(11 * dpr)
				var sw := F_MONO_B.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var b := Rect2(cp + Vector2(-sw / 2 - 5 * dpr, 14 * dpr * zf), Vector2(sw + 10 * dpr, fs * 1.5))
				draw_rect(b, Color(INK, .85))
				draw_rect(b, col, false, 1.0 * dpr)
				draw_string(F_MONO_B, b.position + Vector2(5 * dpr, fs * 1.1), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col.lightened(.35))
	# placing a city
	if ghost >= 0:
		var p: Variant = _P(fr.cen[ghost])
		if p != null:
			var s := 7.0 * dpr * zf
			var c := Color("#59c27a") if ghost_ok else Color("#f0625f")
			draw_rect(Rect2(p - Vector2(s, s), Vector2(2 * s, 2 * s)), Color(c, .5))
			draw_rect(Rect2(p - Vector2(s, s), Vector2(2 * s, 2 * s)), c, false, 2 * dpr)
			draw_arc(p, Front.CITY_GAP / maxf(.001, _px_unit(fr.cen[ghost])), 0, TAU, 48, Color(c, .35), 1.2 * dpr, true)


## world units per screen pixel round a point (for the ring of the gap between cities)
func _px_unit(v: Vector2) -> float:
	var a: Variant = _P(v)
	var b: Variant = _P(v + Vector2(.1, 0))
	if a == null or b == null:
		return 1.0
	return .1 / maxf(.001, (b - a).length())


## a capital: a diamond — dark, a light ring, the state's colour; the player's with a white core
func _diamond(p: Vector2, r: float, col: Color, mine: bool) -> void:
	for e in [[r + 4.0 * dpr, INK], [r + 2.2 * dpr, Color(1, 1, 1, .95)], [r, col.darkened(.15)]] + ([[r * .38, Color.WHITE]] if mine else [[r * .38, INK]]):
		var o: float = e[0]
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -o), p + Vector2(o, 0), p + Vector2(0, o), p + Vector2(-o, 0)]), e[1])


## the outline of a lattice triangle
func _tri(x: int, col: Color, w: float) -> void:
	var cs := InfReg._corners(fr.sim.world_d, x)
	var pts := PackedVector2Array()
	for c in cs:
		var q: Variant = _P(InfReg._vxz(fr.sim.world_d, c))
		if q == null:
			return
		pts.append(q)
	pts.append(pts[0])
	draw_polyline(pts, col, w, true)
