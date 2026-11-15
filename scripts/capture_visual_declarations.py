# Copyright Francesco Di Blasi 2026 - All Rights Reserved

"""Capture the Visual Scripting declaration editor and verify the saved fixture."""

import argparse
import shutil
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True
from capture_visual_scripting import ADDON, DOCS, run_godot
from capture_visual_reference import verify_output


FIGURES = (
    "dock", "variable-drag", "variable-access", "export-options", "array-default", "dictionary-default",
    "enum-members", "enum-variable", "enum-switch", "function-signature", "function-call", "macro-routes", "event-payload",
)


def prepare(work, addon):
    """Give Godot the installed addon and a temporary, English-language editor profile."""
    project = work / "project"
    plugin = project / "addons" / "declaration_capture"
    plugin.mkdir(parents=True)
    shutil.copytree(addon, project / "addons" / "crimson-framework", ignore=shutil.ignore_patterns("~*.dll"))
    shutil.copyfile(DOCS / "scripts" / "visual_declaration_capture.gd", plugin / "capture.gd")
    shutil.copyfile(DOCS / "scripts" / "visual_declaration_verify.gd", project / "verify.gd")
    (plugin / "plugin.cfg").write_text(
        '[plugin]\nname="Visual Script Declaration Capture"\nscript="capture.gd"\n', encoding="utf-8"
    )
    (project / "project.godot").write_text(
        'config_version=5\n\n[application]\nconfig/name="Charging Station"\n\n'
        '[editor_plugins]\nenabled=PackedStringArray("res://addons/declaration_capture/plugin.cfg")\n\n'
        '[rendering]\nrenderer/rendering_method="gl_compatibility"\n', encoding="utf-8"
    )
    settings = work / "data" / "Godot"
    settings.mkdir(parents=True)
    (settings / "editor_settings-4.7.tres").write_text(
        '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
        'interface/editor/localization/editor_language = "en"\n'
        'interface/editor/appearance/display_scale = 2\n', encoding="utf-8"
    )
    return project


def main():
    """Run editor captures and verify data after reopening in a new Godot process."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path, help="Stock Godot 4.7 console executable")
    parser.add_argument("--addon", type=Path, default=ADDON, help="Installed crimson-framework addon")
    parser.add_argument("--output", type=Path, default=DOCS / "images/visual-scripting/declarations")
    args = parser.parse_args()
    engine = args.godot.resolve(strict=True)
    addon = args.addon.resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix="crimson-declaration-docs-") as directory:
        work = Path(directory)
        capture = work / "capture"
        capture.mkdir()
        project = prepare(work, addon)
        result = run_godot(
            engine, project, work, capture, "--editor", "--rendering-method", "gl_compatibility",
            "--resolution", "1920x1080", "--language", "en", "--single-window", "--max-fps", "45",
            "--dap-port", "38439", "--lsp-port", "38438",
        )
        verify_output(*result, "CRIMSON_DECLARATION_FIGURES_CAPTURED")
        result = run_godot(engine, project, work, capture, "--headless", "--script", "res://verify.gd")
        verify_output(*result, "CRIMSON_DECLARATION_RELOAD_PASSED")
        args.output.mkdir(parents=True, exist_ok=True)
        for name in FIGURES:
            figure = capture / f"{name}.png"
            shutil.copyfile(figure, args.output / figure.name)
            print(args.output / figure.name)


if __name__ == "__main__":
    main()
