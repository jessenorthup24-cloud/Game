extends Node
## Persistent game state + economy. OWNER: Agent C (UI/Meta) after scaffold.
## Other agents: read state and call the public methods; never write fields directly.
##
## Data files (res://data/, owned by Agent C):
##   districts.json     [{id, name, unlock_level, color, description}]
##   restorations.json  [{id, district, name, description, cost, xp, icon, unlocks:[...]}]
##   vehicles.json      [{id, model, name, category, price, unlock_level, jobs:[...], stats:{...}}]
##   progression.json   {xp_per_level:[...]}  (cumulative XP thresholds)
##   collectibles.json  [{id, district, set, icon, name}]
##   viewpoints.json    [{id, district, name}]
##   job_types.json     [{type, name, icon, roles:[...], verb, noun}]   (UI names/icons for B's job types)
##   wishes.json        [{type, text, goal:[min,max], reward, icon, ...}] (wish templates; see autoload/wishes.gd)
##
## Added by Agent C (stable, call freely):
##   Game.add_stat(key, amount)          # stats counters (B: call for anything you want counted); read by wishes and the album
##   Game.set_setting(key, value)        # persists + emits Events.settings_changed
##   Game.try_restore(id) -> bool        # spend coins + complete_restoration (UI uses this)
##   Game.buy_vehicle(id) -> bool        # spend coins + unlock_vehicle
##   Game.vehicle_row(id) / Game.current_vehicle_row() -> Dictionary
##   Game.add_photo(path)                # postcard photo saved by B (or emit Events.photo_taken(path))
##   Game.vibrate(ms := 25)              # haptic tick if enabled in settings
##   Game.max_level() -> int ; Game.level_unlocks(lv) -> Dictionary {districts:[], vehicles:[]}
##   Stickers: find_collectible(id) pays +STICKER_COINS and grants the district set reward when all 8 are found.
##   Viewpoints: find_viewpoint(id) pays VIEWPOINT_COINS / VIEWPOINT_XP. B should NOT pay these itself.

const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 2      # v2: XP curve x2.2 (saves from v1 have their XP scaled to keep the same level progress); mansion

var coins: int = 150
var xp: int = 0
var level: int = 1
var current_vehicle: String = ""
var unlocked_vehicles: Array = []
var restorations: Array = []          # completed project ids
var collectibles: Array = []          # found sticker ids
var viewpoints: Array = []            # found viewpoint ids
var plushies: Array = []              # found plush toy ids (PlushHunt)
var photos: Array = []                # user:// paths of postcard photos
var wishes: Dictionary = {}           # wish_id -> progress (Agent C defines)
var stats: Dictionary = {"jobs": 0, "distance_m": 0.0, "play_seconds": 0.0, "honks": 0}
var settings: Dictionary = {"music": 0.7, "sfx": 0.9, "haptics": true, "quality": "high", "steer_sensitivity": 1.0}
var first_run: bool = true
var seen_howto: bool = false
var mansion_stage: int = 0            # paid mansion stages built (0..14); the dirt lot is always there          # "How Sunnyside works" storybook shown (ui/components/how_to_play.gd)

var story_step: int = 0               # index into data/story.json steps (StoryManager)
var story_seen: bool = false          # the current step's opening scene has played
var story_count: int = 0              # progress on the current step's job / errand goal

var data: Dictionary = {}             # loaded json tables keyed by file stem
var tutorial_step: int = 0            # first-run hint progress (HUD)

const STICKER_COINS := 25
const STICKER_XP := 10
const VIEWPOINT_COINS := 60
const VIEWPOINT_XP := 30

var wishes_mgr: Node = null
var persist := true                   # tests set false so they never touch the real save

var _save_timer: float = 0.0
var _dirty := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_data()
	load_game()
	_ensure_starter()
	Events.drive_distance.connect(func(m: float) -> void: add_stat("distance_m", m))
	Events.player_honked.connect(func(_p: Vector3) -> void: add_stat("honks", 1))
	Events.job_completed.connect(func(_j: Dictionary, _r: Dictionary) -> void: add_stat("jobs", 1))
	Events.photo_taken.connect(add_photo)
	Events.settings_changed.connect(apply_quality)
	apply_quality.call_deferred()
	var W = load("res://autoload/wishes.gd")
	if W:
		wishes_mgr = W.new()
		wishes_mgr.name = "Wishes"
		add_child(wishes_mgr)

