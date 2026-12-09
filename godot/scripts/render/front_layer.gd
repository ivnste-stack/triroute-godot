class_name FrontLayer
extends Control
## «Фронт» on the map, over the cells the shader draws: the walls (high curtains of light on the sides of
## cells — solid at the foot, thinner upwards, a bright rim along the top), the cells where armies stand and
## where they run to (lit in their state's colour), the crystals (pyramids lying on the land, the great one
## bigger), the armies (a glowing circle each with a plate of its units; on their way drawn between two steps
## of the war, so they glide), the picked cell or army and where it would go; while a crystal is being grown —
## its ghost, green where it may stand; while walls are raised — the side under the pointer. All antialiased.

const F_MONO_B := preload("res://assets/fonts/JetBrainsMono-Bold.ttf")
const INK := Color(6 / 255.0, 14 / 255.0, 22 / 255.0)
const WALL_H := .24          # world units: how high a wall of light rises

var camera: MapCamera
var fr: Front = null
var dpr := 1.0
var sel := -1                # the picked cell
var sel_g := -1              # the picked army (its id)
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
		_wall(e, fr.F[int(w.f)].col, clampf((float(w.end) - fr.t) / 8.0, .45, 1.0), now)
	if wall_e >= 0:
		_wall(wall_e, Color("#59c27a") if wall_ok else Color("#f0625f"), .8, now)
	# the cells where armies stand and where they run to: lit
	var al := fr.alpha()
	var lit := {}
	for k in fr.ucell:
		if fr.u[k] >= .5 and fr.own[k] >= 0:
			lit[k] = fr.own[k]
	for G in fr.groups:
		lit[int(G.dst)] = int(G.f)
	for k in lit:
		var col: Color = fr.F[lit[k]].col.lightened(.55)
		var mine: bool = lit[k] == fr.me
		_cell_mark(k, Color(col, (.16 + .12 * pulse) if mine else .12), Color(col, (.65 + .35 * pulse) if mine else .5), (2.0 if mine else 1.4) * dpr)
	# the player's armies: their way ahead, dotted
	for G in fr.groups:
		if int(G.f) != fr.me:
			continue
		var pts := PackedVector2Array()
		var a0: Variant = _P(fr.head(G, al))
		if a0 == null:
			continue
		pts.append(a0)
		for q in G.path:
			var b0: Variant = _P(q)
			if b0 == null:
				break
			pts.append(b0)
		var w := Color(1, 1, 1, .9 if int(G.id) == sel_g else .35)
		for i in pts.size() - 1:
			draw_dashed_line(pts[i], pts[i + 1], w, 1.6 * dpr, 6 * dpr, true, true)
	# the picked cell or army and where it would go
	var from: Variant = null
	if sel >= 0:
		_cell_mark(sel, Color(1, 1, 1, .14), Color(1, 1, 1, .95), 2.2 * dpr)
		from = fr.cen[sel]
	elif sel_g >= 0:
		var G: Variant = fr.group(sel_g)
		if G != null:
			from = fr.head(G, al)
	if from != null and aim != null:
		var a: Variant = _P(from)
		var b: Variant = _P(aim)
		if a != null and b != null:
			var c := Color.WHITE if aim_ok else Color("#f0625f")
			draw_dashed_line(a, b, Color(c, .85), 2.0 * dpr, 8 * dpr, true, true)
			var ak := fr.sq_at(aim.x, aim.y)
			if ak >= 0:
				_cell_mark(ak, Color(c, .12), Color(c, .9), 1.6 * dpr)
	# the flashes: a ring where an army strikes, a bigger burst of rays where a cell was taken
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
			draw_arc(p, (3.0 + 10.0 * a) * dpr * zf, 0, TAU, 20, Color(col, .8 * (1.0 - a)), 1.5 * dpr, true)
	# the crystals: pyramids, the farther first; the units in their cells on a plate
	var cs := []
	for f in fr.F:
		if not f.alive:
			continue
		for c in f.cities:
			cs.append([int(c.t), f, c.cap])
	cs.sort_custom(func(x, y): return fr.cen[x[0]].y < fr.cen[y[0]].y)
	var crys := {}
	for e in cs:
		var k: int = e[0]
		crys[k] = true
		var p: Variant = _P(fr.cen[k])
		if p == null:
			continue
		var hs: float = fr.S * (.46 if e[2] else .33)
		var low := _pyramid(fr.cen[k], hs, hs * (2.5 if e[2] else 2.1), e[1].col, e[2], now + float(k) * .37)
		_plate(Vector2(p.x, maxf(p.y, low) + 4.0 * dpr), str(int(fr.u[k])), e[1].col, false)
	# the armies standing in cells
	for k in fr.ucell:
		if crys.has(k) or fr.u[k] < .5 or fr.own[k] < 0:
			continue
		var p: Variant = _P(fr.cen[k])
		if p != null:
			_army(p, fr.F[fr.own[k]].col, str(int(round(fr.u[k]))), k == sel, false, now + float(k) * .41, zf)
	# the armies on their way
	for G in fr.groups:
		var p: Variant = _P(fr.head(G, al))
		if p != null:
			_army(p, fr.F[int(G.f)].col, str(int(round(float(G.n)))), int(G.id) == sel_g, int(G.fight) >= 0, now + float(G.id) * .53, zf)
	# growing a crystal
	if ghost >= 0:
		var c := Color("#59c27a") if ghost_ok else Color("#f0625f")
		_cell_mark(ghost, Color(c, .3), c, 2.0 * dpr)
		var p: Variant = _P(fr.cen[ghost])
		if p != null:
			draw_arc(p, Front.CITY_GAP / maxf(.001, _px_unit(fr.cen[ghost])), 0, TAU, 64, Color(c, .4), 1.2 * dpr, true)


