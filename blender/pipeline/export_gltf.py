#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Batch glTF 2.0 exporter for the Prince Parody Blender pipeline.

Headless usage (from the repository root)::

    blender -b blender/sources/units.blend \
        -P blender/pipeline/export_gltf.py -- \
        --output-dir blender/exports/gltf --format GLB

Two export modes are supported:

``tag`` mode (default)
    Objects carrying the custom property ``export_group`` are grouped by that
    property's value and one file is written per group. This is the preferred
    mode for the Prince Parody asset kit: LOD copies inherit ``export_group``
    from their source object, so LOD0/LOD1/LOD2 stay in the same file.

``collection`` mode
    Triggered with ``--collections name1,name2``, ``--selected-collections``
    or ``--all-collections``. One file is written per collection.

Hidden objects (view-layer hidden, viewport hidden or render hidden) are
skipped. Modifiers are applied and materials are exported. LOD levels found in
each group are listed in the report. blender 3.x and 4.x are supported: the
script inspects the glTF operator's RNA to pick valid argument names.
"""

from __future__ import annotations

import argparse
import logging
import os
import re
import sys
from collections import OrderedDict

import bpy

# Configure logging
logging.basicConfig(
    level=logging.INFO,
    format="[%(levelname)s] %(message)s"
)
log = logging.getLogger("blender.pipeline.export_gltf")

DEFAULT_TAG_KEY = "export_group"
LOD_SUFFIXES = ("_LOD3", "_LOD2", "_LOD1", "_LOD0")
EXPORTABLE_TYPES = {"MESH", "ARMATURE", "EMPTY", "CURVE", "FONT", "SURFACE", "META"}

# glTF exporter argument names that were renamed between Blender 2.8x/3.x and 4.x.
ARG_ALIASES = {
    "use_selection": ("use_selection", "export_selected"),
    "use_visible": ("use_visible", "export_visible"),
    "use_renderable": ("use_renderable", "export_renderable"),
    "use_active_collection": ("use_active_collection", "export_active_collection"),
}


# ---------------------------------------------------------------------------
# argument parsing
# ---------------------------------------------------------------------------
def script_args(argv=None):
    """Return only the script arguments, stripping Blender's own CLI flags."""
    if argv is not None:
        return list(argv)
    argv = list(sys.argv)
    if "--" in argv:
        return argv[argv.index("--") + 1:]
    # No separator: skip Blender's arguments up to the -P script path, or,
    # when invoked with plain python, simply use sys.argv[1:].
    for index, token in enumerate(argv):
        if token.endswith(".py"):
            return argv[1:] if index == 0 else argv[index + 1:]
    return []


def parse_args(argv=None):
    parser = argparse.ArgumentParser(
        description="Batch-export Prince Parody assets to glTF 2.0."
    )
    parser.add_argument(
        "--output-dir", default=None,
        help="Destination directory (default: $PRINCE_PARODY_EXPORT_DIR, "
             "else <blend dir>/exports/gltf).",
    )
    parser.add_argument(
        "--format", default="GLB",
        choices=("GLB", "GLTF_SEPARATE", "GLTF_EMBEDDED"),
        help="glTF container format (default: GLB).",
    )
    parser.add_argument(
        "--tag-key", default=DEFAULT_TAG_KEY,
        help="Object custom property used to group exports (default: export_group).",
    )
    parser.add_argument(
        "--collections", default=None,
        help="Comma-separated collection names to export (switches to collection mode).",
    )
    parser.add_argument(
        "--selected-collections", action="store_true",
        help="Export collections selected in the outliner (fallback: collections "
             "of the selected objects).",
    )
    parser.add_argument(
        "--all-collections", action="store_true",
        help="Export every scene collection as its own file.",
    )
    parser.add_argument(
        "--only-selected", action="store_true",
        help="In tag mode, consider only currently selected objects.",
    )
    parser.add_argument(
        "--dry-run", action="store_true",
        help="Print the export plan without writing files.",
    )
    parser.add_argument(
        "--report-file", default=None,
        help="Optional path to also write the text report.",
    )
    return parser.parse_args(script_args(argv))


# ---------------------------------------------------------------------------
# scene helpers
# ---------------------------------------------------------------------------
def is_exportable(obj):
    """True when an object is visible and of an exportable type."""
    if obj is None or obj.type not in EXPORTABLE_TYPES:
        return False
    for attr in ("hide_viewport", "hide_render"):
        if getattr(obj, attr, False):
            return False
    try:
        if obj.hide_get():
            return False
    except Exception as exc:
        print("WARNING: export_gltf.is_exportable.hide_get: %s: %s"
              % (type(exc).__name__, exc))
    try:
        if not obj.visible_get():
            return False
    except Exception as exc:
        print("WARNING: export_gltf.is_exportable.visible_get: %s: %s"
              % (type(exc).__name__, exc))
    return True


