// Reference results for the self-test: plays a skeleton with the official JavaScript runtime and writes what it did.
// node golden.mjs <checkout of rigby2d> <skeleton.json> <out.golden.json> [skin] [machine script .json]
// The scenarios are those of the runtime's own tests/golden/generate.mjs (MIT OR Apache-2.0).
// node golden.mjs <checkout of rigby2d> --collect <out folder>   copies the runtime's own golden files and their skeletons, as JSON
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const [, , repo, file, out, skinArg, scriptFile] = process.argv;
const core = (p) => import(pathToFileURL(path.resolve(repo, 'src/core', p)).href);
const { readSkeletonJson } = await core('interop.js');
const { isSkeletonBinary, readSkeletonBinary } = await core('binary.js');
const { Pose } = await core('pose.js');
const { AnimationState } = await core('state.js');
const { StateMachine } = await core('statemachine.js');

if (file === '--collect') {
  const dir = path.resolve(repo, 'runtimes/rust/rigby-runtime/tests/golden');
  fs.mkdirSync(out, { recursive: true });
  const list = [];
  for (const f of fs.readdirSync(dir).filter((n) => n.endsWith('.golden.json'))) {
    const g = JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8'));
    if (g.scene) continue;
    const name = f.replace('.golden.json', '');
    if (g.file) {
      const bytes = new Uint8Array(fs.readFileSync([path.resolve(repo, g.file), path.resolve(repo, 'runtimes/godot/demo/rigbytron', path.basename(g.file))].find((p) => fs.existsSync(p))));
      g.skeleton = isSkeletonBinary(bytes) ? readSkeletonBinary(bytes) : JSON.parse(new TextDecoder().decode(bytes));
    }
    delete g.skel;
    delete g.skelFrames;
    fs.writeFileSync(path.join(out, `${name}.golden.json`), JSON.stringify(g));
    list.push(name);
  }
  fs.writeFileSync(path.join(out, 'list.json'), JSON.stringify(list));
  console.log(list.join(' '));
  process.exit(0);
}

const json = JSON.parse(fs.readFileSync(file, 'utf8'));
const sk = readSkeletonJson(structuredClone(json), 'x').skeleton;
const DT = 1 / 30;
const r = (v) => Math.round(v * 1e5) / 1e5;
const snap = (pose, full) => ({
  world: pose.world.flatMap((m) => [m.a, m.b, m.c, m.d, m.tx, m.ty]).map(r),
  drawOrder: [...pose.drawOrder],
  // Corners are left out of most frames to keep the file small.
  ...(full ? { quads: pose.quads(sk).map((q) => ({ slot: q.slot, image: q.image, positions: q.positions.flat().map(r), color: q.color.slice(0, 4).map(r) })) } : {}),
});

function run(kind, setup, steps, every, skin) {
  sk.skin = skin;
  const pose = new Pose(sk);
  const state = new AnimationState();
  const events = [];
  state.addListener({ event: (e, ev) => events.push(`${e.track}:${ev.name}@${ev.time}`), complete: (e) => events.push(`${e.track}:complete:${e.name}`) });
  const frames = [];
  setup(state, 0);
  for (let i = 1; i <= steps; i++) {
    setup(state, i);
    state.update(sk, DT);
    state.apply(sk, pose);
    if (i % every === 0) frames.push({ ...snap(pose, frames.length % 4 === 1), events: events.splice(0) });
  }
  return { kind, skin, frames };
}

const anims = sk.animations;
const skin = skinArg || null;
const scenarios = [run('setup', () => {}, 1, 1, skin)];
for (const a of anims) {
  const steps = Math.max(10, Math.min(75, Math.ceil((a.duration + 0.4) / DT)));
  scenarios.push({ animation: a.name, ...run('loop', (s, i) => i === 0 && s.setAnimation(sk, 0, a.name, true, 0), steps, 3, skin) });
}
const [a, b, top] = ['walk', 'run', 'shoot'].map((n, i) => (anims.some((x) => x.name === n) ? n : anims[Math.min(i, anims.length - 1)].name));
scenarios.push({
  animation: `${a}>${b}+${top}`,
  ...run('mix', (s, i) => {
    if (i === 0) s.setAnimation(sk, 0, a, true, 0);
    if (i === 12) {
      s.setAnimation(sk, 0, b, true, 0.25);
      s.setAnimation(sk, 1, top, false, 0).alpha = 0.5;
      s.addAnimation(sk, 0, a, true, 0.2, 0.5);
    }
  }, 45, 2, skin),
});
const g = { label: path.basename(file), scenarios };

if (scriptFile) {
  const { name, script, dt, count } = JSON.parse(fs.readFileSync(scriptFile, 'utf8'));
  sk.skin = skin;
  const pose = new Pose(sk);
  const m = new StateMachine(sk, name);
  const log = [];
  m.addListener({
    stateEnter: (l, s) => log.push(`enter ${l}/${s}`),
    stateExit: (l, s) => log.push(`exit ${l}/${s}`),
    transitionStart: (l, x, y) => log.push(`start ${l} ${x}>${y}`),
    transitionEnd: (l, x, y) => log.push(`end ${l} ${x}>${y}`),
    event: (l, s, e) => log.push(`event ${l}/${s} ${e.name} ${e.int} ${e.float} ${e.string ?? ''} ${e.loop}`),
  });
  const frames = [];
  for (let f = 0; f < count; f++) {
    for (const [at, op, ...args] of script) {
      if (at !== f) continue;
      const ok = op === 'set' ? m.set(args[0], args[1]) : op === 'fire' ? m.fire(args[0]) : op === 'travel' ? m.travel(...args) : m.setState(...args);
      if (!ok) throw new Error(`frame ${f}: ${op} ${args}`);
    }
    m.update(dt);
    m.apply(pose);
    frames.push({ ...snap(pose, f % 10 === 5), log: log.splice(0) });
  }
  Object.assign(g, { machine: name, machineSkin: skin, script, dt, steps: {}, frames });
}
fs.writeFileSync(out, JSON.stringify(g));
console.log(`${out}: ${scenarios.length} scenarios, ${fs.statSync(out).size} bytes`);
