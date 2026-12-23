class_name StoryManager
extends Node
## Story mode: walks you through data/story.json one step at a time (see data/_build/make_story.py for the
## script). Every step is a real job, errand or project in the open town; this only decides what comes
## next, plays the scenes round it, points the arrow and pays the thank-yous. Wander off whenever you
## like: the step waits.
## Progress: Game.story_step (index), Game.story_seen (its opening scene has played), Game.story_count.

signal changed()

var main: Node
var steps: Array = []
var lanterns: TownLanterns
var busy := false                  # a scene or the finale is running
var _tick := 0.8
var _npc: Citizen
var _npc_bubble: Label3D
var _npc_pos := Vector3.ZERO
var _extras: Array = []            # one-line thank-yous waiting for a quiet moment
var _begun := -1
var _quiet := 0.0
var target: Variant = null

static func enabled() -> bool:
	return Game.persist or OS.get_environment("STORY") != ""

func setup(m: Node) -> void:
	main = m
	add_to_group("story")
	steps = (Game.data.get("story", {}) as Dictionary).get("steps", [])
	lanterns = TownLanterns.new()
	lanterns.name = "TownLanterns"
	main.add_child(lanterns)
	lanterns.setup(lantern_count())
	Events.job_completed.connect(func(j: Dictionary, _r: Dictionary) -> void: _count("job", str(j.get("type", ""))))
	Events.errand_completed.connect(func(id: String) -> void: _count("errand", id))
	Events.restoration_completed.connect(func(id: String) -> void: _thank(id))
	Events.mansion_stage_built.connect(func(n: int) -> void: _thank("m%02d" % n))
	Events.on_foot_changed.connect(_back_in_the_car)

## The last errand left you on foot and this step wants another vehicle: swap it as you get back in.
func _back_in_the_car(on: bool) -> void:
	if on or not enabled() or not Game.story_seen or busy or not needs_vehicle(step()):
		return
	await get_tree().create_timer(0.5).timeout
	if not GP.on_foot and needs_vehicle(step()):
		Events.request_switch_vehicle.emit(_vehicle_for(step()))

func _vehicle_for(s: Dictionary) -> String:
	var v := str(s.get("vehicle", ""))
	return v if v != "" and Game.is_vehicle_unlocked(v) else "ladybug"

## In the car, right beside the errand's giver?
func parked_by_giver() -> bool:
	var s := step()
	return s.get("type", "") == "errand" and Game.story_seen and not busy and not GP.on_foot and target is Vector3 \
		and GP.flat_dist(target, main.player.global_position) < 22.0

# ------------------------------------------------------------------ where are we
func step() -> Dictionary:
	return steps[Game.story_step] if Game.story_step >= 0 and Game.story_step < steps.size() else {}

func finished() -> bool:
	return Game.story_step >= steps.size()

func lantern_count() -> int:
	var n := 0
	for i in mini(Game.story_step, steps.size()):
		if steps[i].has("lantern"):
			n += 1
	return n

func _count(type: String, id: String) -> void:
	var s := step()
	if Game.story_seen and s.get("type", "") == type and s.get(type, "") == id:
		Game.story_count += 1
		Game.mark_dirty()

func _thank(id: String) -> void:
	var t: Dictionary = (Game.data.get("story", {}) as Dictionary).get("thanks", {})
	if enabled() and t.has(id) and not busy:
		_extras.append([t[id]])

## Is this step's goal met?
func satisfied(s: Dictionary) -> bool:
	match str(s.type):
		"meet": return _npc_pos != Vector3.ZERO and _near(_npc_pos, 9.0)
		"job", "errand": return Game.story_count >= int(s.get("count", 1))
		"restore": return Game.is_restored(str(s.site))
		"viewpoint": return Game.viewpoints.size() >= int(s.get("count", 1))
		"plush": return Game.plushies.size() >= int(s.get("count", 1))
		"stamps": return Game.collectibles.size() >= int(s.get("count", 1))
		"mansion": return main.mansion != null and _near(main.mansion.front, 24.0)
		"finale": return _near(Vector3.ZERO, 34.0)
	return true

func _near(p: Vector3, r: float) -> bool:
	return GP.flat_dist(GP.actor_pos(main.player), p) < r and (GP.on_foot or main.player.kmh < 32.0)

