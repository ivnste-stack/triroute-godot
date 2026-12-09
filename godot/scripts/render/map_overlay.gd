class_name MapOverlay
extends Node2D
## Vector layers on the map, as the HTML version strokes them on its 2D canvas (drawBorders, drawBoard,
## drawLogistics in 08-ui.js / 08e-company.js / 086-logistics.js): the board frame, coastlines, state
## borders, the board grid, railways, roads and motorways. Widths are in screen pixels and follow the zoom
## like the original; the geometry is built once and drawn by the GPU (LineLayer).

const SECTOR := 7.5
# grid levels (drawBoard): step, width, colour
const GRID := [[SECTOR, 3.2, Color(28 / 255.0, 40 / 255.0, 52 / 255.0, .95)], [SECTOR / 3, 1.7, Color(40 / 255.0, 54 / 255.0, 68 / 255.0, .8)],
	[.5, 1.0, Color(60 / 255.0, 74 / 255.0, 88 / 255.0, .55)], [.125, .7, Color(80 / 255.0, 94 / 255.0, 108 / 255.0, .4)]]

const HI_COL := Color(120 / 255.0, 214 / 255.0, 250 / 255.0, .95)   # a grid level picked in the legend

var camera: MapCamera
var _layers := {}       # name → LineLayer
var _grid: Array = []   # LineLayer per grid level (their style and fade; drawn by _gfield, on the ball by themselves)
var _gfield: GridField = null
var _half := Vector2.ZERO
var _built := false
var dpr := 1.0
var host: SubViewport          # the buffer this is drawn into, refreshed only when the view changes
var _key := ""
var vis_road := true    # the legend's switches (MapView.apply_vis): the style's fades never show a hidden kind
var vis_mway := true

## the look of the roads and motorways: 0 — yellow with a thin dark outline; 1 — clean amber, the small roads
## fading from afar, no outline; 2 — as 0, the outline only close up; 3 — light roads, amber motorways, the
## outline close up; 4 — muted roads, amber motorways with a soft glow
const TOLL_COL := Color("#c98a1f")   # toll motorways: a dark yellow, the motorway's whole width
static var road_style := 2   # the outline only close up: from afar it doubled every road into a ladder
const ROAD_COL := [
	["#f4b453", [6, 12, 18, .7], "#f6b94f", [6, 12, 18, .7]],
	["#d9a04a", [0, 0, 0, 0], "#f2b450", [0, 0, 0, 0]],
	["#f4b453", [6, 12, 18, .7], "#f6b94f", [6, 12, 18, .7]],
	["#efe3c8", [40, 28, 12, .6], "#f2a93b", [40, 24, 6, .75]],
	["#c9a66b", [0, 0, 0, 0], "#ffbe55", [255, 190, 85, .22]]]


static func _c(r: int, g: int, b: int, a: float = 1.0) -> Color:
	return Color(r / 255.0, g / 255.0, b / 255.0, a)


func _layer(name: String, _order: int, geometry: Dictionary, color: Color, w: float) -> LineLayer:
	var L := LineLayer.new(geometry, color, w)
	L.name = name
	add_child(L)
	_layers[name] = L
	return L