## a wall of light on the side of a cell: a high solid panel rising from it, its colour deep at the foot and
## lighter upwards, a dark outline (it stands out on land of its own colour), a white rim along the top, streaks
## of light running up it
func _wall(e: int, col: Color, k: float, now: float) -> void:
	var ends := fr.edge_ends(e)
	var a0: Variant = _P(ends[0])
	var b0: Variant = _P(ends[1])
	var a1: Variant = _P(ends[0], WALL_H)
	var b1: Variant = _P(ends[1], WALL_H)
	if a0 == null or b0 == null or a1 == null or b1 == null:
		return
	var lo := col.darkened(.2)
	var hi := col.lightened(.45)
	var am: Vector2 = a0.lerp(a1, .5)
	var bm: Vector2 = b0.lerp(b1, .5)
	draw_polygon(PackedVector2Array([a0, b0, bm, am]), PackedColorArray([Color(lo, .97 * k), Color(lo, .97 * k), Color(col, .88 * k), Color(col, .88 * k)]))
	draw_polygon(PackedVector2Array([am, bm, b1, a1]), PackedColorArray([Color(col, .88 * k), Color(col, .88 * k), Color(hi, .7 * k), Color(hi, .7 * k)]))
	for i in 3:   # streaks of light rising
		var h := fmod(now * .55 + float(e % 97) * .13 + i * .33, 1.0)
		draw_line(a0.lerp(a1, h), b0.lerp(b1, h), Color(1, 1, 1, .5 * (1.0 - h) * k), 1.2 * dpr, true)
	var out := PackedVector2Array([a0, b0, b1, a1, a0])
	draw_polyline(out, Color(INK, .85 * k), 2.4 * dpr, true)
	draw_line(a1, b1, Color(Color.WHITE, .95 * k), 1.6 * dpr, true)
	draw_line(a0, b0, Color(hi.lightened(.4), k), 2.2 * dpr, true)


