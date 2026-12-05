class_name InfLayer
extends Control
## «Інфраструктура»: the world's enterprises on the map — a round badge each, the icon of its class in the
## class's colour inside and a ring of its state around (green — works, yellow — short of something, red —
## stopped, grey — no supply reaches it); far away only small dots in the class's colour. The settlements the
## generator added (villages near the farms and mines) as small diamonds with their names. Clicks find them by
## `hits`; the legend hides a class (MapVis "ic:N").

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


func _draw() -> void:
	hits = []
	if not _on() or camera.dist > 60:
		return
	var I := InfWorld.of(session.sim)
	var vw := size
	var far: bool = camera.dist > 16.0
	var r := clampf(55.0 / camera.dist, 6.0, 13.0)   # a badge's radius: a little bigger than the checkpoints
	var font: Font = Ui.font("display", 600)
	var ink := Color(.03, .06, .09, .94)
	# the settlements the generator added (the world's towns are the map's own)
	if camera.dist < 20.0:
		for ct in I.cities:
			if int(ct.pl) >= 0:
				continue
			var q: Variant = _proj(ct.x, ct.z)
			if q == null or q.x < -60 or q.y < -30 or q.x > vw.x + 60 or q.y > vw.y + 30:
				continue
			var dm := 4.5
			var pts := PackedVector2Array([q + Vector2(0, -dm), q + Vector2(dm, 0), q + Vector2(0, dm), q + Vector2(-dm, 0)])
			draw_colored_polygon(pts, Color("#c9d3dc"))
			pts.append(pts[0])
			draw_polyline(pts, ink, 1.2, true)
			if camera.dist < 9.0:
				var fs := 11
				draw_string_outline(font, q + Vector2(8, 4), String(ct.name), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, ink)
				draw_string(font, q + Vector2(8, 4), String(ct.name), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#c9d3dc"))
			hits.append({"kind": "city", "id": int(ct.id), "p": q, "r": 6.0})
	# the enterprises
	var hid := {}
	for i in InfData.CLS.size():
		if not MapVis.vis("ic:%d" % i):
			hid[i] = true
	for e in I.ents:
		if hid.has(int(e.c)):
			continue
		var q: Variant = _proj(e.x, e.z)
		if q == null or q.x < -30 or q.y < -30 or q.x > vw.x + 30 or q.y > vw.y + 30:
			continue
		var cls: Array = InfData.CLS[int(e.c)]
		var col := Color(cls[3])
		var ring := Color(InfData.STATE[e.st][1])
		var hv: bool = hover != null and hover.kind == "ent" and int(hover.id) == int(e.id)
		var sl: bool = sel != null and sel.kind == "ent" and int(sel.id) == int(e.id)
		if far:
			draw_circle(q, 3.2, ink, true, -1.0, true)
			draw_circle(q, 2.3, ring if e.st != "ok" else col, true, -1.0, true)
			hits.append({"kind": "ent", "id": int(e.id), "p": q, "r": 4.0})
			continue
		var rr := r * (1.15 if hv or sl else 1.0)
		draw_circle(q, rr + 2.6, ink, true, -1.0, true)
		draw_circle(q, rr, Color(.06, .1, .14, .96), true, -1.0, true)
		draw_arc(q, rr + .6, 0, TAU, 28, ring, 2.4, true)
		var ic := rr * 1.25
		draw_texture_rect(Icons.tex(cls[2], col, ic, 1.8), Rect2(q - Vector2(ic, ic) / 2.0, Vector2(ic, ic)), false)
		if sl:
			draw_arc(q, rr + 6.0, 0, TAU, 32, Ui.ACCENT, 2.0, true)
		hits.append({"kind": "ent", "id": int(e.id), "p": q, "r": rr + 2.0})
	# the hovered one's name
	if hover != null and hover.kind == "ent":
		var e: Dictionary = ent(I, int(hover.id))
		var q: Variant = _proj(e.x, e.z) if not e.is_empty() else null
		if q != null:
			var nm := "%s · %s" % [InfData.FAC[e.k].n, InfData.STATE[e.st][0]]
			var fs := 12
			var tw := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var bx := Rect2(q + Vector2(r + 8, -10), Vector2(tw + 12, 20))
			draw_rect(bx, Color(.03, .06, .09, .94))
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