## lines: TRWorldGen.lines(); board: TRWorldGen.generate_board(); size: the world size (WX, WZ);
## own: the owner per texture pixel, mwh: the texture size (for the coastal walls)
func build(lines: Array, board: Dictionary, size: Vector2, own: PackedByteArray, mwh: Vector2i) -> void:
	for c in get_children():
		c.queue_free()
	_layers.clear()
	_grid.clear()
	var hx := size.x / 2
	var hz := size.y / 2
	# the board frame
	var fr := PackedVector2Array([Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz), Vector2(-hx, -hz)])
	var fm := LineLayer.build_geometry([fr])
	_layer("frame_glow", 10, fm, _c(92, 200, 242, .16), 6)
	_layer("frame", 11, fm, _c(120, 214, 248, .9), 1.4)
	# coastlines, then state borders
	var coast := []
	var borders := []
	for l in lines:
		(coast if l.a == 0 else borders).append(l.p)
	var cm := LineLayer.build_geometry(coast)
	_layer("coast_glow", 20, cm, _c(150, 220, 245, .22), 3.2)
	_layer("coast", 21, cm, _c(5, 12, 20, .92), 1.3)
	_half = Vector2(hx, hz)
	_gfield = GridField.new()
	add_child(_gfield)
	# the grid: finer levels first, a line of the next coarser level is not drawn again
	for k in [3, 2, 1, 0]:
		var st: float = GRID[k][0]
		var segs := []
		var nx := int(floor(size.x / st + 1e-6))
		var nz := int(floor(size.y / st + 1e-6))
		var skip := func(v: float) -> bool:
			if k == 0:
				return false
			var cs: float = GRID[k - 1][0]
			return absf(roundf(v / cs) * cs - v) < 1e-6
		for i in nx + 1:
			if not skip.call(i * st):
				segs.append(PackedVector2Array([Vector2(-hx + i * st, -hz), Vector2(-hx + i * st, hz)]))
		for i in nz + 1:
			if not skip.call(i * st):
				segs.append(PackedVector2Array([Vector2(-hx, -hz + i * st), Vector2(hx, -hz + i * st)]))
		var L := _layer("grid%d" % k, 30 + (3 - k), LineLayer.build_geometry(segs, false), GRID[k][2], GRID[k][1])
		_grid.append([k, L])
	# the state borders over the grid: where a border runs along a grid line the grid hid it (a broken line)
	_layer("borders", 34, LineLayer.build_geometry(borders), _c(6, 10, 14, .9), 1.25)
	# railways, roads, motorways (drawLogistics)
	var rails: Array = board.get("railways", [])
	var rm := LineLayer.build_geometry(rails)
	_layer("rail_case", 40, rm, _c(20, 10, 4, .55), 3)
	_layer("rail", 41, rm, Color("#6b3b1a"), 2)
	var roads := []
	var mways := []
	for h in board.get("roads", []):
		(mways if h.lv >= 3 else roads).append(h.p)
	var road_m := LineLayer.build_geometry(roads)
	_layer("road_case", 50, road_m, _c(6, 12, 18, .7), 3)   # the outline of a planned route: 1 px each side
	_layer("road", 51, road_m, Color("#f4b453"), 1.5)
	var mw_m := LineLayer.build_geometry(mways)
	_layer("mway_case", 52, mw_m, _c(6, 12, 18, .7), 3)
	_layer("mway", 53, mw_m, Color("#f6b94f"), 2)
	_built = true
	_key = ""
	road_colors()


## the colours of the road style (road_style); the widths and fades follow the zoom in _process_t
func road_colors() -> void:
	if not _layers.has("road"):
		return
	var S: Array = ROAD_COL[clampi(road_style, 0, ROAD_COL.size() - 1)]
	_layers.road.set_style(Color(S[0]), 1.5)
	_layers.road_case.set_style(_c(S[1][0], S[1][1], S[1][2], S[1][3]), 3)
	_layers.mway.set_style(Color(S[2]), 2)
	_layers.mway_case.set_style(_c(S[3][0], S[3][1], S[3][2], S[3][3]), 3)
	_key = ""


## pixels per world unit at the view centre (ppu of the original)
func ppu() -> float:
	if camera == null:
		return 40.0
	var a := camera.proj(Vector3(camera.tx, 0, camera.tz))
	var b := camera.proj(Vector3(camera.tx + 1, 0, camera.tz))
	return a.distance_to(b)


