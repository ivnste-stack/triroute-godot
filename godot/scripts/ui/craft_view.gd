class_name CraftView
extends Control
## The craft of a building: its cells as diamonds (the style of the tree of development), close together but
## not touching — five in an X for levels 1–3, seven in two rows round a middle one for 4–6, nine in a big
## diamond for 7–10 — and on the right an arrow to the building's plate. A click on a cell puts its resource
## in (from the stores); when every cell is filled, the plate lights up and a click on it builds.

signal filled(res: Dictionary)
signal done

var sim: Sim
var key := ""
var cells: Array = []        # [resource, amount] per cell
var title := ""              # the building
var sub := ""                # its level
var icon := "factory"
const R := 30.0              # a diamond's half-diagonal
const GAP := 6.0   # the same between neighbours in every pattern
const PLATE := Vector2(290, 76)
var _pos: Array = []         # the recipe's cells' centres
var _all: Array = []         # the nine slots' centres (the ones a recipe does not use are drawn dark)
var _hover := -2             # a cell, -1 the plate


func _init(sim_: Sim, key_: String, cells_: Array, title_: String, sub_: String, icon_: String) -> void:
	sim = sim_
	key = key_
	cells = cells_
	title = title_
	sub = sub_
	icon = icon_
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = " "
	_layout()


## the nine slots, in steps of a diagonal neighbour, and the ones a recipe of five or seven cells takes
const SLOTS := [Vector2(0, -2), Vector2(-1, -1), Vector2(1, -1), Vector2(-2, 0), Vector2(0, 0), Vector2(2, 0), Vector2(-1, 1), Vector2(1, 1), Vector2(0, 2)]
const USE := {5: [1, 2, 4, 6, 7], 7: [1, 2, 3, 4, 5, 6, 7], 9: [0, 1, 2, 3, 4, 5, 6, 7, 8]}


func _layout() -> void:
	var d := R + GAP
	var w := 4 * d + 2 * R
	_all = []
	for p in SLOTS:
		_all.append(Vector2((p.x + 2) * d + R + 8, (p.y + 2) * d + R + 8))
	_pos = []
	for k in USE.get(cells.size(), USE[9]):
		_pos.append(_all[k])
	custom_minimum_size = Vector2(w + 16 + 70 + PLATE.x, maxf(w + 16, PLATE.y + 16))


func _plate_rect() -> Rect2:
	return Rect2(Vector2(size.x - PLATE.x - 2, (size.y - PLATE.y) / 2.0), PLATE)


func _cluster_right() -> float:
	var x := 0.0
	for p in _all:
		x = maxf(x, p.x + R)
	return x


func _filled() -> Array:
	return PolProd.craft(sim, key, cells.size())


func all_filled() -> bool:
	return _filled().all(func(x): return x)


func _cell_at(m: Vector2) -> int:
	for i in _pos.size():
		var v: Vector2 = m - _pos[i]
		if absf(v.x) + absf(v.y) <= R:
			return i
	return -1


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var h := _cell_at(e.position)
		if h < 0 and _plate_rect().has_point(e.position):
			h = -1
		elif h < 0:
			h = -2
		if h != _hover:
			_hover = h
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if (h >= 0 and not _filled()[h]) or (h == -1 and all_filled()) else Control.CURSOR_ARROW
			queue_redraw()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var i := _cell_at(e.position)
		if i >= 0:
			filled.emit(PolProd.act_fill(sim, key, cells, i))
			queue_redraw()
		elif _plate_rect().has_point(e.position) and all_filled():
			done.emit()


func _get_tooltip(at: Vector2) -> String:
	var i := _cell_at(at)
	if i >= 0:
		var r: String = cells[i][0]
		var have := float(PolProd.of(sim).stock.get(r, 0.0))
		var st := "Заповнено" if _filled()[i] else ("Клік — покласти" if have >= float(cells[i][1]) else "Бракує")
		return "%s: %d\nУ коморі: %d\n%s" % [PolProd.rname(r), int(cells[i][1]), int(have), st]
	if _plate_rect().has_point(at):
		return "Клік — збудувати" if all_filled() else "Заповніть усі комірки"
	return ""


