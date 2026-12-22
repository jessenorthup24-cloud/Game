extends Node
## QA: walk the game through every screen and report UI that runs off screen or out of its box.
##   godot --headless --path . --fixed-fps 30 res://tools/qa/OverflowAudit.tscn   (report only; fixed fps so animations finish)
##   tools/qa/shot.sh res://tools/qa/OverflowAudit.tscn /tmp/oa 900 405x877 (also screenshots; frame per state in the log)
## Checks every visible Control under a CanvasLayer:
##   OFFSCREEN  its rect leaves the viewport sideways (and no clipping parent hides it)
##   WIDER      it is wider than its parent (a long label/button pushing a container out)
##   CLIPPED    a single-line label whose text is wider than the label
##   SQUEEZED   a wrapping label so narrow it breaks into a word per line

const WAIT := 26

var main: Node
var f := 0
var states: Array = []
var si := -1
var wait := 0
var issues := {}
var total := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Game.persist = false
	Game.seen_howto = true
	Game.tutorial_step = 99
	Game.first_run = false
	Game.coins = int(OS.get_environment("COINS")) if OS.get_environment("COINS") != "" else 99999
	Game.level = 14
	Game.xp = 9000
	if OS.get_environment("AUDIT") == "title":
		_title_states()
		return
	main = load("res://game/Main.tscn").instantiate()
	add_child(main)
	states = [
		["hud idle", func() -> void: pass],
		["objective long", func() -> void: Events.objective_changed.emit("Drop Grandma Rosalind and her three suitcases at the Seaside Harbor Lighthouse", "location")],
		["toast long", func() -> void: Events.toast.emit("Parcel Delivery needs a different vehicle, so it went back on the board.", "car")],
		["hint long", func() -> void: Events.hud_hint.emit("Slide your thumb left or right to steer around the fountain", "swipe", 5.0)],
		["big moment", func() -> void: Events.big_moment.emit("Ironworks Quarry is open!", "Cranes, crates and big machines. The town's muscles, ready to get back to work.", "star")],
		["level up", func() -> void: Events.town_level_up.emit(15)],
	]
	for t in main.jobs.TYPES:
		states.append(["offer " + t, _offer_state.bind(t)])
	states.append(["clear offer", func() -> void: Events.job_offer_nearby.emit(null)])
	Game.restorations = []
	for r in Game.table("restorations"):
		states.append(["poi " + str(r.id), func() -> void: Events.poi_nearby.emit("restoration", r.id)])
	states.append(["poi garage", func() -> void: Events.poi_nearby.emit("garage", "home")])
	states.append(["poi none", func() -> void: Events.poi_nearby.emit("", "")])
	states.append(["job done", func() -> void: Events.job_completed.emit({"id": "x", "type": "bus", "title": "Bus Route"}, {"coins": 1234, "xp": 210, "stars": 3, "gold": true})])
	for d in ["harbor", "farms", "works", "airfield"]:
		states.append(["district " + d, func() -> void: Events.district_unlocked.emit(d)])
	states.append(["vehicle unlock", func() -> void: Events.vehicle_unlocked.emit("neon_cycle")])
	states.append(["photo mode", func() -> void: Events.request_photo_mode.emit(true)])
	states.append(["photo off", func() -> void: Events.request_photo_mode.emit(false)])
	for tab in ["town", "garage", "album", "wishes", "settings"]:
		states.append(["menu " + tab, func() -> void: Events.request_open_menu.emit(tab)])
		states.append(["menu " + tab + " (bottom)", func() -> void:
			var pg: ScrollContainer = main.menu._pages[tab]
			pg.scroll_vertical = 100000])
	states.append(["menu notify", func() -> void:
		Events.request_open_menu.emit("garage")
		main.menu.notify("You need 12,345 more coins")])
	states.append(["menu celebrate", func() -> void: main.menu.celebrate(Vector2(360, 700), "Neon Light Cycle is yours!")])
	states.append(["menu close", func() -> void: main.menu.close()])
	for k in 6:
		states.append(["storybook p%d" % k, _book.bind(k)])
	states.append(["storybook close", func() -> void:
		for c in get_tree().root.get_children():
			if c is HowToPlay: c.close()])

## AUDIT=title: the title screen, its update banner and its Settings sheet.
func _title_states() -> void:
	var t: Node = load("res://ui/menu/Title.tscn").instantiate()
	add_child(t)
	states = [
		["title", func() -> void: pass],
		["title update", func() -> void:
			var body := JSON.stringify({"tag_name": "v1.0.99", "assets": [{"name": "Sunnyside.apk", "browser_download_url": "https://example.invalid/a.apk"}]}).to_utf8_buffer()
			t._http = HTTPRequest.new(); t.add_child(t._http)
			t._on_release(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), body)],
		["title settings", func() -> void: t._open_settings()],
		["title settings bottom", func() -> void:
			for pg in t.find_children("*", "ScrollContainer", true, false):
				pg.scroll_vertical = 100000],
	]

