# Export the modular low-poly kit (Zone_ (N).blend) to one .glb per zone.
# Each item is re-centred so its origin is at the bottom centre of its bounds, and all materials are
# normalised to two shared materials: "kit" (palette texture_1 + emission texture_2) and "kit_glass" (texture_0, alpha).
# Original item positions are written to OUT/zone_N_layout.json (useful for reusing pre-assembled scenes).
# Usage: python3 -I export_kit.py OUT_DIR "/path/Zone_ (1).blend" ...
import bpy, sys, os, json, re
from mathutils import Vector, Matrix

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)


def mk_materials():
    imgs = {i.name.split(".")[0]: i for i in bpy.data.images}
    def mat(name, base, emis=None, alpha=False):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nt = m.node_tree
        for n in list(nt.nodes):
            nt.nodes.remove(n)
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        b = nt.nodes.new("ShaderNodeBsdfPrincipled")
        nt.links.new(b.outputs[0], out.inputs[0])
        b.inputs["Roughness"].default_value = 0.8
        if base is not None:
            t = nt.nodes.new("ShaderNodeTexImage"); t.image = base
            nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
            if alpha:
                nt.links.new(t.outputs["Alpha"], b.inputs["Alpha"])
                m.blend_method = "BLEND"
        if emis is not None:
            e = nt.nodes.new("ShaderNodeTexImage"); e.image = emis
            nt.links.new(e.outputs["Color"], b.inputs["Emission Color"])
            b.inputs["Emission Strength"].default_value = 1.0
        return m
    kit = mat("kit", imgs.get("texture_1"), imgs.get("texture_2"))
    glass = mat("kit_glass", imgs.get("texture_0") or imgs.get("texture_1"), None, alpha=True)
    return kit, glass


for path in sys.argv[2:]:
    zn = int(re.search(r"\((\d+)\)", path).group(1))
    bpy.ops.wm.open_mainfile(filepath=path)
    kit, glass = mk_materials()
    layout = {}
    objs = [o for o in bpy.data.objects if o.type == "MESH"]
    for o in objs:
        if o.data.users > 1:
            o.data = o.data.copy()
    for o in objs:
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
        # bake rotation/scale into mesh
        o.data.transform(mw.to_3x3().to_4x4())
        o.matrix_world = Matrix.Translation(mw.translation)
        bb = [Vector(c) for c in o.bound_box]
        mn = Vector((min(v.x for v in bb), min(v.y for v in bb), min(v.z for v in bb)))
        mx = Vector((max(v.x for v in bb), max(v.y for v in bb), max(v.z for v in bb)))
        off = Vector(((mn.x + mx.x) / 2, (mn.y + mx.y) / 2, mn.z))
        o.data.transform(Matrix.Translation(-off))
        wp = mw.translation + off
        layout[o.name] = [round(wp.x, 3), round(wp.z, 3), round(-wp.y, 3)]  # Godot coords
        o.matrix_world = Matrix.Identity(4)
        o.data.name = o.name
        for s in o.material_slots:
            nm = s.material.name if s.material else ""
            s.material = glass if "TRANSPARENT" in nm.upper() else kit
    for m in list(bpy.data.materials):
        if m.users == 0:
            bpy.data.materials.remove(m)
    fp = os.path.join(OUT, "zone_%d.glb" % zn)
    bpy.ops.export_scene.gltf(filepath=fp, export_format="GLB", export_yup=True, export_apply=False,
                              export_animations=False, export_cameras=False, export_lights=False,
                              export_extras=False)
    json.dump(layout, open(os.path.join(OUT, "zone_%d_layout.json" % zn), "w"))
    print("ZONE", zn, len(objs))
