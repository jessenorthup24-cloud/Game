extends Node
## Title screen (Agent C): orbiting 3D town (or painted backdrop), logo, Play/Settings, GitHub update checker.

const GAME_SCENE := "res://game/Main.tscn"
const TOWN_SCENE := "res://world/Town.tscn"
const RELEASES_URL := "https://api.github.com/repos/jessenorthup24-cloud/game/releases/latest"

var ui: Control
var _cam: Camera3D
var _orbit := 0.0
var _orbit_center := Vector3.ZERO
var _orbit_radius := 150.0
var _play: Button
var _update_btn: Button
var _update_url := ""
var _settings_layer: Control
var _settings_sheet: Control
var _settings_closing := false
var _http: HTTPRequest
var _leaving := false

func _ready() -> void:
	get_tree().paused = false
	_build_backdrop()
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	ui = Control.new()
	ui.theme = UIKit.THEME
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)
	_build_ui()
	Audio.music("lofi_a_cup_of_tea")
	Audio.ambience("")
	_check_update()

func _town_ready() -> bool:
	return ResourceLoader.exists(TOWN_SCENE)

func _build_backdrop() -> void:
	if _town_ready():
		var town: Node = load(TOWN_SCENE).instantiate()
		add_child(town)
		_cam = Camera3D.new()
		_cam.fov = 40
		_cam.far = 900
		add_child(_cam)
		_cam.make_current()
		if town.has_method("get_minimap"):
			var m = town.get_minimap()
			if m is Dictionary and m.get("rect") is Rect2:
				var r: Rect2 = m.rect
				_orbit_center = Vector3(r.get_center().x, 0, r.get_center().y)
				_orbit_radius = clampf(maxf(r.size.x, r.size.y) * 0.3, 80.0, 150.0)
		if town.has_method("set_time_of_day"):
			town.set_time_of_day(0.58)
		_clear_fog.call_deferred(town)
		_place_cam()
		# soft cream veil so UI reads well over the 3D scene
		var veil_layer := CanvasLayer.new()
		veil_layer.layer = 1
		add_child(veil_layer)
		var veil := TextureRect.new()
		var g := Gradient.new()
		g.set_color(0, Color(UIKit.CREAM, 0.0))
		g.set_color(1, Color(UIKit.CREAM, 0.0))
		g.add_point(0.55, Color(UIKit.CREAM, 0.0))
		g.add_point(0.85, Color(UIKit.CREAM, 0.35))
		g.set_color(g.get_point_count() - 1, Color(UIKit.CREAM, 0.6))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill_from = Vector2(0, 0)
		gt.fill_to = Vector2(0, 1)
		veil.texture = gt
		veil.set_anchors_preset(Control.PRESET_FULL_RECT)
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		veil_layer.add_child(veil)
	else:
		var layer := CanvasLayer.new()
		layer.layer = 0
		add_child(layer)
		layer.add_child(TitleBackdrop.new())

## The gameplay fog is tuned for the close chase camera; push it back for the wide title shot.
func _clear_fog(town: Node) -> void:
	for we in town.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = we.environment
		if env and env.fog_enabled:
			env = env.duplicate()
			env.fog_depth_begin = 260.0
			env.fog_depth_end = 900.0
			we.environment = env

func _place_cam() -> void:
	if _cam == null:
		return
	var p := _orbit_center + Vector3(sin(_orbit), 0, cos(_orbit)) * _orbit_radius + Vector3(0, _orbit_radius * 0.5, 0)
	_cam.global_position = p
	_cam.look_at(_orbit_center + Vector3(0, _orbit_radius * 0.08, 0), Vector3.UP)

func _process(delta: float) -> void:
	_orbit += delta * TAU / 140.0
	_place_cam()

