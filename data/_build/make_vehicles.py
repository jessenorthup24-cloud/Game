"""Agent C: curated garage -> data/vehicles.json (models are Agent A catalog ids, e.g. car_263)."""
import json, os
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
# id, model, name, category, price, level, roles, engine, horn, top_speed, accel, handling, blurb
V = [
 ("ladybug", "car_263", "Ladybug", "car", 0, 1, ["car"], "car", "small_car_horn", 58, 0.72, 0.85, "Your trusty little runabout. Smells faintly of mints."),
 ("red_bicycle", "bike_012", "Red Bicycle", "bike", 120, 1, ["bike"], "bicycle", "bicycle_bell_01", 35, 0.55, 0.95, "Ding ding! The slowest, happiest way around town."),
 ("zippy", "car_259", "Zippy", "car", 250, 1, ["car"], "electric_car", "small_car_horn", 56, 0.8, 0.9, "A tiny electric city car that parks anywhere."),
 ("mint_scooter", "bike_011", "Mint Scooter", "bike", 300, 2, ["bike"], "scooter", "scooter_horn", 48, 0.75, 0.95, "Breezy, minty and perfect for parcels."),
 ("post_van", "car_016", "Post Van", "van", 400, 2, ["van"], "van", "car_horn_double", 55, 0.6, 0.75, "Official parcel hauler of Sunnyside."),
 ("sunny_cab", "car_033", "Sunny Cab", "taxi", 450, 2, ["taxi", "car"], "car", "car_horn_short_02", 60, 0.7, 0.8, "Where to, neighbor?"),
 ("sky_hatch", "car_028", "Sky Hatch", "car", 550, 3, ["car"], "car", "car_horn_short_01", 64, 0.75, 0.85, "Sporty little hatch with a sky-blue smile."),
 ("pizza_moto", "bike_009", "Delivery Moto", "bike", 600, 3, ["bike"], "motorbike", "motorbike_horn", 60, 0.85, 0.9, "Hot deliveries, cool breeze."),
 ("surf_camper", "car_031", "Surf Camper", "van", 700, 3, ["van"], "van", "vintage_horn", 54, 0.55, 0.72, "Groovy vibes and a cooler full of lemonade."),
 ("scoops", "truck_027", "Scoops Ice Cream Van", "van", 850, 3, ["icecream", "van"], "van", "bulb_horn_01", 50, 0.55, 0.72, "Plays a jingle. Kids come running."),
 ("hook_tow", "emergency_016", "Hook Tow Truck", "tow", 950, 4, ["tow"], "truck", "truck_air_horn_02", 55, 0.55, 0.7, "Gently hauls broken-down cars back to the garage."),
 ("checker_cab", "car_041", "Checker Cab", "taxi", 800, 4, ["taxi", "car"], "car", "car_horn_long", 62, 0.7, 0.8, "A classic cab with a classic honk."),
 ("patrol_car", "emergency_014", "Patrol Car", "police", 1100, 5, ["police", "car"], "car", "car_horn_high", 66, 0.75, 0.82, "Helping lost tourists and checking on neighbors."),
 ("ambulance", "emergency_015", "Ambulance", "ambulance", 1200, 5, ["ambulance"], "van", "car_horn_double", 60, 0.6, 0.75, "Mostly delivers soup and good cheer."),
 ("green_minibus", "truck_024", "Little Green Bus", "bus", 1050, 5, ["bus"], "van", "bus_horn", 52, 0.5, 0.7, "A short bus for a short town."),
 ("red_pickup", "car_009", "Red Pickup", "truck", 1200, 6, ["truck", "car"], "muscle_car", "car_horn_short_01", 62, 0.7, 0.75, "Hauls hay, crates and the occasional goat."),
 ("old_red_tractor", "construction_010", "Old Red Tractor", "farm", 1250, 6, ["farm"], "tractor", "vintage_horn", 36, 0.5, 0.8, "Slow, steady and loved by every hen."),
 ("farm_stake", "car_026", "Farm Stake Truck", "truck", 1400, 6, ["farm", "truck"], "van", "vintage_horn", 52, 0.55, 0.72, "Wooden sides, sunny disposition."),
 ("woody_wagon", "car_224", "Woody Wagon", "car", 1000, 6, ["car"], "car", "car_horn_long", 62, 0.65, 0.8, "Wood-paneled and picnic-ready."),
 ("fire_engine", "emergency_006", "Fire Engine", "fire", 1650, 7, ["fire"], "truck", "truck_horn_long", 55, 0.55, 0.68, "Big, red and very brave."),
 ("double_decker", "truck_013", "Double-Decker", "bus", 1800, 7, ["bus"], "truck", "bus_horn", 48, 0.45, 0.62, "Best views in town from the top deck."),
 ("big_green_tractor", "construction_009", "Big Green Tractor", "farm", 2000, 8, ["farm"], "tractor", "truck_air_horn_01", 40, 0.55, 0.75, "The farmers' pride and joy."),
 ("flatbed", "truck_021", "Flatbed Truck", "truck", 1900, 8, ["truck", "construction"], "truck", "truck_air_horn_01", 54, 0.55, 0.7, "Carries planks, bricks and big ideas."),
 ("dump_truck", "construction_005", "Dump Truck", "construction", 2200, 9, ["construction"], "truck", "truck_air_horn_02", 50, 0.5, 0.65, "Tips gravel with a satisfying rumble."),
 ("cement_mixer", "construction_002", "Cement Mixer", "construction", 2400, 9, ["construction"], "truck", "truck_horn_long", 48, 0.45, 0.62, "Round and round it goes."),
 ("pink_cruiser", "car_166", "Pink Cruiser", "car", 2300, 10, ["car", "taxi"], "muscle_car", "car_horn_long", 66, 0.65, 0.78, "Tail fins and a lot of charm."),
 ("tidy_truck", "construction_007", "Tidy Garbage Truck", "truck", 2100, 10, ["truck"], "truck", "truck_air_horn_01", 50, 0.5, 0.65, "Keeps Sunnyside spotless."),
 ("school_bus", "truck_011", "School Bus", "bus", 2200, 10, ["bus"], "truck", "bus_horn", 50, 0.5, 0.65, "Seatbelts on, sing-along optional."),
 ("fire_chief", "emergency_012", "Fire Chief", "fire", 2600, 11, ["fire", "car"], "car", "car_horn_high", 68, 0.75, 0.8, "First on the scene, with a thermos of cocoa."),
 ("rally_mini", "racecar_109", "Rally Mini", "race", 2700, 11, ["race", "car"], "rally_car", "small_car_horn", 74, 0.9, 0.95, "Small car, big grin."),
 ("hot_rod", "car_238", "Flame Hot Rod", "car", 3000, 12, ["car", "race"], "muscle_car", "car_horn_angry" if False else "car_horn_long", 74, 0.9, 0.75, "Rumbles politely at stop signs."),
 ("rally_bug", "racecar_097", "Rally Bug", "race", 3100, 12, ["race", "car"], "rally_car", "small_car_horn", 76, 0.88, 0.92, "Racing stripes on a friendly face."),
 ("camper_rv", "truck_016", "Camper RV", "van", 2900, 13, ["van"], "truck", "vintage_horn", 50, 0.45, 0.62, "A tiny home on wheels."),
 ("vintage_racer", "racecar_106", "Vintage Racer", "race", 3500, 13, ["race"], "race_car", "vintage_horn", 78, 0.92, 0.9, "A 1950s speedster with a polished grille."),
 ("orange_thunder", "car_099", "Orange Thunder", "race", 3400, 14, ["race", "car"], "muscle_car", "car_horn_long", 78, 0.9, 0.8, "Loud paint, gentle soul."),
 ("roadster", "car_267", "Vintage Roadster", "car", 3800, 16, ["car", "taxi"], "car", "vintage_horn", 66, 0.65, 0.8, "Sunday-drive royalty."),
 ("teal_formula", "racecar_092", "Teal Formula", "race", 4200, 18, ["race"], "race_car", "car_horn_high", 80, 1.0, 1.0, "The fastest thing in Sunnyside. Still stops for ducks."),
]
SPECIAL = [  # sticker set rewards (district, ...)
 ("square", "pumpkin_car", "car_058", "Pumpkin Car", "car", ["car"], "car", "bulb_horn_02", 58, 0.75, 0.88, "Grown, not built. Reward for the Maple Square sticker set."),
 ("harbor", "hot_dog_truck", "truck_014", "Hot Dog Truck", "van", ["van", "icecream"], "van", "bulb_horn_01", 52, 0.55, 0.7, "Relish the ride! Reward for the Seaside Harbor sticker set."),
 ("farms", "garden_cart", "bike_001", "Garden Cart", "car", ["car"], "golf_cart", "bicycle_bell_02", 40, 0.7, 0.95, "Whisper quiet. Reward for the Clover Farms sticker set."),
 ("works", "dino_monster", "car_007", "Dino Monster Truck", "car", ["car", "truck"], "muscle_car", "truck_horn_long", 62, 0.8, 0.7, "RAWR (politely). Reward for the Ironworks Quarry sticker set."),
 ("airfield", "neon_cycle", "bike_005", "Neon Light Cycle", "bike", ["bike", "race"], "motorbike", "car_horn_high", 76, 0.95, 0.95, "From the future, for the future. Reward for the Skyfield sticker set."),
]

