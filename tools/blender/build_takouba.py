"""The boy's takouba (Tuareg straight sword), built from the museum record.

    python tools/blender/build_takouba.py
Writes game/art/boy/takouba2.glb: two objects, "Takouba" (the sword) and
"Scabbard".

Research (docs/boy/MODEL.md):
  * blade: straight, double-edged, tapering slightly to a ROUNDED point,
    usually THREE fullers, the central one longer (Pitt Rivers Museum;
    museum-digital Ulm); 74-84 cm is usual. Hafid's takouba is deliberately
    oversized for the boy (gameplay reach and the board), kept at the old
    sword's length: grip at the origin, tip 1.30 m up
  * hilt: a short, broad cruciform guard, a leather-covered grip (Tuareg
    aversion to touching iron, Horniman Museum), a large domed metal pommel
    (Pitt Rivers: "large iron pommel"; Ulm: "domed pommel"); the owner's
    Trarza emir reference: dark grip with gold bands, gold cross, round
    engraved pommel
  * scabbard: embossed red-brown leather following the blade, brass throat
    and chape
Conventions (kept from the old sword, the game depends on them): the grip's
centre (the right fist) at the origin, the blade along +Z in Blender (+Y in
Godot), the edges along X. Materials: metal_steel, metal_brass, leather;
colours in vertex colours (the game's toon shader).
"""
import math
import os
import sys

import bpy  # noqa: E402  (bpy first: it makes bmesh importable)
import bmesh  # noqa: E402
from mathutils import Vector  # noqa: E402

sys.path.insert(0, os.path.dirname(__file__))
import build_boy as kit  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "game/art/boy/takouba2.glb")

GUARD_Z = 0.045          # top of the guard (the fist sits just below)
TIP_Z = 1.30
POMMEL_Z = -0.265
GRIP_TOP = 0.012
GRIP_BOT = -0.205

STEEL = kit.srgb("#C3CBD1")
STEEL_DARK = kit.srgb("#7E888F")
STEEL_EDGE = kit.srgb("#E6ECEF")
BRASS = kit.srgb("#B8913A")
BRASS_DARK = kit.srgb("#7A5B1E")
GRIP = kit.srgb("#20253A")
GRIP_DARK = kit.srgb("#12151F")
LEATHER = kit.srgb("#7A3B22")
LEATHER_DARK = kit.srgb("#4E2414")
LEATHER_TOOL = kit.srgb("#A35A33")


def blade_width(z):
    """Half width: 2.6 cm at the guard, tapering to 2.2 cm, then a rounded point."""
    L = TIP_Z - GUARD_Z
    t = (z - GUARD_Z) / L
    w = 0.026 - 0.004 * t
    r = 0.022                          # the round point's radius
    zc = TIP_Z - r
    if z > zc:
        return math.sqrt(max(0.0, r * r - (z - zc) ** 2)) * (w / r)
    return w


def fuller_shade(x, z):
    """1 inside a fuller (dark groove), 0 elsewhere. Three fullers: the
    central one to 65 % of the blade, the side ones to 40 %."""
    L = TIP_Z - GUARD_Z
    t = (z - GUARD_Z) / L
    if t < 0.03:
        return 0.0
    c = 1.0 if (abs(x) < 0.0035 and t < 0.65) else 0.0
    sides = 1.0 if (abs(abs(x) - 0.011) < 0.0022 and t < 0.40) else 0.0
    return max(c, sides)


def build_blade():
    bm = bmesh.new()
    cols = {}
    n_z = 80
    xs = [-1.0, -0.82, -0.55, -0.36, -0.2, 0.0, 0.2, 0.36, 0.55, 0.82, 1.0]
    rows = []
    for i in range(n_z + 1):
        z = GUARD_Z + (TIP_Z - GUARD_Z) * i / n_z
        w = max(blade_width(z), 0.0006)
        th = 0.0042 - 0.0018 * (i / n_z)       # thickness (half), thinner to the tip
        top, bot = [], []
        for u in xs:
            x = u * w
            # lens section: thickest on the centreline, sharp at the edges;
            # the fullers are grooves 30 % into the flat
            y = th * (1.0 - u * u) ** 0.6
            g = fuller_shade(x, z)
            y *= 1.0 - 0.3 * g
            for sgn, lst in ((1.0, top), (-1.0, bot)):
                v = bm.verts.new((x, sgn * y, z))
                edge = abs(u) > 0.8
                c = STEEL_EDGE if edge else (STEEL_DARK if g > 0 else STEEL)
                cols[_key(v.co)] = (c[0], c[1], c[2], 0.75 if g > 0 else 1.0)
                lst.append(v)
        rows.append((top, bot))
    for i in range(n_z):
        for side in (0, 1):
            a, b = rows[i][side], rows[i + 1][side]
            for j in range(len(xs) - 1):
                f = (a[j], a[j + 1], b[j + 1], b[j]) if side == 0 else (a[j], b[j], b[j + 1], a[j + 1])
                bm.faces.new(f)
    # base cap
    t0, b0 = rows[0]
    bm.faces.new(list(t0) + list(reversed(b0[1:-1])))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = kit.new_obj("Blade", bm)
    _colors(ob, cols)
    kit.set_mat(ob, "metal_steel")
    return ob


def _key(co):
    return tuple(round(x, 5) for x in co)


def _colors(ob, lut):
    """Write per-vertex colours recorded by position while building."""
    me = ob.data
    ca = me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    for poly in me.polygons:
        for li, vi in zip(poly.loop_indices, poly.vertices):
            ca.data[li].color = lut.get(tuple(round(x, 5) for x in me.vertices[vi].co), (1, 1, 1, 1))


