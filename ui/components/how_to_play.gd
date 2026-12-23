class_name HowToPlay
extends CanvasLayer
## "How Sunnyside works": a short swipe-through storybook that explains the core loop
## (drive -> jobs -> coins -> restore -> Town Level -> new districts & vehicles -> more jobs).
## Shown on a first run and once after the update that added it; replay from Settings > How to play.
## Pauses the game while open. Emits `closed` when dismissed.

signal closed

var _root: Control
var _card: PanelContainer
var _icon: TextureRect
var _title: Label
var _body: Label
var _extra: Control
var _dots: HBoxContainer
var _back: Button
var _next: Button
var _page := 0
var _pages: Array = []
var _was_paused := false
var _swipe_from := Vector2.ZERO

static func open(tree: SceneTree) -> HowToPlay:
	var h := HowToPlay.new()
	tree.root.add_child(h)
	return h

func _ready() -> void:
	layer = 40
	add_to_group(UIKit.OVERLAY_GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_pages = _build_pages()
	_was_paused = get_tree().paused
	get_tree().paused = true
	Events.request_pause.emit(true)
	_root = Control.new()
	_root.theme = UIKit.THEME
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.gui_input.connect(_on_swipe)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(UIKit.INK, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	_build_card()
	_show(0)
	UIKit.make_shrinkable(_card)
	UIKit.play("open")

func _build_pages() -> Array:
	var lv := {}
	var names := {}
	for d in Game.table("districts"):
		lv[d.id] = int(d.get("unlock_level", 1))
		names[d.id] = str(d.get("name", d.id))
	var dn := func(id: String, fallback_lv: int, fallback: String) -> String:
		return "%s at level %d" % [names.get(id, fallback), lv.get(id, fallback_lv)]
	return [
		{"icon": "sun", "title": "Welcome to Sunnyside!",
			"body": "The town has gone a little sleepy. You'll wake it up again, one odd job at a time. Here's how it works."},
		{"icon": "touch-hold", "title": "Hold to drive, slide to steer",
			"body": "Touch and hold anywhere to drive. Slide your thumb left or right to steer, and let go to roll to a stop. Back and Honk are at the bottom right."},
		{"icon": "location", "title": "Do odd jobs",
			"body": "Glowing pins around town are jobs. Drive into one, tap Let's go!, then follow the arrow. Every job pays coins and Town Spirit (the stars that fill your level bar)."},
		{"icon": "user", "title": "Hop out and help on foot",
			"body": "Stop and tap Get out, then drag anywhere to walk (drag far to sprint). Anyone with a ! over their head has an errand: load a truck, stack a delivery, round up runaway hens, or walk a post round. Beat the clock for a tip. Tap Get in near your ride, or Call car if you wandered off."},
		{"icon": "heart", "title": "Axes, blasters and Squishies",
			"body": "Some neighbors lend you their axe to fell a few trees for firewood, or their foam blaster to keep zombies off the doorstep (it aims and fires by itself). And 50 Squishies are hiding behind houses and under trees: listen for a squeak, then squish them in the Album."},
		{"icon": "home", "title": "Spend coins to restore the town",
			"body": "Tap Town at the bottom left and restore a project, like the Wishing Fountain. Each one brings part of Sunnyside back to life and gives you more Town Spirit. Nan's old house on Harbor Road gets rebuilt there too, one stage at a time."},
		{"icon": "star", "title": "Grow your Town Level",
			"body": "Town Spirit raises your Town Level. New levels open new districts: %s, %s, %s and %s. They also put new vehicles in the Garage, and new vehicles unlock new kinds of jobs." % [
				dn.call("harbor", 3, "Seaside Harbor"), dn.call("farms", 6, "Clover Farms"), dn.call("works", 9, "Ironworks Quarry"), dn.call("airfield", 12, "Skyfield Airfield")]},
		{"icon": "", "title": "That's the whole loop", "loop": true,
			"body": "Extras along the way: Wishes are bonus goals worth coins, and hidden stamps and scenic viewpoints fill your Album. Clocks only ever add a bonus and there's no way to fail, so take it easy. Follow the story card whenever you want to know what's next."},
	]

func _build_card() -> void:
	_card = UIKit.panel("Sheet")
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_card)
	var m := UIKit.margin(40)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(m)
	var v := UIKit.vbox(22)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)
	var top := UIKit.hbox(8)
	top.add_child(UIKit.label("How Sunnyside works", "Caption"))
	top.add_child(UIKit.spacer())
	var skip := UIKit.button("Skip", "SoftButton", "", 72)
	skip.custom_minimum_size.x = 140
	skip.click_sound = "back"
	skip.pressed.connect(close)
	top.add_child(skip)
	v.add_child(top)
	_icon = UIKit.icon_rect("sun", 200, "color")
	_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(_icon)
	_extra = VBoxContainer.new()
	_extra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_extra)
	_title = UIKit.label("", "Title", HORIZONTAL_ALIGNMENT_CENTER, true)
	_title.add_theme_font_size_override("font_size", 50)
	v.add_child(_title)
	_body = UIKit.label("", "Body", HORIZONTAL_ALIGNMENT_CENTER, true)
	_body.add_theme_font_size_override("font_size", 32)
	_body.custom_minimum_size.y = 260
	v.add_child(_body)
	_dots = UIKit.hbox(14)
	_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_dots)
	var nav := UIKit.hbox(18)
	_back = UIKit.button("Back", "SoftButton", "", 104)
	_back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_back.click_sound = "back"
	_back.pressed.connect(func() -> void: _show(_page - 1))
	nav.add_child(_back)
	_next = UIKit.button("Next", "PrimaryButton", "", 104)
	_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next.pressed.connect(func() -> void:
		if _page >= _pages.size() - 1:
			close()
		else:
			_show(_page + 1))
	nav.add_child(_next)
	v.add_child(nav)
	_layout.call_deferred()
	get_viewport().size_changed.connect(_layout)

