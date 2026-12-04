# Copyright Francesco Di Blasi 2026 - All Rights Reserved

"""Export a saved Crimson Visual Script graph to JSON or an embeddable MDX snippet."""

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


PLUGIN_SCRIPT = Path(__file__).with_name("visual_graph_export.gd")
PLUGIN_NAME = "_crimson_docs_graph_export"
PLUGIN_PATH = f"res://addons/{PLUGIN_NAME}/plugin.cfg"
PREVIEW_WARNING = "Crimson Graph Export: "
EDITOR_PLUGIN_SECTION = re.compile(
    r"^\[editor_plugins\][ \t]*\n.*?(?=^\[[A-Za-z_][A-Za-z_0-9/]*\][ \t]*$|\Z)",
    re.MULTILINE | re.DOTALL,
)


def project_and_script(project, script):
    """Resolve the source resource, including an optional graph file outside the project."""
    project = project.resolve(strict=True)
    if project.is_file() and project.name == "project.godot":
        project = project.parent
    if not (project / "project.godot").is_file():
        raise ValueError("--project must name a Godot project directory or its project.godot file.")
    resource = script.startswith("res://")
    source = ((project / script[6:]) if resource else Path(script)).resolve(strict=True)
    if not source.is_file() or source.suffix.lower() != ".crimsonscript":
        raise ValueError("--script must name a saved .crimsonscript file.")
    if resource and not source.is_relative_to(project):
        raise ValueError("The res:// script path must stay within the source project.")
    return project, source


def scene_resource(project, scene):
    """Resolve an optional saved scene in the same source project."""
    if not scene:
        return ""
    source = ((project / scene[6:]) if scene.startswith("res://") else Path(scene)).resolve(strict=True)
    if not source.is_relative_to(project) or not source.is_file() or source.suffix.lower() not in {".tscn", ".scn"}:
        raise ValueError("--scene must name a saved scene within the source project.")
    return "res://" + source.relative_to(project).as_posix()


def stage_project(source_project, source_script, target):
    """Copy the resources and UID sidecars without sharing the source project's files or editor cache."""
    shutil.copytree(source_project, target, ignore=shutil.ignore_patterns(
        ".git", ".godot", "~*.dll", ".DS_Store",
    ))
    plugin = target / "addons" / PLUGIN_NAME
    plugin.mkdir(parents=True)
    shutil.copyfile(PLUGIN_SCRIPT, plugin / "export.gd")
    (plugin / "plugin.cfg").write_text(
        '[plugin]\n\nname="Crimson Graph Export"\nscript="export.gd"\n', encoding="utf-8",
    )
    # Register the one staging plugin in project.godot, where the editor reads its startup plugins.
    project_config = target / "project.godot"
    project_text = EDITOR_PLUGIN_SECTION.sub("", project_config.read_text(encoding="utf-8-sig"))
    project_config.write_text(
        project_text.rstrip() + f'\n\n[editor_plugins]\nenabled=PackedStringArray("{PLUGIN_PATH}")\n', encoding="utf-8",
    )
    overrides = target / "override.cfg"
    if overrides.is_file():
        override_text = overrides.read_text(encoding="utf-8-sig")
        overrides.write_text(EDITOR_PLUGIN_SECTION.sub("", override_text), encoding="utf-8")
    if source_script.is_relative_to(source_project):
        staged_script = source_script.relative_to(source_project)
    else:
        staged_script = Path("addons") / PLUGIN_NAME / source_script.name
        shutil.copyfile(source_script, target / staged_script)
    return "res://" + staged_script.as_posix()


def run_editor(engine, project, work, script, scene, graph_name, capture):
    """Read the graph in a stock editor process with isolated settings and a finite deadline."""
    data = work / "data"
    environment = os.environ.copy()
    environment.update(
        APPDATA=str(data), LOCALAPPDATA=str(data), XDG_DATA_HOME=str(data),
        XDG_CONFIG_HOME=str(data), XDG_CACHE_HOME=str(data),
        CRIMSON_DOCS_GRAPH_SCRIPT=script, CRIMSON_DOCS_GRAPH_SCENE=scene,
        CRIMSON_DOCS_GRAPH_NAME=graph_name, CRIMSON_DOCS_GRAPH_OUTPUT=str(capture),
    )
    with subprocess.Popen(
        [str(engine), "--headless", "--editor", "--path", str(project), "--language", "en",
         "--rendering-method", "gl_compatibility", "--lsp-port", "0", "--dap-port", "0"],
        env=environment, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        text=True, encoding="utf-8", errors="replace",
    ) as process:
        try:
            log, _ = process.communicate(timeout=120)
        except subprocess.TimeoutExpired as error:
            if os.name == "nt":
                # The Windows console executable launches Godot as a child process.
                subprocess.run(["taskkill", "/PID", str(process.pid), "/T", "/F"],
                               capture_output=True, timeout=10, check=False)
            else:
                process.kill()
            log, _ = process.communicate(timeout=10)
            raise RuntimeError(f"Godot timed out while opening the graph.\n{log}") from error
        if process.returncode or not capture.is_file() or "CRIMSON_GRAPH_EXPORT_COMPLETE" not in log:
            raise RuntimeError(f"Godot could not export the graph.\n{log}")
        for line in log.splitlines():
            if line.startswith(PREVIEW_WARNING):
                print(line, file=sys.stderr)


def export_graph(engine, project, script, scene, graph_name, output):
    """Publish JSON or MDX only after the staged editor reports a complete capture."""
    source_project, source_script = project_and_script(project, script)
    staged_scene = scene_resource(source_project, scene)
    engine = engine.resolve(strict=True)
    output = output.resolve()
    suffix = output.suffix.lower()
    if suffix not in {".json", ".mdx"}:
        raise ValueError("--output must name a .json or .mdx file.")
    with tempfile.TemporaryDirectory(prefix="crimson-visual-graph-export-") as directory:
        work = Path(directory)
        project_copy = work / "project"
        staged_script = stage_project(source_project, source_script, project_copy)
        capture = work / "capture.json"
        run_editor(engine, project_copy, work, staged_script, staged_scene, graph_name, capture)
        graph = json.loads(capture.read_text(encoding="utf-8"))
    content = json.dumps(graph, ensure_ascii=False, indent=2) + "\n"
    if suffix == ".mdx":
        content = "{/* Copyright Francesco Di Blasi 2026 - All Rights Reserved */}\n\nexport const graph = " + content
    output.parent.mkdir(parents=True, exist_ok=True)
    temporary_output = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w", encoding="utf-8", dir=output.parent, prefix=".crimson-graph-", delete=False,
        ) as pending:
            temporary_output = Path(pending.name)
            pending.write(content)
        temporary_output.replace(output)
    finally:
        if temporary_output is not None:
            temporary_output.unlink(missing_ok=True)
    print(output)


def main():
    """Accept a stock Godot editor, source project, saved script, and JSON destination."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True, help="Stock Godot 4.7 console executable")
    parser.add_argument("--project", type=Path, required=True, help="Source Godot project with the Crimson addon installed")
    parser.add_argument("--script", required=True, help="A saved res:// or filesystem path to a .crimsonscript file")
    parser.add_argument("--scene", default="", help="Optional saved scene to open before the script for scene references")
    parser.add_argument("--graph-by-name", default="", help="Exact function or macro name, with Event Graph as the default")
    parser.add_argument("--output", type=Path, required=True, help="Destination .json or .mdx file")
    args = parser.parse_args()
    try:
        export_graph(args.godot, args.project, args.script, args.scene, args.graph_by_name, args.output)
    except (OSError, ValueError, RuntimeError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