func _ensure_starter() -> void:
	var valid := []
	for v in unlocked_vehicles:
		if not find_row("vehicles", v).is_empty() or table("vehicles").is_empty():
			valid.append(v)
	unlocked_vehicles = valid
	if unlocked_vehicles.is_empty():
		var starter := get_starter_vehicle_id()
		if starter != "":
			unlocked_vehicles.append(starter)
			current_vehicle = starter
	if current_vehicle == "" or not unlocked_vehicles.has(current_vehicle):
		current_vehicle = unlocked_vehicles[0] if unlocked_vehicles.size() > 0 else ""

func _process(delta: float) -> void:
	if not get_tree().paused:
		stats.play_seconds += delta
	_save_timer += delta
	if _dirty and _save_timer > 3.0:
		save_game()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		save_game()

# ---------------- data ----------------
func _load_data() -> void:
	var dir := DirAccess.open("res://data")
	if dir == null:
		return
	for f in dir.get_files():
		if f.ends_with(".json"):
			var txt := FileAccess.get_file_as_string("res://data/" + f)
			var parsed = JSON.parse_string(txt)
			if parsed != null:
				data[f.get_basename()] = parsed
			else:
				push_error("Bad JSON: " + f)

func table(name: String) -> Array:
	var t = data.get(name, [])
	return t if t is Array else []

func find_row(table_name: String, id: String) -> Dictionary:
	for row in table(table_name):
		if row.get("id", "") == id:
			return row
	return {}

func get_starter_vehicle_id() -> String:
	for v in table("vehicles"):
		if v.get("starter", false):
			return v.id
	var vs := table("vehicles")
	return vs[0].id if vs.size() > 0 else ""

# ---------------- economy ----------------
func add_coins(amount: int) -> void:
	coins += amount
	Events.coins_changed.emit(coins, amount)
	mark_dirty()

func can_afford(amount: int) -> bool:
	return coins >= amount

func spend_coins(amount: int) -> bool:
	if coins < amount:
		return false
	coins -= amount
	Events.coins_changed.emit(coins, -amount)
	mark_dirty()
	return true

func _thresholds() -> Array:
	var p = data.get("progression", {})
	if p is Dictionary and p.has("xp_per_level"):
		return p.xp_per_level
	var out := [0]
	for i in range(1, 40):
		out.append(int(out[-1] + 100 + 45 * pow(i, 1.3)))
	return out

func xp_for_level(lv: int) -> int:
	var t := _thresholds()
	return t[clampi(lv - 1, 0, t.size() - 1)]

func level_progress() -> float:
	var a := xp_for_level(level)
	var b := xp_for_level(level + 1)
	return 1.0 if b <= a else clampf(float(xp - a) / float(b - a), 0.0, 1.0)

func max_level() -> int:
	return _thresholds().size()

func add_xp(amount: int) -> void:
	xp += amount
	var t := _thresholds()
	while level < t.size() and xp >= t[level]:
		level += 1
		Events.town_level_up.emit(level)
		for d in table("districts"):
			if int(d.get("unlock_level", 1)) == level:
				Events.district_unlocked.emit(d.id)
	Events.xp_changed.emit(xp, level, level_progress())
	mark_dirty()

func level_unlocks(lv: int) -> Dictionary:
	var out := {"districts": [], "vehicles": []}
	for d in table("districts"):
		if int(d.get("unlock_level", 1)) == lv and lv > 1:
			out.districts.append(d.id)
	for v in table("vehicles"):
		if int(v.get("unlock_level", 1)) == lv and lv > 1 and not v.get("special", false):
			out.vehicles.append(v.id)
	return out

func add_stat(key: String, amount: float = 1.0) -> void:
	stats[key] = float(stats.get(key, 0.0)) + amount
	mark_dirty()

func set_setting(key: String, value: Variant) -> void:
	settings[key] = value
	Events.settings_changed.emit()
	mark_dirty()

## Global render quality: "high" = native res, 2x MSAA, 60 fps; "low" (battery saver) = 75% 3D scale, no MSAA, 30 fps.
## World/gameplay may additionally read Game.settings.quality to trim particles/traffic.
func apply_quality() -> void:
	var low: bool = settings.get("quality", "high") == "low"
	var vp := get_tree().root
	vp.scaling_3d_scale = 0.75 if low else 1.0
	vp.msaa_3d = Viewport.MSAA_DISABLED if low else Viewport.MSAA_2X
	Engine.max_fps = 30 if low else 60

func vibrate(ms := 25, amp := 0.5) -> void:
	if settings.get("haptics", true) and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms, amp)

func add_photo(path: String) -> void:
	if path != "" and not photos.has(path):
		photos.append(path)
		mark_dirty()

func is_district_unlocked(id: String) -> bool:
	var d := find_row("districts", id)
	return d.is_empty() or level >= int(d.get("unlock_level", 1))

