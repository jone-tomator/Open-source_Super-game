shader_type spatial;
// One shader for every large surface. Patterns are computed from the position in the world:
// no texture file, no licence to check, and two pieces of wall always line up.
// The "style" names used in modules/*/themes/*.json are listed in the same order in scripts/look.gd.

const int PLANKS = 0;
const int PLASTER = 1;
const int STONE = 2;
const int SHINGLES = 3;
const int GRASS = 4;
const int COBBLE = 5;
const int TILES = 6;
const int PANELS = 7;
const int CONCRETE = 8;
const int ASPHALT = 9;
const int WINDOWS = 10;

uniform int style;
uniform vec3 color : source_color = vec3(0.5);
uniform vec3 color2 : source_color = vec3(0.2);
uniform float rough = 0.8;
uniform bool turned = false; // Boards along the other axis.
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 at;
varying vec3 facing;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// 1 inside a cell, 0 in the joint around it. Widths are in cells; "soft" hides the aliasing far away.
float tile(vec2 f, vec2 joint, vec2 soft) {
	vec2 d = min(f, 1.0 - f);
	vec2 e = smoothstep(joint - soft, joint + soft, d);
	return e.x * e.y;
}

// Height in metres, colour and roughness of a point of the surface.
void pattern(vec2 p, float px, out float h, out vec3 c, out float r) {
	float big = texture(noise, p * 0.06).r;
	float mid = texture(noise, p * 0.37).r;
	float fine = texture(noise, p * 1.7).r;
	h = 0.0;
	r = rough;
	c = color;
	if (style == PLANKS) {
		vec2 size = vec2(2.1, 0.19);
		vec2 q = p / size;
		q.x += hash(vec2(floor(q.y), 3.0)) * 5.0;
		vec2 cell = floor(q);
		float grain = texture(noise, vec2(p.x * 0.22 + hash(cell) * 9.0, p.y * 3.1 + hash(cell.yx) * 5.0)).r;
		float body = tile(fract(q), vec2(0.002, 0.022), px / size + 0.004);
		h = body * 0.006 + grain * 0.003;
		c = mix(color2, color, clamp(hash(cell) * 0.65 + grain * 0.8 - 0.22, 0.0, 1.0)) * mix(0.25, 1.0, body);
		r = clamp(rough + (grain - 0.5) * 0.35, 0.05, 1.0);
	} else if (style == PLASTER) {
		h = mid * 0.008 + fine * 0.003;
		c = mix(color2, color, clamp(big * 0.9 + mid * 0.5 - 0.1, 0.0, 1.0));
	} else if (style == STONE) {
		vec2 size = vec2(0.62, 0.31);
		vec2 q = p / size + (mid - 0.5) * 0.10;
		q.x += mod(floor(q.y), 2.0) * 0.5 + hash(vec2(floor(q.y), 1.0)) * 0.3;
		float body = tile(fract(q), vec2(0.035, 0.06), px / size + vec2(0.03, 0.05));
		h = body * 0.022 + mid * 0.008 + fine * 0.004;
		c = mix(color2, color, clamp(hash(floor(q)) * 0.6 + fine * 0.6, 0.0, 1.0)) * mix(0.35, 1.0, body);
	} else if (style == SHINGLES) {
		vec2 size = vec2(0.26, 0.24);
		vec2 q = p / size;
		q.x += mod(floor(q.y), 2.0) * 0.5;
		vec2 f = fract(q);
		float body = tile(f, vec2(0.03, 0.0), px / size + 0.02);
		h = (1.0 - f.y) * 0.02 * body;
		c = mix(color2, color, clamp(hash(floor(q)) * 0.8 + fine * 0.4 - 0.1, 0.0, 1.0)) * mix(0.4, 1.0, body) * mix(1.0, 0.65, smoothstep(0.75, 1.0, f.y));
	} else if (style == GRASS) {
		h = fine * 0.012;
		c = mix(color2, color, clamp(big * 0.8 + mid * 0.7 - 0.25, 0.0, 1.0)) * mix(0.75, 1.15, fine);
	} else if (style == COBBLE) {
		vec2 q = p / 0.24;
		vec2 cell = floor(q);
		float first = 9.0;
		float second = 9.0;
		vec2 id = cell;
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 n = cell + vec2(float(x), float(y));
				float d = distance(q, n + 0.5 + (vec2(hash(n), hash(n + 17.0)) - 0.5) * 0.65);
				if (d < first) { second = first; first = d; id = n; }
				else if (d < second) { second = d; }
			}
		}
		float body = smoothstep(0.0, 0.28 + px * 8.0, second - first);
		h = body * 0.022 + fine * 0.003;
		c = mix(color2, color, clamp(hash(id) * 0.75 + fine * 0.5 - 0.1, 0.0, 1.0)) * mix(0.35, 1.0, body);
	} else if (style == TILES) {
		vec2 size = vec2(0.8);
		vec2 q = p / size;
		float body = tile(fract(q), vec2(0.006), px / size + 0.004);
		h = body * 0.003;
		c = mix(color2, color, clamp(0.35 + hash(floor(q)) * 0.4 + (mid - 0.5) * 0.5, 0.0, 1.0)) * mix(0.3, 1.0, body);
		r = clamp(rough + (big - 0.5) * 0.35 + (1.0 - body) * 0.5, 0.04, 1.0);
	} else if (style == PANELS) {
		vec2 size = vec2(1.3, 0.75);
		vec2 q = p / size;
		q.x += mod(floor(q.y), 2.0) * 0.35;
		vec2 f = fract(q);
		float body = tile(f, vec2(0.007, 0.012), px / size + 0.004);
		vec2 corner = (min(f, 1.0 - f) * size - 0.05) / 0.012;
		float screw = 1.0 - smoothstep(0.7, 1.1 + px * 60.0, length(corner));
		h = body * 0.006 - screw * 0.002;
		c = mix(color2, color, clamp(0.3 + hash(floor(q)) * 0.55 + (mid - 0.5) * 0.35, 0.0, 1.0)) * mix(0.25, 1.0, body) * mix(1.0, 0.45, screw);
		r = clamp(rough + (fine - 0.5) * 0.3, 0.05, 1.0);
	} else if (style == CONCRETE) {
		vec2 size = vec2(2.4);
		float body = tile(fract(p / size), vec2(0.004), px / size + 0.002);
		h = body * 0.006 + fine * 0.002;
		c = mix(color2, color, clamp(big * 0.8 + fine * 0.4 - 0.05, 0.0, 1.0)) * mix(0.4, 1.0, body);
		r = clamp(rough + (big - 0.45) * 0.9, 0.06, 1.0);
	} else if (style == ASPHALT) {
		float puddle = smoothstep(0.50, 0.58, big);
		h = fine * 0.005 * (1.0 - puddle);
		c = mix(mix(color2, color, fine), color2 * 0.5, puddle);
		r = mix(clamp(rough + 0.35 + fine * 0.3, 0.0, 1.0), 0.03, puddle);
	} else if (style == WINDOWS) {
		c = mix(color2, color, mid * 0.5);
	}
}

