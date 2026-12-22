class_name MapView
extends CanvasLayer
## The big map: tap the minimap to open it. Shows the town (the baked minimap picture) with what you
## can do right now: job pickups, townsfolk with errands, projects ready to restore, the mansion and
## your garage. Tap one to see what it is and set a waypoint; the HUD arrow and the minimap then
## guide you there until you arrive (or clear it). Drag to pan, pinch / scroll to zoom.

const PIN := 64.0

var main: Node
var _root: Control
var _map: Control
var _tex: Texture2D
var _rect := Rect2(-250, -250, 500, 500)     # world x/z covered by the picture
var _zoom := 1.0
var _pan := Vector2.ZERO                       # world x/z at the centre of the view
var _items: Array = []                         # {pos:Vector3, icon, title, sub, col}
var _sel := -1
var _card: PanelContainer
var _touches := {}
var _drag_from := Vector2.ZERO
var _moved := 0.0
var _pinch0 := 0.0
var _zoom0 := 1.0

static func open(m: Node) -> MapView:
	var v := MapView.new()
	v.main = m
	m.get_tree().root.add_child(v)
	return v

func _ready() -> void:
	layer = 55
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("map_view")
	get_tree().paused = true          # the world waits while you look at the map
	tree_exiting.connect(func() -> void: get_tree().paused = false)
	var town := get_tree().get_first_node_in_group("town")
	if town and town.has_method("get_minimap"):
		var mm = town.get_minimap()
		if mm is Dictionary:
			_tex = mm.get("texture")
			_rect = mm.get("rect", _rect)
	_root = Control.new()
	_root.theme = UIKit.THEME
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.13, 0.12, 0.2, 0.94)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_map = Control.new()
	_map.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.draw.connect(_draw)
	_root.add_child(_map)
	var vs := _root.get_viewport_rect().size
	var title := UIKit.label("Town Map", "Heading", HORIZONTAL_ALIGNMENT_LEFT)
	title.add_theme_color_override("font_color", Color("#fffaf0"))
	title.position = Vector2(32, 40)
	title.size = Vector2(vs.x - 200, 80)
	_root.add_child(title)
	var close := UIKit.button("", "SoftButton", "close", 96)
	close.position = Vector2(vs.x - 128, 32)
	close.size = Vector2(96, 96)
	close.pressed.connect(queue_free)
	_root.add_child(close)
	var legend := UIKit.label("Tap a pin to set a waypoint", "Small", HORIZONTAL_ALIGNMENT_LEFT)
	legend.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	legend.position = Vector2(34, 118)
	legend.size = Vector2(vs.x - 68, 40)
	_root.add_child(legend)
	_card = PanelContainer.new()
	_card.theme_type_variation = "Card"
	_card.visible = false
	_root.add_child(_card)
	var me := GP.actor_pos(main.player) if main and main.player else Vector3.ZERO
	_pan = Vector2(me.x, me.z)
	_zoom = 1.6
	_gather()
	if GP.waypoint is Vector3:
		_show_card(-1)

## What's worth going to right now.
func _gather() -> void:
	_items.clear()
	var jm := get_tree().get_first_node_in_group("job_manager")
	if jm:
		for o in jm.offers:
			_items.append({"pos": o.pos, "icon": str(o.get("icon", "star")), "title": str(o.get("title", "Job")),
				"sub": "Job: +%s coins" % UIKit.fmt(int(o.get("coins", 0))), "col": UIKit.CORAL})
	if main and main.errands:
		for id in main.errands.givers:
			var g: Dictionary = main.errands.givers[id]
			_items.append({"pos": g.pos, "icon": "quest-marker", "title": str(g.tpl.get("title", g.tpl.giver)),
				"sub": "Errand for %s" % str(g.tpl.giver), "col": Color("#ffc145")})
	var town := get_tree().get_first_node_in_group("town")
	if town and town.has_method("get_restoration_sites"):
		var unlocked := GP.unlocked_districts()
		for s in town.get_restoration_sites():
			if Game.is_restored(s.id) or not unlocked.has(s.district):
				continue
			var row := Game.find_row("restorations", s.id)
			var cost := int(row.get("cost", 0))
			var ready := Game.coins >= cost and Game.level >= int(row.get("level", 1))
			_items.append({"pos": s.pos, "icon": "hammer", "title": str(s.title),
				"sub": ("Ready to restore: " if ready else "Restore for ") + UIKit.fmt(cost) + " coins", "col": Color("#3aa6a0")})
	if main and main.mansion:
		var n := Game.mansion_next()
		_items.append({"pos": main.mansion.global_position, "icon": "home", "title": "Your Mansion",
			"sub": ("Next: " + str(n.get("name", ""))) if not n.is_empty() else "All rebuilt!", "col": Color("#b388ff")})
	for g in GP.spots("home_garage"):
		_items.append({"pos": g.pos, "icon": "car", "title": "Home Garage", "sub": "Change ride, upgrades", "col": Color("#4d96ff")})
		break

