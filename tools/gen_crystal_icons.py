r"""Procedural 3D Crystal/Obsidian/Kintsugi asset builder & PBR 2D icon studio.

Generates 24 reusable faceted 3D .glb models (assets/models/items/) and
bakes matching 256x256 transparent RGBA studio-lit 2D PNG icons
(assets/ui/icons/) using Blender 5.2 Cycles + AgX + OpenImageDenoise.

Usage (headless Blender 5.2):
    blender --background --factory-startup --disable-autoexec --python-exit-code 1 \
      --python tools/gen_crystal_icons.py -- \
      [--models-dir assets/models/items] [--icons-dir assets/ui/icons] \
      [--size 256] [--samples 48] [--only will_shard,mind_dust] \
      [--skip-glb] [--skip-png]

Every piece is deterministic (zero RNG), faceted, and authored for both
in-world Godot 3D reuse and sharp UI readability at 32px-96px.
"""

import argparse
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector


REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_MODELS_DIR = REPO_ROOT / "assets" / "models" / "items"
DEFAULT_ICONS_DIR = REPO_ROOT / "assets" / "ui" / "icons"

TAU = math.tau


# ---------------------------------------------------------------------------
# Material library (Ultra-1 anti-plastic obsidian / platinum / kintsugi / gems)
# ---------------------------------------------------------------------------

MATERIAL_SPECS = {
    "obsidian_honed": {
        "base": (0.014, 0.017, 0.026, 1.0),
        "metallic": 0.22,
        "roughness": 0.18,
        "spec": 0.82,
        "coat": 0.55,
        "coat_rough": 0.08,
    },
    "obsidian_matte": {
        "base": (0.028, 0.033, 0.046, 1.0),
        "metallic": 0.14,
        "roughness": 0.34,
        "spec": 0.60,
        "coat": 0.20,
    },
    "platinum_brushed": {
        "base": (0.80, 0.85, 0.94, 1.0),
        "metallic": 0.98,
        "roughness": 0.18,
        "spec": 0.72,
        "coat": 0.25,
    },
    "platinum_dark": {
        "base": (0.42, 0.49, 0.60, 1.0),
        "metallic": 0.94,
        "roughness": 0.24,
        "spec": 0.65,
        "coat": 0.20,
    },
    "platinum_crystal": {
        "base": (0.48, 0.72, 0.98, 1.0),
        "metallic": 0.12,
        "roughness": 0.06,
        "ior": 1.72,
        "trans": 0.62,
        "coat": 0.80,
        "emit": (0.32, 0.62, 1.0, 1.0),
        "emit_str": 0.28,
    },
    "gold_kintsugi": {
        "base": (0.94, 0.60, 0.11, 1.0),
        "metallic": 0.98,
        "roughness": 0.16,
        "spec": 0.80,
        "coat": 0.32,
        "emit": (0.95, 0.52, 0.05, 1.0),
        "emit_str": 0.10,
    },
    "gold_coin_crystal": {
        "base": (0.98, 0.64, 0.10, 1.0),
        "metallic": 0.84,
        "roughness": 0.13,
        "ior": 1.65,
        "trans": 0.18,
        "coat": 0.65,
        "emit": (1.0, 0.56, 0.06, 1.0),
        "emit_str": 0.24,
    },
    "kintsugi_glow": {
        "base": (1.0, 0.68, 0.12, 1.0),
        "metallic": 0.92,
        "roughness": 0.14,
        "emit": (1.0, 0.58, 0.06, 1.0),
        "emit_str": 0.62,
    },
    "amethyst_crystal": {
        "base": (0.42, 0.06, 0.88, 1.0),
        "metallic": 0.08,
        "roughness": 0.06,
        "ior": 1.72,
        "trans": 0.68,
        "coat": 0.80,
        "emit": (0.48, 0.08, 0.96, 1.0),
        "emit_str": 0.42,
    },
    "violet_metal": {
        "base": (0.36, 0.18, 0.62, 1.0),
        "metallic": 0.95,
        "roughness": 0.20,
        "coat": 0.30,
        "emit": (0.42, 0.14, 0.78, 1.0),
        "emit_str": 0.12,
    },
    "amber_ember": {
        "base": (0.96, 0.32, 0.03, 1.0),
        "metallic": 0.10,
        "roughness": 0.07,
        "ior": 1.70,
        "trans": 0.58,
        "coat": 0.75,
        "emit": (1.0, 0.34, 0.02, 1.0),
        "emit_str": 0.52,
    },
    "crimson_crystal": {
        "base": (0.76, 0.018, 0.045, 1.0),
        "metallic": 0.08,
        "roughness": 0.06,
        "ior": 1.76,
        "trans": 0.64,
        "coat": 0.85,
        "emit": (0.88, 0.025, 0.055, 1.0),
        "emit_str": 0.36,
    },
    "sapphire_crystal": {
        "base": (0.04, 0.26, 0.90, 1.0),
        "metallic": 0.10,
        "roughness": 0.06,
        "ior": 1.72,
        "trans": 0.66,
        "coat": 0.80,
        "emit": (0.06, 0.34, 0.98, 1.0),
        "emit_str": 0.36,
    },
    "emerald_jade": {
        "base": (0.04, 0.62, 0.32, 1.0),
        "metallic": 0.08,
        "roughness": 0.07,
        "ior": 1.68,
        "trans": 0.64,
        "coat": 0.75,
        "emit": (0.05, 0.72, 0.36, 1.0),
        "emit_str": 0.34,
    },
    "cyan_arc": {
        "base": (0.08, 0.68, 0.96, 1.0),
        "metallic": 0.10,
        "roughness": 0.06,
        "ior": 1.68,
        "trans": 0.60,
        "coat": 0.78,
        "emit": (0.12, 0.76, 1.0, 1.0),
        "emit_str": 0.48,
    },
}


def build_materials() -> dict:
    mats = {}
    for name, spec in MATERIAL_SPECS.items():
        mat = bpy.data.materials.new(name=f"mat_{name}")
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = spec["base"]
        bsdf.inputs["Metallic"].default_value = spec.get("metallic", 0.0)
        bsdf.inputs["Roughness"].default_value = spec.get("roughness", 0.25)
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
# Procedural faceted BMesh geometry helpers (all flat-shaded, crisp bevels)
# ---------------------------------------------------------------------------

