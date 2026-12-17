shader_type sky;
// Two colours, some clouds, stars when it is dark. The sun or the moon comes from the light of the scene.

uniform vec3 top : source_color = vec3(0.3, 0.5, 0.8);
uniform vec3 horizon : source_color = vec3(0.8, 0.85, 0.9);
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float clouds : hint_range(0.0, 1.0) = 0.6;
uniform float drift = 0.0;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

void sky() {
	float up = EYEDIR.y;
	vec3 c = mix(horizon, top, pow(clamp(up, 0.0, 1.0), 0.45));
	c = mix(c, horizon * 0.35, smoothstep(0.0, -0.25, up));
	if (up > 0.01) {
		vec2 p = EYEDIR.xz / (up + 0.22);
		vec2 cell = floor(p * 46.0);
		float h = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
		float star = step(0.986, h) * smoothstep(0.24, 0.0, length(fract(p * 46.0) - 0.5)) * smoothstep(0.03, 0.3, up);
		c += star * night * (0.4 + 0.6 * fract(h * 91.0));
		float cover = texture(noise, p * 0.035 + drift).r * 0.65 + texture(noise, p * 0.11 - drift).r * 0.35;
		float veil = smoothstep(0.50, 0.72, cover) * smoothstep(0.02, 0.22, up) * clouds;
		c = mix(c, mix(horizon, vec3(1.0), 0.35 * (1.0 - night)), veil * 0.75);
	}
	if (LIGHT0_ENABLED) {
		float d = distance(EYEDIR, LIGHT0_DIRECTION);
		c += LIGHT0_COLOR * (smoothstep(0.045, 0.035, d) * mix(3.0, 1.2, night) + exp(-d * 5.0) * 0.16 * (1.0 - night));
	}
	COLOR = c;
}