# ---------------- vehicles ----------------
func is_vehicle_unlocked(id: String) -> bool:
	return unlocked_vehicles.has(id)

func unlock_vehicle(id: String) -> void:
	if not unlocked_vehicles.has(id):
		unlocked_vehicles.append(id)
		Events.vehicle_unlocked.emit(id)
		mark_dirty()

func vehicle_row(id: String) -> Dictionary:
	return find_row("vehicles", id)

func current_vehicle_row() -> Dictionary:
	return find_row("vehicles", current_vehicle)

func buy_vehicle(id: String) -> bool:
	if is_vehicle_unlocked(id):
		return true
	var row := vehicle_row(id)
	if row.is_empty() or row.get("special", false) or level < int(row.get("unlock_level", 1)):
		return false
	if not spend_coins(int(row.get("price", 0))):
		return false
	unlock_vehicle(id)
	return true

func select_vehicle(id: String) -> void:
	if is_vehicle_unlocked(id) and id != current_vehicle:
		current_vehicle = id
		Events.vehicle_selected.emit(id)
		mark_dirty()

# ---------------- restoration / collectibles ----------------
func is_restored(id: String) -> bool:
	return restorations.has(id)

func restoration_cost(id: String) -> int:
	return int(find_row("restorations", id).get("cost", 0))

func try_restore(id: String) -> bool:
	if restorations.has(id):
		return false
	var row := find_row("restorations", id)
	if row.is_empty() or not is_district_unlocked(row.get("district", "square")):
		return false
	if not spend_coins(int(row.get("cost", 0))):
		return false
	complete_restoration(id)
	return true

func complete_restoration(id: String) -> void:
	if restorations.has(id):
		return
	restorations.append(id)
	var row := find_row("restorations", id)
	Events.restoration_completed.emit(id)
	if row.has("xp"):
		add_xp(int(row.xp))
	mark_dirty()

func find_collectible(id: String) -> void:
	if collectibles.has(id):
		return
	collectibles.append(id)
	Events.collectible_found.emit(id)
	add_coins(STICKER_COINS)
	add_xp(STICKER_XP)
	var row := find_row("collectibles", id)
	var set_id: String = row.get("set", row.get("district", ""))
	if set_id != "" and set_complete(set_id):
		_grant_set_reward(set_id)
	mark_dirty()

## A plush toy found somewhere in town: a few coins, and every tenth one is a little celebration.
const PLUSH_COINS := 25
const PLUSH_MILESTONE_COINS := 400
func find_plush(id: String) -> void:
	if plushies.has(id):
		return
	plushies.append(id)
	add_coins(PLUSH_COINS)
	add_xp(10)
	Events.plush_found.emit(id)
	var n := plushies.size()
	var total := table("plushies").size()
	if n == total:
		add_coins(PLUSH_MILESTONE_COINS * 3)
		Events.big_moment.emit("Every Squishy found!", "All %d friends are home. +%d coins" % [total, PLUSH_MILESTONE_COINS * 3], "heart")
	elif n % 10 == 0:
		add_coins(PLUSH_MILESTONE_COINS)
		Events.big_moment.emit("%d Squishies found!" % n, "+%d coins. %d still hiding around town." % [PLUSH_MILESTONE_COINS, total - n], "heart")
	mark_dirty()

func set_count(set_id: String) -> Vector2i:
	var total := 0
	var got := 0
	for c in table("collectibles"):
		if c.get("set", c.get("district", "")) == set_id:
			total += 1
			if collectibles.has(c.id):
				got += 1
	return Vector2i(got, total)

func set_complete(set_id: String) -> bool:
	var c := set_count(set_id)
	return c.y > 0 and c.x >= c.y

func _grant_set_reward(set_id: String) -> void:
	var d := find_row("districts", set_id)
	var coins_bonus := int(d.get("sticker_reward_coins", 500))
	var veh: String = d.get("sticker_reward_vehicle", "")
	add_coins(coins_bonus)
	var sub := "+%d coins" % coins_bonus
	if veh != "" and not find_row("vehicles", veh).is_empty():
		unlock_vehicle(veh)
		sub += "  -  %s joins your garage!" % find_row("vehicles", veh).get("name", veh)
	Events.big_moment.emit("%s stamp page complete!" % d.get("name", set_id.capitalize()), sub, "collection-book")

func find_viewpoint(id: String) -> void:
	if viewpoints.has(id):
		return
	viewpoints.append(id)
	Events.viewpoint_found.emit(id)
	add_coins(VIEWPOINT_COINS)
	add_xp(VIEWPOINT_XP)
	mark_dirty()