class AssetBuilder:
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

    def crystal_spire(self, part: str, mat: str, radius=0.22, height=1.2, sides=6,
                      base_taper=0.72, tip_ratio=0.32, bottom_tip=0.14,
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

    def prism(self, part: str, mat: str, r_bot=0.35, r_top=0.35, height=0.30, sides=6,
              loc=(0, 0, 0), rot_deg=(0, 0, 0), scale=(1, 1, 1), bevel=0.025):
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
            loc=(0, 0, 0), rot_deg=(0, 0, 0), bevel=0.02):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
        return self._finish(bm, part, mat, loc=loc, rot_deg=rot_deg, bevel=bevel)

    def bipyramid(self, part: str, mat: str, rx=0.32, ry=0.32, z_top=0.55, z_bot=0.45, sides=6,
                  loc=(0, 0, 0), rot_deg=(0, 0, 0), scale=(1, 1, 1)):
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
        return self._finish(bm, part, mat, loc=loc, rot_deg=rot_deg, scale=scale)

    def icosa(self, part: str, mat: str, radius=0.55, subdivisions=1,
              loc=(0, 0, 0), rot_deg=(0, 0, 0), scale=(1, 1, 1), bevel=0.0):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=radius)
        return self._finish(bm, part, mat, loc=loc, rot_deg=rot_deg, scale=scale, bevel=bevel)

    def extrude_poly(self, part: str, mat: str, pts_2d: list, thickness=0.22,
                     loc=(0, 0, 0), rot_deg=(0, 0, 0), scale=(1, 1, 1),
                     bevel=0.025, center_ridge: float = 0.0):
        """Build a closed 3D faceted plate in XZ plane extruded along Y (thickness)."""
        bm = bmesh.new()
        half = thickness * 0.5
        if center_ridge > 0.0:
            # Faceted diamond-cross-section plate (front & back ridge vertices)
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

    def faceted_ring(self, part: str, mat: str, major_r=0.65, minor_r=0.10,
                     major_seg=10, minor_seg=6, arc_rad=TAU,
                     loc=(0, 0, 0), rot_deg=(0, 0, 0), scale=(1, 1, 1)):
        """Closed or open faceted polygonal ring in XZ plane."""
        bm = bmesh.new()
        closed = abs(arc_rad - TAU) < 1e-3
        steps = major_seg if closed else major_seg + 1
        rings = []
        for i in range(steps):
            theta = (arc_rad * i / major_seg) if not closed else (TAU * i / major_seg)
            ct, st = math.cos(theta), math.sin(theta)
            center = Vector((ct * major_r, 0.0, st * major_r))
            rad_dir = Vector((ct, 0.0, st))
            up_dir = Vector((0.0, 1.0, 0.0))
            ring = []
            for j in range(minor_seg):
                phi = TAU * j / minor_seg + math.pi / minor_seg
                p = center + rad_dir * (math.cos(phi) * minor_r) + up_dir * (math.sin(phi) * minor_r)
                ring.append(bm.verts.new(p))
            rings.append(ring)
        seg_count = major_seg if closed else major_seg
        for i in range(seg_count):
            r0 = rings[i]
            r1 = rings[(i + 1) % len(rings)]
            for j in range(minor_seg):
                jn = (j + 1) % minor_seg
                bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
        if not closed:
            bm.faces.new(list(reversed(rings[0])))
            bm.faces.new(rings[-1])
        return self._finish(bm, part, mat, loc=loc, rot_deg=rot_deg, scale=scale)


# ---------------------------------------------------------------------------
# 24 Icon & 3D Model Definitions
# ---------------------------------------------------------------------------

def build_will_shard(b: AssetBuilder):
    """紫金裂纹黑曜石晶簇: Obsidian hex spires with luminous amethyst-gold fractures."""
    # Obsidian base pedestal
    b.prism("base", "obsidian_honed", 0.56, 0.42, 0.28, sides=7, loc=(0, 0, -0.58), bevel=0.03)
    b.prism("gold_collar", "gold_kintsugi", 0.46, 0.44, 0.07, sides=7, loc=(0, 0, -0.42), bevel=0.015)
    # Central tall obsidian crystal spire with violet core poking through
    b.crystal_spire("core_main", "amethyst_crystal", 0.26, 1.56, sides=6,
                    loc=(0.0, 0.0, 0.06), rot_deg=(4, -6, 12))
    # Split obsidian armor plates wrapping the amethyst core
    b.crystal_spire("shell_l", "obsidian_honed", 0.22, 1.24, sides=5,
                    loc=(-0.22, -0.06, -0.06), rot_deg=(-8, -22, 8))
    b.crystal_spire("shell_r", "obsidian_honed", 0.21, 1.14, sides=5,
                    loc=(0.24, 0.04, -0.10), rot_deg=(10, 20, -14))
    # Secondary amethyst shards jutting out
    b.crystal_spire("shard_a", "amethyst_crystal", 0.16, 0.92, sides=6,
                    loc=(0.34, -0.16, -0.14), rot_deg=(-14, 34, 22))
    b.crystal_spire("shard_b", "amethyst_crystal", 0.14, 0.78, sides=6,
                    loc=(-0.34, 0.12, -0.22), rot_deg=(12, -36, -15))
    # Kintsugi gold lightning ribs hugging the main spire
    b.box("kintsugi_1", "kintsugi_glow", (0.055, 0.30, 0.86), loc=(0.04, -0.04, 0.02), rot_deg=(0, 12, 18), bevel=0.01)
    b.box("kintsugi_2", "kintsugi_glow", (0.05, 0.28, 0.58), loc=(-0.12, -0.08, -0.14), rot_deg=(0, -24, 10), bevel=0.01)
    # Floating tiny amethyst chip
    b.bipyramid("mote_top", "kintsugi_glow", 0.08, 0.08, 0.14, 0.12, sides=4, loc=(0.30, -0.10, 0.56), rot_deg=(15, 22, 0))


def build_reality_anchor(b: AssetBuilder):
    """现实锚点: Heavy faceted obsidian architectural anchor with bold kintsugi gold spine, collar & amber eye."""
    # Heavy vertical obsidian shank wrapped with bright gold kintsugi inlay spine
    b.box("shank", "obsidian_honed", (0.24, 0.18, 1.28), loc=(0, 0, 0.02), bevel=0.03)
    b.box("shank_gold", "gold_kintsugi", (0.11, 0.21, 1.16), loc=(0, -0.01, 0.02), bevel=0.015)
    # Top mooring ring (bold faceted gold ring)
    b.faceted_ring("ring", "gold_kintsugi", major_r=0.24, minor_r=0.068, major_seg=8, minor_seg=6,
                   loc=(0, 0, 0.74))
    # Heavy crossbar stock (obsidian with bright gold front rib & end caps)
    b.box("stock", "obsidian_matte", (0.88, 0.16, 0.18), loc=(0, 0, 0.40), bevel=0.025)
    b.box("stock_gold", "gold_kintsugi", (0.84, 0.19, 0.075), loc=(0, -0.01, 0.40), bevel=0.012)
    b.bipyramid("cap_l", "gold_kintsugi", 0.13, 0.13, 0.18, 0.08, sides=4, loc=(-0.48, 0, 0.40), rot_deg=(0, 90, 0))
    b.bipyramid("cap_r", "gold_kintsugi", 0.13, 0.13, 0.18, 0.08, sides=4, loc=(0.48, 0, 0.40), rot_deg=(0, -90, 0))
    # Curved faceted lower fluke arms (obsidian backing + gold inner ridge for 18px readability)
    fluke_l = [(-0.08, -0.60), (-0.44, -0.50), (-0.72, -0.18), (-0.76, 0.08), (-0.54, -0.06), (-0.34, -0.32), (-0.08, -0.36)]
    fluke_r = [(0.08, -0.36), (0.34, -0.32), (0.54, -0.06), (0.76, 0.08), (0.72, -0.18), (0.44, -0.50), (0.08, -0.60)]
    b.extrude_poly("fluke_l", "obsidian_honed", fluke_l, thickness=0.14, center_ridge=0.05, bevel=0.015)
    b.extrude_poly("fluke_r", "obsidian_honed", fluke_r, thickness=0.14, center_ridge=0.05, bevel=0.015)
    fluke_gold_l = [(-0.10, -0.52), (-0.40, -0.44), (-0.64, -0.16), (-0.58, -0.10), (-0.36, -0.35), (-0.10, -0.41)]
    fluke_gold_r = [(0.10, -0.41), (0.36, -0.35), (0.58, -0.10), (0.64, -0.16), (0.40, -0.44), (0.10, -0.52)]
    b.extrude_poly("fluke_gold_l", "gold_kintsugi", fluke_gold_l, thickness=0.20, bevel=0.01)
    b.extrude_poly("fluke_gold_r", "gold_kintsugi", fluke_gold_r, thickness=0.20, bevel=0.01)
    # Gold kintsugi tips on flukes and bottom crown spike
    b.bipyramid("tip_l", "kintsugi_glow", 0.14, 0.10, 0.26, 0.10, sides=4, loc=(-0.67, 0, 0.08), rot_deg=(0, -24, 0))
    b.bipyramid("tip_r", "kintsugi_glow", 0.14, 0.10, 0.26, 0.10, sides=4, loc=(0.67, 0, 0.08), rot_deg=(0, 24, 0))
    b.bipyramid("crown_bot", "gold_kintsugi", 0.18, 0.14, 0.10, 0.28, sides=4, loc=(0, 0, -0.60))
    # Central glowing amber-gold prism core locking the anchor
    b.box("collar", "gold_kintsugi", (0.36, 0.24, 0.36), loc=(0, 0, -0.04), rot_deg=(0, 45, 0), bevel=0.02)
    b.bipyramid("core", "amber_ember", 0.20, 0.20, 0.26, 0.26, sides=6, loc=(0, -0.08, -0.04), rot_deg=(90, 0, 0))


