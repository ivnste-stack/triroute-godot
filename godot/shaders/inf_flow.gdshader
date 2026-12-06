// «Інфраструктура»: the networks' lines (InfLines): solid, opaque, with round ends, and pulses of light running
// along them, inside the line, from the enterprises that make what a network carries to those who use it.
// One MultiMesh instance a side of the lattice and a network on it, built once when the networks change: the
// vertex shader projects its ends with the camera matrix (like overlay_line.gdshader) and widens the quad in
// screen space, so moving the camera costs the CPU nothing; the pulses move by TIME.
// Per instance: INSTANCE_CUSTOM = the ends (a.x, a.z, b.x, b.z) in world units; COLOR = (the network's index
// in pal, code = own + 2 · slot + 32 · lines on the side + 512 · a is a hub + 1024 · b is + 2048 · the line's class
// + 8192 · its load in quarters of its capacity, km of the flow at a, at b; < 0: nothing flows). The higher the
// class, the wider the line; an overloaded one (its load 4 quarters and over) goes red.
// Round ends that overlap into clean joins; no casing.
shader_type canvas_item;
render_mode skip_vertex_transform;

uniform mat4 view_proj;
uniform vec2 screen;
uniform float w_own = 3.6;        // a line, px (the player's and the states' alike)
uniform float gap = 1.5;          // between the lines that share a side
uniform vec3 pal[8];
uniform float period = 170.0;    // km between two pulses
uniform float tail = 55.0;       // km of a pulse's fading tail
uniform float speed = 110.0;     // km a second
uniform float t = 0.0;           // seconds of the game running (stands on the pause)

uniform bool globe = false;
uniform vec3 g_k = vec3(.19, .19, 5.3);
uniform vec3 cam_pos;

varying vec2 v_p;        // (px along the side from a, px across from its axis)
varying float v_len;     // the side's length, px
varying float v_w;       // the line's width, px
varying vec2 v_u;        // km of the flow at a, at b
varying float v_k;       // the pulse's strength
varying vec3 v_c;

vec4 clip_of(vec2 p) {
	if (!globe)
		return view_proj * vec4(p.x, 0.0, p.y, 1.0);
	float lon = p.x * g_k.x, lat = -p.y * g_k.y;
	vec3 q = g_k.z * vec3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon));
	if (dot(q, cam_pos - q) < 0.0)
		return vec4(0.0, 0.0, 0.0, -1.0);
	return view_proj * vec4(q, 1.0);
}

// the unit quad: VERTEX = (t: 0 at a, 1 at b; side ±1)
void vertex() {
	vec2 hs = screen * 0.5;
	float code0 = COLOR.g + 0.25;
	float lb = floor(code0 / 8192.0);
	float cls = floor(mod(code0, 8192.0) / 2048.0);
	float code = mod(code0, 2048.0);
	float slot = floor(mod(code, 32.0) / 2.0);
	float n = max(floor(mod(code, 512.0) / 32.0), 1.0);
	bool hub_a = mod(code, 1024.0) >= 512.0, hub_b = code >= 1024.0;
	float w = w_own * (1.0 + 0.32 * cls);   // the higher the class, the wider
	float pitch = w_own * 1.35 + gap;
	float off = (slot - (n - 1.0) * 0.5) * pitch;
	float ext = w * 0.5 + 1.0;
	v_w = w;
	v_u = COLOR.ba;
	v_k = 0.55 + 0.1 * min(lb, 3.0);   // the fuller, the brighter the light
	int ci = int(COLOR.r + 0.5);
	vec3 c = pal[clamp(ci, 0, 7)];
	v_c = mix(c, vec3(0.42, 0.46, 0.5), 0.2) * 0.92;
	if (lb >= 4.0)
		v_c = mix(v_c, vec3(0.94, 0.38, 0.37), 0.7);   // overloaded
	else if (lb >= 3.0)
		v_c = mix(v_c, vec3(0.94, 0.38, 0.37), 0.25);   // nearly full
	const float EPS = 0.1;
	vec2 s = vec2(-1e5);
	v_p = vec2(0.0);
	v_len = 0.0;
	vec4 pa = clip_of(INSTANCE_CUSTOM.xy), pb = clip_of(INSTANCE_CUSTOM.zw);
	if ((pa.w >= EPS || pb.w >= EPS) && !(globe && (pa.w < EPS || pb.w < EPS))) {
		if (pa.w < EPS) pa = mix(pa, pb, (EPS - pa.w) / (pb.w - pa.w));
		if (pb.w < EPS) pb = mix(pb, pa, (EPS - pb.w) / (pa.w - pb.w));
		vec2 sa = pa.xy / pa.w * hs, sb = pb.xy / pb.w * hs;
		vec2 d0 = sb - sa;
		vec2 n0 = length(d0) > 1e-6 ? vec2(-d0.y, d0.x) / length(d0) : vec2(0.0, 1.0);
		// side by side at a hub; towards an end that is not one they come together (there a network goes on
		// alone on each side)
		sa += n0 * (hub_a || !hub_b ? off : 0.0);
		sb += n0 * (hub_b || !hub_a ? off : 0.0);
		vec2 d = sb - sa;
		float L = length(d);
		vec2 dn = L > 1e-6 ? d / L : vec2(1.0, 0.0);
		vec2 nn = vec2(-dn.y, dn.x);
		float e = VERTEX.x * 2.0 - 1.0;   // the round ends: the quad goes ext past each end
		s = mix(sa, sb, VERTEX.x) + dn * e * ext + nn * VERTEX.y * ext;
		v_p = vec2(VERTEX.x * L + e * ext, VERTEX.y * ext);
		v_len = L;
	}
	VERTEX = vec2(s.x + hs.x, hs.y - s.y);   // NDC → pixels, y down
	COLOR = vec4(1.0);
}

void fragment() {
	float dx = v_p.x < 0.0 ? -v_p.x : max(v_p.x - v_len, 0.0);
	float d = length(vec2(dx, v_p.y));
	float hw = v_w * 0.5;
	float a = clamp(hw + 0.5 - d, 0.0, 1.0);
	if (a <= 0.0) discard;
	{
		vec3 rgb = v_c;
		if (v_u.x >= 0.0) {
			float km = mix(v_u.x, v_u.y, clamp(v_p.x / max(v_len, 1e-3), 0.0, 1.0));
			float ph = mod(t * speed - km, period);   // km behind the pulse's head
			float p = (1.0 - smoothstep(0.0, tail, ph)) * smoothstep(period, period - 6.0, ph);
			float cc = 1.0 - clamp(d / hw, 0.0, 1.0);   // 1 on the axis, 0 at the edge: the light stays inside
			rgb = mix(rgb, vec3(1.0), p * v_k * (0.45 + 0.5 * cc));
		}
		COLOR = vec4(rgb, a);
	}
}
