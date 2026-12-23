extends Node3D
## JobManager: keeps 3-5 job offers on the map as floating pins, runs the active job as a list of
## stages with in-world markers, and pays out on completion. No fail states.
##
## Job dictionary contract (sent on Events job_* signals and job_offer_nearby):
##   id, type, title, description, icon, district, district_name, pos: Vector3 (pin),
##   coins:int, xp:int (expected base reward), distance_m:float, gold_hint:String,
##   stage:int, stage_count:int, stage_text:String, target:Variant (Vector3 or null),
##   active:bool, elapsed:float, bumps:int, medal:String ("", "bronze", "silver", "gold"; cruise only)
## reward on job_completed: {coins:int, xp:int, stars:int (0/1 gold star), medal:String, bonus_coins:int}

const TYPES := {
	"parcel": {"roles": ["car", "van", "truck", "bike"], "icon": "package", "title": "Parcel Delivery", "start": ["post_office", "shop"], "col": Color(1.0, 0.72, 0.42)},
	"taxi": {"roles": ["taxi", "car"], "icon": "user", "title": "Taxi Ride", "start": ["house", "park", "shop", "bus_stop"], "col": Color(1.0, 0.85, 0.3)},
	"tow": {"roles": ["tow"], "icon": "magnet", "title": "Tow Service", "start": ["breakdown"], "col": Color(1.0, 0.6, 0.3)},
	"icecream": {"roles": ["icecream", "van"], "icon": "cake", "title": "Ice Cream Round", "start": ["park", "beach", "crowd"], "col": Color(1.0, 0.6, 0.8)},
	"fire": {"roles": ["fire"], "icon": "fire", "title": "Fire Call", "start": ["fire_station", "road"], "col": Color(1.0, 0.42, 0.35)},
	"patrol": {"roles": ["police", "ambulance"], "icon": "heart", "title": "Neighborhood Patrol", "start": ["police_station", "hospital", "road"], "col": Color(0.45, 0.65, 1.0)},
	"bus": {"roles": ["bus"], "icon": "bus", "title": "Bus Route", "start": ["bus_stop"], "col": Color(0.35, 0.8, 0.75)},
	"farm": {"roles": ["farm", "truck"], "icon": "wheat", "title": "Farm Run", "start": ["farm"], "col": Color(0.95, 0.85, 0.35)},
	"haul": {"roles": ["construction", "truck"], "icon": "build-wall", "title": "Materials Haul", "start": ["construction", "market", "shop"], "col": Color(1.0, 0.75, 0.3)},
	"cruise": {"roles": ["race"], "icon": "finish-line", "title": "Scenic Cruise", "start": ["parking", "road"], "col": Color(0.4, 0.9, 0.85)},
}
# Reward tuning (override with data/jobs.json {type:{coins_base, coins_per_m, xp_base, xp_per_m}})
const REWARD := {"coins_base": 35.0, "coins_per_m": 0.12, "xp_base": 30.0, "xp_per_m": 0.06}
const TYPE_MULT := {"parcel": 1.0, "taxi": 1.05, "tow": 1.2, "icecream": 1.1, "fire": 1.25, "patrol": 1.1, "bus": 1.3, "farm": 1.15, "haul": 1.2, "cruise": 1.15}
const DISTRICT_MULT := {"square": 1.0, "harbor": 1.25, "farms": 1.5, "works": 1.8, "airfield": 2.1}
const LEVEL_PAY := 0.06          # job pay per Town Level; above ~0.08 coins pile up with nothing to buy
const DISTRICT_NAMES := {"square": "Maple Square", "harbor": "Seaside Harbor", "farms": "Clover Farms", "works": "Ironworks Quarry", "airfield": "Skyfield Airfield"}
const NAMES := ["Rosie", "Mr. Pickles", "Grandma Lu", "Theo", "Mabel", "Captain Jo", "Pip", "Nana Bea", "Ollie", "Dot", "Professor Fig", "Junie", "Mo", "Hazel", "Biscuit", "Auntie Mae", "Leo", "Poppy"]
const PLACE_LABELS := {"house": "a cozy house", "shop": "the shops", "park": "the park", "beach": "the beach", "market": "the market",
	"post_office": "the Post Office", "repair_garage": "the repair garage", "home_garage": "your garage", "fire_station": "the fire station",
	"hospital": "the clinic", "police_station": "the station", "bus_stop": "the bus stop", "farm": "the farm", "construction": "the build site",
	"crowd": "the crowd", "parking": "the car park", "breakdown": "the roadside"}

const MIN_OFFERS := 3
const MAX_OFFERS := 5
const OFFER_RADIUS := 6.5

var player: PlayerVehicle
var offers: Array = []
var active: Dictionary = {}
var _plans := {}            # offer id -> plan {stages:[...], props:{}}
var _pins := {}             # offer id -> Node3D
var _offer_props := {}      # offer id -> Array[Node3D] (things in the world before accepting: waiting bean, broken car)
var _stages: Array = []
var _stage_nodes: Array = []
var _job_props: Array = []
var _cargo: Array = []      # props riding on the vehicle
var _hold_t := 0.0
var _nearby_id := ""
var _offer_hold := 0.0      # the last job's finish card is up: the next offer waits
var _inside_t := 0.0        # seconds inside the stop ring
var _next_id := 1
var _refresh_t := 0.0
var _rotate_t := 0.0
var _guide: RouteGuide
var _loop: AudioStreamPlayer3D
var _tow_car: Node3D
var _smoke: CPUParticles3D
var _spray: CPUParticles3D
var _kids: Array = []
var _speed_hint_cd := 0.0
var _obj_t := 0.0
var _rng := RandomNumberGenerator.new()
var _reward_cfg := {}
var force_types: Array = []
var story_type := ""            # story mode wants one of these on the board (StoryManager)
var _titles := {}
var _icons := {}    # tests/debug: override vehicle roles

func setup(p: PlayerVehicle, _unused = null) -> void:
	player = p
	add_to_group("job_manager")   # HUD tutorial points the nav arrow at the nearest offer
	_rng.randomize()
	_guide = RouteGuide.new()
	_guide.player = p
	add_child(_guide)
	_loop = AudioStreamPlayer3D.new()
	_loop.unit_size = 14.0
	add_child(_loop)
	# UI names/icons from data/job_types.json (Agent C)
	for row in Game.table("job_types"):
		var t := str(row.get("type", ""))
		if TYPES.has(t):
			_titles[t] = str(row.get("name", TYPES[t].title))
			var ic := str(row.get("icon", ""))
			if ic != "" and GP.icon(ic) != null:
				_icons[t] = ic
	var jd = Game.data.get("jobs", {})
	_reward_cfg = jd if jd is Dictionary else {}
	p.bumped.connect(_on_bumped)
	Events.request_accept_job.connect(accept)
	Events.request_cancel_job.connect(cancel)
	Events.district_unlocked.connect(func(_id): _refresh_t = 0.5)
	p.vehicle_changed.connect(func(_id): _on_vehicle_changed())
	Events.on_foot_changed.connect(func(_on): _set_pins_visible(active.is_empty()))
	_refresh_t = 0.3

