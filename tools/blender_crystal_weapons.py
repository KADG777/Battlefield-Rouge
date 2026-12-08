r"""Build Crystal weapon views from CC0 sources or re-export edited .blend files.

Blender 5.2 (from CC0 sources, optionally saving editable .blend workfiles):
    blender --background --factory-startup --disable-autoexec --python-exit-code 1 \
      --python tools/blender_crystal_weapons.py -- \
      --source-root /absolute/third_party_sources [--weapons rifle] [--save-blend]

Blender 5.2 (re-export directly from a hand-tuned .blend workfile):
    blender --background --factory-startup --disable-autoexec --python-exit-code 1 \
      --python tools/blender_crystal_weapons.py -- \
      --from-blend /absolute/third_party_sources/work_blends/rifle.blend

On WSL with Blender.exe, pass Windows paths (wslpath -w). Source landmarks
are in Blender world space. Output coordinates are Godot metres, +Y up and
-Z forward. The view origin is the right-hand grip centre, with direct Muzzle
and optional LeftGrip Marker3D nodes.
"""

import argparse
from dataclasses import dataclass
from hashlib import sha256
import json
import math
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector


REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT_ROOT = REPO_ROOT / "weapons"
DEFAULT_REF_GLB = REPO_ROOT / "tools" / "crystal_weapons_ref" / "fp_hands_ref.glb"

# Orthogonal basis change from Blender (+X right, +Y forward, +Z up)
# to Godot (+X right, +Y up, -Z forward). det(C) == +1, C^-1 == C^T.
GODOT_FROM_BLENDER_3 = Matrix((
    (1.0, 0.0, 0.0),
    (0.0, 0.0, 1.0),
    (0.0, -1.0, 0.0),
))
BLENDER_FROM_GODOT_3 = GODOT_FROM_BLENDER_3.transposed()


@dataclass(frozen=True)
class Weapon:
    source: str
    source_url: str
    forward: tuple
    grip: tuple
    muzzle: tuple
    length: float
    energy: tuple
    mesh_name: str = ""
    # Optional default LeftGrip anchor in Godot weapon-local space (+X right, +Y up, -Z forward).
    left_grip_godot: tuple | None = None
    left_grip_euler_deg: tuple = (0.0, 0.0, 0.0)
    left_grip_tightness: float = 0.0
    left_grip_elbow_pole: tuple | None = None
    # Optional default RightGrip anchor in Godot weapon-local space for non-pistol carry poses.
    right_grip_godot: tuple | None = None
    right_grip_euler_deg: tuple = (0.0, 0.0, 0.0)
    right_grip_elbow_pole: tuple | None = None
    # Optional muzzle flash crystal color (r, g, b) emitted into *_view.tscn under Muzzle/Flash.
    muzzle_flash_color: tuple | None = None
    # Schema version stamped onto root["layout_version"] so legacy .blend files cannot overwrite newer layouts.
    layout_version: int = 1


TOON_KIT = "quaternius/toon-shooter-game-kit/Guns/glTF"
TOON_LICENSE = "https://quaternius.com/packs/toonshootergamekit.html"
WEAPONS = {
    "rifle": Weapon(
        f"{TOON_KIT}/AK.gltf", TOON_LICENSE,
        (-1, 0, 0), (-0.015, 0.0, 0.035), (-1.02739, 0.00233, 0.24548),
        0.56, (1.0, 0.40, 0.055),
        left_grip_godot=(-0.010, 0.030, -0.145),
        left_grip_euler_deg=(6.0, 10.0, 42.0),
        left_grip_tightness=0.52,
        left_grip_elbow_pole=(-0.55, -0.45, 0.05),
        layout_version=2,
    ),
    "shotgun": Weapon(
        f"{TOON_KIT}/Shotgun.gltf", TOON_LICENSE,
        (-1, 0, 0), (-0.068, 0.0, -0.018), (-1.24991, 0.00048, 0.097),
        0.65, (1.0, 0.21, 0.065),
        left_grip_godot=(-0.024, 0.054, -0.158),
        left_grip_euler_deg=(6.0, 12.0, 44.0),
        left_grip_tightness=0.54,
        left_grip_elbow_pole=(-0.65, -0.45, 0.05),
    ),
    "gatling": Weapon(
        "Mini gun.blend", "https://opengameart.org/content/gatlingmini-gun",
        (0, -1, 0), (0.0, 3.48, -1.14), (0.0, -5.34708, 0.0),
        0.92, (1.0, 0.54, 0.10),
        left_grip_godot=(-0.036, 0.072, -0.188),
        left_grip_euler_deg=(14.0, -18.0, -134.0),
        left_grip_tightness=0.88,
        left_grip_elbow_pole=(-0.72, -0.35, 0.14),
        right_grip_godot=(0.0, 0.0, 0.0),
        right_grip_euler_deg=(-10.0, -4.0, 6.0),
        right_grip_elbow_pole=(0.45, -0.68, 0.22),
        muzzle_flash_color=(1.0, 0.58, 0.14),
        layout_version=2,
    ),
    "laser": Weapon(
        "ak-rifle_version_2_.blend", "https://opengameart.org/content/akira-laser-rifle-st-001",
        (0, -1, 0), (-1.19986, 1.84, -0.69), (-1.19986, -3.99837, 0.0),
        0.60, (0.055, 0.77, 1.0), mesh_name="rifle1",
        left_grip_godot=(-0.016, 0.038, -0.174),
        left_grip_euler_deg=(5.0, 10.0, 44.0),
        left_grip_tightness=0.50,
    ),
}


def godot_from_blender_vec(vec):
    return (float(vec[0]), float(vec[2]), float(-vec[1]))


def blender_from_godot_vec(vec):
    return Vector((float(vec[0]), float(-vec[2]), float(vec[1])))


def godot_from_blender_rot(rot3):
    return GODOT_FROM_BLENDER_3 @ rot3 @ BLENDER_FROM_GODOT_3


def blender_from_godot_rot(rot3):
    return BLENDER_FROM_GODOT_3 @ rot3 @ GODOT_FROM_BLENDER_3


def godot_euler_deg_to_rot3(euler_deg):
    """Build Godot default YXZ rotation basis (R_y @ R_x @ R_z) from (rx, ry, rz) degrees."""
    rx, ry, rz = (math.radians(a) for a in euler_deg)
    return (
        Matrix.Rotation(ry, 3, "Y")
        @ Matrix.Rotation(rx, 3, "X")
        @ Matrix.Rotation(rz, 3, "Z")
    )


def rot3_to_godot_euler_deg(rot3):
    """Extract Godot default YXZ Euler angles (rx, ry, rz) in degrees from R_y @ R_x @ R_z."""
    # R = R_y(ry) * R_x(rx) * R_z(rz) => R[1][2] = -sin(rx)
    sin_x = max(-1.0, min(1.0, -rot3[1][2]))
    rx = math.asin(sin_x)
    if abs(math.cos(rx)) > 1e-6:
        ry = math.atan2(rot3[0][2], rot3[2][2])
        rz = math.atan2(rot3[1][0], rot3[1][1])
    else:
        ry = math.atan2(-rot3[2][0], rot3[0][0])
        rz = 0.0
    return [round(math.degrees(a), 3) for a in (rx, ry, rz)]


def rot3_is_identity(rot3, eps=1e-5):
    ident = Matrix.Identity(3)
    return all(abs(rot3[r][c] - ident[r][c]) <= eps for r in range(3) for c in range(3))


def format_vec3(values):
    return ", ".join(f"{float(component):.6f}" for component in values)


def format_marker_block(name, origin_godot, rot3_godot, extras=None):
    lines = [f'[node name="{name}" type="Marker3D" parent="."]']
    if rot3_godot is not None and not rot3_is_identity(rot3_godot):
        # Godot Transform3D text format stores basis rows followed by origin.
        entries = [
            rot3_godot[0][0], rot3_godot[0][1], rot3_godot[0][2],
            rot3_godot[1][0], rot3_godot[1][1], rot3_godot[1][2],
            rot3_godot[2][0], rot3_godot[2][1], rot3_godot[2][2],
            origin_godot[0], origin_godot[1], origin_godot[2],
        ]
        lines.append(f"transform = Transform3D({', '.join(f'{v:.6f}' for v in entries)})")
    else:
        lines.append(f"position = Vector3({format_vec3(origin_godot)})")
    if extras:
        for key, value in extras.items():
            if isinstance(value, bool):
                lines.append(f"metadata/{key} = {'true' if value else 'false'}")
            elif isinstance(value, (int, float)):
                lines.append(f"metadata/{key} = {float(value):.6f}")
            elif isinstance(value, (tuple, list)) and len(value) == 3:
                lines.append(f"metadata/{key} = Vector3({format_vec3(value)})")
            elif isinstance(value, str):
                escaped = value.replace("\\", "\\\\").replace('"', '\\"')
                lines.append(f'metadata/{key} = "{escaped}"')
    return "\n".join(lines)


