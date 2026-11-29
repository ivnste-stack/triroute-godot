// The air round the ball (MapView.set_globe): a thin blue glow at its edge, added over the background.
shader_type spatial;
render_mode unshaded, fog_disabled, blend_add, cull_front, depth_draw_never;

uniform float R = 5.3;      // the ball's radius
uniform float night = 0.0;
varying vec3 p;

void vertex() {
	p = VERTEX;
}

void fragment() {
	// the back of a slightly larger sphere: brightest just outside the ball's edge, fading outwards
	vec3 o = CAMERA_POSITION_WORLD;
	vec3 d = normalize(p - o);
	float b = dot(o, d);
	float miss = sqrt(max(dot(o, o) - b * b, 0.));   // how far the view ray passes from the centre
	float k = smoothstep(R * 1.045, R * .998, miss) * smoothstep(R * .93, R * 1.0, miss);
	ALBEDO = vec3(.14, .34, .62) * k * k * .8 * (1. - night * .6);
}
