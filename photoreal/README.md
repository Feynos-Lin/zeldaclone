# Photoreal look test

A separate Godot 4.8 (Forward+) project: a cottage in a forest clearing at golden hour, the start of Wrenmoor's move to a photorealistic look. See `CLAUDE.md` in the repo root for status and plans.

1. `pip install numpy scipy opencv-python-headless`, then `python3 make_materials.py materials` writes the surface textures (about 3 minutes; not kept in git, their import settings are).
2. Open the folder in Godot 4.8, or export the `Linux` preset.

Controls: WASD / left stick to walk, mouse / right stick to look, Shift to run, 1-8 jump to viewpoints, F1 bounce light, F2 light shafts, F3 FSR2 upscaling, Esc quits.
`PHOTO_OUT=<dir>` saves the viewpoints as PNGs and quits.

The people come from `people_src/make_people.sh` (Blender as a Python module). Body shapes, expressions and rig are MakeHuman's CC0 assets.
