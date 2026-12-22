class_name HudMinimap
extends Control
## Circular minimap (Agent C). Uses Town.get_minimap() {texture, rect(world XZ)}; rotates with camera yaw.
## Markers: nav target (coral), nodes in group "minimap_marker" (meta "minimap_color": Color, optional
## meta "minimap_icon": String UI icon name), home garage from Town.get_spots("home_garage").

const RADIUS_M := 75.0

var player: Node3D
var nav_target: Variant = null
var waypoint: Variant = null          # your map waypoint (drawn as a pin even while a job leads)
var _map_tex: Texture2D
var _map_rect := Rect2(-250, -250, 500, 500)
var _town: Node
var _garage_pos: Variant = null
var _mask: Control
var _layer: Control
var _overlay: Control
var _yaw := 0.0
var _t := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP     # tap to open the big map
	gui_input.connect(_on_tap)
	custom_minimum_size = Vector2(212, 212)
	_mask = Control.new()
	_mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mask.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mask.draw.connect(_draw_mask)
	add_child(_mask)
	_layer = Control.new()
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.draw.connect(_draw_map)
	_mask.add_child(_layer)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_find_town()

func _find_town() -> void:
	_town = get_tree().get_first_node_in_group("town")
	if _town and _town.has_method("get_minimap"):
		var m = _town.get_minimap()
		if m is Dictionary and m.get("texture") is Texture2D:
			_map_tex = m.texture
			_map_rect = m.get("rect", _map_rect)
	if _town and _town.has_method("get_spots"):
		var g = _town.get_spots("home_garage")
		if g is Array and g.size() > 0:
			_garage_pos = g[0].get("pos")

func refresh_map() -> void:
	_find_town()

func _process(delta: float) -> void:
	_t += delta
	if _town == null or not is_instance_valid(_town):
		if int(_t * 2.0) % 4 == 0:
			_find_town()
	var cam := get_viewport().get_camera_3d()
	if cam:
		_yaw = lerp_angle(_yaw, cam.global_rotation.y, 1.0 - exp(-8.0 * delta))
	_layer.queue_redraw()
	_overlay.queue_redraw()

func _center() -> Vector2:
	return size / 2.0

func _radius() -> float:
	return minf(size.x, size.y) / 2.0 - 8.0

func _player_pos() -> Vector3:
	if player and is_instance_valid(player):
		return player.global_position
	return Vector3.ZERO

## world XZ -> minimap local pixel
func world_to_local(p: Vector3) -> Vector2:
	var pp := _player_pos()
	var d := Vector2(p.x - pp.x, p.z - pp.z) * (_radius() / RADIUS_M)
	return _center() + d.rotated(_yaw)

func _draw_mask() -> void:
	_mask.draw_circle(_center(), _radius(), Color.WHITE)

func _draw_map() -> void:
	var c := _center()
	var r := _radius()
	_layer.draw_circle(c, r, Color("#BFD99A"))
	if _map_tex:
		var pp := _player_pos()
		var tex_size := Vector2(_map_tex.get_size())
		var px_per_m := tex_size / _map_rect.size
		var p_tex := (Vector2(pp.x, pp.z) - _map_rect.position) * px_per_m
		var k := r / RADIUS_M
		var xf := Transform2D(_yaw, c) * Transform2D(0.0, Vector2(k / px_per_m.x, k / px_per_m.y), 0.0, Vector2.ZERO) * Transform2D(0.0, -p_tex)
		_layer.draw_set_transform_matrix(xf)
		_layer.draw_texture(_map_tex, Vector2.ZERO)
		_layer.draw_set_transform_matrix(Transform2D.IDENTITY)
	else:
		# soft placeholder: grid of streets
		var pp2 := _player_pos()
		var k2 := r / RADIUS_M
		for i in range(-6, 7):
			var off := Vector2(fposmod(-pp2.x, 40.0) + i * 40.0, 0) * k2
			var off2 := Vector2(0, fposmod(-pp2.z, 40.0) + i * 40.0) * k2
			_layer.draw_line(c + off.rotated(_yaw) + Vector2(0, -400).rotated(_yaw), c + off.rotated(_yaw) + Vector2(0, 400).rotated(_yaw), Color("#E9E2D0"), 6)
			_layer.draw_line(c + off2.rotated(_yaw) + Vector2(-400, 0).rotated(_yaw), c + off2.rotated(_yaw) + Vector2(400, 0).rotated(_yaw), Color("#E9E2D0"), 6)
	# soft vignette ring
	_layer.draw_arc(c, r - 6, 0, TAU, 64, Color(UIKit.INK, 0.12), 12, true)

