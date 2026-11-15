# Copyright Francesco Di Blasi 2026 - All Rights Reserved

"""Render the Visual Scripting guide figures with the installed Godot addon."""

import argparse
import os
import shutil
import subprocess
import tempfile
from pathlib import Path


DOCS = Path(__file__).resolve().parents[1]
FIXTURE = DOCS / "scripts" / "visual_script_capture.gd"
TUTORIAL_FIXTURE = DOCS / "scripts" / "visual_script_tutorial_capture.gd"
TUTORIAL_GAME = DOCS / "scripts" / "visual_script_tutorial_game.gd"
ADDON = DOCS.parent / "framework" / "project" / "addons" / "crimson-framework"
IMAGES = ("workspace", "workspace-annotated", "first-graph", "add-node-picker", "find-nodes", "custom-script", "variable-details")
TUTORIAL_IMAGES = (
    "pickup-graph", "pickup-inspector", "pickup-running",
    "scanner-signal", "scanner-graph", "scanner-recharging", "scanner-ready",
    "hint-input-map", "hint-graph", "hint-visible", "hint-hidden",
)


def run_godot(engine, project, work, capture, *options, tutorial=""):
    """Run one stock Godot process with settings local to the capture project."""
    data = work / "data"
    environment = os.environ.copy()
    environment.update(APPDATA=str(data), LOCALAPPDATA=str(data), CRIMSON_DOCS_CAPTURE=str(capture))
    environment["CRIMSON_DOCS_TUTORIAL"] = tutorial
    with subprocess.Popen(
        [str(engine), "--path", str(project), *options], env=environment,
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace",
    ) as process:
        try:
            log, _ = process.communicate(timeout=35)
        except subprocess.TimeoutExpired as error:
            # The Windows console wrapper launches the editor as a child process.
            subprocess.run(["taskkill", "/PID", str(process.pid), "/T", "/F"], capture_output=True, timeout=5, check=False)
            log, _ = process.communicate(timeout=5)
            raise RuntimeError(f"Godot timed out while rendering the guide figures.\n{log}") from error
        return process.returncode, log


def capture_figures(engine, addon, destination, tutorials):
    """Stage the addon and fixture separately from the user's Godot project."""
    with tempfile.TemporaryDirectory(prefix="crimson-visual-script-docs-") as directory:
        work = Path(directory)
        project = work / "project"
        capture = work / "capture"
        capture.mkdir()
        settings = work / "data" / "Godot"
        settings.mkdir(parents=True)
        (settings / "editor_settings-4.7.tres").write_text(
            '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
            'interface/editor/localization/editor_language = "en"\n'
            'interface/editor/appearance/display_scale = 2\n'
            'interface/scene_tabs/restore_scenes_on_load = false\n', encoding="utf-8"
        )
        plugin = project / "addons" / "visual_script_capture"
        plugin.mkdir(parents=True)
        shutil.copytree(addon, project / "addons" / "crimson-framework", ignore=shutil.ignore_patterns("~*.dll"))
        shutil.copyfile(TUTORIAL_FIXTURE if tutorials else FIXTURE, plugin / "capture.gd")
        if tutorials:
            shutil.copyfile(TUTORIAL_GAME, project / "capture_game.gd")
        else:
            shutil.copyfile(DOCS / "images/visual-scripting/workspace-callouts.png", plugin / "workspace-callouts.png")
        (plugin / "plugin.cfg").write_text(
            '[plugin]\n\nname="Visual Script Guide Capture"\nscript="capture.gd"\n', encoding="utf-8"
        )
        (project / "project.godot").write_text(
            'config_version=5\n\n[application]\nconfig/name="Supply Pickup"\n\n'
            '[editor_plugins]\nenabled=PackedStringArray("res://addons/visual_script_capture/plugin.cfg")\n\n'
            '[rendering]\nrenderer/rendering_method="gl_compatibility"\n', encoding="utf-8"
        )
        if tutorials:
            with (project / "project.godot").open("a", encoding="utf-8") as settings_file:
                settings_file.write(
                    'environment/defaults/default_clear_color=Color(0.075, 0.082, 0.098, 1)\n\n'
                    '[input]\ntoggle_hint={"deadzone": 0.2, "events": [Object(InputEventKey,"keycode":72)]}\n'
                )
        for tutorial in (("pickup", "scanner", "hint") if tutorials else ("",)):
            exit_code, log = run_godot(
                engine, project, work, capture,
                "--editor", "--rendering-method", "gl_compatibility", "--resolution", "1920x1080", "--language", "en",
                "--single-window", "--max-fps", "45", "--dap-port", "37690", "--lsp-port", "37689", tutorial=tutorial,
            )
            if exit_code or "CRIMSON_DOCS_CAPTURE_COMPLETE" not in log:
                print(log)
                raise RuntimeError("Godot did not render the Visual Scripting figures for " + (tutorial or "the guide"))
        if tutorials:
            exit_code, log = run_godot(
                engine, project, work, capture,
                "--rendering-method", "gl_compatibility", "--resolution", "880x320",
                "--single-window", "--max-fps", "60", "--script", "res://capture_game.gd",
            )
            if exit_code or "CRIMSON_DOCS_TUTORIAL_GAME_PASSED" not in log:
                print(log)
                raise RuntimeError("Godot did not verify and capture the tutorial outcomes.")
        files = [capture / f"{image}.png" for image in (TUTORIAL_IMAGES if tutorials else IMAGES)]
        if not all(path.is_file() for path in files):
            raise RuntimeError("Missing Godot captures: " + ", ".join(path.name for path in files if not path.is_file()))
        destination.mkdir(parents=True, exist_ok=True)
        for path in files:
            shutil.copyfile(path, destination / path.name)
            print(destination / path.name)


def main():
    """Accept an installed Godot editor and an optional addon or output override."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path, help="Stock Godot 4.7 console executable")
    parser.add_argument("--addon", type=Path, default=ADDON, help="Installed crimson-framework addon directory")
    parser.add_argument("--tutorials", action="store_true", help="Capture the editor and game views for all three tutorials")
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    default_output = DOCS / "images" / "visual-scripting"
    if args.tutorials:
        default_output /= "tutorials"
    capture_figures(args.godot.resolve(strict=True), args.addon.resolve(strict=True), (args.output or default_output).resolve(), args.tutorials)


if __name__ == "__main__":
    main()
