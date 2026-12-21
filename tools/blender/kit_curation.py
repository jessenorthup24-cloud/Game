# Curate the low-poly kit: categorise items (from contact-sheet review), copy the curated meshes into
# assets/props/meshes/ and write assets/props/catalog.json.
# Usage: python3 kit_curation.py /tmp/kit /tmp/kit_res /home/claude/game/assets/props
import json, os, shutil, sys

KIT, RES, OUT = sys.argv[1:4]

def n(z, i):
    return "Vung%s_Item_%03d" % (("%02d" % z) if z in (4, 5, 6, 7, 8, 9) else str(z), i)

C = {}  # name -> (category, label)
def add(cat, z, ids, label=""):
    for i in ids:
        C[n(z, i)] = (cat, label)

# --- buildings ---
add("house", 7, [15, 16, 18, 50, 53, 60, 72, 100, 105, 119, 120, 125, 174, 175, 176, 179], "house")
add("house", 19, [2, 3], "farmhouse")
add("house", 14, [71, 72, 73, 74], "timber house")
add("shop", 7, [133, 134, 145, 146, 164, 165, 166, 168, 178], "shop")
add("shop", 6, [181, 182, 399, 401, 365], "shop")
add("apartment", 6, [172, 240, 253, 254, 255, 256, 257, 258, 259, 260], "apartment block")
add("apartment", 7, [27, 82], "brick apartments")
add("civic", 6, [180], "hospital")
add("civic", 6, [291], "fire station")
add("civic", 6, [308], "police station")
add("civic", 6, [190], "town hall")
add("civic", 6, [304], "school")
add("civic", 6, [306], "cinema")
add("civic", 6, [178], "garage")
add("civic", 7, [33, 137], "gas station")
add("industry", 7, [23, 28, 29, 81, 83, 84], "factory / warehouse")
add("industry", 6, [310, 391, 313, 314], "warehouse / quonset")
add("industry", 7, [14], "cooling tower")
add("industry", 6, [387, 403], "water tower")
add("industry", 6, [312], "oil pump")
add("industry", 6, [357, 359], "pumps")
add("construction", 7, [140], "house under construction")
add("construction", 16, [6, 4], "tower crane")
add("construction", 8, [52, 54], "crane")
add("construction", 16, [63, 77, 78, 86, 87, 88, 90, 92, 93, 100, 101, 103, 104, 105, 106, 35, 58], "building materials")
add("container", 10, [90, 91, 92, 93, 94], "shipping container")
add("airfield", 6, [75], "control tower")
add("airfield", 6, [102, 13, 14, 38, 99], "hangar / terminal")
add("airfield", 6, [389], "helipad")
add("airfield", 6, [396, 120], "radio tower")
add("farm", 19, [17], "red barn")
add("farm", 19, [18], "silo")
add("farm", 19, [16], "shed")
add("farm", 19, [19, 20, 21, 22, 24, 26, 27, 28, 34, 35], "farm props")
add("crop", 19, [29, 30, 31, 32, 33, 37, 38, 39, 40, 41], "crops / flowers")
add("farm", 14, [40, 39], "windmill")
add("farm", 14, [31, 32], "well")
add("farm", 29, [20], "water tower")
add("animal", 23, [1, 8, 9, 10, 22, 25, 27, 28], "animal")
add("solar", 12, [75, 76, 77, 78, 201], "solar panel")
add("fence", 20, [84, 85, 86, 87], "wood fence")
add("fence", 19, [8, 9, 11, 12, 13], "fence / gate")
add("fence", 22, [20, 21], "fence")
# --- harbor ---
add("harbor", 19, [4], "lighthouse")
add("harbor", 24, [5], "beach hut")
add("beach", 24, [2, 3, 4, 10, 11, 13, 19, 21, 24, 27, 28], "beach props")
add("harbor", 6, [293, 418], "lifeguard / terminal")
add("boat", 10, [35, 46, 48, 49], "boat")
add("boat", 4, [104, 105, 106], "raft / rowboat")
add("boat", 7, [59, 76], "wrecked boat")
add("dock", 4, [41, 42, 58, 84, 101, 65], "dock posts / planks")
add("palm", 2, [2, 3, 4, 5, 6, 7], "palm")
# --- street & park ---
add("street", 6, [278, 280, 281, 351, 276, 340, 344, 349, 352, 316, 317, 318, 262, 263, 277, 272], "street furniture")
add("street", 1, [153, 268, 267, 52, 75, 76, 25, 26, 202], "street / garden props")
add("street", 17, [169, 118, 155, 126, 87, 79], "cones / barrels / barriers")
add("street", 12, [320, 305], "planter")
add("park", 9, [9, 13, 12, 23, 24, 25, 27, 28, 29, 32, 33, 34, 35, 36, 37, 38, 39, 31], "fair / kiosks")
add("park", 6, [264, 295], "swing / ice cream cart")
add("park", 14, [29], "market stall")
add("park", 25, [8, 20], "sports")
add("park", 10, [37, 153, 154, 155, 160], "picnic table / parcels")
add("park", 22, [14, 17, 43, 44, 69, 70], "bench / table / crates / pumpkins")
add("park", 31, [49, 54, 53], "balloons / arch")
add("park", 21, [61, 63, 26, 28, 31], "campfire / lantern / tents")
# --- nature ---
add("tree", 20, [1, 3, 4, 5, 6, 7, 8, 16, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 31, 40, 41], "tree")
add("tree", 11, [27, 28], "red maple")
add("tree", 21, [12, 13, 18, 19, 20, 22, 24], "autumn tree")
add("bush", 20, [61, 62, 63, 64, 79, 80, 81, 82, 90], "bush / hedge / topiary")
add("grass", 20, [74, 75, 76, 77, 78], "grass tuft")
add("flower", 2, [17], "flower")
add("nature", 20, [71, 72, 83, 89], "stump / logs / log bench")
add("rock", 21, [36, 37, 38, 39, 43, 44, 46], "rock")
add("rock", 2, [39, 42, 47, 49, 58, 62, 68, 69, 70, 72, 73, 74], "rock")
add("nature", 21, [57, 58], "mushroom")
# --- restoration 'before' ---
add("rubble", 7, [57, 58, 74, 75, 92, 93, 110, 111, 126, 127, 155, 156, 38], "rubble / wreck")

