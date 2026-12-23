extends Node
## On-foot errands and chatting. Errand givers (a bobbing "!" over their head) wait outside shops,
## farms, docks, building sites and hangars in open districts. Talk to them to help out:
##
##   load    - carry crates / buckets / suitcases from a pallet onto a parked truck's bed; each one
##             lands in its own spot so you watch the truck fill up, then it honks and drives off.
##   van     - toss parcels into the back of the post van (light, grab three at a time).
##   stock   - stack a delivery on a pallet by the shop / barn / shed door; at the end it's carried in.
##   roundup - escaped hens, ducklings or piglets scatter and run from you. Sprint, scoop one up and
##             pop it in the pen.
##   deliver - a post round: walk the neighborhood and drop letters / bouquets / lunchboxes into the
##             mailboxes (flags pop up as you go).
##   chop    - borrow an axe, fell the ribboned trees nearby (stand by one to swing), carry the logs
##             back to the giver's woodpile.
##   defend  - borrow the district's foam blaster and keep zombies away from the giver's door for a
##             few waves; it aims and fires by itself (DefendJob).
##
## Every errand has a par time: beat it for a speedy tip. Pick up by walking into the pile / animal,
## put down by walking into the glowing drop spot. Regular townsfolk can be chatted with ("Say hi").
## Data: data/errands.json, data/chatter.json. Props: ErrandProps.

const MAX_GIVERS := 4
const TALK_RANGE := 2.8
const CHAT_RANGE := 2.4
const PILE_RANGE := 1.5          # walk this close to the pile to grab
const LOOSE_RANGE := 1.35
const DROP_RANGE := 1.9
const CATCH_RANGE := 0.95
const STOP_RANGE := 2.3
const COOLDOWN := 240.0
const GIVE_UP_RANGE := 170.0
const COL_DROP := Color(0.23, 0.78, 0.72)

## Bed of each open-backed vehicle, in model space (front is -Z): floor height, z range, half width.
const BEDS := {
	"truck_021": {"y": 0.90, "z0": -0.85, "z1": 2.9, "hw": 1.05},
	"car_026": {"y": 1.15, "z0": 0.2, "z1": 2.45, "hw": 0.82},
	"car_009": {"y": 0.98, "z0": 1.05, "z1": 2.7, "hw": 0.88},
	"bike_001": {"y": 0.76, "z0": 0.05, "z1": 1.12, "hw": 0.5},
}

var main: Node
var givers := {}                 # errand id -> {tpl, spot, npc, bubble, pos}
var cooldown := {}               # errand id -> seconds left
var active := {}                 # the running errand (see _start)
var _interact := ["", ""]        # [kind, label]
var _talk_target: Variant = null
var _refill_t := 2.0
var _t := 0.0
var _arrow: Node3D
var story_errand := ""           # story mode: this giver must be out there (StoryManager)
var _held: Array = []            # what's in our arms (bottom first); items or one animal
static var _hinted := {}

func setup(m: Node) -> void:
	main = m
	Events.request_walker_interact.connect(_on_interact)
	Events.district_unlocked.connect(func(_d): _refill_t = 0.5)
	_arrow = _make_arrow()
	add_child(_arrow)
	_arrow.visible = false

# ------------------------------------------------------------------ givers
func _refill() -> void:
	_place_story_giver()
	if givers.size() >= MAX_GIVERS or main.town == null or not main.town.has_method("get_spots"):
		return
	var pool := []
	for t in Game.table("errands"):
		var id: String = t.id
		if givers.has(id) or cooldown.get(id, 0.0) > 0.0 or (not active.is_empty() and active.tpl.id == id):
			continue
		if not Game.is_district_unlocked(t.district) and not GP.debug_all_districts:
			continue
		pool.append(t)
	pool.shuffle()
	for t in pool:
		if givers.size() >= MAX_GIVERS:
			break
		var spots: Array = main.town.get_spots(t.spot, t.district)
		if spots.is_empty():
			spots = main.town.get_spots(t.spot)
		if spots.is_empty():
			continue
		var sp: Dictionary = spots[randi() % spots.size()]
		if _spot_taken(sp.pos):
			continue
		_spawn_giver(t, sp)

## The story's next errand is always waiting, somewhere a short drive from where you are now.
func _place_story_giver() -> void:
	if story_errand == "" or givers.has(story_errand) or main.town == null:
		return
	if not active.is_empty() and active.tpl.id == story_errand:
		return
	var tpl := {}
	for t in Game.table("errands"):
		if t.id == story_errand:
			tpl = t
	if tpl.is_empty():
		return
	cooldown.erase(story_errand)
	var spots: Array = main.town.get_spots(tpl.spot, tpl.district)
	if spots.is_empty():
		spots = main.town.get_spots(tpl.spot)
	if spots.is_empty():
		return
	var me := GP.actor_pos(main.player)
	var best: Dictionary = {}
	var bd := INF
	for s in spots:
		var d := absf(GP.flat_dist(s.pos, me) - 60.0) + (200.0 if _spot_taken(s.pos) else 0.0) + (90.0 if GP.district_at(s.pos) != str(tpl.district) else 0.0)
		if d < bd:
			bd = d
			best = s
	_spawn_giver(tpl, best)
	var b: Label3D = givers[story_errand].bubble
	b.modulate = UIKit.CORAL
	b.outline_modulate = Color.WHITE

func _spot_taken(p: Vector3) -> bool:
	for g in givers.values():
		if (g.pos as Vector3).distance_to(p) < 14.0:
			return true
	return not active.is_empty() and (active.giver_pos as Vector3).distance_to(p) < 20.0

func _spawn_giver(t: Dictionary, sp: Dictionary) -> void:
	var npc := Citizen.make(absi(hash(str(t.giver))), 1.0, "", str(t.get("stem", "")))
	add_child(npc)
	var pos := pavement_spot(sp)
	npc.global_position = pos
	npc.be_solid()
	npc.rotation.y = float(sp.get("yaw", 0.0))
	if main.jobs and str(t.id) == story_errand:
		main.jobs.clear_story_giver.call_deferred()
	var bubble := Label3D.new()
	bubble.text = "!"
	bubble.font_size = 160
	bubble.outline_size = 36
	bubble.modulate = Color("#ffc145")
	bubble.outline_modulate = Color("#2d3142")
	bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bubble.no_depth_test = true
	bubble.pixel_size = 0.006
	add_child(bubble)
	bubble.global_position = pos + Vector3.UP * 2.6
	givers[t.id] = {"tpl": t, "spot": sp, "npc": npc, "bubble": bubble, "pos": pos}

func _remove_giver(id: String, fade := true) -> void:
	if not givers.has(id):
		return
	var g: Dictionary = givers[id]
	givers.erase(id)
	if is_instance_valid(g.bubble):
		g.bubble.queue_free()
	if is_instance_valid(g.npc):
		if fade:
			var tw: Tween = g.npc.create_tween()
			tw.tween_interval(3.0)
			tw.tween_property(g.npc, "scale", Vector3.ONE * 0.01, 0.4)
			tw.tween_callback(g.npc.queue_free)
		else:
			g.npc.queue_free()

## Tests: put a giver for errand `id` right next to `near` (replacing any other givers).
func force_giver(id: String, near: Vector3) -> bool:
	var tpl := {}
	for t in Game.table("errands"):
		if t.id == id:
			tpl = t
	if tpl.is_empty():
		return false
	for gid in givers.keys():
		_remove_giver(gid, false)
	cooldown.erase(id)
	var spots: Array = main.town.get_spots(tpl.spot, tpl.district)
	if spots.is_empty():
		spots = main.town.get_spots(tpl.spot)
	if spots.is_empty():
		return false
	var best: Dictionary = spots[0]
	for s in spots:
		if GP.flat_dist(s.pos, near) < GP.flat_dist(best.pos, near):
			best = s
	_spawn_giver(tpl, best)
	_refill_t = 9999.0
	return true

# ------------------------------------------------------------------ frame
func _process(delta: float) -> void:
	_t += delta
	for id in cooldown.keys():
		cooldown[id] -= delta
		if cooldown[id] <= 0.0 or id == story_errand:
			cooldown.erase(id)
	_refill_t -= delta
	if _refill_t <= 0.0:
		_refill_t = 6.0
		_refill()
	for g in givers.values():
		if is_instance_valid(g.bubble):
			g.bubble.global_position = (g.pos as Vector3) + Vector3.UP * (2.6 + sin(_t * 3.0) * 0.12)
	if not active.is_empty():
		_tick_errand(delta)
	_update_arrow()
	_update_interact()

