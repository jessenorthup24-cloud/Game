extends Node
## Town Wishes: always 3 gentle goals, no timers. OWNER: Agent C. Created as a child of the Game autoload
## (Game.wishes_mgr). State persists in Game.wishes = {"active": [wish...], "made": int, "granted": int}.
## A wish: {id, type, text, icon, goal, progress, reward, ...params}. Templates: data/wish_templates.json.
## Progress is driven purely by Events (job_completed, player_honked, drive_distance, collectible_found,
## restoration_completed, viewpoint_found). Completing pays coins, emits Events.wish_completed(id) and
## replaces the wish with a fresh one after a short pause.

const ACTIVE_COUNT := 3

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Events.job_completed.connect(_on_job_completed)
	Events.player_honked.connect(func(_p: Vector3) -> void: _bump("honk", 1.0))
	Events.drive_distance.connect(_on_distance)
	Events.collectible_found.connect(func(_id: String) -> void: _bump("sticker", 1.0))
	Events.restoration_completed.connect(func(_id: String) -> void: _bump("restore", 1.0))
	Events.viewpoint_found.connect(func(_id: String) -> void: _bump("viewpoint", 1.0))
	_fill.call_deferred()

func reset() -> void:
	Game.wishes = {}
	_fill()

func active() -> Array:
	if not Game.wishes.has("active"):
		Game.wishes["active"] = []
	return Game.wishes["active"]

func _fill() -> void:
	var list := active()
	# A wish that finished but was saved before its 2.5 s replacement ran (app closed / backgrounded)
	# would otherwise sit in its slot forever. Swap any finished wishes for fresh ones.
	for i in range(list.size() - 1, -1, -1):
		var old: Dictionary = list[i]
		if old.get("done", false):
			var others := list.duplicate()
			others.remove_at(i)
			var nw := _make_wish(others)
			if nw.is_empty():
				list.remove_at(i)
			else:
				list[i] = nw
		else:
			# saves from v1.0.x baked "1 hidden stickers" style text into the wish
			old["text"] = str(old.get("text", "")).replace(" 1 hidden stickers", " 1 hidden sticker").replace(" 1 gold star jobs", " 1 gold star job").replace(" hidden sticker", " hidden stamp")
	var guard := 0
	while list.size() < ACTIVE_COUNT and guard < 20:
		guard += 1
		var w := _make_wish(list)
		if not w.is_empty():
			list.append(w)
	Game.mark_dirty()

# ------------------------------------------------------------------ generation
func _owned_roles() -> Array:
	var roles := []
	for vid in Game.unlocked_vehicles:
		for r in Game.vehicle_row(vid).get("roles", []):
			if not roles.has(r):
				roles.append(r)
	return roles

func _possible_job_types() -> Array:
	var roles := _owned_roles()
	var out := []
	for jt in Game.table("job_types"):
		for r in jt.get("roles", []):
			if roles.has(r):
				out.append(jt)
				break
	return out

