// Opens one .dc.html board from prototype/src in headless Chromium through dc-lite.
// Shared by the test, screenshot and export scripts.
const fs = require('fs');
const path = require('path');
const ROOT = path.resolve(__dirname, '..', '..');
const SRC = path.join(ROOT, 'prototype', 'src');
const RT = path.join(ROOT, 'prototype', 'runtime');

function sources() {
  const files = {};
  for (const f of fs.readdirSync(SRC)) if (f.endsWith('.dc.html')) files[f] = fs.readFileSync(path.join(SRC, f), 'utf8');
  return files;
}

async function open(browser, file, props, opts) {
  opts = opts || {};
  const page = await browser.newPage({ viewport: opts.viewport || { width: 1400, height: 1000 }, deviceScaleFactor: opts.scale || 1 });
  const errors = [];
  page.on('pageerror', (e) => errors.push('pageerror: ' + e.message));
  page.on('console', (m) => { if (m.type() === 'error' && !/fonts\.(googleapis|gstatic)/.test(m.text())) errors.push('console: ' + m.text().slice(0, 300)); });
  page.on('requestfailed', () => {}); // web fonts are optional; offline runs fall back to system fonts
  await page.setContent('<!doctype html><html><head><meta charset="utf-8"></head><body style="margin:0;background:' + (opts.bg || '#0E1012') + '"><div id="dcroot" style="display:inline-block"></div></body></html>');
  await page.addScriptTag({ path: path.join(RT, 'vendor', 'react.production.min.js') });
  await page.addScriptTag({ path: path.join(RT, 'vendor', 'react-dom.production.min.js') });
  await page.evaluate((f) => { window.__DC_FILES = f; }, sources());
  await page.addScriptTag({ path: path.join(RT, 'dc-lite.js') });
  await page.evaluate(([f, p]) => window.DCLite.mount(document.getElementById('dcroot'), f, p), [file, props || {}]);
  await page.waitForTimeout(opts.wait || 500);
  page.errors = errors;
  page.warnings = () => page.evaluate(() => Array.from(new Set(window.DCLite.warnings)));
  return page;
}

const SCREENS = [
  ['home', 'Home', 'primary'], ['sound', 'Sound', 'primary'], ['controls', 'Controls', 'primary'], ['battery', 'Battery', 'primary'], ['settings', 'Settings', 'primary'],
  ['eqEditor', 'Custom EQ editor'], ['presets', 'Saved EQ presets'], ['profiles', 'Listening profiles'], ['profileEdit', 'Profile editor'], ['ambient', 'Ambient sound'],
  ['noiseSettings', 'Noise control'], ['gestures', 'Earbud gestures'], ['find', 'Find earbuds'],
  ['batteryHistory', 'Battery history'], ['notifications', 'Notifications'],
  ['devices', 'Devices'], ['appearance', 'Appearance'], ['widgets', 'Widgets and integrations'], ['developer', 'Developer Mode'], ['lab', 'Hardware lab'],
  ['diagnostics', 'Diagnostics'], ['about', 'About'], ['licenses', 'Open-source licences']
].map(([id, title, kind]) => ({ id, title, primary: kind === 'primary' }));

module.exports = { open, SCREENS, ROOT, SRC };
