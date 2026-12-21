# Convert LowpolyVehicleMegaPack .blend files to Godot-ready glTF (one file per vehicle).
# Usage: python3 -I convert_vehicles.py OUT_DIR pack1.blend [pack2.blend ...] [--only Car_001,Car_002]
# Output per vehicle: OUT_DIR/<id>.gltf + <id>.bin, textures shared in OUT_DIR/textures/ (content-hashed names).
# Node layout: <id> (root, origin at ground centre, forward -Z in Godot) -> Body, Wheel_FL/FR/RL/RR
# (extra axles Wheel_M1L.., bikes Wheel_F/Wheel_R), other parts keep their names. Wheel pivots at wheel centres.
import bpy, sys, os, json, hashlib, re, math
import numpy as np
from mathutils import Matrix, Vector

args = sys.argv[1:]
only = None
if "--only" in args:
    i = args.index("--only"); only = set(args[i + 1].split(",")); args = args[:i] + args[i + 2:]
OUT = args[0]
PACKS = args[1:]
os.makedirs(os.path.join(OUT, "textures"), exist_ok=True)
meta_path = os.path.join(OUT, "_convert_meta.json")
meta = json.load(open(meta_path)) if os.path.exists(meta_path) else {}
MAXTEX = 512


def dedupe_images():
    canon = {}
    for im in list(bpy.data.images):
        if im.size[0] == 0:
            continue
        px = np.empty(im.size[0] * im.size[1] * 4, dtype=np.float32)
        im.pixels.foreach_get(px)
        h = hashlib.sha1((px * 255).astype(np.uint8).tobytes()).hexdigest()[:10]
        if h in canon:
            im.user_remap(canon[h]); continue
        canon[h] = im
        if im.size[0] > MAXTEX or im.size[1] > MAXTEX:
            im.scale(min(MAXTEX, im.size[0]), min(MAXTEX, im.size[1]))
        im.name = "vt_" + h
    for im in list(bpy.data.images):
        if im.users == 0:
            bpy.data.images.remove(im)


def world_bbox(objs):
    mn = Vector((1e9, 1e9, 1e9)); mx = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        if o.type != "MESH":
            continue
        for c in o.bound_box:
            p = o.matrix_world @ Vector(c)
            mn = Vector(map(min, mn, p)); mx = Vector(map(max, mx, p))
    return mn, mx


def select_only(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]


def name_wheels(wheels):
    """wheels: list of objects already in final space (Blender: forward +Y, left -X). Returns {obj: name}."""
    names = {}
    if not wheels:
        return names
    ys = sorted(set(round(w.location.y, 1) for w in wheels))
    axles = []
    for w in sorted(wheels, key=lambda w: -w.location.y):
        for ax in axles:
            if abs(ax[0] - w.location.y) < 0.35:
                ax[1].append(w); break
        else:
            axles.append([w.location.y, [w]])
    axles.sort(key=lambda a: -a[0])
    for ai, (y, ws) in enumerate(axles):
        if ai == 0:
            tag = "F"
        elif ai == len(axles) - 1:
            tag = "R"
        else:
            tag = "M%d" % ai
        if len(axles) == 1:
            tag = "F" if y > 0 else "R"
        left = sorted([w for w in ws if w.location.x < -0.15], key=lambda w: w.location.x, reverse=True)
        right = sorted([w for w in ws if w.location.x > 0.15], key=lambda w: w.location.x)
        mid = [w for w in ws if abs(w.location.x) <= 0.15]
        for side, lst in (("L", left), ("R", right)):
            for i, w in enumerate(lst):
                names[w] = "Wheel_%s%s%s" % (tag, side, "" if i == 0 else str(i + 1))
        for i, w in enumerate(mid):
            names[w] = "Wheel_%s%s" % (tag, "" if i == 0 else str(i + 1))
    # bikes: single centred wheels named Wheel_F / Wheel_R already
    return names


