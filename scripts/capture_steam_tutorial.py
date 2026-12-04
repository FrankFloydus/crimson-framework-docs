# Copyright Francesco Di Blasi 2026 - All Rights Reserved

"""Check the public Steam tutorial and capture its read-only Spacewar checkpoints."""

import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile


DOCS = Path(__file__).resolve().parents[1]
ADDON = DOCS.parent / "framework/project/addons/crimson-framework"
CONNECTION = "Steam AppID 480 ready. Online: true"
VIEWPORT = '''extends SceneTree


func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	var scene := load("res://steam_room.tscn") as PackedScene
	var menu := scene.instantiate()
	root.add_child(menu)
	await process_frame
	await process_frame
	var training_status := menu.get_node_or_null("CanvasLayer/Menu/TrainingStatus") as Label
	if training_status != null:
		print(training_status.text)
	var host := menu.get_node_or_null("CanvasLayer/Menu/Host") as Button
	if host != null and host.disabled:
		push_error("Steam connected without enabling the Host action.")
		quit(1)
		return
	RenderingServer.force_draw()
	var image := root.get_texture().get_image()
	var path: String = OS.get_environment("CRIMSON_STEAM_LESSON_SCREENSHOT")
	if image == null or image.save_png(path) != OK:
		quit(1)
		return
	quit()
'''


def blocks(name):
    """Read the lesson's GDScript fences, including those with a file label."""
    source = (DOCS / f"steam/{name}.mdx").read_text(encoding="utf-8")
    return re.findall(r"^```gdscript(?:[ \t]+[^\n]*)?\n(.*?)\n^```[ \t]*$", source, re.M | re.S)


def replace(script, anchor, replacement):
    """Apply one documented edit, catching any change to its source location."""
    if script.count(anchor) != 1:
        raise ValueError(f"The Steam tutorial changed the expected edit location: {anchor!r}")
    return script.replace(anchor, replacement, 1)


def add_declarations(script, declarations):
    return replace(script, "\n\n\nfunc _ready()", "\n\n" + declarations + "\n\n\nfunc _ready()")


def append_methods(script, methods):
    return script + "\n\n\n" + methods


def scripts():
    """Reconstruct every cumulative room script by applying the published steps."""
    [connect] = blocks("connect")
    (host_fields, game_boot, host_setup, host_methods, invite_fields, invite_methods,
     join_fields, join_setup, join_methods, leave_state, leave_methods) = blocks("listen-servers")
    host = add_declarations(connect, host_fields)
    host = replace(host, "    _steam = Steamworks.boot(self, settings)", game_boot)
    host = replace(host, "    print(_status.text)", "    print(_status.text)\n" + host_setup)
    host = append_methods(host, host_methods)
    ready = "    _set_state(MenuState.READY)"
    host_disabled = "    _host_button.disabled = state != MenuState.READY"
    invite_disabled = "    _invite_button.disabled = state != MenuState.HOSTING"
    join_disabled = "    _join_button.disabled = state != MenuState.READY or _offer == null"
    invite = add_declarations(host, invite_fields)
    invite = replace(invite, ready, "    _invite_button.pressed.connect(_invite)\n" + ready)
    invite = replace(invite, host_disabled, host_disabled + "\n" + invite_disabled)
    invite = append_methods(invite, invite_methods)
    join = add_declarations(invite, join_fields)
    join = replace(join, ready, ready + "\n" + join_setup)
    join = replace(join, invite_disabled, invite_disabled + "\n" + join_disabled)
    join = append_methods(join, join_methods)
    room = add_declarations(join, "@onready var _leave_button: Button = $CanvasLayer/Menu/Leave")
    room = replace(room, ready, "    _leave_button.pressed.connect(_leave)\n" + ready)
    room = replace(room, join_disabled, join_disabled + "\n" + leave_state)
    room = append_methods(room, leave_methods)

    read_fields, read_setup, read_method, unlock_fields, unlock_setup, unlock_methods = blocks("read-achievement")
    read = add_declarations(room, read_fields)
    last_join_setup = "    _show_invitation(_game.pending_invite())"
    read = replace(read, last_join_setup, last_join_setup + "\n" + read_setup)
    read = append_methods(read, read_method)
    unlock = add_declarations(read, unlock_fields)
    read_call = "\n    _read_achievement()\n"
    unlock = replace(unlock, read_call, "\n" + unlock_setup + read_call)
    unavailable = '        _training_status.text = "Achievement unavailable: %s" % achievement_api_name'
    unlock = replace(unlock, unavailable, unavailable + "\n        _training_button.disabled = true")
    unlock = append_methods(unlock + "\n    _training_button.disabled = achievement.unlocked", unlock_methods)

    app_fields, app_settings = blocks("your-app")
    app = replace(unlock, '## A short, unique group for the copies of this test project.\n'
                          '@export var test_group: String = "my-training-room"', app_fields)
    app = replace(app, "func _settings() -> SteamConfig:\n    return SteamConfig.spacewar(test_group)", app_settings)
    return {
        "connect": connect, "host": host, "invite": invite, "join": join, "room-ready": room,
        "achievement": read, "unlock": unlock, "own-app": app,
    }


