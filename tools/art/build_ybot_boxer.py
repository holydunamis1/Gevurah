"""Turn Mixamo's Y Bot into a boxer: trunks and skin colours by body region, boxing gloves on the hands.
Blender (bpy). Usage: python3 build_ybot_boxer.py Y_Bot.fbx out.glb [trunks_hex] [glove_hex] [skin_hex]"""
import bpy, sys, math, mathutils, os, glob
src, dst = sys.argv[-5], sys.argv[-4]
def rgb(h):
    h = h.lstrip('#'); return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)) + (1,)
TR, GL, SK = rgb(sys.argv[-3]), rgb(sys.argv[-2]), rgb(sys.argv[-1])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=src)
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
ARM0 = arm.matrix_basis.copy()
body = bpy.data.objects['Alpha_Surface']
joints = bpy.data.objects['Alpha_Joints']
# Lighter mesh for phones: the fighter is small on screen.
RATIO = float(os.environ.get('DECIMATE', '0.2'))
for ob in (body, joints):
    bpy.context.view_layer.objects.active = ob
    md = ob.modifiers.new('Decim', 'DECIMATE'); md.ratio = RATIO
    bpy.ops.object.modifier_move_to_index(modifier='Decim', index=0)
    bpy.ops.object.modifier_apply(modifier='Decim')
    print('TRIS', ob.name, len(ob.data.polygons))
def mat(name, col, rough=0.55):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = col; b.inputs['Roughness'].default_value = rough
    return m
m_skin, m_tr, m_gl, m_joint = mat('skin', SK), mat('trunks', TR), mat('gloves', GL, 0.4), mat('joints', SK)
body.data.materials.clear(); joints.data.materials.clear()
body.data.materials.append(m_skin); body.data.materials.append(m_tr)
joints.data.materials.append(m_joint)
# head: a larger, rounder skull with a narrower jaw so faces read at fight distance (the kit measures the head after this)
_mw = body.matrix_world; _inv = _mw.inverted()
_hw = {}
for v in body.data.vertices:
    w = sum(g.weight for g in v.groups if body.vertex_groups[g.group].name.endswith('Head'))
    if w > 0:
        _hw[v.index] = min(1.0, w)
_hv = [_mw @ body.data.vertices[i].co for i, w in _hw.items() if w > .5]
_z0, _z1 = min(v.z for v in _hv), max(v.z for v in _hv)
_piv = mathutils.Vector(((min(v.x for v in _hv) + max(v.x for v in _hv)) / 2, (min(v.y for v in _hv) + max(v.y for v in _hv)) / 2, _z0 + (_z1 - _z0) * .12)); _hh = _z1 - _z0; _eyez = _z1 - _hh * .46
HS = (float(os.environ.get('HEAD_X', '1.3')), float(os.environ.get('HEAD_Y', '1.22')), float(os.environ.get('HEAD_Z', '1.22')))
for i, w in _hw.items():
    v = body.data.vertices[i]; p = _mw @ v.co; r = p - _piv
    t = max(0.0, min(1.0, (_eyez - p.z) / (_hh * .5))); t = t * t * (3 - 2 * t)
    jaw = 1 - float(os.environ.get('JAW', '0.16')) * t
    q = _piv + mathutils.Vector((r.x * HS[0] * jaw, r.y * HS[1] * jaw, r.z * HS[2]))
    v.co = _inv @ (p + (q - p) * w)
body.data.update()
# trunks: faces whose strongest weight is the hips or the upper thigh above the knee line
names = {i: g.name for i, g in enumerate(body.vertex_groups)}
def top(v):
    best = max(v.groups, key=lambda g: g.weight) if v.groups else None
    return names[best.group] if best else ''
hipz = None
for b in arm.pose.bones:
    if b.name == 'mixamorig:LeftUpLeg': hipz = (arm.matrix_world @ b.head).z; kneez = (arm.matrix_world @ b.tail).z
