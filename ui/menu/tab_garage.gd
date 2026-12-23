extends MenuPage
## Garage tab: owned vehicles, showroom and sticker-reward specials (Agent C).
## Thumbnails: res://assets/vehicles/thumbs/<model>.png (or <id>.png); falls back to a car tile.

var mode := "mine"
const STAT_ICONS := [["top_speed_kmh", "speedometer", 80.0], ["accel", "lightning", 1.0], ["handling", "sensitivity", 1.0]]

func refresh() -> void:
	clear()
	var vs := Game.table("vehicles")
	if vs.is_empty():
		list.add_child(UIKit.label("The garage doors are stuck... vehicles arrive soon!", "Body", HORIZONTAL_ALIGNMENT_CENTER, true))
		return
	var owned := vs.filter(func(v): return Game.is_vehicle_unlocked(v.id))
	var shop := vs.filter(func(v): return not Game.is_vehicle_unlocked(v.id) and not v.get("special", false))
	var special := vs.filter(func(v): return not Game.is_vehicle_unlocked(v.id) and v.get("special", false))
	shop.sort_custom(func(a, b): return [int(a.get("unlock_level", 1)), int(a.get("price", 0))] < [int(b.get("unlock_level", 1)), int(b.get("price", 0))])
	list.add_child(_switcher())
	if mode == "mine":
		owned.sort_custom(func(a, b): return a.id == Game.current_vehicle and b.id != Game.current_vehicle)
		list.add_child(section("Your Garage", "%d of %d vehicles collected" % [owned.size(), vs.size()]))
		list.add_child(_grid(owned))
		stagger()
		return
	if shop.size() > 0:
		list.add_child(section("Showroom", "New rides unlock as the town grows."))
		list.add_child(_grid(shop))
	if special.size() > 0:
		list.add_child(section("Stamp Rewards", "Fill a district's stamp page to win these."))
		list.add_child(_grid(special))
	stagger()

func _switcher() -> Control:
	var h := UIKit.hbox(12)
	for m in [["mine", "My rides", "car"], ["shop", "Showroom", "store-front"]]:
		var b := UIKit.button(m[1], "PrimaryButton" if mode == m[0] else "SoftButton", m[2], 92)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.click_sound = "tap"
		b.add_theme_constant_override("icon_max_width", 34)
		b.add_theme_font_size_override("font_size", 30)
		b.pressed.connect(func() -> void:
			mode = m[0]
			refresh())
		h.add_child(b)
	return h

func _grid(rows: Array) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 18)
	g.add_theme_constant_override("v_separation", 18)
	for v in rows:
		g.add_child(_card(v))
	return g

static func thumb_for(v: Dictionary) -> Texture2D:
	for key in [v.get("thumb", ""), "res://assets/vehicles/thumbs/%s.png" % v.get("model", ""), "res://assets/vehicles/thumbs/%s.png" % v.get("id", "")]:
		if key != "" and ResourceLoader.exists(key):
			return load(key)
	return null