def strip_strays(root):
    """Remove detached body islands lying far outside the wheel track (showcase leftovers, open doors)."""
    import bmesh
    wheels = [c for c in root.children if "wheel" in c.name.lower() and c.type == "MESH"]
    if len(wheels) < 2 or root.type != "MESH":
        return 0
    inv = root.matrix_world.inverted()
    ys = [(inv @ w.matrix_world.translation).y for w in wheels]
    cy = (max(ys) + min(ys)) / 2
    lim = (max(ys) - min(ys)) / 2 + max(w.dimensions.y for w in wheels) / 2 + 0.45
    # loose edges/verts would export as glTF LINES/POINTS primitives: delete them everywhere
    for ob in [root] + list(root.children_recursive):
        if ob.type != "MESH":
            continue
        b2 = bmesh.new(); b2.from_mesh(ob.data)
        le = [e for e in b2.edges if not e.link_faces]
        if le:
            bmesh.ops.delete(b2, geom=le, context="EDGES_FACES")
        lv = [v for v in b2.verts if not v.link_faces]
        if lv:
            bmesh.ops.delete(b2, geom=lv, context="VERTS")
        if le or lv:
            print("LOOSE", ob.name, len(le), len(lv))
            b2.to_mesh(ob.data)
        b2.free()
    bm = bmesh.new(); bm.from_mesh(root.data)
    bm.verts.ensure_lookup_table()
    seen = set(); kill = []; comps = []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack = [v]; comp = []; seen.add(v.index)
        while stack:
            x = stack.pop(); comp.append(x)
            for e in x.link_edges:
                y = e.other_vert(x)
                if y.index not in seen:
                    seen.add(y.index); stack.append(y)
        comps.append(comp)
    # groups of small islands far away from the main body (showcase leftovers)
    def bb(comp):
        return ([min(x.co[i] for x in comp) for i in range(3)], [max(x.co[i] for x in comp) for i in range(3)])
    boxes = [bb(c) for c in comps]
    n = len(comps); parent = list(range(n))
    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]; i = parent[i]
        return i
    for i in range(n):
        a, b = boxes[i]
        for j in range(i + 1, n):
            c, d = boxes[j]
            if all(a[k] - 1.0 <= d[k] and b[k] + 1.0 >= c[k] for k in range(3)):
                parent[find(i)] = find(j)
    groups = {}
    for i in range(n):
        groups.setdefault(find(i), []).append(i)
    total = len(bm.verts)
    main = max(groups.values(), key=lambda g: sum(len(comps[i]) for i in g))
    for g in groups.values():
        if g is main:
            continue
        if sum(len(comps[i]) for i in g) < total * 0.03:
            for i in g:
                kill.extend(comps[i])
    if kill:
        bmesh.ops.delete(bm, geom=kill, context="VERTS")
        bm.to_mesh(root.data)
    bm.free()
    return len(kill)


