# Primordia

A 3D evolution game in a single HTML file: grow from a cell in the tide pools, then choose to become a fish or a land animal. Build your creature in a drag-and-drop editor with a bendable spine and 115 parts, each with its own abilities.

- **Fish or land:** fish swim freely up and down (Space and Shift); land animals walk.
- **Solo, pack or hive:** hunt alone and stronger, travel with a pack, or lead a swarm of workers that gather food. You can change this in the editor.
- **Biomes:** 4 in the cell stage, 6 on land and 5 in the sea. Each has its own scenery, animals and parts to unlock.
- **A world that evolves:** each time you evolve, other creatures gain parts and strength, and the landscape moves through five ages.
- **Your own species:** kin, colonies and wanderers live all over the map. Greet wanderers to recruit them.

The editor has ten tools on keys 1 to 0: Stretch, Tilt, Paint, Eyedropper, Duplicate, Eraser, Smooth, Symmetry, Skin texture and X-ray. Undo is Ctrl+Z and redo is Ctrl+Y.

**Play:** https://froggiewins.github.io/Primordia/

**Roblox version:** [`roblox/`](roblox/README.md) has a Roblox Studio game with the same models and stretchable bodies, simpler rules, a title screen and settings. Open `roblox/Primordia.rbxlx` in Studio.

## Files
- `primordia.html`: the playable game, with all models embedded.
- `src/primordia.src.html`: the game source. Edit this one, not `primordia.html`.
- `models/build_models.py`: builds every part model in Blender and exports `primordia_parts.glb`.
- `tools/embed_models.py`: embeds the GLB into the source and writes `primordia.html`.

## Rebuild
```
"C:\Program Files\Blender Foundation\Blender 4.4\blender.exe" -b --python models\build_models.py
python tools/embed_models.py
```
