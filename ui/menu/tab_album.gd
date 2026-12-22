extends MenuPage
## Album tab: sticker sets per district + postcards from scenic viewpoints (Agent C).

var mode := "stickers"
var _photo_cache := {}

func refresh() -> void:
	clear()
	list.add_child(_switcher())
	if mode == "stickers":
		var total := Game.table("collectibles").size()
		list.add_child(UIKit.label("%d of %d stickers found. Look in alleys, on beaches and behind buildings!" % [Game.collectibles.size(), total], "Small", HORIZONTAL_ALIGNMENT_LEFT, true))
		for d in Game.table("districts"):
			list.add_child(_sticker_set(d))
	elif mode == "plushies":
		var total := Game.table("plushies").size()
		list.add_child(UIKit.label("%d of %d Squishies found. They hide behind houses, in back yards and under trees. Listen for a squeak! Tap one you've found to give it a squish." % [Game.plushies.size(), total], "Small", HORIZONTAL_ALIGNMENT_LEFT, true))
		for d in Game.table("districts"):
			list.add_child(_plush_set(d))
	else:
		_postcards()
	stagger()

func _switcher() -> Control:
	var h := UIKit.hbox(12)
	for m in [["stickers", "Stickers", "collection-book"], ["plushies", "Squishies", "heart"], ["postcards", "Postcards", "photo-frame"]]:
		var b := UIKit.button(m[1], "PrimaryButton" if mode == m[0] else "SoftButton", m[2], 92)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.click_sound = "tap"
		b.add_theme_constant_override("icon_max_width", 30)
		b.add_theme_constant_override("h_separation", 6)
		b.add_theme_font_size_override("font_size", 26)      # three across on a phone
		b.pressed.connect(func() -> void:
			mode = m[0]
			refresh())
		h.add_child(b)
	return h

func _sticker_set(d: Dictionary) -> Control:
	var p := UIKit.panel("Card")
	var v := UIKit.vbox(14)
	var c := Game.set_count(d.id)
	var complete := c.y > 0 and c.x >= c.y
	var h := UIKit.hbox(12)
	h.add_child(UIKit.icon_rect(d.get("icon", "map"), 64, "color"))
	var tv := UIKit.vbox(0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(UIKit.label(d.get("name", d.id), "Subheading"))
	var reward := "+%s coins" % UIKit.fmt(int(d.get("sticker_reward_coins", 0)))
	var veh: String = d.get("sticker_reward_vehicle", "")
	if veh != "" and not Game.vehicle_row(veh).is_empty():
		reward += " & " + Game.vehicle_row(veh).get("name", "a special ride")
	tv.add_child(UIKit.label(("Set complete! " if complete else "Set prize: ") + reward, "Small", HORIZONTAL_ALIGNMENT_LEFT, true))
	h.add_child(tv)
	h.add_child(UIKit.chip("crown" if complete else "star", "%d/%d" % [c.x, c.y], "ChipGold" if complete else "Chip", 36))
	v.add_child(h)
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 12)
	var unlocked := Game.is_district_unlocked(d.id)
	for s in Game.table("collectibles"):
		if s.get("set", s.get("district", "")) != d.id:
			continue
		var found := Game.collectibles.has(s.id)
		var cell := UIKit.vbox(2)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var img := TextureRect.new()
		img.texture = UIKit.tex(s.get("image", ""))
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		img.custom_minimum_size = Vector2(120, 120)
		if not found:
			img.modulate = Color(0.25, 0.22, 0.3, 0.16 if unlocked else 0.08)
		cell.add_child(img)
		var nl := UIKit.label(s.get("name", "") if found else "?", "Caption", HORIZONTAL_ALIGNMENT_CENTER, true)
		nl.custom_minimum_size = Vector2(120, 0)
		cell.add_child(nl)
		g.add_child(cell)
	v.add_child(g)
	p.add_child(v)
	return p

func _postcards() -> void:
	var vps := Game.table("viewpoints")
	list.add_child(UIKit.label("%d of %d postcards. Drive into a scenic viewpoint ring to snap one." % [Game.viewpoints.size(), vps.size()], "Small", HORIZONTAL_ALIGNMENT_LEFT, true))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 18)
	g.add_theme_constant_override("v_separation", 22)
	for vp in vps:
		g.add_child(_postcard(vp))
	list.add_child(g)

