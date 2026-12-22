extends MenuPage
## Story tab: what to do next, the five lanterns, and Walter's book chapter by chapter (re-read any of it).

func refresh() -> void:
	clear()
	var d: Dictionary = Game.data.get("story", {})
	var steps: Array = d.get("steps", [])
	var sm := get_tree().get_first_node_in_group("story") as StoryManager
	var at := Game.story_step
	var have := sm.lantern_count() if sm else 0
	list.add_child(_now(sm, steps, have))
	for ch in d.get("chapters", []):
		list.add_child(_chapter(ch, steps, at))
	if at >= steps.size() and steps.size() > 0:
		var b := UIKit.button("Watch Lantern Night again", "SoftButton", "sparkle", 100)
		b.pressed.connect(func() -> void: _replay(d.get("ending", [])))
		list.add_child(b)
	stagger()

func _now(sm: StoryManager, steps: Array, have: int) -> Control:
	var p := UIKit.panel("Card")
	var v := UIKit.vbox(14)
	var night := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#2a2c49")
	sb.set_corner_radius_all(26)
	sb.set_content_margin_all(16)
	night.add_theme_stylebox_override("panel", sb)
	night.add_child(StoryScene.lantern_row(have, 96.0))
	v.add_child(night)
	var c: Array = sm.card() if sm else []
	var title := "What's next"
	var text := "Drive on, and the story will find you."
	if Game.story_step >= steps.size():
		title = "The book is full"
		text = "Every promise kept. There's always another door to knock on: jobs, errands, Squishies and the last touches to Nan's house."
	elif not c.is_empty():
		text = str(c[0])
	v.add_child(UIKit.label(title, "Caption"))
	var h := UIKit.hbox(14)
	h.add_child(UIKit.icon_rect(str(c[1]) if not c.is_empty() else "quest-scroll", 80, "color"))
	var l := UIKit.label(text, "Subheading", HORIZONTAL_ALIGNMENT_LEFT, true)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	v.add_child(h)
	if Game.story_step < steps.size() and Game.story_seen:
		var b := UIKit.button("Hear it again", "SoftButton", "retry", 88)
		var s: Dictionary = steps[Game.story_step]
		b.pressed.connect(func() -> void: _replay(s.before))
		v.add_child(b)
	p.add_child(v)
	return p

func _chapter(ch: Dictionary, steps: Array, at: int) -> Control:
	var total := 0
	var done := 0
	var lines: Array = []
	for i in steps.size():
		if int(steps[i].chapter) != int(ch.n):
			continue
		total += 1
		if i < at:
			done += 1
			lines.append_array(steps[i].before)
			lines.append_array(steps[i].after)
	var started := done > 0 or (at < steps.size() and int(steps[at].chapter) == int(ch.n))
	var full := done == total
	var p := UIKit.panel("CardDone" if full else ("Card" if started else "CardLocked"))
	var h := UIKit.hbox(16)
	h.add_child(StoryScene.lantern_icon(str(ch.lantern), full, 100))
	var v := UIKit.vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UIKit.label("Chapter %s  ·  %s" % [StoryScene.NUMBERS[int(ch.n)], ch.place], "Caption", HORIZONTAL_ALIGNMENT_LEFT, true))
	v.add_child(UIKit.label(str(ch.title) if started else "Not written yet", "Subheading", HORIZONTAL_ALIGNMENT_LEFT, true))
	if started:
		v.add_child(UIKit.label(str(ch.blurb), "Small", HORIZONTAL_ALIGNMENT_LEFT, true))
		var bar := ProgressBar.new()
		bar.theme_type_variation = "GoldBar"
		bar.custom_minimum_size.y = 18
		bar.max_value = maxi(total, 1)
		bar.value = done
		v.add_child(bar)
		var row := UIKit.hbox(12)
		var cnt := UIKit.label("%d / %d promises kept" % [done, total], "Small")
		cnt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(cnt)
		v.add_child(row)
		if not lines.is_empty():
			var b := UIKit.button("Re-read", "SoftButton", "", 76)
			b.pressed.connect(func() -> void: _replay(lines))
			v.add_child(b)
	h.add_child(v)
	p.add_child(h)
	return p

func _replay(lines: Array) -> void:
	StoryScene.play(self, lines)
