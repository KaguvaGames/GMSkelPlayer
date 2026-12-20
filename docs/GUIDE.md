# Guide

How to use GMSkelPlayer, from the first character to a crowd. [API.md](API.md) has every function.

## 1. Getting a character into the game

In the Rigby2D editor, export the skeleton as **JSON** (3.8, 4.2 or 4.3) with a **texture atlas**. You get three files:

| File | What it is |
|---|---|
| `hero.json` | bones, skins, animations |
| `hero.atlas` | where each picture is on the page |
| `hero.png` | the page |

Add them to the project as *Included Files*, not as a sprite. Keep their names in lower case: GameMaker renames included files on some platforms.

```gml
// Create event of a controller: load each skeleton once
global.hero_skeleton = skelplayer_load("hero.json");
if (global.hero_skeleton == undefined) show_debug_message(skelplayer_get_error());

// Create event of the player
hero = skelplayer_create(global.hero_skeleton, x, y);
skelplayer_play(hero, "idle");

// Step
hero.x = x;
hero.y = y;
skelplayer_update(hero);

// Draw
skelplayer_draw(hero);

// Clean Up
skelplayer_destroy(hero);
```

A hundred enemies share one loaded skeleton: load once, create a hundred characters.

**Other ways to load**

- `skelplayer_load_buffer` and `skelplayer_load_string`: for files you downloaded or unpacked. You pass the pages as sprites.
- `skelplayer_load_images`: single pictures instead of an atlas. Each picture is its own texture page, so it costs many more draw calls.

**In a browser** the page arrives a moment later. Drawing before that shows nothing. `skelplayer_is_ready(skeleton)` says when it is there.

**What was left out** of a file is in `skelplayer_get_warnings(skeleton)`. Look at it once for each new file.

When the game no longer needs a skeleton, call `skelplayer_free(skeleton)`.

## 2. Place, size and colour

Set these fields of a character whenever you like:

```gml
hero.x = 300;        hero.y = 500;      // the root bone, usually between the feet
hero.xscale = -1;    hero.yscale = 1;   // -1 looks the other way
hero.angle = 15;                        // degrees, counter-clockwise
hero.colour = c_red; hero.alpha = 0.5;
```

## 3. Animations

```gml
skelplayer_play(hero, "run");                   // a loop, faded in over 0.15 s
skelplayer_play(hero, "jump", false);           // once, stays on its last frame
skelplayer_queue(hero, "idle");                 // then this
skelplayer_play_once(hero, "shoot");            // over the rest, on track 1, then it fades out by itself
```

Call `skelplayer_play(hero, "run")` in every Step if that is easier: asking again for the loop that is playing changes nothing.

**Tracks.** Track 0 moves the whole body. An animation on a higher track changes only the bones it has keys for, so "shoot" on track 1 works while running.
`skelplayer_set_track_alpha` sets how strongly a track counts. `skelplayer_stop(hero, 1, 0.2)` fades one out.

**Time.** `skelplayer_update(hero)` uses the real time since the last step, so a character moves equally fast at 30, 60 and 120 fps.
Pass your own number of seconds for slow motion or a pause, or use `skelplayer_set_speed`.

## 4. Events

```gml
skelplayer_on(hero, "event", function(ch, e) {
    if (e.name == "step") audio_play_sound(snd_step, 1, false);
});
skelplayer_on(hero, "complete", function(ch, e) { show_debug_message(e.name + " has ended"); });
```

Kinds: `event`, `start`, `complete` (every round of a loop), `end`, and with a state machine `enter`, `leave`, `blend_start`, `blend_end`.
The function runs inside `skelplayer_update`, after the pose is done. No event is lost on a slow frame. You may play, change or destroy the character in it.

## 5. Changing clothes

```gml
skelplayer_set_skin(hero, "knight");
skelplayer_set_skin(hero, ["body/knight", "hat/party", "shoes/red"]);   // mixed; the later ones win
skelplayer_set_attachment(hero, "weapon", "axe");                       // one slot, whatever the animation says
skelplayer_clear_attachment(hero, "weapon");                            // back to the animation
skelplayer_set_slot_colour(hero, "shirt", c_aqua);
```

## 6. Moving bones by code

```gml
skelplayer_bone_look_at(hero, "head", mouse_x, mouse_y);          // a bone points at a place
skelplayer_bone_set_position(hero, "hand_target", mouse_x, mouse_y);   // an IK target: the arm follows
skelplayer_bone_set_angle(hero, "turret", 90);
skelplayer_bone_adjust(hero, "torso", -10);                       // added to the animation
skelplayer_bone_release(hero, "head");                            // back to the animation
```

These stay until you release them, and they work before IK and the other constraints. Call them before `skelplayer_update`.

## 7. Things on bones

```gml
var muzzle = skelplayer_bone_get_position(hero, "gun", 40);       // 40 units along the bone: [x, y]
instance_create_layer(muzzle[0], muzzle[1], "Shots", obj_shot, { direction: skelplayer_bone_get_angle(hero, "gun") });

skelplayer_attach_instance(hero, "hand", shield);                 // an instance follows a bone
flag = skelplayer_attach_sprite(hero, "back", spr_flag);          // a sprite drawn between the slots
flag.angle = 20;
```