def write_view_tscn(path, name, muzzle_origin, muzzle_rot3=None,
                    left_grip_origin=None, left_grip_rot3=None, left_grip_meta=None,
                    right_grip_origin=None, right_grip_rot3=None, right_grip_meta=None,
                    muzzle_flash_color=None, has_view_script=False):
    ext_count = 1 + (1 if has_view_script else 0)
    sub_count = 2 if muzzle_flash_color is not None else 0
    load_steps = ext_count + sub_count + 1
    header = f"[gd_scene load_steps={load_steps} format=3]" if (has_view_script or sub_count > 0) else "[gd_scene format=3]"
    ext_lines = []
    if has_view_script:
        ext_lines.append(f'[ext_resource type="Script" path="res://weapons/{name}/{name}_view.gd" id="0"]')
    ext_lines.append(f'[ext_resource type="PackedScene" path="res://weapons/{name}/{name}.glb" id="1"]')
    blocks = [header, "\n".join(ext_lines)]
    if muzzle_flash_color is not None:
        r, g, b = muzzle_flash_color
        blocks.append(
            '[sub_resource type="StandardMaterial3D" id="FlashMaterial"]\n'
            'shading_mode = 0\n'
            f'albedo_color = Color({min(r * 1.1, 1.0):.3f}, {min(g * 1.15, 1.0):.3f}, {min(b * 1.2 + 0.15, 1.0):.3f}, 1)\n'
            'emission_enabled = true\n'
            f'emission = Color({r:.3f}, {g:.3f}, {b:.3f}, 1)\n'
            'emission_energy_multiplier = 3.2'
        )
        blocks.append(
            '[sub_resource type="PrismMesh" id="FlashMesh"]\n'
            'size = Vector3(0.068, 0.125, 0.068)'
        )
    root_block = f'[node name="{name.title()}View" type="Node3D"]'
    if has_view_script:
        root_block += '\nscript = ExtResource("0")'
    blocks.extend([
        root_block,
        '[node name="Model" parent="." instance=ExtResource("1")]',
        format_marker_block("Muzzle", muzzle_origin, muzzle_rot3),
    ])
    if muzzle_flash_color is not None:
        blocks.append(
            '[node name="Flash" type="MeshInstance3D" parent="Muzzle"]\n'
            'visible = false\n'
            'rotation = Vector3(1.570796, 0, 0.785398)\n'
            'mesh = SubResource("FlashMesh")\n'
            'material_override = SubResource("FlashMaterial")\n'
            'cast_shadow = 0'
        )
    if left_grip_origin is not None:
        blocks.append(format_marker_block(
            "LeftGrip", left_grip_origin, left_grip_rot3, left_grip_meta
        ))
    if right_grip_origin is not None:
        blocks.append(format_marker_block(
            "RightGrip", right_grip_origin, right_grip_rot3, right_grip_meta
        ))
    path.write_text("\n\n".join(blocks) + "\n", encoding="utf-8", newline="\n")


def parse_args():
    parser = argparse.ArgumentParser(
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("--source-root", type=Path, default=None,
                        help="Absolute path to third_party_sources/ (required unless --from-blend is set)")
    parser.add_argument("--output-root", type=Path, default=DEFAULT_OUTPUT_ROOT,
                        help="Output weapons directory (default: <repo>/weapons)")
    parser.add_argument("--weapons", type=str, default=None,
                        help="Comma-separated weapon ids to build (default: all)")
    parser.add_argument("--save-blend", action="store_true",
                        help="Save editable .blend workfile with FP reference hands, camera frustum, Muzzle & LeftGrip")
    parser.add_argument("--blend-dir", type=Path, default=None,
                        help="Directory for --save-blend files (default: <source-root>/work_blends)")
    parser.add_argument("--ref-glb", type=Path, default=DEFAULT_REF_GLB,
                        help="Path to fp_hands_ref.glb reference rig")
    parser.add_argument("--from-blend", type=Path, default=None,
                        help="Re-export .glb and *_view.tscn directly from an edited .blend file")
    parser.add_argument("--weapon-name", type=str, default=None,
                        help="Override weapon id when using --from-blend")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])

    if args.from_blend is not None:
        if not args.from_blend.is_file():
            parser.error(f"Missing blend file {args.from_blend}")
        return args

    if args.source_root is None:
        parser.error("--source-root is required unless --from-blend is provided")
    if not args.source_root.is_absolute():
        parser.error("--source-root must be absolute")

    selected = list(WEAPONS.keys())
    if args.weapons:
        selected = [item.strip() for item in args.weapons.split(",") if item.strip()]
        unknown = [item for item in selected if item not in WEAPONS]
        if unknown:
            parser.error(f"Unknown weapon id(s): {', '.join(unknown)}")
    args.selected_weapons = selected

    for weapon_id in selected:
        source = args.source_root / WEAPONS[weapon_id].source
        if not source.is_file():
            parser.error(f"Missing CC0 source {source}")
    if args.save_blend and args.blend_dir is None:
        args.blend_dir = args.source_root / "work_blends"
    return args


def import_parts(source, spec):
    if source.suffix == ".blend":
        bpy.ops.wm.open_mainfile(filepath=str(source), load_ui=False, use_scripts=False)
    else:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=str(source), merge_vertices=True)

    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    forward, up = Vector(spec.forward), Vector((0, 0, 1))
    align = Matrix((forward.cross(up), forward, up)).to_4x4()
    align.translation = -(align.to_3x3() @ Vector(spec.grip))

    graph = bpy.context.evaluated_depsgraph_get()
    parts = []
    for obj in bpy.context.view_layer.objects:
        if obj.type != "MESH" or not obj.visible_get():
            continue
        if spec.mesh_name and obj.name != spec.mesh_name:
            continue
        evaluated = obj.evaluated_get(graph)
        mesh = bpy.data.meshes.new_from_object(evaluated)
        if not mesh.polygons:
            bpy.data.meshes.remove(mesh)
            continue
        transform = align @ evaluated.matrix_world
        pivot = transform.translation.copy()
        transform.translation = (0, 0, 0)
        mesh.transform(transform)
        if transform.is_negative:
            mesh.flip_normals()
        parts.append((obj.name, mesh, pivot))

    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    if not parts:
        raise ValueError(f"No source mesh faces for {source.name}")
    return parts, align @ Vector(spec.muzzle)


def packed_image(name, width, height, sample, *, color_space):
    image = bpy.data.images.new(name, width, height, alpha=False)
    image.colorspace_settings.name = color_space
    pixels = []
    for y in range(height):
        for x in range(width):
            pixels.extend((*sample((x + 0.5) / width, (y + 0.5) / height), 1.0))
    image.pixels.foreach_set(pixels)
    image.pack()
    return image


def crystal_materials(energy):
    def material(name, color, roughness, metallic):
        mat = bpy.data.materials.new(name)
        mat.diffuse_color = (*color, 1.0)
        if mat.node_tree is None:
            mat.use_nodes = True
        shader = mat.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Base Color"].default_value = mat.diffuse_color
        shader.inputs["Roughness"].default_value = roughness
        shader.inputs["Metallic"].default_value = metallic
        return mat, shader

    def image_channel(mat, image, channel):
        texture = mat.node_tree.nodes.new("ShaderNodeTexImage")
        texture.image = image
        texture.extension = "CLIP"
        split = mat.node_tree.nodes.new("ShaderNodeSeparateColor")
        mat.node_tree.links.new(texture.outputs["Color"], split.inputs["Color"])
        return split.outputs[channel]

    points = ((0.13, 0.60), (0.28, 0.64), (0.37, 0.59), (0.57, 0.63),
              (0.64, 0.68), (0.85, 0.68), (0.93, 0.64))
    segments = tuple(zip(points, points[1:]))

    def energy_vein(u, v):
        for (left, low), (right, high) in segments:
            if left <= u <= right:
                center = low + (high - low) * (u - left) / (right - left)
                distance = abs(v - center)
                intensity = max(0.0, 1.0 - distance / 0.026)
                core = max(0.0, 1.0 - distance / 0.007) * 0.28
                return tuple(min(1.0, color * intensity + core) for color in energy)
        return (0.0, 0.0, 0.0)

    veins = packed_image("Crystal_Veins", 512, 256, energy_vein, color_space="sRGB")

    obsidian = []
    for name, roughness in (("Obsidian_Matte", 0.52), ("Obsidian_Facet", 0.22)):
        mat, shader = material(name, (0.007, 0.009, 0.014), roughness, 0.30)
        texture = mat.node_tree.nodes.new("ShaderNodeTexImage")
        texture.image = veins
        texture.extension = "CLIP"
        mat.node_tree.links.new(texture.outputs["Color"], shader.inputs["Emission Color"])
        shader.inputs["Emission Strength"].default_value = 2.4
        obsidian.append(mat)

    gold, shader = material("Brushed_Dark_Gold", (0.19, 0.104, 0.032), 0.43, 0.82)
    brush = packed_image("Gold_Brush", 8, 128,
                         lambda u, v: (0.43 + 0.075 * math.sin(v * math.tau * 37),) * 3,
                         color_space="Non-Color")
    gold.node_tree.links.new(image_channel(gold, brush, "Green"), shader.inputs["Roughness"])
    return (*obsidian, gold)


