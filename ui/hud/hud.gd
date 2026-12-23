extends CanvasLayer
## Sunnyside HUD (Agent C). Instanced by B's Main.tscn. Everything is driven by Events; no direct refs needed.
## Listens: coins_changed, xp_changed, town_level_up, district_unlocked, restoration_completed, collectible_found,
##   viewpoint_found, vehicle_unlocked, job_started/completed/cancelled, objective_changed, nav_target_changed,
##   toast, big_moment, job_offer_nearby, poi_nearby, request_photo_mode, player_vehicle_spawned,
##   menu_visibility_changed, hud_hint, coin_burst, speed_changed, drive_distance.
## Emits: request_accept_job, request_cancel_job, request_open_menu, request_interact.
## Buttons press the input actions "horn" (tap) and "reverse" (hold). The "interact" action accepts the
## visible offer / presses the contextual button.
## Job dictionaries are read leniently: {id, type, title, description, district, coins, xp, icon} or
## reward in job.reward = {coins, xp}.

const BOTTOM_BTN := 124.0

var root: Control
var _ins := Vector4(20, 20, 20, 20)
var _top: MarginContainer
var _coin_label: Label
var _coin_pill: PanelContainer
var _coin_icon: TextureRect
var _level_badge: Control
var _level_label: Label
var _xp_bar: ProgressBar
var _level_pill: PanelContainer
var _minimap: HudMinimap
var _story_target: Variant = null    # where the story wants you (StoryManager)
var _tut_target: Variant = null      # first-session hint: the nearest job pin
var _obj_target: Variant = null      # where the current job / errand wants you
var _wp_check := 0.0
var _objective: PanelContainer
var _obj_icon: TextureRect
var _obj_label: Label
var _obj_cancel: Button
var _cancel_armed := false
var _nav: HudNavArrow
var _toasts: VBoxContainer
var _bottom: Control
var _menu_btn: Button
var _horn_btn: Button
var _rev_btn: Button
var _interact_btn: Button
var _interact_kind := ""
var _interact_id := ""
var _offer: PanelContainer
var _offer_job: Variant = null
var _hint: PanelContainer
var _hint_label: Label
var _hint_icon: TextureRect
var _hint_timer := 0.0
var _moment_layer: Control
var _moment_queue: Array = []
var _moment_busy := false
var _confetti: Confetti
var _fly_layer: Control
var _district_card: PanelContainer
var _shown_coins := 0
var _coin_tween: Tween
var _player: Node3D
var _job_active := false
var _district := ""
var _district_timer := 0.0
var _tut_dist := 0.0
var _hidden := false
var _last_burst_pos: Variant = null
var _night := false
var _badge: Control

func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.theme = UIKit.THEME
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_nav = HudNavArrow.new()
	root.add_child(_nav)
	_build_top()
	_build_objective()
	_build_bottom()
	_build_offer()
	_build_hint()
	_build_overlays()
	_connect()
	_shown_coins = Game.coins
	_coin_label.text = UIKit.fmt(Game.coins)
	_update_level(false)
	get_viewport().size_changed.connect(_layout)
	_layout.call_deferred()
	_start_music.call_deferred()
	_refresh_badge.call_deferred()
	if Game.first_run and StoryManager.enabled():
		Game.seen_howto = true          # the story teaches as it goes; the storybook stays in Settings
	if not Game.seen_howto:
		# first run (and once for existing players after this update): explain the loop before anything else
		get_tree().create_timer(0.7).timeout.connect(func() -> void:
			var h := HowToPlay.open(get_tree())
			h.closed.connect(func() -> void: _tutorial_show()))
	else:
		_tutorial_show.call_deferred()

# =============================================================== build
func _build_top() -> void:
	_top = MarginContainer.new()
	_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_top)
	var row := UIKit.hbox(12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.add_child(row)
	var left := UIKit.vbox(12)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(left)
	# coins
	_coin_pill = UIKit.panel("HudPill")
	_coin_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coin_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var ch := UIKit.hbox(10)
	_coin_icon = UIKit.icon_rect("coin", 56, "glyph")
	ch.add_child(_coin_icon)
	_coin_label = UIKit.label("0", "HudValue")
	_coin_label.custom_minimum_size.x = 120
	ch.add_child(_coin_label)
	_coin_pill.add_child(ch)
	left.add_child(_coin_pill)
	# level
	_level_pill = UIKit.panel("HudPill")
	_level_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var lh := UIKit.hbox(12)
	_level_badge = LevelBadge.new()
	_level_badge.custom_minimum_size = Vector2(64, 64)
	lh.add_child(_level_badge)
	var lv := UIKit.vbox(2)
	_level_label = UIKit.label("Town Lv 1", "HudSmall")
	lv.add_child(_level_label)
	_xp_bar = ProgressBar.new()
	_xp_bar.theme_type_variation = "GoldBar"
	_xp_bar.custom_minimum_size = Vector2(170, 16)
	_xp_bar.max_value = 1.0
	_xp_bar.step = 0.0
	_xp_bar.show_percentage = false
	var track := StyleBoxFlat.new()          # the theme track is dark ink: invisible on this dark pill
	track.bg_color = Color(1, 1, 1, 0.2)
	track.set_corner_radius_all(14)
	_xp_bar.add_theme_stylebox_override("background", track)
	lv.add_child(_xp_bar)
	lh.add_child(lv)
	_level_pill.add_child(lh)
	left.add_child(_level_pill)
	row.add_child(UIKit.spacer())
	_minimap = HudMinimap.new()
	_minimap.custom_minimum_size = Vector2(216, 216)
	row.add_child(_minimap)
	# tap the top-left pills to open the town menu
	for p in [_coin_pill, _level_pill]:
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		p.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				UIKit.play("tap")
				Events.request_open_menu.emit("town"))

func _build_objective() -> void:
	_objective = UIKit.panel("HudCard")
	_objective.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UIKit.sb("HudCard")
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	sb.content_margin_left = 16
	sb.content_margin_right = 12
	_objective.add_theme_stylebox_override("panel", sb)
	var h := UIKit.hbox(12)
	_obj_icon = UIKit.icon_rect("package", 60, "color")
	h.add_child(_obj_icon)
	_obj_label = UIKit.label("", "Subheading", HORIZONTAL_ALIGNMENT_LEFT, true)
	_obj_label.add_theme_font_size_override("font_size", 30)
	_obj_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_obj_label.custom_minimum_size.x = 300
	h.add_child(_obj_label)
	_obj_cancel = UIKit.button("", "SoftButton", "", 76)
	_obj_cancel.icon = UIKit.icon("close", "solid")
	_obj_cancel.add_theme_color_override("icon_normal_color", UIKit.INK)
	_obj_cancel.add_theme_color_override("icon_pressed_color", UIKit.INK)
	_obj_cancel.add_theme_color_override("icon_hover_color", UIKit.INK)
	_obj_cancel.add_theme_constant_override("icon_max_width", 30)
	_obj_cancel.custom_minimum_size = Vector2(76, 76)
	_obj_cancel.click_sound = "tap"
	_obj_cancel.pressed.connect(_on_cancel_pressed)
	h.add_child(_obj_cancel)
	_objective.add_child(h)
	_objective.visible = false
	root.add_child(_objective)
	_build_story_card()
	_toasts = UIKit.vbox(10)
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_toasts)

## Story mode's "what next", in the objective's place whenever no job or errand is using it.
var _story_card: Button
var _story_label: Label
var _story_icon: TextureRect
var _story_action := ""
func _build_story_card() -> void:
	_story_card = UIKit.button("", "HudButton", "", 92)
	_story_card.click_sound = "tap"
	_story_card.squash = 0.96
	var sb := UIKit.sb("HudCard")
	sb.border_color = UIKit.CORAL
	sb.border_width_left = 10
	for st in ["normal", "hover", "pressed"]:
		_story_card.add_theme_stylebox_override(st, sb)
	var m := MarginContainer.new()
	m.name = "Pad"
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, {"left": 26, "right": 18, "top": 10, "bottom": 12}[side])
	var h := UIKit.hbox(14)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_story_icon = UIKit.icon_rect("quest-scroll", 64, "color")
	h.add_child(_story_icon)
	_story_label = UIKit.label("", "Subheading", HORIZONTAL_ALIGNMENT_LEFT, true)
	_story_label.add_theme_font_size_override("font_size", 30)
	_story_label.add_theme_constant_override("line_spacing", -4)
	_story_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_story_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(_story_label)
	m.add_child(h)
	_story_card.add_child(m)
	_story_card.visible = false
	_story_card.pressed.connect(func() -> void:
		if _story_action.begins_with("switch:"):
			if GP.on_foot:
				toast("Get back in your car first", "car")
			else:
				Events.request_switch_vehicle.emit(_story_action.substr(7))
		else:
			Events.request_open_menu.emit(_story_action if _story_action != "" else "story"))
	root.add_child(_story_card)