## Nothing else going on: no job, errand, dialog, cinematic, menu or celebration to talk over.
func _free() -> bool:
	if get_tree().paused or StoryScene.is_open() or CollectReveal.is_busy():
		return false
	if main.jobs and not main.jobs.active.is_empty():
		return false
	if main.errands and not main.errands.active.is_empty():
		return false
	if main.cam and main.cam.is_cinematic():
		return false
	if main.hud and (main.hud._moment_busy or main.hud._dialog.visible):
		return false
	if main.pickups and main.pickups.get("_busy"):
		return false
	return true

# ------------------------------------------------------------------ frame
func _process(delta: float) -> void:
	if not enabled() or main == null or busy:
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.25
	_quiet = _quiet + 0.25 if _free() else 0.0
	if not _extras.is_empty() and _quiet > 1.0:
		busy = true
		await StoryScene.play(self, _extras.pop_front())
		busy = false
		_quiet = 0.0
		return
	var s := step()
	if s.is_empty():
		target = null
		return
	if not Game.story_seen:
		if _quiet >= 0.75:
			_open_step(s)
		return
	if _begun != Game.story_step:
		_begin(s)
	if satisfied(s):
		if _quiet >= 0.75:
			_complete(s)
		return
	_aim(s)

func _open_step(s: Dictionary) -> void:
	busy = true
	var prev: Dictionary = steps[Game.story_step - 1] if Game.story_step > 0 else {}
	if prev.is_empty() or int(prev.chapter) != int(s.chapter):
		await StoryScene.chapter(self, int(s.chapter))
	# an older town may have this fixed already: Walter's page still counts, "please fix it" doesn't
	var done_already: bool = str(s.type) in ["restore", "viewpoint", "plush", "stamps"] and satisfied(s)
	var lines: Array = s.before.filter(func(l): return l[0] == "walter") if done_already else s.before
	if not lines.is_empty():
		await StoryScene.play(self, lines)
	Game.story_seen = true
	Game.story_count = 0
	if s.has("gift_before"):
		_gift(str(s.gift_before))
	_begin(s)
	if s.has("vehicle") and not GP.on_foot and Game.is_vehicle_unlocked(str(s.vehicle)) and str(s.vehicle) != main.player.vehicle_id:
		await get_tree().create_timer(0.6).timeout
		Events.request_switch_vehicle.emit(str(s.vehicle))
	Game.mark_dirty()
	busy = false
	changed.emit()

func _gift(id: String) -> void:
	if not Game.is_vehicle_unlocked(id):
		Game.unlock_vehicle(id)
		Events.big_moment.emit("%s!" % Game.vehicle_row(id).get("name", id), "It's yours. It's waiting in your garage.", "car")

## Set the stage for the current step (also after loading a save, so nothing here may repeat a scene).
func _begin(s: Dictionary) -> void:
	_begun = Game.story_step
	_clear_npc()
	main.jobs.story_type = str(s.get("job", ""))
	main.errands.story_errand = str(s.get("errand", ""))
	if s.has("gift_before") and not Game.is_vehicle_unlocked(str(s.gift_before)):
		Game.unlock_vehicle(str(s.gift_before))
	if s.type == "meet":
		_place_npc(s)
	main.jobs._refresh_t = minf(main.jobs._refresh_t, 0.3)
	main.errands._refill_t = minf(main.errands._refill_t, 0.3)
	_aim(s)
	changed.emit()

func _place_npc(s: Dictionary) -> void:
	var spots: Array = GP.spots(str(s.spot), str(s.district)) if s.has("district") else GP.spots(str(s.spot))
	if spots.is_empty():
		spots = GP.spots(str(s.spot))
	if spots.is_empty():
		_npc_pos = main.player.global_position
		return
	# the one nearest the middle of the district: easy to find, and the same every time
	var c := (TownLayout.DISTRICTS[s.district].rect as Rect2).get_center()
	spots.sort_custom(func(a, b): return Vector2(a.pos.x, a.pos.z).distance_to(c) < Vector2(b.pos.x, b.pos.z).distance_to(c))
	var sp: Dictionary = spots[0]
	_npc_pos = main.errands.pavement_spot(sp)
	var who := StoryScene.cast(str(s.who))
	_npc = Citizen.make(absi(hash(str(who[0]))), 1.0, "", str(who[1]))
	add_child(_npc)
	_npc.global_position = _npc_pos
	_npc.rotation.y = float(sp.get("yaw", 0.0))
	_npc.be_solid()
	_npc_bubble = Label3D.new()
	_npc_bubble.text = "!"
	_npc_bubble.font_size = 190
	_npc_bubble.outline_size = 42
	_npc_bubble.modulate = UIKit.CORAL
	_npc_bubble.outline_modulate = Color.WHITE
	_npc_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_npc_bubble.no_depth_test = true
	_npc_bubble.pixel_size = 0.006
	add_child(_npc_bubble)
	_npc_bubble.global_position = _npc_pos + Vector3.UP * 2.8