def convert_vehicle(root, pack):
    vid = root.name.lower()
    if not vid.startswith("aircraft"):
        n = strip_strays(root)
        if n:
            print("STRIPPED", vid, n)
    objs = [root] + list(root.children_recursive)
    # make data single-user so transform_apply works
    for o in objs:
        if o.data is not None and o.data.users > 1:
            o.data = o.data.copy()
    mws = {o: o.matrix_world.copy() for o in objs}
    for o in objs:
        o.parent = None
    for o in objs:
        o.matrix_world = mws[o]
    # align heading: some showcase models are rotated in their mesh data. Use wheel layout (PCA),
    # lowest-numbered wheels are the front.
    wl = [o for o in objs if o is not root and "wheel" in o.name.lower() and o.type == "MESH"]
    if len(wl) >= 2:
        pts = np.array([[o.matrix_world.translation.x, o.matrix_world.translation.y] for o in wl])
        cen = pts.mean(axis=0)
        cov = np.cov((pts - cen).T)
        w_, v_ = np.linalg.eigh(cov)
        ax = v_[:, np.argmax(w_)]
        def wnum(o):
            m = re.search(r"Wheel_(\d+)", o.name)
            return int(m.group(1)) if m else 99
        lo = min(wnum(o) for o in wl)
        front = np.array([[o.matrix_world.translation.x, o.matrix_world.translation.y] for o in wl if wnum(o) == lo]).mean(axis=0)
        if np.dot(front - cen, ax) < 0:
            ax = -ax
        theta = math.atan2(ax[1], ax[0])
        if w_.max() > 1e-3 and math.radians(8.0) < abs(theta) < math.radians(60.0):
            print("ROTATED", vid, round(math.degrees(theta), 1))
            R = Matrix.Translation(Vector((cen[0], cen[1], 0))) @ Matrix.Rotation(-theta, 4, "Z") @ Matrix.Translation(Vector((-cen[0], -cen[1], 0)))
            for o in objs:
                o.matrix_world = R @ o.matrix_world
    mn, mx = world_bbox(objs)
    c = Vector(((mn.x + mx.x) / 2, (mn.y + mx.y) / 2, mn.z))
    M = Matrix.Rotation(math.radians(90), 4, "Z") @ Matrix.Translation(-c)
    for o in objs:
        o.matrix_world = M @ o.matrix_world
    select_only(objs)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    select_only([root])
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    rootE = bpy.data.objects.new(vid, None)
    bpy.context.scene.collection.objects.link(rootE)
    kids = [o for o in objs if o is not root]
    wheels = [o for o in kids if "wheel" in o.name.lower() and o.type == "MESH"]
    wnames = name_wheels(wheels)
    parts = []
    for o in kids:
        o.parent = rootE
        if o in wnames:
            o.name = wnames[o]
        else:
            o.name = re.sub(r"^" + re.escape(root.name) + "_", "", o.name)
            parts.append(o.name)
    root.parent = rootE
    root.name = "Body"
    if root.data:
        root.data.name = vid + "_body"
    for o in kids:
        if o.data is not None:
            o.data.name = vid + "_" + o.name
    nmn, nmx = world_bbox(objs)
    # wheel radius: front wheels
    fw = [o for o in kids if o.name.startswith("Wheel_F")] or [o for o in kids if o.name.startswith("Wheel")]
    wr = round(max(o.dimensions.z for o in fw) / 2, 3) if fw else 0.0
    wheel_info = [{"name": o.name, "pos": [round(o.location.x, 3), round(o.location.z, 3), round(-o.location.y, 3)],
                   "radius": round(o.dimensions.z / 2, 3)} for o in sorted(kids, key=lambda o: o.name) if o.name.startswith("Wheel")]
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs if o.type == "MESH")
    select_only(objs)  # root empty not exported: Godot makes the file root, wheels are direct children
    fp = os.path.join(OUT, vid + ".gltf")
    bpy.ops.export_scene.gltf(filepath=fp, use_selection=True, export_format="GLTF_SEPARATE",
                              export_texture_dir="textures", export_yup=True, export_apply=False,
                              export_animations=False, export_cameras=False, export_lights=False,
                              export_extras=False, export_image_format="AUTO")
    meta[vid] = {"id": vid, "src": root.name if False else vid, "pack": pack, "file": "res://assets/vehicles/%s.gltf" % vid,
                 "length": round(nmx.y - nmn.y, 2), "width": round(nmx.x - nmn.x, 2), "height": round(nmx.z - nmn.z, 2),
                 "wheels": [w["name"] for w in wheel_info], "wheel_info": wheel_info, "wheel_radius": wr,
                 "parts": parts, "tris": tris}
    # remove from scene to keep later bboxes clean
    for o in objs + [rootE]:
        bpy.data.objects.remove(o, do_unlink=True)


for path in PACKS:
    pack = os.path.basename(path)[:-6]
    bpy.ops.wm.open_mainfile(filepath=path)
    dedupe_images()
    roots = [o for o in bpy.data.objects if o.parent is None and not o.name.startswith("Showcase")]
    for o in bpy.data.objects:
        if o.name.startswith("Showcase"):
            bpy.data.objects.remove(o, do_unlink=True)
    for r in sorted(roots, key=lambda o: o.name):
        if only and r.name not in only:
            continue
        try:
            convert_vehicle(r, pack)
        except Exception as e:
            print("FAILED", r.name, e)
    json.dump(meta, open(meta_path, "w"), indent=1)
    print("done", pack, len(meta))
