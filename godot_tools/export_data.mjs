// Exports the web game's move data (index.html) to JSON for the Godot port.
// It runs the game's own data code, so no angle is copied by hand.
// Usage: node godot_tools/export_data.mjs index.html godot/data/fightme_data.json
import fs from 'fs';

const [, , src = 'index.html', out = 'godot/data/fightme_data.json'] = process.argv;
const lines = fs.readFileSync(src, 'utf8').split(/\r?\n/);
const find = (re, from = 0) => { for (let i = from; i < lines.length; i++) if (re.test(lines[i])) return i; throw new Error('marker not found: ' + re); };

// utils (D, clamp, lerp, rand, pick, wrap, EASE, turnTo)
const u0 = find(/^const D = Math\.PI\/180/), u1 = find(/^function turnTo/);
// pose system, moves, throws, wins, styles
const p0 = find(/POSE SYSTEM/) - 1, p1 = find(/^const SKEYS=/);
// getup clip
const g0 = find(/^const GETUP=/);
const code = [
  ...lines.slice(u0, u1 + 1),
  ...lines.slice(p0, p1 + 1),
  lines[g0],
  'return {JN,SCAL,SDEF,BASE,HURT,LY,BLOCK,ST,M,THROWS,WIN,STYLES,SKEYS,GETUP,MOUNT,LION};',
].join('\n');
const D = new Function(code)();

const clip = c => ({ dur: c.dur, keys: c.keys.map(k => ({ t: k.t, p: k.p, e: k.e })), hits: c.hits || [], cancel: c.cancel, base: c.base || '' });
const throws = {};
for (const k of Object.keys(D.THROWS)) {
  const t = D.THROWS[k]();
  throws[k] = { a: clip(t.a), v: clip(t.v), ev: t.ev || [], end: t.end || 'down' };
}
const moves = {};
for (const [k, c] of Object.entries(D.M)) moves[k] = clip(c);
const win = {};
for (const [k, c] of Object.entries(D.WIN)) win[k] = clip(c);

const data = {
  JN: D.JN, SCAL: D.SCAL, SDEF: D.SDEF, BASE: D.BASE, HURT: D.HURT, LY: D.LY, BLOCK: D.BLOCK,
  ST: D.ST, STYLES: D.STYLES, SKEYS: D.SKEYS, GETUP: clip(D.GETUP),
  M: moves, THROWS: throws, WIN: win,
};
fs.mkdirSync(out.replace(/[\\/][^\\/]+$/, ''), { recursive: true });
fs.writeFileSync(out, JSON.stringify(data));
console.log(`wrote ${out}: ${Object.keys(moves).length} moves, ${Object.keys(throws).length} throws, ${Object.keys(win).length} win poses, ${D.SKEYS.length} styles`);
