extends CanvasLayer
## Town Menu (Agent C): tabs Story, Town, Garage, Album, Wishes, Settings. Instanced by B's Main.
## Opens on Events.request_open_menu(tab) / "pause" action; pauses the tree while open and emits
## Events.request_pause(open) + Events.menu_visibility_changed(open).

const TABS := [
	["story", "Story", "quest-scroll"],
	["town", "Town", "home"],
	["garage", "Garage", "car"],
	["album", "Album", "collection-book"],
	["wishes", "Wishes", "lucky-clover"],
	["settings", "Settings", "settings"],
]
const TAB_SCRIPTS := {
	"town": "res://ui/menu/tab_town.gd", "garage": "res://ui/menu/tab_garage.gd", "album": "res://ui/menu/tab_album.gd",
	"wishes": "res://ui/menu/tab_wishes.gd", "settings": "res://ui/menu/tab_settings.gd",
	"story": "res://ui/menu/tab_story.gd",
}

var is_open := false
var current_tab := "town"
var root: Control
var _dim: ColorRect
var _sheet: PanelContainer
var _title: Label
var _coins: Label
var _content: Control
var _tab_buttons := {}
var _pages := {}
var _tw: Tween
var _ins := Vector4(20, 20, 20, 20)

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.theme = UIKit.THEME
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.visible = false
	add_child(root)
	_dim = ColorRect.new()
	_dim.color = Color(UIKit.INK, 0.0)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			close())
	root.add_child(_dim)
	_build_sheet()
	Events.request_open_menu.connect(open)
	Events.coins_changed.connect(func(total: int, _d: int) -> void: _coins.text = UIKit.fmt(total))
	get_viewport().size_changed.connect(_layout)

func _build_sheet() -> void:
	_sheet = UIKit.panel("Sheet")
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_sheet)
	var v := UIKit.vbox(0)
	_sheet.add_child(v)
	# header
	var hm := MarginContainer.new()
	hm.add_theme_constant_override("margin_left", 36)
	hm.add_theme_constant_override("margin_right", 28)
	hm.add_theme_constant_override("margin_top", 26)
	hm.add_theme_constant_override("margin_bottom", 12)
	var h := UIKit.hbox(14)
	_title = UIKit.label("Town", "Title")
	_title.add_theme_font_size_override("font_size", 58)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(_title)
	var cp := UIKit.panel("ChipGold")
	var ch := UIKit.hbox(8)
	ch.add_child(UIKit.icon_rect("coin", 48, "glyph"))
	_coins = UIKit.label(UIKit.fmt(Game.coins), "Subheading")
	ch.add_child(_coins)
	cp.add_child(ch)
	cp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(cp)
	var close_b := UIKit.button("", "SoftButton", "", 96)
	close_b.custom_minimum_size = Vector2(96, 96)
	close_b.icon = UIKit.icon("close", "solid")
	close_b.add_theme_color_override("icon_normal_color", UIKit.INK)
	close_b.add_theme_color_override("icon_pressed_color", UIKit.INK)
	close_b.add_theme_color_override("icon_hover_color", UIKit.INK)
	close_b.add_theme_constant_override("icon_max_width", 40)
	close_b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_b.click_sound = "back"
	close_b.pressed.connect(close)
	h.add_child(close_b)
	hm.add_child(h)
	v.add_child(hm)
	# content
	_content = Control.new()
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.clip_contents = true
	v.add_child(_content)
	# tab bar
	var tb_wrap := PanelContainer.new()
	var tbs := StyleBoxFlat.new()
	tbs.bg_color = UIKit.CREAM_D
	tbs.corner_radius_top_left = 36
	tbs.corner_radius_top_right = 36
	tbs.content_margin_left = 12
	tbs.content_margin_right = 12
	tbs.content_margin_top = 10
	tbs.content_margin_bottom = 10
	tbs.anti_aliasing = true
	tb_wrap.add_theme_stylebox_override("panel", tbs)
	tb_wrap.name = "TabBar"
	var tb := UIKit.hbox(6)
	for t in TABS:
		var b := JuicyButton.new()
		b.theme_type_variation = "TabButton"
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, 128)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.click_sound = "tap"
		var bv := UIKit.vbox(2)
		bv.set_anchors_preset(Control.PRESET_FULL_RECT)
		bv.alignment = BoxContainer.ALIGNMENT_CENTER
		bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := UIKit.icon_rect(t[2], 60, "color")
		ic.name = "Icon"
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		bv.add_child(ic)
		var l := UIKit.label(t[1], "Caption", HORIZONTAL_ALIGNMENT_CENTER)
		l.name = "Cap"
		l.add_theme_font_size_override("font_size", 22)
		bv.add_child(l)
		b.add_child(bv)
		b.pressed.connect(show_tab.bind(t[0]))
		tb.add_child(b)
		_tab_buttons[t[0]] = b
	tb_wrap.add_child(tb)
	v.add_child(tb_wrap)
	_tab_bar_wrap = tb_wrap
	UIKit.make_shrinkable(tb_wrap)
	_sheet.clip_contents = true

var _tab_bar_wrap: PanelContainer

