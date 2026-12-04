# Copyright Francesco Di Blasi 2026 - All Rights Reserved

"""Capture and verify the Visual Scripting reference examples in stock Godot."""

import argparse
import shutil
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True
from capture_visual_scripting import ADDON, DOCS, run_godot


SCRIPTS = DOCS / "scripts"
DEBUGGER_FIXTURES = DOCS.parent / "framework/project/tests/visual_scripting"
GRAPH_NAMES = ("branch-routes", "for-each", "dictionary-lookup", "typed-signal")
RUNTIME_CHECK = """# Copyright Francesco Di Blasi 2026 - All Rights Reserved
extends SceneTree

func _initialize() -> void:
	_verify.call_deferred()

func _verify() -> void:
	for example_name: String in ["branch-routes", "for-each", "dictionary-lookup", "typed-signal"]:
		var example_scene := load("res://%s.tscn" % example_name) as PackedScene
		if example_scene == null:
			quit(1)
			return
		var example := example_scene.instantiate()
		root.add_child(example)
		await process_frame
		if example_name == "typed-signal":
			var dial := example.get_node_or_null(^"VBoxContainer/ShieldDial") as HSlider
			var meter := example.get_node_or_null(^"VBoxContainer/ShieldMeter") as ProgressBar
			if dial == null or meter == null:
				push_error("The shield calibration hierarchy is missing either control.")
				quit(1)
				return
			dial.value = 65.0
			if not is_equal_approx(meter.value, 65.0):
				push_error("Shield meter did not receive the slider value.")
				quit(1)
				return
		example.free()
	print("CRIMSON_REFERENCE_RUNTIME_PASSED")
	quit()
"""


def prepare_project(work, addon, capture, *, debugger):
    """Stage one editor fixture with isolated metadata and the current addon."""
    capture.mkdir()
    settings = work / "data" / "Godot"
    settings.mkdir(parents=True)
    (settings / "editor_settings-4.7.tres").write_text(
        '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
        'interface/editor/localization/editor_language = "en"\n'
        'interface/editor/appearance/display_scale = 2\n'
        'network/debug/remote_port = 38429\n', encoding="utf-8"
    )
    project = work / "project"
    plugin = project / "addons" / "reference_capture"
    plugin.mkdir(parents=True)
    shutil.copytree(addon, project / "addons" / "crimson-framework", ignore=shutil.ignore_patterns("~*.dll"))
    source = SCRIPTS / ("visual_reference_debugger_capture.gd" if debugger else "visual_reference_capture.gd")
    shutil.copyfile(source, plugin / "capture.gd")
    if debugger:
        fixture = project / "tests" / "visual_scripting"
        fixture.mkdir(parents=True)
        for name in ("editor_debugger.gd", "debugger_steps.crimsonscript", "debugger_steps.tscn"):
            shutil.copyfile(DEBUGGER_FIXTURES / name, fixture / name)
    else:
        (project / "verify_reference.gd").write_text(RUNTIME_CHECK, encoding="utf-8")
    (plugin / "plugin.cfg").write_text(
        '[plugin]\n\nname="Visual Script Reference Capture"\nscript="capture.gd"\n', encoding="utf-8"
    )
    (project / "project.godot").write_text(
        'config_version=5\n\n[application]\nconfig/name="Crimson Visual Script Reference"\n\n'
        '[editor]\nrun/main_run_args="--headless --max-fps 60 --quit-after 75 '
        '--log-file user://embedded-visual-debugger.log"\n\n'
        '[editor_plugins]\nenabled=PackedStringArray("res://addons/reference_capture/plugin.cfg")\n\n'
        '[rendering]\nrenderer/rendering_method="gl_compatibility"\n', encoding="utf-8"
    )
    return project


def verify_output(exit_code, log, marker):
    """Require a successful exit, an explicit completion message, and no Godot errors."""
    lines = log.splitlines()
    if exit_code or marker not in lines or any(line.lstrip().startswith(("SCRIPT ERROR:", "ERROR:")) for line in lines):
        raise RuntimeError(log)


def capture_phase(engine, addon, destination, *, debugger):
    """Run and verify one isolated capture without holding files in the live editor."""
    with tempfile.TemporaryDirectory(prefix="crimson-reference-docs-") as directory:
        work = Path(directory)
        capture = work / "capture"
        project = prepare_project(work, addon, capture, debugger=debugger)
        exit_code, log = run_godot(
            engine, project, work, capture, "--editor", "--rendering-method", "gl_compatibility",
            "--resolution", "1920x1080", "--language", "en", "--single-window", "--max-fps", "45",
            "--dap-port", "38428", "--lsp-port", "38427", "--debug-server", "tcp://127.0.0.1:38429",
        )
        if debugger:
            verify_output(exit_code, log, "CRIMSON_VISUAL_SCRIPT_EMBEDDED_DEBUGGER_PASSED")
        else:
            verify_output(exit_code, log, "CRIMSON_REFERENCE_FIGURES_CAPTURED")
            exit_code, log = run_godot(engine, project, work, capture, "--headless", "--script", "res://verify_reference.gd")
            verify_output(exit_code, log, "CRIMSON_REFERENCE_RUNTIME_PASSED")
            expected = ("Hangar access denied", "Hangar", "Operations", "Exit", "Route checked", "Falcon")
            if tuple(line for line in log.splitlines() if line in expected) != expected:
                raise RuntimeError(f"The worked graphs did not produce the documented output.\n{log}")
        destination.mkdir(parents=True, exist_ok=True)
        for name in (("paused-graph",) if debugger else GRAPH_NAMES):
            figure = capture / f"{name}.png"
            shutil.copyfile(figure, destination / figure.name)
            print(destination / figure.name)


def main():
    """Regenerate the reference figures and rerun the matching Godot examples."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True, help="Stock Godot 4.7 console executable")
    parser.add_argument("--addon", type=Path, default=ADDON, help="Installed crimson-framework addon")
    parser.add_argument("--output", type=Path, default=DOCS / "images/visual-scripting/reference")
    parser.add_argument("--graphs-only", action="store_true", help="Refresh the four graph examples without the debugger")
    args = parser.parse_args()
    engine = args.godot.resolve(strict=True)
    addon = args.addon.resolve(strict=True)
    destination = args.output.resolve()
    capture_phase(engine, addon, destination, debugger=False)
    if not args.graphs_only:
        capture_phase(engine, addon, destination, debugger=True)


if __name__ == "__main__":
    main()