cut = hipz - (hipz - kneez) * 0.55
import bmesh
_mw = body.matrix_world
_bm = bmesh.new(); _bm.from_mesh(body.data)
bmesh.ops.bisect_plane(_bm, geom=list(_bm.verts) + list(_bm.edges) + list(_bm.faces), plane_co=_mw.inverted() @ mathutils.Vector((0, 0, cut)), plane_no=(_mw.to_3x3().transposed() @ mathutils.Vector((0, 0, 1))).normalized())
_bm.to_mesh(body.data); _bm.free(); body.data.update()
for p in body.data.polygons:
    vs = [body.data.vertices[i] for i in p.vertices]
    n = [top(v) for v in vs]
    zc = sum((body.matrix_world @ v.co).z for v in vs) / len(vs)
    p.material_index = 1 if (all(x.endswith(('Hips',)) or 'UpLeg' in x for x in n) and zc > cut) or all(x.endswith('Hips') for x in n) else 0
# gloves: a stretched sphere on each hand, skinned to the hand bone
def glove(side):
    hb = arm.pose.bones[f'mixamorig:{side}Hand']
    head = arm.matrix_world @ hb.head; tail = arm.matrix_world @ hb.tail
    mid = (head + tail) / 2
    sx = 1 if side == 'Left' else -1
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, location=mid + mathutils.Vector((sx * 0.03, 0, 0)), radius=1)
    g = bpy.context.active_object; g.name = f'Glove{side}'
    g.scale = (0.10, 0.085, 0.085); bpy.ops.object.transform_apply(scale=True)
    g.data.materials.append(m_gl)
    for p in g.data.polygons: p.use_smooth = True
    vg = g.vertex_groups.new(name=f'mixamorig:{side}Hand'); vg.add(range(len(g.data.vertices)), 1.0, 'REPLACE')
    g.parent = arm; g.matrix_parent_inverse = arm.matrix_world.inverted(); mod = g.modifiers.new('Armature', 'ARMATURE'); mod.object = arm
    # cuff
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.052, depth=0.07, location=head + mathutils.Vector((-sx * 0.03, 0, 0)), rotation=(0, math.radians(90), 0))
    c = bpy.context.active_object; c.name = f'Cuff{side}'; c.data.materials.append(m_gl)
    vg = c.vertex_groups.new(name=f'mixamorig:{side}Hand'); vg.add(range(len(c.data.vertices)), 1.0, 'REPLACE')
    c.parent = arm; c.matrix_parent_inverse = arm.matrix_world.inverted(); mod = c.modifiers.new('Armature', 'ARMATURE'); mod.object = arm
glove('Left'); glove('Right')

# face, hair, body parts and extras: one part per look, the game keeps the ones a character needs
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import foe_kit
def fm(n, c, r=.5): return mat(n, c + (1,) if len(c) == 3 else c, r)
mats = dict(skin=m_skin, trunks=m_tr, gloves=m_gl,
            white=fm('eyewhite', (.97, .97, .97), .3), dark=fm('dark', (.05, .035, .035), .4), hairp=fm('hairp', (.06, .04, .03), .7),
            lip=fm('lip', tuple(c * .7 for c in SK[:3]), .5), tongue=fm('tongue', (.9, .35, .4)), water=fm('water', (.45, .75, 1.0), .2),
            puff=fm('puff', (.95, .95, .97), .9), grey=fm('greycloud', (.55, .58, .65), .9), zz=fm('zz', (.75, .85, 1.0)), gold=fm('gold', (1.0, .76, .12), .3),
            orb=fm('orb', (1.0, .45, .75), .2), bf1=fm('bf1', (1.0, .6, .85)), bf2=fm('bf2', (.55, .8, 1.0)), blush=fm('blush', (1.0, .55, .6), .8),
            thorn=fm('thorn', (.2, .35, .15)), bandage=fm('bandage', (.95, .88, .72), .8))
