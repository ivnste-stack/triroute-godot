// The open sea of the ball (MapView.set_globe): the part of the sphere the board does not cover — deep water
// like the board's own, a faint net of meridians and parallels, darker towards the ball's edge.
shader_type spatial;
render_mode unshaded, fog_disabled;

uniform float night = 0.0;
varying vec3 p;

void vertex() {
	p = VERTEX;
}

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void fragment() {
	vec3 n = normalize(p);
	float lat = asin(clamp(n.y, -1., 1.)), lon = atan(n.x, n.z);
	vec2 g = vec2(lon, lat) / (3.14159265 / 12.);   // every 15°
	vec2 d = abs(fract(g - .5) - .5) / max(fwidth(g), vec2(1e-5));
	float line = 1. - min(min(d.x, d.y), 1.);
	vec3 c = vec3(.03, .13, .24) * .92 + vec3(.25, .45, .6) * line * .07;
	float ndv = dot(n, normalize(CAMERA_POSITION_WORLD - p));
	c *= mix(.42, 1., smoothstep(0., .55, ndv));
	c = mix(c, c * vec3(.26, .33, .52) + vec3(.004, .01, .03), night);
	ALBEDO = srgb_to_linear(c);
}