func _offer_state(t: String) -> void:
	var o: Dictionary = main.jobs._make_offer(t)
	if o.is_empty():
		o = {"id": "x", "type": t, "title": t, "icon": "location", "coins": 100, "xp": 40, "desc": "", "pos": main.player.global_position}
	Events.job_offer_nearby.emit(o)

func _book(k: int) -> void:
	var h: HowToPlay = null
	for c in get_tree().root.get_children():
		if c is HowToPlay: h = c
	if h == null:
		h = HowToPlay.open(get_tree())
	h._show(k)

func _process(_d: float) -> void:
	f += 1
	# RESIZE=1: like Android, start in a wider window (nav bar showing) and switch to full screen after
	# the UI is built; everything must re-fit the new width.
	if f == 20 and OS.get_environment("RESIZE") != "":
		get_window().size = Vector2i(720, 1560)
		# SCALE=1.08: shrink the canvas so UI is 8% bigger relative to the screen (devices render text a
		# few % wider than this machine; anything that only fits with no slack shows up here)
		if OS.get_environment("SCALE") != "":
			get_tree().root.content_scale_factor = float(OS.get_environment("SCALE"))
		print("[audit] window resized to ", get_window().size, " viewport ", get_viewport().get_visible_rect().size)
	if f < 40:
		return
	wait -= 1
	if wait > 0:
		return
	if si >= 0:
		_scan(states[si][0])
	si += 1
	if si >= states.size():
		print("[audit] DONE: %d issues on %d screens" % [total, states.size()])
		get_tree().quit()
		return
	print("[audit] frame %d: %s" % [f + WAIT - 1, states[si][0]])
	states[si][1].call()
	wait = WAIT

func _scan(state: String) -> void:
	var vp := get_viewport().get_visible_rect().size
	var stack: Array = [get_tree().root]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if not (n is Control):
			continue
		var c: Control = n
		if not c.is_visible_in_tree() or c.get_global_rect().get_area() < 1.0 or _alpha(c) < 0.05:
			continue
		var r := c.get_global_rect()
		var clip := _clipper(c)
		if clip == null and (r.position.x < -2.0 or r.end.x > vp.x + 2.0):
			_report(state, c, "OFFSCREEN x %.0f..%.0f of %.0f" % [r.position.x, r.end.x, vp.x])
		var p := c.get_parent() as Control
		if p and not (p is ScrollContainer) and c.size.x > p.size.x + 2.0 and p.size.x > 0.0:
			_report(state, c, "WIDER %.0f than parent %s %.0f" % [c.size.x, p.name, p.size.x])
		if c is Label:
			var l := c as Label
			var font := l.get_theme_font("font")
			var fs := l.get_theme_font_size("font_size")
			if l.autowrap_mode == TextServer.AUTOWRAP_OFF and not l.clip_text and l.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING:
				var w := font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				if w > l.size.x + 3.0:
					_report(state, c, "CLIPPED text %.0f > label %.0f" % [w, l.size.x])
			elif l.autowrap_mode != TextServer.AUTOWRAP_OFF and l.text.contains(" ") and l.size.x < fs * 4.0:
				_report(state, c, "SQUEEZED wrap width %.0f (%d lines)" % [l.size.x, l.get_line_count()])

func _clipper(c: Control) -> Control:
	var p := c.get_parent()
	while p:
		if p is Control and ((p as Control).clip_contents or p is ScrollContainer):
			return p
		p = p.get_parent()
	return null

func _alpha(c: CanvasItem) -> float:
	var a := 1.0
	var n: Node = c
	while n and n is CanvasItem:
		a *= (n as CanvasItem).modulate.a * (n as CanvasItem).self_modulate.a
		n = n.get_parent()
	return a

func _report(state: String, c: Control, what: String) -> void:
	var key := str(c.get_path()).replace("/root/OverflowAudit/", "") + what.get_slice(" ", 0)
	if issues.has(key):
		return
	issues[key] = true
	total += 1
	var txt := ""
	if "text" in c and str(c.get("text")) != "":
		txt = " '%s'" % str(c.get("text")).left(50)
	print("[audit] %-18s %-11s %s%s  @ %s" % [state, what.get_slice(" ", 0), what.substr(what.find(" ") + 1), txt, str(c.get_path()).replace("/root/OverflowAudit/Main/", "").right(90)])