func _card(v: Dictionary) -> Control:
	var owned := Game.is_vehicle_unlocked(v.id)
	var current: bool = v.id == Game.current_vehicle
	var lvl_ok := Game.level >= int(v.get("unlock_level", 1))
	var special: bool = v.get("special", false)
	var p := UIKit.panel("CardDone" if current else ("Card" if owned or lvl_ok else "CardLocked"))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := UIKit.vbox(10)
	# thumbnail
	var th := Control.new()
	th.custom_minimum_size = Vector2(0, 190)
	var bg := PanelContainer.new()
	var bgs := StyleBoxFlat.new()
	bgs.bg_color = Color(UIKit.SKY, 0.35) if owned else Color(UIKit.INK, 0.06)
	bgs.set_corner_radius_all(22)
	bgs.anti_aliasing = true
	bg.add_theme_stylebox_override("panel", bgs)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	th.add_child(bg)
	var tex := thumb_for(v)
	var tr := TextureRect.new()
	tr.texture = tex if tex else UIKit.icon("car", "glyph")
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.offset_left = 6
	tr.offset_right = -6
	tr.offset_top = 6
	tr.offset_bottom = -6
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not owned and (not lvl_ok or special):
		tr.modulate = Color(0.18, 0.2, 0.28, 0.55)
	th.add_child(tr)
	if not owned and (not lvl_ok or special):
		var lk := UIKit.icon_rect("lock", 56, "solid", Color.WHITE)
		lk.set_anchors_preset(Control.PRESET_CENTER)
		lk.position = Vector2(-28, -28)
		th.add_child(lk)
	if current:
		var badge := UIKit.chip("check", "Driving", "Chip", 30)
		badge.position = Vector2(8, 8)
		th.add_child(badge)
	col.add_child(th)
	var name := UIKit.label(v.get("name", v.id), "Subheading", HORIZONTAL_ALIGNMENT_LEFT, true)
	name.add_theme_font_size_override("font_size", 32)
	name.custom_minimum_size.y = 40
	col.add_child(name)
	# what jobs it does
	var jr := UIKit.hbox(6)
	for jt in _job_types_for(v):
		var ji := UIKit.icon_rect(jt.icon, 40, "solid", UIKit.INK.lerp(UIKit.CREAM, 0.2))
		jr.add_child(ji)
	if jr.get_child_count() == 0:
		var fl := UIKit.label("Just for fun", "Caption")
		jr.add_child(fl)
	col.add_child(jr)
	# stats
	var stats: Dictionary = v.get("stats", {})
	for s in STAT_ICONS:
		var sh := UIKit.hbox(8)
		sh.add_child(UIKit.icon_rect(s[1], 34, "glyph"))
		var bar := ProgressBar.new()
		bar.theme_type_variation = "CoralBar"
		bar.custom_minimum_size = Vector2(0, 14)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.max_value = 1.0
		bar.step = 0.0
		bar.value = clampf(float(stats.get(s[0], 0.5 * s[2])) / s[2], 0.08, 1.0)
		sh.add_child(bar)
		col.add_child(sh)
	# action
	var b: Button
	if current:
		b = UIKit.button("Driving", "SoftButton", "", 96)
		b.disabled = true
	elif owned:
		b = UIKit.button("Drive", "TealButton", "", 96)
		b.click_sound = "confirm"
		b.pressed.connect(_on_drive.bind(v.id))
	elif special:
		b = UIKit.button("Stamp prize", "SoftButton", "collection-book", 96)
		b.add_theme_font_size_override("font_size", 28)
		b.pressed.connect(func() -> void:
			if menu:
				menu.show_tab("album"))
	elif not lvl_ok:
		b = UIKit.button("Town Lv %d" % int(v.get("unlock_level", 1)), "SoftButton", "lock", 96)
		b.disabled = true
	else:
		var price := int(v.get("price", 0))
		var afford := Game.can_afford(price)
		b = UIKit.button(UIKit.fmt(price), "GoldButton" if afford else "SoftButton", "coin", 96)
		b.click_sound = "" if afford else "error"
		b.pressed.connect(_on_buy.bind(v.id, b, p))
	b.add_theme_constant_override("icon_max_width", 40)
	col.add_child(b)
	p.add_child(col)
	return p

func _job_types_for(v: Dictionary) -> Array:
	var roles: Array = v.get("roles", [])
	var out := []
	for jt in Game.table("job_types"):
		for r in jt.get("roles", []):
			if roles.has(r):
				out.append(jt)
				break
	return out.slice(0, 5)

func _on_drive(id: String) -> void:
	if menu and menu.has_method("close_then"):
		menu.close_then(func() -> void: Events.request_switch_vehicle.emit(id))
	else:
		Events.request_switch_vehicle.emit(id)

func _on_buy(id: String, b: Button, card: Control) -> void:
	var v := Game.vehicle_row(id)
	if not Game.can_afford(int(v.get("price", 0))):
		Events.toast.emit("Not enough coins yet. Keep driving!", "coin")
		if menu and menu.has_method("notify"):
			menu.notify("You need %s more coins" % UIKit.fmt(int(v.get("price", 0)) - Game.coins))
		return
	if Game.buy_vehicle(id):
		UIKit.play("purchase")
		Game.vibrate(50, 0.6)
		if menu and menu.has_method("celebrate"):
			menu.celebrate(card.get_global_rect().get_center(), "%s is yours!" % v.get("name", "Vehicle"))
		await get_tree().create_timer(0.5).timeout
		refresh()
