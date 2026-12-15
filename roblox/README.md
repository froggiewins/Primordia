# Primordia for Roblox

A Roblox version of Primordia, written in Luau. It has its own title screen and settings menu. It uses the web version's 3D models, body shapes and 115 parts, with simpler rules.

## Open it in Roblox Studio
1. Download `Primordia.rbxlx` from this folder.
2. Double-click it, or open it from Roblox Studio with **File > Open from File**.
3. Press **Play**. The world builds itself when the game starts, which takes a few seconds.

## Publish it
1. In Studio, choose **File > Publish to Roblox** and give the game a name.
2. To keep players' progress, open **Game Settings > Security** and turn on **Enable Studio Access to API Services**. Saving uses a DataStore.
3. **To show the real models in a published game**, open **Game Settings > Security** and turn on **Allow Mesh / Image APIs**. Roblox asks that the game's owner is 13 or older and ID-verified. Without it, the game still works but shows simple rounded shapes. Testing in Studio needs nothing.
4. To add music, upload audio to Roblox and put its ids in `Config.MusicIds` (ReplicatedStorage > Primordia > Config). The Music volume setting controls it.

## What's in it
- **Title screen:** Continue, New Game, Settings and How to Play, over a flying view of the island.
- **Living cell look:** buttons are cells with a drifting nucleus, and your health is a membrane of beads around a heart. In the pond, the beads around your DNA show how close you are to evolving.
- **Settings:** music and sound effects volume, graphics quality (Low, Medium, High), field of view, damage numbers, camera shake and an FPS counter. Settings are saved with your progress.
- **Cell stage:** an underwater pond with 4 biomes. Eat food that suits your mouth and earn DNA.
- **Big worlds:** hills, mountains, lakes and forests that load around you as you travel. The island and the sea are each over 5,000 studs wide.
- **Fair fights:** only one hunter goes after you at a time, and it gives up if it can't catch you. Hunters also chase plant eaters.
- **Evolve:** after earning 120 DNA, choose to be a **fish** (a sea with 5 biomes) or a **land animal** (an island with 6 biomes), and **solo**, **pack** or **hive**.
- **Unlocking parts:** you start with a few. Eating unlocks a cell's first parts. Glowing crystals (pond) and fossils (land and sea), marked by beams of light, unlock the parts of their biome, and beating a species teaches you some of its parts.
- **Creature editor:** the same layout, tools and part categories as the web version.
  - Drag a part from its card onto the body, and drag it off to remove it.
  - Drag the body to bend it. Pull the yellow ◆ handles to stretch it.
  - Use the mouse wheel on the body or a part to change its size. Q and R spin a part. Drag empty space to look around.
  - Ten tools on keys 1 to 0: stretch, tilt, paint, pick color, copy, erase, smooth, symmetry, skin and x-ray.
  - Pick body, stripe and part colors, one of 6 skins and a way of life. Undo and redo.
- **An evolving world:** each change to your creature is a new generation. Wild species change shape, colors and parts, and every 3 generations the world enters a new age, up to the Crystal Age.

## Controls
WASD or the thumbstick to move, Space to jump or swim up, click, F or the Bite button to bite, E to open the editor, P for settings.

## Files
- `src/shared`: settings, creature designs, part catalog and model data (ReplicatedStorage)
- `src/server`: world, creatures, saving and game rules (ServerScriptService)
- `src/client`: title screen, settings, HUD, editor, and drawing of creatures and scenery (StarterPlayerScripts)
- `export_models.py`: run `python roblox/export_models.py` (needs numpy) after changing the web version's models or part list. It writes `src/shared/Models` and `src/shared/Catalog.lua`. Heavy models are made lighter to fit Roblox's memory limit for meshes made while playing.
- `build_place.py`: run `python roblox/build_place.py` to rebuild `Primordia.rbxlx` after editing the scripts.
- `default.project.json`: the same layout for [Rojo](https://rojo.space) users.