# ====================================================================== offers
func roles_allow(type: String, roles: Array) -> bool:
	if roles.has(type):
		return true
	for r in TYPES[type].roles:
		if roles.has(r):
			return true
	return false

func allowed_types() -> Array:
	if not force_types.is_empty():
		return force_types
	var roles := VehicleDB.roles(player.vehicle_id)
	var out := []
	for t in TYPES:
		if roles_allow(t, roles):
			out.append(t)
	if out.is_empty():
		out = ["parcel", "taxi"]
	return out

func _on_vehicle_changed() -> void:
	# Offers that the new vehicle cannot do fade away; fresh ones appear.
	var allowed := allowed_types()
	if not active.is_empty() and not allowed.has(active.type):
		var title := str(active.get("title", "job"))
		cancel()
		Events.toast.emit("%s needs a different vehicle, so it went back on the board." % title, "car")
	for o in offers.duplicate():
		if not allowed.has(o.type):
			_remove_offer(o.id)
	_refresh_t = 0.2

func _ensure_offers() -> void:
	var allowed := allowed_types()
	var tries := 0
	if story_type != "" and allowed.has(story_type) and not offers.any(func(o): return o.type == story_type):
		for i in 10:
			var so := _make_offer(story_type)
			if not so.is_empty():
				_add_offer(so)
				break
	while offers.size() < MIN_OFFERS + (1 if allowed.size() > 2 else 0) and tries < 12:
		tries += 1
		# favour types not currently on the board
		var counts := {}
		for o in offers:
			counts[o.type] = counts.get(o.type, 0) + 1
		var pool := []
		for t in allowed:
			for i in maxi(1, 3 - counts.get(t, 0) * 2):
				pool.append(t)
		var type: String = pool[_rng.randi() % pool.size()]
		var offer := _make_offer(type)
		if offer.is_empty() and tries > 6:
			# nothing this vehicle specialises in is available here yet: everyone can deliver parcels
			offer = _make_offer("parcel" if _rng.randf() < 0.6 else "taxi")
		if not offer.is_empty():
			_add_offer(offer)

func _make_offer(type: String) -> Dictionary:
	var districts := GP.unlocked_districts()
	if districts.is_empty():
		districts = ["square"]
	var used := {}
	for o in offers:
		used[_plans[o.id].start_id] = true
	var start := _pick_start(type, districts, used)
	if start.is_empty():
		return {}
	var lap := type == "cruise" and story_type == "cruise" and districts.has("airfield")
	if lap:         # Walter and Ava's race: always a lap of the airfield loop
		start = {"id": "story_loop", "pos": _at("Re"), "yaw": 0.0, "district": "airfield"}
	var plan := _plan(type, start, districts, lap)
	if plan.is_empty() or plan.stages.is_empty():
		return {}
	var id := "job_%d" % _next_id
	_next_id += 1
	var dist: float = plan.distance
	var d: String = start.district if start.has("district") else GP.district_at(start.pos)
	var cfg: Dictionary = _reward_cfg.get(type, {}) if _reward_cfg.get(type, {}) is Dictionary else {}
	var dm: float = DISTRICT_MULT.get(d, 1.0)
	var tm: float = TYPE_MULT.get(type, 1.0)
	# every extra stop is worth something, and pay keeps up with the town (as errands do)
	var stops: float = 12.0 * (plan.stages.size() - 1) if type != "cruise" else 0.0
	dm *= 1.0 + LEVEL_PAY * (Game.level - 1)
	var coins := int(round((float(cfg.get("coins_base", REWARD.coins_base)) + stops + dist * float(cfg.get("coins_per_m", REWARD.coins_per_m))) * dm * tm / 5.0) * 5)
	dm = DISTRICT_MULT.get(d, 1.0)
	var xp := int(round((float(cfg.get("xp_base", REWARD.xp_base)) + dist * float(cfg.get("xp_per_m", REWARD.xp_per_m))) * dm * tm))
	if plan.get("par", false):
		var par := _par_time(plan, type)
		plan.gold_hint = "Gold %s, silver %s" % [_fmt_time(par), _fmt_time(par * 1.3)] if type == "cruise" else "Gold star: under %s" % _fmt_time(par)
	var offer := {
		"id": id, "type": type, "title": _titles.get(type, TYPES[type].title), "description": plan.description,
		"icon": _icons.get(type, TYPES[type].icon), "district": d, "district_name": _district_name(d), "pos": road_snap(start.pos),
		"coins": coins, "xp": xp, "distance_m": dist, "gold_hint": plan.gold_hint,
		"stage": 0, "stage_count": plan.stages.size(), "stage_text": "", "target": null, "active": false,
		"elapsed": 0.0, "bumps": 0, "medal": "",
	}
	plan.start_id = start.get("id", id)
	_plans[id] = plan
	return offer

func _pick_start(type: String, districts: Array, used: Dictionary) -> Dictionary:
	var kinds: Array = TYPES[type].start
	var cands := []
	for k in kinds:
		if k == "road":
			continue
		for d in districts:
			for s in GP.spots(k, d):
				if not used.has(s.get("id", "")):
					cands.append(s)
		if not cands.is_empty():
			break
	if cands.is_empty() and kinds.has("road"):
		var t := GP.town()
		if t and t.has_method("random_road_point"):
			for i in 4:
				var d: String = districts[_rng.randi() % districts.size()]
				var p: Vector3 = t.random_road_point(d)
				cands.append({"id": "road_%d_%d" % [int(p.x), int(p.z)], "pos": p, "yaw": 0.0, "district": d})
	# leave room for whoever the story is sending you to talk to
	if story_type != type:
		var room := cands.filter(func(c): return not _near_story_giver(c.pos))
		if not room.is_empty():
			cands = room
	if cands.is_empty():
		return {}
	# prefer spots not too close and not too far from the player
	var pp := player.global_position
	cands.shuffle()
	var best: Dictionary = cands[0]
	var best_score := INF
	for c in cands:
		var dd := GP.flat_dist(c.pos, pp)
		var score := absf(dd - 110.0) + _rng.randf() * 80.0
		if dd < 25.0:
			score += 400.0
		for o in offers:
			if GP.flat_dist(o.pos, c.pos) < 30.0:
				score += 300.0
		if score < best_score:
			best_score = score
			best = c
	return best

func _near_story_giver(p: Vector3) -> bool:
	var er: Node = get_parent().get("errands") if get_parent() else null
	if er == null or str(er.story_errand) == "" or not er.givers.has(er.story_errand):
		return false
	return GP.flat_dist(er.givers[er.story_errand].pos, p) < 16.0

## The story's errand giver has just turned up: take down a job pin that would sit on top of them.
func clear_story_giver() -> void:
	for o in offers.duplicate():
		if o.type != story_type and _near_story_giver(o.pos):
			_remove_offer(o.id)
	_refresh_t = minf(_refresh_t, 0.5)

