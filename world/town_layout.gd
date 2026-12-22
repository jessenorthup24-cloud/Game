class_name TownLayout
extends RefCounted
## Static layout data for Sunnyside. World axes: +X east, +Z south (north = -Z). Ground y = 0.
## Yaw convention everywhere: rotation around +Y in radians; forward = -Z rotated by yaw
## (yaw 0 faces north, PI/2 faces west, -PI/2 faces east, PI faces south).

const MAP_MIN := Vector2(-252, -252)
const MAP_MAX := Vector2(252, 186)        # z max = sea wall
const SEA_WALL_Z := 186.0
const WATER_Y := -0.9

const DISTRICTS := {
	"square":   {"name": "Maple Square",       "rect": Rect2(-110, -90, 220, 180), "color": Color("#ffb86b")},
	"harbor":   {"name": "Seaside Harbor",     "rect": Rect2(-260, 90, 370, 170),  "color": Color("#3aa6a0")},
	"farms":    {"name": "Clover Farms",       "rect": Rect2(-260, -260, 150, 350), "color": Color("#9bc25a")},
	"works":    {"name": "Ironworks Quarry",   "rect": Rect2(110, -90, 150, 350),  "color": Color("#c98b5a")},
	"airfield": {"name": "Skyfield Airfield",  "rect": Rect2(-110, -260, 370, 170), "color": Color("#9fd3ea")},
}
const DISTRICT_ORDER := ["square", "harbor", "farms", "works", "airfield"]

# Road graph nodes (XZ).
const NODES := {
	# Maple Square grid
	"A": Vector2(-100, -80), "B": Vector2(-35, -80), "C": Vector2(35, -80), "D": Vector2(100, -80),
	"E": Vector2(-100, -30), "F": Vector2(-35, -30), "G": Vector2(35, -30), "H": Vector2(100, -30),
	"I": Vector2(-100, 30),  "J": Vector2(-35, 30),  "K": Vector2(35, 30),  "L": Vector2(100, 30),
	"M": Vector2(-100, 80),  "N": Vector2(-35, 80),  "O": Vector2(35, 80),  "P": Vector2(100, 80),
	# Harbor
	"S": Vector2(-215, 148), "U": Vector2(-100, 148), "Q": Vector2(-35, 148), "V": Vector2(0, 148),
	"R": Vector2(35, 148), "T": Vector2(95, 148), "PE": Vector2(0, 212),
	"Sb": Vector2(-160, 148),
	# Farms
	"Fa": Vector2(-165, -30), "Fb": Vector2(-170, -120), "Fc": Vector2(-205, -175), "Fd": Vector2(-165, 40),
	"Fe": Vector2(-225, 55), "Ff": Vector2(-225, -40),
	# Works
	"Wa": Vector2(170, -30), "Wb": Vector2(170, 35), "Wc": Vector2(170, 148), "Wd": Vector2(232, -30),
	"We": Vector2(232, 60), "Wf": Vector2(170, 95), "Wg": Vector2(232, 120),
	# Airfield
	"Aa": Vector2(-35, -130), "Ab": Vector2(35, -130), "Ac": Vector2(-95, -130), "Ae": Vector2(100, -130),
	"Ad": Vector2(200, -130),
	"Ra": Vector2(-80, -168), "Re": Vector2(-35, -168), "Rf": Vector2(35, -168), "Rg": Vector2(200, -168),
	"Rb": Vector2(232, -168), "Rc": Vector2(232, -238), "Rd": Vector2(-80, -238),
}

