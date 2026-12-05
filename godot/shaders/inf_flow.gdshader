// «Інфраструктура»: the networks' lines (InfLayer): solid, with pulses of light running along them from the
// enterprises that make what a network carries to those who use it. A quad a side of the lattice, built on the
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
	float g = max(0.0, (a - core) / (1.0 - core));          // 0 at the line's edge, 1 at the quad's
	float halo = p * k * exp(-g * 3.2) * (1.0 - smoothstep(0.85, 1.0, g));
	vec3 rgb = mix(COLOR.rgb, vec3(1.0), p * k * 0.85);
	vec3 glow = mix(COLOR.rgb, vec3(1.0), 0.35);
	COLOR = vec4(mix(glow, rgb, line), max(line * max(COLOR.a, p * k), halo));
}
