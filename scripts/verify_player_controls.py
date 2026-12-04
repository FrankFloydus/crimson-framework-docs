# Copyright Francesco Di Blasi 2026 - All Rights Reserved

"""Render and verify the player-controller handbook examples in an isolated Godot project."""

import argparse
import re
import shutil
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True
from capture_visual_scripting import ADDON, DOCS, run_godot
from capture_visual_reference import verify_output


SNIPPETS = {
    "player-controls.mdx": ("player.gd", "lock_on_player.gd"),
    "input-maps.mdx": ("interact.gd", "bind_key.gd"),
    "scripted-movement.mdx": ("supply_drone.gd",),
}
SCRIPTS = DOCS / "scripts"
FIGURES = ("test-room.png", "input-map.png")


def stage_examples(project, addon):
    """Extract the published scripts and give them a clean project and matching addon."""
    for page, filenames in SNIPPETS.items():
        page_content = (DOCS / page).read_text(encoding="utf-8")
        for filename in filenames:
            match = re.search(rf"^```gdscript {re.escape(filename)}\n(.*?)^```$", page_content, re.MULTILINE | re.DOTALL)
            if match is None:
                raise ValueError(f"{page} is missing its {filename} script block.")
            (project / filename).write_text(match[1], encoding="utf-8")
    shutil.copytree(addon, project / "addons/crimson-framework", ignore=shutil.ignore_patterns("~*.dll"))
    (project / ".godot").mkdir()
    (project / ".godot/extension_list.cfg").write_text(
        "res://addons/crimson-framework/crimson-framework.gdextension\n", encoding="utf-8"
    )
    shutil.copyfile(SCRIPTS / "player_controls_examples.gd", project / "verify.gd")
    editor_plugin = project / "addons/handbook_capture"
    editor_plugin.mkdir()
    shutil.copyfile(SCRIPTS / "input_map_capture.gd", editor_plugin / "capture.gd")
    (editor_plugin / "plugin.cfg").write_text(
        '[plugin]\nname="Input Map Handbook Capture"\nscript="capture.gd"\n', encoding="utf-8"
    )
    (project / "project.godot").write_text(
        'config_version=5\n[application]\nconfig/name="Player Controls Handbook"\n'
        '[editor_plugins]\nenabled=PackedStringArray("res://addons/handbook_capture/plugin.cfg")\n'
        '[rendering]\nrenderer/rendering_method="gl_compatibility"\n', encoding="utf-8"
    )


def run_examples(engine, addon, image_dir):
    """Check the exact snippets, then capture the real editor and play view if requested."""
    with tempfile.TemporaryDirectory(prefix="crimson-controls-docs-") as directory:
        work = Path(directory)
        project = work / "project"
        capture = work / "capture"
        capture.mkdir()
        settings = work / "data/Godot"
        settings.mkdir(parents=True)
        (settings / "editor_settings-4.7.tres").write_text(
            '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
            'interface/editor/localization/editor_language = "en"\n'
            'interface/editor/appearance/display_scale = 2\n', encoding="utf-8"
        )
        project.mkdir()
        stage_examples(project, addon)
        status, log = run_godot(engine, project, work, capture, "--headless", "--fixed-fps", "60", "--script", "res://verify.gd")
        verify_output(status, log, "CRIMSON_PLAYER_CONTROLS_EXAMPLES_PASSED")
        if "Supply drone stopped after 4.0 m." not in log.splitlines():
            raise RuntimeError(log)
        print("Verified published walk, jump, lock-on, action, rebinding, and drone scripts.")
        if image_dir is None:
            return
        result = run_godot(
            engine, project, work, capture, "--rendering-method", "gl_compatibility", "--resolution", "1600x900",
            "--single-window", "--fixed-fps", "60", "--script", "res://verify.gd", "--", "--capture-room",
        )
        verify_output(*result, "CRIMSON_PLAYER_ROOM_CAPTURED")
        result = run_godot(
            engine, project, work, capture, "--editor", "--rendering-method", "gl_compatibility",
            "--resolution", "1920x1080", "--language", "en", "--single-window", "--max-fps", "60",
            "--dap-port", "38467", "--lsp-port", "38466",
        )
        verify_output(*result, "CRIMSON_INPUT_MAP_CAPTURED")
        image_dir.mkdir(parents=True, exist_ok=True)
        for filename in FIGURES:
            shutil.copyfile(capture / filename, image_dir / filename)
            print(image_dir / filename)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path, help="Stock Godot 4.7 console executable")
    parser.add_argument("--addon", type=Path, default=ADDON, help="Installed Crimson addon directory")
    parser.add_argument("--capture", action="store_true", help="Also capture and save the room and Input Map figures")
    options = parser.parse_args()
    run_examples(
        options.godot.resolve(strict=True), options.addon.resolve(strict=True),
        DOCS / "images/player-movement" if options.capture else None,
    )


if __name__ == "__main__":
    main()
