# Copyright Francesco Di Blasi 2026 - All Rights Reserved

"""Verify the Inventory guide examples and capture their running Godot scenes."""

import argparse
import json
import re
import shutil
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True
from capture_visual_scripting import ADDON, DOCS, run_godot


DRAG_STAGES = ("drag_grab", "drag_preview", "drag_check", "backpack_with_drag")

FIGURES = (
    "quickstart-empty", "quickstart-model", "quickstart-placements", "quickstart-rotated", "quickstart", "quickstart-full",
    "quickstart-space-freed", "drag-grabbed", "drag-preview",
    "drag-blocked-preview", "radio-moved", "radio-blocked", "aid-station-full",
)


def lesson_blocks(lesson, count):
    source = (DOCS / "inventory" / f"{lesson}.mdx").read_text(encoding="utf-8")
    blocks = re.findall(r"```gdscript backpack\.gd\n(.*?)\n```", source, re.DOTALL)
    if len(blocks) != count:
        raise RuntimeError(f"{lesson} has {len(blocks)} backpack blocks. Expected {count}.")
    return blocks


def stage_backpack(project):
    """Save a runnable script after applying each guide step in order."""
    def save(stage, source):
        (project / f"{stage}.gd").write_text(source.rstrip() + "\n", encoding="utf-8")

    def insert_into_callback(source, next_method, lines):
        end = re.search(rf"\n+(?=func {next_method}\()", source)
        if not end:
            raise RuntimeError(f"Could not find the callback boundary before {next_method}.")
        return source[:end.start()] + "\n" + lines + source[end.start():]

    (empty, model, draw_call, drawing, pack_connect, packing, selection, selected_fill,
     rotating, rotate_connect, removing, remove_connect) = lesson_blocks("quickstart", 12)

    save("backpack_empty", empty)
    backpack_source = empty + "\n\n\n" + model
    save("backpack_model", backpack_source)
    backpack_source = insert_into_callback(backpack_source, "_rect_at", draw_call)
    backpack_source += "\n\n\n" + drawing
    save("backpack_items", backpack_source)
    backpack_source = insert_into_callback(backpack_source, "_pack", pack_connect)
    backpack_source += "\n\n\n" + packing
    save("backpack_pack", backpack_source)

    unselected_fill = '        draw_rect(tile, Color("#29716d"))'
    if backpack_source.count(unselected_fill) != 1:
        raise RuntimeError("Could not find the plain item fill before the selection step.")
    backpack_source = backpack_source.replace(unselected_fill, selected_fill) + "\n\n\n" + selection
    save("backpack_select", backpack_source)
    backpack_source = insert_into_callback(backpack_source, "_pack", rotate_connect) + "\n\n\n" + rotating
    save("backpack_rotate", backpack_source)
    backpack_source = insert_into_callback(backpack_source, "_pack", remove_connect) + "\n\n\n" + removing + "\n"
    save("backpack", backpack_source)
    for stage, block in zip(DRAG_STAGES, lesson_blocks("drag-and-drop", len(DRAG_STAGES))):
        if stage == "drag_preview":
            # The second lesson step adds one call to _get_drag_data, then appends the preview function.
            return_line = "    return drag\n"
            if backpack_source.count(return_line) != 1:
                raise RuntimeError("Expected a single return from the backpack drag callback.")
            backpack_source = backpack_source.replace(
                return_line, "    _show_drag_preview(item, drag.grab_offset)\n" + return_line
            )
        backpack_source += "\n\n" + block + "\n"
        save(stage, backpack_source)


def stage_examples(project, addon):
    """Extract the exact published scripts into a project with no demo assets."""
    shutil.copytree(addon, project / "addons" / "crimson-framework", ignore=shutil.ignore_patterns("~*.dll"))
    cache = project / ".godot"
    cache.mkdir()
    (cache / "extension_list.cfg").write_text(
        "res://addons/crimson-framework/crimson-framework.gdextension\n", encoding="utf-8"
    )
    (project / "project.godot").write_text(
        'config_version=5\n\n[application]\nconfig/name="Inventory guide fixtures"\n\n'
        '[rendering]\nrenderer/rendering_method="gl_compatibility"\n'
        'environment/defaults/default_clear_color=Color(0.064, 0.087, 0.114, 1)\n',
        encoding="utf-8",
    )
    (project / "aid_station.tscn").write_text(
        '[gd_scene format=3]\n\n[node name="AidStation" type="Node"]\n', encoding="utf-8"
    )
    stage_backpack(project)
    workflows_source = DOCS / "scripts" / "api-workflow-examples" / "gameplay.json"
    workflows = json.loads(workflows_source.read_text(encoding="utf-8"))
    [pickups] = [entry["code"] for entry in workflows if "GameConfig.methods.inventory" in entry["members"]]
    (project / "pickups.gd").write_text(pickups.rstrip() + "\n", encoding="utf-8")
    shutil.copyfile(DOCS / "scripts" / "inventory_guide_capture.gd", project / "run.gd")


def capture(engine, addon, destination):
    """Run all examples, require their outcomes, and publish the captured PNGs."""
    with tempfile.TemporaryDirectory(prefix="crimson-inventory-guide-") as directory:
        work = Path(directory)
        project = work / "project"
        images = work / "images"
        images.mkdir()
        stage_examples(project, addon)
        status, log = run_godot(
            engine, project, work, images, "--rendering-method", "gl_compatibility",
            "--resolution", "640x440", "--max-fps", "60", "--audio-driver", "Dummy",
            "--script", "res://run.gd",
        )
        if (status or "CRIMSON_INVENTORY_GUIDE_PASSED" not in log.splitlines()
                or any(line.lstrip().startswith(("ERROR:", "SCRIPT ERROR:")) for line in log.splitlines())):
            raise RuntimeError(log)

        destination.mkdir(parents=True, exist_ok=True)
        for figure in FIGURES:
            source = images / f"{figure}.png"
            shutil.copyfile(source, destination / source.name)
            print(destination / source.name)
        print(log)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path, help="Stock Godot 4.7 console executable")
    parser.add_argument("--addon", type=Path, default=ADDON)
    parser.add_argument("--output", type=Path, default=DOCS / "images/inventory")
    args = parser.parse_args()
    capture(args.godot.resolve(strict=True), args.addon.resolve(strict=True), args.output.resolve())


if __name__ == "__main__":
    main()
