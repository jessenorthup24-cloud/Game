class_name SunnyLogo
extends Control
## "Sunnyside" logo: rotating sun with rays behind bouncy per-letter title (Agent C).

@export var title := "Sunnyside"
@export var font_size := 124
@export var tagline := "a cozy little town on the mend"
var sun_scale := 1.0
var _t := 0.0
var _letters: Array[Label] = []
var _row: HBoxContainer
var _tag: Label

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(640, 420)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", -2)
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_row)
	var font: Font = UIKit.THEME.get_font("font", "Title")
	var cols := [UIKit.CORAL, Color("#FF8F5E"), UIKit.PEACH, UIKit.GOLD, UIKit.TEAL, Color("#4FB8C9"), UIKit.CORAL, Color("#FF8F5E"), UIKit.PEACH]
	for i in title.length():
		var l := Label.new()
		l.text = title[i]
		l.add_theme_font_override("font", font)
		l.add_theme_font_size_override("font_size", font_size)
		l.add_theme_color_override("font_color", cols[i % cols.size()])
		l.add_theme_color_override("font_outline_color", Color.WHITE)
		l.add_theme_constant_override("outline_size", 26)
		l.add_theme_color_override("font_shadow_color", Color(UIKit.INK, 0.22))
		l.add_theme_constant_override("shadow_offset_y", 10)
		l.add_theme_constant_override("shadow_offset_x", 0)
		l.add_theme_constant_override("shadow_outline_size", 26)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_row.add_child(l)
		_letters.append(l)
	_tag = UIKit.label(tagline, "Subheading", HORIZONTAL_ALIGNMENT_CENTER)
	_tag.add_theme_color_override("font_color", UIKit.INK.lerp(UIKit.CREAM, 0.15))
	_tag.add_theme_color_override("font_outline_color", Color(UIKit.CREAM, 0.9))
	_tag.add_theme_constant_override("outline_size", 12)
	add_child(_tag)
	resized.connect(_place)
	_place()

func _place() -> void:
	_row.size = Vector2(size.x, 0)
	_row.position = Vector2(0, size.y * 0.5 - font_size * 0.62)
	_tag.size = Vector2(size.x, 0)
	_tag.position = Vector2(0, size.y * 0.5 + font_size * 0.62)

## Letters drop in one by one.
func intro(delay := 0.0) -> void:
	for i in _letters.size():
		var l := _letters[i]
		l.modulate.a = 0.0
		var t := l.create_tween()
		t.tween_interval(delay + i * 0.06)
		t.tween_property(l, "modulate:a", 1.0, 0.15)
	_tag.modulate.a = 0.0
	var tt := _tag.create_tween()
	tt.tween_interval(delay + _letters.size() * 0.06 + 0.2)
	tt.tween_property(_tag, "modulate:a", 1.0, 0.5)

func _process(delta: float) -> void:
	_t += delta
	for i in _letters.size():
		var l := _letters[i]
		l.position.y = sin(_t * 2.4 - i * 0.55) * 7.0
	queue_redraw()

func _draw() -> void:
	var c := Vector2(size.x * 0.5, size.y * 0.5 - font_size * 0.15)
	var r := 150.0 * sun_scale
	if r <= 1.0:
		return
	# glow
	for k in 5:
		draw_circle(c, r * (1.9 - k * 0.15), Color(UIKit.GOLD, 0.05 + k * 0.02))
	# rays
	var n := 16
	for i in n:
		var a := _t * 0.25 + TAU * i / n
		var w := 0.11
		var l1 := r * 1.12
		var l2 := r * (1.55 if i % 2 == 0 else 1.38)
		var pts := PackedVector2Array([c + Vector2.from_angle(a - w) * l1, c + Vector2.from_angle(a) * l2, c + Vector2.from_angle(a + w) * l1])
		draw_colored_polygon(pts, Color(UIKit.PEACH, 0.85))
	draw_circle(c, r, UIKit.GOLD)
	draw_circle(c + Vector2(-r * 0.18, -r * 0.2), r * 0.62, Color(1, 1, 1, 0.18))
