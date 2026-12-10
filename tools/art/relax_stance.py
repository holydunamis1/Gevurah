"""Straighten the boxer's deep crouch: scale the hip and knee flex of every clip toward the
rest pose, keep the feet's world orientation, and raise the hips so the planted foot stays put.
Blender (bpy). Usage: python3 relax_stance.py in.glb out.glb [k]"""
import bpy, sys, mathutils
src, dst = sys.argv[-3], sys.argv[-2]
K = float(sys.argv[-1])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
sc = bpy.context.scene
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
pb = arm.pose.bones
P = 'mixamorig:'
def find(base):
    return [b.name for b in pb if b.name.startswith(base + '_')][0]
legs = [find(P + s + n) for s in ('Left', 'Right') for n in ('UpLeg', 'Leg')]
feet = [find(P + s + 'Foot') for s in ('Left', 'Right')]
HIPS = find(P + 'Hips')
hips = pb[HIPS]
ident = mathutils.Quaternion()
import math
GUARD = {'LeftArm': (70, 0, 0), 'RightArm': (70, 0, 0), 'LeftForeArm': (0, 0, 70), 'RightForeArm': (0, 0, -70)}
TORSO = {'Spine': (-10, 0, 0), 'Spine1': (-10, 0, 0), 'Neck': (-8, 0, 0)}
def bone(base):
    return find(P + base)
hands = [bone('LeftHand'), bone('RightHand')]
guard_q = {bone(b): mathutils.Euler([math.radians(a) for a in v], 'XYZ').to_quaternion() for b, v in GUARD.items()}
torso_q = {bone(b): mathutils.Euler([math.radians(a) for a in v], 'XYZ').to_quaternion() for b, v in TORSO.items()}
# reference guard: where the hands sit (relative to the hips) in the idle clip's first frame
arm.animation_data_create()
arm.animation_data.action = bpy.data.actions['idle']
sc.frame_set(0)
bpy.context.view_layer.update()
ref = [(pb[h].head - pb[find(P + 'Hips')].head).copy() for h in hands]
ref_len = (pb[hands[0]].head - pb[bone('LeftForeArm')].head).length
def guard_weight():
    # 1 while both hands are near their guard spot, falling to 0 as a punch extends them
    w = []
    for h, r in zip(hands, ref):
        d = ((pb[h].head - pb[find(P + 'Hips')].head) - r).length / (1.6 * ref_len)
        w.append(max(0.0, 1.0 - d))
    return w
arm.animation_data_create()
# the falling and stunned clips are left alone: their legs are meant to fold
for act in [a for a in bpy.data.actions if a.name not in ('dying', 'stunned')]:
    f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
    rec = {}
    for f in range(f0, f1 + 1):
        arm.animation_data.action = act
        sc.frame_set(f)
        bpy.context.view_layer.update()
        orig_m = {n: pb[n].matrix.copy() for n in feet}
        orig_z = min(pb[n].head.z for n in feet)
        orig_all = {b.name: (b.rotation_quaternion.copy(), b.location.copy()) for b in pb}
        gw = guard_weight()
        arm.animation_data.action = None
        for n in legs:
            q = orig_all[n][0]
            pb[n].rotation_quaternion = ident.slerp(q, K)
        for n, e in torso_q.items():
            pb[n].rotation_quaternion = orig_all[n][0] @ e
        for n, e in guard_q.items():
            side = 0 if 'Left' in n else 1
            pb[n].rotation_quaternion = orig_all[n][0] @ ident.slerp(e, gw[side])
        bpy.context.view_layer.update()
        new_z = min(pb[n].head.z for n in feet)
        d = orig_z - new_z
        hm = hips.matrix.copy()
        hips.matrix = mathutils.Matrix.Translation((0, 0, d)) @ hm
        bpy.context.view_layer.update()
        for n in feet:
            t = pb[n].matrix.translation.copy()
            pb[n].matrix = mathutils.Matrix.Translation(t) @ orig_m[n].to_3x3().to_4x4()
            bpy.context.view_layer.update()
        rec[f] = {n: (pb[n].rotation_quaternion.copy(), pb[n].location.copy()) for n in legs + feet + [HIPS] + list(torso_q) + list(guard_q)}
    arm.animation_data.action = act
    for f, vals in rec.items():
        for n, (q, loc) in vals.items():
            b = pb[n]
            b.rotation_quaternion = q
            b.keyframe_insert('rotation_quaternion', frame=f, group=n)
            if n == HIPS:
                b.location = loc
                b.keyframe_insert('location', frame=f, group=n)
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB', export_animations=True,
                          export_animation_mode='ACTIONS', export_apply=False, export_yup=True)
print('DONE', [a.name for a in bpy.data.actions])
