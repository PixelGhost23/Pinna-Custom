#!/usr/bin/env node
// screenshots/primary/      the 5 tab roots, Light and Dark, 393 pt iPhone at 2× (full resolution)
// screenshots/all-screens/  all 23 screens, Light and Dark, at 1×
// screenshots/states/       connection, battery, empty, gating and sheet states, Dark, at 1×
// screenshots/boards/       every Gate 3 canvas board at 1×, and the full prototype with its simulator at 2×
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const { open, SCREENS, SRC } = require('./lib/open');
const OUT = path.join(__dirname, '..', 'screenshots');

async function shot(browser, file, props, out, scale, viewport) {
  const p = await open(browser, file, props, { scale, viewport: viewport || { width: 520, height: 1000 }, wait: 700 });
  const el = await p.$('#dcroot');
  fs.mkdirSync(path.dirname(out), { recursive: true });
  await el.screenshot({ path: out });
  if (p.errors.length) console.log('errors in', out, p.errors);
  await p.close();
}

(async () => {
  const browser = await chromium.launch();
  for (const theme of ['light', 'dark']) {
    for (const s of SCREENS.filter((x) => x.primary)) await shot(browser, 'App.dc.html', { screen: s.id, theme, chrome: false, still: true }, path.join(OUT, 'primary', `${s.id}-${theme}.png`), 2);
    for (const [i, s] of SCREENS.entries()) await shot(browser, 'App.dc.html', { screen: s.id, theme, chrome: false, still: true }, path.join(OUT, 'all-screens', `${String(i + 1).padStart(2, '0')}-${s.id}-${theme}.png`), 1);
  }
  const STATES = [
    ['home', 'disconnected'], ['home', 'reconnecting'], ['home', 'btoff'], ['home', 'denied'], ['home', 'none'], ['home', 'stale'],
    ['battery', 'nocase'], ['battery', 'low'], ['batteryHistory', 'empty'], ['presets', 'empty'], ['profiles', 'empty'], ['developer', 'dev']
  ];
  for (const [screen, scenario] of STATES) await shot(browser, 'App.dc.html', { screen, scenario, chrome: false, still: true }, path.join(OUT, 'states', `${screen}-${scenario}.png`), 1);
  for (const [screen, sheet] of [['eqEditor', 'save'], ['presets', 'io'], ['devices', 'add'], ['diagnostics', 'text']]) await shot(browser, 'App.dc.html', { screen, sheet, chrome: false, still: true }, path.join(OUT, 'states', `sheet-${sheet}.png`), 1);
  await shot(browser, 'App.dc.html', { screen: 'developer', scenario: 'dev', alert: 'unverified', chrome: false, still: true }, path.join(OUT, 'states', 'alert-unverified.png'), 1);
  for (const theme of ['dark', 'light']) await shot(browser, 'App.dc.html', { theme, still: true }, path.join(OUT, 'boards', `prototype-with-simulator-${theme}.png`), 2, { width: 1300, height: 1040 });
  const canvas = JSON.parse(fs.readFileSync(path.join(SRC, 'canvas.json'), 'utf8'));
  for (const [file, b] of Object.entries(canvas.boards)) {
    if (b.page !== 'g3' || file === 'App.dc.html') continue;
    await shot(browser, file, {}, path.join(OUT, 'boards', file.replace('.dc.html', '.png')), 1, { width: b.w, height: 1000 });
  }
  await browser.close();
  console.log('screenshots written to', path.relative(process.cwd(), OUT));
})();