func _build_ui() -> void:
	var vs := ui.get_viewport_rect().size
	var ins := UIKit.safe_insets(get_viewport(), 24.0)
	var logo := SunnyLogo.new()
	ui.add_child(logo)
	logo.intro(0.1)
	var col := UIKit.vbox(22)
	col.alignment = BoxContainer.ALIGNMENT_END
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(col)
	_logo = logo
	_col = col
	_layout_title()
	get_viewport().size_changed.connect(_layout_title)
	var info := UIKit.panel("HudPill")
	info.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var ih := UIKit.hbox(12)
	ih.add_child(UIKit.icon_rect("coin", 44, "glyph"))
	ih.add_child(UIKit.label(UIKit.fmt(Game.coins), "HudSmall"))
	var sep := UIKit.label("  ·  ", "HudSmall")
	ih.add_child(sep)
	ih.add_child(UIKit.label("Town Lv %d" % Game.level, "HudSmall"))
	info.add_child(ih)
	info.visible = not Game.first_run
	col.add_child(info)
	_update_btn = UIKit.button("Update available!", "TealButton", "download", 100)
	_update_btn.visible = false
	_update_btn.pressed.connect(func() -> void:
		if _update_url != "":
			OS.shell_open(_update_url))
	col.add_child(_update_btn)
	_play = UIKit.button("Play" if Game.first_run else "Continue", "PrimaryButton", "", 140)
	_play.add_theme_font_size_override("font_size", 56)
	_play.click_sound = "confirm"
	_play.pressed.connect(_on_play)
	col.add_child(_play)
	var sb := UIKit.button("Settings", "Button", "settings", 104)
	sb.add_theme_constant_override("icon_max_width", 48)
	sb.pressed.connect(_open_settings)
	col.add_child(sb)
	var ver := UIKit.label("v%s" % ProjectSettings.get_setting("application/config/version", "1.0.0"), "HudSmall", HORIZONTAL_ALIGNMENT_CENTER)
	ver.modulate.a = 0.85
	col.add_child(ver)
	for i in col.get_child_count():
		var c: Control = col.get_child(i)
		if c.visible:
			c.modulate.a = 0.0
			var t := c.create_tween()
			t.tween_interval(0.6 + i * 0.08)
			t.tween_property(c, "modulate:a", 1.0, 0.35)
	# idle breathing on Play
	var bt := _play.create_tween().set_loops()
	bt.tween_interval(1.4)
	bt.tween_property(_play, "scale", Vector2(1.04, 1.04), 0.5).set_trans(Tween.TRANS_SINE)
	bt.tween_property(_play, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_SINE)

var _logo: Control
var _col: Control

## Re-fit on every window change (Android resizes the window after start when the bars hide).
func _layout_title() -> void:
	var vs := ui.get_viewport_rect().size
	var ins := UIKit.safe_insets(get_viewport(), 24.0)
	_logo.position = Vector2(0, ins.y + vs.y * 0.06)
	_logo.size = Vector2(vs.x, 440)
	_col.position = Vector2(80, 0)
	_col.size = Vector2(vs.x - 160, vs.y - ins.w - 60)

