r"""Procedural 3D Crystal Talent Orbs, Resonance Fruit & Shop Artifacts Builder.

Generates 9 deterministic flat-faceted low-poly crystal .glb models into
assets/models/orbs/ and matching 256x256 transparent RGBA PBR 2D icons into
assets/ui/icons/ using headless Blender 5.2 (Cycles + AgX + OpenImageDenoise).

Usage (headless Blender 5.2):
    blender --background --factory-startup --disable-autoexec --python-exit-code 1 \
      --python tools/gen_crystal_orbs.py -- \
      [--models-dir assets/models/orbs] [--icons-dir assets/ui/icons] \
      [--size 256] [--samples 48] [--only orb_sloth,orb_resonance_fruit] \
      [--skip-glb] [--skip-png]

Every asset is 100% deterministic (zero RNG), hard-faceted, centered at origin
with normalized 1.0m max extent, and authored for crisp specular/emissive
contrast under Godot 4.7 Forward+ AgX rendering.
"""

import argparse
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Euler, Vector


REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_MODELS_DIR = REPO_ROOT / "assets" / "models" / "orbs"
DEFAULT_ICONS_DIR = REPO_ROOT / "assets" / "ui" / "icons"

TAU = math.tau


# ---------------------------------------------------------------------------
# Material library (Mind Freak faceted crystal + honed obsidian + antique gold)
# Tuned for BOTH Cycles AgX studio icons and Godot 4.7 Forward+ glTF PBR:
# opaque faceted crystals avoid alpha-sort dullness while delivering crisp
# clearcoat specular planes and glowing internal crystal hearts.
# ---------------------------------------------------------------------------

MATERIAL_SPECS = {
    "obsidian_honed": {
        "base": (0.018, 0.022, 0.034, 1.0),
        "metallic": 0.34,
        "roughness": 0.17,
        "spec": 0.86,
        "coat": 0.78,
        "coat_rough": 0.06,
    },
    "obsidian_matte": {
        "base": (0.030, 0.035, 0.050, 1.0),
        "metallic": 0.22,
        "roughness": 0.32,
        "spec": 0.65,
        "coat": 0.28,
    },
    "gold_kintsugi": {
        "base": (0.93, 0.67, 0.22, 1.0),
        "metallic": 0.96,
        "roughness": 0.19,
        "spec": 0.85,
        "coat": 0.38,
        "coat_rough": 0.08,
        "emit": (0.94, 0.60, 0.14, 1.0),
        "emit_str": 0.16,
    },
    "gold_antique": {
        "base": (0.68, 0.49, 0.18, 1.0),
        "metallic": 0.94,
        "roughness": 0.26,
        "spec": 0.78,
        "coat": 0.28,
        "emit": (0.72, 0.45, 0.12, 1.0),
        "emit_str": 0.08,
    },
    "white_crystal": {
        "base": (0.90, 0.93, 0.99, 1.0),
        "metallic": 0.18,
        "roughness": 0.08,
        "spec": 0.95,
        "coat": 1.0,
        "coat_rough": 0.03,
        "emit": (0.95, 0.92, 0.80, 1.0),
        "emit_str": 0.45,
    },
    # --- Sloth (Warm Amber Gold #efb853) ---
    "amber_crystal": {
        "base": (0.92, 0.44, 0.04, 1.0),
        "metallic": 0.12,
        "roughness": 0.06,
        "ior": 1.72,
        "trans": 0.56,
        "spec": 0.92,
        "coat": 0.92,
        "coat_rough": 0.03,
        "emit": (0.98, 0.48, 0.04, 1.0),
        "emit_str": 0.30,
    },
    "amber_glow": {
        "base": (1.0, 0.58, 0.06, 1.0),
        "metallic": 0.10,
        "roughness": 0.06,
        "spec": 0.95,
        "coat": 0.95,
        "coat_rough": 0.03,
        "emit": (1.0, 0.52, 0.05, 1.0),
        "emit_str": 0.78,
    },
    # --- Fear (Deep Amethyst / Vigilant Violet #b79aff) ---
    "amethyst_crystal": {
        "base": (0.34, 0.05, 0.86, 1.0),
        "metallic": 0.10,
        "roughness": 0.06,
        "ior": 1.74,
        "trans": 0.62,
        "spec": 0.94,
        "coat": 0.95,
        "coat_rough": 0.03,
        "emit": (0.44, 0.08, 0.96, 1.0),
        "emit_str": 0.34,
    },
    "amethyst_glow": {
        "base": (0.62, 0.24, 1.0, 1.0),
        "metallic": 0.08,
        "roughness": 0.05,
        "spec": 0.96,
        "coat": 0.98,
        "coat_rough": 0.02,
        "emit": (0.64, 0.22, 1.0, 1.0),
        "emit_str": 0.82,
    },
    # --- Wrath (Blazing Crimson Molten #f26464) ---
    "crimson_crystal": {
        "base": (0.76, 0.018, 0.045, 1.0),
        "metallic": 0.10,
        "roughness": 0.06,
        "ior": 1.76,
        "trans": 0.60,
        "spec": 0.94,
        "coat": 0.95,
        "coat_rough": 0.03,
        "emit": (0.88, 0.025, 0.055, 1.0),
        "emit_str": 0.34,
    },
    "lava_glow": {
        "base": (0.98, 0.16, 0.02, 1.0),
        "metallic": 0.08,
        "roughness": 0.06,
        "spec": 0.95,
        "coat": 0.95,
        "coat_rough": 0.03,
        "emit": (1.0, 0.20, 0.02, 1.0),
        "emit_str": 0.85,
    },
    # --- Sorrow (Ice-Sea Sapphire Cyan #69bfff) ---
    "sapphire_crystal": {
        "base": (0.04, 0.28, 0.92, 1.0),
        "metallic": 0.10,
        "roughness": 0.06,
        "ior": 1.72,
        "trans": 0.64,
        "spec": 0.95,
        "coat": 0.96,
        "coat_rough": 0.03,
        "emit": (0.06, 0.36, 0.98, 1.0),
        "emit_str": 0.34,
    },
    "aqua_glow": {
        "base": (0.12, 0.72, 1.0, 1.0),
        "metallic": 0.08,
        "roughness": 0.05,
        "spec": 0.96,
        "coat": 0.98,
        "coat_rough": 0.02,
        "emit": (0.14, 0.76, 1.0, 1.0),
        "emit_str": 0.76,
    },
    # --- Pride (Radiant Sovereign Gold #f5cc66) ---
    "gold_crystal": {
        "base": (0.96, 0.62, 0.10, 1.0),
        "metallic": 0.34,
        "roughness": 0.08,
        "ior": 1.70,
        "trans": 0.34,
        "spec": 0.96,
        "coat": 0.96,
        "coat_rough": 0.03,
        "emit": (1.0, 0.62, 0.10, 1.0),
        "emit_str": 0.32,
    },
    "gold_glow": {
        "base": (1.0, 0.76, 0.20, 1.0),
        "metallic": 0.22,
        "roughness": 0.06,
        "spec": 0.96,
        "coat": 0.98,
        "coat_rough": 0.02,
        "emit": (1.0, 0.72, 0.16, 1.0),
        "emit_str": 0.80,
    },
    # --- Resonance Fruit (Deep Garnet Shell + Glowing Ruby/Jade Seeds) ---
    "garnet_crystal": {
        "base": (0.48, 0.014, 0.065, 1.0),
        "metallic": 0.12,
        "roughness": 0.07,
        "ior": 1.76,
        "trans": 0.50,
        "spec": 0.94,
        "coat": 0.95,
        "coat_rough": 0.03,
        "emit": (0.58, 0.02, 0.08, 1.0),
        "emit_str": 0.26,
    },
    "seed_ruby_glow": {
        "base": (0.88, 0.015, 0.06, 1.0),
        "metallic": 0.10,
        "roughness": 0.05,
        "ior": 1.76,
        "trans": 0.36,
        "spec": 0.98,
        "coat": 1.0,
        "coat_rough": 0.02,
        "emit": (0.98, 0.03, 0.08, 1.0),
        "emit_str": 0.82,
    },
    "jade_crystal": {
        "base": (0.04, 0.56, 0.30, 1.0),
        "metallic": 0.10,
        "roughness": 0.07,
        "ior": 1.68,
        "trans": 0.56,
        "spec": 0.92,
        "coat": 0.92,
        "coat_rough": 0.04,
        "emit": (0.05, 0.66, 0.34, 1.0),
        "emit_str": 0.32,
    },
    # --- Vitality & Heal ---
    "rose_glow": {
        "base": (0.92, 0.04, 0.12, 1.0),
        "metallic": 0.08,
        "roughness": 0.05,
        "spec": 0.96,
        "coat": 0.98,
        "coat_rough": 0.02,
        "emit": (1.0, 0.06, 0.16, 1.0),
        "emit_str": 0.78,
    },
    "cyan_crystal": {
        "base": (0.04, 0.64, 0.58, 1.0),
        "metallic": 0.10,
        "roughness": 0.06,
        "ior": 1.68,
        "trans": 0.62,
        "spec": 0.95,
        "coat": 0.96,
        "coat_rough": 0.03,
        "emit": (0.06, 0.74, 0.66, 1.0),
        "emit_str": 0.34,
    },
    "emerald_glow": {
        "base": (0.10, 0.88, 0.64, 1.0),
        "metallic": 0.08,
        "roughness": 0.05,
        "spec": 0.96,
        "coat": 0.98,
        "coat_rough": 0.02,
        "emit": (0.12, 0.94, 0.66, 1.0),
        "emit_str": 0.76,
    },
}