def style_part(obj, materials, low, high, length):
    mesh = obj.data
    mesh.materials.clear()
    for material in materials:
        mesh.materials.append(material)
    for polygon in mesh.polygons:
        polygon.use_smooth = False
        polygon.material_index = int(polygon.normal.z > 0.38)

    bpy.context.view_layer.objects.active = obj
    weld = obj.modifiers.new("Weld coincident source vertices", "WELD")
    weld.merge_threshold = length * 0.00001
    bevel = obj.modifiers.new("Cut crystal edges", "BEVEL")
    bevel.limit_method = "ANGLE"
    bevel.angle_limit = math.radians(40)
    bevel.width = min(length * 0.003, 0.0018)
    bevel.segments = 1
    bevel.material = 2
    triangulate = obj.modifiers.new("Triangulate flat facets", "TRIANGULATE")
    for modifier in (weld, bevel, triangulate):
        bpy.ops.object.modifier_apply(modifier=modifier.name)

    mesh = obj.data
    while mesh.uv_layers:
        mesh.uv_layers.remove(mesh.uv_layers[0])
    uv = mesh.uv_layers.new(name="Crystal_Surface")
    for polygon in mesh.polygons:
        side = abs(polygon.normal.x) >= 0.55
        axis = 2 if side or polygon.material_index != 2 else 0
        span = max(high[axis] - low[axis], 1e-8)
        for index in polygon.loop_indices:
            point = mesh.vertices[mesh.loops[index].vertex_index].co + obj.location
            u = (point.y - low.y) / length
            v = (point[axis] - low[axis]) / span if side or polygon.material_index == 2 else 0.0
            uv.uv[index].vector = (u, v)


def bounds(points):
    points = list(points)
    return tuple(Vector([edge(point[axis] for point in points) for axis in range(3)])
                 for edge in (min, max))


def accent_material(name, color, strength, *, roughness=0.30, metallic=0.0):
    material = bpy.data.materials.new(name)
    material.diffuse_color = (*color, 1.0)
    if material.node_tree is None:
        material.use_nodes = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = material.diffuse_color
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Emission Color"].default_value = material.diffuse_color
    shader.inputs["Emission Strength"].default_value = strength
    return material


def _finalize_faceted_mesh(bm, root, collection, name, material):
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    mesh.materials.append(material)
    for polygon in mesh.polygons:
        polygon.use_smooth = False
    uv = mesh.uv_layers.new(name="Crystal_Surface")
    for loop in mesh.loops:
        v = mesh.vertices[loop.vertex_index].co
        uv.uv[loop.index].vector = ((v.y * 1.7) % 1.0, ((v.z + v.x) * 2.3) % 1.0)
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    obj.parent = root
    return obj


def crystal_sections(root, collection, name, sections, material, *, sides=8, caps=True):
    """Join faceted cross sections given as (y, x centre, z centre, x radius, z radius)."""
    vertices = [
        (x + rx * math.cos(angle), y, z + rz * math.sin(angle))
        for y, x, z, rx, rz in sections
        for angle in (math.tau * (i + 0.5) / sides for i in range(sides))
    ]
    faces = []
    for ring in range(len(sections) - 1):
        back = ring * sides
        front = back + sides
        for i in range(sides):
            next_i = (i + 1) % sides
            faces.append((back + i, front + i, front + next_i, back + next_i))
    if caps:
        faces.extend((tuple(range(sides)), tuple(reversed(range(len(vertices) - sides, len(vertices))))))
    bm = bmesh.new()
    bverts = [bm.verts.new(co) for co in vertices]
    for f in faces:
        try:
            bm.faces.new([bverts[idx] for idx in f])
        except ValueError:
            pass
    return _finalize_faceted_mesh(bm, root, collection, name, material)


