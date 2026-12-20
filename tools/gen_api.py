"""Writes docs/API.md: every public function with the comment above it in the source. Run after changing a comment or a function."""
import re
from pathlib import Path
R = Path(__file__).resolve().parent.parent; S = R / 'source/GMSkelPlayer_gml/scripts'
GROUPS = [('Loading', 'SkelPlayer', 'skelplayer_load', 'skelplayer_get_format'), ('Characters and animations', 'SkelPlayer', 'skelplayer_create', 'skelplayer_destroy'),
    ('Skins and slots', 'SkelPlayer', 'skelplayer_set_skin', 'skelplayer_set_slot_colour'), ('Bones', 'SkelPlayer', 'skelplayer_bone_get_position', 'skelplayer_physics_reset'),
    ('Shapes and hits', 'SkelPlayer', 'skelplayer_hit_point', 'skelplayer_get_bounds'), ('State machines', 'SkelPlayer_machine', None, None),
    ('Drawing', 'SkelPlayer_draw', None, 'skelplayer_draw_debug'), ('Recorded clips, for crowds', 'SkelPlayer_draw', 'skelplayer_clip_create', None)]
def functions(name):
    out, note = [], []
    for line in (S / name / (name + '.gml')).read_text(encoding='utf-8').split('\n'):
        m = re.match(r'function (skelplayer_\w+)\((.*)\) \{', line)
        if line.startswith('///'): note.append(line[3:].strip())
        else:
            if m: out.append((m[1], m[2].replace('xx', 'x').replace('yy', 'y').replace('delta_time / 1000000', 'real time'), note))
            note = []
    return out
def main():
    text = ['# Every function', '', 'Written from the comments in the source by `tools/gen_api.py`. `name = value` is what you get when you leave that argument out.',
        'The [guide](GUIDE.md) shows how they work together.', '', 'Functions that can fail return `false` or `undefined` and never stop the game; `skelplayer_get_error()` then gives the reason as a sentence.', '']
    seen = {'skelplayer_get_error'}
    for title, file, first, last in GROUPS:
        fs = functions(file); names = [f[0] for f in fs]
        a = names.index(first) if first else 0; b = names.index(last) + 1 if last else len(fs)
        text += ['## ' + title, '']
        for n, args, note in fs[a:b]:
            if not note: raise SystemExit('no comment: ' + n)
            seen.add(n); text += [f'### `{n}({args})`', '', '\n'.join(note), '']
    missing = {f[0] for p in S.glob('SkelPlayer*') for f in functions(p.name)} - seen
    if missing: raise SystemExit('not in a group: ' + ', '.join(sorted(missing)))
    (R / 'docs/API.md').write_text('\n'.join(text), encoding='utf-8', newline='\n'); print(len(seen), 'functions')
main()
