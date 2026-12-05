class_name InfLayer
extends Control
## «Інфраструктура»: the world on the map. Every settlement is the same black diamond inside a frame of its
## state (green — its economy works, yellow — short of something, red — stopped, grey — cut off), its name by
## it. The enterprises that stand out of town (mines, farms, power stations, the plants that process raw
## materials and waste) are squares: the grey icon of their class on a half-clear ground, the frame of their
## state around; far away only small squares of their state. The names stand on a half-clear plate. The factories inside the towns are not on the map: they are in
## the town's card. Clicks find both by `hits`; the legend hides a class (MapVis "ic:N").

var camera: MapCamera
var session: GameSession
var hits: Array = []       # {kind: "ent" | "city", id, p: Vector2, r}
var hover: Variant = null  # {kind, id}
var sel: Variant = null    # {kind, id}: ringed
var _key := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _on() -> bool:
	return session != null and session.sim != null and camera != null and InfWorld.on(session.sim)


func _process(_d: float) -> void:
	if not _on():
		if not hits.is_empty():
			hits = []
			queue_redraw()
		return
	var I := InfWorld.of(session.sim)
	var k := "%s|%s|%d|%s|%s|%d" % [camera.global_transform, size, int(I.get("ver", 0)) / 3, hover, sel, MapVis.ver]
	if k != _key:
		_key = k
		queue_redraw()


func _proj(x: float, z: float) -> Variant:
	var w := Vector3(x, 0, z)
	if camera.behind(w):
		return null
	return camera.proj(w)


## what is under the pointer: the nearest badge within its radius
func hit(mp: Vector2) -> Variant:
	var best: Variant = null
	var bd := INF
	for h in hits:
		var d: float = (h.p as Vector2).distance_to(mp)
		if d <= float(h.r) + 3.0 and d < bd:
			bd = d
			best = h
	return best


const INK := Color(.03, .06, .09, .94)
const ICON := Color("#aab4be")   # the classes' icons: one grey for all
const CITY := Color("#05080b")
const GAP := Color("#e8edf2")


const GLASS := Color(.03, .06, .09, .58)   # the half-clear ground under the names and inside the enterprises' squares


## an enterprise's square: the frame of its state straight round a half-clear ground
func _sq(q: Vector2, s: float, frame: Color, fw: float) -> void:
	draw_rect(Rect2(q - Vector2(s, s), Vector2(s, s) * 2.0), GLASS)
	draw_rect(Rect2(q - Vector2(s, s), Vector2(s, s) * 2.0).grow(-fw / 2.0), frame, false, fw)


static func _dia(c: Vector2, h: float) -> PackedVector2Array:
	return PackedVector2Array([c + Vector2(0, -h), c + Vector2(h, 0), c + Vector2(0, h), c + Vector2(-h, 0)])


## a diamond in the frame of its state: the frame, a thin light gap, the fill
func _mark(q: Vector2, h: float, frame: Color, fill: Color, fw: float = 2.4) -> void:
	draw_colored_polygon(_dia(q, h + 1.2 + fw + 1.3), INK)
	draw_colored_polygon(_dia(q, h + 1.2 + fw), frame)
	draw_colored_polygon(_dia(q, h + 1.2), GAP)
	draw_colored_polygon(_dia(q, h), fill)


