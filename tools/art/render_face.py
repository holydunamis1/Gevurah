"""Render the boxer's head (idle pose) from three angles with Blender (bpy).
Usage: python3 render_face.py boxer.glb out_prefix"""
import bpy, sys, math
src, out = sys.argv[-2], sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
sc = bpy.context.scene
# The game paints every part with the detail atlas: do the same here.
atlas = [m for m in bpy.data.materials if m.name == 'detail'][0]
for o in bpy.data.objects:
    if o.type == 'MESH':
        for i in range(len(o.data.materials)):
            o.data.materials[i] = atlas
sc.render.engine = 'BLENDER_WORKBENCH'
sc.display.shading.light = 'STUDIO'
sc.display.shading.color_type = 'TEXTURE'
sc.render.resolution_x = 480
sc.render.resolution_y = 480
w = bpy.data.worlds.new('w'); w.color = (0.4, 0.4, 0.45); sc.world = w
cam = bpy.data.cameras.new('c'); cam.lens = 85
co = bpy.data.objects.new('c', cam); bpy.context.collection.objects.link(co); sc.camera = co
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
acts = {a.name: a for a in bpy.data.actions}
name = [n for n in acts if 'idle' in n.lower()][0]
arm.animation_data_create(); arm.animation_data.action = acts[name]
sc.frame_set(int(acts[name].frame_range[0]) + 2)
bpy.context.view_layer.update()
import mathutils
dg = bpy.context.evaluated_depsgraph_get()
mo = [o for o in bpy.data.objects if o.type == 'MESH'][-1]
ev = mo.evaluated_get(dg)
me = ev.to_mesh()
pts = [ev.matrix_world @ v.co for v in me.vertices]
uv = me.uv_layers.active.data
sel = []
for poly in me.polygons:
    for li in poly.loop_indices:
        u, v = uv[li].uv
        y = (1 - v) * 1024
        x = u * 1024
        if (x < 175 and 135 < y < 255) or (645 < x < 790 and 195 < y < 305):
            sel.append(ev.matrix_world @ me.vertices[me.loops[li].vertex_index].co)
top = max(p.z for p in sel)
head = sum(sel, mathutils.Vector()) / len(sel)
print('HEAD', head, 'n', len(sel))
c = mathutils.Vector((head.x, head.y, head.z))
tgt = bpy.data.objects.new('t', None); tgt.location = c
bpy.context.collection.objects.link(tgt)
con = co.constraints.new('TRACK_TO'); con.target = tgt
con.track_axis = 'TRACK_NEGATIVE_Z'; con.up_axis = 'UP_Y'
for nm, ang in (('a', 0), ('b', 90), ('c', 180), ('d', 270)):
    a = math.radians(ang)
    d = 1.1
    co.location = (c.x + d * math.sin(a), c.y + d * math.cos(a), c.z)
    bpy.context.view_layer.update()
    sc.render.filepath = f'{out}_{nm}.png'
    bpy.ops.render.render(write_still=True)
