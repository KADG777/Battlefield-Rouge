r"""Procedural Blender 5.2 3D faceted crystal logo generator for MIND FREAK.

Builds a deterministic, flat-shaded white crystal 3D title (`MIND FREAK`) with
razor-thin dark geometric Voronoi crystal seams, silver-beveled architectural edges,
dark obsidian flanks, and a restrained FPS crystal-bullet puncture with faceted shards
and a fine ballistic filament. Matches the live 3D white faceted crystal protagonist.

The current one-line four-crystal wordmark (#521) comes from poster B. This script
is an archived baseline. Use --out outside assets/ to avoid replacing the live art.

History (2026-12-22): The previous `assets/ui/title/logo_mindfreak.png`
(stacked 2-row chiseled white crystal + warm-gold axis + foreshortened obsidian/gold
bullet strike, variant D1-b) was upgraded via Google AI Studio `gemini-nano-banana-3`
native RGBA generation. This Blender Cycles AgX script is retained as the archived
procedural 3D baseline generator.

Usage (headless Blender 5.2):
    blender --background --factory-startup --disable-autoexec --python-exit-code 1 \
      --python tools/gen_crystal_title_logo.py -- \
      [--out assets/ui/title/logo_mindfreak.png] \
      [--preview-out /tmp/minimal_title_blender_verify/01_blender_logo_isolated.png] \
      [--width 1600] [--height 420] [--samples 64]
"""

import argparse
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Vector


REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUT = REPO_ROOT / "assets" / "ui" / "title" / "logo_mindfreak.png"


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    else:
        argv = []
    parser = argparse.ArgumentParser(description="Bake 3D faceted crystal MIND FREAK logo PNG via Cycles AgX.")
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    parser.add_argument("--preview-out", type=Path, default=None,
                        help="Optional copy composited over dark charcoal backdrop for inspection.")
    parser.add_argument("--width", type=int, default=1600)
    parser.add_argument("--height", type=int, default=420)
    parser.add_argument("--samples", type=int, default=64)
    parser.add_argument("--cpu", action="store_true", help="Force Cycles CPU rendering.")
    return parser.parse_args(argv)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def configure_render(width: int, height: int, samples: int, force_cpu: bool):
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'

    device = 'CPU'
    if not force_cpu:
        try:
            prefs = bpy.context.preferences.addons['cycles'].preferences
            for backend in ('OPTIX', 'CUDA'):
                try:
                    prefs.compute_device_type = backend
                    prefs.get_devices()
                    gpu_found = False
                    for dev in prefs.devices:
                        if dev.type == backend:
                            dev.use = True
                            gpu_found = True
                        else:
                            dev.use = False
                    if gpu_found:
                        device = 'GPU'
                        print(f"[render] Using Cycles {backend} GPU", flush=True)
                        break
                except Exception:
                    continue
        except Exception:
            device = 'CPU'

    scene.cycles.device = device
    scene.cycles.samples = samples
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = 0.012
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 8
    scene.cycles.diffuse_bounces = 3
    scene.cycles.glossy_bounces = 5
    scene.cycles.transmission_bounces = 6
    scene.cycles.transparent_max_bounces = 6

    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.image_settings.color_depth = '8'
    scene.render.image_settings.compression = 15

    scene.view_settings.view_transform = 'AgX'
    for look_name in ('AgX - High Contrast', 'AgX - Punchy', 'None'):
        try:
            scene.view_settings.look = look_name
            break
        except Exception:
            continue
    scene.view_settings.exposure = -0.02


