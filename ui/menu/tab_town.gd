extends MenuPage
## Town tab: level summary, districts and restoration projects (Agent C).

func refresh() -> void:
	clear()
	if Game.tutorial_step == 6:   # HUD T_RESTORE: first project
		list.add_child(_tutorial_card())
	var ready := _ready_to_restore()
	if not ready.is_empty():
		list.add_child(section(ready[0]))
		for r in ready[1]:
			list.add_child(_project(r))
	list.add_child(_summary())
	list.add_child(section("Nan's House"))
	list.add_child(_mansion_card())
	for d in Game.table("districts"):
		list.add_child(_district(d))
	stagger()

## What you probably came for, on top: the story's project, then up to three you can pay for right now.
## [heading, rows] or [].
func _ready_to_restore() -> Array:
	var rows := []
	var story := ""
	var sm: Node = get_tree().get_first_node_in_group("story")
	if sm:
		var s: Dictionary = sm.step()
		if s.get("type", "") == "restore" and not Game.is_restored(str(s.site)):
			story = str(s.site)
			rows.append(Game.find_row("restorations", story))
	for r in Game.table("restorations"):
		if rows.size() < 3 and r.id != story and not Game.is_restored(r.id) and Game.is_district_unlocked(r.get("district", "")) and Game.can_afford(int(r.get("cost", 0))):
			rows.append(r)
	if rows.is_empty():
		return []
	return ["Next in Walter's notebook" if story != "" else "Ready to restore", rows if story == "" else rows.slice(0, 1)]

