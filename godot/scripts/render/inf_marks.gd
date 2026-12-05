class_name InfMarks
extends Node2D
## «Інфраструктура»: the marks on the map — the enterprises out of town, the settlements' diamonds and their
## names — as TownLayer draws the logistics' towns: every picture drawn once into an atlas (a SubViewport,
## again only when the world or the legend change), the whole layer one MultiMesh with an instance a mark.
## The GPU projects each mark's place with the camera's matrix and hides it out of its range of distances,
## so moving the camera costs the CPU nothing.

const ATLAS_W := 2048

## a picture of the atlas that draws itself with a function
class Piece extends Node2D:
	var fn: Callable

	func _draw() -> void:
		if fn.is_valid():
			fn.call(self)


static var _shader: Shader

var _atlas: SubViewport
var _mmi: MultiMeshInstance2D
var _mat: ShaderMaterial
var _cam_key := ""


func _ready() -> void:
	_atlas = SubViewport.new()
	_atlas.transparent_bg = true
	_atlas.disable_3d = true
	_atlas.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_atlas.size = Vector2i(ATLAS_W, 64)
	add_child(_atlas)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var q := ArrayMesh.new()
	q.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mm.mesh = q
	mm.custom_aabb = AABB(Vector3(-1e5, -1e5, -1), Vector3(2e5, 2e5, 2))   # the quads move in the shader
	_mmi = MultiMeshInstance2D.new()
	_mmi.multimesh = mm
	_mmi.texture = _atlas.get_texture()
	_mmi.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """shader_type canvas_item;
render_mode skip_vertex_transform, blend_premul_alpha;
// a mark: INSTANCE_CUSTOM = (its place x, z on the board; shown from, up to the camera's distance); the instance's
// transform = its picture's rectangle round the place, in pixels; COLOR = the picture in the atlas (u, v, w, h)
uniform mat4 view_proj;
uniform vec2 screen;
uniform float dist;
uniform bool globe = false;
uniform vec3 g_k = vec3(.19, .19, 5.3);
uniform vec3 cam_pos;
varying vec4 r;
vec4 clip_of(vec2 p) {
	if (!globe)
		return view_proj * vec4(p.x, 0.0, p.y, 1.0);
	float lon = p.x * g_k.x, lat = -p.y * g_k.y;
	vec3 q = g_k.z * vec3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon));
	if (dot(q, cam_pos - q) < 0.0)
		return vec4(0.0, 0.0, 0.0, -1.0);
	return view_proj * vec4(q, 1.0);
}
void vertex() {
	r = COLOR;
	vec4 c = INSTANCE_CUSTOM;
	vec2 hs = screen * 0.5;
	vec4 p = clip_of(c.xy);
	vec2 s = p.xy / max(p.w, 1e-4) * hs;
	vec2 a = floor(vec2(s.x + hs.x, hs.y - s.y) + 0.5);   // a whole pixel: the pictures stay sharp
	vec2 loc = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	bool on = p.w > 0.1 && dist >= c.z && dist < c.w;
	VERTEX = on ? a + loc : vec2(-1e5);
	COLOR = vec4(1.0);
}
void fragment() { COLOR = textureLod(TEXTURE, r.xy + UV * r.zw, 0.0); }
"""
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_mmi.material = _mat
	add_child(_mmi)


## marks: [picture key, its drawing (Callable(CanvasItem)), its rectangle round the place (px), x, z, from, up
## to the camera's distance], in the order they are drawn (the later over the earlier); a picture is drawn
## once for every mark with its key
func build(marks: Array) -> void:
	if _atlas == null:
		return
	for c in _atlas.get_children():
		_atlas.remove_child(c)
		c.queue_free()
	var pics := {}   # key → [fn, bounds, at]
	for m in marks:
		if not pics.has(m[0]):
			var b0: Rect2 = m[2]
			var p0 := b0.position.floor()
			pics[m[0]] = [m[1], Rect2(p0, (b0.end - p0).ceil()), Vector2.ZERO]
	# shelf packing, the tallest first
	var keys := pics.keys()
	keys.sort_custom(func(a, b): return pics[a][1].size.y > pics[b][1].size.y)
	var x := 0.0
	var y := 0.0
	var row := 0.0
	for k in keys:
		var b: Rect2 = pics[k][1]
		if x + b.size.x > ATLAS_W:
			x = 0
			y += row + 2
			row = 0
		pics[k][2] = Vector2(x, y)
		x += b.size.x + 2
		row = maxf(row, b.size.y)
	var H := maxi(int(ceilf(y + row + 2)), 4)
	_atlas.size = Vector2i(ATLAS_W, H)
	for k in keys:
		var n := Piece.new()
		n.fn = pics[k][0]
		n.position = pics[k][2] - pics[k][1].position
		_atlas.add_child(n)
	var buf := PackedFloat32Array()
	buf.resize(marks.size() * 16)
	var o := 0
	for m in marks:
		var P: Array = pics[m[0]]
		var b: Rect2 = P[1]
		var at: Vector2 = P[2]
		buf[o] = b.size.x        # the transform: the picture's rectangle round the place
		buf[o + 3] = b.position.x
		buf[o + 5] = b.size.y
		buf[o + 7] = b.position.y
		buf[o + 8] = at.x / ATLAS_W   # the colour: where the picture is in the atlas
		buf[o + 9] = at.y / H
		buf[o + 10] = b.size.x / ATLAS_W
		buf[o + 11] = b.size.y / H
		buf[o + 12] = m[3]
		buf[o + 13] = m[4]
		buf[o + 14] = m[5]
		buf[o + 15] = m[6]
		o += 16
	_mmi.multimesh.instance_count = marks.size()
	if marks.size():
		_mmi.multimesh.buffer = buf
	_atlas.render_target_update_mode = SubViewport.UPDATE_ONCE


func set_camera(camera: MapCamera, screen: Vector2) -> void:
	var vp := camera.get_camera_projection() * Projection(camera.get_camera_transform().affine_inverse())
	var key := "%s|%s|%.3f|%s" % [vp, screen, camera.dist, Globe.on]
	if key == _cam_key:
		return
	_cam_key = key
	_mat.set_shader_parameter("view_proj", vp)
	_mat.set_shader_parameter("screen", screen)
	_mat.set_shader_parameter("dist", camera.dist)
	_mat.set_shader_parameter("globe", Globe.on)
	_mat.set_shader_parameter("g_k", Vector3(Globe.ax, Globe.az, Globe.R))
	_mat.set_shader_parameter("cam_pos", camera.global_position)
