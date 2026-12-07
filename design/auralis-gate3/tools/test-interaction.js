#!/usr/bin/env node
// Drives the full prototype (App.dc.html with the simulator) through the flows that
// prove the shared state works, and checks the live-state readout after each step.
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const { open } = require('./lib/open');

(async () => {
  const browser = await chromium.launch();
  const p = await open(browser, 'App.dc.html', {}, { viewport: { width: 1300, height: 1060 } });
  const log = [];
  const readout = async () => p.$$eval('.mono div', (els) => els.map((e) => e.textContent.trim()).join(' | '));
  const has = async (sel) => (await p.$(sel)) !== null;
  const step = async (name, act, check) => {
    let ok = true, note = '';
    try { await act(); await p.waitForTimeout(350); } catch (e) { ok = false; note = e.message.split('\n')[0]; }
    if (ok && check) { try { const r = await check(); ok = r === true; if (!ok) note = String(r); } catch (e) { ok = false; note = e.message.split('\n')[0]; } }
    log.push({ step: name, ok, note });
    console.log(ok ? 'pass' : 'FAIL', name, note);
  };
  const expect = (re) => async () => { const r = await readout(); return re.test(r) || 'readout: ' + r; };

  await step('Noise control → ANC marks the active profile as changed', () => p.click('button[aria-label="Noise cancelling"]'), expect(/noise\s*anc.*profile\s*Office \(changed\)/));
  await step('Apply profile “Run outside” sets ambient, level 4 and Bass boost', () => p.click('button[aria-label^="Apply profile Run outside"]'), expect(/noise\s*ambient · amb 4.*eq\s*bass.*profile\s*Run outside/));
  await step('Sound tab → Custom EQ', async () => { await p.click('nav .tab:has-text("Sound")'); await p.click('button.row:has-text("Custom EQ")'); }, expect(/route\s*sound › eqEditor/));
  await step('Drag the 63 Hz point up', async () => {
    const box = await p.locator('svg[aria-label^="Equalizer curve"]').boundingBox();
    await p.mouse.move(box.x + box.width * 0.07, box.y + box.height * 0.5); await p.mouse.down();
    await p.mouse.move(box.x + box.width * 0.07, box.y + box.height * 0.2, { steps: 4 }); await p.mouse.up();
  });
  await step('Save the curve as a new preset “Bass test”', async () => {
    await p.click('.nba:has-text("Save")'); await p.fill('input[aria-label="Preset name"]', 'Bass test'); await p.click('button:has-text("Save as new preset")');
  });
  await step('Saved presets lists “Bass test”', async () => { await p.click('.nbk'); await p.click('button.row:has-text("Saved presets")'); }, async () => (await p.content()).includes('Bass test') || 'preset not listed');
  await step('Import the sample presets file', async () => { await p.click('.nba:has-text("Import")'); await p.click('button:has-text("Paste a sample")'); await p.click('.sheet button.btn:has-text("Import")'); });
  await step('Close the sheet', () => p.click('button[aria-label="Close"]'), async () => !(await has('.sheet')) || 'sheet still open');
  await step('Developer → allow unverified commands needs confirmation', async () => { await p.click('.jl:has-text("Developer")'); await p.click('button[aria-label="Allow unverified commands"]'); }, async () => (await has('.alert')) || 'no confirmation alert');
  await step('Confirm the alert', () => p.click('.alert button:has-text("Allow")'), async () => !(await has('.alert')) || 'alert still open');
  await step('Simulator: out of range', () => p.click('.simb:has-text("Out of range")'), expect(/link\s*disconnected/));
  await step('Home shows the Not connected banner and last-known battery', () => p.click('nav .tab:has-text("Home")'), async () => { const c = await p.content(); return (c.includes('Not connected') && c.includes('Last known')) || 'banner or caption missing'; });
  await step('Controls that need the earbuds are disabled while disconnected', async () => {}, async () => (await p.$eval('button[aria-label="Ambient sound"]', (b) => !!b.closest('.dis') && getComputedStyle(b.closest('.dis')).pointerEvents === 'none')) || 'noise keys still enabled');
  await step('Reconnect', async () => { await p.click('button:has-text("Reconnect")'); await p.waitForTimeout(2300); }, expect(/link\s*connected/));
  await step('Drain to low battery fires the banner', async () => { for (let i = 0; i < 7; i++) await p.click('.simb:has-text("Drain 10%")'); }, async () => (await has('.banner')) || 'no low-battery banner');
  await step('Appearance → hide Profiles from Home', async () => { await p.click('.jl:has-text("Appearance")'); await p.click('[aria-label="Show Profiles on Home"]'); await p.click('nav .tab:has-text("Home")'); }, async () => !(await p.content()).includes('All profiles') || 'Profiles still on Home');
  await step('Simulator: light appearance', () => p.click('.simb:has-text("Light")'), async () => (await has('.th-l')) || 'light theme not applied');

  const errors = p.errors.slice();
  const warnings = await p.warnings();
  await p.screenshot({ path: path.join(__dirname, '..', 'docs', 'test-results', 'interaction-final.png') });
  await browser.close();
  const failed = log.filter((l) => !l.ok).length + errors.length + warnings.length;
  console.log(`${log.filter((l) => l.ok).length} of ${log.length} steps passed; ${errors.length} page errors; ${warnings.length} template warnings`);
  fs.writeFileSync(path.join(__dirname, '..', 'docs', 'test-results', 'interaction-results.json'), JSON.stringify({ date: new Date().toISOString(), steps: log, errors, warnings }, null, 1));
  process.exit(failed ? 1 : 0);
})();