def build_mind_dust(b: AssetBuilder):
    """思绪尘/局内金币: Solid sculpted octagonal warm-gold crystalline coin with subtle obsidian groove & gem core."""
    # Bold solid octagonal burnished gold medallion body
    b.prism("outer_rim", "gold_kintsugi", 0.76, 0.76, 0.18, sides=8, rot_deg=(90, 0, 22.5), bevel=0.045)
    # Thin dark obsidian recessed inlay ring for sculptural coin relief
    b.faceted_ring("obsidian_groove", "obsidian_honed", major_r=0.58, minor_r=0.055, major_seg=8, minor_seg=6,
                   loc=(0, -0.06, 0), rot_deg=(0, 0, 22.5))
    # Radiant inner gold crystal coin face (fills center brightly even at 18px!)
    b.prism("inner_plate", "gold_coin_crystal", 0.52, 0.52, 0.20, sides=8, rot_deg=(90, 0, 22.5), bevel=0.025)
    # Central raised radiant cut golden-amber star diamond core
    b.bipyramid("gold_core", "kintsugi_glow", 0.34, 0.34, 0.26, 0.26, sides=4, rot_deg=(90, 0, 0))
    # Orbiting warm golden crystal dust motes around the coin
    motes = [
        ((-0.80, -0.08, 0.44), 0.10),
        ((0.78, -0.06, 0.50), 0.11),
        ((0.76, 0.04, -0.52), 0.09),
        ((-0.74, -0.04, -0.46), 0.08),
    ]
    for idx, (pos, r) in enumerate(motes):
        b.bipyramid(f"mote_{idx}", "kintsugi_glow", r, r, r * 1.45, r * 1.25, sides=4,
                    loc=pos, rot_deg=(20 * idx, 35 * idx, 15))


def build_reroll_die(b: AssetBuilder):
    """选牌骰: Platinum-silver faceted crystal icosahedron die with dark obsidian face pips & gold bevel."""
    # Main beveled icosahedron crystal body
    b.icosa("body", "platinum_brushed", radius=0.68, subdivisions=1, rot_deg=(18, 22, 12), bevel=0.03)
    # Inner glowing ice-platinum core peeking slightly
    b.icosa("inner_glow", "platinum_crystal", radius=0.58, subdivisions=1, rot_deg=(18, 22, 12))
    # Equatorial platinum-gold precision ring
    b.faceted_ring("band", "gold_kintsugi", major_r=0.74, minor_r=0.04, major_seg=12, minor_seg=6,
                   rot_deg=(28, -22, 0))
    # Crisp dark obsidian diamond pips on visible front faces
    pips = [
        (0.0, -0.60, 0.08),
        (-0.28, -0.52, -0.22),
        (0.28, -0.52, -0.22),
        (0.0, -0.44, 0.44),
        (0.46, -0.34, 0.18),
        (-0.46, -0.34, 0.18),
    ]
    for i, pos in enumerate(pips):
        b.bipyramid(f"pip_{i}", "obsidian_honed", 0.085, 0.085, 0.08, 0.08, sides=4, loc=pos)


def build_door_die(b: AssetBuilder):
    """门扉骰: Dark obsidian beveled die with bold luminous amethyst gateway arch & gold frame."""
    # Main dark obsidian beveled die facing hero 3/4 toward camera
    b.box("body", "obsidian_honed", (0.96, 0.96, 0.96), rot_deg=(0, 0, -10), bevel=0.14)
    # Gold corner brackets framing the front face
    b.box("gold_frame_l", "gold_kintsugi", (0.085, 0.10, 0.68), loc=(-0.29, -0.45, -0.02), rot_deg=(0, 0, -10), bevel=0.015)
    b.box("gold_frame_r", "gold_kintsugi", (0.085, 0.10, 0.68), loc=(0.25, -0.54, -0.02), rot_deg=(0, 0, -10), bevel=0.015)
    b.box("gold_lintel", "gold_kintsugi", (0.64, 0.10, 0.09), loc=(-0.02, -0.50, 0.34), rot_deg=(0, 0, -10), bevel=0.015)
    # Luminous amethyst-violet gateway arch inlaid cleanly on front face
    arch_pts = [
        (-0.22, -0.32), (-0.22, 0.08), (-0.14, 0.24), (0.0, 0.32),
        (0.14, 0.24), (0.22, 0.08), (0.22, -0.32),
    ]
    b.extrude_poly("portal_glow", "amethyst_crystal", arch_pts, thickness=0.08, center_ridge=0.05,
                   loc=(-0.02, -0.49, -0.02), rot_deg=(0, 0, -10), bevel=0.012)
    # Top face violet-gold diamond pip
    b.bipyramid("top_pip", "amethyst_crystal", 0.18, 0.18, 0.08, 0.04, sides=4, loc=(0.0, 0.0, 0.49), rot_deg=(0, 0, -10))
    # Right side face gold studs
    for z in (-0.18, 0.18):
        b.bipyramid(f"side_pip_{z}", "gold_kintsugi", 0.10, 0.06, 0.10, 0.10, sides=4, loc=(0.48, -0.08, z), rot_deg=(0, 0, -10))


def build_vitality_heart(b: AssetBuilder):
    """生命: Crimson ruby multi-faceted cut crystal heart in honed obsidian rib prongs."""
    heart_pts = [
        (0.0, -0.76),
        (-0.52, -0.22),
        (-0.68, 0.16),
        (-0.56, 0.54),
        (-0.26, 0.68),
        (0.0, 0.44),
        (0.26, 0.68),
        (0.56, 0.54),
        (0.68, 0.16),
        (0.52, -0.22),
    ]
    b.extrude_poly("ruby_heart", "crimson_crystal", heart_pts, thickness=0.20, center_ridge=0.22, bevel=0.025)
    # Honed obsidian protective rib claws gripping the lower heart
    claw_l = [(-0.08, -0.82), (-0.58, -0.28), (-0.72, 0.04), (-0.58, 0.02), (-0.44, -0.22), (-0.06, -0.62)]
    claw_r = [(0.06, -0.62), (0.44, -0.22), (0.58, 0.02), (0.72, 0.04), (0.58, -0.28), (0.08, -0.82)]
    b.extrude_poly("claw_l", "obsidian_honed", claw_l, thickness=0.30, bevel=0.018)
    b.extrude_poly("claw_r", "obsidian_honed", claw_r, thickness=0.30, bevel=0.018)
    # Small gold crown clasp at the heart cleft
    b.bipyramid("clasp", "gold_kintsugi", 0.13, 0.16, 0.20, 0.18, sides=4, loc=(0.0, 0.0, 0.46))


