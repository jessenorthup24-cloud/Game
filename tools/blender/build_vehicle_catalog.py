# Build assets/vehicles/catalog.json from conversion metadata + hand classification (from thumbnail review).
# Usage: python3 build_vehicle_catalog.py META_JSON THUMB_DIR OUT_JSON
import json, sys, colorsys
from PIL import Image

meta = json.load(open(sys.argv[1]))
THUMBS = sys.argv[2]

# id: (name, kind, drivable, notes)
H = {
 "bike_001": ("Golf Cart", "other", True, "cute 4-wheel cart"),
 "bike_002": ("Snowmobile", "other", False, "skis, no road wheels"),
 "bike_003": ("White Touring Motorbike", "motorbike", True, ""),
 "bike_004": ("Orange Quad Bike", "other", True, "4-wheel ATV"),
 "bike_005": ("Neon Light Cycle", "motorbike", True, "futuristic glowing wheels"),
 "bike_006": ("Black & Yellow Sport Bike", "motorbike", True, ""),
 "bike_007": ("Red Sport Bike", "motorbike", True, ""),
 "bike_008": ("Green Classic Motorbike", "motorbike", True, ""),
 "bike_009": ("Red Delivery Motorbike", "motorbike", True, "delivery box on the back: parcel jobs"),
 "bike_010": ("Blue Dirt Bike", "motorbike", True, ""),
 "bike_011": ("Mint Vespa Scooter", "scooter", True, ""),
 "bike_012": ("Red Bicycle", "bicycle", True, ""),
 "construction_001": ("Giant Mining Dump Truck", "construction", True, "huge"),
 "construction_002": ("White Cement Mixer", "construction", True, ""),
 "construction_003": ("Yellow Pontoon Machine", "other", False, "no wheels"),
 "construction_004": ("Red Cement Mixer", "construction", True, ""),
 "construction_005": ("Blue Dump Truck", "construction", True, ""),
 "construction_006": ("Red Snowplow Tractor", "tractor", True, "front plow blade"),
 "construction_007": ("Green Garbage Truck", "garbage", True, ""),
 "construction_008": ("Yellow Dump Truck", "construction", True, ""),
 "construction_009": ("Green Farm Tractor", "tractor", True, ""),
 "construction_010": ("Red Vintage Tractor", "tractor", True, ""),
 "construction_011": ("Yellow Forklift", "construction", True, ""),
 "emergency_001": ("Red Ladder Fire Engine", "fire", True, ""),
 "emergency_002": ("Heavy Wrecker Truck", "tow", True, "big rig wrecker"),
 "emergency_003": ("Grey Flatbed Tow Truck", "tow", True, "carries a red car on the bed"),
 "emergency_004": ("Blue Flatbed Tow Truck", "tow", True, "carries a yellow car on the bed"),
 "emergency_005": ("Airport Tug", "other", True, "airfield pushback tug"),
 "emergency_006": ("Red Fire Truck", "fire", True, ""),
 "emergency_007": ("Yellow Flatbed Tow Truck", "tow", True, "empty flatbed"),
 "emergency_008": ("Tan Hook Tow Truck", "tow", True, "classic crane hook"),
 "emergency_009": ("Black SWAT Truck", "police", True, ""),
 "emergency_010": ("Blue Police Van", "police", True, ""),
 "emergency_011": ("Sheriff Cruiser", "police", True, ""),
 "emergency_012": ("Fire Chief SUV", "fire", True, "white SUV with red beacon"),
 "emergency_013": ("Vintage Tow Truck", "tow", True, "rounded classic pickup with hook"),
 "emergency_014": ("Blue & Yellow Police Car", "police", True, ""),
 "emergency_015": ("Ambulance", "ambulance", True, ""),
 "emergency_016": ("Tan Tow Truck", "tow", True, "hook tow"),
 "emergency_017": ("Black SWAT Van", "police", True, ""),
 "truck_001": ("White City Bus", "bus", True, ""),
 "truck_002": ("Red Coach Bus", "bus", True, ""),
 "truck_003": ("Car Transporter", "truck", True, "long semi with car rack"),
 "truck_004": ("Green Log Truck", "truck", True, "semi with logs"),
 "truck_005": ("Blue Box Semi", "truck", True, ""),
 "truck_006": ("Red Semi with Silver Trailer", "truck", True, ""),
 "truck_007": ("Red Tour Coach", "bus", True, ""),
 "truck_008": ("Log Truck", "truck", True, ""),
 "truck_009": ("Green Garbage Truck", "garbage", True, ""),
 "truck_010": ("Silver Aero Semi", "truck", True, ""),
 "truck_011": ("Yellow School Bus", "bus", True, ""),
 "truck_012": ("Red & White Articulated Bus", "bus", True, ""),
 "truck_013": ("Red Double-Decker Bus", "bus", True, ""),
 "truck_014": ("Hot Dog Truck", "van", True, "giant hot dog on the roof: food truck"),
 "truck_015": ("Green City Bus", "bus", True, ""),
 "truck_016": ("Vintage Camper RV", "van", True, ""),
 "truck_017": ("Yellow School Bus", "bus", True, ""),
 "truck_018": ("Green Vintage Bus", "bus", True, ""),
 "truck_019": ("Red Container Semi", "truck", True, ""),
 "truck_020": ("Green Tanker Semi", "truck", True, ""),
 "truck_021": ("Orange Flatbed Truck", "truck", True, ""),
 "truck_022": ("Blue Armored Van", "van", True, ""),
 "truck_023": ("Brown Box Truck", "truck", True, ""),
 "truck_024": ("Green Minibus", "bus", True, ""),
 "truck_025": ("Brown Parcel Van", "van", True, "step van, good for parcels"),
 "truck_026": ("Yellow Flatbed Truck", "truck", True, ""),
 "truck_027": ("Ice Cream Truck", "van", True, "striped awning ice cream van"),
 "truck_028": ("Blue Log Truck", "truck", True, ""),
 "truck_029": ("Orange Flatbed Truck", "truck", True, ""),
 "truck_030": ("Green Box Truck", "truck", True, ""),
 "truck_031": ("Green & White Delivery Van", "van", True, ""),
 "truck_032": ("Wooden Cargo Trailer", "other", False, "trailer only, single axle"),
 "car_001": ("White Monster Truck", "car", True, "monster truck"),
 "car_002": ("Black Monster Truck", "car", True, "monster truck"),
 "car_003": ("Purple Monster Truck", "car", True, "monster truck"),
 "car_004": ("Blue Monster Truck", "car", True, "monster truck"),
 "car_005": ("Yellow Monster Wagon", "car", True, "monster truck"),
 "car_006": ("Yellow Monster Buggy", "car", True, "monster truck"),
 "car_007": ("Dino Monster Truck", "car", True, "monster truck with dinosaur body"),
 "car_008": ("Yellow Monster Pickup", "car", True, "monster truck"),
 "car_009": ("Red Pickup", "pickup", True, ""), "car_010": ("Blue Pickup", "pickup", True, ""),
 "car_011": ("Orange Pickup", "pickup", True, ""), "car_012": ("Black Limousine", "car", True, ""),
 "car_013": ("Lime Minibus", "van", True, ""), "car_014": ("Rally 4x4", "car", True, "off-road"),
 "car_015": ("Red Boxy SUV", "car", True, ""), "car_016": ("Yellow Mail Van", "van", True, "DELIVEX courier van: mail/parcel van"),
 "car_017": ("Red Minivan", "van", True, ""), "car_018": ("Black A-Team Van", "van", True, ""),
 "car_019": ("White Van", "van", True, ""), "car_020": ("Yellow Van", "van", True, ""),
 "car_021": ("Orange Classic Pickup", "pickup", True, ""), "car_022": ("Red 4x4 Pickup", "pickup", True, ""),
 "car_023": ("Yellow Hummer", "car", True, ""), "car_024": ("Blue Minivan", "van", True, ""),
 "car_025": ("Orange Muscle Sedan", "car", True, ""), "car_026": ("Red Vintage Farm Truck", "pickup", True, "wooden stake bed: farm jobs"),
 "car_027": ("Yellow Cyber Truck", "pickup", True, ""), "car_028": ("Sky Blue Hatchback", "car", True, ""),
 "car_029": ("Tan Safari SUV", "car", True, "roof rack"), "car_030": ("Red Jeep", "car", True, ""),
 "car_031": ("Blue Hippie Bus", "van", True, "classic camper van"), "car_032": ("Red Pickup", "pickup", True, ""),
 "car_033": ("Yellow Taxi", "taxi", True, ""), "car_034": ("Black Boxy SUV", "car", True, ""),
 "car_035": ("Orange Pickup", "pickup", True, ""), "car_036": ("Orange Station Wagon", "car", True, ""),
 "car_037": ("White Kei Truck", "pickup", True, "tiny truck"), "car_038": ("Green Jeep", "car", True, ""),
 "car_039": ("Tan Vintage Pickup", "pickup", True, ""), "car_040": ("Yellow Vintage Pickup", "pickup", True, ""),
 "car_041": ("Classic Yellow Taxi", "taxi", True, ""), "car_042": ("Purple Van", "van", True, ""),
 "car_043": ("Orange Boxy Wagon", "car", True, ""), "car_056": ("Cream Vintage Pickup", "pickup", True, ""),
 "car_057": ("Silver Limousine", "car", True, ""), "car_058": ("Pumpkin Bubble Car", "car", True, "tiny round car with a stem"),
 "car_088": ("Kit Car Chassis", "other", False, "unfinished frame"), "car_093": ("Rusty Old Pickup", "pickup", True, "unpainted rust bucket"),
 "car_098": ("Orange Pickup", "pickup", True, ""), "car_099": ("Orange Stock Car 01", "car", True, ""),
 "car_109": ("Blue SUV", "car", True, ""), "car_131": ("Black SUV", "car", True, ""),
 "car_166": ("Pink Classic Cruiser", "car", True, ""), "car_168": ("Salmon Vintage Sedan", "car", True, ""),
 "car_215": ("Pink Classic Coupe", "car", True, ""), "car_224": ("Woody Station Wagon", "car", True, ""),
 "car_225": ("Orange Pickup", "pickup", True, ""), "car_238": ("Hot Rod", "car", True, "exposed engine"),
 "car_242": ("Black Hot Rod", "car", True, "exposed engine"), "car_254": ("Red Hot Rod", "car", True, "exposed engine"),
 "car_255": ("Red Mini", "car", True, ""), "car_256": ("Lime Rally Hatch", "car", True, ""),
 "car_257": ("Red Boxy Jeep", "car", True, ""), "car_258": ("Blue Hatchback", "car", True, ""),
 "car_259": ("Tiny City Car", "car", True, "smart-car style"), "car_263": ("Red Beetle", "car", True, ""),
 "car_266": ("Red Mini Cooper", "car", True, ""), "car_267": ("Red Vintage Roadster", "car", True, "1930s style"),
 "racecar_004": ("Yellow Formula Racer", "race", True, "open wheel"), "racecar_011": ("Blue Formula Racer", "race", True, "open wheel"),
 "racecar_015": ("Orange Formula Racer", "race", True, "open wheel"), "racecar_016": ("Yellow Formula Racer", "race", True, "open wheel"),
 "racecar_019": ("Red & White Formula Racer", "race", True, "open wheel"), "racecar_020": ("Black & Gold Formula Racer", "race", True, "open wheel"),
 "racecar_067": ("White Formula Racer", "race", True, "open wheel"), "racecar_092": ("Teal Formula Racer", "race", True, "open wheel"),
 "racecar_106": ("Vintage Cigar Racer", "race", True, "1950s open wheel"), "racecar_109": ("Rally Mini", "race", True, ""),
 "racecar_097": ("Rally Beetle", "race", True, ""), "racecar_101": ("Pink Rally Hatch", "race", True, ""),
 "racecar_001": ("Yellow GT Racer", "race", True, "has a tiny stray decal speck beside it; prefer others"),
 "racecar_003": ("Yellow Touring Racer", "race", True, "has a tiny stray decal speck beside it; prefer others"),
}
A = {"001":"Jumbo Jet","002":"White Airliner","003":"Striped Hot Air Balloon","004":"Blue Regional Jet","005":"Green Regional Jet",
 "006":"Tiltrotor","007":"Red Blimp","008":"Rainbow Hot Air Balloon","009":"Twin-Rotor Helicopter","010":"Green Fighter Jet",
 "011":"Business Jet","012":"Red Attack Helicopter","013":"Green Stealth Wing","014":"Black Stealth Jet","015":"White Fighter Jet",
 "016":"Stealth Bomber","017":"White Private Jet","018":"Silver Stealth Jet","019":"Black Stealth Jet","020":"Green Helicopter",
 "021":"Purple Light Plane","022":"Purple Twin Prop","023":"Green Prop Plane","024":"Yellow Seaplane","025":"Black & White Helicopter",
 "026":"Pink Helicopter","027":"Sky Blue Cessna","028":"Tan Vintage Bomber","029":"Rainbow Prop Plane","030":"Black Helicopter",
 "031":"White Jet Fighter","032":"Red Biplane","033":"Black & White Helicopter"}
