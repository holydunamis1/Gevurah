"""Replace one embedded image of a .glb. Usage: patch_glb_image.py in.glb image_index new.jpg out.glb"""
import json, struct, sys
src, idx, new, out = sys.argv[1], int(sys.argv[2]), sys.argv[3], sys.argv[4]
d = open(src, 'rb').read()
jl = struct.unpack('<I', d[12:16])[0]
j = json.loads(d[20:20 + jl])
bs = 20 + jl
bl = struct.unpack('<I', d[bs:bs + 4])[0]
b = bytearray(d[bs + 8:bs + 8 + bl])
bvs = j['bufferViews']
target = bvs[j['images'][idx]['bufferView']]
img = open(new, 'rb').read()
off, ln = target.get('byteOffset', 0), target['byteLength']
pad = (-len(img)) % 4
newb = bytes(img) + b'\0' * pad
oldend = off + ln + ((-ln) % 4)
delta = len(newb) - (oldend - off)
b[off:oldend] = newb
for v in bvs:
    o = v.get('byteOffset', 0)
    if v is not target and o >= oldend:
        v['byteOffset'] = o + delta
target['byteLength'] = len(img)
j['buffers'][0]['byteLength'] = len(b)
js = json.dumps(j, separators=(',', ':')).encode()
js += b' ' * ((-len(js)) % 4)
body = bytes(b) + b'\0' * ((-len(b)) % 4)
total = 12 + 8 + len(js) + 8 + len(body)
open(out, 'wb').write(struct.pack('<4sII', b'glTF', 2, total) + struct.pack('<I4s', len(js), b'JSON') + js + struct.pack('<I4s', len(body), b'BIN\0') + body)
