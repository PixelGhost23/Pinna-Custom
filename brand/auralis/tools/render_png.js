const { chromium } = require('playwright');
const fs = require('fs');
const jobs = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
(async () => {
  const b = await chromium.launch(); const p = await b.newPage({ deviceScaleFactor: 1 });
  for (const j of jobs) {
    const svg = fs.readFileSync(j.src).toString('base64');
    await p.setViewportSize({ width: j.w, height: j.h });
    await p.setContent(`<html><body style="margin:0;background:${j.bg || 'transparent'}"><img id="i" src="data:image/svg+xml;base64,${svg}" style="display:block;width:${j.w}px;height:${j.h}px"></body></html>`);
    await p.waitForFunction(() => document.getElementById('i').complete);
    fs.mkdirSync(require('path').dirname(j.out), { recursive: true });
    await p.screenshot({ path: j.out, omitBackground: !j.bg, clip: { x: 0, y: 0, width: j.w, height: j.h } });
  }
  await b.close();
})();