def build_shield_prism(b: AssetBuilder):
    """护盾: Deep sapphire hexagonal crystal kite-shield prism with brushed platinum bezel."""
    outer_pts = [
        (0.0, -0.82),
        (-0.56, -0.26),
        (-0.64, 0.44),
        (0.0, 0.78),
        (0.64, 0.44),
        (0.56, -0.26),
    ]
    inner_pts = [(x * 0.74, z * 0.74) for (x, z) in outer_pts]
    b.extrude_poly("bezel", "obsidian_honed", outer_pts, thickness=0.18, bevel=0.03)
    # Platinum trim ridge around perimeter
    rim_pts = [(x * 0.88, z * 0.88) for (x, z) in outer_pts]
    b.extrude_poly("rim", "platinum_brushed", rim_pts, thickness=0.21, bevel=0.02)
    # Faceted glowing sapphire crystal core
    b.extrude_poly("core", "sapphire_crystal", inner_pts, thickness=0.16, center_ridge=0.22,
                   loc=(0, -0.05, 0), bevel=0.015)
    # Central platinum diamond boss
    b.bipyramid("boss", "platinum_brushed", 0.14, 0.16, 0.24, 0.24, sides=4, loc=(0, -0.22, 0.04))


def build_dash_wing(b: AssetBuilder):
    """冲刺充能: Warm amber stepped crystalline swept wing blades with obsidian spine."""
    # Obsidian aerodynamic spine bar
    spine = [(-0.74, -0.34), (-0.56, -0.44), (0.68, 0.42), (0.58, 0.56)]
    b.extrude_poly("spine", "obsidian_honed", spine, thickness=0.16, bevel=0.02)
    # 4 tiered swept amber-gold crystal feathers
    feathers = [
        # (offset_x, offset_z, length, width, rot_y)
        (0.18, 0.36, 0.88, 0.20, 26),
        (0.06, 0.10, 0.96, 0.19, 20),
        (-0.08, -0.16, 0.84, 0.18, 14),
        (-0.26, -0.40, 0.64, 0.16, 8),
    ]
    for i, (ox, oz, ln, wd, ang) in enumerate(feathers):
        pts = [
            (-ln * 0.5, -wd * 0.35),
            (ln * 0.25, -wd * 0.5),
            (ln * 0.56, 0.0),
            (ln * 0.20, wd * 0.5),
            (-ln * 0.48, wd * 0.30),
        ]
        mat = "amber_ember" if i % 2 == 0 else "gold_coin_crystal"
        b.extrude_poly(f"feather_{i}", mat, pts, thickness=0.08, center_ridge=0.07,
                       loc=(ox, -0.02 * i, oz), rot_deg=(0, -ang, 0), bevel=0.01)
    # Gold speed-chevron clasp at wing root
    b.bipyramid("clasp", "gold_kintsugi", 0.16, 0.14, 0.26, 0.22, sides=4, loc=(-0.56, -0.04, -0.26), rot_deg=(0, 35, 0))


# ---- Crown Dual-Mirror 16 Talent Icons (R1..R8, Side A Platinum vs Side B Amber-Violet) ----

def build_mirror_first_edge(b: AssetBuilder):
    """R1-A 无瑕锋芒: Twin interlocking platinum-silver faceted crystal daggers over obsidian diamond."""
    # Obsidian backing diamond
    b.bipyramid("crest", "obsidian_honed", 0.54, 0.14, 0.62, 0.62, sides=4)
    # Twin crossed razor platinum-crystal blades
    blade_pts = [(0.0, 0.84), (0.16, 0.34), (0.11, -0.56), (0.0, -0.72), (-0.11, -0.56), (-0.16, 0.34)]
    b.extrude_poly("blade_l", "platinum_crystal", blade_pts, thickness=0.07, center_ridge=0.08,
                   loc=(-0.10, -0.10, 0.02), rot_deg=(0, -28, 0), bevel=0.008)
    b.extrude_poly("blade_r", "platinum_brushed", blade_pts, thickness=0.07, center_ridge=0.08,
                   loc=(0.10, -0.16, 0.02), rot_deg=(0, 28, 0), bevel=0.008)
    # Central platinum diamond lock
    b.bipyramid("lock", "platinum_brushed", 0.20, 0.16, 0.26, 0.26, sides=4, loc=(0, -0.20, -0.08))


def build_mirror_scar_resonance(b: AssetBuilder):
    """R1-B 伤痕共振: Fractured crimson-ruby heart split by radiant molten kintsugi gold lightning."""
    # Left fractured half of ruby heart
    half_l = [(-0.04, -0.74), (-0.54, -0.22), (-0.68, 0.18), (-0.56, 0.54), (-0.26, 0.66), (-0.06, 0.42), (-0.14, 0.06), (-0.02, -0.28)]
    half_r = [(0.06, -0.72), (0.10, -0.26), (-0.02, 0.08), (0.10, 0.42), (0.28, 0.66), (0.58, 0.54), (0.70, 0.18), (0.56, -0.22)]
    b.extrude_poly("heart_l", "crimson_crystal", half_l, thickness=0.18, center_ridge=0.16,
                   loc=(-0.05, 0.0, 0.02), rot_deg=(0, -5, 0), bevel=0.015)
    b.extrude_poly("heart_r", "crimson_crystal", half_r, thickness=0.18, center_ridge=0.16,
                   loc=(0.06, 0.0, -0.02), rot_deg=(0, 5, 0), bevel=0.015)
    # Molten kintsugi gold crack bolt bridging the fracture
    crack = [(-0.08, 0.54), (0.12, 0.12), (-0.04, 0.06), (0.14, -0.34), (-0.06, -0.78),
             (-0.14, -0.34), (0.04, -0.26), (-0.16, 0.14), (0.04, 0.20)]
    b.extrude_poly("kintsugi_scar", "kintsugi_glow", crack, thickness=0.28, bevel=0.012)
    # Orbiting violet-amber resonance shards
    b.crystal_spire("res_l", "amethyst_crystal", 0.11, 0.44, sides=5, loc=(-0.66, -0.10, -0.34), rot_deg=(12, -32, 0))
    b.crystal_spire("res_r", "amber_ember", 0.11, 0.46, sides=5, loc=(0.68, -0.10, 0.34), rot_deg=(-12, 34, 0))


def build_mirror_resolve(b: AssetBuilder):
    """R2-A 坚韧心智: Towering hexagonal platinum-obsidian citadel pillar with cool sapphire core."""
    b.prism("base", "obsidian_honed", 0.64, 0.52, 0.24, sides=6, loc=(0, 0, -0.58), bevel=0.03)
    b.prism("mid", "platinum_dark", 0.46, 0.42, 0.72, sides=6, loc=(0, 0, -0.08), bevel=0.03)
    # Four corner platinum buttress fins
    for i in range(4):
        ang = 45 + i * 90
        rad = math.radians(ang)
        b.box(f"fin_{i}", "platinum_brushed", (0.14, 0.26, 0.92),
              loc=(math.cos(rad) * 0.44, math.sin(rad) * 0.44, -0.04), rot_deg=(0, 0, ang), bevel=0.018)
    # Crowned faceted bastion spire cap
    b.prism("cap", "platinum_brushed", 0.52, 0.34, 0.28, sides=6, loc=(0, 0, 0.42), bevel=0.025)
    b.bipyramid("gem", "sapphire_crystal", 0.24, 0.24, 0.44, 0.26, sides=6, loc=(0, -0.12, 0.54))