def crystal_box(root, collection, name, center, half_size, material, *,
                bevel_w=0.0025, rot_euler=(0.0, 0.0, 0.0), shear_yz=0.0):
    """Create a beveled faceted box in weapon-local Blender metres."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.0)
    sx, sy, sz = half_size
    for v in bm.verts:
        v.co.x *= sx
        v.co.y = v.co.y * sy + v.co.z * sz * shear_yz
        v.co.z *= sz
    if bevel_w > 0.0 and len(bm.edges) > 0:
        max_b = min(sx, sy, sz) * 0.45
        bmesh.ops.bevel(
            bm, geom=list(bm.edges), offset=min(bevel_w, max_b),
            segments=1, affect="EDGES", clamp_overlap=True,
        )
    if any(abs(a) > 1e-6 for a in rot_euler):
        rot = Euler(rot_euler, "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(bm, matrix=rot, verts=bm.verts)
    bmesh.ops.translate(bm, vec=Vector(center), verts=bm.verts)
    return _finalize_faceted_mesh(bm, root, collection, name, material)


def crystal_cylinder(root, collection, name, center, radius, length, material, *,
                     sides=12, axis="Y", bevel_w=0.002):
    """Create a beveled faceted cylinder aligned to X, Y, or Z."""
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=sides,
        radius1=radius, radius2=radius, depth=length,
    )
    if bevel_w > 0.0:
        cap_edges = [e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-5]
        if cap_edges:
            bmesh.ops.bevel(
                bm, geom=cap_edges, offset=min(bevel_w, radius * 0.25, length * 0.25),
                segments=1, affect="EDGES", clamp_overlap=True,
            )
    if axis == "Y":
        bmesh.ops.transform(bm, matrix=Matrix.Rotation(math.pi * 0.5, 4, "X"), verts=bm.verts)
    elif axis == "X":
        bmesh.ops.transform(bm, matrix=Matrix.Rotation(math.pi * 0.5, 4, "Y"), verts=bm.verts)
    bmesh.ops.translate(bm, vec=Vector(center), verts=bm.verts)
    return _finalize_faceted_mesh(bm, root, collection, name, material)


def add_ergonomic_pistol_grip(root, collection, materials, *,
                              top_z=0.044, bottom_z=-0.074, width_x=0.036, depth_y=0.046,
                              y_shift=0.0, sweep=0.28, guard_front_y=0.074, guard_bottom_z=-0.015):
    """Build a solid faceted pistol grip centered in RightHandRef palm at (0, y_shift, 0)."""
    matte, facet, gold = materials
    mid_z = 0.5 * (top_z + bottom_z)
    half_h = 0.5 * (top_z - bottom_z)
    # Main ergonomic swept grip (top slightly forward, bottom swept back ~16 deg).
    crystal_box(
        root, collection, "Pistol_Grip",
        (0.0, y_shift - 0.002, mid_z),
        (width_x * 0.5, depth_y * 0.5, half_h),
        matte, bevel_w=0.0045, shear_yz=sweep,
    )
    # Faceted grip side spine / backstrap accent.
    crystal_box(
        root, collection, "Grip_Backstrap",
        (0.0, y_shift - depth_y * 0.44, mid_z),
        (width_x * 0.34, 0.006, half_h * 0.88),
        facet, bevel_w=0.002, shear_yz=sweep,
    )
    # Flared dark-gold pommel cap at grip base.
    pommel_y = y_shift - 0.002 - half_h * sweep
    crystal_box(
        root, collection, "Grip_Pommel",
        (0.0, pommel_y, bottom_z - 0.005),
        (width_x * 0.58, depth_y * 0.58, 0.008),
        gold, bevel_w=0.0025,
    )
    # Faceted trigger guard enclosing index-finger cavity in front of grip.
    guard_mid_y = 0.5 * (y_shift + depth_y * 0.35 + guard_front_y)
    guard_len = max(0.020, guard_front_y - (y_shift + depth_y * 0.25))
    crystal_box(
        root, collection, "Trigger_Guard_Bottom",
        (0.0, guard_mid_y, guard_bottom_z),
        (0.009, guard_len * 0.52, 0.0045),
        facet, bevel_w=0.0015,
    )
    crystal_box(
        root, collection, "Trigger_Guard_Front",
        (0.0, guard_front_y, 0.5 * (guard_bottom_z + top_z)),
        (0.009, 0.005, 0.5 * (top_z - guard_bottom_z)),
        facet, bevel_w=0.0015, shear_yz=0.18,
    )
    # Recessed gold trigger blade.
    crystal_box(
        root, collection, "Trigger_Blade",
        (0.0, y_shift + depth_y * 0.5 + 0.012, 0.012),
        (0.0035, 0.0045, 0.014),
        gold, bevel_w=0.001, shear_yz=-0.22,
    )


def trim_source(obj, cuts, offset):
    mesh = obj.data
    mesh.transform(Matrix.Translation(obj.location))
    clipped = bmesh.new()
    clipped.from_mesh(mesh)
    for point, normal in cuts:
        bmesh.ops.bisect_plane(
            clipped, geom=[*clipped.verts, *clipped.edges, *clipped.faces],
            dist=0.00001, plane_co=point, plane_no=normal, clear_inner=True,
        )
    for vertex in list(clipped.verts):
        if not vertex.link_faces:
            clipped.verts.remove(vertex)
    clipped.to_mesh(mesh)
    clipped.free()
    if not mesh.polygons:
        raise ValueError(f"Trimming removed all source geometry from {obj.name}")
    obj.location = offset


def build_laser_variant(root, weapon_col, materials):
    """Sculpt the exposed-prism beam rifle with a thick rearward grip aligned to fp_hands_ref."""
    matte, facet, gold = materials
    # Keep a trimmed CC0 internal core block inside the housing for source provenance,
    # then replace the tiny source handle with a substantial rearward crystal grip.
    source_meshes = [c for c in root.children if c.type == "MESH"]
    for idx, src in enumerate(source_meshes):
        if idx == 0:
            trim_source(src, [
                ((0, -0.025, 0), (0, 1, 0)),
                ((0, 0.085, 0), (0, -1, 0)),
                ((0, 0, 0.035), (0, 0, 1)),
                ((0, 0, 0.085), (0, 0, -1)),
            ], (0.0, 0.055, 0.015))
            src.name = "Source_Core_Spine"
            src.data.transform(Matrix.Diagonal((0.45, 0.65, 0.55, 1.0)))
        else:
            mesh = src.data
            bpy.data.objects.remove(src, do_unlink=True)
            if mesh is not None and mesh.users == 0:
                bpy.data.meshes.remove(mesh)

    light = accent_material("Resonant_Cyan", (0.03, 0.78, 1.0), 3.0)
    core = accent_material("Prism_Core", (0.08, 0.60, 0.92), 1.35)

    # Substantial, thickened, rearward-shifted pistol grip centered cleanly in RightHandRef at (0,0,0).
    add_ergonomic_pistol_grip(
        root, weapon_col, materials,
        top_z=0.048, bottom_z=-0.078, width_x=0.040, depth_y=0.050,
        y_shift=0.000, sweep=0.28, guard_front_y=0.082, guard_bottom_z=-0.016,
    )

    # Shift upper housing + prism + forks forward (+0.062m relative to v2) so the grip sits
    # cleanly under the rear housing and the exposed prism + dual focusing tips shine in FP view.
    dy = 0.062
    crystal_sections(root, weapon_col, "Obsidian_Housing", [
        (-0.098 + dy, 0, 0.056, 0.022, 0.028),
        (-0.066 + dy, 0, 0.064, 0.039, 0.037),
        (0.115 + dy, 0, 0.066, 0.043, 0.040),
        (0.165 + dy, 0, 0.072, 0.035, 0.031),
    ], matte)
    # Top sight ridge along housing for crisp FP alignment.
    crystal_box(
        root, weapon_col, "Housing_Top_Spine",
        (0.0, 0.025 + dy, 0.104), (0.014, 0.090, 0.007),
        facet, bevel_w=0.002,
    )
    crystal_sections(root, weapon_col, "Reservoir_Band", [
        (0.086 + dy, 0, 0.066, 0.045, 0.042),
        (0.104 + dy, 0, 0.066, 0.045, 0.042),
    ], gold)
    # Sculpted lower cradle underframe for LeftGrip support.
    crystal_sections(root, weapon_col, "Obsidian_Underframe", [
        (0.112 + dy, 0, 0.038, 0.040, 0.024),
        (0.190 + dy, 0, 0.030, 0.046, 0.022),
        (0.320 + dy, 0, 0.032, 0.030, 0.013),
        (0.398 + dy, 0, 0.068, 0.030, 0.020),
    ], facet)
    # Grip-to-underframe foregrip pad aligned directly above LeftGrip at y~0.174.
    crystal_box(
        root, weapon_col, "Foregrip_Pad",
        (0.0, 0.130 + dy, 0.018), (0.029, 0.072, 0.009),
        matte, bevel_w=0.0025,
    )
    # Exposed suspended cyan crystal prism core.
    crystal_sections(root, weapon_col, "Suspended_Prism", [
        (0.146 + dy, 0, 0.083, 0.012, 0.014),
        (0.200 + dy, 0, 0.083, 0.029, 0.031),
        (0.285 + dy, 0, 0.083, 0.028, 0.030),
        (0.352 + dy, 0, 0.083, 0.005, 0.007),
    ], core, sides=6)
    for side, label in [(-1, "Left"), (1, "Right")]:
        crystal_sections(root, weapon_col, f"{label}_Prism_Brace", [
            (0.120 + dy, side * 0.039, 0.094, 0.012, 0.024),
            (0.197 + dy, side * 0.050, 0.086, 0.012, 0.020),
            (0.264 + dy, side * 0.052, 0.058, 0.009, 0.010),
            (0.333 + dy, side * 0.045, 0.057, 0.008, 0.009),
            (0.428 + dy, side * 0.041, 0.083, 0.009, 0.018),
        ], facet, sides=6)
        crystal_sections(root, weapon_col, f"{label}_Conduit", [
            (0.104 + dy, side * 0.050, 0.085, 0.0032, 0.0042),
            (0.197 + dy, side * 0.060, 0.080, 0.0032, 0.0042),
            (0.267 + dy, side * 0.058, 0.057, 0.0026, 0.0034),
            (0.328 + dy, side * 0.049, 0.057, 0.0026, 0.0034),
            (0.428 + dy, side * 0.047, 0.080, 0.0032, 0.0042),
        ], light, sides=4)
        crystal_sections(root, weapon_col, f"{label}_Focusing_Tip", [
            (0.366 + dy, side * 0.044, 0.075, 0.012, 0.019),
            (0.412 + dy, side * 0.049, 0.089, 0.016, 0.026),
            (0.476 + dy, side * 0.034, 0.080, 0.010, 0.014),
        ], gold, sides=6)
        # Side energy vein along housing.
        crystal_box(
            root, weapon_col, f"{label}_Housing_Vein",
            (side * 0.042, 0.024 + dy, 0.064), (0.0025, 0.078, 0.0038),
            light, bevel_w=0.0008,
        )
    crystal_sections(root, weapon_col, "Focusing_Lens", [
        (0.372 + dy, 0, 0.082, 0.020, 0.017),
        (0.408 + dy, 0, 0.082, 0.016, 0.013),
        (0.430 + dy, 0, 0.082, 0.006, 0.005),
    ], light, sides=6)
    return Vector((0.0, 0.435 + dy, 0.082))


def build_shotgun_variant(root, weapon_col, materials):
    """Build Valorant Judge-inspired Crystal drum-mag auto-shotgun:
    compact chunky receiver + wide ventilated handguard + snug crystal drum + skeletonized stock.
    """
    matte, facet, gold = materials
    # Keep trimmed CC0 bore tube inside the front barrel for provenance.
    source_meshes = [c for c in root.children if c.type == "MESH"]
    for idx, src in enumerate(source_meshes):
        if idx == 0:
            trim_source(src, [
                ((0, 0.435, 0), (0, 1, 0)),
                ((0, 0, 0.045), (0, 0, 1)),
                ((0, 0, 0.073), (0, 0, -1)),
            ], (0.0, -0.145, 0.018))
            src.name = "Obsidian_Bore"
        else:
            mesh = src.data
            bpy.data.objects.remove(src, do_unlink=True)
            if mesh is not None and mesh.users == 0:
                bpy.data.meshes.remove(mesh)

    amber = accent_material("Judge_Amber_Core", (1.0, 0.28, 0.04), 2.2)
    bore_dark = accent_material("Bore_Interior", (0.01, 0.01, 0.015), 0.0, roughness=0.95)

    # 1. Right-hand pistol grip + trigger guard centered at (0, 0, 0).
    add_ergonomic_pistol_grip(
        root, weapon_col, materials,
        top_z=0.042, bottom_z=-0.072, width_x=0.036, depth_y=0.046,
        y_shift=0.000, sweep=0.28, guard_front_y=0.062, guard_bottom_z=-0.015,
    )

    # 2. Compact chunky tactical receiver (短厚机匣).
    crystal_box(
        root, weapon_col, "Upper_Receiver",
        (0.0, 0.052, 0.078), (0.031, 0.094, 0.036),
        matte, bevel_w=0.0055,
    )
    crystal_box(
        root, weapon_col, "Lower_Receiver",
        (0.0, 0.050, 0.040), (0.027, 0.086, 0.018),
        facet, bevel_w=0.004,
    )
    # Brushed dark-gold receiver collar & top picatinny spine.
    crystal_box(
        root, weapon_col, "Receiver_Gold_Collar",
        (0.0, 0.138, 0.078), (0.0335, 0.011, 0.037),
        gold, bevel_w=0.003,
    )
    crystal_box(
        root, weapon_col, "Top_Rail",
        (0.0, 0.158, 0.118), (0.013, 0.185, 0.0065),
        facet, bevel_w=0.0018,
    )
    # Low-profile iron sights (rear dual ears + front hooded blade, clear sight picture).
    for side in (-1, 1):
        crystal_box(
            root, weapon_col, f"Rear_Sight_{'L' if side < 0 else 'R'}",
            (side * 0.011, -0.010, 0.130), (0.0032, 0.010, 0.008),
            gold, bevel_w=0.001,
        )
    crystal_box(
        root, weapon_col, "Front_Sight_Base",
        (0.0, 0.342, 0.128), (0.005, 0.012, 0.009),
        gold, bevel_w=0.001,
    )
    # Side charging handle + glowing amber receiver core strips.
    crystal_box(
        root, weapon_col, "Charging_Handle",
        (0.040, 0.095, 0.088), (0.012, 0.008, 0.006),
        gold, bevel_w=0.0018,
    )
    for side, label in [(-1, "Left"), (1, "Right")]:
        crystal_box(
            root, weapon_col, f"{label}_Receiver_Vein",
            (side * 0.0315, 0.065, 0.064), (0.0022, 0.088, 0.0042),
            amber, bevel_w=0.0008,
        )

    # 3. Skeletonized tactical stock (镂空肩托) with clean triangular cutout window.
    crystal_box(
        root, weapon_col, "Stock_Top_Strut",
        (0.0, -0.115, 0.094), (0.015, 0.086, 0.011),
        matte, bevel_w=0.0025,
    )
    crystal_box(
        root, weapon_col, "Stock_Cheek_Pad",
        (0.0, -0.095, 0.106), (0.017, 0.045, 0.006),
        facet, bevel_w=0.002,
    )
    crystal_box(
        root, weapon_col, "Stock_Bottom_Strut",
        (0.0, -0.114, 0.022), (0.011, 0.086, 0.0085),
        facet, bevel_w=0.002, rot_euler=(math.radians(10.5), 0.0, 0.0),
    )
    crystal_box(
        root, weapon_col, "Stock_Buttpad",
        (0.0, -0.198, 0.048), (0.018, 0.013, 0.058),
        matte, bevel_w=0.003,
    )
    crystal_box(
        root, weapon_col, "Stock_Buttpad_Trim",
        (0.0, -0.210, 0.048), (0.016, 0.004, 0.052),
        gold, bevel_w=0.0015,
    )

    # 4. Tightly-tucked Crystal Drum Magazine (紧贴机匣的晶弹鼓, axis parallel to barrel Y).
    drum_y = 0.092
    drum_z = -0.002
    # Short beefy magwell collar bridging drum directly into Lower_Receiver (zero floating gap).
    crystal_box(
        root, weapon_col, "Drum_Magwell_Collar",
        (0.0, drum_y, 0.032), (0.030, 0.028, 0.016),
        facet, bevel_w=0.003,
    )
    crystal_cylinder(
        root, weapon_col, "Crystal_Drum_Shell",
        (0.0, drum_y, drum_z), radius=0.047, length=0.052,
        material=matte, sides=12, axis="Y", bevel_w=0.0045,
    )
    # Brushed dark-gold outer drum rim rings (front & back faces + center band).
    crystal_cylinder(
        root, weapon_col, "Drum_Gold_Band",
        (0.0, drum_y, drum_z), radius=0.0495, length=0.012,
        material=gold, sides=12, axis="Y", bevel_w=0.002,
    )
    for dy_face, tag in [(-0.026, "Rear"), (0.026, "Front")]:
        crystal_cylinder(
            root, weapon_col, f"Drum_Gold_Ring_{tag}",
            (0.0, drum_y + dy_face, drum_z), radius=0.035, length=0.007,
            material=gold, sides=12, axis="Y", bevel_w=0.0015,
        )
        crystal_cylinder(
            root, weapon_col, f"Drum_Amber_Core_{tag}",
            (0.0, drum_y + dy_face + (0.003 if dy_face > 0 else -0.003), drum_z),
            radius=0.021, length=0.0055,
            material=amber, sides=8, axis="Y", bevel_w=0.001,
        )
    # Side glowing shell-window strips on drum perimeter so it gleams in FP & side views.
    for side, label in [(-1, "Left"), (1, "Right")]:
        crystal_box(
            root, weapon_col, f"Drum_Side_Vein_{label}",
            (side * 0.0475, drum_y, drum_z + 0.006), (0.0026, 0.018, 0.0085),
            amber, bevel_w=0.0008,
        )

    # 5. Wide tactical handguard (宽护木) starting right ahead of drum (y=0.135..0.355) for LeftGrip.
    crystal_box(
        root, weapon_col, "Wide_Handguard",
        (0.0, 0.248, 0.074), (0.036, 0.112, 0.034),
        facet, bevel_w=0.0065,
    )
    crystal_box(
        root, weapon_col, "Handguard_Underrail",
        (0.0, 0.236, 0.036), (0.028, 0.098, 0.008),
        matte, bevel_w=0.0025,
    )
    crystal_box(
        root, weapon_col, "Handguard_Front_Collar",
        (0.0, 0.358, 0.076), (0.035, 0.011, 0.033),
        gold, bevel_w=0.003,
    )
    for side, label in [(-1, "Left"), (1, "Right")]:
        for idx, vy in enumerate((0.192, 0.244, 0.296)):
            crystal_box(
                root, weapon_col, f"Handguard_Vent_{label}_{idx + 1}",
                (side * 0.0362, vy, 0.078), (0.0025, 0.014, 0.007),
                amber, bevel_w=0.0008, rot_euler=(math.radians(24.0), 0.0, 0.0),
            )

    # 6. Short heavy barrel + slotted brushed-gold muzzle compensator.
    crystal_cylinder(
        root, weapon_col, "Heavy_Barrel",
        (0.0, 0.398, 0.080), radius=0.019, length=0.078,
        material=matte, sides=10, axis="Y", bevel_w=0.002,
    )
    crystal_cylinder(
        root, weapon_col, "Under_Gas_Tube",
        (0.0, 0.388, 0.052), radius=0.013, length=0.054,
        material=facet, sides=8, axis="Y", bevel_w=0.002,
    )
    crystal_box(
        root, weapon_col, "Muzzle_Compensator",
        (0.0, 0.428, 0.080), (0.025, 0.026, 0.024),
        gold, bevel_w=0.0045,
    )
    crystal_cylinder(
        root, weapon_col, "Muzzle_Bore_Recess",
        (0.0, 0.452, 0.080), radius=0.013, length=0.008,
        material=bore_dark, sides=10, axis="Y", bevel_w=0.0,
    )
    return Vector((0.0, 0.456, 0.080))


def build_rifle_variant(root, weapon_col, materials):
    """Compact and refine the CC0 AK silhouette into a sleek crystal assault rifle.

    Fixes two baseline defects:
    1) Oversized toon proportions (339 mm tall x 660 mm long) -> tightened to ~56 x 198 x 560 mm.
    2) Tall iron sight posts reaching +175 mm above grip that occluded the center ADS crosshair ->
       flattens the upper receiver spine below +92 mm with open low-profile faceted side rails.
    """
    matte, facet, gold = materials
    amber = accent_material("Rifle_Amber_Vein", (1.0, 0.42, 0.08), 2.1)

    mesh_parts = [child for child in list(root.children) if child.type == "MESH"]
    if not mesh_parts:
        raise ValueError("Missing source mesh parts for rifle")

    # Bake local object offsets into vertices, then slim the overly tall/wide toon proportions
    # around the right-hand grip origin (0, 0, 0) while preserving crisp rifle silhouette.
    sx = 0.88
    sy = 0.995
    sz = 0.68
    z_cap = 0.084
    for obj in mesh_parts:
        mesh = obj.data
        mesh.transform(Matrix.Translation(obj.location))
        obj.location = Vector((0.0, 0.0, 0.0))
        for v in mesh.vertices:
            vx = v.co.x * sx
            vy = v.co.y * sy
            vz = v.co.z * sz
            # Compress tall cartoon rear/front sight posts above z_cap into a sleek flat top rail
            # so ADS sightlines above the receiver are completely unobstructed.
            if vz > z_cap:
                vz = z_cap + (vz - z_cap) * 0.16
            v.co = Vector((vx, vy, vz))
        mesh.update()

    # Measure final sculpted mesh bounds so muzzle and accents align accurately.
    all_pts = [v.co for o in mesh_parts for v in o.data.vertices]
    lo, hi = bounds(all_pts)
    tip_pts = [p for p in all_pts if p.y >= hi.y - 0.025]
    muzzle_x = 0.5 * (min(p.x for p in tip_pts) + max(p.x for p in tip_pts))
    muzzle_z = 0.5 * (min(p.z for p in tip_pts) + max(p.z for p in tip_pts))

    # Open low-profile faceted crystal side rails along the upper receiver (center channel stays clear).
    for side, tag in [(-1, "Left"), (1, "Right")]:
        crystal_box(
            root, weapon_col, f"Top_Sight_Rail_{tag}",
            (side * 0.0155, 0.095, z_cap + 0.002), (0.0038, 0.092, 0.0032),
            gold, bevel_w=0.0008,
        )
        crystal_box(
            root, weapon_col, f"Receiver_Crystal_Vein_{tag}",
            (side * 0.0245, 0.092, 0.052), (0.0022, 0.084, 0.0042),
            amber, bevel_w=0.0007,
        )

    # Subtle obsidian lower foregrip ledge aligned to LeftGrip without adding height.
    crystal_box(
        root, weapon_col, "Foregrip_Crystal_Ledge",
        (0.0, 0.155, 0.026), (0.016, 0.056, 0.008),
        facet, bevel_w=0.002,
    )

    return Vector((muzzle_x, hi.y + 0.002, muzzle_z))


def build_gatling_variant(root, weapon_col, materials):
    """Build a heavy low-slung rotary gatling gun (largest weapon in the arsenal):
    - Top chainsaw carry handle for the left hand (LeftGrip)
    - Rear low-slung spade/carry grip at (0, 0, 0) for the right hand (RightGrip)
    - Oversized 6-barrel rotating assembly cleanly grouped under `BarrelCluster`
    - Heavy under-right obsidian ammo drum and octahedral rotary motor housing
    """
    matte, facet, gold = materials
    amber = accent_material("Gatling_Amber_Core", (1.0, 0.56, 0.08), 2.5)

    # Keep only the 6 CC0 barrels; discard the blocky source receiver & oversized front cap
    # so the 6 faceted obsidian muzzles remain crisp and readable while spinning.
    barrel_objs = []
    for child in list(root.children):
        if child.type != "MESH":
            continue
        if child.name in ("Cylinder.001", "Cylinder.002", "Cylinder.003",
                          "Cylinder.004", "Cylinder.005", "Cylinder.006"):
            barrel_objs.append(child)
        else:
            mesh = child.data
            bpy.data.objects.remove(child, do_unlink=True)
            if mesh is not None and mesh.users == 0:
                bpy.data.meshes.remove(mesh)

    if not barrel_objs:
        raise ValueError("Missing 6-barrel cluster meshes in Mini gun.blend")

    # Measure source barrel cluster and remap to heavy rotary dimensions:
    # Axis centered at (x=0, z=-0.068) — slung BELOW the right-hand rear carry grip (0, 0, 0).
    b_pts = [o.location + v.co for o in barrel_objs for v in o.data.vertices]
    b_lo, b_hi = bounds(b_pts)
    b_center_x = 0.5 * (b_lo.x + b_hi.x)
    b_center_z = 0.5 * (b_lo.z + b_hi.z)
    b_span_y = max(b_hi.y - b_lo.y, 1e-6)
    b_rad_xz = max(0.5 * (b_hi.x - b_lo.x), 0.5 * (b_hi.z - b_lo.z), 1e-6)

    target_y0 = 0.235
    target_len = 0.640
    target_z = -0.068
    target_rad = 0.062
    sy = target_len / b_span_y
    sxz = target_rad / b_rad_xz

    # Dedicated rotary pivot node (`BarrelCluster`) at barrel axis origin so Godot can spin
    # it cleanly around local Z (-Z forward in Godot == +Y forward in Blender).
    barrel_cluster = create_empty(
        "BarrelCluster", weapon_col, root, display_type="ARROWS", display_size=0.06
    )
    barrel_cluster.location = Vector((0.0, target_y0, target_z))

    for obj in barrel_objs:
        mesh = obj.data
        mesh.transform(Matrix.Translation(obj.location))
        obj.parent = barrel_cluster
        obj.location = Vector((0.0, 0.0, 0.0))
        for v in mesh.vertices:
            v.co.x = (v.co.x - b_center_x) * sxz
            v.co.y = (v.co.y - b_lo.y) * sy
            v.co.z = (v.co.z - b_center_z) * sxz
        mesh.update()

    # Heavy faceted gold clamp rings + 6-fin radial rotor ribs + glowing central spindle,
    # all parented to BarrelCluster so spinning is unmistakable even between still frames.
    for cy_local, tag in [(0.085, "Rear"), (0.315, "Mid"), (0.575, "Front")]:
        crystal_cylinder(
            barrel_cluster, weapon_col, f"Barrel_Clamp_{tag}",
            (0.0, cy_local, 0.0), radius=target_rad * 1.10, length=0.024,
            material=gold, sides=12, axis="Y", bevel_w=0.003,
        )
    for idx in range(6):
        ang = idx * (math.tau / 6.0)
        fx = math.cos(ang) * (target_rad * 1.02)
        fz = math.sin(ang) * (target_rad * 1.02)
        mat = amber if idx % 2 == 0 else facet
        fin = crystal_box(
            barrel_cluster, weapon_col, f"Rotor_Fin_{idx + 1}",
            (0.0, 0.0, 0.0), (0.0055, 0.056, 0.0095),
            mat, bevel_w=0.0012,
        )
        fin.location = Vector((fx, 0.200 if idx % 2 == 0 else 0.438, fz))
        fin.rotation_euler = (0.0, ang, 0.0)
        # Bake fin local placement so exported mesh vertices stay clean around BarrelCluster.
        fin.data.transform(Matrix.Translation(fin.location) @ fin.rotation_euler.to_matrix().to_4x4())
        fin.location = Vector((0.0, 0.0, 0.0))
        fin.rotation_euler = (0.0, 0.0, 0.0)

    crystal_cylinder(
        barrel_cluster, weapon_col, "Rotary_Core_Spindle",
        (0.0, target_len * 0.48, 0.0),
        radius=0.018, length=target_len * 0.92,
        material=amber, sides=6, axis="Y", bevel_w=0.0015,
    )

    # Heavy octahedral obsidian rotary motor housing slung beneath the carry handles.
    crystal_cylinder(
        root, weapon_col, "Rotary_Motor_Housing",
        (0.0, 0.115, target_z), radius=0.074, length=0.240,
        material=matte, sides=8, axis="Y", bevel_w=0.007,
    )
    crystal_cylinder(
        root, weapon_col, "Motor_Gold_Collar",
        (0.0, 0.228, target_z), radius=0.079, length=0.022,
        material=gold, sides=8, axis="Y", bevel_w=0.003,
    )
    crystal_cylinder(
        root, weapon_col, "Motor_Rear_Cap",
        (0.0, -0.012, target_z), radius=0.064, length=0.024,
        material=facet, sides=8, axis="Y", bevel_w=0.004,
    )
    crystal_box(
        root, weapon_col, "Motor_Lower_Chassis",
        (0.0, 0.125, target_z - 0.062), (0.050, 0.118, 0.022),
        facet, bevel_w=0.005,
    )
    for side, label in [(-1, "Left"), (1, "Right")]:
        crystal_box(
            root, weapon_col, f"Motor_Vein_{label}",
            (side * 0.074, 0.115, target_z), (0.0035, 0.088, 0.0075),
            amber, bevel_w=0.001,
        )

    # Heavy under-right obsidian ammo drum / crystal feed hopper giving unmistakable mass.
    crystal_box(
        root, weapon_col, "Ammo_Feed_Canister",
        (0.048, 0.130, -0.146), (0.056, 0.088, 0.054),
        facet, bevel_w=0.006,
    )
    crystal_box(
        root, weapon_col, "Ammo_Feed_Trim",
        (0.048, 0.130, -0.146), (0.060, 0.018, 0.058),
        gold, bevel_w=0.0025,
    )
    crystal_box(
        root, weapon_col, "Ammo_Feed_Cell",
        (0.104, 0.130, -0.142), (0.0035, 0.052, 0.012),
        amber, bevel_w=0.001,
    )
    crystal_box(
        root, weapon_col, "Ammo_Feed_Chute",
        (0.052, 0.138, -0.095), (0.028, 0.048, 0.024),
        matte, bevel_w=0.003,
    )

    # Top chainsaw carry handle (arches cleanly above motor housing for LeftGrip overhand carry).
    crystal_box(
        root, weapon_col, "Top_Carry_Front_Post",
        (-0.016, 0.222, 0.036), (0.013, 0.014, 0.048),
        facet, bevel_w=0.003,
    )
    crystal_box(
        root, weapon_col, "Top_Carry_Rear_Post",
        (-0.020, 0.046, 0.036), (0.013, 0.014, 0.048),
        facet, bevel_w=0.003,
    )
    crystal_box(
        root, weapon_col, "Top_Carry_Bar",
        (-0.018, 0.134, 0.078), (0.016, 0.102, 0.013),
        matte, bevel_w=0.004,
    )
    for gy, tag in [(0.062, "Rear"), (0.206, "Front")]:
        crystal_box(
            root, weapon_col, f"Top_Carry_Gold_Ring_{tag}",
            (-0.018, gy, 0.078), (0.018, 0.009, 0.015),
            gold, bevel_w=0.002,
        )

    # Rear low-slung carry / trigger grip at (0, 0, 0) mounting down into the rear motor cap.
    # Replaces the old handgun pistol grip so the heavy gun hangs naturally below the hands.
    crystal_box(
        root, weapon_col, "Rear_Grip_Top_Bridge",
        (0.0, 0.012, 0.018), (0.022, 0.038, 0.011),
        facet, bevel_w=0.003,
    )
    crystal_box(
        root, weapon_col, "Rear_Carry_Grip_Bar",
        (0.0, -0.010, -0.012), (0.018, 0.024, 0.038),
        matte, bevel_w=0.004,
    )
    crystal_box(
        root, weapon_col, "Rear_Grip_Lower_Strut",
        (0.0, -0.002, -0.048), (0.022, 0.028, 0.016),
        facet, bevel_w=0.003,
    )
    crystal_box(
        root, weapon_col, "Rear_Trigger_Guard",
        (0.0, 0.022, -0.020), (0.011, 0.022, 0.006),
        gold, bevel_w=0.0015,
    )
    crystal_box(
        root, weapon_col, "Rear_Trigger_Paddle",
        (0.0, 0.014, -0.004), (0.007, 0.011, 0.013),
        amber, bevel_w=0.001,
    )

    return Vector((0.0, target_y0 + target_len + 0.004, target_z))


def get_or_create_collection(name):
    col = bpy.data.collections.get(name)
    if col is None:
        col = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(col)
    return col


def move_to_collection(obj, target_col):
    for col in list(obj.users_collection):
        col.objects.unlink(obj)
    target_col.objects.link(obj)


def reference_collections():
    ref_root = bpy.data.collections.get("Reference")
    if ref_root is None:
        return set()
    cols = {ref_root}
    stack = [ref_root]
    while stack:
        current = stack.pop()
        for child in current.children:
            if child not in cols:
                cols.add(child)
                stack.append(child)
    return cols


def is_reference_object(obj, ref_cols=None):
    if obj.get("ref_only"):
        return True
    if ref_cols is None:
        ref_cols = reference_collections()
    if any(col in ref_cols for col in obj.users_collection):
        return True
    if obj.name.endswith("Ref") or obj.name.startswith("FP_Preview"):
        return True
    return False


def create_empty(name, collection, parent, *, display_type="ARROWS", display_size=0.05):
    obj = bpy.data.objects.new(name, None)
    obj.empty_display_type = display_type
    obj.empty_display_size = display_size
    collection.objects.link(obj)
    obj.parent = parent
    return obj


def attach_reference_rig(ref_glb, left_grip_empty):
    """Import fp_hands_ref.glb into the Reference collection and bind LeftHandRef to LeftGrip."""
    if ref_glb is None or not ref_glb.is_file():
        return []

    ref_col = get_or_create_collection("Reference")
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(ref_glb))
    imported = [obj for obj in bpy.data.objects if obj not in before]

    for obj in imported:
        obj["ref_only"] = True
        move_to_collection(obj, ref_col)

    # Bind LeftHandRef to LeftGrip so dragging/rotating LeftGrip moves the preview hand 1:1.
    left_hand = next((o for o in imported if o.name.startswith("LeftHandRef")), None)
    if left_hand is not None and left_grip_empty is not None:
        local_mat = left_hand.matrix_local.copy()
        left_hand.parent = left_grip_empty
        left_hand.matrix_parent_inverse = Matrix.Identity(4)
        left_hand.matrix_basis = local_mat

    # Read optional companion JSON for FOV, near plane, and arm reach.
    meta = {}
    meta_path = ref_glb.with_suffix(".json")
    if meta_path.is_file():
        meta = json.loads(meta_path.read_text(encoding="utf-8"))

    # Add a live Blender Camera aligned with CameraRef (press Numpad 0 in GUI for true FP view).
    cam_ref = next((o for o in imported if o.name.startswith("CameraRef")), None)
    if cam_ref is not None:
        cam_data = bpy.data.cameras.new("FP_PreviewCamera")
        fov_deg = float(meta.get("camera_fov_deg", 75.0))
        cam_data.sensor_fit = "VERTICAL"
        cam_data.sensor_height = 24.0
        cam_data.lens = 12.0 / math.tan(math.radians(fov_deg * 0.5))
        cam_data.clip_start = float(meta.get("camera_near_m", 0.025))
        cam_data.clip_end = 100.0
        cam_obj = bpy.data.objects.new("FP_PreviewCamera", cam_data)
        cam_obj["ref_only"] = True
        ref_col.objects.link(cam_obj)
        cam_obj.parent = cam_ref
        cam_obj.matrix_parent_inverse = Matrix.Identity(4)
        # Godot Camera looks along -Z (+Y up); Blender glTF import maps Godot -Z to Blender +Y
        # and Godot +Y to Blender +Z, whereas a Blender Camera looks along local -Z (+Y up).
        # Rotating +90 deg around X aligns Blender Camera -Z -> +Y (forward) and +Y -> +Z (up).
        cam_obj.rotation_euler = (math.radians(90.0), 0.0, 0.0)
        bpy.context.scene.camera = cam_obj
        imported.append(cam_obj)

    # Visualize left-arm maximum reach sphere around LeftShoulderRef.
    left_shoulder = next((o for o in imported if o.name.startswith("LeftShoulderRef")), None)
    reach = float(meta.get("left_arm_reach_m", 0.0))
    if left_shoulder is not None and reach > 0.05:
        bpy.ops.mesh.primitive_uv_sphere_add(
            segments=24, ring_count=12, radius=reach,
            location=left_shoulder.matrix_world.translation,
        )
        sphere = bpy.context.active_object
        sphere.name = "LeftArmReachRef"
        sphere["ref_only"] = True
        sphere.display_type = "WIRE"
        sphere.hide_render = True
        sphere.hide_select = True
        move_to_collection(sphere, ref_col)
        imported.append(sphere)

    # Set up clean studio lighting and 16:9 render resolution for preview checks.
    scene = bpy.context.scene
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    if not any(o.type == "LIGHT" for o in bpy.data.objects):
        light_data = bpy.data.lights.new("FP_PreviewKeyLight", type="SUN")
        light_data.energy = 3.0
        light_obj = bpy.data.objects.new("FP_PreviewKeyLight", light_data)
        light_obj["ref_only"] = True
        light_obj.rotation_euler = (math.radians(48.0), math.radians(-18.0), math.radians(32.0))
        ref_col.objects.link(light_obj)
        imported.append(light_obj)

    return imported


def extract_left_grip_metadata(obj):
    extras = {}
    if obj is None:
        return extras
    if "grip_tightness" in obj:
        val = max(0.0, min(1.0, float(obj["grip_tightness"])))
        if abs(val) > 1e-6 or "grip_pose" in obj:
            extras["grip_tightness"] = val
    if "grip_pose" in obj:
        pose = str(obj["grip_pose"]).strip()
        if pose:
            extras["grip_pose"] = pose
    if "elbow_pole" in obj:
        raw = obj["elbow_pole"]
        if hasattr(raw, "__len__") and len(raw) == 3:
            extras["elbow_pole"] = tuple(float(c) for c in raw)
    return extras


def collect_weapon_export_objects(root):
    """Return weapon objects under root, strictly excluding any Reference objects."""
    ref_cols = reference_collections()
    export_objs = []
    muzzle = None
    left_grip = None
    right_grip = None

    def walk(node):
        nonlocal muzzle, left_grip, right_grip
        if is_reference_object(node, ref_cols):
            return
        export_objs.append(node)
        if node is not root:
            if node.name == "Muzzle" or node.name.startswith("Muzzle."):
                if muzzle is None or node.name == "Muzzle":
                    muzzle = node
            elif node.name == "LeftGrip" or node.name.startswith("LeftGrip."):
                if left_grip is None or node.name == "LeftGrip":
                    left_grip = node
            elif node.name == "RightGrip" or node.name.startswith("RightGrip."):
                if right_grip is None or node.name == "RightGrip":
                    right_grip = node
        for child in node.children:
            walk(child)

    walk(root)
    return export_objs, muzzle, left_grip, right_grip


def relative_godot_transform(root, marker):
    rel = root.matrix_world.inverted() @ marker.matrix_world
    loc, quat, _scale = rel.decompose()
    origin_godot = godot_from_blender_vec(loc)
    rot3_godot = godot_from_blender_rot(quat.to_matrix())
    return origin_godot, rot3_godot


def export_glb_and_view(name, root, output_root, *, mode="source", muzzle_flash_color=None):
    bpy.context.view_layer.update()
    export_objs, muzzle_obj, left_grip_obj, right_grip_obj = collect_weapon_export_objects(root)
    mesh_objs = [o for o in export_objs if o.type == "MESH"]
    if not mesh_objs:
        raise ValueError(f"No weapon mesh objects found under {root.name}")
    if muzzle_obj is None:
        raise ValueError(f"Missing Muzzle empty under {root.name}")

    muzzle_origin, muzzle_rot3 = relative_godot_transform(root, muzzle_obj)
    left_grip_origin = None
    left_grip_rot3 = None
    left_grip_meta = {}
    if left_grip_obj is not None:
        left_grip_origin, left_grip_rot3 = relative_godot_transform(root, left_grip_obj)
        left_grip_meta = extract_left_grip_metadata(left_grip_obj)
    right_grip_origin = None
    right_grip_rot3 = None
    right_grip_meta = {}
    if right_grip_obj is not None:
        right_grip_origin, right_grip_rot3 = relative_godot_transform(root, right_grip_obj)
        right_grip_meta = extract_left_grip_metadata(right_grip_obj)

    # Temporarily detach any Reference children parented to weapon anchors (e.g. LeftHandRef -> LeftGrip)
    # and zero root.matrix_world in memory so the exported .glb is cleanly rooted at (0, 0, 0).
    ref_cols = reference_collections()
    detached = []
    saved_root_matrix = root.matrix_world.copy()
    for obj in list(bpy.data.objects):
        if is_reference_object(obj, ref_cols) and obj.parent in export_objs:
            detached.append((obj, obj.parent, obj.matrix_parent_inverse.copy(), obj.matrix_basis.copy()))
            obj.parent = None

    try:
        root.matrix_world = Matrix.Identity(4)
        bpy.context.view_layer.update()

        triangles = sum(len(o.data.polygons) for o in mesh_objs)
        world_points = [
            o.matrix_world @ v.co
            for o in mesh_objs
            for v in o.data.vertices
        ]
        low, high = bounds(world_points)

        bpy.ops.object.select_all(action="DESELECT")
        for obj in export_objs:
            obj.hide_set(False)
            obj.select_set(True)
        bpy.context.view_layer.objects.active = root

        destination = output_root / name
        destination.mkdir(parents=True, exist_ok=True)
        with TemporaryDirectory(prefix=".crystal-", dir=destination) as temp:
            stage = Path(temp)
            model = stage / f"{name}.glb"
            view = stage / f"{name}_view.tscn"
            bpy.ops.export_scene.gltf(
                filepath=str(model),
                export_format="GLB",
                use_selection=True,
                export_yup=True,
                export_extras=True,
                export_animations=False,
                export_cameras=False,
                export_lights=False,
            )
            write_view_tscn(
                view,
                name,
                muzzle_origin,
                muzzle_rot3,
                left_grip_origin,
                left_grip_rot3,
                left_grip_meta,
                right_grip_origin,
                right_grip_rot3,
                right_grip_meta,
                muzzle_flash_color=muzzle_flash_color,
                has_view_script=(destination / f"{name}_view.gd").exists(),
            )
            model.replace(destination / model.name)
            view.replace(destination / view.name)
    finally:
        root.matrix_world = saved_root_matrix
        for obj, parent, mpi, mb in detached:
            obj.parent = parent
            obj.matrix_parent_inverse = mpi
            obj.matrix_basis = mb
        bpy.context.view_layer.update()

    summary = {
        "weapon": name,
        "mode": mode,
        "triangles": triangles,
        "bounds_size_godot_m": [high.x - low.x, high.z - low.z, high.y - low.y],
        "muzzle_godot_m": list(muzzle_origin),
    }
    if left_grip_origin is not None:
        summary["left_grip_godot_m"] = list(left_grip_origin)
        summary["left_grip_euler_deg"] = rot3_to_godot_euler_deg(left_grip_rot3)
        if left_grip_meta:
            summary["left_grip_meta"] = left_grip_meta
    return summary


def find_weapon_root():
    for obj in bpy.data.objects:
        if not is_reference_object(obj) and obj.get("origin") == "grip_center":
            return obj
    weapon_col = bpy.data.collections.get("Weapon")
    if weapon_col is not None:
        roots = [o for o in weapon_col.objects if o.parent is None and not is_reference_object(o)]
        if roots:
            return roots[0]
    for obj in bpy.data.objects:
        if obj.parent is None and not is_reference_object(obj) and obj.name.endswith("Crystal"):
            return obj
    raise ValueError("Could not locate weapon root object (expected origin='grip_center' or 'Weapon' collection)")


def export_weapon(name, spec, source_root, output_root, *, save_blend=False, blend_dir=None, ref_glb=None):
    source = source_root / spec.source
    parts, muzzle = import_parts(source, spec)
    low, high = bounds(vertex.co + pivot for _, mesh, pivot in parts for vertex in mesh.vertices)
    if high.y - low.y < 1e-8 or muzzle.y <= 0:
        raise ValueError(f"Invalid forward axis or landmarks for {name}")
    scale = spec.length / (high.y - low.y)
    low, high = low * scale, high * scale

    weapon_col = get_or_create_collection("Weapon")
    root = bpy.data.objects.new(f"{name.title()}Crystal", None)
    root.empty_display_type = "PLAIN_AXES"
    root.empty_display_size = 0.05
    weapon_col.objects.link(root)
    root["origin"] = "grip_center"
    root["weapon_name"] = name
    root["layout_version"] = int(spec.layout_version)
    root["source_url"] = spec.source_url
    root["source_license"] = "CC0-1.0"
    root["source_sha256"] = sha256(source.read_bytes()).hexdigest()

    materials = crystal_materials(spec.energy)
    for part_name, mesh, pivot in parts:
        mesh.transform(Matrix.Scale(scale, 4))
        mesh.update()
        obj = bpy.data.objects.new(part_name, mesh)
        weapon_col.objects.link(obj)
        obj.parent = root
        obj.location = pivot * scale
        style_part(obj, materials, low, high, spec.length)

    variant_builders = {
        "rifle": build_rifle_variant,
        "laser": build_laser_variant,
        "shotgun": build_shotgun_variant,
        "gatling": build_gatling_variant,
    }
    variant_fn = variant_builders.get(name)
    if variant_fn is not None:
        muzzle = variant_fn(root, weapon_col, materials)
        bpy.context.view_layer.update()
        mesh_descendants = [o for o in collect_weapon_export_objects(root)[0] if o.type == "MESH"]
        low, high = bounds(
            o.matrix_world @ vertex.co
            for o in mesh_descendants
            for vertex in o.data.vertices
        )
        muzzle_loc = Vector((muzzle.x, muzzle.y, muzzle.z))
    else:
        # A bevel can move the extreme vertices. Fit the exported silhouette too.
        low, high = bounds(vertex.co + part.location
                           for part in root.children if part.type == "MESH"
                           for vertex in part.data.vertices)
        final_scale = spec.length / (high.y - low.y)
        for part in root.children:
            if part.type != "MESH":
                continue
            part.data.transform(Matrix.Scale(final_scale, 4))
            part.location *= final_scale
        low, high = low * final_scale, high * final_scale
        muzzle *= scale * final_scale
        muzzle_loc = Vector((muzzle.x, high.y, muzzle.z))

    muzzle_obj = create_empty("Muzzle", weapon_col, root, display_type="SINGLE_ARROW", display_size=0.05)
    muzzle_obj.location = muzzle_loc

    left_grip_obj = None
    if spec.left_grip_godot is not None:
        left_grip_obj = create_empty("LeftGrip", weapon_col, root, display_type="ARROWS", display_size=0.05)
        left_grip_obj.location = blender_from_godot_vec(spec.left_grip_godot)
        rot_g = godot_euler_deg_to_rot3(spec.left_grip_euler_deg)
        rot_b = blender_from_godot_rot(rot_g)
        left_grip_obj.rotation_euler = rot_b.to_euler("XYZ")
        left_grip_obj["grip_tightness"] = float(spec.left_grip_tightness)
        if spec.left_grip_elbow_pole is not None:
            left_grip_obj["elbow_pole"] = [float(c) for c in spec.left_grip_elbow_pole]

    if spec.right_grip_godot is not None:
        right_grip_obj = create_empty("RightGrip", weapon_col, root, display_type="ARROWS", display_size=0.05)
        right_grip_obj.location = blender_from_godot_vec(spec.right_grip_godot)
        r_rot_g = godot_euler_deg_to_rot3(spec.right_grip_euler_deg)
        r_rot_b = blender_from_godot_rot(r_rot_g)
        right_grip_obj.rotation_euler = r_rot_b.to_euler("XYZ")
        if spec.right_grip_elbow_pole is not None:
            right_grip_obj["elbow_pole"] = [float(c) for c in spec.right_grip_elbow_pole]

    blend_saved = None
    if save_blend:
        attach_reference_rig(ref_glb, left_grip_obj)
        blend_dir.mkdir(parents=True, exist_ok=True)
        blend_path = blend_dir / f"{name}.blend"
        bpy.ops.file.pack_all()
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=str(blend_path), compress=True)
        blend_saved = str(blend_path)

    summary = export_glb_and_view(
        name, root, output_root, mode="source", muzzle_flash_color=spec.muzzle_flash_color
    )
    if blend_saved is not None:
        summary["blend"] = blend_saved
    print(json.dumps(summary), flush=True)


def validate_blend_layout(name, root, spec, blend_path):
    """Refuse to overwrite modern weapon assets from stale pre-v2 .blend workfiles."""
    if spec is None:
        return
    raw_version = root.get("layout_version", 1)
    try:
        actual_version = int(raw_version)
    except (TypeError, ValueError):
        actual_version = 1
    regen_hint = (
        f"Regenerate '{blend_path.name}' first with: "
        f"--source-root <third_party_sources> --weapons {name} --save-blend"
    )
    if actual_version < spec.layout_version:
        raise ValueError(
            f"Stale .blend layout for '{name}' (found layout_version={actual_version}, "
            f"expected >= {spec.layout_version}). Refusing to overwrite weapons/{name}/. {regen_hint}"
        )
    export_objs, _muzzle, _left_grip, right_grip = collect_weapon_export_objects(root)
    names = {obj.name for obj in export_objs}
    if name == "gatling":
        missing = []
        if "BarrelCluster" not in names:
            missing.append("BarrelCluster")
        if right_grip is None:
            missing.append("RightGrip")
        if missing:
            raise ValueError(
                f"Incompatible gatling .blend missing required node(s): {', '.join(missing)}. {regen_hint}"
            )
    elif name == "rifle":
        mesh_objs = [o for o in export_objs if o.type == "MESH"]
        if mesh_objs:
            inv_root = root.matrix_world.inverted()
            pts = [inv_root @ (o.matrix_world @ v.co) for o in mesh_objs for v in o.data.vertices]
            lo, hi = bounds(pts)
            height_m = hi.z - lo.z
            length_m = hi.y - lo.y
            if height_m > 0.220 or length_m > 0.600:
                raise ValueError(
                    f"Incompatible rifle .blend bounds ({length_m * 1000:.1f}mm L x {height_m * 1000:.1f}mm H "
                    f"exceeds v2 compact rifle limit 600mm x 220mm). {regen_hint}"
                )


def export_from_blend(blend_path, output_root, weapon_name=None):
    bpy.ops.wm.open_mainfile(filepath=str(blend_path), load_ui=False, use_scripts=False)
    root = find_weapon_root()
    name = weapon_name or str(root.get("weapon_name", "")).strip() or blend_path.stem
    spec = WEAPONS.get(name)
    validate_blend_layout(name, root, spec, blend_path)
    summary = export_glb_and_view(
        name,
        root,
        output_root,
        mode="from_blend",
        muzzle_flash_color=spec.muzzle_flash_color if spec is not None else None,
    )
    summary["source_blend"] = str(blend_path)
    print(json.dumps(summary), flush=True)


def main():
    args = parse_args()
    if args.from_blend is not None:
        export_from_blend(args.from_blend, args.output_root, args.weapon_name)
        return
    for name in args.selected_weapons:
        export_weapon(
            name,
            WEAPONS[name],
            args.source_root,
            args.output_root,
            save_blend=args.save_blend,
            blend_dir=args.blend_dir,
            ref_glb=args.ref_glb,
        )


if __name__ == "__main__":
    main()
