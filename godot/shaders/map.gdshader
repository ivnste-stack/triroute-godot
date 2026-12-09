// Map surface: port of the HTML version's map fragment shader (legacy/src/04-map.js, FSsrc, board lattice).
// The whole board is one plane; land, sea, state colours, border shading, sun glints and the board frame
// all come from the textures built by TRWorldGen.build_textures(). The shader works in sRGB like the
// original (WebGL writes sRGB directly) and converts to linear only at the very end.
// Not ported because the board never uses them: the coastal wall slab (wallOff=1 on the board),
// the occupation hatching (hasOcc), the fine logistics grid (lgrid: only off the board).
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform float haze = 1.0;   // the distance haze (0 in the map editor: the whole board stays clear)

uniform sampler2D t0 : filter_linear_mipmap_anisotropic, repeat_disable;   // terrain: coast/height, diagonal, light, noise
uniform sampler2D tb : filter_linear_mipmap_anisotropic, repeat_disable;   // distance to a state border
uniform sampler2D t1 : filter_nearest, repeat_disable;                     // state id + 1 (R8)
uniform float triS = 10.0;
uniform bool zones_on = false;   // «Держава», the layer of natural resources: forest, stone, fertile soil
uniform sampler2D tZ : filter_nearest, repeat_disable;   // a byte a triangle: 0 none, else the zone's colour in zcol
uniform vec3 zcol[24];
uniform bool occ_on = false;   // «Держава»: the occupied (hatched in the holder's colour) and annexed triangles
uniform sampler2D tO : filter_nearest, repeat_disable;   // one byte a triangle: holder + 1 (+128: annexed)
uniform bool front_on = false;   // «Фронт»: the land by its holders, cell by cell, the taking shown as it goes
uniform sampler2D tF : filter_nearest, repeat_disable;   // 4 bytes a lattice square: owner + 1, taker + 1, progress, units
uniform vec2 MWH = vec2(1800.0, 1200.0);    // texture size
uniform vec2 WSZ = vec2(22.5, 15.0);        // world size
uniform vec3 col[120];
// the part of the world in play (MapView.focus_set): 1 for a state in play; out of play the land is dark, by
// the state of the pixel itself (sharp along the border), not by the lattice triangle
uniform bool focus_on = false;
uniform float foc[120];
uniform int hov = -1;
uniform int sel = -1;
uniform float glint = 1.0;
// the coastal walls (WallMesh) hang from the coast this far down (0: no walls); the water's depth is written
// well below them, so land in front of a wall hides it and water lets it show
uniform float wall_h = 0.0;   // slow glints on the water triangles (settings)

uniform float night = 0.0;   // the test day and night: 0 day … 1 night
// the map editor: its lattice is drawn at once, before the textures are built again (MapEditor):
// one texel a square, r / g the owner of the half h0 / h1 (0 sea, state id + 1, 121 neutral), b the diagonal
uniform bool edit_on = false;
uniform bool ed_deep = false;   // the editor's sea all deep (an empty ocean before its textures are built)
uniform sampler2D tE : filter_nearest, repeat_disable;
uniform vec2 SQWH = vec2(180.0, 120.0);

// the map as a ball (Globe.gd, MapView.set_globe): the board's mesh is bent onto a sphere about the origin;
// the textures are read at the board's own point (wp), the picture is drawn where it lies on the ball (gp)
uniform bool globe = false;
uniform vec3 g_k = vec3(.19, .19, 5.3);   // radians of longitude, of latitude a world unit; the radius

varying vec3 wp;
varying vec3 gp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	gp = wp;
	if (globe) {
		float lon = wp.x * g_k.x, lat = -wp.z * g_k.y;
		gp = g_k.z * vec3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon));
		VERTEX = gp;
	}
}

