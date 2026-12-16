"""Render every opponent (and the player) from the kit glb: contact sheet of bust close-ups and full figures.
Usage: python3 preview_foes.py boxer.glb out_dir [ids comma separated]"""
import bpy, sys, re, math, os, mathutils
out = os.environ.get("PREVIEW_OUT", "/tmp/kit/pv")
only = os.environ.get("PREVIEW_IDS", "all").split(",") if os.environ.get("PREVIEW_IDS", "all") != "all" else None
dart = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../app/lib/game/components/character.dart')).read()
specs = {}
for m in re.finditer(r"'(\w+)': CharacterSpec\(body: Color\(0x(\w{8})\), belly: Color\(0x(\w{8})\), accent: Color\(0x(\w{8})\), kind: BodyKind\.(\w+), eyes: EyeStyle\.(\w+), mouth: MouthStyle\.(\w+)(?:, extras: <Extra>\[([^\]]*)\])?(?:, size: ([\d.]+))?", dart):
    i, b, bl, ac, k, e, mo, ex, sz = m.groups()
    specs[i] = dict(body=b[2:], belly=bl[2:], accent=ac[2:], kind=k, eyes=e, mouth=mo, extras=[x.strip().replace('Extra.', '') for x in (ex or '').split(',') if x.strip()], size=float(sz or 1))
specs['player'] = dict(body='b8764a', belly='c01818', accent='e0b020', kind='player', eyes='player', mouth='smirk', extras=[], size=1)
sc = bpy.context.scene
sc.render.engine = 'BLENDER_WORKBENCH'
sc.display.shading.light = 'STUDIO'; sc.display.shading.color_type = 'MATERIAL'
sc.display.shading.show_cavity = False
sc.render.film_transparent = False
w = bpy.data.worlds.new('w'); w.color = (0.55, 0.6, 0.7); sc.world = w
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
acts = {a.name: a for a in bpy.data.actions}
arm.animation_data.action = None; arm.matrix_basis = ARM0; arm.animation_data.use_nla = False; arm.data.pose_position = 'REST'
bpy.context.view_layer.update()
meshes = [o for o in bpy.data.objects if o.type == 'MESH' and o.name.split('.')[0] not in ()]
def key(c):
    return tuple(int(c[i:i+2], 16) / 255 for i in (0, 2, 4))
def lin(c): return tuple(v ** 2.2 for v in c)
KEYS = {'skin': (0xb8/255, 0x76/255, 0x4a/255), 'trunks': (0xe0/255, 0xb0/255, 0x20/255), 'gloves': (0xc0/255, 0x18/255, 0x18/255)}
def base(mat):
    b = mat.node_tree.nodes.get('Principled BSDF')
    return tuple(b.inputs['Base Color'].default_value[:3]) if b else None
def role(mat):
    c = base(mat)
    if c is None: return None
    for r, k in KEYS.items():
        if sum(abs(a - b) for a, b in zip(c, lin(k))) < 0.03 or sum(abs(a - b) for a, b in zip(c, k)) < 0.03: return r
    return None
dg = bpy.context.evaluated_depsgraph_get()
_ev = bpy.data.objects['Alpha_Surface'].evaluated_get(dg); _me = _ev.to_mesh()
_p = [_ev.matrix_world @ v.co for v in _me.vertices]
print('EVAL BBOX', [round(min(q[i] for q in _p), 2) for i in range(3)], [round(max(q[i] for q in _p), 2) for i in range(3)], 'arm', arm.scale, arm.rotation_euler)
cam = bpy.data.cameras.new('c'); co = bpy.data.objects.new('c', cam); bpy.context.collection.objects.link(co); sc.camera = co
light = bpy.data.lights.new('l', 'SUN'); lo = bpy.data.objects.new('l', light); bpy.context.collection.objects.link(lo)
os.makedirs(out, exist_ok=True)
ROLES = {}
for _o in meshes:
    for _s in _o.material_slots:
        if _s.material.name not in ROLES: ROLES[_s.material.name] = role(_s.material)
def apply(sid):
    s = specs[sid]
    keep = set()
    if sid == 'player': keep = {'v_eyes_player', 'v_mouth_smirk', 'v_hair_player'}
    else:
        keep = {'v_eyes_' + s['eyes'], 'v_mouth_' + s['mouth'], 'v_hair_' + s['kind'], 'v_body_' + s['kind'], 'v_belly'} | {'v_extra_' + x for x in s['extras']}
    cols = {'skin': key(s['body']), 'trunks': key(s['belly']), 'gloves': key(s['accent'])}
    for o in meshes:
        n = o.name.split('.')[0]
        o.hide_render = n.startswith('v_') and n not in keep
        o.hide_viewport = o.hide_render
        for slot in o.material_slots:
            r = ROLES.get(slot.material.name)
            if r:
                c = cols[r]
                if sid == 'player': c = key({'skin': 'b8764a', 'trunks': 'e0b020', 'gloves': 'c01818'}[r])
                slot.material.diffuse_color = (*c, 1)
                b = slot.material.node_tree.nodes.get('Principled BSDF')
                b.inputs['Base Color'].default_value = (*lin(c), 1)
            else:
                m = slot.material
                b = m.node_tree.nodes.get('Principled BSDF')
                if b: m.diffuse_color = (*[v ** (1 / 2.2) for v in b.inputs['Base Color'].default_value[:3]], 1)
    return s
def shoot(path, target, dist, az, res=(360, 420), lens=70):
    cam.lens = lens
    sc.render.resolution_x, sc.render.resolution_y = res
    az = math.radians(az)
    co.location = (target[0] + dist * math.sin(az), target[1] - dist * math.cos(az), target[2] + 0.02)
    d = mathutils.Vector(target) - co.location
    co.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    lo.rotation_euler = (math.radians(50), 0, math.radians(30 + az * 20))
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
ids = only or list(specs)
for sid in ids:
    s = apply(sid)
    k = s['size']
    shoot(f'{out}/{sid}_bust.png', (0, 0, 1.66), 0.75, 0, (360, 420), 85)
    shoot(f'{out}/{sid}_bust3.png', (0, 0, 1.66), 0.75, 40, (360, 420), 85)
    shoot(f'{out}/{sid}_full.png', (0, 0, 0.92), 4.0, 15, (360, 420), 55)
print('PREVIEW DONE')
