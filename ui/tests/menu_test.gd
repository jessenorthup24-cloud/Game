extends Control
## Visual QA for the Town Menu (Agent C). User arg: tab name (town|garage|album|wishes|settings) [scroll px].

var menu: Node
var f := 0
var tab := "town"
var scroll := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Game.persist = false
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		tab = args[0]
	if args.size() > 1:
		scroll = int(args[1])
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("#A8D08D")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	if Game.table("vehicles").is_empty():
		var vs := []
		var names := ["Little Bean", "Postie Van", "Sunny Taxi", "Hook & Tow", "Scoop Truck", "Red Rover Fire", "City Bus", "Farmhand Tractor"]
		var roles := [["car"], ["van"], ["taxi", "car"], ["tow"], ["icecream", "van"], ["fire"], ["bus"], ["farm"]]
		for i in names.size():
			vs.append({"id": "v%d" % i, "model": "m%d" % i, "name": names[i], "category": "car", "price": 300 + i * 250,
				"unlock_level": 1 + i, "roles": roles[i], "stats": {"top_speed_kmh": 60 + i * 8, "accel": 0.4 + i * 0.05, "handling": 0.8 - i * 0.05},
				"starter": i == 0, "special": i == 7})
		Game.data["vehicles"] = vs
		Game.unlocked_vehicles = ["v0", "v1"]
		Game.current_vehicle = "v0"
	if Game.find_row("vehicles", "ladybug").size() > 0:
		Game.unlocked_vehicles = ["ladybug", "post_van", "scoops"]
		Game.current_vehicle = "ladybug"
	Game.collectibles = ["st_square_1", "st_square_3", "st_square_4", "st_harbor_2"]
	Game.restorations = ["square_fountain"]
	Game.viewpoints = ["vp_square_1"]
	Game.level = 4
	Game.xp = 400
	Game.coins = 520
	menu = load("res://ui/menu/TownMenu.tscn").instantiate()
	add_child(menu)

func _process(_d: float) -> void:
	f += 1
	if f == 3:
		Events.request_open_menu.emit(tab)
	if f == 28:
		_debug()
	if f == 30 and scroll > 0:
		var page: ScrollContainer = menu._pages[tab]
		page.scroll_vertical = scroll

func _debug() -> void:
	var page: Control = menu._pages[tab]
	print("content ", menu._content.size, " page ", page.size, " pos ", page.position, " list ", page.list.size, " min ", page.list.get_combined_minimum_size())
	for c in page.list.get_children():
		print("  ", c.get_class(), " ", c.get_combined_minimum_size())