func _draw() -> void:
	hits = []
	if not _on() or camera.dist > 60:
		return
	var I := InfWorld.of(session.sim)
	var vw := size
	var far: bool = camera.dist > 16.0
	var h := clampf(80.0 / camera.dist, 9.5, 13.0)   # an enterprise's half-diagonal
	var font: Font = Ui.font("display", 600)
	# the enterprises out of town
	var hid := {}
	for i in InfData.CLS.size():
		if not MapVis.vis("ic:%d" % i):
			hid[i] = true
	for e in I.ents:
		if e.get("in", false) or hid.has(int(e.c)):
			continue
		var q: Variant = _proj(e.x, e.z)
		if q == null or q.x < -30 or q.y < -30 or q.x > vw.x + 30 or q.y > vw.y + 30:
			continue
		var ring := Color(InfData.STATE[e.st][1])
		var hv: bool = hover != null and hover.kind == "ent" and int(hover.id) == int(e.id)
		var sl: bool = sel != null and sel.kind == "ent" and int(sel.id) == int(e.id)
		if far:
			draw_rect(Rect2(q - Vector2(3.6, 3.6), Vector2(7.2, 7.2)), INK)
			draw_rect(Rect2(q - Vector2(2.6, 2.6), Vector2(5.2, 5.2)), ring)
			hits.append({"kind": "ent", "id": int(e.id), "p": q, "r": 5.0})
			continue
		var hh := h * (1.12 if hv or sl else 1.0)
		var sq := hh * .9
		_sq(q, sq, ring, 2.4)
		var ic := sq * 1.3
		draw_texture_rect(Icons.tex(InfData.CLS[int(e.c)][2], ICON, ic, 1.8), Rect2(q - Vector2(ic, ic) / 2.0, Vector2(ic, ic)), false)
		if sl:
			draw_rect(Rect2(q - Vector2(sq, sq), Vector2(sq, sq) * 2.0).grow(4.0), Ui.ACCENT, false, 2.0)
		hits.append({"kind": "ent", "id": int(e.id), "p": q, "r": hh + 4.0})
	# the settlements: all the same diamond, over the enterprises
	var ch := 6.5
	for ct in I.cities:
		var q: Variant = _proj(ct.x, ct.z)
		if q == null or q.x < -80 or q.y < -30 or q.x > vw.x + 80 or q.y > vw.y + 30:
			continue
		var sl: bool = sel != null and sel.kind == "city" and int(sel.id) == int(ct.id)
		var hv: bool = hover != null and hover.kind == "city" and int(hover.id) == int(ct.id)
		_mark(q, ch * (1.15 if hv or sl else 1.0), Color(InfData.STATE[ct.get("st", "ok")][1]), CITY, 2.8)
		if sl:
			var pts := _dia(q, ch + 9.0)
			pts.append(pts[0])
			draw_polyline(pts, Ui.ACCENT, 2.0, true)
		hits.append({"kind": "city", "id": int(ct.id), "p": q, "r": ch + 4.0})
		# the names: the big towns from afar, the small ones closer, the villages close up
		var lv: int = int(ct.lvl)
		var show: bool = camera.dist < (34.0 if lv >= 3 else (20.0 if lv >= 2 else (11.0 if lv >= 1 else 7.0)))
		if show or hv or sl:   # the map's own town label (TownLayer): a dark plate, a faint border, Inter
			var fs: int = 12 if lv >= 2 else (11 if lv >= 1 else 10)
			var fnt: Font = TownLayer.F_INTER_B if lv >= 2 else TownLayer.F_INTER_SB
			var t: String = I18n.t(String(ct.name))
			var tw := fnt.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 12.0
			var th := float(fs) + 8.0
			var r := Rect2(q + Vector2(ch + 6.0, -th / 2.0), Vector2(tw, th))
			draw_rect(r, Color(8 / 255.0, 18 / 255.0, 28 / 255.0, .86))
			draw_rect(r.grow(-.5), Color(160 / 255.0, 180 / 255.0, 198 / 255.0, .28), false, 1.0)
			var asc := fnt.get_ascent(fs)
			var desc := fnt.get_descent(fs)
			draw_string(fnt, Vector2(r.position.x + 6.0, q.y + (asc - desc) / 2.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#c9d4de"))
	# the hovered enterprise's name and state
	if hover != null and hover.kind == "ent":
		var e: Dictionary = ent(I, int(hover.id))
		var q: Variant = _proj(e.x, e.z) if not e.is_empty() else null
		if q != null:
			var nm := "%s · %s" % [InfData.FAC[e.k].n, InfData.STATE[e.st][0]]
			var fs := 12
			var tw := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var bx := Rect2(q + Vector2(h + 10, -10), Vector2(tw + 12, 20))
			draw_rect(bx, INK)
			draw_rect(bx, Color(InfData.STATE[e.st][1]), false, 1.0)
			draw_string(font, bx.position + Vector2(6, 15), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Ui.FG)


static func ent(I: Dictionary, id: int) -> Dictionary:
	# ids grow with the list: a guess first, a search when it misses
	var i := id - 1
	if i >= 0 and i < I.ents.size() and int(I.ents[i].id) == id:
		return I.ents[i]
	for e in I.ents:
		if int(e.id) == id:
			return e
	return {}