def setup_world():
    """High-contrast architectural cold-white & deep slate reflection bands for crisp crystal facets."""
    world = bpy.data.worlds.new("CrystalLogoWorld")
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
    bg_refl.inputs["Strength"].default_value = 1.65

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    map_r = nt.nodes.new("ShaderNodeMapRange")
    map_r.inputs["From Min"].default_value = -1.0
    map_r.inputs["From Max"].default_value = 1.0

    ramp = nt.nodes.new("ShaderNodeValToRGB")
    elems = ramp.color_ramp.elements
    elems[0].position = 0.0
    elems[0].color = (0.03, 0.05, 0.09, 1.0)
    elems[1].position = 0.34
    elems[1].color = (0.14, 0.20, 0.30, 1.0)
    e2 = ramp.color_ramp.elements.new(0.50)
    e2.color = (0.70, 0.80, 0.96, 1.0)
    e3 = ramp.color_ramp.elements.new(0.68)
    e3.color = (1.0, 1.0, 1.0, 1.0)
    e4 = ramp.color_ramp.elements.new(0.84)
    e4.color = (0.28, 0.34, 0.46, 1.0)
    e5 = ramp.color_ramp.elements.new(0.95)
    e5.color = (1.0, 0.90, 0.70, 1.0)

    nt.links.new(tex_coord.outputs["Generated"], sep.inputs["Vector"])
    nt.links.new(sep.outputs["Z"], map_r.inputs["Value"])
    nt.links.new(map_r.outputs["Result"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg_refl.inputs["Color"])

    nt.links.new(lp.outputs["Is Camera Ray"], mix.inputs["Fac"])
    nt.links.new(bg_refl.outputs["Background"], mix.inputs[1])
    nt.links.new(bg_cam.outputs["Background"], mix.inputs[2])
    nt.links.new(mix.outputs["Shader"], out.inputs["Surface"])


def _set_input(node, name: str, value):
    if name in node.inputs:
        node.inputs[name].default_value = value


def make_crystal_white_material() -> bpy.types.Material:
    """Bright cold-white faceted crystal with razor-thin dark Voronoi seams (matches protagonist)."""
    mat = bpy.data.materials.new("CrystalWhiteFacet")
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")

    # Macro faceted Voronoi plates matching protagonist chest/shoulder crystal geometry
    vor_edge = nt.nodes.new("ShaderNodeTexVoronoi")
    vor_edge.voronoi_dimensions = '3D'
    vor_edge.feature = 'DISTANCE_TO_EDGE'
    vor_edge.inputs["Scale"].default_value = 4.2
    vor_edge.inputs["Randomness"].default_value = 0.86

    vor_cell = nt.nodes.new("ShaderNodeTexVoronoi")
    vor_cell.voronoi_dimensions = '3D'
    vor_cell.feature = 'F1'
    vor_cell.inputs["Scale"].default_value = 4.2
    vor_cell.inputs["Randomness"].default_value = 0.86

    # Delicate secondary fracture network
    vor_micro = nt.nodes.new("ShaderNodeTexVoronoi")
    vor_micro.voronoi_dimensions = '3D'
    vor_micro.feature = 'DISTANCE_TO_EDGE'
    vor_micro.inputs["Scale"].default_value = 8.8
    vor_micro.inputs["Randomness"].default_value = 0.90

    nt.links.new(tex_coord.outputs["Object"], vor_edge.inputs["Vector"])
    nt.links.new(tex_coord.outputs["Object"], vor_cell.inputs["Vector"])
    nt.links.new(tex_coord.outputs["Object"], vor_micro.inputs["Vector"])

    # Razor-thin primary dark crystal seam (0 = crisp black line, 1 = clean crystal plane)
    seam_ramp = nt.nodes.new("ShaderNodeValToRGB")
    seam_ramp.color_ramp.interpolation = 'LINEAR'
    seam_ramp.color_ramp.elements[0].position = 0.005
    seam_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    seam_ramp.color_ramp.elements[1].position = 0.015
    seam_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    nt.links.new(vor_edge.outputs["Distance"], seam_ramp.inputs["Fac"])

    # Delicate secondary internal crystal seam
    micro_ramp = nt.nodes.new("ShaderNodeValToRGB")
    micro_ramp.color_ramp.elements[0].position = 0.003
    micro_ramp.color_ramp.elements[0].color = (0.50, 0.50, 0.50, 1.0)
    micro_ramp.color_ramp.elements[1].position = 0.011
    micro_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    nt.links.new(vor_micro.outputs["Distance"], micro_ramp.inputs["Fac"])

    seam_comb = nt.nodes.new("ShaderNodeMath")
    seam_comb.operation = 'MINIMUM'
    nt.links.new(seam_ramp.outputs["Color"], seam_comb.inputs[0])
    nt.links.new(micro_ramp.outputs["Color"], seam_comb.inputs[1])

    # Crisp cool-white to steel-silver facet tonal contrast (just like protagonist crystal facets)
    cell_sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(vor_cell.outputs["Color"], cell_sep.inputs["Color"])

    facet_tint = nt.nodes.new("ShaderNodeValToRGB")
    ft_elems = facet_tint.color_ramp.elements
    ft_elems[0].position = 0.0
    ft_elems[0].color = (0.46, 0.54, 0.66, 1.0)  # Cool slate-blue crystal plane
    ft_elems[1].position = 0.42
    ft_elems[1].color = (0.76, 0.83, 0.92, 1.0)  # Silver-ice mid facet
    ft2 = facet_tint.color_ramp.elements.new(0.75)
    ft2.color = (0.96, 0.98, 1.0, 1.0)           # Pure specular white plane
    nt.links.new(cell_sep.outputs["Red"], facet_tint.inputs["Fac"])

    mix_albedo = nt.nodes.new("ShaderNodeMix")
    mix_albedo.data_type = 'RGBA'
    mix_albedo.inputs["A"].default_value = (0.006, 0.009, 0.014, 1.0)
    nt.links.new(seam_comb.outputs["Value"], mix_albedo.inputs["Factor"])
    nt.links.new(facet_tint.outputs["Color"], mix_albedo.inputs["B"])

    rough_cell = nt.nodes.new("ShaderNodeMapRange")
    rough_cell.inputs["From Min"].default_value = 0.0
    rough_cell.inputs["From Max"].default_value = 1.0
    rough_cell.inputs["To Min"].default_value = 0.04
    rough_cell.inputs["To Max"].default_value = 0.16
    nt.links.new(cell_sep.outputs["Green"], rough_cell.inputs["Value"])

    mix_rough = nt.nodes.new("ShaderNodeMix")
    mix_rough.data_type = 'FLOAT'
    mix_rough.inputs["A"].default_value = 0.72
    nt.links.new(seam_comb.outputs["Value"], mix_rough.inputs["Factor"])
    nt.links.new(rough_cell.outputs["Result"], mix_rough.inputs["B"])

    # Strong flat-plane facet normal variation so each Voronoi plate catches distinct studio reflections
    vec_sub = nt.nodes.new("ShaderNodeVectorMath")
    vec_sub.operation = 'SUBTRACT'
    vec_sub.inputs[1].default_value = (0.5, 0.5, 0.5)
    nt.links.new(vor_cell.outputs["Color"], vec_sub.inputs[0])

    vec_scale = nt.nodes.new("ShaderNodeVectorMath")
    vec_scale.operation = 'SCALE'
    vec_scale.inputs["Scale"].default_value = 0.42
    nt.links.new(vec_sub.outputs["Vector"], vec_scale.inputs[0])

    geom = nt.nodes.new("ShaderNodeNewGeometry")
    vec_add = nt.nodes.new("ShaderNodeVectorMath")
    vec_add.operation = 'ADD'
    nt.links.new(geom.outputs["Normal"], vec_add.inputs[0])
    nt.links.new(vec_scale.outputs["Vector"], vec_add.inputs[1])

    vec_norm = nt.nodes.new("ShaderNodeVectorMath")
    vec_norm.operation = 'NORMALIZE'
    nt.links.new(vec_add.outputs["Vector"], vec_norm.inputs[0])

    seam_bump = nt.nodes.new("ShaderNodeBump")
    seam_bump.inputs["Strength"].default_value = 0.55
    seam_bump.inputs["Distance"].default_value = 0.010
    nt.links.new(seam_comb.outputs["Value"], seam_bump.inputs["Height"])
    nt.links.new(vec_norm.outputs["Vector"], seam_bump.inputs["Normal"])

    # Subtle crystalline internal refraction lift + Fresnel rim
    fresnel = nt.nodes.new("ShaderNodeLayerWeight")
    fresnel.inputs["Blend"].default_value = 0.25

    emit_mix = nt.nodes.new("ShaderNodeMix")
    emit_mix.data_type = 'FLOAT'
    emit_mix.inputs["A"].default_value = 0.05
    emit_mix.inputs["B"].default_value = 0.24
    nt.links.new(fresnel.outputs["Facing"], emit_mix.inputs["Factor"])

    emit_masked = nt.nodes.new("ShaderNodeMath")
    emit_masked.operation = 'MULTIPLY'
    nt.links.new(emit_mix.outputs["Result"], emit_masked.inputs[0])
    nt.links.new(seam_comb.outputs["Value"], emit_masked.inputs[1])

    nt.links.new(mix_albedo.outputs["Result"], bsdf.inputs["Base Color"])
    nt.links.new(mix_rough.outputs["Result"], bsdf.inputs["Roughness"])
    nt.links.new(seam_bump.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(facet_tint.outputs["Color"], bsdf.inputs["Emission Color"])
    nt.links.new(emit_masked.outputs["Value"], bsdf.inputs["Emission Strength"])

    _set_input(bsdf, "Metallic", 0.22)
    _set_input(bsdf, "IOR", 1.66)
    _set_input(bsdf, "Specular IOR Level", 0.92)
    _set_input(bsdf, "Coat Weight", 0.95)
    _set_input(bsdf, "Coat Roughness", 0.03)

    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def make_bevel_rim_material() -> bpy.types.Material:
    """Crisp cold-silver architectural chamfer edge separating white face from obsidian flank."""
    mat = bpy.data.materials.new("CrystalBevelRim")
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")

    _set_input(bsdf, "Base Color", (0.58, 0.66, 0.78, 1.0))
    _set_input(bsdf, "Metallic", 0.72)
    _set_input(bsdf, "Roughness", 0.14)
    _set_input(bsdf, "Specular IOR Level", 0.90)
    _set_input(bsdf, "Coat Weight", 0.75)
    _set_input(bsdf, "Coat Roughness", 0.05)

    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def make_obsidian_side_material() -> bpy.types.Material:
    """Restrained dark slate-obsidian extrusion flanks & interior cavity depth."""
    mat = bpy.data.materials.new("ObsidianSide")
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")

    _set_input(bsdf, "Base Color", (0.032, 0.040, 0.058, 1.0))
    _set_input(bsdf, "Metallic", 0.48)
    _set_input(bsdf, "Roughness", 0.20)
    _set_input(bsdf, "Specular IOR Level", 0.85)
    _set_input(bsdf, "Coat Weight", 0.60)
    _set_input(bsdf, "Coat Roughness", 0.06)

    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def make_crown_gold_accent_material() -> bpy.types.Material:
    """Restrained warm gold accent echoing the protagonist's Pride crown."""
    mat = bpy.data.materials.new("CrownGoldAccent")
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")

    _set_input(bsdf, "Base Color", (0.98, 0.74, 0.26, 1.0))
    _set_input(bsdf, "Metallic", 0.94)
    _set_input(bsdf, "Roughness", 0.14)
    _set_input(bsdf, "Coat Weight", 0.50)
    _set_input(bsdf, "Emission Color", (1.0, 0.72, 0.24, 1.0))
    _set_input(bsdf, "Emission Strength", 1.15)

    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def make_bullet_obsidian_material() -> bpy.types.Material:
    """Sleek dark crystal-steel bullet body matching obsidian pistol aesthetic."""
    mat = bpy.data.materials.new("BulletObsidian")
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")

    _set_input(bsdf, "Base Color", (0.040, 0.052, 0.078, 1.0))
    _set_input(bsdf, "Metallic", 0.86)
    _set_input(bsdf, "Roughness", 0.10)
    _set_input(bsdf, "Specular IOR Level", 0.95)
    _set_input(bsdf, "Coat Weight", 0.90)
    _set_input(bsdf, "Coat Roughness", 0.03)

    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def make_tracer_beam_material() -> bpy.types.Material:
    """Razor-thin geometric ballistic wake filament (pale warm-gold core, clean falloff)."""
    mat = bpy.data.materials.new("TracerFilament")
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    mix = nt.nodes.new("ShaderNodeMixShader")
    trans = nt.nodes.new("ShaderNodeBsdfTransparent")
    emit = nt.nodes.new("ShaderNodeEmission")
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.42

    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = (0.92, 0.92, 0.92, 1.0)
    ramp.color_ramp.elements[1].position = 0.72
    ramp.color_ramp.elements[1].color = (0.0, 0.0, 0.0, 1.0)

    emit.inputs["Color"].default_value = (1.0, 0.88, 0.62, 1.0)
    emit.inputs["Strength"].default_value = 5.2

    nt.links.new(lw.outputs["Facing"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], mix.inputs["Fac"])
    nt.links.new(trans.outputs["BSDF"], mix.inputs[1])
    nt.links.new(emit.outputs["Emission"], mix.inputs[2])
    nt.links.new(mix.outputs["Shader"], out.inputs["Surface"])
    return mat


def resolve_font_path() -> Path | None:
    """Find a clean architectural bold sans-serif font deterministically."""
    candidates = [
        Path(r"C:\Windows\Fonts\arialbd.ttf"),
        Path(r"C:\Windows\Fonts\segoeuib.ttf"),
        Path(r"C:\Windows\Fonts\Noto Sans SC Bold (TrueType).otf"),
        Path("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"),
        Path("/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"),
        REPO_ROOT / "assets" / "fonts" / "NotoSansSC-VF.otf",
    ]
    for path in candidates:
        if path.exists():
            return path
    return None


def set_flat_shading(mesh: bpy.types.Mesh):
    for poly in mesh.polygons:
        poly.use_smooth = False


def build_title_mesh(mat_front, mat_bevel, mat_side, mat_gold) -> bpy.types.Object:
    """Create bold architectural 3D text 'MIND FREAK' with crisp 45-deg chamfers & tri-material zones."""
    font_curve = bpy.data.curves.new(name="MindFreakTextCurve", type='FONT')
    font_curve.body = "MIND FREAK"
    font_curve.align_x = 'CENTER'
    font_curve.align_y = 'CENTER'
    font_curve.size = 1.0
    font_curve.space_character = 1.11
    font_curve.space_word = 1.24
    font_curve.extrude = 0.140
    font_curve.bevel_depth = 0.024
    font_curve.bevel_resolution = 0  # Hard single-plane 45-deg geometric chamfer
    font_curve.resolution_u = 6

    font_path = resolve_font_path()
    if font_path is not None:
        print(f"[font] Using {font_path}", flush=True)
        font_curve.font = bpy.data.fonts.load(str(font_path))

    text_obj = bpy.data.objects.new("MindFreakLogo", font_curve)
    bpy.context.scene.collection.objects.link(text_obj)
    text_obj.rotation_euler = (math.radians(90.0), 0.0, 0.0)

    bpy.context.view_layer.objects.active = text_obj
    text_obj.select_set(True)
    bpy.ops.object.convert(target='MESH')
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    bm = bmesh.new()
    bm.from_mesh(text_obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0006)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(text_obj.data)
    bm.free()

    bpy.context.view_layer.update()
    corners = [text_obj.matrix_world @ Vector(b) for b in text_obj.bound_box]
    center = sum(corners, Vector()) / 8.0
    for v in text_obj.data.vertices:
        v.co -= center
    text_obj.data.update()

    text_obj.data.materials.clear()
    text_obj.data.materials.append(mat_front)  # slot 0: crisp white faceted crystal face
    text_obj.data.materials.append(mat_bevel)  # slot 1: silver architectural chamfer edge
    text_obj.data.materials.append(mat_side)   # slot 2: dark obsidian extrusion flank
    text_obj.data.materials.append(mat_gold)   # slot 3: fine gold graze highlight

    for poly in text_obj.data.polygons:
        poly.use_smooth = False
        if poly.normal.y < -0.86:
            poly.material_index = 0
        elif poly.normal.y < -0.22:
            poly.material_index = 1
        else:
            poly.material_index = 2

    text_obj.data.update()
    return text_obj


def apply_bullet_puncture(logo_obj: bpy.types.Object, impact_pt: Vector, bullet_dir: Vector, mat_side) -> None:
    """Boolean-carve a compact, sharp faceted angular graze along the right edge of 'D'."""
    bm = bmesh.new()
    n_sides = 6
    radii = [0.058, 0.048, 0.066, 0.052, 0.062, 0.046]
    front_ring = []
    back_ring = []
    for i in range(n_sides):
        ang = (math.tau * i) / n_sides + 0.22
        r = radii[i]
        front_ring.append(bm.verts.new((math.cos(ang) * r, math.sin(ang) * r, -0.45)))
        back_ring.append(bm.verts.new((math.cos(ang) * r * 1.12, math.sin(ang) * r * 1.12, 0.45)))
    bm.faces.new(front_ring[::-1])
    bm.faces.new(back_ring)
    for i in range(n_sides):
        j = (i + 1) % n_sides
        bm.faces.new([front_ring[i], front_ring[j], back_ring[j], back_ring[i]])
    bmesh.ops.triangulate(bm, faces=bm.faces)

    cutter_mesh = bpy.data.meshes.new("BulletCutterMesh")
    bm.to_mesh(cutter_mesh)
    bm.free()
    set_flat_shading(cutter_mesh)

    cutter = bpy.data.objects.new("BulletCutter", cutter_mesh)
    bpy.context.scene.collection.objects.link(cutter)
    cutter.location = impact_pt
    cutter.rotation_euler = bullet_dir.to_track_quat('Z', 'Y').to_euler()
    cutter.data.materials.append(mat_side)

    mod = logo_obj.modifiers.new(name="BulletPuncture", type='BOOLEAN')
    mod.operation = 'DIFFERENCE'
    mod.solver = 'EXACT'
    mod.object = cutter

    bpy.context.view_layer.objects.active = logo_obj
    logo_obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=mod.name)

    # Keep the carved chip crisp obsidian with just a tiny warm-gold rim kiss on upper fracture bevel
    for poly in logo_obj.data.polygons:
        poly.use_smooth = False
        dist_to_impact = (poly.center - impact_pt).length
        if dist_to_impact < 0.095 and poly.normal.y > -0.82:
            if poly.center.z > impact_pt.z + 0.025 and poly.normal.z < 0.25:
                poly.material_index = 3  # Subtle warm-gold interior catchlight
            else:
                poly.material_index = 2  # Crisp dark obsidian fracture wall

    bpy.data.objects.remove(cutter, do_unlink=True)
    bpy.data.meshes.remove(cutter_mesh)


def make_faceted_shard(name: str, loc: Vector, rot_deg: tuple, scale: tuple, mat) -> bpy.types.Object:
    """Create a sharp deterministic low-poly triangular crystal shard."""
    bm = bmesh.new()
    verts = [
        bm.verts.new((0.0, 0.0, 1.0)),
        bm.verts.new((0.52, -0.22, 0.16)),
        bm.verts.new((-0.40, -0.32, -0.06)),
        bm.verts.new((-0.16, 0.44, 0.20)),
        bm.verts.new((0.30, 0.34, -0.16)),
        bm.verts.new((0.04, -0.05, -0.84)),
    ]
    faces = [
        (0, 1, 2), (0, 2, 3), (0, 3, 4), (0, 4, 1),
        (5, 2, 1), (5, 3, 2), (5, 4, 3), (5, 1, 4),
    ]
    for f in faces:
        bm.faces.new([verts[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    mesh = bpy.data.meshes.new(name + "Mesh")
    bm.to_mesh(mesh)
    bm.free()
    set_flat_shading(mesh)
    mesh.materials.append(mat)

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.location = loc
    obj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
    obj.scale = scale
    return obj


def build_crystal_bullet_and_shards(impact_pt: Vector, bullet_dir: Vector,
                                    mat_white, mat_bevel, mat_obsidian, mat_gold, mat_tracer) -> list:
    """Build a crisp faceted caseless crystal bullet clearly silhouetted in the D/F gap + tight shards."""
    created = []
    fwd = bullet_dir.normalized()
    up_ref = Vector((0.0, 0.0, 1.0))
    right = fwd.cross(up_ref).normalized()
    up = right.cross(fwd).normalized()

    # Position the sleek faceted crystal bullet just emerging cleanly into the D-F gap
    bullet_pos = impact_pt + fwd * 0.23 + up * 0.01

    bm = bmesh.new()
    n = 6
    # Sleek high-velocity caseless rifle/pistol crystal dart profile along local +Z
    rings_spec = [
        (-0.155, 0.022),  # tapered luminous tail core
        (-0.125, 0.036),  # recessed gold drive band
        (-0.085, 0.042),  # obsidian faceted body rear
        (0.020,  0.042),  # obsidian faceted body shoulder
        (0.095,  0.024),  # sharp silver-crystal ogive
    ]
    rings = []
    for z_val, r_val in rings_spec:
        ring = [bm.verts.new((math.cos(math.tau * i / n) * r_val,
                              math.sin(math.tau * i / n) * r_val, z_val)) for i in range(n)]
        rings.append(ring)
    tip = bm.verts.new((0.0, 0.0, 0.185))
    tail = bm.verts.new((0.0, 0.0, -0.168))

    for ri in range(len(rings) - 1):
        r0, r1 = rings[ri], rings[ri + 1]
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new([r0[i], r0[j], r1[j], r1[i]])
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([rings[-1][i], rings[-1][j], tip])
        bm.faces.new([rings[0][j], rings[0][i], tail])
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    b_mesh = bpy.data.meshes.new("CrystalBulletMesh")
    bm.to_mesh(b_mesh)
    bm.free()
    b_mesh.materials.append(mat_obsidian)  # 0: dark obsidian faceted body
    b_mesh.materials.append(mat_gold)      # 1: subtle warm-gold core band at tail
    b_mesh.materials.append(mat_bevel)     # 2: razor cold-silver crystal nose
    for poly in b_mesh.polygons:
        poly.use_smooth = False
        if poly.center.z < -0.100:
            poly.material_index = 1
        elif poly.center.z > 0.025:
            poly.material_index = 2
        else:
            poly.material_index = 0

    bullet = bpy.data.objects.new("CrystalBullet", b_mesh)
    bpy.context.scene.collection.objects.link(bullet)
    bullet.location = bullet_pos
    bullet.rotation_euler = fwd.to_track_quat('Z', 'Y').to_euler()
    created.append(bullet)

    # Razor-thin geometric ballistic wake line stretching subtly from before impact through bullet tail
    bm_t = bmesh.new()
    tn = 6
    t_spec = [
        (-0.62, 0.0008),
        (-0.18, 0.0042),
        (0.08,  0.0052),
        (0.24,  0.0012),
    ]
    t_rings = []
    for z_val, r_val in t_spec:
        t_rings.append([bm_t.verts.new((math.cos(math.tau * i / tn) * r_val,
                                        math.sin(math.tau * i / tn) * r_val, z_val)) for i in range(tn)])
    for ri in range(len(t_rings) - 1):
        r0, r1 = t_rings[ri], t_rings[ri + 1]
        for i in range(tn):
            j = (i + 1) % tn
            bm_t.faces.new([r0[i], r0[j], r1[j], r1[i]])
    bm_t.faces.new(t_rings[0][::-1])
    bm_t.faces.new(t_rings[-1])
    bmesh.ops.recalc_face_normals(bm_t, faces=bm_t.faces)

    t_mesh = bpy.data.meshes.new("TracerFilamentMesh")
    bm_t.to_mesh(t_mesh)
    bm_t.free()
    t_mesh.materials.append(mat_tracer)
    tracer = bpy.data.objects.new("TracerFilament", t_mesh)
    bpy.context.scene.collection.objects.link(tracer)
    tracer.location = impact_pt + fwd * 0.02
    tracer.rotation_euler = fwd.to_track_quat('Z', 'Y').to_euler()
    created.append(tracer)

    # Tight, restrained crystal shards ejected cleanly along the impact cone (zero letter occlusion)
    shard_specs = [
        # (fwd_off, right_off, up_off, rot_deg, scale, mat)
        (-0.08,  0.05,  0.11, (22, -40, 18),  (0.036, 0.022, 0.054), mat_white),
        (-0.14, -0.04,  0.15, (-18, 52, -32), (0.028, 0.018, 0.042), mat_white),
        (0.06,   0.04,  0.12, (-35, 18, 44),  (0.032, 0.020, 0.048), mat_white),
        (0.11,  -0.06, -0.10, (62, -28, 12),  (0.028, 0.018, 0.042), mat_white),
        (0.19,   0.03, -0.11, (14, 70, -40),  (0.022, 0.014, 0.034), mat_white),
        (0.28,  -0.04,  0.09, (-55, -16, 28), (0.020, 0.012, 0.030), mat_white),
        (0.04,  -0.05, -0.07, (32, -50, 74),  (0.018, 0.012, 0.026), mat_gold),
        (0.16,   0.06,  0.03, (-20, 42, -18), (0.015, 0.010, 0.022), mat_gold),
    ]
    for idx, (df, dr, du, rot, scl, mat) in enumerate(shard_specs):
        pos = impact_pt + fwd * df + right * dr + up * du
        created.append(make_faceted_shard(f"CrystalShard_{idx}", pos, rot, scl, mat))

    return created


def add_area_light(name: str, loc, target, energy: float, color, size_x: float, size_y: float):
    data = bpy.data.lights.new(name=name, type='AREA')
    data.energy = energy
    data.color = color
    data.shape = 'RECTANGLE'
    data.size = size_x
    data.size_y = size_y
    obj = bpy.data.objects.new(name=name, object_data=data)
    bpy.context.scene.collection.objects.link(obj)
    obj.location = Vector(loc)
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat('-Z', 'Y').to_euler()
    return obj


def setup_lights():
    """Architectural cold-white key + crisp steel-blue raking fill + restrained crown-gold rim."""
    add_area_light("KeyLight", (-4.2, -5.0, 3.8), (0.0, 0.0, 0.0), 460.0, (0.94, 0.97, 1.0), 4.2, 2.2)
    add_area_light("CoolFill", (3.6, -4.6, -2.4), (0.0, 0.0, 0.0), 155.0, (0.68, 0.80, 0.98), 4.5, 2.0)
    add_area_light("TopBevelRim", (0.0, -1.0, 3.6), (0.0, 0.0, 0.0), 210.0, (0.98, 0.99, 1.0), 7.2, 0.7)
    add_area_light("CrownWarmRim", (5.5, -2.2, 1.5), (0.2, 0.0, 0.0), 130.0, (1.0, 0.78, 0.40), 2.0, 2.2)


def setup_camera_and_frame(objs: list, width: int, height: int):
    cam_data = bpy.data.cameras.new("LogoCamera")
    cam_data.lens = 95.0
    cam_data.clip_start = 0.05
    cam_data.clip_end = 100.0
    cam = bpy.data.objects.new("LogoCamera", cam_data)
    bpy.context.scene.collection.objects.link(cam)
    bpy.context.scene.camera = cam

    # Subtle 3D architectural angle so silver bevels and dark obsidian flanks carve depth
    cam_dir = Vector((-0.115, -1.0, 0.055)).normalized()

    bpy.context.view_layer.update()
    verts_world = []
    for obj in objs:
        if obj.type != 'MESH':
            continue
        mw = obj.matrix_world
        verts_world.extend(mw @ v.co for v in obj.data.vertices)

    cam.location = cam_dir * 10.0
    cam.rotation_euler = (-cam_dir).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.view_layer.update()

    cam_inv = cam.matrix_world.inverted()
    cam_right = cam.matrix_world.to_3x3() @ Vector((1, 0, 0))
    cam_up = cam.matrix_world.to_3x3() @ Vector((0, 1, 0))

    min_cx = min((cam_inv @ p).x for p in verts_world)
    max_cx = max((cam_inv @ p).x for p in verts_world)
    min_cy = min((cam_inv @ p).y for p in verts_world)
    max_cy = max((cam_inv @ p).y for p in verts_world)

    target = cam_right * ((min_cx + max_cx) * 0.5) + cam_up * ((min_cy + max_cy) * 0.5)

    aspect = width / float(height)
    tan_half_x = (cam_data.sensor_width * 0.5) / cam_data.lens
    tan_half_y = tan_half_x / aspect

    fill_x = 0.92
    fill_y = 0.80
    required_d = 3.0
    for p in verts_world:
        rel = p - target
        px = abs(rel.dot(cam_right))
        py = abs(rel.dot(cam_up))
        pz = rel.dot(cam_dir)
        dx = px / (tan_half_x * fill_x) + pz
        dy = py / (tan_half_y * fill_y) + pz
        required_d = max(required_d, dx, dy)

    cam.location = target + cam_dir * required_d
    cam.rotation_euler = (-cam_dir).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.view_layer.update()
    return cam


def save_dark_backdrop_preview(transparent_png: Path, preview_out: Path):
    """Composite the rendered transparent logo over the title screen's charcoal #10131b for inspection."""
    img = bpy.data.images.load(str(transparent_png))
    w, h = img.size[0], img.size[1]
    pixels = list(img.pixels[:])
    bg_r, bg_g, bg_b = 0.063, 0.075, 0.106
    out_px = [0.0] * len(pixels)
    for i in range(0, len(pixels), 4):
        a = pixels[i + 3]
        inv_a = 1.0 - a
        out_px[i] = pixels[i] * a + bg_r * inv_a
        out_px[i + 1] = pixels[i + 1] * a + bg_g * inv_a
        out_px[i + 2] = pixels[i + 2] * a + bg_b * inv_a
        out_px[i + 3] = 1.0

    preview_img = bpy.data.images.new("LogoPreviewDark", width=w, height=h, alpha=False)
    preview_img.pixels[:] = out_px
    preview_out.parent.mkdir(parents=True, exist_ok=True)
    preview_img.filepath_raw = str(preview_out)
    preview_img.file_format = 'PNG'
    preview_img.save()
    bpy.data.images.remove(preview_img)
    bpy.data.images.remove(img)


def main():
    args = parse_args()
    clear_scene()
    configure_render(args.width, args.height, args.samples, args.cpu)
    setup_world()

    mat_front = make_crystal_white_material()
    mat_bevel = make_bevel_rim_material()
    mat_side = make_obsidian_side_material()
    mat_gold = make_crown_gold_accent_material()
    mat_bullet = make_bullet_obsidian_material()
    mat_tracer = make_tracer_beam_material()

    logo_obj = build_title_mesh(mat_front, mat_bevel, mat_side, mat_gold)

    bpy.context.view_layer.update()
    xs = [(logo_obj.matrix_world @ Vector(b)).x for b in logo_obj.bound_box]
    zs = [(logo_obj.matrix_world @ Vector(b)).z for b in logo_obj.bound_box]
    min_x, max_x = min(xs), max(xs)
    min_z, max_z = min(zs), max(zs)
    span_x = max_x - min_x
    span_z = max_z - min_z
    print(f"[bounds] x=[{min_x:.3f}, {max_x:.3f}] span={span_x:.3f}, z=[{min_z:.3f}, {max_z:.3f}] span={span_z:.3f}", flush=True)

    # Graze the upper-right outer arc of 'D' cleanly so 'D' stays crisp and unmistakable
    impact_pt = Vector((min_x + span_x * 0.402, -0.02, min_z + span_z * 0.65))
    # Dynamic diagonal-inward FPS ballistic path clearly showing the sleek faceted bullet profile
    bullet_dir = Vector((0.76, 0.58, -0.26)).normalized()

    apply_bullet_puncture(logo_obj, impact_pt, bullet_dir, mat_side)
    fx_objs = build_crystal_bullet_and_shards(
        impact_pt, bullet_dir, mat_front, mat_bevel, mat_bullet, mat_gold, mat_tracer
    )

    setup_lights()
    setup_camera_and_frame([logo_obj] + fx_objs, args.width, args.height)

    args.out.parent.mkdir(parents=True, exist_ok=True)
    bpy.context.scene.render.filepath = str(args.out)
    bpy.ops.render.render(write_still=True)
    print(f"[ok] Rendered transparent crystal logo: {args.out}", flush=True)

    if args.preview_out is not None:
        save_dark_backdrop_preview(args.out, args.preview_out)
        print(f"[ok] Saved dark-backdrop preview: {args.preview_out}", flush=True)


if __name__ == "__main__":
    main()
