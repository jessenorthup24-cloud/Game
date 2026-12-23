extends Node
## QA: play through every screen and a spread of places and save one named picture of each.
##   OUT=/tmp/tour tools/qa/tour.sh            (all)      ONLY=map,stamp ...   (just those)
## Compare the pictures by eye; for off-screen / clipped text use OverflowAudit.tscn.

var main: Node
var out := OS.get_environment("OUT")
var only := OS.get_environment("ONLY")

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Game.persist = false
	Game.seen_howto = true
	Game.tutorial_step = 99
	Game.first_run = false
	Game.coins = 4820
	Game.level = 6
	Game.xp = int(Game.xp_for_level(6) + 250) if Game.has_method("xp_for_level") else 9000
	Game.unlocked_vehicles = ["ladybug", "post_van", "scoops"]
	Game.current_vehicle = "ladybug"
	Game.collectibles = ["st_square_1", "st_square_2", "st_square_3", "st_square_4", "st_square_5", "st_square_6", "st_square_7"]
	Game.plushies = ["egg"]
	OS.set_environment("STORY", "1" if only.contains("story") or only.contains("finale") else "")
	Game.story_step = 99 if not only.contains("story") else 17
	Game.restorations = ["square_fountain", "square_bakery", "harbor_lighthouse"]
	DirAccess.make_dir_recursive_absolute(out)
	if _want("title"):
		var t: Node = load("res://ui/menu/Title.tscn").instantiate()
		add_child(t)
		await _frames(60)
		await _shot("title")
		t._open_settings()
		await _frames(30)
		await _shot("title_settings")
		t.queue_free()
		await _frames(2)
	main = load("res://game/Main.tscn").instantiate()
	add_child(main)
	await _frames(50)
	await _shot("start")
	var spots := {
		"square_noon": [Vector3(-35, 0, 30), 0.0, 0.5], "square_dawn": [Vector3(35, 0, 30), 1.57, 0.27],
		"square_dusk": [Vector3(-35, 0, -30), 3.1, 0.73], "square_night": [Vector3(35, 0, -30), 0.0, 0.92],
		"harbor": [Vector3(-35, 0, 148), 3.14, 0.55], "pier": [Vector3(0, 0, 175), 3.14, 0.45],
		"farms": [Vector3(-165, 0, -30), 0.0, 0.5], "farms_west": [Vector3(-225, 0, 10), 1.57, 0.6],
		"works": [Vector3(170, 0, 35), 0.0, 0.5], "works_east": [Vector3(232, 0, 0), 0.0, 0.4],
		"airfield": [Vector3(35, 0, -130), 0.0, 0.5], "airfield_loop": [Vector3(200, 0, -168), 0.0, 0.65]}
	for k in spots:
		if _want(k):
			_goto(spots[k][0], spots[k][1], spots[k][2])
			await _frames(45)
			await _shot(k)
	_goto(Vector3(-35, 0, 30), 0.0, 0.5)
	if _want("drive"):
		main.player.autopilot = func(_d): return {"throttle": 1.0, "steer": 0.0, "brake": false}
		await _frames(50)
		await _shot("drive")
		main.player.autopilot = null
	if _want("crash"):
		# through a garden fence and bushes, a field of crops, a row of cones and a bin
		for run in [["fence", 0.5, 0.0], ["cone", 0.45, 0.0], ["bench", 0.5, 0.0], ["bush", 0.5, 0.0], ["crop", 0.55, 0.0], ["pen", 0.5, 0.0]]:
			var at := Vector3.ZERO
			var dir := Vector3.FORWARD
			var want: String = {"fence": "Vung19_Item_008", "cone": "Vung17_Item_169", "bench": "Vung1_Item_268", "pen": "Vung20_Item_085"}.get(run[0], "")
			if want != "":
				for p in main.town.decor.props:
					if (p.mesh as Mesh).resource_path.contains(want) and main.props._standing(p) and not p.broken:
						at = p.c
						dir = (p.xf as Transform3D).basis.z.normalized()
						break
			elif run[0] == "bush":
				at = main.town.decor.bushes[40].xf.origin
			else:
				at = Vector3(-215, 0, -145)
			if GP.nearest_road(at).distance_to(at - dir * 9.0) > GP.nearest_road(at).distance_to(at + dir * 9.0):
				dir = -dir
			_goto(at - dir * 9.0, atan2(-dir.x, -dir.z), run[1])
			main.player.speed = 12.0
			main.player.planar_vel = dir * 12.0
			main.player.autopilot = func(_d): return {"throttle": 1.0, "steer": 0.0}
			await _frames(22)
			for i in 3:
				await _shot("crash_%s_%d" % [run[0], i])
				await _frames(7)
			main.player.autopilot = null
	if _want("map"):
		var v := MapView.open(main)
		await _frames(5)
		await _shot("map")
		v._tap(v.world_to_screen(v._items[0].pos))
		await _frames(5)
		await _shot("map_card")
		GP.set_waypoint(Vector3(60, 0, 40), "Test")
		v._zoom = 3.0
		v._pan = Vector2(-120, -120)
		await _frames(5)
		await _shot("map_panned")
		v.queue_free()
		await _frames(20)
		await _shot("waypoint")
		GP.set_waypoint(null)
	if _want("stamp"):
		Game.find_collectible("st_square_8")
		for i in 6:
			await _frames(35)
			await _shot("stamp_%d" % i)
		await _frames(60)
	if _want("postcard"):
		Game.find_viewpoint("vp_square_1")
		for i in 5:
			await _frames(30)
			await _shot("postcard_%d" % i)
		await _frames(100)
	if _want("offer"):
		var o: Dictionary = main.jobs._make_offer("parcel")
		Events.job_offer_nearby.emit(o)
		await _frames(25)
		await _shot("offer")
		Events.job_offer_nearby.emit(null)
		await _frames(15)
	if _want("job"):
		Events.job_completed.emit({"id": "x", "type": "bus", "title": "Bus Route"}, {"coins": 234, "xp": 60, "stars": 1, "gold": true, "bonus_coins": 30})
		await _frames(30)
		await _shot("job_done")
		await _frames(100)
	if _want("menu"):
		for tab in ["town", "garage", "album", "wishes", "settings"]:
			Events.request_open_menu.emit(tab)
			await _frames(35)
			await _shot("menu_" + tab)
			main.menu._pages[tab].scroll_vertical = 100000
			await _frames(8)
			await _shot("menu_" + tab + "_end")
		for m in ["plushies", "postcards"]:
			Events.request_open_menu.emit("album")
			main.menu._pages["album"].mode = m
			main.menu._pages["album"].refresh()
			await _frames(30)
			await _shot("album_" + m)
		main.menu.close()
		await _frames(20)
	if _want("squish"):
		var s := SquishViewer.open("egg", self)
		await _frames(25)
		await _shot("squish")
		s.queue_free()
	if _want("book"):
		var h := HowToPlay.open(get_tree())
		for k in h._pages.size():
			h._show(k)
			await _frames(16)
			await _shot("book_%d" % k)
		h.close()
		await _frames(20)
	if _want("spots"):
		var by := {}
		for k in main.town.spots:
			for sp in main.town.spots[k]:
				if sp.district == "airfield":
					by[k] = by.get(k, 0) + 1
		print("[tour] airfield spots ", by)
	if _want("story"):
		_goto(Vector3(0, 0, 24), 0.0, 0.5)
		Game.story_step = 17
		StoryScene.chapter(self, 2)
		await _frames(45)
		await _shot("story_chapter")
		await _frames(110)
		for sc in [["mo", "That's Walter's car. That's Walter's car! And you've got his... no, you've got better eyebrows. Hello!"], ["nan", "There you are! Let me look at you. You've got jam on your chin and grease on your sleeve. Oh, you ARE his."],
				["gerald", "Hhhhuuurrrr... excuse me. Sorry. Could we stop for a second? Only you've got me right in the monologue."], ["jo", "Seaweed zombies on the slipway! And one of 'em's doing... jazz hands? Is that a threat? It FEELS like a threat."],
				["walter", "I could have mended those lanterns in a week. But a finished list is only paper. An unfinished one is a reason to knock on a door."]]:
			StoryScene.play(self, [sc])
			await _frames(130)
			await _shot("story_" + str(sc[0]))
			for n in get_tree().root.get_children():
				if n is StoryScene:
					n._tap()
			await _frames(3)
			for n in get_tree().root.get_children():
				if n is StoryScene:
					n._tap()
			await _frames(16)
		StoryScene.lantern(self, "blue", 2)
		await _frames(50)
		await _shot("story_lantern")
		await _frames(140)
		Game.story_seen = true
		await _frames(30)
		await _shot("story_hud")
		main.story.lanterns.light(0)
		main.story.lanterns.light(1)
		main.town.set_time_of_day(0.9)
		main.cam.focus_on(Vector3(0, 2, 0), 60.0, 40.0, 32.0)
		await _frames(60)
		await _shot("story_plaza")
		main.cam.focus_on(null, 0.0)
		Events.request_open_menu.emit("story")
		await _frames(35)
		await _shot("menu_story")
		main.menu.close()
		await _frames(20)
	if _want("finale"):
		_goto(Vector3(0, 0, 26), 0.0, 0.7)
		Game.story_step = 65
		var fin := StoryFinale.new()
		main.story.add_child(fin)
		fin.run(main.story)
		for i in 26:
			await _frames(40)
			if i % 3 == 0:
				await _shot("finale_%02d" % i)
			for n in get_tree().root.get_children():
				if n is StoryScene:
					n._tap()
	if _want("polish"):
		main.player.place_at(Transform3D(Basis(Vector3.UP, 0), Vector3(-35, 0.2, 30)))
		await _frames(60)
		GP.set_waypoint(Vector3(35, 0, -78), "the shops")          # road guide without a job
		main.player.autopilot = func(_d): return {"throttle": 0.7, "steer": 0.0, "brake": false}
		await _frames(50)
		await _shot("p_guide")
		GP.set_waypoint(null, "")
		main.player.autopilot = func(_d): return {"throttle": 0.0, "steer": 0.0, "brake": false}
		await _frames(30)
		for t in ["parcel", "fire", "cruise"]:
			main.jobs.force_types = [t]
			for o in main.jobs.offers.duplicate():
				main.jobs._remove_offer(o.id)
			var o: Dictionary = main.jobs._make_offer(t)
			if o.is_empty():
				continue
			main.jobs._add_offer(o)
			main.player.place_at(Transform3D(Basis(Vector3.UP, 0), GP.nearest_road(o.pos) + Vector3.UP * 0.2))
			main.cam.set_target(main.player, true)
			await _frames(40)
			await _shot("p_offer_" + t)
			main.jobs.accept(o.id)
			await _frames(70)
			await _shot("p_job_" + t)
			main.jobs.active.bumps = 3 if t == "parcel" else 0
			main.jobs._finish()
			await _frames(35)
			await _shot("p_done_" + t)
			await _frames(110)
		main.jobs.force_types = []
		Game.add_xp(Game.xp_for_level(Game.level + 1) - Game.xp)
		await _frames(40)
		await _shot("p_level")
		await _frames(130)
	if _want("polish2"):
		main.player.place_at(Transform3D(Basis(Vector3.UP, 0), Vector3(-35, 0.2, 30)))
		main.player.autopilot = func(_d): return {"throttle": 0.0, "steer": 0.0, "brake": false}
		await _frames(30)
		main.get_out()
		for id in (OS.get_environment("ERRANDS").split(",") if OS.get_environment("ERRANDS") != "" else ["stock_shop", "post_sort", "square_firewood", "hen_roundup", "defend_square"]):
			if not main.errands.active.is_empty():
				main.errands.give_up()
				await _frames(20)
			main.errands.force_giver(id, main.walker.global_position)
			main.walker.global_position = main.errands.givers[id].pos + Vector3(1.4, 0.3, 1.0)
			await _frames(40)
			await _shot("p_talk_" + id)
			main.errands._start(id)
			await _frames(70 if id != "defend_square" else 260)
			await _shot("p_do_" + id)
		main.errands.give_up()
		await _frames(30)
		var hello: Dictionary = {}
		for k in 40:
			await _frames(10)
			if not main.peds.beans.is_empty():
				hello = main.peds.beans[0]
				break
		if not hello.is_empty():
			main.walker.global_position = hello.node.global_position + Vector3(1.4, 0.3, 0)
			await _frames(20)
			main.errands._chat(hello)
			await _frames(25)
			await _shot("p_chat")
		main.get_in()
		for tab in ["town", "garage", "settings"]:
			Events.request_open_menu.emit(tab)
			await _frames(40)
			await _shot("p_menu_" + tab)
			if tab == "town":
				main.menu._page("town")._say("You need 300 more coins. A few more jobs!")
				await _frames(20)
				await _shot("p_menu_say")
			if tab == "garage":
				main.menu._page("garage").mode = "shop"
				main.menu._page("garage").refresh()
				await _frames(20)
				await _shot("p_menu_showroom")
		main.menu.close()
		await _frames(20)
	if _want("walk"):
		# the walking camera: open lawn, by a shop, behind a house, under trees; ahead, sideways, back
		main.town.set_time_of_day(0.45)
		main.get_out()
		var at := {"lawn": Vector3(-30, 0.3, 0), "shop": Vector3(-49, 0.3, 27), "shop_front": Vector3(37, 0.3, -42), "house": main.town.spots.house[3].pos + Vector3(0, 0.3, 0), "harbor": Vector3(64, 0.3, 142)}
		for k in at:
			main.walker.global_position = at[k]
			for q in 4:
				main.cam.yaw = q * PI * 0.5
				main.walker.rotation.y = main.cam.yaw
				await _frames(35)
				await _shot("walk_%s_%d" % [k, q])
		main.walker.global_position = at.lawn
	if _want("foot"):
		main.get_out()
		await _frames(60)
		await _shot("foot")
		main.walker.autopilot = func(_d): return Vector2(0.6, 1.0)
		await _frames(45)
		await _shot("foot_run")
		main.walker.autopilot = Callable()
		for id in ["stock_shop", "square_firewood", "defend_square"]:
			if main.errands.force_giver(id, main.walker.global_position):
				main.walker.global_position = main.errands.givers[id].pos + Vector3(1.6, 0.3, 0)
				await _frames(50)
				await _shot("giver_" + id)
				if id == "defend_square":
					Events.request_walker_interact.emit()
					await _frames(20)
					await _shot("dialog")
					main.hud._dialog_pick(0)
					await _frames(260)
					await _shot("defend")
	print("[tour] done")
	get_tree().quit()

func _want(k: String) -> bool:
	return only == "" or only.split(",").has(k)

func _goto(p: Vector3, yaw: float, tod: float) -> void:
	main.town.set_time_of_day(tod)
	main.player.place_at(Transform3D(Basis(Vector3.UP, yaw), p + Vector3.UP * 0.2))
	main.cam.yaw = yaw
	main.cam.set_target(main.player, true)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(id: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, id])
	print("[tour] ", id)