func _physics_process(delta: float) -> void:
	if not active.is_empty() and active.kind == "roundup":
		_tick_animals(delta)

func _walker() -> PlayerWalker:
	return main.walker if main and main.walker and is_instance_valid(main.walker) else null

func _update_interact() -> void:
	var w := _walker()
	var kind := ""
	var label := ""
	_talk_target = null
	var busy_fighting: bool = not active.is_empty() and active.kind == "defend"
	if w and _held.is_empty() and not busy_fighting and w.input_enabled:
		var best := TALK_RANGE
		for id in givers:
			var d: float = GP.flat_dist(givers[id].pos, w.global_position)
			if d < best:
				best = d
				kind = "talk"
				label = "Talk to %s" % str(givers[id].tpl.giver).get_slice(" the ", 0)
				_talk_target = id
		if kind == "" and main.peds and active.is_empty():       # no small talk in the middle of an errand
			var bd := CHAT_RANGE
			for b in main.peds.beans:
				if is_instance_valid(b.node) and GP.flat_dist(b.node.global_position, w.global_position) < bd:
					bd = GP.flat_dist(b.node.global_position, w.global_position)
					kind = "chat"
					label = "Say hi"
					_talk_target = b
	if kind != _interact[0] or label != _interact[1]:
		_interact = [kind, label]
		Events.walker_interact_changed.emit(kind, label)

# ------------------------------------------------------------------ talking
func _on_interact() -> void:
	var w := _walker()
	if w == null:
		return
	match _interact[0]:
		"talk":
			if _talk_target is String and givers.has(_talk_target):
				_talk(_talk_target)
		"chat":
			if _talk_target is Dictionary:
				_chat(_talk_target)

func _face(n: Node3D, at: Vector3) -> void:
	var to := at - n.global_position
	n.rotation.y = atan2(-to.x, -to.z)

func _talk(id: String) -> void:
	var g: Dictionary = givers[id]
	var t: Dictionary = g.tpl
	_face(g.npc, _walker().global_position)
	if not active.is_empty():
		Events.dialog.emit(t.giver, "Looks like your hands are full with another errand. Come back after!", ["OK"], func(_i): pass)
		return
	if main.jobs and not main.jobs.active.is_empty():
		Events.dialog.emit(t.giver, "Finish your %s first, then come and see me!" % str(main.jobs.active.get("title", "job")), ["OK"], func(_i): pass)
		return
	if id == story_errand:               # you've just talked it through in the story: straight to work
		_start(id)
		return
	var reward := "\n+%d coins, +%d XP. Be quick for a tip!" % [_coins(t), _xp(t)]
	Events.dialog.emit(t.giver, str(t.ask) + reward, ["Sure, I'll help!", "Maybe later"], func(i: int) -> void:
		if i == 0 and givers.has(id):
			_start(id))

func _chat(b: Dictionary) -> void:
	var n: Node3D = b.node
	_face(n, _walker().global_position)
	b.wait = maxf(float(b.get("wait", 0.0)), 3.5)
	if n.has_method("cheer"):
		n.cheer()
	var lines := _chatter(GP.district_at(n.global_position))
	_chat_i = (_chat_i + 1 + randi() % maxi(1, lines.size() - 1)) % lines.size()      # never the same line twice running
	_say(str(lines[_chat_i]), 3.5, n)
	UIKit.play("pop")
	Game.add_stat("chats")

## What people in a district say. Once something's been fixed they talk about that instead ("after").
var _chat_i := 0
func _chatter(d: String) -> Array:
	var all: Dictionary = Game.data.get("chatter", {})
	var lines: Array = (all.get(d, ["Hello there!"]) as Array).duplicate()
	var after: Dictionary = all.get("after", {})
	for id in after:
		var row: Array = after[id]              # [district, new line, old line it replaces]
		if str(row[0]) == d and (Game.is_restored(id) if id != "mansion" else Game.mansion_stage > 0):
			lines.append(row[1])
			for k in range(2, row.size()):
				lines.erase(row[k])
	return lines

func _coins(t: Dictionary) -> int:
	return int(round(float(t.get("coins", 60)) * (1.0 + 0.04 * (Game.level - 1)) / 5.0) * 5)

func _xp(t: Dictionary) -> int:
	return int(t.get("xp", 25))

# ------------------------------------------------------------------ geometry helpers
## Is a box (half extents, yaw) clear of buildings, props and traffic? Starts 0.3 m above `base`.
func _is_free(base: Vector3, half: Vector3, yaw := 0.0) -> bool:
	var space := get_viewport().world_3d.direct_space_state if get_viewport() else null
	if space == null:
		return true
	var q := PhysicsShapeQueryParameters3D.new()
	var bx := BoxShape3D.new()
	bx.size = half * 2.0
	q.shape = bx
	q.collision_mask = GP.LAYER_WORLD | GP.LAYER_TRAFFIC | GP.LAYER_PROPS
	q.transform = Transform3D(Basis(Vector3.UP, yaw), base + Vector3.UP * (half.y + 0.3))
	return space.intersect_shape(q, 1).is_empty()

func _first_free(cands: Array, half: Vector3, yaw := 0.0) -> Vector3:
	for c in cands:
		if _is_free(c, half, yaw) and _off_road(c, maxf(half.x, half.z)):
			return c
	for c in cands:
		if _off_road(c, maxf(half.x, half.z)):
			return c
	return cands[0]

## Not on the tarmac (props and pens belong on the pavement or the grass).
func _off_road(p: Vector3, margin := 0.5) -> bool:
	if main == null or main.town == null or main.town.roads == null:
		return true
	return main.town.roads.distance_to_road(Vector2(p.x, p.z)) > margin

## Town spots are where a car stops, so they're on the tarmac. People wait on the pavement beside them:
## step from the spot toward its building (or just away from the road) until we're clear of the kerb.
func pavement_spot(sp: Dictionary) -> Vector3:
	var p: Vector3 = sp.pos
	var road := GP.nearest_road(p)
	var dir := p - road
	if sp.get("building") is Vector3:
		dir = (sp.building as Vector3) - p
	dir.y = 0.0
	if dir.length() < 0.3:
		return p
	dir = dir.normalized()
	for i in 12:
		if _off_road(p, 1.3):
			break
		p += dir * 0.4
	return p

func _ground(p: Vector3, y: float) -> Vector3:
	return Vector3(p.x, y, p.z)

# ------------------------------------------------------------------ starting an errand
func _start(id: String) -> void:
	var g: Dictionary = givers[id]
	var t: Dictionary = g.tpl
	_remove_giver(id, false)
	var npc := Citizen.make(absi(hash(str(t.giver))), 1.0, "", str(t.get("stem", "")))
	add_child(npc)
	npc.global_position = g.pos
	npc.be_solid()
	var w := _walker()
	if w:
		_face(npc, w.global_position)
	var gp: Vector3 = g.pos
	var road := GP.nearest_road(gp)
	var side := Vector3(gp.x - road.x, 0, gp.z - road.z)        # road -> pavement
	var curb := side.length()
	side = side.normalized() if curb > 0.5 else Vector3.RIGHT
	var along := Vector3(side.z, 0, -side.x)
	var into := side
	var sp: Dictionary = g.spot
	if sp.get("building") is Vector3:
		var b: Vector3 = sp.building
		var d := Vector3(b.x - gp.x, 0, b.z - gp.z)
		if d.length() > 0.5:
			into = d.normalized()
	active = {"tpl": t, "kind": str(t.get("kind", "stock")), "giver": npc, "giver_pos": gp, "road": road,
		"side": side, "along": along, "into": into, "curb": curb, "props": [], "items": [], "pile": [],
		"loose": [], "placed": 0, "count": 0, "total": int(t.get("count", 4)), "t0": _t, "par": 60.0,
		"say_t": 0.0, "line_i": 0, "done": false}
	match active.kind:
		"load", "van":
			_setup_vehicle()
		"roundup":
			_setup_roundup()
		"deliver":
			if not _setup_deliver():
				active.kind = "stock"
				_setup_stock()
		"chop":
			_setup_chop()
		"defend":
			var job := DefendJob.new()
			add_child(job)
			active.job = job
			job.setup(self, active)
		_:
			_setup_stock()
	active.props.append(npc)
	_say(_opening_line(), 3.0)
	_announce()
	_hint_once()
	UIKit.play("confirm")