func _pick_dest(kinds: Array, districts: Array, from: Vector3, min_d: float, max_d: float, exclude: Array = []) -> Dictionary:
	var cands := []
	for k in kinds:
		for d in districts:
			for s in GP.spots(k, d):
				if exclude.has(s.get("id", "")):
					continue
				var dd := GP.flat_dist(s.pos, from)
				if dd >= min_d * 0.6 and dd <= max_d * 1.6:
					cands.append(s)
	if cands.is_empty():
		for k in kinds:
			for d in districts:
				for s in GP.spots(k, d):
					if not exclude.has(s.get("id", "")) and GP.flat_dist(s.pos, from) > 15.0:
						cands.append(s)
	if cands.is_empty():
		return {}
	var best: Dictionary = {}
	var best_score := INF
	var mid := (min_d + max_d) * 0.5
	for c in cands:
		var dd := GP.flat_dist(c.pos, from)
		var score := absf(dd - mid) + _rng.randf() * (max_d - min_d)
		if score < best_score:
			best_score = score
			best = c
	return best

func _label(spot: Dictionary, kind: String) -> String:
	if spot.has("name") and str(spot.name) != "":
		return str(spot.name)
	return PLACE_LABELS.get(kind, "the spot")

func _district_name(d: String) -> String:
	var row := Game.find_row("districts", d)
	return str(row.get("name", DISTRICT_NAMES.get(d, d.capitalize())))

func _toward(a: Vector3, b: Vector3, d: float) -> Vector3:
	var v := b - a
	v.y = 0.0
	return a if v.length() < 0.1 else a + v.normalized() * minf(d, v.length())

## Move a kerb-side spot onto the near edge of the road so rings are easy to drive into.
func road_snap(pos: Vector3) -> Vector3:
	var rp := GP.nearest_road(pos)
	var off := pos - rp
	off.y = 0.0
	if rp == pos or off.length() < 2.5 or off.length() > 25.0:
		return pos
	return Vector3(rp.x, rp.y, rp.z) + off.normalized() * 2.0

func _stage(kind: String, pos: Vector3, text: String, radius := 5.0, hold := 0.0, extra := {}) -> Dictionary:
	extra = extra.duplicate()
	if kind != "gate":
		extra["spot"] = pos
		pos = road_snap(pos)
	var s := {"kind": kind, "pos": pos, "text": text, "radius": radius, "hold": hold}
	s.merge(extra)
	return s

func _at(node: String) -> Vector3:
	var p: Vector2 = TownLayout.NODES[node]
	return GP.nearest_road(Vector3(p.x, 0, p.y))

## Build the stage list for a job type. Returns {stages, distance, description, gold_hint, ...}
func _plan(type: String, start: Dictionary, districts: Array, lap := false) -> Dictionary:
	var sp: Vector3 = start.pos
	var stages := []
	var desc := ""
	var gold := "Gold star: 1 bump at most"
	var plan := {}
	var pts := [sp]
	match type:
		"parcel":
			var n := _rng.randi_range(1, 3)
			var ex := []
			var from := sp
			for i in n:
				var h := _pick_dest(["house"], districts, from, 70.0, 200.0, ex)
				if h.is_empty():
					break
				ex.append(h.get("id", ""))
				stages.append(_stage("arrive", h.pos, "Deliver parcel %d of %d to %s" % [i + 1, n, _label(h, "house")], 5.0, 0.0, {"icon": "package"}))
				pts.append(h.pos)
				from = h.pos
			plan.count = stages.size()
			if stages.size() == 1:
				stages[0].text = str(stages[0].text).replace("parcel 1 of %d" % n, "the parcel")
			desc = "Deliver %d parcel%s around town." % [stages.size(), "" if stages.size() == 1 else "s"]
		"taxi":
			var dest := _pick_dest(["shop", "park", "beach", "market", "house", "post_office"], districts, sp, 120.0, 320.0)
			if dest.is_empty():
				return {}
			var who: String = NAMES[_rng.randi() % NAMES.size()]
			var dk := "shop"
			for k in ["shop", "park", "beach", "market", "house", "post_office"]:
				for s in GP.spots(k, dest.get("district", "")):
					if s.get("id", "") == dest.get("id", "-"):
						dk = k
			stages.append(_stage("arrive", dest.pos, "Take %s to %s" % [who, _label(dest, dk)], 5.0, 0.0, {"icon": "user"}))
			pts.append(dest.pos)
			plan.who = who
			desc = "%s needs a lift to %s." % [who, _label(dest, dk)]
		"tow":
			var g := _pick_dest(["repair_garage", "home_garage"], districts, sp, 100.0, 300.0)
			if g.is_empty():
				return {}
			stages.append(_stage("arrive", g.pos, "Tow the car to the repair garage", 6.0, 0.0, {"icon": "magnet"}))
			pts.append(g.pos)
			desc = "A car broke down. Tow it to the repair garage."
		"icecream":
			var n := _rng.randi_range(2, 3)
			var ex := [start.get("id", "")]
			stages.append(_stage("slow", sp, "Roll slowly past the kids", 7.5, 3.5, {"icon": "cake", "kids": true}))
			var from := sp
			for i in n - 1:
				var c := _pick_dest(["crowd", "park", "beach"], districts, from, 70.0, 200.0, ex)
				if c.is_empty():
					break
				ex.append(c.get("id", ""))
				stages.append(_stage("slow", c.pos, "Roll slowly past the kids", 7.5, 3.5, {"icon": "cake", "kids": true}))
				pts.append(c.pos)
				from = c.pos
			for i in stages.size():
				stages[i].text = "Serve ice cream (%d of %d): roll slowly past the kids" % [i + 1, stages.size()]
			desc = "Kids are waiting! Serve %d crowds around town." % stages.size()
		"fire":
			var s := _pick_dest(["smoke"], districts, sp, 90.0, 260.0)
			if s.is_empty():
				return {}
			stages.append(_stage("hold", s.pos, "Park in the ring and hold still to spray", 6.0, 3.0, {"icon": "fire", "smoke": true, "smoke_at": _toward(s.pos, s.get("building", s.pos), 3.0)}))
			pts.append(s.pos)
			desc = "Smoke reported nearby. Lights on, let's go!"
			plan.par = true
		"patrol":
			var ex := []
			var from := sp
			var tasks := ["Help a lost tourist", "Check on a neighbor", "Return a lost kitten", "Wave hello to the crossing guard", "Deliver a get-well card"]
			tasks.shuffle()
			for i in 3:
				var c := _pick_dest(["house", "park", "shop", "crowd", "bus_stop"], districts, from, 60.0, 170.0, ex)
				if c.is_empty():
					break
				ex.append(c.get("id", ""))
				stages.append(_stage("hold", c.pos, "%s (%d of 3)" % [tasks[i], i + 1], 6.0, 1.2, {"icon": "heart", "npc": true}))
				pts.append(c.pos)
				from = c.pos
			desc = "Visit 3 neighbors who could use a hand."
			plan.par = true
		"bus":
			var n := _rng.randi_range(4, 5)
			var ex := [start.get("id", "")]
			var from := sp
			stages.append(_stage("hold", sp, "Open the doors at the stop", 5.0, 1.0, {"icon": "bus", "riders": true}))
			for i in n - 1:
				var c := _pick_dest(["bus_stop"], districts, from, 60.0, 160.0, ex)
				if c.is_empty():
					break
				ex.append(c.get("id", ""))
				stages.append(_stage("hold", c.pos, "", 5.0, 1.0, {"icon": "bus", "riders": true}))
				pts.append(c.pos)
				from = c.pos
			if stages.size() < 3:
				return {}
			for i in stages.size():
				stages[i].text = "Stop %d of %d: pull into the stop" % [i + 1, stages.size()]
			desc = "Run the %d-stop town loop." % stages.size()
		"farm":
			var m := _pick_dest(["market", "shop"], districts, sp, 120.0, 350.0)
			if m.is_empty():
				return {}
			stages.append(_stage("arrive", m.pos, "Bring the harvest to the market", 6.0, 0.0, {"icon": "wheat"}))
			pts.append(m.pos)
			desc = "Fresh harvest for the market stalls."
			plan.cargo = "hay" if _rng.randf() < 0.5 else "crate"
		"haul":
			var c := _pick_dest(["construction"], districts, sp, 100.0, 320.0, [start.get("id", "")])
			if c.is_empty():
				c = _pick_dest(["house", "parking"], districts, sp, 100.0, 300.0)
			if c.is_empty():
				return {}
			stages.append(_stage("arrive", c.pos, "Deliver materials to the build site", 6.0, 0.0, {"icon": "build-wall"}))
			pts.append(c.pos)
			desc = "The builders need a load of materials."
			plan.cargo = "material"
		"cruise":
			var far := _pick_dest(["viewpoint", "park", "beach", "parking", "shop", "house"], districts, sp, 250.0, 450.0)
			if far.is_empty():
				return {}
			var r := GP.route(sp, far.pos)
			if lap:
				r = PackedVector3Array()
				for n in ["Re", "Rf", "Rg", "Rb", "Rc", "Rd", "Ra", "Re"]:
					r.append(_at(n))
			var total := GP.route_length(r)
			var gates := clampi(int(total / 55.0), 4, 9)
			var acc := 0.0
			var next_at := total / gates
			var gi := 0
			for i in range(1, r.size()):
				var seg := r[i].distance_to(r[i - 1])
				while acc + seg >= next_at and gi < gates:
					var t := (next_at - acc) / maxf(seg, 0.001)
					var p := r[i - 1].lerp(r[i], t)
					var dir := r[i] - r[i - 1]
					stages.append(_stage("gate", p, "", 7.0, 0.0, {"icon": "flag", "yaw": atan2(-dir.x, -dir.z)}))
					gi += 1
					next_at += total / gates
				acc += seg
			if stages.size() < 3:
				return {}
			for i in stages.size():
				stages[i].text = "Checkpoint %d of %d" % [i + 1, stages.size()]
			plan.route_len = total
			pts = [sp, far.pos]
			desc = "One lap of the airfield loop. Beat the clock for a medal!" if lap else "A relaxed checkpoint run. Beat the clock for a medal!"
			plan.par = true
	if stages.is_empty():
		return {}
	var dist := 0.0
	for i in range(1, pts.size()):
		dist += GP.flat_dist(pts[i], pts[i - 1]) * 1.25
	if plan.has("route_len"):
		dist = plan.route_len
	plan.stages = stages
	plan.distance = dist
	plan.description = desc
	plan.gold_hint = gold
	plan.start_pos = sp
	plan.start_yaw = float(start.get("yaw", 0.0))
	return plan