def build_mirror_breathing_mend(b: AssetBuilder):
    """R2-B 呼吸愈合: Obsidian-and-gold mended chalice with glowing emerald-amber lotus crystal."""
    # Obsidian chalice foot & stem with kintsugi gold bands
    b.prism("foot", "obsidian_honed", 0.44, 0.22, 0.20, sides=8, loc=(0, 0, -0.62), bevel=0.02)
    b.prism("stem", "gold_kintsugi", 0.14, 0.18, 0.30, sides=6, loc=(0, 0, -0.38), bevel=0.015)
    # Faceted chalice bowl (obsidian outside, gold rim)
    b.prism("bowl", "obsidian_honed", 0.24, 0.62, 0.44, sides=8, loc=(0, 0, -0.04), bevel=0.03)
    b.faceted_ring("lip", "gold_kintsugi", major_r=0.58, minor_r=0.06, major_seg=8, minor_seg=6,
                   loc=(0, 0, 0.18), rot_deg=(90, 0, 0))
    # Blooming emerald-jade healing crystal petals rising from the cup
    b.crystal_spire("petal_c", "emerald_jade", 0.20, 0.78, sides=6, loc=(0, 0, 0.42))
    for i in range(4):
        ang = i * 90 + 45
        rad = math.radians(ang)
        b.crystal_spire(f"petal_{i}", "emerald_jade" if i % 2 == 0 else "amber_ember",
                        0.14, 0.58, sides=5,
                        loc=(math.cos(rad) * 0.28, math.sin(rad) * 0.28, 0.34),
                        rot_deg=(-math.sin(rad) * 28, math.cos(rad) * 28, ang))
    # Floating golden breath motes
    b.bipyramid("mote1", "kintsugi_glow", 0.08, 0.08, 0.14, 0.12, sides=4, loc=(-0.44, -0.12, 0.62))
    b.bipyramid("mote2", "kintsugi_glow", 0.07, 0.07, 0.12, 0.10, sides=4, loc=(0.46, -0.08, 0.52))


def build_mirror_defiance(b: AssetBuilder):
    """R3-A 不屈意志: Shattered obsidian-platinum tower shield reforged with gleaming braces & diamond core."""
    left_plate = [(-0.08, -0.78), (-0.56, -0.34), (-0.62, 0.48), (-0.08, 0.74), (-0.06, 0.10)]
    right_plate = [(0.08, 0.74), (0.62, 0.48), (0.56, -0.34), (0.08, -0.78), (0.06, 0.10)]
    b.extrude_poly("plate_l", "obsidian_honed", left_plate, thickness=0.18, center_ridge=0.06,
                   loc=(-0.05, 0, 0.02), rot_deg=(0, -4, 0), bevel=0.02)
    b.extrude_poly("plate_r", "obsidian_honed", right_plate, thickness=0.18, center_ridge=0.06,
                   loc=(0.05, 0, -0.02), rot_deg=(0, 4, 0), bevel=0.02)
    # Three heavy forged platinum-silver stapling braces holding the split halves
    for z in (-0.34, 0.04, 0.40):
        b.box(f"brace_{z}", "platinum_brushed", (0.54, 0.28, 0.11), loc=(0, -0.02, z), bevel=0.015)
    # Unbroken radiant ice-platinum diamond core in the center
    b.bipyramid("core", "platinum_crystal", 0.26, 0.20, 0.42, 0.42, sides=4, loc=(0, -0.16, 0.04))


def build_mirror_stubborn_ember(b: AssetBuilder):
    """R3-B 倔强余息: Glowing ember-orange phoenix crystal burning inside a cracked obsidian lantern cage."""
    # Top & bottom octagonal obsidian lantern caps with gold rings
    b.prism("bot_cap", "obsidian_honed", 0.50, 0.38, 0.22, sides=6, loc=(0, 0, -0.62), bevel=0.025)
    b.prism("top_cap", "obsidian_honed", 0.36, 0.52, 0.22, sides=6, loc=(0, 0, 0.56), bevel=0.025)
    b.bipyramid("finial", "gold_kintsugi", 0.14, 0.14, 0.24, 0.08, sides=4, loc=(0, 0, 0.78))
    # 4 obsidian cage ribs framing the inner flame
    for i in range(4):
        ang = 45 + i * 90
        rad = math.radians(ang)
        b.box(f"rib_{i}", "obsidian_matte", (0.09, 0.09, 1.06),
              loc=(math.cos(rad) * 0.42, math.sin(rad) * 0.42, -0.02), rot_deg=(0, 0, ang), bevel=0.015)
    # Intense multi-spire glowing ember flame crystal core
    b.crystal_spire("ember_main", "amber_ember", 0.28, 0.92, sides=6, loc=(0, 0, 0.02))
    b.crystal_spire("ember_l", "crimson_crystal", 0.16, 0.62, sides=5, loc=(-0.18, -0.06, -0.08), rot_deg=(0, -18, 0))
    b.crystal_spire("ember_r", "kintsugi_glow", 0.15, 0.58, sides=5, loc=(0.18, -0.06, -0.06), rot_deg=(0, 20, 0))
    # Cracked violet-gold kintsugi halo ring
    b.faceted_ring("halo", "violet_metal", major_r=0.58, minor_r=0.045, major_seg=8, minor_seg=6,
                   loc=(0, 0, -0.02), rot_deg=(78, 12, 0))


def build_mirror_reflex(b: AssetBuilder):
    """R4-A 突触反射: Sharp jagged cool-platinum & cyan crystal lightning bolt piercing obsidian chevron."""
    # Backing obsidian speed chevron ring
    b.faceted_ring("ring", "obsidian_honed", major_r=0.64, minor_r=0.09, major_seg=8, minor_seg=6,
                   loc=(0, 0.12, 0), rot_deg=(0, 0, 22.5))
    # Sharp crystal lightning bolt
    bolt = [
        (0.14, 0.84), (-0.42, 0.06), (-0.06, 0.06), (-0.28, -0.84),
        (0.42, -0.04), (0.06, -0.04), (0.34, 0.84),
    ]
    b.extrude_poly("bolt_core", "cyan_arc", bolt, thickness=0.14, center_ridge=0.12, loc=(0, -0.06, 0), bevel=0.01)
    # Platinum trim accent darts flanking the bolt
    b.crystal_spire("dart_l", "platinum_brushed", 0.08, 0.42, sides=4, loc=(-0.56, -0.04, 0.42), rot_deg=(0, -45, 0))
    b.crystal_spire("dart_r", "platinum_brushed", 0.08, 0.42, sides=4, loc=(0.56, -0.04, -0.42), rot_deg=(0, 135, 0))


def build_mirror_unbalanced_counter(b: AssetBuilder):
    """R4-B 失衡反击: Tilted violet-amber crystal hourglass & crescent graze-parry blade with gold sparks."""
    tilt = math.radians(22.0)
    st, ct = math.sin(tilt), math.cos(tilt)
    # Tilted obsidian-violet hourglass aligned cleanly on its tilted axis
    b.prism("hg_top", "amethyst_crystal", 0.05, 0.34, 0.42, sides=6,
            loc=(-st * 0.22, 0.04, ct * 0.22), rot_deg=(0, -22, 0), bevel=0.015)
    b.prism("hg_bot", "amber_ember", 0.34, 0.05, 0.42, sides=6,
            loc=(st * 0.22, 0.04, -ct * 0.22), rot_deg=(0, -22, 0), bevel=0.015)
    b.prism("cap_t", "obsidian_honed", 0.42, 0.42, 0.10, sides=6,
            loc=(-st * 0.46, 0.04, ct * 0.46), rot_deg=(0, -22, 0), bevel=0.02)
    b.prism("cap_b", "obsidian_honed", 0.42, 0.42, 0.10, sides=6,
            loc=(st * 0.46, 0.04, -ct * 0.46), rot_deg=(0, -22, 0), bevel=0.02)
    b.faceted_ring("waist", "gold_kintsugi", major_r=0.14, minor_r=0.04, major_seg=8, minor_seg=6,
                   loc=(0, 0.04, 0), rot_deg=(90, -22, 0))
    # Sweeping golden counter-slash crescent arc wrapping front
    b.faceted_ring("slash", "kintsugi_glow", major_r=0.66, minor_r=0.075, major_seg=12, minor_seg=4,
                   arc_rad=math.radians(220), loc=(0, -0.14, 0), rot_deg=(0, 20, 0))
    # Impact spark diamonds
    b.bipyramid("spark_1", "amber_ember", 0.12, 0.12, 0.24, 0.18, sides=4, loc=(0.56, -0.18, 0.32), rot_deg=(0, 38, 0))
    b.bipyramid("spark_2", "kintsugi_glow", 0.10, 0.10, 0.18, 0.14, sides=4, loc=(-0.58, -0.16, -0.26), rot_deg=(0, -35, 0))


