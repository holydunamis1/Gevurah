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
        arm.animation_data.action = None
        for n in legs:
            q = orig_all[n][0]
            pb[n].rotation_quaternion = ident.slerp(q, K)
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
        rec[f] = {n: (pb[n].rotation_quaternion.copy(), pb[n].location.copy()) for n in legs + feet + [HIPS]}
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