func _add_offer(offer: Dictionary) -> void:
	offers.append(offer)
	_clear_parked(offer.pos)             # never a pin on top of a parked car
	var col: Color = TYPES[offer.type].col
	var pin := Markers.pin(offer.icon, col, "+%d" % offer.coins)
	add_child(pin)
	pin.global_position = offer.pos
	pin.pop_in()
	pin.add_to_group("minimap_marker")
	pin.set_meta("minimap_color", col)
	pin.set_meta("minimap_icon", offer.icon)
	pin.visible = not GP.on_foot
	_pins[offer.id] = pin
	_offer_props[offer.id] = _spawn_offer_props(offer)

func _spawn_offer_props(offer: Dictionary) -> Array:
	var out := []
	var plan: Dictionary = _plans[offer.id]
	var p: Vector3 = plan.start_pos
	match offer.type:
		"taxi":
			var b := Markers.bean()
			add_child(b)
			b.global_position = p + Vector3(1.8, 0, 0)
			_solid(b)
			_face(b, player.global_position)
			out.append(b)
		"tow":
			var models := VehicleDB.ready_traffic_models()
			var mdl := VehicleModel.new()
			add_child(mdl)
			mdl.setup(models[_rng.randi() % models.size()] if not models.is_empty() else "", Color(0.55, 0.75, 0.95))
			mdl.global_position = p
			mdl.rotation.y = plan.start_yaw
			mdl.set_hazard(true)
			out.append(mdl)
			var body := StaticBody3D.new()       # solid until you hook it up
			body.name = "Solid"
			body.collision_layer = GP.LAYER_WORLD
			var cs := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = Vector3(mdl.size.x * 0.9, mdl.size.y, mdl.size.z * 0.92)
			cs.shape = bx
			cs.position = Vector3(mdl.center.x, mdl.size.y * 0.5, mdl.center.z)
			body.add_child(cs)
			mdl.add_child(body)
			var s := Markers.smoke()
			s.amount = 8
			s.scale_amount_min = 0.25
			s.scale_amount_max = 0.35
			s.color_ramp.set_color(0, Color(0.85, 0.85, 0.88, 0.6))
			mdl.add_child(s)
			s.position = Vector3(0, mdl.size.y * 0.6, -mdl.size.z * 0.4)
		"bus", "icecream":
			pass
	return out

func _face(n: Node3D, at: Vector3) -> void:
	var to := at - n.global_position
	if to.length() > 0.1:
		n.rotation.y = atan2(-to.x, -to.z)

func _remove_offer(id: String, keep_props := false) -> void:
	for i in offers.size():
		if offers[i].id == id:
			offers.remove_at(i)
			break
	if _pins.has(id):
		var pin: Node3D = _pins[id]
		if is_instance_valid(pin):
			pin.pop_out_free()
		_pins.erase(id)
	if not keep_props:
		for n in _offer_props.get(id, []):
			if is_instance_valid(n):
				_pop_free(n)
		_plans.erase(id)
	_offer_props.erase(id)
	if _nearby_id == id:
		_nearby_id = ""
		Events.job_offer_nearby.emit(null)

func get_offer(id: String) -> Dictionary:
	for o in offers:
		if o.id == id:
			return o
	return {}

func interact_fallback() -> void:
	if active.is_empty() and _nearby_id != "":
		accept(_nearby_id)