func _layout() -> void:
	if not is_instance_valid(_card):
		return
	var vs := _root.get_viewport_rect().size
	var w := minf(vs.x - 48.0, 680.0)
	_card.custom_minimum_size = Vector2(w, 0)
	_card.size = Vector2(w, 0)
	# wrapped labels settle their height a frame later: re-shrink the card to its real minimum, then centre it
	for i in 2:
		await get_tree().process_frame
		if not is_instance_valid(_card):
			return
		_card.size = Vector2(w, _card.get_combined_minimum_size().y)
	_card.position = Vector2((vs.x - _card.size.x) / 2.0, maxf(40.0, (vs.y - _card.size.y) / 2.0))

func _show(i: int) -> void:
	_page = clampi(i, 0, _pages.size() - 1)
	var p: Dictionary = _pages[_page]
	_title.text = p.title
	_body.text = p.body
	for c in _extra.get_children():
		c.queue_free()
	_icon.visible = p.icon != ""
	if p.icon != "":
		_icon.texture = UIKit.icon(p.icon, "color")
		UIKit.punch(_icon, 0.2)
	if p.get("loop", false):
		_extra.add_child(_loop_diagram())
	for c in _dots.get_children():
		c.queue_free()
	for k in _pages.size():
		var d := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = UIKit.CORAL if k == _page else Color(UIKit.INK, 0.18)
		sb.set_corner_radius_all(9)
		d.add_theme_stylebox_override("panel", sb)
		d.custom_minimum_size = Vector2(36 if k == _page else 18, 18)
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dots.add_child(d)
	_back.visible = _page > 0
	_next.text = "Let's go!" if _page == _pages.size() - 1 else "Next"
	_layout()

## Jobs -> Coins -> Restore -> Level up -> (new places, vehicles & jobs) -> back to Jobs
func _loop_diagram() -> Control:
	var v := UIKit.vbox(6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var steps := [["location", "Do jobs"], ["coin", "Earn coins"], ["home", "Restore"], ["star", "Level up"]]
	var row := UIKit.hbox(4)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for k in steps.size():
		var cell := UIKit.vbox(4)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ic := UIKit.icon_rect(steps[k][0], 80, "color")
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cell.add_child(ic)
		var l := UIKit.label(steps[k][1], "Caption", HORIZONTAL_ALIGNMENT_CENTER)
		l.add_theme_font_size_override("font_size", 24)
		cell.add_child(l)
		row.add_child(cell)
		if k < steps.size() - 1:
			var ar := UIKit.label(">", "Heading", HORIZONTAL_ALIGNMENT_CENTER)
			ar.add_theme_color_override("font_color", UIKit.CORAL)
			row.add_child(ar)
	v.add_child(row)
	var back := UIKit.label("Each level opens new places, vehicles and jobs, and round it goes.", "Caption", HORIZONTAL_ALIGNMENT_CENTER, true)
	back.add_theme_color_override("font_color", UIKit.TEAL)
	back.add_theme_font_size_override("font_size", 26)
	v.add_child(back)
	return v

func _on_swipe(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			_swipe_from = ev.position
		else:
			var dx: float = ev.position.x - _swipe_from.x
			if absf(dx) > 90.0:
				_show(_page + (1 if dx < 0 else -1))

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and UIKit.is_top_overlay(self):
		close()

func close() -> void:
	if not is_instance_valid(_root) or _root.modulate.a < 1.0:
		return
	Game.seen_howto = true
	Game.mark_dirty()
	UIKit.play("close")
	var t := create_tween()
	t.tween_property(_root, "modulate:a", 0.0, 0.2)
	await t.finished
	get_tree().paused = _was_paused
	if not _was_paused:
		Events.request_pause.emit(false)
	closed.emit()
	queue_free()
