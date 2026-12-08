class_name FrontLayer
extends Control
## «Фронт» on the map: the crystals (the great one bigger) with the particles they hold, the swarms (a cloud
## of particles round their count, drawn between two steps of the war so they glide), the walls on the sides
## of cells, the way of the player's swarms, what is picked (a ring) and where it would go (a line to the
## pointer); while a crystal is being grown — its ghost, green where it may stand; while walls are raised — the
## side under the pointer. pick() finds the player's crystal or swarm under the pointer.

const F_MONO_B := preload("res://assets/fonts/JetBrainsMono-Bold.ttf")
const INK := Color(6 / 255.0, 14 / 255.0, 22 / 255.0)

var camera: MapCamera
var fr: Front = null
var dpr := 1.0
var sel := {}            # {"k": "city", "i": the city's index} or {"k": "troop", "id": …}
var aim: Variant = null  # where the picked would go (world x, z)
var aim_ok := false
var ghost := -1          # growing a crystal: the cell
var ghost_ok := false
var wall_e := -1         # raising walls: the side of a cell under the pointer
var wall_ok := false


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


## the player's crystal or swarm under a screen point: {"k": "city", "i"} / {"k": "troop", "id"}, or {}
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
	var now := Time.get_ticks_msec() / 1000.0
	# the walls: a bright line on the side of a cell in its state's colour, fading as its time runs out
	for e in fr.walls:
		var ends := fr.edge_ends(e)
		var a: Variant = _P(ends[0])
		var b: Variant = _P(ends[1])
		if a == null or b == null:
			continue
		var w: Dictionary = fr.walls[e]
		var k := clampf((float(w.end) - fr.t) / 8.0, .25, 1.0)
		var col: Color = fr.F[int(w.f)].col.lightened(.45)
		draw_line(a, b, Color(INK, .9 * k), 5.0 * dpr * zf, true)
		draw_line(a, b, Color(col, k), 2.6 * dpr * zf, true)
		draw_line(a, b, Color(1, 1, 1, .55 * k * (.6 + .4 * sin(now * 4.0 + e))), 1.0 * dpr, true)
	if wall_e >= 0:
		var ends := fr.edge_ends(wall_e)
		var a: Variant = _P(ends[0])
		var b: Variant = _P(ends[1])
		if a != null and b != null:
			draw_line(a, b, Color("#59c27a") if wall_ok else Color("#f0625f"), 3.0 * dpr * zf, true)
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
	# the crystals, with the particles they hold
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
			var r := (12.0 if c.cap else 7.0) * dpr * zf
			if picked:
				draw_arc(p, r + 9 * dpr, 0, TAU, 36, Color.WHITE, 2.4 * dpr, true)
			_crystal(p, r, col, c.cap, now + float(c.t) * .37)
			_count(p + Vector2(0, r + 12 * dpr), int(c.n), col, false)
	# the swarms: a cloud of particles round their count
	for q in fr.troops:
		var p: Variant = _P(fr.troop_pos(q))
		if p == null:
			continue
		var col: Color = fr.F[q.f].col
		var np := clampi(int(q.n / 4.0) + 3, 4, 18)
		var rr := (14.0 + minf(12.0, sqrt(q.n))) * dpr * zf
		for i in np:   # each on its own slow orbit
			var h := float((int(q.id) * 7919 + i * 104729) % 1000) / 1000.0
			var a := now * (1.2 + h * 1.6) * (1.0 if i % 2 == 0 else -1.0) + h * TAU
			var o := Vector2(cos(a), sin(a) * .7) * rr * (.55 + .45 * fmod(h * 7.3, 1.0))
			draw_circle(p + o, 3.6 * dpr, Color(col, .25))
			draw_circle(p + o, 2.6 * dpr, Color(INK, .8))
			draw_circle(p + o, 1.9 * dpr, col.lightened(.5))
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


## a crystal: a diamond with a soft pulsing glow, a dark edge, four facets (lit from the top left) and a bright
## core; the great one with a light ring
func _crystal(p: Vector2, r: float, col: Color, big: bool, ph: float) -> void:
	var gl := .5 + .5 * sin(ph * 2.2)
	for k in 3:
		draw_circle(p, r * (1.5 + .35 * k + .15 * gl), Color(col, .07 + .03 * gl))
	var dia := func(o: float) -> PackedVector2Array:
		return PackedVector2Array([p + Vector2(0, -o * 1.25), p + Vector2(o, 0), p + Vector2(0, o * 1.25), p + Vector2(-o, 0)])
	draw_colored_polygon(dia.call(r + 3.5 * dpr), INK)
	if big:
		draw_colored_polygon(dia.call(r + 2.0 * dpr), Color(1, 1, 1, .92))
	var T := p + Vector2(0, -r * 1.25)
	var R := p + Vector2(r, 0)
	var B := p + Vector2(0, r * 1.25)
	var Lf := p + Vector2(-r, 0)
	var C := p + Vector2(-r * .12, -r * .15)
	draw_colored_polygon(PackedVector2Array([T, R, C]), col.lightened(.15))
	draw_colored_polygon(PackedVector2Array([T, C, Lf]), col.lightened(.45))
	draw_colored_polygon(PackedVector2Array([Lf, C, B]), col.darkened(.05))
	draw_colored_polygon(PackedVector2Array([C, R, B]), col.darkened(.35))
	draw_circle(C, r * (.16 + .06 * gl), Color(1, 1, 1, .85))