func _opening_line() -> String:
	match active.kind:
		"roundup": return "They went that way!"
		"deliver": return "Thank you so much!"
		"chop": return "Here's my axe. Mind your toes!"
		"defend": return "Here, take my %s!" % str(Gear.blaster(str(active.tpl.get("blaster", "popper"))).name)
		_: return "Over here!"

func _hint_once() -> void:
	var k: String = active.kind
	if _hinted.has(k):
		return
	_hinted[k] = true
	var text := ""
	match k:
		"load": text = "Walk into the pallet to grab, then into the glowing spot behind the truck"
		"van": text = "Parcels are light: grab up to three, then walk to the van's back doors"
		"stock": text = "Walk into the pile to grab, then into the glowing spot by the door"
		"roundup": text = "Push the stick all the way to sprint. Catch one, then carry it to the pen"
		"deliver": text = "Follow the arrow and walk up to each mailbox"
		"chop": text = "Stand next to a ribboned tree to chop it, then carry the logs to the woodpile"
		"defend": text = "Your blaster aims and fires by itself. Keep the zombies away from the door"
	Events.hud_hint.emit(text, "touch-hold", 6.0)

## Where the delivery was dumped: a good walk down the pavement from where it has to go (each trip
## should take a few seconds, not one step), preferring the `away` direction. Off the road, clear of
## things, and at least PILE_MIN_WALK from the drop spot.
const PILE_MIN_WALK := 10.0
func _pile_spot(drop: Vector3, away: Vector3) -> Vector3:
	var gp: Vector3 = active.giver_pos
	var into: Vector3 = active.into
	var along: Vector3 = active.along
	var dir := along if along.dot(away) >= 0.0 else -along
	var cands := []
	for d in [12.0, 14.0, 10.5, 16.0]:
		for s in [1.0, -1.0]:
			for k in [0.0, 1.2, -0.8, 2.4]:
				cands.append(gp + dir * s * d + into * k)
	for c in cands:
		if GP.flat_dist(c, drop) >= PILE_MIN_WALK and _is_free(c, Vector3(0.7, 0.6, 0.6)) and _off_road(c, 0.9):
			return _ground(c, gp.y)
	var best: Vector3 = cands[0]
	for c in cands:
		if _off_road(c, 0.9) and GP.flat_dist(c, drop) > GP.flat_dist(best, drop):
			best = c
	return _ground(best, gp.y)

## The delivery pile: a pallet stacked neatly with the items, on the pavement down from the giver.
func _make_pile(at: Vector3, yaw: float) -> void:
	var pal := ErrandProps.pallet()
	add_child(pal)
	pal.global_position = at
	pal.rotation.y = yaw
	active.props.append(pal)
	active.pile_node = pal
	_solid_prop(pal, [[Vector3(0, 0.45, 0), Vector3(1.15, 0.9, 0.95)]])
	var t: Dictionary = active.tpl
	for i in active.total:
		var it := ErrandProps.item(str(t.get("item", "box")), str(t.get("fill", "")))
		pal.add_child(it)
		it.transform = _grid_slot(i, it.get_meta("size"), Vector2(0.6, 0.5), float(pal.get_meta("top")))
		active.items.append(it)
		active.pile.append(it)

## Local transform of slot i in a grid laid over a rectangle (half extents hx, hz), stacking layers.
func _grid_slot(i: int, size: Vector3, half: Vector2, base_y: float, z_from_front := false) -> Transform3D:
	var cols := maxi(1, int(floor(half.x * 2.0 / (size.x + 0.04))))
	var rows := maxi(1, int(floor(half.y * 2.0 / (size.z + 0.04))))
	var per := cols * rows
	var layer := int(i / per)
	var k := i % per
	var c := k % cols
	var r := int(k / cols)
	var x := -half.x + (c + 0.5) * (half.x * 2.0 / cols)
	var z := -half.y + (r + 0.5) * (half.y * 2.0 / rows)
	if not z_from_front:
		z = -z
	var jitter := Basis(Vector3.UP, (randf() - 0.5) * 0.12)
	return Transform3D(jitter, Vector3(x, base_y + layer * (size.y + 0.01), z))

## Errand furniture is as solid as everything else in town. `boxes`: [centre, size] in the prop's space.
func _solid_prop(n: Node3D, boxes: Array) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = GP.LAYER_WORLD
	for b in boxes:
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = b[1]
		cs.shape = bx
		cs.position = b[0]
		body.add_child(cs)
	n.add_child(body)

func _drop_ring(at: Vector3, icon := "") -> Node3D:
	var r := Markers.ring(1.5, COL_DROP, icon, false)
	add_child(r)
	r.global_position = at + Vector3.UP * 0.04
	active.props.append(r)
	return r

func _setup_vehicle() -> void:
	var t: Dictionary = active.tpl
	var gp: Vector3 = active.giver_pos
	var side: Vector3 = active.side
	var along: Vector3 = active.along
	var road: Vector3 = active.road
	var vid: String = str(t.get("vehicle", "truck_021"))
	var root := Node3D.new()
	add_child(root)
	var vm := VehicleModel.new()
	root.add_child(vm)
	vm.setup(vid)
	var half: float = vm.size.z * 0.5
	var lane := clampf(float(active.curb) - 1.2 - vm.size.x * 0.5, 1.6, 2.6)
	# try both directions along the road; the truck's tail faces the giver, the pile is past the giver
	var dirn := 1.0
	var center := Vector3.ZERO
	for s in [1.0, -1.0]:
		center = road + side * lane + along * s * (half + 0.8)
		center.y = gp.y
		if _is_free(center, Vector3(vm.size.x * 0.5, 0.8, half), atan2(-along.x * s, -along.z * s)):
			dirn = s
			break
	center = road + side * lane + along * dirn * (half + 0.8)
	center.y = gp.y
	var fwd := along * dirn
	root.global_position = center
	root.rotation.y = atan2(-fwd.x, -fwd.z)
	var body := StaticBody3D.new()
	body.collision_layer = GP.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(vm.size.x * 0.9, vm.size.y, vm.size.z * 0.92)
	cs.shape = bx
	cs.position = Vector3(0, vm.size.y * 0.5, 0)
	body.add_child(cs)
	root.add_child(body)
	active.vehicle = root
	active.vehicle_model = vm
	root.add_to_group("road_obstacle")
	root.set_meta("half", Vector2(vm.size.x, vm.size.z) * 0.5)
	active.vehicle_body = body
	active.bed = BEDS.get(vid, {})
	var rear := center - fwd * half
	var drop := rear - fwd * 1.0 + side * 0.2
	drop.y = gp.y
	active.drop = drop
	_drop_ring(drop, "")
	# pile on the pavement, on the far side of the giver from the truck
	var pile_pos := _pile_spot(drop, -fwd)
	_make_pile(_ground(pile_pos, gp.y), atan2(-fwd.x, -fwd.z))
	active.props.append(root)
	var trips := ceili(float(active.total) / float(_cap()))
	active.par = 14.0 + trips * (2.0 * GP.flat_dist(pile_pos, drop) / 3.0 + 2.5)

func _setup_stock() -> void:
	var gp: Vector3 = active.giver_pos
	var into: Vector3 = active.into
	var along: Vector3 = active.along
	var yaw := atan2(-into.x, -into.z)
	var door := _first_free([gp + into * 1.6 + along * 1.4, gp + into * 1.0 + along * 1.6, gp - along * 1.8, gp + along * 2.4],
		Vector3(0.7, 0.6, 0.6), yaw)
	door.y = gp.y
	var pal := ErrandProps.pallet()
	add_child(pal)
	pal.global_position = door
	pal.rotation.y = yaw
	active.props.append(pal)
	active.dest = pal
	_solid_prop(pal, [[Vector3(0, 0.45, 0), Vector3(1.15, 0.9, 0.95)]])
	active.drop = door
	var ring := _drop_ring(door, "")
	ring.scale = Vector3.ONE * 1.15
	var pile_pos := _pile_spot(door, -along)
	_make_pile(_ground(pile_pos, gp.y), yaw)
	var trips := ceili(float(active.total) / float(_cap()))
	active.par = 14.0 + trips * (2.0 * GP.flat_dist(pile_pos, door) / 3.0 + 2.5)