PRICE_SCALE = 2.3  # tuned so the whole showroom costs ~26k coins (~2-3 h of jobs on top of restorations)

def main():
    cat_path = f"{ROOT}/assets/vehicles/catalog.json"
    catalog = {}
    if os.path.exists(cat_path):
        for r in json.load(open(cat_path)):
            catalog[r["id"]] = r
    rows = []
    for (vid, model, name, cat, price, lv, roles, eng, horn, ts, ac, hd, blurb) in V:
        price = 0 if price == 0 else max(100, int(round(PRICE_SCALE * price ** 0.78 / 50.0)) * 50)
        rows.append({"id": vid, "model": model, "name": name, "category": cat, "price": price, "unlock_level": lv,
                     "roles": roles, "engine": eng, "horn": horn, "description": blurb,
                     "stats": {"top_speed": ts, "top_speed_kmh": ts, "accel": ac, "handling": hd},
                     "thumb": f"res://assets/vehicles/thumbs/{model}.png", "starter": vid == "ladybug"})
    for (dist, vid, model, name, cat, roles, eng, horn, ts, ac, hd, blurb) in SPECIAL:
        rows.append({"id": vid, "model": model, "name": name, "category": cat, "price": 0, "unlock_level": 1,
                     "roles": roles, "engine": eng, "horn": horn, "description": blurb, "special": True, "reward_set": dist,
                     "stats": {"top_speed": ts, "top_speed_kmh": ts, "accel": ac, "handling": hd},
                     "thumb": f"res://assets/vehicles/thumbs/{model}.png", "starter": False})
    missing = [r["model"] for r in rows if catalog and r["model"] not in catalog]
    if missing:
        print("WARNING models not in catalog:", missing)
    json.dump(rows, open(f"{ROOT}/data/vehicles.json", "w"), indent=1)
    print(len(rows), "vehicles; shop total", sum(r["price"] for r in rows), [(r["id"], r["price"]) for r in rows[:6]])
    # sticker set rewards into districts.json
    dp = f"{ROOT}/data/districts.json"
    ds = json.load(open(dp))
    for d in ds:
        for s in SPECIAL:
            if s[0] == d["id"]:
                d["sticker_reward_vehicle"] = s[1]
    json.dump(ds, open(dp, "w"), indent=1, ensure_ascii=False)
main()
