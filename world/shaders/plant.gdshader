shader_type spatial;
// Grass, flowers, crops, bushes and hedges: sway a little in the breeze and get pushed aside by
// whatever moves through them (cars, people, animals), then spring back up behind it.
// PropPhysics fills push_a / push_b every frame. Each pusher is a capsule on the ground:
//   push_a = nose x, y, z, half width      push_b = tail x, y, z, share of the length that is solid
//   (past that share the push fades out: the wake where plants are standing up again)
render_mode world_vertex_coords;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float reach = 0.5;            // about the plant's radius, m
uniform float sway = 0.03;
uniform int push_n = 0;
uniform vec3 focus = vec3(0.0);       // the player: plants far from here have nothing touching them
uniform vec4 push_a[8];
uniform vec4 push_b[8];

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 rel = VERTEX - root;
	float h = max(rel.y, 0.0);
	vec2 bend = vec2(0.0);
	float flat_k = 0.0;
	int n = distance(root.xz, focus.xz) < 48.0 ? push_n : 0;
	for (int i = 0; i < n; i++) {
		vec4 a = push_a[i];
		vec4 b = push_b[i];
		vec2 ab = b.xz - a.xz;
		float t = clamp(dot(root.xz - a.xz, ab) / max(dot(ab, ab), 0.0001), 0.0, 1.0);
		vec2 v = root.xz - (a.xz + ab * t);
		float d = length(v);
		if (d > a.w + reach || abs(root.y - a.y) > 2.5) {
			continue;
		}
		float k = 1.0 - smoothstep(a.w * 0.75, a.w + reach, d);
		if (t > b.w) {
			float w = (t - b.w) / max(1.0 - b.w, 0.001);
			k *= (1.0 - w) * (1.0 + 0.25 * sin(w * 14.0));     // springy recovery
		}
		vec2 dir = d > 0.06 ? v / d : normalize(vec2(-ab.y, ab.x) + vec2(0.0001));
		bend += dir * k;
		flat_k = max(flat_k, k);
	}
	bend = clamp(bend, vec2(-1.0), vec2(1.0));
	float breeze = sin(TIME * 1.7 + root.x * 0.6 + root.z * 0.35) + 0.5 * sin(TIME * 3.1 + root.x * 1.9);
	VERTEX.xz += bend * h * 0.95 + vec2(breeze, breeze * 0.6) * sway * h * (1.0 - flat_k);
	VERTEX.y = root.y + rel.y * (1.0 - 0.74 * clamp(flat_k, 0.0, 1.0));
}

void fragment() {
	ALBEDO = texture(albedo_tex, UV).rgb;
	ROUGHNESS = 0.85;
}
