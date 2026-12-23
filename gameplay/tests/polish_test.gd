extends "res://game/main.gd"
## Things the QA pass found once and that must stay fixed. Prints [polish] lines; ends "ALL OK" or "FAILED".
##   godot --headless --path . --fixed-fps 60 res://gameplay/tests/PolishTest.tscn

var _bad: Array = []

func _ready() -> void:
	Game.persist = false
	Game.seen_howto = true
	Game.tutorial_step = 99
	Game.coins = 5000
	super._ready()
	traffic.enabled = false
	traffic.clear_all()
	_run()

func _check(what: String, ok: bool, note := "") -> void:
	print("[polish] ", "ok   " if ok else "BAD  ", what, "  ", note)
	if not ok:
		_bad.append(what)

func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
		await get_tree().process_frame

func _finger(i: int, down: bool, p: Vector2) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.pressed = down
	e.position = get_viewport().get_screen_transform() * p
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _slide(i: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = get_viewport().get_screen_transform() * p
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _mid(c: Control) -> Vector2:
	return c.get_global_rect().get_center()

func _run() -> void:
	await _ticks(40)
	await _fingers()
	await _reverse()
	_saves()
	await _people_first()
	_levels()
	print("[polish] ", "ALL OK" if _bad.is_empty() else "FAILED %s" % str(_bad))
	get_tree().quit(0 if _bad.is_empty() else 1)

func _fingers() -> void:
	var honks := [0]
	Events.player_honked.connect(func(_p): honks[0] += 1)
	_finger(0, true, Vector2(360, 1000))
	await _ticks(30)
	_check("holding drives", player.throttle > 0.5, "%.0f km/h" % player.kmh)
	_finger(1, true, _mid(hud._horn_btn))
	await _ticks(3)
	_finger(1, false, _mid(hud._horn_btn))
	await _ticks(3)
	_check("honk with the other thumb", honks[0] == 1, "%d honks" % honks[0])
	_check("horn let go", not Input.is_action_pressed("horn"))
	_finger(1, true, _mid(hud._menu_btn))
	await _ticks(2)
	_finger(1, false, _mid(hud._menu_btn))
	await _ticks(2)
	_check("Town with the other thumb", get_tree().paused and town_menu_open())
	_finger(0, false, Vector2(360, 1000))
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if n.get("is_open"):
			n.close()
	await _ticks(30)
	# one finger alone must still press once, not twice
	honks[0] = 0
	_finger(0, true, _mid(hud._horn_btn))
	await _ticks(3)
	_finger(0, false, _mid(hud._horn_btn))
	await _ticks(3)
	_check("one finger honks once", honks[0] == 1, "%d honks" % honks[0])

func town_menu_open() -> bool:
	return get_tree().root.find_children("*", "CanvasLayer", true, false).any(func(n): return n.get("is_open") == true)

func _reverse() -> void:
	player.place_at(Transform3D(Basis(Vector3.UP, 0.0), GP.nearest_road(Vector3(200, 0, -168)) + Vector3.UP * 0.2))
	await _ticks(10)
	var y0 := player.rotation.y
	var p0 := player.global_position
	var at := _mid(hud._rev_btn)
	_finger(0, true, at)
	await _ticks(5)
	_slide(0, at + Vector2(-110, 0))
	await _ticks(90)
	var turned := absf(wrapf(player.rotation.y - y0, -PI, PI))
	_check("slide on Back to steer in reverse", player.speed < -1.0 and turned > 0.4, "speed %.1f turned %.2f moved %.1f" % [player.speed, turned, p0.distance_to(player.global_position)])
	_finger(0, false, at)
	await _ticks(30)
	_finger(0, true, Vector2(360, 1000))
	await _ticks(20)
	_finger(1, true, at)
	await _ticks(90)
	_check("Back beats the gas", player.speed < -1.0, "speed %.1f" % player.speed)
	_finger(1, false, at)
	_finger(0, false, Vector2(360, 1000))
	await _ticks(20)
	Game.settings["steer_sensitivity"] = 1.6
	_finger(0, true, Vector2(360, 1000))
	_slide(0, Vector2(410, 1000))
	var hi: float = player._touch_steer
	_finger(0, false, Vector2(410, 1000))
	Game.settings["steer_sensitivity"] = 0.5
	_finger(0, true, Vector2(360, 1000))
	_slide(0, Vector2(410, 1000))
	var lo: float = player._touch_steer
	_finger(0, false, Vector2(410, 1000))
	Game.settings["steer_sensitivity"] = 1.0
	_check("more sensitivity steers more", hi > lo + 0.2, "160%%: %.2f  50%%: %.2f" % [hi, lo])

## Runs against copies in user://polish_test/, never the real save.
func _saves() -> void:
	var keep := {}
	for f in ["save.json", "save.json.bak", "save.bad.json"]:
		if FileAccess.file_exists("user://" + f):
			keep[f] = FileAccess.get_file_as_string("user://" + f)
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + f))
	var c0 := Game.coins
	Game._loaded_ok = false
	Game.persist = true
	Game.coins = 1111
	Game.story_step = 9
	Game.save_game()
	Game.coins = 2222
	Game.save_game()
	var f := FileAccess.open("user://save.json", FileAccess.WRITE)
	f.store_string("{\"coins\": 22")
	f.close()
	Game.coins = 0
	Game.load_game()
	_check("a cut-off save falls back to the last good one", Game.coins == 1111, "coins %d" % Game.coins)
	_check("the damaged save is kept aside", FileAccess.file_exists("user://save.bad.json"))
	_check("the story step survives", Game.story_step == 9, "step %d" % Game.story_step)
	# saves from before chapter 1 was re-ordered hold only a number
	for t in [[3, "c1_pat", 1], [4, "c1_taxi", 0], [10, "c1_taxi", 1], [11, "c1_juniper", 1], [15, "c1_end", 1], [30, "", 1]]:
		f = FileAccess.open("user://save.json", FileAccess.WRITE)
		f.store_string(JSON.stringify({"v": 2, "coins": 5, "story_step": t[0], "story_seen": true, "plushies": null}))
		f.close()
		Game.load_game()
		var id := Game._story_id(Game.story_step)
		_check("old save at step %d" % t[0], (id == t[1] or t[1] == "" and Game.story_step == t[0]) and Game.story_seen == (t[2] == 1), "-> %s seen=%s skip=%d" % [id, Game.story_seen, Game.story_skip.size()])
	for g in ["save.json", "save.json.bak", "save.bad.json"]:
		if FileAccess.file_exists("user://" + g):
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + g))
		if keep.has(g):
			var w := FileAccess.open("user://" + g, FileAccess.WRITE)
			w.store_string(keep[g])
			w.close()
	Game.persist = false
	Game.coins = c0
	Game.level = 1
	Game.story_step = 0
	Game.story_skip = []

