"""Face, hair, body and extras kit for the boxer (Blender bpy).

Every look is a separate part named v_<group>_<name>; the game keeps the parts a character's
design entry asks for and hides the rest (see stage3d.dart). Always-on parts have no v_ prefix.

Colour keys: skin / trunks / gloves materials are recoloured per opponent by the game
(skin = body colour, trunks = accent colour, gloves = belly colour). Everything else is fixed.
"""
import bpy, math, mathutils
from mathutils.bvhtree import BVHTree

def V(*a):
    return mathutils.Vector(a[0] if len(a) == 1 else a)


class Kit:
    def __init__(self, arm, body, mats, names):
        self.arm, self.body, self.m = arm, body, mats
        hv = [body.matrix_world @ v.co for v in body.data.vertices
              if any(names[g.group].endswith('Head') and g.weight > .5 for g in v.groups)]
        self.hx0, self.hx1 = min(v.x for v in hv), max(v.x for v in hv)
        self.hy0, self.hy1 = min(v.y for v in hv), max(v.y for v in hv)
        self.hz0, self.hz1 = min(v.z for v in hv), max(v.z for v in hv)
        self.w = self.hx1 - self.hx0
        self.hh = self.hz1 - self.hz0
        self.cx = (self.hx0 + self.hx1) / 2
        self.cy = (self.hy0 + self.hy1) / 2
        self.fy = self.hy0            # front of the face (the face looks to -y)
        self.ez = self.hz1 - self.hh * .46
        tv = [body.matrix_world @ v.co for v in body.data.vertices
              if any(names[g.group].endswith(('Spine1', 'Spine2')) and g.weight > .5 for g in v.groups)]
        self.tx0, self.tx1 = min(v.x for v in tv), max(v.x for v in tv)
        self.ty0, self.ty1 = min(v.y for v in tv), max(v.y for v in tv)
        self.tz0, self.tz1 = min(v.z for v in tv), max(v.z for v in tv)
        vs = [body.matrix_world @ v.co for v in body.data.vertices]
        self.bvh = BVHTree.FromPolygons(vs, [tuple(p.vertices) for p in body.data.polygons])
        print('TORSO', self.tx0, self.tx1, self.ty0, self.ty1, self.tz0, self.tz1)

    # ---- helpers -------------------------------------------------------------------------
    def P(self, x, y, z):
        """Head units: x in head widths from centre, y in widths (negative = forward), z in head heights from eye line."""
        px, pz = self.cx + x * self.w, self.ez + z * self.hh
        hit = self.bvh.ray_cast(V(px, self.fy - .4, pz), V(0, 1, 0), .8)
        sy = hit[0].y if hit[0] is not None else self.fy
        return V((px, sy + (y - .03) * self.w, pz))

    def _finish(self, o, mat, group):
        if mat is not None and not o.data.materials:
            o.data.materials.append(mat)
        for p in o.data.polygons:
            p.use_smooth = True
        # rigid child of the bone (no skin): far cheaper to load than another skinned mesh
        bn = 'mixamorig:' + group
        o.parent = self.arm
        o.parent_type = 'BONE'
        o.parent_bone = bn
        bone = self.arm.data.bones[bn]
        o.matrix_parent_inverse = (self.arm.matrix_world @ bone.matrix_local @ mathutils.Matrix.Translation((0, bone.length, 0))).inverted()
        return o

    def sphere(self, loc, sc, mat, rot=(0, 0, 0), seg=14, ring=9):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=ring, location=loc, radius=1)
        o = bpy.context.active_object
        o.scale = sc
        o.rotation_euler = rot
        bpy.ops.object.transform_apply(scale=True, rotation=True)
        o.data.materials.append(mat)
        return o

    def cube(self, loc, sc, mat, rot=(0, 0, 0)):
        bpy.ops.mesh.primitive_cube_add(location=loc, size=1)
        o = bpy.context.active_object
        o.scale = sc
        o.rotation_euler = rot
        bpy.ops.object.transform_apply(scale=True, rotation=True)
        o.data.materials.append(mat)
        return o

    def cone(self, loc, r, depth, mat, rot=(0, 0, 0), r2=0.0, verts=10):
        bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r, radius2=r2, depth=depth, location=loc, rotation=rot)
        o = bpy.context.active_object
        bpy.ops.object.transform_apply(rotation=True)
        o.data.materials.append(mat)
        return o

    def torus(self, loc, R, r, mat, rot=(0, 0, 0)):
        bpy.ops.mesh.primitive_torus_add(location=loc, major_radius=R, minor_radius=r, major_segments=20, minor_segments=8, rotation=rot)
        o = bpy.context.active_object
        bpy.ops.object.transform_apply(rotation=True)
        o.data.materials.append(mat)
        return o

    def line(self, pts, thick, mat):
        """A thick polyline through world points, as a mesh."""
        cu = bpy.data.curves.new('ln', 'CURVE')
        cu.dimensions = '3D'
        cu.bevel_depth = thick
        cu.bevel_resolution = 3
        cu.use_fill_caps = True
        sp = cu.splines.new('POLY')
        sp.points.add(len(pts) - 1)
        for p, q in zip(sp.points, pts):
            p.co = (q.x, q.y, q.z, 1)
        o = bpy.data.objects.new('ln', cu)
        bpy.context.collection.objects.link(o)
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.convert(target='MESH')
        o = bpy.context.active_object
        o.data.materials.append(mat)
        return o

    def arc(self, cx, cz, rx, rz, a0, a1, y, thick, mat, n=12, tilt=0.0, hx=0.0):
        """Arc in the face plane, in head units; angles in degrees (0 = right, 90 = up)."""
        pts = []
        for i in range(n + 1):
            a = math.radians(a0 + (a1 - a0) * i / n)
            x, z = rx * math.cos(a), rz * math.sin(a)
            tx = x * math.cos(tilt) - z * math.sin(tilt)
            tz = x * math.sin(tilt) + z * math.cos(tilt)
            pts.append(self.P(cx + tx, y - hx * 0.0, cz + tz))
        return self.line(pts, thick, mat)

    def text(self, s, loc, size, mat, rot=(math.pi / 2, 0, 0), depth=0.004):
        bpy.ops.object.text_add(location=loc, rotation=rot)
        o = bpy.context.active_object
        o.data.body = s
        o.data.size = size
        o.data.extrude = depth
        o.data.align_x = 'CENTER'
        o.data.align_y = 'CENTER'
        bpy.ops.object.convert(target='MESH')
        o = bpy.context.active_object
        o.data.materials.append(mat)
        return o

    def join(self, objs, name, group='Head', mat=None):
        bpy.ops.object.select_all(action='DESELECT')
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        if len(objs) > 1:
            bpy.ops.object.join()
        o = bpy.context.active_object
        o.name = name
        o.data.name = name
        return self._finish(o, mat, group)

    # ---- the look -----------------------------------------------------------------------
    def build(self):
        m = self.m
        S = m
        w, hh = self.w, self.hh
        # fixed always-on parts: nose, ears
        n = self.sphere(self.P(0, -.05, -.10), (w * .075, w * .075, hh * .075), m['skin'])
        self.join([n], 'Nose')
        ears = [self.sphere(V((self.cx + sx * w * .5, self.cy + w * .04, self.ez - hh * .02)), (w * .035, w * .075, hh * .1), m['skin']) for sx in (-1, 1)]
        self.join(ears, 'Ears')
        self.eyes()
        self.mouths()
        self.hairs()
        self.bodies()
        self.extras()

    def eye_pair(self, name, fn):
        parts = []
        for sx in (-1, 1):
            parts += fn(sx)
        self.join(parts, 'v_eyes_' + name)

    def white(self, sx, rx=.105, rz=.075, dx=.235, dz=0.0, y=-.005):
        return self.sphere(self.P(sx * dx, y, dz), (self.w * rx * 1.7, self.w * .05, self.hh * rz * 1.6), self.m['white'])

    def pupil(self, sx, r=.052, dx=.235, ox=0.0, oz=0.0, y=-.035):
        R = self.w * r * 1.8
        o = self.sphere(self.P(sx * dx + ox, y - .012, oz), (R, self.w * .02, R), self.m['dark'])
        h = self.sphere(self.P(sx * dx + ox + .02, y - .03, oz + .035), (R * .34, self.w * .012, R * .34), self.m['white'])
        return [o, h]

    def brow(self, sx, dz, ang, dx=.235, wd=.15, th=.034, mat=None):
        h = wd * .62
        a = math.radians(ang)

        # inner end (towards the nose) is the one that moves: positive ang lowers it
        inner = self.P(sx * (dx - h * math.cos(a)), -.04, dz + .03 - h * math.sin(a))
        outer = self.P(sx * (dx + h * math.cos(a)), -.04, dz + .03 + h * math.sin(a))
        mid = self.P(sx * dx, -.04, dz + .035)
        return self.line([inner, mid, outer], self.w * (.032 + th * .3), mat or self.m['dark'])

    def eyes(self):
        m = self.m
        w, hh = self.w, self.hh
        self.eye_pair('player', lambda sx: [self.white(sx), *self.pupil(sx, ox=-sx * .0), self.brow(sx, .15, -6, mat=m['hairp'])])
        self.eye_pair('wide', lambda sx: [self.white(sx, .125, .105), *self.pupil(sx, .038), self.brow(sx, .22, 10)])
        self.eye_pair('angry', lambda sx: [self.white(sx, .1, .06), *self.pupil(sx, .045), self.brow(sx, .09, 24, wd=.17, th=.05)])
        self.eye_pair('sad', lambda sx: [self.white(sx, .105, .08), *self.pupil(sx, .048, oz=-.015), self.brow(sx, .16, -26, wd=.14)])

        def sleepy(sx):
            l = [self.white(sx, .105, .075), *self.pupil(sx, .05, oz=-.012)]
            l.append(self.sphere(self.P(sx * .235, -.04, .04), (w * .118, w * .06, hh * .06), m['skin']))
            l.append(self.cube(self.P(sx * .235, -.07, .0), (w * .12, w * .02, hh * .014), m['dark']))
            return l
        self.eye_pair('sleepy', sleepy)

        def spiral(sx):
            l = [self.sphere(self.P(sx * .235, -.005, 0), (w * .12, w * .04, hh * .1), m['white'])]
            for R, r in ((.075, .012), (.045, .011), (.018, .012)):
                t = self.torus(self.P(sx * .235, -.04, 0), w * R, w * r, m['dark'], rot=(math.pi / 2, 0, 0))
                t.scale = (1, 1, 1.3)
                l.append(t)
            return l
        self.eye_pair('spiral', spiral)
        self.eye_pair('side', lambda sx: [self.white(sx, .11, .08), *self.pupil(sx, .05, ox=-.05), self.brow(sx, .15, 4)])

        def closed(sx):
            return [self.arc(sx * .235, -.03, .1, .06, 20, 160, -.03, w * .014, m['dark'], tilt=0)]
        self.eye_pair('closed', closed)
        self.eye_pair('dot', lambda sx: [self.sphere(self.P(sx * .235, -.03, 0), (w * .035, w * .03, hh * .04), m['dark'])])

        def uneven(sx):
            if sx > 0:
                return [self.white(sx, .14, .115, dz=.01), *self.pupil(sx, .06, ox=.01, oz=.01), self.brow(sx, .27, 16)]
            return [self.white(sx, .075, .052, dz=-.03), *self.pupil(sx, .03, oz=-.03), self.brow(sx, .1, -8, wd=.11)]
        self.eye_pair('uneven', uneven)

    def mouths(self):
        m = self.m
        w, hh = self.w, self.hh
        z0 = -.30

        def mk(name, objs):
            self.join(objs, 'v_mouth_' + name)
        d = m['dark']
        mk('frown', [self.arc(0, z0 - .08, .13, .08, 30, 150, -.045, w * .024, d)])
        mk('smirk', [self.arc(.02, z0 + .02, .13, .07, 205, 335, -.045, w * .024, d), self.sphere(self.P(.145, -.04, z0 + .05), (w * .014, w * .01, hh * .014), d)])
        mk('sly', [self.arc(.02, z0 + .03, .12, .06, 200, 340, -.045, w * .016, d, tilt=.12), self.cube(self.P(.1, -.04, z0 + .1), (w * .06, w * .016, hh * .016), d, rot=(0, .6, 0))])
        mk('flat', [self.cube(self.P(0, -.045, z0), (w * .24, w * .02, hh * .02), d)])
        mk('smallO', [self.sphere(self.P(0, -.045, z0), (w * .05, w * .02, hh * .06), d)])
        mk('pucker', [self.sphere(self.P(0, -.05, z0), (w * .065, w * .035, hh * .045), m['lip']), self.sphere(self.P(0, -.07, z0), (w * .028, w * .02, hh * .025), d)])
        mk('open', [self.sphere(self.P(0, -.035, z0 - .01), (w * .13, w * .035, hh * .095), d), self.sphere(self.P(0, -.05, z0 - .045), (w * .08, w * .02, hh * .03), m['tongue']),
                    self.cube(self.P(0, -.055, z0 + .045), (w * .14, w * .01, hh * .025), m['white'])])
        pts = [self.P(x / 10 * .24 - .12, -.045, z0 + .03 * math.sin(x * 1.6)) for x in range(0, 11)]
        mk('wavy', [self.line(pts, w * .022, d)])
        zz = [self.P(-.13 + i * .052, -.045, z0 + (.035 if i % 2 else -.035)) for i in range(6)]
        mk('zigzag', [self.line(zz, w * .022, d)] + [self.cube(self.P(0, -.06, z0 + .06), (w * .16, w * .01, hh * .018), m['white'])])

    def hairs(self):
        m = self.m
        w, hh = self.w, self.hh
        hz = self.hz1
        cx, cy = self.cx, self.cy

        def cap(name, mat, pts_extra=()):
            base = [self.sphere(V((cx, cy + w * .07, hz - hh * .4)), (w * .58, (self.hy1 - self.hy0) * .55, hh * .4), mat)]
            self.join(base + list(pts_extra), name)
        # the player: short dark hair with a fringe and sideburns
        sb = [self.sphere(V((cx + sx * w * .46, self.cy + w * .02, self.ez + hh * .12)), (w * .05, w * .1, hh * .14), m['hairp']) for sx in (-1, 1)]
        self.join([self.sphere(V((cx, cy + w * .04, hz - hh * .12)), (w * .56, (self.hy1 - self.hy0) * .55, hh * .24), m['hairp'])] + sb, 'v_hair_player')
        tr = m['gloves']
        # per body kind
        self.join([self.sphere(V((cx, cy, hz + hh * .05)), (w * .08, w * .08, hh * .12), tr), self.torus(V((cx, cy, hz + hh * .13)), w * .07, w * .018, tr, rot=(math.pi / 2, 0, 0))], 'v_hair_round')
        self.join([self.cube(V((cx, cy - w * .02, hz + hh * .03)), (w * .5, w * .62, hh * .22), tr), self.cube(V((cx, self.fy + w * .1, hz - hh * .04)), (w * .5, w * .1, hh * .1), tr, rot=(.3, 0, 0))], 'v_hair_tall')
        self.join([self.sphere(V((cx, cy + w * .04, hz - hh * .12)), (w * .56, (self.hy1 - self.hy0) * .55, hh * .24), tr)], 'v_hair_wide')
        self.join([self.sphere(V((cx + dx * w, cy + dy * w, hz + dz * hh)), (w * s, w * s, hh * s), tr) for dx, dy, dz, s in
                   ((0, 0, .08, .2), (-.2, 0, -.02, .17), (.2, 0, -.02, .17), (0, .12, .02, .17), (-.12, -.1, .0, .15), (.12, -.1, .0, .15))], 'v_hair_blob')
        self.join([self.cone(V((cx + math.cos(a) * w * .3, cy + math.sin(a) * w * .35, hz - hh * .02)), w * .08, hh * .3, tr,
                             rot=(math.sin(a) * .45, -math.cos(a) * .45, 0)) for a in [i * math.pi * 2 / 7 for i in range(7)]] +
                  [self.cone(V((cx, cy, hz + hh * .06)), w * .1, hh * .36, tr)], 'v_hair_spiky')
        self.join([self.sphere(V((cx + dx * w, cy + dy * w, hz + dz * hh)), (w * s, w * s, hh * s * .9), tr) for dx, dy, dz, s in
                   ((0, 0, .1, .26), (-.3, 0, .02, .2), (.3, 0, .02, .2), (0, .22, .0, .2), (-.18, -.14, .08, .17), (.18, -.14, .08, .17))], 'v_hair_cloud')
        self.join([self.cube(V((cx, cy - w * .02, hz + hh * .0)), (w * .62, w * .72, hh * .18), tr)], 'v_hair_square')

    def torso_pt(self, x, y, z):
        """Torso units: x in half-widths, y in half-depths (negative = forward), z from 0 (waist) to 1 (neck base)."""
        return V(((self.tx0 + self.tx1) / 2 + x * (self.tx1 - self.tx0) / 2, (self.ty0 + self.ty1) / 2 + y * (self.ty1 - self.ty0) / 2,
                  self.tz0 + z * (self.tz1 - self.tz0)))

    def bodies(self):
        m = self.m
        tw, td = (self.tx1 - self.tx0) / 2, (self.ty1 - self.ty0) / 2
        T = self.torso_pt
        tr, gl, sk = m['gloves'], m['trunks'], m['skin']
        # always-on belly patch (belly colour)
        # (belly patch removed: it read as a pale blob)          self.join([self.sphere(T(0, -.75, .45), (tw * .5, td * .5, (self.tz1 - self.tz0) * .33), gl)], 'v_belly', 'Spine1')
        sh = lambda sx: T(sx * 1.05, 0, .9)
        self.join([self.sphere(T(0, -.7, .38), (tw * .85, td * .75, (self.tz1 - self.tz0) * .5), gl)], 'v_body_round', 'Spine1')
        self.join([self.cube(T(0, -.95, .5), (tw * .12, td * .1, (self.tz1 - self.tz0) * .7), tr)], 'v_body_tall', 'Spine2')
        self.join([self.sphere(sh(sx), (tw * .5, td * .75, tw * .5), tr) for sx in (-1, 1)], 'v_body_wide', 'Spine2')
        self.join([self.sphere(T(sx * dx, dy, dz), (tw * s, tw * s, tw * s), sk) for sx, dx, dy, dz, s in
                   ((-1, .8, .2, .95, .35), (1, .85, .1, .9, .4), (1, .3, .9, .3, .35))], 'v_body_blob', 'Spine2')
        sp = [self.cone(sh(sx) + V(0, 0, tw * .15), tw * .22, tw * .8, tr, rot=(0, sx * .9, 0)) for sx in (-1, 1)]
        sp += [self.cone(T(0, 1.05, z), tw * .2, tw * .7, tr, rot=(-math.pi / 2 - .1, 0, 0)) for z in (.3, .55, .8)]
        self.join(sp, 'v_body_spiky', 'Spine2')
        self.join([self.sphere(T(sx * dx, dy, dz), (tw * s, tw * s * .9, tw * s * .9), m['trunks'])
                   for sx, dx, dy, dz, s in ((-1, .95, 0, .85, .5), (1, .95, 0, .85, .5), (-1, .8, 0, .25, .45), (1, .8, 0, .25, .45), (1, 0, 1.0, .5, .55))], 'v_body_cloud', 'Spine2')
        self.join([self.cube(T(0, -.98, .55), (tw * 1.2, td * .12, (self.tz1 - self.tz0) * .75), tr),
                   *[self.cube(sh(sx), (tw * .6, td * 1.3, tw * .5), tr) for sx in (-1, 1)]], 'v_body_square', 'Spine2')

    def extras(self):
        m = self.m
        w, hh = self.w, self.hh
        hz, cx, cy = self.hz1, self.cx, self.cy
        T = self.torso_pt
        tw = (self.tx1 - self.tx0) / 2
        blue, white = m['water'], m['white']

        def drop(loc, s, mat):
            return [self.sphere(loc, (s, s * .8, s), mat), self.cone(loc + V(0, 0, s * 1.25), s * .8, s * 1.8, mat, verts=12)]
        self.join(drop(self.P(.48, -.02, .28), w * .05, blue) + drop(self.P(.55, -.0, .05), w * .035, blue), 'v_extra_sweat')
        self.join(drop(self.P(-.28, -.07, -.13), w * .055, blue), 'v_extra_tear')
        self.join([self.sphere(V(cx + sx * w * .62, cy - w * .02 + dy * w, self.ez + hh * z), (w * s, w * s, w * s), m['puff'])
                   for sx, dy, z, s in ((-1, 0, .3, .13), (-1, .05, .55, .1), (1, 0, .3, .13), (1, .05, .55, .1), (-1, .08, .8, .07), (1, .08, .8, .07))], 'v_extra_steam')
        cloud = [self.sphere(V(cx + dx * w, cy, hz + hh * (.42 + dz)), (w * s, w * s * .8, w * s * .75), m['grey']) for dx, dz, s in ((0, .06, .24), (-.22, 0, .18), (.22, 0, .18))]
        cloud += drop(V(cx - .22 * w, cy - w * .05, hz + hh * .25), w * .03, blue) + drop(V(cx + .22 * w, cy - w * .05, hz + hh * .2), w * .03, blue)
        self.join(cloud, 'v_extra_rain')
        self.join([self.text('Z', V(cx + w * (.7 + i * .17), self.fy + w * .1, hz - hh * .05 + i * hh * .22), w * (.28 - i * .05), m['zz']) for i in range(3)], 'v_extra_zzz')
        self.join([self.text('?', V(cx + w * dx, self.fy + w * .1, hz + hh * dz), w * s, m['gold']) for dx, dz, s in ((-.4, .22, .42), (.35, .38, .34))], 'v_extra_questions')
        self.join([self.sphere(T(-1.5, -.2, .55), (tw * .3, tw * .3, tw * .3), m['orb']), self.torus(T(-1.5, -.2, .55), tw * .42, tw * .04, m['orb'], rot=(1.2, 0, .3))], 'v_extra_orb', 'Spine2')
        self.join([self.cone(V(cx, cy, hz + hh * .14), w * .45, hh * .08, m['gold'], r2=w * .45, verts=20)] +
                  [self.cone(V(cx + math.cos(a) * w * .38, cy + math.sin(a) * w * .38, hz + hh * .3), w * .1, hh * .28, m['gold']) for a in [i * math.pi * 2 / 5 for i in range(5)]], 'v_extra_crown')
        self.join(
                  [self.cube(T(.45, -1.0, .5), (tw * .6, tw * .05, tw * .05), m['dark'], rot=(0, .5, 0)), self.cube(T(.25, -1.0, .35), (tw * .5, tw * .05, tw * .05), m['dark'], rot=(0, -.6, 0)),
                   self.cube(T(-.4, -1.0, .62), (tw * .5, tw * .05, tw * .05), m['dark'], rot=(0, .4, 0)),
                   self.cube(self.P(.32, -.02, .3), (w * .16, w * .03, hh * .02), m['dark'], rot=(0, .8, 0))], 'v_extra_cracks', 'Spine2')
        self.join([self.sphere(self.P(sx * .5, -.06, -.14), (w * .11, w * .11, hh * .09), m['skin']) for sx in (-1, 1)] +
                  [self.sphere(self.P(sx * .5 + sx * .08, -.02, -.14 + dz), (w * .045, w * .045, hh * .04), m['skin']) for sx in (-1, 1) for dz in (-.06, 0, .06)], 'v_extra_hands')
        wings = []
        for dx, dz, c in ((.6, .45, 'bf1'), (-.55, .62, 'bf2'), (.75, .8, 'bf1')):
            for s in (-1, 1):
                wings.append(self.sphere(V(cx + (dx + s * .06) * w, self.fy + w * .15, hz + (dz - .5) * hh + hh * .3), (w * .07, w * .012, hh * .07), m[c]))
        self.join(wings, 'v_extra_butterflies')
        self.join([self.sphere(self.P(sx * .46, -.03, -.13), (w * .09, w * .02, hh * .045), m['blush']) for sx in (-1, 1)], 'v_extra_blush')
        self.join([self.torus(V(cx - w * .8, self.fy + w * .1, hz + hh * .05), w * .22, w * .03, m['gold'], rot=(math.pi / 2, 0, 0)),
                   self.cone(V(cx - w * .8, self.fy + w * .12, hz + hh * .05), w * .2, w * .02, m['white'], rot=(math.pi / 2, 0, 0), r2=w * .2, verts=24),
                   self.cube(V(cx - w * .8, self.fy + w * .05, hz + hh * .1), (w * .025, w * .02, hh * .12), m['dark']),
                   self.cube(V(cx - w * .76, self.fy + w * .05, hz + hh * .05), (w * .1, w * .02, hh * .025), m['dark'])], 'v_extra_clock')
        th = []
        for sx in (-1, 1):
            for z in (.35, .6, .85):
                th.append(self.cone(T(sx * 1.55, 0, z), tw * .13, tw * .45, m['thorn'], rot=(0, sx * 1.5, 0)))
        self.join(th, 'v_extra_thorns', 'Spine2')
        self.join([self.cube(self.P(.3, -.03, .1), (w * .3, w * .03, hh * .08), m['bandage'], rot=(0, .5, 0)), self.cube(self.P(.3, -.03, .1), (w * .3, w * .03, hh * .08), m['bandage'], rot=(0, -.5, 0))], 'v_extra_bandage')
        pole = self.cube(T(-1.7, 0, .4), (tw * .06, tw * .06, tw * 2.2), m['grey'])
        flag = self.cube(T(-1.7, 0, 1.2) + V(tw * .3, 0, 0), (tw * .6, tw * .03, tw * .4), m['white'])
        self.join([pole, flag], 'v_extra_flag', 'Spine2')
        self.join([self.cube(T(-.5, -.94, .5), (tw * .9, tw * .1, (self.tz1 - self.tz0) * .8), m['trunks'])], 'v_extra_twoTone', 'Spine2')
