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

import bpy
from mathutils import Matrix, Vector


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


TOON_KIT = "quaternius/toon-shooter-game-kit/Guns/glTF"
TOON_LICENSE = "https://quaternius.com/packs/toonshootergamekit.html"
WEAPONS = {
    "rifle": Weapon(
        f"{TOON_KIT}/AK.gltf", TOON_LICENSE,
        (-1, 0, 0), (0.052, 0.0, -0.010), (-1.02739, 0.00233, 0.24548),
        0.72, (1.0, 0.40, 0.055),
        left_grip_godot=(-0.020, 0.104, -0.285),
        left_grip_euler_deg=(6.0, 4.0, 42.0),
        left_grip_tightness=0.30,
    ),
    "shotgun": Weapon(
        f"{TOON_KIT}/Shotgun.gltf", TOON_LICENSE,
        (-1, 0, 0), (-0.068, 0.0, -0.018), (-1.24991, 0.00048, 0.097),
        0.77, (1.0, 0.21, 0.065),
        left_grip_godot=(-0.008, 0.005, -0.235),
        left_grip_euler_deg=(4.0, 8.0, 46.0),
        left_grip_tightness=0.40,
    ),
    "gatling": Weapon(
        "Mini gun.blend", "https://opengameart.org/content/gatlingmini-gun",
        (0, -1, 0), (0.0, 3.48, -1.14), (0.0, -5.34708, 0.0),
        0.68, (1.0, 0.54, 0.10),
        left_grip_godot=(-0.055, 0.125, -0.175),
        left_grip_euler_deg=(10.0, 12.0, 26.0),
        left_grip_tightness=0.55,
    ),
    "laser": Weapon(
        "ak-rifle_version_2_.blend", "https://opengameart.org/content/akira-laser-rifle-st-001",
        (0, -1, 0), (-1.19986, 1.84, -0.69), (-1.19986, -3.99837, 0.0),
        0.74, (0.055, 0.77, 1.0), mesh_name="rifle1",
        left_grip_godot=(-0.008, 0.022, -0.230),
        left_grip_euler_deg=(5.0, 8.0, 46.0),
        left_grip_tightness=0.35,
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
                    left_grip_origin=None, left_grip_rot3=None, left_grip_meta=None):
    blocks = [
        "[gd_scene format=3]",
        f'[ext_resource type="PackedScene" path="res://weapons/{name}/{name}.glb" id="1"]',
        f'[node name="{name.title()}View" type="Node3D"]',
        '[node name="Model" parent="." instance=ExtResource("1")]',
        format_marker_block("Muzzle", muzzle_origin, muzzle_rot3),
    ]
    if left_grip_origin is not None:
        blocks.append(format_marker_block(
            "LeftGrip", left_grip_origin, left_grip_rot3, left_grip_meta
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

    def walk(node):
        nonlocal muzzle, left_grip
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
        for child in node.children:
            walk(child)

    walk(root)
    return export_objs, muzzle, left_grip


def relative_godot_transform(root, marker):
    rel = root.matrix_world.inverted() @ marker.matrix_world
    loc, quat, _scale = rel.decompose()
    origin_godot = godot_from_blender_vec(loc)
    rot3_godot = godot_from_blender_rot(quat.to_matrix())
    return origin_godot, rot3_godot


def export_glb_and_view(name, root, output_root, *, mode="source"):
    bpy.context.view_layer.update()
    export_objs, muzzle_obj, left_grip_obj = collect_weapon_export_objects(root)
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

    # A bevel can move the extreme vertices. Fit the exported silhouette too.
    low, high = bounds(vertex.co + part.location
                       for part in root.children for vertex in part.data.vertices)
    final_scale = spec.length / (high.y - low.y)
    for part in root.children:
        part.data.transform(Matrix.Scale(final_scale, 4))
        part.location *= final_scale
    low, high = low * final_scale, high * final_scale
    muzzle *= scale * final_scale

    muzzle_obj = create_empty("Muzzle", weapon_col, root, display_type="SINGLE_ARROW", display_size=0.05)
    muzzle_obj.location = Vector((muzzle.x, high.y, muzzle.z))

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

    blend_saved = None
    if save_blend:
        attach_reference_rig(ref_glb, left_grip_obj)
        blend_dir.mkdir(parents=True, exist_ok=True)
        blend_path = blend_dir / f"{name}.blend"
        bpy.ops.file.pack_all()
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=str(blend_path), compress=True)
        blend_saved = str(blend_path)

    summary = export_glb_and_view(name, root, output_root, mode="source")
    if blend_saved is not None:
        summary["blend"] = blend_saved
    print(json.dumps(summary), flush=True)


def export_from_blend(blend_path, output_root, weapon_name=None):
    bpy.ops.wm.open_mainfile(filepath=str(blend_path), load_ui=False, use_scripts=False)
    root = find_weapon_root()
    name = weapon_name or str(root.get("weapon_name", "")).strip() or blend_path.stem
    summary = export_glb_and_view(name, root, output_root, mode="from_blend")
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