func _setup_roundup() -> void:
	var gp: Vector3 = active.giver_pos
	var into: Vector3 = active.into
	var along: Vector3 = active.along
	var yaw := atan2(-into.x, -into.z) + PI       # opening (+Z) faces the pavement
	var cands := []
	for k in [0.6, 1.8, 3.2, 4.5]:
		for m in [3.6, -3.6, 6.0, -6.0, 9.0, -9.0]:
			cands.append(gp + into * k + along * m)
	var c := _first_free(cands, Vector3(1.7, 0.5, 1.7), yaw)
	c.y = gp.y
	var pen := ErrandProps.pen()
	add_child(pen)
	pen.global_position = c
	pen.rotation.y = yaw
	active.props.append(pen)
	active.pen = pen
	_solid_prop(pen, [[Vector3(0, 0.4, -1.6), Vector3(3.2, 0.8, 0.12)], [Vector3(-1.6, 0.4, 0), Vector3(0.12, 0.8, 3.2)],
		[Vector3(1.6, 0.4, 0), Vector3(0.12, 0.8, 3.2)], [Vector3(0, 0.4, 1.6), Vector3(3.2, 0.8, 0.12)]])
	active.drop = c
	active.animals = []
	var kind: String = str(active.tpl.get("animal", "chicken"))
	for i in active.total:
		var a: float = 0.6 + float(i) * TAU / float(active.total)
		var spot := c
		for tries in 8:
			var r := randf_range(5.0, 11.0)
			var p := c + Vector3(cos(a), 0, sin(a)) * r
			p.y = gp.y
			if _is_free(p, Vector3(0.3, 0.3, 0.3)) and GP.flat_dist(p, active.road) > 3.5:
				spot = p
				break
			a += 0.7
		active.animals.append(_spawn_animal(kind, spot))
	active.par = 20.0 + active.total * 11.0

func _setup_deliver() -> bool:
	var t: Dictionary = active.tpl
	var gp: Vector3 = active.giver_pos
	var cands: Array = main.town.get_spots(str(t.get("stops", "house")), t.district)
	if cands.size() < 2:
		cands = main.town.get_spots("house", t.district)
	var stops := []
	var at := gp
	var want: int = active.total
	for n in want:
		var best: Variant = null
		var bd := INF
		for s in cands:
			var p: Vector3 = s.pos
			var dg := GP.flat_dist(p, gp)
			if dg < 16.0 or dg > 120.0:
				continue
			var near_other := false
			for o in stops:
				if GP.flat_dist(o.pos, p) < 14.0:
					near_other = true
			if near_other:
				continue
			var d := GP.flat_dist(p, at)
			if d < bd:
				bd = d
				best = s
		if best == null:
			break
		stops.append({"pos": best.pos, "spot": best})
		at = best.pos
	if stops.size() < 2:
		return false
	active.total = stops.size()
	active.stops = []
	var route := 0.0
	var prev := gp
	for s in stops:
		var p: Vector3 = s.pos
		var road := GP.nearest_road(p)
		var out := Vector3(road.x - p.x, 0, road.z - p.z)
		out = out.normalized() if out.length() > 0.3 else Vector3.FORWARD
		# on the pavement / front-yard side of the kerb, never in the road
		var mb_pos := p + Vector3(out.z, 0, -out.x) * 1.3
		for k in 12:
			if _off_road(mb_pos, 1.6):
				break
			mb_pos -= out * 0.5
		var mb := ErrandProps.mailbox()
		add_child(mb)
		mb.global_position = mb_pos
		mb.rotation.y = atan2(out.x, out.z)            # door faces the street
		_solid_prop(mb, [[Vector3(0, 0.7, 0), Vector3(0.34, 1.4, 0.5)]])
		var ring := Markers.ring(1.4, Markers.COL_CORAL, "", true)
		add_child(ring)
		var ring_pos := mb_pos + out * 0.9
		if not _off_road(ring_pos, 0.3):
			ring_pos = mb_pos - out * 0.9           # stand on the yard side if the pavement is narrow
		ring.global_position = ring_pos + Vector3.UP * 0.04
		active.props.append_array([mb, ring])
		active.stops.append({"pos": ring.global_position, "box": mb, "ring": ring, "done": false})
		route += GP.flat_dist(prev, mb_pos)
		prev = mb_pos
	active.par = 12.0 + route / 2.9 + active.total * 3.0
	return true

# ------------------------------------------------------------------ animals
func _spawn_animal(kind: String, at: Vector3) -> Dictionary:
	var body := CharacterBody3D.new()
	body.collision_layer = 0
	body.collision_mask = GP.LAYER_WORLD | GP.LAYER_PROPS | GP.LAYER_TRAFFIC
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.22
	cs.shape = sh
	cs.position.y = 0.24
	body.add_child(cs)
	var vis := ErrandProps.animal(kind)
	vis.scale = Vector3.ONE * 1.35        # a touch larger than life so they read from the follow camera
	body.add_child(vis)
	body.add_to_group("townsfolk")      # parts the grass as it runs
	add_child(body)
	body.global_position = at + Vector3.UP * 0.1
	body.rotation.y = randf() * TAU
	var speed: float = {"chicken": 3.7, "duckling": 3.3, "piglet": 3.5}.get(kind, 3.5)
	var d := {"body": body, "vis": vis, "state": "free", "speed": speed, "kind": kind, "home": at, "goal": at,
		"t": randf() * 2.0, "panic": 0.0, "hop": randf() * TAU}
	active.items.append(body)
	return d

func _tick_animals(delta: float) -> void:
	var w := _walker()
	var me := w.global_position if w else GP.actor_pos(main.player)
	var pen_c: Vector3 = active.drop
	for a in active.animals:
		var b: CharacterBody3D = a.body
		if not is_instance_valid(b) or a.state == "held":
			continue
		a.t -= delta
		a.hop += delta * (14.0 if a.panic > 0.0 else 7.0)
		var want := Vector3.ZERO
		var spd := 0.0
		if a.state == "penned":
			if a.t <= 0.0:
				a.t = randf_range(1.0, 3.0)
				var pen_basis: Basis = (active.pen as Node3D).global_transform.basis
				a.goal = pen_c + pen_basis * Vector3(randf_range(-1.1, 1.1), 0, randf_range(-1.1, 0.6))
			want = Vector3(a.goal.x - b.global_position.x, 0, a.goal.z - b.global_position.z)
			spd = 0.7 if want.length() > 0.15 else 0.0
		else:
			var away := Vector3(b.global_position.x - me.x, 0, b.global_position.z - me.z)
			var dist := away.length()
			if dist < 4.2 and w != null:
				a.panic = 1.2
			a.panic = maxf(0.0, a.panic - delta)
			var leash := Vector3(a.home.x - b.global_position.x, 0, a.home.z - b.global_position.z)
			if a.panic > 0.0 and dist > 0.01:
				want = away.normalized()
				# zig-zag, and don't run off forever: curve back toward home when far from it
				want = want.rotated(Vector3.UP, sin(_t * 5.0 + a.hop * 0.1) * 0.6)
				if leash.length() > 9.0:
					want = (want + leash.normalized() * 1.4).normalized()
				spd = a.speed
			elif a.t <= 0.0:
				a.t = randf_range(1.5, 4.0)
				a.goal = a.home + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))
			if a.panic <= 0.0:
				want = Vector3(a.goal.x - b.global_position.x, 0, a.goal.z - b.global_position.z)
				spd = 1.0 if want.length() > 0.3 else 0.0
		var v := want.normalized() * spd if want.length() > 0.01 else Vector3.ZERO
		b.velocity.x = v.x
		b.velocity.z = v.z
		b.velocity.y = -6.0 if not b.is_on_floor() else -0.5
		b.move_and_slide()
		if v.length() > 0.2:
			b.rotation.y = lerp_angle(b.rotation.y, atan2(-v.x, -v.z), 1.0 - exp(-10.0 * delta))
		var body_n: Node3D = (a.vis as Node3D).get_node("Body")
		var bounce := absf(sin(a.hop)) * (0.12 if spd > 2.0 else (0.05 if spd > 0.0 else 0.0))
		body_n.position.y = bounce
		body_n.rotation.z = sin(a.hop) * (0.18 if spd > 0.0 else 0.0)

