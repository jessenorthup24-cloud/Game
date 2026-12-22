"""Append named animations from a Quaternius .gltf (embedded buffer) into a .glb with the same rig,
matching animation targets by node name. Usage: merge_anims.py target.glb source.gltf Name1,Name2"""
import json, struct, base64, sys
tgt, src, names = sys.argv[1], sys.argv[2], sys.argv[3].split(',')
b = open(tgt, 'rb').read()
jl = struct.unpack('<I', b[12:16])[0]
g = json.loads(b[20:20 + jl])
bl = struct.unpack('<I', b[20 + jl:24 + jl])[0]
blob = bytearray(b[28 + jl:28 + jl + bl])
s = json.load(open(src))
sraw = base64.b64decode(s['buffers'][0]['uri'].split(',', 1)[1])
by_name = {n.get('name'): i for i, n in enumerate(g['nodes'])}
existing = {a['name'] for a in g.get('animations', [])}
def copy_acc(i):
    a = dict(s['accessors'][i]); bv = s['bufferViews'][a['bufferView']]
    st = bv.get('byteOffset', 0) + a.get('byteOffset', 0)
    comp = {'SCALAR': 1, 'VEC3': 3, 'VEC4': 4, 'VEC2': 2}[a['type']] * 4
    chunk = sraw[st:st + comp * a['count']]
    while len(blob) % 4: blob.append(0)
    g['bufferViews'].append({'buffer': 0, 'byteOffset': len(blob), 'byteLength': len(chunk)})
    blob.extend(chunk)
    a.pop('byteOffset', None); a['bufferView'] = len(g['bufferViews']) - 1
    g['accessors'].append(a); return len(g['accessors']) - 1
for an in s['animations']:
    if an['name'] not in names or an['name'] in existing: continue
    smap, samplers, channels = {}, [], []
    for c in an['channels']:
        nn = s['nodes'][c['target']['node']].get('name')
        if nn not in by_name: continue
        si = c['sampler']
        if si not in smap:
            sm = an['samplers'][si]
            samplers.append({'input': copy_acc(sm['input']), 'output': copy_acc(sm['output']), 'interpolation': sm.get('interpolation', 'LINEAR')})
            smap[si] = len(samplers) - 1
        channels.append({'sampler': smap[si], 'target': {'node': by_name[nn], 'path': c['target']['path']}})
    g.setdefault('animations', []).append({'name': an['name'], 'samplers': samplers, 'channels': channels})
    print('added', an['name'], len(channels), 'channels')
while len(blob) % 4: blob.append(0)
g['buffers'] = [{'byteLength': len(blob)}]
js = json.dumps(g, separators=(',', ':')).encode()
while len(js) % 4: js += b' '
open(tgt, 'wb').write(struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob)) + struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(blob), 0x004E4942) + blob)