func _clear_npc() -> void:
	_npc_pos = Vector3.ZERO
	if _npc and is_instance_valid(_npc):
		var n := _npc
		n.be_solid(false)
		var tw := n.create_tween()
		tw.tween_interval(4.0)
		tw.tween_property(n, "scale", Vector3.ONE * 0.01, 0.4)
		tw.tween_callback(n.queue_free)
	_npc = null
	if _npc_bubble and is_instance_valid(_npc_bubble):
		_npc_bubble.queue_free()
	_npc_bubble = null

func _complete(s: Dictionary) -> void:
	busy = true
	target = null
	changed.emit()
	if _npc and is_instance_valid(_npc):
		var to := GP.actor_pos(main.player) - _npc.global_position
		_npc.rotation.y = atan2(-to.x, -to.z)
		_npc.cheer()
		if _npc_bubble:
			_npc_bubble.visible = false
	if s.type == "mansion":
		await _build_house(int(s.get("stages", 1)))
	if s.type == "finale":
		var f := StoryFinale.new()
		add_child(f)
		await f.run(self)
		f.queue_free()
	await StoryScene.play(self, s.after)
	if s.has("lantern"):
		var n := lantern_count() + 1
		await StoryScene.lantern(self, str(s.lantern), n)
		lanterns.light(n - 1)
	# thank-yous
	if int(s.coins) > 0:
		Game.add_coins(int(s.coins))
		Events.toast.emit("Page ticked off!  +%d coins" % int(s.coins), "check")
	if int(s.xp) > 0:
		Game.add_xp(int(s.xp))
	if s.has("gift"):
		_gift(str(s.gift))
	main.jobs.story_type = ""
	main.errands.story_errand = ""
	_clear_npc()
	Game.story_step += 1
	while not step().is_empty() and Game.story_skip.has(step().id):
		Game.story_step += 1
	Game.story_seen = false
	Game.story_count = 0
	if s.get("chapter_end", false):
		Game.reach_level(int(s.get("level", 1)))        # opens the district the next chapter needs
	Game.mark_dirty()
	Game.save_game()
	_quiet = 0.0
	busy = false
	changed.emit()

## The neighbours turn up and build the next bit of the house, free. If you'd already paid for it
## yourself, they club together and pay you back.
func _build_house(n: int) -> void:
	var want := 0
	for i in Game.story_step + 1:
		want += int(steps[i].get("stages", 0))
	var back := 0
	for k in n:
		var idx := want - n + k                   # stage index this one stands for
		if Game.mansion_stage > idx:
			back += int(Game.table("mansion")[idx].get("cost", 0))
			continue
		Game.gift_mansion_stage()
		await get_tree().create_timer(0.1 if StoryScene.auto else 4.6).timeout
	if back > 0:
		Game.add_coins(back)
		Events.toast.emit("The neighbors chipped in for the house: +%d coins" % back, "home")

# ------------------------------------------------------------------ pointing the way
func _nearest_offer(type := "") -> Variant:
	var best: Variant = null
	var bd := INF
	for o in main.jobs.offers:
		if type != "" and o.type != type:
			continue
		var d := GP.flat_dist(o.pos, GP.actor_pos(main.player))
		if d < bd:
			bd = d
			best = o.pos
	return best