## «Країна»: the borders of the regions inside the states (InfReg); segs: [x1, z1, x2, z2]. Thinner and fainter
## than the states' own, fading in as the camera comes closer
func set_regions(segs: Array) -> void:
	for nm in ["regions"]:
		if _layers.has(nm):
			_layers[nm].queue_free()
			_layers.erase(nm)
	if segs.is_empty():
		return
	var pls := []
	for q in segs:
		pls.append(PackedFloat32Array([q[0], q[1], q[2], q[3]]))
	_layer("regions", 33, LineLayer.build_geometry(pls), _c(6, 10, 14, .5), .8)
	_key = ""


## road rules (SimCore.road_mark_segs): toll motorways (dark yellow, the whole width of the motorway) and the stretches
## closed to heavy vehicles (red); segs: [x1, z1, x2, z2, flags]
func set_marks(segs: Array) -> void:
	for nm in ["toll", "hban_case", "hban"]:
		if _layers.has(nm):
			_layers[nm].queue_free()
			_layers.erase(nm)
	var toll := []
	var ban := []
	for q in segs:
		var pl := PackedFloat32Array([q[0], q[1], q[2], q[3]])
		if int(q[4]) & 1:
			toll.append(pl)
		if int(q[4]) & 2:
			ban.append(pl)
	if toll.size():
		_layer("toll", 54, LineLayer.build_geometry(toll), TOLL_COL, 1)
	if ban.size():   # with a dark outline, as the roads have
		var bg := LineLayer.build_geometry(ban)
		_layer("hban_case", 55, bg, _c(6, 12, 18, .85), 4)
		_layer("hban", 56, bg, Color("#f0625f"), 2)
	# hidden from the legend as MapView.apply_vis would (the marks come once the game starts)
	if _layers.has("toll"):
		_layers.toll.visible = MapVis.vis("toll") and MapVis.vis("r3")
	if _layers.has("hban"):
		_layers.hban.visible = MapVis.vis("hban") and (MapVis.vis("r2") or MapVis.vis("r3"))
		_layers.hban_case.visible = _layers.hban.visible
	dirty()


func dirty() -> void:
	_key = ""


func _process(_delta: float) -> void:
	Perf.begin("map_overlay._process")
	_process_t(_delta)
	Perf.end("map_overlay._process")


