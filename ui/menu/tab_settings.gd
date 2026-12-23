extends MenuPage
## Settings tab (Agent C). Writes Game.settings via Game.set_setting (emits Events.settings_changed).

var _reset_armed := false

func refresh() -> void:
	clear()
	list.add_child(section("How to play"))
	var help := UIKit.panel("Card")
	var hv := UIKit.vbox(14)
	var how := UIKit.button("How Sunnyside works", "TealButton", "help", 100)
	how.add_theme_constant_override("icon_max_width", 48)
	how.pressed.connect(func() -> void: HowToPlay.open(get_tree()))
	hv.add_child(how)
	if menu and menu.has_method("close_then"):   # in-game menu only (not the title screen)
		var tips := UIKit.button("Show first-drive tips again", "SoftButton", "touch-hold", 96)
		tips.add_theme_constant_override("icon_max_width", 44)
		tips.pressed.connect(func() -> void:
			Game.tutorial_step = 0
			Game.mark_dirty()
			menu.close_then(func() -> void: Events.hud_hint.emit("Touch and hold anywhere to drive", "touch-hold", 9999.0)))
		hv.add_child(tips)
	help.add_child(hv)
	list.add_child(help)
	var audio := UIKit.panel("Card")
	var av := UIKit.vbox(18)
	av.add_child(_slider("Music", "music-volume", "music", 0.0, 1.0))
	av.add_child(_slider("Sounds", "effects-volume", "sfx", 0.0, 1.0))
	audio.add_child(av)
	list.add_child(section("Sound"))
	list.add_child(audio)
	list.add_child(section("Driving"))
	var drv := UIKit.panel("Card")
	var dv := UIKit.vbox(18)
	dv.add_child(_slider("Steering sensitivity", "sensitivity", "steer_sensitivity", 0.5, 1.6))
	dv.add_child(_toggle("Vibration", "haptics", "haptics"))
	if menu and menu.has_method("close_then"):
		var un := UIKit.button("Get unstuck", "SoftButton", "retry", 96)
		un.add_theme_constant_override("icon_max_width", 44)
		un.pressed.connect(func() -> void: menu.close_then(func() -> void: Events.request_respawn.emit()))
		dv.add_child(un)
	drv.add_child(dv)
	list.add_child(drv)
	list.add_child(section("Graphics"))
	var gr := UIKit.panel("Card")
	var gv := UIKit.vbox(12)
	var gh := UIKit.hbox(14)
	gh.add_child(UIKit.icon_rect("graphics-quality", 64, "color"))
	var gl := UIKit.label("Quality", "Subheading")
	gl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gh.add_child(gl)
	for q in [["low", "Battery saver"], ["high", "Pretty"]]:
		var b := UIKit.button(q[1], "TealButton" if Game.settings.get("quality", "high") == q[0] else "SoftButton", "", 92)
		b.add_theme_font_size_override("font_size", 28)
		b.click_sound = "toggle"
		b.pressed.connect(func() -> void:
			Game.set_setting("quality", q[0])
			refresh())
		gh.add_child(b)
	gv.add_child(gh)
	gr.add_child(gv)
	list.add_child(gr)
	list.add_child(section("Your Story"))
	list.add_child(_stats())
	if menu and menu.has_method("close_then"):
		var out := UIKit.button("Save and go to the title", "SoftButton", "home", 100)
		out.add_theme_constant_override("icon_max_width", 48)
		out.pressed.connect(func() -> void:
			menu.close_then(func() -> void:
				Game.save_game()
				get_tree().change_scene_to_file("res://ui/menu/Title.tscn")))
		list.add_child(out)
	list.add_child(_reset())
	list.add_child(_credits())