def stage_project(project, addon):
    """Install the native classes into a fresh project for checks and captures."""
    project.mkdir()
    shutil.copytree(addon, project / "addons/crimson-framework", ignore=shutil.ignore_patterns("~*.dll"))
    (project / ".godot").mkdir()
    (project / ".godot/extension_list.cfg").write_text(
        "res://addons/crimson-framework/crimson-framework.gdextension\n", encoding="utf-8",
    )
    (project / "project.godot").write_text(
        'config_version=5\n\n[application]\nconfig/name="Steamworks Tutorial"\n\n'
        '[display]\nwindow/size/viewport_width=700\nwindow/size/viewport_height=258\n\n'
        '[rendering]\nrenderer/rendering_method="gl_compatibility"\n', encoding="utf-8",
    )


def check_scripts(engine, project, checkpoints):
    """Parse cumulative GDScript in stock Godot without running gameplay or Steam calls."""
    env = isolated_environment(project.parent)
    for stage, script in checkpoints.items():
        (project / "steam_room.gd").write_text(script + "\n", encoding="utf-8")
        command = [str(engine), "--headless", "--path", str(project), "--check-only", "--script", "res://steam_room.gd"]
        run_godot(command, stage=stage, env=env)
        print(f"Parsed {stage}")


def run_godot(command, stage, **options):
    process = subprocess.run(
        command, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=25, **options,
    )
    log = re.sub(r"^SteamInternal_SetMinidumpSteamID:.*$", "", process.stdout + process.stderr, flags=re.M)
    if process.returncode or re.search(r"^\s*(SCRIPT )?ERROR:", log, re.M):
        raise RuntimeError(f"{stage}\n{log}")
    return log


def isolated_environment(work):
    environment = os.environ.copy()
    environment.update(APPDATA=str(work / "data"), LOCALAPPDATA=str(work / "data"))
    return environment


def stage_spacewar(engine, launch):
    """Give the local copy of Godot its own development AppID and working directory."""
    launch.mkdir()
    executable = launch / engine.name
    shutil.copy2(engine, executable)
    game = engine.with_name(engine.name.replace("_console.exe", ".exe"))
    shutil.copy2(game, launch / game.name)
    (launch / "steam_appid.txt").write_text("480\n", encoding="ascii")
    return executable


