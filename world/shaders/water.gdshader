shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
uniform vec3 shallow : source_color = vec3(0.36, 0.80, 0.80);
uniform vec3 deep : source_color = vec3(0.12, 0.45, 0.62);
uniform vec3 foam_col : source_color = vec3(0.97, 0.98, 1.0);
uniform float coast_z = 194.0;
varying vec3 wpos;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float coast(float x) { return coast_z + 6.0 * sin(x / 37.0) + 2.5 * sin(x / 13.0 + 1.3); }
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(wpos.x * 0.15 + TIME * 0.9) * 0.08 + sin(wpos.z * 0.21 - TIME * 0.7) * 0.07;
	VERTEX.y += w;
	wpos.y += w;
}
void fragment() {
	float d = wpos.z - coast(wpos.x);
	float t = clamp(d / 45.0, 0.0, 1.0);
	vec3 c = mix(shallow, deep, t);
	float ripple = vnoise(wpos.xz * 0.6 + vec2(TIME * 0.25, TIME * 0.15)) * vnoise(wpos.xz * 1.3 - vec2(TIME * 0.2, 0.0));
	c += vec3(0.08) * smoothstep(0.35, 0.6, ripple);
	float foam = smoothstep(3.5, 0.0, d + sin(TIME * 1.2 + wpos.x * 0.3) * 0.8);
	c = mix(c, foam_col, foam * 0.85);
	ALBEDO = c;
	ROUGHNESS = 0.08;
	SPECULAR = 0.6;
	METALLIC = 0.0;
}