# ====================================================================== lifecycle
func accept(id: String) -> void:
	if not active.is_empty():
		return
	var offer := get_offer(id)
	if offer.is_empty():
		return
	var plan: Dictionary = _plans[id]
	var props: Array = _offer_props.get(id, [])
	_remove_offer(id, true)
	_plans.erase(id)
	active = offer.duplicate()
	active.active = true
	active.elapsed = 0.0
	active.bumps = 0
	_stages = plan.stages
	active.plan = plan
	if plan.get("par", false):
		active.par = _par_time(plan, active.type)
	_hold_t = 0.0
	_set_pins_visible(false)
	Events.job_offer_nearby.emit(null)
	_nearby_id = ""
	GP.sfx("nav_chime", player.global_position)
	GP.haptic(25, 0.3)
	_on_job_begin(props)
	Events.job_started.emit(_public(active))
	_enter_stage(0)

func cancel() -> void:
	if active.is_empty():
		return
	var j := _public(active)
	_cleanup_job()
	Events.job_cancelled.emit(j)
	Events.objective_changed.emit("", "")
	Events.nav_target_changed.emit(null)
	_refresh_t = 1.0

func _public(j: Dictionary) -> Dictionary:
	var out := j.duplicate()
	out.erase("plan")
	return out

func _enter_stage(i: int) -> void:
	active.stage = i
	_hold_t = 0.0
	for n in _stage_nodes:
		if is_instance_valid(n):
			if n.has_method("pop_out_free"):
				n.pop_out_free()
			else:
				n.queue_free()
	_stage_nodes.clear()
	var st: Dictionary = _stages[i]
	active.stage_text = st.text
	active.target = st.pos
	_clear_parked(st.pos)
	var col: Color = TYPES[active.type].col
	if st.kind == "gate":
		for k in range(i, mini(i + 2, _stages.size())):
			var gst: Dictionary = _stages[k]
			var g := Markers.gate(12.0, col if k == i else Color(0.7, 0.75, 0.8))
			add_child(g)
			g.global_position = gst.pos
			g.rotation.y = float(gst.get("yaw", 0.0))
			if k == i:
				g.set_script(load("res://gameplay/jobs/bobber.gd"))
				g.pop_in()
			_stage_nodes.append(g)
	else:
		var hud_present: bool = get_parent() != null and get_parent().get("hud") != null
		var ring := Markers.ring(st.radius, col, "" if hud_present else st.get("icon", ""))
		add_child(ring)
		ring.global_position = st.pos
		ring.pop_in()
		_stage_nodes.append(ring)
	_on_stage_enter(i, st)
	_guide.set_target(st.pos, col)
	Events.objective_changed.emit(_objective_text(), st.get("icon", TYPES[active.type].icon))
	Events.nav_target_changed.emit(st.pos)
	if i > 0:
		Events.job_stage_changed.emit(_public(active))

func _objective_text() -> String:
	var st: Dictionary = _stages[active.stage]
	var t: String = st.text
	if active.has("par"):
		# the time to beat, until it's gone: then just the clock, so being slow never feels like failing
		t += "  ·  %s" % _fmt_time(active.elapsed)
		if active.elapsed <= active.par:
			t += " / %s" % _fmt_time(active.par)
	return t

func _fmt_time(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]

func _complete_stage() -> void:
	var i: int = active.stage
	var st: Dictionary = _stages[i]
	_on_stage_done(i, st)
	if i + 1 < _stages.size():
		GP.sfx("checkpoint" if active.type == "cruise" else "coin_pickup", player.global_position, -4.0)
		_enter_stage(i + 1)
	else:
		_finish()

func _finish() -> void:
	var plan: Dictionary = active.plan
	var stars := 0
	var medal := ""
	var gold: bool = active.bumps <= 1
	if plan.get("par", false):
		var par: float = active.par
		if active.type == "cruise":
			if active.elapsed <= par:
				medal = "gold"
			elif active.elapsed <= par * 1.3:
				medal = "silver"
			else:
				medal = "bronze"
			gold = medal == "gold"
		else:
			gold = active.elapsed <= par
	if gold:
		stars = 1
	var coins: int = active.coins
	var xp: int = active.xp
	var bonus := 0
	if stars > 0:
		bonus = int(round(coins * 0.25 / 5.0) * 5)
	elif medal == "silver":
		bonus = int(round(coins * 0.1 / 5.0) * 5)
	coins += bonus
	if stars > 0:
		xp = int(xp * 1.1)
	active.medal = medal
	var reward := {"coins": coins, "xp": xp, "stars": stars, "medal": medal, "bonus_coins": bonus,
		"timed": active.has("par"), "missed": int(round(active.coins * 0.25 / 5.0) * 5) if stars == 0 and not active.has("par") else 0}
	var j := _public(active)
	_on_job_end(true)
	_cleanup_job()
	Game.add_coins(coins)
	Game.add_xp(xp)
	VehicleFX.sparkle(self, player.global_position + Vector3.UP * 2.5, Color(1.0, 0.85, 0.3), 36)
	GP.sfx("race_finish" if j.type == "cruise" else "lap_complete", player.global_position, -2.0)
	GP.haptic(60, 0.6)
	Events.objective_changed.emit("", "")
	Events.nav_target_changed.emit(null)
	Events.job_completed.emit(j, reward)
	_refresh_t = 2.5
	_offer_hold = 2.6

func _par_time(plan: Dictionary, type: String) -> float:
	var vmax := maxf(player.max_speed, 10.0)
	var holds := 0.0
	for s in plan.stages:
		holds += float(s.hold) + 2.0
	var dist: float = plan.distance
	if type == "cruise":
		return dist / (vmax * 0.72) + 4.0
	return dist / (vmax * 0.55) + holds + 12.0

func _cleanup_job() -> void:
	for n in _stage_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_stage_nodes.clear()
	for n in _job_props:
		if is_instance_valid(n):
			_pop_free(n)
	_job_props.clear()
	for n in _cargo:
		if is_instance_valid(n):
			_pop_free(n)
	_cargo.clear()
	for k in _kids:
		if is_instance_valid(k):
			_pop_free(k)
	_kids.clear()
	if _tow_car and is_instance_valid(_tow_car):
		_pop_free(_tow_car)
	_tow_car = null
	if _smoke and is_instance_valid(_smoke):
		_smoke.emitting = false
		get_tree().create_timer(3.5).timeout.connect(_smoke.queue_free)
	_smoke = null
	if _spray and is_instance_valid(_spray):
		_spray.queue_free()
	_spray = null
	_loop.stop()
	if player and player.model:
		player.model.set_beacons(false)
	_guide.set_target(null)
	_stages = []
	active = {}
	_set_pins_visible(true)