var _story_t := 0.0
var _hint_held := false
func _tick_story(delta: float) -> void:
	_story_t -= delta
	if _story_t > 0.0:
		return
	_story_t = 0.2
	var m := _main()
	var st: StoryManager = m.story if m and "story" in m else null
	var c: Array = st.card() if st else []
	var show: bool = not c.is_empty() and not (_objective.visible and _objective.modulate.a > 0.05) and not _moment_busy
	if show:
		if _story_label.text != c[0]:
			_story_label.text = c[0]
			_story_icon.texture = UIKit.icon(c[1], "color")
		_story_action = c[2]
		var w := root.get_viewport_rect().size.x - 80.0
		_story_label.custom_minimum_size.x = w - 140.0
		var hh := maxf(92.0, _story_label.get_combined_minimum_size().y + 26.0)
		_story_card.position = _objective.position
		_story_card.size = Vector2(w, hh)
	if show != _story_card.visible:
		_story_card.visible = show
		if show:
			UIKit.pop_in(_story_card, 0.0, 0.92)
	_story_target = st.target if st else null
	_apply_nav()

func _build_bottom() -> void:
	_bottom = Control.new()
	_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_bottom)
	_menu_btn = _round_button("grid-menu", UIKit.CORAL, "Town")
	_menu_btn.pressed.connect(func() -> void: Events.request_open_menu.emit("town"))
	_bottom.add_child(_menu_btn)
	_badge = Badge.new()
	_badge.position = Vector2(BOTTOM_BTN - 34, -4)
	_badge.visible = false
	_menu_btn.add_child(_badge)
	_horn_btn = _round_button("megaphone", UIKit.TEAL, "Honk")
	_horn_btn.click_sound = ""
	_horn_btn.button_down.connect(func() -> void: Input.action_press("horn"))
	_horn_btn.button_up.connect(func() -> void: Input.action_release("horn"))
	_bottom.add_child(_horn_btn)
	_rev_btn = _round_button("rewind", UIKit.INK.lerp(UIKit.CREAM, 0.2), "Back")
	_rev_btn.click_sound = "tap"
	_rev_btn.button_down.connect(func() -> void: Input.action_press("reverse"))
	_rev_btn.button_up.connect(func() -> void: Input.action_release("reverse"))
	_bottom.add_child(_rev_btn)
	_foot_btn = _round_button("user", UIKit.PEACH.darkened(0.12), "Get out")
	_foot_btn.click_sound = "tap"
	_foot_btn.pressed.connect(_on_foot_btn)
	_foot_btn.visible = false
	_bottom.add_child(_foot_btn)
	_stick = StickRing.new()
	_stick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stick.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_stick)
	_build_dialog()
	_interact_btn = UIKit.button("Open Garage", "GoldButton", "", 110)
	_interact_btn.add_theme_font_size_override("font_size", 34)
	_interact_btn.click_sound = "confirm"
	_interact_btn.pressed.connect(_on_interact)
	_interact_btn.visible = false
	_bottom.add_child(_interact_btn)

func _round_button(icon_name: String, col: Color, caption: String) -> JuicyButton:
	var b := JuicyButton.new()
	b.custom_minimum_size = Vector2(BOTTOM_BTN, BOTTOM_BTN)
	b.size = b.custom_minimum_size
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(BOTTOM_BTN / 2))
	sb.border_color = col.darkened(0.25)
	sb.border_width_bottom = 8
	sb.shadow_color = Color(UIKit.INK, 0.25)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 5)
	sb.anti_aliasing = true
	var sbp := sb.duplicate()
	sbp.border_width_bottom = 3
	sbp.bg_color = col.darkened(0.06)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sbp)
	b.add_theme_stylebox_override("hover_pressed", sbp)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var ic := UIKit.icon_rect(icon_name, 56, "solid")
	ic.position = Vector2(BOTTOM_BTN / 2 - 28, BOTTOM_BTN / 2 - 40)
	ic.size = Vector2(56, 56)
	b.add_child(ic)
	var cap := UIKit.label(caption, "HudSmall", HORIZONTAL_ALIGNMENT_CENTER)
	cap.add_theme_font_size_override("font_size", 22)
	cap.add_theme_constant_override("outline_size", 0)
	cap.position = Vector2(0, BOTTOM_BTN - 46)
	cap.size = Vector2(BOTTOM_BTN, 26)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(cap)
	return b

func _build_offer() -> void:
	_offer = UIKit.panel("HudCard")
	_offer.visible = false
	var v := UIKit.vbox(14)
	var h := UIKit.hbox(18)
	var icon := UIKit.icon_rect("package", 104, "color")
	icon.name = "Icon"
	h.add_child(icon)
	var tv := UIKit.vbox(4)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var kicker := UIKit.label("NEW JOB", "Caption")
	kicker.name = "Kicker"
	kicker.add_theme_color_override("font_color", UIKit.CORAL)
	tv.add_child(kicker)
	var title := UIKit.label("Parcel Delivery", "Heading", HORIZONTAL_ALIGNMENT_LEFT, true)
	title.name = "Title"
	title.add_theme_font_size_override("font_size", 40)
	tv.add_child(title)
	var desc := UIKit.label("", "Small", HORIZONTAL_ALIGNMENT_LEFT, true)
	desc.name = "Desc"
	tv.add_child(desc)
	h.add_child(tv)
	v.add_child(h)
	var rh := UIKit.hbox(12)
	rh.name = "Rewards"
	v.add_child(rh)
	var accept := UIKit.button("Let's go!", "PrimaryButton", "", 108)
	accept.name = "Accept"
	accept.click_sound = "confirm"
	accept.pressed.connect(_on_accept)
	v.add_child(accept)
	_offer.add_child(v)
	root.add_child(_offer)

func _build_hint() -> void:
	_hint = UIKit.panel("HudPill")
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UIKit.sb("HudPill")
	sb.content_margin_left = 22
	sb.content_margin_right = 28
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	_hint.add_theme_stylebox_override("panel", sb)
	var h := UIKit.hbox(14)
	_hint_icon = UIKit.icon_rect("touch-hold", 60, "solid")
	h.add_child(_hint_icon)
	_hint_label = UIKit.label("", "Light", HORIZONTAL_ALIGNMENT_LEFT, true)
	_hint_label.custom_minimum_size.x = 380
	_hint_label.add_theme_font_size_override("font_size", 32)
	h.add_child(_hint_label)
	_hint.add_child(h)
	_hint.visible = false
	root.add_child(_hint)

func _build_overlays() -> void:
	_district_card = UIKit.panel("Banner")
	_district_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_district_card.visible = false
	var dv := UIKit.vbox(0)
	var k := UIKit.label("WELCOME TO", "Caption", HORIZONTAL_ALIGNMENT_CENTER)
	k.add_theme_color_override("font_color", UIKit.CORAL)
	dv.add_child(k)
	var dn := UIKit.label("", "Heading", HORIZONTAL_ALIGNMENT_CENTER)
	dn.name = "Name"
	dv.add_child(dn)
	_district_card.add_child(dv)
	root.add_child(_district_card)
	_fly_layer = Control.new()
	_fly_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fly_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_fly_layer)
	_moment_layer = Control.new()
	_moment_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_moment_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_moment_layer)
	_confetti = Confetti.new()
	root.add_child(_confetti)