func _draw() -> void:
	var f := _filled()
	var stock: Dictionary = PolProd.of(sim).stock
	var font: Font = Ui.font("mono", 600)
	for c in _all:   # the slots the recipe leaves empty: dark
		if not _pos.has(c):
			var dp := PackedVector2Array([c + Vector2(0, -R), c + Vector2(R, 0), c + Vector2(0, R), c + Vector2(-R, 0)])
			draw_colored_polygon(dp, Color(0, 0, 0, .45))
			var dl := dp.duplicate()
			dl.append(dp[0])
			draw_polyline(dl, Color(1, 1, 1, .06), 1.0, true)
	for i in _pos.size():
		var c: Vector2 = _pos[i]
		var r: String = cells[i][0]
		var q := float(cells[i][1])
		var can: bool = not f[i] and float(stock.get(r, 0.0)) >= q
		var poly := PackedVector2Array([c + Vector2(0, -R), c + Vector2(R, 0), c + Vector2(0, R), c + Vector2(-R, 0)])
		var fill := Color(Ui.GOOD, .2) if f[i] else (Color(Ui.ACCENT, .12) if can else Color(0, 0, 0, .3))
		if _hover == i and not f[i]:
			fill = Color(fill, fill.a + .1)
		draw_colored_polygon(poly, fill)
		var loop := poly.duplicate()
		loop.append(poly[0])
		var edge := Ui.GOOD if f[i] else (Ui.ACCENT if can else Ui.LINE_HI)
		draw_polyline(loop, edge, 2.0 if _hover == i or can else 1.5, true)
		var icol := Ui.GOOD if f[i] else (Ui.FG if can else Ui.MUTED)
		var s := 20.0
		var ic: String = PolProd.RES[r][1] if PolProd.RES.has(r) else "box"
		draw_texture_rect(Icons.tex(ic, icol, s, 1.7), Rect2(c - Vector2(s / 2.0, s / 2.0 + 6), Vector2(s, s)), false)
		var t := "✓" if f[i] else str(int(q))
		var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_string(font, c + Vector2(-tw / 2.0, 17), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, icol)
	# the arrow: three solid chevrons towards the plate, lit when every cell is filled
	var all_ := all_filled()
	var pr := _plate_rect()
	var y := pr.get_center().y
	var x0 := _cluster_right() + 18
	var x1 := pr.position.x - 14
	var ac := Ui.GOOD if all_ else Color(.36, .43, .5)
	var step := minf(16.0, (x1 - x0) / 3.0)
	var cx := (x0 + x1) / 2.0 - step
	for k in 3:
		var x := cx + k * step
		draw_polyline(PackedVector2Array([Vector2(x - 5, y - 9), Vector2(x + 4, y), Vector2(x - 5, y + 9)]), ac, 3.0, true)
	# the building's plate
	draw_rect(pr, Color(Ui.ACCENT, .18 if _hover == -1 and all_ else (.1 if all_ else .03)))
	draw_rect(pr, Ui.ACCENT if all_ else Ui.LINE_HI, false, 2.0 if all_ else 1.0)
	var ib := 26.0
	draw_texture_rect(Icons.tex(icon, Ui.ACCENT if all_ else Ui.FG2, ib, 1.7), Rect2(pr.position + Vector2(12, (PLATE.y - ib) / 2.0), Vector2(ib, ib)), false)
	var hf: Font = Ui.font("display", 600)
	var tx := pr.position.x + 12 + ib + 10
	var tw2 := PLATE.x - (tx - pr.position.x) - 8
	var two: bool = hf.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x > tw2   # a long name: two lines
	draw_multiline_string(hf, Vector2(tx, pr.position.y + (22 if two else 32)), title, HORIZONTAL_ALIGNMENT_LEFT, tw2, 13, 2, Ui.FG)
	draw_string(font, Vector2(tx, pr.position.y + (62 if two else 52)), ("Клік — збудувати" if all_ else sub), HORIZONTAL_ALIGNMENT_LEFT, tw2, 11, Ui.GOOD if all_ else Ui.MUTED)
