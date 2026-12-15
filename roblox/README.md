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
- **Settings:** music and sound effects volume, graphics quality (Low, Medium, High), field of view, damage numbers, camera shake and an FPS counter. Settings are saved with your progress.
- **Cell stage:** a pond with 4 biomes. Eat food that suits your mouth and earn DNA.
- **Evolve:** after earning 120 DNA, choose to be a **fish** (a sea with 5 biomes) or a **land animal** (an island with 6 biomes), and **solo**, **pack** or **hive**.
- **Creature editor:** 115 parts, some of them found in biomes.
  - Drag the body to bend it. Pull the yellow balls at the head and tail to stretch it (2 to 14 spine points).
  - Drag parts along the skin. Make them bigger, longer, wider, turned, or on one side only.
  - Use the mouse wheel on the body or a part to change its size, or over empty space to zoom. Drag empty space to look around.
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
