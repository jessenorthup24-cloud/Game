shader_type spatial;
// Vertex colour = base ground colour (grass/sand/dirt baked per vertex). Adds soft world-space variation.
varying vec3 wpos;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float n = vnoise(wpos.xz * 0.08) * 0.5 + vnoise(wpos.xz * 0.5) * 0.3 + vnoise(wpos.xz * 2.7) * 0.2;
	vec3 c = COLOR.rgb;
	c *= 0.86 + n * 0.26;
	c = mix(c, c * vec3(1.06, 1.08, 0.9), vnoise(wpos.xz * 0.03));
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.15;
}