# ------------------------------------------------------------------ HUD text / arrow
func _noun(n: int) -> String:
	var t: Dictionary = active.tpl
	var item: String = str(t.get("animal", t.get("item", "log" if active.kind == "chop" else "box")))
	var names := {"box": "boxes", "parcel": "parcels", "sack": "sacks", "crate": "crates", "bucket": "buckets",
		"suitcase": "suitcases", "hay": "hay bales", "toolbox": "toolboxes", "chicken": "hens", "duckling": "ducklings",
		"piglet": "piglets", "letters": "mailboxes", "flowers": "bouquets", "lunch": "lunchboxes", "log": "logs"}
	return names.get(item, item + "s") if n != 1 else item

func _announce(quiet := false) -> void:
	if active.is_empty():
		return
	var t: Dictionary = active.tpl
	if active.kind == "defend":
		var job := active.job as DefendJob
		var dtext: String = job.objective_text()
		if quiet:
			Events.objective_tick.emit(dtext)
		else:
			Events.objective_changed.emit(dtext, "shield-check")
		Events.nav_target_changed.emit(job.goal_point() if job.zombies_about() else null)
		return
	var left := float(active.par) - (_t - float(active.t0))
	var tip := "  ·  tip %d:%02d" % [int(left) / 60, int(left) % 60] if left > 0.0 else ""
	var text := "%s\n%d of %d %s%s" % [str(t.get("title", t.giver)), active.count, active.total, _noun(active.total), tip]
	if quiet:
		Events.objective_tick.emit(text)
	else:
		Events.objective_changed.emit(text, _kind_icon())
	Events.nav_target_changed.emit(goal_point())

func _kind_icon() -> String:
	match active.kind:
		"roundup": return "wheat"
		"chop": return "wood-log"
		"deliver": return "quest-marker"
		"van": return "package"
		"load": return "package"
	return "store-front"

## Where the player should head next (also what the test walks to).
func goal_point() -> Variant:
	if active.is_empty() or active.done:
		return null
	var w := _walker()
	var me := w.global_position if w else GP.actor_pos(main.player)
	match active.kind:
		"roundup":
			if not _held.is_empty():
				return active.drop
			var best: Variant = null
			var bd := INF
			for a in active.animals:
				if a.state == "free" and is_instance_valid(a.body):
					var d := GP.flat_dist(a.body.global_position, me)
					if d < bd:
						bd = d
						best = (a.body as Node3D).global_position
			return best
		"defend":
			return (active.job as DefendJob).goal_point()
		"chop":
			if not _held.is_empty():
				return active.drop
			var best: Variant = null
			var bd := INF
			for it in active.loose:
				if is_instance_valid(it):
					var d := GP.flat_dist(it.global_position, me)
					if d < bd:
						bd = d
						best = (it as Node3D).global_position
			if best != null:
				return best
			for tr in active.trees:
				if int(tr.hp) > 0:
					var d := GP.flat_dist(tr.node.global_position, me)
					if d < bd:
						bd = d
						best = (tr.node as Node3D).global_position
			return best
		"deliver":
			var best: Variant = null
			var bd := INF
			for s in active.stops:
				if not s.done:
					var d := GP.flat_dist(s.pos, me)
					if d < bd:
						bd = d
						best = s.pos
			return best
		_:
			if not _held.is_empty():
				return active.drop
			for it in active.loose:
				if is_instance_valid(it):
					return (it as Node3D).global_position
			if not active.pile.is_empty():
				return (active.pile_node as Node3D).global_position
			return active.drop

func _make_arrow() -> Node3D:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.32
	cm.bottom_radius = 0.0
	cm.height = 0.5
	cm.radial_segments = 4
	mi.mesh = cm
	var mat := GP.mat(Color("#ffc145"), true)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var mo := MeshInstance3D.new()
	var co := CylinderMesh.new()
	co.top_radius = 0.42
	co.bottom_radius = 0.0
	co.height = 0.64
	co.radial_segments = 4
	mo.mesh = co
	var om := GP.mat(Color("#2d3142"), true)
	om.cull_mode = BaseMaterial3D.CULL_FRONT
	mo.material_override = om
	mo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mo.position.y = 0.05
	root.add_child(mo)
	return root

func _update_arrow() -> void:
	var g: Variant = goal_point() if not active.is_empty() and active.kind != "deliver" and active.kind != "defend" else null
	if g == null or _walker() == null:
		_arrow.visible = false
		return
	_arrow.visible = true
	var h := 1.5
	if active.kind == "roundup" and _held.is_empty():
		h = 1.1
	elif active.kind == "chop" and _held.is_empty() and active.loose.is_empty():
		h = 4.9
	elif _held.is_empty() and not active.pile.is_empty() and active.loose.is_empty():
		h = 1.0 + float(ceili(active.pile.size() / 4.0)) * 0.45
	_arrow.global_position = (g as Vector3) + Vector3.UP * (h + sin(_t * 4.0) * 0.15)
	_arrow.rotation.y = _t * 2.0

# ------------------------------------------------------------------ the giver talks
func _say(text: String, secs := 2.4, who: Node3D = null) -> void:
	var npc: Node3D = who if who else active.get("giver")
	if npc == null or not is_instance_valid(npc):
		return
	var old: Node = npc.get_node_or_null("Say")
	if old:
		old.free()
	var l := Label3D.new()
	l.name = "Say"
	l.text = text
	l.font_size = 72 if text.length() < 34 else 54
	l.outline_size = 22
	l.pixel_size = 0.006 / maxf(npc.scale.x, 0.5)          # same size on everybody
	l.modulate = Color("#fffaf0")
	l.outline_modulate = Color("#2d3142")
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.width = 520
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM       # more lines grow up, not down over their face
	l.position = Vector3(0, 2.05, 0)
	npc.add_child(l)
	l.scale = Vector3.ONE * 0.3
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(secs)
	tw.tween_property(l, "modulate:a", 0.0, 0.3)
	tw.tween_callback(l.queue_free)

func _progress_line() -> void:
	var lines: Array = active.tpl.get("lines", [])
	if lines.is_empty():
		return
	var n: int = active.count
	var total: int = active.total
	if n == total:
		return
	if n == total - 1:
		_say("Last one!")
	elif n == 1 or n * 2 == total or n * 2 == total + 1 or randf() < 0.3:
		_say(str(lines[int(active.line_i) % lines.size()]))
		active.line_i += 1

# ------------------------------------------------------------------ the errand loop
func _cap() -> int:
	var t: Dictionary = active.tpl
	match str(t.get("item", "box")):
		"parcel": return 3
		"box", "suitcase", "bucket", "log": return 2
	return 1

func _tick_errand(delta: float) -> void:
	var me := GP.actor_pos(main.player)
	var give_up := 70.0 if active.kind == "defend" else GIVE_UP_RANGE
	if not active.done and GP.flat_dist(me, active.giver_pos) > give_up:
		give_up()
		return
	active.say_t = float(active.say_t) - delta
	if int(_t * 2.0) != int((_t - delta) * 2.0):
		_announce(true)      # par countdown
	if active.done:
		return
	var w := _walker()
	if w == null:
		return
	match active.kind:
		"roundup": _tick_roundup(w)
		"deliver": _tick_deliver(w)
		"chop":
			_tick_chop(w, delta)
			_tick_carry(w)
		"defend":
			if w.tool_id != str(active.tpl.get("blaster", "popper")):
				w.equip(str(active.tpl.get("blaster", "popper")))
			w.cam_zoom = 1.3      # pulled in a little: it's tense
		_:
			# short trips back and forth: a wider, calmer view that leans toward where you're headed
			w.cam_zoom = 1.2
			w.cam_turn = 0.4
			var g: Variant = goal_point()
			var lead := ((g as Vector3) - w.global_position).limit_length(12.0) if g != null else Vector3.ZERO
			w.cam_lead = w.cam_lead.lerp(Vector3(lead.x, 0, lead.z), 1.0 - exp(-3.0 * delta))
			_tick_carry(w)