# ---------------- save / load ----------------
func mark_dirty() -> void:
	_dirty = true

func save_game() -> void:
	if not persist:
		return
	var d := {
		"v": SAVE_VERSION, "coins": coins, "xp": xp, "level": level,
		"current_vehicle": current_vehicle, "unlocked_vehicles": unlocked_vehicles,
		"restorations": restorations, "collectibles": collectibles, "viewpoints": viewpoints,
		"photos": photos, "wishes": wishes, "stats": stats, "settings": settings,
		"first_run": first_run, "tutorial_step": tutorial_step, "seen_howto": seen_howto,
		"mansion_stage": mansion_stage, "plushies": plushies,
		"story_step": story_step, "story_seen": story_seen, "story_count": story_count,
	}
	var f := FileAccess.open(SAVE_PATH + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(d))
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE_PATH + ".tmp"), ProjectSettings.globalize_path(SAVE_PATH))
	_dirty = false
	_save_timer = 0.0

func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not d is Dictionary:
		return
	coins = int(d.get("coins", coins)); xp = int(d.get("xp", 0)); level = int(d.get("level", 1))
	current_vehicle = d.get("current_vehicle", ""); unlocked_vehicles = d.get("unlocked_vehicles", [])
	restorations = d.get("restorations", []); collectibles = d.get("collectibles", [])
	viewpoints = d.get("viewpoints", []); photos = d.get("photos", []); wishes = d.get("wishes", {})
	stats.merge(d.get("stats", {}), true); settings.merge(d.get("settings", {}), true)
	first_run = d.get("first_run", false)
	tutorial_step = int(d.get("tutorial_step", 99 if not first_run else 0))
	seen_howto = bool(d.get("seen_howto", false))
	mansion_stage = clampi(int(d.get("mansion_stage", 0)), 0, table("mansion").size())
	story_step = maxi(int(d.get("story_step", 0)), 0)
	story_seen = bool(d.get("story_seen", false))
	story_count = int(d.get("story_count", 0))
	plushies = d.get("plushies", [])
	if int(d.get("v", 1)) < 2:
		xp = int(round(xp * 2.2))           # same place on the longer v1.1 level curve
	level = clampi(level, 1, max_level())

func reset_save() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	var keep_settings := settings.duplicate()
	coins = 150; xp = 0; level = 1; current_vehicle = ""; unlocked_vehicles = []
	restorations = []; collectibles = []; viewpoints = []; photos = []; wishes = {}
	stats = {"jobs": 0, "distance_m": 0.0, "play_seconds": 0.0, "honks": 0}
	settings = keep_settings
	first_run = true; tutorial_step = 0; seen_howto = false; mansion_stage = 0; plushies = []
	story_step = 0; story_seen = false; story_count = 0
	_ensure_starter()
	if wishes_mgr and wishes_mgr.has_method("reset"):
		wishes_mgr.reset()
	_dirty = false
	get_tree().paused = false
	var title := "res://ui/menu/Title.tscn"
	if ResourceLoader.exists(title):
		get_tree().change_scene_to_file(title)
	else:
		get_tree().reload_current_scene()


# ---------------------------------------------------------------- mansion
## Next mansion stage row (empty when the mansion is finished).
func mansion_next() -> Dictionary:
	var t := table("mansion")
	return t[mansion_stage] if mansion_stage < t.size() else {}

func mansion_total() -> int:
	return table("mansion").size()

## The next mansion stage as a present from the neighbors (story mode): no cost, no level needed.
func gift_mansion_stage() -> void:
	var n := mansion_next()
	if n.is_empty():
		return
	mansion_stage += 1
	add_stat("mansion_stages")
	Events.mansion_stage_built.emit(mansion_stage)
	add_xp(int(n.get("xp", 0)))
	mark_dirty()

## Top Town Spirit up to at least the start of level `lv` (a finished story chapter opens the next district).
func reach_level(lv: int) -> void:
	if level < lv:
		add_xp(maxi(0, xp_for_level(lv) - xp))

## Buy the next mansion stage. Returns "" on success, else why not ("level", "coins", "done").
func build_mansion_stage() -> String:
	var n := mansion_next()
	if n.is_empty():
		return "done"
	if level < int(n.get("level", 1)):
		return "level"
	if not spend_coins(int(n.get("cost", 0))):
		return "coins"
	mansion_stage += 1
	add_stat("mansion_stages")
	Events.mansion_stage_built.emit(mansion_stage)
	add_xp(int(n.get("xp", 0)))
	mark_dirty()
	save_game()
	return ""
