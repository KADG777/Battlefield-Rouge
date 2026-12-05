r"""Build four Crystal weapon views from the local CC0 author meshes.

Blender 5.2:
    blender --background --factory-startup --disable-autoexec --python-exit-code 1 \
      --python tools/blender_crystal_weapons.py -- --source-root /absolute/third_party_sources

On WSL with Blender.exe, pass Windows paths (wslpath -w). Source landmarks
are in Blender world space. Output coordinates are Godot metres, +Y up and
-Z forward. The view origin is the source grip centre, with one direct Muzzle.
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


TOON_KIT = "quaternius/toon-shooter-game-kit/Guns/glTF"
TOON_LICENSE = "https://quaternius.com/packs/toonshootergamekit.html"
WEAPONS = {
    "rifle": Weapon(
        f"{TOON_KIT}/AK.gltf", TOON_LICENSE,
        (-1, 0, 0), (0.052, 0.0, -0.010), (-1.02739, 0.00233, 0.24548),
        0.72, (1.0, 0.40, 0.055),
    ),
    "shotgun": Weapon(
        f"{TOON_KIT}/Shotgun.gltf", TOON_LICENSE,
        (-1, 0, 0), (-0.068, 0.0, -0.018), (-1.24991, 0.00048, 0.097),
        0.77, (1.0, 0.21, 0.065),
    ),
    "gatling": Weapon(
        "Mini gun.blend", "https://opengameart.org/content/gatlingmini-gun",
        (0, -1, 0), (0.0, 3.48, -1.14), (0.0, -5.34708, 0.0),
        0.68, (1.0, 0.54, 0.10),
    ),
    "laser": Weapon(
        "ak-rifle_version_2_.blend", "https://opengameart.org/content/akira-laser-rifle-st-001",
        (0, -1, 0), (-1.19986, 1.84, -0.69), (-1.19986, -3.99837, 0.0),
        0.74, (0.055, 0.77, 1.0), mesh_name="rifle1",
    ),
}


def parse_args():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--source-root", required=True, type=Path)
    parser.add_argument("--output-root", type=Path,
                        default=Path(__file__).resolve().parents[1] / "weapons")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    if not args.source_root.is_absolute():
        parser.error("--source-root must be absolute")
    for spec in WEAPONS.values():
        source = args.source_root / spec.source
        if not source.is_file():
            parser.error(f"Missing CC0 source {source}")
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


def export_weapon(name, spec, source_root, output_root):
    source = source_root / spec.source
    parts, muzzle = import_parts(source, spec)
    low, high = bounds(vertex.co + pivot for _, mesh, pivot in parts for vertex in mesh.vertices)
    if high.y - low.y < 1e-8 or muzzle.y <= 0:
        raise ValueError(f"Invalid forward axis or landmarks for {name}")
    scale = spec.length / (high.y - low.y)
    low, high = low * scale, high * scale

    collection = bpy.context.scene.collection
    root = bpy.data.objects.new(f"{name.title()}Crystal", None)
    collection.objects.link(root)
    root["origin"] = "grip_center"
    root["source_url"] = spec.source_url
    root["source_license"] = "CC0-1.0"
    root["source_sha256"] = sha256(source.read_bytes()).hexdigest()

    materials = crystal_materials(spec.energy)
    for part_name, mesh, pivot in parts:
        mesh.transform(Matrix.Scale(scale, 4))
        mesh.update()
        obj = bpy.data.objects.new(part_name, mesh)
        collection.objects.link(obj)
        obj.parent = root
        obj.location = pivot * scale
        style_part(obj, materials, low, high, spec.length)
    # A bevel can move the extreme vertices. Fit the exported silhouette too.
    low, high = bounds(vertex.co + part.location
                       for part in root.children for vertex in part.data.vertices)
    final_scale = spec.length / (high.y - low.y)
    triangles = 0
    for part in root.children:
        part.data.transform(Matrix.Scale(final_scale, 4))
        part.location *= final_scale
        triangles += len(part.data.polygons)
    low, high = low * final_scale, high * final_scale
    muzzle *= scale
    muzzle *= final_scale
    muzzle_godot = (muzzle.x, muzzle.z, -high.y)
    marker = ", ".join(f"{component:.6f}" for component in muzzle_godot)
    destination = output_root / name
    destination.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(prefix=".crystal-", dir=destination) as temp:
        stage = Path(temp)
        model = stage / f"{name}.glb"
        view = stage / f"{name}_view.tscn"
        bpy.ops.export_scene.gltf(
            filepath=str(model), export_format="GLB", export_yup=True,
            export_extras=True, export_animations=False,
            export_cameras=False, export_lights=False,
        )
        view.write_text(
            f'''[gd_scene format=3]

[ext_resource type="PackedScene" path="res://weapons/{name}/{name}.glb" id="1"]

[node name="{name.title()}View" type="Node3D"]

[node name="Model" parent="." instance=ExtResource("1")]

[node name="Muzzle" type="Marker3D" parent="."]
position = Vector3({marker})
''',
            encoding="utf-8", newline="\n",
        )
        model.replace(destination / model.name)
        view.replace(destination / view.name)

    print(json.dumps({
        "weapon": name,
        "triangles": triangles,
        "bounds_size_godot_m": [high.x - low.x, high.z - low.z, high.y - low.y],
        "muzzle_godot_m": muzzle_godot,
    }), flush=True)


def main():
    args = parse_args()
    for name, spec in WEAPONS.items():
        export_weapon(name, spec, args.source_root, args.output_root)


if __name__ == "__main__":
    main()