def build_materials() -> dict:
    mats = {}
    for name, spec in MATERIAL_SPECS.items():
        mat = bpy.data.materials.new(name=f"mat_{name}")
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = spec["base"]
        bsdf.inputs["Metallic"].default_value = spec.get("metallic", 0.0)
        bsdf.inputs["Roughness"].default_value = spec.get("roughness", 0.20)
        if "ior" in spec:
            bsdf.inputs["IOR"].default_value = spec["ior"]
        if "spec" in spec:
            bsdf.inputs["Specular IOR Level"].default_value = spec["spec"]
        if "trans" in spec:
            bsdf.inputs["Transmission Weight"].default_value = spec["trans"]
        if "coat" in spec:
            bsdf.inputs["Coat Weight"].default_value = spec["coat"]
        if "coat_rough" in spec:
            bsdf.inputs["Coat Roughness"].default_value = spec["coat_rough"]
        if "emit" in spec:
            bsdf.inputs["Emission Color"].default_value = spec["emit"]
            bsdf.inputs["Emission Strength"].default_value = spec.get("emit_str", 0.5)
        mats[name] = mat
    return mats


# ---------------------------------------------------------------------------
# Procedural faceted BMesh geometry helpers (all flat-shaded, crisp edges)
# ---------------------------------------------------------------------------

class OrbBuilder:
    def __init__(self, name: str, mats: dict):
        self.name = name
        self.mats = mats
        self.objs: list[bpy.types.Object] = []

    def _finish(self, bm: bmesh.types.BMesh, part_name: str, mat_key: str,
                loc=(0.0, 0.0, 0.0), rot_deg=(0.0, 0.0, 0.0), scale=(1.0, 1.0, 1.0),
                bevel: float = 0.0) -> bpy.types.Object:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if bevel > 0.0 and len(bm.edges) > 0:
            bmesh.ops.bevel(
                bm,
                geom=list(bm.edges),
                offset=bevel,
                offset_type='OFFSET',
                segments=1,
                profile=0.5,
                affect='EDGES',
                clamp_overlap=True,
            )
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        mesh = bpy.data.meshes.new(f"{self.name}_{part_name}")
        bm.to_mesh(mesh)
        bm.free()
        for poly in mesh.polygons:
            poly.use_smooth = False
        obj = bpy.data.objects.new(f"{self.name}_{part_name}", mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.location = Vector(loc)
        obj.rotation_euler = Euler(tuple(math.radians(a) for a in rot_deg), 'XYZ')
        obj.scale = Vector(scale)
        obj.data.materials.append(self.mats[mat_key])
        self.objs.append(obj)
        return obj

    def prism(self, part: str, mat: str, r_bot=0.35, r_top=0.35, height=0.30, sides=6,
              loc=(0, 0, 0), rot_deg=(0, 0, 0), scale=(1, 1, 1), bevel=0.018):
        bm = bmesh.new()
        bmesh.ops.create_cone(
            bm,
            cap_ends=True,
            cap_tris=False,
            segments=sides,
            radius1=r_bot,
            radius2=r_top,
            depth=height,
        )
        return self._finish(bm, part, mat, loc=loc, rot_deg=rot_deg, scale=scale, bevel=bevel)

    def box(self, part: str, mat: str, size=(0.5, 0.5, 0.5),
            loc=(0, 0, 0), rot_deg=(0, 0, 0), bevel=0.015):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
        return self._finish(bm, part, mat, loc=loc, rot_deg=rot_deg, bevel=bevel)

    def bipyramid(self, part: str, mat: str, rx=0.32, ry=0.32, z_top=0.55, z_bot=0.45, sides=6,
                  loc=(0, 0, 0), rot_deg=(0, 0, 0), scale=(1, 1, 1), bevel=0.0):
        bm = bmesh.new()
        vt = bm.verts.new((0.0, 0.0, z_top))
        vb = bm.verts.new((0.0, 0.0, -z_bot))
        ring = []
        for i in range(sides):
            a = TAU * i / sides
            ring.append(bm.verts.new((math.cos(a) * rx, math.sin(a) * ry, 0.0)))
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((ring[i], ring[j], vt))
            bm.faces.new((vb, ring[j], ring[i]))
        return self._finish(bm, part, mat, loc=loc, rot_deg=rot_deg, scale=scale, bevel=bevel)

    def crystal_spire(self, part: str, mat: str, radius=0.22, height=1.2, sides=6,
                      base_taper=0.72, tip_ratio=0.34, bottom_tip=0.14,
                      loc=(0, 0, 0), rot_deg=(0, 0, 0), scale=(1, 1, 1)):
        bm = bmesh.new()
        z_bot = -height * 0.5
        z_low = z_bot + height * bottom_tip
        z_high = height * 0.5 - height * tip_ratio
        z_top = height * 0.5
        v_bot = bm.verts.new((0.0, 0.0, z_bot))
        v_top = bm.verts.new((0.0, 0.0, z_top))
        ring_low = []
        ring_high = []
        for i in range(sides):
            a = TAU * i / sides
            c, s = math.cos(a), math.sin(a)
            ring_low.append(bm.verts.new((c * radius * base_taper, s * radius * base_taper, z_low)))
            ring_high.append(bm.verts.new((c * radius, s * radius, z_high)))
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((v_bot, ring_low[j], ring_low[i]))
            bm.faces.new((ring_low[i], ring_low[j], ring_high[j], ring_high[i]))
            bm.faces.new((ring_high[i], ring_high[j], v_top))
        return self._finish(bm, part, mat, loc=loc, rot_deg=rot_deg, scale=scale)

    def icosa(self, part: str, mat: str, radius=0.45, subdivisions=1,
              loc=(0, 0, 0), rot_deg=(0, 0, 0), scale=(1, 1, 1), bevel=0.0):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=radius)
        return self._finish(bm, part, mat, loc=loc, rot_deg=rot_deg, scale=scale, bevel=bevel)

    def lathe(self, part: str, mat: str, profile: list, sides=8,
              loc=(0, 0, 0), rot_deg=(0, 0, 0), scale=(1, 1, 1),
              twist_per_tier: float = 0.0, cap_bottom=True, cap_top=True):
        """Revolve a list of (radius, z) profile rings into a flat-faceted crystal solid."""
        bm = bmesh.new()
        rings = []
        for tier_idx, (r, z) in enumerate(profile):
            if r <= 1e-4:
                rings.append([bm.verts.new((0.0, 0.0, z))])
            else:
                ring = []
                offset = twist_per_tier * tier_idx
                for i in range(sides):
                    a = TAU * i / sides + offset
                    ring.append(bm.verts.new((math.cos(a) * r, math.sin(a) * r, z)))
                rings.append(ring)

        for t in range(len(rings) - 1):
            r0 = rings[t]
            r1 = rings[t + 1]
            if len(r0) == 1 and len(r1) == sides:
                v = r0[0]
                for i in range(sides):
                    j = (i + 1) % sides
                    bm.faces.new((v, r1[j], r1[i]))
            elif len(r0) == sides and len(r1) == 1:
                v = r1[0]
                for i in range(sides):
                    j = (i + 1) % sides
                    bm.faces.new((r0[i], r0[j], v))
            elif len(r0) == sides and len(r1) == sides:
                for i in range(sides):
                    j = (i + 1) % sides
                    bm.faces.new((r0[i], r0[j], r1[j], r1[i]))

        if cap_bottom and len(rings[0]) == sides:
            bm.faces.new(list(reversed(rings[0])))
        if cap_top and len(rings[-1]) == sides:
            bm.faces.new(rings[-1])
        return self._finish(bm, part, mat, loc=loc, rot_deg=rot_deg, scale=scale)

    def faceted_ring(self, part: str, mat: str, major_r=0.62, minor_r=0.055,
                     major_seg=12, minor_seg=4, arc_rad=TAU, start_rad=0.0,
                     loc=(0, 0, 0), rot_deg=(0, 0, 0), scale=(1, 1, 1),
                     taper_ends: bool = False):
        """Closed or open faceted polygonal ring in XY plane (Z is ring axis)."""
        bm = bmesh.new()
        closed = abs(arc_rad - TAU) < 1e-3
        steps = major_seg if closed else major_seg + 1
        rings = []
        for i in range(steps):
            frac = i / major_seg
            theta = start_rad + (TAU * i / major_seg if closed else arc_rad * frac)
            ct, st = math.cos(theta), math.sin(theta)
            center = Vector((ct * major_r, st * major_r, 0.0))
            rad_dir = Vector((ct, st, 0.0))
            up_dir = Vector((0.0, 0.0, 1.0))
            local_minor = minor_r
            if taper_ends and not closed:
                edge_t = min(frac, 1.0 - frac) * 2.0
                local_minor = minor_r * (0.28 + 0.72 * math.sin(edge_t * math.pi * 0.5))
            ring = []
            for j in range(minor_seg):
                phi = TAU * j / minor_seg + math.pi / minor_seg
                p = center + rad_dir * (math.cos(phi) * local_minor) + up_dir * (math.sin(phi) * local_minor)
                ring.append(bm.verts.new(p))
            rings.append(ring)
        for i in range(major_seg):
            r0 = rings[i]
            r1 = rings[(i + 1) % steps] if closed else rings[i + 1]
            for j in range(minor_seg):
                jn = (j + 1) % minor_seg
                bm.faces.new((r0[j], r1[j], r1[jn], r0[jn]))
        if not closed:
            bm.faces.new(list(reversed(rings[0])))
            bm.faces.new(rings[-1])
        return self._finish(bm, part, mat, loc=loc, rot_deg=rot_deg, scale=scale)

    def extrude_poly(self, part: str, mat: str, pts_2d: list, thickness=0.18,
                     loc=(0, 0, 0), rot_deg=(0, 0, 0), scale=(1, 1, 1),
                     bevel=0.012, center_ridge: float = 0.0):
        """Closed 3D faceted plate in XZ plane extruded along Y (with optional crystal ridge)."""
        bm = bmesh.new()
        half = thickness * 0.5
        if center_ridge > 0.0:
            cx = sum(p[0] for p in pts_2d) / len(pts_2d)
            cz = sum(p[1] for p in pts_2d) / len(pts_2d)
            vf = bm.verts.new((cx, -half - center_ridge, cz))
            vb = bm.verts.new((cx, half + center_ridge, cz))
            ring_f = [bm.verts.new((x, -half, z)) for (x, z) in pts_2d]
            ring_b = [bm.verts.new((x, half, z)) for (x, z) in pts_2d]
            n = len(pts_2d)
            for i in range(n):
                j = (i + 1) % n
                bm.faces.new((ring_f[i], ring_f[j], vf))
                bm.faces.new((ring_b[j], ring_b[i], vb))
                bm.faces.new((ring_f[j], ring_f[i], ring_b[i], ring_b[j]))
        else:
            ring_f = [bm.verts.new((x, -half, z)) for (x, z) in pts_2d]
            ring_b = [bm.verts.new((x, half, z)) for (x, z) in pts_2d]
            bm.faces.new(ring_f)
            bm.faces.new(list(reversed(ring_b)))
            n = len(pts_2d)
            for i in range(n):
                j = (i + 1) % n
                bm.faces.new((ring_f[j], ring_f[i], ring_b[i], ring_b[j]))
        return self._finish(bm, part, mat, loc=loc, rot_deg=rot_deg, scale=scale, bevel=bevel)

    def apply_group_tilt(self, rot_deg=(0.0, 0.0, 0.0)):
        """Rotate the entire assembled object group around origin before export."""
        rot_mat = Euler(tuple(math.radians(a) for a in rot_deg), 'XYZ').to_matrix().to_4x4()
        bpy.context.view_layer.update()
        for obj in self.objs:
            obj.matrix_world = rot_mat @ obj.matrix_world


