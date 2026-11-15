# Copyright Francesco Di Blasi 2026 - All Rights Reserved

"""Capture and verify the graph editor's navigation and layout examples."""

import argparse
import shutil
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True
from capture_visual_scripting import ADDON, DOCS, run_godot


LAYOUT_FIGURES = (
    "graph-tools-menu", "alignment-menu", "straighten-before", "straighten-after",
    "align-before", "align-after", "arrange-before", "arrange-after", "find-in-script", "find-result",
)
WIRING_FIGURES = (
    "auto-connect-preview", "auto-connect-result", "auto-insert-preview", "auto-insert-result",
    "multi-connect-preview", "multi-connect-result",
)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True, help="Stock Godot 4.7 console executable")
    parser.add_argument("--addon", type=Path, default=ADDON, help="Installed crimson-framework addon")
    parser.add_argument("--output", type=Path, default=DOCS / "images/visual-scripting/graph-tools")
    parser.add_argument("--wiring-only", action="store_true", help="Refresh the automatic wiring examples")
    args = parser.parse_args()
    engine = args.godot.resolve(strict=True)
    addon = args.addon.resolve(strict=True)
    destination = args.output.resolve()
    capture_args = ("--", "--wiring-only") if args.wiring_only else ()

    with tempfile.TemporaryDirectory(prefix="crimson-graph-tools-docs-") as directory:
        work = Path(directory)
        capture = work / "capture"
        capture.mkdir()
        settings = work / "data" / "Godot"
        settings.mkdir(parents=True)
        (settings / "editor_settings-4.7.tres").write_text(
            '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
            'interface/editor/localization/editor_language = "en"\n'
            'interface/editor/appearance/display_scale = 2\n'
            'network/debug/remote_port = 38446\n', encoding="utf-8",
        )
        project = work / "project"
        plugin = project / "addons" / "graph_tools_capture"
        plugin.mkdir(parents=True)
        shutil.copytree(addon, project / "addons" / "crimson-framework", ignore=shutil.ignore_patterns("~*.dll"))
        shutil.copyfile(DOCS / "scripts/visual_graph_tools_capture.gd", plugin / "capture.gd")
        (plugin / "plugin.cfg").write_text(
            '[plugin]\n\nname="Graph Tools Capture"\nscript="capture.gd"\n', encoding="utf-8",
        )
        (project / "project.godot").write_text(
            'config_version=5\n\n[application]\nconfig/name="Graph Tools Guide"\n\n'
            '[editor_plugins]\nenabled=PackedStringArray("res://addons/graph_tools_capture/plugin.cfg")\n\n'
            '[rendering]\nrenderer/rendering_method="gl_compatibility"\n', encoding="utf-8",
        )
        exit_code, log = run_godot(
            engine, project, work, capture, "--editor", "--rendering-method", "gl_compatibility",
            "--resolution", "1920x1080", "--language", "en", "--single-window", "--max-fps", "45",
            "--dap-port", "38445", "--lsp-port", "38444", "--debug-server", "tcp://127.0.0.1:38446",
            *capture_args,
        )
        messages = log.splitlines()
        if exit_code or "CRIMSON_GRAPH_TOOLS_CAPTURED" not in messages or any(
            line.lstrip().startswith(("SCRIPT ERROR:", "ERROR:")) for line in messages
        ):
            raise RuntimeError(log)
        destination.mkdir(parents=True, exist_ok=True)
        for name in WIRING_FIGURES if args.wiring_only else LAYOUT_FIGURES + WIRING_FIGURES:
            figure = capture / f"{name}.png"
            shutil.copyfile(figure, destination / figure.name)
            print(destination / figure.name)


if __name__ == "__main__":
    main()
