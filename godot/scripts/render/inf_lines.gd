class_name InfLines
extends Node2D
## «Інфраструктура»: the networks' lines on the map (shaders/inf_flow.gdshader). One MultiMesh instance a side
## of the lattice and a network on it, built when the networks (or the legend's toggles, or the flows every
## few days) change; the GPU projects and widens them, so the camera moving costs the CPU nothing. Drawn twice:
## the dark casing, then the colour (round ends that overlap into clean joins). The networks that share a side
## (by a town or an enterprise) run side by side.

static var _shader: Shader
static var _quad: ArrayMesh

var _mm: MultiMesh
var _case: MultiMeshInstance2D
var _fill: MultiMeshInstance2D
var _mc: ShaderMaterial
var _mf: ShaderMaterial
var _cam_key := ""


func _init() -> void:
	if _shader == null:
		_shader = load("res://shaders/inf_flow.gdshader")
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(0, -1), Vector2(1, -1), Vector2(1, 1), Vector2(0, 1)])
		arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		_quad = ArrayMesh.new()
		_quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_2D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = _quad
	_mm.custom_aabb = AABB(Vector3(-1e5, -1e5, -1), Vector3(2e5, 2e5, 2))   # the quads move in the shader
	var pal := PackedVector3Array()
	for k in InfRoads.ORDER:
		var c := Color(InfRoads.KINDS[k][3])
		pal.append(Vector3(c.r, c.g, c.b))
	while pal.size() < 8:
		pal.append(Vector3.ONE)
	_mc = ShaderMaterial.new()
	_mc.shader = _shader
	_mc.set_shader_parameter("casing", true)
	_mf = ShaderMaterial.new()
	_mf.shader = _shader
	for m in [_mc, _mf]:
		m.set_shader_parameter("pal", pal)
	_case = MultiMeshInstance2D.new()
	_case.multimesh = _mm
	_case.material = _mc
	add_child(_case)
	_fill = MultiMeshInstance2D.new()
	_fill.multimesh = _mm
	_fill.material = _mf
	add_child(_fill)


## sides: [node a, node b, [[kind, the player's], …]]; flow: kind → {node: km}; xz: node → its world point;
## hubs: the nodes where networks share sides (towns, enterprises): the lines run side by side there and come
## together towards the other end
func build(sides: Array, flow: Dictionary, xz: Callable, hubs: Dictionary) -> void:
	var buf := PackedFloat32Array()
	var n := 0
	for sd in sides:
		var m := (sd[2] as Array).size()
		n += m * (2 if m > 1 and hubs.has(sd[0]) != hubs.has(sd[1]) else 1)
	buf.resize(n * 16)
	var o := 0
	var ki := {}
	for i in InfRoads.ORDER.size():
		ki[InfRoads.ORDER[i]] = float(i)
	for sd in sides:
		var a: Vector2 = xz.call(sd[0])
		var b: Vector2 = xz.call(sd[1])
		var ks: Array = sd[2]
		var m := ks.size()
		var ha: bool = hubs.has(sd[0])
		var hb: bool = hubs.has(sd[1])
		for s in m:
			var kind: String = ks[s][0]
			var D: Dictionary = flow.get(kind, {})
			var da: float = float(D.get(sd[0], -1.0))
			var db: float = float(D.get(sd[1], -1.0))
			if da < 0 or db < 0:
				da = -1.0
				db = -1.0
			var code := (1.0 if ks[s][1] else 0.0) + 2.0 * s + 32.0 * m
			if m > 1 and ha != hb:
				# side by side from the hub for most of the way, then together into the other end
				var t := MERGE if ha else 1.0 - MERGE
				var c := a.lerp(b, t)
				var dc := lerpf(da, db, t) if da >= 0 else -1.0
				o = _put(buf, o, ki[kind], code + (1536.0 if ha else 1024.0), da, dc, a, c)
				o = _put(buf, o, ki[kind], code + (512.0 if ha else 1536.0), dc, db, c, b)
			else:
				o = _put(buf, o, ki[kind], code + (512.0 if ha else 0.0) + (1024.0 if hb else 0.0), da, db, a, b)
	_mm.instance_count = n
	if n:
		_mm.buffer = buf
	visible = n > 0


const MERGE := .6   # the share of a side by a hub the networks on it run side by side


## one instance: the transform (identity: the shader places the quad), the colour (the data), the ends
static func _put(buf: PackedFloat32Array, o: int, k: float, code: float, ua: float, ub: float, a: Vector2, b: Vector2) -> int:
	buf[o] = 1.0
	buf[o + 5] = 1.0
	buf[o + 8] = k
	buf[o + 9] = code
	buf[o + 10] = ua
	buf[o + 11] = ub
	buf[o + 12] = a.x
	buf[o + 13] = a.y
	buf[o + 14] = b.x
	buf[o + 15] = b.y
	return o + 16


## the camera: its matrix and the lines' widths (px)
func set_camera(camera: MapCamera, screen: Vector2, w_own: float) -> void:
	var vp := camera.get_camera_projection() * Projection(camera.get_camera_transform().affine_inverse())
	var key := "%s|%s|%.2f|%s" % [vp, screen, w_own, Globe.on]
	if key == _cam_key:
		return
	_cam_key = key
	for m in [_mc, _mf]:
		m.set_shader_parameter("view_proj", vp)
		m.set_shader_parameter("screen", screen)
		m.set_shader_parameter("w_own", w_own)
		m.set_shader_parameter("w_state", maxf(w_own * .62, 2.0))
		m.set_shader_parameter("gap", maxf(w_own * .3, 1.5))
		m.set_shader_parameter("globe", Globe.on)
		m.set_shader_parameter("g_k", Vector3(Globe.ax, Globe.az, Globe.R))
		m.set_shader_parameter("cam_pos", camera.global_position)