# ---------------------------------------------------------------------------
# 1-5. Five Sin-Specific Crystal Talent Orbs
# ---------------------------------------------------------------------------

def build_orb_sloth(mats: dict) -> list:
    """Sloth Talent Orb: Warm amber-gold core + arrested tilted crystal hourglass + heavy stasis ring."""
    b = OrbBuilder("orb_sloth", mats)

    # Central arrested amber hourglass twin bulbs (lathed hexagonal crystal silhouette)
    hourglass_profile = [
        (0.0, -0.54),
        (0.32, -0.44),
        (0.36, -0.26),
        (0.20, -0.10),
        (0.075, 0.0),
        (0.20, 0.10),
        (0.36, 0.26),
        (0.32, 0.44),
        (0.0, 0.54),
    ]
    b.lathe("hourglass_crystal", "amber_crystal", hourglass_profile, sides=6)

    # Luminous inner amber sand core + pinched stasis neck bead
    b.bipyramid("waist_glow", "amber_glow", rx=0.14, ry=0.14, z_top=0.22, z_bot=0.22, sides=6)
    b.prism("sand_lower", "amber_glow", r_bot=0.25, r_top=0.04, height=0.22, sides=6,
            loc=(0.0, 0.0, -0.33), bevel=0.0)
    b.prism("sand_upper", "amber_glow", r_bot=0.05, r_top=0.22, height=0.16, sides=6,
            loc=(0.0, 0.0, 0.26), bevel=0.0)

    # Waist antique-gold stasis collar
    b.faceted_ring("waist_collar", "gold_kintsugi", major_r=0.15, minor_r=0.032, major_seg=6, minor_seg=4)

    # Top & bottom beveled obsidian + gold hourglass endplates
    for sign, tag in ((-1.0, "bot"), (1.0, "top")):
        b.prism(f"cap_obs_{tag}", "obsidian_honed", r_bot=0.40, r_top=0.38, height=0.08, sides=6,
                loc=(0.0, 0.0, sign * 0.54), bevel=0.015)
        b.prism(f"cap_gold_{tag}", "gold_kintsugi", r_bot=0.43, r_top=0.43, height=0.032, sides=6,
                loc=(0.0, 0.0, sign * 0.49), bevel=0.008)
        # Crown finial pyramid
        b.bipyramid(f"finial_{tag}", "gold_antique", rx=0.11, ry=0.11, z_top=0.12, z_bot=0.04, sides=6,
                    loc=(0.0, 0.0, sign * 0.62), rot_deg=(0 if sign > 0 else 180, 0, 0))

    # 3 slim faceted gold hourglass cage pillars connecting top & bottom plates
    for i in range(3):
        ang = TAU * i / 3.0 + math.pi / 6.0
        px, py = math.cos(ang) * 0.37, math.sin(ang) * 0.37
        b.prism(f"pillar_{i}", "gold_antique", r_bot=0.028, r_top=0.028, height=0.98, sides=6,
                loc=(px, py, 0.0), bevel=0.005)
        b.bipyramid(f"pillar_node_{i}", "gold_kintsugi", rx=0.052, ry=0.052, z_top=0.07, z_bot=0.07, sides=4,
                    loc=(px, py, 0.0))

    # Heavy drooping tilted antique-gold orbital stasis ring + bottom counterweight crystal
    b.faceted_ring("stasis_ring", "gold_kintsugi", major_r=0.66, minor_r=0.045, major_seg=12, minor_seg=4,
                   rot_deg=(68.0, 18.0, 0.0))
    b.faceted_ring("stasis_ring_inner", "obsidian_honed", major_r=0.62, minor_r=0.028, major_seg=12, minor_seg=4,
                   rot_deg=(68.0, 18.0, 0.0))
    # Suspended heavy counterweight diamond below
    b.bipyramid("pendulum_weight", "amber_glow", rx=0.09, ry=0.09, z_top=0.12, z_bot=0.20, sides=4,
                loc=(0.14, 0.0, -0.78))
    b.prism("pendulum_bezel", "obsidian_honed", r_bot=0.11, r_top=0.11, height=0.045, sides=4,
            loc=(0.14, 0.0, -0.75), bevel=0.006)

    # Arrested lazy tilt of the whole hourglass
    b.apply_group_tilt((10.0, -16.0, 0.0))
    return b.objs