func _tick_carry(w: PlayerWalker) -> void:
	var cap := _cap()
	# grab: loose ones first (dropped when you hopped in the car), then off the pallet
	if _held.size() < cap:
		for it in active.loose.duplicate():
			if is_instance_valid(it) and GP.flat_dist(it.global_position, w.global_position) < LOOSE_RANGE:
				active.loose.erase(it)
				_hold(w, it)
				if _held.size() >= cap:
					break
		if _held.size() < cap and not active.pile.is_empty() and GP.flat_dist((active.pile_node as Node3D).global_position, w.global_position) < PILE_RANGE:
			while _held.size() < cap and not active.pile.is_empty():
				_hold(w, active.pile.pop_back())
			if active.count == 0 and _held.size() > 0:
				_say("That's it!", 1.5)
	if not _held.is_empty() and GP.flat_dist(w.global_position, active.drop) < DROP_RANGE:
		var items := _release_all(w)
		for i in items.size():
			_place(items[i], i * 0.14)

func _hold(w: PlayerWalker, it: Node3D) -> void:
	var stack_y := 0.0
	for h in _held:
		stack_y += float((h.get_meta("size", Vector3(0.4, 0.4, 0.4)) as Vector3).y) + 0.01
	if _held.is_empty():
		w.hold(it)
		it.position = Vector3(0, 0.84, -0.42)
	else:
		if it.get_parent():
			it.get_parent().remove_child(it)
		w.add_child(it)
		it.position = Vector3(0, 0.84 + stack_y, -0.42)
		it.rotation = Vector3(0, (randf() - 0.5) * 0.3, 0)
	_held.append(it)
	w.carry_slow = 0.72 if it.get_meta("heavy", false) else 0.9
	it.scale = Vector3.ONE * 1.2
	it.create_tween().tween_property(it, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	GP.sfx("pop", w.global_position, -8.0, randf_range(0.9, 1.15))
	GP.haptic(12, 0.2)
	_announce()

## Take everything out of our arms; returns the nodes (now parented to this node, same place).
func _release_all(w: PlayerWalker) -> Array:
	var out := []
	for i in _held.size():
		var it: Node3D = _held[i]
		if not is_instance_valid(it):
			continue
		var gx := it.global_transform
		if i == 0 and w.carrying == it:
			w.drop()
		if it.get_parent():
			it.get_parent().remove_child(it)
		add_child(it)
		it.global_transform = gx
		out.append(it)
	_held.clear()
	if is_instance_valid(w):
		w.carrying = null
		w.carry_slow = 1.0
	return out

## Fly an item from where it is into its next spot (truck bed, van doors or doorway pallet).
func _place(it: Node3D, delay: float) -> void:
	var slot := active.placed as int
	active.placed = slot + 1
	var size: Vector3 = it.get_meta("size", Vector3(0.4, 0.4, 0.4))
	var parent: Node3D
	var local: Transform3D
	var vanish := false
	match active.kind:
		"load":
			parent = active.vehicle
			var bed: Dictionary = active.bed
			if bed.is_empty():
				bed = {"y": 1.0, "z0": 0.0, "z1": 2.0, "hw": 0.8}
			var hz := (float(bed.z1) - float(bed.z0)) * 0.5
			local = _grid_slot(slot, size, Vector2(float(bed.hw), hz), float(bed.y), true)
			local.origin.z += float(bed.z0) + hz
		"chop":
			parent = active.dest
			local = _rack_slot(slot)
		"van":
			parent = active.vehicle
			var vm: VehicleModel = active.vehicle_model
			local = Transform3D(Basis(), Vector3(randf_range(-0.3, 0.3), 0.75, vm.size.z * 0.5 - 0.5))
			vanish = true
		_:
			parent = active.dest
			local = _grid_slot(slot, size, Vector2(0.6, 0.5), 0.13)
	var from := it.global_transform.orthonormalized()
	if it.get_parent():
		it.get_parent().remove_child(it)
	parent.add_child(it)
	it.global_transform = from
	it.scale = Vector3.ONE
	var start_local := it.transform.orthonormalized()
	var start_q := start_local.basis.get_rotation_quaternion()
	var end_q := local.basis.orthonormalized().get_rotation_quaternion()
	var peak := 0.9 + size.y
	var tw := it.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_method(func(k: float) -> void:
		if not is_instance_valid(it):
			return
		var o := start_local.origin.lerp(local.origin, k)
		o.y += sin(k * PI) * peak
		it.transform = Transform3D(Basis(start_q.slerp(end_q, k)), o), 0.0, 1.0, 0.38).set_trans(Tween.TRANS_SINE)
	if vanish:
		tw.tween_property(it, "scale", Vector3.ONE * 0.05, 0.12)
		tw.tween_callback(func() -> void:
			it.visible = false
			_van_bump())
	else:
		tw.tween_property(it, "scale", Vector3(1.15, 0.8, 1.15), 0.06)
		tw.tween_property(it, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(it) or active.is_empty():
			return
		VehicleFX.poof(self, it.global_position + Vector3.UP * 0.1, Color(0.95, 0.9, 0.8, 0.8), 0.4, 6)
		GP.sfx("jump_land_01", it.global_position, -14.0, randf_range(1.2, 1.5))
		GP.haptic(18, 0.3)
		active.count += 1
		_progress_line()
		_announce()
		if active.count >= active.total:
			_complete())

func _van_bump() -> void:
	var vm: Node3D = active.get("vehicle_model")
	if vm == null or not is_instance_valid(vm):
		return
	var tw := vm.create_tween()
	tw.tween_property(vm, "position:y", -0.06, 0.06)
	tw.tween_property(vm, "position:y", 0.0, 0.25).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

func _tick_roundup(w: PlayerWalker) -> void:
	if _held.is_empty():
		for a in active.animals:
			if a.state == "free" and is_instance_valid(a.body) and GP.flat_dist(a.body.global_position, w.global_position) < CATCH_RANGE:
				a.state = "held"
				var b: CharacterBody3D = a.body
				b.set_physics_process(false)
				w.hold(b)
				b.position = Vector3(0, 0.55, -0.4)
				b.rotation = Vector3.ZERO
				_held.append(b)
				w.carry_slow = 0.85
				(a.vis as Node3D).get_node("Body").position.y = 0.0
				GP.sfx("pop", w.global_position, -6.0, 1.3)
				GP.haptic(25, 0.4)
				_say(["Gotcha!", "Got one!", "Nice catch!"][randi() % 3], 1.4)
				_announce()
				break
	elif GP.flat_dist(w.global_position, active.drop) < 2.9:         # over the fence they go
		var items := _release_all(w)
		for b in items:
			var a := _animal_for(b)
			if a.is_empty():
				continue
			a.state = "penned"
			a.t = 0.6
			var pen_basis: Basis = (active.pen as Node3D).global_transform.basis
			var land: Vector3 = (active.drop as Vector3) + pen_basis * Vector3(randf_range(-0.9, 0.9), 0, randf_range(-0.9, 0.2))
			var from: Vector3 = (b as Node3D).global_position
			var tw: Tween = b.create_tween()
			tw.tween_method(func(k: float) -> void:
				if is_instance_valid(b):
					var p := from.lerp(land, k)
					p.y += sin(k * PI) * 1.0
					(b as Node3D).global_position = p, 0.0, 1.0, 0.4)
			tw.tween_callback(func() -> void:
				if not is_instance_valid(b) or active.is_empty():
					return
				b.set_physics_process(true)
				VehicleFX.poof(self, land + Vector3.UP * 0.2, Color(1.0, 0.92, 0.6, 0.85), 0.5, 8)
				GP.sfx("pop", land, -6.0, 0.9)
				active.count += 1
				_progress_line()
				_announce()
				if active.count >= active.total:
					_complete())

func _animal_for(b: Node) -> Dictionary:
	for a in active.animals:
		if a.body == b:
			return a
	return {}

func _tick_deliver(w: PlayerWalker) -> void:
	if _held.is_empty():
		var bundle := ErrandProps.item(str(active.tpl.get("item", "letters")))
		_hold(w, bundle)
		w.carry_slow = 1.0
		active.props.append(bundle)
	for s in active.stops:
		if s.done or GP.flat_dist(s.pos, w.global_position) > STOP_RANGE:
			continue
		s.done = true
		var mb: Node3D = s.box
		var piece := ErrandProps.item(str(active.tpl.get("item", "letters")))
		add_child(piece)
		piece.global_position = w.global_position + Vector3.UP * 1.0
		piece.scale = Vector3.ONE * 0.7
		var from := piece.global_position
		var to := mb.global_position + Vector3.UP * 1.15
		var tw := piece.create_tween()
		tw.tween_method(func(k: float) -> void:
			if is_instance_valid(piece):
				var p := from.lerp(to, k)
				p.y += sin(k * PI) * 0.8
				piece.global_position = p, 0.0, 1.0, 0.35)
		tw.tween_property(piece, "scale", Vector3.ONE * 0.05, 0.1)
		tw.tween_callback(piece.queue_free)
		var flag: Node3D = mb.get_node("Flag")
		var ft := flag.create_tween()
		ft.tween_interval(0.4)
		ft.tween_property(flag, "rotation:x", 0.15, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var ring: Node3D = s.ring
		var rt := ring.create_tween()
		rt.tween_property(ring, "scale", Vector3.ONE * 0.01, 0.3)
		rt.tween_callback(ring.queue_free)
		get_tree().create_timer(0.45).timeout.connect(func() -> void:
			if active.is_empty():
				return
			VehicleFX.sparkle(self, to + Vector3.UP * 0.4, Color(1.0, 0.85, 0.4), 14)
			GP.sfx("pop", to, -4.0, 1.2)
			GP.haptic(20, 0.3)
			active.count += 1
			_announce()
			if active.count >= active.total:
				_complete())
		break

## Put whatever we're holding down where we stand (getting back in the car). Animals scamper off;
## items stay on the ground and can be picked up again; a post bundle just goes in your pocket.
func drop_here() -> void:
	var w := _walker()
	if w == null or _held.is_empty():
		return
	var items := _release_all(w)
	for it in items:
		if active.is_empty():
			it.queue_free()
			continue
		if active.kind == "deliver":
			it.queue_free()
			continue
		if active.kind == "roundup":
			var a := _animal_for(it)
			if not a.is_empty():
				a.state = "free"
				a.panic = 2.0
				(it as Node3D).global_position = w.global_position + w.forward() * 0.6
				it.set_physics_process(true)
			continue
		(it as Node3D).global_position = w.global_position + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4))
		(it as Node3D).global_position.y = w.global_position.y
		active.loose.append(it)

