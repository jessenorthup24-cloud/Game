shader_type spatial;
render_mode cull_disabled;
// UV.x across road (0..1), UV.y metres along road, UV2.x kind: 0 town, 1 country, 2 pier, 3 loop, 4 patch
uniform vec3 asphalt : source_color = vec3(0.30, 0.31, 0.34);
uniform vec3 line_white : source_color = vec3(0.96, 0.95, 0.90);
uniform vec3 line_yellow : source_color = vec3(1.0, 0.80, 0.30);
uniform vec3 wood : source_color = vec3(0.62, 0.45, 0.30);
varying vec3 wpos;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float kind = UV2.x;
	float u = UV.x; float v = UV.y;
	float n = vnoise(wpos.xz * 0.35) * 0.6 + vnoise(wpos.xz * 2.1) * 0.4;
	vec3 col = asphalt * (0.9 + n * 0.18);
	float rough = 0.92;
	if (kind < 0.5) {
		float edge = step(abs(u - 0.06), 0.012) + step(abs(u - 0.94), 0.012);
		float dash = step(abs(u - 0.5), 0.012) * step(fract(v / 6.0), 0.5);
		col = mix(col, line_white, clamp(edge + dash, 0.0, 1.0));
	} else if (kind < 1.5) {
		col = mix(col, vec3(0.42, 0.38, 0.33), 0.25);
		float dash = step(abs(u - 0.5), 0.014) * step(fract(v / 5.0), 0.45);
		col = mix(col, line_yellow, dash);
		float shoulder = smoothstep(0.08, 0.0, u) + smoothstep(0.92, 1.0, u);
		col = mix(col, vec3(0.55, 0.50, 0.40), shoulder * 0.6);
	} else if (kind < 2.5) {
		float plank = fract(v / 0.6);
		col = wood * (0.85 + 0.2 * hash(vec2(floor(v / 0.6), 0.0))) * (0.8 + 0.2 * smoothstep(0.0, 0.08, plank));
		rough = 0.8;
	} else if (kind > 4.5) {
		// crossing stub: zebra crossing just outside the junction square
		float half_w = UV2.y;
		float zone = step(half_w + 0.6, v) * step(v, half_w + 3.4);
		float zebra = step(fract(u * 7.0), 0.55) * step(0.08, u) * step(u, 0.92);
		col = mix(col, line_white, zone * zebra);
	} else if (kind < 3.5) {
		float kerb = step(u, 0.06) + step(0.94, u);
		float stripe = step(fract(v / 3.0), 0.5);
		col = mix(col, mix(vec3(0.9, 0.2, 0.2), vec3(0.97), stripe), kerb);
		float dash = step(abs(u - 0.5), 0.012) * step(fract(v / 6.0), 0.5);
		col = mix(col, line_white, dash);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
}
