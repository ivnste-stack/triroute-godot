// The board grid (MapOverlay, drawBoard) in one pass over the screen instead of a stroke per level: each pixel
// finds its point on the board (the ray through it meets the plane y = 0) and how far, in screen pixels, the
// nearest line of each level is. The levels are composited finest first, as the strokes were; a level does not
// draw a line that a coarser level holds; the lines of a level cross without darkening (one stroke). Widths
// and the antialiased edge are those of overlay_line.gdshader.
shader_type canvas_item;

uniform mat4 inv_vp;              // inverse(projection × view)
uniform vec2 half_size;           // the board: -half..half in x and z
uniform vec4 step_w;              // the step of each level (0 = the coarsest)
uniform vec4 width_px;            // the width of each level, pixels
uniform vec4 col[4];              // rgb and alpha of each level (alpha 0: not drawn)

float cov(float w, float d) {
	return clamp((max(w, 1.0) * 0.5 + 0.7 - d) / 1.4, 0.0, 1.0) * min(w, 1.0);
}

// the distance in pixels to the nearest line of the level (u: the coordinate from the board's edge), or a
// large one where that line belongs to the coarser level
float dist(float u, float g, float st, float cs, float n) {
	float i = clamp(round(u / st), 0.0, n);
	float l = i * st;
	if (cs > 0.0 && abs(round(l / cs) * cs - l) < 1e-4)
		return 1e9;
	return abs(u - l) / max(g, 1e-9);
}

void fragment() {
	vec2 ndc = vec2(SCREEN_UV.x * 2.0 - 1.0, 1.0 - SCREEN_UV.y * 2.0);
	vec4 a = inv_vp * vec4(ndc, 0.0, 1.0);
	vec4 b = inv_vp * vec4(ndc, 0.5, 1.0);
	vec3 p0 = a.xyz / a.w, p1 = b.xyz / b.w;
	vec3 dr = p1 - p0;
	float t = abs(dr.y) > 1e-9 ? -p0.y / dr.y : -1.0;
	vec2 w = (p0 + dr * t).xz;
	vec2 u = w + half_size;
	vec2 gx = vec2(length(vec2(dFdx(w.x), dFdy(w.x))), length(vec2(dFdx(w.y), dFdy(w.y))));
	if (t < 0.0 || any(greaterThan(abs(w), half_size + 1e-3)))
		discard;
	vec3 rgb = vec3(0.0);
	float al = 0.0;
	for (int k = 3; k >= 0; k--) {
		vec4 c = col[k];
		if (c.a <= 0.0) continue;
		float st = step_w[k];
		float cs = k > 0 ? step_w[k - 1] : 0.0;
		vec2 n = floor(half_size * 2.0 / st + 1e-6);
		float wk = width_px[k];
		float cv = max(cov(wk, dist(u.x, gx.x, st, cs, n.x)), cov(wk, dist(u.y, gx.y, st, cs, n.y)));
		float ak = c.a * cv;
		rgb = c.rgb * ak + rgb * (1.0 - ak);
		al = ak + al * (1.0 - ak);
	}
	if (al <= 0.0) discard;
	COLOR = vec4(rgb / al, al);
}
