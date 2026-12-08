class_name FrontLayer
extends Control
## «Фронт» on the map: the capitals (diamonds) and the cities (squares) with the units they hold, the troops
## (a token with their count, drawn between two steps of the war so they glide), the way of the player's
## troops, what is picked (a ring) and where it would go (a line to the pointer), and while a city is being
## placed — its ghost, green where it may stand. pick() finds the player's city or troop under the pointer.

const F_MONO_B := preload("res://assets/fonts/JetBrainsMono-Bold.ttf")
const INK := Color(6 / 255.0, 14 / 255.0, 22 / 255.0)

var camera: MapCamera
var fr: Front = null
var dpr := 1.0
var sel := {}            # {"k": "city", "i": the city's index} or {"k": "troop", "id": …}
var aim: Variant = null  # where the picked would go (world x, z)
var aim_ok := false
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


func _zf() -> float:
	return clampf(9.0 / camera.dist, .7, 1.5)


## the player's city or troop under a screen point: {"k": "city", "i"} / {"k": "troop", "id"}, or {}
func pick(mp: Vector2) -> Dictionary:
	if fr == null or camera == null:
		return {}
	var best := {}
	var bd := 16.0 * dpr * _zf()
	for q in fr.troops:
		if q.f != fr.me:
			continue
		var p: Variant = _P(fr.troop_pos(q))
		if p != null and (p as Vector2).distance_to(mp) < bd:
			bd = (p as Vector2).distance_to(mp)
			best = {"k": "troop", "id": q.id}
	var A: Dictionary = fr.F[fr.me]
	for i in A.cities.size():
		var p: Variant = _P(fr.cen[int(A.cities[i].t)])
		if p != null and (p as Vector2).distance_to(mp) < bd:
			bd = (p as Vector2).distance_to(mp)
			best = {"k": "city", "i": i}
	return best


## where the picked is now (world), null if gone
func sel_pos() -> Variant:
	if fr == null or sel.is_empty():
		return null
	if sel.k == "city":
		var A: Dictionary = fr.F[fr.me]
		return fr.cen[int(A.cities[sel.i].t)] if int(sel.i) < A.cities.size() else null
	var q: Variant = fr.troop(int(sel.id))
	return fr.troop_pos(q) if q != null else null


func _draw() -> void:
	if fr == null or camera == null:
		return
	var zf := _zf()
	var sp: Variant = sel_pos()
	# where the picked would go
	if sp != null and aim != null:
		var a: Variant = _P(sp)
		var b: Variant = _P(aim)
		if a != null and b != null:
			var c := Color("#ffffff") if aim_ok else Color("#f0625f")
			_dashed(a, b, Color(c, .85), 2.0 * dpr)
			draw_arc(b, 8 * dpr * zf, 0, TAU, 28, c, 2 * dpr, true)
	# the way of the player's troops, the rest of it faint
	for q in fr.troops:
		if q.f != fr.me or q.idle:
			continue
		var pts := PackedVector2Array()
		var h: Variant = _P(fr.troop_pos(q))
		if h != null:
			pts.append(h)
		for i in range(q.wi, q.path.size()):
			var p: Variant = _P(q.path[i])
			if p != null:
				pts.append(p)
		if pts.size() >= 2:
			var sl: bool = not sel.is_empty() and sel.k == "troop" and int(sel.id) == int(q.id)
			_dashed(pts[0], pts[1], Color(fr.F[q.f].col.lightened(.3), .8 if sl else .45), 1.6 * dpr)
			for i in range(1, pts.size() - 1):
				_dashed(pts[i], pts[i + 1], Color(fr.F[q.f].col.lightened(.3), .8 if sl else .45), 1.6 * dpr)
			draw_arc(pts[pts.size() - 1], 5 * dpr * zf, 0, TAU, 20, Color(fr.F[q.f].col.lightened(.3), .7), 1.4 * dpr, true)
	# the cities and the capitals, with the units they hold
	for f in fr.F:
		if not f.alive:
			continue
		var col: Color = f.col
		for i in f.cities.size():
			var c: Dictionary = f.cities[i]
			var p: Variant = _P(fr.cen[int(c.t)])
			if p == null:
				continue
			var picked: bool = int(f.cid) == fr.me and not sel.is_empty() and sel.k == "city" and int(sel.i) == i
			var r := (10.0 if c.cap else 6.5) * dpr * zf
			if picked:
				draw_arc(p, r + 9 * dpr, 0, TAU, 36, Color.WHITE, 2.4 * dpr, true)
			if c.cap:
				_diamond(p, r, col, int(f.cid) == fr.me)
			else:   # a square: dark, a light ring, the state's colour
				for e in [[r + 3.0 * dpr, INK], [r + 1.6 * dpr, Color(1, 1, 1, .92)], [r, col.darkened(.15)]]:
					draw_rect(Rect2(p - Vector2(e[0], e[0]), Vector2(2 * e[0], 2 * e[0])), e[1])
			_count(p + Vector2(0, r + 12 * dpr), int(c.n), col, false)
	# the troops: a token with their count
	for q in fr.troops:
		var p: Variant = _P(fr.troop_pos(q))
		if p == null:
			continue
		var col: Color = fr.F[q.f].col
		var picked: bool = q.f == fr.me and not sel.is_empty() and sel.k == "troop" and int(sel.id) == int(q.id)
		var b := _count(p, int(ceil(q.n)), col, true)
		if q.fight:   # in a fight: a pulsing red edge
			var k := .5 + .5 * sin(Time.get_ticks_msec() / 90.0)
			draw_rect(b.grow(2 * dpr), Color(1, .3, .25, .5 + .5 * k), false, 2 * dpr)
		if picked:
			draw_rect(b.grow(4 * dpr), Color.WHITE, false, 2.2 * dpr)
	# placing a city
	if ghost >= 0:
		var p: Variant = _P(fr.cen[ghost])
		if p != null:
			var s := 7.0 * dpr * zf
			var c := Color("#59c27a") if ghost_ok else Color("#f0625f")
			draw_rect(Rect2(p - Vector2(s, s), Vector2(2 * s, 2 * s)), Color(c, .5))
			draw_rect(Rect2(p - Vector2(s, s), Vector2(2 * s, 2 * s)), c, false, 2 * dpr)
			draw_arc(p, Front.CITY_GAP / maxf(.001, _px_unit(fr.cen[ghost])), 0, TAU, 48, Color(c, .35), 1.2 * dpr, true)


## a number on a plate: a troop's (filled with its state's colour) or a city's (dark, its colour round it)
func _count(p: Vector2, n: int, col: Color, troop: bool) -> Rect2:
	var s := str(n)
	var fs := int((12 if troop else 10) * dpr)
	var sw := F_MONO_B.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var h := fs * 1.45
	var b := Rect2(p - Vector2(sw / 2 + 6 * dpr, h / 2), Vector2(sw + 12 * dpr, h))
	draw_rect(b.grow(1.5 * dpr), INK)
	if troop:
		draw_rect(b, col)
		draw_string(F_MONO_B, b.position + Vector2(6 * dpr, h * .5 + fs * .36), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK)
	else:
		draw_rect(b, Color(INK, .9))
		draw_rect(b, col, false, 1.0 * dpr)
		draw_string(F_MONO_B, b.position + Vector2(6 * dpr, h * .5 + fs * .36), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col.lightened(.35))
	return b


func _dashed(a: Vector2, b: Vector2, c: Color, w: float) -> void:
	draw_dashed_line(a, b, c, w, 7 * dpr, true, true)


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