def build_orb_fear(mats: dict) -> list:
    """Fear Talent Orb: Deep violet crystal core + razor vertical slit-pupil diamond eye + twin gold/obsidian eyelid arcs."""
    b = OrbBuilder("orb_fear", mats)

    # Almond-shaped faceted deep-amethyst crystal eye body (XZ plane, ridge along Y)
    eye_pts = [
        (-0.56, 0.0),
        (-0.34, 0.24),
        (0.0, 0.34),
        (0.34, 0.24),
        (0.56, 0.0),
        (0.34, -0.24),
        (0.0, -0.34),
        (-0.34, -0.24),
    ]
    b.extrude_poly("eye_sclera", "amethyst_crystal", eye_pts, thickness=0.16, center_ridge=0.16, bevel=0.01)

    # Bright glowing violet diamond iris on both front (-Y) and back (+Y)
    iris_pts = [
        (-0.26, 0.0),
        (0.0, 0.26),
        (0.26, 0.0),
        (0.0, -0.26),
    ]
    b.extrude_poly("eye_iris", "amethyst_glow", iris_pts, thickness=0.22, center_ridge=0.05, bevel=0.006)

    # Razor-sharp vertical obsidian slit pupil protruding proudly across front & back faces
    b.bipyramid("slit_pupil", "obsidian_honed", rx=0.082, ry=0.38, z_top=0.28, z_bot=0.28, sides=4)
    b.bipyramid("slit_gold_rim", "gold_kintsugi", rx=0.115, ry=0.33, z_top=0.31, z_bot=0.31, sides=4)

    # Twin sweeping curved obsidian & brushed-gold eyelid crystal arcs (upper & lower)
    # Build in XZ plane by rotating faceted_ring around X by 90 deg
    for sign, tag in ((1.0, "upper"), (-1.0, "lower")):
        start_a = math.radians(22.0) if sign > 0 else math.radians(202.0)
        arc_a = math.radians(136.0)
        b.faceted_ring(f"lid_gold_{tag}", "gold_kintsugi", major_r=0.66, minor_r=0.052,
                       major_seg=10, minor_seg=4, arc_rad=arc_a, start_rad=start_a,
                       loc=(0.0, 0.0, -sign * 0.14), rot_deg=(90.0, 0.0, 0.0), taper_ends=True)
        b.faceted_ring(f"lid_obs_{tag}", "obsidian_honed", major_r=0.73, minor_r=0.042,
                       major_seg=10, minor_seg=4, arc_rad=arc_a * 0.92, start_rad=start_a + arc_a * 0.04,
                       loc=(0.0, 0.0, -sign * 0.14), rot_deg=(90.0, 0.0, 0.0), taper_ends=True)
        # Crown / chin alert vertical diamond spike
        b.crystal_spire(f"brow_spike_{tag}", "amethyst_glow", radius=0.07, height=0.26, sides=4,
                        loc=(0.0, 0.0, sign * 0.66), rot_deg=(0 if sign > 0 else 180, 0, 45))

    # Pointed horizontal corner eye spurs (left & right outer canthus)
    for side, tag in ((-1.0, "left"), (1.0, "right")):
        b.crystal_spire(f"canthus_gold_{tag}", "gold_kintsugi", radius=0.065, height=0.34, sides=4,
                        loc=(side * 0.72, 0.0, 0.0), rot_deg=(0, side * 90.0, 0))
        b.bipyramid(f"canthus_gem_{tag}", "amethyst_crystal", rx=0.09, ry=0.09, z_top=0.12, z_bot=0.12, sides=4,
                    loc=(side * 0.60, 0.0, 0.0), rot_deg=(0, 90.0, 0))

    # Thin outer sentinel ring angled around the eye for 3D depth from side views
    b.faceted_ring("sentinel_halo", "gold_antique", major_r=0.78, minor_r=0.024, major_seg=12, minor_seg=4,
                   rot_deg=(24.0, 32.0, 0.0))

    return b.objs


def build_orb_wrath(mats: dict) -> list:
    """Wrath Talent Orb: Blazing crimson molten core + outward bursting crystal halberd thorns + fractured gold ring."""
    b = OrbBuilder("orb_wrath", mats)

    # Jagged molten crimson core (icosahedron + glowing inner magma octahedral heart)
    b.icosa("core_crimson", "crimson_crystal", radius=0.36, subdivisions=1, rot_deg=(18.0, 24.0, 0.0))
    b.bipyramid("core_lava", "lava_glow", rx=0.40, ry=0.40, z_top=0.42, z_bot=0.42, sides=6,
                rot_deg=(12.0, 0.0, 30.0))

    # 8 explosive outward-bursting jagged crystal halberd spikes / blade thorns
    spike_specs = [
        # (dir_vec, length, radius, mat)
        ((0.0, 0.0, 1.0), 0.78, 0.13, "crimson_crystal"),
        ((0.0, 0.0, -1.0), 0.72, 0.12, "crimson_crystal"),
        ((1.0, 0.15, 0.35), 0.76, 0.115, "crimson_crystal"),
        ((-1.0, -0.15, 0.30), 0.74, 0.115, "crimson_crystal"),
        ((0.68, -0.68, -0.35), 0.68, 0.105, "lava_glow"),
        ((-0.68, 0.68, -0.35), 0.68, 0.105, "lava_glow"),
        ((0.55, 0.72, 0.45), 0.64, 0.10, "crimson_crystal"),
        ((-0.55, -0.72, 0.45), 0.64, 0.10, "crimson_crystal"),
    ]
    for idx, (d, length, rad, mat_key) in enumerate(spike_specs):
        dv = Vector(d).normalized()
        rot_e = dv.to_track_quat('Z', 'Y').to_euler()
        rot_deg = tuple(math.degrees(a) for a in rot_e)
        loc = tuple(dv * (0.20 + length * 0.38))
        b.crystal_spire(f"thorn_{idx}", mat_key, radius=rad, height=length, sides=4,
                        base_taper=0.82, tip_ratio=0.58, bottom_tip=0.10,
                        loc=loc, rot_deg=rot_deg)

    # 4 smaller ember fissure crystal fangs bursting diagonally
    for idx in range(4):
        ang = TAU * idx / 4.0 + math.pi / 4.0
        dv = Vector((math.cos(ang), math.sin(ang), 0.08 if idx % 2 == 0 else -0.08)).normalized()
        rot_e = dv.to_track_quat('Z', 'Y').to_euler()
        b.crystal_spire(f"fang_{idx}", "lava_glow", radius=0.068, height=0.52, sides=4,
                        base_taper=0.75, tip_ratio=0.62, bottom_tip=0.08,
                        loc=tuple(dv * 0.44), rot_deg=tuple(math.degrees(a) for a in rot_e))

    # Fractured / burst-apart dark-obsidian & brushed-gold restraint ring (3 staggered arcs)
    for seg_idx in range(3):
        start_a = seg_idx * (TAU / 3.0) + 0.14
        arc_a = TAU / 3.0 - 0.38
        tilt_x = 64.0 + (seg_idx - 1) * 14.0
        tilt_y = (seg_idx - 1) * 16.0
        b.faceted_ring(f"shatter_gold_{seg_idx}", "gold_kintsugi", major_r=0.58 + seg_idx * 0.02,
                       minor_r=0.048, major_seg=6, minor_seg=4, arc_rad=arc_a, start_rad=start_a,
                       rot_deg=(tilt_x, tilt_y, 0.0), taper_ends=True)
        b.faceted_ring(f"shatter_obs_{seg_idx}", "obsidian_honed", major_r=0.54 + seg_idx * 0.02,
                       minor_r=0.036, major_seg=6, minor_seg=4, arc_rad=arc_a * 0.85, start_rad=start_a + 0.08,
                       rot_deg=(tilt_x, tilt_y, 0.0), taper_ends=True)

    return b.objs


