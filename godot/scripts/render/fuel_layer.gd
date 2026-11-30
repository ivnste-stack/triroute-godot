class_name FuelLayer
extends Control
## The filling stations on the map (Sim.fst): a small sign in the colour of its network on the station itself
## when the map is near enough. Under the pointer a card with the price (MapUi), and in the route
## planner a click puts the station into the route: the truck stops there to fill up.

const FAR := 6.5     # farther than this the map has no room for them
const NEAR := 3.6    # nearer than this the signs are at their full size

var camera: MapCamera
var session: GameSession
var hits: Array = []           # {x, y, r, i}: hover targets
var hot := -1                  # the station under the pointer (MapUi)
var marked := {}               # station index → true: the planner's stops, ringed
var _key := ""


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if session == null or session.sim == null or camera == null:
		if not hits.is_empty() or _key != "":
			hits = []
			_key = ""
			queue_redraw()
		return
	var sim := session.sim
	var k := "%d|%s|%s|%s|%s" % [MapVis.ver, camera.global_transform, size, marked.keys(), TownLayer.only_cids.keys()]
	if k != _key:
		_key = k
		queue_redraw()


func _P(x: float, z: float) -> Variant:
	var w := Vector3(x, 0, z)
	if camera.behind(w):
		return null
	return camera.proj(w)


func on_map() -> bool:
	return session != null and session.sim != null and camera != null and MapVis.vis("fuel") and camera.dist < FAR


func _draw() -> void:
	hits = []
	if not on_map():
		return
	var sim := session.sim
	var R := get_rect().grow(20)
	var k := clampf((FAR - camera.dist) / (FAR - NEAR), 0, 1)   # the signs grow as the map comes nearer
	var sz := lerpf(8.0, 15.0, k)
	var ink := Color("#071420")
	for i in sim.fst.size():
		var f: Dictionary = sim.fst[i]
		if f.get("town", false):   # a town's station is on its name plate (TownLayer)
			continue
		if TownLayer.only_cids.size() and not TownLayer.only_cids.has(f.cid):   # out of the licence: dark
			continue
		var q: Variant = _P(f.x, f.z)
		if q == null or not R.has_point(q):
			continue
		var c: Vector2 = q
		var b: Dictionary = GameData.FUEL_BRANDS[f.br]
		var col := Color(b.c)
		var s := sz
		var o := c   # the sign stands on the station itself
		var rect := Rect2(o - Vector2(s, s) / 2, Vector2(s, s))
		if marked.has(i):
			draw_circle(o, s * .95, Color(Ui.ACCENT, .35), true, -1.0, true)
			draw_arc(o, s * .95, 0, TAU, 24, Ui.ACCENT, 1.6, true)
		draw_rect(rect, col)
		Icons.draw(self, "fuel", rect.position.x + s * .14, o.y, s * .72, ink, 2.2)
		hits.append({"x": o.x, "y": o.y, "r": s * .9, "i": i})


## the station under a point of the screen, or -1
func at(mp: Vector2) -> int:
	var best := -1
	var bd := 1e9
	for h in hits:
		var d := Vector2(h.x, h.y).distance_to(mp)
		if d < h.r + 3 and d < bd:
			bd = d
			best = h.i
	return best