func _set_pins_visible(v: bool) -> void:
	for id in _pins:
		var p: Node3D = _pins[id]
		if is_instance_valid(p):
			var tw := p.create_tween()
			var show := v and not GP.on_foot              # nothing to pick up on foot: they'd only hide people
			if show:
				p.visible = true
			tw.tween_property(p, "scale", Vector3.ONE if show else Vector3.ONE * 0.01, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT if show else Tween.EASE_IN)
			if not show:
				tw.tween_callback(p.hide)
		for n in _offer_props.get(id, []):
			if is_instance_valid(n):
				n.visible = v

func _on_bumped(strength: float) -> void:
	if not active.is_empty() and strength > 0.15:
		active.bumps += 1

# ====================================================================== per-type flavour
func _on_job_begin(props: Array) -> void:
	var t: String = active.type
	var plan: Dictionary = active.plan
	match t:
		"parcel":
			_load_cargo("parcel", plan.get("count", 1))
			GP.sfx("trunk_close", player.global_position)
		"taxi":
			for b in props:
				_hop_into_car(b)
			GP.sfx("door_open_01", player.global_position)
			get_tree().create_timer(0.6).timeout.connect(func(): GP.sfx("door_close_02", player.global_position))
		"tow":
			if not props.is_empty():
				_tow_car = props[0]
				(_tow_car as VehicleModel).set_hazard(true)
				if _tow_car.has_node("Solid"):
					_tow_car.get_node("Solid").queue_free()
				for c in _tow_car.get_children():
					if c is CPUParticles3D:
						c.emitting = false
				GP.sfx("handbrake_on", player.global_position)
		"fire":
			_play_loop("fire_truck_loop", -10.0)
			player.model.set_beacons(true, Color(1.0, 0.2, 0.15), Color(1.0, 0.75, 0.2))
		"patrol":
			GP.sfx("siren_chirp_01", player.global_position)
			player.model.set_beacons(true)
		"icecream":
			_play_loop("ice_cream_van_loop", -4.0)
		"farm":
			_load_cargo(plan.get("cargo", "crate"), 3)
			GP.sfx("truck_tailgate", player.global_position)
		"haul":
			_load_cargo("material", 3)
			GP.sfx("truck_tailgate", player.global_position)
		"cruise":
			GP.sfx("countdown_go", player.global_position)
	for p in props:
		if is_instance_valid(p) and p != _tow_car and t != "taxi":
			_pop_free(p)

func _on_stage_enter(_i: int, st: Dictionary) -> void:
	var p: Vector3 = st.get("spot", st.pos)
	if st.get("kids", false):
		for k in _rng.randi_range(4, 6):
			var b := Markers.bean(-1, 0.95)
			add_child(b)
			var a := _rng.randf() * TAU
			var r := _rng.randf_range(1.0, 3.5)
			b.global_position = p + Vector3(cos(a) * r, 0, sin(a) * r)
			_face(b, st.pos)
			_pop_in(b)
			b.set_meta("home", b.global_position)
			_solid(b)
			_kids.append(b)
	if st.get("riders", false):
		for k in _rng.randi_range(1, 3):
			var b := Markers.bean()
			add_child(b)
			b.global_position = p + Vector3(_rng.randf_range(-2.5, 2.5), 0, _rng.randf_range(-2.5, 2.5))
			_face(b, player.global_position)
			_pop_in(b)
			_job_props.append(b)
			b.set_meta("rider", true)
			_solid(b)
	if st.get("npc", false):
		var b := Markers.bean()
		add_child(b)
		b.global_position = p + Vector3(1.5, 0, 1.0)
		_face(b, player.global_position)
		_pop_in(b)
		var ic := Markers.icon_sprite("quest-marker", 1.1)
		b.add_child(ic)
		ic.position.y = 2.3
		_job_props.append(b)
		b.set_meta("npc", true)
		_solid(b)
	if st.get("smoke", false) and _smoke == null:
		_smoke = Markers.smoke()
		add_child(_smoke)
		var sp: Vector3 = st.get("smoke_at", p)
		_smoke.global_position = sp + Vector3(0, 1.2, 0)
		_smoke.emitting = true

func _on_stage_done(_i: int, st: Dictionary) -> void:
	var p: Vector3 = st.get("spot", st.pos)
	match active.type:
		"parcel":
			if not _cargo.is_empty():
				var c: Node3D = _cargo.pop_back()
				_toss(c, p + Vector3(0, 0.5, 0))
			GP.sfx("trunk_open", p)
		"taxi":
			var b := Markers.bean()
			add_child(b)
			b.global_position = player.global_position + player.global_transform.basis.x * 1.8
			_pop_in(b)
			_wander_off(b, p + Vector3(_rng.randf_range(-3, 3), 0, _rng.randf_range(-3, 3)))
			GP.sfx("door_open_01", p)
		"tow":
			if _tow_car:
				var car := _tow_car
				_tow_car = null
				(car as VehicleModel).set_hazard(false)
				var tw := car.create_tween()
				tw.tween_property(car, "global_position", p + Vector3(0, 0, 0), 1.0).set_trans(Tween.TRANS_SINE)
				tw.tween_callback(func(): VehicleFX.sparkle(self, car.global_position + Vector3.UP * 1.5, Color(0.6, 1.0, 0.7)))
				tw.tween_interval(0.6)
				tw.tween_callback(func(): _pop_free(car))
				GP.sfx("impact_wrench_01", p)
		"icecream":
			for k in _kids:
				if is_instance_valid(k):
					var cone := _cone()
					k.add_child(cone)
					cone.position = Vector3(0.35, 1.1, -0.2)
					_hop(k, 3)
					_pop_free_later(k, 2.5)
			_kids.clear()
			GP.sfx("coin_pickup", p)
		"fire":
			if _smoke:
				_smoke.emitting = false
			if _spray:
				_spray.emitting = false
			VehicleFX.sparkle(self, p + Vector3.UP * 3.0, Color(0.6, 0.85, 1.0), 30)
			_loop.stop()
		"patrol":
			for b in _job_props.duplicate():
				if is_instance_valid(b) and b.has_meta("npc"):
					var ic := b.get_node_or_null("Icon") as Sprite3D
					if ic:
						ic.texture = GP.icon("heart")
					_hop(b, 2)
					_pop_free_later(b, 2.0)
					_job_props.erase(b)
			GP.sfx("siren_chirp_02", p, -4.0)
		"bus":
			GP.sfx("air_brake_01", p, -3.0)
			GP.sfx("bus_door_open", p)
			for b in _job_props.duplicate():
				if is_instance_valid(b) and b.has_meta("rider"):
					_hop_into_car(b)
					_job_props.erase(b)
			if _i > 0 and _rng.randf() < 0.8:
				for k in _rng.randi_range(1, 2):
					var b := Markers.bean()
					add_child(b)
					b.global_position = player.global_position + player.global_transform.basis.x * 2.0
					_pop_in(b)
					_wander_off(b, p + Vector3(_rng.randf_range(-6, 6), 0, _rng.randf_range(-6, 6)))
			get_tree().create_timer(0.9).timeout.connect(func(): GP.sfx("bus_door_close", player.global_position))
		"farm", "haul":
			for c in _cargo:
				_toss(c, p + Vector3(_rng.randf_range(-1.5, 1.5), 0.4, _rng.randf_range(-1.5, 1.5)))
			_cargo.clear()
			GP.sfx("truck_tailgate", p)
		"cruise":
			pass
	VehicleFX.sparkle(self, p + Vector3.UP * 1.5)

