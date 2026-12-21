extends SceneTree
## Builds ui/theme/sunnyside_theme.tres. Run: tools/godot.sh --headless -s res://ui/theme/build_theme.gd
## OWNER: Agent C. Re-run after changing palette/metrics.

const CREAM := Color("#FFF4E0")
const CREAM_D := Color("#F2E0C0")
const PAPER := Color("#FFFBF3")
const PEACH := Color("#FFB86B")
const CORAL := Color("#FF7A6B")
const TEAL := Color("#3AA6A0")
const INK := Color("#2D3142")
const SKY := Color("#9FD3EA")
const GOLD := Color("#FFC94A")

func _init() -> void:
	var t := Theme.new()
	var nunito := _font("res://assets/fonts/nunito-latin-800-normal.woff2")
	var nunito_b := _font("res://assets/fonts/nunito-latin-700-normal.woff2")
	var fredoka := _font("res://assets/fonts/fredoka-latin-600-normal.woff2")
	var fredoka_b := _font("res://assets/fonts/fredoka-latin-700-normal.woff2")
	t.default_font = nunito
	t.default_font_size = 30

	# ---------------- Labels
	t.set_color("font_color", "Label", INK)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0))
	_label_var(t, "Title", fredoka_b, 76, INK)
	_label_var(t, "Heading", fredoka_b, 46, INK)
	_label_var(t, "Subheading", fredoka, 36, INK)
	_label_var(t, "Body", nunito_b, 30, INK.lerp(CREAM, 0.15))
	_label_var(t, "Small", nunito_b, 28, INK.lerp(CREAM, 0.3))
	_label_var(t, "Caption", nunito, 26, INK.lerp(CREAM, 0.35))
	_label_var(t, "HudValue", fredoka_b, 40, Color.WHITE)
	_label_var(t, "HudSmall", fredoka, 28, Color.WHITE)
	_label_var(t, "Light", fredoka, 34, Color.WHITE)
	for v in ["HudValue", "HudSmall", "Light"]:
		t.set_color("font_outline_color", v, Color(INK, 0.55))
		t.set_constant("outline_size", v, 6)
	t.set_color("font_shadow_color", "Title", Color(INK, 0.15))
	t.set_constant("shadow_offset_y", "Title", 5)
	t.set_constant("shadow_offset_x", "Title", 0)

	# ---------------- Panels
	t.set_stylebox("panel", "PanelContainer", _box(CREAM, 40, 26, Color(INK, 0.28), 26, Vector2(0, 10)))
	t.set_stylebox("panel", "Panel", _box(CREAM, 40, 0, Color(INK, 0.28), 26, Vector2(0, 10)))
	_panel_var(t, "Card", _box(PAPER, 30, 22, Color(INK, 0.12), 8, Vector2(0, 5), Color("#EEDDBE"), 0, 4))
	_panel_var(t, "CardLocked", _box(Color("#EFE6D6"), 30, 22, Color(INK, 0.06), 4, Vector2(0, 3)))
	_panel_var(t, "CardDone", _box(Color("#E5F4EF"), 30, 22, Color(INK, 0.10), 6, Vector2(0, 4), Color("#BFE3D8"), 0, 4))
	_panel_var(t, "Sheet", _box(CREAM, 48, 0, Color(INK, 0.30), 40, Vector2(0, -6)))
	_panel_var(t, "HudPill", _box(Color(INK, 0.72), 40, 14, Color(INK, 0.2), 8, Vector2(0, 4)))
	_panel_var(t, "HudCard", _box(Color(PAPER, 0.97), 34, 22, Color(INK, 0.30), 18, Vector2(0, 8)))
	_panel_var(t, "Banner", _box(PAPER, 36, 24, Color(INK, 0.30), 22, Vector2(0, 10), PEACH, 6))
	_panel_var(t, "Chip", _box(Color(TEAL, 0.14), 22, 10))
	_panel_var(t, "ChipGold", _box(Color(GOLD, 0.28), 22, 10))
	_panel_var(t, "Inset", _box(CREAM_D, 26, 18))

	# ---------------- Buttons (chunky lip, squash handled by JuicyButton script)
	_button(t, "Button", PAPER, INK, fredoka, 34)
	_button(t, "PrimaryButton", CORAL, Color.WHITE, fredoka, 38)
	_button(t, "TealButton", TEAL, Color.WHITE, fredoka, 34)
	_button(t, "GoldButton", GOLD, INK, fredoka, 34)
	_button(t, "SoftButton", CREAM_D, INK, fredoka, 32)
	_button(t, "TabButton", Color(PAPER, 0.0), INK.lerp(CREAM, 0.35), fredoka, 26, true)
	_button(t, "HudButton", Color(PAPER, 0.95), INK, fredoka, 30)
	# TabButton selected look via "pressed"-like toggled state
	var tab_sel := _box(PAPER, 26, 10, Color(INK, 0.12), 6, Vector2(0, 3))
	t.set_stylebox("pressed", "TabButton", tab_sel)
	t.set_stylebox("hover_pressed", "TabButton", tab_sel)
	t.set_color("font_pressed_color", "TabButton", CORAL)
	t.set_color("font_hover_pressed_color", "TabButton", CORAL)

	# ---------------- Progress
	var pb_bg := _box(Color(INK, 0.12), 14, 0)
	var pb_fill := _box(TEAL, 14, 0)
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fill)
	t.set_font("font", "ProgressBar", nunito)
	t.set_font_size("font_size", "ProgressBar", 1)
	t.set_color("font_color", "ProgressBar", Color(0, 0, 0, 0))
	t.set_type_variation("GoldBar", "ProgressBar")
	t.set_stylebox("fill", "GoldBar", _box(GOLD, 14, 0))
	t.set_type_variation("CoralBar", "ProgressBar")
	t.set_stylebox("fill", "CoralBar", _box(CORAL, 14, 0))

	# ---------------- Slider
	var sl := _box(Color(INK, 0.14), 14, 0)
	sl.content_margin_top = 14
	sl.content_margin_bottom = 14
	var sl_fill := _box(PEACH, 14, 0)
	sl_fill.content_margin_top = 14
	sl_fill.content_margin_bottom = 14
	t.set_stylebox("slider", "HSlider", sl)
	t.set_stylebox("grabber_area", "HSlider", sl_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", sl_fill)
	var grab := load("res://assets/ui/theme/grabber.png")
	t.set_icon("grabber", "HSlider", grab)
	t.set_icon("grabber_highlight", "HSlider", grab)
	t.set_icon("grabber_disabled", "HSlider", grab)
	t.set_constant("center_grabber", "HSlider", 1)

	# ---------------- CheckButton (toggle)
	t.set_icon("checked", "CheckButton", load("res://assets/ui/theme/toggle_on.png"))
	t.set_icon("unchecked", "CheckButton", load("res://assets/ui/theme/toggle_off.png"))
	t.set_icon("checked_disabled", "CheckButton", load("res://assets/ui/theme/toggle_on.png"))
	t.set_icon("unchecked_disabled", "CheckButton", load("res://assets/ui/theme/toggle_off.png"))
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "pressed", "hover", "hover_pressed", "focus", "disabled"]:
		t.set_stylebox(st, "CheckButton", empty)
	t.set_font("font", "CheckButton", fredoka)
	t.set_font_size("font_size", "CheckButton", 32)
	for c in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(c, "CheckButton", INK)

	# ---------------- Scroll
	var sb_bg := StyleBoxFlat.new()
	sb_bg.bg_color = Color(0, 0, 0, 0)
	sb_bg.content_margin_left = 6
	sb_bg.content_margin_right = 6
	var grab_sb := _box(Color(INK, 0.18), 6, 0)
	grab_sb.content_margin_left = 6
	grab_sb.content_margin_right = 6
	t.set_stylebox("scroll", "VScrollBar", sb_bg)
	t.set_stylebox("grabber", "VScrollBar", grab_sb)
	t.set_stylebox("grabber_highlight", "VScrollBar", grab_sb)
	t.set_stylebox("grabber_pressed", "VScrollBar", grab_sb)
	t.set_stylebox("scroll", "HScrollBar", sb_bg)
	t.set_stylebox("grabber", "HScrollBar", grab_sb)
	t.set_stylebox("panel", "ScrollContainer", empty)

	# ---------------- Tooltip / misc
	t.set_stylebox("panel", "TooltipPanel", _box(INK, 18, 12))
	t.set_color("font_color", "TooltipLabel", CREAM)
	t.set_constant("separation", "VBoxContainer", 16)
	t.set_constant("separation", "HBoxContainer", 16)
	t.set_constant("h_separation", "GridContainer", 18)
	t.set_constant("v_separation", "GridContainer", 18)
	t.set_constant("line_spacing", "Label", 2)

	var err := ResourceSaver.save(t, "res://ui/theme/sunnyside_theme.tres")
	print("theme saved: ", err)
	quit()