def stage_room(project, stage):
    """Build the documented room scene and its two local fixture scenes."""
    scene = '''[gd_scene format=3]

[ext_resource type="Script" path="res://steam_room.gd" id="Script"]
[ext_resource type="PackedScene" path="res://steam_level.tscn" id="Level"]
[ext_resource type="PackedScene" path="res://steam_player.tscn" id="Player"]

[node name="Main" type="Node"]
script = ExtResource("Script")
'''
    if stage != "connect":
        scene += 'level_scene = ExtResource("Level")\nplayer_scene = ExtResource("Player")\n'

    scene += '''
[node name="CanvasLayer" type="CanvasLayer" parent="."]

[node name="Menu" type="VBoxContainer" parent="CanvasLayer"]
offset_left = 24.0
offset_top = 24.0

[node name="Status" type="Label" parent="CanvasLayer/Menu"]
text = "Connecting to Steam…"
'''
    if stage != "connect":
        for name, caption in (("Host", "Host"), ("Invite", "Invite"), ("Join", "Join invitation"), ("Leave", "Leave")):
            scene += f'''
[node name="{name}" type="Button" parent="CanvasLayer/Menu"]
disabled = true
text = "{caption}"
'''
    if stage == "achievement":
        scene += '\n[node name="TrainingStatus" type="Label" parent="CanvasLayer/Menu"]\n'
    (project / "steam_room.tscn").write_text(scene, encoding="utf-8")
    (project / "steam_level.tscn").write_text('''[gd_scene format=3]

[sub_resource type="BoxMesh" id="Box"]

[node name="TrainingRoom" type="Node3D"]

[node name="SpawnPoints" type="Node3D" parent="."]

[node name="HostSpawn" type="Marker3D" parent="SpawnPoints"]
position = Vector3(-2, 0, 0)

[node name="GuestSpawn" type="Marker3D" parent="SpawnPoints"]
position = Vector3(2, 0, 0)

[node name="Landmark" type="MeshInstance3D" parent="."]
position = Vector3(0, 1, -5)
mesh = SubResource("Box")

[node name="Light" type="DirectionalLight3D" parent="."]
''', encoding="utf-8")
    (project / "steam_player.tscn").write_text('''[gd_scene format=3]

[node name="Player" type="Node3D"]

[node name="Camera3D" type="Camera3D" parent="."]
position = Vector3(0, 1.6, 0)
''', encoding="utf-8")


def capture(engine, addon, destination):
    """Parse every chapter, then capture the three stages that only read Steam."""
    checkpoints = scripts()
    with tempfile.TemporaryDirectory(prefix="crimson-docs-steam-") as root:
        work = Path(root)
        launch = work / "engine"
        executable = stage_spacewar(engine, launch)
        project = work / "project"
        stage_project(project, addon)
        check_scripts(engine, project, checkpoints)
        (project / "capture.gd").write_text(VIEWPORT, encoding="utf-8")
        for stage in ("connect", "room-ready", "achievement"):
            (project / "steam_room.gd").write_text(checkpoints[stage] + "\n", encoding="utf-8")
            stage_room(project, stage)
            screenshot = work / f"{stage}.png"
            resolution = "460x90" if stage == "connect" else "460x246"
            env = isolated_environment(work)
            env["CRIMSON_STEAM_LESSON_SCREENSHOT"] = str(screenshot)
            log = run_godot(
                [str(executable), "--path", str(project), "--resolution", resolution, "--script", "res://capture.gd"],
                stage=stage, cwd=launch, env=env,
            )
            state = re.search(r"^.+: (unlocked|locked)\s*$", log, re.M)
            if not screenshot.is_file() or CONNECTION not in log or (stage == "achievement" and not state):
                raise RuntimeError(log)
            print(CONNECTION)
            if state:
                print(state.group(0).strip())
            destination.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(screenshot, destination / screenshot.name)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True, help="Stock Godot 4.7 console executable")
    parser.add_argument("--addon", type=Path, default=ADDON, help="Installed addon with Valve runtime DLL")
    parser.add_argument("--output", type=Path, default=DOCS / "images/steam")
    parser.add_argument("--check-only", action="store_true", help="Only parse the tutorial checkpoints in Godot")
    args = parser.parse_args()
    engine = args.godot.resolve(strict=True)
    addon = args.addon.resolve(strict=True)
    if args.check_only:
        with tempfile.TemporaryDirectory(prefix="crimson-docs-steam-check-") as root:
            project = Path(root) / "project"
            stage_project(project, addon)
            check_scripts(engine, project, scripts())
    else:
        capture(engine, addon, args.output.resolve())
