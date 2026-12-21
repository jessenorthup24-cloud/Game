extends MenuPage
## Wishes tab: three gentle goals with progress (Agent C). State lives in Game.wishes (autoload/wishes.gd).

func _ready() -> void:
	Events.wish_progress.connect(func(_id: String, _p: int, _g: int) -> void:
		if is_visible_in_tree():
			refresh())

func refresh() -> void:
	clear()
	var intro := UIKit.panel("Inset")
	var ih := UIKit.hbox(14)
	ih.add_child(UIKit.icon_rect("lucky-clover", 80, "color"))
	var il := UIKit.label("Townsfolk make little wishes. Grant them whenever you like. No timers, no rush!", "Body", HORIZONTAL_ALIGNMENT_LEFT, true)
	il.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ih.add_child(il)
	intro.add_child(ih)
	list.add_child(intro)
	var mgr = Game.wishes_mgr
	var ws: Array = mgr.active() if mgr else []
	for w in ws:
		list.add_child(_wish(w))
	var granted := int(Game.wishes.get("granted", 0))
	var foot := UIKit.label("Wishes granted so far: %d" % granted, "Small", HORIZONTAL_ALIGNMENT_CENTER)
	list.add_child(foot)
	stagger()

func _wish(w: Dictionary) -> Control:
	var done: bool = w.get("done", false)
	var p := UIKit.panel("CardDone" if done else "Card")
	var h := UIKit.hbox(18)
	h.add_child(UIKit.icon_rect(w.get("icon", "star"), 96, "color"))
	var v := UIKit.vbox(8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var t := UIKit.label(w.get("text", "A wish"), "Subheading", HORIZONTAL_ALIGNMENT_LEFT, true)
	v.add_child(t)
	var ph := UIKit.hbox(12)
	var bar := ProgressBar.new()
	bar.theme_type_variation = "GoldBar"
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.custom_minimum_size.y = 22
	bar.max_value = float(w.get("goal", 1))
	bar.step = 0.0
	bar.value = float(w.get("progress", 0))
	ph.add_child(bar)
	var goal := float(w.get("goal", 1))
	var prog := float(w.get("progress", 0))
	var txt := "%d / %d" % [floori(prog), int(goal)]
	if w.get("type", "") in ["distance", "drive_vehicle"]:
		txt = "%.1f / %d km" % [prog, int(goal)]
	ph.add_child(UIKit.label(txt, "Small"))
	v.add_child(ph)
	var rh := UIKit.hbox(10)
	rh.add_child(UIKit.chip("coin", "+" + UIKit.fmt(int(w.get("reward", 0)))))
	if done:
		rh.add_child(UIKit.chip("check", "Granted!", "Chip", 36))
	v.add_child(rh)
	h.add_child(v)
	p.add_child(h)
	return p
