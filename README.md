# GMSkelPlayer

Plays 2D skeleton characters in GameMaker: the JSON files of the open-source [Rigby2D](https://github.com/jaisurya-dev-art/rigby2d) editor, with their
bones, meshes, IK, skins, events, physics and state machines. Written in GML: nothing to install, the same on every platform.

GMSkelPlayer is compatible with Rigby2D. It is not made or endorsed by Rigby2D's authors.

```gml
// Create
skeleton = skelplayer_load("hero.json");          // hero.json, hero.atlas and hero.png are included files
hero = skelplayer_create(skeleton, x, y);
skelplayer_play(hero, "walk");

// Step
skelplayer_update(hero);

// Draw
skelplayer_draw(hero);
```

## When to use it

**A good choice for:**

- Characters made in the free Rigby2D editor, played with their bones, skins, physics and state machines.
- Characters that change clothes, aim at the mouse or react to hits on the head or body.
- Crowds of the same character: 500 recorded ones took 5 ms a frame on our Windows PC.

**Better with something else:**

- Characters made in Spine: GameMaker opens Spine files itself, with no extension.
- Small characters with a few frames: normal sprites are much lighter, as 10 live skeletons took 15.8 ms a frame on our Windows PC.
- Cut-out characters made in SpriteLoop: GMSpriteLoop plays those files.

## Quick start

1. Copy the scripts `SkelPlayer`, `SkelPlayer_load`, `SkelPlayer_pose`, `SkelPlayer_machine` and `SkelPlayer_draw` and the shader `shd_skelplayer` from
   `source/GMSkelPlayer_gml` into your project.
2. Export from the editor as JSON with an atlas, and add the files as Included Files, with lower-case names.
3. Use the code above.

[docs/GUIDE.md](docs/GUIDE.md) goes through everything with examples. [docs/API.md](docs/API.md) has every function.

## Do you need this? GameMaker can open Spine files itself

GameMaker has its own reader for Spine's JSON, and Rigby2D can write that layout. So we tried it: the demo character, exported by Rigby2D, opened with `sprite_add` on Windows in
runtime 2024.14.4 (19 December 2026).

| What we did | What GameMaker did |
|---|---|
| Opened the 3.8, 4.2 and 4.3 files as they are | **the game crashed**, with all three |
| A character with a picture sequence | refused: "Region not found" |
| The 4.2 file, with `"name": null` added by hand to every key that hides a picture | opens and plays |
| The same, with a two-colour tint that is animated | **crashed when drawn**, until the slot got a starting `dark` colour too |
| The 3.8 and 4.3 files with the same two repairs | still crashed |

After both repairs, the 4.2 file showed bones, skins, IK, changes in the draw order, and clothes on the right bones. What was missing in our pictures:

- **physics**: the scarf stayed stiff
- **the mouth**, which is an animated mesh, did not move
- **state machines**: GameMaker has nothing for them

Use GameMaker's own reader if you draw in Spine, or if a repaired 4.2 file has everything you need. Use GMSkelPlayer to play Rigby2D's files as they are, with physics and state machines,
or to draw crowds. This is one character and one runtime version: yours may do better or worse.

**About licences.** The [Spine Runtimes licence](https://esotericsoftware.com/spine-runtimes-license) asks for a Spine Editor licence from those who put the Spine Runtimes in their products. We found no
page that says what this means for files from another editor played by GameMaker's built-in reader. GMSkelPlayer contains no Spine code. We are not lawyers: ask Esoteric Software if it matters to you.

## What it plays

Read from JSON in the formats **3.8, 4.2 and 4.3**. 4.0 and 4.1 are read like 4.2, with a warning, as Rigby2D does not write them. Any other version is refused with a clear message.

| In the file | Supported | Notes |
|---|---|---|
| Bones, all five ways to inherit | yes | also keys that change the way (4.2 and later) |
| Slots, draw order and its changes | yes | the 4.3 keys that order one folder only are left out, with a warning |
| Skins, skin bones and constraints | yes | several at once |
| Pictures (region attachments) | yes | |
| Picture sequences | yes | |
| Meshes, weights, linked meshes | yes | |
| Mesh animation (deform) | yes | |
| Colour, transparency, two-colour tint | yes | also separate keys for colour and alpha |
| Blend modes: normal, additive, multiply, screen | yes | |
| Clipping masks, hollow and inverted | yes | cut on the CPU: costly on big meshes |
| Bounding boxes | yes | as hit areas |
| Paths and path constraints | yes | |
| IK with one and two bones, softness, stretch, compress | yes | |
| Transform constraints, 3.8 to 4.2 and the mappings of 4.3 | yes | |
| Physics | yes | also moved by the character's way through the room |
| Sliders (4.3) | yes | |
| Bezier, stepped and straight keys | yes | exact curves, not a table |
| Events with their numbers, text and sound data | yes | your game plays the sound |
| Point attachments | read | their place is the bone's: use `skelplayer_bone_get_position` |
| State machines | yes | states, groups, blend spaces, layers, conditions, triggers, inertialization |
| Atlas: several pages, rotated, trimmed, premultiplied | yes | both atlas layouts |
| Binary `.skel` files | **no** | export as JSON |
| Rigby2D scenes (several skeletons in one file) | **no** | load each skeleton |

## Tested on

19 December 2026, GameMaker runtime 2024.14.4.268. The self-test plays seven of Rigby2D's own example and test skeletons, and the demo character, and compares every bone, corner and colour with what
Rigby2D's official runtime gives. It also tries 40 damaged files (12 in the browser), loads and frees 30 times, and compares pictures.

| Platform | Result | Where |
|---|---|---|
| Windows | 3274 passed, 0 failed | Windows 10 PC |
| macOS | 3274 passed, 0 failed | Mac mini (Apple chip) |
| Linux | 3274 passed, 0 failed | Ubuntu 24.04, virtual machine |
| HTML5 | 3196 passed, 0 failed | Microsoft Edge |
| iOS | 3274 passed, 0 failed | simulator |
| Android | 3274 passed, 0 failed | emulator, Android 15 |
| iOS | 3274 passed, 0 failed | real iPhone 13 (22 December 2026) |
| Android | 3274 passed, 0 failed | real Pixel 9, Android 17 (22 December 2026) |

Bone and corner positions match the official runtime to the 5 decimals its reference values are stored with. The browser runs fewer checks, as some read and write files in ways a browser can't.

After the Kraken page was added, on 29 December 2026, Windows, macOS and Linux passed 853 checks and the browser 775, with 0 failed: all those that don't need Rigby2D's own example files. With the new Walker, Deep sea, Range and Crowd pages, on 1 January 2027, Windows, macOS and Linux passed the same 853 and the browser the same 775; the phones were not run again.

Then, also on 1 January 2027, the light shader of the demo was changed, because the Android emulator refused it and drew the characters without their relief, and 11 checks were added: every shader of the demo compiles. Windows, macOS and the Android emulator passed 864 checks and the browser 786, with 0 failed, and the Kraken page shows right on the emulator. Linux was not run again; the code that desktops draw with is the same as before.

On 2 January 2027 the demo's pages were opened on a real iPhone 13 for the first time, by the test itself and not by hand. Skies and land showed wrong there, as phones count with fewer digits in a shader unless it asks for more; now the demo's shaders ask. The iPhone and macOS passed 864 checks, with 0 failed, and every page shows right.

On phones the demo draws its scenes at 0.6 of the screen's width and height, and the text and buttons at full size. On the iPhone 13 that gives 60 frames a second on the Walker, Range and Crowd pages instead of 36 to 43; Kraken and Gallery run at 60 as well. Deep sea stays at 40, as its time goes to the physics of the bones. The Pixel 9 passed the same 864 checks on that day and shows every page right, at 57 to 60 frames a second; Deep sea runs at 30 there. Desktops and browsers draw at full size.

The page itself was played in a browser and filmed on Windows.

**Not tried:** tablets and other phones than the iPhone 13 and Pixel 9, playing by hand on a phone, Safari and Firefox, consoles, compiled builds (YYC), and characters drawn by other people beyond the seven examples.

## Speed

One character here is Kip: 25 bones, 24 pictures and meshes, about 320 corners, a mask, IK and physics. Milliseconds for one frame, interpreted builds (VM).

*Live* is posing and drawing a character that can do everything. *Recorded* is a clip made with `skelplayer_clip_create`.

| Characters | Mac mini, live | Mac mini, recorded | Windows PC, live | Windows PC, recorded | Edge on that PC, live | Edge, recorded |
|---|---|---|---|---|---|---|
| 1 | 0.7 | 0.01 | 1.6 | 0.05 | 0.9 | under 0.1 |
| 10 | 7.1 | 0.06 | 15.8 | 0.14 | 6.5 | under 0.1 |
| 100 | 71 | 0.5 | 158 | 1.0 | 63 | 0.8 |
| 500 | 354 | 2.4 | 797 | 5.0 | 321 | 3.1 |

A frame at 60 fps has 16.7 ms for the whole game. About 10 live characters fit comfortably on the Mac mini and in the browser. On the Windows PC 10 of them already fill the frame, so plan for about 5. 500 recorded ones took 5 ms or less everywhere.
Use live characters for those the player meets and recorded ones for the crowd. `skelplayer_update(ch, dt, false)` saves the posing of a character nobody sees.

These are the best times of each run; with 100 or 500 live characters the averages were 5 to 10% higher, with 10 of them 13% higher on Windows and 36% in Edge. The Windows PC is a laptop chip from 2017 (Core i7-7700HQ) that also runs other programs: a plain GML loop took 1.7 times as long there as on the Mac. Edge measures time in steps of 0.1 ms, so its smallest values are rough.

All live characters on one texture page go out in one draw call. A recorded one takes a draw call each.

## Demo

`source/GMSkelPlayer_gml/GMSkelPlayer.yyp`, for GameMaker LTS 2026 / 2024.14. Its character Kip was drawn for this project.

- **Kraken**: a kraken of 153 bones (75 with physics, 1,062 mesh points) comes out of a night sea at Kip's boat. Aim with the mouse and hold to shoot; its arms give way where they are hit. Buttons show the bones, change
  its skin with a sweep, and make it roar. The kraken, the boat and Kip are characters of GMSkelPlayer; the sky, the sea and the light are five ordinary GameMaker shaders of the demo, given to `skelplayer_draw` with `shader_set`.
  `tools/character/make_kraken.py` draws and rigs the kraken and the boat.
- **Walker**: a machine on six legs crosses a plain in the evening. Its feet stay where they stepped: the game moves six IK targets and the legs follow. Click where it should go.
- **Deep sea**: glowing jellyfish whose arms are bones with physics. They swim after the mouse and push each other away.
- **Gallery**: every animation, aiming at the mouse, three outfits and hats that mix, flipping, size, the bones. Each step plays a sound through an event.
- **Range**: a state machine drives Kip over a meadow. Run, jump, aim and shoot at balloons; shots start at the blaster, and hit areas tell the head from the body.
- **Crowd**: 1 to 500 Kips on a beach before the kraken, live or recorded, with the milliseconds they take.

`tools/character` draws and rigs all of them. `SKELPLAYER_RUN=film-<name>` (see `scr_film`) writes one of the demo's films picture by picture.

## Support

GMSkelPlayer is free, also in games that you sell (see the licence). If it helps your game, you can support Kaguva
on Ko-fi: https://ko-fi.com/kaguva. Tips pay for new extensions and test devices. They are never required.

## Licence

Free, also in games you sell, with one line in the credits: *Uses GMSkelPlayer by Kaguva*. See [LICENSE](LICENSE).
The maths follows the source of the Rigby2D runtime (MIT or Apache-2.0): see [LICENSE-THIRD-PARTY.txt](LICENSE-THIRD-PARTY.txt), which goes with your game too.