# ------------------------------------------------------------------ finishing
func _complete() -> void:
	if active.done:
		return
	active.done = true
	var t: Dictionary = active.tpl
	var c := _coins(t)
	var x := _xp(t)
	var took := _t - float(active.t0)
	var tip := 0
	if took <= float(active.par):
		tip = int(round(c * 0.5 / 5.0) * 5)
	Events.nav_target_changed.emit(null)
	Events.objective_changed.emit("", "")
	var npc: Node3D = active.giver
	if is_instance_valid(npc):
		_face(npc, GP.actor_pos(main.player))
		if npc.has_method("cheer"):
			npc.cheer()
	_say("Thank you!!", 3.0)
	var hold_for := 1.2
	match active.kind:
		"load", "van":
			hold_for = _drive_off()
		"stock":
			_carry_in()
			hold_for = 1.6
		"roundup":
			_happy_animals()
		"chop":
			VehicleFX.sparkle(self, (active.drop as Vector3) + Vector3.UP * 1.2, Color(1.0, 0.85, 0.35), 24)
		"defend":
			hold_for = 1.6
		"deliver":
			if is_instance_valid(npc):
				npc.global_position = GP.actor_pos(main.player) + Vector3(1.5, 0, 1.0)   # catches up to say thanks
				_face(npc, GP.actor_pos(main.player))
	UIKit.play("fanfare")
	get_tree().create_timer(hold_for).timeout.connect(func() -> void:
		var cam := get_viewport().get_camera_3d()
		if cam and is_instance_valid(npc) and not cam.is_position_behind(npc.global_position):
			Events.coin_burst.emit(cam.unproject_position(npc.global_position + Vector3.UP * 1.6), c + tip)
		Game.add_coins(c + tip)
		Game.add_xp(x)
		Game.add_stat("errands")
		var pay := "+%d coins, +%d XP" % [c, x]
		if tip > 0:
			pay += "\nSpeedy tip: +%d coins!" % tip
		if str(t.id) == story_errand:                # the story does the thanking
			Events.toast.emit(pay.replace("\n", "  "), "coin")
		else:
			Events.dialog.emit(t.giver, str(t.thanks) + "\n" + pay, ["You're welcome!"], func(_i): pass)
		_end(true))

## Tailgate up, horn, and away it goes down the road with your work on the back.
func _drive_off() -> float:
	var root: Node3D = active.vehicle
	if root == null or not is_instance_valid(root):
		return 1.0
	GP.sfx("trunk_close", root.global_position, -2.0)
	var body: Node = active.get("vehicle_body")
	if body and is_instance_valid(body):
		body.queue_free()
	var fwd := -root.global_transform.basis.z
	var start := root.global_position
	var tw := root.create_tween()
	tw.tween_interval(1.0)
	tw.tween_callback(func() -> void:
		GP.sfx("car_horn_double", root.global_position, -2.0)
		var vm: Node3D = active.get("vehicle_model") if not active.is_empty() else null
		if vm and is_instance_valid(vm):
			var b := vm.create_tween()
			b.tween_property(vm, "rotation:x", 0.035, 0.25)
			b.tween_property(vm, "rotation:x", 0.0, 0.5))
	tw.tween_method(func(k: float) -> void:
		if is_instance_valid(root):
			root.global_position = start + fwd * (k * k * 70.0), 0.0, 1.0, 5.0)
	tw.tween_callback(root.hide)
	if main.cam and main.cam.has_method("focus_on"):
		main.cam.focus_on(root, 3.6, 15.0, 32.0)
	return 2.2