def _lathe(name, profile, col_fn, seg=20, squash=1.0):
    ob = kit.lathe(name, profile, seg=seg, squash_y=squash, open_top=False, open_bottom=False)
    kit.paint(ob, lambda p, n: col_fn(p))
    return ob


def build_hilt():
    parts = []
    # guard: a short broad bar with rounded ends (a loft along x)
    bm = bmesh.new()
    rings = []
    n = 24
    for i in range(n + 1):
        x = -0.115 + 0.23 * i / n
        end = abs(x) / 0.115
        ry = 0.013 + 0.005 * end ** 3            # flares a little at the tips
        rz = 0.012 + 0.003 * end ** 3
        if i in (0, n):
            ry *= 0.6
            rz *= 0.6
        ring = []
        for k in range(10):
            a = math.tau * k / 10
            ring.append(bm.verts.new((x, math.cos(a) * ry, GUARD_Z - 0.013 + math.sin(a) * rz)))
        rings.append(ring)
    for i in range(n):
        for k in range(10):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % 10], rings[i + 1][(k + 1) % 10], rings[i + 1][k]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    guard = kit.new_obj("Guard", bm)
    kit.paint(guard, lambda p, nn: BRASS_DARK if abs(p.x) > 0.1 else BRASS)
    kit.set_mat(guard, "metal_brass")
    parts.append(guard)
    # grip: leather over wood, a slight swell, a spiral wrap shaded in
    prof = [(GRIP_TOP, 0.0150), (GRIP_TOP - 0.05, 0.0168), (-0.10, 0.0172), (-0.16, 0.0166), (GRIP_BOT, 0.0155)]
    grip = _lathe("Grip", prof, lambda p: GRIP_DARK if math.sin((p.z * 140.0) + math.atan2(p.y, p.x) * 1.0) > 0.55 else GRIP, seg=18)
    kit.set_mat(grip, "leather")
    parts.append(grip)
    # three brass bands
    for zb in (GRIP_TOP - 0.004, -0.095, GRIP_BOT + 0.006):
        band = _lathe("Band", [(zb + 0.004, 0.0185), (zb - 0.004, 0.0185)], lambda p: BRASS, seg=18)
        kit.set_mat(band, "metal_brass")
        parts.append(band)
    # pommel: a large dome over a neck, engraved rings
    prof = [(GRIP_BOT, 0.016), (GRIP_BOT - 0.008, 0.021), (GRIP_BOT - 0.018, 0.031), (GRIP_BOT - 0.030, 0.036),
            (GRIP_BOT - 0.042, 0.033), (GRIP_BOT - 0.052, 0.024), (POMMEL_Z + 0.002, 0.010), (POMMEL_Z, 0.0)]
    pom = _lathe("Pommel", prof, lambda p: BRASS_DARK if abs(((p.z - GRIP_BOT) * 1000.0) % 11.0 - 5.5) < 0.9 else BRASS, seg=22)
    kit.set_mat(pom, "metal_brass")
    parts.append(pom)
    return parts


def build_scabbard():
    """Embossed red-brown leather, following the blade, a little longer;
    brass throat and chape; tooled lozenges down the face."""
    bm = bmesh.new()
    cols = {}
    z0, z1 = GUARD_Z - 0.005, TIP_Z + 0.03
    n_z = 60
    seg = 14
    rows = []
    for i in range(n_z + 1):
        z = z0 + (z1 - z0) * i / n_z
        zz = min(z, TIP_Z - 0.0005)
        w = max(blade_width(zz), 0.004) + 0.008
        if z > TIP_Z - 0.02:
            w *= max(0.25, 1.0 - (z - (TIP_Z - 0.02)) / 0.05)
        t = 0.011
        ring = []
        for k in range(seg):
            a = math.tau * k / seg
            x, y = math.cos(a) * w, math.sin(a) * t
            v = bm.verts.new((x, y, z))
            # brass at the throat and the chape; tooled lozenges between
            if z < z0 + 0.06 or z > z1 - 0.10:
                c = BRASS if (z < z0 + 0.06 and z > z0 + 0.008) or z > z1 - 0.10 else BRASS_DARK
            else:
                u = (z - z0) / 0.07
                lz = abs((u % 1.0) - 0.5) * 2.0
                lozenge = abs(x) / max(w, 1e-4) < (1.0 - lz) * 0.55
                c = LEATHER_TOOL if lozenge else LEATHER
                if abs(abs(x) / max(w, 1e-4) - 0.8) < 0.06:
                    c = LEATHER_DARK                    # stitched border
            cols[_key(v.co)] = (c[0], c[1], c[2], 1.0)
            ring.append(v)
        rows.append(ring)
    for i in range(n_z):
        for k in range(seg):
            bm.faces.new((rows[i][k], rows[i][(k + 1) % seg], rows[i + 1][(k + 1) % seg], rows[i + 1][k]))
    bm.faces.new(list(reversed(rows[0])))
    bm.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = kit.new_obj("Scabbard", bm)
    _colors(ob, cols)
    kit.set_mat(ob, "leather")
    return ob


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    blade = build_blade()
    hilt = build_hilt()
    sword = kit.join([blade] + hilt, "Takouba")
    scab = build_scabbard()
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in (sword, scab):
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_animations=False,
                              export_yup=True, export_vertex_color="ACTIVE")
    tri = lambda o: sum(len(p.vertices) - 2 for p in o.data.polygons)
    print("TAKOUBA tris sword %d scabbard %d -> %s" % (tri(sword), tri(scab), OUT))


if __name__ == "__main__":
    main()