def build_orb_sorrow(mats: dict) -> list:
    """Sorrow Talent Orb: Sculpted ice-sea blue faceted teardrop crystal + concentric water-ripple rings."""
    b = OrbBuilder("orb_sorrow", mats)

    # Tall unmistakable sculpted low-poly teardrop primary crystal
    teardrop_profile = [
        (0.0, -0.34),
        (0.24, -0.26),
        (0.37, -0.10),
        (0.38, 0.08),
        (0.28, 0.28),
        (0.15, 0.50),
        (0.055, 0.68),
        (0.0, 0.80),
    ]
    b.lathe("teardrop_outer", "sapphire_crystal", teardrop_profile, sides=8,
            twist_per_tier=math.radians(8.0))

    # Luminous aqua inner core teardrop slightly peeking through facet ribs
    inner_profile = [
        (0.0, -0.22),
        (0.22, -0.10),
        (0.25, 0.08),
        (0.14, 0.30),
        (0.0, 0.56),
    ]
    b.lathe("teardrop_core", "aqua_glow", inner_profile, sides=6)

    # Subtle vertical crystal highlight ribs along teardrop flanks (4 cardinal facets)
    for i in range(4):
        ang = TAU * i / 4.0 + math.pi / 4.0
        b.crystal_spire(f"tear_rib_{i}", "aqua_glow", radius=0.055, height=0.46, sides=4,
                        loc=(math.cos(ang) * 0.32, math.sin(ang) * 0.32, 0.05),
                        rot_deg=(-math.sin(ang) * 18.0, math.cos(ang) * 18.0, 0.0))

    # Two concentric tilted faceted water-ripple crystal rings beneath the teardrop base
    b.faceted_ring("ripple_inner", "aqua_glow", major_r=0.46, minor_r=0.036, major_seg=12, minor_seg=4,
                   loc=(0.0, 0.0, -0.36), rot_deg=(12.0, -8.0, 0.0))
    b.faceted_ring("ripple_outer", "sapphire_crystal", major_r=0.68, minor_r=0.044, major_seg=14, minor_seg=4,
                   loc=(0.0, 0.0, -0.44), rot_deg=(12.0, -8.0, 0.0))
    b.faceted_ring("ripple_gold_arc", "gold_antique", major_r=0.57, minor_r=0.026, major_seg=12, minor_seg=4,
                   arc_rad=math.radians(235.0), start_rad=math.radians(25.0),
                   loc=(0.0, 0.0, -0.40), rot_deg=(12.0, -8.0, 0.0), taper_ends=True)

    # Dark obsidian + gold crescent chalice cradling the underside of the teardrop
    b.prism("chalice_obs", "obsidian_honed", r_bot=0.14, r_top=0.28, height=0.12, sides=8,
            loc=(0.0, 0.0, -0.34), bevel=0.012)

    # 3 miniature suspended teardrop crystal droplets orbiting the upper spire
    drop_specs = [
        (0.46, 0.14, 0.24, 0.16),
        (-0.42, 0.22, 0.42, 0.14),
        (0.18, -0.44, 0.08, 0.15),
    ]
    for idx, (dx, dy, dz, dh) in enumerate(drop_specs):
        b.bipyramid(f"droplet_{idx}", "aqua_glow", rx=dh * 0.36, ry=dh * 0.36,
                    z_top=dh * 0.85, z_bot=dh * 0.35, sides=6, loc=(dx, dy, dz))

    return b.objs


def build_orb_pride(mats: dict) -> list:
    """Pride Talent Orb (Crown Edict): Radiant gold/white crystal core + 6-peak protagonist crown + orbital rings."""
    b = OrbBuilder("orb_pride", mats)

    # Radiant pale-gold & platinum-white faceted sovereign gem core
    b.bipyramid("core_gold", "gold_crystal", rx=0.38, ry=0.38, z_top=0.38, z_bot=0.44, sides=8)
    b.icosa("core_white", "white_crystal", radius=0.30, subdivisions=1, loc=(0.0, 0.0, -0.02))
    b.bipyramid("core_spark", "gold_glow", rx=0.22, ry=0.22, z_top=0.48, z_bot=0.50, sides=4)

    # Prominent 6-peak sovereign crystal crown seated atop the orb (matching protagonist crown DNA)
    crown_z = 0.34
    b.faceted_ring("crown_band_obs", "obsidian_honed", major_r=0.34, minor_r=0.048, major_seg=12, minor_seg=4,
                   loc=(0.0, 0.0, crown_z))
    b.faceted_ring("crown_band_gold", "gold_kintsugi", major_r=0.36, minor_r=0.032, major_seg=12, minor_seg=4,
                   loc=(0.0, 0.0, crown_z + 0.035))

    # 6 distinct sculpted crown peaks around the circlet (front center highest, symmetric flanks)
    peak_angles_deg = [-90.0, -35.0, -145.0, 25.0, 155.0, 90.0]
    peak_heights = [0.54, 0.42, 0.42, 0.33, 0.33, 0.37]
    peak_mats = ["gold_glow", "white_crystal", "white_crystal", "gold_kintsugi", "gold_kintsugi", "gold_crystal"]
    for idx, (ang_d, ph, pmat) in enumerate(zip(peak_angles_deg, peak_heights, peak_mats)):
        ang = math.radians(ang_d)
        r_peak = 0.34
        px, py = math.cos(ang) * r_peak, math.sin(ang) * r_peak
        # Clean radial outward regal flare
        dv = Vector((math.cos(ang) * 0.16, math.sin(ang) * 0.16, 1.0)).normalized()
        rot_e = dv.to_track_quat('Z', 'Y').to_euler()
        b.crystal_spire(f"crown_peak_{idx}", pmat, radius=0.072 if idx == 0 else 0.058,
                        height=ph, sides=4, base_taper=0.88, tip_ratio=0.58, bottom_tip=0.06,
                        loc=(px, py, crown_z + ph * 0.45),
                        rot_deg=tuple(math.degrees(a) for a in rot_e))

    # Twin intersecting diagonal antique-gold astrolabe orbital rings framing the crystal core
    b.faceted_ring("orbit_ring_a", "gold_kintsugi", major_r=0.66, minor_r=0.036, major_seg=14, minor_seg=4,
                   loc=(0.0, 0.0, -0.06), rot_deg=(64.0, 26.0, 0.0))
    b.faceted_ring("orbit_ring_b", "gold_antique", major_r=0.60, minor_r=0.028, major_seg=14, minor_seg=4,
                   loc=(0.0, 0.0, -0.06), rot_deg=(-58.0, 34.0, 0.0))

    # Lower obsidian-gold royal finial drop
    b.bipyramid("royal_finial", "gold_kintsugi", rx=0.10, ry=0.10, z_top=0.08, z_bot=0.22, sides=4,
                loc=(0.0, 0.0, -0.52))

    return b.objs


# ---------------------------------------------------------------------------
# 6. Resonance Fruit (Hades-style Crystal Pomegranate)
# ---------------------------------------------------------------------------

