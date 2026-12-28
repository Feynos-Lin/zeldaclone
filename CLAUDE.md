# Wrenmoor: handoff notes

Original action adventure (no Nintendo or other studios' names, characters or assets). Native Fedora and Android builds, never browser. Godot 4.8, Forward+ on desktop, Mobile renderer on Android. The owner prefers full polygon counts and characters that match his reference images.

A push to `main` builds and publishes a release (`.github/workflows/build.yml`).

## Code (`scripts/`, everything is built in code from `main.tscn`)
- `main.gd` day cycle and light (`SKY_KEYS`), where the dead wait (`LAIRS`), waystones (`STONES`), ash, saving (`user://save.cfg`), dialog, quests, boss reward
- `world.gd` terrain, forest, grass, village, ward-stones, cave; `nature.gd` trees, ferns, rocks; `carpentry.gd` bevelled timber, cottages, barrels; `interiors.gd` rooms; `arena.gd` the boss's hall; `build.gd` shared helpers
- `person.gd` loads a 163-bone character and poses it (IK for hands and feet); `moves.gd` holds every pose and attack as keyframes with hit and cancel windows
- `motion.gd` walking, running, stopping and standing: blends motion-captured strides (`assets/motion/motion.json`, made by `tools/motion/make_motion.py` from the CMU library) by speed and direction, then locks feet to the ground; `action()` plays whole recorded strikes and the roll (`tools/motion/make_moves.py`), `heft()` gives hands, blade and chest their lag; `hair.gd` + `hair.gdshader` swinging hair
- `player.gd` the hero's combat; `foe.gd` the dead; `warden.gd` the boss; `npc.gd` villagers; `animal.gd`
- `graphics.gd` quality levels and resolutions; `controls.gd` keyboard, pads and the remap wizard; `touch_controls.gd`

## Assets and what makes them
- `assets/people/{full,lite,tex}` from `tools/people/make_people.sh` (MakeHuman CC0 bodies, simulated cloth). `full` is about a million triangles each for the hero, guard, Ysel, Pip and the boss, used on High and Ultra; `lite` is about 100,000, used otherwise and always on Android. The GLBs carry no images; `person.gd` applies the materials.
- `assets/animals` from `tools/animals/make_animals.py`; `assets/materials` from `tools/materials/make_materials.py`; `assets/sfx` and the boss music from `tools/sfx/make_sfx.py`; the forest theme from `tools/music/`

- What people wear on top of the simulated clothes (hoods, wraps, bracers, straps, quivers, patches) is `tools/people/gear.py`. `shaders/gear.gdshader` adds creases, stains, scuffs and mud: UV2.x is how much a spot creases, UV2.y its height above the ground. Hair meshes must keep a huge `lod_bias` (person.gd) or distance simplification tears them apart.

## Checks
- `WREN_SMOKE=1 wrenmoor --headless` loads the whole game, prints `smoke ok` and quits. The build runs this.
- `WREN_QUALITY=0..3` forces a quality level, `WREN_FRESH=1` ignores the save, `WREN_LIGHT=1` uses the phone's lighter world.

## Next
1. Frame rate on the owner's PC (RX 9070 XT, 5700X3D) and on his phone has not been measured. If it's low: shadow distance and grass first.
2. Photo-scanned surfaces (Poly Haven, ambientCG; both CC0) in place of the generated ones.
3. More kinds of enemy, more weapons, a second area past the cave.
4. A Windows installer.
