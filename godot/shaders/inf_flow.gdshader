// «Інфраструктура»: the networks' lines (InfLayer): solid, with pulses of light running along them from the
// enterprises that make what a network carries to those who use it, within the line's width. A quad a side of the lattice, built on the
// CPU in screen space when the camera moves; the pulses move here, by TIME, so nothing is redrawn for them.
// UV.x: km along the flow from the nearest maker (< 0: nothing flows there); UV.y: -1 … 1 across the quad.
// COLOR.a: 1 the player's line, less a state's (thinner, dimmer).
shader_type canvas_item;

uniform float core_own = 0.3;    // the line's half-width as a share of the quad's
uniform float core_state = 0.18;
uniform float period = 170.0;    // km between two pulses
uniform float tail = 55.0;       // km of a pulse's fading tail
uniform float speed = 110.0;     // km a second

void fragment() {
	float a = abs(UV.y);
	float px = fwidth(UV.y) * 0.75;
	bool own = COLOR.a > 0.9;
	float core = own ? core_own : core_state;
	float line = 1.0 - smoothstep(core - px, core + px, a);
	float p = 0.0;
	if (UV.x >= 0.0) {
		float ph = mod(TIME * speed - UV.x, period);   // km behind the pulse's head
		p = (1.0 - smoothstep(0.0, tail, ph)) * smoothstep(period, period - 6.0, ph);
	}
	float k = own ? 1.0 : 0.6;
	float c = 1.0 - clamp(a / core, 0.0, 1.0);              // 1 on the line's axis, 0 at its edge: the light stays inside
	vec3 rgb = mix(COLOR.rgb, vec3(1.0), p * k * (0.45 + 0.5 * c));
	COLOR = vec4(rgb, line * max(COLOR.a, p * k));
}