## The stack by the door goes inside, one piece at a time.
func _carry_in() -> void:
	var pal: Node3D = active.dest
	var door: Vector3 = (active.giver_pos as Vector3) + (active.into as Vector3) * 5.0
	var kids := []
	for c in pal.get_children():
		if c.has_meta("size"):
			kids.append(c)
	kids.reverse()
	for i in kids.size():
		var it: Node3D = kids[i]
		var tw := it.create_tween()
		tw.tween_interval(0.5 + i * 0.12)
		tw.tween_property(it, "global_position", door + Vector3.UP * 0.5, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(it, "scale", Vector3.ONE * 0.05, 0.45)
		tw.tween_callback(it.hide)
	VehicleFX.sparkle(self, pal.global_position + Vector3.UP * 1.0, Color(1.0, 0.85, 0.35), 24)

func _happy_animals() -> void:
	for a in active.animals:
		if not is_instance_valid(a.body):
			continue
		var b: Node3D = a.body
		var tw := b.create_tween()
		for k in 3:
			tw.tween_property(b, "position:y", b.position.y + 0.35, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(b, "position:y", b.position.y, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	VehicleFX.sparkle(self, (active.drop as Vector3) + Vector3.UP * 1.0, Color(1.0, 0.55, 0.65), 28)

## The X on the banner. No hard feelings: they'll be back at it in a minute.
func give_up() -> void:
	if active.is_empty() or active.done:
		return
	Events.toast.emit("%s will finish up another day." % str(active.tpl.giver).get_slice(" the ", 0), "retry")
	_end(false)

func _end(done: bool) -> void:
	var t: Dictionary = active.tpl
	cooldown[t.id] = COOLDOWN if done else 60.0
	if done:
		Events.errand_completed.emit(str(t.id))
	var w := _walker()
	if w and not _held.is_empty():
		for it in _release_all(w):
			it.queue_free()
	if w:
		w.unequip()
		w.cam_zoom = 1.0
		w.cam_turn = 1.0
		w.cam_lead = Vector3.ZERO
	var job: Node = active.get("job")
	if job and is_instance_valid(job):
		job.cleanup()
		job.queue_free()
	_held.clear()
	var junk: Array = active.props + active.items + active.loose
	active = {}
	_arrow.visible = false
	Events.objective_changed.emit("", "")
	Events.nav_target_changed.emit(null)
	for n in junk:
		if is_instance_valid(n):
			var tw: Tween = n.create_tween()
			tw.tween_interval(5.0 if done else 1.0)
			tw.tween_property(n, "scale", Vector3.ONE * 0.01, 0.4)
			tw.tween_callback(n.queue_free)

# ------------------------------------------------------------------ wood runs
func _setup_chop() -> void:
	var gp: Vector3 = active.giver_pos
	var into: Vector3 = active.into
	var along: Vector3 = active.along
	var yaw := atan2(-along.x, -along.z)
	var rack_pos := _first_free([gp + along * 2.2, gp - along * 2.2, gp + into * 1.5 + along * 2.0, gp + into * 2.5 - along * 2.0, gp + into * 3.0, gp - into * 1.0 + along * 2.5],
		Vector3(0.6, 0.6, 0.85), yaw)
	rack_pos.y = gp.y
	var rack := ErrandProps.log_rack()
	add_child(rack)
	rack.global_position = rack_pos
	rack.rotation.y = yaw
	active.props.append(rack)
	active.dest = rack
	_solid_prop(rack, [[Vector3(0, 0.45, 0), Vector3(0.7, 0.9, 1.35)]])
	active.drop = rack_pos
	_drop_ring(rack_pos, "")
	# the grove: spots on open ground around the giver, away from roads, buildings and each other
	var n_trees := ceili(float(active.total) / 2.0)
	active.trees = []
	var spots := []
	var tries := 0
	var kind := str(active.tpl.get("tree", "pine"))
	while spots.size() < n_trees and tries < 160:
		tries += 1
		var a := randf() * TAU
		var r := randf_range(7.0, 18.0 + tries * 0.12)
		var p := gp + Vector3(cos(a), 0, sin(a)) * r
		p.y = gp.y
		if GP.flat_dist(p, GP.nearest_road(p)) < 5.5:
			continue
		var crowded := false
		for o in spots:
			if GP.flat_dist(o, p) < 3.6:
				crowded = true
		if crowded or not _is_free(p, Vector3(1.1, 1.5, 1.1)):
			continue
		spots.append(p)
	if spots.size() < n_trees:          # very built-up block: allow the pavement edge
		for i in n_trees - spots.size():
			spots.append(gp + into * 3.0 + along * (4.0 + i * 3.6))
	for p in spots:
		var tree := ErrandProps.chop_tree(kind)
		add_child(tree)
		tree.global_position = p
		tree.rotation.y = randf() * TAU
		var body := StaticBody3D.new()
		body.collision_layer = GP.LAYER_WORLD
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 0.3
		sh.height = 2.0
		cs.shape = sh
		cs.position.y = 1.0
		body.add_child(cs)
		tree.add_child(body)
		tree.scale = Vector3.ONE * 0.05
		tree.create_tween().tween_property(tree, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		active.props.append(tree)
		active.trees.append({"node": tree, "hp": 3, "body": body})
	active.swing_t = 0.0
	var far := 0.0
	for p in spots:
		far = maxf(far, GP.flat_dist(p, rack_pos))
	active.par = 18.0 + n_trees * 6.0 + ceili(float(active.total) / 2.0) * (2.0 * far / 3.0 + 2.0)

func _tick_chop(w: PlayerWalker, delta: float) -> void:
	if w.tool_id != "axe":
		w.equip("axe")
	w.cam_zoom = 1.15
	active.swing_t = maxf(0.0, float(active.swing_t) - delta)
	if not _held.is_empty():
		w.face_target = null
		return
	var near: Dictionary = {}
	var bd := 1.75
	for tr in active.trees:
		if int(tr.hp) <= 0:
			continue
		var d := GP.flat_dist(tr.node.global_position, w.global_position)
		if d < bd:
			bd = d
			near = tr
	if near.is_empty():
		w.face_target = null
		return
	w.face_target = (near.node as Node3D).global_position
	if float(active.swing_t) > 0.0:
		return
	active.swing_t = 0.85
	w.avatar.play_once("SwordSlash", 1.5)
	var tr := near
	get_tree().create_timer(0.3).timeout.connect(func() -> void:
		if not active.is_empty() and is_instance_valid(w) and int(tr.hp) > 0:
			_chop_hit(tr, w))

func _chop_hit(tr: Dictionary, w: PlayerWalker) -> void:
	var tree: Node3D = tr.node
	tr.hp = int(tr.hp) - 1
	var dir := Vector3(tree.global_position.x - w.global_position.x, 0, tree.global_position.z - w.global_position.z).normalized()
	ErrandProps.chips(self, tree.global_position + Vector3.UP * 0.9 - dir * 0.25, -dir)
	GP.sfx("axe_chop", tree.global_position, -2.0, randf_range(0.92, 1.08))
	GP.haptic(25, 0.5)
	var pivot: Node3D = tree.get_node("Pivot")
	var axis := Vector3.UP.cross(dir).normalized()
	if int(tr.hp) > 0:
		var tw := pivot.create_tween()
		tw.tween_property(pivot, "basis", Basis(axis, 0.06), 0.06)
		tw.tween_property(pivot, "basis", Basis.IDENTITY, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		if int(tr.hp) == 1 and randf() < 0.6:
			_say("One more swing!", 1.2)
		return
	# timber!
	_say("Timber!", 1.6)
	(tr.body as Node).queue_free()
	tree.get_node("Pivot/Ribbon").visible = false
	GP.sfx("tree_fall", tree.global_position, 0.0)
	# fall away from the player around the base, with a little bounce on landing
	var local_axis := tree.global_basis.inverse() * axis
	var tw := pivot.create_tween()
	tw.tween_method(func(k: float) -> void:
		pivot.basis = Basis(local_axis.normalized(), k * k * 1.52), 0.0, 1.0, 1.0)
	tw.tween_method(func(k: float) -> void:
		pivot.basis = Basis(local_axis.normalized(), 1.52 + sin(k * PI) * 0.08 - 0.02 * k), 0.0, 1.0, 0.3)
	tw.tween_callback(func() -> void:
		if active.is_empty():
			return
		var land := tree.global_position + dir * 2.2
		VehicleFX.poof(self, land + Vector3.UP * 0.3, Color(0.9, 0.85, 0.7, 0.85), 1.4, 16)
		VehicleFX.poof(self, land + dir * 1.2 + Vector3.UP * 0.6, Color(0.45, 0.72, 0.4, 0.9), 1.2, 14)   # leaves
		Events.player_bumped.emit(0.6)
		GP.haptic(60, 0.8))
	tw.tween_interval(0.35)
	tw.tween_callback(func() -> void:
		if active.is_empty():
			return
		pivot.visible = false
		for i in 2:
			var lg := ErrandProps.log_item()
			add_child(lg)
			var spot := tree.global_position + dir * (1.1 + i * 1.3)
			if not _is_free(spot, Vector3(0.4, 0.3, 0.4)):
				spot = tree.global_position - dir * (1.0 + i * 0.9)      # fell against something: logs land on your side
			lg.global_position = spot + Vector3(0, 0.02, 0)
			lg.rotation.y = atan2(-dir.x, -dir.z) + PI / 2 + randf_range(-0.2, 0.2)
			lg.scale = Vector3.ONE * 0.2
			lg.create_tween().tween_property(lg, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			active.loose.append(lg)
		VehicleFX.poof(self, tree.global_position + dir * 1.8 + Vector3.UP * 0.4, Color(0.95, 0.9, 0.8, 0.8), 1.0, 12)
		_announce())

## Logs stack across the rack in a little pyramid (4, 3, 2, 1, then again).
func _rack_slot(i: int) -> Transform3D:
	var rows := [4, 3, 2, 1]
	var k := i % 10
	var layer := 0
	while k >= rows[layer]:
		k -= rows[layer]
		layer += 1
	var n: int = rows[layer]
	var z := (k - (n - 1) / 2.0) * 0.32
	var y := 0.1 + layer * 0.27 + int(i / 10) * 1.1
	return Transform3D(Basis(Vector3.UP, randf_range(-0.05, 0.05)) * Basis(Vector3.UP, PI / 2) * Basis(Vector3.UP, -PI / 2), Vector3(0, y, z))
