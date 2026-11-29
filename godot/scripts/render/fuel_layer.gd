class_name FuelLayer
extends Control
## The filling stations on the map (Sim.fst): a small sign in the colour of its network when the map is near
## enough, the price of a litre beside it nearer still. Under the pointer a card (MapUi), and in the route
## planner a click puts the station into the route: the truck stops there to fill up.

const F_MONO_B := preload("res://assets/fonts/JetBrainsMono-Bold.ttf")
const FAR := 6.5     # farther than this the map has no room for them
const NEAR := 3.6    # nearer than this the prices are written

var camera: MapCamera
var session: GameSession
var hits: Array = []           # {x, y, r, i}: hover targets
var hot := -1                  # a station drawn larger (under the pointer, or chosen in the planner)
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
	var k := "%d|%s|%s|%d|%d|%s" % [MapVis.ver, camera.global_transform, size, int(sim.co_now() * 4), hot, marked.keys()]
	if k != _key:
		_key = k
		queue_redraw()


func _P(x: float, z: float) -> Variant:
	var w := Vector3(x, 0, z)
	if camera.is_position_behind(w):
		return null
	return camera.unproject_position(w)


func on_map() -> bool:
	return session != null and session.sim != null and camera != null and MapVis.vis("fuel") and camera.dist < FAR


func _draw() -> void:
	hits = []
	if not on_map():
		return
	var sim := session.sim
	var R := get_rect().grow(20)
	var near := camera.dist < NEAR
	var k := clampf((FAR - camera.dist) / (FAR - NEAR), 0, 1)   # the signs grow as the map comes nearer
	var sz := lerpf(8.0, 15.0, k)
	var ink := Color("#071420")
	for i in sim.fst.size():
		var f: Dictionary = sim.fst[i]
		var q: Variant = _P(f.x, f.z)
		if q == null or not R.has_point(q):
			continue
		var c: Vector2 = q
		var b: Dictionary = GameData.FUEL_BRANDS[f.br]
		var col := Color(b.c)
		var s := sz * (1.35 if i == hot else 1.0)
		var o := c + Vector2(s * .55, -s * .95)   # beside the road, not on it
		var rect := Rect2(o - Vector2(s, s) / 2, Vector2(s, s))
		if marked.has(i):
			draw_circle(o, s * .95, Color(Ui.ACCENT, .35), true, -1.0, true)
			draw_arc(o, s * .95, 0, TAU, 24, Ui.ACCENT, 1.6, true)
		draw_line(c, o, Color(ink, .7), 1.2, true)
		draw_rect(rect.grow(1.2), ink)
		draw_rect(rect, col)
		Icons.draw(self, "fuel", rect.position.x + s * .14, o.y, s * .72, ink, 2.2)
		hits.append({"x": o.x, "y": o.y, "r": s * .9, "i": i})
		if near or i == hot:
			var t := "$%.2f" % sim.fst_price(i)
			var fs := 11
			var w := F_MONO_B.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var bx := Rect2(rect.end.x + 2, o.y - 8, w + 8, 16)
			draw_rect(bx, Color(ink, .88))
			draw_string(F_MONO_B, Vector2(bx.position.x + 4, o.y + 4), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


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
