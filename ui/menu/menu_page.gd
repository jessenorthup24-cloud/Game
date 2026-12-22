class_name MenuPage
extends ScrollContainer
## Base for Town Menu tabs (Agent C): a vertical scroll list rebuilt by refresh().
##
## Touch scrolling: Godot's ScrollContainer only scrolls when a drag starts on something that lets the
## touch through, and almost every pixel of these pages is a card or a button that swallows it. So the
## page watches touches itself (_input runs before the GUI): once a finger moves vertically past
## DRAG_START it takes the drag over, cancels the press on whatever button is underneath (so lifting
## the finger never buys or restores anything) and scrolls with a little momentum. Taps are untouched.

const DRAG_START := 14.0          # px of vertical travel before a touch counts as a scroll
const FRICTION := 4.5             # momentum decay per second

var menu: Node
var list: VBoxContainer

var _press := false
var _dragging := false
var _start := Vector2.ZERO
var _pos_f := 0.0
var _vel := 0.0                   # px/s, + = content moves up (scroll value grows)
var _fling := 0.0
var _last_us := 0
var _injecting := false

func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	follow_focus = false
	scroll_deadzone = 12
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_left", 28)
	m.add_theme_constant_override("margin_right", 28)
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_bottom", 36)
	add_child(m)
	list = UIKit.vbox(20)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_child(list)

func _input(event: InputEvent) -> void:
	if _injecting or not is_visible_in_tree():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_fling = 0.0
			_dragging = false
			_press = get_global_rect().has_point(event.position)
			_start = event.position
			_pos_f = float(scroll_vertical)
			_vel = 0.0
			_last_us = Time.get_ticks_usec()
		elif _press:
			_press = false
			if _dragging:
				_dragging = false
				_fling = _vel if absf(_vel) > 120.0 else 0.0
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _press and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		if not _dragging:
			var d: Vector2 = event.position - _start
			if absf(d.y) > DRAG_START and absf(d.y) > absf(d.x) and _max_scroll() > 0.0:
				_dragging = true
				_pos_f = float(scroll_vertical)
				_cancel_press.call_deferred()
		if _dragging:
			var now := Time.get_ticks_usec()
			var dt := maxf(float(now - _last_us) / 1000000.0, 0.001)
			_last_us = now
			_pos_f = clampf(_pos_f - event.relative.y, 0.0, _max_scroll())
			scroll_vertical = int(round(_pos_f))
			_vel = lerpf(_vel, -event.relative.y / dt, 0.4)
			get_viewport().set_input_as_handled()

## Release whatever button the finger went down on, outside its rect, so it never fires "pressed".
func _cancel_press() -> void:
	_injecting = true
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = Vector2(-100000, -100000)
	up.global_position = up.position
	get_viewport().push_input(up)
	_injecting = false

func _max_scroll() -> float:
	var bar := get_v_scroll_bar()
	return maxf(0.0, bar.max_value - bar.page)

func _process(delta: float) -> void:
	if _fling == 0.0 or _dragging:
		return
	_pos_f = clampf(float(scroll_vertical) + _fling * delta, 0.0, _max_scroll())
	scroll_vertical = int(round(_pos_f))
	_fling *= exp(-FRICTION * delta)
	if absf(_fling) < 30.0 or _pos_f <= 0.0 or _pos_f >= _max_scroll():
		_fling = 0.0

func _shrink() -> void:
	UIKit.make_shrinkable(self)

func clear() -> void:
	_shrink.call_deferred()      # runs after the tab's refresh() has rebuilt the list
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()

func refresh() -> void:
	pass

## Staggered entrance for freshly built rows.
func stagger() -> void:
	var i := 0
	for c in list.get_children():
		if c is Control and i < 8:
			c.modulate.a = 0.0
			var t := c.create_tween()
			t.tween_interval(0.04 * i)
			t.tween_property(c, "modulate:a", 1.0, 0.2)
		i += 1

func section(text: String, sub := "") -> Control:
	var v := UIKit.vbox(0)
	var l := UIKit.label(text, "Heading")
	l.add_theme_font_size_override("font_size", 40)
	v.add_child(l)
	if sub != "":
		v.add_child(UIKit.label(sub, "Small", HORIZONTAL_ALIGNMENT_LEFT, true))
	return v
