class_name HudNavArrow
extends Control
## Off-screen navigation arrow / on-screen bobbing target marker (Agent C).

var target: Variant = null
var player: Node3D
var guide: RouteGuide = null     # driving: the arrow in the world follows the roads, so this one steps aside
var insets := Vector4(24, 300, 24, 330)  # left, top, right, bottom keep-out (set by HUD)
var _t := 0.0
var _alpha := 0.0
var _font: Font

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_font = UIKit.THEME.get_font("font", "Heading") if UIKit.THEME.has_font("font", "Heading") else get_theme_default_font()

func _process(delta: float) -> void:
	_t += delta
	var want := 1.0 if target is Vector3 else 0.0
	_alpha = move_toward(_alpha, want, delta * 3.0)
	if _alpha > 0.0 or want > 0.0:
		queue_redraw()

func _draw() -> void:
	if not (target is Vector3) or _alpha <= 0.0:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var tpos: Vector3 = target + Vector3(0, 2.5, 0)
	var vis := get_viewport_rect().size
	var safe := Rect2(Vector2(insets.x + 40, insets.y + 40), vis - Vector2(insets.x + insets.z + 80, insets.y + insets.w + 80))
	var behind := cam.is_position_behind(tpos)
	var sp := cam.unproject_position(tpos)
	var dist := 0.0
	if player and is_instance_valid(player):
		var me := GP.actor_pos(player)       # the walker when on foot
		dist = Vector2(me.x - target.x, me.z - target.z).length()
	if not behind and safe.has_point(sp):
		if GP.on_foot and dist < 9.0:
			return          # close by on foot: the bobbing marker in the world says it already
		# on-screen bobbing pin
		var bob := sin(_t * 3.2) * 8.0
		var p := sp + Vector2(0, -34 + bob)
		_draw_pin(p, _alpha)
		if dist > 12.0:
			_label(p + Vector2(0, -64), "%d m" % int(dist))
		return
	if guide and is_instance_valid(guide) and guide.leading():
		var ap := guide.arrow_pos()
		if not cam.is_position_behind(ap):
			_label(cam.unproject_position(ap) + Vector2(0, -58), "%d m" % int(dist))
			return
	var center := safe.get_center()
	var dir := (sp - center)
	if behind:
		dir = -dir
		if dir.length() < 1.0:
			dir = Vector2(0, 1)
	dir = dir.normalized()
	# intersect with safe rect
	var tx := (safe.size.x / 2.0) / maxf(absf(dir.x), 0.0001)
	var ty := (safe.size.y / 2.0) / maxf(absf(dir.y), 0.0001)
	var edge := center + dir * minf(tx, ty)
	var pulse := 1.0 + 0.08 * sin(_t * 5.0)
	var ang := dir.angle()
	var xf := Transform2D(ang, edge)
	var pts := PackedVector2Array([Vector2(34, 0) * pulse, Vector2(-16, -28) * pulse, Vector2(-6, 0), Vector2(-16, 28) * pulse])
	var outline := PackedVector2Array()
	var fill := PackedVector2Array()
	for q in pts:
		fill.append(xf * q)
		outline.append(xf * (q * 1.28 + Vector2(-2, 0)))
	draw_colored_polygon(outline, Color(1, 1, 1, _alpha))
	draw_colored_polygon(fill, Color(UIKit.CORAL, _alpha))
	if dist > 0.0:
		_label(edge - dir * 70.0, "%d m" % int(dist))

func _draw_pin(p: Vector2, a: float) -> void:
	draw_circle(p + Vector2(0, 4), 30, Color(UIKit.INK, 0.2 * a))
	draw_circle(p, 30, Color(1, 1, 1, a))
	draw_circle(p, 23, Color(UIKit.CORAL, a))
	var tri := PackedVector2Array([p + Vector2(-14, 22), p + Vector2(14, 22), p + Vector2(0, 46)])
	draw_colored_polygon(tri, Color(1, 1, 1, a))
	draw_circle(p, 9, Color(1, 1, 1, a))

func _label(p: Vector2, text: String) -> void:
	var fs := 30
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var r := Rect2(p - Vector2(w / 2.0 + 16, 22), Vector2(w + 32, 44))
	draw_style_box(_pill(), r)
	draw_string(_font, Vector2(r.position.x + 16, p.y + 11), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, _alpha))

var _pill_sb: StyleBoxFlat
func _pill() -> StyleBoxFlat:
	if _pill_sb == null:
		_pill_sb = StyleBoxFlat.new()
		_pill_sb.set_corner_radius_all(22)
		_pill_sb.anti_aliasing = true
	_pill_sb.bg_color = Color(UIKit.INK, 0.75 * _alpha)
	return _pill_sb