func _draw_overlay() -> void:
	var c := _center()
	var r := _radius()
	# rim
	_overlay.draw_arc(c, r + 3, 0, TAU, 72, Color.WHITE, 7, true)
	_overlay.draw_arc(c, r + 7.5, 0, TAU, 72, Color(UIKit.INK, 0.18), 2.5, true)
	# garage
	if _garage_pos is Vector3:
		_marker(_garage_pos, UIKit.TEAL, "home", true)
	for n in get_tree().get_nodes_in_group("minimap_marker"):
		if n is Node3D and n.is_visible_in_tree():
			var col: Color = n.get_meta("minimap_color", UIKit.PEACH)
			_marker(n.global_position, col, n.get_meta("minimap_icon", ""), false)
	if nav_target is Vector3:
		_marker(nav_target, UIKit.CORAL, "", true, true)
	if waypoint is Vector3 and waypoint != nav_target:
		_marker(waypoint, Color("#ffc145"), "", true, false)
	# north tick
	var n_dir := Vector2(0, -1).rotated(_yaw)
	var np := c + n_dir * (r - 2)
	_overlay.draw_circle(np, 13, UIKit.INK)
	var f := get_theme_default_font()
	_overlay.draw_string(f, np + Vector2(-7, 7), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
	# player arrow
	var fwd := Vector2(0, -1)
	if player and is_instance_valid(player):
		var b := player.global_basis
		var wf := -b.z
		fwd = Vector2(wf.x, wf.z).normalized().rotated(_yaw)
	var ang := fwd.angle() + PI / 2
	var pts := PackedVector2Array([Vector2(0, -20), Vector2(14, 14), Vector2(0, 7), Vector2(-14, 14)])
	var xf := Transform2D(ang, c)
	var shadow := PackedVector2Array()
	var main := PackedVector2Array()
	for p in pts:
		main.append(xf * p)
		shadow.append(xf * (p * 1.3) + Vector2(0, 2))
	_overlay.draw_colored_polygon(shadow, Color.WHITE)
	_overlay.draw_colored_polygon(main, UIKit.CORAL)

func _marker(pos: Vector3, col: Color, icon_name: String, clamp_edge: bool, pulse := false) -> void:
	var c := _center()
	var r := _radius()
	var lp := world_to_local(pos)
	var d := lp - c
	if d.length() > r - 14:
		if not clamp_edge:
			return
		lp = c + d.normalized() * (r - 14)
	var rad := 13.0
	if pulse:
		var ph := fmod(_t * 1.4, 1.0)
		_overlay.draw_circle(lp, rad + ph * 16.0, Color(col, 0.45 * (1.0 - ph)))
	_overlay.draw_circle(lp, rad + 3.5, Color.WHITE)
	_overlay.draw_circle(lp, rad, col)
	if icon_name != "":
		var tex := UIKit.icon(icon_name, "solid")
		if tex:
			_overlay.draw_texture_rect(tex, Rect2(lp - Vector2(9, 9), Vector2(18, 18)), false)

func _on_tap(e: InputEvent) -> void:
	var up: bool = (e is InputEventScreenTouch and not e.pressed) or (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed)
	if not up:
		return
	accept_event()
	if get_tree().get_first_node_in_group("map_view") != null:
		return
	var main := get_tree().get_first_node_in_group("main")
	if main == null:
		main = get_tree().current_scene
	UIKit.play("open")
	MapView.open(main)