func _photo_path(id: String) -> String:
	for p in Game.photos:
		if str(p).get_file().get_basename() == id:
			return p
	var guess := "user://photos/%s.png" % id
	return guess if FileAccess.file_exists(guess) else ""

func _postcard(vp: Dictionary) -> Control:
	var found := Game.viewpoints.has(vp.id)
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.WHITE
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 12
	sb.content_margin_bottom = 10
	sb.shadow_color = Color(UIKit.INK, 0.16)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 4)
	sb.anti_aliasing = true
	card.add_theme_stylebox_override("panel", sb)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.rotation_degrees = randf_range(-1.6, 1.6)
	var v := UIKit.vbox(8)
	var frame := Control.new()
	frame.custom_minimum_size = Vector2(0, 330)
	frame.clip_contents = true
	var bg := ColorRect.new()
	bg.color = Color(UIKit.SKY, 0.5) if found else Color(UIKit.INK, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.add_child(bg)
	var tex: Texture2D = null
	if found:
		var path := _photo_path(vp.id)
		if path != "":
			if not _photo_cache.has(path):
				var img := Image.load_from_file(path)
				_photo_cache[path] = ImageTexture.create_from_image(img) if img else null
			tex = _photo_cache[path]
	var tr := TextureRect.new()
	tr.texture = tex if tex else UIKit.icon("photo-frame" if found else "camera", "glyph")
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if tex else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	if not tex:
		tr.offset_left = 90
		tr.offset_right = -90
		tr.offset_top = 100
		tr.offset_bottom = -100
		tr.modulate = Color(1, 1, 1, 0.9 if found else 0.25)
	frame.add_child(tr)
	v.add_child(frame)
	var name := UIKit.label(vp.get("name", "") if found else "Undiscovered view", "Small", HORIZONTAL_ALIGNMENT_CENTER, true)
	v.add_child(name)
	var dn := UIKit.label(Game.find_row("districts", vp.get("district", "")).get("name", ""), "Caption", HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(dn)
	card.add_child(v)
	return card

## Plushies found in one district (PlushHunt): their portraits, or a shy silhouette.
func _plush_set(d: Dictionary) -> Control:
	var p := UIKit.panel("Card")
	var v := UIKit.vbox(14)
	var rows := Game.table("plushies").filter(func(r): return r.district == d.id)
	var got := rows.filter(func(r): return Game.plushies.has(r.id)).size()
	var h := UIKit.hbox(12)
	h.add_child(UIKit.icon_rect(d.get("icon", "map"), 64, "color"))
	var tl := UIKit.label(d.get("name", d.id), "Subheading")
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tl)
	h.add_child(UIKit.chip("heart", "%d/%d" % [got, rows.size()], "ChipGold" if got == rows.size() and got > 0 else "Chip", 36))
	v.add_child(h)
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 12)
	var unlocked := Game.is_district_unlocked(d.id)
	for r in rows:
		var found := Game.plushies.has(r.id)
		var cell := UIKit.vbox(2)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var img := TextureRect.new()
		var pth := "res://assets/ui/plush/%s.png" % r.id
		img.texture = load(pth) if ResourceLoader.exists(pth) else null
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		img.custom_minimum_size = Vector2(120, 120)
		if not found:
			img.modulate = Color(0.25, 0.22, 0.3, 0.22 if unlocked else 0.1)
			cell.add_child(img)
		else:
			# found: tap to hold it and give it a squish
			var b := Button.new()
			b.flat = true
			b.custom_minimum_size = Vector2(120, 120)
			b.focus_mode = Control.FOCUS_NONE
			img.set_anchors_preset(Control.PRESET_FULL_RECT)
			img.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(img)
			var rid: String = r.id
			b.pressed.connect(func() -> void: SquishViewer.open(rid, self))
			cell.add_child(b)
		var nl := UIKit.label(str(r.name) if found else "?", "Caption", HORIZONTAL_ALIGNMENT_CENTER, true)
		nl.custom_minimum_size = Vector2(120, 0)
		cell.add_child(nl)
		g.add_child(cell)
	v.add_child(g)
	p.add_child(v)
	return p