func _layout() -> void:
	var vs := root.get_viewport_rect().size
	_ins = UIKit.safe_insets(get_viewport(), 0.0)
	var top := _ins.y + 56.0
	_sheet.position = Vector2(0, top) if is_open else Vector2(0, vs.y)
	# minimum first: setting size while the old (wider) minimum is in force kept the sheet at its
	# startup width, so on Android (window widens/narrows when the nav bar hides) it ran off screen
	_sheet.custom_minimum_size = Vector2(vs.x, vs.y - top)
	_sheet.size = _sheet.custom_minimum_size
	var sb: StyleBox = _tab_bar_wrap.get_theme_stylebox("panel")
	if sb is StyleBoxFlat:
		(sb as StyleBoxFlat).content_margin_bottom = 10 + _ins.w

# ------------------------------------------------------------------ open / close
func open(tab: String = "") -> void:
	if tab == "" or not TAB_SCRIPTS.has(tab):
		tab = current_tab
	if is_open:
		show_tab(tab)
		return
	is_open = true
	root.visible = true
	_coins.text = UIKit.fmt(Game.coins)
	Events.request_pause.emit(true)
	get_tree().paused = true
	Events.menu_visibility_changed.emit(true)
	UIKit.play("open")
	_layout()
	var vs := root.get_viewport_rect().size
	var top := _ins.y + 56.0
	_sheet.position = Vector2(0, vs.y)
	if _tw:
		_tw.kill()
	_tw = create_tween().set_parallel(true)
	_tw.tween_property(_dim, "color:a", 0.45, 0.3)
	_tw.tween_property(_sheet, "position:y", top, 0.48).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for p in _pages.values():
		if p.has_method("refresh"):
			p.refresh()
	show_tab(tab, true)

func close() -> void:
	if not is_open:
		return
	is_open = false
	UIKit.play("close")
	var vs := root.get_viewport_rect().size
	if _tw:
		_tw.kill()
	_tw = create_tween().set_parallel(true)
	_tw.tween_property(_dim, "color:a", 0.0, 0.25)
	_tw.tween_property(_sheet, "position:y", vs.y + 10, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tw.chain().tween_callback(func() -> void:
		if not is_open:
			root.visible = false)
	get_tree().paused = false
	Events.request_pause.emit(false)
	Events.menu_visibility_changed.emit(false)
	Game.save_game()

## Close the menu and run fn once the sheet is away (used by Restore / Drive actions).
func close_then(fn: Callable) -> void:
	close()
	await get_tree().create_timer(0.35).timeout
	fn.call()

func show_tab(tab: String, instant := false) -> void:
	var prev := current_tab
	current_tab = tab
	for k in _tab_buttons:
		var b: Button = _tab_buttons[k]
		b.set_pressed_no_signal(k == tab)
		var cap := b.find_child("Cap", true, false) as Label
		cap.add_theme_color_override("font_color", UIKit.CORAL if k == tab else UIKit.INK.lerp(UIKit.CREAM, 0.35))
		if k == tab and not instant:
			UIKit.punch(b.find_child("Icon", true, false), 0.25)
	for row in TABS:
		if row[0] == tab:
			_title.text = {"story": "Our Story", "town": "Town Projects", "garage": "Garage", "album": "Album", "wishes": "Town Wishes", "settings": "Settings"}[tab]
	var page := _page(tab)
	for k in _pages:
		if k != tab:
			_pages[k].visible = false
	page.visible = true
	if page.has_method("refresh") and not instant:
		page.refresh()
	if prev != tab or instant:
		var dir := 1.0
		var order := TABS.map(func(r): return r[0])
		if order.find(tab) < order.find(prev):
			dir = -1.0
		page.modulate.a = 0.0
		var shift := func(d: float) -> void:
			page.offset_left = d
			page.offset_right = d
		shift.call(60.0 * dir)
		var t := create_tween().set_parallel(true)
		t.tween_method(shift, 60.0 * dir, 0.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(page, "modulate:a", 1.0, 0.2)

func _page(tab: String) -> Control:
	if _pages.has(tab):
		return _pages[tab]
	var p: Control = load(TAB_SCRIPTS[tab]).new()
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.set("menu", self)
	_content.add_child(p)
	_pages[tab] = p
	if p.has_method("refresh"):
		p.refresh()
	return p

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if is_open:
			close()
		else:
			open("town")
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and UIKit.is_top_overlay(self):
		if is_open:
			close()
		elif not get_tree().paused and not StoryScene.is_open() and not CollectReveal.is_busy():
			open()               # Back while playing: the menu, on whatever page you last had open

# ------------------------------------------------------------------ in-menu feedback
var _confetti: Confetti

## Small floating note at the bottom of the sheet.
func notify(text: String) -> void:
	var p := UIKit.panel("HudPill")
	var l := UIKit.label(text, "Light", HORIZONTAL_ALIGNMENT_CENTER, true)
	l.add_theme_font_size_override("font_size", 30)
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(p)
	UIKit.fit_text(l, root.get_viewport_rect().size.x - 160.0)   # was a 1-letter-wide column running off screen
	await get_tree().process_frame
	var vs := root.get_viewport_rect().size
	p.position = Vector2((vs.x - p.size.x) / 2, vs.y - _ins.w - 300)
	UIKit.pop_in(p, 0.0, 0.8)
	await get_tree().create_timer(2.0).timeout
	if is_instance_valid(p):
		UIKit.fade_out_free(p)

func celebrate(at: Vector2, text: String) -> void:
	if _confetti == null:
		_confetti = Confetti.new()
		root.add_child(_confetti)
	root.move_child(_confetti, root.get_child_count() - 1)
	_confetti.burst(at, 70, 1000)
	notify(text)
