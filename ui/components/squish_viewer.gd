class_name SquishViewer
extends CanvasLayer
## A found Squishy, big on screen, to play with. Press with a finger and it dents in under your
## fingertip and bulges round it; drag and the dent follows. Two fingers: spread them to stretch it,
## pinch to squash it. Let go and it springs back with a jiggle. (Mouse: click and drag to press,
## scroll to stretch.)
##
## The deformation is a vertex shader on the toy (up to two press points plus a stretch axis); the
## springs are simulated here.

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec4 press0 = vec4(0.0);      // xyz: object-space point, w: depth (0..1)
uniform vec4 press1 = vec4(0.0);
uniform vec3 dir0 = vec3(0.0, 0.0, -1.0);   // object-space push direction (into the toy)
uniform vec3 dir1 = vec3(0.0, 0.0, -1.0);
uniform float radius = 0.12;
uniform vec3 centre = vec3(0.0, 0.2, 0.0);
uniform vec3 axis = vec3(1.0, 0.0, 0.0);
uniform float stretch = 0.0;           // + stretched along axis, - squashed
uniform float wobble = 0.0;
uniform float time_s = 0.0;

vec3 dent(vec3 v, vec4 p, vec3 d) {
	float dist = distance(v, p.xyz);
	float f = p.w * exp(-pow(dist / radius, 2.0));
	float ring = p.w * exp(-pow(dist / (radius * 2.2), 2.0)) - f;     // squeezed-out bulge round the dent
	vec3 side = v - p.xyz - d * dot(v - p.xyz, d);
	return d * f * radius * 1.4 + normalize(side + vec3(1e-5)) * ring * radius * 0.35 - d * ring * radius * 0.25;
}

void vertex() {
	vec3 v = VERTEX;
	v += dent(VERTEX, press0, dir0);
	v += dent(VERTEX, press1, dir1);
	vec3 rel = v - centre;
	float along = dot(rel, axis);
	vec3 perp = rel - axis * along;
	v = centre + axis * along * (1.0 + stretch) + perp * (1.0 - stretch * 0.45);
	// jiggle after letting go
	v += vec3(0.0, sin(time_s * 22.0 + VERTEX.y * 9.0) * wobble * 0.02, 0.0) + perp * wobble * 0.08 * sin(time_s * 22.0);
	VERTEX = v;
}