void fragment() {
	vec3 a = abs(facing);
	vec2 p;
	vec3 u;
	vec3 v;
	if (a.y >= a.x && a.y >= a.z) { p = at.xz; u = vec3(1.0, 0.0, 0.0); v = vec3(0.0, 0.0, 1.0); }
	else if (a.x >= a.z) { p = at.zy; u = vec3(0.0, 0.0, 1.0); v = vec3(0.0, 1.0, 0.0); }
	else { p = at.xy; u = vec3(1.0, 0.0, 0.0); v = vec3(0.0, 1.0, 0.0); }
	if (turned) { p = p.yx; vec3 swap = u; u = v; v = swap; }

	float px = max(length(dFdx(p)), length(dFdy(p))); // Size of a pixel on the surface, in metres.
	float h;
	float r;
	vec3 c;
	pattern(p, px, h, c, r);

	// Relief: how the height changes a few millimetres further. It fades away with the distance.
	float relief = clamp(1.0 - px * 60.0, 0.0, 1.0);
	if (relief > 0.0 && style != WINDOWS) {
		float e = max(0.004, px);
		float hu;
		float hv;
		float unused_r;
		vec3 unused_c;
		pattern(p + vec2(e, 0.0), px, hu, unused_c, unused_r);
		pattern(p + vec2(0.0, e), px, hv, unused_c, unused_r);
		vec3 n = normalize(facing - (u * (hu - h) + v * (hv - h)) / e * relief);
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	}

	if (style == WINDOWS && a.y < 0.5) {
		// Skyline: some rooms are lit, some are not, and nobody wonders who pays the electricity.
		vec2 q = p / vec2(1.7, 2.3);
		vec2 f = fract(q);
		float glass = step(0.18, f.x) * step(f.x, 0.82) * step(0.25, f.y) * step(f.y, 0.78);
		float lit = step(0.62, hash(floor(q)));
		vec3 tint = mix(vec3(1.0, 0.72, 0.42), vec3(0.45, 0.85, 1.0), step(0.6, hash(floor(q).yx)));
		EMISSION = tint * glass * lit * 0.9;
	}
	ALBEDO = c;
	ROUGHNESS = r;
	SPECULAR = 0.45;
}