# =============================================================== layout
func _layout() -> void:
	var vs := root.get_viewport_rect().size
	_ins = UIKit.safe_insets(get_viewport(), 22.0)
	_top.add_theme_constant_override("margin_left", int(_ins.x))
	_top.add_theme_constant_override("margin_right", int(_ins.z))
	_top.add_theme_constant_override("margin_top", int(_ins.y))
	_top.size = Vector2(vs.x, 0)
	var top_h := _ins.y + 228.0
	_objective.custom_minimum_size.x = vs.x - 80
	_objective.size = Vector2(vs.x - 80, 0)
	_objective.position = Vector2(40, top_h + 8)
	_toasts_y = top_h + 120
	_toasts.position = Vector2(60, _toasts_y)
	_toasts.size = Vector2(vs.x - 120, 0)
	var by := vs.y - _ins.w - BOTTOM_BTN
	_menu_btn.position = Vector2(_ins.x + 8, by)
	_horn_btn.position = Vector2(vs.x - _ins.z - 8 - BOTTOM_BTN, by)
	_rev_btn.position = Vector2(vs.x - _ins.z - 8 - BOTTOM_BTN * 2 - 20, by)
	_layout_foot()
	if _dialog:
		# a wrapping label needs its width before the card can know its height
		var w := minf(vs.x - 48, 900)
		var sb := _dialog.get_theme_stylebox("panel")
		var pad := sb.get_content_margin(SIDE_LEFT) + sb.get_content_margin(SIDE_RIGHT) if sb else 64.0
		_dlg_text.custom_minimum_size = Vector2(w - pad, 0)
		_dlg_text.size = Vector2(w - pad, 0)
		_dialog.custom_minimum_size = Vector2(w, 0)
		_dialog.size = Vector2(w, 0)
		_dialog.size = Vector2(w, _dialog.get_combined_minimum_size().y)
		_dialog.position = Vector2((vs.x - w) / 2, by - 40 - _dialog.size.y)
		_dialog.pivot_offset = _dialog.size / 2.0
	_interact_btn.size = Vector2(0, 0)
	_interact_btn.custom_minimum_size = Vector2(minf(520, vs.x - 120), 110)
	_interact_btn.position = Vector2((vs.x - _interact_btn.custom_minimum_size.x) / 2, by - 140)
	_offer.custom_minimum_size = Vector2(vs.x - 48, 0)
	_offer.size = Vector2(vs.x - 48, 0)
	_offer_base_y = by - 24
	_place_offer(false)
	_hint.position = Vector2((vs.x - _hint.size.x) / 2, vs.y - _ins.w - BOTTOM_BTN - 300)
	_district_card.position = Vector2((vs.x - _district_card.size.x) / 2, vs.y * 0.3)
	_nav.insets = Vector4(_ins.x, top_h + 120, _ins.z, _ins.w + BOTTOM_BTN + 40)

var _offer_base_y := 1200.0
var _toasts_y := 300.0

## Toasts sit under the objective card when one is showing (they used to draw on top of it).
func _place_toasts(delta: float) -> void:
	var want := _toasts_y
	if _story_card.visible:
		want = maxf(want, _story_card.position.y + _story_card.size.y + 14.0)
	if _objective.visible and _objective.modulate.a > 0.05:
		want = maxf(want, _objective.position.y + _objective.size.y * _objective.scale.y + 14.0)
	_toasts.position.y = GP.damp(_toasts.position.y, want, 14.0, delta)