func _process_t(_delta: float) -> void:
	if not _built or camera == null:
		return
	if Perf.off("overlay"):
		visible = false
	var vp := camera.get_camera_projection() * Projection(camera.get_camera_transform().affine_inverse())
	var scr := get_viewport_rect().size
	var key := "%s|%s|%s|%.3f" % [vp.x, vp.y, vp.w, scr.x * 7 + scr.y + dpr]
	key += "%s" % [vp.z]
	if key == _key:
		return
	_key = key
	if host != null:
		host.render_target_update_mode = SubViewport.UPDATE_ONCE
	for L in _layers.values():
		L.set_camera(vp, scr, camera.global_position)
	var d := camera.dist
	var zw := clampf(13.0 / d, 1.0, 3.2)          # drawBorders
	_layers.coast_glow.set_width(3.2 * zw * dpr)
	_layers.coast.set_width(1.3 * zw * dpr)
	_layers.borders.set_width(1.25 * zw * dpr)
	if _layers.has("regions"):
		var ra := clampf((60.0 - d) / 25.0, 0.0, 1.0)
		_layers.regions.set_width(.8 * zw * dpr)
		_layers.regions.set_alpha(ra)
	var p := ppu()
	# a level picked in the legend (MapVis.lf, UI.lf of the HTML version) is lit; its lines that a coarser
	# level holds (the geometry draws a line once) are lit with it
	var hk: int = {"sector": 0, "quarter": 1, "cell": 3}.get(MapVis.lf, -1)
	var hpx: float = GRID[hk][0] * p if hk >= 0 else 0.0
	for e in _grid:
		var k: int = e[0]
		var L: LineLayer = e[1]
		var px: float = GRID[k][0] * p
		var wk := clampf(.7 + p / 400, .7, 1.4)
		if hk >= 0 and k <= hk and hpx >= 6:
			L.set_style(HI_COL, (1.0 if hk == 3 else 1.8) * dpr * (1.0 if hk == 0 else wk))
			L.set_alpha(clampf((hpx - 6) / 8, 0, 1))
			continue
		if px < 7:
			L.visible = false
			continue
		L.set_style(GRID[k][2], GRID[k][1] * dpr * (1.0 if k == 0 else wk))
		L.set_alpha(clampf((px - 7) / 18, 0, 1))
	_grid_field(vp, scr)
	var zl := clampf(pow(12.0 / d, .6), .8, 3.6) * dpr   # drawLogistics
	var rw := 1.15 * zl
	_layers.rail_case.set_width(rw * 2.6)
	_layers.rail.set_width(rw * 1.85)
	# the roads in their style: near — 0 from afar, 1 once a road is ~2.5 px wide (an outline thinner than that
	# doubles the road into a ladder)
	var near := clampf((rw - 1.3 * dpr) / (1.2 * dpr), 0, 1)
	var a_case := 1.0
	var a_road := 1.0
	var mw := rw * 1.85
	var mcase := mw + 2 * dpr
	match road_style:
		1:
			a_case = 0.0
			a_road = lerpf(.55, 1.0, near)
			mw = rw * 2.0
		2:
			a_case = near
		3:
			a_case = near
			mw = rw * 2.0
			mcase = mw + 2 * dpr
		4:
			a_road = lerpf(.5, .9, near)
			mw = rw * 1.9
			mcase = rw * 5.5   # the glow
	_layers.road_case.set_width(rw + 2 * dpr)
	_layers.road.set_width(rw * (1.1 if road_style == 3 else 1.0))
	_layers.mway_case.set_width(mcase)
	_layers.mway.set_width(mw)
	_layers.road.set_alpha(a_road if vis_road else 0.0)
	_layers.road_case.set_alpha((a_case if road_style != 4 else 0.0) if vis_road else 0.0)
	_layers.mway.set_alpha(1.0 if vis_mway else 0.0)
	_layers.mway_case.set_alpha((1.0 if road_style == 4 else a_case) if vis_mway else 0.0)
	if _layers.has("toll"):
		_layers.toll.set_width(mw)
	if _layers.has("hban"):
		# the bans lie on ordinary roads (never on a motorway): as wide as the road and its outline
		_layers.hban.set_width(rw * (1.1 if road_style == 3 else 1.0))
		_layers.hban_case.set_width(rw + 2 * dpr)
		# the outline fades out from afar as the roads' does (hidden from the legend: it stays hidden)
		_layers.hban_case.set_alpha((a_case if road_style != 4 else 0.0) if _layers.hban.visible else 0.0)


## the grid levels drawn in one pass (overlay_grid.gdshader) with the styles and fades the levels' strokes got
## above; on the ball the strokes draw themselves
func _grid_field(vp: Projection, scr: Vector2) -> void:
	if _gfield == null:
		return
	_gfield.visible = not Globe.on
	if Globe.on:
		return
	var st := Vector4.ZERO
	var w := Vector4.ZERO
	var cols: Array = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
	for e in _grid:
		var k: int = e[0]
		var L: LineLayer = e[1]
		st[k] = GRID[k][0]
		w[k] = L.width_px
		if L.visible and L.alpha_k > 0:
			cols[k] = Vector4(L._color.r, L._color.g, L._color.b, L._color.a * L.alpha_k)
		L.visible = false
	var m := _gfield.mat
	m.set_shader_parameter("inv_vp", vp.inverse())
	m.set_shader_parameter("half_size", _half)
	m.set_shader_parameter("step_w", st)
	m.set_shader_parameter("width_px", w)
	m.set_shader_parameter("col", cols)
	_gfield.size = scr
	_gfield.queue_redraw()


class GridField extends Node2D:
	var mat := ShaderMaterial.new()
	var size := Vector2.ZERO

	func _init() -> void:
		mat.shader = load("res://shaders/overlay_grid.gdshader")
		material = mat

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)
