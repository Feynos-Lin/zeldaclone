# Wrenmoor

A photorealistic, souls-like action adventure built with Godot 4.8. It runs natively on Fedora/Linux and Android.

You start in Wrenmoor, a village in a forest clearing. Past the ward-stones a trail winds through the woods to Hollow Cave, where the dead keep crawling out. More of them wake at night, and something with a bell waits at the bottom.

## Install

Every push to `main` builds a new release (see the Releases page):

- **Fedora:** `sudo dnf install ./wrenmoor-*.rpm`, then launch Wrenmoor from the app menu or run `wrenmoor`. Needs a graphics card with Vulkan.
- **Other Linux:** extract the `.tar.gz` and run `./wrenmoor`.
- **Android:** download the `.apk` and open it (allow installs from your browser or file manager when asked). 64-bit phones only.

## Controls

| | Keyboard / mouse | Controller (Xbox names) |
|---|---|---|
| Move | WASD | Left stick |
| Camera | Mouse | Right stick |
| Light attack | Left click | RB |
| Heavy attack (hold to charge) | Shift + click, or K | RT |
| Shield (hold; tap as a blow lands to turn it) | Right click | LB |
| Dodge (hold to sprint) | Space | B |
| Jump | F | A |
| Talk, rest, advance text | E | A |
| Medicine | R | X |
| Use item: bow or bomb | G | LT |
| Change item | Q / mouse wheel | Y or D-pad |
| Lock on (flick the camera to switch target) | Tab / middle click | Click right stick |
| Pause menu | Esc | Start |
| Fullscreen | F11 | |

On a phone the same actions have on-screen buttons.

## Combat

- Attacking, blocking, dodging and sprinting use **stamina**. Run dry and a blocked blow breaks your guard.
- Dodges pass through blows for a moment: a quick step when locked on, a roll otherwise. Attack out of a dodge or a sprint for a thrust.
- A block at the last instant is a **perfect guard**: it costs nothing and wears down the enemy's balance. Heavy blows do too. When an enemy buckles, press light attack beside it for a finishing blow.
- Health you've just lost shows amber. **Strike back quickly to win it back.**
- **Waystones** are where you rest: health and medicine refill, the game saves, you can spend ash to grow stronger, and the dead get back up.
- The dead leave **ash**. Fall, and yours stays where you fell until you fetch it. Fall again first and it's gone.

### Graphics settings

In the pause menu:

- **Graphics:** Low, Medium, High or Ultra. High and Ultra use the full-detail characters and bounced light.
- **Upscaling:** draws fewer pixels and sharpens the result. The first thing to try if it runs slowly.
- **Show fps**
- **Resolution (desktop):** Native, or 1280x720 to 2560x1440 (16:9), 1280x800 to 1920x1200 (16:10), 1024x768 to 1920x1440 (4:3), 1280x1024 (5:4), 2560x1080 and 3440x1440 (21:9).
- **Resolution (Android):** the 3D render resolution, 480p to Native.
- **Display, Music**

### Controllers

Xbox-style (XInput) pads, PlayStation, Nintendo, and the DInput pads in Godot's built-in controller database work as soon as they're plugged in or paired, on Fedora and Android. Pads with an X/D mode switch work in either mode. On-screen prompts use your controller's own button names, and it rumbles when you're hit or land a strike.

If a controller isn't recognized or its buttons come out wrong, open the pause menu and choose **Controller setup**, then press each button as asked (anything you don't press within 8 seconds is skipped). The mapping is saved for that controller model. **Reset controller mapping** returns it to the default layout.

## Side quests

- Wenna lies sick in one of the cottages. Her satchel, with her medicine in it, is somewhere near the graves.
- Farmer Hobb's five hens have got out.
- Tamsin's three archery targets, against the clock.
- Old Brannoc wants the dead thinned out.
- Dorran needs bone shards to sharpen your sword.

## Credits

Walking, running and standing are real people's movements. The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217.

Body shapes come from MakeHuman (CC0).

## Project layout

See `CLAUDE.md`.

`android/debug.keystore` is a throwaway signing key kept in the repo so each new APK installs over the previous one. Use your own key before publishing anywhere.
