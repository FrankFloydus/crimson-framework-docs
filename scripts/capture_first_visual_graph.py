# Copyright Francesco Di Blasi 2026 - All Rights Reserved

"""Capture both first-graph examples and the real Godot Output dock."""

import argparse
import shutil
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True
from capture_visual_scripting import ADDON, DOCS, run_godot


def capture(engine, addon, destination):
    """Run the capture against a disposable project and the installed addon."""
    with tempfile.TemporaryDirectory(prefix="crimson-first-graph-") as directory:
        work = Path(directory)
        project = work / "project"
        screenshots = work / "screenshots"
        screenshots.mkdir()

        settings = work / "data" / "Godot"
        settings.mkdir(parents=True)
        (settings / "editor_settings-4.7.tres").write_text(
            '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
            'interface/editor/localization/editor_language = "en"\n'
            'interface/editor/appearance/display_scale = 2\n'
            'network/debug/remote_port = 37675\n'
            'run/bottom_panel/action_on_play = 1\n'
            'run/bottom_panel/action_on_stop = 0\n'
            'run/output/font_size = 20\n',
            encoding="utf-8",
        )

        plugin = project / "addons" / "first_graph_capture"
        plugin.mkdir(parents=True)
        shutil.copytree(addon, project / "addons" / "crimson-framework", ignore=shutil.ignore_patterns("~*.dll"))
        shutil.copyfile(DOCS / "scripts" / "first_visual_graph_capture.gd", plugin / "capture.gd")
        (plugin / "plugin.cfg").write_text(
            '[plugin]\n\nname="First Graph Capture"\nscript="capture.gd"\n', encoding="utf-8"
        )
        (project / "project.godot").write_text(
            'config_version=5\n\n[application]\nconfig/name="First Graph"\n\n'
            '[editor]\nrun/main_run_args="--headless --max-fps 60 --quit-after 120 '
            '--log-file user://first-graph.log"\n\n'
            '[editor_plugins]\nenabled=PackedStringArray("res://addons/first_graph_capture/plugin.cfg")\n\n'
            '[rendering]\nrenderer/rendering_method="gl_compatibility"\n',
            encoding="utf-8",
        )

        exit_code, log = run_godot(
            engine, project, work, screenshots, "--editor", "--rendering-method", "gl_compatibility",
            "--resolution", "1920x1080", "--language", "en", "--single-window", "--max-fps", "45",
            "--dap-port", "37676", "--lsp-port", "37677", "--debug-server", "tcp://127.0.0.1:37675",
        )
        lines = log.splitlines()
        if (exit_code or "CRIMSON_FIRST_GRAPH_CAPTURE_PASSED" not in lines
                or any(line.lstrip().startswith(("ERROR:", "SCRIPT ERROR:")) for line in lines)):
            raise RuntimeError(log)

        destination.mkdir(parents=True, exist_ok=True)
        for figure in ("ready-action", "message-wire", "output-dock"):
            source = screenshots / f"{figure}.png"
            shutil.copyfile(source, destination / source.name)
            print(destination / source.name)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path, help="Stock Godot 4.7 console executable")
    parser.add_argument("--addon", type=Path, default=ADDON, help="Installed Crimson Framework addon")
    parser.add_argument("--output", type=Path, default=DOCS / "images/visual-scripting/tutorials")
    args = parser.parse_args()
    capture(args.godot.resolve(strict=True), args.addon.resolve(strict=True), args.output.resolve())


if __name__ == "__main__":
    main()