func _summary() -> Control:
	var p := UIKit.panel("Card")
	var v := UIKit.vbox(12)
	var h := UIKit.hbox(16)
	var badge := UIKit.icon_rect("level-up", 92, "color")
	h.add_child(badge)
	var tv := UIKit.vbox(2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(UIKit.label("Town Level %d" % Game.level, "Heading"))
	var nxt := Game.xp_for_level(Game.level + 1)
	var sub := "Town Spirit %s / %s" % [UIKit.fmt(Game.xp), UIKit.fmt(nxt)] if Game.level < Game.max_level() else "Max level. The town adores you!"
	tv.add_child(UIKit.label(sub, "Small"))
	h.add_child(tv)
	v.add_child(h)
	var bar := ProgressBar.new()
	bar.theme_type_variation = "GoldBar"
	bar.custom_minimum_size.y = 24
	bar.max_value = 1.0
	bar.step = 0.0
	bar.value = Game.level_progress()
	v.add_child(bar)
	var total := Game.table("restorations").size()
	var done := Game.restorations.size()
	var h2 := UIKit.hbox(10)
	h2.add_child(UIKit.icon_rect("home", 52, "color"))
	var l := UIKit.label("%d of %d projects restored" % [done, total], "Body")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h2.add_child(l)
	v.add_child(h2)
	var bar2 := ProgressBar.new()
	bar2.custom_minimum_size.y = 18
	bar2.max_value = maxi(total, 1)
	bar2.value = done
	v.add_child(bar2)
	p.add_child(v)
	return p

func _district(d: Dictionary) -> Control:
	var v := UIKit.vbox(14)
	var unlocked := Game.is_district_unlocked(d.id)
	var projects := Game.table("restorations").filter(func(r): return r.get("district", "") == d.id)
	projects.sort_custom(func(a, b): return int(a.get("order", 0)) < int(b.get("order", 0)))
	var done := projects.filter(func(r): return Game.is_restored(r.id)).size()
	# header
	var hp := PanelContainer.new()
	var hs := StyleBoxFlat.new()
	hs.bg_color = Color(d.get("color", "#FFB86B"))
	hs.set_corner_radius_all(30)
	hs.content_margin_left = 18
	hs.content_margin_right = 22
	hs.content_margin_top = 14
	hs.content_margin_bottom = 14
	hs.anti_aliasing = true
	if not unlocked:
		hs.bg_color = hs.bg_color.lerp(Color("#CFC6B6"), 0.65)
	hp.add_theme_stylebox_override("panel", hs)
	var h := UIKit.hbox(14)
	h.add_child(UIKit.icon_rect(d.get("icon", "map"), 84, "color"))
	var tv := UIKit.vbox(0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name := UIKit.label(d.get("name", d.id), "Light")
	name.add_theme_font_size_override("font_size", 40)
	tv.add_child(name)
	var st := UIKit.label(("%d / %d restored" % [done, projects.size()]) if unlocked else "Opens at Town Level %d" % int(d.get("unlock_level", 1)), "HudSmall")
	st.add_theme_font_size_override("font_size", 26)
	tv.add_child(st)
	h.add_child(tv)
	if not unlocked:
		h.add_child(UIKit.icon_rect("lock", 56, "solid"))
	elif done == projects.size() and projects.size() > 0:
		h.add_child(UIKit.icon_rect("crown", 64, "glyph"))
	hp.add_child(h)
	v.add_child(hp)
	if not unlocked:
		var teaser := UIKit.label(d.get("description", ""), "Small", HORIZONTAL_ALIGNMENT_LEFT, true)
		teaser.add_theme_constant_override("line_spacing", 0)
		var m := UIKit.margin(10)
		m.add_child(teaser)
		v.add_child(m)
		return v
	if done == projects.size():
		return v                 # all done: the crowned header says it, no need for six ticked cards
	for r in projects:
		v.add_child(_project(r))
	return v

func _project(r: Dictionary) -> Control:
	var restored := Game.is_restored(r.id)
	var p := UIKit.panel("CardDone" if restored else "Card")
	var h := UIKit.hbox(18)
	var ic := UIKit.icon_rect(r.get("icon", "sparkle"), 88, "color")
	if restored:
		ic.modulate = Color(1, 1, 1, 0.9)
	h.add_child(ic)
	var tv := UIKit.vbox(4)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var t := UIKit.label(r.get("name", r.id), "Subheading", HORIZONTAL_ALIGNMENT_LEFT, true)
	tv.add_child(t)
	var desc := UIKit.label(r.get("description", ""), "Small", HORIZONTAL_ALIGNMENT_LEFT, true)
	tv.add_child(desc)
	var bh := UIKit.hbox(12)
	if restored:
		var c := UIKit.chip("check", "Restored", "Chip", 38)
		bh.add_child(c)
	else:
		var cost := int(r.get("cost", 0))
		var afford := Game.can_afford(cost)
		var b := UIKit.button("Restore  %s" % UIKit.fmt(cost), "GoldButton" if afford else "SoftButton", "coin", 96)
		b.click_sound = "confirm" if afford else "error"
		b.add_theme_font_size_override("font_size", 32)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL     # takes the row's spare width; trims if a device needs it to
		b.pressed.connect(_on_restore.bind(r.id))
		bh.add_child(b)
		bh.add_child(UIKit.chip("star", "+%d XP" % int(r.get("xp", 0)), "Chip", 34))
	tv.add_child(bh)
	h.add_child(tv)
	p.add_child(h)
	return p

func _on_restore(id: String) -> void:
	var cost := Game.restoration_cost(id)
	if not Game.can_afford(cost):
		_say("You need %s more coins. A few more jobs!" % UIKit.fmt(cost - Game.coins))
		_shake_coins()
		return
	if menu and menu.has_method("close_then"):
		menu.close_then(func() -> void: UIKit.restore_project(id, self))
	else:
		UIKit.restore_project(id, self)

## (the HUD's toasts are hidden behind the menu)
func _say(text: String) -> void:
	if menu and menu.has_method("notify"):
		menu.notify(text)
	else:
		Events.toast.emit(text, "coin")

func _shake_coins() -> void:
	if menu and menu.get("_coins"):
		var l: Control = menu._coins
		var t := l.create_tween()
		for i in 4:
			t.tween_property(l, "position:x", l.position.x + (8 if i % 2 == 0 else -8), 0.04)
		t.tween_property(l, "position:x", l.position.x, 0.04)

## First-session hint: what this screen is for and what to tap.
func _tutorial_card() -> Control:
	var p := UIKit.panel("Card")
	var sb := UIKit.sb("Card")
	sb.bg_color = UIKit.TEAL
	p.add_theme_stylebox_override("panel", sb)
	var h := UIKit.hbox(18)
	h.add_child(UIKit.icon_rect("home", 84, "color"))
	var l := UIKit.label("Tap Restore to bring it back to life. Every project wakes up a bit of town.", "Light", HORIZONTAL_ALIGNMENT_LEFT, true)
	l.add_theme_font_size_override("font_size", 30)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	p.add_child(h)
	var t := p.create_tween().set_loops()
	t.tween_property(p, "modulate", Color(1.08, 1.08, 1.08), 0.6)
	t.tween_property(p, "modulate", Color.WHITE, 0.6)
	return p

## The family mansion on Harbor Road: one card with progress and the next stage to build.
func _mansion_card() -> Control:
	var p := UIKit.panel("Card")
	var v := UIKit.vbox(10)
	var top := UIKit.hbox(16)
	top.add_child(UIKit.icon_rect("home", 88, "color"))
	var tv := UIKit.vbox(4)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var built := Game.mansion_stage
	var total := Game.mansion_total()
	var n := Game.mansion_next()
	var title := UIKit.label("The old house on Harbor Road" if built == 0 else ("Finished! Welcome home." if n.is_empty() else "%d of %d stages built" % [built, total]), "Subheading", HORIZONTAL_ALIGNMENT_LEFT, true)
	tv.add_child(title)
	var pb := ProgressBar.new()
	pb.max_value = total
	pb.value = built
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 20)
	tv.add_child(pb)
	top.add_child(tv)
	v.add_child(top)
	if not n.is_empty():
		var desc := UIKit.label("Next: %s. %s" % [n.get("name", ""), n.get("description", "")], "Small", HORIZONTAL_ALIGNMENT_LEFT, true)
		v.add_child(desc)
		var bh := UIKit.hbox(12)
		var need := int(n.get("level", 1))
		var cost := int(n.get("cost", 0))
		if Game.level < need:
			var lock := UIKit.chip("lock", "Builders arrive at Town Level %d" % need, "Chip", 34)
			lock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bh.add_child(lock)
		else:
			var afford := Game.can_afford(cost)
			var b := UIKit.button("Build  %s" % UIKit.fmt(cost), "GoldButton" if afford else "SoftButton", "coin", 96)
			b.add_theme_font_size_override("font_size", 32)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.click_sound = "confirm" if afford else "error"
			b.pressed.connect(_on_build_mansion)
			bh.add_child(b)
			bh.add_child(UIKit.chip("star", "+%d XP" % int(n.get("xp", 0)), "Chip", 34))
		v.add_child(bh)
	p.add_child(v)
	return p

func _on_build_mansion() -> void:
	var n := Game.mansion_next()
	var cost := int(n.get("cost", 0))
	if not Game.can_afford(cost):
		_say("You need %s more coins for the %s." % [UIKit.fmt(cost - Game.coins), str(n.get("name", "")).to_lower()])
		_shake_coins()
		return
	var go := func() -> void:
		var why := Game.build_mansion_stage()
		if why == "":
			Events.big_moment.emit(str(n.get("name", "Mansion")) + "!", str(n.get("description", "")), "home")
	if menu and menu.has_method("close_then"):
		menu.close_then(go)
	else:
		go.call()
