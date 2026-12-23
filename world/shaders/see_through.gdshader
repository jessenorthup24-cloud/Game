shader_type spatial;
render_mode cull_disabled;
// On-foot version of the town's plain kit materials (see gameplay/camera/see_through.gd): whatever
// stands between the camera and you dissolves, so a roof, a tree or a pole never hides you.
global uniform vec4 see_through_at;     // xyz: your chest in the world, w: 0 off .. 1 on
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 uv_scale = vec3(1.0);
uniform vec3 uv_offset = vec3(0.0);
uniform float vertex_tint = 0.0;
uniform float rough = 1.0;
uniform float metal = 0.0;
uniform float spec = 0.5;
uniform vec3 glow : source_color = vec3(0.0);
uniform sampler2D glow_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float glow_energy = 0.0;
uniform float glow_multiply = 0.0;      // BaseMaterial3D.EMISSION_OP_MULTIPLY

void vertex() {
	UV = UV * uv_scale.xy + uv_offset.xy;
}

void fragment() {
	if (!IN_SHADOW_PASS) {
		vec3 you = (VIEW_MATRIX * vec4(see_through_at.xyz, 1.0)).xyz;
		float t = dot(VERTEX, you) / max(dot(you, you), 0.01);             // 0 at the camera, 1 level with you
		float off = length(VERTEX - you * t) / max(t, 0.05);               // metres from you, on screen
		float hole = (1.0 - smoothstep(2.2, 3.5, off)) * (1.0 - smoothstep(0.80, 0.90, t));
		float close = 1.0 - smoothstep(0.42, 0.58, VERTEX.z / min(you.z, -0.1));   // right in the lens
		// never show the dark inside of a building you're standing behind
		float inside = FRONT_FACING ? 0.0 : 1.0 - smoothstep(0.86, 0.97, t);
		float gone = max(max(hole, close), inside) * see_through_at.w;
		float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (gone > grain) {
			discard;
		}
	}
	vec4 c = albedo * texture(albedo_tex, UV) * mix(vec4(1.0), COLOR, vertex_tint);
	ALBEDO = c.rgb;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	vec3 g = texture(glow_tex, UV).rgb;
	EMISSION = mix(glow + g, glow * g, glow_multiply) * glow_energy;
}
