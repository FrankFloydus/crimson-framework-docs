# Copyright Francesco Di Blasi 2026 - All Rights Reserved

"""Verify the illustrated lifecycle graphs in a temporary stock Godot project."""

import argparse
import shutil
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True
from capture_visual_scripting import ADDON, DOCS, run_godot

MARKER = "CRIMSON_DOCS_LIFECYCLE_EXAMPLES_PASSED"
RENDER_RATES = (30, 60, 120)


def verify_examples(engine, addon):
    """Exercise the same saved graph records used for the documentation figures."""
    with tempfile.TemporaryDirectory(prefix="crimson-docs-lifecycle-") as directory:
        work = Path(directory)
        project = work / "project"
        provider = project / "addons" / "node_capture"
        provider.mkdir(parents=True)
        shutil.copytree(addon, project / "addons" / "crimson-framework", ignore=shutil.ignore_patterns("~*.dll"))
        shutil.copyfile(DOCS / "scripts/visual_node_lifecycle.gd", provider / "examples.gd")
        shutil.copyfile(DOCS / "scripts/visual_lifecycle_runtime.gd", project / "verify.gd")
        (project / "project.godot").write_text("config_version=5\n", encoding="utf-8")
        (project / ".godot").mkdir()
        (project / ".godot/extension_list.cfg").write_text(
            "res://addons/crimson-framework/crimson-framework.gdextension\n", encoding="utf-8"
        )
        (work / "data").mkdir()
        for render_rate in RENDER_RATES:
            status, log = run_godot(
                engine, project, work, work, "--headless", "--single-window", "--language", "en",
                "--fixed-fps", str(render_rate), "--script", "res://verify.gd",
            )
            lines = log.splitlines()
            if status or MARKER not in lines or any(
                line.lstrip().startswith(("SCRIPT ERROR:", "ERROR:")) for line in lines
            ):
                raise RuntimeError(f"Lifecycle verification failed at {render_rate} FPS.\n{log}")
            print(f"Verified the beacon and lift graphs at {render_rate} FPS.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True, help="Stock Godot 4.7 console executable")
    parser.add_argument("--addon", type=Path, default=ADDON, help="Installed crimson-framework addon directory")
    arguments = parser.parse_args()
    verify_examples(arguments.godot.resolve(strict=True), arguments.addon.resolve(strict=True))


if __name__ == "__main__":
    main()