func _on_job_end(_ok: bool) -> void:
	pass

# ---------------------------------------------------------------- prop helpers
func _load_cargo(kind: String, n: int) -> void:
	var m := player.model
	var top := m.aabb.end.y if m else 1.5
	for i in n:
		var c := Markers.parcel(kind)
		player.visual.add_child(c)
		var z := (i - (n - 1) * 0.5) * (0.75 if kind != "material" else 0.5)
		if m and m.size.z > 5.5:
			z += m.size.z * 0.18
		c.position = Vector3(0, top + 0.25 + (0.05 * i), z)
		c.rotation.y = _rng.randf_range(-0.3, 0.3)
		c.scale = Vector3.ONE * 0.01
		var tw := c.create_tween()
		tw.tween_interval(i * 0.12)
		tw.tween_property(c, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_cargo.append(c)

func _toss(c: Node3D, to: Vector3) -> void:
	if not is_instance_valid(c):
		return
	var from := c.global_position
	var gx := c.global_transform
	c.get_parent().remove_child(c)
	add_child(c)
	c.global_transform = gx
	var tw := c.create_tween()
	tw.tween_method(func(t: float):
		if is_instance_valid(c):
			c.global_position = from.lerp(to, t) + Vector3.UP * sin(t * PI) * 2.5
			c.rotation.y += 0.15
	, 0.0, 1.0, 0.55)
	tw.tween_interval(0.5)
	tw.tween_property(c, "scale", Vector3.ONE * 0.01, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(c.queue_free)

func _hop_into_car(b: Node3D) -> void:
	if not is_instance_valid(b):
		return
	if b is Citizen:
		(b as Citizen).be_solid(false)
	var from := b.global_position
	var tw := b.create_tween()
	tw.tween_method(func(t: float):
		if is_instance_valid(b) and is_instance_valid(player):
			b.global_position = from.lerp(player.global_position, t) + Vector3.UP * sin(t * PI) * 1.5
	, 0.0, 1.0, 0.5)
	tw.parallel().tween_property(b, "scale", Vector3.ONE * 0.1, 0.5).set_ease(Tween.EASE_IN)
	tw.tween_callback(b.queue_free)

func _solid(b: Node3D) -> void:
	if b is Citizen:
		(b as Citizen).be_solid()

func _wander_off(b: Node3D, to: Vector3) -> void:
	_face(b, to)
	var tw := b.create_tween()
	tw.tween_property(b, "global_position", to, 1.6).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func(): _hop(b, 2))
	tw.tween_interval(1.4)
	tw.tween_callback(func(): _pop_free(b))

func _hop(b: Node3D, times: int) -> void:
	if not is_instance_valid(b):
		return
	var y := b.position.y
	var tw := b.create_tween()
	for i in times:
		tw.tween_property(b, "position:y", y + 0.6, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(b, "position:y", y, 0.16).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)

func _pop_in(n: Node3D) -> void:
	var s := n.scale
	n.scale = s * 0.01
	var tw := n.create_tween()
	tw.tween_property(n, "scale", s, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _pop_free(n: Node3D) -> void:
	if not is_instance_valid(n):
		return
	var tw := n.create_tween()
	tw.tween_property(n, "scale", n.scale * 1.15, 0.08)
	tw.tween_property(n, "scale", Vector3.ONE * 0.01, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(n.queue_free)

func _pop_free_later(n: Node3D, t: float) -> void:
	get_tree().create_timer(t).timeout.connect(func(): _pop_free(n))

func _cone() -> Node3D:
	var root := Node3D.new()
	var c := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.12
	cm.bottom_radius = 0.0
	cm.height = 0.3
	c.mesh = cm
	c.material_override = GP.mat(Color(0.9, 0.7, 0.4))
	root.add_child(c)
	var s := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.13
	sm.height = 0.26
	s.mesh = sm
	s.material_override = GP.mat([Color(1.0, 0.7, 0.8), Color(0.98, 0.95, 0.85), Color(0.6, 0.4, 0.3), Color(0.7, 0.95, 0.75)][_rng.randi() % 4])
	s.position.y = 0.17
	root.add_child(s)
	return root

func _play_loop(name: String, vol: float) -> void:
	var s := GP.stream(name)
	if s == null:
		return
	if s is AudioStreamOggVorbis:
		s = s.duplicate()
		s.loop = true
	elif s is AudioStreamWAV:
		s = s.duplicate()
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		if s.loop_end <= 0:
			s.loop_end = int(s.get_length() * s.mix_rate)
	_loop.stream = s
	_loop.volume_db = vol
	_loop.bus = &"SFX"
	_loop.play()

# ====================================================================== tick
func _physics_process(delta: float) -> void:
	if player == null:
		return
	_refresh_t -= delta
	if _refresh_t <= 0.0:
		_refresh_t = 4.0
		_return_parked()
		if active.is_empty():
			_ensure_offers()
	_rotate_t += delta
	if _rotate_t > 120.0 and active.is_empty() and offers.size() >= MIN_OFFERS:
		# keep the board fresh: retire the offer farthest from the player
		_rotate_t = 0.0
		var far_id := ""
		var far_d := 0.0
		for o in offers:
			var d := GP.flat_dist(o.pos, player.global_position)
			if d > far_d and d > 80.0 and o.type != story_type:
				far_d = d
				far_id = o.id
		if far_id != "":
			_remove_offer(far_id)
			_refresh_t = 0.5
	if _loop.playing:
		_loop.global_position = player.global_position
	_offer_hold -= delta
	if active.is_empty():
		if _offer_hold <= 0.0:
			_check_nearby()
	else:
		_tick_job(delta)

func _check_nearby() -> void:
	var best := ""
	var bd := OFFER_RADIUS if not GP.on_foot else 0.0       # jobs are for the car
	for o in offers:
		var d := GP.flat_dist(o.pos, player.global_position)
		if d < bd:
			bd = d
			best = o.id
	if best != _nearby_id:
		_nearby_id = best
		if best == "":
			Events.job_offer_nearby.emit(null)
		else:
			Events.job_offer_nearby.emit(get_offer(best))
			GP.haptic(15, 0.2)
	for id in _pins:
		var pin = _pins[id]
		if is_instance_valid(pin):
			pin.highlight = 1.0 if id == _nearby_id else 0.0

func _tick_job(delta: float) -> void:
	active.elapsed += delta
	_obj_t -= delta
	if active.has("par") and _obj_t <= 0.0:
		_obj_t = 1.0
		Events.objective_tick.emit(_objective_text())
	var st: Dictionary = _stages[active.stage]
	var d := GP.flat_dist(player.global_position, st.pos)
	var inside: bool = d < float(st.radius) + (1.5 if st.kind != "gate" else 0.0)
	var kmh := player.kmh
	_speed_hint_cd -= delta
	_inside_t = _inside_t + delta if inside else 0.0
	var pushing := _inside_t > 0.7 and player.throttle > 0.5       # still on the gas in the ring, not just arriving
	match st.kind:
		"arrive":
			if inside and kmh < 22.0:
				_complete_stage()
				return
			elif pushing and _speed_hint_cd <= 0.0:
				_speed_hint_cd = 4.0
				Events.toast.emit("Ease off to stop in the ring", "hint")
		"hold":
			if inside and kmh < 6.0:
				_hold_t += delta
			else:
				_hold_t = maxf(0.0, _hold_t - delta * 0.5)
				if pushing and _speed_hint_cd <= 0.0 and kmh >= 6.0:
					_speed_hint_cd = 4.0
					Events.toast.emit("Lift your thumb to stop in the ring", "hint")
			_set_ring_progress(_hold_t / maxf(float(st.hold), 0.01))
			if active.type == "fire":
				_update_spray(inside and kmh < 6.0, st.get("smoke_at", st.get("spot", st.pos)), _hold_t / float(st.hold))
			if _hold_t >= float(st.hold):
				_complete_stage()
				return
		"slow":
			if inside and kmh < 24.0:
				_hold_t += delta
			_set_ring_progress(_hold_t / maxf(float(st.hold), 0.01))
			if _hold_t >= float(st.hold):
				_complete_stage()
				return
		"gate":
			if d < float(st.radius):
				_complete_stage()
				return
	_animate_kids(delta)
	if _tow_car and is_instance_valid(_tow_car):
		_update_tow(delta)

func _set_ring_progress(p: float) -> void:
	for n in _stage_nodes:
		if is_instance_valid(n) and "highlight" in n:
			n.highlight = clampf(p, 0.0, 1.0)
			var disc := n.get_node_or_null("Disc") as MeshInstance3D
			if disc and disc.material_override:
				var m := disc.material_override as StandardMaterial3D
				m.albedo_color.a = 0.1 + 0.3 * clampf(p, 0.0, 1.0)

func _update_spray(on: bool, target: Vector3, progress: float) -> void:
	if _spray == null and on:
		_spray = Markers.spray()
		add_child(_spray)
		GP.sfx("puddle_splash_02", player.global_position, -2.0)
	if _spray:
		_spray.emitting = on
		var origin := player.global_position + Vector3.UP * (player.model.size.y + 0.3)
		_spray.global_position = origin
		var to := target + Vector3.UP * 2.0 - origin
		_spray.direction = to.normalized()
		var dist := to.length()
		var v := sqrt(maxf(dist, 1.0) * 9.0)
		_spray.initial_velocity_min = v * 0.95
		_spray.initial_velocity_max = v * 1.1
	if _smoke:
		var k := clampf(1.0 - progress * 0.85, 0.15, 1.0)
		_smoke.scale_amount_min = k
		_smoke.scale_amount_max = k

func _animate_kids(_delta: float) -> void:
	if _kids.is_empty():
		return
	var t := Time.get_ticks_msec() * 0.001
	for i in _kids.size():
		var k: Node3D = _kids[i]
		if not is_instance_valid(k):
			continue
		var home: Vector3 = k.get_meta("home")
		var near := GP.flat_dist(player.global_position, home) < 16.0
		var y := absf(sin(t * 7.0 + i * 1.3)) * 0.4 if near else 0.0
		var clear := PropPhysics.push_out(home, 0.4, true)      # shuffle back from the van's bumper
		if clear != home:
			home = clear
			k.set_meta("home", home)
		k.global_position = Vector3(home.x, home.y + y, home.z)
		if near:
			_face(k, player.global_position)

func _update_tow(delta: float) -> void:
	# Trailer model: towed car's front sits on the hitch; its rear axle trails behind.
	var car := _tow_car
	var vm := car as VehicleModel
	var car_len := vm.size.z if vm else 4.4
	var hitch := player.global_position - player.forward() * (player.half_length() + 0.5)
	hitch.y = player.global_position.y
	if not car.has_meta("rear"):
		car.set_meta("rear", hitch - player.forward() * car_len * 0.9)
		car.set_meta("blend", 0.0)
	var rear: Vector3 = car.get_meta("rear")
	var to := hitch - rear
	to.y = 0.0
	if to.length() < 0.05:
		return
	var dir := to.normalized()
	rear = hitch - dir * (car_len * 0.9)
	car.set_meta("rear", rear)
	var blend: float = minf(1.0, float(car.get_meta("blend")) + delta * 1.4)
	car.set_meta("blend", blend)
	var want_pos := (hitch + rear) * 0.5 - dir * (car_len * 0.05)
	want_pos.y = player.global_position.y + 0.25
	var want_yaw := atan2(-dir.x, -dir.z)
	var k := 1.0
	if blend < 1.0:
		# hop over to the hook in a little arc
		k = 1.0 - exp(-7.0 * delta)
		want_pos.y += sin(blend * PI) * 2.2
	car.global_position = car.global_position.lerp(want_pos, k)
	car.rotation.y = lerp_angle(car.rotation.y, want_yaw, k)
	car.rotation.x = lerpf(car.rotation.x, 0.09, k)        # front lifted onto the tow hook
	if vm:
		vm.animate(delta, player.speed, 0.0)

## A kerbside parked car sitting on (or right in front of) a stage target would leave you nudging
## its bumper forever: tow it away while the job needs the spot, and bring it back later once you're
## well clear.
var _towed: Array = []
func _clear_parked(at: Vector3) -> void:
	var town := get_tree().get_first_node_in_group("town")
	if town == null:
		return
	var parked := town.find_child("ParkedCars", true, false)
	if parked == null:
		return
	for c in parked.get_children():
		var n3 := c as Node3D
		if n3 == null or not n3.visible or GP.flat_dist(n3.global_position, at) > 8.0:
			continue
		n3.visible = false
		if n3 is CollisionObject3D:
			(n3 as CollisionObject3D).collision_layer = 0
		if n3.is_in_group("road_obstacle"):
			n3.remove_from_group("road_obstacle")
		_towed.append(n3)

## Put towed cars back once you're well away and no job stage needs the spot.
func _return_parked() -> void:
	var me := GP.actor_pos(player)
	for n in _towed.duplicate():
		if not is_instance_valid(n):
			_towed.erase(n)
			continue
		var n3 := n as Node3D
		if GP.flat_dist(n3.global_position, me) < 45.0:
			continue
		if not active.is_empty() and active.get("target") is Vector3 and GP.flat_dist(n3.global_position, active.target) < 9.0:
			continue
		if offers.any(func(o): return GP.flat_dist(n3.global_position, o.pos) < 9.0):
			continue
		n3.visible = true
		if n3 is CollisionObject3D:
			(n3 as CollisionObject3D).collision_layer = GP.LAYER_WORLD
		if n3.has_meta("half"):
			n3.add_to_group("road_obstacle")
		_towed.erase(n)