def build_mirror_focus(b: AssetBuilder):
    """R5-A 专注校准: Precision platinum-silver astrolabe reticle focusing on an ice-crystal bullseye."""
    b.faceted_ring("outer", "obsidian_honed", major_r=0.72, minor_r=0.085, major_seg=12, minor_seg=6)
    b.faceted_ring("inner", "platinum_brushed", major_r=0.48, minor_r=0.055, major_seg=8, minor_seg=6, loc=(0, -0.05, 0))
    # 4 precision crosshair needles pointing inward
    for ang in (0, 90, 180, 270):
        rad = math.radians(ang)
        b.box(f"cross_{ang}", "platinum_brushed", (0.36, 0.09, 0.08),
              loc=(math.cos(rad) * 0.56, -0.06, math.sin(rad) * 0.56), rot_deg=(0, -ang, 0), bevel=0.01)
    # Brilliant ice-platinum faceted diamond bullseye
    b.bipyramid("lens", "platinum_crystal", 0.26, 0.22, 0.26, 0.26, sides=8, loc=(0, -0.10, 0), rot_deg=(90, 0, 0))


def build_mirror_emotion_confluence(b: AssetBuilder):
    """R5-B 情绪交融: Four Sin-colored faceted crystal shards spiraling into a fused amber-gold core."""
    # Central fused golden-amber crystal nucleus
    b.icosa("nucleus", "kintsugi_glow", radius=0.28, subdivisions=1)
    b.faceted_ring("orbit", "obsidian_honed", major_r=0.56, minor_r=0.055, major_seg=12, minor_seg=6,
                   rot_deg=(24, 18, 0))
    # 4 Sin shards: Sloth (gold), Fear (amethyst), Wrath (crimson), Sorrow (sapphire)
    sins = [
        ("sloth", "gold_coin_crystal", (0.0, -0.06, 0.56), (0, 0, 0)),
        ("fear", "amethyst_crystal", (0.56, -0.04, 0.0), (0, -90, 0)),
        ("wrath", "crimson_crystal", (0.0, -0.06, -0.56), (0, 180, 0)),
        ("sorrow", "sapphire_crystal", (-0.56, -0.04, 0.0), (0, 90, 0)),
    ]
    for sname, smat, pos, rot in sins:
        b.crystal_spire(f"sin_{sname}", smat, 0.18, 0.64, sides=5, loc=pos, rot_deg=rot)


def build_mirror_order_ration(b: AssetBuilder):
    """R6-A 秩序配给: Neat tiered stack of beveled gold & platinum crystalline coins on an obsidian tray."""
    # Sharp obsidian pedestal tray
    b.prism("tray", "obsidian_honed", 0.78, 0.72, 0.14, sides=8, loc=(0, 0, -0.52), rot_deg=(0, 0, 22.5), bevel=0.025)
    # Left tall stack of 4 golden-platinum octagonal coins
    for i in range(4):
        mat = "gold_coin_crystal" if i % 2 == 0 else "platinum_brushed"
        b.prism(f"coin_l_{i}", mat, 0.34, 0.34, 0.12, sides=8,
                loc=(-0.24, 0.04, -0.36 + i * 0.16), rot_deg=(0, 0, 15 * i), bevel=0.02)
    # Right lower stack of 2 coins + standing hero coin in front
    for i in range(2):
        b.prism(f"coin_r_{i}", "gold_kintsugi", 0.32, 0.32, 0.12, sides=8,
                loc=(0.30, 0.12, -0.36 + i * 0.16), bevel=0.02)
    # Standing radiant hero coin leaning in front
    b.prism("hero_coin", "gold_coin_crystal", 0.38, 0.38, 0.11, sides=8,
            loc=(0.18, -0.26, -0.06), rot_deg=(78, 12, -22), bevel=0.025)
    b.bipyramid("hero_gem", "platinum_crystal", 0.16, 0.14, 0.12, 0.12, sides=6,
                loc=(0.15, -0.33, -0.04), rot_deg=(78, 12, -22))


def build_mirror_renunciation(b: AssetBuilder):
    """R6-B 断舍离: Cloven obsidian boon tablet splitting apart to reveal a ruby heart & gold coin."""
    # Left & right cloven obsidian card halves angled apart
    b.box("card_l", "obsidian_honed", (0.42, 0.11, 1.06), loc=(-0.44, 0.10, -0.04), rot_deg=(0, -18, 12), bevel=0.025)
    b.box("card_r", "obsidian_honed", (0.42, 0.11, 1.06), loc=(0.44, 0.10, -0.04), rot_deg=(0, 18, -12), bevel=0.025)
    # Violet-gold fracture trim on inner split edges
    b.box("seam_l", "violet_metal", (0.06, 0.13, 0.98), loc=(-0.22, 0.08, -0.04), rot_deg=(0, -18, 12), bevel=0.01)
    b.box("seam_r", "violet_metal", (0.06, 0.13, 0.98), loc=(0.22, 0.08, -0.04), rot_deg=(0, 18, -12), bevel=0.01)
    # Emerging crimson vitality crystal heart (upper center)
    heart_pts = [
        (0.0, -0.36), (-0.28, -0.08), (-0.34, 0.12), (-0.24, 0.32),
        (-0.10, 0.34), (0.0, 0.20), (0.10, 0.34), (0.24, 0.32), (0.34, 0.12), (0.28, -0.08),
    ]
    b.extrude_poly("heart", "crimson_crystal", heart_pts, thickness=0.14, center_ridge=0.12,
                   loc=(-0.06, -0.14, 0.28), bevel=0.015)
    # Emerging golden mind-dust crystal coin (lower center)
    b.prism("coin", "gold_coin_crystal", 0.30, 0.30, 0.11, sides=8,
            loc=(0.12, -0.18, -0.30), rot_deg=(84, -8, 12), bevel=0.02)


def build_mirror_edict_selection(b: AssetBuilder):
    """R7-A 律令精选: Radiant platinum-silver royal crown cradling a star-cut diamond crest."""
    # Crown obsidian-platinum base band
    b.prism("band", "obsidian_honed", 0.56, 0.62, 0.24, sides=8, loc=(0, 0, -0.44), bevel=0.025)
    b.faceted_ring("band_trim", "platinum_brushed", major_r=0.60, minor_r=0.055, major_seg=8, minor_seg=6,
                   loc=(0, 0, -0.34), rot_deg=(90, 0, 0))
    # 5 towering platinum crown spires
    spire_specs = [
        (0.0, -0.16, 0.16, 0.16, 0.88, (0, 0, 0)),
        (-0.42, -0.06, 0.08, 0.13, 0.72, (0, -18, 0)),
        (0.42, -0.06, 0.08, 0.13, 0.72, (0, 18, 0)),
        (-0.56, 0.14, -0.02, 0.11, 0.56, (0, -30, 0)),
        (0.56, 0.14, -0.02, 0.11, 0.56, (0, 30, 0)),
    ]
    for idx, (x, y, z, r, h, rot) in enumerate(spire_specs):
        b.crystal_spire(f"prong_{idx}", "platinum_brushed", r, h, sides=4, loc=(x, y, z), rot_deg=rot)
    # Floating star-cut sapphire-platinum crown jewel above the center
    b.bipyramid("star_jewel", "platinum_crystal", 0.26, 0.26, 0.38, 0.38, sides=8, loc=(0, -0.06, 0.44))
    b.bipyramid("inner_star", "sapphire_crystal", 0.16, 0.16, 0.22, 0.22, sides=4, loc=(0, -0.22, -0.34))


