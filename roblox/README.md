# Primordia for Roblox

A Roblox version of Primordia, written in Luau. It has its own title screen and settings menu. It's a separate, simpler game from the web version.

## Open it in Roblox Studio
1. Download `Primordia.rbxlx` from this folder.
2. Double-click it, or open it from Roblox Studio with **File > Open from File**.
3. Press **Play**. The world builds itself when the game starts, which takes a few seconds.

## Publish it
1. In Studio, choose **File > Publish to Roblox** and give the game a name.
2. To keep players' progress, open **Game Settings > Security** and turn on **Enable Studio Access to API Services**. Saving uses a DataStore.
3. To add music, upload audio to Roblox and put its ids in `Config.MusicIds` (ReplicatedStorage > Primordia > Config). The Music volume setting controls it.

## What's in it
- **Title screen:** Continue, New Game, Settings and How to Play, over a flying view of the island.
- **Settings:** music and sound effects volume, graphics quality (Low, Medium, High), field of view, damage numbers, camera shake and an FPS counter. Settings are saved with your progress.
- **Cell stage:** a pond with 4 biomes. Eat food that suits your mouth and earn DNA.
- **Evolve:** after earning 120 DNA, choose to be a **fish** (a sea with 5 biomes) or a **land animal** (an island with 6 biomes), and **solo**, **pack** or **hive**.
- **Creature editor:** 43 parts with stats, 15 of them found in biomes. Pick a color and a way of life.
- **An evolving world:** each change to your creature is a new generation. Wild creatures level up and gain parts, and every 3 generations the world enters a new age, up to the Crystal Age.

## Controls
WASD or the thumbstick to move, Space to jump or swim up, click, F or the Bite button to bite, E to open the editor, P for settings.

## Files
- `src/shared`: settings, part catalog and creature builder (ReplicatedStorage)
- `src/server`: world, creatures, saving and game rules (ServerScriptService)
- `src/client`: title screen, settings, HUD, editor and effects (StarterPlayerScripts)
- `build_place.py`: run `python roblox/build_place.py` to rebuild `Primordia.rbxlx` after editing the scripts.
- `default.project.json`: the same layout for [Rojo](https://rojo.space) users.