def build_orb_resonance_fruit(mats: dict) -> list:
    """Resonance Fruit: Faceted crimson crystal pomegranate with crisp split cleft revealing glowing gem seeds."""
    b = OrbBuilder("orb_resonance_fruit", mats)

    # Outer faceted crystal pomegranate shell constructed as 10 angular vertical segments,
    # leaving a bold 115-degree front-right cleft open (-105 deg to +10 deg in XY) so glowing seeds burst out!
    shell_profile = [
        (0.0, -0.46),
        (0.28, -0.40),
        (0.46, -0.20),
        (0.50, 0.02),
        (0.42, 0.24),
        (0.24, 0.40),
        (0.14, 0.46),
    ]
    n_seg = 10
    open_segments = {6, 7, 8}  # Front-right (-Y / +X facing studio camera) angular split opening

    bm_shell = bmesh.new()
    rings_outer = []
    rings_inner = []
    thickness = 0.095
    for tier_idx, (r, z) in enumerate(shell_profile):
        if r <= 1e-4:
            rings_outer.append([bm_shell.verts.new((0.0, 0.0, z))])
            rings_inner.append([bm_shell.verts.new((0.0, 0.0, z + thickness))])
        else:
            ro = []
            ri = []
            for i in range(n_seg):
                a = TAU * i / n_seg
                # Slight organic faceted pomegranate lobe undulation (deterministic)
                lobe = 1.0 + 0.045 * math.cos(a * 5.0)
                ca, sa = math.cos(a), math.sin(a)
                ro.append(bm_shell.verts.new((ca * r * lobe, sa * r * lobe, z)))
                r_in = max(0.04, r * lobe - thickness)
                ri.append(bm_shell.verts.new((ca * r_in, sa * r_in, z)))
            rings_outer.append(ro)
            rings_inner.append(ri)

    # Build outer & inner shell faces for all closed segments
    for t in range(len(shell_profile) - 1):
        ro0, ro1 = rings_outer[t], rings_outer[t + 1]
        ri0, ri1 = rings_inner[t], rings_inner[t + 1]
        if len(ro0) == 1:
            for i in range(n_seg):
                if i in open_segments:
                    continue
                j = (i + 1) % n_seg
                bm_shell.faces.new((ro0[0], ro1[j], ro1[i]))
                bm_shell.faces.new((ri0[0], ri1[i], ri1[j]))
        else:
            for i in range(n_seg):
                if i in open_segments:
                    continue
                j = (i + 1) % n_seg
                bm_shell.faces.new((ro0[i], ro0[j], ro1[j], ro1[i]))
                bm_shell.faces.new((ri0[j], ri0[i], ri1[i], ri1[j]))

    # Cap the crisp angular cleft walls along the two split edges (i=6 and i=9)
    for edge_idx, flip in ((6, False), (9, True)):
        for t in range(len(shell_profile) - 1):
            ro0, ro1 = rings_outer[t], rings_outer[t + 1]
            ri0, ri1 = rings_inner[t], rings_inner[t + 1]
            if len(ro0) == 1:
                v_o0, v_i0 = ro0[0], ri0[0]
                v_o1, v_i1 = ro1[edge_idx], ri1[edge_idx]
            else:
                v_o0, v_i0 = ro0[edge_idx], ri0[edge_idx]
                v_o1, v_i1 = ro1[edge_idx], ri1[edge_idx]
            if flip:
                bm_shell.faces.new((v_o0, v_i0, v_i1, v_o1))
            else:
                bm_shell.faces.new((v_i0, v_o0, v_o1, v_i1))

    # Top shoulder ring cap on closed segments
    ro_top, ri_top = rings_outer[-1], rings_inner[-1]
    for i in range(n_seg):
        if i in open_segments:
            continue
        j = (i + 1) % n_seg
        bm_shell.faces.new((ro_top[i], ro_top[j], ri_top[j], ri_top[i]))

    b._finish(bm_shell, "pomegranate_shell", "garnet_crystal")

    # Dark obsidian recessed inner seed-chamber backing so glowing gem arils pop with maximum contrast
    b.icosa("chamber_backing", "obsidian_honed", radius=0.33, subdivisions=1, loc=(-0.03, 0.04, -0.02))

    # Gold kintsugi fracture trim framing the two crisp split edges of the pomegranate
    for edge_idx, tag in ((6, "left"), (9, "right")):
        a = TAU * edge_idx / n_seg
        for t_idx in (2, 3, 4):
            r, z = shell_profile[t_idx]
            b.bipyramid(f"cleft_gold_{tag}_{t_idx}", "gold_kintsugi", rx=0.042, ry=0.042,
                        z_top=0.11, z_bot=0.11, sides=4,
                        loc=(math.cos(a) * r, math.sin(a) * r, z))

    # Dense cluster of 16 glowing faceted gem seeds (arils) tightly filling the open cleft (-144..-36 deg)
    seed_coords = [
        # (angle_deg, radius, z, scale, mat)
        (-132.0, 0.35, 0.16, 0.115, "seed_ruby_glow"),
        (-106.0, 0.38, 0.18, 0.125, "amber_glow"),
        (-78.0, 0.38, 0.18, 0.120, "seed_ruby_glow"),
        (-52.0, 0.35, 0.15, 0.115, "seed_ruby_glow"),
        (-136.0, 0.39, 0.00, 0.125, "seed_ruby_glow"),
        (-112.0, 0.44, 0.02, 0.135, "seed_ruby_glow"),
        (-88.0, 0.45, 0.01, 0.140, "amber_glow"),
        (-64.0, 0.43, 0.00, 0.132, "seed_ruby_glow"),
        (-44.0, 0.38, -0.02, 0.120, "amber_glow"),
        (-128.0, 0.37, -0.17, 0.120, "amber_glow"),
        (-102.0, 0.42, -0.16, 0.132, "seed_ruby_glow"),
        (-76.0, 0.41, -0.17, 0.128, "seed_ruby_glow"),
        (-52.0, 0.36, -0.17, 0.118, "seed_ruby_glow"),
        (-114.0, 0.32, -0.29, 0.112, "seed_ruby_glow"),
        (-86.0, 0.33, -0.30, 0.115, "amber_glow"),
        (-62.0, 0.31, -0.28, 0.108, "seed_ruby_glow"),
        (-112.0, 0.28, 0.29, 0.110, "seed_ruby_glow"),
        (-86.0, 0.29, 0.31, 0.112, "amber_glow"),
        (-62.0, 0.27, 0.28, 0.105, "seed_ruby_glow"),
    ]
    for idx, (ang_d, rad, sz, s_size, mat_key) in enumerate(seed_coords):
        ang = math.radians(ang_d)
        sx, sy = math.cos(ang) * rad, math.sin(ang) * rad
        b.icosa(f"aril_{idx}", mat_key, radius=s_size, subdivisions=1,
                loc=(sx, sy, sz), rot_deg=(idx * 27.0, idx * 41.0, idx * 19.0))

    # Sculpted 6-tooth faceted pomegranate calyx crown on top
    b.prism("calyx_neck", "gold_kintsugi", r_bot=0.17, r_top=0.14, height=0.11, sides=6,
            loc=(0.0, 0.0, 0.48), bevel=0.01)
    for i in range(6):
        ang = TAU * i / 6.0
        cx, cy = math.cos(ang) * 0.14, math.sin(ang) * 0.14
        flare = 24.0
        b.crystal_spire(f"calyx_tooth_{i}", "garnet_crystal" if i % 2 == 0 else "gold_kintsugi",
                        radius=0.052, height=0.22, sides=4, base_taper=0.90, tip_ratio=0.62, bottom_tip=0.05,
                        loc=(cx, cy, 0.59), rot_deg=(math.sin(ang) * flare, -math.cos(ang) * flare, math.degrees(ang)))
    b.bipyramid("calyx_core", "amber_glow", rx=0.075, ry=0.075, z_top=0.14, z_bot=0.06, sides=6,
                loc=(0.0, 0.0, 0.57))

    # Two sharp faceted crystal fruit leaves flanking the crown (emerald jade + gold midrib)
    leaf_pts = [
        (0.0, 0.0),
        (0.14, 0.09),
        (0.36, 0.12),
        (0.54, 0.02),
        (0.34, -0.08),
        (0.12, -0.07),
    ]
    b.extrude_poly("leaf_right", "jade_crystal", leaf_pts, thickness=0.032, center_ridge=0.022, bevel=0.005,
                   loc=(0.10, 0.02, 0.49), rot_deg=(12.0, -18.0, 14.0))
    b.extrude_poly("leaf_left", "jade_crystal", leaf_pts, thickness=0.032, center_ridge=0.022, bevel=0.005,
                   loc=(-0.10, 0.04, 0.49), rot_deg=(-10.0, -24.0, 168.0), scale=(0.82, 0.82, 0.82))
    # Gold leaf midrib spines
    b.box("leaf_rib_r", "gold_kintsugi", size=(0.38, 0.025, 0.025),
          loc=(0.28, 0.06, 0.55), rot_deg=(12.0, -18.0, 14.0), bevel=0.004)
    b.box("leaf_rib_l", "gold_kintsugi", size=(0.30, 0.022, 0.022),
          loc=(-0.24, 0.06, 0.55), rot_deg=(-10.0, -24.0, 168.0), bevel=0.004)

    # Slight heroic tilt so the split gem cleft faces the player cleanly
    b.apply_group_tilt((8.0, -10.0, 12.0))
    return b.objs


# ---------------------------------------------------------------------------
# 7-9. Supporting Shop Crystal Artifacts (Hammer, Vitality, Heal)
# ---------------------------------------------------------------------------

