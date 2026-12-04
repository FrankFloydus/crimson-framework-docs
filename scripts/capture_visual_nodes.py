# Copyright Francesco Di Blasi 2026 - All Rights Reserved

"""Capture the Visual Scripting node reference from an isolated stock Godot editor."""

import argparse
import shutil
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True
from capture_visual_scripting import ADDON, DOCS, run_godot


SCRIPTS = DOCS / "scripts"
BATCH_PORTS = {
    "flow": 38540, "values": 38550, "godot": 38560, "graph": 38570,
    "lifecycle": 38610, "pin_legend": 38620,
}
CAPTURE_DESTINATION = DOCS / "images/visual-scripting/nodes"
CAPTURE_MARKER = "CRIMSON_NODE_CARDS_CAPTURED"


def capture_nodes(engine, addon, destination, batch):
    """Stage the provider and capture plugin in a disposable project, then publish its PNGs."""
    with tempfile.TemporaryDirectory(prefix=f"crimson-node-{batch}-") as directory:
        work = Path(directory)
        capture = work / "capture"
        capture.mkdir()
        settings = work / "data" / "Godot"
        settings.mkdir(parents=True)
        (settings / "editor_settings-4.7.tres").write_text(
            '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
            'interface/editor/localization/editor_language = "en"\n'
            'interface/editor/appearance/display_scale = 2\n', encoding="utf-8"
        )
        project = work / "project"
        plugin = project / "addons" / "node_capture"
        plugin.mkdir(parents=True)
        shutil.copytree(addon, project / "addons" / "crimson-framework", ignore=shutil.ignore_patterns("~*.dll"))
        shutil.copyfile(SCRIPTS / "visual_node_capture.gd", plugin / "capture.gd")
        shutil.copyfile(SCRIPTS / f"visual_node_{batch}.gd", plugin / "examples.gd")
        (plugin / "plugin.cfg").write_text(
            '[plugin]\n\nname="Visual Script Node Capture"\nscript="capture.gd"\n', encoding="utf-8"
        )
        (project / "project.godot").write_text(
            'config_version=5\n\n[application]\nconfig/name="Crimson Visual Scripting Node Reference"\n\n'
            '[editor_plugins]\nenabled=PackedStringArray("res://addons/node_capture/plugin.cfg")\n\n'
            '[rendering]\nrenderer/rendering_method="gl_compatibility"\n', encoding="utf-8"
        )
        port = BATCH_PORTS[batch]
        exit_code, log = run_godot(
            engine, project, work, capture, "--editor", "--rendering-method", "gl_compatibility",
            "--resolution", "1920x1080", "--language", "en", "--single-window", "--max-fps", "60",
            "--lsp-port", str(port), "--dap-port", str(port + 1),
            "--debug-server", f"tcp://127.0.0.1:{port + 2}",
        )
        images = sorted(capture.glob("*.png"))
        expected_marker = f"{CAPTURE_MARKER} {len(images)}"
        if exit_code or not images or expected_marker not in log.splitlines() or any(
            line.lstrip().startswith(("SCRIPT ERROR:", "ERROR:")) for line in log.splitlines()
        ):
            raise RuntimeError(log)
        destination.mkdir(parents=True, exist_ok=True)
        for image in images:
            shutil.copyfile(image, destination / image.name)
            print(destination / image.name)
        print(f"Captured {len(images)} {batch} node figures")


def main():
    """Run one explicit batch or regenerate the full node screenshot catalog."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True, help="Stock Godot 4.7 console executable")
    parser.add_argument("--addon", type=Path, default=ADDON, help="Installed crimson-framework addon directory")
    parser.add_argument("--output", type=Path, default=CAPTURE_DESTINATION)
    parser.add_argument("--batch", choices=("all", *BATCH_PORTS), default="all")
    arguments = parser.parse_args()
    engine = arguments.godot.resolve(strict=True)
    addon = arguments.addon.resolve(strict=True)
    for batch in BATCH_PORTS if arguments.batch == "all" else (arguments.batch,):
        capture_nodes(engine, addon, arguments.output.resolve(), batch)


if __name__ == "__main__":
    main()