THEMES = {1: "indoor furniture", 2: "beach/desert nature", 3: "snow", 4: "pirates / road tiles / terrain", 5: "egypt",
          6: "city / airport / industry", 7: "suburb / industry / ruins", 8: "asian town / tech", 9: "fairground / kiosks",
          10: "vehicles / trains / boats / containers", 11: "japanese", 12: "sci-fi", 13: "desert palace", 14: "medieval",
          15: "house parts", 16: "construction", 17: "apocalypse / hospital", 18: "people (T-pose)", 19: "farm",
          20: "forest", 21: "autumn / camping", 22: "halloween / dungeon", 23: "animals", 24: "beach", 25: "sports",
          26: "music", 27: "survival gear", 28: "tribal", 29: "wild west", 30: "military", 31: "party / weapons",
          32: "food", 33: "space"}

os.makedirs(os.path.join(OUT, "meshes"), exist_ok=True)
items = []
for z in range(1, 34):
    info = json.load(open(os.path.join(KIT, "zone_%d_info.json" % z)))
    for name in sorted(info):
        v = info[name]
        cat, label = C.get(name, ("uncurated", ""))
        e = {"name": name, "zone": z, "theme": THEMES[z], "category": cat, "label": label,
             "size": v["size"], "min": v["min"], "tris": v["tris"], "shipped": name in C}
        if name in C:
            e["mesh"] = "res://assets/props/meshes/%s.res" % name
            shutil.copy(os.path.join(RES, name + ".res"), os.path.join(OUT, "meshes", name + ".res"))
        items.append(e)
missing = [k for k in C if not any(i["name"] == k for i in items)]
json.dump(items, open(os.path.join(OUT, "catalog.json"), "w"), indent=0)
print("items", len(items), "curated", len(C), "missing", missing)