for k, v in A.items():
    H["aircraft_" + k] = (v, "aircraft", False, "scenery for airfield/museum")
PICKUPS = {"car_009","car_010","car_011","car_021","car_022","car_026","car_027","car_032","car_035","car_037","car_039","car_040","car_056","car_093","car_098","car_225"}

def color_word(png):
    try:
        im = Image.open(png).convert("RGBA").resize((64, 64))
    except Exception:
        return "grey"
    buckets = {}
    for r, g, b, a in im.getdata():
        if a < 200:
            continue
        h, l, s = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
        if s < 0.25 or l < 0.12 or l > 0.92:
            w = "black" if l < 0.22 else ("white" if l > 0.75 else "grey")
            wt = 0.35
        else:
            d = h * 360
            w = ("red" if d < 15 or d >= 340 else "orange" if d < 40 else "yellow" if d < 65 else "lime" if d < 90 else
                 "green" if d < 160 else "teal" if d < 190 else "blue" if d < 250 else "purple" if d < 290 else "pink")
            if w == "orange" and l < 0.42 and s < 0.6:
                w = "brown"
            wt = 1.0
        buckets[w] = buckets.get(w, 0) + wt
    if not buckets:
        return "grey"
    return max(buckets, key=buckets.get)

out = []
for vid in sorted(meta):
    m = meta[vid]
    col = color_word("%s/%s.png" % (THUMBS, vid))
    pack = m["pack"]
    prefix = vid.split("_")[0]
    num = vid.split("_")[1]
    if vid in H:
        name, kind, drv, notes = H[vid]
    elif prefix == "aircraft":
        name, kind, drv, notes = ("%s Aircraft %s" % (col.title(), num), "aircraft", False, "scenery for airfield/museum")
    elif prefix == "military":
        name, kind, drv, notes = ("%s Military Vehicle %s" % (col.title(), num), "military", False, "scenery (museum/airfield display)")
    elif prefix == "racecar":
        name, kind, drv, notes = ("%s Race Car %s" % (col.title(), num), "race", True, "")
    elif prefix == "emergency":
        name, kind, drv, notes = ("%s Police Car %s" % (col.title(), num), "police", True, "")
    elif prefix == "car":
        style = "Pickup" if vid in PICKUPS else ("Sports Car" if m["height"] < 1.45 else "Car")
        name, kind, drv, notes = ("%s %s" % (col.title(), style), "pickup" if vid in PICKUPS else "car", True, "")
    else:
        name, kind, drv, notes = (vid, "other", False, "")
    if not m["wheels"]:
        drv = False
    out.append({"id": vid, "file": m["file"], "thumb": "res://assets/vehicles/thumbs/%s.png" % vid, "pack": pack,
                "name": name, "kind": kind, "length": m["length"], "width": m["width"], "height": m["height"],
                "wheels": m["wheels"], "wheel_radius": m["wheel_radius"], "wheel_info": m["wheel_info"],
                "colors": col, "drivable": drv, "tris": m["tris"], "notes": notes})
json.dump(out, open(sys.argv[3], "w"), indent=1)
from collections import Counter
print(len(out), Counter(o["kind"] for o in out))
