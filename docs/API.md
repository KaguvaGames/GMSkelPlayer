# Every function

Written from the comments in the source by `tools/gen_api.py`. `name = value` is what you get when you leave that argument out.
The [guide](GUIDE.md) shows how they work together.

Functions that can fail return `false` or `undefined` and never stop the game; `skelplayer_get_error()` then gives the reason as a sentence.

## Loading

### `skelplayer_load(json_file, atlas_file = undefined)`

Loads a skeleton with its atlas and pages from files. Returns the skeleton, or undefined (see skelplayer_get_error).

### `skelplayer_load_string(json, atlas, pages)`

Loads a skeleton from text. `pages` is the folder of the pages, one sprite, or a list of sprites in the order of the atlas.

### `skelplayer_load_buffer(json_buffer, atlas_buffer, pages)`

Loads a skeleton from buffers that hold the JSON and the atlas. The buffers stay yours.

### `skelplayer_load_images(json_file, images)`

Loads a skeleton file with single pictures instead of an atlas: `images` is a folder, or a struct with a sprite for each picture name.

### `skelplayer_is_ready(skeleton)`

Whether the pictures have arrived. In a browser that takes a moment; elsewhere it is true at once. Drawing before that shows nothing.

### `skelplayer_free(skeleton)`

Frees a skeleton and the pictures it loaded (not sprites that you passed in). Its characters and clips can't be used after this.

### `skelplayer_get_warnings(skeleton)`

Things in the file that were left out, as a list of sentences.

### `skelplayer_get_animations(skeleton)`

Names of the animations.

### `skelplayer_get_skins(skeleton)`

Names of the skins.

### `skelplayer_get_bones(skeleton)`

Names of the bones, parents first.

### `skelplayer_get_slots(skeleton)`

Names of the slots, in the order they are drawn at the start.

### `skelplayer_get_events(skeleton)`

Names of the events that animations can send.

### `skelplayer_get_attachments(skeleton, slot)`

Names of the attachments that a slot can show, over all skins.

### `skelplayer_get_duration(skeleton, animation)`

Length of an animation in seconds, or -1.

### `skelplayer_get_format(skeleton)`

The format version written in the file, such as "4.2.43".

## Characters and animations

### `skelplayer_create(skeleton, x, y, skin = undefined)`

Makes a character. Any number can share one skeleton.

### `skelplayer_play(ch, animation, loop = true, mix = 0.15, track = 0, restart = false)`

Plays an animation on a track. Fades from what the track showed over `mix` seconds. Asking again for the loop that is playing does nothing, unless `restart`.
Track 0 is the whole body; a higher track is laid over the lower ones and changes only what its animation moves.

### `skelplayer_play_once(ch, animation, track = 1, mix = 0.1)`

Plays an animation one time over the others, then fades out and frees the track: a shot, a wave, a hit.

### `skelplayer_queue(ch, animation, loop = true, mix = 0.15, track = 0, delay = undefined)`

Plays an animation after the one that is playing: when that ends (a loop: at the end of its first round), or `delay` seconds after it started.

### `skelplayer_stop(ch, track = undefined, mix = 0)`

Stops a track, or every track when none is given. With `mix`, its influence fades out over that many seconds.

### `skelplayer_get_animation(ch, track = 0)`

Name of the animation on a track, or "".

### `skelplayer_get_time(ch, track = 0)`

Seconds into the animation on a track (a loop starts again at 0).

### `skelplayer_set_time(ch, time, track = 0)`

Jumps to a time in the animation, without firing the events on the way.

### `skelplayer_is_finished(ch, track = 0)`

Whether an animation that does not loop has reached its end (true as well when the track is empty).

### `skelplayer_set_speed(ch, factor, track = undefined)`

Speed of everything the character plays, 1 = as drawn. With a track: the speed of that track only, until it plays something else.

### `skelplayer_set_track_alpha(ch, track, amount)`

How strongly a track counts, 0 to 1.

