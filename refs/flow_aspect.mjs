/**
 * Sets the aspect ratio in the open Google Flow project (its settings popover now shows the aspect as a
 * dropdown, which the 3d project's flowDriver cannot pick). Uses the same DevTools port (9434).
 *   node refs/flow_aspect.mjs 1:1          -> {"ok":true,"aspect":"1:1"}
 *   node refs/flow_aspect.mjs --list       -> the aspects Flow offers
 */
const want = process.argv[2] || '1:1';
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const tabs = await (await fetch('http://127.0.0.1:9434/json')).json();
const tab = tabs.find((t) => t.type === 'page' && t.url.includes('flow.google.com/project/'));
if (!tab) { console.log(JSON.stringify({ ok: false, error: 'No Flow project is open' })); process.exit(1); }
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise((r) => ws.addEventListener('open', r));
let id = 0;
const send = (method, params = {}) => new Promise((resolve) => {
  const mine = ++id;
  const h = (e) => { const m = JSON.parse(e.data); if (m.id === mine) { ws.removeEventListener('message', h); resolve(m.result ?? {}); } };
  ws.addEventListener('message', h);
  ws.send(JSON.stringify({ id: mine, method, params }));
});
const ev = async (expression) => (await send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true })).result?.value;
const click = async (at) => {
  for (const type of ['mouseMoved', 'mousePressed', 'mouseReleased'])
    await send('Input.dispatchMouseEvent', { type, x: at.x, y: at.y, button: 'left', clickCount: 1 });
};
const centre = (selectorJs) => ev(`(() => { const e = ${selectorJs}; if (!e) return null; e.scrollIntoView({block:'center'}); const r = e.getBoundingClientRect(); return { x: r.x + r.width / 2, y: r.y + r.height / 2 }; })()`);
const esc = async () => { for (const type of ['keyDown', 'keyUp']) await send('Input.dispatchKeyEvent', { type, key: 'Escape', code: 'Escape', windowsVirtualKeyCode: 27 }); };
const ASPECT = /^(\d+:\d+)/;
const aspectButton = `[...document.querySelectorAll('button')].find(b => b.offsetParent && /^\\d+:\\d+\\b/.test(b.innerText.trim()) && /arrow_drop_down/.test(b.innerText))`;

let result;
try {
  await send('Page.bringToFront');
  // open the settings popover if the aspect dropdown isn't showing
  if (!(await centre(aspectButton))) {
    const trig = await centre(`document.querySelector('button[aria-label="Settings trigger"]')`);
    if (!trig) throw new Error('Flow page not ready: no settings button');
    await click(trig); await sleep(1000);
  }
  // Image mode first (the aspect list depends on it)
  const img = await centre(`[...document.querySelectorAll('button[role=radio]')].find(b => b.innerText.trim().split('\\n').pop().trim() === 'Image')`);
  if (img && !(await ev(`[...document.querySelectorAll('button[role=radio]')].find(b => b.innerText.trim().split('\\n').pop().trim() === 'Image').getAttribute('aria-checked') === 'true'`))) { await click(img); await sleep(500); }
  const current = (await ev(`(${aspectButton} || {}).innerText`) || '').trim().match(ASPECT)?.[1];
  if (current === want && want !== '--list') { result = { ok: true, aspect: want, already: true }; }
  else {
    const btn = await centre(aspectButton);
    if (!btn) throw new Error('Flow has no aspect dropdown');
    const before = await ev('document.body.innerText');
    await click(btn); await sleep(800);
    if (process.env.FLOW_DEBUG) console.error(JSON.stringify({ newText: (await ev('document.body.innerText')).split('\n').filter((l) => !before.includes(l)),
      leaves: await ev(`[...document.querySelectorAll('*')].filter(e => e.offsetParent && e.children.length === 0 && /\\d+:\\d+/.test(e.textContent)).map(e => e.tagName + ' role=' + ((e.closest('[role]') || {getAttribute: () => ''}).getAttribute('role')) + ' :: ' + e.textContent.trim())`) }));
    const offered = await ev(`[...document.querySelectorAll('[role=menuitemradio],[role=menuitem],[role=option],mat-option')].filter(e => e.offsetParent).map(e => e.innerText.split('\\n').map(l => l.trim()).find(l => /^\\d+:\\d+$/.test(l))).filter(Boolean)`);
    if (want === '--list') { result = { ok: true, offered, current }; await esc(); }
    else {
      const item = await centre(`[...document.querySelectorAll('[role=menuitemradio],[role=menuitem],[role=option],mat-option')].find(e => e.offsetParent && e.innerText.split('\\n').map(l => l.trim()).includes(${JSON.stringify(want)}))`);
      if (!item) throw new Error(`Flow has no aspect ${want} (offers: ${offered.join(', ')})`);
      await click(item); await sleep(600);
      const now = (await ev(`(${aspectButton} || {}).innerText`) || '').trim().match(ASPECT)?.[1];
      result = { ok: now === want, aspect: now, offered };
    }
  }
  // close the popover
  if (await ev(`!!document.querySelector('button[role=radio]') && !!document.querySelector('button[role=radio]').offsetParent`)) await esc();
  await sleep(300);
} catch (e) {
  result = { ok: false, error: String(e.message ?? e) };
}
console.log(JSON.stringify(result));
ws.close();
process.exitCode = result.ok ? 0 : 1;