float gridl(vec2 p, float s, float w) {
	vec2 q = p / s;
	vec2 g = abs(fract(q - .5) - .5) / fwidth(q);
	return 1. - min(min(g.x, g.y) / w, 1.);
}
uint idAt(vec2 uv) {
	return uint(round(textureLod(t1, uv, 0.).r * 255.0)) & 127u;
}
float hsh(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
vec3 cc(uint id) {
	return id >= 122u ? vec3(.36, .385, .41) : id == 121u ? vec3(.50, .50, .47) : id > 0u ? col[int(id) - 1] : vec3(.42, .45, .48);
}
vec4 edAt(vec2 fl) {
	return texelFetch(tE, ivec2(clamp(fl, vec2(0.), SQWH - 1.)), 0);
}
float diagAt(vec2 fl) {
	return edit_on ? edAt(fl).b : textureLod(t0, (fl + .5) * triS / MWH, 0.).g;
}
// the colour of the lattice triangle that holds q (in lattice squares): sea by depth, land by state, glints;
// bd (distance to a state border) and hatch are the pixel's own. land: 1 on land
bool inPlay(uint id) {
	return id > 0u && id < 121u && foc[int(id) - 1] > .5;
}
// how much of the pixel is in play: the four state texels around it blended (bilinear) and cut at a half, so the
// edge of the dark runs smooth along a slanted border instead of in texel steps. pid: the state in play nearest
float playAt(vec2 uv, out uint pid) {
	vec2 ts = vec2(textureSize(t1, 0));
	vec2 t = uv * ts - .5;
	vec2 i0 = floor(t), f = t - i0;
	float s = 0., best = -1.;
	pid = 0u;
	for (int k = 0; k < 4; k++) {
		vec2 o = vec2(float(k & 1), float(k >> 1));
		uint id = uint(round(texelFetch(t1, ivec2(clamp(i0 + o, vec2(0.), ts - 1.)), 0).r * 255.)) & 127u;
		float w = mix(1. - f.x, f.x, o.x) * mix(1. - f.y, f.y, o.y);
		if (inPlay(id)) {
			s += w;
			if (w > best) {
				best = w;
				pid = id;
			}
		}
	}
	return s;
}
vec3 triCol(vec2 q, float bd, float hatch, vec2 puv, float play, uint ppid, out float land) {
	vec2 fl = floor(q), fr = q - fl;
	float dg = diagAt(fl);
	float tup;
	vec2 cc_;
	if (dg > .5) {
		tup = step(fr.y, fr.x);
		cc_ = mix(vec2(1. / 3., 2. / 3.), vec2(2. / 3., 1. / 3.), tup);
	} else {
		tup = step(1., fr.x + fr.y);
		cc_ = mix(vec2(1. / 3.), vec2(2. / 3.), tup);
	}
	vec2 tcuv = clamp((fl + cc_) * triS / MWH, 0., 1.);
	float tH = hsh(fl * vec2(1.13, .91) + tup * vec2(.37, .71));
	float h = textureLod(t0, tcuv, 0.).r;
	uint eid = 0u;
	if (edit_on) {   // the half: across the diagonal "\\" tup 1 is h0, across "/" it is h1
		vec4 e = edAt(fl);
		eid = uint(round((dg > .5 ? (tup > .5 ? e.r : e.g) : (tup > .5 ? e.g : e.r)) * 255.));
		h = eid > 0u ? max(h, .01) : (ed_deep ? -.9 : min(h, -.035));
	}
	land = step(0., h);
	// ---- sea
	float depth = clamp(-h, 0., 1.);
	vec3 deep = vec3(.03, .13, .24), mid = vec3(.06, .27, .42), shal = vec3(.16, .52, .66);
	vec3 w = mix(shal, mid, smoothstep(0., .18, depth));
	w = mix(w, deep, smoothstep(.18, .85, depth));
	w += vec3(.12, .22, .24) * exp(-depth * 45.);
	w = w * (.84 + .32 * tH) + vec3(0., .035, .045) * (tH - .5);
	// ---- the swell: slow light bands run across the water triangle by triangle (each triangle one shade, the
	// low-poly look kept), two crossing swells and a brighter crest now and then; deep water barely, the
	// shelf more. A few sines a pixel: no cost to speak of
	if (glint > 0.) {
		vec2 kc = (fl + cc_) * triS / MWH * WSZ;   // the triangle's centre in world units
		float s1 = sin(dot(kc, vec2(1.35, .82)) - TIME * .62);
		float s2 = sin(dot(kc, vec2(-.58, 1.47)) - TIME * .41 + 1.7);
		float sw = s1 * .6 + s2 * .4;
		float crest = pow(max(0., sin(dot(kc, vec2(.74, .45)) - TIME * .95 + tH * .8)), 10.);
		float sk = glint * smoothstep(0., .03, depth) * (1. - .45 * smoothstep(.3, .9, depth));
		w *= 1. + .075 * sw * sk;
		w += vec3(.06, .12, .14) * crest * sk;
	}
	// ---- glints: now and then a water triangle slowly lights up (or darkens a little) and slowly returns.
	// Every triangle has its own slow cycle (26…46 s) and is lit only in a short part of it (4…8 s);
	// only one in five takes part, so at any moment just a few are changing
	if (glint > 0.) {
		vec2 k = fl + tup * vec2(.5, .25);
		float g1 = hsh(k * vec2(3.17, 1.93) + 11.3), g2 = hsh(k * vec2(7.31, 4.77) + 2.9), g3 = hsh(k * vec2(2.71, 8.13) + 5.7);
		float per = 26. + 20. * g1;
		float ph = fract(TIME / per + g2);
		float win = .12 + .06 * g3;
		float e = ph < win ? sin(3.14159265 * ph / win) : 0.;
		e = e * e * step(.8, hsh(k * vec2(5.53, 3.11) + 7.7));
		e *= glint * smoothstep(.0, .04, depth);
		if (g3 > .72) {
			w *= 1. - .16 * e;   // a darker patch
		} else {
			w += vec3(.07, .13, .16) * e;
		}
	}
	// ---- land: state colour
	uint id = edit_on ? eid : idAt(tcuv);
	vec3 L = cc(id);
	if (focus_on && !edit_on) {   // out of play: dark by the pixel's own place; in play: its colour, whatever the triangle's
		vec3 Lp = inPlay(id) || ppid == 0u ? L : cc(ppid);
		L = mix(vec3(.1, .12, .15), Lp, play);
	}
	if (zones_on && !edit_on && land > .5) {
		int hz = dg > .5 ? int(1. - tup) : int(tup);
		uint zc = uint(round(texelFetch(tZ, ivec2(int(fl.x) * 2 + hz, int(fl.y)), 0).r * 255.));
		if (zc > 0u && zc < 24u) {
			L = mix(L, zcol[zc], .84);
		}
	}
	if (occ_on && !edit_on && land > .5) {
		int hh = dg > .5 ? int(1. - tup) : int(tup);
		uint o = uint(round(texelFetch(tO, ivec2(int(fl.x) * 2 + hh, int(fl.y)), 0).r * 255.));
		uint oc = o & 127u;
		bool shown = !focus_on || inPlay(oc) || inPlay(id);   // with the licence's dark: where the player's land is in it
		if (o >= 128u && shown) {
			id = oc;   // annexed: the new owner's land
			L = cc(id);
		} else if (o > 0u && shown) {   // occupied: the holder's colour in stripes over the owner's
			vec2 sp = puv * MWH;
			float st = step(.5, fract((sp.x + sp.y) / 7.));
			L = mix(cc(o), L, st * .55);
		}
	}
	uint su = uint(sel + 1), hu = uint(hov + 1);
	float fs = sel < 0 ? 0. : float(id == su);
	if (id == 121u) {
		L *= hatch;
	}
	float fh = hov < 0 ? 0. : float(id == hu);
	L *= mix(1., mix(.88, 1., smoothstep(1.6, 12., bd)), play);   // no shade by the borders in the dark
	L *= mix(1., .95 + .1 * tH, play);   // the dark of the countries out of play: one even tone
	L += vec3(.06) * fh;
	L = mix(L, L * 1.08 + vec3(.03, .05, .07) + vec3(.35, .7, .9) * (1. - smoothstep(1.2, 14., bd)) * (.35 + .12 * sin(TIME * 3.)), fs);
	return mix(w, L, land);
}
// «Фронт»: a cell (a square of the lattice, both its triangles) in its owner's colour; one being taken: the
// taker's colour grows from its middle as far as it got; a dark line where two owners meet
uint frOwn(vec2 s) {
	if (s.x < 0. || s.y < 0. || s.x >= SQWH.x || s.y >= SQWH.y) {
		return 0u;
	}
	return uint(round(texelFetch(tF, ivec2(s), 0).r * 255.));
}
vec3 frontCol(vec2 q) {
	vec2 fl = floor(q), fr = q - fl;
	vec2 px = max(fwidth(q), vec2(1e-5));
	vec4 e = texelFetch(tF, ivec2(fl), 0);
	uint o = uint(round(e.r * 255.));
	vec3 L = cc(o) * (.96 + .08 * hsh(fl * vec2(1.13, .91)));
	// the units in it: the more, the darker (100 the darkest); over 100 it glows — a pulsing light from its
	// middle and a bright rim
	float n = e.a * 255.;
	L *= 1. - .5 * smoothstep(0., 100., n);
	if (n > 100.5) {
		float ph = .5 + .5 * sin(TIME * 4. + hsh(fl) * 6.28);
		float k = smoothstep(100., 180., n);
		float rim = max(abs(fr.x - .5), abs(fr.y - .5)) * 2.;
		vec3 hot = mix(cc(o), vec3(1.), .55);
		L = mix(L, hot, (.35 + .3 * ph) * (1. - rim * .6) * (.6 + .4 * k));
		L += hot * smoothstep(.72, .98, rim) * (.35 + .35 * ph);
	}
	uint b = uint(round(e.g * 255.));
	if (b > 0u) {
		float m = max(abs(fr.x - .5) / px.x, abs(fr.y - .5) / px.y);   // in pixels from the middle
		float r = e.b * .5 / max(px.x, px.y);
		float in_ = 1. - smoothstep(r - .7, r + .7, m);
		L = mix(L, mix(cc(b), vec3(1.), .12), in_ * .85);
		L = mix(L, cc(b) * .55, (1. - smoothstep(.5, 1.5, abs(m - r))) * step(.5, r) * .7);   // its edge
	}
	// where the cell's owner differs from a neighbour's: a dark line along that side (half on each side)
	float ln = 0.;
	vec4 dd = vec4(fr.x / px.x, (1. - fr.x) / px.x, fr.y / px.y, (1. - fr.y) / px.y);
	uint nl = frOwn(fl + vec2(-1., 0.)), nr = frOwn(fl + vec2(1., 0.)), nu = frOwn(fl + vec2(0., -1.)), nd = frOwn(fl + vec2(0., 1.));
	if (nl > 0u && nl != o) { ln = max(ln, 1. - smoothstep(.4, 1.3, dd.x)); }
	if (nr > 0u && nr != o) { ln = max(ln, 1. - smoothstep(.4, 1.3, dd.y)); }
	if (nu > 0u && nu != o) { ln = max(ln, 1. - smoothstep(.4, 1.3, dd.z)); }
	if (nd > 0u && nd != o) { ln = max(ln, 1. - smoothstep(.4, 1.3, dd.w)); }
	return mix(L, L * .35, ln);
}
vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void fragment() {
	vec2 half_w = WSZ * .5;
	vec2 uv = (wp.xz + half_w) / WSZ;
	vec3 bg = vec3(.022, .038, .055);
	vec3 c;
	vec2 gq = wp.xz + half_w;
	float g1 = gridl(gq, .5, 1.), g2 = gridl(gq, 2.5, 1.2);
	vec2 e2 = min(uv, 1. - uv) * WSZ;
	float sd = min(e2.x, e2.y);
	float fe = max(fwidth(sd), 1e-5);
	float mask = smoothstep(-fe * .6, fe * .6, sd);
	vec3 cf;
	{
		vec2 d = max(abs(wp.xz) - half_w, 0.);
		float dd = length(d);
		cf = bg + vec3(.25, .45, .6) * (g1 * .05 + g2 * .1);
		// a soft shadow under the board and a faint blue halo, both fading out exponentially: no edge where
		// a falloff ends (smoothstep over 0.9 left a visible band around the board)
		cf *= 1. - .6 * exp(-dd * 2.4);
		cf += vec3(.03, .085, .14) * exp(-dd * 3.2) * .55;
		if (globe) {
			cf = vec3(.03, .13, .24) * .92;   // on the ball the board's edge meets the open sea (globe_sea.gdshader)
		}
	}
	c = cf;
	float is_land = 0.;
	if (sd > -fe * 2.) {
		uv = clamp(uv, 0., 1.);
		float bd = texture(tb, uv).r;
		// the hatching of id 121 (per pixel: its stripes do not follow the triangles)
		vec2 hp = wp.xz * 55.;
		float hst = abs(fract((hp.x + hp.y) * .5) - .5);
		float hsw = fwidth((hp.x + hp.y) * .5);
		float hatch = 1. - .14 * (1. - smoothstep(.12, .12 + hsw * 1.5, hst)) * (1. - smoothstep(.15, .4, hsw));
		// the lattice triangle of this pixel and its colour
		vec2 q = uv * MWH / triS;
		float land;
		uint ppid = 0u;
		float play = 1.;
		if (focus_on && !edit_on) {   // the edge of the dark: half a pixel soft, at any zoom
			float pf = playAt(uv, ppid);
			float aw = max(fwidth(pf) * .5, 1e-4);
			play = smoothstep(.5 - aw, .5 + aw, pf);
		}
		vec3 tri = triCol(q, bd, hatch, uv, play, ppid, land);
		// the edges of the triangles smoothed in the shader itself: the nearest edge (a side of the square or its
		// drawn diagonal) in screen pixels, and within half a pixel of it the triangle across it mixed in — smooth
		// at any zoom without rendering the map larger
		vec2 fl = floor(q), fr = q - fl;
		float dg = diagAt(fl);
		float sdg = dg > .5 ? fr.x - fr.y : fr.x + fr.y - 1.;
		float pdg = abs(sdg) / max(fwidth(sdg), 1e-6);
		float sx = fr.x - .5, sy = fr.y - .5;
		float px_ = (.5 - abs(sx)) / max(fwidth(q.x), 1e-6);
		float py_ = (.5 - abs(sy)) / max(fwidth(q.y), 1e-6);
		float pm = min(pdg, min(px_, py_));
		c = tri;
		if (pm < .5) {
			vec2 qn;
			if (pm == pdg) {
				vec2 dir = dg > .5 ? vec2(1., -1.) : vec2(1., 1.);
				qn = q - sign(sdg) * dir * (abs(sdg) + .01) * .5;
			} else if (pm == px_) {
				qn = vec2(sx > 0. ? fl.x + 1.01 : fl.x - .01, q.y);
			} else {
				qn = vec2(q.x, sy > 0. ? fl.y + 1.01 : fl.y - .01);
			}
			float ln;
			vec3 nb = triCol(qn, bd, hatch, uv, play, ppid, ln);
			float k = .5 - pm;
			c = mix(tri, nb, k);
			land = mix(land, ln, k);
		}
		land = step(.5, land);
		// ---- the surf: thin light lines run in to the coast and fade at the shore (the pixel's own height, not
		// the triangle's, so they follow the coastline smoothly)
		if (glint > 0. && land < .5 && !edit_on) {
			float hp = texture(t0, uv).r;
			if (hp < 0. && hp > -.07) {
				float d = -hp;
				float sp = wp.x * .9 + wp.z * .7;
				float rl = sin(d * 190. + TIME * 2.1 + sin(sp + TIME * .3) * 1.4);
				float fo = smoothstep(.55, .95, rl) * exp(-d * 38.);
				fo += (1. - smoothstep(0., .008, d)) * (.55 + .45 * sin(TIME * 1.3 + sp * 2.));   // the foam at the edge
				c += vec3(.22, .36, .4) * fo * .55 * glint;
			}
		}
		if (front_on && !edit_on) {   // computed everywhere (its derivatives want all the pixels), used on land
			c = mix(c, frontCol(q), land);
		}
		is_land = land * step(0., sd);
		// ---- state border: soft shade along the line (the line itself is drawn by the overlay)
		float bl = max(bd - .78, 0.);
		float px = max(fwidth(bd), 1e-4);
		float lw = max(.75, px * .62);
		// a few screen pixels wide at any zoom (a fixed width in the texture's units blurred into a broad band up
		// close); none in the dark of the countries out of play
		float halo = (1. - smoothstep(lw, lw + px * 3., bl)) * .25;
		c = mix(c, c * .72, halo * land * play * (front_on ? 0. : 1.));
		// ---- board grid shimmer on the water
		c += vec3(.6, .8, 1.) * g1 * .03 * (1. - land * .75) + vec3(.6, .8, 1.) * g2 * .05 * (1. - land * .6);
		c = mix(cf, c, mask);
	}
	// the distance haze: the farther from the camera, the more the background (zoomed out the board darkens)
	if (globe) {   // a ball: darker towards its edge
		float ndv = dot(normalize(gp), normalize(CAMERA_POSITION_WORLD - gp));
		c *= mix(.42, 1., smoothstep(0., .55, ndv));
	} else {
		float fd = length(wp - CAMERA_POSITION_WORLD);
		c = mix(c, bg, smoothstep(14., 34., fd) * haze);
	}
	c = mix(c, c * vec3(.26, .33, .52) + vec3(.004, .01, .03), night);
	ALBEDO = srgb_to_linear(pow(c, vec3(.95)));
	// the depth: land where it is, water far below (3 world units, the tallest wall is ~.4): a wall shows
	// wherever the ray to it meets water first, as drawWalls did, and land in front hides it
	float yy = is_land > .5 || wall_h <= 0. ? wp.y : wp.y - 3.0;
	vec4 cp = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(globe ? gp : vec3(wp.x, yy, wp.z), 1.0));
	DEPTH = cp.z / cp.w;
}