# ------------------------------------------------------------------ drawing
func _view_rect() -> Rect2:
	var vs := _root.get_viewport_rect().size
	return Rect2(Vector2(16, 170), Vector2(vs.x - 32, vs.y - 170 - 330))

func _px_per_m() -> float:
	var vr := _view_rect()
	return minf(vr.size.x, vr.size.y) / _rect.size.x * _zoom * 1.0

func world_to_screen(p: Vector3) -> Vector2:
	var vr := _view_rect()
	return vr.get_center() + (Vector2(p.x, p.z) - _pan) * _px_per_m()

func _draw() -> void:
	var vr := _view_rect()
	_map.draw_rect(vr, Color(0.55, 0.75, 0.5))
	if _tex:
		var tl := world_to_screen(Vector3(_rect.position.x, 0, _rect.position.y))
		var br := world_to_screen(Vector3(_rect.end.x, 0, _rect.end.y))
		var dst := Rect2(tl, br - tl)
		var clip := dst.intersection(vr)
		if clip.has_area():
			var tsz := Vector2(_tex.get_size())
			var src := Rect2((clip.position - dst.position) / dst.size * tsz, clip.size / dst.size * tsz)
			_map.draw_texture_rect_region(_tex, clip, src)
	var font := _root.get_theme_default_font()
	for i in _items.size():
		var it: Dictionary = _items[i]
		var sp := world_to_screen(it.pos)
		if not vr.grow(-8).has_point(sp):
			continue
		var big := i == _sel
		var r := PIN * (0.62 if big else 0.5)
		_map.draw_circle(sp + Vector2(0, 4), r + 3, Color(0, 0, 0, 0.25))
		_map.draw_circle(sp, r + 3, Color.WHITE)
		_map.draw_circle(sp, r, it.col)
		var ic := UIKit.icon(str(it.icon), "glyph")
		if ic:
			var s := r * 1.2
			_map.draw_texture_rect(ic, Rect2(sp - Vector2(s, s) * 0.5, Vector2(s, s)), false)
	if GP.waypoint is Vector3:
		var wp := world_to_screen(GP.waypoint)
		_map.draw_circle(wp, 14, Color.WHITE)
		_map.draw_circle(wp, 10, UIKit.CORAL)
		_map.draw_arc(wp, 22 + sin(Time.get_ticks_msec() * 0.006) * 4.0, 0, TAU, 32, UIKit.CORAL, 4.0)
	# you
	if main and main.player:
		var me := GP.actor_pos(main.player)
		var sp := world_to_screen(me)
		var cam := get_viewport().get_camera_3d()
		var yaw := cam.global_rotation.y if cam else 0.0
		var fwd := Vector2(-sin(yaw), -cos(yaw))
		var right := Vector2(-fwd.y, fwd.x)
		var pts := PackedVector2Array([sp + fwd * 22, sp - fwd * 14 + right * 15, sp - fwd * 6, sp - fwd * 14 - right * 15])
		_map.draw_colored_polygon(pts, Color.WHITE)
		var pts2 := PackedVector2Array([sp + fwd * 16, sp - fwd * 9 + right * 10, sp - fwd * 3, sp - fwd * 9 - right * 10])
		_map.draw_colored_polygon(pts2, UIKit.CORAL)
	if font:
		pass

func _process(_d: float) -> void:
	_map.queue_redraw()

