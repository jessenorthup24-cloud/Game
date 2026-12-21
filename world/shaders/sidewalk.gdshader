shader_type spatial;
uniform vec3 paving : source_color = vec3(0.86, 0.82, 0.76);
uniform vec3 curb : source_color = vec3(0.92, 0.90, 0.86);
varying vec3 wpos;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 g = wpos.xz / 1.2;
	vec2 f = fract(g);
	float grout = 1.0 - (smoothstep(0.0, 0.05, f.x) * smoothstep(0.0, 0.05, f.y));
	float h = hash(floor(g));
	vec3 col = paving * (0.93 + h * 0.1);
	col = mix(col, paving * 0.78, grout);
	if (UV2.x > 0.5) col = curb;
	ALBEDO = col;
	ROUGHNESS = 0.9;
}