void fragment() {
	ALBEDO = texture(tex, UV).rgb;
	ROUGHNESS = 0.85;
}
"""

var _id := ""
var _vp: SubViewport
var _cam: Camera3D
var _toy: MeshInstance3D
var _mat: ShaderMaterial
var _view: SubViewportContainer
var _aabb: AABB
var _touches := {}               # index -> screen pos
var _press := [0.0, 0.0]         # current depth 0..1 (springy)
var _press_v := [0.0, 0.0]
var _press_target := [0.0, 0.0]
var _press_at := [Vector3.ZERO, Vector3.ZERO]
var _press_dir := [Vector3.FORWARD, Vector3.FORWARD]
var _stretch := 0.0
var _stretch_v := 0.0
var _stretch_target := 0.0
var _pinch0 := 0.0
var _wobble := 0.0
var _t := 0.0
var _spin := 0.0
var _squeak_cd := 0.0

static func open(id: String, parent: Node) -> SquishViewer:
	var v := SquishViewer.new()
	v._id = id
	parent.get_tree().root.add_child(v)
	return v

func _ready() -> void:
	layer = 60
	add_to_group(UIKit.OVERLAY_GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS      # the menu pauses the game underneath
	var root := Control.new()
	root.theme = UIKit.THEME
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.13, 0.12, 0.2, 0.9)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var vs := root.get_viewport_rect().size
	var side := minf(vs.x - 40.0, vs.y * 0.62)
	_view = SubViewportContainer.new()
	_view.stretch = true
	_view.size = Vector2(side, side)
	_view.position = Vector2((vs.x - side) * 0.5, vs.y * 0.16)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_view)
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_2X
	_view.add_child(_vp)
	_build_scene()
	var row := Game.find_row("plushies", _id)
	var title := UIKit.label(str(row.get("name", "Squishy")), "Heading", HORIZONTAL_ALIGNMENT_CENTER)
	title.add_theme_color_override("font_color", Color("#fffaf0"))
	title.position = Vector2(20, vs.y * 0.07)
	title.size = Vector2(vs.x - 40, 80)
	root.add_child(title)
	var hint := UIKit.label("Press it with a finger. Spread two fingers to stretch it, pinch to squash it.", "Body", HORIZONTAL_ALIGNMENT_CENTER, true)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	hint.position = Vector2(40, _view.position.y + side + 30)
	hint.size = Vector2(vs.x - 80, 100)
	root.add_child(hint)
	var close := UIKit.button("Done", "PrimaryButton", "", 96)
	close.position = Vector2(vs.x * 0.25, vs.y - 220)
	close.size = Vector2(vs.x * 0.5, 96)
	close.pressed.connect(_close)
	root.add_child(close)
	root.modulate.a = 0.0
	root.create_tween().tween_property(root, "modulate:a", 1.0, 0.2)
	GP.sfx("plush_squeak", null, -4.0, 1.2)

func _build_scene() -> void:
	var w := Node3D.new()
	_vp.add_child(w)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.9, 0.88, 0.95)
	e.ambient_light_energy = 0.75
	env.environment = e
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.6, 0.6, 0)
	sun.light_energy = 1.1
	w.add_child(sun)
	var mesh: Mesh = null
	var inst: Node = (load(PlushHunt.GLB) as PackedScene).instantiate()
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		if str(mi.name) == _id:
			mesh = (mi as MeshInstance3D).mesh
	var tex: Texture2D = null
	if mesh and mesh.get_surface_count() > 0:
		var sm := mesh.surface_get_material(0) as StandardMaterial3D
		if sm:
			tex = sm.albedo_texture
	inst.free()
	_toy = MeshInstance3D.new()
	_toy.mesh = mesh
	_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	_mat.shader = sh
	_mat.set_shader_parameter("tex", tex)
	_toy.material_override = _mat
	w.add_child(_toy)
	_aabb = mesh.get_aabb() if mesh else AABB(Vector3(-0.2, 0, -0.2), Vector3(0.4, 0.4, 0.4))
	var s := maxf(_aabb.size.x, maxf(_aabb.size.y, _aabb.size.z))
	_mat.set_shader_parameter("centre", _aabb.get_center())
	_mat.set_shader_parameter("radius", s * 0.22)
	_build_box(w, s)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	w.add_child(_cam)
	_cam.position = _aabb.get_center() + Vector3(0, s * 0.25, s * 2.6)
	_cam.look_at(_aabb.get_center())

# ------------------------------------------------------------------ input
func _on_toy(pos: Vector2) -> bool:
	return Rect2(_view.global_position, _view.size).grow(60.0).has_point(pos)

func _input(event: InputEvent) -> void:
	var touch := DisplayServer.is_touchscreen_available()
	if event is InputEventScreenTouch:
		if event.pressed and not _on_toy(event.position):
			return                          # let the Done button have it
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 2:
				_pinch0 = _pinch_dist()
		else:
			_touches.erase(event.index)
			if _touches.size() < 2:
				_stretch_target = 0.0
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if _touches.has(event.index):
			_touches[event.index] = event.position
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and not touch:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and _on_toy(event.position):
				_touches[0] = event.position
			elif not event.pressed:
				_touches.erase(0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_stretch_target = clampf(_stretch_target + 0.08, -0.45, 0.6)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_stretch_target = clampf(_stretch_target - 0.08, -0.45, 0.6)
	elif event is InputEventMouseMotion and _touches.has(0) and not touch:
		_touches[0] = event.position

func _pinch_dist() -> float:
	var ks := _touches.keys()
	if ks.size() < 2:
		return 0.0
	return (_touches[ks[0]] as Vector2).distance_to(_touches[ks[1]])

## Screen point -> where it meets the toy (an ellipsoid round its bounds), in the toy's space.
func _hit(screen: Vector2) -> Variant:
	var local := screen - _view.global_position
	var sz := _view.size
	if local.x < -40 or local.y < -40 or local.x > sz.x + 40 or local.y > sz.y + 40:
		return null
	var vpp := local * (Vector2(_vp.size) / sz)
	var o := _cam.project_ray_origin(vpp)
	var d := _cam.project_ray_normal(vpp)
	var inv := _toy.global_transform.affine_inverse()
	o = inv * o
	d = (inv.basis * d).normalized()
	var c := _aabb.get_center()
	var r := _aabb.size * 0.5 * 0.95
	# ray / ellipsoid: scale space so the ellipsoid is a unit sphere
	var os := (o - c) / r
	var ds := d / r
	var a := ds.dot(ds)
	var b := 2.0 * os.dot(ds)
	var cc := os.dot(os) - 1.0
	var disc := b * b - 4.0 * a * cc
	if disc < 0.0:
		return null
	var tt := (-b - sqrt(disc)) / (2.0 * a)
	return {"p": o + d * tt, "dir": d}

func _process(delta: float) -> void:
	_t += delta
	_squeak_cd -= delta
	var ks := _touches.keys()
	for i in 2:
		_press_target[i] = 0.0
		if i < ks.size():
			var h: Variant = _hit(_touches[ks[i]])
			if h != null:
				_press_target[i] = 1.0
				_press_at[i] = h.p
				_press_dir[i] = h.dir
				if _press[i] < 0.2 and _squeak_cd <= 0.0:
					_squeak_cd = 0.35
					GP.sfx("plush_squeak", null, -6.0, randf_range(0.95, 1.25))
					GP.haptic(15, 0.3)
	if ks.size() >= 2:
		var d := _pinch_dist()
		if _pinch0 > 1.0:
			_stretch_target = clampf((d - _pinch0) / 400.0, -0.45, 0.6)
		var a: Variant = _hit(_touches[ks[0]])
		var b: Variant = _hit(_touches[ks[1]])
		if a != null and b != null:
			var ax: Vector3 = (b.p - a.p)
			if ax.length() > 0.01:
				_mat.set_shader_parameter("axis", ax.normalized())
	# springs: quick to press in, bouncy on release
	for i in 2:
		var k := 260.0 if _press_target[i] > _press[i] else 160.0
		var damp := 18.0 if _press_target[i] > 0.0 else 7.0
		_press_v[i] += (k * (_press_target[i] - _press[i]) - damp * _press_v[i]) * delta
		_press[i] += _press_v[i] * delta
	var was := absf(_stretch)
	_stretch_v += (140.0 * (_stretch_target - _stretch) - 8.0 * _stretch_v) * delta
	_stretch += _stretch_v * delta
	_wobble = maxf(_wobble - delta * 1.6, 0.0)
	if ks.is_empty() and (was > 0.05 or _press[0] > 0.3):
		_wobble = maxf(_wobble, 0.6)
	_mat.set_shader_parameter("press0", Vector4(_press_at[0].x, _press_at[0].y, _press_at[0].z, clampf(_press[0], -0.4, 1.3)))
	_mat.set_shader_parameter("press1", Vector4(_press_at[1].x, _press_at[1].y, _press_at[1].z, clampf(_press[1], -0.4, 1.3)))
	_mat.set_shader_parameter("dir0", _press_dir[0])
	_mat.set_shader_parameter("dir1", _press_dir[1])
	_mat.set_shader_parameter("stretch", _stretch)
	_mat.set_shader_parameter("wobble", _wobble)
	_mat.set_shader_parameter("time_s", _t)
	# idle: turn slowly so you can see all of it
	if ks.is_empty():
		_spin += delta * 0.5
	_toy.rotation.y = sin(_spin) * 0.6

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and UIKit.is_top_overlay(self):
		_close()

func _close() -> void:
	queue_free()

## An open cardboard box the Squishy sits in, like it just arrived in the post: kraft walls, the
## front flap folded down, the top flaps sprung open, a strip of tape and a little label.
func _build_box(parent: Node3D, s: float) -> void:
	var c := _aabb.get_center()
	var w := maxf(_aabb.size.x, s * 0.8) * 1.45
	var h := _aabb.size.y * 0.95
	var d := maxf(_aabb.size.z, s * 0.6) * 1.35
	var kraft := Color("#c99a5b")
	var inner := Color("#b5844a")
	var y0 := _aabb.position.y
	var root := Node3D.new()
	root.position = Vector3(c.x, y0, c.z - d * 0.12)
	parent.add_child(root)
	var t := s * 0.025
	ErrandProps.box(root, Vector3(w, t, d), Vector3(0, -t * 0.5, 0), inner)                               # floor
	ErrandProps.box(root, Vector3(w, h, t), Vector3(0, h * 0.5, -d * 0.5), inner)                         # back wall
	for sx in [-1.0, 1.0]:
		ErrandProps.box(root, Vector3(t, h, d), Vector3(sx * w * 0.5, h * 0.5, 0), kraft)                # sides
		var flap := Node3D.new()
		flap.position = Vector3(sx * w * 0.5, h, 0)
		flap.rotation.z = sx * -0.5
		root.add_child(flap)
		ErrandProps.box(flap, Vector3(w * 0.45, t, d), Vector3(sx * w * 0.225, 0, 0), kraft)
	var back_flap := Node3D.new()
	back_flap.position = Vector3(0, h, -d * 0.5)
	back_flap.rotation.x = -0.35
	root.add_child(back_flap)
	ErrandProps.box(back_flap, Vector3(w, t, d * 0.45), Vector3(0, 0, -d * 0.225), kraft)
	var front := Node3D.new()                                                                              # front flap folded down
	front.position = Vector3(0, 0, d * 0.5)
	front.rotation.x = 1.35
	root.add_child(front)
	ErrandProps.box(front, Vector3(w, h * 0.45, t), Vector3(0, h * 0.225, 0), kraft)
	ErrandProps.box(root, Vector3(w * 0.2, h + t, t * 1.4), Vector3(0, h * 0.5, -d * 0.5 + t), Color("#f1dfb8"))   # tape
	var label := ErrandProps.box(root, Vector3(w * 0.34, h * 0.2, t * 1.2), Vector3(w * 0.27, h * 0.72, -d * 0.5 + t * 1.1), Color("#fffaf0"))
	var txt := Label3D.new()
	txt.text = "FRAGILE\nsquishy inside"
	txt.font_size = 64
	txt.pixel_size = s * 0.00075
	txt.modulate = Color("#e63946")
	txt.outline_size = 0
	txt.position = Vector3(0, 0, t)
	label.add_child(txt)
	# straw-ish packing shreds on the floor
	for i in 26:
		var a := randf() * TAU
		var rr := randf_range(0.2, 0.48)
		ErrandProps.box(root, Vector3(s * 0.08, t * 0.6, s * 0.012), Vector3(cos(a) * w * rr, t * 0.4 + randf() * t, sin(a) * d * rr * 0.8), Color("#e8d29a"), Vector3(0, randf() * TAU, randf_range(-0.2, 0.2)))
