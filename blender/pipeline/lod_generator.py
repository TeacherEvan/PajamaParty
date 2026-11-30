#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Generate decimated LOD copies for Prince Parody mesh assets.

Headless usage (from the repository root)::

    blender -b blender/sources/units.blend \
        -P blender/pipeline/lod_generator.py -- --replace

For every eligible mesh object ``NAME`` this creates:

    NAME_LOD1   (50% of the original polygon count)
    NAME_LOD2   (25% of the original polygon count)

Materials, transforms, custom properties (including ``export_group``) and
collection membership are preserved. Existing LOD objects are skipped unless
``--replace`` is given, which makes regeneration deterministic and safe.

LOD objects already named ``*_LOD0/1/2/3`` are never used as sources, so the
script is safe to run twice.
"""

from __future__ import annotations

import argparse
import re
import sys

import bpy

DEFAULT_LOD1_SUFFIX = "_LOD1"
DEFAULT_LOD2_SUFFIX = "_LOD2"
DEFAULT_RATIO1 = 0.50
DEFAULT_RATIO2 = 0.25
LOD_SUFFIXES = ("_LOD0", "_LOD1", "_LOD2", "_LOD3")
DUP_SUFFIX_RE = re.compile(r"\.\d{3}$")


# ---------------------------------------------------------------------------
# argument parsing
# ---------------------------------------------------------------------------
def script_args(argv=None):
    if argv is not None:
        return list(argv)
    argv = list(sys.argv)
    if "--" in argv:
        return argv[argv.index("--") + 1:]
    for index, token in enumerate(argv):
        if token.endswith(".py"):
            return argv[1:] if index == 0 else argv[index + 1:]
    return []


def parse_args(argv=None):
    parser = argparse.ArgumentParser(
        description="Create LOD1/LOD2 decimated copies of mesh objects."
    )
    parser.add_argument(
        "--ratio1", type=float, default=DEFAULT_RATIO1,
        help="LOD1 decimate ratio (default: 0.50).",
    )
    parser.add_argument(
        "--ratio2", type=float, default=DEFAULT_RATIO2,
        help="LOD2 decimate ratio (default: 0.25).",
    )
    parser.add_argument(
        "--replace", action="store_true",
        help="Delete and regenerate LOD objects that already exist.",
    )
    parser.add_argument(
        "--only-selected", action="store_true",
        help="Limit generation to selected mesh objects.",
    )
    parser.add_argument(
        "--min-polys", type=int, default=0,
        help="Skip source meshes with fewer polygons than this (default: 0).",
    )
    parser.add_argument(
        "--dry-run", action="store_true",
        help="Print what would be generated without changing the scene.",
    )
    return parser.parse_args(script_args(argv))


# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------
def is_lod_object(obj):
    return any(obj.name.endswith(suffix) for suffix in LOD_SUFFIXES)


def base_name(obj):
    """Strip Blender's .001 duplication tag and any LOD suffix."""
    name = DUP_SUFFIX_RE.sub("", obj.name)
    for suffix in LOD_SUFFIXES:
        if name.endswith(suffix):
            return name[: -len(suffix)]
    return name


def is_visible(obj):
    for attr in ("hide_viewport", "hide_render"):
        if getattr(obj, attr, False):
            return False
    try:
        if obj.hide_get():
            return False
    except Exception as exc:
        print("WARNING: lod_generator.is_visible.hide_get: %s: %s"
              % (type(exc).__name__, exc))
    try:
        if not obj.visible_get():
            return False
    except Exception as exc:
        print("WARNING: lod_generator.is_visible.visible_get: %s: %s"
              % (type(exc).__name__, exc))
    return True


def ensure_object_mode():
    try:
        active = bpy.context.object
        if active is not None and active.mode != "OBJECT":
            bpy.ops.object.mode_set(mode="OBJECT")
    except Exception as exc:
        print("  [warn] could not enforce Object mode: {0}".format(exc))


def activate(obj):
    ensure_object_mode()
    try:
        bpy.ops.object.select_all(action="DESELECT")
    except Exception as exc:
        print("  [warn] select_all failed: {0}".format(exc))
    try:
        obj.hide_set(False)
    except Exception as exc:
        print("WARNING: lod_generator.activate.hide_set: %s: %s"
              % (type(exc).__name__, exc))
    try:
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
    except Exception as exc:
        print("  [warn] could not activate {0}: {1}".format(obj.name, exc))


def copy_custom_properties(source, target):
    for key in source.keys():
        if key in ("_RNA_UI", "cycles"):
            continue
        try:
            target[key] = source[key]
        except Exception as exc:
            print("WARNING: lod_generator.copy_custom_properties: %s: %s"
                  % (type(exc).__name__, exc))


