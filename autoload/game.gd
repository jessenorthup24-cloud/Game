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

const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 1

var coins: int = 150
var xp: int = 0
var level: int = 1
var current_vehicle: String = ""
var unlocked_vehicles: Array = []
var restorations: Array = []          # completed project ids
var collectibles: Array = []          # found sticker ids
var viewpoints: Array = []            # found viewpoint ids
var photos: Array = []                # user:// paths of postcard photos
var wishes: Dictionary = {}           # wish_id -> progress (Agent C defines)
var stats: Dictionary = {"jobs": 0, "distance_m": 0.0, "play_seconds": 0.0, "honks": 0}
var settings: Dictionary = {"music": 0.7, "sfx": 0.9, "haptics": true, "quality": "high", "steer_sensitivity": 1.0}
var first_run: bool = true

var data: Dictionary = {}             # loaded json tables keyed by file stem

var _save_timer: float = 0.0
var _dirty := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_data()
	load_game()
	if unlocked_vehicles.is_empty():
		var starter := get_starter_vehicle_id()
		if starter != "":
			unlocked_vehicles.append(starter)
			current_vehicle = starter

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

func select_vehicle(id: String) -> void:
	if is_vehicle_unlocked(id) and id != current_vehicle:
		current_vehicle = id
		Events.vehicle_selected.emit(id)
		mark_dirty()

# ---------------- restoration / collectibles ----------------
func is_restored(id: String) -> bool:
	return restorations.has(id)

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
	mark_dirty()

func find_viewpoint(id: String) -> void:
	if viewpoints.has(id):
		return
	viewpoints.append(id)
	Events.viewpoint_found.emit(id)
	mark_dirty()

# ---------------- save / load ----------------
func mark_dirty() -> void:
	_dirty = true

func save_game() -> void:
	var d := {
		"v": SAVE_VERSION, "coins": coins, "xp": xp, "level": level,
		"current_vehicle": current_vehicle, "unlocked_vehicles": unlocked_vehicles,
		"restorations": restorations, "collectibles": collectibles, "viewpoints": viewpoints,
		"photos": photos, "wishes": wishes, "stats": stats, "settings": settings,
		"first_run": first_run,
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

func reset_save() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	get_tree().reload_current_scene()
