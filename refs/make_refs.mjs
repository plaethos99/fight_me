/**
 * Reference pictures for every FIGHT ME fighter, made with the 3d project's imagegen tool
 * (Google Flow and Grok Imagine in their own signed-in browser windows).
 *
 *   node refs/make_refs.mjs                 every fighter, both pictures
 *   node refs/make_refs.mjs mma boxing      only these fighters
 *   node refs/make_refs.mjs --only tpose    only the T-pose references (or: --only profile)
 *   node refs/make_refs.mjs --force         remake pictures that already exist
 *
 * Output: refs/<id>/tpose_front.png  (Flow: full body, T-pose, plain background -> TRELLIS.2 / Mixamo)
 *         refs/<id>/profile.png      (Grok: character-select portrait)
 * Flow and Grok run side by side; each service makes one picture at a time.
 */
import { spawn } from 'node:child_process';
import { existsSync, appendFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const IMAGEGEN = 'C:/Users/Admin/Downloads/3d/engine/imagegen/imagegen.mjs';
const LOG = path.join(HERE, 'log.jsonl');

// Looks taken from STYLES in index.html (outfit colours turned into words).
const FIGHTERS = {
  mma: { name: 'Dax "Cage" Moreno', glow: 'red',
    who: 'Dax "Cage" Moreno, a male MMA fighter, athletic muscular build, light-brown tanned skin, short dark brown hair, shirtless, black MMA fight shorts with red side panels, black fingerless 4oz MMA gloves, barefoot' },
  boxing: { name: 'Marcus "Hammer" Reid', glow: 'crimson red',
    who: 'Marcus "Hammer" Reid, a male professional boxer from England, lean powerful build, dark brown skin, shaved bald head, shirtless, red satin boxing trunks with gold waistband trim, red boxing gloves, white high-top boxing boots' },
  wrestling: { name: 'Big Ivan Petrov', glow: 'orange',
    who: 'Big Ivan Petrov, a huge male heavyweight wrestler from Russia, very broad and bulky build, fair skin, short light-brown hair, navy blue wrestling singlet with gold trim, gold wrestling ear-guard headgear, navy blue high wrestling shoes' },
  kungfu: { name: 'Li Wei', glow: 'golden yellow',
    who: 'Li Wei, a male Chinese kung fu master, lean agile build, light skin, black hair tied in a top bun, black long-sleeve kung fu uniform with mandarin collar, white cuffs and a red sash belt, long black trousers, black kung fu slippers' },
  bjj: { name: 'Rafael Costa', glow: 'electric blue',
    who: 'Rafael Costa, a male Brazilian jiu-jitsu black belt, solid athletic build, tanned skin, short dark brown hair, royal blue BJJ gi jacket and trousers with darker blue lapels, black belt, barefoot' },
  kalari: { name: 'Arjun Nair', glow: 'saffron orange',
    who: 'Arjun Nair, a male Kalaripayattu warrior from Kerala, India, lean muscular build, dark brown skin with an oiled sheen, black hair tied in a top knot, shirtless, red kachcha loincloth wrap with a gold border, red cloth band, barefoot' },
  muaythai: { name: 'Kanya Sor Thong', glow: 'cyan',
    who: 'Kanya Sor Thong, a male Muay Thai fighter from Thailand, wiry muscular build, golden-brown skin, short black hair, red mongkol headband, red pra jiad armbands on both upper arms, white hand wraps, shirtless, blue Muay Thai shorts with yellow trim, barefoot' },
  karate: { name: 'Kenji Mori', glow: 'white',
    who: 'Kenji Mori, a male Okinawan karate master, compact strong build, light skin, short black hair, red hachimaki headband, white karate gi with three-quarter sleeves, black belt, barefoot' },
  tkd: { name: 'Park Min-jun', glow: 'violet',
    who: 'Park Min-jun, a tall slim male taekwondo athlete from Korea, long legs, light skin, short black hair, white taekwondo dobok with a black V-neck collar, black belt, barefoot' },
  capoeira: { name: 'Bruno "Gingado" Silva', glow: 'emerald green',
    who: 'Bruno "Gingado" Silva, a male Brazilian capoeirista, lean athletic build, dark brown skin, short black hair, shirtless, white abada capoeira trousers, yellow corda rope belt, barefoot' },
};

const tposePrompt = (f) => `Full-body 3D character reference for a fighting video game: ${f.who}. Standing in a strict T-pose, ` +
  `arms straight out to the sides at shoulder height, palms facing down, fingers together, legs straight and slightly apart, ` +
  `facing the camera directly, front orthographic view, neutral calm face. The whole body is visible from the top of the head ` +
  `to the feet with empty margin around it, centered. Plain light grey seamless studio background, soft even lighting, ` +
  `no shadows, no props, no text, no logos. Stylized realistic game-art character, clean silhouette, detailed outfit.`;

const profilePrompt = (f) => `Character select profile portrait for a martial arts fighting video game: ${f.who}. ` +
  `Head and shoulders, three-quarter view, confident intense expression, dramatic ${f.glow} rim light, dark background ` +
  `with a subtle ${f.glow} glow, cinematic, stylized realistic game art, sharp focus, no text, no logos.`;

const JOBS = {
  tpose: { service: 'flow', aspect: '1:1', file: 'tpose_front.png', prompt: tposePrompt },
  profile: { service: 'grok', aspect: '3:4', file: 'profile.png', prompt: profilePrompt },
};

const args = process.argv.slice(2);
const force = args.includes('--force');
const onlyAt = args.indexOf('--only');
const only = onlyAt >= 0 ? args[onlyAt + 1] : null;
const ids = args.filter((a, i) => !a.startsWith('--') && (onlyAt < 0 || i !== onlyAt + 1));
const fighters = ids.length ? ids : Object.keys(FIGHTERS);
for (const id of fighters) if (!FIGHTERS[id]) { console.error(`Unknown fighter: ${id}`); process.exit(1); }

const run = (cmdArgs) => new Promise((resolve) => {
  const p = spawn(process.execPath, [IMAGEGEN, ...cmdArgs], { windowsHide: true });
  let out = '';
  p.stdout.on('data', (d) => (out += d));
  p.stderr.on('data', (d) => (out += d));
  p.on('close', () => {
    const line = out.trim().split(/\r?\n/).pop() || '';
    try { resolve(JSON.parse(line)); } catch { resolve({ ok: false, error: out.trim().slice(-400) }); }
  });
});

// Flow's aspect is now a dropdown the 3d flowDriver can't pick: flow_aspect.mjs sets it, and the driver is
// given 'x1' (the picture count, a button it can still find) where it expects the aspect.
const runNode = (script, cmdArgs) => new Promise((resolve) => {
  const p = spawn(process.execPath, [script, ...cmdArgs], { windowsHide: true });
  let out = '';
  p.stdout.on('data', (d) => (out += d));
  p.on('close', () => { try { resolve(JSON.parse(out.trim().split(/\r?\n/).pop())); } catch { resolve({ ok: false, error: out.trim() }); } });
});
const makeImage = async (job, out, prompt) => {
  if (job.service !== 'flow') return run(['image', job.service, job.aspect, out, prompt]);
  const set = await runNode(path.join(HERE, 'flow_aspect.mjs'), [job.aspect]);
  if (!set.ok) return { ok: false, error: `Could not set Flow's aspect: ${set.error ?? JSON.stringify(set)}` };
  return run(['image', 'flow', 'x1', out, prompt]);
};

const queue = async (kind) => {
  const job = JOBS[kind];
  for (const id of fighters) {
    const out = path.join(HERE, id, job.file);
    if (existsSync(out) && !force) { console.log(`skip  ${kind} ${id} (exists)`); continue; }
    const started = Date.now();
    let r = await makeImage(job, out, job.prompt(FIGHTERS[id]));
    if (!r.ok && !/POLICY|sign in|Open /i.test(r.error || '')) {
      console.log(`retry ${kind} ${id}: ${r.error}`);
      r = await makeImage(job, out, job.prompt(FIGHTERS[id]));
    }
    const secs = Math.round((Date.now() - started) / 1000);
    console.log(`${r.ok ? 'done ' : 'FAIL '} ${kind} ${id} ${secs}s ${r.ok ? r.saved : r.error}`);
    appendFileSync(LOG, JSON.stringify({ at: new Date().toISOString(), kind, id, service: job.service, secs, ...r }) + '\n');
  }
};

const kinds = only ? [only] : Object.keys(JOBS);
await Promise.all(kinds.map(queue));
console.log('ALL_DONE');
