class_name VehicleDB
extends RefCounted
## Reads assets/vehicles/catalog.json (Agent A) and data/vehicles.json (Agent C)
## and resolves everything the driving code needs for a vehicle id. Tolerant to format.

const CATALOG := "res://assets/vehicles/catalog.json"

static var catalog_path := CATALOG      # tests may point this at a temp catalog
static var _catalog: Dictionary = {}     # model id -> normalized entry
static var _loaded := false

static func reload() -> void:
	_loaded = false
	_catalog.clear()
	_load()

static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(catalog_path):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(catalog_path))
	var rows: Array = []
	if parsed is Array:
		rows = parsed
	elif parsed is Dictionary:
		for key in ["vehicles", "models", "items", "catalog"]:
			if parsed.has(key) and parsed[key] is Array:
				rows = parsed[key]
				break
		if rows.is_empty():
			for k in parsed:
				if parsed[k] is Dictionary:
					var r: Dictionary = parsed[k].duplicate()
					r["id"] = r.get("id", k)
					rows.append(r)
	for r in rows:
		if not r is Dictionary or not r.has("id"):
			continue
		var e := {}
		e.id = str(r.id)
		e.scene = _first_str(r, ["scene", "path", "glb", "gltf", "file", "res"])
		if e.scene != "" and not e.scene.begins_with("res://"):
			e.scene = "res://assets/vehicles/" + e.scene
		var s = r.get("size", r.get("dims", r.get("aabb", null)))
		if s == null and r.has("length"):
			s = {"w": r.get("width", 1.9), "h": r.get("height", 1.5), "l": r.length}
		e.size = _to_v3(s, Vector3(1.9, 1.5, 4.4))
		e.category = str(r.get("category", r.get("kind", r.get("type", r.get("pack", "car")))))
		e.traffic = bool(r.get("traffic", r.get("ambient", false)))
		e.garage = bool(r.get("garage", r.get("drivable", true)))
		e.raw = r
		_catalog[e.id] = e

static func _first_str(r: Dictionary, keys: Array) -> String:
	for k in keys:
		if r.has(k) and r[k] is String and r[k] != "":
			return r[k]
	return ""

static func _to_v3(s, def: Vector3) -> Vector3:
	if s is Array and s.size() >= 3:
		return Vector3(float(s[0]), float(s[1]), float(s[2]))
	if s is Dictionary:
		if s.has("x"):
			return Vector3(float(s.x), float(s.get("y", def.y)), float(s.get("z", def.z)))
		if s.has("w") or s.has("width"):
			return Vector3(float(s.get("w", s.get("width", def.x))), float(s.get("h", s.get("height", def.y))), float(s.get("l", s.get("length", def.z))))
	return def

static func catalog() -> Dictionary:
	_load()
	return _catalog

static func catalog_ready() -> bool:
	return FileAccess.file_exists("res://assets/vehicles/READY") and not catalog().is_empty()

## vehicles.json row (game vehicle), may be empty.
static func row(vehicle_id: String) -> Dictionary:
	return Game.find_row("vehicles", vehicle_id)

## Catalog entry for a game vehicle id (via row.model) or a raw catalog id.
static func model_entry(vehicle_id: String) -> Dictionary:
	_load()
	var r := row(vehicle_id)
	var mid: String = str(r.get("model", vehicle_id))
	if _catalog.has(mid):
		return _catalog[mid]
	if _catalog.has(vehicle_id):
		return _catalog[vehicle_id]
	# Maybe the row points straight at a scene path
	if mid.begins_with("res://"):
		return {"id": mid, "scene": mid, "size": Vector3(1.9, 1.5, 4.4), "category": "car", "traffic": false, "garage": true, "raw": {}}
	return {}

static func roles(vehicle_id: String) -> Array:
	var r := row(vehicle_id)
	var out := []
	for key in ["roles", "jobs"]:
		var v = r.get(key, [])
		if v is Array:
			for x in v:
				if not out.has(str(x)):
					out.append(str(x))
		elif v is String and v != "":
			out.append(v)
	if out.is_empty():
		var cat := str(r.get("category", model_entry(vehicle_id).get("category", "car"))).to_lower()
		out.append(cat if cat != "" else "car")
		if not out.has("car") and cat in ["sedan", "hatchback", "suv", "coupe"]:
			out.append("car")
	return out

