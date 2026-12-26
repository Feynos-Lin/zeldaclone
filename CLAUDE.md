# Wrenmoor: handoff notes

Original action-adventure in the spirit of N64/GameCube Zelda (no Nintendo names, characters or assets). Native Android and Fedora builds, never browser.

**Direction (owner's decision, Dec 26 2026): the whole game moves to the photoreal style in `photoreal/` and replaces the old build.** The old game (repo root, Godot 4.4.1, Compatibility renderer, v0.1.14 on `main`) stays available until the new one does everything it does. Full polygon counts are preferred.

## photoreal/ (Godot 4.8, Forward+), branch `photoreal`
- `scene.gd` builds the clearing, forest, cottage and people in code. Keys 1-8 are viewpoints; `PHOTO_OUT=<dir> PHOTO_VIEWS=people,face_hero` saves screenshots.
- `make_materials.py` generates the surface textures (git-ignored).
- `people/*.glb`: hero, guard (Old Brannoc), lady (Grandmother Ysel), child (Pip). About 0.75-1.15 million triangles each, 163-bone rig, material names drive `person_mat()`; hair uses `hair.gdshader`.
- `people_src/`: the tools that make them. `make_people.sh` runs it all. `human.py` body and expression shapes (MakeHuman CC0 targets), `outfit.py`/`dress.py` cloth-simulated clothes and armour, `head.py` skin, eyes, brows, hair, `build.py` textures, weights and export.

## Next
1. Measure frame rate on the owner's PC (RX 9070 XT, 5700X3D, Fedora KDE). If low: hair and cloth out of far shadow splits first, then LODs.
2. Walk, run, jump, sword, shield, talk and spear-stomp animations on the 163-bone rig. Rest pose is arms down, not A-pose. Expressions exist as MakeHuman targets and could become blend shapes.
3. Remake the other villagers, zombies, animals and items with the same tools.
4. Move over the village, cave, interiors, quests, combat, menus, music and controller support from the root project.
5. Android needs the Mobile renderer, baked light, lighter hair and lower texture sizes.
6. Replace generated cloth, leather and steel maps with photo scans (Poly Haven, ambientCG; both CC0).

## Combat direction (owner's request, Dec 26 2026; after the graphics move)
Souls-like, inspired by the feel of Bloodborne and Lies of P (mechanics only, nothing copied):
- Stamina for attacks, dodges, blocking and sprinting; lock-on camera; light, heavy and charged attacks with committed animations.
- Quick sidestep when locked on, roll otherwise, both with brief invulnerability.
- Block, perfect guard (well-timed block) that wears down an enemy's posture, stagger, then a finishing blow.
- Win back recently lost health by striking back quickly.
- Limited healing, checkpoints that refill it and bring enemies back, dropped currency recoverable after death.
- Fewer, more dangerous enemies with readable wind-ups; at least one boss in the cave.
Drive it from animation timing (hit windows, cancel windows), so do the 163-bone rig's animation set with this in mind.