# ------------------------------------------------------------------ input
func _input(event: InputEvent) -> void:
	var touch := DisplayServer.is_touchscreen_available()
	if event is InputEventScreenTouch:
		if event.pressed:
			if not _view_rect().has_point(event.position):
				return
			_touches[event.index] = event.position
			_drag_from = event.position
			_moved = 0.0
			if _touches.size() == 2:
				_pinch0 = _pinch()
				_zoom0 = _zoom
		else:
			if _touches.has(event.index) and _touches.size() == 1 and _moved < 18.0:
				_tap(event.position)
			_touches.erase(event.index)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and _touches.has(event.index):
		var prev: Vector2 = _touches[event.index]
		_touches[event.index] = event.position
		if _touches.size() == 1:
			_moved += event.relative.length()
			_pan -= (event.position - prev) / _px_per_m()
		elif _touches.size() == 2 and _pinch0 > 1.0:
			_zoom = clampf(_zoom0 * _pinch() / _pinch0, 0.8, 6.0)
			_moved += 99.0
		_clamp_pan()
		get_viewport().set_input_as_handled()
	elif not touch and event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom = clampf(_zoom * 1.15, 0.8, 6.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom = clampf(_zoom / 1.15, 0.8, 6.0)
		elif event.button_index == MOUSE_BUTTON_LEFT and _view_rect().has_point(event.position):
			if event.pressed:
				_drag_from = event.position
				_moved = 0.0
				_touches[0] = event.position
			else:
				if _moved < 18.0:
					_tap(event.position)
				_touches.erase(0)
	elif not touch and event is InputEventMouseMotion and _touches.has(0):
		_moved += event.relative.length()
		_pan -= event.relative / _px_per_m()
		_clamp_pan()

func _pinch() -> float:
	var ks := _touches.keys()
	return (_touches[ks[0]] as Vector2).distance_to(_touches[ks[1]]) if ks.size() >= 2 else 0.0

func _clamp_pan() -> void:
	_pan.x = clampf(_pan.x, _rect.position.x, _rect.end.x)
	_pan.y = clampf(_pan.y, _rect.position.y, _rect.end.y)

func _tap(at: Vector2) -> void:
	var best := -1
	var bd := PIN * 0.9
	for i in _items.size():
		var d := world_to_screen(_items[i].pos).distance_to(at)
		if d < bd:
			bd = d
			best = i
	_sel = best
	UIKit.play("tap")
	_show_card(best)

func _show_card(i: int) -> void:
	for c in _card.get_children():
		c.queue_free()
	var vs := _root.get_viewport_rect().size
	var v := UIKit.vbox(10)
	var h := UIKit.hbox(14)
	var title := ""
	var sub := ""
	var icon := "quest-marker"
	if i >= 0:
		title = str(_items[i].title)
		sub = str(_items[i].sub)
		icon = str(_items[i].icon)
	elif GP.waypoint is Vector3:
		title = str(GP.waypoint_label) if GP.waypoint_label != "" else "Waypoint"
		sub = "%d m away" % int(GP.flat_dist(GP.waypoint, GP.actor_pos(main.player)))
	else:
		_card.visible = false
		return
	h.add_child(UIKit.icon_rect(icon, 64, "color"))
	var tv := UIKit.vbox(2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(UIKit.label(title, "Subheading", HORIZONTAL_ALIGNMENT_LEFT, true))
	tv.add_child(UIKit.label(sub, "Small", HORIZONTAL_ALIGNMENT_LEFT, true))
	h.add_child(tv)
	v.add_child(h)
	var bh := UIKit.hbox(12)
	if i >= 0:
		var go := UIKit.button("Set waypoint", "PrimaryButton", "quest-marker", 92)
		go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pos: Vector3 = _items[i].pos
		go.pressed.connect(func() -> void:
			GP.set_waypoint(pos, title)
			UIKit.play("confirm")
			queue_free())
		bh.add_child(go)
	if GP.waypoint is Vector3:
		var clr := UIKit.button("Clear", "SoftButton", "", 92)
		clr.custom_minimum_size.x = 180
		clr.pressed.connect(func() -> void:
			GP.set_waypoint(null, "")
			_sel = -1
			_show_card(-1))
		bh.add_child(clr)
	v.add_child(bh)
	_card.add_child(v)
	_card.visible = true
	_card.position = Vector2(24, vs.y - 300)
	_card.size = Vector2(vs.x - 48, 0)
	UIKit.make_shrinkable(_card)
