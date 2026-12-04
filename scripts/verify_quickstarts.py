# Copyright Francesco Di Blasi 2026 - All Rights Reserved

"""Run the two public quickstarts against generated scenes in stock Godot."""

import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time


DOCS = Path(__file__).resolve().parents[1]
ADDON = DOCS.parent / "framework/project/addons/crimson-framework"


def stage(folder, addon, multiplayer):
    """Save the scene trees from the guide with arbitrary resource filenames."""
    folder.mkdir()
    shutil.copytree(addon, folder / "addons/crimson-framework", ignore=shutil.ignore_patterns("~*.dll"))
    (folder / ".godot").mkdir()
    (folder / ".godot/extension_list.cfg").write_text("res://addons/crimson-framework/crimson-framework.gdextension\n")
    (folder / "project.godot").write_text(
        'config_version=5\n\n[application]\nconfig/name="Crimson Quickstart Check"\n\n'
        '[display]\nwindow/size/viewport_width=960\nwindow/size/viewport_height=540\n\n'
        '[rendering]\nrenderer/rendering_method="gl_compatibility"\n', encoding="utf-8",
    )
    shutil.copyfile(DOCS / "scripts/quickstart_verify.gd", folder / "verify.gd")
    guide = "multiplayer-quickstart.mdx" if multiplayer else "quickstart.mdx"
    tutorial = (DOCS / guide).read_text(encoding="utf-8")
    script = re.search(r"```gdscript\n(.*?)\n```", tutorial, re.S).group(1)
    (folder / "start_session.gd").write_text(script + "\n", encoding="utf-8")
    level = '''[gd_scene format=3]

[sub_resource type="BoxMesh" id="Box"]

[node name="TestCourse" type="Node3D"]

[node name="SpawnPoints" type="Node3D" parent="."]

[node name="Entrance" type="Marker3D" parent="SpawnPoints"]
position = Vector3(0, 0, 5)

[node name="Light" type="DirectionalLight3D" parent="."]
rotation = Vector3(-0.5235988, -0.4363323, 0)
'''
    if multiplayer:
        level += '''
[node name="SecondEntrance" type="Marker3D" parent="SpawnPoints"]
position = Vector3(2, 0, 2)
rotation = Vector3(0, 3.1415927, 0)

[node name="FillLight" type="DirectionalLight3D" parent="."]
rotation = Vector3(-0.5235988, 2.7052603, 0)
'''
    else:
        level += '''
[node name="Box" type="MeshInstance3D" parent="."]
position = Vector3(0, 1, 0)
rotation = Vector3(0, 0.4363323, 0)
mesh = SubResource("Box")
'''
    (folder / "test_course.tscn").write_text(level, encoding="utf-8")
    player = '''[gd_scene format=3]

[sub_resource type="CapsuleMesh" id="Body"]

[node name="ViewRig" type="Node3D"]

[node name="View" type="Camera3D" parent="."]
position = Vector3(0, 1, 0)
'''
    if multiplayer:
        player += '''
[node name="Capsule" type="MeshInstance3D" parent="." groups=["crimson_local_hidden"]]
position = Vector3(0, 1, 0)
mesh = SubResource("Body")
'''
    (folder / "view_rig.tscn").write_text(player, encoding="utf-8")
    entry_root = '[node name="Entry" type="Node"]' if multiplayer else '[node name="Entry" type="Node" node_paths=PackedStringArray("session_button")]'
    entry = f'''[gd_scene format=3]

[ext_resource type="Script" path="res://start_session.gd" id="Script"]
[ext_resource type="PackedScene" path="res://test_course.tscn" id="Level"]
[ext_resource type="PackedScene" path="res://view_rig.tscn" id="Player"]

{entry_root}
script = ExtResource("Script")
level_scene = ExtResource("Level")
player_scene = ExtResource("Player")
'''
    if not multiplayer:
        entry += '''session_button = NodePath("SessionButton")

[node name="SessionButton" type="Button" parent="."]
offset_left = 16.0
offset_top = 16.0
offset_right = 112.0
offset_bottom = 52.0
'''
    (folder / "entry.tscn").write_text(entry, encoding="utf-8")


def start(engine, project, work, mode, output, log):
    """Launch an isolated client, sharing only the completion markers."""
    appdata = work / mode
    appdata.mkdir()
    environment = os.environ.copy()
    environment.update(APPDATA=str(appdata), LOCALAPPDATA=str(appdata),
                       CRIMSON_QUICKSTART_READY=str(work / "ready"),
                       CRIMSON_QUICKSTART_CAPTURE=str(output) if output else "")
    display = [] if output else ["--headless"]
    return subprocess.Popen(
        [str(engine), *display, "--path", str(project), "--max-fps", "60",
         "--script", "res://verify.gd", "--", mode], env=environment, stdout=log, stderr=subprocess.STDOUT,
    )


def check(process, path, expect):
    """Read the real guide output and check the scene assertions."""
    status = process.wait(timeout=23)
    log = path.read_text(encoding="utf-8", errors="replace")
    if status or any(message not in log.splitlines() for message in expect) or re.search(r"^\s*(SCRIPT )?ERROR:", log, re.M):
        raise RuntimeError(log)
    print("\n".join(expect))


def run(engine, addon, output):
    """Prove the solo start/leave cycle and the two-player loopback guide."""
    with tempfile.TemporaryDirectory(prefix="crimson-docs-quickstart-") as directory:
        work = Path(directory)
        solo, lan = work / "solo-project", work / "lan-project"
        stage(solo, addon, False)
        stage(lan, addon, True)
        logs = {mode: work / f"{mode}.log" for mode in ("solo", "host", "guest")}
        processes = []
        try:
            with logs["solo"].open("wb") as log:
                process = start(engine, solo, work, "solo", output, log)
                processes.append(process)
                check(process, logs["solo"], ["Solo ready.", "Returned to menu.", "QUICKSTART_SOLO_PASSED"])
            with logs["host"].open("wb") as host_log, logs["guest"].open("wb") as guest_log:
                host = start(engine, lan, work, "host", output, host_log)
                processes.append(host)
                deadline = time.monotonic() + 12
                while not (work / "ready").is_file():
                    if host.poll() is not None or time.monotonic() > deadline:
                        raise RuntimeError(logs["host"].read_text(encoding="utf-8", errors="replace"))
                    time.sleep(0.05)
                guest = start(engine, lan, work, "guest", output, guest_log)
                processes.append(guest)
                check(guest, logs["guest"], ["Guest ready.", "QUICKSTART_GUEST_PASSED"])
                check(host, logs["host"], ["Host ready.", "QUICKSTART_HOST_PASSED"])
        finally:
            for process in reversed(processes):
                if process.poll() is None:
                    subprocess.run(["taskkill", "/PID", str(process.pid), "/T", "/F"], capture_output=True, check=False)
                    process.wait(timeout=5)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True, help="Stock Godot 4.7 console executable")
    parser.add_argument("--addon", type=Path, default=ADDON)
    parser.add_argument("--capture", type=Path, help="Also capture the test games as PNGs in this folder")
    args = parser.parse_args()
    if args.capture:
        args.capture.mkdir(parents=True, exist_ok=True)
    run(args.godot.resolve(strict=True), args.addon.resolve(strict=True), args.capture.resolve() if args.capture else None)