func _font(path: String) -> FontFile:
	var f: FontFile = load(path)
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.hinting = TextServer.HINTING_LIGHT
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	f.multichannel_signed_distance_field = false
	return f

func _box(bg: Color, radius: int, margin: int, shadow := Color(0, 0, 0, 0), shadow_size := 0, shadow_off := Vector2.ZERO,
		border := Color(0, 0, 0, 0), border_w := 0, border_bottom := -1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.corner_detail = 10
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = margin
	s.content_margin_bottom = margin
	s.shadow_color = shadow
	s.shadow_size = shadow_size
	s.shadow_offset = shadow_off
	s.anti_aliasing = true
	s.anti_aliasing_size = 1.2
	if border_w > 0 or border_bottom > 0:
		s.border_color = border
		s.set_border_width_all(border_w)
		if border_bottom >= 0:
			s.border_width_bottom = border_bottom
	return s

func _label_var(t: Theme, name: String, font: Font, size: int, color: Color) -> void:
	t.set_type_variation(name, "Label")
	t.set_font("font", name, font)
	t.set_font_size("font_size", name, size)
	t.set_color("font_color", name, color)

func _panel_var(t: Theme, name: String, box: StyleBox) -> void:
	t.set_type_variation(name, "PanelContainer")
	t.set_stylebox("panel", name, box)

func _button(t: Theme, name: String, bg: Color, fg: Color, font: Font, size: int, flat := false) -> void:
	if name != "Button":
		t.set_type_variation(name, "Button")
	var lip := bg.darkened(0.22)
	var normal := _box(bg, 30, 24, Color(INK, 0.0 if flat else 0.18), 0 if flat else 6, Vector2(0, 4), lip, 0, 0 if flat else 9)
	normal.content_margin_top = 14
	normal.content_margin_bottom = 14 + (0 if flat else 9)
	var hover := normal.duplicate()
	hover.bg_color = bg.lightened(0.06)
	var pressed := _box(bg.darkened(0.04), 30, 24, Color(INK, 0.0 if flat else 0.12), 0 if flat else 3, Vector2(0, 2), lip, 0, 0 if flat else 3)
	pressed.content_margin_top = 14 + (0 if flat else 6)
	pressed.content_margin_bottom = 14 + (0 if flat else 3)
	var disabled := normal.duplicate()
	disabled.bg_color = bg.lerp(Color("#D9D0C2"), 0.7)
	disabled.border_color = disabled.bg_color.darkened(0.15)
	t.set_stylebox("normal", name, normal)
	t.set_stylebox("hover", name, hover)
	t.set_stylebox("pressed", name, pressed)
	t.set_stylebox("hover_pressed", name, pressed)
	t.set_stylebox("disabled", name, disabled)
	t.set_stylebox("focus", name, StyleBoxEmpty.new())
	t.set_font("font", name, font)
	t.set_font_size("font_size", name, size)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, name, fg)
	t.set_color("font_disabled_color", name, Color(INK, 0.4))
	t.set_color("icon_normal_color", name, Color.WHITE)
	t.set_constant("h_separation", name, 12)
	t.set_constant("icon_max_width", name, 56)