## On foot beside a project with a neighbour in reach, the button talks to them; it never spends your coins.
func _people_first() -> void:
	player.place_at(Transform3D(Basis(), Vector3(-35, 0.2, 30)))
	await _ticks(20)
	get_out()
	await _ticks(5)
	walker.global_position = Vector3(-14, 0.3, -36)
	var c0 := Game.coins
	Events.poi_nearby.emit("restoration", "square_bakery")
	await _ticks(3)
	Events.walker_interact_changed.emit("chat", "Say hi")
	await _ticks(3)
	hud._on_interact()
	_check("saying hi costs nothing", Game.coins == c0 and not Game.is_restored("square_bakery"))
	Events.poi_nearby.emit("restoration", "square_bakery")
	await _ticks(3)
	_check("a neighbour keeps the button", hud._interact_btn.text == "Say hi", hud._interact_btn.text)
	Events.walker_interact_changed.emit("", "")
	await _ticks(3)
	_check("then the project gets it back", hud._interact_btn.text.contains("Sunny Bakery"), hud._interact_btn.text)
	_check("no job card on foot", not hud._offer.visible)
	# nobody waits in the road
	var bad := 0
	for e in Game.table("errands"):
		if errands.force_giver(e.id, Vector3.ZERO):
			if not errands._off_road(errands.givers[e.id].pos, 0.6):
				bad += 1
	_check("errand givers stand off the road", bad == 0, "%d of %d on tarmac" % [bad, Game.table("errands").size()])
	# banner titles: one line each, so the count and the tip always sit on the second
	var f: Font = hud._obj_label.get_theme_font("font")
	var room: float = 720.0 - 80.0 - 16.0 - 12.0 - 60.0 - 76.0 - 24.0
	var long := []
	for e in Game.table("errands"):
		if f.get_string_size(str(e.title), HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x > room:
			long.append(e.title)
	_check("errand titles fit on one line", long.is_empty(), str(long))
	_check("confetti fills the screen", hud._confetti.size.x > 500.0, str(hud._confetti.size))

func _levels() -> void:
	var o1 := {}
	var o9 := {}
	for i in 40:
		for k in [[1, o1], [9, o9]]:
			Game.level = k[0]
			var o: Dictionary = jobs._make_offer("parcel")
			if not o.is_empty():
				k[1][i] = float(o.coins) / (35.0 + float(o.distance_m) * 0.12)
	Game.level = 1
	var a: float = o1.values().reduce(func(x, y): return x + y, 0.0) / maxf(o1.size(), 1)
	var b: float = o9.values().reduce(func(x, y): return x + y, 0.0) / maxf(o9.size(), 1)
	_check("pay grows with the town", b > a * 1.25, "x%.2f at level 9" % (b / maxf(a, 0.01)))
