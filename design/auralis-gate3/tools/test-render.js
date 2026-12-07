#!/usr/bin/env node
// Renders every screen (23) in both appearances at all three widths, every scenario and
// sheet, and every canvas board. Fails on any page error or undefined template path.
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const { open, SCREENS, SRC } = require('./lib/open');

(async () => {
  const browser = await chromium.launch();
  const results = [];
  const run = async (label, file, props, viewport) => {
    const p = await open(browser, file, props, { viewport });
    const box = await p.evaluate(() => { const r = document.getElementById('dcroot').getBoundingClientRect(); return [Math.round(r.width), Math.round(r.height)]; });
    const warn = await p.warnings();
    results.push({ label, ok: p.errors.length === 0 && warn.length === 0, errors: p.errors, warnings: warn, size: box });
    await p.close();
  };
  for (const theme of ['dark', 'light'])
    for (const size of [375, 393, 440])
      for (const s of SCREENS) await run(`screen ${s.id} · ${theme} · ${size}`, 'App.dc.html', { screen: s.id, theme, size, chrome: false, still: true }, { width: 520, height: 1000 });
  for (const sc of ['disconnected', 'reconnecting', 'stale', 'nocase', 'low', 'btoff', 'denied', 'none', 'empty', 'dev'])
    for (const s of SCREENS) await run(`scenario ${sc} · ${s.id}`, 'App.dc.html', { screen: s.id, scenario: sc, chrome: false, still: true }, { width: 520, height: 1000 });
  for (const [screen, sheet] of [['eqEditor', 'save'], ['presets', 'io'], ['devices', 'add'], ['diagnostics', 'text']])
    await run(`sheet ${sheet}`, 'App.dc.html', { screen, sheet, chrome: false, still: true }, { width: 520, height: 1000 });
  await run('alert unverified', 'App.dc.html', { screen: 'developer', scenario: 'dev', alert: 'unverified', chrome: false, still: true }, { width: 520, height: 1000 });

  const canvas = JSON.parse(fs.readFileSync(path.join(SRC, 'canvas.json'), 'utf8'));
  for (const [file, b] of Object.entries(canvas.boards)) {
    await run(`board ${file}`, file, {}, { width: b.w, height: 1000 });
    const r = results[results.length - 1];
    // Gate 1 and Gate 2 boards are kept unchanged as history: report them, don't fail on them.
    if (b.page !== 'g3') r.history = true;
    if (b.expand !== 'fill' && (r.size[0] > b.w + 1 || r.size[1] > b.h + 1)) { r.ok = false; r.errors.push(`renders ${r.size.join('×')} but its canvas frame is ${b.w}×${b.h}`); }
  }
  await browser.close();

  const gate3 = results.filter((r) => !r.history);
  const failed = gate3.filter((r) => !r.ok);
  const history = results.filter((r) => r.history && !r.ok);
  for (const r of failed) console.log('FAIL', r.label, r.errors.concat(r.warnings).slice(0, 4).join(' | '));
  for (const r of history) console.log('note (history board, unchanged)', r.label, r.errors.concat(r.warnings).slice(0, 2).join(' | '));
  console.log(`Gate 3: ${gate3.length - failed.length} of ${gate3.length} renders passed. History boards: ${results.length - gate3.length - history.length} of ${results.length - gate3.length} clean.`);
  fs.writeFileSync(path.join(__dirname, '..', 'docs', 'test-results', 'render-results.json'), JSON.stringify({ date: new Date().toISOString(), gate3: { total: gate3.length, failed: failed.length }, historyBoards: { total: results.length - gate3.length, withNotes: history.length }, results }, null, 1));
  process.exit(failed.length ? 1 : 0);
})();