## Driving stats with defaults. top_speed km/h, accel 0..1-ish, handling 0..1-ish
static func stats(vehicle_id: String) -> Dictionary:
	var r := row(vehicle_id)
	var s: Dictionary = r.get("stats", {}) if r.get("stats", {}) is Dictionary else {}
	var size: Vector3 = model_entry(vehicle_id).get("size", Vector3(1.9, 1.5, 4.4))
	var heavy := size.z > 6.5
	var out := {
		"top_speed": float(s.get("top_speed", s.get("speed", s.get("max_speed", 52.0 if heavy else 62.0)))),
		"accel": float(s.get("accel", s.get("acceleration", 0.6 if heavy else 0.75))),
		"handling": float(s.get("handling", s.get("steering", 0.65 if heavy else 0.8))),
	}
	# Normalize: allow 0..10 or 0..100 scales for accel/handling.
	for k in ["accel", "handling"]:
		var v: float = out[k]
		if v > 10.0:
			v /= 100.0
		elif v > 1.5:
			v /= 10.0
		out[k] = clampf(v, 0.2, 1.0)
	# top speed: if given as small number (1..10 scale) map to 50..75
	if out.top_speed <= 10.0:
		out.top_speed = lerpf(50.0, 75.0, out.top_speed / 10.0)
	out.top_speed = clampf(out.top_speed, 35.0, 80.0)
	return out

static func engine_type(vehicle_id: String) -> String:
	var r := row(vehicle_id)
	for k in ["engine", "engine_sound", "sound", "engine_type"]:
		if r.has(k) and r[k] is String and r[k] != "":
			return r[k]
	var roles_ := roles(vehicle_id)
	if roles_.has("bike"):
		return "scooter"
	if roles_.has("race"):
		return "race_car"
	if roles_.has("bus") or roles_.has("truck") or roles_.has("fire") or roles_.has("construction") or roles_.has("tow"):
		return "truck"
	if roles_.has("van") or roles_.has("icecream"):
		return "van"
	return "car"

static func horn(vehicle_id: String) -> String:
	var r := row(vehicle_id)
	if r.has("horn") and r.horn is String and r.horn != "":
		return r.horn
	var e := engine_type(vehicle_id)
	var roles_ := roles(vehicle_id)
	if roles_.has("bike"):
		var sz: Vector3 = model_entry(vehicle_id).get("size", Vector3.ONE)
		return "bicycle_bell_01" if sz.y < 1.3 and e == "scooter" and str(r.get("category", "")).contains("bicycle") else "scooter_horn"
	if roles_.has("bus"):
		return "bus_horn"
	if roles_.has("icecream"):
		return "bulb_horn_01"
	match e:
		"truck": return "truck_air_horn_01"
		"van": return "car_horn_double"
		"race_car", "sports_car", "supercar": return "car_horn_high"
		"scooter", "motorbike", "dirt_bike": return "motorbike_horn"
	return "car_horn_short_01"

static func display_name(vehicle_id: String) -> String:
	return str(row(vehicle_id).get("name", vehicle_id))

## Ids usable as ambient traffic (non-garage catalog cars).
static func traffic_models() -> Array:
	_load()
	var out := []
	var garage_models := {}
	for v in Game.table("vehicles"):
		garage_models[str(v.get("model", v.get("id", "")))] = true
	for id in _catalog:
		var e: Dictionary = _catalog[id]
		if e.scene == "":
			continue
		var cat := str(e.category).to_lower()
		var notes := str(e.raw.get("notes", "")).to_lower()
		if notes.contains("monster") or notes.contains("exposed engine") or notes.contains("rust") or notes.contains("hot dog"):
			continue
		if e.traffic or (e.garage and not garage_models.has(id) and cat in ["car", "cars", "sedan", "van", "taxi", "hatchback", "suv", "pickup"]):
			if e.size.z < 6.0 and e.size.z > 3.0:
				out.append(id)
	return out

# ---------------------------------------------------------------- async model pool (traffic, props)
static var _pool_requested: Array = []

## Start background-loading a random handful of ambient models (call once).
static func warm_traffic_pool(count := 10) -> void:
	if not _pool_requested.is_empty():
		return
	var ids := traffic_models()
	ids.shuffle()
	for id in ids.slice(0, count):
		var path: String = _catalog[id].scene
		if ResourceLoader.exists(path):
			ResourceLoader.load_threaded_request(path, "PackedScene", true)
			_pool_requested.append(id)

## Ambient model ids whose scenes have finished loading (safe to instance without a hitch).
static func ready_traffic_models() -> Array:
	var out := []
	for id in _pool_requested:
		var path: String = _catalog[id].scene
		var st := ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			if not VehicleModel._scene_cache.has(path):
				VehicleModel._scene_cache[path] = ResourceLoader.load_threaded_get(path)
			out.append(id)
		elif VehicleModel._scene_cache.has(path):
			out.append(id)
	return out