# [a, b, kind]; kinds: town (sidewalks), country, pier, loop
const EDGES := [
	["A", "B", "town"], ["B", "C", "town"], ["C", "D", "town"],
	["E", "F", "town"], ["F", "G", "town"], ["G", "H", "town"],
	["I", "J", "town"], ["J", "K", "town"], ["K", "L", "town"],
	["M", "N", "town"], ["N", "O", "town"], ["O", "P", "town"],
	["A", "E", "town"], ["E", "I", "town"], ["I", "M", "town"],
	["B", "F", "town"], ["F", "J", "town"], ["J", "N", "town"],
	["C", "G", "town"], ["G", "K", "town"], ["K", "O", "town"],
	["D", "H", "town"], ["H", "L", "town"], ["L", "P", "town"],
	# harbor
	["M", "U", "town"], ["N", "Q", "town"], ["O", "R", "town"],
	["S", "Sb", "town"], ["Sb", "U", "town"], ["U", "Q", "town"], ["Q", "V", "town"], ["V", "R", "town"], ["R", "T", "town"],
	["V", "PE", "pier"],
	# farms
	["E", "Fa", "country"], ["I", "Fd", "country"], ["Fa", "Fd", "country"], ["Fa", "Fb", "country"],
	["Fb", "Fc", "country"], ["Fd", "Fe", "country"], ["Fa", "Ff", "country"], ["Ff", "Fe", "country"],
	# works
	["H", "Wa", "town"], ["L", "Wb", "town"], ["Wa", "Wb", "town"], ["Wb", "Wf", "town"], ["Wf", "Wc", "town"],
	["T", "Wc", "town"], ["Wa", "Wd", "country"], ["Wd", "We", "country"], ["Wb", "We", "country"],
	["We", "Wg", "country"], ["Wf", "Wg", "country"],
	# airfield
	["B", "Aa", "town"], ["C", "Ab", "town"], ["D", "Ae", "town"],
	["Ac", "Aa", "town"], ["Aa", "Ab", "town"], ["Ab", "Ae", "town"], ["Ae", "Ad", "town"],
	["Aa", "Re", "town"], ["Ab", "Rf", "town"], ["Ad", "Rg", "town"],
	["Ra", "Re", "loop"], ["Re", "Rf", "loop"], ["Rf", "Rg", "loop"], ["Rg", "Rb", "loop"],
	["Rb", "Rc", "loop"], ["Rc", "Rd", "loop"], ["Rd", "Ra", "loop"],
]

## Every street and lane is the same road: same width, asphalt and paint. Only the race loop is wider.
const ROAD_WIDTH := {"town": 7.6, "country": 7.6, "pier": 6.6, "loop": 10.0}
const SIDEWALK := 2.6

# Roadblocks at district entrances: [district, edge a, edge b, t along edge from a]
const ROADBLOCKS := [
	["harbor", "M", "U", 0.25], ["harbor", "N", "Q", 0.25], ["harbor", "O", "R", 0.25], ["harbor", "T", "Wc", 0.1],
	["farms", "E", "Fa", 0.2], ["farms", "I", "Fd", 0.2],
	["works", "H", "Wa", 0.25], ["works", "L", "Wb", 0.25], ["works", "T", "Wc", 0.9],
	["airfield", "B", "Aa", 0.3], ["airfield", "C", "Ab", 0.3], ["airfield", "D", "Ae", 0.3],
]

# Restoration sites: id -> [district, pos(x,z), yaw, title, footprint(w,d)]
const SITES := {
	"square_fountain":   ["square", Vector2(0, 0), 0.0, "Plaza Fountain", Vector2(14, 14)],
	"square_bakery":     ["square", Vector2(-14, -46), 0.0, "Sunny Bakery", Vector2(14, 12)],
	"square_park":       ["square", Vector2(67, 0), 0.0, "Maple Park", Vector2(44, 40)],
	"square_cafe":       ["square", Vector2(-12, 46), PI, "Corner Cafe", Vector2(14, 12)],
	"square_clocktower": ["square", Vector2(14, -48), 0.0, "Town Clock Tower", Vector2(10, 10)],
	"square_market":     ["square", Vector2(-67, 0), 0.0, "Farmers Market", Vector2(40, 36)],
	"harbor_pier":       ["harbor", Vector2(0, 196), 0.0, "Fishing Pier", Vector2(10, 30)],
	"harbor_lighthouse": ["harbor", Vector2(-205, 175), 0.0, "Old Lighthouse", Vector2(14, 14)],
	"harbor_beachhuts":  ["harbor", Vector2(-125, 172), PI, "Beach Huts", Vector2(36, 12)],
	"harbor_icecream":   ["harbor", Vector2(55, 166), PI, "Ice Cream Kiosk", Vector2(10, 8)],
	"harbor_boats":      ["harbor", Vector2(-55, 200), 0.0, "Marina Boats", Vector2(36, 24)],
	"harbor_promenade":  ["harbor", Vector2(-60, 162), PI, "Seaside Promenade", Vector2(40, 8)],
	"farms_barn":        ["farms", Vector2(-200, -70), -PI / 2, "Big Red Barn", Vector2(24, 18)],
	"farms_orchard":     ["farms", Vector2(-205, 5), 0.0, "Apple Orchard", Vector2(36, 30)],
	"farms_windmill":    ["farms", Vector2(-215, -205), 0.0, "Windmill", Vector2(16, 16)],
	"farms_stand":       ["farms", Vector2(-140, 50), PI, "Farm Stand", Vector2(10, 8)],
	"farms_pond":        ["farms", Vector2(-140, -95), 0.0, "Duck Pond", Vector2(26, 22)],
	"farms_greenhouse":  ["farms", Vector2(-235, 75), PI, "Greenhouses", Vector2(22, 16)],
	"works_warehouse":   ["works", Vector2(205, -58), 0.0, "Warehouse", Vector2(30, 20)],
	"works_sawmill":     ["works", Vector2(241, 18), PI / 2, "Sawmill", Vector2(18, 24)],
	"works_garage":      ["works", Vector2(140, 62), -PI / 2, "Repair Garage", Vector2(18, 16)],
	"works_bridge":      ["works", Vector2(201, 90), 0.0, "Gantry Crane", Vector2(20, 14)],   # was (201,107): sat on the Wf-Wg road
	"works_depot":       ["works", Vector2(150, 172), PI, "Truck Depot", Vector2(30, 18)],
	"works_solar":       ["works", Vector2(238, 155), 0.0, "Solar Farm", Vector2(26, 40)],
	"air_hangar":        ["airfield", Vector2(68, -150), 0.0, "Big Hangar", Vector2(28, 22)],
	"air_tower":         ["airfield", Vector2(-62, -150), 0.0, "Control Tower", Vector2(12, 12)],
	"air_lights":        ["airfield", Vector2(75, -203), 0.0, "Runway Lights", Vector2(200, 24)],
	"air_museum":        ["airfield", Vector2(150, -150), 0.0, "Air Museum", Vector2(30, 22)],
	"air_diner":         ["airfield", Vector2(-80, -110), PI, "Runway Diner", Vector2(16, 12)],
	"air_raceloop":      ["airfield", Vector2(232, -203), 0.0, "Race Loop Gantry", Vector2(16, 10)],   # yaw 0: gantry spans the loop road
}