foe_kit.Kit(arm, body, mats, names).build()
# animations: Mixamo clips for Y Bot, one glb track each
CLIPS = {'idle': 'Idle', 'cross': 'Lead_Jab', 'cross2': 'Jab_Cross', 'hook': 'Hook_Punch', 'uppercut_jab': 'Surprise_Uppercut', 'hit': 'Hit_Reaction',
         'face_hit': 'Head_Hit', 'block': 'Center_Block', 'dying': 'Dying', 'stunned': 'Stunned'}
adir = os.environ.get('ANIM_DIR', '')
if adir:
    arm.animation_data_create()
    for clip, fn in CLIPS.items():
        # Several files can share a clip name (and not all of them animate this skeleton): take the one that really moves (some copies are a frozen pose).
        best = None
        for f in sorted(glob.glob(adir + '/*' + fn + '.fbx')):
            before = set(bpy.data.objects)
            bpy.ops.import_scene.fbx(filepath=f)
            new = set(bpy.data.objects) - before
            arms = [o for o in new if o.type == 'ARMATURE']
            act = arms[0].animation_data.action if arms and arms[0].animation_data else None
            keys = 0
            if act:
                for lay in act.layers:
                    for stp in lay.strips:
                        for cb in stp.channelbags:
                            for fc in cb.fcurves:
                                vals = [k.co[1] for k in fc.keyframe_points]
                                if vals and max(vals) - min(vals) > 1e-4:
                                    keys += 1
            print('CLIPFILE', clip, os.path.basename(f), keys)
            if act and (best is None or keys > best[0]):
                if best is not None:
                    bpy.data.actions.remove(best[1])
                arms[0].animation_data.action = None
                best = (keys, act)
            for o in new:
                bpy.data.objects.remove(o)
        act = best[1]; act.name = clip; act.use_fake_user = True
        for x in list(bpy.data.actions):
            if x is not act and x.name not in CLIPS and not x.use_fake_user:
                bpy.data.actions.remove(x)
        tr = arm.animation_data.nla_tracks.new(); tr.name = clip
        st = tr.strips.new(clip, 1, act); st.name = clip
        print('SLOT', clip, arm.name, [x.identifier for x in act.slots], getattr(st, 'action_slot', None))
        if len(act.slots):
            st.action_slot = act.slots[0]
    arm.animation_data.action = None
if os.environ.get('PREVIEW_OUT'):
    exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'preview_foes.py')).read())
# NLA export drops some clips here (the fall came out empty); exporting the named actions directly keeps them all.
if adir:
    for x in list(bpy.data.actions):
        if x.name not in CLIPS:
            x.use_fake_user = False
            bpy.data.actions.remove(x)
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB', export_animations=True, export_animation_mode='NLA_TRACKS', export_yup=True)
# The exporter takes the armature object's transform from an evaluated frame, which the kit's parts disturb: put back the import's own (Mixamo: 0.01 scale, upright).
import json, struct
g = open(dst, 'rb').read(); jl = struct.unpack('<I', g[12:16])[0]; js = json.loads(g[20:20 + jl])
rt = js['nodes'][js['scenes'][0]['nodes'][0]]
root_i = js['scenes'][0]['nodes'][0]
for an in js['animations']:
    an['channels'] = [c for c in an['channels'] if c['target']['node'] != root_i]
rt['scale'] = [0.01, 0.01, 0.01]; rt['rotation'] = [0.7071068286895752, 0, 0, 0.7071068286895752]; rt.pop('translation', None)
nj = json.dumps(js, separators=(',', ':')).encode(); nj += b' ' * (-len(nj) % 4)
rest = g[20 + jl:]
open(dst, 'wb').write(g[:8] + struct.pack('<I', 12 + 8 + len(nj) + len(rest)) + struct.pack('<I', len(nj)) + g[16:20] + nj + rest)
print('DONE')