def link_to_collections(source, target):
    linked = False
    for collection in source.users_collection:
        try:
            collection.objects.link(target)
            linked = True
        except RuntimeError as exc:
            print("WARNING: lod_generator.link_to_collections.link: %s: %s"
                  % (type(exc).__name__, exc))  # already linked
    if not linked and bpy.context.scene is not None:
        try:
            bpy.context.scene.collection.objects.link(target)
        except RuntimeError as exc:
            print("WARNING: lod_generator.link_to_collections.scene_link: %s: %s"
                  % (type(exc).__name__, exc))


def poly_count(obj):
    try:
        return len(obj.data.polygons)
    except Exception:
        return 0


def create_lod(source, suffix, ratio, replace=False, dry_run=False):
    """Create (or replace) one decimated LOD copy. Returns (status, before, after)."""
    target_name = base_name(source) + suffix
    existing = bpy.data.objects.get(target_name)

    if existing is not None and not replace:
        return "skipped (exists)", poly_count(existing), poly_count(existing)

    if dry_run:
        return "planned", poly_count(source), int(poly_count(source) * ratio)

    if existing is not None:
        try:
            bpy.data.objects.remove(existing, do_unlink=True)
        except Exception as exc:
            return "error removing old LOD: {0}".format(exc), 0, 0

    try:
        target = source.copy()
        target.data = source.data.copy()
    except Exception as exc:
        return "error copying object: {0}".format(exc), 0, 0

    target.name = target_name
    try:
        target.data.name = target_name + "_MESH"
    except Exception as exc:
        print("WARNING: lod_generator.create_lod.mesh_name: %s: %s"
              % (type(exc).__name__, exc))

    link_to_collections(source, target)
    try:
        target.matrix_world = source.matrix_world.copy()
    except Exception as exc:
        print("WARNING: lod_generator.create_lod.matrix_world: %s: %s"
              % (type(exc).__name__, exc))
    copy_custom_properties(source, target)

    # Object-copy normally preserves material slots; this is a belt-and-braces
    # fallback for meshes whose materials are stored as object-linked data.
    if not target.data.materials:
        materials = list(source.data.materials) or [
            slot.material for slot in source.material_slots if slot.material
        ]
        for material in materials:
            try:
                target.data.materials.append(material)
            except Exception as exc:
                print("WARNING: lod_generator.create_lod.material_append: %s: %s"
                      % (type(exc).__name__, exc))

    before = poly_count(target)
    activate(target)

    try:
        bpy.ops.object.modifier_add(type="DECIMATE")
        modifier = None
        for candidate in target.modifiers:
            if candidate.type == "DECIMATE":
                modifier = candidate
        if modifier is None:
            raise RuntimeError("DECIMATE modifier was not added")
        modifier.ratio = min(1.0, max(0.0, ratio))
        if hasattr(modifier, "use_collapse_triangulate"):
            modifier.use_collapse_triangulate = True
        result = bpy.ops.object.modifier_apply(modifier=modifier.name)
        if "FINISHED" not in result:
            raise RuntimeError("modifier_apply returned {0}".format(result))
    except Exception as exc:
        return "error decimating: {0}".format(exc), before, poly_count(target)

    return "created", before, poly_count(target)


# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------
def main(argv=None):
    args = parse_args(argv)
    ratios = (
        (DEFAULT_LOD1_SUFFIX, args.ratio1),
        (DEFAULT_LOD2_SUFFIX, args.ratio2),
    )

    print("=" * 72)
    print("Prince Parody — LOD generator")
    print("=" * 72)
    print("Blender version : {0}".format(bpy.app.version_string))
    print("Scene           : {0}".format(
        bpy.context.scene.name if bpy.context.scene else "<none>"
    ))
    print("Ratios          : LOD1={0:.2f} LOD2={1:.2f}".format(args.ratio1, args.ratio2))
    print("Replace existing: {0}".format(args.replace))
    print("Dry run         : {0}".format(args.dry_run))

    scene = bpy.context.scene
    sources = []
    if scene is not None:
        for obj in scene.objects:
            if obj.type != "MESH" or is_lod_object(obj) or not is_visible(obj):
                continue
            if args.only_selected and not obj.select_get():
                continue
            if poly_count(obj) < args.min_polys:
                continue
            sources.append(obj)

    created = skipped = errors = 0
    print("-" * 72)
    for obj in sources:
        for suffix, ratio in ratios:
            status, before, after = create_lod(
                obj, suffix, ratio, replace=args.replace, dry_run=args.dry_run
            )
            print("{0}{1}: {2} -> {3} tris [{4}]".format(
                base_name(obj), suffix, before, after, status
            ))
            if status == "created" or status == "planned":
                created += 1
            elif status.startswith("error"):
                errors += 1
                print("    [error] {0}".format(status))
            else:
                skipped += 1

    print("-" * 72)
    print("Sources considered : {0}".format(len(sources)))
    print("LODs created       : {0}".format(created))
    print("LODs skipped       : {0}".format(skipped))
    print("Errors             : {0}".format(errors))
    print("=" * 72)
    return 1 if errors else 0


if __name__ == "__main__":
    main()