func _make_wish(existing: Array) -> Dictionary:
	var templates := Game.table("wish_templates")
	if templates.is_empty():
		return {}
	var used_types := []
	for e in existing:
		used_types.append(e.get("type", ""))
	var pool := []
	for t in templates:
		var ty: String = t.get("type", "")
		if used_types.has(ty):
			continue
		match ty:
			"sticker":
				if Game.collectibles.size() >= Game.table("collectibles").size():
					continue
			"restore":
				if Game.restorations.size() >= Game.table("restorations").size():
					continue
			"viewpoint":
				if Game.viewpoints.size() >= Game.table("viewpoints").size():
					continue
			"job":
				if _possible_job_types().is_empty():
					continue
			"drive_vehicle":
				if Game.unlocked_vehicles.size() < 2:
					continue
			"job_district":
				if _unlocked_districts().size() < 2:
					continue
		pool.append(t)
	if pool.is_empty():
		for t in templates:
			if not (t.get("type", "") in ["job", "job_district", "drive_vehicle"]):
				pool.append(t)
	if pool.is_empty():
		return {}
	var t: Dictionary = pool[randi() % pool.size()]
	var g: Array = t.get("goal", [1, 1])
	var goal := randi_range(int(g[0]), int(g[1]))
	var lv_mult := 1.0 + 0.12 * float(Game.level - 1)
	Game.wishes["made"] = int(Game.wishes.get("made", 0)) + 1
	var w := {
		"id": "wish_%d" % Game.wishes["made"],
		"type": t.type, "icon": t.get("icon", "star"), "goal": goal, "progress": 0.0,
		"reward": int(round(float(t.get("reward", 80)) * lv_mult * (0.6 + 0.4 * goal / maxf(1.0, float(g[1]))) / 5.0)) * 5,
	}
	var text: String = t.get("text", "")
	text = text.replace("{n}", str(goal)).replace("{s}", "" if goal == 1 else "s")
	match t.type:
		"job":
			var jts := _possible_job_types()
			var jt: Dictionary = jts[randi() % jts.size()]
			w["job_type"] = jt.type
			w["icon"] = jt.get("icon", w.icon)
			text = text.replace("{verb}", jt.get("verb", "Finish")).replace("{noun}", jt.get("noun", "jobs"))
		"job_district":
			var ds := _unlocked_districts()
			var d: Dictionary = ds[randi() % ds.size()]
			w["district"] = d.id
			text = text.replace("{district}", d.get("name", d.id))
		"drive_vehicle":
			var vid: String = Game.unlocked_vehicles[randi() % Game.unlocked_vehicles.size()]
			if vid == Game.current_vehicle and Game.unlocked_vehicles.size() > 1:
				vid = Game.unlocked_vehicles[(Game.unlocked_vehicles.find(vid) + 1) % Game.unlocked_vehicles.size()]
			w["vehicle"] = vid
			text = text.replace("{vehicle}", Game.vehicle_row(vid).get("name", "car"))
	w["text"] = text
	return w

func _unlocked_districts() -> Array:
	var out := []
	for d in Game.table("districts"):
		if Game.is_district_unlocked(d.id):
			out.append(d)
	return out

# ------------------------------------------------------------------ progress
func _on_job_completed(job: Dictionary, reward: Dictionary) -> void:
	var jtype: String = job.get("type", "")
	var jdist: String = job.get("district", "")
	for w in active():
		match w.type:
			"jobs":
				_advance(w, 1.0)
			"job":
				if w.get("job_type", "") == jtype:
					_advance(w, 1.0)
			"job_district":
				if w.get("district", "") == jdist or jdist == "":
					_advance(w, 1.0)
			"stars":
				var st := int(reward.get("stars", 0))
				if st >= 1:
					_advance(w, 1.0)
	_commit()

func _on_distance(meters: float) -> void:
	for w in active():
		if w.type == "distance":
			_advance(w, meters / 1000.0, false)
		elif w.type == "drive_vehicle" and w.get("vehicle", "") == Game.current_vehicle:
			_advance(w, meters / 1000.0, false)
	_commit()

func _bump(type: String, amount: float) -> void:
	for w in active():
		if w.type == type:
			_advance(w, amount)
	_commit()

func _advance(w: Dictionary, amount: float, announce := true) -> void:
	if w.get("done", false):
		return
	var before := floori(float(w.progress))
	w.progress = minf(float(w.goal), float(w.progress) + amount)
	if floori(float(w.progress)) != before or announce:
		Events.wish_progress.emit(w.id, floori(float(w.progress)), int(w.goal))
	if float(w.progress) >= float(w.goal) - 0.0001:
		w["done"] = true
		Game.add_coins(int(w.reward))
		Game.wishes["granted"] = int(Game.wishes.get("granted", 0)) + 1
		Events.wish_completed.emit(w.id)
		_replace_later(w.id)

func _replace_later(_id: String) -> void:
	await get_tree().create_timer(2.5, true).timeout
	_fill()   # swaps every finished wish (this one included) for a fresh one
	Events.wish_progress.emit("", 0, 0)

func _commit() -> void:
	Game.mark_dirty()

func find(id: String) -> Dictionary:
	for w in active():
		if w.id == id:
			return w
	return {}
