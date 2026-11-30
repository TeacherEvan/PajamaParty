"""Build three cheap, readable subterranean props and export them as GLBs.

Run headless: blender -b -P blender/pipeline/build_underground_props.py
Output: blender/exports/gltf/underground_kit/PROP_*.glb

Everything is original bureaucracy parody: shelf stacks, a filing cabinet and
a floating file that has achieved middle management. No real-world iconography.
"""
from __future__ import annotations

import os

import bpy

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "blender", "exports", "gltf", "underground_kit")


def material(name: str, rgba, metallic: float = 0.0, roughness: float = 0.75):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgba, 1.0)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*rgba, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    return mat


def clear_scene() -> None:
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)


def cube(name: str, loc, size, mat):
    bpy.ops.mesh.primitive_cube_add(location=loc)
    obj = bpy.context.object
    obj.name = name
    obj.scale = size
    obj.data.materials.append(mat)
    return obj


def export_group(name: str, objects) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_extras=True,
    )
    print("EXPORTED", path)


def build():
    os.makedirs(OUT, exist_ok=True)
    paper = material("MAT_paper_cream", (0.86, 0.82, 0.70))
    ink = material("MAT_ink_dark", (0.10, 0.13, 0.20))
    brass = material("MAT_brass_seal", (0.72, 0.52, 0.18), 0.65, 0.35)

    # PROP_archives_shelf_01 — four boards, twelve folders, one label plate.
    parts = []
    for i in range(4):
        parts.append(cube("shelf_board_%02d" % i, (0, 0, i * 0.34), (0.62, 0.24, 0.028), ink))
    for i in range(12):
        col = i % 6
        row = i // 6
        parts.append(cube(
            "folder_%02d" % i,
            (-0.36 + col * 0.145, 0.02, 0.19 + row * 0.34),
            (0.055, 0.18, 0.12),
            paper,
        ))
    parts.append(cube("label_plate", (0, 0.25, 1.12), (0.3, 0.02, 0.07), brass))
    export_group("PROP_archives_shelf_01", parts)
    clear_scene()

    # PROP_filing_cabinet_01 — a squat cabinet with three drawer faces.
    parts = [cube("cabinet_body", (0, 0, 0.45), (0.42, 0.32, 0.45), ink)]
    for i in range(3):
        parts.append(cube("drawer_%02d" % i, (0, 0.33, 0.18 + i * 0.27), (0.36, 0.02, 0.11), paper))
        parts.append(cube("handle_%02d" % i, (0, 0.35, 0.18 + i * 0.27), (0.10, 0.025, 0.02), brass))
    export_group("PROP_filing_cabinet_01", parts)
    clear_scene()

    # PROP_floating_file_01 — a file that has been promoted beyond physics.
    parts = [cube("file_body", (0, 0, 0), (0.36, 0.03, 0.28), paper)]
    parts.append(cube("file_tab", (0.18, 0, 0.16), (0.10, 0.035, 0.05), brass))
    parts.append(cube("stamp_seal", (0, 0.06, 0), (0.09, 0.03, 0.09), brass))
    export_group("PROP_floating_file_01", parts)
    clear_scene()


if __name__ == "__main__":
    build()
