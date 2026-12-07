#!/usr/bin/env node
// Exports the original product illustrations and noise-mode glyphs as standalone SVG files
// by rendering the source components (G3Bud, G3Case, App) and serialising their <svg>.
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const { open } = require('./lib/open');
const OUT = path.join(__dirname, '..', 'assets');

async function svgOf(browser, file, props) {
  const p = await open(browser, file, props, { viewport: { width: 400, height: 400 } });
  const svg = await p.$eval('#dcroot svg', (s) => { s.setAttribute('xmlns', 'http://www.w3.org/2000/svg'); return s.outerHTML; });
  await p.close();
  return '<?xml version="1.0" encoding="UTF-8"?>\n' + svg + '\n';
}

(async () => {
  const browser = await chromium.launch();
  const dir = path.join(OUT, 'illustrations');
  fs.mkdirSync(dir, { recursive: true });
  for (const finish of ['graphite', 'silver']) {
    for (const side of ['L', 'R']) {
      fs.writeFileSync(path.join(dir, `earbud-${finish}-${side === 'L' ? 'left' : 'right'}.svg`), await svgOf(browser, 'G3Bud.dc.html', { side, finish, w: 120 }));
      fs.writeFileSync(path.join(dir, `earbud-${finish}-${side === 'L' ? 'left' : 'right'}-pinch-zone.svg`), await svgOf(browser, 'G3Bud.dc.html', { side, finish, zone: 'pinch', w: 120 }));
    }
    fs.writeFileSync(path.join(dir, `case-${finish}.svg`), await svgOf(browser, 'G3Case.dc.html', { finish, w: 200 }));
    fs.writeFileSync(path.join(dir, `case-${finish}-not-reported.svg`), await svgOf(browser, 'G3Case.dc.html', { finish, dim: true, w: 200 }));
  }
  // Noise-mode glyphs: the same paths the Material Keys, widgets and Control Center use.
  const app = fs.readFileSync(path.join(__dirname, '..', 'prototype', 'src', 'App.dc.html'), 'utf8');
  const gdir = path.join(OUT, 'glyphs');
  fs.mkdirSync(gdir, { recursive: true });
  const re = /\{ id: '(off|ambient|adaptive|anc)', name: '[^']*', long: '[^']*', d: '([^']*)', f: '([^']*)' \}/g;
  let m, n = 0;
  while ((m = re.exec(app))) {
    const fill = m[3] ? `\n  <path d="${m[3]}" fill="currentColor" stroke="none"/>` : '';
    fs.writeFileSync(path.join(gdir, `noise-${m[1]}.svg`), `<?xml version="1.0" encoding="UTF-8"?>\n<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">\n  <path d="${m[2]}"/>${fill}\n</svg>\n`);
    n++;
  }
  await browser.close();
  console.log('exported', fs.readdirSync(dir).length, 'illustrations and', n, 'glyphs');
})();