# Special buildings: kind -> list of [pos, yaw (facing the road), district]
## The family mansion plot on Harbor Road (assets/mansion kit, 48 x 42 m, driveway onto the road at +Z).
const MANSION := {"pos": Vector2(-188, 120), "size": Vector2(48, 42), "yaw": 0.0}

const SPECIAL := {
	"home_garage":    [[Vector2(-70, 48), 0.0, "square"]],
	"post_office":    [[Vector2(14, 48), PI, "square"]],
	"repair_garage":  [[Vector2(66, -48), 0.0, "square"], [Vector2(140, 62), -PI / 2, "works"]],
	"fire_station":   [[Vector2(-66, -48), 0.0, "square"]],
	"hospital":       [[Vector2(66, 48), PI, "square"]],
	"police_station": [[Vector2(-66, 100), 0.0, "harbor"]],
}

const STICKERS := {
	"square": [Vector2(-52, -56), Vector2(52, -56), Vector2(0, 12), Vector2(-88, 62), Vector2(88, -62), Vector2(52, 62), Vector2(-107, -87), Vector2(80, 12)],
	"harbor": [Vector2(-150, 182), Vector2(0, 208), Vector2(-230, 120), Vector2(80, 182), Vector2(-90, 125), Vector2(30, 130), Vector2(-195, 160), Vector2(100, 120)],
	"farms": [Vector2(-235, -100), Vector2(-150, -150), Vector2(-240, -240), Vector2(-185, 75), Vector2(-130, -60), Vector2(-200, 30), Vector2(-150, -230), Vector2(-245, 20)],
	"works": [Vector2(245, -80), Vector2(200, 0), Vector2(125, 100), Vector2(245, 180), Vector2(185, 70), Vector2(135, -70), Vector2(205, 180), Vector2(150, 125)],
	"airfield": [Vector2(-100, -245), Vector2(245, -245), Vector2(-20, -200), Vector2(120, -150), Vector2(0, -110), Vector2(180, -100), Vector2(240, -140), Vector2(-60, -190)],
}

# Viewpoints: [pos, yaw of the view]
const VIEWPOINTS := {
	"square": [[Vector2(0, -22), PI], [Vector2(95, 0), PI / 2]],
	"harbor": [[Vector2(0, 205), 0.0], [Vector2(-190, 168), -PI / 4]],
	"farms": [[Vector2(-200, -190), PI * 0.75], [Vector2(-168, 0), PI / 2]],
	"works": [[Vector2(240, 95), PI / 2], [Vector2(175, -80), PI]],
	"airfield": [[Vector2(-75, -200), -PI / 2], [Vector2(225, -225), PI / 4]],
}

const BUS_STOPS := {
	"square": [Vector2(-60, -30), Vector2(60, 30), Vector2(0, -80), Vector2(0, 80), Vector2(-100, 0), Vector2(100, 0)],
	"harbor": [Vector2(-130, 148), Vector2(60, 148), Vector2(-35, 115)],
	"farms": [Vector2(-140, -30), Vector2(-168, -80), Vector2(-195, 48)],
	"works": [Vector2(140, -30), Vector2(170, 120), Vector2(200, -30)],
	"airfield": [Vector2(0, -130), Vector2(150, -130), Vector2(-35, -150)],
}
