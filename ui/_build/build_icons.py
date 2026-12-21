"""Agent C asset pipeline: copies curated UI icons, renders glyph-only icons and die-cut stickers.
Run: python3 -I ui/_build/build_icons.py  (from project root). Folder has .gdignore."""
import os, re, json, shutil, subprocess, sys
from PIL import Image, ImageFilter, ImageDraw, ImageChops
RAW = "/home/claude/assets_raw/ui"
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets/ui")

COLOR = """home car collection-book wishlist settings play close check back forward lock unlock coin coins gem gift trophy
chest map quest-scroll camera photo-frame photo-gallery music-volume effects-volume haptics sensitivity graphics-quality
reset-defaults update download star heart sparkle level-up store-front sailboat barn anvil helicopter airplane-mode package
user repair cake fire shield-check bus wheat hammer finish-line cart key info help warning lucky-clover rainbow sun
party-popper crown medal treasure-hunt quest-complete bonus-chest piggy-bank coin-sack calendar-check route waypoint
garden-hoe fishing-rod build-wall watchtower tent campfire flag location bicycle train fuel-pump road-sign megaphone
react-wave emoji-smile heart-plus collection-book trophy-case daily-reward reward-claim tier-up interact-hand
speedometer checkpoint touch-hold swipe touch-tap minus plus moon cloud
harvest-basket luggage magnet quest-marker wood-log ice-cream fireworks balloon tractor gem-pack achievement
fast-travel discovered-area signpost photo-mode shutter music-on sound-on vibrate retry trash edit leaderboard
lightning hint grid-menu rewind""".split()
SOLID = """megaphone rewind undo grid-menu menu map interact-hand coin star close location waypoint check lock
cancel package user repair cake fire shield-check bus wheat hammer finish-line heart sparkle camera gift
quest-scroll chevron-left chevron-right chevron-up chevron-down home car settings collection-book wishlist
music-volume effects-volume haptics sensitivity graphics-quality reset-defaults info trophy sun moon arrow-up
touch-hold swipe touch-tap play pause flag key store-front sailboat barn anvil helicopter""".split()

# 40 stickers: district -> [(icon, name)]
STICKERS = {
 "square": [("cake","Birthday Cake"),("balloon","Red Balloon"),("gift","Mystery Gift"),("party-popper","Party Popper"),
            ("emoji-love","Smitten Smile"),("music-on","Busker's Tune"),("store-front","Corner Shop"),("heart","Big Heart")],
 "harbor": [("sailboat","Little Sailboat"),("sun","Sunny Day"),("umbrella","Beach Brolly"),("fishing-rod","Gone Fishing"),
            ("rainbow","Sea Rainbow"),("sunrise","Harbor Sunrise"),("compass","Old Compass"),("emoji-cool","Cool Shades")],
 "farms":  [("carrot","Prize Carrot"),("hen","Henrietta"),("barn","Red Barn"),("wheat","Golden Wheat"),
            ("milk-bottle","Fresh Milk"),("lucky-clover","Lucky Clover"),("scarecrow","Mr. Straw"),("watering-can","Watering Can")],
 "works":  [("hammer","Trusty Hammer"),("saw-blade","Saw Blade"),("anvil","Old Anvil"),("pickaxe","Pickaxe"),
            ("wood-log","Oak Log"),("blueprint","Blueprint"),("lightning","Bright Spark"),("repair","Wrench & Bolt")],
 "airfield":[("helicopter","Whirlybird"),("rocket","Tiny Rocket"),("airplane-mode","Paper Plane"),("cloud","Fluffy Cloud"),
            ("star","Shooting Star"),("trophy","Air Show Cup"),("crown","Sky Crown"),("fireworks","Fireworks")],
}
DISTRICT_COLORS = {"square": (255,150,110), "harbor": (80,175,215), "farms": (120,195,95), "works": (190,150,115), "airfield": (160,135,230)}

GLYPHS = """coin gem star heart sparkle trophy gift crown medal lock check car home key camera""".split()