def scene_objects():
    scene = bpy.context.scene
    return list(scene.objects) if scene is not None else []


def selected_collections():
    """Best-effort collection selection (outliner selection is not stable in bpy)."""
    found = []
    selected_ids = getattr(bpy.context, "selected_ids", None)
    if selected_ids:
        for data_block in selected_ids:
            if isinstance(data_block, bpy.types.Collection) and data_block not in found:
                found.append(data_block)
    if not found:
        for obj in getattr(bpy.context, "selected_objects", []):
            for collection in obj.users_collection:
                if collection not in found:
                    found.append(collection)
    return found


def sanitize_stem(name):
    """Turn an arbitrary group name into a safe file stem."""
    stem = re.sub(r"[^A-Za-z0-9_-]+", "_", (name or "").strip()).strip("_")
    return stem or "export"


def lod_level(name):
    """Return a LOD suffix for a name, defaulting to LOD0."""
    for suffix in LOD_SUFFIXES:
        if name.endswith(suffix):
            return suffix
    return "_LOD0"


def collect_tag_groups(objects, tag_key):
    groups = OrderedDict()
    untagged = []
    for obj in objects:
        if tag_key not in obj:
            untagged.append(obj)
            continue
        value = obj.get(tag_key)
        key = "" if value is None else str(value).strip()
        if not key:
            untagged.append(obj)
            continue
        groups.setdefault(key, []).append(obj)
    return groups, untagged


def collect_collection_groups(args):
    groups = OrderedDict()
    missing = []
    if args.collections:
        for name in [n.strip() for n in args.collections.split(",") if n.strip()]:
            collection = bpy.data.collections.get(name)
            if collection is None:
                missing.append(name)
            else:
                groups[collection.name] = [
                    obj for obj in collection.all_objects if is_exportable(obj)
                ]
    elif args.all_collections:
        for collection in bpy.data.collections:
            objects = [obj for obj in collection.all_objects if is_exportable(obj)]
            if objects:
                groups[collection.name] = objects
    else:
        for collection in selected_collections():
            objects = [obj for obj in collection.all_objects if is_exportable(obj)]
            if objects:
                groups[collection.name] = objects
    return groups, missing


# ---------------------------------------------------------------------------
# exporter configuration
# ---------------------------------------------------------------------------
def gltf_operator_props():
    try:
        return {
            prop.identifier: prop
            for prop in bpy.ops.export_scene.gltf.get_rna_type().properties
        }
    except Exception:
        return {}


def build_gltf_kwargs(filepath, fmt, props):
    """Build an operator kwargs dict compatible with the installed Blender."""
    kwargs = {"filepath": filepath}

    # Container format: fall back if the requested enum member does not exist.
    fmt_prop = props.get("export_format")
    if fmt_prop is not None and fmt_prop.type == "ENUM":
        valid = [item.identifier for item in fmt_prop.enum_items]
        if valid and fmt not in valid:
            fmt = "GLB" if "GLB" in valid else valid[0]
    kwargs["export_format"] = fmt

    def put(key, value):
        candidates = ARG_ALIASES.get(key, (key,))
        for candidate in candidates:
            if not props or candidate in props:
                kwargs[candidate] = value
                return

    put("use_selection", True)
    put("export_apply", True)             # apply modifiers
    put("export_yup", True)               # Blender Z-up -> glTF Y-up
    put("export_extras", True)            # keep custom props (export_group etc.)
    put("export_animations", True)
    put("export_cameras", False)
    put("export_lights", False)
    put("use_visible", False)             # we pre-filter ourselves
    put("use_renderable", False)
    put("use_active_collection", False)

    mat_prop = props.get("export_materials")
    if mat_prop is not None:
        if mat_prop.type == "ENUM":
            valid = [item.identifier for item in mat_prop.enum_items]
            kwargs["export_materials"] = "EXPORT" if "EXPORT" in valid else (
                valid[0] if valid else "EXPORT"
            )
        elif mat_prop.type == "BOOLEAN":
            kwargs["export_materials"] = True
    else:
        kwargs["export_materials"] = "EXPORT"

    return kwargs


def ensure_object_mode():
    try:
        active = bpy.context.object
        if active is not None and active.mode != "OBJECT":
            bpy.ops.object.mode_set(mode="OBJECT")
    except Exception as exc:
        print("  [warn] could not enforce Object mode: {0}".format(exc))