func _slider(title: String, icon: String, key: String, lo: float, hi: float) -> Control:
	var v := UIKit.vbox(6)
	var h := UIKit.hbox(14)
	h.add_child(UIKit.icon_rect(icon, 64, "color"))
	var l := UIKit.label(title, "Subheading")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var val := UIKit.label("", "Small")
	h.add_child(val)
	v.add_child(h)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.custom_minimum_size = Vector2(0, 72)
	s.value = float(Game.settings.get(key, 1.0))
	var fmt := func(x: float) -> String: return "%d%%" % int(round(x * 100.0))
	val.text = fmt.call(s.value)
	s.value_changed.connect(func(x: float) -> void:
		val.text = fmt.call(x)
		Game.set_setting(key, x)
		if key == "sfx":
			UIKit.play("tap"))
	v.add_child(s)
	return v

func _toggle(title: String, icon: String, key: String) -> Control:
	var h := UIKit.hbox(14)
	h.add_child(UIKit.icon_rect(icon, 64, "color"))
	var l := UIKit.label(title, "Subheading")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var c := CheckButton.new()
	c.button_pressed = bool(Game.settings.get(key, true))
	c.custom_minimum_size = Vector2(120, 96)
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(func(on: bool) -> void:
		Game.set_setting(key, on)
		UIKit.play("toggle")
		if on:
			Game.vibrate(40, 0.6))
	h.add_child(c)
	return h

func _stats() -> Control:
	var p := UIKit.panel("Card")
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 24)
	g.add_theme_constant_override("v_separation", 10)
	var st: Dictionary = Game.stats
	var secs := int(float(st.get("play_seconds", 0.0)))
	var rows := [
		["quest-complete", "Jobs done", UIKit.fmt(int(st.get("jobs", 0)))],
		["route", "Distance", "%.1f km" % (float(st.get("distance_m", 0.0)) / 1000.0)],
		["megaphone", "Friendly honks", UIKit.fmt(int(st.get("honks", 0)))],
		["calendar-check", "Time in town", "%dh %02dm" % [secs / 3600, (secs / 60) % 60]],
		["home", "Restored", "%d / %d" % [Game.restorations.size(), Game.table("restorations").size()]],
		["car", "Vehicles", "%d / %d" % [Game.unlocked_vehicles.size(), Game.table("vehicles").size()]],
	]
	for r in rows:
		var h := UIKit.hbox(10)
		h.add_child(UIKit.icon_rect(r[0], 48, "color"))
		var l := UIKit.label(r[1], "Small")
		h.add_child(l)
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(h)
		g.add_child(UIKit.label(r[2], "Subheading", HORIZONTAL_ALIGNMENT_RIGHT))
	p.add_child(g)
	return p

func _reset() -> Control:
	var v := UIKit.vbox(10)
	var b := UIKit.button("Start a new town" if not _reset_armed else "Tap again to erase everything", "SoftButton" if not _reset_armed else "PrimaryButton", "reset-defaults", 100)
	b.add_theme_constant_override("icon_max_width", 48)
	b.click_sound = "tap" if not _reset_armed else "error"
	b.pressed.connect(func() -> void:
		if _reset_armed:
			if menu:
				menu.close()
			Game.reset_save()
		else:
			_reset_armed = true
			refresh()
			get_tree().create_timer(4.0).timeout.connect(func() -> void:
				if _reset_armed:
					_reset_armed = false
					if is_inside_tree():
						refresh()))
	v.add_child(b)
	if _reset_armed:
		v.add_child(UIKit.label("This erases your coins, garage, restorations and stamps.", "Small", HORIZONTAL_ALIGNMENT_CENTER, true))
	return v

func _credits() -> Control:
	var l := UIKit.label("Sunnyside v%s\nFonts: Fredoka & Nunito (SIL OFL). Icons: Game UI System Icons. Townsfolk: Quaternius (CC0). Vehicle sounds: Vehicle SFX pack. Lo-fi music: TAD and omfgdude (CC0, OpenGameArt). Handwriting: Patrick Hand (SIL OFL)." % ProjectSettings.get_setting("application/config/version", "1.0"), "Caption", HORIZONTAL_ALIGNMENT_CENTER, true)
	return l
