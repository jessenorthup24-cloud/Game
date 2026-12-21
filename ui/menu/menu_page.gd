class_name MenuPage
extends ScrollContainer
## Base for Town Menu tabs (Agent C): a vertical scroll list rebuilt by refresh().

var menu: Node
var list: VBoxContainer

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

func clear() -> void:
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