func _place_offer(animated: bool) -> void:
	_offer.size = Vector2(_offer.custom_minimum_size.x, 0)
	if animated:
		_offer.position.y = root.get_viewport_rect().size.y + 20
	await get_tree().process_frame
	_offer.size = Vector2(_offer.custom_minimum_size.x, 0)
	var vs := root.get_viewport_rect().size
	var target := Vector2(24, _offer_base_y - _offer.size.y)
	if animated:
		_offer.position = Vector2(24, vs.y + 20)
		var t := create_tween()
		t.tween_property(_offer, "position", target, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		_offer.position = target

# =============================================================== events
func _connect() -> void:
	Events.coins_changed.connect(_on_coins)
	Events.xp_changed.connect(func(_x: int, _l: int, _p: float) -> void: _update_level(true))
	Events.town_level_up.connect(_on_level_up)
	Events.district_unlocked.connect(_on_district_unlocked)
	Events.restoration_completed.connect(_on_restored)
	Events.collectible_found.connect(_on_sticker)
	Events.viewpoint_found.connect(_on_viewpoint)
	Events.vehicle_unlocked.connect(_on_vehicle_unlocked)
	Events.job_started.connect(_on_job_started)
	Events.job_completed.connect(_on_job_completed)
	Events.job_cancelled.connect(func(_j: Dictionary) -> void:
		_job_active = false
		_refresh_cancel()
		if Game.tutorial_step == T_FINISH:
			_tutorial_go(T_FIND)
		toast("Job cancelled. No worries!", "retry"))
	Events.camera_showcase.connect(func(_t: Variant, secs: float, _d: float, _p: float) -> void: _cine_hide(secs))
	Events.objective_changed.connect(_on_objective)
	Events.objective_tick.connect(func(text: String) -> void:
		if _objective.visible and text != "":
			_obj_label.text = text)
	Events.nav_target_changed.connect(func(t: Variant) -> void:
		_obj_target = t
		_apply_nav())
	Events.waypoint_changed.connect(func(_t: Variant) -> void: _apply_nav())
	Events.toast.connect(toast)
	Events.big_moment.connect(big_moment)
	Events.job_offer_nearby.connect(_on_offer)
	Events.poi_nearby.connect(_on_poi)
	Events.on_foot_changed.connect(_on_foot_changed)
	Events.walker_interact_changed.connect(_on_walker_interact)
	Events.dialog.connect(_on_dialog)
	Events.request_photo_mode.connect(func(on: bool) -> void: set_hud_hidden(on))
	Events.player_vehicle_spawned.connect(_on_vehicle_spawned)
	Events.menu_visibility_changed.connect(func(open: bool) -> void:
		root.visible = not open and not _hidden
		_let_go()
		_refresh_badge()
		if open and Game.tutorial_step == T_TOWN:
			_tutorial_go(T_RESTORE))
	Events.hud_hint.connect(show_hint)
	Events.wish_completed.connect(_on_wish)
	Events.coin_burst.connect(func(p: Vector2, _a: int) -> void: _last_burst_pos = p)
	Events.speed_changed.connect(_on_speed)
	Events.drive_distance.connect(_on_distance)

## Cinematics (restores, the mansion): fade the buttons and panels away so the moment is all
## you see; celebration banners and confetti stay.
func _cine_hide(secs: float) -> void:
	for c in root.get_children():
		if c == _moment_layer or c == _confetti or not (c is CanvasItem):
			continue
		var ci := c as CanvasItem
		var t := ci.create_tween()
		t.tween_property(ci, "modulate:a", 0.0, 0.3)
		t.tween_interval(maxf(secs - 0.9, 0.5))
		t.tween_property(ci, "modulate:a", 1.0, 0.4)

func set_hud_hidden(h: bool) -> void:
	_hidden = h
	var t := create_tween()
	t.tween_property(root, "modulate:a", 0.0 if h else 1.0, 0.3)

func _on_vehicle_spawned(v: Node3D) -> void:
	_player = v
	_minimap.player = v
	_nav.player = v
	_minimap.refresh_map()

# ---------------------------------------------------------------- coins / xp
## Red "!" on the Town button whenever there's a project or a bit of Nan's house you can pay for.
func _refresh_badge() -> void:
	var show := false
	for r in Game.table("restorations"):
		if not Game.is_restored(r.id) and Game.is_district_unlocked(r.get("district", "")) and Game.can_afford(int(r.get("cost", 0))):
			show = true
			break
	var house := Game.mansion_next()
	if not show and not house.is_empty() and Game.level >= int(house.get("level", 1)) and Game.can_afford(int(house.get("cost", 0))):
		show = true
	if Game.tutorial_step < T_TOWN:
		show = false                 # one thing at a time in the first minutes
	if show and not _badge.visible:
		_badge.visible = true
		UIKit.pop_in(_badge, 0.0, 0.3)
	elif not show:
		_badge.visible = false

func _on_coins(total: int, delta: int) -> void:
	_refresh_badge.call_deferred()
	if delta > 0:
		var from: Vector2 = _last_burst_pos if _last_burst_pos is Vector2 else root.get_viewport_rect().size * Vector2(0.5, 0.55)
		_last_burst_pos = null
		_fly_coins(from, clampi(3 + delta / 15, 3, 14))
		_count_to(total, 0.55)
	else:
		_count_to(total, 0.0)
		var t := create_tween()
		_coin_label.modulate = Color(1, 0.75, 0.7)
		t.tween_property(_coin_label, "modulate", Color.WHITE, 0.6)

func _count_to(total: int, delay: float) -> void:
	if _coin_tween:
		_coin_tween.kill()
	_coin_tween = create_tween()
	var start := _shown_coins
	_coin_tween.tween_interval(delay)
	_coin_tween.tween_method(func(v: float) -> void:
		var iv := int(round(v))
		if iv != _shown_coins and absi(iv - start) % 7 == 0:
			UIKit.play("coin_tick")
		_shown_coins = iv
		_coin_label.text = UIKit.fmt(iv), float(start), float(total), 0.7 if total > start else 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_coin_tween.tween_callback(func() -> void: UIKit.punch(_coin_pill, 0.1))

func _fly_coins(from: Vector2, n: int) -> void:
	var to := _coin_icon.get_global_rect().get_center()
	UIKit.play("coin")
	for i in n:
		var c := UIKit.icon_rect("coin", 52, "glyph")
		c.position = from - Vector2(26, 26)
		c.pivot_offset = Vector2(26, 26)
		_fly_layer.add_child(c)
		var spread := Vector2(randf_range(-130, 130), randf_range(-150, 40))
		var mid := from + spread
		var t := create_tween()
		c.scale = Vector2.ZERO
		t.tween_property(c, "scale", Vector2.ONE * 1.1, 0.18).set_delay(i * 0.035).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(c, "position", mid - Vector2(26, 26), 0.25).set_delay(i * 0.035).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(c, "position", to - Vector2(26, 26), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(c, "scale", Vector2.ONE * 0.6, 0.45)
		t.tween_callback(func() -> void:
			UIKit.punch(_coin_icon, 0.25)
			c.queue_free())

func _update_level(animated: bool) -> void:
	_level_label.text = "Town Lv %d" % Game.level
	_level_badge.set("level", Game.level)
	var p := Game.level_progress()
	if animated:
		var t := create_tween()
		if p < _xp_bar.value:
			t.tween_property(_xp_bar, "value", 1.0, 0.3)
			t.tween_property(_xp_bar, "value", 0.0, 0.0)
		t.tween_property(_xp_bar, "value", p, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_level_badge.set("progress", p)
	else:
		_xp_bar.value = p
		_level_badge.set("progress", p)
	_level_badge.queue_redraw()

func _on_level_up(lv: int) -> void:
	UIKit.punch(_level_pill, 0.2)
	var unlocks := Game.level_unlocks(lv)
	if Game.quiet_levels or unlocks.districts.size() > 0:
		return                       # the story is topping you up, or the new district's own banner says it
	var sub := "The town feels a little brighter."
	if unlocks.vehicles.size() > 0:
		sub = "%d new vehicle%s in the Garage!" % [unlocks.vehicles.size(), "s" if unlocks.vehicles.size() > 1 else ""]
	var house := Game.mansion_next()
	if not house.is_empty() and int(house.get("level", 1)) == lv:
		sub = "Builders are ready for Nan's %s." % str(house.get("name", "house")).to_lower()
	big_moment("Town Level %d!" % lv, sub, "level-up")

func _on_district_unlocked(id: String) -> void:
	var d := Game.find_row("districts", id)
	var title := "%s is open!" % d.get("name", id.capitalize())
	big_moment(title if Game.quiet_levels else "Town Level %d: %s" % [Game.level, title], d.get("description", "New roads to explore."), d.get("icon", "map"))
	_minimap.refresh_map()

func _on_restored(id: String) -> void:
	var r := Game.find_row("restorations", id)
	if Game.tutorial_step == T_RESTORE or Game.tutorial_step == T_TOWN:
		if StoryManager.enabled():
			_tutorial_done()         # the story takes it from here
		else:
			_tutorial_go(T_WRAP, 4.5)
	await get_tree().create_timer(4.4).timeout     # once the smoke has cleared (Town._restore_animation)
	big_moment("%s restored!" % r.get("name", "Project"), "The town is coming back to life.", r.get("icon", "sparkle"), "restore")

func _on_sticker(id: String) -> void:
	var row := Game.find_row("collectibles", id)
	var c := Game.set_count(row.get("set", ""))
	if c.y <= 0:
		toast("Stamp found: %s" % row.get("name", "Stamp"), "", row.get("image", ""))
		return
	CollectReveal.stamp(id, self)          # the Stamp Book pops open and the stamp thumps in

func _on_viewpoint(id: String) -> void:
	var row := Game.find_row("viewpoints", id)
	var photo := ""
	for p in Game.photos:
		if str(p).get_file().get_basename() == id:
			photo = p
	if row.is_empty():
		toast("New postcard!", "photo-frame")
		return
	CollectReveal.postcard(id, photo, self)   # snapshot shrinks into a photo and slides into the book

func _on_wish(id: String) -> void:
	var w: Dictionary = Game.wishes_mgr.find(id) if Game.wishes_mgr else {}
	UIKit.play("wish")
	toast("Wish granted! %s  +%s" % [w.get("text", ""), UIKit.fmt(int(w.get("reward", 0)))], "lucky-clover", "", true)

func _on_vehicle_unlocked(id: String) -> void:
	var row := Game.vehicle_row(id)
	toast("%s added to your garage!" % row.get("name", "Vehicle"), "car")

# ---------------------------------------------------------------- jobs
func _job_coins(job: Dictionary) -> int:
	if job.has("coins"):
		return int(job.coins)
	var r = job.get("reward", {})
	return int(r.get("coins", 0)) if r is Dictionary else 0

func _job_xp(job: Dictionary) -> int:
	if job.has("xp"):
		return int(job.xp)
	var r = job.get("reward", {})
	return int(r.get("xp", 0)) if r is Dictionary else 0

func _job_icon(job: Dictionary) -> String:
	if job.get("icon", "") != "":
		return job.icon
	var jt := _job_type(job.get("type", ""))
	return jt.get("icon", "quest-scroll")

func _job_type(t: String) -> Dictionary:
	for r in Game.table("job_types"):
		if r.get("type", "") == t:
			return r
	return {}

func _on_offer(job: Variant) -> void:
	if job is Dictionary and not job.is_empty():
		var first := not _offer.visible
		_offer_job = job
		var jt := _job_type(job.get("type", ""))
		(_offer.find_child("Icon", true, false) as TextureRect).texture = UIKit.icon(_job_icon(job), "color")
		(_offer.find_child("Title", true, false) as Label).text = job.get("title", jt.get("name", "Odd job"))
		(_offer.find_child("Desc", true, false) as Label).text = job.get("description", "")
		(_offer.find_child("Kicker", true, false) as Label).text = (Game.find_row("districts", job.get("district", "")).get("name", "") + "  -  NEW JOB").strip_edges(true, false).trim_prefix("-  ").to_upper()
		var rh := _offer.find_child("Rewards", true, false)
		for c in rh.get_children():
			c.queue_free()
		rh.add_child(UIKit.chip("coin", UIKit.fmt(_job_coins(job))))
		if _job_xp(job) > 0:
			rh.add_child(UIKit.chip("star", "%d XP" % _job_xp(job), "Chip"))
		if str(job.get("gold_hint", "")) != "":
			var gh := UIKit.label(str(job.gold_hint), "Caption", HORIZONTAL_ALIGNMENT_LEFT, true)
			gh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rh.add_child(gh)
		_offer.visible = true
		UIKit.make_shrinkable(_offer)
		_interact_btn.visible = false
		if Game.tutorial_step == T_FIND:
			_tutorial_go(T_ACCEPT, 0.0)
		if first:
			UIKit.play("open")
			_place_offer(true)
		else:
			_place_offer(false)
	else:
		_offer_job = null
		if Game.tutorial_step == T_ACCEPT and not _job_active:
			_tutorial_go(T_FIND, 0.0)
		if _offer.visible:
			var t := create_tween()
			t.tween_property(_offer, "position:y", root.get_viewport_rect().size.y + 20, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			t.tween_callback(func() -> void:
				if _offer_job == null:
					_offer.visible = false
					_interact_btn.visible = _interact_kind != "")

func _on_accept() -> void:
	if _offer_job is Dictionary:
		Events.request_accept_job.emit(str(_offer_job.get("id", "")))
		Game.vibrate(30)

func _on_job_started(job: Dictionary) -> void:
	_job_active = true
	_on_offer(null)
	_refresh_cancel()
	if Game.tutorial_step == T_FIND or Game.tutorial_step == T_ACCEPT:
		_tutorial_go(T_FINISH)
	if _objective.visible == false and job.get("title", "") != "":
		_on_objective(job.title, _job_icon(job))

func _on_job_completed(job: Dictionary, reward: Dictionary) -> void:
	_job_active = false
	_refresh_cancel()
	var stars := int(reward.get("stars", 0))
	_show_job_done(int(reward.get("coins", _job_coins(job))), int(reward.get("xp", _job_xp(job))), stars, str(reward.get("medal", "")), int(reward.get("bonus_coins", 0)), bool(reward.get("timed", false)), int(reward.get("missed", 0)), int(job.get("bumps", 0)))
	if Game.tutorial_step >= T_FIND and Game.tutorial_step <= T_FINISH:
		# afford a project yet? then go spend it; otherwise one more job
		if _cheapest_project_cost() <= Game.coins:
			_tutorial_go(T_TOWN, 2.6)
		else:
			_tutorial_go(T_FIND, 2.6)

func _show_job_done(coins: int, xp: int, stars: int, medal := "", bonus := 0, timed := false, missed := 0, bumps := 0) -> void:
	UIKit.play("confirm")
	_job_card_up = true
	var card := UIKit.panel("Banner")
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := UIKit.vbox(10)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var title_text := "Job done!"
	if medal != "":
		title_text = "%s medal!" % medal.capitalize()
	elif stars > 0:
		title_text = "Gold star job!"
	if stars > 0 or medal != "":
		var ic := UIKit.icon_rect("medal" if medal != "" else "star", 96, "glyph")
		if medal == "silver":
			ic.modulate = Color(0.85, 0.9, 1.0)
		elif medal == "bronze":
			ic.modulate = Color(1.0, 0.75, 0.55)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(ic)
	var title := UIKit.label(title_text, "Heading", HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(title)
	var rh := UIKit.hbox(12)
	rh.alignment = BoxContainer.ALIGNMENT_CENTER
	rh.add_child(UIKit.chip("coin", "+" + UIKit.fmt(coins)))
	if xp > 0:
		rh.add_child(UIKit.chip("star", "+%d XP" % xp, "Chip"))
	v.add_child(rh)
	if bonus > 0:
		var b := UIKit.label("includes +%s %s bonus" % [UIKit.fmt(bonus), "speedy" if timed else "smooth-driving"], "Caption", HORIZONTAL_ALIGNMENT_CENTER)
		v.add_child(b)
	elif missed > 0:
		v.add_child(UIKit.label("%d bumps. A smooth ride earns +%s" % [bumps, UIKit.fmt(missed)], "Caption", HORIZONTAL_ALIGNMENT_CENTER))
	card.add_child(v)
	_moment_layer.add_child(card)
	await get_tree().process_frame
	var vs := root.get_viewport_rect().size
	card.position = Vector2((vs.x - card.size.x) / 2, vs.y * 0.6)      # below the car, so you see what you did
	UIKit.pop_in(card)
	if stars > 0:
		_confetti.burst(card.get_global_rect().get_center(), 40, 800)
	_last_burst_pos = card.get_global_rect().get_center()
	await get_tree().create_timer(2.3).timeout
	_job_card_up = false
	if is_instance_valid(card):
		UIKit.fade_out_free(card)

var _job_card_up := false
func _on_objective(text: String, icon: String) -> void:
	if text == "":
		if _objective.visible:
			var t := create_tween()
			t.tween_property(_objective, "modulate:a", 0.0, 0.25)
			t.tween_callback(func() -> void: _objective.visible = false)
		return
	var was := _objective.visible
	_objective.visible = true
	_obj_label.text = text
	_obj_icon.texture = UIKit.icon(icon if icon != "" else "flag", "color")
	_refresh_cancel()
	_objective.modulate.a = 1.0
	if not was:
		UIKit.pop_in(_objective, 0.0, 0.85)
	else:
		UIKit.punch(_obj_icon, 0.2)
	UIKit.play("toast")

func _refresh_cancel() -> void:
	_obj_cancel.visible = _job_active or _errand_on()
	_cancel_armed = false
	_obj_cancel.text = ""
	_obj_cancel.theme_type_variation = "SoftButton"

func _errand_on() -> bool:
	var m := _main()
	return m != null and m.get("errands") != null and not m.errands.active.is_empty() and not m.errands.active.done

func _on_cancel_pressed() -> void:
	if not _cancel_armed:
		_cancel_armed = true
		_obj_cancel.text = "Cancel?"
		_obj_cancel.theme_type_variation = "PrimaryButton"
		_obj_cancel.add_theme_font_size_override("font_size", 26)
		get_tree().create_timer(2.5).timeout.connect(func() -> void:
			if _cancel_armed:
				_refresh_cancel())
	else:
		_refresh_cancel()
		if _job_active:
			Events.request_cancel_job.emit()
		elif _errand_on():
			_main().errands.give_up()

# ---------------------------------------------------------------- interact
func _on_poi(kind: String, id: String) -> void:
	if kind == "garage" and Game.tutorial_step < T_TOWN:
		kind = ""                    # nothing to do in there yet, and it shouted over "hold to drive"
	_interact_kind = kind
	_interact_id = id
	if _on_foot and _walk_kind != "":
		return                       # someone to talk to: the button is theirs until you step away
	_interact_btn.theme_type_variation = "GoldButton"
	if kind == "":
		if _interact_btn.visible:
			_hide_interact()
		return
	match kind:
		"garage":
			_interact_btn.text = "Open Garage"
			_interact_btn.icon = UIKit.icon("car", "glyph")
		"mansion":
			var n := Game.mansion_next()
			if n.is_empty():
				_interact_btn.text = "Your mansion"
			else:
				_interact_btn.text = _price_text(int(n.get("cost", 0)), "Build", str(n.get("name", "")))
			_interact_btn.icon = UIKit.icon("home", "glyph")
		"restoration":
			var r := Game.find_row("restorations", id)
			if Game.is_restored(id):
				_interact_kind = ""
				return
			_interact_btn.text = _price_text(int(r.get("cost", 0)), "Restore", str(r.get("name", "project")))
			_interact_btn.icon = UIKit.icon("coin", "glyph")
		_:
			_interact_btn.text = id.capitalize() if id != "" else kind.capitalize()
			_interact_btn.icon = UIKit.icon("interact-hand", "glyph")
	_interact_btn.add_theme_constant_override("icon_max_width", 52)
	if _offer.visible:
		return
	_interact_btn.custom_minimum_size.x = minf(root.get_viewport_rect().size.x - 60, 640)
	_interact_btn.clip_text = true
	_interact_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_interact_btn.size.x = 0
	_interact_btn.visible = true
	_interact_btn.modulate.a = 1.0
	await get_tree().process_frame
	_interact_btn.position.x = (root.get_viewport_rect().size.x - _interact_btn.size.x) / 2
	UIKit.pop_in(_interact_btn, 0.0, 0.7)

## The price comes first: a long name can lose its end, the price can't.
func _price_text(cost: int, verb: String, what: String) -> String:
	if Game.can_afford(cost):
		return "%s  ·  %s %s" % [UIKit.fmt(cost), verb, what]
	_interact_btn.theme_type_variation = "SoftButton"
	return "%s more coins for %s" % [UIKit.fmt(cost - Game.coins), what]

func _hide_interact() -> void:
	var t := create_tween()
	t.tween_property(_interact_btn, "modulate:a", 0.0, 0.2)
	t.tween_callback(func() -> void:
		if _interact_kind == "" and not (_on_foot and _walk_kind != ""):
			_interact_btn.visible = false)

func _on_interact() -> void:
	if _on_foot and _walk_kind != "":
		Events.request_walker_interact.emit()
		return
	Events.request_interact.emit(_interact_kind, _interact_id)
	match _interact_kind:
		"garage":
			Events.request_open_menu.emit("garage")
		"mansion":
			Events.request_open_menu.emit("town")
		"restoration":
			UIKit.restore_project(_interact_id, self)

## Godot turns only the first finger into a mouse click, and buttons only listen to the mouse: with a thumb
## driving, every other finger tapped a dead screen. So the HUD presses its buttons for the other fingers.
var _mouse_finger := -1
var _held_btns := {}                 # finger -> Button
var _back_finger := -1
var _back_x := 0.0

func _touch_buttons() -> Array:
	var out: Array = _dlg_choices.get_children() if _dialog.visible else []
	out.append_array([_offer.find_child("Accept", true, false), _interact_btn, _obj_cancel, _horn_btn, _rev_btn, _foot_btn, _menu_btn])
	return out

func _input(event: InputEvent) -> void:
	if event is InputEventScreenDrag:
		if event.index == _back_finger and _player:          # slide on Back to steer while you reverse
			_player.set("back_steer", clampf((event.position.x - _back_x) / 110.0, -1.0, 1.0))
		if _held_btns.has(event.index):
			get_viewport().set_input_as_handled()
		return
	if not event is InputEventScreenTouch:
		return
	if not event.pressed:
		if event.index == _back_finger:
			_back_finger = -1
			if _player:
				_player.set("back_steer", 0.0)
		if event.index == _mouse_finger:
			_mouse_finger = -1
		if _held_btns.has(event.index):
			var b: Button = _held_btns[event.index]
			_held_btns.erase(event.index)
			if is_instance_valid(b):
				b.button_up.emit()
				if b.is_visible_in_tree() and b.get_global_rect().grow(12.0).has_point(event.position):
					b.pressed.emit()
			get_viewport().set_input_as_handled()
		return
	var first := _mouse_finger == -1
	if first:
		_mouse_finger = event.index
	if not root.visible or root.modulate.a < 0.5 or get_tree().paused or StoryScene.is_open() or CollectReveal.is_busy():
		return
	if _rev_btn.is_visible_in_tree() and _rev_btn.get_global_rect().has_point(event.position):
		_back_finger = event.index
		_back_x = event.position.x
	if first:
		return                       # the mouse has this one
	for b in _touch_buttons():
		if b is Button and b.is_visible_in_tree() and not b.disabled and b.get_global_rect().has_point(event.position):
			_held_btns[event.index] = b
			b.button_down.emit()
			get_viewport().set_input_as_handled()
			return

## Nothing may stay pressed behind a menu, a scene or another app.
func _let_go() -> void:
	for a in ["reverse", "horn"]:
		Input.action_release(a)
	_held_btns.clear()
	_mouse_finger = -1
	_back_finger = -1
	if _player and is_instance_valid(_player):
		_player.set("back_steer", 0.0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_let_go()

func _unhandled_input(event: InputEvent) -> void:
	if not root.visible:
		return
	if event.is_action_pressed("interact"):
		if _offer.visible and _offer_job != null:
			_on_accept()
			get_viewport().set_input_as_handled()
		elif _interact_btn.visible and _interact_kind != "":
			_on_interact()
			get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- toasts & moments
var _toast_wait: Array = []
func toast(text: String, icon := "", image_path := "", silent := false) -> void:
	if _moment_busy:
		_toast_wait.append([text, icon, image_path, silent])       # it would play out unseen behind the banner
		return
	var p := UIKit.panel("HudCard")
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UIKit.sb("HudCard")
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	sb.content_margin_left = 14
	sb.content_margin_right = 20
	sb.shadow_size = 10
	p.add_theme_stylebox_override("panel", sb)
	var h := UIKit.hbox(12)
	if image_path != "":
		var ir := TextureRect.new()
		ir.texture = UIKit.tex(image_path)
		ir.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ir.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ir.custom_minimum_size = Vector2(64, 64)
		h.add_child(ir)
	elif icon != "":
		h.add_child(UIKit.icon_rect(icon, 56, "color"))
	var l := UIKit.label(text, "Body", HORIZONTAL_ALIGNMENT_LEFT, true)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_color_override("font_color", UIKit.INK)
	h.add_child(l)
	p.add_child(h)
	_toasts.add_child(p)
	# keep at most three: queue_free() doesn't remove a node straight away, so detach the old ones
	# first (looping on the child count while they were still attached never ended and ate memory)
	while _toasts.get_child_count() > 3:
		var old := _toasts.get_child(0)
		_toasts.remove_child(old)
		old.queue_free()
	if image_path == "" and not silent:
		UIKit.play("toast")
	UIKit.pop_in(p, 0.0, 0.8)
	await get_tree().create_timer(3.2).timeout
	if is_instance_valid(p):
		var t := p.create_tween()
		t.tween_property(p, "modulate:a", 0.0, 0.35)
		t.tween_callback(p.queue_free)

func big_moment(title: String, subtitle: String, icon: String, sound := "") -> void:
	_moment_queue.append([title, subtitle, icon, sound])
	if not _moment_busy:
		_next_moment()

func _next_moment() -> void:
	if _moment_queue.is_empty():
		_moment_busy = false
		for w in _toast_wait:
			toast(w[0], w[1], w[2], w[3])
		_toast_wait.clear()
		return
	_moment_busy = true
	# a stamp or postcard found in the same breath shows first: the banner would play unseen behind the book
	await get_tree().process_frame
	while CollectReveal.is_busy() or StoryScene.is_open() or _job_card_up:
		await get_tree().process_frame
	var m: Array = _moment_queue.pop_front()
	var vs := root.get_viewport_rect().size
	var dim := ColorRect.new()
	dim.color = Color(UIKit.INK, 0.0)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_moment_layer.add_child(dim)
	var card := UIKit.panel("Banner")
	card.custom_minimum_size = Vector2(vs.x - 100, 0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var v := UIKit.vbox(10)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var icon_name: String = m[2]
	var ic: Control
	if icon_name in ["level-up", "chest-open", "gem-shine"]:
		ic = AnimStrip.make(icon_name, 168)
		(ic as AnimStrip).looping = icon_name != "chest-open"
	else:
		ic = UIKit.icon_rect(icon_name if icon_name != "" else "trophy", 150, "color")
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ic)
	var t := UIKit.label(m[0], "Heading", HORIZONTAL_ALIGNMENT_CENTER, true)
	t.add_theme_font_size_override("font_size", 50)
	v.add_child(t)
	if m[1] != "":
		v.add_child(UIKit.label(m[1], "Body", HORIZONTAL_ALIGNMENT_CENTER, true))
	card.add_child(v)
	_moment_layer.add_child(card)
	await get_tree().process_frame
	card.position = Vector2((vs.x - card.size.x) / 2, vs.y * 0.33 - card.size.y / 2)
	UIKit.pop_in(card, 0.0, 0.4)
	create_tween().tween_property(dim, "color:a", 0.28, 0.3)
	UIKit.play(m[3] if m[3] != "" else ("level_up" if icon_name == "level-up" else "fanfare"))
	Game.vibrate(70, 0.8)
	_confetti.burst(Vector2(vs.x * 0.5, vs.y * 0.36), 90, 1100)
	_confetti.rain(40)
	var done := [false]
	var close := func() -> void:
		if done[0]:
			return
		done[0] = true
		var tw := create_tween().set_parallel(true)
		tw.tween_property(card, "modulate:a", 0.0, 0.3)
		tw.tween_property(card, "scale", Vector2.ONE * 0.85, 0.3)
		tw.tween_property(dim, "color:a", 0.0, 0.3)
		tw.chain().tween_callback(func() -> void:
			card.queue_free()
			dim.queue_free()
			_next_moment())
	card.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			close.call())
	await get_tree().create_timer(3.4).timeout
	close.call()

# ---------------------------------------------------------------- hints & tutorial
func show_hint(text: String, icon: String, seconds: float) -> void:
	_hint_label.text = text
	_hint_icon.texture = UIKit.icon(icon if icon != "" else "info", "solid")
	_hint_timer = seconds
	if not _hint.visible:
		_hint.visible = true
		_hint.size = Vector2.ZERO
		await get_tree().process_frame
		var vs := root.get_viewport_rect().size
		_hint.position = Vector2((vs.x - _hint.size.x) / 2, vs.y - _ins.w - BOTTOM_BTN - 300)
		UIKit.pop_in(_hint, 0.0, 0.8)

func _hide_hint() -> void:
	if _hint.visible:
		var t := create_tween()
		t.tween_property(_hint, "modulate:a", 0.0, 0.3)
		t.tween_callback(func() -> void:
			_hint.visible = false
			_hint.modulate.a = 1.0)

## Guided first session (after the "How Sunnyside works" storybook). One hint at a time, each advanced by
## actually doing the thing: drive, steer, find a pin (the nav arrow points at the nearest one), accept,
## finish the job, open Town, restore a project, then a pointer to the next goal.
const T_DRIVE := 0
const T_STEER := 1
const T_FIND := 2
const T_ACCEPT := 3
const T_FINISH := 4
const T_TOWN := 5
const T_RESTORE := 6
const T_WRAP := 7
const TUTORIAL := {
	T_DRIVE: ["Touch and hold anywhere to drive", "touch-hold"],
	T_STEER: ["Slide your thumb left or right to steer", "swipe"],
	T_FIND: ["Follow the arrow to your next stop", "location"],
	T_ACCEPT: ["Tap Let's go! to take the job", "check"],
	T_FINISH: ["Follow the arrow to finish the job", "location"],
	T_TOWN: ["Great! Tap Town to spend your coins", "home"],
	T_RESTORE: ["", "home"],     # shown inside the Town menu (tab_town.gd)
	T_WRAP: ["", "star"],        # text built in _tutorial_show
}
var _tut_nav_t := 0.0

func _tutorial_show() -> void:
	var s := Game.tutorial_step
	if not TUTORIAL.has(s):
		return
	var text: String = TUTORIAL[s][0]
	if s == T_WRAP:
		var h := Game.find_row("districts", "harbor")
		text = "Jobs and projects fill your Town Level. Level %d opens %s!" % [int(h.get("unlock_level", 3)), h.get("name", "Seaside Harbor")]
	if text == "":
		_hide_hint()
		return
	show_hint(text, TUTORIAL[s][1], 9.0 if s == T_WRAP else 9999.0)
	if s == T_TOWN:
		UIKit.punch(_menu_btn, 0.3)
		_menu_btn.add_child(_tut_pulse())

## Jump to a step (after `delay` seconds) and show its hint.
func _tutorial_go(step: int, delay := 0.8) -> void:
	if Game.tutorial_step == step:
		return
	Game.tutorial_step = step
	Game.mark_dirty()
	_hide_hint()
	if delay <= 0.0:
		_tutorial_show()
	else:
		get_tree().create_timer(delay).timeout.connect(func() -> void:
			if Game.tutorial_step == step:
				_tutorial_show())

func _tutorial_done() -> void:
	Game.tutorial_step = 99
	Game.first_run = false
	Game.mark_dirty()
	_hide_hint()

func _cheapest_project_cost() -> int:
	var best := 1 << 30
	for r in Game.table("restorations"):
		if not Game.is_restored(r.id) and Game.is_district_unlocked(r.get("district", "square")):
			best = mini(best, int(r.get("cost", 0)))
	return best

## Soft ring that pulses around the Town button while the tutorial points at it.
func _tut_pulse() -> Control:
	var ring := Panel.new()
	ring.name = "TutPulse"
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = Color(1, 1, 1, 0.95)
	sb.set_border_width_all(6)
	sb.set_corner_radius_all(int(BOTTOM_BTN))
	sb.anti_aliasing = true
	ring.add_theme_stylebox_override("panel", sb)
	ring.size = Vector2(BOTTOM_BTN, BOTTOM_BTN)
	ring.pivot_offset = ring.size / 2
	var t := ring.create_tween().set_loops()
	t.tween_property(ring, "scale", Vector2(1.35, 1.35), 0.7).from(Vector2.ONE)
	t.parallel().tween_property(ring, "modulate:a", 0.0, 0.7).from(1.0)
	return ring

func _tutorial_tick(delta: float) -> void:
	var s := Game.tutorial_step
	if s != T_TOWN and is_instance_valid(_menu_btn):
		var p := _menu_btn.get_node_or_null("TutPulse")
		if p:
			p.queue_free()
	# while looking for a first job, the nav arrow points at the nearest pin
	if (s == T_FIND or s == T_ACCEPT) and not _job_active:
		_tut_nav_t -= delta
		if _tut_nav_t <= 0.0:
			_tut_nav_t = 0.5
			var jm := get_tree().get_first_node_in_group("job_manager")
			if jm and _player and is_instance_valid(_player):
				var best: Variant = null
				var bd := INF
				for o in jm.offers:
					var d: float = GP.flat_dist(o.pos, _player.global_position)
					if d < bd:
						bd = d
						best = o.pos
				_tut_target = best
				_apply_nav()
	elif _tut_target != null:
		_tut_target = null
		_apply_nav()

func _on_speed(kmh: float) -> void:
	if Game.tutorial_step == T_DRIVE and absf(kmh) > 8.0:
		_tutorial_go(T_STEER)

func _on_distance(m: float) -> void:
	if Game.tutorial_step == T_STEER:
		_tut_dist += m
		if _tut_dist > 60.0:
			_tutorial_go(T_FIND)

# ---------------------------------------------------------------- districts & music
func _process(delta: float) -> void:
	_check_waypoint(delta)
	_tick_story(delta)
	if StoryScene.is_open():
		_hint.modulate.a = 0.0          # hints wait while people are talking
		_hint_held = true
	elif _hint_held:
		_hint_held = false
		_hint.modulate.a = 1.0
	# Director QA: keep the tutorial hint clear of the job offer card.
	if _hint.visible:
		var vsz := get_viewport().get_visible_rect().size
		var hy := vsz.y - _ins.w - BOTTOM_BTN - 300
		if _offer.visible:
			hy = minf(hy, _offer.position.y - _hint.size.y - 28)
		elif _interact_btn.visible:
			hy = minf(hy, _interact_btn.position.y - _hint.size.y - 20)
		_hint.position.x = (vsz.x - _hint.size.x) / 2
		_hint.position.y = lerpf(_hint.position.y, hy, clampf(delta * 10.0, 0.0, 1.0))
	if _hint_timer > 0.0:
		_hint_timer -= delta
		if _hint_timer <= 0.0:
			_hide_hint()
			if Game.tutorial_step == T_WRAP:
				_tutorial_done()
	_tutorial_tick(delta)
	_place_toasts(delta)
	_tick_foot(delta)
	_district_timer -= delta
	if _district_timer <= 0.0:
		_district_timer = 1.0
		_check_district()

func _check_district() -> void:
	var town := get_tree().get_first_node_in_group("town")
	if town == null:
		return
	if town.has_method("get_time_of_day"):
		var tod: float = town.get_time_of_day()
		var night := tod < 0.24 or tod > 0.8
		if night != _night:
			_night = night
			_start_music(false)
	if _player == null or not is_instance_valid(_player) or not town.has_method("get_district_at"):
		return
	var d: String = town.get_district_at(GP.actor_pos(_player))
	if d != "" and d != _district:
		var first := _district == ""
		_district = d
		var row := Game.find_row("districts", d)
		if row.get("ambience", "") != "":
			Audio.ambience(row.ambience, -20.0)
		if not first:
			if not _seen_districts.has(d):          # once a session is a welcome; every border is nagging
				_show_district_card(row.get("name", d.capitalize()))
			_start_music(false)
		_seen_districts[d] = true

const PLAYLISTS := {
	"square": ["lofi_cat_caffe", "lofi_a_cup_of_tea", "lofi_florist"],
	"harbor": ["lofi_oceanside", "lofi_evening", "lofi_a_cup_of_tea"],
	"farms": ["lofi_countryside", "lofi_florist", "lofi_rainy_forest"],
	"works": ["lofi_cue", "lofi_cat_caffe", "lofi_bartender"],
	"airfield": ["lofi_evening", "lofi_oceanside", "lofi_cue"],
	"night": ["lofi_chill_lofi", "lofi_bartender", "lofi_rainy_forest"],
}
var _seen_districts := {}
func _start_music(now := true) -> void:
	Audio.playlist(PLAYLISTS["night"] if _night else PLAYLISTS.get(_district, PLAYLISTS["square"]), now)

func _show_district_card(name: String) -> void:
	(_district_card.find_child("Name", true, false) as Label).text = name
	_district_card.visible = true
	_district_card.size = Vector2.ZERO
	await get_tree().process_frame
	var vs := root.get_viewport_rect().size
	_district_card.position = Vector2((vs.x - _district_card.size.x) / 2, vs.y * 0.3)
	UIKit.pop_in(_district_card, 0.0, 0.8)
	await get_tree().create_timer(2.4).timeout
	var t := create_tween()
	t.tween_property(_district_card, "modulate:a", 0.0, 0.5)
	t.tween_callback(func() -> void: _district_card.visible = false)


class Badge extends Control:
	var _t := 0.0
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(40, 40)
		pivot_offset = size / 2
	func _process(delta: float) -> void:
		_t += delta
		scale = Vector2.ONE * (1.0 + 0.06 * sin(_t * 5.0))
	func _draw() -> void:
		draw_circle(size / 2, 20, Color.WHITE)
		draw_circle(size / 2, 16, UIKit.CORAL)
		var f: Font = UIKit.THEME.get_font("font", "HudValue")
		draw_string(f, Vector2(15, 30), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.WHITE)

## Circular level badge with XP ring.
class LevelBadge extends Control:
	var level := 1
	var progress := 0.0
	var _shown := 0.0
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _process(delta: float) -> void:
		if absf(_shown - progress) > 0.001:
			_shown = lerpf(_shown, progress, 1.0 - exp(-6.0 * delta))
			queue_redraw()
	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0
		draw_circle(c, r, Color(1, 1, 1, 0.18))
		draw_arc(c, r - 4, -PI / 2, -PI / 2 + TAU * clampf(_shown, 0.0, 1.0), 48, UIKit.GOLD, 7, true)
		draw_circle(c, r - 10, UIKit.CORAL)
		var f: Font = UIKit.THEME.get_font("font", "HudValue")
		var s := str(level)
		var fs := 30 if level < 10 else 26
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, c + Vector2(-w / 2, fs * 0.36), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


# =============================================================== on foot
var _foot_btn: JuicyButton
var _stick: Control
var _on_foot := false
var _walk_kind := ""
var _dialog: PanelContainer
var _dlg_name: Label
var _dlg_text: Label
var _dlg_choices: HBoxContainer
var _dlg_cb: Callable

## Floating thumb-stick ring drawn under the thumb while walking.
class StickRing extends Control:
	var origin := Vector2.ZERO
	var knob := Vector2.ZERO
	var on := false
	func _draw() -> void:
		if not on:
			return
		draw_circle(origin, 118.0, Color(1, 1, 1, 0.16))
		draw_arc(origin, 118.0, 0.0, TAU, 64, Color(1, 1, 1, 0.55), 5.0, true)
		draw_circle(knob, 46.0, Color(1, 1, 1, 0.75))

func _layout_foot() -> void:
	if _foot_btn == null:
		return
	var vs := root.get_viewport_rect().size
	var by := vs.y - _ins.w - BOTTOM_BTN
	if _on_foot:
		_foot_btn.position = Vector2(vs.x - _ins.z - 8 - BOTTOM_BTN, by)     # where Honk sits
	else:
		_foot_btn.position = Vector2(vs.x - _ins.z - 8 - BOTTOM_BTN * 3 - 40, by)

## Until you've done your first errand, the Get out button pulses when you've parked by who you came to see.
func _story_wants_out() -> bool:
	var m := _main()
	return m != null and m.get("story") != null and int(Game.stats.get("errands", 0)) == 0 and m.story.parked_by_giver()

func _pulse_get_out(on: bool) -> void:
	var p := _foot_btn.get_node_or_null("TutPulse")
	if on and p == null:
		_foot_btn.add_child(_tut_pulse())
	elif not on and p:
		p.queue_free()

func _set_foot_caption(icon_name: String, caption: String) -> void:
	for c in _foot_btn.get_children():
		if c is TextureRect:
			(c as TextureRect).texture = UIKit.icon(icon_name, "solid")
		elif c is Label:
			(c as Label).text = caption

func _main() -> Node:
	return get_parent()

func _on_foot_btn() -> void:
	if not _on_foot:
		Events.request_get_out.emit()
	elif _main().can_get_in():
		Events.request_get_in.emit()
	else:
		Events.request_call_vehicle.emit()

func _on_foot_changed(on: bool) -> void:
	_on_foot = on
	var who: Node3D = _player
	if on and _main() and _main().walker:
		who = _main().walker              # the arrow and minimap follow you, not the parked car
	_minimap.player = who
	_nav.player = who
	if not on:
		_foot_btn.visible = false    # it said "Get in"; it comes back as "Get out"
	_let_go()
	_horn_btn.visible = not on
	_rev_btn.visible = not on
	if on:
		_hide_interact()
		if not Game.has_meta("foot_tip"):
			Game.set_meta("foot_tip", true)
			show_hint("Drag to walk, further to run. Use a second finger to look around", "touch-hold", 6.0)
	_layout_foot()

func _tick_foot(_delta: float) -> void:
	var m := _main()
	if m == null or not ("walker" in m):
		return
	if _on_foot and m.walker and is_instance_valid(m.walker):
		var w: PlayerWalker = m.walker
		var near: bool = m.can_get_in()
		_set_foot_caption("car" if near else "key", "Get in" if near else "Call car")
		_foot_btn.visible = true
		_stick.on = w.stick_active
		if w.stick_active:
			_stick.origin = w.stick_origin
			var d: Vector2 = w.stick_pos - w.stick_origin
			_stick.knob = w.stick_origin + d.limit_length(118.0)
		_stick.queue_redraw()
	else:
		_stick.on = false
		_stick.queue_redraw()
		var stopped := absf(_player.speed) < 0.6 if _player and is_instance_valid(_player) else false
		var show: bool = stopped and not _menu_open_now()
		_pulse_get_out(show and _story_wants_out())
		if show != _foot_btn.visible:
			_foot_btn.visible = show
			if show:
				_set_foot_caption("user", "Get out")
				UIKit.pop_in(_foot_btn, 0.0, 0.8)

func _menu_open_now() -> bool:
	return get_tree().paused

func _on_walker_interact(kind: String, label: String) -> void:
	_walk_kind = kind
	if kind == "":
		if _interact_kind != "":
			_on_poi(_interact_kind, _interact_id)
		elif _interact_btn.visible:
			_hide_interact()
		return
	_interact_btn.theme_type_variation = "GoldButton"
	_interact_btn.modulate.a = 1.0
	_interact_btn.text = label
	_interact_btn.icon = UIKit.icon("interact-hand", "glyph")
	_interact_btn.custom_minimum_size.x = minf(root.get_viewport_rect().size.x - 60, 560)
	_interact_btn.clip_text = true
	_interact_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_interact_btn.size.x = 0
	var vs := root.get_viewport_rect().size
	_interact_btn.position.x = (vs.x - _interact_btn.custom_minimum_size.x) / 2
	if not _interact_btn.visible:
		_interact_btn.visible = true
		UIKit.pop_in(_interact_btn, 0.0, 0.85)

# ---------------------------------------------------------------- dialog card
func _build_dialog() -> void:
	_dialog = UIKit.panel("Banner")
	_dialog.visible = false
	var v := UIKit.vbox(12)
	_dlg_name = UIKit.label("", "Caption")
	_dlg_name.add_theme_color_override("font_color", UIKit.CORAL)
	v.add_child(_dlg_name)
	_dlg_text = UIKit.label("", "Body", HORIZONTAL_ALIGNMENT_LEFT, true)
	_dlg_text.add_theme_font_size_override("font_size", 32)
	v.add_child(_dlg_text)
	_dlg_choices = UIKit.hbox(14)
	v.add_child(_dlg_choices)
	_dialog.add_child(v)
	root.add_child(_dialog)

func _on_dialog(speaker: String, text: String, choices: Array, cb: Callable) -> void:
	_dlg_name.text = speaker.to_upper()
	_dlg_text.text = text
	_dlg_cb = cb
	for c in _dlg_choices.get_children():
		c.queue_free()
	for i in choices.size():
		var b := UIKit.button(str(choices[i]), "PrimaryButton" if i == 0 else "SoftButton", "", 96)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_dialog_pick.bind(i))
		_dlg_choices.add_child(b)
	_dialog.visible = true
	_hide_hint()     # the hint pill sits where the dialog card opens
	UIKit.make_shrinkable(_dialog)
	_layout()
	UIKit.pop_in(_dialog, 0.0, 0.85)
	_layout.call_deferred()
	UIKit.play("toast")

func _dialog_pick(i: int) -> void:
	_dialog.visible = false
	var cb := _dlg_cb
	_dlg_cb = Callable()
	if cb.is_valid():
		cb.call(i)

## Objective directions win, then the player's own waypoint from the big map, then the story.
func _apply_nav() -> void:
	var t: Variant = _obj_target
	if t == null:
		t = GP.waypoint if GP.waypoint != null else _story_target
	if t == null and _tut_target != null:
		t = _tut_target
	_nav.target = t
	_minimap.nav_target = t
	_guide_to(t)
	_minimap.waypoint = GP.waypoint

## The road chevrons lead to wherever the arrow points, not only to jobs (jobs set their own).
var _guided: Variant = null
func _guide_to(t: Variant) -> void:
	var m := _main()
	if m == null or m.get("jobs") == null or m.jobs == null or _player == null or not is_instance_valid(_player):
		return
	if not m.jobs.active.is_empty():
		_guided = null
	else:
		var want: Variant = t
		if _on_foot or (t is Vector3 and GP.flat_dist(t, _player.global_position) < 16.0):
			want = null
		if want != _guided or (want == null) != (m.jobs._guide.target == null):
			_guided = want
			m.jobs._guide.set_target(want, UIKit.PEACH)
	_nav.guide = m.jobs._guide if not _on_foot else null

func _check_waypoint(delta: float) -> void:
	_wp_check -= delta
	if _wp_check > 0.0 or not (GP.waypoint is Vector3) or _player == null or not is_instance_valid(_player):
		return
	_wp_check = 0.5
	if GP.flat_dist(GP.waypoint, GP.actor_pos(_player)) < 14.0:
		var what := GP.waypoint_label
		GP.set_waypoint(null, "")
		toast("You've arrived%s" % ((" at " + what) if what != "" else "") , "quest-marker")