## 8. Hits

Draw *bounding boxes* in the editor: simple shapes that follow the bones.

```gml
var where = skelplayer_hit_line(enemy, shot_x1, shot_y1, shot_x2, shot_y2);   // "head", "body", or ""
if (where == "head") damage *= 2;
```

`skelplayer_hit_point` and `skelplayer_hit_circle` do the same for a point and a circle. Without hit areas, `skelplayer_slot_at` and
`skelplayer_point_in_slot` use the drawings themselves, and `skelplayer_get_bounds` gives the rectangle around everything. Check the rectangle first when there
are many enemies.

## 9. State machines

A state machine made in the editor decides by itself what plays. You only set its inputs:

```gml
skelplayer_machine_start(hero);                     // the first machine in the file

// Step
skelplayer_machine_set(hero, "speed", abs(hspeed));
if (jump_pressed) skelplayer_machine_fire(hero, "jump");
skelplayer_update(hero);
```

It reads states, groups, blend spaces (one and two directions, and direct), conditions, triggers, layers, synchronised steps and both kinds of blend
(crossfade and inertialization). `skelplayer_machine_get_state(hero)` tells you where it is. Playing an animation by hand stops the machine.

## 10. Things that swing

Scarves, hair and tails with *physics* constraints swing when the character moves through the room, not only when it is animated. After moving it to another place
at once (a new room, a teleport), call `skelplayer_physics_reset(hero)`, or everything swings wildly.

## 11. Many characters

**Draw in a batch.** Characters that share a page then go out together, in a few draw calls instead of a few each:

```gml
skelplayer_batch_begin();
with (obj_enemy) skelplayer_batch_add(me);
skelplayer_batch_end();
```

Between the two calls draw nothing else.

**Don't work out what nobody sees.** `skelplayer_update(enemy, dt, false)` moves only the time on and still sends the events.

**Use recorded clips for the background.** A recorded character is a ready-made vertex buffer for each frame:

```gml
// Create
crowd_clip = skelplayer_clip_create(skeleton, "cheer", "fan_red", 30);
// Draw
skelplayer_clip_begin();
for (var i = 0; i < 500; i++) skelplayer_clip_draw(crowd_clip, time + i * 0.37, seat_x[i], seat_y[i]);
skelplayer_clip_end();
// Clean Up
skelplayer_clip_free(crowd_clip);
```

It has no events, no fades and no bones you can move. Use live characters for who the player meets, recorded ones for the rest. The speed table is in the
[README](../README.md#speed).

## 12. Your own shader

Set it before you draw. The player then uses it instead of its own and sends ordinary sprite vertices (position, colour, texture position), so the usual sprite shaders
work. Two-colour tint (a *dark colour* on a slot) needs the player's own shader.

Record a clip for your shader with `true` as the last argument: `skelplayer_clip_create(skeleton, "cheer", "fan_red", 30, true)`. Such a clip is drawn only while a shader of
yours is set, and the other clips only while none is. `skelplayer_get_error()` tells you when they don't fit.

## 13. Asking what is in the file, and what is playing

```gml
var names = skelplayer_get_animations(skeleton);        // also get_skins, get_bones, get_slots, get_events, get_machines
var length = skelplayer_get_duration(skeleton, "walk"); // seconds, or -1
var version = skelplayer_get_format(skeleton);          // "4.2.0"
var hats = skelplayer_get_attachments(skeleton, "hat"); // everything a slot can show, over all skins
```

| Question or order | Function |
|---|---|
| What plays on a track, and where is it | `skelplayer_get_animation(ch, track)`, `skelplayer_get_time(ch, track)` |
| Jump to a time, without its events | `skelplayer_set_time(ch, time, track)` |
| Has a one-time animation ended | `skelplayer_is_finished(ch, track)` |
| What does a slot show now | `skelplayer_get_attachment(ch, slot)` |
| How big is a bone in the room | `skelplayer_bone_get_scale(ch, bone)` |
| The corners of a hit area in the room | `skelplayer_get_shape(ch, slot)` |
| Let an attached instance or sprite go | `skelplayer_detach_instance(ch, instance)`, `skelplayer_detach_sprite(ch, attached)` |
| The inputs of the state machine | `skelplayer_machine_get_inputs(ch)` |
| The blend a layer of the machine is in | `skelplayer_machine_get_transition(ch, layer_id)` |
| Put a layer in a state, now or with a crossfade | `skelplayer_machine_set_state(ch, layer_id, state, duration)` |
| Walk a layer to a state along its arrows | `skelplayer_machine_travel(ch, layer_id, state)` |
| Back from a machine to playing by hand | `skelplayer_machine_stop(ch)` |

## 14. When something goes wrong

- A function returned `false` or `undefined`: read `skelplayer_get_error()`.
- A picture is missing: read `skelplayer_get_warnings(skeleton)`.
- A limb is in the wrong place: draw with `skelplayer_draw_debug(hero)` and compare the bones with the editor.
- Nothing is drawn in a browser: the page may still be loading, or the server doesn't send it.
- *format version ... is not supported*: export the file again as 3.8, 4.2 or 4.3.