def copy(style, size, names, dest):
    os.makedirs(dest, exist_ok=True)
    for n in dict.fromkeys(names):
        src = f"{RAW}/png/{style}/{size}/{n}.png"
        if not os.path.exists(src):
            print("missing", style, n); continue
        shutil.copy(src, f"{dest}/{n}.png")

def glyph_svg(name, scale=0.92):
    s = open(f"{RAW}/svg/color/{name}.svg").read()
    s = re.sub(r"</defs>.*?(<g transform=\"translate\(32 30\.2\) scale\(\.68\))", r"</defs>\1", s, flags=re.S)
    s = s.replace('translate(32 30.2) scale(.68)', f'translate(32 31) scale({scale})')
    return s

def render(svg, size, path):
    tmp = "/tmp/_c_glyph.svg"
    open(tmp, "w").write(svg)
    subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size), tmp, "-o", path], check=True)

def sticker(name, color, path, size=256):
    g = "/tmp/_c_g.png"
    render(glyph_svg(name, 0.78), size, g)
    glyph = Image.open(g).convert("RGBA")
    S = size
    base = Image.new("RGBA", (S, S), (0,0,0,0))
    # die-cut: white circle with soft pastel fill, glyph, white rim, drop shadow
    pad = int(S*0.06)
    sh = Image.new("L", (S, S), 0); ImageDraw.Draw(sh).ellipse((pad, pad+int(S*0.03), S-pad, S-pad+int(S*0.03)), fill=90)
    sh = sh.filter(ImageFilter.GaussianBlur(S*0.025))
    base.paste((45,49,66,255), (0,0), sh)
    d = ImageDraw.Draw(base)
    d.ellipse((pad, pad, S-pad, S-pad), fill=(255,255,255,255))
    inner = int(S*0.055)
    c2 = tuple(int(c*0.85+255*0.15) for c in color)
    d.ellipse((pad+inner, pad+inner, S-pad-inner, S-pad-inner), fill=c2+(255,))
    # subtle top highlight
    hl = Image.new("RGBA", (S, S), (0,0,0,0)); hd = ImageDraw.Draw(hl)
    hd.ellipse((pad+inner+S*0.08, pad+inner+S*0.03, S-pad-inner-S*0.08, S*0.45), fill=(255,255,255,60))
    base.alpha_composite(hl)
    base.alpha_composite(glyph)
    base.save(path)

def main():
    copy("color", 128, COLOR, f"{OUT}/icons/color")
    copy("solid", 64, SOLID, f"{OUT}/icons/solid")
    os.makedirs(f"{OUT}/glyphs", exist_ok=True)
    for n in GLYPHS:
        render(glyph_svg(n), 128, f"{OUT}/glyphs/{n}.png")
    os.makedirs(f"{OUT}/stickers", exist_ok=True)
    rows = []
    for dist, lst in STICKERS.items():
        for i, (icon, nm) in enumerate(lst, 1):
            sid = f"st_{dist}_{i}"
            sticker(icon, DISTRICT_COLORS[dist], f"{OUT}/stickers/{sid}.png")
            rows.append({"id": sid, "district": dist, "set": dist, "icon": icon, "name": nm,
                         "image": f"res://assets/ui/stickers/{sid}.png"})
    json.dump(rows, open("/tmp/_c_stickers.json", "w"), indent=1)
    os.makedirs(f"{OUT}/anim", exist_ok=True)
    for n in ["chest-open", "level-up", "gem-shine"]:
        shutil.copy(f"{RAW}/animated/color/{n}-strip-256.png", f"{OUT}/anim/{n}.png")
    shutil.copy(f"{RAW}/animated/solid/coin-spin-strip-64.png", f"{OUT}/anim/coin-spin.png")
    shutil.copy(f"{RAW}/LICENSE.txt", f"{OUT}/LICENSE-icons.txt")
    print("ok", len(rows), "stickers")

main()