func _on_play() -> void:
	if _leaving:
		return
	_leaving = true
	var fade := ColorRect.new()
	fade.color = Color(UIKit.CREAM, 0.0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(fade)
	var spin := SunnyLogo.new()
	spin.title = ""
	spin.tagline = "Warming up the town..."
	spin.set_anchors_preset(Control.PRESET_FULL_RECT)
	spin.sun_scale = 0.45
	spin.modulate.a = 0.0
	ui.add_child(spin)
	var t := create_tween().set_parallel(true)
	t.tween_property(fade, "color:a", 1.0, 0.4)
	t.tween_property(spin, "modulate:a", 1.0, 0.4)
	await t.finished
	if not ResourceLoader.exists(GAME_SCENE):
		Events.toast.emit("The town isn't ready yet!", "warning")
		return
	await get_tree().process_frame
	get_tree().change_scene_to_file(GAME_SCENE)

## Android Back: close Settings, or leave the game from the title itself.
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST or _leaving:
		return
	for n in get_tree().get_nodes_in_group(UIKit.OVERLAY_GROUP):
		if not n.is_queued_for_deletion():
			return                      # the storybook is open on top and closes itself
	if _settings_layer:
		_close_settings()
	else:
		get_tree().quit()

func _close_settings() -> void:
	if _settings_layer == null or _settings_closing:
		return
	_settings_closing = true
	Game.save_game()
	UIKit.play("back")
	var t := create_tween()
	t.tween_property(_settings_sheet, "position:y", ui.get_viewport_rect().size.y, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void:
		_settings_layer.queue_free()
		_settings_layer = null
		_settings_closing = false)

func _open_settings() -> void:
	if _settings_layer:
		return
	_settings_layer = Control.new()
	_settings_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(_settings_layer)
	var dim := ColorRect.new()
	dim.color = Color(UIKit.INK, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_layer.add_child(dim)
	var vs := ui.get_viewport_rect().size
	var ins := UIKit.safe_insets(get_viewport(), 24.0)
	var sheet := UIKit.panel("Sheet")
	sheet.position = Vector2(0, ins.y + 90)
	sheet.size = Vector2(vs.x, vs.y - ins.y - 90)
	_settings_layer.add_child(sheet)
	var v := UIKit.vbox(0)
	var hm := UIKit.margin(26)
	var h := UIKit.hbox(12)
	var tl := UIKit.label("Settings", "Title")
	tl.add_theme_font_size_override("font_size", 58)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tl)
	var close := UIKit.button("", "SoftButton", "", 96)
	close.custom_minimum_size = Vector2(96, 96)
	close.icon = UIKit.icon("close", "solid")
	close.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close.add_theme_color_override("icon_normal_color", UIKit.INK)
	close.add_theme_color_override("icon_pressed_color", UIKit.INK)
	close.add_theme_constant_override("icon_max_width", 40)
	close.click_sound = ""
	h.add_child(close)
	hm.add_child(h)
	v.add_child(hm)
	var page: MenuPage = load("res://ui/menu/tab_settings.gd").new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(page)
	page.refresh()
	sheet.add_child(v)
	UIKit.play("open")
	var y0 := sheet.position.y
	sheet.position.y = vs.y
	create_tween().tween_property(sheet, "position:y", y0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_settings_sheet = sheet
	close.pressed.connect(_close_settings)

# ------------------------------------------------------------------ update checker
func _check_update() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 8.0
	add_child(_http)
	_http.request_completed.connect(_on_release)
	var err := _http.request(RELEASES_URL, PackedStringArray(["User-Agent: Sunnyside-Game", "Accept: application/vnd.github+json"]))
	if err != OK:
		_http.queue_free()

func _on_release(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_http.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var d = JSON.parse_string(body.get_string_from_utf8())
	if not d is Dictionary:
		return
	var tag := str(d.get("tag_name", ""))
	var current := str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	if not is_newer(tag, current):
		return
	var url := ""
	for a in d.get("assets", []):
		if a is Dictionary and str(a.get("name", "")).to_lower().ends_with(".apk"):
			url = str(a.get("browser_download_url", ""))
			break
	if url == "":
		url = str(d.get("html_url", ""))
	if url == "":
		return
	_update_url = url
	_update_btn.text = "Update to %s" % tag
	_update_btn.visible = true
	UIKit.pop_in(_update_btn)

static func is_newer(tag: String, current: String) -> bool:
	var a := _ver(tag)
	var b := _ver(current)
	for i in 3:
		if a[i] != b[i]:
			return a[i] > b[i]
	return false

static func _ver(s: String) -> Array:
	s = s.strip_edges().trim_prefix("v").trim_prefix("V")
	var parts := s.split(".")
	var out := [0, 0, 0]
	for i in mini(3, parts.size()):
		var digits := ""
		for ch in parts[i]:
			if ch >= "0" and ch <= "9":
				digits += ch
			else:
				break
		out[i] = int(digits) if digits != "" else 0
	return out
