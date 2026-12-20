// Draw lists from the reference runtime, for raster.py.
// node preview.mjs <src/core folder> <skeleton.json> <file.atlas> <out.json> '<list of {tracks, skins, time}>'
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const [, , coreDir, jf, af, out, spec] = process.argv;
const core = await import(pathToFileURL(path.resolve(coreDir, 'index.js')));
const r = core.readSkeletonJson(JSON.parse(fs.readFileSync(jf, 'utf8')), 'x');
const sk = r.skeleton;
if (r.warnings.length) console.log(r.warnings);
const lookup = core.atlasLookup(core.parseAtlas(fs.readFileSync(af, 'utf8')), (p) => p.name);
const frames = [];
for (const s of JSON.parse(spec)) {
  sk.skin = s.skins?.[0] ?? null;
  sk.extraSkins = (s.skins ?? []).slice(1);
  const pose = new core.Pose(sk);
  const st = new core.AnimationState();
  (s.tracks ?? []).forEach((n, i) => n && st.setAnimation(sk, i, n, true, 0));
  const n = Math.max(1, Math.round(s.time * 60));
  for (let i = 0; i < n; i++) {
    st.update(sk, s.time / n);
    st.apply(sk, pose);
  }
  const list = [];
  core.drawSkeletonGeometry(sk, pose, lookup, (tex, blend, p, uv, t, light, dark) => list.push({ blend, p: [...p], uv: [...uv], t: [...t], light: [...light], dark: dark ? [...dark] : null }));
  frames.push({ list });
}
fs.writeFileSync(out, JSON.stringify(frames));