### `skelplayer_on(ch, kind, func)`

Calls func(character, info) when something happens. Kinds: "event" (an event in an animation), "start", "complete" (reached its end, every round of a loop), "end" (left its track);
with a state machine also "enter", "leave", "blend_start" and "blend_end". The pose is up to date when it runs. undefined removes it.

### `skelplayer_update(ch, dt = real time, pose = true)`

Moves a character on by `dt` seconds (the real time since the last step) and works out its pose.
With `pose` false only the time moves on, which is cheap: for characters that nobody sees. Their events still come.

### `skelplayer_destroy(ch)`

Forgets a character: lets go of what was attached to it. Its memory is freed when nothing refers to it any more.

## Skins and slots

### `skelplayer_set_skin(ch, skin)`

Puts on a skin, or several at once as a list: the later ones win. What none of them has comes from the skin "default".

### `skelplayer_set_attachment(ch, slot, attachment)`

Shows an attachment in a slot whatever the animation says ("" for nothing), until skelplayer_clear_attachment.

### `skelplayer_clear_attachment(ch, slot)`

Gives a slot back to the animations.

### `skelplayer_get_attachment(ch, slot)`

Name of the attachment a slot shows now, or "".

### `skelplayer_set_slot_colour(ch, slot, colour, alpha = 1)`

Tints a slot over what the animation does. White and 1 take the tint away.

## Bones

### `skelplayer_bone_get_position(ch, bone, along = 0, side = 0)`

Where a bone is in the room: [x, y]. `along` and `side` are a point in the bone's own space, in the units of the drawing.

### `skelplayer_bone_get_angle(ch, bone)`

Direction of a bone in the room, in GameMaker's degrees (0 right, 90 up).

### `skelplayer_bone_get_scale(ch, bone)`

Size of a bone in the room: [along it, across it]. The second is negative when it is mirrored.

### `skelplayer_bone_set_position(ch, bone, x, y, mix = 1)`

Holds a bone at a place in the room. It works from the next update, before IK, so a foot or hand target pulls its limb along. `mix` 0 to 1 mixes with the animation.

### `skelplayer_bone_set_angle(ch, bone, direction, mix = 1)`

Turns a bone to a direction in the room.

### `skelplayer_bone_look_at(ch, bone, x, y, mix = 1, offset = 0)`

Points a bone at a place in the room. `offset` is added in degrees, for a bone that does not point where it looks.

### `skelplayer_bone_adjust(ch, bone, degrees, xscale = 1, yscale = 1)`

Adds to what the animation does: degrees counter-clockwise (as drawn), and factors for the size.

### `skelplayer_bone_release(ch, bone = undefined)`

Gives a bone back to the animations. Without a bone: all of them.

### `skelplayer_attach_instance(ch, bone, instance, along = 0, side = 0, turn = true)`

Keeps an instance on a bone: after each update its x and y are set, and its image_angle when `turn` is true.

### `skelplayer_detach_instance(ch, instance)`

Lets an attached instance go. A destroyed instance is let go by itself.

### `skelplayer_attach_sprite(ch, slot, sprite, image = 0, x = 0, y = 0, xscale = 1, yscale = 1, angle = 0)`

Draws a sprite with the character, right after a slot, in the place of that slot's bone. Returns a struct whose fields you can change: sprite, image, x, y, xscale, yscale, angle, colour, alpha.

### `skelplayer_detach_sprite(ch, attached)`

Takes an attached sprite away again: pass what skelplayer_attach_sprite returned.

### `skelplayer_physics_reset(ch)`

Stops everything that swings and starts it again from the animated pose: after moving a character to another place at once.

## Shapes and hits

### `skelplayer_hit_point(ch, x, y, slot = undefined)`

Name of the hit area at a place in the room, or "". With `slot`, only that slot's area counts.

### `skelplayer_hit_line(ch, x1, y1, x2, y2, slot = undefined)`

