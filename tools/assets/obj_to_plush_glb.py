"""Splits the 'Plush Toys - Low-Poly Pack 2' OBJ into one GLB with a node per plush: each recentred
(feet at y=0, centred in x/z), in metres, sharing one embedded (downsized) atlas.
Usage: obj_to_plush_glb.py pack_dir out.glb"""
import sys, os, json, struct, io
import numpy as np
from PIL import Image
src, out = sys.argv[1], sys.argv[2]
obj = [f for f in os.listdir(src) if f.endswith('.obj')][0]
V, VT, VN, objs, cur = [], [], [], [], None
for ln in open(os.path.join(src, obj), encoding='latin-1'):
    if ln.startswith('v '): V.append([float(x) for x in ln.split()[1:4]])
    elif ln.startswith('vt '): VT.append([float(x) for x in ln.split()[1:3]])
    elif ln.startswith('vn '): VN.append([float(x) for x in ln.split()[1:4]])
    elif ln.startswith('o '):
        cur = {'name': ln.split(None, 1)[1].strip(), 'faces': [], 'skip': False}; objs.append(cur)
    elif ln.startswith('usemtl') and cur is not None:
        if ln.split()[1] == 'floor': cur['skip'] = True
    elif ln.startswith('f ') and cur is not None:
        corners = []
        for t in ln.split()[1:]:
            p = (t.split('/') + ['', ''])[:3]
            corners.append(tuple(int(x) - 1 if x else -1 for x in p))
        for i in range(1, len(corners) - 1):
            cur['faces'].append((corners[0], corners[i], corners[i + 1]))
V, VT, VN = np.array(V), np.array(VT), np.array(VN)
blob = bytearray(); views = []; accs = []; meshes = []; nodes = []
def add(arr, target=None, kind='VEC3', comp=5126, minmax=False):
    while len(blob) % 4: blob.append(0)
    b = arr.tobytes(); v = {'buffer': 0, 'byteOffset': len(blob), 'byteLength': len(b)}
    if target: v['target'] = target
    views.append(v); blob.extend(b)
    a = {'bufferView': len(views) - 1, 'componentType': comp, 'count': len(arr), 'type': kind}
    if minmax: a['min'] = arr.min(0).tolist(); a['max'] = arr.max(0).tolist()
    accs.append(a); return len(accs) - 1
for o in objs:
    if o['skip'] or not o['faces']: continue
    key = {}; pos = []; uv = []; nrm = []; idx = []
    for tri in o['faces']:
        for c in tri[::-1] if False else tri:
            if c not in key:
                key[c] = len(pos); pos.append(V[c[0]]); uv.append(VT[c[1]] if c[1] >= 0 else [0, 0]); nrm.append(VN[c[2]] if c[2] >= 0 else [0, 1, 0])
            idx.append(key[c])
    pos = np.array(pos) * 0.01
    mn, mx = pos.min(0), pos.max(0)
    pos -= [(mn[0] + mx[0]) / 2, mn[1], (mn[2] + mx[2]) / 2]
    uv = np.array(uv); uv[:, 1] = 1.0 - uv[:, 1]
    prim = {'attributes': {'POSITION': add(pos.astype(np.float32), 34962, minmax=True),
                           'NORMAL': add(np.array(nrm, dtype=np.float32), 34962),
                           'TEXCOORD_0': add(uv.astype(np.float32), 34962, 'VEC2')},
            'indices': add(np.array(idx, dtype=np.uint16 if len(pos) < 65536 else np.uint32), 34963, 'SCALAR', 5123 if len(pos) < 65536 else 5125),
            'material': 0}
    meshes.append({'name': o['name'], 'primitives': [prim]})
    nodes.append({'name': o['name'], 'mesh': len(meshes) - 1})
im = Image.open(os.path.join(src, 'atlas.png')).convert('RGB'); print('atlas', im.size)
im = im.resize((512, 512), Image.LANCZOS); bio = io.BytesIO(); im.save(bio, 'PNG')
while len(blob) % 4: blob.append(0)
views.append({'buffer': 0, 'byteOffset': len(blob), 'byteLength': len(bio.getvalue())}); blob.extend(bio.getvalue())
while len(blob) % 4: blob.append(0)
g = {'asset': {'version': '2.0'}, 'scene': 0, 'scenes': [{'nodes': list(range(len(nodes)))}], 'nodes': nodes, 'meshes': meshes,
     'materials': [{'name': 'plush', 'pbrMetallicRoughness': {'baseColorTexture': {'index': 0}, 'metallicFactor': 0.0, 'roughnessFactor': 0.9}}],
     'textures': [{'source': 0}], 'images': [{'bufferView': len(views) - 1, 'mimeType': 'image/png'}],
     'accessors': accs, 'bufferViews': views, 'buffers': [{'byteLength': len(blob)}]}
js = json.dumps(g, separators=(',', ':')).encode()
while len(js) % 4: js += b' '
open(out, 'wb').write(struct.pack('<III', 0x46546C67, 2, 28 + len(js) + len(blob)) + struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(blob), 0x004E4942) + blob)
print(len(nodes), 'plushes', os.path.getsize(out), 'bytes')