def select_only(objects):
    ensure_object_mode()
    try:
        bpy.ops.object.select_all(action="DESELECT")
    except Exception as exc:
        print("  [warn] select_all failed: {0}".format(exc))
    for obj in objects:
        try:
            obj.select_set(True)
        except Exception as exc:
            print("WARNING: export_gltf.select_only.select_set: %s: %s"
                  % (type(exc).__name__, exc))
    if objects:
        try:
            bpy.context.view_layer.objects.active = objects[0]
        except Exception as exc:
            print("WARNING: export_gltf.select_only.active_object: %s: %s"
                  % (type(exc).__name__, exc))


def resolve_output_dir(cli_value):
    if cli_value:
        return os.path.abspath(os.path.expanduser(cli_value))
    env_value = os.environ.get("PRINCE_PARODY_EXPORT_DIR")
    if env_value:
        return os.path.abspath(os.path.expanduser(env_value))
    blend_dir = os.path.dirname(bpy.data.filepath)
    if not blend_dir:
        blend_dir = os.getcwd()
    return os.path.join(blend_dir, "exports", "gltf")


def extension_for(fmt):
    return ".glb" if fmt == "GLB" else ".gltf"


# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------
def main(argv=None):
    args = parse_args(argv)
    output_dir = resolve_output_dir(args.output_dir)
    props = gltf_operator_props()
    objects = [obj for obj in scene_objects() if is_exportable(obj)]

    lines = []
    def say(text=""):
        print(text)
        lines.append(text)

    say("=" * 72)
    say("Prince Parody — glTF batch export")
    say("=" * 72)
    say("Blender version : {0}".format(bpy.app.version_string))
    say("Scene           : {0}".format(bpy.context.scene.name if bpy.context.scene else "<none>"))
    say("Output dir      : {0}".format(output_dir))
    say("Format          : {0}".format(args.format))
    say("Dry run         : {0}".format(args.dry_run))

    if not objects:
        say("[warn] no exportable objects found in the scene")

    collection_mode = bool(
        args.collections or args.selected_collections or args.all_collections
    )
    if collection_mode:
        groups, missing = collect_collection_groups(args)
        say("Mode            : collection")
        for name in missing:
            say("[warn] collection not found: {0}".format(name))
    else:
        pool = [o for o in objects if o.select_get()] if args.only_selected else objects
        groups, untagged = collect_tag_groups(pool, args.tag_key)
        say("Mode            : tag ({0})".format(args.tag_key))
        if untagged:
            say("[info] {0} object(s) without '{1}' skipped".format(
                len(untagged), args.tag_key
            ))
        if not groups and pool:
            say("[warn] no tagged groups; exporting all eligible objects as one file")
            groups = {"scene_export": pool}

    if not groups:
        say("[warn] nothing to export")
        report = "\n".join(lines)
        if args.report_file:
            with open(args.report_file, "w", encoding="utf-8") as handle:
                handle.write(report + "\n")
        return 0

    if not args.dry_run:
        try:
            os.makedirs(output_dir, exist_ok=True)
        except OSError as exc:
            say("[error] cannot create output dir: {0}".format(exc))
            return 1

    ext = extension_for(args.format)
    failures = 0
    say("-" * 72)
    for group_name, group_objects in groups.items():
        file_name = sanitize_stem(group_name) + ext
        file_path = os.path.join(output_dir, file_name)
        lods = OrderedDict()
        for obj in group_objects:
            level = lod_level(obj.name)
            lods[level] = lods.get(level, 0) + 1
        lod_text = ", ".join(
            "{0}x{1}".format(key, count) for key, count in lods.items()
        )
        say("{0}  <- {1} object(s) [{2}]".format(file_name, len(group_objects), lod_text))
        if args.dry_run:
            continue
        select_only(group_objects)
        kwargs = build_gltf_kwargs(file_path, args.format, props)
        try:
            result = bpy.ops.export_scene.gltf(**kwargs)
            if "FINISHED" not in result:
                raise RuntimeError("operator returned {0}".format(result))
            size = os.path.getsize(file_path) if os.path.exists(file_path) else 0
            say("    ok ({0} bytes)".format(size))
        except Exception as exc:
            failures += 1
            say("    [error] export failed: {0}".format(exc))

    say("-" * 72)
    say("Files planned/written: {0}".format(len(groups)))
    say("Failures: {0}".format(failures))
    say("=" * 72)

    report = "\n".join(lines)
    if args.report_file:
        try:
            with open(args.report_file, "w", encoding="utf-8") as handle:
                handle.write(report + "\n")
        except OSError as exc:
            print("[warn] could not write report file: {0}".format(exc))
    return 1 if failures else 0


if __name__ == "__main__":
    main()