Name of the hit area that a line from (x1, y1) to (x2, y2) touches, or "": for fast shots.

### `skelplayer_hit_circle(ch, x, y, radius, slot = undefined)`

Name of the hit area that a circle touches, or "".

### `skelplayer_get_shape(ch, slot)`

Corners of the hit area, path or mask that a slot shows, in the room: [x, y, x, y, ...], or undefined.

### `skelplayer_point_in_slot(ch, slot, x, y)`

Whether the drawing in a slot covers a place in the room (the shape of its mesh or the rectangle of its picture, not its pixels).

### `skelplayer_slot_at(ch, x, y)`

Name of the topmost slot whose drawing covers a place in the room, or "".

### `skelplayer_get_bounds(ch)`

The rectangle around everything that is drawn: { left, top, right, bottom }, or undefined when nothing is.

## State machines

### `skelplayer_machine_start(ch, name = undefined)`

Hands a character to one of the state machines in its file (the first one if no name is given). False, with a reason, if it can't be played.

### `skelplayer_machine_stop(ch)`

Back to playing animations by hand. The pose stays until something else plays.

### `skelplayer_machine_set(ch, input, value)`

Sets an input: true or false, a number, the name of an enum value, or [x, y]. False if there is no such input or the value does not fit.

### `skelplayer_machine_fire(ch, input)`

Fires a trigger input. It stays set until the end of the next update.

### `skelplayer_machine_get(ch, input)`

The value of an input, as skelplayer_machine_set takes it, or undefined.

### `skelplayer_machine_get_state(ch, layer_id = 0)`

Name of the state a layer is in (number or name of the layer), "" if there is none.

### `skelplayer_machine_get_transition(ch, layer_id = 0)`

The blend a layer is in: { from, to, progress }, or undefined.

### `skelplayer_machine_set_state(ch, layer_id, state, duration = 0)`

Puts a layer in a state (or group) at once, or with a crossfade of `duration` seconds.

### `skelplayer_machine_travel(ch, layer_id, state)`

Walks a layer to a state (or group) along its transitions, the shortest way, without looking at their conditions.

### `skelplayer_get_machines(skeleton)`

Names of the state machines in a skeleton.

### `skelplayer_machine_get_inputs(ch)`

The inputs of a character's machine: a list of { name, type, values }.

## Drawing

### `skelplayer_draw(ch)`

Draws one character at its place in the room.

### `skelplayer_batch_begin()`

Starts a batch: characters added until skelplayer_batch_end go out together, in as few draw calls as their pictures allow.
If a shader is set, it is used: it gets ordinary sprite vertices. Without one, the player's own shader draws all blend modes and two-colour tints.

### `skelplayer_batch_add(ch)`

Adds a character to the batch.

### `skelplayer_batch_end()`

Sends what is left and puts the drawing settings back. Returns the number of draw calls the batch took.

### `skelplayer_draw_debug(ch, colour = c_lime)`

Draws the bones, hit areas and masks of a character, to see what it is made of.

## Recorded clips, for crowds

### `skelplayer_clip_create(skeleton, animation, skin = undefined, fps = 30, own_shader = false)`

Records an animation as ready-made frames, for crowds: drawing a recorded character costs almost nothing, however many bones it has.
A recorded clip has no events, no mixing and no moving of bones. Returns the clip, or undefined. Free it with skelplayer_clip_free.
With `own_shader` true the clip is for a shader of the game, which must then be set when it is drawn.

### `skelplayer_clip_begin()`

Call before drawing many clips, and skelplayer_clip_end after them: the shader is then set once for all of them.

### `skelplayer_clip_end()`

Ends what skelplayer_clip_begin started.

### `skelplayer_clip_draw(clip, time, x, y, xscale = 1, yscale = 1, angle = 0, colour = c_white, alpha = 1, loop = true)`

Draws a recorded clip as it is `time` seconds after its start.

### `skelplayer_clip_free(clip)`

Frees the memory of a recorded clip.
