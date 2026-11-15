<!-- Copyright Francesco Di Blasi 2026 - All Rights Reserved -->

# Crimson Framework documentation

This repository contains the Mintlify documentation for the code-first Crimson Framework API. **Docs** contains articles and examples for customers using the purchased addon. **API Reference** contains the Godot class catalog. The current reference was generated from the framework working tree ahead of its next release.

## Preview and check a change

Run these commands from the directory containing `docs.json`. Install Node.js and use the Mintlify CLI through `npx`.

```powershell
npx mint@latest dev --no-open
```

Open the local URL printed by Mintlify. On Windows, run the preview command from the docs directory in WSL. The native Windows CLI can emit backslashes in nested routes, which prevents the sidebar from highlighting the current page.

Run these checks before opening a pull request.

```powershell
npx mint@latest validate
npx mint@latest broken-links --check-anchors
```

## Run guide examples and capture their output

Run the exact GDScript from the solo and LAN quickstarts in temporary Godot projects. The checker starts and leaves a solo session twice, then verifies the two LAN players' cameras and visibility over loopback. The LAN guide uses UDP port 7000.

```powershell
$godot = 'C:\path\to\Godot_v4.7-stable_win64_console.exe'
python scripts/verify_quickstarts.py --godot $godot
python scripts/verify_quickstarts.py --godot $godot --capture images/getting-started
python scripts/verify_player_controls.py --godot $godot --capture
python scripts/capture_inventory.py --godot $godot
```

The capture commands open test windows and save their viewports. The player controls check exercises movement, input mappings, and rebinding. The inventory capture runs the backpack and drag-and-drop examples and checks recorded outcomes. Pass `--addon` if the installed addon is outside the adjacent framework project.

Run `python scripts/capture_steam_tutorial.py --godot $godot --check-only` to parse the cumulative Steam tutorial scripts against the installed addon. With Steam signed in and Valve's runtime DLL beside the Crimson DLLs, omit `--check-only` to also capture the connection, room menu, and achievement-read checkpoints under Spacewar AppID `480`.

## Embed a Visual Script graph

Save the graph in the Godot editor. From the docs checkout, export it with the same Godot 4.7 console executable and Debug addon that you use to author it.

```powershell
$godot = 'C:\path\to\Godot_v4.7-stable_win64_console.exe'
python scripts/export_visual_graph.py `
  --godot $godot `
  --project '../framework/project' `
  --script 'res://path/to/example.crimsonscript' `
  --output 'snippets/visual-graphs/example.mdx'
```

The exporter opens the saved Event Graph in a temporary editor project and captures its layout, displayed types, and connections. Pass `--graph-by-name` with a function or macro name to export that graph. Use `--scene` to open the owner scene first when the viewer should show scene-relative references. Run the command again after changing the source. Keep the generated snapshot and its authored graph together in the review. Use `.json` as the output suffix to export just the snapshot data.

Use self-contained Event Graphs when readers should be able to paste the example into Godot. The portable clipboard payload includes the saved script and its declarations. Check that **Copy graph** appears in the preview and paste it into the Event Graph of a compatible Visual Script. Keep any assets a reader must create in the page instructions.

Import the snapshot and shared viewer on the example's MDX page. Give the viewer a label that identifies this graph on the page. Keep the wiring instructions or GDScript counterpart in the page so readers can also follow the example as text.

```mdx
import { VisualScriptExample } from '/snippets/visual-script-example.jsx';
import { graph } from '/snippets/visual-graphs/example.mdx';

<VisualScriptExample graph={graph} label="Run an example when the scene starts" />
```

To regenerate the bundled viewer after editing its React component or updating a dependency, run `npm ci` followed by `npm run build:visual-graph` in this checkout. Include the rebuilt `crimson-visual-graph.js` with the source changes. Mintlify loads that file through its custom JavaScript support. Preview the page locally and check pan, zoom, fit, and normal page scrolling over the graph.

## Regenerate the Visual Scripting screenshots

From this repository on a Windows desktop, run the capture tools with the Godot 4.7 console executable and a matching installed Debug addon.

```powershell
$godot = 'C:\path\to\Godot_v4.7-stable_win64_console.exe'
python scripts/capture_visual_scripting.py --godot $godot
python scripts/capture_visual_reference.py --godot $godot
python scripts/capture_visual_nodes.py --godot $godot --batch all
python scripts/capture_graph_tools.py --godot $godot
python scripts/capture_visual_declarations.py --godot $godot
python scripts/capture_first_visual_graph.py --godot $godot
python scripts/verify_visual_lifecycle.py --godot $godot
```

Each command uses temporary projects with isolated editor settings and generates its own fixtures. Use `--batch lifecycle` for the event cards and the frame and physics examples, or `--batch pin_legend` for the socket icons. The lifecycle verifier runs the documented examples at three frame rates. The first graph capture runs both stages and captures Godot's Output. The tools use the addon in the adjacent framework project. Pass `--addon` for a different installed copy. The capture scripts accept `--output` to stage images for review.

## Update the API reference

The reference generator combines the framework's class XML prose with signatures exported by Godot from a matching addon. The `scripts/api-prose/` files supply descriptions that have yet to be added to the framework's class XML. Update descriptions in the framework XML when you change a binding there. Remove any overlapping supplement when you regenerate this site.

Keep the guides and the generated reference tied to the same framework build. Update affected examples, regenerate the reference, and review class and navigation changes together. Edit guides and `api/overview.mdx` directly. Edit module and service descriptions in `scripts/api-module-prose.json`.

For a shared gameplay example, add an entry to `scripts/api-workflow-examples/` with a task title, the required scenes or Inspector assignments, the trigger and result, a complete GDScript script, and the member keys used in the script. Link to a guide if the reader needs more context. Member keys use the form `GameResult.properties.ok` or `Game.methods.host`. One listed member hosts the script and the other member pages link to its example. Use `primary` to choose the hosting member explicitly. Shared examples take precedence over individual examples in `scripts/api-member-examples.json`.

To update the development reference, use the local framework checkout with the current Windows Debug addon and Godot 4.7 console executable. Run from the docs repository. Here `..` is the local framework checkout.

```powershell
$godot = 'C:\path\to\Godot_v4.7-stable_win64_console.exe'
python scripts/generate_api.py --framework .. --working-tree --include-input --godot $godot
```

Add `--check` to compare the checkout with the expected output or `--gaps` to list missing prose. Include `--include-input` when regenerating the Input and Rebinding pages from the working tree. Working-tree generation uses the current class XML for trusted publisher pages. Supply a matching `--publisher-dll` or `--publisher-binding-docs` to reflect those bindings too. When tagging the documented API, use its release tag with `--ref` in place of `--working-tree` and supply the matching trusted build or binding export. Run `python scripts/generate_api.py --help` for all options.
