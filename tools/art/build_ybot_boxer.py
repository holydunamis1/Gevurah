"""Turn Mixamo's Y Bot into a boxer: trunks and skin colours by body region, boxing gloves on the hands.
Blender (bpy). Usage: python3 build_ybot_boxer.py Y_Bot.fbx out.glb [trunks_hex] [glove_hex] [skin_hex]"""
import bpy, sys, math, mathutils, os
src, dst = sys.argv[-5], sys.argv[-4]
def rgb(h):
    h = h.lstrip('#'); return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)) + (1,)
TR, GL, SK = rgb(sys.argv[-3]), rgb(sys.argv[-2]), rgb(sys.argv[-1])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=src)
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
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
# trunks: faces whose strongest weight is the hips or the upper thigh above the knee line
names = {i: g.name for i, g in enumerate(body.vertex_groups)}
def top(v):
    best = max(v.groups, key=lambda g: g.weight) if v.groups else None
    return names[best.group] if best else ''
hipz = None
for b in arm.pose.bones:
    if b.name == 'mixamorig:LeftUpLeg': hipz = (arm.matrix_world @ b.head).z; kneez = (arm.matrix_world @ b.tail).z
cut = hipz - (hipz - kneez) * 0.55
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

# face: eyes, brows, nose, mouth, ears, hair, skinned to the Head bone
import glob, os
hv = [body.matrix_world @ v.co for v in body.data.vertices if any(names[g.group].endswith('Head') and g.weight > .5 for g in v.groups)]
hx0, hx1 = min(v.x for v in hv), max(v.x for v in hv); hy0 = min(v.y for v in hv); hy1 = max(v.y for v in hv)
hz0, hz1 = min(v.z for v in hv), max(v.z for v in hv); hh = hz1 - hz0; cx = (hx0 + hx1) / 2; cy = (hy0 + hy1) / 2
print('HEAD', hx0, hx1, hy0, hy1, hz0, hz1)
def part(name, kind, loc, sc, m, rot=(0, 0, 0)):
    if kind == 'sphere': bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, location=loc, radius=1)
    else: bpy.ops.mesh.primitive_cube_add(location=loc, size=1)
    o = bpy.context.active_object; o.name = name; o.scale = sc; o.rotation_euler = rot
    bpy.ops.object.transform_apply(scale=True, rotation=True)
    o.data.materials.append(m)
    for p in o.data.polygons: p.use_smooth = (kind == 'sphere')
    vg = o.vertex_groups.new(name='mixamorig:Head'); vg.add(range(len(o.data.vertices)), 1.0, 'REPLACE')
    o.parent = arm; o.matrix_parent_inverse = arm.matrix_world.inverted()
    mod = o.modifiers.new('Armature', 'ARMATURE'); mod.object = arm
w = (hx1 - hx0); fy = hy0
m_white, m_dark, m_hair = mat('eyewhite', (.95, .95, .95, 1), .3), mat('dark', (.04, .03, .03, 1), .4), mat('hair', (.05, .035, .03, 1), .7)
m_lip = mat('lip', tuple(c * .7 for c in SK[:3]) + (1,))
ez = hz1 - hh * .46
for sx in (-1, 1):
    part('EyeW', 'sphere', (cx + sx * w * .21, fy + w * .035, ez), (w * .075, w * .04, w * .045), m_white)
    part('Pupil', 'sphere', (cx + sx * w * .21, fy + w * .0, ez), (w * .035, w * .02, w * .035), m_dark)
    part('Brow', 'cube', (cx + sx * w * .21, fy + w * .03, ez + hh * .085), (w * .2, w * .05, hh * .03), m_hair, (0, math.radians(-sx * 8), 0))
    part('Ear', 'sphere', (cx + sx * w * .5, cy + w * .05, ez - hh * .03), (w * .03, w * .07, hh * .09), m_skin_ := m_skin)
part('Nose', 'sphere', (cx, fy - w * .02, ez - hh * .12), (w * .07, w * .09, hh * .09), m_skin)
part('Mouth', 'cube', (cx, fy + w * .02, ez - hh * .27), (w * .22, w * .05, hh * .028), m_dark)
part('Lips', 'cube', (cx, fy + w * .012, ez - hh * .24), (w * .26, w * .06, hh * .035), m_lip)
part('Hair', 'sphere', (cx, cy + w * .06, hz1 - hh * .2), (w * .56, (hy1 - hy0) * .55, hh * .32), m_hair)
# animations: Mixamo clips for Y Bot, one glb track each
CLIPS = {'idle': 'Idle', 'cross': 'Lead_Jab', 'cross2': 'Jab_Cross', 'hook': 'Hook_Punch', 'uppercut_jab': 'Surprise_Uppercut', 'hit': 'Hit_Reaction',
         'face_hit': 'Head_Hit', 'block': 'Center_Block', 'dying': 'Dying', 'stunned': 'Stunned'}
adir = os.environ.get('ANIM_DIR', '')
if adir:
    arm.animation_data_create()
    for clip, fn in CLIPS.items():
        f = [x for x in glob.glob(adir + '/*' + fn + '.fbx') if True][0]
        before = set(bpy.data.objects)
        bpy.ops.import_scene.fbx(filepath=f)
        new = set(bpy.data.objects) - before
        a2 = [o for o in new if o.type == 'ARMATURE'][0]
        act = a2.animation_data.action; act.name = clip; act.use_fake_user = True
        a2.animation_data.action = None
        for o in new: bpy.data.objects.remove(o)
        tr = arm.animation_data.nla_tracks.new(); tr.name = clip
        st = tr.strips.new(clip, 1, act); st.name = clip
    arm.animation_data.action = None
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB', export_animations=True, export_animation_mode='NLA_TRACKS', export_yup=True)
print('DONE')
