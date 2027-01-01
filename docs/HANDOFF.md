# Hand-over notes

For whoever works on GMSkelPlayer next.

## Layout

| Path | What |
|---|---|
| `source/GMSkelPlayer_gml/scripts/SkelPlayer_load` | JSON to flat arrays; every check of the file |
| `.../SkelPlayer_pose` | timelines, curves, bones, constraints, IK, physics, vertices |
| `.../SkelPlayer_machine` | state machines |
| `.../SkelPlayer` | the public API, atlas reader, tracks, bones moved by code, hits |
| `.../SkelPlayer_draw` | vertex buffers, batches, masks, recorded clips |
| `.../scr_tests`, `scr_tests_player` | the self-test: reference results, then the library itself |
| `.../scr_demo` | the demo's menu, the gallery and the speed test |
| `.../scr_stage`, `scr_kraken`, `scr_land`, `scr_deep`, `scr_beach` | the demo's scenes, and the stage with light, shadow and glow they share |
| `.../scr_film` | writes films of the scenes, one picture per 1/60 second: `SKELPLAYER_RUN=film-<name>[-<one picture in N>[-<from s>[-<to s>]]]` |
| `tools/character` | draws and rigs Kip, the kraken, the boat, the walker and the jellyfish; sounds |
| `tools/reference` | runs the official JavaScript runtime and writes `*.golden.json` |
| `tools/gen_project.py` | writes the `.yy` and `.yyp` files from the folders and `project.json` |
| `tools/gen_api.py` | writes `docs/API.md` from the comments |
| `tools/windows`, `web`, `linux`, `mac`, `android` | build a copy with Igor and run the test (`mac` also has iOS) |

Never use `gm-cli resourcetool` on the project. Add a script as a folder with a `.gml`, then run `gen_project.py`.

## How a pose is made

`skelplayer_update`: time moves on (tracks or machine) → setup pose → timelines → bones moved by code → world matrices → constraints in the file's order → callbacks.
Skeleton space is the editor's (Y up, degrees counter-clockwise). `__skelplayer_room` turns it into room space with the character's x, y, scale and angle; only that step knows that
Y points down in GameMaker.

Names are looked up once, at loading. From then on everything is an index into flat arrays, because struct reads are the slow part of GML.

## Traps that already cost time

- Struct fields must not be named like GameMaker's built-ins (`layer`, `depth`, `speed`, `visible`, `score`): the browser runner renames them. JSON keys with such names are handled in `__skelplayer_repair`.
- `x`, `y` and `id` can't be local variables or arguments in GML.
- GameMaker treats numbers less than 0.00001 apart as equal, so an event could fire one step early. Times are compared as `(a - b) * __SKP_EXACT > 0`.
- Wrap a loop's time like the official runtime, `(t mod d + d) mod d`. At the very end of a round, `t - d * floor(t / d)` can land on another key.
- The first physics step measures from the setup pose, not from the first animated pose.
- In browsers `dcos`, `dsin` and `darctan2` use pi with too few digits, and `arccos` snaps near 1. Poses then drift by up to 0.35. The library uses radians with `__SKP_RAD`, `__SKP_DEG` and `__skelplayer_arccos`.
- In browsers `filename_path("kip.atlas")` returns the whole name when there is no folder.
- An Android emulator that has just booted can close the app within a moment of opening it, before GameMaker starts (`onDestroy` in the log, no error). Open it a second time.
- If an Android build is stopped during Gradle, the generated project in `src_*/_cache/Android/Default` can be finished with `gradlew assembleRelease` alone, without Igor.
- `display_reset` hung the speed test in a Windows session nobody was watching. The test no longer uses it.
- Igor goes on after an error in the GML and still writes a game. The scripts look for "Fatal Error while compiling".
- A vertex must be written whole, in the order of its format.
- `buffer_load` keeps a byte order mark in browsers.
- A sprite made by `sprite_add` in a browser has no size until it has arrived: `skelplayer_is_ready`.

## Where the time goes

Measured on a quiet Mac mini, interpreted (VM), for one character with 25 bones and about 320 corners: tracks 5, setup pose 12, timelines 44, bones and constraints 135, room 37,
vertices 514 microseconds. A plain picture costs about 4, a mesh of 48 to 72 corners 70 to 125. There is no single slow spot: it is the interpreter doing ordinary steps. Two things that looked
promising did not help: writing a corner with two calls instead of four (4% faster), and making masks cheaper still (they are about 1% of the total now). What would help is native code, or bones in the
vertex shader with one draw call for each character. Recorded clips avoid the cost.

A corner is `float4` (x, y, u, v) and `float3` (colour, dark colour, alpha); `shd_skelplayer` unpacks the colours. Under a shader of the game it is an ordinary sprite vertex.

## The reference results

`node tools/reference/golden.mjs` needs a checkout of the Rigby2D repository. It plays a skeleton in their own runtime and writes bone, slot and vertex values for several times,
mixes, skins and machine inputs. `datafiles/kip.golden.json` ships with the project. Their own example skeletons are not ours to share: put them in `datafiles/ref/` of a *copy* to test with them.

## Updating to a newer Rigby2D

The format is in beta. Look at their change log, export one skeleton in each format, write new golden files, and run the self-test. A new minor version is refused until
`__skelplayer_parse` is told about it.
