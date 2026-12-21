class_name Markers
extends RefCounted
## Procedural in-world markers & props for jobs: glowing rings, pins, route chevrons, guide arrow,
## bean people, parcels, cruise gates, smoke. All cheap meshes, built in code.

const COL_RING := Color(1.0, 0.78, 0.35)
const COL_TEAL := Color(0.23, 0.65, 0.63)
const COL_CORAL := Color(1.0, 0.48, 0.42)
const COL_CREAM := Color(1.0, 0.96, 0.88)

static var _shared := {}

static func _glow_mat(col: Color, alpha := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	return m

## Glowing destination ring with a soft light beam and an optional floating icon.
static func ring(radius: float, col := COL_RING, icon_name := "", beam := true) -> Node3D:
	var root := Node3D.new()
	root.name = "Ring"
	root.add_to_group("gp_marker")
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.35
	torus.outer_radius = radius
	torus.rings = 48
	torus.ring_segments = 8
	var t := MeshInstance3D.new()
	t.name = "Torus"
	t.mesh = torus
	t.material_override = _glow_mat(col, 0.95)
	t.position.y = 0.12
	t.scale = Vector3(1, 0.35, 1)
	t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(t)
	var disc := MeshInstance3D.new()
	disc.name = "Disc"
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius - 0.3
	cyl.bottom_radius = radius - 0.3
	cyl.height = 0.02
	cyl.radial_segments = 40
	disc.mesh = cyl
	disc.material_override = _glow_mat(col, 0.1)
	disc.position.y = 0.06
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(disc)
	if beam:
		var b := MeshInstance3D.new()
		b.name = "Beam"
		var bm := CylinderMesh.new()
		bm.top_radius = radius * 0.55
		bm.bottom_radius = radius * 0.8
		bm.height = 12.0
		bm.radial_segments = 24
		bm.cap_top = false
		bm.cap_bottom = false
		b.mesh = bm
		b.material_override = _beam_mat(col)
		b.position.y = 6.0
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(b)
	if icon_name != "":
		var s := icon_sprite(icon_name, 2.2)
		s.position.y = 4.2
		root.add_child(s)
	root.set_script(load("res://gameplay/jobs/bobber.gd"))
	return root

static func _beam_mat(col: Color) -> ShaderMaterial:
	if not _shared.has("beam_shader"):
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
uniform vec4 col : source_color;
void fragment() {
	float a = pow(UV.y, 2.2);
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
	ALBEDO = col.rgb;
	ALPHA = clamp(a * 0.22 * rim, 0.0, 1.0);
}
"""
		_shared["beam_shader"] = sh
	var m := ShaderMaterial.new()
	m.shader = _shared["beam_shader"]
	m.set_shader_parameter("col", col)
	return m

static func icon_sprite(icon_name: String, size_m := 2.0) -> Sprite3D:
	var s := Sprite3D.new()
	s.name = "Icon"
	s.texture = GP.icon(icon_name)
	if s.texture == null:
		s.texture = GP.icon("star")
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.no_depth_test = false
	if s.texture:
		s.pixel_size = size_m / float(s.texture.get_width())
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return s

static func label(text: String, size_px := 64, col := Color(1, 1, 1)) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size_px
	l.pixel_size = 0.012
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = col
	l.outline_modulate = Color(0.18, 0.19, 0.26)
	l.outline_size = 18
	l.no_depth_test = false
	l.double_sided = true
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for p in ["res://assets/fonts/fredoka-latin-700-normal.woff2", "res://assets/fonts/fredoka-latin-600-normal.woff2"]:
		if ResourceLoader.exists(p):
			l.font = load(p)
			break
	return l

## Offer pin: bobbing icon tile on a little stem with a soft ground halo.
static func pin(icon_name: String, col := COL_CORAL, caption := "") -> Node3D:
	var root := Node3D.new()
	root.name = "Pin"
	root.add_to_group("gp_marker")
	var halo := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 3.2
	hm.bottom_radius = 3.2
	hm.height = 0.02
	hm.radial_segments = 32
	halo.mesh = hm
	halo.material_override = _glow_mat(col, 0.28)
	halo.position.y = 0.06
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(halo)
	var tor := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 2.9
	tm.outer_radius = 3.2
	tm.rings = 40
	tm.ring_segments = 6
	tor.mesh = tm
	tor.scale = Vector3(1, 0.3, 1)
	tor.position.y = 0.1
	tor.material_override = _glow_mat(col, 0.9)
	tor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tor)
	var stem := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.07
	sm.bottom_radius = 0.07
	sm.height = 3.2
	stem.mesh = sm
	stem.material_override = GP.mat(COL_CREAM)
	stem.position.y = 1.6
	root.add_child(stem)
	var float_node := Node3D.new()
	float_node.name = "Float"
	float_node.position.y = 4.2
	root.add_child(float_node)
	var s := icon_sprite(icon_name, 2.6)
	float_node.add_child(s)
	if caption != "":
		var l := label(caption, 72, Color(1.0, 0.92, 0.55))
		l.position.y = 1.9
		float_node.add_child(l)
	root.set_script(load("res://gameplay/jobs/bobber.gd"))
	return root

## A townsperson: an animated Quaternius character (Citizen) when the pack is present, else the old bean.
static func bean(seed_: int = -1, scale_ := 1.0, district := "") -> Node3D:
	if ResourceLoader.exists(Citizen.DIR + "casual_male.glb"):
		return Citizen.make(seed_, scale_, district)
	return bean_placeholder(seed_, scale_)

## Bean person: capsule body + head with two dot eyes (fallback if the character pack is missing).
static func bean_placeholder(seed_: int = -1, scale_ := 1.0) -> Node3D:
	var rng := RandomNumberGenerator.new()
	if seed_ >= 0:
		rng.seed = seed_
	else:
		rng.randomize()
	var body_cols := [Color(0.98, 0.55, 0.45), Color(0.23, 0.65, 0.63), Color(1.0, 0.72, 0.42), Color(0.55, 0.62, 0.9), Color(0.75, 0.55, 0.85), Color(0.95, 0.82, 0.35), Color(0.45, 0.75, 0.5)]
	var skin_cols := [Color(1.0, 0.86, 0.74), Color(0.92, 0.72, 0.56), Color(0.72, 0.5, 0.36), Color(0.5, 0.34, 0.24)]
	var root := Node3D.new()
	root.name = "Bean"
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.32
	cap.height = 1.1
	cap.radial_segments = 12
	cap.rings = 4
	body.mesh = cap
	body.material_override = GP.mat(body_cols[rng.randi() % body_cols.size()])
	body.position.y = 0.55
	root.add_child(body)
	var head := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.28
	sp.height = 0.56
	sp.radial_segments = 12
	sp.rings = 6
	head.mesh = sp
	head.material_override = GP.mat(skin_cols[rng.randi() % skin_cols.size()])
	head.position.y = 1.3
	root.add_child(head)
	var eye_m := GP.mat(Color(0.18, 0.19, 0.26), true)
	var em := SphereMesh.new()
	em.radius = 0.045
	em.height = 0.09
	em.radial_segments = 6
	em.rings = 3
	for x in [-0.1, 0.1]:
		var e := MeshInstance3D.new()
		e.mesh = em
		e.material_override = eye_m
		e.position = Vector3(x, 1.34, -0.25)
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(e)
	if rng.randf() < 0.45:
		var hat := MeshInstance3D.new()
		var hm := CylinderMesh.new()
		hm.top_radius = 0.18
		hm.bottom_radius = 0.3
		hm.height = 0.14
		hm.radial_segments = 10
		hat.mesh = hm
		hat.material_override = GP.mat(body_cols[rng.randi() % body_cols.size()].darkened(0.2))
		hat.position.y = 1.55
		root.add_child(hat)
	root.scale = Vector3.ONE * scale_ * 1.3
	return root

## Cardboard parcel / crate / hay bale.
static func parcel(kind := "parcel") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	match kind:
		"crate":
			bm.size = Vector3(0.8, 0.6, 0.8)
			mi.material_override = GP.mat(Color(0.78, 0.55, 0.32))
		"hay":
			bm.size = Vector3(1.0, 0.6, 0.7)
			mi.material_override = GP.mat(Color(0.95, 0.82, 0.42))
		"material":
			bm.size = Vector3(1.4, 0.35, 0.7)
			mi.material_override = GP.mat(Color(0.7, 0.72, 0.76))
		_:
			bm.size = Vector3(0.6, 0.45, 0.6)
			mi.material_override = GP.mat(Color(0.86, 0.68, 0.45))
			var tape := MeshInstance3D.new()
			var tm := BoxMesh.new()
			tm.size = Vector3(0.62, 0.47, 0.12)
			tape.mesh = tm
			tape.material_override = GP.mat(Color(0.98, 0.92, 0.78))
			mi.add_child(tape)
	mi.mesh = bm
	return mi

## Cruise checkpoint gate (arch) facing +Z/-Z, width w.
static func gate(w := 11.0, col := COL_TEAL) -> Node3D:
	var root := Node3D.new()
	root.name = "Gate"
	var pm := CylinderMesh.new()
	pm.top_radius = 0.25
	pm.bottom_radius = 0.3
	pm.height = 5.0
	var mat := GP.mat(COL_CREAM)
	for x in [-w / 2, w / 2]:
		var p := MeshInstance3D.new()
		p.mesh = pm
		p.material_override = mat
		p.position = Vector3(x, 2.5, 0)
		root.add_child(p)
	var bar := MeshInstance3D.new()
	bar.name = "Bar"
	var bb := BoxMesh.new()
	bb.size = Vector3(w + 0.6, 0.9, 0.3)
	bar.mesh = bb
	bar.material_override = _glow_mat(col, 1.0)
	bar.position = Vector3(0, 5.0, 0)
	root.add_child(bar)
	var flag_m := GP.mat(COL_CREAM, true)
	for i in 6:
		var f := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(w / 7.0, 0.4, 0.32)
		f.mesh = fm
		f.material_override = flag_m if i % 2 == 0 else GP.mat(Color(0.18, 0.19, 0.26), true)
		f.position = Vector3(-w / 2 + (i + 0.5) * w / 6.0, 5.0, 0)
		f.scale = Vector3(1, 1, 1.05)
		root.add_child(f)
	return root

## Rising smoke column (fire job).
static func smoke() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Smoke"
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 8
	sm.rings = 4
	var m := GP.mat(Color(1, 1, 1, 1), true)
	m.vertex_color_use_as_albedo = true
	sm.material = m
	p.mesh = sm
	p.amount = 26
	p.lifetime = 3.2
	p.direction = Vector3(0, 1, 0)
	p.spread = 12.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0.4, 0.6, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 1.5
	var c := Curve.new()
	c.add_point(Vector2(0, 0.6))
	c.add_point(Vector2(0.5, 1.4))
	c.add_point(Vector2(1, 2.0))
	p.scale_amount_curve = c
	var g := Gradient.new()
	g.set_color(0, Color(0.42, 0.41, 0.44, 0.9))
	g.set_color(1, Color(0.78, 0.78, 0.8, 0.0))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

## Water spray from a hose toward a point.
static func spray() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Spray"
	var sm := SphereMesh.new()
	sm.radius = 0.2
	sm.height = 0.4
	sm.radial_segments = 6
	sm.rings = 3
	var m := GP.mat(Color(0.75, 0.9, 1.0, 0.85), true)
	m.vertex_color_use_as_albedo = true
	sm.material = m
	p.mesh = sm
	p.amount = 60
	p.lifetime = 0.9
	p.direction = Vector3(0, 0.45, -1)
	p.spread = 6.0
	p.initial_velocity_min = 13.0
	p.initial_velocity_max = 16.0
	p.gravity = Vector3(0, -9.0, 0)
	var g := Gradient.new()
	g.set_color(0, Color(0.85, 0.95, 1.0, 0.9))
	g.set_color(1, Color(0.85, 0.95, 1.0, 0.0))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.local_coords = false
	return p

## Guide arrow (flat chunky arrow pointing -Z).
static func arrow_mesh() -> ArrayMesh:
	if _shared.has("arrow"):
		return _shared["arrow"]
	var pts := [Vector2(0, -1.3), Vector2(0.9, -0.2), Vector2(0.38, -0.2), Vector2(0.38, 0.9), Vector2(-0.38, 0.9), Vector2(-0.38, -0.2), Vector2(-0.9, -0.2)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := 0.25
	# top & bottom faces (fan from tip shape split into convex parts)
	var tris := [[0, 1, 6], [2, 3, 4], [2, 4, 5]]
	for y in [h, 0.0]:
		for t in tris:
			var order: Array = t if y > 0.0 else [t[0], t[2], t[1]]
			st.set_normal(Vector3.UP if y > 0.0 else Vector3.DOWN)
			for i in order:
				st.add_vertex(Vector3(pts[i].x, y, pts[i].y))
	for i in pts.size():
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % pts.size()]
		var n := Vector3(b.y - a.y, 0, -(b.x - a.x)).normalized()
		n = -n
		st.set_normal(n)
		st.add_vertex(Vector3(a.x, 0, a.y))
		st.add_vertex(Vector3(b.x, h, b.y))
		st.add_vertex(Vector3(b.x, 0, b.y))
		st.add_vertex(Vector3(a.x, 0, a.y))
		st.add_vertex(Vector3(a.x, h, a.y))
		st.add_vertex(Vector3(b.x, h, b.y))
	var mesh := st.commit()
	_shared["arrow"] = mesh
	return mesh

static func chevron_mesh() -> ArrayMesh:
	if _shared.has("chev"):
		return _shared["chev"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var w := 1.0
	var t := 0.38
	# chevron "^" pointing -Z
	var quads := [
		[Vector3(-w, 0, 0.45), Vector3(0, 0, -0.45), Vector3(0, 0, -0.45 + t * 1.6), Vector3(-w, 0, 0.45 + t * 1.6)],
		[Vector3(0, 0, -0.45), Vector3(w, 0, 0.45), Vector3(w, 0, 0.45 + t * 1.6), Vector3(0, 0, -0.45 + t * 1.6)],
	]
	for q in quads:
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_uv(Vector2(q[i].x, q[i].z))
			st.add_vertex(q[i])
	var mesh := st.commit()
	_shared["chev"] = mesh
	return mesh