## a crystal: a pyramid lying on the land — its base a square round the cell's middle, its top above it; the
## faces turned to the camera, each lit by its own slope; a glow on the land under it, a dark outline
func _pyramid(c: Vector2, hs: float, h: float, col: Color, big: bool, ph: float) -> float:
	var gl := .5 + .5 * sin(ph * 2.2)
	var base := [Vector3(c.x - hs, 0, c.y - hs), Vector3(c.x + hs, 0, c.y - hs), Vector3(c.x + hs, 0, c.y + hs), Vector3(c.x - hs, 0, c.y + hs)]
	var top := Vector3(c.x, h, c.y)
	for w in base + [top]:
		if camera.behind(w):
			return -INF
	var B := []
	for w in base:
		B.append(camera.proj(w))
	var T: Vector2 = camera.proj(top)
	# a glow on the land
	var halo := PackedVector2Array()
	for i in 4:
		var w: Vector3 = base[i]
		halo.append(camera.proj(Vector3(c.x + (w.x - c.x) * 1.9, 0, c.y + (w.z - c.y) * 1.9)))
	draw_colored_polygon(halo, Color(col, .14 + .08 * gl))
	var eye := camera.eye()
	var L := Vector3(-.45, .8, -.4).normalized()
	var faces := []
	for i in 4:
		var a: Vector3 = base[i]
		var b: Vector3 = base[(i + 1) % 4]
		var n := (b - a).cross(top - a).normalized()
		if n.y < 0:
			n = -n
		var m := (a + b + top) / 3.0
		var out := Vector3(m.x - c.x, 0, m.z - c.y)
		if n.dot(out) < 0:   # outward
			n = Vector3(-n.x, n.y, -n.z)
		if n.dot(eye - m) <= 0:
			continue
		faces.append([B[i], B[(i + 1) % 4], T, clampf(.35 + .75 * maxf(0.0, n.dot(L)), 0, 1.1)])
	var sil := Geometry2D.convex_hull(PackedVector2Array(B + [T]))   # closed: its first point again at the end
	if sil.size() >= 4:
		draw_colored_polygon(sil.slice(0, sil.size() - 1), INK)
	for f in faces:
		var lum: float = f[3]
		var fc := col.darkened(.4).lerp(col.lightened(.5), clampf(lum, 0, 1))
		draw_colored_polygon(PackedVector2Array([f[0], f[1], f[2]]), fc)
		# a streak of light down the face
		var m: Vector2 = (f[0] + f[1]) * .5
		draw_line(T.lerp(m, .15), T.lerp(m, .75), Color(1, 1, 1, .12 + .1 * gl), 2.0 * dpr, true)
	for f in faces:
		draw_line(f[0], f[2], Color(1, 1, 1, .75), 1.1 * dpr, true)
		draw_line(f[1], f[2], Color(1, 1, 1, .75), 1.1 * dpr, true)
	draw_polyline(sil, INK, 2.2 * dpr, true)
	if big:
		draw_polyline(sil, Color(1, 1, 1, .9), 1.0 * dpr, true)
	draw_circle(T, (2.4 + 1.4 * gl) * dpr, Color(1, 1, 1, .95), true, -1.0, true)
	var low := -INF
	for q in B:
		low = maxf(low, q.y)
	return low


## an army: a glowing circle in its state's colour (shaking while it strikes), a plate of its units by it
func _army(p: Vector2, col: Color, n: String, picked: bool, fight: bool, ph: float, zf: float) -> void:
	var r := 6.0 * dpr * clampf(zf, .8, 1.4)
	var gl := .5 + .5 * sin(ph * 3.0)
	if fight:
		p += Vector2(sin(ph * 41.0), cos(ph * 37.0)) * 1.2 * dpr
	for k in 3:
		draw_circle(p, r * (1.5 + .45 * k + .2 * gl), Color(col.lightened(.3), .1 + .05 * gl), true, -1.0, true)
	draw_circle(p, r + 1.8 * dpr, Color.WHITE if picked else INK, true, -1.0, true)
	draw_circle(p, r, col.lightened(.15), true, -1.0, true)
	draw_circle(p, r * .55, col.lightened(.6), true, -1.0, true)
	draw_circle(p - Vector2(r, r) * .3, r * .25, Color(1, 1, 1, .8), true, -1.0, true)
	_plate(p + Vector2(r + 4.0 * dpr, -r * .1), n, col, true)


## a plate of numbers: dark, its state's colour along the edge; at p — its left middle (side) or its top middle
func _plate(p: Vector2, t: String, col: Color, side: bool) -> void:
	var fs := int(11 * dpr)
	var tw := F_MONO_B.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pw := tw + 10 * dpr
	var ph := fs + 6 * dpr
	var o: Vector2 = p - Vector2(0, ph * .5) if side else p - Vector2(pw * .5, 0)
	var r := Rect2(o, Vector2(pw, ph))
	draw_rect(r, Color(INK, .88), true)
	draw_rect(r, Color(col.lightened(.25), .95), false, 1.2 * dpr)
	draw_rect(Rect2(o, Vector2(2.5 * dpr, ph)), col.lightened(.25), true)
	draw_string(F_MONO_B, o + Vector2(6 * dpr, ph * .5 + fs * .36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, .97))


## world units per screen pixel round a point (for the ring of the gap between crystals)
func _px_unit(v: Vector2) -> float:
	var a: Variant = _P(v)
	var b: Variant = _P(v + Vector2(.1, 0))
	if a == null or b == null:
		return 1.0
	return .1 / maxf(.001, (b - a).length())