def build_mirror_twin_resonance(b: AssetBuilder):
    """R7-B 双生共鸣: Two interlocking tilted faceted crystal rings (gold & amethyst) orbiting twin core."""
    b.faceted_ring("ring_gold", "gold_kintsugi", major_r=0.62, minor_r=0.085, major_seg=10, minor_seg=6,
                   loc=(-0.16, 0, 0.06), rot_deg=(28, 34, 15))
    b.faceted_ring("ring_violet", "amethyst_crystal", major_r=0.62, minor_r=0.085, major_seg=10, minor_seg=6,
                   loc=(0.16, 0, -0.06), rot_deg=(-28, -34, -15))
    # Twin fused crystal cores at the nexus
    b.bipyramid("core_a", "amber_ember", 0.20, 0.20, 0.34, 0.34, sides=6, loc=(-0.12, -0.06, 0.08), rot_deg=(12, -16, 0))
    b.bipyramid("core_b", "amethyst_crystal", 0.20, 0.20, 0.34, 0.34, sides=6, loc=(0.12, -0.08, -0.08), rot_deg=(-12, 16, 0))


def build_mirror_reroll(b: AssetBuilder):
    """R8-A 重构决意: Tilted platinum crystal die encircled by a twin cool-cyan refresh orbital ring."""
    # Central platinum crystal die
    b.icosa("die", "platinum_brushed", radius=0.45, subdivisions=1, rot_deg=(18, 22, 14), bevel=0.025)
    for i, pos in enumerate([(0, -0.40, 0.06), (-0.21, -0.33, -0.15), (0.21, -0.33, -0.15), (0, -0.31, 0.30)]):
        b.bipyramid(f"pip_{i}", "obsidian_honed", 0.065, 0.065, 0.06, 0.06, sides=4, loc=pos)
    # Twin crisp semicircular refresh orbital arcs framing the die in XZ plane
    b.faceted_ring("arc_top", "cyan_arc", major_r=0.72, minor_r=0.07, major_seg=10, minor_seg=4,
                   arc_rad=math.radians(140), rot_deg=(0, 20, 0))
    b.faceted_ring("arc_bot", "platinum_crystal", major_r=0.72, minor_r=0.07, major_seg=10, minor_seg=4,
                   arc_rad=math.radians(140), rot_deg=(0, 200, 0))
    # Crisp triangular arrowheads attached right at the arc ends
    b.bipyramid("arrow_1", "platinum_brushed", 0.15, 0.10, 0.28, 0.08, sides=4, loc=(-0.67, -0.02, 0.25), rot_deg=(0, 155, 0))
    b.bipyramid("arrow_2", "cyan_arc", 0.15, 0.10, 0.28, 0.08, sides=4, loc=(0.67, -0.02, -0.25), rot_deg=(0, -25, 0))


def build_mirror_reroute_authority(b: AssetBuilder):
    """R8-B 改道权柄: Obsidian-and-gold twin portal gateway with glowing amethyst crystal compass needle."""
    # Obsidian monumental gateway arch
    b.box("pillar_l", "obsidian_honed", (0.22, 0.22, 1.18), loc=(-0.48, 0.06, -0.06), bevel=0.03)
    b.box("pillar_r", "obsidian_honed", (0.22, 0.22, 1.18), loc=(0.48, 0.06, -0.06), bevel=0.03)
    b.box("lintel", "obsidian_honed", (1.28, 0.26, 0.24), loc=(0.0, 0.06, 0.56), bevel=0.035)
    b.box("sill", "obsidian_matte", (1.30, 0.28, 0.16), loc=(0.0, 0.06, -0.66), bevel=0.025)
    # Gold kintsugi arch trim strips
    b.box("trim_top", "gold_kintsugi", (1.16, 0.29, 0.07), loc=(0.0, 0.06, 0.44), bevel=0.01)
    # Glowing amethyst inner portal veil
    b.box("veil", "amethyst_crystal", (0.72, 0.07, 0.98), loc=(0.0, 0.12, -0.08), bevel=0.015)
    # Bold tilted gold-and-amber compass/reroute diamond needle pivoting across the gateway
    b.bipyramid("needle_n", "kintsugi_glow", 0.15, 0.12, 0.56, 0.12, sides=4,
                loc=(0.08, -0.22, 0.06), rot_deg=(0, -34, 0))
    b.bipyramid("needle_s", "amber_ember", 0.15, 0.12, 0.12, 0.56, sides=4,
                loc=(-0.08, -0.22, -0.06), rot_deg=(0, -34, 0))
    b.faceted_ring("pivot", "gold_kintsugi", major_r=0.22, minor_r=0.045, major_seg=8, minor_seg=6,
                   loc=(0.0, -0.24, 0.0))


# Registry: (id, builder_fn, lighting_mood)
# lighting_mood: "currency", "side_a" (cool platinum rim), "side_b" (warm amber-violet rim)
ASSET_REGISTRY = [
    # 8 Core currency & attribute icons
    ("will_shard", build_will_shard, "side_b"),
    ("reality_anchor", build_reality_anchor, "currency"),
    ("mind_dust", build_mind_dust, "currency"),
    ("reroll_die", build_reroll_die, "side_a"),
    ("door_die", build_door_die, "side_b"),
    ("vitality_heart", build_vitality_heart, "currency"),
    ("shield_prism", build_shield_prism, "side_a"),
    ("dash_wing", build_dash_wing, "currency"),
    # 16 Crown Dual-Mirror talent icons (R1..R8, A + B)
    ("mirror_first_edge", build_mirror_first_edge, "side_a"),
    ("mirror_scar_resonance", build_mirror_scar_resonance, "side_b"),
    ("mirror_resolve", build_mirror_resolve, "side_a"),
    ("mirror_breathing_mend", build_mirror_breathing_mend, "side_b"),
    ("mirror_defiance", build_mirror_defiance, "side_a"),
    ("mirror_stubborn_ember", build_mirror_stubborn_ember, "side_b"),
    ("mirror_reflex", build_mirror_reflex, "side_a"),
    ("mirror_unbalanced_counter", build_mirror_unbalanced_counter, "side_b"),
    ("mirror_focus", build_mirror_focus, "side_a"),
    ("mirror_emotion_confluence", build_mirror_emotion_confluence, "side_b"),
    ("mirror_order_ration", build_mirror_order_ration, "side_a"),
    ("mirror_renunciation", build_mirror_renunciation, "side_b"),
    ("mirror_edict_selection", build_mirror_edict_selection, "side_a"),
    ("mirror_twin_resonance", build_mirror_twin_resonance, "side_b"),
    ("mirror_reroll", build_mirror_reroll, "side_a"),
    ("mirror_reroute_authority", build_mirror_reroute_authority, "side_b"),
]


# ---------------------------------------------------------------------------
# Studio scene setup (Cycles + AgX + Reflection Softbox World + 4-point rig)
# ---------------------------------------------------------------------------

def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def setup_render_engine(size: int, samples: int):
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = samples
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = 0.02
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 8
    scene.cycles.diffuse_bounces = 3
    scene.cycles.glossy_bounces = 5
    scene.cycles.transmission_bounces = 6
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
        try:
            scene.view_settings.look = 'AgX - Punchy'
        except Exception:
            pass
    scene.view_settings.exposure = -0.18


