extends "res://game/main.gd"
## Plays the whole story start to finish without waiting for driving: checks that every step begins, points
## somewhere sensible (a real job pin, a real giver, a real site), can be completed, and that the ending runs.
##   STORY=1 godot --headless --path . --fixed-fps 60 res://gameplay/tests/StoryTest.tscn    (ends "[story] ALL OK")

var _bad := 0

func _ready() -> void:
	Game.persist = false
	Game.first_run = false
	Game.seen_howto = true
	Game.tutorial_step = 99
	StoryScene.auto = true
	super._ready()
	_play.call_deferred()

func _fail(t: String) -> void:
	_bad += 1
	print("[story] FAIL ", t)

func _until(f: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if f.call():
			return true
		await get_tree().physics_frame
		t += 1.0 / 60.0
	return false

func _play() -> void:
	var n := story.steps.size()
	var guard := 0
	while Game.story_step < n and guard < n + 5:
		guard += 1
		var i := Game.story_step
		var s: Dictionary = story.step()
		if not await _until(func(): return Game.story_seen and not story.busy, 40.0):
			_fail("step %s never opened" % s.id)
			break
		match str(s.type):
			"meet":
				if not await _until(func(): return story.target is Vector3, 6.0):
					_fail("%s: nobody to meet" % s.id)
				_put(story._npc_pos + Vector3(4, 0, 0))
			"job":
				if s.has("vehicle") and not await _until(func(): return player.vehicle_id == str(s.vehicle), 6.0):
					_fail("%s: not in the %s" % [s.id, s.vehicle])
				if story.needs_vehicle(s):
					_fail("%s: current vehicle can't do %s" % [s.id, s.job])
				if not await _until(func(): return story.target is Vector3, 14.0):
					_fail("%s: no %s job on the map" % [s.id, s.job])
				Events.job_completed.emit({"id": "t", "type": s.job, "title": "t"}, {"coins": 0, "xp": 0, "stars": 0})
			"errand":
				if not await _until(func(): return story.target is Vector3, 12.0):
					_fail("%s: giver for %s never appeared" % [s.id, s.errand])
				elif GP.district_at(story.target) != str(Game.find_row("errands", s.errand).district):
					print("[story] note: ", s.errand, " giver stands in ", GP.district_at(story.target))
				Events.errand_completed.emit(s.errand)
				errands._remove_giver(str(s.errand), false)
			"restore":
				if not Game.is_district_unlocked(Game.find_row("restorations", s.site).district):
					_fail("%s: %s is still locked" % [s.id, s.site])
				Game.add_coins(maxi(0, Game.restoration_cost(s.site) - Game.coins))
				if not Game.try_restore(s.site):
					_fail("%s: could not restore" % s.id)
			"viewpoint": Game.find_viewpoint("vp_square_1")
			"plush":
				for p in Game.table("plushies").slice(0, 3):
					Game.find_plush(p.id)
			"mansion":
				_put(mansion.front)
			"finale":
				_put(Vector3(0, 0, 25))
		if not await _until(func(): return Game.story_step > i, 90.0):
			_fail("step %s never finished (free=%s busy=%s ok=%s)" % [s.id, story._free(), story.busy, story.satisfied(s)])
			break
		print("[story] done ", s.id, "  level ", Game.level, "  coins ", Game.coins, "  house ", Game.mansion_stage)
	if story.lantern_count() != 5:
		_fail("%d lanterns lit" % story.lantern_count())
	if Game.mansion_stage != 9:
		_fail("house at stage %d" % Game.mansion_stage)
	await get_tree().create_timer(1.0).timeout
	if not player.input_enabled or get_tree().paused:
		_fail("controls not handed back after the finale")
	print("[story] ", "ALL OK" if _bad == 0 else "FAILED %d" % _bad)
	get_tree().quit()

func _put(p: Vector3) -> void:
	player.place_at(Transform3D(Basis(), p + Vector3.UP * 0.2))