def build_orb_hammer(mats: dict) -> list:
    """Forge Hammer: Faceted dark obsidian & amber-crystal strike wedges + gold forge ring."""
    b = OrbBuilder("orb_hammer", mats)

    # Beveled hexagonal dark-obsidian hammer head + kintsugi glowing amber inlay
    b.prism("head_obsidian", "obsidian_honed", r_bot=0.22, r_top=0.22, height=0.58, sides=6,
            loc=(0.0, 0.0, 0.24), rot_deg=(0.0, 90.0, 0.0), bevel=0.022)
    b.prism("head_inlay", "amber_glow", r_bot=0.235, r_top=0.235, height=0.09, sides=6,
            loc=(0.0, 0.0, 0.24), rot_deg=(0.0, 90.0, 0.0), bevel=0.008)

    # Dual faceted amber-gold crystal strike wedges on both ends of the hammer head
    for side, tag in ((-1.0, "left"), (1.0, "right")):
        b.prism(f"collar_{tag}", "gold_kintsugi", r_bot=0.24, r_top=0.24, height=0.055, sides=6,
                loc=(side * 0.30, 0.0, 0.24), rot_deg=(0.0, 90.0, 0.0), bevel=0.008)
        b.prism(f"wedge_{tag}", "amber_crystal", r_bot=0.20, r_top=0.08, height=0.18, sides=4,
                loc=(side * 0.40, 0.0, 0.24), rot_deg=(45.0, side * 90.0, 0.0), bevel=0.01)

    # Brushed-gold hexagonal forge shaft + obsidian grip wrap + glowing amber crystal pommel
    b.prism("shaft_gold", "gold_kintsugi", r_bot=0.058, r_top=0.052, height=0.82, sides=6,
            loc=(0.0, 0.0, -0.18), bevel=0.008)
    b.prism("grip_obs", "obsidian_honed", r_bot=0.072, r_top=0.068, height=0.26, sides=6,
            loc=(0.0, 0.0, -0.34), bevel=0.008)
    b.bipyramid("pommel_crystal", "amber_glow", rx=0.11, ry=0.11, z_top=0.08, z_bot=0.18, sides=4,
                loc=(0.0, 0.0, -0.60))

    # Heroic diagonal tilt for hammer body, then add framing octagonal forge ring
    b.apply_group_tilt((10.0, -26.0, 0.0))

    b.faceted_ring("forge_ring", "gold_antique", major_r=0.58, minor_r=0.032, major_seg=8, minor_seg=4,
                   rot_deg=(68.0, 18.0, 0.0))
    return b.objs


def build_orb_vitality(mats: dict) -> list:
    """Vitality Container: Razor-cut crimson crystal heart encased in dark-obsidian & gold diamond ribcage."""
    b = OrbBuilder("orb_vitality", mats)

    # Sharp architectural faceted crystal heart (zero cartoon roundness)
    heart_pts = [
        (0.0, -0.52),
        (0.36, -0.10),
        (0.46, 0.18),
        (0.28, 0.42),
        (0.08, 0.34),
        (0.0, 0.22),
        (-0.08, 0.34),
        (-0.28, 0.42),
        (-0.46, 0.18),
        (-0.36, -0.10),
    ]
    b.extrude_poly("heart_outer", "crimson_crystal", heart_pts, thickness=0.16, center_ridge=0.20, bevel=0.01)

    # Luminous rose-ruby inner heart core refracting cleanly inside the translucent ruby heart
    inner_pts = [(x * 0.56, z * 0.56 + 0.02) for (x, z) in heart_pts]
    b.extrude_poly("heart_glow", "rose_glow", inner_pts, thickness=0.14, center_ridge=0.12, bevel=0.006)

    # Architectural dark-obsidian & antique-gold diamond frame hugging the crystal heart
    b.faceted_ring("cage_gold", "gold_kintsugi", major_r=0.62, minor_r=0.044, major_seg=8, minor_seg=4,
                   rot_deg=(90.0, 0.0, 22.5))
    b.faceted_ring("cage_obs", "obsidian_honed", major_r=0.67, minor_r=0.032, major_seg=8, minor_seg=4,
                   rot_deg=(90.0, 0.0, 22.5))
    # Top & bottom diamond spire clasps
    b.bipyramid("clasp_top", "gold_kintsugi", rx=0.09, ry=0.09, z_top=0.18, z_bot=0.08, sides=4,
                loc=(0.0, 0.0, 0.66))
    b.bipyramid("clasp_bot", "gold_kintsugi", rx=0.09, ry=0.09, z_top=0.08, z_bot=0.20, sides=4,
                loc=(0.0, 0.0, -0.66))

    return b.objs


def build_orb_heal(mats: dict) -> list:
    """Heal Elixir: Faceted cyan-emerald crystal dewdrop vial with gold collar & floating crystal stopper."""
    b = OrbBuilder("orb_heal", mats)

    # Faceted octagonal crystal flask silhouette
    vial_profile = [
        (0.0, -0.52),
        (0.24, -0.44),
        (0.42, -0.20),
        (0.42, 0.06),
        (0.26, 0.26),
        (0.14, 0.36),
        (0.17, 0.44),
        (0.0, 0.44),
    ]
    b.lathe("vial_crystal", "cyan_crystal", vial_profile, sides=8)

    # Bright luminous healing emerald-aqua core inside the belly
    b.bipyramid("elixir_core", "emerald_glow", rx=0.30, ry=0.30, z_top=0.22, z_bot=0.30, sides=8,
                loc=(0.0, 0.0, -0.10))

    # Brushed-gold neck collar + dark-obsidian faceted base cradle
    b.faceted_ring("neck_collar", "gold_kintsugi", major_r=0.19, minor_r=0.042, major_seg=8, minor_seg=4,
                   loc=(0.0, 0.0, 0.36))
    b.faceted_ring("belly_band", "gold_antique", major_r=0.45, minor_r=0.028, major_seg=8, minor_seg=4,
                   loc=(0.0, 0.0, -0.06))
    b.prism("base_obs", "obsidian_honed", r_bot=0.22, r_top=0.30, height=0.10, sides=8,
            loc=(0.0, 0.0, -0.46), bevel=0.012)

    # Floating diamond crystal stopper spire above the flask neck
    b.bipyramid("stopper_crystal", "emerald_glow", rx=0.13, ry=0.13, z_top=0.24, z_bot=0.14, sides=6,
                loc=(0.0, 0.0, 0.64))
    b.faceted_ring("stopper_halo", "gold_kintsugi", major_r=0.22, minor_r=0.022, major_seg=8, minor_seg=4,
                   loc=(0.0, 0.0, 0.56), rot_deg=(18.0, -14.0, 0.0))

    # Two miniature floating aqua dewdrop shards
    b.bipyramid("dew_left", "emerald_glow", rx=0.065, ry=0.065, z_top=0.14, z_bot=0.07, sides=4,
                loc=(-0.48, 0.08, 0.22))
    b.bipyramid("dew_right", "cyan_crystal", rx=0.055, ry=0.055, z_top=0.12, z_bot=0.06, sides=4,
                loc=(0.46, -0.10, 0.34))

    return b.objs


ASSET_BUILDERS = {
    "orb_sloth": build_orb_sloth,
    "orb_fear": build_orb_fear,
    "orb_wrath": build_orb_wrath,
    "orb_sorrow": build_orb_sorrow,
    "orb_pride": build_orb_pride,
    "orb_resonance_fruit": build_orb_resonance_fruit,
    "orb_hammer": build_orb_hammer,
    "orb_vitality": build_orb_vitality,
    "orb_heal": build_orb_heal,
}

# Per-asset studio rim accent color for 256x256 PNG icon rendering
ASSET_RIM_TINTS = {
    "orb_sloth": (1.0, 0.78, 0.36),
    "orb_fear": (0.76, 0.56, 1.0),
    "orb_wrath": (1.0, 0.42, 0.32),
    "orb_sorrow": (0.48, 0.84, 1.0),
    "orb_pride": (1.0, 0.88, 0.52),
    "orb_resonance_fruit": (1.0, 0.36, 0.44),
    "orb_hammer": (1.0, 0.74, 0.34),
    "orb_vitality": (1.0, 0.38, 0.46),
    "orb_heal": (0.42, 1.0, 0.86),
}