func _aim(s: Dictionary) -> void:
	var t: Variant = null
	match str(s.type):
		"meet": t = _npc_pos
		"job":
			if not needs_vehicle(s):
				t = _nearest_offer(str(s.job))
			elif GP.on_foot:
				t = main.player.global_position          # your car first
		"errand":
			var g: Dictionary = main.errands.givers.get(str(s.errand), {})
			if not g.is_empty():
				t = g.pos
		"restore":
			if Game.can_afford(Game.restoration_cost(str(s.site))):
				for r in main.town.get_restoration_sites():
					if r.id == s.site:
						t = r.pos
			else:
				t = _nearest_offer()
		"viewpoint": t = _nearest_spot("viewpoint", Game.viewpoints)
		"plush": t = _nearest_plush()
		"stamps": t = _nearest_spot("sticker", Game.collectibles)
		"mansion": t = main.mansion.front if main.mansion else null
		"finale": t = Vector3(0, 0, 22)
	if t != target:
		target = t
		changed.emit()

## The street a Squishy is hiding off, not the toy itself: you still get to find it.
func _nearest_plush() -> Variant:
	var best: Variant = null
	var bd := INF
	for id in main.plush.remaining():
		var p: Vector3 = main.plush.spot_of(id)
		var d := GP.flat_dist(p, GP.actor_pos(main.player))
		if d < bd:
			bd = d
			best = GP.nearest_road(p)
	return best if bd > 24.0 else null          # this close, use your ears

func _nearest_spot(kind: String, have: Array) -> Variant:
	var best: Variant = null
	var bd := INF
	for sp in GP.spots(kind):
		if have.has(sp.id) or not Game.is_district_unlocked(str(sp.district)):
			continue
		var d := GP.flat_dist(sp.pos, GP.actor_pos(main.player))
		if d < bd:
			bd = d
			best = sp.pos
	return best

## The story's told, but the town still has bits to mend: the next one, if you fancy it.
func _what_next() -> Array:
	var n := Game.mansion_next()
	if not n.is_empty() and Game.level >= int(n.get("level", 1)):
		return ["Nan's house: %s  (%s coins, in Town)" % [n.name, UIKit.fmt(int(n.cost))], "home", "town"]
	var best := {}
	for r in Game.table("restorations"):
		if not Game.is_restored(r.id) and Game.is_district_unlocked(str(r.district)) and (best.is_empty() or int(r.cost) < int(best.cost)):
			best = r
	if not best.is_empty():
		return ["Restore the %s  (%s coins, in Town)" % [best.name, UIKit.fmt(int(best.cost))], str(best.get("icon", "home")), "town"]
	return []

func needs_vehicle(s: Dictionary) -> bool:
	return not s.is_empty() and s.type == "job" and main.jobs and not main.jobs.roles_allow(str(s.job), VehicleDB.roles(main.player.vehicle_id))

## The HUD card: [text, icon, action]. action: "switch" (tap swaps vehicle) or "" (tap opens the story page).
func card() -> Array:
	var s := step()
	if enabled() and finished() and not busy:
		return _what_next()
	if not enabled() or s.is_empty() or not Game.story_seen or busy:
		return []
	var text := str(s.title)
	var icon: String = {"meet": "user", "job": "package", "errand": "interact-hand", "restore": "home", "viewpoint": "camera",
		"plush": "heart", "stamps": "collection-book", "mansion": "home", "finale": "sparkle"}.get(str(s.type), "quest-scroll")
	match str(s.type):
		"job":
			for j in Game.table("job_types"):
				if j.type == s.job:
					icon = str(j.icon)
			if needs_vehicle(s):
				var v := _vehicle_for(s)
				if GP.on_foot:
					return ["%s.  Get in your car and we'll swap it for the %s" % [text, Game.vehicle_row(v).get("name", v)], "car", ""]
				return ["%s.  Tap to hop in the %s" % [text, Game.vehicle_row(v).get("name", v)], "car", "switch:" + v]
		"restore":
			var cost := Game.restoration_cost(str(s.site))
			if not Game.can_afford(cost):
				text += "  (%s more coins: do a few jobs)" % UIKit.fmt(cost - Game.coins)
				icon = "coin"
			else:
				return [text + "  (%s coins, in Town)" % UIKit.fmt(cost), icon, "town"]
		"plush":
			text += "  (%d / %d).  Get out and listen for a squeak" % [mini(Game.plushies.size(), int(s.count)), int(s.count)]
		"errand":
			if parked_by_giver():
				var g: Dictionary = main.errands.givers.get(str(s.errand), {})
				if not g.is_empty():
					return ["Stop, tap Get out, then talk to %s" % str(g.tpl.giver).get_slice(" the ", 0), "user", ""]
	return [text, icon, ""]