def setup_studio_world():
    """Procedural studio HDRI reflection bands for crisp metallic & obsidian facets."""
    world = bpy.data.worlds.new("CrystalStudioWorld")
    bpy.context.scene.world = world
    nt = world.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputWorld")
    mix = nt.nodes.new("ShaderNodeMixShader")
    lp = nt.nodes.new("ShaderNodeLightPath")
    bg_cam = nt.nodes.new("ShaderNodeBackground")
    bg_cam.inputs["Color"].default_value = (0.0, 0.0, 0.0, 1.0)
    bg_cam.inputs["Strength"].default_value = 0.0

    bg_refl = nt.nodes.new("ShaderNodeBackground")
    bg_refl.inputs["Strength"].default_value = 1.15

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    elems = ramp.color_ramp.elements
    elems[0].position = 0.0
    elems[0].color = (0.02, 0.03, 0.06, 1.0)
    elems[1].position = 0.45
    elems[1].color = (0.06, 0.08, 0.14, 1.0)
    e2 = ramp.color_ramp.elements.new(0.68)
    e2.color = (0.65, 0.72, 0.88, 1.0)
    e3 = ramp.color_ramp.elements.new(0.88)
    e3.color = (1.0, 0.90, 0.72, 1.0)

    map_range = nt.nodes.new("ShaderNodeMapRange")
    map_range.inputs["From Min"].default_value = -1.0
    map_range.inputs["From Max"].default_value = 1.0

    nt.links.new(tex_coord.outputs["Generated"], sep.inputs["Vector"])
    nt.links.new(sep.outputs["Z"], map_range.inputs["Value"])
    nt.links.new(map_range.outputs["Result"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg_refl.inputs["Color"])

    nt.links.new(lp.outputs["Is Camera Ray"], mix.inputs["Fac"])
    nt.links.new(bg_refl.outputs["Background"], mix.inputs[1])
    nt.links.new(bg_cam.outputs["Background"], mix.inputs[2])
    nt.links.new(mix.outputs["Shader"], out.inputs["Surface"])


def add_area_light(name: str, loc, target, energy: float, color, size: float):
    data = bpy.data.lights.new(name=name, type='AREA')
    data.energy = energy
    data.color = color
    data.shape = 'RECTANGLE'
    data.size = size
    data.size_y = size * 0.75
    obj = bpy.data.objects.new(name=name, object_data=data)
    bpy.context.scene.collection.objects.link(obj)
    obj.location = Vector(loc)
    direction = Vector(target) - obj.location
    obj.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    return obj


def setup_studio_lights(mood: str) -> list:
    lights = []
    # Warm ivory key light (top-front-right)
    lights.append(add_area_light("Key", (2.6, -3.2, 2.4), (0, 0, 0), 210.0, (1.0, 0.94, 0.86), 2.4))
    # Cool slate-blue fill light (front-left)
    lights.append(add_area_light("Fill", (-3.0, -2.4, 0.8), (0, 0, 0), 95.0, (0.64, 0.80, 1.0), 2.8))
    # Crisp top-back rim light to outline dark obsidian edges cleanly on dark UI
    rim_col = (0.86, 0.93, 1.0) if mood == "side_a" else ((1.0, 0.82, 0.54) if mood == "currency" else (0.92, 0.68, 1.0))
    lights.append(add_area_light("RimTop", (-0.6, 2.8, 2.6), (0, 0, 0), 240.0, rim_col, 2.6))
    # Secondary bottom-side kicker for metallic chamfer sparkle
    kick_col = (0.68, 0.86, 1.0) if mood == "side_a" else (1.0, 0.70, 0.36)
    lights.append(add_area_light("RimKick", (2.4, 1.6, -1.6), (0, 0, 0), 120.0, kick_col, 2.0))
    return lights


def setup_camera() -> bpy.types.Object:
    cam_data = bpy.data.cameras.new("StudioCam")
    cam_data.type = 'PERSP'
    cam_data.lens = 68.0
    cam_data.sensor_width = 36.0
    cam_obj = bpy.data.objects.new("StudioCam", cam_data)
    bpy.context.scene.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj
    return cam_obj


def normalize_and_frame(objs: list, cam_obj: bpy.types.Object):
    """Center model at origin, normalize to radius 0.9, and auto-frame camera tightly."""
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
    scale_factor = 1.60 / max_dim

    for obj in objs:
        obj.location = (obj.location - center) * scale_factor
        obj.scale = obj.scale * scale_factor

    bpy.context.view_layer.update()
    # Recompute exact vertex cloud in world space for tight icon framing
    verts_world = []
    for obj in objs:
        mw = obj.matrix_world
        for v in obj.data.vertices:
            verts_world.append(mw @ v.co)

    # Heroic 3/4 isometric-like icon view (slight yaw & elevation)
    yaw = math.radians(-18.0)
    elev = math.radians(15.0)
    cam_dir = Vector((
        math.sin(yaw) * math.cos(elev),
        -math.cos(yaw) * math.cos(elev),
        math.sin(elev),
    )).normalized()

    cam_obj.location = cam_dir * 4.5
    cam_obj.rotation_euler = (-cam_dir).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.view_layer.update()

    # Exact camera-space projection to fit ~83% of square viewport
    cam_inv = cam_obj.matrix_world.inverted()
    fov_half = math.atan((cam_obj.data.sensor_width * 0.5) / cam_obj.data.lens)
    tan_half = math.tan(fov_half)
    fill_target = 0.83

    min_cx = min((cam_inv @ p).x for p in verts_world)
    max_cx = max((cam_inv @ p).x for p in verts_world)
    min_cy = min((cam_inv @ p).y for p in verts_world)
    max_cy = max((cam_inv @ p).y for p in verts_world)

    # Shift camera look target slightly to center visual silhouette in screen XY
    cam_right = cam_obj.matrix_world.to_3x3() @ Vector((1, 0, 0))
    cam_up = cam_obj.matrix_world.to_3x3() @ Vector((0, 1, 0))
    target_shift = cam_right * ((min_cx + max_cx) * 0.5) + cam_up * ((min_cy + max_cy) * 0.5)

    # Compute tight distance required so every vertex stays inside fill_target
    required_d = 1.5
    for p in verts_world:
        rel = p - target_shift
        # Coordinates relative to target along camera axes
        px = rel.dot(cam_right)
        py = rel.dot(cam_up)
        pz = rel.dot(cam_dir)  # closer to camera is positive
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
    parser = argparse.ArgumentParser(description="Generate 3D crystal GLBs and studio-rendered 2D PNG icons.")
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
    wanted = {x.strip() for x in args.only.split(",") if x.strip()} if args.only else None

    args.models_dir.mkdir(parents=True, exist_ok=True)
    args.icons_dir.mkdir(parents=True, exist_ok=True)

    clear_scene()
    setup_render_engine(args.size, args.samples)
    setup_studio_world()
    mats = build_materials()
    cam = setup_camera()

    rendered = 0
    for asset_id, builder_fn, mood in ASSET_REGISTRY:
        if wanted is not None and asset_id not in wanted:
            continue

        lights = setup_studio_lights(mood)
        builder = AssetBuilder(asset_id, mats)
        builder_fn(builder)
        normalize_and_frame(builder.objs, cam)

        if not args.skip_glb:
            glb_path = args.models_dir / f"{asset_id}.glb"
            export_glb(builder.objs, glb_path)

        if not args.skip_png:
            png_path = args.icons_dir / f"{asset_id}.png"
            bpy.context.scene.render.filepath = str(png_path)
            bpy.ops.render.render(write_still=True)

        # Clean up this asset's objects & lights before next iteration
        for obj in builder.objs + lights:
            data = obj.data
            bpy.data.objects.remove(obj, do_unlink=True)
            if isinstance(data, bpy.types.Mesh):
                bpy.data.meshes.remove(data)
            elif isinstance(data, bpy.types.Light):
                bpy.data.lights.remove(data)

        rendered += 1
        print(f"[{rendered}] Built {asset_id} (mood={mood})", flush=True)

    print(f"DONE: {rendered} 3D crystal assets generated.", flush=True)


if __name__ == "__main__":
    main()