# ---------------------------------------------------------------------------
# Studio Lighting, Normalization, GLB Export & 2D Icon Baking (Cycles + AgX)
# ---------------------------------------------------------------------------

def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def setup_render(size: int, samples: int):
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = samples
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = 0.02
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 8
    scene.cycles.diffuse_bounces = 3
    scene.cycles.glossy_bounces = 4
    scene.cycles.transmission_bounces = 4
    scene.cycles.transparent_max_bounces = 4

    scene.render.resolution_x = size
    scene.render.resolution_y = size
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.image_settings.color_depth = '8'
    scene.render.image_settings.compression = 15

    scene.view_settings.view_transform = 'AgX'
    try:
        scene.view_settings.look = 'AgX - High Contrast'
    except Exception:
        scene.view_settings.look = 'None'
    scene.view_settings.exposure = -0.15


def setup_world():
    world = bpy.data.worlds.new("CrystalOrbStudioWorld")
    bpy.context.scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Strength"].default_value = 1.10

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = (0.04, 0.06, 0.10, 1.0)
    e1 = ramp.color_ramp.elements.new(0.45)
    e1.color = (0.14, 0.18, 0.28, 1.0)
    ramp.color_ramp.elements[-1].position = 1.0
    ramp.color_ramp.elements[-1].color = (0.58, 0.66, 0.80, 1.0)

    mapping = nt.nodes.new("ShaderNodeMapRange")
    mapping.inputs["From Min"].default_value = -1.0
    mapping.inputs["From Max"].default_value = 1.0
    mapping.inputs["To Min"].default_value = 0.0
    mapping.inputs["To Max"].default_value = 1.0

    nt.links.new(tex_coord.outputs["Generated"], sep.inputs["Vector"])
    nt.links.new(sep.outputs["Z"], mapping.inputs["Value"])
    nt.links.new(mapping.outputs["Result"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])


def add_area_light(name: str, loc, target, energy: float, color, size: float):
    light_data = bpy.data.lights.new(name=name, type='AREA')
    light_data.energy = energy
    light_data.color = color
    light_data.shape = 'RECTANGLE'
    light_data.size = size
    light_data.size_y = size * 0.72
    light_obj = bpy.data.objects.new(name=name, object_data=light_data)
    bpy.context.scene.collection.objects.link(light_obj)
    light_obj.location = Vector(loc)
    direction = Vector(target) - light_obj.location
    light_obj.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    return light_obj


def setup_studio_lights(rim_tint=(0.95, 0.90, 0.80)):
    add_area_light("KeyLight", (2.6, -2.8, 2.4), (0, 0, 0), 195.0, (1.0, 0.95, 0.88), 2.4)
    add_area_light("FillLight", (-2.9, -2.0, 1.1), (0, 0, 0), 90.0, (0.76, 0.86, 1.0), 3.0)
    add_area_light("RimTop", (-0.8, 2.8, 2.8), (0, 0, 0), 220.0, rim_tint, 2.2)
    add_area_light("RimKick", (2.2, 1.6, -1.4), (0, 0, 0), 115.0, rim_tint, 2.0)


def setup_camera() -> bpy.types.Object:
    cam_data = bpy.data.cameras.new("StudioCam")
    cam_data.type = 'PERSP'
    cam_data.lens = 68.0
    cam_data.sensor_width = 36.0
    cam_obj = bpy.data.objects.new("StudioCam", cam_data)
    bpy.context.scene.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj
    return cam_obj


def normalize_and_frame(objs: list, cam_obj: bpy.types.Object, target_max_dim: float = 1.0):
    """Center model at origin, normalize max extent to target_max_dim (1.0m), and tightly frame camera."""
    bpy.context.view_layer.update()
    pts = []
    for obj in objs:
        for corner in obj.bound_box:
            pts.append(obj.matrix_world @ Vector(corner))
    min_v = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    max_v = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    center = (min_v + max_v) * 0.5
    extent = max_v - min_v
    max_dim = max(extent.x, extent.y, extent.z, 1e-4)
    scale_factor = target_max_dim / max_dim

    for obj in objs:
        obj.location = (obj.location - center) * scale_factor
        obj.scale = obj.scale * scale_factor

    bpy.context.view_layer.update()
    verts_world = []
    for obj in objs:
        mw = obj.matrix_world
        for v in obj.data.vertices:
            verts_world.append(mw @ v.co)

    yaw = math.radians(-16.0)
    elev = math.radians(14.0)
    cam_dir = Vector((
        math.sin(yaw) * math.cos(elev),
        -math.cos(yaw) * math.cos(elev),
        math.sin(elev),
    )).normalized()

    cam_obj.location = cam_dir * 3.5
    cam_obj.rotation_euler = (-cam_dir).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.view_layer.update()

    cam_inv = cam_obj.matrix_world.inverted()
    fov_half = math.atan((cam_obj.data.sensor_width * 0.5) / cam_obj.data.lens)
    tan_half = math.tan(fov_half)
    fill_target = 0.84

    min_cx = min((cam_inv @ p).x for p in verts_world)
    max_cx = max((cam_inv @ p).x for p in verts_world)
    min_cy = min((cam_inv @ p).y for p in verts_world)
    max_cy = max((cam_inv @ p).y for p in verts_world)

    cam_right = cam_obj.matrix_world.to_3x3() @ Vector((1, 0, 0))
    cam_up = cam_obj.matrix_world.to_3x3() @ Vector((0, 1, 0))
    target_shift = cam_right * ((min_cx + max_cx) * 0.5) + cam_up * ((min_cy + max_cy) * 0.5)

    required_d = 1.2
    for p in verts_world:
        rel = p - target_shift
        px = rel.dot(cam_right)
        py = rel.dot(cam_up)
        pz = rel.dot(cam_dir)
        d_needed = max(abs(px), abs(py)) / (tan_half * fill_target) + pz
        if d_needed > required_d:
            required_d = d_needed

    cam_obj.location = target_shift + cam_dir * required_d
    cam_obj.rotation_euler = (-cam_dir).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.view_layer.update()


def export_glb(objs: list, out_path: Path):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    out_path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format='GLB',
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials='EXPORT',
        export_normals=True,
    )


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    else:
        argv = []
    parser = argparse.ArgumentParser(description="Generate Mind Freak 3D crystal orbs, resonance fruit, and 2D PBR icons.")
    parser.add_argument("--models-dir", type=Path, default=DEFAULT_MODELS_DIR)
    parser.add_argument("--icons-dir", type=Path, default=DEFAULT_ICONS_DIR)
    parser.add_argument("--size", type=int, default=256)
    parser.add_argument("--samples", type=int, default=48)
    parser.add_argument("--only", type=str, default="", help="Comma-separated subset of asset ids")
    parser.add_argument("--skip-glb", action="store_true")
    parser.add_argument("--skip-png", action="store_true")
    return parser.parse_args(argv)


def main():
    args = parse_args()
    selected = [k.strip() for k in args.only.split(",") if k.strip()] if args.only else list(ASSET_BUILDERS.keys())
    unknown = [k for k in selected if k not in ASSET_BUILDERS]
    if unknown:
        raise SystemExit(f"Unknown asset ids: {unknown}. Valid: {list(ASSET_BUILDERS.keys())}")

    for asset_id in selected:
        clear_scene()
        setup_render(args.size, args.samples)
        setup_world()
        setup_studio_lights(ASSET_RIM_TINTS.get(asset_id, (0.95, 0.90, 0.80)))
        cam_obj = setup_camera()
        mats = build_materials()

        objs = ASSET_BUILDERS[asset_id](mats)
        normalize_and_frame(objs, cam_obj, target_max_dim=1.0)

        tri_count = sum(len(o.data.polygons) for o in objs)
        if not args.skip_glb:
            glb_path = args.models_dir / f"{asset_id}.glb"
            export_glb(objs, glb_path)
            print(f"[GLB] {asset_id} -> {glb_path} (parts={len(objs)}, faces={tri_count})", flush=True)

        if not args.skip_png:
            png_path = args.icons_dir / f"{asset_id}.png"
            png_path.parent.mkdir(parents=True, exist_ok=True)
            bpy.context.scene.render.filepath = str(png_path)
            bpy.ops.render.render(write_still=True)
            print(f"[PNG] {asset_id} -> {png_path}", flush=True)


if __name__ == "__main__":
    main()
